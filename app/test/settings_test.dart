import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync_protocol/protocol.dart';

void main() {
  late Directory tmp;
  late SettingsStore store;
  var made = 0;

  setUp(() {
    made = 0;
    tmp = Directory.systemTemp.createTempSync('settings_test');
    store = SettingsStore(
      File('${tmp.path}/Application Support/dev.screensync.mac/settings.json'),
      defaultFolder: '/Users/me/Documents/phone-screenshots',
      defaultName: () async => "Jordan's MacBook Pro",
      newId: () => 'id${++made}',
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

  group('a device where arrived files are shown by default (a Windows PC, '
      'which has no notifications)', () {
    late SettingsStore showing;

    setUp(() {
      showing = SettingsStore(
        store.file,
        defaultFolder: r'C:\Users\sample\Downloads\File Syncer',
        defaultName: () async => 'SAMPLE-PC',
        newId: () => 'id${++made}',
        defaultShowOnReceive: true,
      );
    });

    test('a new device shows them', () async {
      expect((await showing.load()).showOnReceive, isTrue);
    });

    test('what the user chose stays: switched off, it is off at the next '
        'start', () async {
      final first = await showing.load();
      await showing.save(first.copyWith(showOnReceive: false));
      expect((await showing.load()).showOnReceive, isFalse);
    });

    test('a file that says nothing about it, or nonsense: shown', () async {
      await store.file.parent.create(recursive: true);
      await store.file.writeAsString('{"id":"a1","name":"PC","folder":"/x"}');
      expect((await showing.load()).showOnReceive, isTrue);
      await store.file.writeAsString(
        '{"id":"a1","name":"PC","folder":"/x","showOnReceive":"yes"}',
      );
      expect((await showing.load()).showOnReceive, isTrue);
    });
  });

  group('a device that gives the app one folder and stops it off screen (an '
      'iPhone, an iPad)', () {
    const folder = '/var/mobile/Containers/Data/Application/NOW/Documents';
    late SettingsStore own;

    setUp(() {
      own = SettingsStore(
        store.file,
        defaultFolder: folder,
        defaultName: () async => 'iPad',
        newId: () => 'id${++made}',
        fixedFolder: true,
        canBackground: false,
      );
    });

    Future<void> write(Map<String, Object?> values) async {
      await own.file.parent.create(recursive: true);
      await own.file.writeAsString(jsonEncode(values));
    }

    test('the folder is the one of this start, whatever the file says: the '
        'system moves it between installs', () async {
      await write({
        'id': 'a1b2c3d4',
        'name': 'iPad',
        'code': '483920',
        'folder': '/var/mobile/Containers/Data/Application/THEN/Documents',
      });
      expect((await own.load()).folder, folder);
    });

    test('it never receives in the background: not at first, and not when '
        'the file says so', () async {
      expect((await own.load()).background, isFalse);
      await write({
        'id': 'a1b2c3d4',
        'name': 'iPad',
        'code': '483920',
        'background': true,
      });
      expect((await own.load()).background, isFalse);
    });

    test('everything else is kept as on any device', () async {
      final first = await own.load();
      await own.save(first.copyWith(name: 'Kitchen iPad', askFirst: true));
      final again = await own.load();
      expect(again.name, 'Kitchen iPad');
      expect(again.askFirst, isTrue);
      expect(again.id, first.id);
      expect(again.code, first.code);
    });
  });

  test('photo thumbnails in Activity: on until the user turns them off, '
      'saved and loaded, and on for a file that says nothing or '
      'nonsense', () async {
    expect(const Settings(folder: '/x').activityThumbnails, isTrue);
    expect((await store.load()).activityThumbnails, isTrue);
    await store.save(
      const Settings(folder: '/x').copyWith(activityThumbnails: false),
    );
    expect((await store.load()).activityThumbnails, isFalse);
    expect(
      store.file.readAsStringSync(),
      contains('"activityThumbnails":false'),
    );
    // Another setting saved later keeps it.
    await store.save((await store.load()).copyWith(askFirst: true));
    expect((await store.load()).activityThumbnails, isFalse);
    store.file.writeAsStringSync(
      '{"id":"a1","name":"PC","folder":"/x","activityThumbnails":"no"}',
    );
    expect((await store.load()).activityThumbnails, isTrue);
  });

  test(
    'what keeps the app running on a HONOR is told until it was seen',
    () async {
      expect((await store.load()).keepRunningSeen, isFalse);
      await store.save(
        const Settings(folder: '/x').copyWith(keepRunningSeen: true),
      );
      await store.save((await store.load()).copyWith(askFirst: true));
      expect((await store.load()).keepRunningSeen, isTrue);
      store.file.writeAsStringSync(
        '{"id":"a1","name":"PC","folder":"/x","keepRunningSeen":"yes"}',
      );
      expect((await store.load()).keepRunningSeen, isFalse);
    },
  );

  test('Recent files as squares: a list until the user chooses, saved and '
      'loaded, and a list for a file that says nothing or nonsense', () async {
    expect(const Settings(folder: '/x').recentSquares, isFalse);
    expect((await store.load()).recentSquares, isFalse);
    await store.save(
      const Settings(folder: '/x').copyWith(recentSquares: true),
    );
    expect((await store.load()).recentSquares, isTrue);
    // Another setting saved later keeps it.
    await store.save((await store.load()).copyWith(askFirst: true));
    expect((await store.load()).recentSquares, isTrue);
    store.file.writeAsStringSync(
      '{"id":"a1","name":"PC","folder":"/x","recentSquares":"yes"}',
    );
    expect((await store.load()).recentSquares, isFalse);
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

  group('the type of this device', () {
    test('a computer starts as a PC, and a phone as a phone: so does an '
        'iPad, which is a phone until its user says otherwise', () {
      expect(defaultDeviceType(computer: true), DeviceType.pc);
      expect(defaultDeviceType(computer: false), DeviceType.phone);
    });

    test('a store that is told nothing is a phone\'s; a new device has the '
        'type of its store', () async {
      expect((await store.load()).deviceType, DeviceType.phone);
      final computer = SettingsStore(
        File('${tmp.path}/computer/settings.json'),
        defaultFolder: '/x',
        defaultName: () async => 'MacBook Pro',
        defaultType: defaultDeviceType(computer: true),
      );
      expect((await computer.load()).deviceType, DeviceType.pc);
    });

    test('a settings file from before types has the default too', () async {
      store.file.parent.createSync(recursive: true);
      store.file.writeAsStringSync('{"id": "a1", "name": "Pixel 8"}');
      expect((await store.load()).deviceType, DeviceType.phone);
    });

    test('what the user chose is saved and read back, through a rename '
        'too', () async {
      final first = await store.load();
      await store.save(first.copyWith(deviceType: DeviceType.tablet));
      final again = await store.load();
      expect(again.deviceType, DeviceType.tablet);
      expect(again.copyWith(name: 'Tablet').deviceType, DeviceType.tablet);
      expect(jsonDecode(store.file.readAsStringSync())['deviceType'], 'tablet');
    });

    test('a word in the file that is no type, "unknown" too, counts as '
        'none: the default', () async {
      for (final word in ['"watch"', '"unknown"', '7', 'null', '"Tablet"']) {
        store.file.parent.createSync(recursive: true);
        store.file.writeAsStringSync(
          '{"id": "a1", "name": "Pixel 8", "deviceType": $word}',
        );
        expect((await store.load()).deviceType, DeviceType.phone, reason: word);
      }
    });

    test('a device never has the type "unknown": a copy asked for it keeps '
        'what it had', () {
      const s = Settings(folder: '/a', deviceType: DeviceType.pc);
      expect(
        s.copyWith(deviceType: DeviceType.unknown).deviceType,
        DeviceType.pc,
      );
    });
  });

  test('copyWith changes only what is given', () {
    const s = Settings(folder: '/a');
    final t = s.copyWith(askFirst: true);
    expect((t.folder, t.askFirst, t.startAtLogin), ('/a', true, true));
  });

  test('first load makes an id and takes the default name, and saves '
      'them', () async {
    final s = await store.load();
    expect(s.id, 'id1');
    expect(s.name, "Jordan's MacBook Pro");
    expect(s.me, const Peer(id: 'id1', name: "Jordan's MacBook Pro"));
    final onDisk = jsonDecode(store.file.readAsStringSync()) as Map;
    expect(onDisk['id'], 'id1');
    expect(onDisk['name'], "Jordan's MacBook Pro");
  });

  test('a second load returns the same id', () async {
    final first = await store.load();
    final second = await store.load();
    expect(second.id, first.id);
    expect(made, 1);
  });

  test('the old Mac file keeps its values and gains id and name', () async {
    store.file.parent.createSync(recursive: true);
    store.file.writeAsStringSync(
      '{"folder":"/Users/me/Documents/phone-screenshots","askFirst":true,'
      '"startAtLogin":false,"showOnReceive":true}',
    );
    final s = await store.load();
    expect(
      (s.folder, s.askFirst, s.startAtLogin, s.showOnReceive),
      ('/Users/me/Documents/phone-screenshots', true, false, true),
    );
    expect(s.id, 'id1');
    expect(s.name, "Jordan's MacBook Pro");
    final again = await store.load();
    expect(
      (again.askFirst, again.startAtLogin, again.id),
      (true, false, 'id1'),
    );
  });

  test('a default name that is blank or too long is cleaned', () async {
    final blank = SettingsStore(
      File('${tmp.path}/a.json'),
      defaultFolder: '/x',
      defaultName: () async => '  ',
    );
    expect((await blank.load()).name, 'This device');
    final long = SettingsStore(
      File('${tmp.path}/b.json'),
      defaultFolder: '/x',
      defaultName: () async => 'n' * 50,
    );
    expect((await long.load()).name, 'n' * 30);
  });

  test('a default name that can\'t be read → "This device"', () async {
    final broken = SettingsStore(
      File('${tmp.path}/c.json'),
      defaultFolder: '/x',
      defaultName: () async => throw StateError('no name'),
    );
    expect((await broken.load()).name, 'This device');
  });

  test('target round-trips with and without an address', () async {
    final s = await store.load();
    await store.save(
      s.copyWith(
        target: SavedDevice(
          id: 'ab12',
          name: 'Xiaomi 11T Pro',
          address: Uri.parse('http://192.168.0.20:8765'),
        ),
      ),
    );
    final withAddress = (await store.load()).target!;
    expect(withAddress.id, 'ab12');
    expect(withAddress.name, 'Xiaomi 11T Pro');
    expect(withAddress.address, Uri.parse('http://192.168.0.20:8765'));

    await store.save(
      s.copyWith(
        target: const SavedDevice(id: 'cd34', name: 'PC'),
      ),
    );
    final without = (await store.load()).target!;
    expect((without.id, without.name, without.address), ('cd34', 'PC', null));
  });

  test('an address over https, where a device of version 2 answers, is '
      'kept', () async {
    final s = await store.load();
    await store.save(
      s.copyWith(
        target: SavedDevice(
          id: 'ab12',
          name: 'Pixel 8',
          address: Uri.parse('https://192.168.0.20:8765'),
        ),
      ),
    );
    expect(
      (await store.load()).target!.address,
      Uri.parse('https://192.168.0.20:8765'),
    );
  });

  test('a broken target is dropped, a broken address only loses the '
      'address', () async {
    store.file.parent.createSync(recursive: true);
    store.file.writeAsStringSync('{"id":"me","name":"Mac","target":{"id":7}}');
    expect((await store.load()).target, isNull);
    store.file.writeAsStringSync(
      '{"id":"me","name":"Mac","target":{"id":"ab","name":"PC",'
      '"address":"ftp://x"}}',
    );
    final t = (await store.load()).target!;
    expect((t.id, t.address), ('ab', null));
  });

  test('no target at first', () async {
    expect((await store.load()).target, isNull);
    expect((await store.load()).targets, isEmpty);
  });

  group('several chosen devices', () {
    final phone = SavedDevice(
      id: 'ab12',
      name: 'Pixel 8',
      address: Uri.parse('http://192.168.0.20:8765'),
    );
    const laptop = SavedDevice(id: 'cd34', name: 'Windows laptop');
    const tablet = SavedDevice(id: 'ef56', name: 'iPad');

    test('are kept, in their order', () async {
      final s = await store.load();
      await store.save(s.copyWith(targets: [laptop, phone, tablet]));
      final loaded = await store.load();
      expect([for (final t in loaded.targets) t.id], ['cd34', 'ab12', 'ef56']);
      expect(loaded.targets[1].address, Uri.parse('http://192.168.0.20:8765'));
      // The first is "the" device wherever one is asked for.
      expect(loaded.target?.id, 'cd34');
    });

    test('a settings file from before, with its one device, is read as '
        'that one', () async {
      store.file.parent.createSync(recursive: true);
      store.file.writeAsStringSync(
        '{"id":"me","name":"Mac","target":{"id":"ab12","name":"Pixel 8"}}',
      );
      final loaded = await store.load();
      expect([for (final t in loaded.targets) t.id], ['ab12']);
      expect(loaded.target?.name, 'Pixel 8');
    });

    test('the file names the first device as a version from before reads '
        'it, beside the list', () async {
      final s = await store.load();
      await store.save(s.copyWith(targets: [laptop, phone]));
      final onDisk = jsonDecode(store.file.readAsStringSync()) as Map;
      expect((onDisk['target'] as Map)['id'], 'cd34');
      expect(
        [for (final t in onDisk['targets'] as List) (t as Map)['id']],
        ['cd34', 'ab12'],
      );
    });

    test('the list counts, not the one device beside it', () async {
      store.file.parent.createSync(recursive: true);
      store.file.writeAsStringSync(
        '{"id":"me","name":"Mac","target":{"id":"zz","name":"Old"},'
        '"targets":[{"id":"ab12","name":"Pixel 8"},'
        '{"id":"cd34","name":"Windows laptop"}]}',
      );
      final loaded = await store.load();
      expect([for (final t in loaded.targets) t.id], ['ab12', 'cd34']);
    });

    test('a broken entry is dropped and the others stay; a device named '
        'twice counts once', () async {
      store.file.parent.createSync(recursive: true);
      store.file.writeAsStringSync(
        '{"id":"me","name":"Mac","targets":[{"id":7},'
        '{"id":"ab12","name":"Pixel 8"},"x",'
        '{"id":"ab12","name":"Pixel 8 again"},'
        '{"id":"cd34","name":"Windows laptop"}]}',
      );
      final loaded = await store.load();
      expect(
        [for (final t in loaded.targets) t.name],
        ['Pixel 8', 'Windows laptop'],
      );
    });

    test('every device unticked: the file holds an empty list', () async {
      final fresh = await store.load();
      await store.save(fresh.copyWith(targets: [laptop]));
      await store.save((await store.load()).copyWith(targets: const []));
      final onDisk = jsonDecode(store.file.readAsStringSync()) as Map;
      expect(onDisk.containsKey('target'), isFalse);
      expect(onDisk['targets'], isEmpty);
      expect((await store.load()).targets, isEmpty);
    });

    test('a list that is no list falls back to the one device', () async {
      store.file.parent.createSync(recursive: true);
      store.file.writeAsStringSync(
        '{"id":"me","name":"Mac","targets":"all",'
        '"target":{"id":"ab12","name":"Pixel 8"}}',
      );
      final loaded = await store.load();
      expect([for (final t in loaded.targets) t.id], ['ab12']);
    });

    test('choosing one device makes it the only one', () async {
      final s = (await store.load()).copyWith(targets: [laptop, phone]);
      final one = s.copyWith(target: tablet);
      expect([for (final t in one.targets) t.id], ['ef56']);
    });
  });

  test('no language at first: the system decides', () async {
    expect((await store.load()).language, isNull);
  });

  test('a chosen language is saved and loaded', () async {
    final s = (await store.load()).copyWith(language: 'ru');
    await store.save(s);
    expect((await store.load()).language, 'ru');
    final json = jsonDecode(store.file.readAsStringSync()) as Map;
    expect(json['language'], 'ru');
  });

  test('going back to the system\'s language removes the choice', () async {
    final chosen = (await store.load()).copyWith(language: 'sr');
    expect(chosen.copyWith(askFirst: true).language, 'sr');
    final back = chosen.copyWith(language: null);
    expect(back.language, isNull);
    await store.save(back);
    expect((await store.load()).language, isNull);
    final json = jsonDecode(store.file.readAsStringSync()) as Map;
    expect(json.containsKey('language'), isFalse);
  });

  test('a language that isn\'t text is no choice', () async {
    store.file.parent.createSync(recursive: true);
    store.file.writeAsStringSync(
      jsonEncode({'id': 'a', 'name': 'b', 'language': 7}),
    );
    expect((await store.load()).language, isNull);
  });

  test('receiving in the background is on at first, and its choice is '
      'saved', () async {
    expect((await store.load()).background, isTrue);
    await store.save((await store.load()).copyWith(background: false));
    expect((await store.load()).background, isFalse);
    await store.save((await store.load()).copyWith(background: true));
    expect((await store.load()).background, isTrue);
  });

  group('the code', () {
    // A version 1 device's code: version 2 keeps it only to recognise the
    // devices that still have version 1.

    test('a new file has no code', () async {
      final s = await store.load();
      expect(s.code, isEmpty);
      expect(s.codeChosen, isFalse);
      final onDisk = jsonDecode(await store.file.readAsString()) as Map;
      expect(onDisk.containsKey('code'), isFalse);
      expect(onDisk.containsKey('codeChosen'), isFalse);
      final again = await store.load();
      expect((again.code, again.codeChosen), ('', false));
    });

    test('a chosen code is saved and loaded', () async {
      final s = await store.load();
      await store.save(s.copyWith(code: '000042', codeChosen: true));
      final again = await store.load();
      expect(again.code, '000042');
      expect(again.codeChosen, isTrue);
      expect(again.id, s.id);
    });

    test('a code that isn\'t six digits counts as none', () async {
      await store.file.parent.create(recursive: true);
      await store.file.writeAsString(
        jsonEncode({
          'id': 'mac1',
          'name': 'Mac',
          'code': '12',
          'codeChosen': true,
        }),
      );
      final s = await store.load();
      expect(s.code, isEmpty);
      expect(s.codeChosen, isFalse);
    });

    test('copyWith keeps the code unless one is given', () {
      const s = Settings(folder: '/x', code: '483920', codeChosen: false);
      expect(s.copyWith(name: 'B').code, '483920');
      expect(s.copyWith(name: 'B').codeChosen, isFalse);
    });
  });

  group('the key', () {
    // Made up for this test: the key of no device.
    final key = CircleKey(List.generate(32, (i) => 255 - i));

    Future<void> write(Map<String, Object?> values) async {
      await store.file.parent.create(recursive: true);
      await store.file.writeAsString(jsonEncode(values));
    }

    test('the key is saved and read back', () async {
      final s = await store.load();
      expect(s.key, isNull);
      expect(s.hasKey, isFalse);
      await store.save(s.copyWith(key: key.encode()));
      final again = await store.load();
      expect(again.hasKey, isTrue);
      expect(CircleKey.decode(again.key!), key);
      final onDisk = jsonDecode(await store.file.readAsString()) as Map;
      expect(onDisk['key'], key.encode());
      // Every other change keeps it.
      expect(again.copyWith(name: 'Desk', askFirst: true).key, again.key);
    });

    test('a copy can be without the key again: a key that was not saved is '
        'taken back', () async {
      final s = (await store.load()).copyWith(key: key.encode());
      expect(s.copyWith(askFirst: true).hasKey, isTrue);
      final back = s.copyWith(key: null);
      // Checked without printing a key.
      expect(back.hasKey, isFalse);
      expect(back.key == null, isTrue, reason: 'no text of a key either');
    });

    test('anything else under key is no key', () async {
      for (final other in <Object>[
        7,
        '',
        'not a key',
        base64Url.encode(List.filled(16, 1)),
        base64Url.encode(List.filled(33, 1)),
      ]) {
        await write({'id': 'mac1', 'name': 'Mac', 'key': other});
        final s = await store.load();
        expect((s.key, s.hasKey), (null, false), reason: '$other');
      }
    });

    test('a 1.x file (code, codeChosen, targets, no key) reads as no key, '
        'keeps the code and the targets', () async {
      // As version 1.6 writes it.
      await write({
        'id': 'a1b2c3d4e5f60011',
        'name': 'MacBook Pro',
        'folder': '/Users/me/Documents/phone-screenshots',
        'askFirst': true,
        'target': {
          'id': 'c0ffee0000000001',
          'name': 'Pixel 8',
          'address': 'http://192.168.0.20:8765',
        },
        'targets': [
          {
            'id': 'c0ffee0000000001',
            'name': 'Pixel 8',
            'address': 'http://192.168.0.20:8765',
          },
          {'id': 'c0ffee0000000002', 'name': 'iPad'},
        ],
        'code': '483920',
        'codeChosen': true,
      });
      final s = await store.load();
      expect(s.key, isNull);
      expect(s.hasKey, isFalse);
      expect((s.code, s.codeChosen), ('483920', true));
      expect([for (final t in s.targets) t.name], ['Pixel 8', 'iPad']);
      expect(s.target!.address, Uri.parse('http://192.168.0.20:8765'));
      expect((s.id, s.askFirst), ('a1b2c3d4e5f60011', true));
      // A later save keeps them: the code for the devices that still have
      // version 1, the devices for the sends.
      await store.save(s.copyWith(key: key.encode()));
      final again = await store.load();
      expect((again.code, again.codeChosen), ('483920', true));
      expect([for (final t in again.targets) t.name], ['Pixel 8', 'iPad']);
      expect(again.hasKey, isTrue);
    });
  });

  group('the file', () {
    // It holds the circle's key: nobody else may read it, and no save may
    // leave it half written.
    File leftover() => File('${store.file.path}.tmp');

    test(
      'the file is readable by the user only',
      () async {
        final s = await store.load();
        expect(FileStat.statSync(store.file.path).mode & 0x1ff, 0x180);
        await store.save(s.copyWith(askFirst: true));
        expect(FileStat.statSync(store.file.path).mode & 0x1ff, 0x180);
      },
      skip: Platform.isWindows
          ? 'Windows keeps it in a per-user folder'
          : false,
    );

    test('many quick saves end with the last one, and the file always reads '
        'whole', () async {
      final first = await store.load();
      var over = false;
      final saves = Future.wait([
        for (var i = 1; i <= 20; i++)
          store.save(first.copyWith(name: 'Mac $i')),
      ]).whenComplete(() => over = true);
      var reads = 0;
      while (!over) {
        final text = store.file.readAsStringSync();
        expect(jsonDecode(text), isA<Map<String, dynamic>>(), reason: text);
        reads++;
        await Future<void>.delayed(Duration.zero);
      }
      await saves;
      expect(reads, greaterThan(0));
      expect((await store.load()).name, 'Mac 20');
      expect(leftover().existsSync(), isFalse);
    });

    test('a leftover temporary file does not stop the next save', () async {
      final s = await store.load();
      leftover().writeAsStringSync('{"name": "half');
      if (!Platform.isWindows) {
        // As an earlier save may have left it: the user's, and read-only.
        Process.runSync('/bin/chmod', ['400', leftover().path]);
      }
      await store.save(s.copyWith(name: 'Desk'));
      expect((await store.load()).name, 'Desk');
      expect(leftover().existsSync(), isFalse);
    });
  });

  group('looking for a newer version', () {
    test('is on at first, and nothing was ever checked', () async {
      final s = await store.load();
      expect(s.autoUpdate, isTrue);
      expect(s.updateCheckedAt, isNull);
      expect(s.updateOffered, isNull);
    });

    test('the version the app asked about, and when, are remembered at '
        'the next start', () async {
      final first = await store.load();
      final at = DateTime.utc(2026, 12, 10, 9, 15, 5);
      await store.save(first.copyWith(updateOffered: (6, at.toLocal())));
      final (number, moment) = (await store.load()).updateOffered!;
      expect(number, 6);
      expect(moment.isAtSameMomentAs(at), isTrue);
      final json = jsonDecode(await store.file.readAsString()) as Map;
      expect(json['updateOfferedBuild'], 6);
      expect(json['updateOfferedAt'], '2026-12-10T09:15:05.000Z');
    });

    test('the version an update was begun to is remembered at the next '
        'start, and can be forgotten', () async {
      final first = await store.load();
      expect(first.updateTarget, isNull);
      await store.save(first.copyWith(updateTarget: 12));
      final loaded = await store.load();
      expect(loaded.updateTarget, 12);
      final json = jsonDecode(await store.file.readAsString()) as Map;
      expect(json['updateTargetBuild'], 12);
      await store.save(loaded.copyWith(updateTarget: null));
      expect((await store.load()).updateTarget, isNull);
      expect(
        (jsonDecode(await store.file.readAsString()) as Map).containsKey(
          'updateTargetBuild',
        ),
        isFalse,
      );
      // Anything else than a whole number is nothing.
      await store.file.writeAsString(
        jsonEncode({'id': 'a1', 'name': 'Mac', 'updateTargetBuild': 'twelve'}),
      );
      expect((await store.load()).updateTarget, isNull);
    });

    test('a version without its moment, a moment without its version, or '
        'nonsense for either: the app asked about nothing', () async {
      await store.file.parent.create(recursive: true);
      for (final bad in <Map<String, Object?>>[
        {'updateOfferedBuild': 6},
        {'updateOfferedAt': '2026-12-10T09:15:05.000Z'},
        {
          'updateOfferedBuild': 'six',
          'updateOfferedAt': '2026-12-10T09:15:05Z',
        },
        {'updateOfferedBuild': 6, 'updateOfferedAt': 'yesterday'},
        {'updateOfferedBuild': 6.5, 'updateOfferedAt': '2026-12-10T09:15:05Z'},
        {'updateOfferedBuild': 6, 'updateOfferedAt': 12},
      ]) {
        await store.file.writeAsString(
          jsonEncode({'id': 'a1', 'name': 'Mac', 'code': '483920', ...bad}),
        );
        expect((await store.load()).updateOffered, isNull, reason: '$bad');
      }
    });

    test('copyWith keeps what the app asked about unless it is given', () {
      final at = DateTime.utc(2026, 12, 10);
      final s = Settings(folder: '/x', updateOffered: (6, at));
      expect(s.copyWith(name: 'B').updateOffered, (6, at));
      expect(s.copyWith(updateOffered: (7, at)).updateOffered, (7, at));
    });

    test('switched off, it is off at the next start', () async {
      final first = await store.load();
      await store.save(first.copyWith(autoUpdate: false));
      expect((await store.load()).autoUpdate, isFalse);
      await store.save(first.copyWith(autoUpdate: true));
      expect((await store.load()).autoUpdate, isTrue);
    });

    test('when it was last checked is kept, to the second and whatever '
        'the clock of the place', () async {
      final first = await store.load();
      final at = DateTime.utc(2026, 12, 7, 14, 9, 30);
      await store.save(first.copyWith(updateCheckedAt: at.toLocal()));
      final again = (await store.load()).updateCheckedAt!;
      expect(again.isAtSameMomentAs(at), isTrue);
      expect(
        jsonDecode(await store.file.readAsString())['updateCheckedAt'],
        '2026-12-07T14:09:30.000Z',
      );
    });

    test('nonsense about either counts as nothing said', () async {
      await store.file.parent.create(recursive: true);
      await store.file.writeAsString(
        jsonEncode({
          'id': 'a1',
          'name': 'Mac',
          'code': '483920',
          'autoUpdate': 'no',
          'updateCheckedAt': 'yesterday',
        }),
      );
      final s = await store.load();
      expect(s.autoUpdate, isTrue);
      expect(s.updateCheckedAt, isNull);
      await store.file.writeAsString(
        jsonEncode({
          'id': 'a1',
          'name': 'Mac',
          'code': '483920',
          'updateCheckedAt': 12,
        }),
      );
      expect((await store.load()).updateCheckedAt, isNull);
    });

    test('copyWith keeps both unless they are given', () {
      final at = DateTime.utc(2026, 12, 7);
      final s = Settings(folder: '/x', autoUpdate: false, updateCheckedAt: at);
      expect(s.copyWith(name: 'B').autoUpdate, isFalse);
      expect(s.copyWith(name: 'B').updateCheckedAt, at);
    });
  });

  group('the look of the app (Appearance)', () {
    test('a new device follows the system', () async {
      expect((await store.load()).appearance, Appearance.system);
      expect(const Settings(folder: '/x').appearance, Appearance.system);
    });

    test('Light and Dark are stored and read back; System is the absence '
        'of a choice', () async {
      final first = await store.load();
      for (final choice in [Appearance.dark, Appearance.light]) {
        await store.save(first.copyWith(appearance: choice));
        expect((await store.load()).appearance, choice);
        final json = jsonDecode(await store.file.readAsString()) as Map;
        expect(json['appearance'], choice.name);
      }
      await store.save(first.copyWith(appearance: Appearance.system));
      expect((await store.load()).appearance, Appearance.system);
      final json = jsonDecode(await store.file.readAsString()) as Map;
      expect(json.containsKey('appearance'), isFalse);
    });

    test(
      'nonsense, or a look this version does not know: the system\'s',
      () async {
        await store.file.parent.create(recursive: true);
        for (final value in ['"sepia"', '7', 'null', '""']) {
          await store.file.writeAsString(
            '{"id":"a1","name":"PC","folder":"/x","appearance":$value}',
          );
          expect((await store.load()).appearance, Appearance.system);
        }
      },
    );

    test('other changes keep it', () {
      const s = Settings(folder: '/x', appearance: Appearance.dark);
      expect(s.copyWith(name: 'B').appearance, Appearance.dark);
      expect(s.copyWith(key: null).appearance, Appearance.dark);
      expect(s.copyWith(targets: const []).appearance, Appearance.dark);
    });
  });
}
