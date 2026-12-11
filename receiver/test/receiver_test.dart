import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late Directory tmp;
  late Directory dest;
  late Receiver receiver;
  late FutureOr<bool> Function(Offer offer) answer;
  late List<Offer> asked;
  late List<ReceiverEvent> events;
  late Wire wire;
  String? openId;

  Future<Receiver> startWith(
    Directory Function() folder, {
    InternetAddress? address,
    bool? windowsNames,
    int port = 0,
  }) async {
    final r = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: folder,
      windowsNames: windowsNames,
      token: () => 't0k',
      me: () => const Peer(id: 'mac1', name: 'Mac'),
      decide: (o) {
        asked.add(o);
        return answer(o);
      },
      port: port,
      address: address,
      log: (_) {},
    );
    addTearDown(r.close);
    return r;
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('receiver_test');
    dest = Directory('${tmp.path}/phone-screenshots');
    answer = (_) => true;
    asked = [];
    events = [];
    openId = null;
    receiver = await startWith(
      () => dest,
      address: InternetAddress.loopbackIPv4,
    );
    receiver.events.listen(events.add);
    wire = Wire(receiver.port);
  });

  tearDown(() async {
    await receiver.close();
    tmp.deleteSync(recursive: true);
  });

  File destFile(String name) => File('${dest.path}/$name');

  /// Uploads inside one roomy accepted request per test, unless [offerId]
  /// says otherwise ('' sends no x-offer header).
  Future<(int, String)> put(
    String rawPath,
    List<int> body, {
    String? offerId,
    String? token = 't0k',
    int? takenAt,
    bool chunked = false,
    String method = 'PUT',
  }) async {
    final id =
        offerId ??
        (openId ??=
            (await wire.offer(100, 10 * 1000 * 1000)).$2!['id'] as String);
    return wire.send(
      method,
      rawPath,
      body,
      token: token,
      takenAt: takenAt,
      chunked: chunked,
      offerId: id,
    );
  }

  group('names Windows cannot store', () {
    test('here they are kept as they come', () async {
      expect(await put('/upload/a%3Ab%3F.txt', [1]), (200, 'saved'));
      expect(destFile('a:b?.txt').readAsBytesSync(), [1]);
    });

    test('on Windows the file is saved under a changed name, and a second '
        'one beside it', () async {
      final windows = await startWith(
        () => dest,
        address: InternetAddress.loopbackIPv4,
        windowsNames: true,
      );
      final seen = <ReceiverEvent>[];
      windows.events.listen(seen.add);
      final to = Wire(windows.port);
      final id = (await to.offer(2, 100)).$2!['id'] as String;

      expect(await to.send('PUT', '/upload/a%3Ab%3F.txt', [1], offerId: id), (
        200,
        'saved',
      ));
      expect(await to.send('PUT', '/upload/a%3Fb%3A.txt', [2], offerId: id), (
        200,
        'saved',
      ));
      await to.done(id);

      expect(destFile('a_b_.txt').readAsBytesSync(), [1]);
      expect(destFile('a_b_ (2).txt').readAsBytesSync(), [2]);
      expect(destFile('a:b?.txt').existsSync(), isFalse);
      await eventually(() => seen.whereType<BatchFinished>().isNotEmpty);
      expect(seen.whereType<FileSaved>().map((e) => e.name), [
        'a_b_.txt',
        'a_b_ (2).txt',
      ]);
      expect(seen.whereType<BatchFinished>().single.names, [
        'a_b_.txt',
        'a_b_ (2).txt',
      ]);
    });
  });

  group('requests', () {
    test('decide returns true → accepted with an id', () async {
      final (status, json) = await wire.offer(3, 4200000);
      expect(status, 200);
      expect(json!['state'], 'accepted');
      expect(json['id'], matches(RegExp(r'^[0-9a-f]{16}$')));
      expect(asked.single.count, 3);
      expect(asked.single.bytes, 4200000);
      expect(asked.single.id, json['id']);
      expect((await wire.check(json['id'] as String)).$2!['state'], 'accepted');
    });

    test(
      'decide returns a Future → asking, then accepted once it completes',
      () async {
        final user = Completer<bool>();
        answer = (_) => user.future;
        final (_, json) = await wire.offer(1, 10);
        final id = json!['id'] as String;
        expect(json['state'], 'asking');
        expect((await wire.check(id)).$2!['state'], 'asking');
        user.complete(true);
        await pumpEventQueue();
        expect((await wire.check(id)).$2!['state'], 'accepted');
        expect((await put('/upload/a.jpg', [1], offerId: id)).$1, 200);
      },
    );

    test('decide completes with false → declined', () async {
      final user = Completer<bool>();
      answer = (_) => user.future;
      final id = (await wire.offer(1, 10)).$2!['id'] as String;
      user.complete(false);
      await pumpEventQueue();
      expect((await wire.check(id)).$2!['state'], 'declined');
    });

    test('decide returns false → declined at once', () async {
      answer = (_) => false;
      final (status, json) = await wire.offer(1, 10);
      expect(status, 200);
      expect(json!['state'], 'declined');
    });

    test('a decide that throws counts as decline', () async {
      answer = (_) => throw StateError('boom');
      expect((await wire.offer(1, 10)).$2!['state'], 'declined');
    });

    test('unknown request id → gone', () async {
      final (status, json) = await wire.check('0123456789abcdef');
      expect(status, 200);
      expect(json!['state'], 'gone');
    });

    test('done ends a request: state gone, later upload gets 409', () async {
      final id = (await wire.offer(2, 100)).$2!['id'] as String;
      final (status, json) = await wire.done(id);
      expect(status, 200);
      expect(json!['state'], 'gone');
      expect((await wire.check(id)).$2!['state'], 'gone');
      expect(await put('/upload/a.jpg', [1], offerId: id), (409, 'no offer'));
      expect(destFile('a.jpg').existsSync(), isFalse);
    });

    test('done on a request still asking → an OfferWithdrawn event', () async {
      answer = (_) => Completer<bool>().future;
      final id = (await wire.offer(1, 10)).$2!['id'] as String;
      await wire.done(id);
      await pumpEventQueue();
      expect(events.whereType<OfferWithdrawn>().single.id, id);
      expect(events.whereType<BatchFinished>(), isEmpty);
    });

    test('upload without an accepted request → 409, nothing written', () async {
      // No header, an unknown id.
      expect(await put('/upload/a.jpg', [1], offerId: ''), (409, 'no offer'));
      expect(await put('/upload/a.jpg', [1], offerId: 'ffffffffffffffff'), (
        409,
        'no offer',
      ));
      // Still asking.
      final user = Completer<bool>();
      answer = (_) => user.future;
      final asking = (await wire.offer(1, 10)).$2!['id'] as String;
      expect(await put('/upload/a.jpg', [1], offerId: asking), (
        409,
        'no offer',
      ));
      // Declined.
      user.complete(false);
      await pumpEventQueue();
      expect(await put('/upload/a.jpg', [1], offerId: asking), (
        409,
        'no offer',
      ));
      expect(dest.listSync(), isEmpty);
    });

    test('more files than the request\'s count → 409', () async {
      final id = (await wire.offer(1, 100)).$2!['id'] as String;
      expect((await put('/upload/a.jpg', [1], offerId: id)).$1, 200);
      expect(await put('/upload/b.jpg', [1], offerId: id), (409, 'no offer'));
      expect(destFile('b.jpg').existsSync(), isFalse);
    });

    test('more bytes than the request\'s bytes → 409', () async {
      final id = (await wire.offer(2, 5)).$2!['id'] as String;
      expect((await put('/upload/a.jpg', [1, 2, 3], offerId: id)).$1, 200);
      expect(await put('/upload/b.jpg', [1, 2, 3], offerId: id), (
        409,
        'no offer',
      ));
      expect(destFile('b.jpg').existsSync(), isFalse);
    });

    test('a second request ends the first', () async {
      answer = (_) => Completer<bool>().future;
      final first = (await wire.offer(1, 10)).$2!['id'] as String;
      final second = (await wire.offer(1, 10)).$2!['id'] as String;
      expect(second, isNot(first));
      expect((await wire.check(first)).$2!['state'], 'gone');
      expect((await wire.check(second)).$2!['state'], 'asking');
      expect(events.whereType<OfferWithdrawn>().single.id, first);
    });

    test(
      'a second request closes an accepted first one as a finished batch',
      () async {
        final first = (await wire.offer(2, 100)).$2!['id'] as String;
        await put('/upload/a.jpg', [1], offerId: first);
        await wire.offer(1, 10);
        expect(events.whereType<BatchFinished>().single.names, ['a.jpg']);
        expect(await put('/upload/b.jpg', [1], offerId: first), (
          409,
          'no offer',
        ));
      },
    );

    test('unusable folder → unavailable, a FolderUnusable event, decide not called', () async {
      File('${tmp.path}/file.txt').writeAsStringSync('in the way');
      final bad = Directory('${tmp.path}/file.txt/sub');
      final r = await startWith(
        () => bad,
        address: InternetAddress.loopbackIPv4,
      );
      final seen = <ReceiverEvent>[];
      r.events.listen(seen.add);
      final (status, json) = await Wire(r.port).offer(1, 10);
      expect(status, 200);
      expect(json!['state'], 'unavailable');
      expect(json.containsKey('id'), isFalse);
      expect(seen.whereType<FolderUnusable>().single.folder.path, bad.path);
      expect(asked, isEmpty);
    });

    test('a request keeps its folder when the setting changes', () async {
      final a = Directory('${tmp.path}/a');
      final b = Directory('${tmp.path}/b');
      var current = a;
      final r = await startWith(
        () => current,
        address: InternetAddress.loopbackIPv4,
      );
      final w = Wire(r.port);
      final id = (await w.offer(1, 10)).$2!['id'] as String;
      current = b;
      expect((await w.send('PUT', '/upload/x.jpg', [1], offerId: id)).$1, 200);
      expect(File('${a.path}/x.jpg').existsSync(), isTrue);
      expect(File('${b.path}/x.jpg').existsSync(), isFalse);
      // The next request uses the new folder.
      await w.done(id);
      final next = (await w.offer(1, 10)).$2!['id'] as String;
      expect(
        (await w.send('PUT', '/upload/y.jpg', [1], offerId: next)).$1,
        200,
      );
      expect(File('${b.path}/y.jpg').existsSync(), isTrue);
    });

    test('requests without the token → 401', () async {
      expect((await wire.offer(1, 10, token: 'nope')).$1, 401);
      expect((await wire.offer(1, 10, token: null)).$1, 401);
      expect((await wire.check('0123456789abcdef', token: null)).$1, 401);
      expect((await wire.done('0123456789abcdef', token: 'nope')).$1, 401);
      expect(asked, isEmpty);
    });

    test('bad request body → 400', () async {
      for (final body in [
        'not json',
        '[]',
        '{"count":0,"bytes":10}',
        '{"count":1,"bytes":-1}',
        '{"count":"3","bytes":10}',
        '{"count":1}',
      ]) {
        expect(
          (await wire.send('POST', '/offer', utf8.encode(body))).$1,
          400,
          reason: body,
        );
      }
      expect(asked, isEmpty);
    });

    test(
      'events: FileSaved for each file, BatchFinished with the names on done',
      () async {
        final id = (await wire.offer(2, 100)).$2!['id'] as String;
        await put('/upload/a.jpg', [1], offerId: id);
        await put('/upload/b.jpg', [2], offerId: id);
        await wire.done(id);
        await pumpEventQueue();
        final saved = events.whereType<FileSaved>().toList();
        expect(
          [for (final e in saved) (e.index, e.count, e.name)],
          [(1, 2, 'a.jpg'), (2, 2, 'b.jpg')],
        );
        final batch = events.whereType<BatchFinished>().single;
        expect(batch.names, ['a.jpg', 'b.jpg']);
        expect(batch.folder.path, dest.path);
        expect(events.last, batch);
      },
    );

    test(
      'a request that saved nothing still finishes, with no names',
      () async {
        final id = (await wire.offer(1, 10)).$2!['id'] as String;
        await wire.done(id);
        await pumpEventQueue();
        expect(events.whereType<BatchFinished>().single.names, isEmpty);
      },
    );

    test('close ends the open request like done', () async {
      final id = (await wire.offer(2, 100)).$2!['id'] as String;
      await put('/upload/a.jpg', [1], offerId: id);
      await receiver.close();
      expect(events.whereType<BatchFinished>().single.names, ['a.jpg']);
    });
  });

  group('uploads', () {
    test('saves the file, sets its date, replies 200 saved', () async {
      final bytes = List<int>.generate(1000, (i) => i % 256);
      final res = await put('/upload/a.jpg', bytes, takenAt: 1700000000000);
      expect(res, (200, 'saved'));
      expect(destFile('a.jpg').readAsBytesSync(), bytes);
      expect(
        destFile('a.jpg').lastModifiedSync().millisecondsSinceEpoch,
        1700000000000,
      );
      expect(dest.listSync().length, 1);
    });

    test('creates the folder when a request arrives', () async {
      expect(dest.existsSync(), isFalse);
      await wire.offer(1, 10);
      expect(dest.existsSync(), isTrue);
      expect(dest.listSync(), isEmpty);
    });

    test('recreates a folder deleted after the request was accepted', () async {
      final id = (await wire.offer(1, 10)).$2!['id'] as String;
      dest.deleteSync(recursive: true);
      final res = await put('/upload/a.jpg', [1, 2, 3], offerId: id);
      expect(res, (200, 'saved'));
      expect(destFile('a.jpg').readAsBytesSync(), [1, 2, 3]);
    });

    test('never overwrites: a second file of the same name is saved as '
        'a (2).jpg, with its own date', () async {
      await put('/upload/a.jpg', [1, 2, 3], takenAt: 1700000000000);
      final res = await put('/upload/a.jpg', [4, 5], takenAt: 1700000100000);
      expect(res, (200, 'saved'));
      expect(destFile('a.jpg').readAsBytesSync(), [1, 2, 3]);
      expect(destFile('a (2).jpg').readAsBytesSync(), [4, 5]);
      expect(
        destFile('a.jpg').lastModifiedSync().millisecondsSinceEpoch,
        1700000000000,
      );
      expect(
        destFile('a (2).jpg').lastModifiedSync().millisecondsSinceEpoch,
        1700000100000,
      );
      expect(dest.listSync().length, 2);
    });

    test('saves without x-taken-at', () async {
      final res = await put('/upload/a.jpg', [1, 2, 3]);
      expect(res, (200, 'saved'));
      expect(destFile('a.jpg').existsSync(), isTrue);
    });

    test('wrong or missing token → 401, nothing written', () async {
      expect((await put('/upload/a.jpg', [1], token: 'nope')).$1, 401);
      expect((await put('/upload/a.jpg', [1], token: null)).$1, 401);
      expect(dest.listSync(), isEmpty);
    });

    test('unsafe name → 400', () async {
      expect((await put('/upload/.hidden.jpg', [1])).$1, 400);
      expect((await put('/upload/..%2Fevil.jpg', [1])).$1, 400);
      expect(File('${tmp.path}/evil.jpg').existsSync(), isFalse);
      expect(dest.listSync(), isEmpty);
    });

    test('other routes → 404', () async {
      expect((await put('/upload/a.jpg', [], method: 'GET')).$1, 404);
      expect((await put('/other/a.jpg', [1])).$1, 404);
      expect((await put('/upload/a/b.jpg', [1])).$1, 404);
      expect((await wire.send('GET', '/offer', [])).$1, 404);
      expect((await wire.send('PUT', '/offer/x/done', [])).$1, 404);
      expect((await wire.send('POST', '/offer/x/other', [])).$1, 404);
      expect(dest.listSync(), isEmpty);
    });

    test('no Content-Length → 411', () async {
      expect((await put('/upload/a.jpg', [1, 2], chunked: true)).$1, 411);
      expect(dest.listSync(), isEmpty);
    });

    test('connection dropped mid-file leaves nothing', () async {
      final id = (await wire.offer(1, 1000)).$2!['id'] as String;
      final socket = await SecureSocket.connect(
        InternetAddress.loopbackIPv4,
        receiver.port,
        onBadCertificate: (_) => true,
      );
      socket.write(
        'PUT /upload/cut.jpg HTTP/1.1\r\n'
        'Host: 127.0.0.1\r\n'
        'Authorization: Bearer t0k\r\n'
        'x-offer: $id\r\n'
        'Content-Length: 1000\r\n'
        '\r\n',
      );
      socket.add(List.filled(10, 7));
      await socket.flush();
      // Wait until the receiver is writing, so the cleanup is really exercised.
      await eventually(() => destFile('cut.jpg.screensync.part').existsSync());
      socket.destroy();
      await eventually(() => dest.listSync().isEmpty);
      expect(destFile('cut.jpg').existsSync(), isFalse);
    });

    test('a file that failed does not use up the request\'s count', () async {
      final id = (await wire.offer(1, 1000)).$2!['id'] as String;
      expect((await put('/upload/.hidden.jpg', [1], offerId: id)).$1, 400);
      expect((await put('/upload/a.jpg', [1], offerId: id)).$1, 200);
    });

    test(
      'removes only its own stale *.screensync.part files after start',
      () async {
        final other = Directory('${tmp.path}/other')..createSync();
        final stale = File('${other.path}/old.jpg.screensync.part')
          ..writeAsStringSync('half')
          ..setLastModifiedSync(
            DateTime.now().subtract(const Duration(hours: 1)),
          );
        File('${other.path}/download.part').writeAsStringSync('someone else');
        File('${other.path}/keep.jpg').writeAsStringSync('whole');
        await startWith(() => other, address: InternetAddress.loopbackIPv4);
        await eventually(() => !stale.existsSync());
        expect(
          File('${other.path}/download.part').readAsStringSync(),
          'someone else',
        );
        expect(File('${other.path}/keep.jpg').readAsStringSync(), 'whole');
      },
    );

    test('start does not wait for the look through the folder: one that is '
        'slow to open (macOS asking for permission) holds up neither '
        'listening nor a request', () async {
      final held = _HeldDirectory(Directory('${tmp.path}/held')..createSync());
      final stale = File('${held.path}/old.jpg.screensync.part')
        ..writeAsStringSync('half')
        ..setLastModifiedSync(
          DateTime.now().subtract(const Duration(hours: 1)),
        );
      final r = await startWith(
        () => held,
        address: InternetAddress.loopbackIPv4,
      ).timeout(const Duration(seconds: 2));
      final (status, json) = await Wire(r.port).offer(1, 5, kind: 'text');
      expect(status, 200);
      expect(json!['state'], 'accepted');
      expect(stale.existsSync(), isTrue);
      held.release();
      await eventually(() => !stale.existsSync());
    });

    test('a file that started arriving after start is not taken for a '
        'leftover', () async {
      final held = _HeldDirectory(Directory('${tmp.path}/held')..createSync());
      final stale = File('${held.path}/old.jpg.screensync.part')
        ..writeAsStringSync('half')
        ..setLastModifiedSync(
          DateTime.now().subtract(const Duration(hours: 1)),
        );
      await startWith(() => held, address: InternetAddress.loopbackIPv4);
      final arriving = File('${held.path}/new.jpg.screensync.part')
        ..writeAsStringSync('arriving');
      held.release();
      await eventually(() => !stale.existsSync());
      expect(arriving.existsSync(), isTrue);
    });

    test('listens on IPv4 and IPv6 by default', () async {
      // A port that is free on 127.0.0.1 too. Left to the system, a
      // listener on every address can be given the number that a
      // listener on 127.0.0.1 alone already has (the other test files
      // run at the same time and have such), and 127.0.0.1 then reaches
      // that one.
      final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final free = probe.port;
      await probe.close();
      final both = await startWith(() => dest, port: free);
      for (final host in ['127.0.0.1', '[::1]']) {
        final w = Wire(both.port, host: host);
        final id = (await w.offer(1, 10)).$2!['id'] as String;
        expect(
          (await w.send('PUT', '/upload/v.jpg', [1], offerId: id)).$1,
          200,
          reason: host,
        );
        await w.done(id);
      }
    });

    test('a malformed path gets 400 and the receiver keeps working', () async {
      expect(
        await wire.rawStatusLine('GET /upload/%FF HTTP/1.1\r\nHost: x\r\n\r\n'),
        'HTTP/1.1 400 Bad Request',
      );
      expect(await put('/upload/a.jpg', [1, 2, 3]), (200, 'saved'));
    });

    test(
      'two Authorization headers get 401 and the receiver keeps working',
      () async {
        expect(
          await wire.rawStatusLine(
            'PUT /upload/a.jpg HTTP/1.1\r\n'
            'Host: x\r\n'
            'Authorization: Bearer t0k\r\n'
            'Authorization: Bearer t0k\r\n'
            'Content-Length: 1\r\n'
            '\r\n'
            'x',
          ),
          'HTTP/1.1 401 Unauthorized',
        );
        expect(dest.existsSync() ? dest.listSync() : const [], isEmpty);
        expect(await put('/upload/a.jpg', [1, 2, 3]), (200, 'saved'));
      },
    );
  });
}

/// A folder whose contents can't be listed until [release]: what a folder
/// macOS is still asking the user about looks like to a program. Listing
/// it the blocking way is a mistake the test must notice.
class _HeldDirectory implements Directory {
  _HeldDirectory(this._real);

  final Directory _real;
  final _released = Completer<void>();

  void release() => _released.complete();

  @override
  String get path => _real.path;

  @override
  Uri get uri => _real.uri;

  @override
  bool existsSync() => _real.existsSync();

  @override
  Future<bool> exists() => _real.exists();

  @override
  void createSync({bool recursive = false}) =>
      _real.createSync(recursive: recursive);

  @override
  List<FileSystemEntity> listSync({
    bool recursive = false,
    bool followLinks = true,
  }) => throw StateError('the folder was listed in a way that blocks');

  @override
  Stream<FileSystemEntity> list({
    bool recursive = false,
    bool followLinks = true,
  }) async* {
    await _released.future;
    yield* _real.list(recursive: recursive, followLinks: followLinks);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
