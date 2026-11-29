import 'package:screensync/src/l10n.dart';

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/sent_lists.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'fakes.dart';

/// The app's client against the real receiver, both on this machine.
const me = Peer(id: 'p1', name: 'Phone');

void main() {
  late Directory tmp;
  late Directory src;
  late Directory dest;
  late Receiver receiver;
  late FutureOr<bool> Function(Offer offer) answer;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('end_to_end_test');
    src = Directory('${tmp.path}/src')..createSync();
    dest = Directory('${tmp.path}/dest');
    answer = (_) => true;
    receiver = await Receiver.start(
      folder: () => dest,
      token: () => 't0k',
      me: () => const Peer(id: 'mac1', name: 'Mac'),
      decide: (o) => answer(o),
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: (_) {},
    );
  });

  tearDown(() async {
    await receiver.close();
    tmp.deleteSync(recursive: true);
  });

  Uri base() => Uri.parse('http://127.0.0.1:${receiver.port}');

  test(
    'request, two files, done: byte-identical, same names and dates',
    () async {
      final random = Random(42);
      final client = PeerClient(token: () => 't0k');
      addTearDown(client.close);
      final batches = <BatchFinished>[];
      receiver.events
          .where((e) => e is BatchFinished)
          .listen((e) => batches.add(e as BatchFinished));
      const taken = {
        'Screenshot_2026-11-20-18-30-12-123_com.android.chrome.jpg':
            1700000000000,
        'Shot 1 #ä%.png': 1700000100000,
      };
      final files = <String, (File, List<int>)>{};
      for (final MapEntry(key: name, value: ms) in taken.entries) {
        final bytes = List<int>.generate(
          200 * 1024,
          (_) => random.nextInt(256),
        );
        final file = File('${src.path}/$name')
          ..writeAsBytesSync(bytes)
          ..setLastModifiedSync(DateTime.fromMillisecondsSinceEpoch(ms));
        files[name] = (file, bytes);
      }

      final reply = await client.offer(
        base(),
        count: 2,
        bytes: 2 * 200 * 1024,
        kind: OfferKind.sync,
        from: me,
      );
      expect(reply!.state, OfferState.accepted);
      for (final MapEntry(key: name, value: (file, bytes)) in files.entries) {
        expect(
          await client.upload(base(), file, reply.id!),
          UploadOutcome.saved,
          reason: name,
        );
        final arrived = File('${dest.path}/$name');
        expect(arrived.readAsBytesSync(), bytes, reason: name);
        expect(
          arrived.lastModifiedSync().millisecondsSinceEpoch,
          taken[name],
          reason: name,
        );
      }
      await client.done(base(), reply.id!);
      expect(await client.check(base(), reply.id!), OfferState.gone);
      expect(batches.single.names, taken.keys);
    },
  );

  test('wrong token → no usable answer, nothing written', () async {
    final client = PeerClient(token: () => 'wrong');
    addTearDown(client.close);
    expect(
      await client.offer(
        base(),
        count: 1,
        bytes: 10,
        kind: OfferKind.sync,
        from: me,
      ),
      isNull,
    );
    expect(dest.existsSync(), isFalse);
  });

  test(
    'declined → the phone is told, and an upload anyway is refused',
    () async {
      answer = (_) => false;
      final client = PeerClient(token: () => 't0k');
      addTearDown(client.close);
      final reply = await client.offer(
        base(),
        count: 1,
        bytes: 10,
        kind: OfferKind.sync,
        from: me,
      );
      expect(reply!.state, OfferState.declined);
      final file = File('${src.path}/a.jpg')..writeAsBytesSync([1, 2, 3]);
      expect(
        await client.upload(base(), file, reply.id!),
        UploadOutcome.failed,
      );
      expect(dest.listSync(), isEmpty);
    },
  );

  test('asking → the phone sees asking, then the user\'s yes', () async {
    final user = Completer<bool>();
    answer = (_) => user.future;
    final client = PeerClient(token: () => 't0k');
    addTearDown(client.close);
    final reply = await client.offer(
      base(),
      count: 1,
      bytes: 10,
      kind: OfferKind.sync,
      from: me,
    );
    expect(reply!.state, OfferState.asking);
    expect(await client.check(base(), reply.id!), OfferState.asking);
    user.complete(true);
    await pumpEventQueue();
    expect(await client.check(base(), reply.id!), OfferState.accepted);
  });

  test('unusable folder → unavailable', () async {
    File('${tmp.path}/dest').writeAsStringSync('a file where the folder goes');
    final client = PeerClient(token: () => 't0k');
    addTearDown(client.close);
    expect(
      (await client.offer(
        base(),
        count: 1,
        bytes: 10,
        kind: OfferKind.sync,
        from: me,
      ))!.state,
      OfferState.unavailable,
    );
  });

  group('the whole sending side against the real receiver', () {
    late Directory shots;
    late Directory state;
    late AppController app;

    /// This device's sending side, with [target] chosen; the search finds
    /// nothing, so the device is tried where it answered last.
    Future<SendController> sender({String target = 'mac1'}) async {
      shots = Directory('${tmp.path}/shots')..createSync();
      state = Directory('${tmp.path}/state')..createSync();
      app = AppController(
        store: SettingsStore(
          File('${tmp.path}/settings.json'),
          defaultFolder: '${tmp.path}/own',
          defaultName: () async => 'Xiaomi 11T Pro',
        ),
        shell: FakeShell(),
        announcer: FakeAnnouncer(),
        secret: 't0k',
        port: 0,
        address: InternetAddress.loopbackIPv4,
        log: (_) {},
      );
      await app.start();
      await app.setTarget(
        SavedDevice(id: target, name: 'Mac', address: base()),
      );
      final client = PeerClient(token: () => 't0k');
      final send = SendController(
        app: app,
        browse: () => const Stream.empty(),
        runner: SendRunner(
          me: () => app.settings.me,
          strings: () => en,
          find: (_) async => null,
          offer: client.offer,
          check: client.check,
          done: client.done,
          upload: client.upload,
        ),
        tempDir: Directory('${tmp.path}/temp')..createSync(),
        sentLists: SentLists(state),
        screenshots: shots,
      );
      addTearDown(() async {
        send.dispose();
        client.close();
        await app.close();
      });
      return send;
    }

    List<String> names(Directory dir) => dir.existsSync()
        ? (dir.listSync().map((e) => e.uri.pathSegments.last).toList()..sort())
        : [];

    test('sent files arrive under free names; nothing is replaced', () async {
      dest.createSync();
      File('${dest.path}/a.txt').writeAsStringSync('already here');
      final send = await sender();
      await send.sendFiles([
        PickedFile(File('${src.path}/a.txt')..writeAsStringSync('new a')),
        PickedFile(File('${src.path}/b.pdf')..writeAsStringSync('b')),
      ]);
      expect(send.lastSent!.$1, 'Sent 2');
      expect(names(dest), ['a (2).txt', 'a.txt', 'b.pdf']);
      expect(File('${dest.path}/a.txt').readAsStringSync(), 'already here');
      expect(File('${dest.path}/a (2).txt').readAsStringSync(), 'new a');
    });

    test('a text arrives as that text, from this device; nothing is '
        'written', () async {
      final texts = <TextReceived>[];
      receiver.events
          .where((e) => e is TextReceived)
          .listen((e) => texts.add(e as TextReceived));
      final send = await sender();
      await send.sendText('Buy milk\nПривет 📱');
      expect(send.lastSent!.$1, 'Text sent');
      await eventually(() => texts.isNotEmpty);
      expect(texts.single.text, 'Buy milk\nПривет 📱');
      expect(texts.single.from.name, 'Xiaomi 11T Pro');
      expect(texts.single.name, endsWith('.txt'));
      expect(names(dest), isEmpty);
    });

    test('a sync sends the screenshots and remembers them for that '
        'device only', () async {
      final send = await sender();
      final old = DateTime.now().subtract(const Duration(minutes: 5));
      for (final name in ['Screenshot_1.jpg', 'Screenshot_2.png']) {
        File('${shots.path}/$name')
          ..writeAsStringSync(name)
          ..setLastModifiedSync(old);
      }
      await send.sync();
      expect(send.lastSent!.$1, 'Sent 2');
      expect(names(dest), ['Screenshot_1.jpg', 'Screenshot_2.png']);
      expect(send.notSynced, 0);
      expect(names(state), ['sent-mac1.txt']);
      final list = await SentLists(state).of('mac1');
      expect(list.contains('Screenshot_1.jpg'), isTrue);
      expect(list.contains('Screenshot_2.png'), isTrue);
      expect((await SentLists(state).of('tablet7')).length, 0);

      await send.sync();
      expect(send.lastSent!.$1, 'Nothing to sync');
    });

    test('another device answers at the remembered address → not found, '
        'nothing written, nothing remembered', () async {
      final send = await sender(target: 'someoneelse');
      File('${shots.path}/Screenshot_1.jpg')
        ..writeAsStringSync('x')
        ..setLastModifiedSync(
          DateTime.now().subtract(const Duration(minutes: 5)),
        );
      await send.sync();
      expect(send.lastSent!.$1, startsWith('Mac not found.'));
      expect(names(dest), isEmpty);
      expect((await SentLists(state).of('someoneelse')).length, 0);
      expect(send.notSynced, 1);
    });
  });
}
