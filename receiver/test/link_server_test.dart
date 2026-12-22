import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_protocol/seal.dart' show chachaHash;
import 'package:screensync_protocol/tls_socket.dart' show resetOnClose;
import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:test/test.dart';

import 'helpers.dart' show eventually;

const page = '<!DOCTYPE html><title>File Syncer</title>the page';
const policy = "default-src 'none'; script-src 'sha256-abc='";
const code = '418205';

/// What the page in somebody's browser does, in Dart.
class Browser {
  Browser(this.port, LinkKey link) : visit = LinkVisit(link);

  final int port;
  final LinkVisit visit;

  Future<({int status, HttpHeaders headers, Uint8List body})> ask(
    String method,
    String path, [
    List<int>? body,
  ]) async {
    final client = HttpClient();
    try {
      final request = await client.open(method, '127.0.0.1', port, path);
      if (body != null) {
        request.contentLength = body.length;
        request.add(body);
      }
      final response = await request.close();
      final bytes = BytesBuilder();
      await response.forEach(bytes.add);
      return (
        status: response.statusCode,
        headers: response.headers,
        body: bytes.toBytes(),
      );
    } finally {
      client.close(force: true);
    }
  }

  /// [words] for one door of the device, the code's unless told.
  Uint8List sealed(
    Map<String, Object?> words, {
    String to = kLinkOpenSegment,
  }) => visit.ask(to, words);

  /// Gives [code]; what the answer says, or only its status.
  Future<({int status, Map<String, Object?>? words})> open(String code) async {
    final ask = sealed({'code': code});
    final answer = await this.ask('POST', '/open', ask);
    return (status: answer.status, words: visit.answer(ask, answer.body));
  }

  /// The pass that the right code gives.
  Future<String> pass() async => (await open(code)).words!['pass']! as String;

  Uint8List askForFile(String pass, int place, {int piece = 0}) => sealed({
    'pass': pass,
    'file': place,
    'piece': piece,
  }, to: kLinkFileSegment);

  /// The file at [place] of [bytes] bytes, from its piece [piece] on;
  /// throws when it does not come whole.
  Future<Uint8List> file(
    String pass,
    int place, {
    required int bytes,
    int piece = 0,
  }) async {
    final answer = await ask(
      'POST',
      '/file',
      askForFile(pass, place, piece: piece),
    );
    if (answer.status != 200) throw HttpException('status ${answer.status}');
    expect(
      answer.headers.contentLength,
      linkStreamLength(bytes, from: piece),
      reason: 'the length that is announced',
    );
    return unlocked(pass, place, answer.body, bytes: bytes, piece: piece);
  }

  static Uint8List unlocked(
    String pass,
    int place,
    Uint8List stream, {
    required int bytes,
    int piece = 0,
  }) {
    final key = base64Url.decode(base64Url.normalize(pass));
    final nonce = Uint8List(kSealNonce)..setRange(0, 16, stream);
    final out = BytesBuilder();
    var at = kLinkSalt;
    for (var n = piece; n < linkPieces(bytes); n++) {
      final last = n == linkPieces(bytes) - 1;
      final length = last ? bytes - n * kLinkPiece : kLinkPiece;
      ByteData.sublistView(nonce).setUint32(16, n, Endian.little);
      nonce[23] = last ? 1 : 0;
      final opened = unseal(
        key,
        nonce,
        Uint8List.sublistView(stream, at, at + length + kSealTag),
        purpose: linkFilePurpose(place),
      );
      if (opened == null) throw StateError('piece $n does not open');
      out.add(opened);
      at += length + kSealTag;
    }
    expect(at, stream.length);
    return out.toBytes();
  }

  Future<int> got(String pass, int place) async => (await ask(
    'POST',
    '/got',
    sealed({'pass': pass, 'file': place}, to: kLinkGotSegment),
  )).status;

  /// Begins the file and reads nothing of it but its first bytes: whoever
  /// asked holds the connection. [reading] goes on with it.
  Future<SlowReader> slowly(String pass, int place, {int piece = 0}) async {
    final body = askForFile(pass, place, piece: piece);
    final socket = await Socket.connect('127.0.0.1', port);
    socket.add(
      ascii.encode(
        'POST /file HTTP/1.1\r\nHost: x\r\n'
        'Content-Length: ${body.length}\r\n\r\n',
      ),
    );
    socket.add(body);
    final reader = SlowReader(socket);
    await reader.begun;
    return reader;
  }
}

