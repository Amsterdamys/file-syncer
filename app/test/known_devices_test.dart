import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/known_devices.dart';
import 'package:screensync/src/local_store.dart';
import 'package:screensync_protocol/protocol.dart';

import 'store_helpers.dart';

void main() {
  final seen = DateTime.utc(2026, 12, 14, 10);

  group('Known devices', () {
    test('without a database they live in memory', () {
      final known = KnownDevices();
      expect(known.of('circle'), isEmpty);
      known.saw('circle', id: 'aaaa1111', name: 'Pixel 8', at: seen);
      expect(known.of('circle').single.name, 'Pixel 8');
      expect(known.of('circle').single.lastSeen, seen);
      expect(known.of('other'), isEmpty);
    });

    test('with a database they are there after a restart', () {
      final store = memoryStore();
      KnownDevices(store: store)
        ..saw('circle', id: 'aaaa1111', name: 'Pixel 8', at: seen)
        ..saw('circle', id: 'bbbb2222', name: 'MacBook Pro', at: seen);
      final again = KnownDevices(store: store);
      expect(
        [for (final d in again.of('circle')) d.name],
        ['Pixel 8', 'MacBook Pro'],
      );
    });

    test('a device seen again has its new name and time, in its old '
        'place', () {
      final known = KnownDevices(store: memoryStore());
      final later = seen.add(const Duration(hours: 2));
      known
        ..saw('circle', id: 'aaaa1111', name: 'Pixel 8', at: seen)
        ..saw('circle', id: 'bbbb2222', name: 'MacBook Pro', at: seen)
        ..saw('circle', id: 'aaaa1111', name: 'Pixel 8 Pro', at: later);
      final first = known.of('circle').first;
      expect(first.name, 'Pixel 8 Pro');
      expect(first.lastSeen, later);
      expect(first.added, seen);
      expect(known.byId('circle')['bbbb2222']!.lastSeen, seen);
    });

    test('the type a device said, and that it keeps folders, are there '
        'after a restart, and stay when a later contact says nothing of '
        'them', () {
      final store = memoryStore();
      final later = seen.add(const Duration(hours: 2));
      KnownDevices(store: store)
        ..saw(
          'circle',
          id: 'aaaa1111',
          name: 'iPad',
          at: seen,
          type: DeviceType.tablet,
          folders: true,
        )
        ..saw('circle', id: 'bbbb2222', name: 'Pixel 8', at: seen)
        // Its files arrived: that says who, and nothing of its type.
        ..saw('circle', id: 'aaaa1111', name: 'iPad', at: later);
      final again = KnownDevices(store: store).byId('circle');
      expect(again['aaaa1111']!.type, DeviceType.tablet);
      expect(again['aaaa1111']!.folders, isTrue);
      expect(again['aaaa1111']!.lastSeen, later);
      expect(again['bbbb2222']!.type, DeviceType.unknown);
      expect(again['bbbb2222']!.folders, isNull);
    });

    test('that a device can check for duplicates is there after a '
        'restart, and stays when a later contact says nothing of it', () {
      final store = memoryStore();
      KnownDevices(store: store)
        ..saw('circle', id: 'aaaa1111', name: 'iPad', at: seen, checks: true)
        ..saw('circle', id: 'bbbb2222', name: 'Pixel 8', at: seen)
        ..saw('circle', id: 'aaaa1111', name: 'iPad', at: seen);
      final again = KnownDevices(store: store).byId('circle');
      expect(again['aaaa1111']!.checks, isTrue);
      expect(again['bbbb2222']!.checks, isNull);
      final memory = KnownDevices()
        ..saw('circle', id: 'aaaa1111', name: 'iPad', at: seen, checks: true)
        ..saw('circle', id: 'aaaa1111', name: 'iPad', at: seen);
      expect(memory.of('circle').single.checks, isTrue);
    });

    test('in memory alone it is the same', () {
      final known = KnownDevices()
        ..saw(
          'circle',
          id: 'aaaa1111',
          name: 'Desk',
          at: seen,
          type: DeviceType.pc,
          folders: true,
        )
        ..saw('circle', id: 'aaaa1111', name: 'Desk', at: seen);
      expect(known.of('circle').single.type, DeviceType.pc);
      expect(known.of('circle').single.folders, isTrue);
      known.saw(
        'circle',
        id: 'aaaa1111',
        name: 'Desk',
        at: seen,
        type: DeviceType.tablet,
      );
      expect(known.of('circle').single.type, DeviceType.tablet);
      expect(known.of('circle').single.folders, isTrue);
    });

    test('one device is forgotten, or all but those of one circle', () {
      final store = memoryStore();
      final known = KnownDevices(store: store)
        ..saw('old', id: 'aaaa1111', name: 'Pixel 8', at: seen)
        ..saw('old', id: 'bbbb2222', name: 'MacBook Pro', at: seen)
        ..saw('new', id: 'cccc3333', name: 'iPad', at: seen);
      known.forget('old', 'aaaa1111');
      expect(known.of('old').single.id, 'bbbb2222');
      known.keepOnly('new');
      expect(known.of('old'), isEmpty);
      expect(known.of('new'), hasLength(1));
      expect(store.devices('old'), isEmpty);
      expect(store.devices('new'), hasLength(1));
    });

    test('a database that stops working is said once, and the devices go '
        'on in memory', () {
      final lines = <String>[];
      final store = LocalStore.memory();
      final known = KnownDevices(store: store, log: lines.add)
        ..saw('circle', id: 'aaaa1111', name: 'Pixel 8', at: seen);
      store.close();
      known
        ..saw('circle', id: 'bbbb2222', name: 'MacBook Pro', at: seen)
        ..saw('circle', id: 'cccc3333', name: 'iPad', at: seen);
      expect(known.of('circle'), hasLength(3));
      known.keepOnly(null);
      expect(known.of('circle'), isEmpty);
      expect(lines, hasLength(1));
    });

    test('no order of the devices is saved at first', () {
      expect(KnownDevices().order('circle'), isNull);
      expect(KnownDevices(store: memoryStore()).order('circle'), isNull);
    });

    test('the order of the devices is there after a restart, each '
        'circle its own', () {
      final store = memoryStore();
      final known = KnownDevices(store: store);
      expect(known.saveOrder('circle', ['bbbb2222', 'aaaa1111']), isTrue);
      expect(known.order('circle'), ['bbbb2222', 'aaaa1111']);
      expect(known.order('other'), isNull);
      final again = KnownDevices(store: store);
      expect(again.order('circle'), ['bbbb2222', 'aaaa1111']);
      expect(again.order('other'), isNull);
    });

    test('without a database the order lives in memory', () {
      final known = KnownDevices();
      expect(known.saveOrder('circle', ['bbbb2222', 'aaaa1111']), isTrue);
      expect(known.order('circle'), ['bbbb2222', 'aaaa1111']);
    });

    test('an order that cannot be written is not taken: the one before '
        'stays, and the next try can go through', () {
      final lines = <String>[];
      final store = memoryStore();
      final known = KnownDevices(store: store, log: lines.add)
        ..saw('circle', id: 'aaaa1111', name: 'Pixel 8', at: seen);
      expect(known.saveOrder('circle', ['bbbb2222', 'aaaa1111']), isTrue);
      store.failNextWrite();
      expect(known.saveOrder('circle', ['aaaa1111', 'bbbb2222']), isFalse);
      expect(known.order('circle'), ['bbbb2222', 'aaaa1111']);
      expect(store.order('circle'), ['bbbb2222', 'aaaa1111']);
      // The database is still used: the next try is written.
      expect(known.saveOrder('circle', ['aaaa1111', 'bbbb2222']), isTrue);
      expect(store.order('circle'), ['aaaa1111', 'bbbb2222']);
      expect(known.of('circle'), hasLength(1));
    });

    test('a forgotten device leaves the order, and the order of a circle '
        'that was left goes with it', () {
      final store = memoryStore();
      final known = KnownDevices(store: store)
        ..saveOrder('old', ['aaaa1111', 'bbbb2222'])
        ..saveOrder('new', ['cccc3333', 'aaaa1111']);
      known.forget('new', 'cccc3333');
      expect(known.order('new'), ['aaaa1111']);
      expect(known.order('old'), ['aaaa1111', 'bbbb2222']);
      known.keepOnly('new');
      expect(known.order('old'), isNull);
      expect(known.order('new'), ['aaaa1111']);
      expect(store.order('old'), isEmpty);
      expect(KnownDevices(store: store).order('new'), ['aaaa1111']);
    });

    test('the order holds each id once', () {
      final known = KnownDevices();
      known.saveOrder('circle', ['bbbb2222', 'aaaa1111', 'bbbb2222']);
      expect(known.order('circle'), ['bbbb2222', 'aaaa1111']);
    });

    test('beside the settings file: local.db in the same folder', () {
      final dir = Directory.systemTemp.createTempSync('known');
      addTearDown(() => dir.deleteSync(recursive: true));
      final settings = File('${dir.path}/app/settings.json');
      final lines = <String>[];
      final known = KnownDevices.beside(settings, log: lines.add);
      known.saw('circle', id: 'aaaa1111', name: 'Pixel 8', at: seen);
      known.close();
      expect(File('${dir.path}/app/local.db').existsSync(), isTrue);
      final again = KnownDevices.beside(settings, log: lines.add);
      addTearDown(again.close);
      expect(again.of('circle').single.name, 'Pixel 8');
      expect(lines, isEmpty);
    });

    test('beside a settings file whose folder cannot hold a database: in '
        'memory', () {
      final dir = Directory.systemTemp.createTempSync('known');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/app').writeAsStringSync('in the way');
      final lines = <String>[];
      final known = KnownDevices.beside(
        File('${dir.path}/app/settings.json'),
        log: lines.add,
      );
      known.saw('circle', id: 'aaaa1111', name: 'Pixel 8', at: seen);
      expect(known.of('circle'), hasLength(1));
      expect(lines, hasLength(1));
    });
  });

  group('How long ago a device was seen', () {
    final now = DateTime.utc(2026, 12, 14, 12);
    SeenAgo? ago(Duration before) => seenAgo(now, now.subtract(before));

    test('never: nothing to say', () {
      expect(seenAgo(now, null), isNull);
    });

    test('under a minute is just now', () {
      expect(ago(Duration.zero)!.unit, SeenUnit.justNow);
      expect(ago(const Duration(seconds: 59))!.unit, SeenUnit.justNow);
    });

    test('minutes up to an hour', () {
      expect(ago(const Duration(seconds: 60)), _is(SeenUnit.minutes, 1));
      expect(ago(const Duration(minutes: 12)), _is(SeenUnit.minutes, 12));
      expect(
        ago(const Duration(minutes: 59, seconds: 59)),
        _is(SeenUnit.minutes, 59),
      );
    });

    test('hours up to a day', () {
      expect(ago(const Duration(minutes: 60)), _is(SeenUnit.hours, 1));
      expect(
        ago(const Duration(hours: 23, minutes: 59)),
        _is(SeenUnit.hours, 23),
      );
    });

    test('days up to a week', () {
      expect(ago(const Duration(hours: 24)), _is(SeenUnit.days, 1));
      expect(ago(const Duration(days: 6, hours: 23)), _is(SeenUnit.days, 6));
    });

    test('from a week on, the day it was seen', () {
      final result = ago(const Duration(days: 7))!;
      expect(result.unit, SeenUnit.date);
      expect(result.count, 0);
      expect(result.date, now.subtract(const Duration(days: 7)));
      expect(ago(const Duration(days: 400))!.unit, SeenUnit.date);
    });

    test('only a date carries one', () {
      expect(ago(const Duration(minutes: 5))!.date, isNull);
    });

    test('seen in the future (the clock was set back) is just now', () {
      expect(
        seenAgo(now, now.add(const Duration(hours: 3)))!.unit,
        SeenUnit.justNow,
      );
    });

    test('a local time and a UTC one are the same moment', () {
      final local = now.subtract(const Duration(minutes: 5)).toLocal();
      expect(seenAgo(now, local), _is(SeenUnit.minutes, 5));
    });
  });
}

Matcher _is(SeenUnit unit, int count) => isA<SeenAgo>()
    .having((a) => a.unit, 'unit', unit)
    .having((a) => a.count, 'count', count);
