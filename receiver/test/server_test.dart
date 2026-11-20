import 'dart:convert';
import 'dart:io';

import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:test/test.dart';

/// Polls [condition] every 20 ms until it holds; fails after [timeout].
Future<void> eventually(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 2),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('condition not met within $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  late Directory tmp;
  late Directory dest;
  late HttpServer server;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('receiver_test');
    dest = Directory('${tmp.path}/Phone Screenshots');
    server = await startReceiver(
      destDir: dest,
      token: 't0k',
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: (_) {},
    );
  });

  tearDown(() async {
    await server.close(force: true);
    tmp.deleteSync(recursive: true);
  });

  /// Sends one request; [rawPath] goes out as written, so `%2F` stays encoded.
  Future<(int, String)> send(
    String method,
    String rawPath,
    List<int> body, {
    String? token = 't0k',
    int? takenAt,
    bool chunked = false,
  }) async {
    final client = HttpClient();
    try {
      final req = await client.openUrl(
        method,
        Uri.parse('http://127.0.0.1:${server.port}$rawPath'),
      );
      if (token != null) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      if (takenAt != null) req.headers.set('x-taken-at', '$takenAt');
      if (!chunked) req.contentLength = body.length;
      req.add(body);
      final res = await req.close();
      return (res.statusCode, await res.transform(utf8.decoder).join());
    } finally {
      client.close(force: true);
    }
  }

  File destFile(String name) => File('${dest.path}/$name');

  test('saves the file, sets its date, replies 200 saved', () async {
    final bytes = List<int>.generate(1000, (i) => i % 256);
    final res =
        await send('PUT', '/upload/a.jpg', bytes, takenAt: 1700000000000);
    expect(res, (200, 'saved'));
    expect(destFile('a.jpg').readAsBytesSync(), bytes);
    expect(
      destFile('a.jpg').lastModifiedSync().millisecondsSinceEpoch,
      1700000000000,
    );
    expect(destFile('a.jpg.part').existsSync(), isFalse);
  });

  test('creates the destination folder on start', () {
    expect(dest.existsSync(), isTrue);
  });

  test('recreates a deleted destination folder', () async {
    dest.deleteSync(recursive: true);
    final res = await send('PUT', '/upload/a.jpg', [1, 2, 3]);
    expect(res, (200, 'saved'));
    expect(destFile('a.jpg').readAsBytesSync(), [1, 2, 3]);
  });

  test('overwrites a file with the same name', () async {
    await send('PUT', '/upload/a.jpg', [1, 2, 3]);
    final res = await send('PUT', '/upload/a.jpg', [4, 5]);
    expect(res, (200, 'saved'));
    expect(destFile('a.jpg').readAsBytesSync(), [4, 5]);
  });

  test('saves without x-taken-at', () async {
    final res = await send('PUT', '/upload/a.jpg', [1, 2, 3]);
    expect(res, (200, 'saved'));
    expect(destFile('a.jpg').existsSync(), isTrue);
  });

  test('wrong or missing token → 401, nothing written', () async {
    expect((await send('PUT', '/upload/a.jpg', [1], token: 'nope')).$1, 401);
    expect((await send('PUT', '/upload/a.jpg', [1], token: null)).$1, 401);
    expect(dest.listSync(), isEmpty);
  });

  test('unsafe name → 400', () async {
    expect((await send('PUT', '/upload/.hidden.jpg', [1])).$1, 400);
    expect((await send('PUT', '/upload/..%2Fevil.jpg', [1])).$1, 400);
    expect(File('${tmp.path}/evil.jpg').existsSync(), isFalse);
    expect(dest.listSync(), isEmpty);
  });

  test('other routes → 404', () async {
    expect((await send('GET', '/upload/a.jpg', [])).$1, 404);
    expect((await send('PUT', '/other/a.jpg', [1])).$1, 404);
    expect((await send('PUT', '/upload/a/b.jpg', [1])).$1, 404);
    expect(dest.listSync(), isEmpty);
  });

  test('no Content-Length → 411', () async {
    expect((await send('PUT', '/upload/a.jpg', [1, 2], chunked: true)).$1, 411);
    expect(dest.listSync(), isEmpty);
  });

  test('connection dropped mid-file leaves nothing', () async {
    final socket =
        await Socket.connect(InternetAddress.loopbackIPv4, server.port);
    socket.write('PUT /upload/cut.jpg HTTP/1.1\r\n'
        'Host: 127.0.0.1\r\n'
        'Authorization: Bearer t0k\r\n'
        'Content-Length: 1000\r\n'
        '\r\n');
    socket.add(List.filled(10, 7));
    await socket.flush();
    // Wait until the receiver is writing, so the cleanup is really exercised.
    await eventually(() => destFile('cut.jpg.part').existsSync());
    socket.destroy();
    await eventually(() => dest.listSync().isEmpty);
    expect(destFile('cut.jpg').existsSync(), isFalse);
  });

  test('removes stale .part files on start', () async {
    final other = Directory('${tmp.path}/other')..createSync();
    File('${other.path}/old.jpg.part').writeAsStringSync('half');
    File('${other.path}/keep.jpg').writeAsStringSync('whole');
    final second = await startReceiver(
      destDir: other,
      token: 't0k',
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: (_) {},
    );
    addTearDown(() => second.close(force: true));
    expect(File('${other.path}/old.jpg.part').existsSync(), isFalse);
    expect(File('${other.path}/keep.jpg').readAsStringSync(), 'whole');
  });
}
