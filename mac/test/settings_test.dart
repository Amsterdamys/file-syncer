import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync_mac/src/settings.dart';

void main() {
  late Directory tmp;
  late SettingsStore store;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('settings_test');
    store = SettingsStore(
      File('${tmp.path}/Application Support/dev.screensync.mac/settings.json'),
      defaultFolder: '/Users/me/Documents/phone-screenshots',
    );
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('missing file → defaults', () async {
    final s = await store.load();
    expect(s.folder, '/Users/me/Documents/phone-screenshots');
    expect(s.askFirst, isFalse);
    expect(s.startAtLogin, isTrue);
    expect(s.showOnReceive, isFalse);
  });

  test('showOnReceive is saved and loaded', () async {
    await store.save(const Settings(folder: '/x', showOnReceive: true));
    expect((await store.load()).showOnReceive, isTrue);
    expect(
      const Settings(folder: '/x').copyWith(showOnReceive: true).showOnReceive,
      isTrue,
    );
  });

  test('save then load returns the same values', () async {
    await store.save(
      const Settings(
        folder: '/Volumes/Big Disk/shots',
        askFirst: true,
        startAtLogin: false,
      ),
    );
    final s = await store.load();
    expect(s.folder, '/Volumes/Big Disk/shots');
    expect(s.askFirst, isTrue);
    expect(s.startAtLogin, isFalse);
  });

  test('save creates the parent folder', () async {
    expect(store.file.parent.existsSync(), isFalse);
    await store.save(const Settings(folder: '/x'));
    expect(store.file.existsSync(), isTrue);
  });

  test('a file that isn\'t valid JSON → defaults', () async {
    store.file.parent.createSync(recursive: true);
    store.file.writeAsStringSync('{"folder": ');
    expect(
      (await store.load()).folder,
      '/Users/me/Documents/phone-screenshots',
    );
  });

  test('missing or wrong-typed values fall back one by one', () async {
    store.file.parent.createSync(recursive: true);
    store.file.writeAsStringSync('{"folder": 7, "askFirst": true}');
    final s = await store.load();
    expect(s.folder, '/Users/me/Documents/phone-screenshots');
    expect(s.askFirst, isTrue);
    expect(s.startAtLogin, isTrue);
  });

  test('copyWith changes only what is given', () {
    const s = Settings(folder: '/a');
    final t = s.copyWith(askFirst: true);
    expect((t.folder, t.askFirst, t.startAtLogin), ('/a', true, true));
  });
}
