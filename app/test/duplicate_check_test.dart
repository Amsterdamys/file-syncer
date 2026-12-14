import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/duplicate_check.dart';
import 'package:screensync_protocol/protocol.dart';

import 'check_fakes.dart';
import 'fakes.dart' show eventually;

void main() {
  late Directory tmp;
  late Map<String, FakeDevice> devices;
  late SourceDigests digests;
  late int changes;

  /// The devices the check said it could not reach, in that order.
  late List<String> unreached;

  setUp(() {
    unreached = [];
    tmp = Directory.systemTemp.createTempSync('duplicate_check_test');
    devices = {};
    digests = SourceDigests();
    changes = 0;
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  FakeDevice add(FakeDevice device) => devices[device.id] = device;

  FakeDevice at(Uri base) =>
      devices.values.firstWhere((device) => device.base == base);

  CheckNet net({SourceHasher? hasher}) => CheckNet(
    presence: (base, check, items) => at(base).presence(check, items),
    same: (base, check, items) => at(base).same(check, items),
    end: (base, check) async => at(base).ended.add(check),
    hasher: hasher ?? sha256OfFile,
    pollEvery: const Duration(milliseconds: 1),
    busyFor: const Duration(milliseconds: 50),
  );

  /// The design's example: the folder Trip with eight files. The three
  /// last are new (12 bytes), the five first are 1200 bytes together.
  const trip = {
    'Trip/Coast.mov': 600,
    'Trip/Sunset.mov': 400,
    'Trip/Day 1/Beach.jpg': 100,
    'Trip/Day 1/Lake.jpg': 60,
    'Trip/Route.pdf': 40,
    'Trip/Day 2/Trail.jpg': 5,
    'Trip/Day 2/Town.jpg': 4,
    'Trip/Guide.pdf': 3,
  };

  List<int> contentOf(String path, int size) =>
      List.filled(size, path.length % 251);

  List<CheckSource> sourcesOf(Map<String, int> files) => [
    for (final (i, MapEntry(key: path, value: size)) in files.entries.indexed)
      () {
        final file = File('${tmp.path}/src/$path')
          ..createSync(recursive: true)
          ..writeAsBytesSync(contentOf(path, size));
        final slash = path.lastIndexOf('/');
        return CheckSource(
          i,
          file,
          path.substring(slash + 1),
          size,
          folder: slash < 0 ? null : path.substring(0, slash),
        );
      }(),
  ];

  /// What a device holds when it has the first [count] files of [files].
  Map<String, List<int>> having(Map<String, int> files, int count) => {
    for (final MapEntry(key: path, value: size) in files.entries.take(count))
      path: contentOf(path, size),
  };

  CheckTarget target(FakeDevice device, {bool canCheck = true}) => CheckTarget(
    id: device.id,
    name: device.name,
    base: device.base,
    canCheck: canCheck,
  );

  DuplicateCheck checkOf(
    List<CheckSource> sources,
    List<CheckTarget> targets, {
    SourceHasher? hasher,
  }) {
    if (hasher != null) digests = SourceDigests(hasher);
    return DuplicateCheck(
      net: net(hasher: hasher),
      digests: digests,
      sources: sources,
      targets: targets,
      onChanged: () => changes++,
      onUnreachable: unreached.add,
    );
  }

  Future<CheckView> settled(DuplicateCheck check) async {
    await eventually(() => !check.view().checking);
    return check.view();
  }

  group('what matches', () {
    test(
      'the eight files of the example: three are new, five are there',
      () async {
        final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
        final check = checkOf(sourcesOf(trip), [target(mac)])..start();
        final view = await settled(check);
        final device = view.devices.single;
        expect(device.state, DeviceCheckState.done);
        expect(device.findings.map((f) => f.finding), [
          ...List.filled(5, Finding.match),
          ...List.filled(3, Finding.fresh),
        ]);
        expect((device.newCount, device.newBytes), (3, 12));
        expect((device.matchCount, device.matchBytes), (5, 1200));
        // Only the five with a file of their name and size were read and
        // compared.
        expect(digests.read, 5);
        expect(mac.sameCalls.expand((c) => c), hasLength(5));
        expect(mac.ended, hasLength(1));
      },
    );

    test('the same name with another size, or with the same size and '
        'other contents, is another version; nothing is read for the '
        'first', () async {
      final mac = add(
        FakeDevice('mac1', 'MacBook Pro', {
          'Route.pdf': [1, 2, 3],
          'Guide.pdf': [8, 8, 8, 8],
        }),
      );
      final sources = sourcesOf({'Route.pdf': 5, 'Guide.pdf': 4});
      final view = await settled(checkOf(sources, [target(mac)])..start());
      expect(view.devices.single.findings.map((f) => f.finding), [
        Finding.different,
        Finding.different,
      ]);
      expect(view.devices.single.differentCount, 2);
      expect(view.devices.single.newCount, 2);
      expect(view.devices.single.matchCount, 0);
      expect(digests.read, 1);
    });

    test('what the device cannot tell is not checked, with its reason, '
        'and is never among the matches', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)))
        ..unknown['Trip/Route.pdf'] = CheckWhy.conflict
        ..unknown['Trip/Guide.pdf'] = CheckWhy.access;
      final view = await settled(
        checkOf(sourcesOf(trip), [target(mac)])..start(),
      );
      final device = view.devices.single;
      expect(device.state, DeviceCheckState.unverified);
      expect(device.unverified, [4, 7]);
      expect(device.findings[4].why, CheckFailure.conflict);
      expect(device.findings[7].why, CheckFailure.access);
      expect(device.matchCount, 4);
      expect(view.canConfirm, isFalse);
      expect(view.unresolved, isTrue);
    });

    test('a file of this device that cannot be read is not checked', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final sources = sourcesOf(trip);
      final view = await settled(
        checkOf(
          sources,
          [target(mac)],
          hasher: (file, {cancelled, onProgress}) =>
              file.path.endsWith('Coast.mov')
              ? throw const FileSystemException('unreadable')
              : sha256OfFile(file),
        )..start(),
      );
      expect(view.devices.single.unverified, [0]);
      expect(view.devices.single.findings[0].why, CheckFailure.source);
      expect(view.devices.single.matchCount, 4);
    });

    test(
      'a file that is still being read there is asked about again',
      () async {
        final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)))
          ..waits = 2;
        final view = await settled(
          checkOf(sourcesOf(trip), [target(mac)])..start(),
        );
        expect(view.devices.single.matchCount, 5);
        expect(mac.sameCalls, hasLength(3));
      },
    );

    test('the name of a copy is the next number, until the device says '
        'one', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final view = await settled(
        checkOf(sourcesOf(trip), [target(mac)])..start(),
      );
      expect(view.devices.single.copyExample, ('Coast.mov', 'Coast (2).mov'));
      expect(numberedName('Guide.pdf'), 'Guide (2).pdf');
      expect(numberedName('a.tar.gz'), 'a.tar (2).gz');
      expect(numberedName('README'), 'README (2)');
    });
  });

  group('the numbers of the example', () {
    late FakeDevice mac;
    late DuplicateCheck check;

    Future<void> example(int has) async {
      mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, has)));
      check = checkOf(sourcesOf(trip), [target(mac)])..start();
      await settled(check);
    }

    test('copies off: send 3 new files, 12 bytes; 5 are skipped', () async {
      await example(5);
      final view = check.view();
      final device = view.devices.single;
      expect(device.copies, isFalse);
      expect((device.sendCount, device.sendBytes), (3, 12));
      expect((device.skipCount, device.skipBytes), (5, 1200));
      expect((device.copyCount, device.copyBytes), (0, 0));
      expect(
        (view.bytesToSend, view.bytesToSkip, view.bytesInCopies),
        (12, 1200, 0),
      );
      expect(view.bytesNew, 12);
      expect(view.canConfirm, isTrue);
      expect(view.nothingToDo, isFalse);
      expect(view.working.single.id, 'mac1');
    });

    test('copies on: 3 new files and 5 copies travel, 1212 bytes', () async {
      await example(5);
      check.setCopies('mac1', true);
      final view = check.view();
      final device = view.devices.single;
      expect(device.copies, isTrue);
      expect((device.sendCount, device.sendBytes), (8, 1212));
      expect((device.copyCount, device.copyBytes), (5, 1200));
      expect((device.skipCount, device.skipBytes), (0, 0));
      expect((device.newCount, device.newBytes), (3, 12));
      expect(
        (view.bytesToSend, view.bytesToSkip, view.bytesInCopies),
        (1212, 0, 1200),
      );
    });

    test('all eight match, copies off: nothing to do', () async {
      await example(8);
      final view = check.view();
      expect(view.devices.single.matchCount, 8);
      expect(view.devices.single.hasWork, isFalse);
      expect(view.nothingToDo, isTrue);
      expect(view.working, isEmpty);
      expect(view.idle.single.id, 'mac1');
      expect(view.bytesToSend, 0);
    });

    test('all eight match, copies on: all eight travel as copies', () async {
      await example(8);
      check.setCopies('mac1', true);
      final view = check.view();
      expect(view.nothingToDo, isFalse);
      expect((view.devices.single.copyCount, view.bytesToSend), (8, 1212));
      expect(view.bytesNew, 0);
    });
  });

  group('each kind of device', () {
    test('one that never said it can check is not asked', () async {
      final old = add(FakeDevice('pix1', 'Pixel 8'));
      final check = checkOf(sourcesOf(trip), [target(old, canCheck: false)])
        ..start();
      final device = check.view().devices.single;
      expect(device.state, DeviceCheckState.cannotCheck);
      expect(old.requests, 0);
      // Everything goes, the way it always did.
      expect((device.sendCount, device.sendBytes), (8, 1212));
      expect(device.matchCount, 0);
      expect(check.view().canConfirm, isTrue);
    });

    test('one that says it can and then knows no such question ("404") '
        'cannot check: not the same as one that is not there', () async {
      final old = add(FakeDevice('pix1', 'Pixel 8')..old = true);
      final view = await settled(
        checkOf(sourcesOf(trip), [target(old)])..start(),
      );
      expect(view.devices.single.state, DeviceCheckState.cannotCheck);
    });

    test('one that was not found, or does not answer, is offline: the '
        'list can be confirmed, and everything counts as to be sent', () async {
      final ipad = add(FakeDevice('pad1', 'iPad')..away = true);
      final view = await settled(
        checkOf(sourcesOf(trip), [
          const CheckTarget(id: 'mac1', name: 'MacBook Pro'),
          target(ipad),
        ])..start(),
      );
      expect(view.devices.map((d) => d.state), [
        DeviceCheckState.offline,
        DeviceCheckState.offline,
      ]);
      expect(view.canConfirm, isTrue);
      expect(view.devices.first.sendCount, 8);
    });

    test('one that is being asked says how far it is, and which file it '
        'is at', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final gate = Completer<void>();
      final check = checkOf(
        sourcesOf(trip),
        [target(mac)],
        hasher: (file, {cancelled, onProgress}) async {
          if (file.path.endsWith('Sunset.mov')) await gate.future;
          return sha256OfFile(file);
        },
      )..start();
      expect(check.view().devices.single.state, DeviceCheckState.checking);
      expect(check.view().canConfirm, isFalse);
      await eventually(() => check.view().devices.single.current == 1);
      final device = check.view().devices.single;
      expect(device.state, DeviceCheckState.checking);
      // The three new ones are settled; the five others are compared.
      expect((device.checked, device.total), (3, 8));
      expect(device.names[device.current!], 'Sunset.mov');
      gate.complete();
      final view = await settled(check);
      expect(view.devices.single.checked, 8);
      expect(view.devices.single.current, isNull);
    });

    test('one that answers another device\'s name at its address is not '
        'there', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final view = await settled(
        checkOf(sourcesOf(trip), [
          CheckTarget(
            id: 'other',
            name: 'iPad',
            base: mac.base,
            canCheck: true,
          ),
        ])..start(),
      );
      expect(view.devices.single.state, DeviceCheckState.offline);
    });

    test('one that stops answering in the middle is offline, not a device '
        'with files that could not be checked: nothing is asked of the '
        'user, and whoever made the check is told; asking again asks '
        'about everything', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)))
        ..silentFrom = 1;
      final check = checkOf(sourcesOf(trip), [target(mac)])..start();
      var view = await settled(check);
      expect(view.devices.single.state, DeviceCheckState.offline);
      expect(view.devices.single.unverified, isEmpty);
      expect(view.unresolved, isFalse);
      expect(view.canConfirm, isTrue);
      expect(view.devices.single.sendCount, 8);
      expect(unreached, ['mac1']);
      mac
        ..silentFrom = null
        ..presenceCalls.clear();
      check.retry('mac1');
      expect(check.view().devices.single.state, DeviceCheckState.checking);
      view = await settled(check);
      expect(view.devices.single.state, DeviceCheckState.done);
      expect(view.devices.single.matchCount, 5);
      expect(mac.presenceCalls.single, hasLength(8));
    });

    test('one that does not answer at all is offline, and that is told '
        'too', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro')..away = true);
      final view = await settled(
        checkOf(sourcesOf(trip), [target(mac)])..start(),
      );
      expect(view.devices.single.state, DeviceCheckState.offline);
      expect(unreached, ['mac1']);
    });

    test('one that is gone when its unchecked files are asked about again '
        'is offline', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)))
        ..unknown['Trip/Route.pdf'] = CheckWhy.access;
      final check = checkOf(sourcesOf(trip), [target(mac)])..start();
      var view = await settled(check);
      expect(view.devices.single.state, DeviceCheckState.unverified);
      expect(unreached, isEmpty);
      mac.away = true;
      check.retry('mac1');
      view = await settled(check);
      expect(view.devices.single.state, DeviceCheckState.offline);
      expect(view.canConfirm, isTrue);
      expect(unreached, ['mac1']);
    });

    test('a device from before, or one that cannot tell about a file, is '
        'not told as unreachable', () async {
      final old = add(FakeDevice('pix1', 'Pixel 8')..old = true);
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)))
        ..unknown['Trip/Route.pdf'] = CheckWhy.access;
      await settled(
        checkOf(sourcesOf(trip), [target(old), target(mac)])..start(),
      );
      expect(unreached, isEmpty);
    });

    test('a device that was offline and is found is asked then', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final check = checkOf(sourcesOf(trip), [
        const CheckTarget(id: 'mac1', name: 'MacBook Pro'),
      ])..start();
      expect(check.view().devices.single.state, DeviceCheckState.offline);
      check.retarget([target(mac)]);
      final view = await settled(check);
      expect(view.devices.single.state, DeviceCheckState.done);
      expect(view.devices.single.matchCount, 5);
    });
  });

  group('several devices', () {
    test('each file of this device is read once, whatever the number of '
        'devices it is compared on', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final ipad = add(FakeDevice('pad1', 'iPad', having(trip, 2)));
      var reads = 0;
      final check = checkOf(
        sourcesOf(trip),
        [target(mac), target(ipad)],
        hasher: (file, {cancelled, onProgress}) {
          reads++;
          return sha256OfFile(file);
        },
      )..start();
      final view = await settled(check);
      expect(view.of('mac1')!.matchCount, 5);
      expect(view.of('pad1')!.matchCount, 2);
      expect(reads, 5);
    });

    test('a file that changed is read again', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final sources = sourcesOf(trip);
      await settled(checkOf(sources, [target(mac)])..start());
      expect(digests.read, 5);
      sources.first.file
        ..writeAsBytesSync(List.filled(600, 1))
        ..setLastModifiedSync(DateTime(2031));
      final view = await settled(checkOf(sources, [target(mac)])..start());
      expect(digests.read, 6);
      expect(view.devices.single.findings.first.finding, Finding.different);
    });

    test('opposite choices: copies on one device leave the other\'s '
        'matches skipped', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final ipad = add(FakeDevice('pad1', 'iPad', having(trip, 2)));
      final check = checkOf(sourcesOf(trip), [target(mac), target(ipad)])
        ..start();
      await settled(check);
      check.setCopies('pad1', true);
      final view = check.view();
      final onMac = view.of('mac1')!;
      final onPad = view.of('pad1')!;
      expect((onMac.copies, onMac.skipCount, onMac.sendCount), (false, 5, 3));
      expect((onPad.copies, onPad.copyCount, onPad.sendCount), (true, 2, 8));
      expect(onPad.copyBytes, 1000);
      // The same file is new on one and there on the other.
      expect(onMac.findings[2].finding, Finding.match);
      expect(onPad.findings[2].finding, Finding.fresh);
      expect(view.bytesToSend, 12 + 1212);
      expect(view.bytesToSkip, 1200);
      expect(view.bytesInCopies, 1000);
      expect(view.working.map((d) => d.id), ['mac1', 'pad1']);
    });

    test('only the device that needs something is "working"', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 8)));
      final ipad = add(FakeDevice('pad1', 'iPad', having(trip, 2)));
      final view = await settled(
        checkOf(sourcesOf(trip), [target(mac), target(ipad)])..start(),
      );
      expect(view.working.map((d) => d.name), ['iPad']);
      expect(view.idle.map((d) => d.name), ['MacBook Pro']);
      expect(view.nothingToDo, isFalse);
    });
  });

  group('the choice of copies', () {
    test('is off after a check, can only be made once the device was '
        'asked, and is off again after checking again', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)))
        ..unknown['Trip/Guide.pdf'] = CheckWhy.access;
      final check = checkOf(sourcesOf(trip), [target(mac)])..start();
      check.setCopies('mac1', true);
      expect(check.view().devices.single.copies, isFalse, reason: 'checking');
      await settled(check);
      check.setCopies('mac1', true);
      expect(check.view().devices.single.copies, isFalse, reason: 'unverified');
      mac.unknown.clear();
      check.retry();
      await settled(check);
      expect(check.view().devices.single.state, DeviceCheckState.done);
      expect(check.view().devices.single.copies, isFalse);
      final before = changes;
      check.setCopies('mac1', true);
      expect(check.view().devices.single.copies, isTrue);
      expect(changes, before + 1);
      check.setCopies('nobody', true);
      expect(changes, before + 1);
    });
  });

  group('answers that come too late', () {
    test('a check that was ended takes no answer, tells the device to '
        'stop, and reads nothing more', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      mac.hold = Completer<void>();
      final check = checkOf(sourcesOf(trip), [target(mac)])..start();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      check.cancel();
      final before = changes;
      mac.hold!.complete();
      await eventually(() => mac.ended.isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(changes, before);
      expect(check.view().devices.single.matchCount, 0);
      expect(digests.read, 0);
      // And nothing can be chosen on it any more.
      check.setCopies('mac1', true);
      expect(check.view().devices.single.copies, isFalse);
    });

    test(
      'a reading of this device\'s file stops when the check ends',
      () async {
        final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
        var stopped = false;
        final started = Completer<void>();
        final check = checkOf(
          sourcesOf(trip),
          [target(mac)],
          hasher: (file, {cancelled, onProgress}) async {
            if (!started.isCompleted) started.complete();
            while (!(cancelled?.call() ?? false)) {
              await Future<void>.delayed(const Duration(milliseconds: 2));
            }
            stopped = true;
            throw const HashCancelled();
          },
        )..start();
        await started.future;
        check.cancel();
        await eventually(() => stopped);
        await eventually(() => mac.ended.isNotEmpty);
      },
    );

    test('the receiving folder is another when it is asked again: the '
        'whole device is checked anew', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)))
        ..unknown['Trip/Guide.pdf'] = CheckWhy.access;
      final check = checkOf(sourcesOf(trip), [target(mac)])..start();
      await settled(check);
      expect(check.view().devices.single.matchCount, 5);
      // Its folder is another now, and empty.
      mac
        ..place = 'place-2'
        ..files.clear()
        ..unknown.clear();
      check.retry();
      final view = await settled(check);
      expect(view.devices.single.place, 'place-2');
      expect(view.devices.single.matchCount, 0);
      expect(view.devices.single.newCount, 8);
    });
  });

  group('a changed file, and long lists', () {
    test('a file that changed after it was read is noticed', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final sources = sourcesOf(trip);
      final check = checkOf(sources, [target(mac)])..start();
      await settled(check);
      expect(check.sourcesChanged, isFalse);
      sources[1].file.setLastModifiedSync(DateTime(2032));
      expect(check.sourcesChanged, isTrue);
    });

    test(
      'a digest that is forgotten is no longer compared with its file',
      () async {
        final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
        final sources = sourcesOf(trip);
        await settled(checkOf(sources, [target(mac)])..start());
        sources[1].file.setLastModifiedSync(DateTime(2032));
        expect(digests.changed(sources[1].file), isTrue);
        digests.forget(sources[1].file);
        expect(digests.changed(sources[1].file), isFalse);
      },
    );

    test(
      'a new file that has another size than the list says is noticed',
      () async {
        final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
        final sources = sourcesOf(trip);
        final check = checkOf(sources, [target(mac)])..start();
        await settled(check);
        sources[7].file.writeAsBytesSync([1, 2, 3, 4, 5, 6]);
        expect(check.sourcesChanged, isTrue);
      },
    );

    test('1200 files are asked about in three requests, and every one '
        'has its finding', () async {
      final many = {for (var i = 0; i < 1200; i++) 'f$i.bin': 1};
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(many, 150)));
      final view = await settled(
        checkOf(sourcesOf(many), [target(mac)])..start(),
      );
      expect(mac.presenceCalls.map((c) => c.length), [500, 500, 200]);
      expect(mac.sameCalls.map((c) => c.length), [100, 50]);
      expect(view.devices.single.matchCount, 150);
      expect(view.devices.single.newCount, 1050);
      expect(view.devices.single.state, DeviceCheckState.done);
    });

    test('a name longer than any device reads is not asked about, and is '
        'not checked', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro'));
      final file = File('${tmp.path}/x')..writeAsBytesSync([1]);
      final view = await settled(
        checkOf(
          [
            CheckSource(0, file, 'n' * 2000, 1),
            CheckSource(1, file, 'ok.bin', 1),
          ],
          [target(mac)],
        )..start(),
      );
      expect(view.devices.single.findings[0].why, CheckFailure.path);
      expect(view.devices.single.findings[1].finding, Finding.fresh);
      expect(mac.presenceCalls.single.map((i) => i.name), ['ok.bin']);
    });

    test('with no file at all the device is still asked whether it is '
        'there', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro'));
      final view = await settled(checkOf(const [], [target(mac)])..start());
      expect(view.devices.single.state, DeviceCheckState.done);
      expect(view.nothingToDo, isTrue);
    });
  });
}
