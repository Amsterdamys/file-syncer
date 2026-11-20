import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/uploader.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

/// The app's uploader against the real receiver, both on this machine.
void main() {
  late Directory tmp;
  late Directory src;
  late Directory dest;
  late HttpServer receiver;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('end_to_end_test');
    src = Directory('${tmp.path}/src')..createSync();
    dest = Directory('${tmp.path}/dest');
    receiver = await startReceiver(
      destDir: dest,
      token: 't0k',
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: (_) {},
    );
  });

  tearDown(() async {
    await receiver.close(force: true);
    tmp.deleteSync(recursive: true);
  });

  Uri base() => Uri.parse('http://127.0.0.1:${receiver.port}');

  test('files arrive byte-identical, with the same name and date', () async {
    final random = Random(42);
    final uploader = Uploader(token: 't0k');
    addTearDown(uploader.close);
    const taken = {
      'Screenshot_2026-11-20-18-30-12-123_com.android.chrome.jpg':
          1700000000000,
      'Shot 1 #ä%.png': 1700000100000,
    };
    for (final MapEntry(key: name, value: ms) in taken.entries) {
      final bytes = List<int>.generate(200 * 1024, (_) => random.nextInt(256));
      final file = File('${src.path}/$name')
        ..writeAsBytesSync(bytes)
        ..setLastModifiedSync(DateTime.fromMillisecondsSinceEpoch(ms));

      expect(await uploader.upload(base(), file), UploadOutcome.saved,
          reason: name);
      final arrived = File('${dest.path}/$name');
      expect(arrived.readAsBytesSync(), bytes, reason: name);
      expect(arrived.lastModifiedSync().millisecondsSinceEpoch, ms,
          reason: name);
    }
  });

  test('wrong token → failed, nothing written', () async {
    final uploader = Uploader(token: 'wrong');
    addTearDown(uploader.close);
    final file = File('${src.path}/a.jpg')
      ..writeAsBytesSync(List<int>.filled(200 * 1024, 1));
    expect(await uploader.upload(base(), file), UploadOutcome.failed);
    expect(dest.listSync(), isEmpty);
  });
}
