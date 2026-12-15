import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/local_store.dart';
import 'package:screensync_protocol/protocol.dart';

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
        'type',
        'folders',
        'checks',
      ]);
    });

    test('a device that was only seen has no type and nothing known of '
        'folders', () {
      final store = memoryStore();
      store.saw('circle', id: 'aaaa1111', name: 'Pixel 8', at: seen);
      final device = store.devices('circle').single;
      expect(device.type, DeviceType.unknown);
      expect(device.folders, isNull);
    });

    test('keeps the type a device said, and that it keeps folders', () {
      final store = memoryStore();
      store.saw(
        'circle',
        id: 'aaaa1111',
        name: 'iPad',
        at: seen,
        type: DeviceType.tablet,
        folders: true,
      );
      final device = store.devices('circle').single;
      expect(device.type, DeviceType.tablet);
      expect(device.folders, isTrue);
    });

    test('a later contact that says nothing of them keeps both; one that '
        'says another type changes it', () {
      final store = memoryStore();
      final later = seen.add(const Duration(minutes: 5));
      store.saw(
        'circle',
        id: 'aaaa1111',
        name: 'iPad',
        at: seen,
        type: DeviceType.phone,
        folders: true,
      );
      store.saw('circle', id: 'aaaa1111', name: 'iPad', at: later);
      var device = store.devices('circle').single;
      expect(device.lastSeen, later);
      expect(device.type, DeviceType.phone);
      expect(device.folders, isTrue);
      store.saw(
        'circle',
        id: 'aaaa1111',
        name: 'iPad',
        at: later,
        type: DeviceType.tablet,
      );
      device = store.devices('circle').single;
      expect(device.type, DeviceType.tablet);
      expect(device.folders, isTrue);
    });

    test('two devices of one name keep each their own type', () {
      final store = memoryStore();
      store.saw(
        'circle',
        id: 'aaaa1111',
        name: 'Desk',
        at: seen,
        type: DeviceType.pc,
      );
      store.saw(
        'circle',
        id: 'bbbb2222',
        name: 'Desk',
        at: seen,
        type: DeviceType.tablet,
      );
      expect(
        {for (final d in store.devices('circle')) d.id: d.type},
        {'aaaa1111': DeviceType.pc, 'bbbb2222': DeviceType.tablet},
      );
    });

    test('a type in the file that this version does not know is not '
        'known', () {
      final dir = Directory.systemTemp.createTempSync('local-store-type');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/local.db');
      LocalStore.open(file, log: (_) {})!
        ..saw('circle', id: 'aaaa1111', name: 'Desk', at: seen)
        ..close();
      rawDatabase(file, version: LocalStore.newest)
        ..execute("UPDATE known_devices SET type = 'watch', folders = 7")
        ..dispose();
      final store = LocalStore.open(file, log: (_) {})!;
      addTearDown(store.close);
      expect(store.devices('circle').single.type, DeviceType.unknown);
      expect(store.devices('circle').single.folders, isNull);
    });
  });

  group('The order of the devices in the local database', () {
    test('none is saved at first', () {
      final store = memoryStore();
      expect(store.order('circle'), isEmpty);
    });

    test('keeps the ids in their order, each group its own', () {
      final store = memoryStore();
      store.setOrder('circle', ['cccc', 'aaaa', 'bbbb']);
      store.setOrder('other', ['bbbb', 'aaaa']);
      expect(store.order('circle'), ['cccc', 'aaaa', 'bbbb']);
      expect(store.order('other'), ['bbbb', 'aaaa']);
    });

    test('a new order takes the place of the one before, whole', () {
      final store = memoryStore();
      store.setOrder('circle', ['cccc', 'aaaa', 'bbbb']);
      store.setOrder('circle', ['aaaa', 'cccc']);
      expect(store.order('circle'), ['aaaa', 'cccc']);
    });

    test('an id that stands twice is kept once, at its first place', () {
      final store = memoryStore();
      store.setOrder('circle', ['bbbb', 'aaaa', 'bbbb', 'cccc']);
      expect(store.order('circle'), ['bbbb', 'aaaa', 'cccc']);
    });

    test('holds ids and places, and nothing else', () {
      final store = memoryStore();
      expect(store.columns('device_order'), ['circle', 'id', 'place']);
    });

    test('says nothing of the devices themselves: when one was first '
        'seen stays as it was', () {
      final store = memoryStore();
      store.saw('circle', id: 'aaaa', name: 'Pixel 8', at: seen);
      store.saw(
        'circle',
        id: 'bbbb',
        name: 'MacBook Pro',
        at: seen.add(const Duration(seconds: 1)),
      );
      store.setOrder('circle', ['bbbb', 'aaaa']);
      final devices = store.devices('circle');
      expect([for (final d in devices) d.id], ['aaaa', 'bbbb']);
      expect(devices.first.added, seen);
    });

    test('a forgotten device leaves the order; the others keep theirs', () {
      final store = memoryStore();
      store.setOrder('circle', ['cccc', 'aaaa', 'bbbb']);
      store.setOrder('other', ['aaaa']);
      store.forget('circle', 'aaaa');
      expect(store.order('circle'), ['cccc', 'bbbb']);
      expect(store.order('other'), ['aaaa']);
    });

    test('the orders of the groups that were left go with their devices', () {
      final store = memoryStore();
      store.setOrder('circle', ['cccc', 'aaaa']);
      store.setOrder('old', ['bbbb', 'aaaa']);
      store.keepOnly('circle');
      expect(store.order('old'), isEmpty);
      expect(store.order('circle'), ['cccc', 'aaaa']);
      store.keepOnly(null);
      expect(store.order('circle'), isEmpty);
    });

    test('a write that fails leaves the order that was saved before', () {
      final store = memoryStore();
      store.setOrder('circle', ['cccc', 'aaaa']);
      store.failNextWrite();
      expect(
        () => store.setOrder('circle', ['aaaa', 'cccc']),
        throwsA(anything),
      );
      expect(store.order('circle'), ['cccc', 'aaaa']);
      // And the next one goes through.
      store.setOrder('circle', ['aaaa', 'cccc']);
      expect(store.order('circle'), ['aaaa', 'cccc']);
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

    test('a file of the version before types (schema 1) opens, keeps its '
        'devices and their times, and has room for the type and the '
        'folders from then on', () {
      final old = rawDatabase(file, version: 0);
      old.execute('''
        CREATE TABLE known_devices (
          circle TEXT NOT NULL,
          id TEXT NOT NULL,
          name TEXT NOT NULL,
          last_seen INTEGER,
          added INTEGER NOT NULL,
          PRIMARY KEY (circle, id)
        )
      ''');
      final ms = seen.millisecondsSinceEpoch;
      old.execute(
        'INSERT INTO known_devices VALUES (?, ?, ?, ?, ?), (?, ?, ?, ?, ?)',
        <Object?>['circle', 'aaaa1111', 'Pixel 8', ms, ms] +
            ['circle', 'bbbb2222', 'MacBook Pro', null, ms + 1],
      );
      old.execute('PRAGMA user_version = 1');
      old.dispose();

      final store = open()!;
      addTearDown(store.close);
      expect(lines, isEmpty, reason: 'nothing was moved aside');
      expect(store.schema, LocalStore.newest);
      final devices = store.devices('circle');
      expect([for (final d in devices) d.name], ['Pixel 8', 'MacBook Pro']);
      expect(devices.first.lastSeen, seen);
      expect(devices.last.lastSeen, isNull);
      expect(devices.first.type, DeviceType.unknown);
      expect(devices.first.folders, isNull);
      store.saw(
        'circle',
        id: 'aaaa1111',
        name: 'Pixel 8',
        at: seen,
        type: DeviceType.phone,
        folders: true,
      );
      expect(store.devices('circle').first.type, DeviceType.phone);
      expect(store.devices('circle').first.folders, isTrue);
      expect(store.devices('circle').first.added, seen);
    });

    test('a file of the version before the check for duplicates (schema '
        '2) opens, keeps what it knows, and has room for "can check"', () {
      final old = rawDatabase(file, version: 0);
      old.execute('''
        CREATE TABLE known_devices (
          circle TEXT NOT NULL,
          id TEXT NOT NULL,
          name TEXT NOT NULL,
          last_seen INTEGER,
          added INTEGER NOT NULL,
          type TEXT,
          folders INTEGER,
          PRIMARY KEY (circle, id)
        )
      ''');
      final ms = seen.millisecondsSinceEpoch;
      old.execute(
        'INSERT INTO known_devices VALUES (?, ?, ?, ?, ?, ?, ?)',
        <Object?>['circle', 'aaaa1111', 'iPad', ms, ms, 'tablet', 1],
      );
      old.execute('PRAGMA user_version = 2');
      old.dispose();

      final store = open()!;
      addTearDown(store.close);
      expect(lines, isEmpty, reason: 'nothing was moved aside');
      expect(store.schema, LocalStore.newest);
      final device = store.devices('circle').single;
      expect(device.type, DeviceType.tablet);
      expect(device.folders, isTrue);
      expect(device.checks, isNull);
      store.saw('circle', id: 'aaaa1111', name: 'iPad', at: seen, checks: true);
      expect(store.devices('circle').single.checks, isTrue);
      // A contact that says nothing of it keeps it.
      store.saw('circle', id: 'aaaa1111', name: 'iPad', at: seen);
      expect(store.devices('circle').single.checks, isTrue);
      expect(store.devices('circle').single.folders, isTrue);
    });

    test('a file of the version before the order of the devices (schema '
        '3) opens, keeps its devices as they were, and has no order yet', () {
      final old = rawDatabase(file, version: 0);
      old.execute('''
        CREATE TABLE known_devices (
          circle TEXT NOT NULL,
          id TEXT NOT NULL,
          name TEXT NOT NULL,
          last_seen INTEGER,
          added INTEGER NOT NULL,
          type TEXT,
          folders INTEGER,
          checks INTEGER,
          PRIMARY KEY (circle, id)
        )
      ''');
      final ms = seen.millisecondsSinceEpoch;
      old.execute(
        'INSERT INTO known_devices VALUES (?, ?, ?, ?, ?, ?, ?, ?), '
        '(?, ?, ?, ?, ?, ?, ?, ?)',
        <Object?>['circle', 'aaaa1111', 'iPad', ms, ms, 'tablet', 1, 1] +
            [
              'circle',
              'bbbb2222',
              'MacBook Pro',
              ms + 5,
              ms + 1,
              'pc',
              1,
              null,
            ],
      );
      old.execute('PRAGMA user_version = 3');
      old.dispose();

      final store = open()!;
      addTearDown(store.close);
      expect(lines, isEmpty, reason: 'nothing was moved aside');
      expect(store.schema, LocalStore.newest);
      final devices = store.devices('circle');
      expect([for (final d in devices) d.name], ['iPad', 'MacBook Pro']);
      expect(devices.first.added, seen);
      expect(devices.first.lastSeen, seen);
      expect(devices.first.type, DeviceType.tablet);
      expect(devices.first.checks, isTrue);
      expect(devices.last.added, seen.add(const Duration(milliseconds: 1)));
      expect(store.order('circle'), isEmpty);
      store.setOrder('circle', ['bbbb2222', 'aaaa1111']);
      expect(store.order('circle'), ['bbbb2222', 'aaaa1111']);
    });

    test('the order is there when the file is opened again', () {
      final first = open()!;
      first.setOrder('circle', ['bbbb2222', 'aaaa1111']);
      first.close();
      final again = open()!;
      addTearDown(again.close);
      expect(again.order('circle'), ['bbbb2222', 'aaaa1111']);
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
