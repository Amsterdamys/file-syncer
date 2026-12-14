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
  _HeldClient({required super.access});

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
  _CountingClient({required super.access, super.joinTimeout});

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
  /// Add another device open.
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
  /// asks; or, given [joining], what that stream brings, for as long as it
  /// is open.
  Joiner joinerOf(
    AppController app, {
    List<FoundDevice> announced = const [],
    List<FoundDevice> Function()? announcing,
    Stream<FoundDevice> Function()? joining,
    DirectSearch? direct,
    PeerClient? client,
    Duration busyFor = kJoinStepTimeout,
    Duration lookFor = const Duration(seconds: 5),
    Duration giveUpAfter = kJoinGiveUpAfter,
    Future<void> Function()? afterAdded,
    void Function()? searching,
    DateTime Function()? now,
  }) {
    final search = Search(
      tag: () => app.tag,
      oldTag: () => app.oldTag,
      identity: () => app.identity,
      announced: ({required tag, oldTag}) => const Stream.empty(),
      announcedJoining: () {
        searching?.call();
        return joining?.call() ??
            Stream.fromIterable(announcing?.call() ?? announced);
      },
      direct:
          direct ??
          DirectSearch(
            tag: () => app.tag,
            identity: () => app.identity,
            where: () async => [],
          ),
    );
    final peers = client ?? PeerClient(access: () => app.access);
    addTearDown(peers.close);
    return Joiner(
      app: app,
      search: search,
      client: peers,
      lookFor: lookFor,
      busyEvery: const Duration(milliseconds: 20),
      busyFor: busyFor,
      giveUpAfter: giveUpAfter,
      afterAdded: afterAdded,
      now: now ?? DateTime.now,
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

  test('a stranger that says it is the adding device does not hide it: the '
      'same id at another address is tried too, and the device is '
      'added', () async {
    final mac = await adding('c0ffee0000000001', 'MacBook Pro');
    // A stranger with Add another device open in a circle of its own, announced
    // under the Mac's id and name, and found first.
    final stranger = await adding(
      'dddddddddddddddd',
      'Stranger',
      key: otherKey,
    );
    final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
    final shadow = FoundDevice(
      peer: mac.settings.me,
      address: found(stranger).address,
    );

    expect(
      await joinerOf(
        phone,
        announced: [shadow, found(mac)],
      ).join(mac.adding!.digits),
      JoinResult.added,
    );

    expect(phone.circle, testKey);
    expect(mac.adding!.state, JoinHostState.added);
    expect(stranger.adding!.failures, 1);
  });

  group('one set of digits allows three proofs', () {
    test('digits proved in three handshakes are not tried a fourth time: '
        'newDigits at once, and nothing is looked for or asked', () async {
      final mac = await adding('c0ffee0000000001', 'MacBook Pro');
      final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
      final counting = _CountingClient(access: () => phone.access);
      var searches = 0;
      final joiner = joinerOf(
        phone,
        announced: [found(mac)],
        client: counting,
        searching: () => searches++,
      );
      final typed = otherThan([mac.adding!.digits]);

      for (var i = 0; i < 3; i++) {
        expect(await joiner.join(typed), JoinResult.noMatch);
      }
      expect((counting.asked.length, searches), (3, 3));

      expect(await joiner.join(spacedCode(typed)), JoinResult.newDigits);
      expect((counting.asked.length, searches), (3, 3));
    });

    test('other digits are not held back: the adding device opened again '
        'adds this one', () async {
      final mac = await adding('c0ffee0000000001', 'MacBook Pro');
      final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
      final joiner = joinerOf(phone, announced: [found(mac)]);
      final typed = otherThan([mac.adding!.digits]);
      for (var i = 0; i < 3; i++) {
        await joiner.join(typed);
      }
      expect(await joiner.join(typed), JoinResult.newDigits);

      // New digits: Add another device closed by the three tries, and opened again.
      do {
        await mac.openAdding();
      } while (mac.adding!.digits == typed);
      expect(await joiner.join(mac.adding!.digits), JoinResult.added);
      expect(phone.circle, testKey);
    });

    test('the third proof ends a typing, whatever devices are left: the '
        'proofs of one set of digits add up over the typings', () async {
      final hosts = [
        for (var i = 1; i <= 4; i++)
          await adding('c0ffee000000000$i', 'Mac $i'),
      ];
      final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
      final counting = _CountingClient(access: () => phone.access);
      final announced = [found(hosts[0])];
      final joiner = joinerOf(phone, announced: announced, client: counting);
      final typed = otherThan([for (final host in hosts) host.adding!.digits]);

      expect(await joiner.join(typed), JoinResult.noMatch);
      announced
        ..clear()
        ..addAll([for (final host in hosts.skip(1)) found(host)]);
      expect(await joiner.join(typed), JoinResult.noMatch);

      expect([for (final host in hosts) host.adding!.failures], [1, 1, 1, 0]);
      expect(counting.asked, hasLength(3));
      expect(await joiner.join(typed), JoinResult.newDigits);
    });

    test('typed digits are kept no longer than they count: not once five '
        'minutes have passed, and none once the device is added', () async {
      final mac = await adding('c0ffee0000000001', 'MacBook Pro');
      final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
      var clock = DateTime(2026, 12, 11, 12);
      final joiner = joinerOf(phone, announced: [found(mac)], now: () => clock);
      final wrong = otherThan([mac.adding!.digits]);
      expect(await joiner.join(wrong), JoinResult.noMatch);
      expect(joiner.digitsHeld, 1);

      clock = clock.add(kJoinOpenFor);
      // Anything typed, even what is not six digits, lets old digits go.
      expect(await joiner.join('12'), JoinResult.noMatch);
      expect(joiner.digitsHeld, 0);

      expect(
        await joiner.join(otherThan([mac.adding!.digits, wrong])),
        JoinResult.noMatch,
      );
      expect(joiner.digitsHeld, 1);
      expect(await joiner.join(mac.adding!.digits), JoinResult.added);
      expect(joiner.digitsHeld, 0);
    });

    test('a typing that proved nothing spends nothing: nobody found, a '
        'device that had closed, or one that could not be reached', () async {
      final closed = await device(
        'c0ffee0000000001',
        'MacBook Pro',
        key: testKey,
      );
      final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
      final gone = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final away = FoundDevice(
        peer: const Peer(id: 'c0ffee0000000003', name: 'Mac mini'),
        address: Uri.parse('https://127.0.0.1:${gone.port}'),
      );
      await gone.close();

      for (final (announced, result) in [
        (<FoundDevice>[], JoinResult.nobodyAdding),
        ([found(closed)], JoinResult.nobodyAdding),
        ([away], JoinResult.failed),
      ]) {
        final joiner = joinerOf(phone, announced: announced);
        for (var i = 0; i < 4; i++) {
          expect(await joiner.join('418205'), result, reason: '$i');
        }
      }
    });

    test('the proofs count for as long as digits work: after that the '
        'same digits are tried again', () async {
      final mac = await adding('c0ffee0000000001', 'MacBook Pro');
      final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
      final counting = _CountingClient(access: () => phone.access);
      var clock = DateTime(2026, 12, 11, 12);
      final joiner = joinerOf(
        phone,
        announced: [found(mac)],
        client: counting,
        now: () => clock,
      );
      final typed = otherThan([mac.adding!.digits]);
      for (var i = 0; i < 3; i++) {
        await joiner.join(typed);
      }

      clock = clock.add(kJoinOpenFor - const Duration(seconds: 1));
      expect(await joiner.join(typed), JoinResult.newDigits);
      expect(counting.asked, hasLength(3));

      clock = clock.add(const Duration(seconds: 1));
      // Asked again; the Mac closed at its third wrong try.
      expect(await joiner.join(typed), JoinResult.nobodyAdding);
      expect(counting.asked, hasLength(4));
    });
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
    final held = _HeldClient(access: () => phone.access);
    final counting = _CountingClient(access: () => ipad.access);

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
    final strangers = PeerClient(access: () => null);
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
    final counting = _CountingClient(access: () => phone.access);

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
        access: () => phone.access,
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
    final counting = _CountingClient(access: () => phone.access);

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

  group('one join at a time, which Cancel stops and a deadline ends', () {
    test('a second typing while one runs is refused at once and asks '
        'nobody; the first goes on and adds the device', () async {
      final mac = await adding('c0ffee0000000001', 'MacBook Pro');
      final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
      final held = _HeldClient(access: () => phone.access);
      final joiner = joinerOf(phone, announced: [found(mac)], client: held);
      final first = joiner.join(mac.adding!.digits);
      await held.holding.future;

      for (final typed in [
        mac.adding!.digits,
        otherThan([mac.adding!.digits]),
      ]) {
        expect(await joiner.join(typed), JoinResult.failed);
      }
      expect(mac.adding!.failures, 0);

      held.release.complete();
      expect(await first, JoinResult.added);
      expect(phone.circle, testKey);
    });

    test('Cancel while it looks: cancelled at once; a device found after it '
        'is not asked, and the next typing runs', () async {
      final mac = await adding('c0ffee0000000001', 'MacBook Pro');
      final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
      final counting = _CountingClient(access: () => phone.access);
      final later = StreamController<FoundDevice>.broadcast();
      addTearDown(later.close);
      final joiner = joinerOf(
        phone,
        joining: () => later.stream,
        client: counting,
        lookFor: const Duration(minutes: 1),
      );
      final joining = joiner.join(mac.adding!.digits);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      joiner.cancel();
      expect(
        await joining.timeout(const Duration(seconds: 2)),
        JoinResult.cancelled,
      );
      later.add(found(mac));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(counting.asked, isEmpty);
      expect(phone.hasKey, isFalse);

      final again = joiner.join(mac.adding!.digits);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      later.add(found(mac));
      expect(await again, JoinResult.added);
    });

    test('Cancel while the proof is on its way: cancelled at once, and the '
        'key the device then hands over is not taken', () async {
      final mac = await adding('c0ffee0000000001', 'MacBook Pro');
      final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
      final held = _HeldClient(access: () => phone.access);
      final joiner = joinerOf(phone, announced: [found(mac)], client: held);
      final joining = joiner.join(mac.adding!.digits);
      await held.holding.future;

      joiner.cancel();
      expect(
        await joining.timeout(const Duration(seconds: 2)),
        JoinResult.cancelled,
      );
      // The proof goes after all, and the Mac hands its key over: this
      // device does not take it.
      held.release.complete();
      await eventually(() => mac.adding!.state == JoinHostState.added);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(phone.hasKey, isFalse);
    });

    test('a join that comes to its key after Set up my first device was '
        'chosen does not take it', () async {
      final mac = await adding('c0ffee0000000001', 'MacBook Pro');
      final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
      final held = _HeldClient(access: () => phone.access);
      final joiner = joinerOf(phone, announced: [found(mac)], client: held);
      final joining = joiner.join(mac.adding!.digits);
      await held.holding.future;

      await phone.startFirstDevice();
      final own = phone.circle;
      expect(own, isNot(testKey));
      held.release.complete();

      expect(await joining, JoinResult.cancelled);
      expect(phone.circle, own);
    });

    test('it gives up after a while: nobodyAdding when nobody was found, '
        'failed when a device kept it waiting', () async {
      final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
      final never = StreamController<FoundDevice>.broadcast();
      addTearDown(never.close);
      final watch = Stopwatch()..start();
      expect(
        await joinerOf(
          phone,
          joining: () => never.stream,
          lookFor: const Duration(minutes: 1),
          giveUpAfter: const Duration(milliseconds: 300),
        ).join('418205'),
        JoinResult.nobodyAdding,
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));

      // A stranger started a handshake with the Mac and never finishes it:
      // the Mac is busy for longer than the join waits.
      final mac = await adding('c0ffee0000000001', 'MacBook Pro');
      const stranger = Peer(id: 'bad0000000000001', name: 'Stranger');
      final strangers = PeerClient(access: () => null);
      addTearDown(strangers.close);
      await strangers.joinStart(
        found(mac).address,
        stranger,
        JoinGuest(digits: '000000', me: stranger, host: mac.settings.me).share,
      );
      watch.reset();
      expect(
        await joinerOf(
          phone,
          announced: [found(mac)],
          giveUpAfter: const Duration(milliseconds: 300),
        ).join(mac.adding!.digits),
        JoinResult.failed,
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
      expect(phone.hasKey, isFalse);
    });

    test('a key that cannot be saved comes out of join as the error of the '
        'save, and the next typing runs', () async {
      final mac = await adding('c0ffee0000000001', 'MacBook Pro');
      final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
      final joiner = joinerOf(phone, announced: [found(mac)]);
      // Nothing can be written beside the settings file now.
      final home = '${tmp.path}/a1b2c3d4e5f60011';
      await Process.run('chmod', ['555', home]);
      addTearDown(() => Process.run('chmod', ['755', home]));

      await expectLater(
        joiner.join(mac.adding!.digits),
        throwsA(isA<FileSystemException>()),
      );
      await Process.run('chmod', ['755', home]);
      // The Mac has closed: the next typing asks it, and hears so.
      expect(await joiner.join(mac.adding!.digits), JoinResult.nobodyAdding);
    });

    test('a key that cannot be saved is not used either, and a new try saves '
        'it', () async {
      final mac = await adding('c0ffee0000000001', 'MacBook Pro');
      final phone = await device('a1b2c3d4e5f60011', 'Pixel 8');
      final joiner = joinerOf(phone, announced: [found(mac)]);
      final home = '${tmp.path}/a1b2c3d4e5f60011';
      // Compared as keys, which print as nothing but their kind.
      Future<CircleKey?> keyInFile() async {
        final saved = await SettingsStore(
          File('$home/settings.json'),
          defaultFolder: '$home/in',
          defaultName: () async => 'Pixel 8',
          newId: () => 'a1b2c3d4e5f60011',
        ).load();
        return saved.key == null ? null : CircleKey.decode(saved.key!);
      }

      await Process.run('chmod', ['555', home]);
      addTearDown(() => Process.run('chmod', ['755', home]));

      await expectLater(
        joiner.join(mac.adding!.digits),
        throwsA(isA<FileSystemException>()),
      );
      await Process.run('chmod', ['755', home]);
      // The Mac handed its key over; this phone could not keep it, and
      // goes on as it was, as it would after a restart.
      expect(mac.adding!.state, JoinHostState.added);
      expect(phone.hasKey, isFalse);
      expect(await keyInFile(), isNull);

      // The user opens Add another device on the Mac again and types its digits.
      await mac.openAdding();
      expect(await joiner.join(mac.adding!.digits), JoinResult.added);
      expect(phone.hasKey, isTrue);
      expect(phone.circle, mac.circle);
      expect(await keyInFile(), mac.circle);
    });
  });
}
