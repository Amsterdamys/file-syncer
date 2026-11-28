import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/scanner.dart';

void main() {
  late Directory tmp;
  late DateTime now;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('scanner_test');
    now = DateTime.now();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  void touch(String name, Duration age) {
    File('${tmp.path}/$name')
      ..writeAsStringSync(name)
      ..setLastModifiedSync(now.subtract(age));
  }

  test('missing folder → empty list', () async {
    final missing = Directory('${tmp.path}/nope');
    expect(await filesToSend(missing, (_) => false, now), isEmpty);
  });

  test(
    'oldest first; skips dotfiles, fresh files, sent names, folders',
    () async {
      touch('mid.jpg', const Duration(hours: 1));
      touch('recent.jpg', const Duration(seconds: 5));
      touch('old.jpg', const Duration(days: 3));
      touch('sent.jpg', const Duration(hours: 2));
      touch('.pending-1-x.jpg', const Duration(hours: 1));
      touch('.trashed-1-y.jpg', const Duration(hours: 1));
      touch('fresh.jpg', const Duration(seconds: 1));
      Directory('${tmp.path}/sub').createSync();

      final result = await filesToSend(tmp, (n) => n == 'sent.jpg', now);
      expect(result.map(fileName), ['old.jpg', 'mid.jpg', 'recent.jpg']);
    },
  );

  test('same modified time → by name', () async {
    touch('b.jpg', const Duration(hours: 1));
    touch('a.jpg', const Duration(hours: 1));
    final result = await filesToSend(tmp, (_) => false, now);
    expect(result.map(fileName), ['a.jpg', 'b.jpg']);
  });

  test('fileName', () {
    expect(fileName(File('/x/y/Shot 1.png')), 'Shot 1.png');
  });
}
