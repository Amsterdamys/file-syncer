// A busy computer needs longer than the 30 s a test has for the 128 MB that
// one of these sends. They are about what arrives, not about the time.
@Timeout(Duration(minutes: 2))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/home_panels.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/direct_search.dart';
import 'package:screensync/src/duplicate_check.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'fakes.dart';
import 'tls_helpers.dart';

/// The app's client against the real receiver, both on this machine.
const me = Peer(id: 'p1', name: 'Phone');

/// A client of the test circle that sends [token].
PeerClient clientOf(String token) =>
    PeerClient(access: () => (identity: testIdentity, bearer: token));

/// A plain TCP relay in front of the receiver at [port]: what a sender
/// sends reaches the receiver at a steady pace, [piece] bytes every
/// [every], as over a slow network; what the receiver answers goes back at
/// once. TLS passes through it untouched.
Future<ServerSocket> pacedRelay(
  int port, {
  int piece = 16 * 1024,
  Duration every = const Duration(milliseconds: 10),
}) async {
  final relay = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  relay.listen((sender) async {
    final Socket receiving;
    try {
      receiving = await Socket.connect(InternetAddress.loopbackIPv4, port);
    } on SocketException {
      sender.destroy();
      return;
    }
    unawaited(sender.done.then((_) {}, onError: (Object _) {}));
    unawaited(receiving.done.then((_) {}, onError: (Object _) {}));
    final incoming = BytesBuilder(copy: false);
    var current = Uint8List(0);
    var at = 0;
    late final Timer pace;
    void end() {
      pace.cancel();
      receiving.destroy();
      sender.destroy();
    }

    pace = Timer.periodic(every, (_) {
      if (at == current.length) {
        current = incoming.takeBytes();
        at = 0;
      }
      final n = min(piece, current.length - at);
      if (n == 0) return;
      receiving.add(Uint8List.sublistView(current, at, at + n));
      at += n;
    });
    sender.listen(incoming.add, onError: (Object _) => end(), onDone: end);
    receiving.listen(
      sender.add,
      onError: (Object _) => end(),
      onDone: () {
        pace.cancel();
        sender.close().then((_) {}, onError: (Object _) {});
      },
    );
  });
  return relay;
}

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
      security: testIdentity.serverContext(),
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

  test('files say that their sender can be asked for the rest, a text does '
      'not; asked, the sender answers', () async {
    final offers = <Offer>[];
    final asked = <String>[];
    await receiver.close();
    receiver = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: () => dest,
      token: () => 't0k',
      me: () => const Peer(id: 'mac1', name: 'Mac'),
      decide: (offer) {
        offers.add(offer);
        return true;
      },
      onRest: (from, request) {
        asked.add('${from.id} $request');
        return RestAnswer.busy;
      },
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: (_) {},
    );
    final client = clientOf('t0k');
    addTearDown(client.close);
    for (final kind in OfferKind.values) {
      await client.offer(base(), count: 1, bytes: 1, kind: kind, from: me);
    }
    expect([for (final o in offers) o.rest], [true, false]);
    const ask = RestAsk(from: me, to: 'mac1');
    expect(await client.rest(base(), 'r7', ask), RestAnswer.busy);
    expect(asked, ['p1 r7']);
    // Nobody there, or another device: no answer.
    expect(
      await client.rest(base(), 'r7', const RestAsk(from: me, to: 'mac2')),
      isNull,
    );
    final at = base();
    await receiver.close();
    expect(await client.rest(at, 'r7', ask), isNull);
  });

  test(
    'request, two files, done: byte-identical, same names and dates',
    () async {
      final random = Random(42);
      final client = clientOf('t0k');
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
        kind: OfferKind.files,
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

  test('a folder is sent file by file and arrives as it was: the same '
      'folders, the same files in them', () async {
    final trip = Directory('${src.path}/Trip')..createSync();
    File('${trip.path}/a.txt').writeAsBytesSync([1]);
    Directory('${trip.path}/day 1').createSync();
    File('${trip.path}/day 1/b.txt').writeAsBytesSync([2, 2]);
    // Hidden things stay behind.
    File('${trip.path}/.DS_Store').writeAsBytesSync([9]);
    Directory('${trip.path}/.git').createSync();
    File('${trip.path}/.git/config').writeAsBytesSync([9]);
    final alone = File('${src.path}/alone.txt')..writeAsBytesSync([3]);
    final picked = [...filesUnder(trip), PickedFile(alone)];
    expect(
      [for (final one in picked) (fileName(one.file), one.folder)],
      [('a.txt', 'Trip'), ('b.txt', 'Trip/day 1'), ('alone.txt', null)],
    );
    final client = clientOf('t0k');
    addTearDown(client.close);
    final runner = SendRunner(
      me: () => me,
      find: (_) async => null,
      offer: client.offer,
      check: client.check,
      done: client.done,
      upload: client.upload,
    );
    final folders = {for (final one in picked) one.file.path: one.folder};
    final result = await runner.run(
      [for (final one in picked) one.file],
      kind: OfferKind.files,
      target: SavedDevice(id: 'mac1', name: 'Mac', address: base()),
      folderOf: (file) => folders[file.path],
    );
    expect((result.end, result.sent, result.failed), (SendEnd.done, 3, 0));
    final arrived =
        dest
            .listSync(recursive: true)
            .whereType<File>()
            .map((f) => f.path.substring(dest.path.length + 1))
            .toList()
          ..sort();
    expect(arrived, ['Trip/a.txt', 'Trip/day 1/b.txt', 'alone.txt']);
    expect(File('${dest.path}/Trip/day 1/b.txt').readAsBytesSync(), [2, 2]);
  });

  test(
    'a folder that is partly there: the check finds what matches, the '
    'new files and another version go into the folder that is there, '
    'a copy gets a numbered name, and nothing that was there changes',
    () async {
      // On the receiving device: Trip with three files.
      Directory('${dest.path}/Trip/Day 1').createSync(recursive: true);
      File('${dest.path}/Trip/Coast.mov').writeAsBytesSync([1, 2, 3]);
      File('${dest.path}/Trip/Day 1/Beach.jpg').writeAsBytesSync([4, 4]);
      File('${dest.path}/Trip/Route.pdf').writeAsBytesSync([5, 5, 5]);
      // On this one: the same Coast and Beach, a Route with other contents
      // of the same size, and a new Guide.
      final trip = Directory('${src.path}/Trip')..createSync();
      Directory('${trip.path}/Day 1').createSync();
      File('${trip.path}/Coast.mov').writeAsBytesSync([1, 2, 3]);
      File('${trip.path}/Day 1/Beach.jpg').writeAsBytesSync([4, 4]);
      File('${trip.path}/Route.pdf').writeAsBytesSync([6, 6, 6]);
      File('${trip.path}/Guide.pdf').writeAsBytesSync([7]);
      final picked = filesUnder(trip);
      final names = [for (final one in picked) fileName(one.file)];
      final client = clientOf('t0k');
      addTearDown(client.close);
      final found = (await checkDevice(
        net: CheckNet(
          presence: client.presence,
          same: client.same,
          end: client.endCheck,
          pollEvery: const Duration(milliseconds: 5),
        ),
        base: base(),
        deviceId: 'mac1',
        sources: [
          for (final (i, one) in picked.indexed)
            CheckSource(
              i,
              one.file,
              names[i],
              one.file.lengthSync(),
              folder: one.folder,
            ),
        ],
        digests: SourceDigests(),
        cancelled: () => false,
      ))!;
      Finding of(String name) => found.findings[names.indexOf(name)]!.finding;
      expect(of('Coast.mov'), Finding.match);
      expect(of('Beach.jpg'), Finding.match);
      expect(of('Route.pdf'), Finding.different);
      expect(of('Guide.pdf'), Finding.fresh);
      expect(
        found.findings[names.indexOf('Coast.mov')]!.copyName,
        'Coast (2).mov',
      );

      // Confirmed: Beach is skipped, Coast goes once more as a copy.
      final going = [
        for (final one in picked)
          if (fileName(one.file) != 'Beach.jpg') one,
      ];
      final folders = {for (final one in going) one.file.path: one.folder};
      final saved = <String>[];
      final runner = SendRunner(
        me: () => me,
        find: (_) async => null,
        offer: client.offer,
        check: client.check,
        done: client.done,
        upload: client.upload,
      );
      final result = await runner.run(
        [for (final one in going) one.file],
        kind: OfferKind.files,
        target: SavedDevice(id: 'mac1', name: 'Mac', address: base()),
        folderOf: (file) => folders[file.path],
        plan: SendPlan(
          place: found.place!,
          skipped: 1,
          skippedBytes: 2,
          copies: {
            for (final (i, one) in going.indexed)
              if (fileName(one.file) == 'Coast.mov') i,
          },
        ),
        onSaved: (_, name) => saved.add(name),
      );
      expect((result.end, result.sent, result.failed), (SendEnd.done, 3, 0));
      final there =
          dest
              .listSync(recursive: true)
              .whereType<File>()
              .map((f) => f.path.substring(dest.path.length + 1))
              .toList()
            ..sort();
      expect(there, [
        'Trip/Coast (2).mov',
        'Trip/Coast.mov',
        'Trip/Day 1/Beach.jpg',
        'Trip/Guide.pdf',
        'Trip/Route (2).pdf',
        'Trip/Route.pdf',
      ]);
      expect(saved..sort(), [
        'Trip/Coast (2).mov',
        'Trip/Guide.pdf',
        'Trip/Route (2).pdf',
      ]);
      expect(File('${dest.path}/Trip/Route.pdf').readAsBytesSync(), [5, 5, 5]);
      expect(File('${dest.path}/Trip/Route (2).pdf').readAsBytesSync(), [
        6,
        6,
        6,
      ]);
      expect(File('${dest.path}/Trip/Coast.mov').readAsBytesSync(), [1, 2, 3]);
    },
  );

  test('a file that grew after it was offered is refused as one failed '
      'file, though its body takes longer to come than an answer may '
      'take, and the next file of the send arrives', () async {
    // Answers here have 250 ms; the grown file's body comes through the
    // relay at 1.6 MB/s, for more than half a second.
    await receiver.close();
    receiver = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: () => dest,
      token: () => 't0k',
      me: () => const Peer(id: 'mac1', name: 'Mac'),
      decide: (_) => true,
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: (_) {},
      idleTimeout: const Duration(milliseconds: 250),
    );
    final relay = await pacedRelay(receiver.port);
    addTearDown(relay.close);
    final grows = File('${src.path}/grows.bin')
      ..writeAsBytesSync(Uint8List(256 * 1024));
    final next = File('${src.path}/next.bin')
      ..writeAsBytesSync(List.filled(4096, 7));
    final client = clientOf('t0k');
    addTearDown(client.close);
    final runner = SendRunner(
      me: () => me,
      find: (_) async => null,
      offer:
          (
            base, {
            required count,
            required bytes,
            required kind,
            required from,
            to,
            files = const [],
            plan,
            timeout = const Duration(seconds: 5),
          }) async {
            final reply = await client.offer(
              base,
              count: count,
              bytes: bytes,
              kind: kind,
              from: from,
              to: to,
              files: files,
              timeout: timeout,
            );
            // Still being written when it was offered, as a recording.
            grows.writeAsBytesSync(Uint8List(1024 * 1024));
            return reply;
          },
      check: client.check,
      done: client.done,
      upload: client.upload,
    );
    final result = await runner.run(
      [grows, next],
      kind: OfferKind.files,
      target: SavedDevice(
        id: 'mac1',
        name: 'Mac',
        address: Uri.parse('http://127.0.0.1:${relay.port}'),
      ),
    );
    expect(result.end, SendEnd.done);
    expect(result.failed, 1);
    expect(result.sent, 1);
    expect(
      File('${dest.path}/next.bin').readAsBytesSync(),
      next.readAsBytesSync(),
    );
    expect(File('${dest.path}/grows.bin').existsSync(), isFalse);
  });

  test('a big file goes through TLS whole, and memory stays flat: each side '
      'waits for the other, and neither holds the file', () async {
    const mb = 1024 * 1024;
    const size = 128 * mb;
    // Every megabyte differs from the others, so that a piece lost, sent
    // twice or out of its place changes the hash.
    final random = Random(7);
    final block = Uint8List.fromList(
      List.generate(mb, (_) => random.nextInt(256)),
    );
    final file = File('${src.path}/film.bin');
    final out = file.openSync(mode: FileMode.write);
    for (var i = 0; i < size ~/ mb; i++) {
      block.buffer.asByteData().setUint32(0, i);
      out.writeFromSync(block);
    }
    out.closeSync();
    final client = clientOf('t0k');
    addTearDown(client.close);
    final reply = await client.offer(
      base(),
      count: 1,
      bytes: size,
      kind: OfferKind.files,
      from: me,
    );
    expect(reply!.state, OfferState.accepted);
    // The app's own client for the circle, which [PeerClient] is made of.
    // PeerClient hands a file over piece by piece and waits for each, which
    // would keep the file out of memory whatever the sockets did: here the
    // whole file is handed over at once, and only the sockets' own waiting
    // can keep it out.
    final http = circleClient(testIdentity);
    addTearDown(() => http.close(force: true));
    final request = await http.openUrl(
      'PUT',
      Uri.parse('https://127.0.0.1:${receiver.port}/$kUploadSegment/film.bin'),
    );
    request.headers
      ..set(HttpHeaders.authorizationHeader, 'Bearer t0k')
      ..set(kOfferHeader, reply.id!);
    request.contentLength = size;

    final before = ProcessInfo.currentRss;
    var peak = before;
    final watch = Stopwatch()..start();
    final sampling = Timer.periodic(const Duration(milliseconds: 10), (_) {
      final now = ProcessInfo.currentRss;
      if (now > peak) peak = now;
    });
    await request.addStream(file.openRead());
    final response = await request.close();
    final answer = await utf8.decodeStream(response);
    sampling.cancel();
    final took = watch.elapsed;

    expect((response.statusCode, answer), (200, kSavedBody));
    final arrived = File('${dest.path}/film.bin');
    expect(arrived.lengthSync(), size);
    expect(
      await sha256.bind(arrived.openRead()).first,
      await sha256.bind(file.openRead()).first,
    );
    expect(
      peak - before,
      lessThan(32 * mb),
      reason:
          'memory grew by ${(peak - before) ~/ mb} MB in ${took.inMilliseconds} ms',
    );
  });

  test('wrong token → no usable answer, nothing written', () async {
    final client = clientOf('wrong');
    addTearDown(client.close);
    expect(
      await client.offer(
        base(),
        count: 1,
        bytes: 10,
        kind: OfferKind.files,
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
      final client = clientOf('t0k');
      addTearDown(client.close);
      final reply = await client.offer(
        base(),
        count: 1,
        bytes: 10,
        kind: OfferKind.files,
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
    final client = clientOf('t0k');
    addTearDown(client.close);
    final reply = await client.offer(
      base(),
      count: 1,
      bytes: 10,
      kind: OfferKind.files,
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
    final client = clientOf('t0k');
    addTearDown(client.close);
    expect(
      (await client.offer(
        base(),
        count: 1,
        bytes: 10,
        kind: OfferKind.files,
        from: me,
      ))!.state,
      OfferState.unavailable,
    );
  });

  group('the whole sending side against the real receiver', () {
    late AppController app;

    /// This device's sending side, with [target] chosen; the search finds
    /// nothing, so the device is tried where it answered last ([at]).
    /// Without [waitFor] a device that does not answer is given up at
    /// once.
    Future<SendController> sender({
      String target = 'mac1',
      Uri? at,
      Duration waitFor = Duration.zero,
    }) async {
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
        SavedDevice(id: target, name: 'Mac', address: at ?? base()),
      );
      final client = clientOf('t0k');
      final send = SendController(
        app: app,
        browse: () => const Stream.empty(),
        runner: SendRunner(
          me: () => app.settings.me,
          find: (_) async => null,
          offer: client.offer,
          check: client.check,
          done: client.done,
          upload: client.upload,
        ),
        tempDir: Directory('${tmp.path}/temp')..createSync(),
        progressEvery: Duration.zero,
        waitFor: waitFor,
        retryEvery: const Duration(milliseconds: 20),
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

    test(
      'two files whose names differ only in capital letters, from two '
      'folders, in one send: both arrive, each with its own content',
      () async {
        final a = Directory('${src.path}/a')..createSync();
        final b = Directory('${src.path}/b')..createSync();
        final upper = File('${a.path}/Photo.bin')
          ..writeAsBytesSync(List.filled(3 * 1024 * 1024, 1));
        final lower = File('${b.path}/photo.bin')
          ..writeAsBytesSync(List.filled(3 * 1024 * 1024, 2));
        final rows = <int, String>{};
        receiver.events.listen((event) {
          if (event case FileSaved(:final row, :final name)) rows[row] = name;
        });

        final send = await sender();
        await send.sendFiles([PickedFile(upper), PickedFile(lower)]);

        expect(send.lastSent!.$1, 'Sent 2 to Mac.');
        expect(names(dest), hasLength(2));
        expect(File('${dest.path}/${rows[0]}').readAsBytesSync().toSet(), {
          1,
        }, reason: 'the first file of the list');
        expect(File('${dest.path}/${rows[1]}').readAsBytesSync().toSet(), {
          2,
        }, reason: 'the second file of the list');
      },
    );

    test('seven files, three at a time: all arrive whole, the receiver '
        'knows the list, and two of one name both arrive', () async {
      final random = Random(7);
      final asked = <Offer>[];
      answer = (offer) {
        asked.add(offer);
        return true;
      };
      var arriving = 0;
      var most = 0;
      final rows = <int, String>{};
      receiver.events.listen((event) {
        switch (event) {
          case FileArriving(:final received) when received == 0:
            arriving++;
            if (arriving > most) most = arriving;
          case FileSaved(:final row, :final name):
            arriving--;
            rows[row] = name;
          case FileDropped():
            arriving--;
          default:
        }
      });
      final other = Directory('${src.path}/other')..createSync();
      final picked = <PickedFile>[];
      final sent = <List<int>>[];
      for (var i = 0; i < 7; i++) {
        // The last one has the name of the first, from another folder.
        final file = i == 6
            ? File('${other.path}/file-0.bin')
            : File('${src.path}/file-$i.bin');
        final bytes = List<int>.generate(
          (i + 1) * 60 * 1024,
          (_) => random.nextInt(256),
        );
        file.writeAsBytesSync(bytes);
        picked.add(PickedFile(file));
        sent.add(bytes);
      }

      final send = await sender();
      await send.sendFiles(picked);

      expect(send.lastSent!.$1, 'Sent 7 to Mac.');
      expect(
        [for (final f in asked.single.files) f.name],
        [for (var i = 0; i < 6; i++) 'file-$i.bin', 'file-0.bin'],
      );
      expect(asked.single.files.last.bytes, 7 * 60 * 1024);
      expect(names(dest), [
        'file-0 (2).bin',
        for (var i = 0; i < 6; i++) 'file-$i.bin',
      ]);
      // Each file is whole, under the name its row was saved with.
      expect(rows.keys.toList()..sort(), [0, 1, 2, 3, 4, 5, 6]);
      for (var i = 0; i < 7; i++) {
        expect(
          File('${dest.path}/${rows[i]}').readAsBytesSync(),
          sent[i],
          reason: 'file $i',
        );
      }
      expect(most, kUploadsAtOnce);
    });

    test('sent files arrive under free names; nothing is replaced', () async {
      dest.createSync();
      File('${dest.path}/a.txt').writeAsStringSync('already here');
      final send = await sender();
      await send.sendFiles([
        PickedFile(File('${src.path}/a.txt')..writeAsStringSync('new a')),
        PickedFile(File('${src.path}/b.pdf')..writeAsStringSync('b')),
      ]);
      expect(send.lastSent!.$1, 'Sent 2 to Mac.');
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
      expect(send.lastSent!.$1, 'Text sent to Mac.');
      await eventually(() => texts.isNotEmpty);
      expect(texts.single.text, 'Buy milk\nПривет 📱');
      expect(texts.single.from.name, 'Xiaomi 11T Pro');
      expect(texts.single.name, endsWith('.txt'));
      expect(names(dest), isEmpty);
    });

    group('a big file', () {
      const mb = 1024 * 1024;

      PickedFile big(String name, int bytes) {
        final file = File('${src.path}/$name');
        final raf = file.openSync(mode: FileMode.write);
        raf.truncateSync(bytes);
        raf.closeSync();
        return PickedFile(file);
      }

      PickedFile small(String name) =>
          PickedFile(File('${src.path}/$name')..writeAsStringSync('small'));

      test('both devices see it grow, to the same end, and it arrives '
          'whole', () async {
        const size = 48 * mb;
        final send = await sender();
        final out = <int>[];
        send.addListener(() {
          final p = send.progress;
          if (p != null) out.add(p.done);
        });
        final arriving = <Arriving>[];
        receiver.events
            .where((e) => e is Arriving)
            .listen((e) => arriving.add(e as Arriving));

        await send.sendFiles([big('film.bin', size)]);

        expect(send.lastSent!.$1, 'Sent 1 to Mac.');
        expect(File('${dest.path}/film.bin').lengthSync(), size);
        expect(out.first, 0);
        expect(out.last, size);
        expect(out.length, greaterThan(3));
        await eventually(() => arriving.isNotEmpty);
        expect(arriving.first.received, 0);
        expect(arriving.last.bytes, size);
        expect(send.progress, isNull);
      });

      test('Cancel on the sending device in the middle: the half file is '
          'gone from the receiver, the file before it stays', () async {
        final send = await sender();
        final batches = <BatchFinished>[];
        receiver.events
            .where((e) => e is BatchFinished)
            .listen((e) => batches.add(e as BatchFinished));
        send.addListener(() {
          if ((send.progress?.done ?? 0) > 8 * mb) send.cancel();
        });

        await send.sendFiles([small('a.txt'), big('film.bin', 256 * mb)]);

        expect(send.lastSent!.$1, 'Cancelled. Sent 1 of 2.');
        expect(send.lastSentOk, isFalse);
        await eventually(() => batches.isNotEmpty);
        expect(batches.single.names, ['a.txt']);
        await eventually(() => names(dest).length == 1);
        expect(names(dest), ['a.txt']);
      });

      test(
        'Reset encryption on the sending device in the middle: the film stops '
        'at once, and the half file is gone from the receiver',
        () async {
          final send = await sender();
          await app.startFirstDevice();
          final batches = <BatchFinished>[];
          receiver.events
              .where((e) => e is BatchFinished)
              .listen((e) => batches.add(e as BatchFinished));
          var started = false;
          send.addListener(() {
            if (!started && (send.progress?.done ?? 0) > 8 * mb) {
              started = true;
              unawaited(app.startOver());
            }
          });

          await send.sendFiles([small('a.txt'), big('film.bin', 256 * mb)]);

          expect(started, isTrue);
          expect(
            send.lastSent!.$1,
            'Stopped: this device has a new key. Sent 1 of 2.',
          );
          await eventually(() => batches.isNotEmpty);
          expect(batches.single.names, ['a.txt']);
          await eventually(() => names(dest).length == 1);
          expect(names(dest), ['a.txt']);
        },
      );

      test(
        'Cancel on the receiving device in the middle: the half file is '
        'gone there, and the sending device says where it was stopped',
        () async {
          final send = await sender();
          var stopped = false;
          receiver.events.where((e) => e is Arriving).listen((e) {
            if (!stopped && (e as Arriving).received > 8 * mb) {
              stopped = true;
              receiver.cancel();
            }
          });

          await send.sendFiles([small('a.txt'), big('film.bin', 256 * mb)]);

          expect(stopped, isTrue);
          expect(send.lastSent!.$1, 'Stopped on Mac. Sent 1 of 2.');
          expect(send.lastSentOk, isFalse);
          await eventually(() => names(dest).length == 1);
          expect(names(dest), ['a.txt']);
        },
      );

      test('Cancel on the receiving device between two files: the next '
          'film is not pushed for nothing', () async {
        final send = await sender();
        // The stop lands when the first file is saved, before the second
        // one starts.
        receiver.events.where((e) => e is FileSaved).first.then((_) {
          receiver.cancel();
        });
        var most = 0;
        send.addListener(() {
          final done = send.progress?.done ?? 0;
          if (done > most) most = done;
        });

        await send.sendFiles([
          small('a.txt'),
          big('film.bin', 256 * mb),
          big('film2.bin', 256 * mb),
        ]);

        expect(send.lastSent!.$1, 'Stopped on Mac. Sent 1 of 3.');
        // Not the film: at most what was on its way when the answer came.
        expect(most, lessThan(64 * mb));
        await eventually(() => names(dest).length == 1);
        expect(names(dest), ['a.txt']);
      });

      test('Cancel while the other device is still asking its user: the '
          'question there is taken back', () async {
        final asked = Completer<bool>();
        answer = (_) => asked.future;
        final send = await sender();
        final sending = send.sendFiles([big('film.bin', mb)]);
        // Mac's row: under way, asked about there.
        await eventually(
          () => send.active?.devices.single.step == SendStage.asking,
        );

        send.cancel();
        await sending;

        expect(send.lastSent!.$1, 'Cancelled. Nothing was sent.');
        asked.complete(true);
        await pumpEventQueue();
        expect(names(dest), isEmpty);
      });
    });

    test('a device that is not running is waited for: the file goes, once, '
        'when it starts', () async {
      // Where the device answered last, with nothing listening there now.
      final port = receiver.port;
      await receiver.close();
      final send = await sender(
        at: Uri.parse('http://127.0.0.1:$port'),
        waitFor: const Duration(minutes: 1),
      );
      final sending = send.sendFiles([
        PickedFile(File('${src.path}/a.txt')..writeAsStringSync('waited')),
      ]);
      await eventually(() => send.waiting != null);
      // A few tries go by with nobody there.
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(send.waiting!.targets, ['Mac']);
      expect(send.running, isFalse);
      expect(names(dest), isEmpty);

      receiver = await Receiver.start(
        security: testIdentity.serverContext(),
        folder: () => dest,
        token: () => 't0k',
        me: () => const Peer(id: 'mac1', name: 'Mac'),
        decide: (o) => answer(o),
        port: port,
        address: InternetAddress.loopbackIPv4,
        log: (_) {},
      );
      await sending.timeout(const Duration(seconds: 10));
      expect(send.lastSent!.$1, 'Sent 1 to Mac.');
      expect(send.waiting, isNull);
      expect(names(dest), ['a.txt']);
      expect(File('${dest.path}/a.txt').readAsStringSync(), 'waited');
    });

    test('a device that is busy with another sender is waited for: the '
        'file goes when it is free', () async {
      // Another device's request is open there: its user has not answered.
      final user = Completer<bool>();
      var asked = 0;
      answer = (_) => asked++ == 0 ? user.future : true;
      final other = clientOf('t0k');
      addTearDown(other.close);
      final theirs = await other.offer(
        base(),
        count: 1,
        bytes: 10,
        kind: OfferKind.files,
        from: const Peer(id: 'x9', name: 'Tablet'),
      );
      expect(theirs!.state, OfferState.asking);

      final send = await sender(waitFor: const Duration(minutes: 1));
      final sending = send.sendFiles([
        PickedFile(File('${src.path}/a.txt')..writeAsStringSync('waited')),
      ]);
      await eventually(() => send.waiting != null);
      expect(send.waiting!.busy, ['Mac']);
      expect(homePanelsOf(app, send).single.meta, startsWith('Busy · '));
      expect(send.running, isFalse);
      expect(names(dest), isEmpty);

      // The other device gives up; the receiver is free again.
      await other.done(base(), theirs.id!);
      user.complete(false);
      await sending.timeout(const Duration(seconds: 10));
      expect(send.lastSent!.$1, 'Sent 1 to Mac.');
      expect(names(dest), ['a.txt']);
      expect(File('${dest.path}/a.txt').readAsStringSync(), 'waited');
    });

    test('another device answers at the remembered address → not found, '
        'nothing written', () async {
      final send = await sender(target: 'someoneelse');
      await send.sendFiles([
        PickedFile(
          File('${src.path}/Screenshot_1.jpg')..writeAsStringSync('x'),
        ),
      ]);
      expect(send.lastSent!.$1, startsWith('Mac wasn’t found.'));
      expect(names(dest), isEmpty);
    });
  });

  group('a network that carries no announcements: a computer on a cable, '
      'a phone on Wi-Fi', () {
    /// One device: the whole app with its real receiver, on this machine,
    /// with [key] in its settings (the test circle's unless told), and
    /// [code] if it had one with version 1.
    Future<AppController> appNamed(
      String name, {
      CircleKey? key,
      String? code,
    }) async {
      final home = Directory('${tmp.path}/$name')..createSync();
      final store = SettingsStore(
        File('${home.path}/settings.json'),
        defaultFolder: '${home.path}/received',
        defaultName: () async => name,
      );
      await store.save(
        Settings(
          folder: '${home.path}/received',
          key: (key ?? testKey).encode(),
          code: code ?? '',
          codeChosen: code != null,
        ),
      );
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

    /// The sending side of [app] as the real app wires it, on a network
    /// where [other] can be asked directly and what is announced is
    /// [announced] (nothing, unless told).
    SendController senderOf(
      AppController app,
      AppController other, {
      Stream<FoundDevice> Function({required String tag, String? oldTag})?
      announced,
    }) {
      final search = Search(
        tag: () => app.tag,
        oldTag: () => app.oldTag,
        identity: () => app.identity,
        announced:
            announced ?? ({required tag, oldTag}) => const Stream.empty(),
        direct: DirectSearch(
          tag: () => app.tag,
          identity: () => app.identity,
          where: () async => [InternetAddress.loopbackIPv4],
          port: other.listeningPort!,
          sendAfter: Duration.zero,
        ),
      );
      final client = PeerClient(access: () => app.access);
      final send = SendController(
        app: app,
        browse: search.all,
        runner: SendRunner(
          me: () => app.settings.me,
          find: search.find,
          offer: client.offer,
          check: client.check,
          done: client.done,
          upload: client.upload,
        ),
        tempDir: Directory('${tmp.path}/temp')..createSync(),
        progressEvery: Duration.zero,
        waitFor: Duration.zero,
        searchFor: const Duration(milliseconds: 500),
      );
      addTearDown(() {
        send.dispose();
        client.close();
      });
      return send;
    }

    test('the computer is listed on the phone, and known there from then '
        'on; ticked, a file sent to it arrives, and the computer knows the '
        'phone from that', () async {
      final computer = await appNamed('Office PC');
      final phone = await appNamed('Pixel 8');
      final send = senderOf(phone, computer);

      await send.search();

      expect(send.devices.map((d) => d.peer.name), ['Office PC']);
      // Found alone, it is still the user who ticks it.
      expect(send.target, isNull);
      expect(phone.knownDevices.keys, [computer.settings.id]);
      expect(computer.knownDevices, isEmpty);
      await send.toggle(computer.settings.id);
      expect(send.target!.id, computer.settings.id);
      expect(
        send.target!.address,
        Uri.parse('https://127.0.0.1:${computer.listeningPort}'),
      );

      await send.sendFiles([
        PickedFile(File('${src.path}/note.txt')..writeAsStringSync('by cable')),
      ]);
      expect(send.lastSent!.$1, 'Sent 1 to Office PC.');
      expect(
        File('${computer.settings.folder}/note.txt').readAsStringSync(),
        'by cable',
      );
      await eventually(() => computer.knownDevices.isNotEmpty);
      expect(computer.knownDevices.values.single.name, 'Pixel 8');
      expect(computer.knownDevices.keys, [phone.settings.id]);
    });

    test('and the phone on the computer', () async {
      final computer = await appNamed('Office PC');
      final phone = await appNamed('Pixel 8');
      final send = senderOf(computer, phone);

      await send.search();

      expect(send.devices.map((d) => d.peer.name), ['Pixel 8']);
    });

    test('a device of another circle stays out of the list', () async {
      final computer = await appNamed('Office PC');
      final neighbour = await appNamed('Somebody’s Phone', key: otherKey);
      final send = senderOf(neighbour, computer);

      await send.search();

      expect(send.devices, isEmpty);
      expect(send.target, isNull);
    });

    group('a device of one\'s own that still has version 1', () {
      /// What a version 1 device with [code] announces, as the search
      /// that is asked for [tag] and [oldTag] sees it.
      Stream<FoundDevice> Function({required String tag, String? oldTag})
      oldMac(String code) =>
          ({required tag, oldTag}) => Stream.fromIterable([
            ?foundFrom(
              name: 'c0ffee0000000009',
              attributes: {'name': 'Old%20Mac', 'code': codeTag('t0k', code)},
              hostAddresses: ['192.168.1.50'],
              port: kPort,
              tag: tag,
              oldTag: oldTag,
            ),
          ]);

      test('is listed as outdated by the old code\'s tag, beside the devices '
          'of the circle', () async {
        final computer = await appNamed('Office PC');
        final phone = await appNamed('Pixel 8', code: '483920');
        final send = senderOf(phone, computer, announced: oldMac('483920'));

        await send.search();

        expect(
          [for (final d in send.devices) (d.peer.name, d.outdated)],
          [('Office PC', false), ('Old Mac', true)],
        );
      });

      test('is not found by a device that never chose a code', () async {
        final computer = await appNamed('Office PC');
        final phone = await appNamed('Pixel 8');
        final send = senderOf(phone, computer, announced: oldMac('483920'));

        await send.search();

        expect([for (final d in send.devices) d.peer.name], ['Office PC']);
      });
    });
  });
}
