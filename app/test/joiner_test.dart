import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/direct_search.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/joiner.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'tls_helpers.dart';

/// The new device's client, holding back its proof until [release]
/// completes: [holding] completes once a handshake waits for it.
class _HeldClient extends PeerClient {
  _HeldClient({required super.token, required super.identity});

  final holding = Completer<void>();
  final release = Completer<void>();

  @override
  Future<JoinFinish> joinFinish(
    Uri base,
    String session,
    Uint8List confirm,
  ) async {
    if (!holding.isCompleted) holding.complete();
    await release.future;
    return super.joinFinish(base, session, confirm);
  }
}

/// The new device's client, remembering where it started a handshake and
/// how often it heard that the device was busy.
class _CountingClient extends PeerClient {
  _CountingClient({
    required super.token,
    required super.identity,
    super.joinTimeout,
  });

  final asked = <Uri>[];
  var busy = 0;

  @override
  Future<JoinStart> joinStart(Uri base, Peer from, Uint8List share) async {
    asked.add(base);
    try {
      return await super.joinStart(base, from, share);
    } on JoinBusy {
      busy++;
      rethrow;
    }
  }
}

/// Six digits that are none of [taken].
String otherThan(Iterable<String> taken) {
  for (var n = 418205; ; n++) {
    if (!taken.contains('$n')) return '$n';
  }
}

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('joiner_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  /// One device, the whole app with its real receiver on this machine: [id]
  /// and [name], and [key] when it has one.
  Future<AppController> device(String id, String name, {CircleKey? key}) async {
    final home = Directory('${tmp.path}/$id')..createSync();
    final store = SettingsStore(
      File('${home.path}/settings.json'),
      defaultFolder: '${home.path}/in',
      defaultName: () async => name,
      newId: () => id,
    );
    if (key != null) {
      await store.save(Settings(folder: '${home.path}/in', key: key.encode()));
    }
    final app = AppController(
      store: store,
      shell: FakeShell(),
      announcer: FakeAnnouncer(),
      secret: 't0k',
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: (_) {},
    );
    await app.start();
    addTearDown(app.close);
    return app;
  }

  /// A device of the circle of [key] (the test circle's unless told) with
  /// Add a device open.
  Future<AppController> adding(String id, String name, {CircleKey? key}) async {
    final app = await device(id, name, key: key ?? testKey);
    await app.openAdding();
    return app;
  }

  /// [app] as the new device finds it: by its announcement, or by asking.
  FoundDevice found(AppController app) => FoundDevice(
    peer: app.settings.me,
    address: Uri.parse('https://127.0.0.1:${app.listeningPort}'),
  );

  /// Asks the device on this machine at [port] whether it is adding.
  DirectSearch asking(AppController app, int port) => DirectSearch(
    tag: () => app.tag,
    identity: () => app.identity,
    where: () async => [InternetAddress.loopbackIPv4],
    port: port,
  );

  /// The joiner of the new device [app], wired as the app wires it: it
  /// finds the devices in [announced] (in their order) and what [direct]
  /// asks.
  Joiner joinerOf(
    AppController app, {
    List<FoundDevice> announced = const [],
    DirectSearch? direct,
    PeerClient? client,
    Duration busyFor = kJoinStepTimeout,
    Future<void> Function()? afterAdded,
  }) {
    final search = Search(
      tag: () => app.tag,
      oldTag: () => app.oldTag,
      identity: () => app.identity,
      announced: ({required tag, oldTag}) => const Stream.empty(),
      announcedJoining: () => Stream.fromIterable(announced),
      direct:
          direct ??
          DirectSearch(
            tag: () => app.tag,
            identity: () => app.identity,
            where: () async => [],
          ),
    );
    final peers =
        client ??
        PeerClient(token: () => app.token, identity: () => app.identity);
    addTearDown(peers.close);
    return Joiner(
      app: app,
      search: search,
      client: peers,
      busyEvery: const Duration(milliseconds: 20),
      busyFor: busyFor,
      afterAdded: afterAdded,
    );
  }

  test('joins through the one device that is adding, and both then share '
      'the key', () async {
    final mac = await adding('c0ffee0000000001', 'MacBook Pro');
    final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
    var searched = 0;
    final joiner = joinerOf(
      phone,
      announced: [found(mac)],
      afterAdded: () async => searched++,
    );

    expect(await joiner.join(spacedCode(mac.adding!.digits)), JoinResult.added);

    expect(phone.circle, mac.circle);
    expect(mac.adding!.state, JoinHostState.added);
    expect(mac.adding!.addedName, 'Pixel 8');
    // It looks for its new devices at once.
    expect(searched, 1);
    // It listens as a device of the circle: one of them reaches it.
    expect(
      (await Phone(phone.listeningPort!).offer(1, 10))['state'],
      'accepted',
    );
  });

  test('wrong digits: noMatch, and the host counted one', () async {
    final mac = await adding('c0ffee0000000001', 'MacBook Pro');
    final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');

    expect(
      await joinerOf(
        phone,
        announced: [found(mac)],
      ).join(otherThan([mac.adding!.digits])),
      JoinResult.noMatch,
    );

    expect(mac.adding!.failures, 1);
    expect(mac.adding!.state, JoinHostState.open);
    expect(phone.hasKey, isFalse);
  });

  test('nobody adding: nobodyAdding after the search', () async {
    final mac = await device('c0ffee0000000001', 'MacBook Pro', key: testKey);
    final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');

    expect(
      await joinerOf(
        phone,
        direct: asking(phone, mac.listeningPort!),
      ).join('418205'),
      JoinResult.nobodyAdding,
    );
    // So also when a device that was found adding is closed by now.
    expect(
      await joinerOf(phone, announced: [found(mac)]).join('418205'),
      JoinResult.nobodyAdding,
    );
    expect(phone.hasKey, isFalse);
  });

  test('it tries three adding devices at most', () async {
    final hosts = [
      for (var i = 1; i <= 4; i++) await adding('c0ffee000000000$i', 'Mac $i'),
    ];
    final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');

    expect(
      await joinerOf(
        phone,
        announced: [for (final host in hosts) found(host)],
      ).join(otherThan([for (final host in hosts) host.adding!.digits])),
      JoinResult.noMatch,
    );

    expect([for (final host in hosts) host.adding!.failures], [1, 1, 1, 0]);
    expect(hosts.last.adding!.state, JoinHostState.open);
  });

  test('two devices of the same circle both adding: it joins once', () async {
    final mac = await adding('c0ffee0000000001', 'MacBook Pro');
    final ipad = await adding('c0ffee0000000002', 'iPad');
    final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
    var searched = 0;

    expect(
      await joinerOf(
        phone,
        announced: [found(mac), found(ipad)],
        afterAdded: () async => searched++,
      ).join(mac.adding!.digits),
      JoinResult.added,
    );

    expect(phone.circle, testKey);
    expect(mac.adding!.state, JoinHostState.added);
    expect(searched, 1);
    // The other one is left as it was.
    expect(
      (ipad.adding!.state, ipad.adding!.failures),
      (JoinHostState.open, 0),
    );
  });

  test('two new devices at once: the first is added; the second waits while '
      'the first\'s handshake runs, then hears nobodyAdding', () async {
    final mac = await adding('c0ffee0000000001', 'MacBook Pro');
    final digits = mac.adding!.digits;
    final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
    final ipad = await device('a1b2c3d4e5f60012', 'iPad');
    final held = _HeldClient(
      token: () => phone.token,
      identity: () => phone.identity,
    );
    final counting = _CountingClient(
      token: () => ipad.token,
      identity: () => ipad.identity,
    );

    final first = joinerOf(
      phone,
      announced: [found(mac)],
      client: held,
    ).join(digits);
    // The first one's handshake runs: its proof is held back.
    await held.holding.future;
    final second = joinerOf(
      ipad,
      announced: [found(mac)],
      client: counting,
    ).join(digits);
    await eventually(() => counting.busy > 1);
    held.release.complete();

    expect(await first, JoinResult.added);
    expect(await second, JoinResult.nobodyAdding);
    expect(mac.adding!.addedName, 'Pixel 8');
    expect(mac.adding!.failures, 0);
    expect(ipad.hasKey, isFalse);
  });

  test('it finds the adding device by asking alone, when nothing is '
      'announced', () async {
    final mac = await adding('c0ffee0000000001', 'MacBook Pro');
    final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');

    expect(
      await joinerOf(
        phone,
        direct: asking(phone, mac.listeningPort!),
      ).join(mac.adding!.digits),
      JoinResult.added,
    );
    expect(phone.circle, mac.circle);
  });

  test('a device that stays busy is asked again for a while, and is not one '
      'of the three', () async {
    // A stranger started a handshake with the Mac and never finishes it.
    final mac = await adding('c0ffee0000000001', 'MacBook Pro');
    const stranger = Peer(id: 'bad0000000000001', name: 'Stranger');
    final strangers = PeerClient(token: () => '', identity: () => null);
    addTearDown(strangers.close);
    await strangers.joinStart(
      found(mac).address,
      stranger,
      JoinGuest(digits: '000000', me: stranger, host: mac.settings.me).share,
    );
    final hosts = [
      for (var i = 2; i <= 4; i++) await adding('c0ffee000000000$i', 'Mac $i'),
    ];
    final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
    final counting = _CountingClient(
      token: () => phone.token,
      identity: () => phone.identity,
    );

    expect(
      await joinerOf(
        phone,
        announced: [found(mac), for (final host in hosts) found(host)],
        client: counting,
        busyFor: const Duration(milliseconds: 200),
      ).join(hosts.last.adding!.digits),
      JoinResult.added,
    );

    expect(counting.busy, greaterThan(1));
    expect(mac.adding!.failures, 0);
    expect(
      [for (final host in hosts) host.adding!.state],
      [JoinHostState.open, JoinHostState.open, JoinHostState.added],
    );
  });

  test('a device that cannot be reached, or answers as no device does, did '
      'not work: failed, and nothing escapes', () async {
    final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
    // Nothing listens there any more.
    final gone = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final gonePort = gone.port;
    await gone.close();
    // Plain HTTP, no TLS.
    final plain = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    plain.listen((request) => request.response.close());
    // TLS, and then: nonsense, an error, or nothing at all.
    Future<HttpServer> answering(void Function(HttpRequest) answer) async {
      final server = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        testIdentity.serverContext(),
      );
      server.listen(answer);
      return server;
    }

    final nonsense = await answering(
      (request) => request.response
        ..write('nonsense')
        ..close(),
    );
    final broken = await answering(
      (request) => request.response
        ..statusCode = 500
        ..close(),
    );
    final silent = await answering((request) {});
    final servers = [plain, nonsense, broken, silent];
    addTearDown(() async {
      for (final server in servers) {
        await server.close(force: true);
      }
    });
    var n = 0;
    FoundDevice at(int port) => FoundDevice(
      peer: Peer(id: 'c0ffee000000000${++n}', name: 'Mac $n'),
      address: Uri.parse('https://127.0.0.1:$port'),
    );

    final joiner = joinerOf(
      phone,
      announced: [at(gonePort), for (final server in servers) at(server.port)],
      client: _CountingClient(
        token: () => phone.token,
        identity: () => phone.identity,
        joinTimeout: const Duration(milliseconds: 300),
      ),
    );

    expect(await joiner.join('418205'), JoinResult.failed);
    expect(phone.hasKey, isFalse);
  });

  test('which result: wrong digits anywhere is noMatch; every device closed '
      'is nobodyAdding; anything else is failed', () async {
    final closed = await device(
      'c0ffee0000000001',
      'MacBook Pro',
      key: testKey,
    );
    final wrong = await adding('c0ffee0000000002', 'iMac');
    final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
    final gone = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final away = FoundDevice(
      peer: const Peer(id: 'c0ffee0000000003', name: 'Mac mini'),
      address: Uri.parse('https://127.0.0.1:${gone.port}'),
    );
    await gone.close();
    final typed = otherThan([wrong.adding!.digits]);

    expect(
      await joinerOf(
        phone,
        announced: [found(closed), away, found(wrong)],
      ).join(typed),
      JoinResult.noMatch,
    );
    expect(
      await joinerOf(phone, announced: [found(closed), away]).join(typed),
      JoinResult.failed,
    );
    expect(
      await joinerOf(phone, announced: [found(closed)]).join(typed),
      JoinResult.nobodyAdding,
    );
  });

  test('digits that are not six digits: noMatch at once, and nothing is '
      'asked', () async {
    final mac = await adding('c0ffee0000000001', 'MacBook Pro');
    final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
    final counting = _CountingClient(
      token: () => phone.token,
      identity: () => phone.identity,
    );

    for (final typed in ['', '41820', '4182055', 'abcdef']) {
      expect(
        await joinerOf(
          phone,
          announced: [found(mac)],
          client: counting,
        ).join(typed),
        JoinResult.noMatch,
        reason: typed,
      );
    }
    expect(counting.asked, isEmpty);
    expect(mac.adding!.failures, 0);
  });

  test('a device that had a key leaves it for the one it is given, and is '
      'then one of the new circle', () async {
    final mac = await adding('c0ffee0000000001', 'MacBook Pro');
    final phone = await device('a1b2c3d4e5f60011', 'Pixel 8', key: otherKey);
    final announcer = phone.announcer as FakeAnnouncer;

    expect(
      await joinerOf(phone, announced: [found(mac)]).join(mac.adding!.digits),
      JoinResult.added,
    );

    expect(phone.circle, testKey);
    expect(announcer.tags, [otherKey.tag, testKey.tag]);
    final port = phone.listeningPort!;
    expect((await Phone(port).offer(1, 10))['state'], 'accepted');
    await expectLater(
      Phone(port, identity: otherIdentity, token: otherKey.bearer).offer(1, 10),
      throwsA(isA<IOException>()),
    );
  });
}
