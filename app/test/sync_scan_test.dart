import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/sync_scan.dart';
import 'package:screensync/src/sync_store.dart';

void main() {
  late Directory tmp;
  late Directory root;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('sync_scan_test');
    root = Directory('${tmp.path}/Screenshots')..createSync();
  });

  tearDown(() {
    Process.runSync('chmod', ['-R', 'u+rwx', tmp.path]);
    tmp.deleteSync(recursive: true);
  });

  File put(String rel, [String text = 'x']) => File('${root.path}/$rel')
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  test('finds files in nested folders, by their paths inside the folder, '
      'with sizes', () async {
    put('a.png', 'abc');
    put('Trip/day 1/b.png', 'hello');
    final scan = await scanSyncFolder(root);
    expect(scan.ok, isTrue);
    expect(scan.files.keys.toSet(), {'a.png', 'Trip/day 1/b.png'});
    expect(scan.files['Trip/day 1/b.png']!.bytes, 5);
    expect((scan.count, scan.bytes), (2, 8));
  });

  test('an empty folder is empty, and that is known', () async {
    final scan = await scanSyncFolder(root);
    expect(scan.ok, isTrue);
    expect(scan.files, isEmpty);
  });

  test('a folder that is not there is a problem, never "empty"', () async {
    final scan = await scanSyncFolder(Directory('${tmp.path}/nowhere'));
    expect(scan.ok, isFalse);
    expect(scan.problem, SourceProblem.gone);
  });

  test('a folder that cannot be read is a problem, never "empty"', () async {
    put('a.png');
    Process.runSync('chmod', ['000', root.path]);
    final scan = await scanSyncFolder(root);
    expect(scan.problem, SourceProblem.noAccess);
    expect(scan.ok, isFalse);
  });

  test('a folder inside that cannot be read makes the look incomplete: '
      'what was found is there', () async {
    put('a.png');
    put('locked/b.png');
    Process.runSync('chmod', ['000', '${root.path}/locked']);
    final scan = await scanSyncFolder(root);
    expect(scan.problem, isNull);
    expect(scan.complete, isFalse);
    expect(scan.ok, isFalse);
    expect(scan.files.keys, ['a.png']);
  });

  test('leaves out hidden, temporary and half-written files', () async {
    for (final name in [
      '.hidden',
      'a.png.screensync.part',
      'film.mov.crdownload',
      'b.part',
      'c.tmp',
      '~\$report.docx',
      '.git/config',
      'Thumbs.db',
    ]) {
      put(name);
    }
    put('kept.png');
    final scan = await scanSyncFolder(root);
    expect(scan.files.keys, ['kept.png']);
  });

  test('a link to a file inside counts; a link that leaves the folder, a '
      'link to a folder and a dead link do not', () async {
    put('a.png');
    put('sub/b.png');
    final outside = File('${tmp.path}/secret.txt')..writeAsStringSync('s');
    final other = Directory('${tmp.path}/other')..createSync();
    File('${other.path}/c.png').writeAsStringSync('c');
    Link('${root.path}/inside.png').createSync('${root.path}/a.png');
    Link('${root.path}/out.txt').createSync(outside.path);
    Link('${root.path}/otherdir').createSync(other.path);
    Link('${root.path}/loop').createSync(root.path);
    Link('${root.path}/dead.png').createSync('${tmp.path}/none.png');
    final scan = await scanSyncFolder(root);
    expect(scan.ok, isTrue);
    expect(scan.files.keys.toSet(), {'a.png', 'sub/b.png', 'inside.png'});
  });

  test('leaves out the paths it is told to skip', () async {
    put('a.png');
    put('got/b.png');
    final scan = await scanSyncFolder(
      root,
      skip: {syncPathKey('${root.path}/got/b.png')},
    );
    expect(scan.files.keys, ['a.png']);
  });

  test('folders overlap when they are the same or one is in the other', () {
    final a = '${root.path}/a';
    Directory(a).createSync();
    expect(syncFoldersOverlap(root.path, root.path), isTrue);
    expect(syncFoldersOverlap(root.path, '${root.path}/'), isTrue);
    expect(syncFoldersOverlap(root.path, a), isTrue);
    expect(syncFoldersOverlap(a, root.path), isTrue);
    expect(syncFoldersOverlap(a, '${root.path}/ab'), isFalse);
    expect(syncFoldersOverlap(a, '${tmp.path}/else'), isFalse);
    // Through a link, too.
    Link('${tmp.path}/alias').createSync(root.path);
    expect(syncFoldersOverlap('${tmp.path}/alias', a), isTrue);
    expect(
      syncFoldersOverlap('/Data/Shots', '/data/shots/x', foldCase: true),
      isTrue,
    );
    expect(
      syncFoldersOverlap('/Data/Shots', '/data/shots/x', foldCase: false),
      isFalse,
    );
  });

  test('the name and the parent of a folder', () {
    expect(syncFolderName('/sample/Pictures/Screenshots'), 'Screenshots');
    expect(syncFolderName('/sample/Pictures/Screenshots/'), 'Screenshots');
    expect(syncFolderName(r'C:\Pictures\Screenshots'), 'Screenshots');
    expect(syncParentPath('/sample/Pictures/Screenshots'), '/sample/Pictures');
    expect(syncParentPath(r'C:\Pictures\Screenshots'), r'C:\Pictures');
  });
}