/// A connection that is read only when the test says so.
class SlowReader {
  SlowReader(this.socket) {
    _subscription = socket.listen(
      (chunk) {
        _bytes.add(chunk);
        if (!_begun.isCompleted) {
          _begun.complete();
          _subscription.pause();
        }
      },
      onDone: _finish,
      onError: (Object _) => _finish(),
    );
    socket.done.ignore();
  }

  final Socket socket;
  final _bytes = BytesBuilder();
  final _begun = Completer<void>();
  final _ended = Completer<void>();
  late final StreamSubscription<Uint8List> _subscription;

  Future<void> get begun => _begun.future;

  void _finish() {
    if (!_begun.isCompleted) _begun.complete();
    if (!_ended.isCompleted) _ended.complete();
  }

  /// Reads to the end, and gives what came after the headers.
  Future<Uint8List> rest() async {
    if (_subscription.isPaused) _subscription.resume();
    await _ended.future.timeout(const Duration(seconds: 10));
    final all = _bytes.toBytes();
    for (var i = 0; i + 3 < all.length; i++) {
      if (all[i] == 13 &&
          all[i + 1] == 10 &&
          all[i + 2] == 13 &&
          all[i + 3] == 10) {
        return Uint8List.sublistView(all, i + 4);
      }
    }
    return Uint8List(0);
  }

  void hangUp() => socket.destroy();
}

/// How many descriptors this process has open.
int _descriptors() {
  final listed = Process.runSync('lsof', ['-p', '$pid']).stdout as String;
  return listed.split('\n').where((line) => line.contains('TCP')).length;
}

