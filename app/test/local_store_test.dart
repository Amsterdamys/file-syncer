import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/local_store.dart';

import 'store_helpers.dart';

void main() {
  final seen = DateTime.utc(2026, 12, 14, 10);

  group('The local database', () {
    test('a new one is at the newest version and has no devices', () {
      final store = memoryStore();
      expect(store.schema, LocalStore.newest);
      expect(store.devices('circle'), isEmpty);
    });

    test('keeps a device under its group, with when it was seen', () {
      final store = memoryStore();
      store.saw('circle', id: 'aaaa1111', name: 'Pixel 8', at: seen);
      store.saw('other', id: 'bbbb2222', name: 'MacBook Pro', at: seen);
      final devices = store.devices('circle');
      expect(devices, hasLength(1));
      expect(devices.single.id, 'aaaa1111');
      expect(devices.single.name, 'Pixel 8');
      expect(devices.single.lastSeen, seen);
      expect(devices.single.added, seen);
      expect(devices.single.lastSeen!.isUtc, isTrue);
    });

    test('seen again: the time and the name move, the first time stays', () {
      final store = memoryStore();
      final later = seen.add(const Duration(minutes: 12));
      store.saw('circle', id: 'aaaa1111', name: 'Pixel 8', at: seen);
      store.saw('circle', id: 'aaaa1111', name: 'Pixel 8 Pro', at: later);
      final device = store.devices('circle').single;
      expect(device.name, 'Pixel 8 Pro');
      expect(device.lastSeen, later);
      expect(device.added, seen);
    });

    test('lists the devices in the order they were first seen in', () {
      final store = memoryStore();
      store.saw('circle', id: 'cccc', name: 'C', at: seen);
      store.saw(
        'circle',
        id: 'aaaa',
        name: 'A',
        at: seen.add(const Duration(seconds: 1)),
      );
      store.saw(
        'circle',
        id: 'bbbb',
        name: 'B',
        at: seen.add(const Duration(seconds: 1)),
      );
      // The first one again, later: it stays first.
      store.saw(
        'circle',
        id: 'cccc',
        name: 'C',
        at: seen.add(const Duration(hours: 1)),
      );
      expect(
        [for (final d in store.devices('circle')) d.id],
        ['cccc', 'aaaa', 'bbbb'],
      );
    });

    test('forgets one device, or every device but those of one group', () {
      final store = memoryStore();
      store.saw('circle', id: 'aaaa', name: 'A', at: seen);
      store.saw('circle', id: 'bbbb', name: 'B', at: seen);
      store.saw('old', id: 'cccc', name: 'C', at: seen);
      store.forget('circle', 'aaaa');
      expect([for (final d in store.devices('circle')) d.id], ['bbbb']);
      store.keepOnly('circle');
      expect(store.devices('old'), isEmpty);
      expect(store.devices('circle'), hasLength(1));
      store.keepOnly(null);
      expect(store.devices('circle'), isEmpty);
    });

    test('has only the columns that were agreed: nothing secret', () {
      final store = memoryStore();
      expect(store.columns('known_devices'), [
        'circle',
        'id',
        'name',
        'last_seen',
        'added',
      ]);
    });
  });

  group('The local database in a file', () {
    late Directory dir;
    late File file;
    final lines = <String>[];

    setUp(() {
      dir = Directory.systemTemp.createTempSync('local-store');
      file = File('${dir.path}/data/local.db');
      lines.clear();
      addTearDown(() => dir.deleteSync(recursive: true));
    });

    LocalStore? open() => LocalStore.open(file, log: lines.add);

    test('is made with its folder, and holds what it was given', () {
      final first = open()!;
      first.saw('circle', id: 'aaaa1111', name: 'Pixel 8', at: seen);
      first.close();
      expect(file.existsSync(), isTrue);
      final again = open()!;
      addTearDown(again.close);
      expect(again.devices('circle').single.name, 'Pixel 8');
      expect(again.devices('circle').single.lastSeen, seen);
      expect(lines, isEmpty);
    });

    test('a file of an earlier version is brought up to the newest', () {
      // A database as it was before the first table.
      rawDatabase(file, version: 0).dispose();
      final store = open()!;
      addTearDown(store.close);
      expect(store.schema, LocalStore.newest);
      store.saw('circle', id: 'aaaa1111', name: 'Pixel 8', at: seen);
      expect(store.devices('circle'), hasLength(1));
      expect(lines, isEmpty);
    });

    test('a damaged file is moved aside, not deleted, and one line says '
        'so', () {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync('this is no database at all, ' * 200);
      final store = open()!;
      addTearDown(store.close);
      expect(store.devices('circle'), isEmpty);
      final aside = [
        for (final entry in file.parent.listSync())
          if (entry.path.contains('local.db.damaged-')) entry as File,
      ];
      expect(aside, hasLength(1));
      expect(aside.single.readAsStringSync(), startsWith('this is no'));
      expect(lines, hasLength(1));
      // The line names no folder of the user's.
      expect(lines.single, isNot(contains(dir.path)));
    });

    test('a file of a later version is moved aside too', () {
      rawDatabase(file, version: LocalStore.newest + 5).dispose();
      final store = open()!;
      addTearDown(store.close);
      expect(store.schema, LocalStore.newest);
      expect(
        file.parent.listSync().where((e) => e.path.contains('.damaged-')),
        hasLength(1),
      );
      expect(lines, hasLength(1));
    });

    test('where no file can be made there is no store, and the app goes '
        'on', () {
      // A file where the folder should be.
      File('${dir.path}/data').writeAsStringSync('in the way');
      expect(open(), isNull);
      expect(lines, hasLength(1));
    });
  });
}
