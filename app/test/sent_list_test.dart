import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/sent_list.dart';

void main() {
  late Directory tmp;
  late File file;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('sent_list_test');
    file = File('${tmp.path}/sent.txt');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('missing file → empty', () async {
    final list = await SentList.load(file);
    expect(list.length, 0);
    expect(list.contains('a.jpg'), isFalse);
  });

  test('add persists across loads', () async {
    final list = await SentList.load(file);
    await list.add('a.jpg');
    expect(list.contains('a.jpg'), isTrue);
    await list.add('Shot 1 #ä.png');

    final reloaded = await SentList.load(file);
    expect(reloaded.contains('a.jpg'), isTrue);
    expect(reloaded.contains('Shot 1 #ä.png'), isTrue);
    expect(reloaded.length, 2);
    expect(file.readAsStringSync(), 'a.jpg\nShot 1 #ä.png\n');
  });

  test('ignores blank lines', () async {
    file.writeAsStringSync('a.jpg\n\n\nb.jpg\n');
    final list = await SentList.load(file);
    expect(list.length, 2);
    expect(list.contains('b.jpg'), isTrue);
  });
}