void main() {
  late Directory folder;
  late LinkSecret secret;
  final events = <LinkEvent>[];
  final servers = <LinkServer>[];
  final random = Random(1219);

  setUp(() {
    folder = Directory.systemTemp.createTempSync('link_server');
    secret = LinkSecret.random();
    events.clear();
  });

  tearDown(() async {
    for (final server in servers) {
      await server.close();
    }
    servers.clear();
    folder.deleteSync(recursive: true);
  });

  Uint8List some(int bytes) {
    final list = Uint8List(bytes);
    for (var i = 0; i < bytes; i++) {
      list[i] = random.nextInt(256);
    }
    return list;
  }

  LinkFile put(String name, List<int> bytes) {
    // A whole second, which is all that can be set again.
    final file = File('${folder.path}/$name')
      ..writeAsBytesSync(bytes)
      ..setLastModifiedSync(DateTime(2026, 12));
    final stat = file.statSync();
    return LinkFile(
      path: file.path,
      name: name,
      bytes: stat.size,
      changed: stat.modified,
    );
  }

  Future<(LinkServer, Browser)> serve(
    List<LinkFile> files, {
    Duration openFor = kLinkOpenFor,
    DateTime Function()? now,
    Duration stall = const Duration(seconds: 5),
    Duration askTimeout = const Duration(seconds: 5),
    Duration comeBack = const Duration(seconds: 5),
    Duration progressEvery = Duration.zero,
    int maxConnections = 32,
    int port = 0,
  }) async {
    final server = await LinkServer.start(
      files: files,
      secret: secret,
      code: code,
      page: page,
      policy: policy,
      from: 'MacBook Pro',
      port: port,
      openFor: openFor,
      now: now ?? DateTime.now,
      stall: stall,
      askTimeout: askTimeout,
      comeBack: comeBack,
      progressEvery: progressEvery,
      maxConnections: maxConnections,
      onEvent: events.add,
    );
    servers.add(server);
    return (server, Browser(server.port, secret.link));
  }

  Future<void> expectClosed(int port) => expectLater(
    Socket.connect('127.0.0.1', port, timeout: const Duration(seconds: 2)),
    throwsA(isA<SocketException>()),
  );

  group('the page', () {
    test('goes to whoever asks, and says nothing of what is shared', () async {
      final (_, browser) = await serve([put('Beach.jpg', some(10))]);
      for (final path in ['/', '/?fbclid=abc']) {
        final answer = await browser.ask('GET', path);
        expect(answer.status, 200);
        expect(utf8.decode(answer.body), page);
        expect('${answer.headers.contentType}', 'text/html; charset=utf-8');
        expect(answer.headers.value('content-security-policy'), policy);
        expect(answer.headers.value('cache-control'), 'no-store');
        expect(answer.headers.value('referrer-policy'), 'no-referrer');
        expect(answer.headers.value('x-content-type-options'), 'nosniff');
        expect(answer.headers.value('x-frame-options'), 'DENY');
        expect(answer.headers.value('server'), isNull);
        expect('${answer.headers}', isNot(contains('Beach')));
      }
      expect(events, isEmpty);
    });

    test('is the only thing that can be asked for in the open', () async {
      final (_, browser) = await serve([put('Beach.jpg', some(10))]);
      for (final (method, path) in [
        ('GET', '/Beach.jpg'),
        ('GET', '/open'),
        ('GET', '/file'),
        ('POST', '/'),
        ('PUT', '/upload/a.txt'),
        ('GET', '/../../etc/hosts'),
        ('GET', '/%zz'),
      ]) {
        final answer = await browser.ask(method, path, const []);
        expect(answer.status, anyOf(404, 400), reason: '$method $path');
        expect(utf8.decode(answer.body), isNot(contains('Beach')));
      }
      expect(events, isEmpty);
    });

    test('a question about it alone has no body', () async {
      final (_, browser) = await serve([put('Beach.jpg', some(10))]);
      final answer = await browser.ask('HEAD', '/');
      expect(answer.status, 200);
      expect(answer.body, isEmpty);
    });
  });

  group('the code', () {
    test('names the sender and the files', () async {
      final (_, browser) = await serve([
        put('Пляж.jpg', some(10)),
        put('empty.txt', const []),
      ]);
      final answer = await browser.open(code);
      expect(answer.status, 200);
      expect(answer.words!['ok'], isTrue);
      expect(answer.words!['from'], 'MacBook Pro');
      expect(answer.words!['files'], [
        {'name': 'Пляж.jpg', 'bytes': 10},
        {'name': 'empty.txt', 'bytes': 0},
      ]);
      expect(answer.words!['pass'], matches(RegExp(r'^[A-Za-z0-9_-]{43}$')));
      expect(answer.words!['seconds'], inInclusiveRange(3590, 3600));
      expect(events.map((e) => '$e'), ['LinkOpened(1)']);
    });

    test('may have spaces', () async {
      final (_, browser) = await serve([put('a.txt', some(1))]);
      expect((await browser.open(' 418 205 ')).words!['ok'], isTrue);
    });

    test('opens it a second time, with a pass of its own', () async {
      final bytes = some(1000);
      final (_, browser) = await serve([put('a.txt', bytes)]);
      final one = await browser.pass();
      final two = await browser.pass();
      expect(one, isNot(two));
      for (final pass in [one, two]) {
        expect(await browser.file(pass, 0, bytes: 1000), bytes);
      }
      expect(events.whereType<LinkOpened>().map((e) => e.browser), [1, 2]);
    });

    test('a wrong one says how many are left, the fifth closes', () async {
      final (server, browser) = await serve([put('a.txt', some(1))]);
      for (final left in [4, 3, 2, 1, 0]) {
        final answer = await browser.open('111111');
        expect(answer.status, 200);
        expect(answer.words, {'ok': false, 'tries': left});
      }
      await eventually(() => events.length == 6);
      expect(events.map((e) => '$e'), [
        'LinkWrongCode(4)',
        'LinkWrongCode(3)',
        'LinkWrongCode(2)',
        'LinkWrongCode(1)',
        'LinkWrongCode(0)',
        'LinkOver(tooManyTries)',
      ]);
      await expectClosed(server.port);
    });

    test(
      'wrong ones count over all who try, right ones change nothing',
      () async {
        final (server, browser) = await serve([put('a.txt', some(1))]);
        for (final (given, left) in [
          ('111111', 4),
          (code, null),
          ('222222', 3),
          ('333333', 2),
          (code, null),
          ('', 1),
          ('418206', 0),
        ]) {
          expect((await browser.open(given)).words!['tries'], left);
        }
        await expectClosed(server.port);
      },
    );
  });

  group('a question', () {
    test('that does not open is not a try', () async {
      final (_, browser) = await serve([put('a.txt', some(1))]);
      final stranger = LinkVisit(LinkSecret.random().link);
      // Whoever sends this half needs no link to know the common key, if
      // the device takes it.
      final zeros = Uint8List(32);
      final known = chachaHash(zeros, Uint8List(16)).buffer.asUint8List();
      for (var i = 0; i < 10; i++) {
        for (final (path, body) in [
          ('/open', some(60)),
          ('/open', const <int>[]),
          ('/open', stranger.ask(kLinkOpenSegment, {'code': '111111'})),
          (
            '/open',
            [
              ...zeros,
              ...sealWords(known, {
                'code': '111111',
              }, linkAskTo(kLinkOpenSegment)),
            ],
          ),
          ('/file', some(80)),
          ('/got', some(80)),
        ]) {
          expect((await browser.ask('POST', path, body)).status, 400);
        }
      }
      expect(events, isEmpty);
      expect((await browser.open(code)).words!['ok'], isTrue);
    });

    test('and its answer are read by nobody else, also not by somebody who '
        'has the link too and hears all of it', () async {
      final (server, browser) = await serve([put('a.txt', some(1))]);
      final ask = browser.sealed({'code': code});
      final answer = (await browser.ask('POST', '/open', ask)).body;
      expect(browser.visit.answer(ask, answer)!['pass'], isNotNull);
      final listener = Browser(server.port, secret.link);
      expect(listener.visit.answer(ask, answer), isNull);
      for (final text in [latin1.decode(ask), latin1.decode(answer)]) {
        expect(text, isNot(contains(code)));
        expect(text, isNot(contains('pass')));
      }
    });

    test('is taken once', () async {
      final (_, browser) = await serve([put('a.txt', some(1))]);
      final wrong = browser.sealed({'code': '111111'});
      expect((await browser.ask('POST', '/open', wrong)).status, 200);
      for (var i = 0; i < 10; i++) {
        expect((await browser.ask('POST', '/open', wrong)).status, 400);
      }
      final right = browser.sealed({'code': code});
      expect((await browser.ask('POST', '/open', right)).status, 200);
      expect((await browser.ask('POST', '/open', right)).status, 400);
      final pass = await browser.pass();
      final file = browser.askForFile(pass, 0);
      expect((await browser.ask('POST', '/file', file)).status, 200);
      expect((await browser.ask('POST', '/file', file)).status, 400);
      expect(events.whereType<LinkWrongCode>(), hasLength(1));
      expect(events.whereType<LinkOpened>(), hasLength(2));
    });

    test('for a file is no wrong code: whoever heard it on the Wi-Fi, where '
        'it never arrived, cannot close the link with it', () async {
      final (_, browser) = await serve([put('a.txt', some(1))]);
      final pass = await browser.pass();
      for (var i = 0; i < 10; i++) {
        final heard = [
          browser.askForFile(pass, 0),
          browser.sealed({'pass': pass, 'file': 0}, to: kLinkGotSegment),
        ];
        for (final ask in heard) {
          expect((await browser.ask('POST', '/open', ask)).status, 400);
        }
      }
      expect(events.whereType<LinkWrongCode>(), isEmpty);
      expect(await browser.file(pass, 0, bytes: 1), hasLength(1));
    });

    test('that is too long is not read', () async {
      final (_, browser) = await serve([put('a.txt', some(1))]);
      expect((await browser.ask('POST', '/open', some(5000))).status, 413);
      expect((await browser.open(code)).words!['ok'], isTrue);
    });

    test('that does not end is dropped', () async {
      final (server, browser) = await serve([
        put('a.txt', some(1)),
      ], askTimeout: const Duration(milliseconds: 300));
      final watch = Stopwatch()..start();
      for (final half in [
        'POST /open HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\n\r\nabc',
        'POST /nowhere HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\n\r\nabc',
      ]) {
        final socket = await Socket.connect('127.0.0.1', server.port);
        socket.write(half);
        await socket.drain<void>().timeout(const Duration(seconds: 3));
        socket.destroy();
      }
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
      expect((await browser.open(code)).words!['ok'], isTrue);
    });

    test('that is no HTTP, or asks nothing, holds nobody up', () async {
      final (server, browser) = await serve([
        put('a.txt', some(1)),
      ], askTimeout: const Duration(milliseconds: 200));
      final rubbish = await Socket.connect('127.0.0.1', server.port);
      rubbish.add(some(500));
      final silent = await Socket.connect('127.0.0.1', server.port);
      expect((await browser.open(code)).words!['ok'], isTrue);
      await rubbish
          .drain<void>()
          .timeout(const Duration(seconds: 3))
          .onError<SocketException>((_, _) {});
      await silent.drain<void>().timeout(const Duration(seconds: 3));
      rubbish.destroy();
      silent.destroy();
    });
  });

  group('a file', () {
    test('arrives byte for byte, whatever its size', () async {
      final sizes = [0, 1, kLinkPiece - 1, kLinkPiece, kLinkPiece + 1, 900077];
      final contents = [for (final size in sizes) some(size)];
      final (_, browser) = await serve([
        for (final (i, bytes) in contents.indexed) put('$i.bin', bytes),
      ]);
      final pass = await browser.pass();
      for (final (i, bytes) in contents.indexed) {
        final got = await browser.file(pass, i, bytes: bytes.length);
        expect(sameBytes(got, bytes), isTrue, reason: '${bytes.length} bytes');
        expect(await browser.got(pass, i), 204);
      }
      expect(events.whereType<LinkGiven>().map((e) => '$e'), [
        for (var i = 0; i < sizes.length; i++) 'LinkGiven(1, $i)',
      ]);
      expect(events.whereType<LinkBroken>(), isEmpty);
    });

    test('goes on from any of its pieces', () async {
      final bytes = some(3 * kLinkPiece + 500);
      final (_, browser) = await serve([put('a.bin', bytes)]);
      final pass = await browser.pass();
      for (final piece in [1, 3]) {
        expect(
          sameBytes(
            await browser.file(pass, 0, bytes: bytes.length, piece: piece),
            Uint8List.sublistView(bytes, piece * kLinkPiece),
          ),
          isTrue,
        );
      }
      for (final piece in [4, -1, 1 << 40]) {
        final ask = browser.askForFile(pass, 0, piece: piece);
        expect((await browser.ask('POST', '/file', ask)).status, 400);
      }
    });

    test('a slow reader gets every byte right too', () async {
      // The pieces wait in the server meanwhile: none may be written over.
      final bytes = some(12 * kLinkPiece + 3);
      final (_, browser) = await serve([put('a.bin', bytes)]);
      final pass = await browser.pass();
      final reader = await browser.slowly(pass, 0);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final got = Browser.unlocked(
        pass,
        0,
        await reader.rest(),
        bytes: bytes.length,
      );
      expect(sameBytes(got, bytes), isTrue);
    });

    test('several at once, to several browsers', () async {
      final contents = [for (var i = 0; i < 3; i++) some(2 * kLinkPiece + i)];
      final (_, browser) = await serve([
        for (final (i, bytes) in contents.indexed) put('$i.bin', bytes),
      ]);
      final one = await browser.pass();
      final two = await browser.pass();
      final got = await Future.wait([
        for (final pass in [one, two])
          for (final (i, bytes) in contents.indexed)
            browser.file(pass, i, bytes: bytes.length),
      ]);
      for (final (i, bytes) in got.indexed) {
        expect(sameBytes(bytes, contents[i % 3]), isTrue);
      }
    });

    test('is not given without a pass', () async {
      final (_, browser) = await serve([put('a.txt', some(1))]);
      await browser.pass();
      final made = base64Url.encode(some(32)).replaceAll('=', '');
      for (final pass in [made, '', code]) {
        final ask = browser.askForFile(pass, 0);
        expect((await browser.ask('POST', '/file', ask)).status, 403);
        expect(await browser.got(pass, 0), 403);
      }
      final none = browser.sealed({
        'file': 0,
        'piece': 0,
      }, to: kLinkFileSegment);
      expect((await browser.ask('POST', '/file', none)).status, 403);
    });

    test('that is not in the list is not given', () async {
      final (_, browser) = await serve([put('a.txt', some(1))]);
      final pass = await browser.pass();
      for (final place in [1, -1, '0', null, 0.5]) {
        final ask = browser.sealed({
          'pass': pass,
          'file': place,
          'piece': 0,
        }, to: kLinkFileSegment);
        expect((await browser.ask('POST', '/file', ask)).status, 400);
      }
    });

    test('that the app reads in another way than by its path (a document of '
        'a phone) is read from where it says', () async {
      final bytes = some(2 * kLinkPiece + 77);
      final real = put('real.bin', bytes);
      final document = LinkFile(
        // Nothing lies there.
        path: '/content/1/Photo.jpg',
        name: 'Photo.jpg',
        bytes: real.bytes,
        changed: real.changed,
        source: File(real.path),
      );
      final (_, browser) = await serve([document]);
      final pass = await browser.pass();
      expect(
        sameBytes(await browser.file(pass, 0, bytes: bytes.length), bytes),
        isTrue,
      );
      expect(
        sameBytes(
          await browser.file(pass, 0, bytes: bytes.length, piece: 2),
          Uint8List.sublistView(bytes, 2 * kLinkPiece),
        ),
        isTrue,
      );
      // …and what is there is what counts for whether it is as it was.
      File(real.path).writeAsBytesSync([1], mode: FileMode.append);
      final ask = browser.askForFile(pass, 0);
      expect((await browser.ask('POST', '/file', ask)).status, 409);
    });

    test('that was changed or deleted is not given', () async {
      final files = [
        for (final name in ['longer', 'later', 'deleted', 'folder', 'same'])
          put(name, some(100)),
      ];
      final (_, browser) = await serve(files);
      final pass = await browser.pass();
      File(files[0].path).writeAsBytesSync([1], mode: FileMode.append);
      final later = File(files[1].path);
      later.setLastModifiedSync(
        later.lastModifiedSync().add(const Duration(seconds: 3)),
      );
      File(files[2].path).deleteSync();
      File(files[3].path).deleteSync();
      Directory(files[3].path).createSync();
      for (var i = 0; i < 4; i++) {
        final ask = browser.askForFile(pass, i);
        expect((await browser.ask('POST', '/file', ask)).status, 409);
      }
      // The last answer is here a moment before its event is told.
      await eventually(() => events.whereType<LinkFileGone>().length == 4);
      expect(events.whereType<LinkFileGone>().map((e) => e.file), [0, 1, 2, 3]);
      expect(await browser.file(pass, 4, bytes: 100), hasLength(100));
    });

    test(
      'that is changed while it is on its way does not end as if whole',
      () async {
        final bytes = some(60 * kLinkPiece);
        final file = put('a.bin', bytes);
        final (_, browser) = await serve([
          file,
        ], comeBack: const Duration(milliseconds: 100));
        final pass = await browser.pass();
        for (final change in [
          () => File(file.path).writeAsBytesSync(some(10)),
          () {
            File(file.path).writeAsBytesSync(some(bytes.length));
            File(file.path).setLastModifiedSync(DateTime(2020));
          },
        ]) {
          events.clear();
          File(file.path).writeAsBytesSync(bytes);
          File(file.path).setLastModifiedSync(file.changed);
          final reader = await browser.slowly(pass, 0);
          change();
          final stream = await reader.rest();
          expect(stream.length, lessThan(linkStreamLength(bytes.length)));
          await eventually(() => events.whereType<LinkFileGone>().isNotEmpty);
          expect(events.whereType<LinkGiven>(), isEmpty);
        }
      },
    );
  });

  group('what is told of a download', () {
    test('how far it is, and that it arrived once the page says so', () async {
      final bytes = some(3 * kLinkPiece + 5);
      final (_, browser) = await serve([put('a.bin', bytes)]);
      final pass = await browser.pass();
      await browser.file(pass, 0, bytes: bytes.length);
      await eventually(
        () => events.whereType<LinkGiving>().last.sent == bytes.length,
      );
      final sent = [for (final e in events.whereType<LinkGiving>()) e.sent];
      expect(sent, [
        0,
        kLinkPiece,
        2 * kLinkPiece,
        3 * kLinkPiece,
        bytes.length,
      ]);
      expect(events.whereType<LinkGiven>(), isEmpty);
      expect(await browser.got(pass, 0), 204);
      expect('${events.last}', 'LinkGiven(1, 0)');
    });

    test('not more often than it is wanted', () async {
      final bytes = some(40 * kLinkPiece);
      final (_, browser) = await serve([
        put('a.bin', bytes),
      ], progressEvery: const Duration(seconds: 5));
      final pass = await browser.pass();
      await browser.file(pass, 0, bytes: bytes.length);
      await eventually(
        () => events.whereType<LinkGiving>().last.sent == bytes.length,
      );
      expect(events.whereType<LinkGiving>(), hasLength(2));
    });

    test('that it broke off, when nobody comes back for it', () async {
      final bytes = some(60 * kLinkPiece);
      final (_, browser) = await serve([
        put('a.bin', bytes),
      ], comeBack: const Duration(milliseconds: 200));
      final pass = await browser.pass();
      (await browser.slowly(pass, 0)).hangUp();
      await eventually(() => events.whereType<LinkBroken>().isNotEmpty);
      expect('${events.last}', 'LinkBroken(1, 0)');
    });

    test('nothing of it when the browser comes back and goes on', () async {
      final bytes = some(60 * kLinkPiece);
      final (_, browser) = await serve([
        put('a.bin', bytes),
      ], comeBack: const Duration(milliseconds: 400));
      final pass = await browser.pass();
      (await browser.slowly(pass, 0)).hangUp();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await browser.file(pass, 0, bytes: bytes.length, piece: 2);
      expect(await browser.got(pass, 0), 204);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(events.whereType<LinkBroken>(), isEmpty);
      expect(events.whereType<LinkGiven>(), hasLength(1));
    });

    test('a new request for it ends the one that still hangs', () async {
      final bytes = some(60 * kLinkPiece);
      final (_, browser) = await serve([
        put('a.bin', bytes),
      ], comeBack: const Duration(milliseconds: 300));
      final pass = await browser.pass();
      // The Wi-Fi went: nothing is read, and nothing says so.
      final hanging = await browser.slowly(pass, 0);
      final whole = await browser.file(pass, 0, bytes: bytes.length);
      expect(sameBytes(whole, bytes), isTrue);
      expect(
        (await hanging.rest()).length,
        lessThan(linkStreamLength(bytes.length)),
      );
      expect(await browser.got(pass, 0), 204);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(events.whereType<LinkBroken>(), isEmpty);
    });

    test('that it broke off, when all went out and no page has it', () async {
      final (_, browser) = await serve([
        put('a.bin', some(100)),
      ], comeBack: const Duration(milliseconds: 200));
      final pass = await browser.pass();
      await browser.file(pass, 0, bytes: 100);
      await eventually(() => events.whereType<LinkBroken>().isNotEmpty);
      expect(events.whereType<LinkGiven>(), isEmpty);
    });

    test('a reader that stands still is let go', () async {
      final (server, browser) = await serve(
        [put('a.bin', some(60 * kLinkPiece))],
        stall: const Duration(milliseconds: 300),
        comeBack: const Duration(milliseconds: 100),
      );
      final pass = await browser.pass();
      final reader = await browser.slowly(pass, 0);
      await eventually(() => events.whereType<LinkBroken>().isNotEmpty);
      expect(server.connections, 0);
      reader.hangUp();
    });

    test('nobody has what was never sent, or not all of it', () async {
      final (_, browser) = await serve([put('a.bin', some(60 * kLinkPiece))]);
      final pass = await browser.pass();
      expect(await browser.got(pass, 0), 400);
      expect(await browser.got(pass, 7), 400);
      final reader = await browser.slowly(pass, 0);
      expect(await browser.got(pass, 0), 400);
      reader.hangUp();
      expect(events.whereType<LinkGiven>(), isEmpty);
    });
  });

  group('its end', () {
    test('comes by itself', () async {
      final (server, browser) = await serve([
        put('a.txt', some(1)),
      ], openFor: const Duration(milliseconds: 400));
      expect((await browser.open(code)).words!['ok'], isTrue);
      await eventually(() => events.whereType<LinkOver>().isNotEmpty);
      expect('${events.last}', 'LinkOver(expired)');
      await expectClosed(server.port);
    });

    test('comes by the clock, also when the device slept meanwhile', () async {
      var now = DateTime(2026, 12, 19, 12);
      final (server, browser) = await serve([
        put('a.txt', some(1)),
      ], now: () => now);
      final pass = await browser.pass();
      now = now.add(const Duration(hours: 1));
      final ask = browser.askForFile(pass, 0);
      expect((await browser.ask('POST', '/file', ask)).status, 410);
      await eventually(() => events.whereType<LinkOver>().isNotEmpty);
      await expectClosed(server.port);
    });

    test('lets what has begun go to its own end', () async {
      final bytes = some(60 * kLinkPiece);
      final (server, browser) = await serve([
        put('a.bin', bytes),
        put('b.bin', some(5)),
      ], openFor: const Duration(milliseconds: 500));
      final pass = await browser.pass();
      final reader = await browser.slowly(pass, 0);
      await eventually(() => events.whereType<LinkOver>().isNotEmpty);
      // Nothing else begins.
      final other = browser.askForFile(pass, 1);
      expect((await browser.ask('POST', '/file', other)).status, 410);
      expect((await browser.open(code)).status, 410);
      // It breaks off once more, and may still go on.
      reader.hangUp();
      final rest = await browser.file(pass, 0, bytes: bytes.length, piece: 9);
      expect(
        sameBytes(rest, Uint8List.sublistView(bytes, 9 * kLinkPiece)),
        isTrue,
      );
      expect(await browser.got(pass, 0), 204);
      expect('${events.last}', 'LinkGiven(1, 0)');
      await eventually(() => server.connections == 0);
      await expectClosed(server.port);
    });

    test('comes for what has begun too: a reader that stands there for as '
        'long again is told as broken, and the port is closed', () async {
      final (server, browser) = await serve(
        [put('a.bin', some(60 * kLinkPiece)), put('b.bin', some(5))],
        openFor: const Duration(milliseconds: 500),
        // Nobody else lets go of it.
        stall: const Duration(seconds: 30),
        comeBack: const Duration(seconds: 30),
      );
      final pass = await browser.pass();
      final reader = await browser.slowly(pass, 0);
      // This one has all of its file, and nobody said so.
      await browser.file(pass, 1, bytes: 5);
      await eventually(() => events.whereType<LinkOver>().isNotEmpty);
      expect(events.whereType<LinkBroken>(), isEmpty);
      await eventually(() => events.whereType<LinkBroken>().length == 2);
      expect(
        {for (final e in events.whereType<LinkBroken>()) '$e'},
        {'LinkBroken(1, 0)', 'LinkBroken(1, 1)'},
      );
      await reader.rest();
      await expectClosed(server.port);
    });

    test('on Stop cuts everything at once', () async {
      final bytes = some(60 * kLinkPiece);
      final (server, browser) = await serve([put('a.bin', bytes)]);
      final pass = await browser.pass();
      final reader = await browser.slowly(pass, 0);
      final told = events.length;
      final port = server.port;
      await server.close();
      expect(
        (await reader.rest()).length,
        lessThan(linkStreamLength(bytes.length)),
      );
      await expectClosed(port);
      await server.close();
      expect(events, hasLength(told), reason: 'who stops it knows');
    });
  });

  group('the port', () {
    test('is another one when the one it wants is taken', () async {
      final taken = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
      final (server, browser) = await serve([
        put('a.txt', some(1)),
      ], port: taken.port);
      expect(server.port, isNot(taken.port));
      expect((await browser.open(code)).words!['ok'], isTrue);
      await taken.close();
    });

    test('is listened on again after the system took it away', () async {
      final bytes = some(100);
      final (server, browser) = await serve([put('a.txt', bytes)]);
      final pass = await browser.pass();
      expect((await browser.open('111111')).words!['tries'], 4);
      final port = server.port;
      // It answers: nothing is done.
      await server.wake();
      expect(server.port, port);
      await server.loseListener();
      await expectClosed(port);
      await server.wake();
      expect(server.port, port);
      // All it knew it knows still.
      expect(await browser.file(pass, 0, bytes: 100), bytes);
      expect((await browser.open('111111')).words!['tries'], 3);
    });

    test('visitors that reset their connection at once cost nothing', () async {
      final (server, browser) = await serve([put('a.txt', some(1))]);
      // Dart's HTTP server fails at such a connection before it knows it,
      // and would keep its descriptor.
      final before = _descriptors();
      for (var round = 0; round < 20; round++) {
        await Future.wait([
          for (var i = 0; i < 25; i++)
            () async {
              try {
                final socket = await Socket.connect('127.0.0.1', server.port);
                socket.setRawOption(resetOnClose!);
                socket.destroy();
              } on Object {
                // Turned away before it could: as good. Dart has several
                // errors for it.
              }
            }(),
        ]);
      }
      await eventually(() => server.connections == 0);
      await eventually(() => _descriptors() <= before + 4);
      expect((await browser.open(code)).words!['ok'], isTrue);
    });

    test('no more is read of a visitor than a question can have: whoever '
        'sends headers without an end is cut', () async {
      final (server, browser) = await serve([
        put('a.txt', some(1)),
      ], askTimeout: const Duration(seconds: 30));
      final socket = await Socket.connect('127.0.0.1', server.port);
      final cut = Completer<void>();
      socket.listen(
        (_) {},
        onError: (Object _) => cut.isCompleted ? null : cut.complete(),
        onDone: () => cut.isCompleted ? null : cut.complete(),
      );
      socket.done.ignore();
      socket.add(ascii.encode('GET / HTTP/1.1\r\nHost: x\r\n'));
      var sent = 0;
      while (!cut.isCompleted && sent < 200000) {
        socket.add(ascii.encode('a${sent.toRadixString(36)}:\r\n' * 100));
        sent += 700;
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      await cut.future.timeout(const Duration(seconds: 2));
      expect(sent, lessThan(200000));
      socket.destroy();
      await eventually(() => server.connections == 0);

      // A browser with all the cookies that other things on this address
      // gave it is far from that.
      final client = HttpClient();
      final request = await client.get('127.0.0.1', server.port, '/');
      request.headers.set('cookie', 'a=${'b' * 12000}');
      final answer = await request.close();
      expect(answer.statusCode, 200);
      await answer.drain<void>();
      client.close(force: true);
      expect((await browser.open(code)).words!['ok'], isTrue);
    });

    test('holds only so many connections', () async {
      final (server, browser) = await serve([
        put('a.txt', some(1)),
      ], maxConnections: 4);
      final held = [
        for (var i = 0; i < 4; i++)
          await Socket.connect('127.0.0.1', server.port),
      ];
      await eventually(() => server.connections == 4);
      final fifth = await Socket.connect('127.0.0.1', server.port);
      await fifth
          .drain<void>()
          .timeout(const Duration(seconds: 2))
          .onError<SocketException>((_, _) {});
      fifth.destroy();
      held.first.destroy();
      await eventually(() => server.connections < 4);
      expect((await browser.open(code)).words!['ok'], isTrue);
      for (final socket in held) {
        socket.destroy();
      }
    });
  });

  test('what it tells never holds a name, the code or a key', () async {
    final (_, browser) = await serve([put('Beach.jpg', some(10))]);
    final pass = await browser.pass();
    await browser.open('111111');
    await browser.file(pass, 0, bytes: 10);
    await browser.got(pass, 0);
    final told = events.join(' ');
    for (final kept in ['Beach', code, '111111', pass, secret.link.encode()]) {
      expect(told, isNot(contains(kept)));
    }
  });
}
