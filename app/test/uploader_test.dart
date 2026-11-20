import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/uploader.dart';

/// What the stub server saw of the last request.
class Seen {
  int requests = 0;
  String? method;
  List<String>? segments;
  final headers = <String, String>{};
  List<int> body = [];
}

void main() {
  late Directory tmp;
  late HttpServer stub;
  late Seen seen;
  late int replyStatus;
  late String replyBody;
  late Uploader uploader;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('uploader_test');
    seen = Seen();
    replyStatus = 200;
    replyBody = 'saved';
    stub = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    stub.listen((req) async {
      seen
        ..requests += 1
        ..method = req.method
        ..segments = req.uri.pathSegments;
      req.headers.forEach((name, values) => seen.headers[name] = values.join(','));
      seen.body = await req.fold<List<int>>([], (all, chunk) => all..addAll(chunk));
      req.response
        ..statusCode = replyStatus
        ..write(replyBody);
      await req.response.close();
    });
    uploader = Uploader(token: 't0k');
  });

  tearDown(() async {
    uploader.close();
    await stub.close(force: true);
    tmp.deleteSync(recursive: true);
  });

  Uri stubBase() => Uri.parse('http://127.0.0.1:${stub.port}');

  File makeFile(String name, List<int> bytes, {int? modifiedMs}) {
    final f = File('${tmp.path}/$name')..writeAsBytesSync(bytes);
    if (modifiedMs != null) {
      f.setLastModifiedSync(DateTime.fromMillisecondsSinceEpoch(modifiedMs));
    }
    return f;
  }

  test('sends name, token, size and date; 200 saved → saved', () async {
    final bytes = List<int>.generate(500, (i) => i % 256);
    final file = makeFile('Shot 1 #ä%.png', bytes, modifiedMs: 1700000000000);

    expect(await uploader.upload(stubBase(), file), UploadOutcome.saved);
    expect(seen.method, 'PUT');
    expect(seen.segments, ['upload', 'Shot 1 #ä%.png']);
    expect(seen.headers['authorization'], 'Bearer t0k');
    expect(seen.headers['content-length'], '500');
    expect(seen.headers['x-taken-at'], '1700000000000');
    expect(seen.body, bytes);
  });

  test('401 → failed', () async {
    replyStatus = 401;
    replyBody = 'unauthorized';
    final file = makeFile('a.jpg', [1, 2, 3]);
    expect(await uploader.upload(stubBase(), file), UploadOutcome.failed);
  });

  test('200 without "saved" → failed', () async {
    replyBody = 'hello from some other server';
    final file = makeFile('a.jpg', [1, 2, 3]);
    expect(await uploader.upload(stubBase(), file), UploadOutcome.failed);
  });

  test('nothing listening → networkError', () async {
    final closed = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final port = closed.port;
    await closed.close(force: true);
    final file = makeFile('a.jpg', [1, 2, 3]);
    expect(
      await uploader.upload(Uri.parse('http://127.0.0.1:$port'), file),
      UploadOutcome.networkError,
    );
  });

  test('connection dropped mid-body → networkError', () async {
    final dropper = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(dropper.close);
    dropper.listen((socket) {
      socket.listen((_) => socket.destroy(), onError: (_) {});
    });
    final file = makeFile('big.jpg', List<int>.filled(2 * 1024 * 1024, 7));
    expect(
      await uploader.upload(Uri.parse('http://127.0.0.1:${dropper.port}'), file),
      UploadOutcome.networkError,
    );
  });

  test('missing local file → failed', () async {
    final gone = File('${tmp.path}/gone.jpg');
    expect(await uploader.upload(stubBase(), gone), UploadOutcome.failed);
    expect(seen.requests, 0);
  });
}
