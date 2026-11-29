import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/sent_lists.dart';

void main() {
  late Directory tmp;
  late SentLists lists;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('sent_lists_test');
    lists = SentLists(tmp);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  File old() => File('${tmp.path}/sent.txt');

  test('a device never synced with starts empty', () async {
    final list = await lists.of('mac1');
    expect(list.length, 0);
  });

  test('the old list goes to the first device asked for', () async {
    old().writeAsStringSync('a.jpg\nb.jpg\n');
    final list = await lists.of('mac1');
    expect(list.contains('a.jpg'), isTrue);
    expect(list.contains('b.jpg'), isTrue);
    expect(old().existsSync(), isFalse);
    expect(
      File('${tmp.path}/sent-mac1.txt').readAsStringSync(),
      'a.jpg\nb.jpg\n',
    );
  });

  test('a second device starts empty', () async {
    old().writeAsStringSync('a.jpg\n');
    await lists.of('mac1');
    final second = await lists.of('pc2');
    expect(second.length, 0);
    expect(second.contains('a.jpg'), isFalse);
  });

  test('the old list is not adopted when a per-device list already '
      'exists', () async {
    File('${tmp.path}/sent-mac1.txt').writeAsStringSync('x.jpg\n');
    old().writeAsStringSync('a.jpg\n');
    final second = await lists.of('pc2');
    expect(second.length, 0);
    expect(old().existsSync(), isTrue);
  });

  test('the same id gives the same instance', () async {
    expect(identical(await lists.of('mac1'), await lists.of('mac1')), isTrue);
    final both = await Future.wait([lists.of('pc2'), lists.of('pc2')]);
    expect(identical(both[0], both[1]), isTrue);
  });

  test('adding to one device\'s list doesn\'t touch another\'s', () async {
    final mac = await lists.of('mac1');
    final pc = await lists.of('pc2');
    await mac.add('a.jpg');
    expect(pc.contains('a.jpg'), isFalse);
    final again = await SentLists(tmp).of('pc2');
    expect(again.contains('a.jpg'), isFalse);
    expect((await SentLists(tmp).of('mac1')).contains('a.jpg'), isTrue);
  });

  test('an id is used as written in the file name only when it is '
      'safe', () async {
    final list = await lists.of('../evil id');
    await list.add('a.jpg');
    final names = tmp.listSync().map((e) => e.uri.pathSegments.last).toList();
    expect(names.single, startsWith('sent-'));
    expect(names.single, isNot(contains('/')));
    expect(names.single, isNot(contains('..')));
  });
}
