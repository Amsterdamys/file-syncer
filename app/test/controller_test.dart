import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:screensync/src/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/direct_search.dart';
import 'package:screensync/src/known_devices.dart';
import 'package:screensync/src/login_item.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'store_helpers.dart';
import 'tls_helpers.dart';

void main() {
  late Directory tmp;
  late Directory folder;
  late SettingsStore store;
  late LoginItem loginItem;
  late FakeShell shell;
  late FakeAnnouncer announcer;
  late DateTime clock;
  late List<bool> awake;
  late List<String> system;
  late bool windows;
  late Duration resultStays;
  late Duration textsEvery;
  AppController? controller;
  KnownDevices? known;

  /// What the device says of a folder before anything is sent to it;
  /// `null` for a device that is not asked (a computer).
  bool Function(String folder)? folderUsable;

  AppController build({
    int port = 0,
    Duration countdownEvery = const Duration(milliseconds: 10),
  }) => controller = AppController(
    windows: windows,
    progressEvery: Duration.zero,
    resultStays: resultStays,
    textsEvery: textsEvery,
    store: store,
    shell: shell,
    loginItem: loginItem,
    secret: 't0k',
    port: port,
    address: InternetAddress.loopbackIPv4,
    announcer: announcer,
    keepAwake: awake.add,
    systemLanguages: () => system,
    now: () => clock,
    log: (_) {},
    retryEvery: const Duration(milliseconds: 100),
    countdownEvery: countdownEvery,
    known: known,
    folderUsable: folderUsable,
  );

  /// A device of the test circle, with [saved] in its settings (and the
  /// test circle's key, unless they hold another), and a phone of that
  /// circle that talks to it.
  Future<(AppController, Phone)> started({
    Settings? saved,
    Duration countdownEvery = const Duration(milliseconds: 10),
  }) async {
    if (saved != null) {
      await store.save(
        saved.hasKey ? saved : saved.copyWith(key: testKey.encode()),
      );
    }
    final c = build(countdownEvery: countdownEvery);
    await c.start();
    return (c, Phone(c.listeningPort!));
  }

  /// The device has no key yet: it is new to the user's devices.
  void keyless() => store.file.writeAsStringSync('{}');

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('controller_test');
    folder = Directory('${tmp.path}/phone-screenshots');
    store = SettingsStore(
      File('${tmp.path}/support/settings.json'),
      defaultFolder: folder.path,
      defaultName: () async => "Jordan's MacBook Pro",
      newId: () => 'mac1',
    );
    // A device of the test circle, unless a test says otherwise.
    store.file.parent.createSync(recursive: true);
    store.file.writeAsStringSync(jsonEncode({'key': testKey.encode()}));
    loginItem = LoginItem(
      launchAgentsDir: Directory('${tmp.path}/LaunchAgents'),
      appPath: '/Applications/File Syncer.app',
    );
    shell = FakeShell();
    known = null;
    announcer = FakeAnnouncer();
    awake = [];
    system = ['en'];
    windows = false;
    // Long enough for a test not to see a result go, unless it asks.
    resultStays = const Duration(seconds: 30);
    textsEvery = const Duration(minutes: 1);
    clock = DateTime(2026, 11, 28, 14, 9);
  });

  tearDown(() async {
    await controller?.close();
    controller = null;
    tmp.deleteSync(recursive: true);
  });

  test(
    'start loads settings, listens, announces on its port, no problem.',
    () async {
      final (c, _) = await started(
        saved: Settings(folder: folder.path, askFirst: true),
      );
      expect(c.settings.askFirst, isTrue);
      expect(c.listeningPort, greaterThan(0));
      expect(announcer.starts, [
        (
          const Peer(id: 'mac1', name: "Jordan's MacBook Pro"),
          c.listeningPort!,
        ),
      ]);
      announcer.say(true);
      await pumpEventQueue();
      expect(c.problem, isNull);
    },
  );

  test('save automatically: a request is accepted without asking', () async {
    final (_, phone) = await started();
    final reply = await phone.offer(2, 20);
    expect(reply['state'], 'accepted');
    expect(shell.asks, isEmpty);
  });

  test(
    'ask first: the pop-up shows count and bytes; Save → accepted',
    () async {
      final (c, phone) = await started();
      await c.setAskFirst(true);
      final reply = await phone.offer(3, 4200000);
      final id = reply['id'] as String;
      expect(reply['state'], 'asking');
      expect(shell.asks, ['Phone wants to send 3 files (4.2 MB)']);
      // ...and says where they would be saved.
      expect(shell.askedAbout.single.folder, folder.path);
      shell.answer(true);
      await pumpEventQueue();
      expect(await phone.state(id), 'accepted');
      expect(await phone.put('a.jpg', [1], id), 200);
      expect(File('${folder.path}/a.jpg').existsSync(), isTrue);
    },
  );

  test('ask first: Decline → declined, nothing saved', () async {
    final (c, phone) = await started();
    await c.setAskFirst(true);
    final id = (await phone.offer(1, 10))['id'] as String;
    shell.answer(false);
    await pumpEventQueue();
    expect(await phone.state(id), 'declined');
    expect(await phone.put('a.jpg', [1], id), 409);
    expect(shell.notifications, isEmpty);
  });

  test('withdrawn request closes the pop-up', () async {
    final (c, phone) = await started();
    await c.setAskFirst(true);
    final id = (await phone.offer(1, 10))['id'] as String;
    expect(shell.askOpen, isTrue);
    await phone.done(id); // the phone stopped waiting
    await eventually(() => shell.calls.contains('closeAsk'));
    expect(shell.askOpen, isFalse);
    expect(await phone.state(id), 'gone');
  });

  test(
    'a new request while the pop-up is open replaces it, without declining',
    () async {
      final (c, phone) = await started();
      await c.setAskFirst(true);
      final first = (await phone.offer(1, 10))['id'] as String;
      final second = (await phone.offer(2, 20))['id'] as String;
      await pumpEventQueue(times: 50);
      expect(
        shell.calls.where((c) => c == 'closeAsk'),
        isEmpty,
        reason: 'the withdrawn first request must not close the new pop-up',
      );
      expect(shell.asks, [
        'Phone wants to send 1 file (0.1 MB)',
        'Phone wants to send 2 files (0.1 MB)',
      ]);
      expect(shell.askOpen, isTrue);
      expect(await phone.state(first), 'gone');
      expect(await phone.state(second), 'asking');
      shell.answer(true);
      await pumpEventQueue();
      expect(await phone.state(second), 'accepted');
    },
  );

  test(
    'changing the mode while a request is open applies to the next one',
    () async {
      final (c, phone) = await started();
      await c.setAskFirst(true);
      final open = (await phone.offer(1, 10))['id'] as String;
      await c.setAskFirst(false);
      expect(
        await phone.state(open),
        'asking',
        reason: 'still the user\'s call',
      );
      expect(shell.askOpen, isTrue);
      shell.answer(false);
      await pumpEventQueue();
      expect(await phone.state(open), 'declined');
      final next = await phone.offer(1, 10);
      expect(next['state'], 'accepted');
      expect(shell.asks, hasLength(1));
    },
  );

  test(
    'after one file arrived: notification with its name, last arrival shown',
    () async {
      final (c, phone) = await started();
      final id = (await phone.offer(1, 10))['id'] as String;
      await phone.put('Screenshot_1.jpg', [1], id);
      await phone.done(id);
      await eventually(() => shell.notifications.isNotEmpty);
      final n = shell.notifications.single;
      expect(n.title, 'File received from Phone');
      expect(n.body, 'Screenshot_1.jpg');
      expect(n.folder, folder.path);
      expect(n.names, ['Screenshot_1.jpg']);
    },
  );

  test(
    'after three files arrived: one notification naming the folder',
    () async {
      final (c, phone) = await started();
      final id = (await phone.offer(3, 30))['id'] as String;
      for (final name in ['a.jpg', 'b.jpg', 'c.jpg']) {
        await phone.put(name, [1], id);
      }
      await phone.done(id);
      await eventually(() => shell.notifications.isNotEmpty);
      final n = shell.notifications.single;
      expect(n.title, '3 files received from Phone');
      expect(n.body, 'in phone-screenshots');
      expect(n.names, ['a.jpg', 'b.jpg', 'c.jpg']);
    },
  );

  test('show on receive: Finder opens with the new files selected', () async {
    final (c, phone) = await started();
    await c.setShowOnReceive(true);
    expect((await store.load()).showOnReceive, isTrue);
    final id = (await phone.offer(2, 20))['id'] as String;
    await phone.put('a.jpg', [1], id);
    await phone.put('b.jpg', [1], id);
    await phone.done(id);
    await eventually(() => shell.shown.isNotEmpty);
    expect(shell.shown.single.$1, folder.path);
    expect(shell.shown.single.$2, ['a.jpg', 'b.jpg']);
    expect(shell.notifications, hasLength(1), reason: 'still notified');
  });

  test('show on receive is off by default: Finder is left alone', () async {
    final (_, phone) = await started();
    final id = (await phone.offer(1, 10))['id'] as String;
    await phone.put('a.jpg', [1], id);
    await phone.done(id);
    await eventually(() => shell.notifications.isNotEmpty);
    await pumpEventQueue(times: 20);
    expect(shell.shown, isEmpty);
  });

  test('show on receive: a request that saved nothing opens nothing', () async {
    final (c, phone) = await started();
    await c.setShowOnReceive(true);
    final id = (await phone.offer(1, 10))['id'] as String;
    await phone.done(id);
    await pumpEventQueue(times: 50);
    expect(shell.shown, isEmpty);
  });

  test('a request that saved nothing shows no notification', () async {
    final (c, phone) = await started();
    final id = (await phone.offer(1, 10))['id'] as String;
    await phone.done(id);
    await pumpEventQueue(times: 50);
    expect(shell.notifications, isEmpty);
    expect(c.problem, isNull);
  });

  test(
    'chooseFolder saves the choice and the next request lands there',
    () async {
      final (c, phone) = await started();
      final other = Directory('${tmp.path}/other place');
      shell.nextFolder = other.path;
      await c.chooseFolder();
      expect(c.settings.folder, other.path);
      expect((await store.load()).folder, other.path);
      final id = (await phone.offer(1, 10))['id'] as String;
      await phone.put('a.jpg', [1], id);
      expect(File('${other.path}/a.jpg').existsSync(), isTrue);
    },
  );

  test('chooseFolder cancelled changes nothing', () async {
    final (c, _) = await started();
    final before = store.file.readAsStringSync();
    shell.nextFolder = null;
    await c.chooseFolder();
    expect(c.settings.folder, folder.path);
    expect(store.file.readAsStringSync(), before);
  });

  test('setAskFirst is saved', () async {
    final (c, _) = await started();
    await c.setAskFirst(true);
    expect((await store.load()).askFirst, isTrue);
  });

  test(
    'setStartAtLogin is saved and writes or removes the login item',
    () async {
      final (c, _) = await started();
      expect(loginItem.plist.existsSync(), isTrue, reason: 'on by default');
      await c.setStartAtLogin(false);
      expect((await store.load()).startAtLogin, isFalse);
      expect(loginItem.plist.existsSync(), isFalse);
      await c.setStartAtLogin(true);
      expect(loginItem.plist.existsSync(), isTrue);
    },
  );

  test('setStartAtLogin says whether the system took it', () async {
    final (c, _) = await started();
    expect(await c.setStartAtLogin(false), isTrue);
    expect(await c.setStartAtLogin(true), isTrue);
    expect(c.settings.startAtLogin, isTrue);
  });

  test('where the system refuses to start the app at login, setStartAtLogin '
      'says so and the setting is off, also when it was on', () async {
    final (c, _) = await started();
    expect(c.settings.startAtLogin, isTrue, reason: 'on by default');
    // Where the login items are kept there is a file: nothing can be
    // written into it.
    await c.setStartAtLogin(false);
    loginItem.launchAgentsDir.deleteSync(recursive: true);
    File(loginItem.launchAgentsDir.path).writeAsStringSync('in the way');
    expect(await c.setStartAtLogin(true), isFalse);
    expect(c.settings.startAtLogin, isFalse);
    expect((await store.load()).startAtLogin, isFalse);
    // Turning it off is never refused.
    expect(await c.setStartAtLogin(false), isTrue);
  });

  test('a Windows login item that reg refuses is a refusal too', () async {
    final refusing = RunKeyLoginItem(
      exePath: r'C:\Program Files\File Syncer\screensync.exe',
      run: (_, _) async => ProcessResult(1, 1, '', 'ERROR: denied'),
      log: (_) {},
    );
    final c = controller = AppController(
      windows: true,
      store: store,
      shell: shell,
      loginItem: refusing,
      announcer: announcer,
      secret: 't0k',
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: (_) {},
    );
    await c.start();
    expect(await c.setStartAtLogin(true), isFalse);
    expect(c.settings.startAtLogin, isFalse);
    expect(c.listeningPort, isNotNull, reason: 'the app runs on');
  });

  test('start applies a saved "don\'t start at login"', () async {
    await loginItem.set(true);
    await started(saved: Settings(folder: folder.path, startAtLogin: false));
    expect(loginItem.plist.existsSync(), isFalse);
  });

  test(
    'showFolder opens the folder in Finder, creating it if needed',
    () async {
      final (c, _) = await started();
      await c.showFolder();
      expect(shell.shown.single.$1, folder.path);
      expect(shell.shown.single.$2, isEmpty);
      expect(folder.existsSync(), isTrue);
    },
  );

  test('the privacy policy is a page on the web, opened in the system\'s '
      'browser; whether it opened is the answer', () async {
    final (c, _) = await started();
    expect(kPrivacyAddress, startsWith('https://'));
    expect(await c.openPrivacyPolicy(), isTrue);
    expect(shell.addresses, [kPrivacyAddress]);
    shell.opensAddresses = false;
    expect(await c.openPrivacyPolicy(), isFalse);
  });

  test('the menu\'s Show folder reaches the controller', () async {
    await started();
    shell.onShowFolder!();
    // The folder is really made first: that takes as long as the disk does.
    await eventually(() => shell.shown.isNotEmpty);
    expect(shell.shown, hasLength(1));
  });

  group('a device that knows where it can save (an Android phone)', () {
    tearDown(() => folderUsable = null);

    test('says at the start that its folder cannot be used, before '
        'anything was sent to it', () async {
      final asked = <String>[];
      folderUsable = (path) {
        asked.add(path);
        return false;
      };
      final (c, _) = await started();
      expect(asked, [folder.path]);
      expect(c.problem, "Can't save to this folder. Choose another one.");
    });

    test('and no longer once another folder is chosen', () async {
      folderUsable = (path) => false;
      final (c, _) = await started();
      final other = Directory('${tmp.path}/other')..createSync();
      shell.nextFolder = other.path;
      await c.chooseFolder();
      expect(c.problem, isNull);
    });

    test('has no problem with a folder it can save into', () async {
      folderUsable = (path) => true;
      final (c, _) = await started();
      expect(c.problem, isNull);
    });
  });

  test(
    'unusable folder → status says so; a later good request clears it',
    () async {
      File('${tmp.path}/in-the-way').writeAsStringSync('x');
      final (c, phone) = await started(
        saved: Settings(folder: '${tmp.path}/in-the-way/sub'),
      );
      expect((await phone.offer(1, 10))['state'], 'unavailable');
      await pumpEventQueue();
      expect(c.problem, "Can't save to this folder. Choose another one.");
      shell.nextFolder = folder.path;
      await c.chooseFolder();
      expect((await phone.offer(1, 10))['state'], 'accepted');
      await pumpEventQueue();
      expect(c.problem, isNull);
    },
  );

  test(
    'port in use → the problem says so, and it recovers when the port frees up',
    () async {
      final squatter = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final c = build(port: squatter.port);
      await c.start();
      expect(
        c.problem,
        'Port ${squatter.port} is in use. Quit the other copy of File Syncer.',
      );
      expect(c.listeningPort, isNull);
      expect(announcer.starts, isEmpty);
      await squatter.close();
      await eventually(() => c.listeningPort != null);
      expect(c.problem, isNull);
      expect(announcer.starts.single.$2, c.listeningPort);
    },
  );

  test('not findable → the Local Network status; findable again clears '
      'it', () async {
    final (c, _) = await started();
    const cantFind =
        "Other devices can't find this Mac. Allow File Syncer under "
        'System Settings › Privacy & Security › Local Network.';
    announcer.say(false);
    expect(c.problem, cantFind);
    announcer.say(true);
    expect(c.problem, isNull);
  });

  test('a new name is announced', () async {
    final (c, _) = await started();
    await c.setName('Desk');
    expect(announcer.starts, hasLength(2));
    expect(announcer.starts.last, (
      const Peer(id: 'mac1', name: 'Desk'),
      c.listeningPort!,
    ));
  });

  group('the type of this device', () {
    test('is announced from the start, as the settings have it', () async {
      await started();
      expect(announcer.types, [DeviceType.phone]);
    });

    test('a new type is saved at once and announced without a restart, '
        'under the same id and name', () async {
      final (c, _) = await started();
      var told = 0;
      c.addListener(() => told++);
      await c.setDeviceType(DeviceType.tablet);
      expect(c.settings.deviceType, DeviceType.tablet);
      expect(told, greaterThan(0));
      expect((await store.load()).deviceType, DeviceType.tablet);
      expect(announcer.types, [DeviceType.phone, DeviceType.tablet]);
      expect(announcer.starts.last, (
        const Peer(id: 'mac1', name: "Jordan's MacBook Pro"),
        c.listeningPort!,
      ));
      expect(announcer.tags.last, testKey.tag);
    });

    test('the same type again, or none, is not announced again', () async {
      final (c, _) = await started();
      await c.setDeviceType(DeviceType.phone);
      await c.setDeviceType(DeviceType.unknown);
      expect(announcer.starts, hasLength(1));
      expect(c.settings.deviceType, DeviceType.phone);
    });

    test('it stays through a rename and a new key', () async {
      final (c, _) = await started();
      await c.setDeviceType(DeviceType.pc);
      await c.setName('Desk');
      await c.startOver();
      expect(c.settings.deviceType, DeviceType.pc);
      expect(announcer.types.last, DeviceType.pc);
      expect((await store.load()).deviceType, DeviceType.pc);
    });
  });

  test('an unchanged name is not announced again', () async {
    final (c, _) = await started();
    await c.setName("Jordan's MacBook Pro");
    expect(announcer.starts, hasLength(1));
  });

  test('notifications off → a hint; on again → no hint', () async {
    shell.notificationsAllowed = false;
    final (c, phone) = await started();
    await pumpEventQueue();
    expect(
      c.hint,
      'Notifications are off. Turn them on in System Settings › Notifications.',
    );
    shell.notificationsAllowed = true;
    final id = (await phone.offer(1, 10))['id'] as String;
    await phone.put('a.jpg', [1], id);
    await phone.done(id);
    await eventually(() => shell.notifications.isNotEmpty);
    await pumpEventQueue();
    expect(c.hint, isNull);
  });

  test('close stops the announcement and the receiver', () async {
    final (c, phone) = await started();
    await c.close();
    controller = null;
    expect(announcer.stops, greaterThan(0));
    expect(announcer.running, isFalse);
    await expectLater(phone.offer(1, 10), throwsA(isA<SocketException>()));
  });

  test('a new device gets an id and the system\'s name', () async {
    final (c, _) = await started();
    expect(c.settings.id, 'mac1');
    expect(c.settings.name, "Jordan's MacBook Pro");
  });

  test('setName cleans and saves', () async {
    final (c, _) = await started();
    var notified = 0;
    c.addListener(() => notified++);
    await c.setName('  Work \n Mac  ');
    expect(c.settings.name, 'Work Mac');
    expect(notified, greaterThan(0));
    expect((await store.load()).name, 'Work Mac');
    expect((await store.load()).id, 'mac1');
  });

  test('a blank name keeps the old one', () async {
    final (c, _) = await started();
    await c.setName('   ');
    expect(c.settings.name, "Jordan's MacBook Pro");
  });

  group('files on their way in', () {
    /// Starts an upload of [length] bytes and sends only [first] of them;
    /// the connection stays open for the rest.
    Future<Socket> half(
      Phone phone,
      String name,
      String id,
      int length,
      List<int> first,
    ) async {
      final socket = await phone.connect();
      socket.write(
        'PUT /upload/$name HTTP/1.1\r\n'
        'host: 127.0.0.1\r\n'
        'authorization: Bearer ${phone.token}\r\n'
        'x-offer: $id\r\n'
        'content-length: $length\r\n\r\n',
      );
      socket.add(first);
      await socket.flush();
      socket.listen((_) {}, onError: (Object _) {});
      addTearDown(socket.destroy);
      return socket;
    }

    List<String> inFolder() => folder.existsSync()
        ? (folder.listSync().map((e) => e.uri.pathSegments.last).toList()
            ..sort())
        : [];

    test('with nothing arriving there is nothing to show or to stop', () async {
      final (c, _) = await started();
      expect(c.receivingProgress, isNull);
      expect(c.canCancelReceiving, isFalse);
      c.cancelReceiving();
      await pumpEventQueue();
      expect(c.canCancelReceiving, isFalse);
    });

    test('the screen knows how far the whole request is from the first '
        'bytes of a file', () async {
      final (c, phone) = await started();
      final id = (await phone.offer(2, 3000))['id'] as String;
      expect(await phone.put('a.bin', List.filled(1000, 1), id), 200);
      await half(phone, 'b.bin', id, 2000, List.filled(500, 2));
      await eventually(() => c.receivingProgress?.done == 1500);
      expect(c.receivingProgress!.total, 3000);
      expect(c.receivingProgress!.fraction, 0.5);
      expect(c.canCancelReceiving, isTrue);
    });

    test(
      'a single file shows from its start, not only once it is saved',
      () async {
        final (c, phone) = await started();
        final id = (await phone.offer(1, 2000))['id'] as String;
        await half(phone, 'a.bin', id, 2000, List.filled(100, 2));
        await eventually(() => c.receivingProgress?.done == 100);
      },
    );

    test('once two seconds have passed it names the speed and the time '
        'left', () async {
      final (c, phone) = await started();
      final id = (await phone.offer(1, 5000))['id'] as String;
      final socket = await half(phone, 'a.bin', id, 5000, List.filled(1000, 2));
      await eventually(() => c.receivingProgress?.done == 1000);
      clock = clock.add(const Duration(seconds: 2));
      socket.add(List.filled(1000, 2));
      await socket.flush();
      await eventually(() => c.receivingProgress?.done == 2000);
      // 2000 bytes in two seconds, counted from the file's start.
      expect(c.receivingProgress!.speed, 1000);
      expect(c.receivingProgress!.left, const Duration(seconds: 3));
    });

    test('when the request is over nothing is shown any more', () async {
      final (c, phone) = await started();
      final id = (await phone.offer(1, 3))['id'] as String;
      expect(await phone.put('a.bin', [1, 2, 3], id), 200);
      await phone.done(id);
      await eventually(() => !c.canCancelReceiving);
      expect(c.receivingProgress, isNull);
      expect(c.canCancelReceiving, isFalse);
    });

    test('Cancel drops the file that is arriving and keeps what arrived '
        'whole, which is said as after any arrival', () async {
      final (c, phone) = await started();
      final id = (await phone.offer(3, 3000))['id'] as String;
      expect(await phone.put('a.bin', List.filled(1000, 1), id), 200);
      await half(phone, 'b.bin', id, 1000, List.filled(400, 2));
      await eventually(() => inFolder().length == 2);

      c.cancelReceiving();

      await eventually(() => inFolder().length == 1);
      expect(inFolder(), ['a.bin']);
      expect(c.canCancelReceiving, isFalse);
      expect(c.receivingProgress, isNull);
      expect(await phone.state(id), 'declined');
      await eventually(() => shell.notifications.isNotEmpty);
      expect(shell.notifications.single.names, ['a.bin']);
      // The device may sleep again.
      expect(awake.last, isFalse);
    });

    test(
      'Cancel with nothing saved yet leaves no trace of the transfer',
      () async {
        final (c, phone) = await started();
        final id = (await phone.offer(1, 1000))['id'] as String;
        await half(phone, 'a.bin', id, 1000, List.filled(400, 2));
        await eventually(() => inFolder().isNotEmpty);
        c.cancelReceiving();
        await eventually(() => inFolder().isEmpty);
        expect(c.canCancelReceiving, isFalse);
        expect(shell.notifications, isEmpty);
      },
    );
  });

  group('the popup of an arrival', () {
    /// Starts an upload of [length] bytes and sends only [first] of them;
    /// the connection stays open for the rest. [file] is its place in the
    /// list of its request.
    Future<Socket> half(
      Phone phone,
      String name,
      String id,
      int length,
      List<int> first, {
      int? file,
    }) async {
      final socket = await phone.connect();
      socket.write(
        'PUT /upload/$name HTTP/1.1\r\n'
        'host: 127.0.0.1\r\n'
        'authorization: Bearer ${phone.token}\r\n'
        'x-offer: $id\r\n'
        '${file == null ? '' : 'x-file: $file\r\n'}'
        'content-length: $length\r\n\r\n',
      );
      socket.add(first);
      await socket.flush();
      socket.listen((_) {}, onError: (Object _) {});
      addTearDown(socket.destroy);
      return socket;
    }

    List<(String, int, FileStage, int)> rows(AppController c) => [
      for (final f in c.arrival!.files) (f.name, f.bytes, f.stage, f.through),
    ];

    test('with nothing arriving there is none', () async {
      final (c, _) = await started();
      expect(c.arrival, isNull);
      c.closeArrival();
      c.showArrival();
      expect(c.arrival, isNull);
    });

    test('a request alone does not open it: the first file does, with the '
        'whole list the sender told', () async {
      final (c, phone) = await started();
      final id =
          (await phone.offer(
                3,
                3500,
                files: {'a.bin': 1000, 'b.bin': 2000, 'c.bin': 500},
              ))['id']
              as String;
      await pumpEventQueue();
      expect(c.arrival, isNull);

      await half(phone, 'b.bin', id, 2000, List.filled(500, 2), file: 1);
      await eventually(() => c.arrival?.files[1].through == 500);
      final arrival = c.arrival!;
      expect(arrival.from, 'Phone');
      expect((arrival.count, arrival.bytes), (3, 3500));
      expect(arrival.over, isFalse);
      expect(rows(c), [
        ('a.bin', 1000, FileStage.waiting, 0),
        ('b.bin', 2000, FileStage.going, 500),
        ('c.bin', 500, FileStage.waiting, 0),
      ]);
    });

    test('a request that was checked for duplicates: the arrival says '
        'what is new, what is a copy and what was skipped, and the copy '
        'has the name it was saved under', () async {
      final (c, phone) = await started();
      File('${folder.path}/Coast.mov')
        ..createSync(recursive: true)
        ..writeAsBytesSync([1, 2, 3]);
      final id =
          (await phone.offer(
                2,
                5,
                files: {'Trail.jpg': 2, 'Coast.mov': 3},
                copies: {'Coast.mov'},
                plan: {
                  'place': await phone.place(),
                  'skipped': 4,
                  'skippedBytes': 400,
                  'copies': 1,
                  'copyBytes': 3,
                },
              ))['id']
              as String;
      expect(await phone.put('Trail.jpg', [7, 7], id, file: 0), 200);
      await eventually(() => c.arrival != null);
      var arrival = c.arrival!;
      expect(arrival.checked, isTrue);
      expect((arrival.skipped, arrival.skippedBytes), (4, 400));
      expect((arrival.copies, arrival.copyBytes), (1, 3));
      expect((arrival.newCount, arrival.newBytes), (1, 2));
      expect(arrival.files.map((f) => f.copy), [false, true]);
      expect((arrival.savedNew, arrival.copied), (1, 0));
      expect(await phone.put('Coast.mov', [1, 2, 3], id, file: 1), 200);
      await phone.done(id);
      await eventually(() => c.arrival?.over ?? false);
      arrival = c.arrival!;
      expect((arrival.savedNew, arrival.copied), (1, 1));
      expect(arrival.files[1].name, 'Coast (2).mov');
      expect(arrival.ok, isTrue);
      expect(File('${folder.path}/Coast.mov').readAsBytesSync(), [1, 2, 3]);
    });

    test('a request that was not checked says nothing of the kind', () async {
      final (c, phone) = await started();
      final id = (await phone.offer(1, 2, files: {'a.bin': 2}))['id'] as String;
      expect(await phone.put('a.bin', [7, 7], id, file: 0), 200);
      await eventually(() => c.arrival != null);
      final arrival = c.arrival!;
      expect(arrival.checked, isFalse);
      expect((arrival.skipped, arrival.copies, arrival.copied), (0, 0, 0));
      expect((arrival.newCount, arrival.newBytes), (1, 2));
    });

    test('with "Ask me first" the question is handed the new files, the '
        'copies and what is skipped, with their sizes', () async {
      final (c, phone) = await started(
        saved: Settings(folder: folder.path, askFirst: true),
      );
      final asking = phone.offer(
        3,
        15,
        files: {'Trail.jpg': 2, 'Coast.mov': 3, 'Lake.jpg': 10},
        copies: {'Coast.mov', 'Lake.jpg'},
        plan: {
          'place': await phone.place(),
          'skipped': 3,
          'skippedBytes': 300,
          'copies': 2,
          'copyBytes': 13,
        },
      );
      final shell = c.shell as FakeShell;
      await eventually(() => shell.askedAbout.isNotEmpty);
      final question = shell.askedAbout.single;
      expect(question.checked, isTrue);
      expect((question.count, question.bytes), (3, 15));
      expect((question.newCount, question.newBytes), (1, 2));
      expect((question.copies, question.copyBytes), (2, 13));
      expect((question.skipped, question.skippedBytes), (3, 300));
      expect(question.files.map((f) => f.copy), [false, true, true]);
      shell.answer(false);
      expect((await asking)['state'], isNotNull);
      // Declined: nothing is in the folder.
      expect(folder.existsSync() ? folder.listSync() : const [], isEmpty);
    });

    test('a sender that tells no names: each file gets its row when it '
        'starts', () async {
      final (c, phone) = await started();
      final id = (await phone.offer(2, 3000))['id'] as String;
      expect(await phone.put('a.bin', List.filled(1000, 1), id), 200);
      await eventually(() => c.arrival != null);
      expect(rows(c), [('a.bin', 1000, FileStage.done, 1000)]);
      expect((c.arrival!.count, c.arrival!.bytes), (2, 3000));

      await half(phone, 'b.bin', id, 2000, List.filled(500, 2));
      await eventually(() => c.arrival!.files.length == 2);
      await eventually(() => c.arrival!.files[1].through == 500);
      expect(rows(c), [
        ('a.bin', 1000, FileStage.done, 1000),
        ('b.bin', 2000, FileStage.going, 500),
      ]);
    });

    test('a file that is saved says the name it was saved under', () async {
      final (c, phone) = await started();
      folder.createSync(recursive: true);
      File('${folder.path}/a.bin').writeAsBytesSync([9]);
      final id =
          (await phone.offer(2, 2, files: {'a.bin': 1, 'b.bin': 1}))['id']
              as String;
      expect(await phone.put('a.bin', [1], id, file: 0), 200);
      await eventually(() => c.arrival?.files.first.stage == FileStage.done);
      expect(rows(c).first, ('a (2).bin', 1, FileStage.done, 1));
    });

    test('once two seconds have passed a file names the time it still '
        'takes', () async {
      final (c, phone) = await started();
      final id = (await phone.offer(1, 5000))['id'] as String;
      final socket = await half(phone, 'a.bin', id, 5000, List.filled(1000, 2));
      await eventually(() => c.arrival?.files.first.through == 1000);
      expect(c.arrival!.files.first.progress!.left, isNull);
      clock = clock.add(const Duration(seconds: 2));
      socket.add(List.filled(1000, 2));
      await socket.flush();
      await eventually(() => c.arrival!.files.first.through == 2000);
      final progress = c.arrival!.files.first.progress!;
      expect((progress.done, progress.total), (2000, 5000));
      // 2000 bytes in two seconds, counted from the file's start.
      expect(progress.left, const Duration(seconds: 3));
    });

    test('a file that breaks off is lost, and the others go on', () async {
      final (c, phone) = await started();
      final id =
          (await phone.offer(
                2,
                3000,
                files: {'a.bin': 1000, 'b.bin': 2000},
              ))['id']
              as String;
      final socket = await half(
        phone,
        'b.bin',
        id,
        2000,
        List.filled(500, 2),
        file: 1,
      );
      await eventually(() => c.arrival?.files[1].through == 500);
      socket.destroy();
      await eventually(() => c.arrival!.files[1].stage == FileStage.failed);
      expect(c.arrival!.files[1].progress, isNull);
      expect(c.arrival!.over, isFalse);

      expect(await phone.put('a.bin', List.filled(1000, 1), id, file: 0), 200);
      await eventually(() => c.arrival!.files[0].stage == FileStage.done);
    });

    test('everything saved: it says so and where, and stays until it is '
        'closed', () async {
      final (c, phone) = await started();
      final id =
          (await phone.offer(2, 2, files: {'a.bin': 1, 'b.bin': 1}))['id']
              as String;
      await phone.put('a.bin', [1], id, file: 0);
      await phone.put('b.bin', [2], id, file: 1);
      await phone.done(id);
      await eventually(() => c.arrival?.over ?? false);
      final arrival = c.arrival!;
      expect((arrival.saved, arrival.ok), (2, true));
      expect(
        [for (final f in arrival.files) f.stage],
        [FileStage.done, FileStage.done],
      );
      expect(arrival.folder, folder.path);
      expect([for (final f in arrival.files) f.index], [0, 1]);
      // Nothing closes it by itself: it says "Saved" until Done.
      await Future<void>.delayed(const Duration(milliseconds: 160));
      expect(c.arrival, isNotNull);
      // Its files are shown where they were saved.
      expect(arrival.canShowSaved, isTrue);
      await c.showSaved();
      expect(shell.shown.last.$1, folder.path);
      expect(shell.shown.last.$2, ['a.bin', 'b.bin']);
      c.closeArrival();
      expect(c.arrival, isNull);
      // Gone for good: nothing brings it back.
      c.showArrival();
      expect(c.arrival, isNull);
    });

    test('files that arrived as a folder are said to be in that folder, '
        'under the name it was saved with: a second one is "Trip '
        '(2)"', () async {
      final (c, phone) = await started();
      Directory('${folder.path}/Trip').createSync(recursive: true);
      File('${folder.path}/Trip/a.bin').writeAsBytesSync([9]);
      final id =
          (await phone.offer(2, 2, files: {'a.bin': 1, 'b.bin': 1}))['id']
              as String;
      await phone.put('a.bin', [1], id, file: 0, folder: 'Trip');
      await phone.put('b.bin', [2], id, file: 1, folder: 'Trip/Day 2');
      await phone.done(id);
      await eventually(() => c.arrival?.over ?? false);
      final arrival = c.arrival!;
      expect(arrival.ok, isTrue);
      final where = arrival.folder!;
      expect(where, startsWith('${folder.path}/Trip'));
      expect(Directory(where).existsSync(), isTrue);
      expect(
        File('$where/b.bin').existsSync() ||
            File('$where/Day 2/b.bin').existsSync(),
        isTrue,
      );
      await c.showSaved();
      expect(shell.shown.last.$1, folder.path);
      expect(shell.shown.last.$2, [where.substring(folder.path.length + 1)]);
    });

    test('an arrival of which nothing was saved has nothing to show in '
        'the folder', () async {
      final (c, phone) = await started();
      final id =
          (await phone.offer(1, 2000, files: {'a.bin': 2000}))['id'] as String;
      await half(phone, 'a.bin', id, 2000, List.filled(500, 2), file: 0);
      await eventually(() => c.arrival?.files[0].through == 500);
      c.cancelReceiving();
      await eventually(() => c.arrival?.over ?? false);
      expect(c.arrival!.canShowSaved, isFalse);
      final before = shell.shown.length;
      await c.showSaved();
      expect(shell.shown.length, before);
    });

    test('stopped here: it says how many were saved, and stays until it '
        'is closed', () async {
      final (c, phone) = await started();
      final id =
          (await phone.offer(
                3,
                3500,
                files: {'a.bin': 1000, 'b.bin': 2000, 'c.bin': 500},
              ))['id']
              as String;
      await phone.put('a.bin', List.filled(1000, 1), id, file: 0);
      await half(phone, 'b.bin', id, 2000, List.filled(500, 2), file: 1);
      await eventually(() => c.arrival?.files[1].through == 500);
      c.cancelReceiving();
      await eventually(() => c.arrival?.over ?? false);
      // Long after it would have closed by itself.
      await Future<void>.delayed(const Duration(milliseconds: 160));
      final arrival = c.arrival!;
      expect((arrival.saved, arrival.ok), (1, false));
      expect(
        [for (final f in arrival.files) f.stage],
        [FileStage.done, FileStage.failed, FileStage.waiting],
      );

      c.closeArrival();
      expect(c.arrival, isNull);
      c.showArrival();
      expect(c.arrival, isNull);
    });

    test('the sender gave up half way: it stays, and says so', () async {
      final (c, phone) = await started();
      final id =
          (await phone.offer(2, 2, files: {'a.bin': 1, 'b.bin': 1}))['id']
              as String;
      await phone.put('a.bin', [1], id, file: 0);
      await phone.done(id);
      await eventually(() => c.arrival?.over ?? false);
      await Future<void>.delayed(const Duration(milliseconds: 160));
      expect((c.arrival!.saved, c.arrival!.ok), (1, false));
    });

    test('Close hides it and the files go on arriving; a tap on the '
        'status brings it back; its end does not', () async {
      final (c, phone) = await started();
      final id =
          (await phone.offer(
                2,
                3000,
                files: {'a.bin': 1000, 'b.bin': 2000},
              ))['id']
              as String;
      final socket = await half(
        phone,
        'b.bin',
        id,
        2000,
        List.filled(500, 2),
        file: 1,
      );
      await eventually(() => c.arrival != null);
      c.closeArrival();
      expect(c.arrival, isNull);
      expect(c.canCancelReceiving, isTrue);

      socket.add(List.filled(500, 2));
      await socket.flush();
      await eventually(() => c.receivingProgress?.done == 1000);
      expect(c.arrival, isNull);

      c.showArrival();
      expect(c.arrival!.files[1].through, 1000);
      c.closeArrival();

      socket.add(List.filled(1000, 2));
      await socket.flush();
      await phone.put('a.bin', List.filled(1000, 1), id, file: 0);
      await phone.done(id);
      await eventually(() => !c.canCancelReceiving);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(c.arrival, isNull);
    });

    test('a new arrival takes the place of one that stayed', () async {
      final (c, phone) = await started();
      final first =
          (await phone.offer(2, 2, files: {'a.bin': 1, 'b.bin': 1}))['id']
              as String;
      await phone.put('a.bin', [1], first, file: 0);
      await phone.done(first);
      await eventually(() => c.arrival?.over ?? false);

      final second =
          (await phone.offer(1, 2000, files: {'c.bin': 2000}))['id'] as String;
      // The request alone changes nothing.
      await pumpEventQueue();
      expect(c.arrival!.over, isTrue);
      await half(phone, 'c.bin', second, 2000, List.filled(500, 3), file: 0);
      await eventually(() => c.arrival?.count == 1);
      expect(c.arrival!.over, isFalse);
      expect(rows(c), [('c.bin', 2000, FileStage.going, 500)]);
    });

    test('a text has no popup', () async {
      final (c, phone) = await started();
      final id = (await phone.offer(1, 5, kind: 'text'))['id'] as String;
      await phone.put('t.txt', 'hello'.codeUnits, id);
      await eventually(() => shell.textOpen);
      expect(c.arrival, isNull);
    });

    test('ask first: the question is handed the files; no popup while it '
        'is open, none when it is declined', () async {
      final (c, phone) = await started();
      await c.setAskFirst(true);
      final id =
          (await phone.offer(
                2,
                3000,
                files: {'a.bin': 1000, 'b.bin': 2000},
              ))['id']
              as String;
      expect(
        [for (final f in shell.askedAbout.single.files) (f.name, f.bytes)],
        [('a.bin', 1000), ('b.bin', 2000)],
      );
      expect(c.arrival, isNull);
      shell.answer(false);
      await pumpEventQueue();
      expect(await phone.state(id), 'declined');
      expect(c.arrival, isNull);
    });

    test('ask first: Save opens the page at once, every file in it '
        'waiting, and the first file goes on there', () async {
      final (c, phone) = await started();
      await c.setAskFirst(true);
      final id =
          (await phone.offer(
                2,
                3000,
                files: {'a.bin': 1000, 'b.bin': 2000},
              ))['id']
              as String;
      expect(c.arrival, isNull);
      var told = 0;
      c.addListener(() => told++);
      shell.answer(true);
      await pumpEventQueue();
      expect(told, greaterThan(0));
      expect(c.arrival?.over, isFalse);
      expect(rows(c), [
        ('a.bin', 1000, FileStage.waiting, 0),
        ('b.bin', 2000, FileStage.waiting, 0),
      ]);
      await half(phone, 'a.bin', id, 1000, List.filled(100, 1), file: 0);
      await eventually(() => c.arrival!.files.first.stage == FileStage.going);
      expect(rows(c)[1], ('b.bin', 2000, FileStage.waiting, 0));
    });

    test('ask first: Stop receiving before the first file has come stops '
        'the request, and the page says it was stopped', () async {
      final (c, phone) = await started();
      await c.setAskFirst(true);
      final id =
          (await phone.offer(
                2,
                3000,
                files: {'a.bin': 1000, 'b.bin': 2000},
              ))['id']
              as String;
      shell.answer(true);
      await pumpEventQueue();
      expect(c.arrival, isNotNull);
      c.cancelReceiving();
      await eventually(() => c.arrival?.over ?? false);
      expect((c.arrival!.stopped, c.arrival!.saved), (true, 0));
      expect(await phone.state(id), 'declined');
    });

    test('ask first: from Save, before the first file, the arrival can be '
        'stopped from home as well as from its page', () async {
      final (c, phone) = await started();
      await c.setAskFirst(true);
      final id =
          (await phone.offer(
                2,
                3000,
                files: {'a.bin': 1000, 'b.bin': 2000},
              ))['id']
              as String;
      expect(c.canCancelReceiving, isFalse);
      shell.answer(true);
      await pumpEventQueue();
      expect(c.incoming, isNotNull);
      expect(c.canCancelReceiving, isTrue);
      c.cancelReceiving();
      await eventually(() => c.arrival?.over ?? false);
      expect(c.canCancelReceiving, isFalse);
      expect(await phone.state(id), 'declined');
    });

    test('a sender that tells no names hands the question none', () async {
      final (c, phone) = await started();
      await c.setAskFirst(true);
      await phone.offer(2, 3000);
      expect(shell.askedAbout.single.files, isEmpty);
    });

    test('leaving the screen on a phone that does not receive in the '
        'background cuts the arrival: its popup stays, and says what was '
        'saved, when the app is opened again', () async {
      final (c, phone) = await started();
      final id =
          (await phone.offer(
                2,
                3000,
                files: {'a.bin': 1000, 'b.bin': 2000},
              ))['id']
              as String;
      await phone.put('a.bin', List.filled(1000, 1), id, file: 0);
      await half(phone, 'b.bin', id, 2000, List.filled(500, 2), file: 1);
      await eventually(() => c.arrival?.files[1].through == 500);
      await c.suspend();
      final cut = c.arrival!;
      expect((cut.over, cut.saved, cut.ok), (true, 1, false));
      expect(
        [for (final f in cut.files) f.stage],
        [FileStage.done, FileStage.failed],
      );
      expect(cut.files[1].progress, isNull);
      // Long after it would have closed by itself.
      await Future<void>.delayed(const Duration(milliseconds: 160));
      await c.resume();
      expect(c.arrival!.saved, 1);
      expect(c.canShowArrival, isFalse);
    });

    test('a popup that stayed because files were lost is still there '
        'after the app left the screen and came back', () async {
      final (c, phone) = await started();
      final id =
          (await phone.offer(2, 2, files: {'a.bin': 1, 'b.bin': 1}))['id']
              as String;
      await phone.put('a.bin', [1], id, file: 0);
      await phone.done(id);
      await eventually(() => c.arrival?.over ?? false);
      await c.suspend();
      await c.resume();
      expect((c.arrival!.saved, c.arrival!.ok), (1, false));
    });

    test('a file still on its way when the request ends is not left with '
        'a bar: it counts as not received', () async {
      final (c, phone) = await started();
      final id =
          (await phone.offer(
                2,
                3000,
                files: {'a.bin': 1000, 'b.bin': 2000},
              ))['id']
              as String;
      await phone.put('a.bin', List.filled(1000, 1), id, file: 0);
      final socket = await half(
        phone,
        'b.bin',
        id,
        2000,
        List.filled(500, 2),
        file: 1,
      );
      await eventually(() => c.arrival?.files[1].through == 500);
      socket.destroy();
      await phone.done(id);
      await eventually(() => c.arrival?.over ?? false);
      expect(
        [for (final f in c.arrival!.files) f.stage],
        [FileStage.done, FileStage.failed],
      );
    });

    test('a file that is saved says where: its page shows it small and '
        'opens it; one that is not saved yet says nothing', () async {
      final (c, phone) = await started();
      final id =
          (await phone.offer(
                2,
                3000,
                files: {'a.bin': 1000, 'b.bin': 2000},
              ))['id']
              as String;
      await phone.put('a.bin', List.filled(1000, 1), id, file: 0);
      await eventually(() => c.arrival?.files[0].stage == FileStage.done);
      expect(c.arrival!.files[0].source, '${folder.path}/a.bin');
      expect(c.arrival!.files[1].source, isNull);
      await phone.put('b.bin', List.filled(2000, 2), id, file: 1);
      await phone.done(id);
      await eventually(() => c.arrival?.over ?? false);
      expect(
        [for (final f in c.arrival!.files) f.source],
        ['${folder.path}/a.bin', '${folder.path}/b.bin'],
      );
      expect(File(c.arrival!.files[1].source!).existsSync(), isTrue);
    });

    test('what can be opened by a tap: an arrival that is put away, and '
        'only that', () async {
      final (c, phone) = await started();
      expect(c.canShowArrival, isFalse);
      final id = (await phone.offer(1, 2000))['id'] as String;
      await half(phone, 'a.bin', id, 2000, List.filled(500, 2));
      await eventually(() => c.arrival != null);
      expect(c.canShowArrival, isFalse);
      c.closeArrival();
      expect(c.canShowArrival, isTrue);
      c.showArrival();
      expect(c.canShowArrival, isFalse);
    });

    test(
      'an arrival stopped here says so, one that was not does not',
      () async {
        final (c, phone) = await started();
        final id =
            (await phone.offer(
                  2,
                  3000,
                  files: {'a.bin': 1000, 'b.bin': 2000},
                ))['id']
                as String;
        await phone.put('a.bin', List.filled(1000, 1), id, file: 0);
        await half(phone, 'b.bin', id, 2000, List.filled(500, 2), file: 1);
        await eventually(() => c.arrival?.files[1].through == 500);
        expect(c.arrival!.stopped, isFalse);
        expect(c.arrival!.ended, isNull);
        c.cancelReceiving();
        await eventually(() => c.arrival?.over ?? false);
        expect(c.arrival!.stopped, isTrue);
        expect(c.arrival!.ended, clock);
        c.closeArrival();
        expect(c.lastArrival!.stopped, isTrue);

        // The sender giving up is not stopping here.
        final other =
            (await phone.offer(2, 2, files: {'c.bin': 1, 'd.bin': 1}))['id']
                as String;
        await phone.put('c.bin', [1], other, file: 0);
        await phone.done(other);
        await eventually(() => c.arrival?.over ?? false);
        expect(c.arrival!.stopped, isFalse);
      },
    );

    test(
      'an arrival cut off by a new key ends as every arrival does: over, '
      'with what was saved, not stopped here, and kept as the last',
      () async {
        final (c, phone) = await started();
        final id =
            (await phone.offer(
                  2,
                  3000,
                  files: {'a.bin': 1000, 'b.bin': 2000},
                ))['id']
                as String;
        await phone.put('a.bin', List.filled(1000, 1), id, file: 0);
        await half(phone, 'b.bin', id, 2000, List.filled(500, 2), file: 1);
        await eventually(() => c.arrival?.files[1].through == 500);
        await c.startOver();
        final arrival = c.arrival!;
        expect((arrival.over, arrival.saved, arrival.ok), (true, 1, false));
        expect(arrival.stopped, isFalse, reason: 'nobody stopped it here');
        expect(arrival.ended, clock);
        expect(c.canCancelReceiving, isFalse);
        c.closeArrival();
        expect((c.lastArrival!.over, c.lastArrival!.saved), (true, 1));
        expect(c.lastArrival!.stopped, isFalse);
      },
    );

    test('an arrival cut off by a new key keeps the folder it was saved to, '
        'also once the receiving folder is another', () async {
      final (c, phone) = await started();
      final id =
          (await phone.offer(
                2,
                3000,
                files: {'a.bin': 1000, 'b.bin': 2000},
              ))['id']
              as String;
      await phone.put('a.bin', List.filled(1000, 1), id, file: 0);
      await half(phone, 'b.bin', id, 2000, List.filled(500, 2), file: 1);
      await eventually(() => c.arrival?.files[1].through == 500);
      await c.startOver();
      expect(c.arrival!.over, isTrue);
      expect(c.arrival!.folder, folder.path);
      c.closeArrival();
      final other = Directory('${tmp.path}/other place');
      shell.nextFolder = other.path;
      await c.chooseFolder();
      expect(c.settings.folder, other.path);
      expect(c.lastArrival!.folder, folder.path);
      c.showLastArrival();
      expect(c.arrival!.folder, folder.path);
    });

    group('a result that was shown long enough', () {
      Future<void> wait(Duration time) => Future<void>.delayed(time);

      /// Two files arrive whole; [whole] false: the second is cut off.
      Future<AppController> arrived({
        bool whole = true,
        bool hidden = false,
      }) async {
        final (c, phone) = await started();
        final id =
            (await phone.offer(2, 2, files: {'a.bin': 1, 'b.bin': 1}))['id']
                as String;
        await phone.put('a.bin', [1], id, file: 0);
        if (whole) {
          await phone.put('b.bin', [2], id, file: 1);
          await phone.done(id);
        } else {
          await eventually(() => c.arrival != null);
          if (hidden) c.closeArrival();
          c.cancelReceiving();
        }
        await eventually(() => c.lastArrival != null);
        return c;
      }

      test('the default is three seconds', () {
        expect(kResultStays, const Duration(seconds: 3));
        resultStays = kResultStays;
        expect(build().resultStays, kResultStays);
      });

      test('an arrival that went well is gone from Activity that long after '
          'its page was closed, and the screen is told', () async {
        resultStays = const Duration(milliseconds: 150);
        final c = await arrived();
        expect(c.lastArrival!.ok, isTrue);
        // Its page is still up: the time has not started.
        expect(c.arrival, isNotNull);
        expect(c.resultsGoneAt, isNull);
        c.closeArrival();
        expect(c.arrival, isNull);
        expect(c.resultsGoneAt, isNull);
        var told = 0;
        c.addListener(() => told++);
        await wait(const Duration(milliseconds: 60));
        expect(c.resultsGoneAt, isNull);
        await eventually(() => c.resultsGoneAt != null);
        expect(c.resultsGoneAt, c.lastArrival!.ended);
        expect(told, 1);
        // It is still the last arrival; only Activity lets go of it.
        expect(c.lastArrival!.saved, 2);
      });

      test('closed by the user, it goes that long after the close', () async {
        resultStays = const Duration(milliseconds: 100);
        final c = await arrived();
        await wait(const Duration(milliseconds: 250));
        expect(c.resultsGoneAt, isNull, reason: 'its page is open');
        c.closeArrival();
        expect(c.resultsGoneAt, isNull);
        await eventually(() => c.resultsGoneAt != null);
        expect(c.resultsGoneAt, c.lastArrival!.ended);
      });

      test('an arrival that did not all come stays while its page is '
          'open, and is gone once that page is closed: it was looked '
          'at', () async {
        resultStays = const Duration(milliseconds: 40);
        final c = await arrived(whole: false);
        expect(c.lastArrival!.ok, isFalse);
        await wait(const Duration(milliseconds: 200));
        expect(c.resultsGoneAt, isNull);
        c.closeArrival();
        expect(c.resultsGoneAt, c.lastArrival!.ended);
      });

      test('an arrival that did not all come and was reopened is gone '
          'once that page is closed', () async {
        resultStays = const Duration(milliseconds: 40);
        final c = await arrived(whole: false, hidden: true);
        expect(c.lastArrival!.ok, isFalse);
        expect(c.arrival, isNull);
        await wait(const Duration(milliseconds: 200));
        expect(c.resultsGoneAt, isNull);
        c.showLastArrival();
        expect(c.resultsGoneAt, isNull);
        c.closeArrival();
        expect(c.resultsGoneAt, c.lastArrival!.ended);
      });

      test('leaving the screen puts away the page of an arrival that is '
          'over, and Home says nothing of it any more', () async {
        resultStays = const Duration(seconds: 30);
        final c = await arrived();
        expect(c.arrival, isNotNull);
        var told = 0;
        c.addListener(() => told++);
        await c.leftScreen();
        expect(c.arrival, isNull);
        expect(c.canShowArrival, isFalse);
        expect(c.resultsGoneAt, c.lastArrival!.ended);
        expect(told, greaterThan(0));
        // Activity is where it is from now on; the files are where they
        // were saved.
        expect(c.lastArrival!.saved, 2);
      });

      test('leaving the screen lets go of an arrival that did not all '
          'come, its page open or put away', () async {
        final open = await arrived(whole: false);
        expect(open.arrival, isNotNull);
        await open.leftScreen();
        expect(open.arrival, isNull);
        expect(open.resultsGoneAt, open.lastArrival!.ended);

        final away = await arrived(whole: false, hidden: true);
        expect(away.resultsGoneAt, isNull);
        await away.leftScreen();
        expect(away.resultsGoneAt, away.lastArrival!.ended);

        final reopened = await arrived(whole: false, hidden: true);
        reopened.showLastArrival();
        expect(reopened.arrival, isNotNull);
        await reopened.leftScreen();
        expect(reopened.arrival, isNull);
        expect(reopened.resultsGoneAt, reopened.lastArrival!.ended);
      });

      test('files that are still arriving keep their page when the screen '
          'is left, and what ends while the app is away is there to see '
          'on the way back', () async {
        final (c, phone) = await started();
        final id =
            (await phone.offer(2, 2, files: {'a.bin': 1, 'b.bin': 1}))['id']
                as String;
        await phone.put('a.bin', [1], id, file: 0);
        await eventually(() => c.arrival != null);
        await c.leftScreen();
        expect(c.arrival, isNotNull);
        await phone.put('b.bin', [2], id, file: 1);
        await phone.done(id);
        await eventually(() => c.lastArrival != null);
        await c.backOnScreen();
        expect(c.arrival!.over, isTrue);
        expect(c.resultsGoneAt, isNull);
        // Seen now: it goes with the next leaving.
        await c.leftScreen();
        expect(c.arrival, isNull);
        expect(c.resultsGoneAt, c.lastArrival!.ended);
      });

      test('nothing is told after the app closed', () async {
        resultStays = const Duration(milliseconds: 60);
        final c = await arrived();
        c.closeArrival();
        await c.close();
        var told = 0;
        c.addListener(() => told++);
        await wait(const Duration(milliseconds: 200));
        expect(told, 0);
        expect(c.resultsGoneAt, isNull);
      });
    });

    test(
      'the last arrival stays after its page closed and opens again',
      () async {
        final (c, phone) = await started();
        expect(c.lastArrival, isNull);
        expect(c.canShowLastArrival, isFalse);
        final id =
            (await phone.offer(2, 2, files: {'a.bin': 1, 'b.bin': 1}))['id']
                as String;
        await phone.put('a.bin', [1], id, file: 0);
        await phone.put('b.bin', [2], id, file: 1);
        await phone.done(id);
        await eventually(() => c.arrival?.over ?? false);
        c.closeArrival();
        expect(c.arrival, isNull);
        final last = c.lastArrival!;
        expect(
          (last.saved, last.count, last.ok, last.over),
          (2, 2, true, true),
        );
        expect(last.ended, clock);
        expect(last.from, 'Phone');
        expect(c.canShowLastArrival, isTrue);

        var told = 0;
        c.addListener(() => told++);
        c.showLastArrival();
        expect(told, 1);
        expect(c.arrival!.over, isTrue);
        expect(c.arrival!.saved, 2);
        expect(c.canShowLastArrival, isFalse);
        c.closeArrival();
        expect(c.arrival, isNull);
        expect(c.lastArrival!.saved, 2, reason: 'kept until the next ends');
        expect(c.canShowLastArrival, isTrue);

        // Opened again, a new arrival takes its place, and ends it.
        c.showLastArrival();
        final next =
            (await phone.offer(1, 2000, files: {'c.bin': 2000}))['id']
                as String;
        await half(phone, 'c.bin', next, 2000, [1], file: 0);
        await eventually(() => c.arrival?.count == 1);
        expect(c.arrival!.over, isFalse);
        expect(c.lastArrival!.count, 2, reason: 'not replaced before it ends');
        c.cancelReceiving();
        await eventually(() => c.arrival?.over ?? false);
        expect(c.lastArrival!.count, 1);
        c.closeArrival();
        expect(c.arrival, isNull);
      },
    );

    test('the last arrival keeps the folder it was saved to', () async {
      final (c, phone) = await started();
      final id = (await phone.offer(1, 1, files: {'a.bin': 1}))['id'] as String;
      await phone.put('a.bin', [1], id, file: 0);
      await phone.done(id);
      await eventually(() => c.arrival?.over ?? false);
      c.closeArrival();
      final other = Directory('${tmp.path}/other place');
      shell.nextFolder = other.path;
      await c.chooseFolder();
      expect(c.settings.folder, other.path);
      c.showLastArrival();
      expect(c.arrival!.folder, folder.path);
      expect(c.lastArrival!.folder, folder.path);
    });

    test(
      'the last arrival cannot be opened while a hidden one comes in',
      () async {
        final (c, phone) = await started();
        final first =
            (await phone.offer(1, 1, files: {'a.bin': 1}))['id'] as String;
        await phone.put('a.bin', [1], first, file: 0);
        await phone.done(first);
        await eventually(() => c.arrival?.over ?? false);
        c.closeArrival();
        expect(c.canShowLastArrival, isTrue);

        final next =
            (await phone.offer(1, 2000, files: {'c.bin': 2000}))['id']
                as String;
        await half(phone, 'c.bin', next, 2000, [1], file: 0);
        await eventually(() => c.arrival != null);
        c.closeArrival();
        expect(c.incoming, isNotNull);
        expect(c.canShowLastArrival, isFalse);
        c.showLastArrival();
        expect(c.arrival, isNull);
      },
    );

    test('incoming is there while files come in, page shown or not', () async {
      final (c, phone) = await started();
      expect(c.incoming, isNull);
      final id = (await phone.offer(1, 2000))['id'] as String;
      await half(phone, 'a.bin', id, 2000, List.filled(500, 2));
      await eventually(() => c.arrival != null);
      expect(c.incoming!.from, 'Phone');
      expect(c.incoming!.over, isFalse);
      c.closeArrival();
      expect(c.arrival, isNull);
      expect(c.incoming, isNotNull);
      expect(c.canShowArrival, isTrue);
      c.showArrival();
      expect(c.incoming, isNotNull);
      c.cancelReceiving();
      await eventually(() => c.arrival?.over ?? false);
      expect(c.incoming, isNull, reason: 'what is over is not coming in');
    });

    test('the screen is told when it opens, changes and closes', () async {
      final (c, phone) = await started();
      var told = 0;
      c.addListener(() => told++);
      final id = (await phone.offer(1, 1))['id'] as String;
      await phone.put('a.bin', [1], id);
      await phone.done(id);
      await eventually(() => c.arrival?.over ?? false);
      final before = told;
      c.closeArrival();
      expect(c.arrival, isNull);
      expect(told, greaterThan(before));
    });
  });

  group('on Windows', () {
    setUp(() => windows = true);

    test('the words are Windows\' own, in the language in force', () {
      final c = build();
      expect(c.strings.windows, isTrue);
      expect(c.strings.thisComputer, 'This PC');
      system = ['ru'];
      expect(c.strings.thisComputer, 'Этот компьютер');
    });

    test('a file whose name Windows cannot store is saved under one it '
        'can, and that is the name the status and Explorer get', () async {
      final (_, phone) = await started(
        saved: Settings(folder: folder.path, showOnReceive: true),
      );
      final id = (await phone.offer(1, 3))['id'] as String;
      expect(await phone.put('a%3Ab%3F.txt', [1, 2, 3], id), 200);
      await phone.done(id);
      await eventually(() => shell.shown.isNotEmpty);
      expect(File('${folder.path}/a_b_.txt').readAsBytesSync(), [1, 2, 3]);
      expect(shell.shown.single.$2, ['a_b_.txt']);
    });

    test('a text saved as a file under such a name too', () async {
      final (_, phone) = await started();
      final bytes = utf8.encode('hello');
      final id =
          (await phone.offer(1, bytes.length, kind: 'text'))['id'] as String;
      expect(await phone.put('Text%2012%3A30.txt', bytes, id), 200);
      await phone.done(id);
      await eventually(() => shell.shownTexts.isNotEmpty);
      shell.clickText(TextAction.save);
      await eventually(() => shell.notifications.isNotEmpty);
      expect(File('${folder.path}/Text 12_30.txt').readAsStringSync(), 'hello');
    });
  });

  test(
    'on a Mac the words name the Mac, and names are kept as they come',
    () async {
      final (c, phone) = await started();
      expect(c.strings.windows, isFalse);
      final id = (await phone.offer(1, 3))['id'] as String;
      expect(await phone.put('a%3Ab.txt', [1, 2, 3], id), 200);
      await phone.done(id);
      expect(File('${folder.path}/a:b.txt').existsSync(), isTrue);
    },
  );

  group('a received text', () {
    Future<(AppController, Phone)> withText(
      String text, {
      Settings? saved,
      String name = 'Text 2026-11-29 12.30.05.txt',
    }) async {
      final (c, phone) = await started(saved: saved);
      final bytes = utf8.encode(text);
      final id =
          (await phone.offer(1, bytes.length, kind: 'text'))['id'] as String;
      expect(await phone.put(name, bytes, id), 200);
      await phone.done(id);
      await eventually(() => shell.shownTexts.isNotEmpty);
      return (c, phone);
    }

    List<String> inFolder() => folder.existsSync()
        ? folder.listSync().map((e) => e.uri.pathSegments.last).toList()
        : [];

    test('is shown with its sender; nothing is saved, copied or notified '
        'by itself', () async {
      await withText('Buy milk\nand eggs');
      expect(shell.shownTexts.single, (
        from: 'Phone',
        text: 'Buy milk\nand eggs',
      ));
      expect(inFolder(), isEmpty);
      expect(shell.copied, isEmpty);
      expect(shell.notifications, isEmpty);
    });

    test('is shown without asking, also with "Ask me first"', () async {
      await withText(
        'hello',
        saved: Settings(folder: folder.path, askFirst: true),
      );
      expect(shell.asks, isEmpty);
      expect(shell.shownTexts.single.text, 'hello');
    });

    test('Copy puts it on the clipboard and saves nothing', () async {
      await withText('Buy milk');
      shell.clickText(TextAction.copy);
      await eventually(() => shell.copied.isNotEmpty);
      expect(shell.copied, ['Buy milk']);
      await pumpEventQueue();
      expect(inFolder(), isEmpty);
    });

    test('Save as file writes it into the folder under its name and says '
        'so', () async {
      await withText('Привет 📱');
      shell.clickText(TextAction.save);
      await eventually(() => shell.notifications.isNotEmpty);
      expect(
        File('${folder.path}/Text 2026-11-29 12.30.05.txt').readAsStringSync(),
        'Привет 📱',
      );
      final n = shell.notifications.single;
      expect(n.title, 'Text from Phone saved');
      expect(n.body, 'Text 2026-11-29 12.30.05.txt');
      expect(n.names, ['Text 2026-11-29 12.30.05.txt']);
      expect(shell.copied, isEmpty);
      expect(shell.shown, isEmpty, reason: 'Finder only when set');
    });

    test('Save as file never replaces a file of the same name', () async {
      folder.createSync(recursive: true);
      File('${folder.path}/Text 2026-11-29 12.30.05.txt')
          .writeAsStringSync('old');
      await withText('new');
      shell.clickText(TextAction.save);
      await eventually(() => shell.notifications.isNotEmpty);
      expect(inFolder()..sort(), [
        'Text 2026-11-29 12.30.05 (2).txt',
        'Text 2026-11-29 12.30.05.txt',
      ]);
      expect(
        File('${folder.path}/Text 2026-11-29 12.30.05.txt').readAsStringSync(),
        'old',
      );
    });

    test('Save as file with "Show them in Finder" shows the file', () async {
      await withText(
        'hello',
        saved: Settings(folder: folder.path, showOnReceive: true),
      );
      shell.clickText(TextAction.save);
      await eventually(() => shell.shown.isNotEmpty);
      expect(shell.shown.single.$1, folder.path);
      expect(shell.shown.single.$2, ['Text 2026-11-29 12.30.05.txt']);
    });

    test('Save as file into a folder that can\'t be used → the status says '
        'so', () async {
      File('${tmp.path}/blocker').writeAsStringSync('x');
      final (c, _) = await withText(
        'hello',
        saved: Settings(folder: '${tmp.path}/blocker/sub'),
      );
      await shell.clickText(TextAction.save);
      // The page is told that nothing was written, and stays.
      expect(shell.savedAs, isNull);
      expect(shell.textOpen, isTrue);
      await eventually(() => c.problem != null);
      expect(c.problem, "Can't save to this folder. Choose another one.");
    });

    test('a Copy that fails says so to the page, which stays with the '
        'text for another try; later texts still come', () async {
      final (_, phone) = await withText('first');
      shell.copyError = StateError('the clipboard said no');
      await shell.clickText(TextAction.copy);
      expect(shell.copyWent, isFalse);
      expect(shell.textOpen, isTrue);
      expect(shell.shownTexts, hasLength(1));
      expect(shell.copied, isEmpty);
      // The same page, pressed again.
      await shell.clickText(TextAction.copy);
      expect(shell.copyWent, isTrue);
      expect(shell.copied, ['first']);
      expect(shell.textOpen, isTrue);
      await shell.clickText(TextAction.close);

      final bytes = utf8.encode('second');
      final id =
          (await phone.offer(1, bytes.length, kind: 'text'))['id'] as String;
      await phone.put('Text 2026-11-29 12.31.00.txt', bytes, id);
      await phone.done(id);
      await eventually(() => shell.shownTexts.length == 2);
      expect(shell.shownTexts.last.text, 'second');
      await shell.clickText(TextAction.copy);
      expect(shell.copied, ['first', 'second']);
    });

    test('Save as file tells the page the name the file has, and the page '
        'stays; a second save gets a name of its own', () async {
      final (c, _) = await withText('hello');
      await shell.clickText(TextAction.save);
      expect(shell.savedAs, 'Text 2026-11-29 12.30.05.txt');
      expect(shell.textOpen, isTrue);
      // Once more: never over the first one.
      await shell.clickText(TextAction.save);
      expect(shell.savedAs, 'Text 2026-11-29 12.30.05 (2).txt');
      expect(inFolder(), hasLength(2));
      expect(c.textReceipt, isNotNull);
      await shell.clickText(TextAction.close);
      await pumpEventQueue();
      // Closing after it was saved keeps what home says of it.
      expect(c.textReceipt, isNotNull);
    });

    test('Close does nothing', () async {
      await withText('hello');
      shell.clickText(TextAction.close);
      await pumpEventQueue();
      expect(inFolder(), isEmpty);
      expect(shell.copied, isEmpty);
      expect(shell.notifications, isEmpty);
    });

    test('a copied text leaves a receipt, a failed copy does not', () async {
      final (c, _) = await withText('first');
      expect(c.textReceipt, isNull);
      shell.copyError = StateError('the clipboard said no');
      await shell.clickText(TextAction.copy);
      expect(c.textReceipt, isNull);
      await shell.clickText(TextAction.copy);
      final receipt = c.textReceipt!;
      expect(
        (receipt.from, receipt.copied, receipt.folder),
        ('Phone', true, null),
      );
      expect(receipt.at, clock);
      // Closing the page after that does not take it away.
      await shell.clickText(TextAction.close);
      await pumpEventQueue();
      expect(c.textReceipt, isNotNull);
    });

    test('the receipt of a text goes by itself after a while, and the '
        'screen is told', () async {
      resultStays = const Duration(milliseconds: 120);
      final (c, _) = await withText('first');
      shell.clickText(TextAction.copy);
      await eventually(() => c.textReceipt != null);
      var told = 0;
      c.addListener(() => told++);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(c.textReceipt, isNotNull);
      await eventually(() => c.textReceipt == null);
      expect(told, 1);
    });

    test('a saved text leaves a receipt with its folder', () async {
      final (c, _) = await withText('hello');
      shell.clickText(TextAction.save);
      await eventually(() => c.textReceipt != null);
      final receipt = c.textReceipt!;
      expect(
        (receipt.from, receipt.copied, receipt.folder),
        ('Phone', false, folder.path),
      );
    });

    test('a text that could not be saved leaves no receipt', () async {
      File('${tmp.path}/blocker').writeAsStringSync('x');
      final (c, _) = await withText(
        'hello',
        saved: Settings(folder: '${tmp.path}/blocker/sub'),
      );
      shell.clickText(TextAction.save);
      await eventually(() => c.problem != null);
      expect(c.textReceipt, isNull);
    });

    test(
      'a closed text leaves no receipt, and clears an earlier one',
      () async {
        final (c, phone) = await withText('first');
        await shell.clickText(TextAction.copy);
        await shell.clickText(TextAction.close);
        await pumpEventQueue();
        expect(c.textReceipt, isNotNull);
        var told = 0;
        c.addListener(() => told++);

        final bytes = utf8.encode('second');
        final id =
            (await phone.offer(1, bytes.length, kind: 'text'))['id'] as String;
        await phone.put('Text 2026-11-29 12.31.00.txt', bytes, id);
        await phone.done(id);
        await eventually(() => shell.shownTexts.length == 2);
        shell.clickText(TextAction.close);
        await eventually(() => c.textReceipt == null);
        expect(told, greaterThan(0), reason: 'the screen is told');
      },
    );

    /// Another text from [phone], shown once this is over.
    Future<void> another(Phone phone, String text) async {
      final before = shell.shownTexts.length;
      final bytes = utf8.encode(text);
      final id =
          (await phone.offer(1, bytes.length, kind: 'text'))['id'] as String;
      await phone.put('Text 2026-11-29 12.31.00.txt', bytes, id);
      await phone.done(id);
      await eventually(() => shell.shownTexts.length > before);
      await pumpEventQueue();
    }

    test('a second text comes over the first at once, and the first is '
        'still there under it: nothing else keeps it', () async {
      final (_, phone) = await withText('first');
      await another(phone, 'second');
      expect(shell.openTexts, ['first', 'second']);
      await shell.clickText(TextAction.copy);
      expect(shell.copied, ['second']);
      await shell.clickText(TextAction.close);
      expect(shell.openTexts, ['first']);
    });

    test('a text that was copied goes when a newer one comes', () async {
      final (_, phone) = await withText('first');
      await shell.clickText(TextAction.copy);
      expect(shell.openTexts, ['first']);
      await another(phone, 'second');
      expect(shell.openTexts, ['second']);
    });

    test('so does one that was saved, and what home says of it '
        'stays', () async {
      final (c, phone) = await withText('first');
      await shell.clickText(TextAction.save);
      await another(phone, 'second');
      expect(shell.openTexts, ['second']);
      expect(c.textReceipt, isNotNull);
    });

    test('one whose Copy failed stays under the newer one', () async {
      final (_, phone) = await withText('first');
      shell.copyError = StateError('the clipboard said no');
      await shell.clickText(TextAction.copy);
      await another(phone, 'second');
      expect(shell.openTexts, ['first', 'second']);
    });

    test('a text nobody touched goes after twelve hours, and not '
        'before', () async {
      expect(kTextStays, const Duration(hours: 12));
      final (c, _) = await withText('first');
      clock = clock.add(kTextStays - const Duration(minutes: 1));
      c.putAwayOldTexts();
      await pumpEventQueue();
      expect(shell.openTexts, ['first']);
      clock = clock.add(const Duration(minutes: 1));
      c.putAwayOldTexts();
      await pumpEventQueue();
      expect(shell.openTexts, isEmpty);
      expect(inFolder(), isEmpty);
    });

    test('yesterday\'s text is gone when today\'s comes, and closing '
        'today\'s shows no other', () async {
      final (_, phone) = await withText('yesterday');
      clock = clock.add(const Duration(hours: 20));
      await another(phone, 'today');
      expect(shell.openTexts, ['today']);
      await shell.clickText(TextAction.close);
      expect(shell.textOpen, isFalse);
    });

    test('only the old one of two goes', () async {
      final (c, phone) = await withText('first');
      clock = clock.add(const Duration(hours: 8));
      await another(phone, 'second');
      clock = clock.add(const Duration(hours: 5));
      c.putAwayOldTexts();
      await pumpEventQueue();
      expect(shell.openTexts, ['second']);
    });

    test('an old text goes by itself while the app stands open', () async {
      textsEvery = const Duration(milliseconds: 20);
      await withText('first');
      clock = clock.add(kTextStays);
      await eventually(() => !shell.textOpen);
    });

    test('an old text is gone when the phone\'s app is opened '
        'again', () async {
      final (c, _) = await withText('first');
      await c.leftScreen();
      clock = clock.add(kTextStays);
      await c.backOnScreen();
      await pumpEventQueue();
      expect(shell.openTexts, isEmpty);
    });

    test('a text that goes by itself leaves what home says of a newer '
        'one', () async {
      final (c, phone) = await withText('first');
      clock = clock.add(const Duration(hours: 11));
      await another(phone, 'second');
      await shell.clickText(TextAction.copy);
      clock = clock.add(const Duration(hours: 2));
      c.putAwayOldTexts();
      await pumpEventQueue();
      expect(shell.openTexts, ['second']);
      expect(c.textReceipt, isNotNull);
    });
  });

  test('picked files are not copied to the clipboard', () async {
    final (_, phone) = await started();
    final id = (await phone.offer(1, 100, kind: 'files'))['id'] as String;
    await phone.put('notes.txt', utf8.encode('hello'), id);
    await phone.done(id);
    await eventually(() => shell.notifications.isNotEmpty);
    expect(shell.copied, isEmpty);
    expect(shell.notifications.single.title, 'File received from Phone');
  });

  test('the receiver answers with this device\'s id and name', () async {
    final (c, phone) = await started();
    final answer = await phone.offer(1, 10);
    expect(answer['who'], {'id': 'mac1', 'name': "Jordan's MacBook Pro"});
    await c.setName('Desk');
    expect((await phone.offer(1, 10))['who'], {'id': 'mac1', 'name': 'Desk'});
  });

  test('setTarget saves the device', () async {
    final (c, _) = await started();
    await c.setTarget(
      SavedDevice(
        id: 'p1',
        name: 'Phone',
        address: Uri.parse('http://192.168.0.20:8765'),
      ),
    );
    expect(c.settings.target!.name, 'Phone');
    final saved = (await store.load()).target!;
    expect((saved.id, '${saved.address}'), ('p1', 'http://192.168.0.20:8765'));
  });

  test('setTargets saves the devices in their order, and none', () async {
    final (c, _) = await started();
    await c.setTargets([
      const SavedDevice(id: 'l1', name: 'Laptop'),
      SavedDevice(
        id: 'p1',
        name: 'Phone',
        address: Uri.parse('http://192.168.0.20:8765'),
      ),
    ]);
    expect([for (final t in c.settings.targets) t.name], ['Laptop', 'Phone']);
    final saved = (await store.load()).targets;
    expect([for (final t in saved) t.id], ['l1', 'p1']);
    expect('${saved[1].address}', 'http://192.168.0.20:8765');
    await c.setTargets(const []);
    expect(c.settings.targets, isEmpty);
    expect((await store.load()).targets, isEmpty);
  });

  test('problem, canCancelReceiving and lastArrival say how receiving '
      'stands', () async {
    final (c, phone) = await started();
    expect(
      (c.problem, c.canCancelReceiving, c.lastArrival),
      (null, false, null),
    );

    announcer.say(false);
    expect(c.problem, startsWith("Other devices can't find this Mac."));
    announcer.say(true);
    expect(c.problem, isNull);

    final id = (await phone.offer(2, 100))['id'] as String;
    await phone.put('a.jpg', [1], id);
    await eventually(() => c.canCancelReceiving);
    await phone.put('b.jpg', [1], id);
    await phone.done(id);
    await eventually(() => c.lastArrival != null);
    expect(c.canCancelReceiving, isFalse);
    expect((c.lastArrival!.from, c.lastArrival!.count), ('Phone', 2));
  });

  group('suspend and resume', () {
    test('suspend closes the port and stops the announcement', () async {
      final (c, phone) = await started();
      await c.suspend();
      expect(c.listeningPort, isNull);
      expect(announcer.running, isFalse);
      await expectLater(phone.offer(1, 10), throwsA(isA<SocketException>()));
    });

    test('suspend withdraws a request that is being asked about', () async {
      final (c, phone) = await started(
        saved: Settings(folder: folder.path, askFirst: true),
      );
      await phone.offer(1, 10);
      expect(shell.askOpen, isTrue);
      await c.suspend();
      expect(shell.askOpen, isFalse);
      expect(shell.calls, contains('closeAsk'));
    });

    test('resume listens and announces again', () async {
      final (c, _) = await started();
      await c.suspend();
      await c.resume();
      expect(c.listeningPort, isNotNull);
      expect(announcer.running, isTrue);
      expect(announcer.starts, hasLength(2));
      final answer = await Phone(c.listeningPort!).offer(1, 10);
      expect(answer['state'], 'accepted');
      expect(c.problem, isNull);
    });

    test('resume without suspend does nothing', () async {
      final (c, _) = await started();
      final port = c.listeningPort;
      await c.resume();
      expect(c.listeningPort, port);
      expect(announcer.starts, hasLength(1));
    });

    test('suspended twice, resumed once → listening', () async {
      final (c, _) = await started();
      await c.suspend();
      await c.suspend();
      await c.resume();
      expect(c.listeningPort, isNotNull);
    });

    test('resume while suspend is still under way → listening and '
        'announced', () async {
      final (c, _) = await started();
      announcer.stopTakes = const Duration(milliseconds: 50);
      final suspended = c.suspend();
      await c.resume();
      await suspended;
      expect(c.listeningPort, isNotNull);
      expect(announcer.running, isTrue);
      final answer = await Phone(c.listeningPort!).offer(1, 10);
      expect(answer['state'], 'accepted');
      expect(c.problem, isNull);
    });

    test('away and back three times in a row → listening once', () async {
      final (c, _) = await started();
      announcer.stopTakes = const Duration(milliseconds: 10);
      for (var i = 0; i < 3; i++) {
        unawaited(c.suspend());
        unawaited(c.resume());
      }
      await c.resume();
      await eventually(() => c.listeningPort != null && announcer.running);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(c.listeningPort, isNotNull);
      expect(announcer.running, isTrue);
      expect(c.problem, isNull);
    });

    test('away and back while the first announcement is still starting → '
        'listening and announced', () async {
      announcer.startTakes = const Duration(milliseconds: 50);
      final c = build();
      final starting = c.start();
      await eventually(() => announcer.starts.isNotEmpty);
      unawaited(c.suspend());
      await c.resume();
      await starting;
      expect(c.listeningPort, isNotNull);
      expect(announcer.running, isTrue);
      final answer = await Phone(c.listeningPort!).offer(1, 10);
      expect(answer['state'], 'accepted');
    });

    test('a port that was busy is not retried while suspended', () async {
      final squatter = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final c = build(port: squatter.port);
      await c.start();
      await c.suspend();
      await squatter.close();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(c.listeningPort, isNull);
    });
  });

  group('keeping the screen on', () {
    test('while files arrive, released when the request is over', () async {
      final (_, phone) = await started();
      expect(awake, isEmpty);
      final id = (await phone.offer(2, 100))['id'] as String;
      expect(awake, [true]);
      await phone.put('a.jpg', [1], id);
      expect(awake, [true]);
      await phone.done(id);
      await eventually(() => awake.length == 2);
      expect(awake, [true, false]);
    });

    test('while asking; released on Decline', () async {
      final (_, phone) = await started(
        saved: Settings(folder: folder.path, askFirst: true),
      );
      await phone.offer(1, 10);
      expect(awake, [true]);
      shell.answer(false);
      await eventually(() => awake.length == 2);
      expect(awake, [true, false]);
    });

    test('while asking and on through the transfer after Save', () async {
      final (_, phone) = await started(
        saved: Settings(folder: folder.path, askFirst: true),
      );
      final id = (await phone.offer(1, 10))['id'] as String;
      shell.answer(true);
      await pumpEventQueue();
      expect(awake, [true]);
      await phone.put('a.jpg', [1], id);
      await phone.done(id);
      await eventually(() => awake.length == 2);
      expect(awake, [true, false]);
    });

    test('released when the sender gives up while asked', () async {
      final (_, phone) = await started(
        saved: Settings(folder: folder.path, askFirst: true),
      );
      final id = (await phone.offer(1, 10))['id'] as String;
      await phone.done(id);
      await eventually(() => awake.length == 2);
      expect(awake, [true, false]);
    });

    test('released by suspend', () async {
      final (c, phone) = await started();
      await phone.offer(2, 100);
      await c.suspend();
      expect(awake, [true, false]);
    });
  });

  test('without a login item, start and setStartAtLogin don\'t fail', () async {
    final c = controller = AppController(
      store: store,
      shell: shell,
      announcer: announcer,
      secret: 't0k',
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: (_) {},
    );
    await c.start();
    await c.setStartAtLogin(false);
    expect(c.settings.startAtLogin, isFalse);
    expect(c.listeningPort, isNotNull);
  });

  test('on an iPhone or iPad the words name it: what can\'t find it, and in '
      'every language', () async {
    system = ['en'];
    final c = controller = AppController(
      apple: 'iPad',
      store: store,
      shell: shell,
      announcer: announcer,
      secret: 't0k',
      port: 0,
      address: InternetAddress.loopbackIPv4,
      notFindable: (s) => s.phoneNotFindable,
      systemLanguages: () => system,
      log: (_) {},
    );
    await c.start();
    expect(c.strings.apple, 'iPad');
    expect(c.strings.thisPhone, 'This iPad');
    announcer.say(false);
    expect(c.problem, contains("can't find this iPad"));
    expect(c.problem, contains('Local Network'));
    await c.setLanguage('ru');
    expect(c.strings.thisPhone, 'Этот iPad');
  });

  test('the not-findable text is the one given', () async {
    final c = controller = AppController(
      store: store,
      shell: shell,
      announcer: announcer,
      secret: 't0k',
      port: 0,
      address: InternetAddress.loopbackIPv4,
      notFindable: (s) => s.phoneNotFindable,
      log: (_) {},
    );
    await c.start();
    announcer.say(false);
    expect(
      c.problem,
      "Other devices can't find this phone. Check that Wi-Fi is on.",
    );
  });

  group('in the background', () {
    test('start says whether to stay in the background, in the language '
        'shown, before it asks about notifications', () async {
      system = ['ru'];
      await started();
      expect(shell.backgrounds, [(true, Lang.ru)]);
      expect(
        shell.calls.indexOf('setBackground'),
        lessThan(shell.calls.indexOf('allowNotifications')),
      );
    });

    test('a saved "off" is what start says', () async {
      await started(saved: Settings(folder: folder.path, background: false));
      expect(shell.backgrounds, [(false, Lang.en)]);
    });

    test('setBackground saves, tells the shell, and finds out again '
        'whether notifications are allowed', () async {
      final (c, _) = await started();
      shell.backgrounds.clear();
      shell.calls.clear();
      await c.setBackground(false);
      expect(shell.backgrounds, [(false, Lang.en)]);
      expect((await store.load()).background, isFalse);

      shell.notificationsAllowed = false;
      await c.setBackground(true);
      await pumpEventQueue();
      expect(shell.backgrounds, [(false, Lang.en), (true, Lang.en)]);
      expect((await store.load()).background, isTrue);
      expect(c.hint, isNotNull);
    });

    test('the permanent notification follows a change of language', () async {
      final (c, _) = await started();
      shell.backgrounds.clear();
      await c.setLanguage('sr');
      expect(shell.backgrounds, [(true, Lang.sr)]);
    });

    test('leaving the screen keeps a device that receives in the '
        'background listening', () async {
      final (c, phone) = await started();
      await c.leftScreen();
      expect(c.listeningPort, isNotNull);
      expect((await phone.offer(1, 10))['state'], 'accepted');
      await c.backOnScreen();
      expect(c.listeningPort, isNotNull);
    });

    test('leaving the screen stops one that doesn\'t; coming back '
        'starts it again', () async {
      final (c, _) = await started(
        saved: Settings(folder: folder.path, background: false),
      );
      await c.leftScreen();
      expect(c.listeningPort, isNull);
      await c.backOnScreen();
      expect(c.listeningPort, isNotNull);
    });

    test('the words for "notifications are off" are the ones given', () async {
      shell.notificationsAllowed = false;
      final c = controller = AppController(
        store: store,
        shell: shell,
        announcer: announcer,
        secret: 't0k',
        port: 0,
        address: InternetAddress.loopbackIPv4,
        notificationsOff: (s) => s.noticesOff,
        systemLanguages: () => ['en'],
        log: (_) {},
      );
      await c.start();
      await pumpEventQueue();
      expect(c.hint, en.noticesOff);
    });
  });

  group('language', () {
    test('with no choice, the system\'s language is shown', () async {
      system = ['ru', 'en'];
      final (c, _) = await started();
      expect(c.strings.lang, Lang.ru);
    });

    test('a system language the app doesn\'t have → English', () async {
      system = ['de'];
      final (c, _) = await started();
      expect(c.strings.lang, Lang.en);
    });

    test('a saved choice wins over the system', () async {
      system = ['ru'];
      final (c, _) = await started(
        saved: Settings(folder: folder.path, language: 'sr'),
      );
      expect(c.strings.lang, Lang.sr);
    });

    test('setLanguage changes it at once, saves it, tells the screen and '
        'the menu', () async {
      final (c, _) = await started();
      var told = 0;
      c.addListener(() => told++);
      shell.menus.clear();
      await c.setLanguage('ru');
      expect(c.strings.lang, Lang.ru);
      expect(told, greaterThan(0));
      expect(shell.menus, [Lang.ru]);
      expect((await store.load()).language, 'ru');

      system = ['sr'];
      await c.setLanguage(null);
      expect(c.strings.lang, Lang.sr);
      expect(shell.menus, [Lang.ru, Lang.sr]);
      expect((await store.load()).language, isNull);
    });

    test('with no choice, a change of the system\'s languages while it runs '
        'reaches the screen, the menu and the notification at once', () async {
      final (c, _) = await started();
      var told = 0;
      c.addListener(() => told++);
      shell.menus.clear();
      shell.backgrounds.clear();
      system = ['ru'];
      await c.systemLanguagesChanged();
      expect(c.strings.lang, Lang.ru);
      expect(told, greaterThan(0));
      expect(shell.menus, [Lang.ru]);
      expect(shell.backgrounds, [(true, Lang.ru)]);
    });

    test('a language chosen in the settings stays when the system\'s '
        'changes', () async {
      final (c, _) = await started(
        saved: Settings(folder: folder.path, language: 'sr'),
      );
      shell.menus.clear();
      shell.backgrounds.clear();
      system = ['ru'];
      await c.systemLanguagesChanged();
      expect(c.strings.lang, Lang.sr);
      expect(shell.menus, isEmpty);
      expect(shell.backgrounds, isEmpty);
    });

    test('the menu is put into the language at start', () async {
      system = ['ru'];
      await started();
      expect(shell.menus, [Lang.ru]);
    });

    test('the question is asked in the language', () async {
      system = ['ru'];
      final (_, phone) = await started(
        saved: Settings(folder: folder.path, askFirst: true),
      );
      await phone.offer(3, 4200000);
      expect(shell.asks.single, 'Phone хочет отправить 3 файла (4,2 МБ)');
      expect(shell.askedIn, [Lang.ru]);
      shell.answer(false);
    });

    test('a problem is said in the language', () async {
      system = ['sr'];
      final (c, _) = await started();
      announcer.say(false);
      expect(c.problem, startsWith('Drugi uređaji ne vide ovaj Mac.'));
    });
  });

  group('the key', () {
    /// A port that nothing listens on now.
    Future<int> freePort() async {
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = socket.port;
      await socket.close();
      return port;
    }

    test('what the device did with its network is written down for Check '
        'connection: listening, adding, the key, arrivals; never a file\'s '
        'name, the digits or the key', () async {
      keyless();
      final c = build();
      await c.start();
      final bare = c.answeringPort!;
      await c.startFirstDevice();
      final port = c.listeningPort!;
      await c.openAdding();
      final digits = c.adding!.digits;
      c.closeAdding();
      final key = CircleKey.decode((await store.load()).key!)!;
      final phone = Phone(
        port,
        identity: CircleIdentity.of(key),
        token: key.bearer,
      );
      final id =
          (await phone.offer(1, 3, files: {'secret-plan.pdf': 3}))['id']
              as String;
      await phone.put('secret-plan.pdf', [1, 2, 3], id, file: 0);
      await phone.done(id);
      await eventually(() => c.lastArrival != null);
      await c.startOver();
      final lines = [for (final e in c.events.recent) e.text];
      expect(lines, [
        'Not set up: answering on port $bare, accepting nothing',
        'Key: this device was set up',
        'Stopped listening',
        'Listening on port $port',
        'Add another device: opened',
        'Add another device: closed',
        'Arrival from Phone: saved, 1 of 1 files saved, 0.0 MB',
        'Key: changed',
        'Stopped listening',
        'Listening on port ${c.listeningPort}',
      ]);
      final all = lines.join('\n');
      for (final secret in [
        'secret-plan',
        digits,
        key.encode(),
        key.bearer,
        (await store.load()).key!,
      ]) {
        expect(all, isNot(contains(secret)), reason: secret);
      }
    });

    test('a port that is taken is written down', () async {
      final taken = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(taken.close);
      final c = build(port: taken.port);
      await c.start();
      expect(
        [for (final e in c.events.recent) e.text],
        ['Cannot listen: port ${taken.port} is taken'],
      );
    });

    test('without a key the device says only that it is not set up: it '
        'announces that, answers who it is, and takes nothing', () async {
      keyless();
      final c = build();
      await c.start();
      expect(c.hasKey, isFalse);
      expect((c.circle, c.identity, c.tag), (null, null, null));
      expect(c.access?.bearer, isNull);
      // It does not receive, and says so; it only answers.
      expect(c.listeningPort, isNull);
      expect(c.problem, isNull);
      final port = c.answeringPort!;
      expect(announcer.tags, [null]);
      expect(announcer.joinings, [false]);
      expect(announcer.starts.single.$2, port);

      // Whoever asks, with whatever certificate it takes.
      final http = anyCertificateClient();
      addTearDown(() => http.close(force: true));
      Future<(int, String)> ask(String method, String path) async {
        final request = await http.openUrl(
          method,
          Uri.parse('https://127.0.0.1:$port$path'),
        );
        request.headers.set('authorization', 'Bearer ${testKey.bearer}');
        final response = await request.close();
        return (response.statusCode, await utf8.decodeStream(response));
      }

      final (status, body) = await ask('GET', '/who');
      expect(status, 200);
      expect(jsonDecode(body), {
        'who': {'id': 'mac1', 'name': "Jordan's MacBook Pro"},
        'v': '2',
        'setup': false,
      });
      expect((await ask('POST', '/offer')).$1, 404);
      expect((await ask('PUT', '/upload/a.txt')).$1, 404);
      expect((await ask('POST', '/join/start')).$1, 404);
      expect(shell.asks, isEmpty);
      expect(folder.existsSync(), isFalse);
      // The search of a device that is set up does not take it for one of
      // its own: its certificate holds no key anyone has.
      expect(
        await askWho(
          circleClient(testIdentity),
          Uri.parse('https://127.0.0.1:$port'),
          tag: testKey.tag,
        ),
        isNull,
      );

      // The same once it is back on the screen; there is nothing to add to.
      await c.suspend();
      expect(c.answeringPort, isNull);
      await c.resume();
      await c.openAdding();
      expect(c.adding, isNull);
      expect(c.listeningPort, isNull);
      expect(announcer.tags, [null, null]);
      expect(announcer.joinings, [false, false]);
    });

    test('once it has its key, the device stops saying it is not set up: it '
        'listens and announces in its circle, on the same port', () async {
      keyless();
      final port = await freePort();
      final c = build(port: port);
      await c.start();
      expect(c.answeringPort, port);
      await c.startFirstDevice();
      final key = CircleKey.decode((await store.load()).key!)!;
      expect(c.listeningPort, port);
      expect(announcer.tags, [null, key.tag]);
      final phone = Phone(
        port,
        identity: CircleIdentity.of(key),
        token: key.bearer,
      );
      expect((await phone.offer(1, 10))['state'], 'accepted');
    });

    test('Set up my first device makes a key and listens over TLS', () async {
      keyless();
      final c = build();
      await c.start();
      var told = 0;
      c.addListener(() => told++);
      await c.startFirstDevice();
      expect(c.hasKey, isTrue);
      expect(told, greaterThan(0));
      // The key is in the settings, and it is what the device listens and
      // announces with.
      final key = CircleKey.decode((await store.load()).key!)!;
      expect(c.circle, key);
      expect((c.access?.bearer, c.tag), (key.bearer, key.tag));
      expect(announcer.tags, [null, key.tag]);
      expect(announcer.joinings, [false, false]);
      final port = c.listeningPort!;
      final phone = Phone(
        port,
        identity: CircleIdentity.of(key),
        token: key.bearer,
      );
      expect((await phone.offer(1, 10))['state'], 'accepted');
      // A key that no other device has: a device of the test circle does
      // not reach it...
      await expectLater(Phone(port).offer(1, 10), throwsA(isA<IOException>()));
      // ...nor a request in plain HTTP.
      final plain = HttpClient();
      addTearDown(() => plain.close(force: true));
      await expectLater(() async {
        final request = await plain.getUrl(
          Uri.parse('http://127.0.0.1:$port/who'),
        );
        await (await request.close()).drain<void>();
      }(), throwsA(isA<IOException>()));
      // A second tap keeps the key.
      await c.startFirstDevice();
      expect(c.circle, key);
      expect(announcer.tags, [null, key.tag]);
    });

    test('requests need the circle\'s bearer: another circle\'s, or the '
        'build\'s bare secret, is refused', () async {
      final (c, phone) = await started();
      expect(c.access?.bearer, testKey.bearer);
      expect((await phone.offer(1, 10))['state'], 'accepted');
      await phone.done('x');
      final port = c.listeningPort!;
      expect(await Phone(port, token: otherKey.bearer).put('a', [1], 'x'), 401);
      expect(await Phone(port, token: 't0k').put('a', [1], 'x'), 401);
    });

    test(
      'the announcement carries the circle\'s tag, and Add another device is '
      'not open',
      () async {
        final (c, _) = await started();
        expect(c.tag, testKey.tag);
        expect(announcer.tags, [testKey.tag]);
        expect(announcer.joinings, [false]);
      },
    );

    test('the identity is one object for one key, and a new one for a new '
        'key', () async {
      final (c, _) = await started();
      final first = c.identity!;
      expect(identical(c.identity, first), isTrue);
      expect(first.publicPoint, testIdentity.publicPoint);
      await c.startOver();
      final second = c.identity!;
      expect(identical(second, first), isFalse);
      expect(identical(c.identity, second), isTrue);
      expect(c.circle, isNot(testKey));
      await c.takeKey(otherKey);
      expect(identical(c.identity, second), isFalse);
      expect(identical(c.identity, c.identity), isTrue);
      expect(c.identity!.publicPoint, otherIdentity.publicPoint);
      expect(CircleKey.decode((await store.load()).key!), otherKey);
    });

    test('a new key that cannot be saved is not used: the device goes on '
        'with the key it had, as after a restart; a new try saves', () async {
      final (c, _) = await started();
      final support = store.file.parent.path;
      // Nothing can be written beside the settings file now.
      await Process.run('chmod', ['555', support]);
      addTearDown(() => Process.run('chmod', ['755', support]));
      // What the screens were told last.
      CircleKey? told;
      c.addListener(() => told = c.circle);
      // Add another device was open: it closes all the same.
      await c.openAdding();

      await expectLater(c.startOver(), throwsA(isA<FileSystemException>()));
      expect(c.circle, testKey);
      expect(c.tag, testKey.tag);
      expect(c.hasKey, isTrue);
      expect(CircleKey.decode((await store.load()).key!), testKey);
      expect(told, testKey, reason: 'the screens hear it went back');
      expect(c.adding, isNull);
      await eventually(() => announcer.joinings.last == false);
      expect(announcer.tags.last, testKey.tag);

      await Process.run('chmod', ['755', support]);
      await c.startOver();
      expect(c.circle, isNot(testKey));
      expect(CircleKey.decode((await store.load()).key!), c.circle);
    });

    test(
      'a Reset encryption that cannot be saved leaves the old circle reaching '
      'this device, on the receiver it had',
      () async {
        final (c, phone) = await started();
        final port = c.listeningPort;
        final support = store.file.parent.path;
        await Process.run('chmod', ['555', support]);
        addTearDown(() => Process.run('chmod', ['755', support]));

        await expectLater(c.startOver(), throwsA(isA<FileSystemException>()));
        // Whatever was asked of the receiver meanwhile is over.
        await c.resume();
        expect((await phone.offer(1, 10))['state'], 'accepted');
        expect(c.listeningPort, port);
      },
    );

    test('Set up my first device with a key that cannot be saved is not '
        'used: nothing listens or announces, and a new tap saves it', () async {
      keyless();
      final c = build();
      await c.start();
      final support = store.file.parent.path;
      await Process.run('chmod', ['555', support]);
      addTearDown(() => Process.run('chmod', ['755', support]));
      // What the screens were told, each time.
      final told = <bool>[];
      c.addListener(() => told.add(c.hasKey));

      await expectLater(
        c.startFirstDevice(),
        throwsA(isA<FileSystemException>()),
      );
      await c.resume();
      expect(c.hasKey, isFalse);
      expect((await store.load()).key, isNull);
      expect(told.last, isFalse, reason: 'the screens hear it went back');
      expect(c.listeningPort, isNull);
      // Never in the circle of the key that was not saved; and it says
      // again that it is not set up.
      expect(announcer.tags, everyElement(isNull));
      expect(c.answeringPort, isNotNull);

      await Process.run('chmod', ['755', support]);
      await c.startFirstDevice();
      expect(c.hasKey, isTrue);
      expect(CircleKey.decode((await store.load()).key!), c.circle);
      expect(announcer.tags.last, c.tag);
    });

    test('a listen that starts while a new key is being saved goes back to '
        'the key in the file when the save fails', () async {
      final (c, _) = await started(
        saved: Settings(folder: folder.path, background: false),
      );
      // Off the screen this phone does not listen.
      await c.leftScreen();
      expect(c.listeningPort, isNull);
      final support = store.file.parent.path;
      await Process.run('chmod', ['555', support]);
      addTearDown(() => Process.run('chmod', ['755', support]));

      final saving = c.startOver();
      // Back on the screen while the key is being saved: it listens with
      // the key of that moment, the one that is not saved yet.
      final back = c.backOnScreen();
      await expectLater(saving, throwsA(isA<FileSystemException>()));
      await back;
      // Whatever was asked of the receiver meanwhile is over.
      await c.resume();

      expect(c.circle, testKey);
      expect(CircleKey.decode((await store.load()).key!), testKey);
      expect(announcer.tags.last, testKey.tag);
      // A device of the circle in the file still reaches it.
      expect((await Phone(c.listeningPort!).offer(1, 10))['state'], 'accepted');
    });

    test('Reset encryption makes a new key: a request with the old bearer gets '
        '401, and a send after both have the new key goes through', () async {
      final port = await freePort();
      final c = build(port: port);
      await c.start();
      // The other device, which sends to this one as the app wires it.
      final home = Directory('${tmp.path}/other')..createSync();
      final otherStore = SettingsStore(
        File('${home.path}/settings.json'),
        defaultFolder: '${home.path}/in',
        defaultName: () async => 'Pixel 8',
      );
      await otherStore.save(
        Settings(folder: '${home.path}/in', key: testKey.encode()),
      );
      final other = AppController(
        store: otherStore,
        shell: FakeShell(),
        announcer: FakeAnnouncer(),
        secret: 't0k',
        port: 0,
        address: InternetAddress.loopbackIPv4,
        log: (_) {},
      );
      await other.start();
      addTearDown(other.close);
      final client = PeerClient(access: () => other.access);
      addTearDown(client.close);
      final base = Uri.parse('https://127.0.0.1:$port');
      final note = File('${home.path}/note.txt')..writeAsStringSync('hello');

      Future<bool> send() async {
        final reply = await client.offer(
          base,
          count: 1,
          bytes: 5,
          kind: OfferKind.files,
          from: other.settings.me,
        );
        if (reply?.state != OfferState.accepted) return false;
        final sent = await client.upload(base, note, reply!.id!);
        await client.done(base, reply.id!);
        return sent == UploadOutcome.saved;
      }

      expect(await send(), isTrue);
      await c.startOver();
      expect(c.listeningPort, port);
      final fresh = c.circle!;
      expect(fresh, isNot(testKey));
      // The old bearer, over a connection to the new certificate: 401.
      expect(
        await Phone(
          port,
          identity: c.identity,
          token: testKey.bearer,
        ).put('a', [1], 'x'),
        401,
      );
      // The other device, still with the old key, does not reach it.
      expect(await send(), isFalse);
      // Once it has the new key, its next send goes through.
      await other.takeKey(fresh);
      expect(await send(), isTrue);
      expect(folder.listSync(), hasLength(2));
    });
  });

  group('the devices it has reached', () {
    const pixel = Peer(id: 'aaaaaaaa11111111', name: 'Pixel 8');
    const tablet = Peer(id: 'bbbbbbbb22222222', name: 'iPad');
    final ticked = [
      SavedDevice(id: pixel.id, name: pixel.name),
      SavedDevice(id: tablet.id, name: tablet.name),
    ];

    test('a device that was seen is known with this moment, and with a '
        'new name when it shows one', () async {
      final (c, _) = await started();
      expect(c.knownDevices, isEmpty);
      var told = 0;
      c.addListener(() => told++);
      c.sawDevice(pixel);
      expect(told, 1);
      expect(c.knownDevices[pixel.id]!.name, 'Pixel 8');
      expect(c.knownDevices[pixel.id]!.lastSeen, clock.toUtc());
      clock = clock.add(const Duration(minutes: 12));
      c.sawDevice(const Peer(id: 'aaaaaaaa11111111', name: 'Pixel 8 Pro'));
      expect(c.knownDevices.values.single.name, 'Pixel 8 Pro');
      expect(c.knownDevices.values.single.lastSeen, clock.toUtc());
    });

    test(
      'what it said of itself is known with it: its type, and that it '
      'keeps folders; a later contact that says nothing keeps both',
      () async {
        final (c, _) = await started();
        c.sawDevice(tablet, type: DeviceType.tablet, folders: true);
        expect(c.knownDevices[tablet.id]!.type, DeviceType.tablet);
        expect(c.knownDevices[tablet.id]!.folders, isTrue);
        c.sawDevice(tablet);
        expect(c.knownDevices[tablet.id]!.type, DeviceType.tablet);
        expect(c.knownDevices[tablet.id]!.folders, isTrue);
        c.sawDevice(pixel);
        expect(c.knownDevices[pixel.id]!.type, DeviceType.unknown);
        expect(c.knownDevices[pixel.id]!.folders, isNull);
      },
    );

    test(
      'that it can check for duplicates is known with it, and stays',
      () async {
        final (c, _) = await started();
        c.sawDevice(tablet, checks: true);
        expect(c.knownDevices[tablet.id]!.checks, isTrue);
        c.sawDevice(tablet);
        expect(c.knownDevices[tablet.id]!.checks, isTrue);
        c.sawDevice(pixel);
        expect(c.knownDevices[pixel.id]!.checks, isNull);
      },
    );

    test('not this device itself, and nothing without a key', () async {
      final (c, _) = await started();
      c.sawDevice(Peer(id: c.settings.id, name: 'Me'));
      expect(c.knownDevices, isEmpty);
      await c.close();
      keyless();
      final bare = build();
      await bare.start();
      bare.sawDevice(pixel);
      expect(bare.knownDevices, isEmpty);
    });

    test('they are kept in the database, under the circle\'s tag and '
        'never its key', () async {
      final db = memoryStore();
      known = KnownDevices(store: db);
      final (c, _) = await started();
      c.sawDevice(pixel);
      expect(db.devices(testKey.tag).single.id, pixel.id);
      expect(testKey.tag, isNot(contains(testKey.encode())));
    });

    test('a device whose files arrived is known from then', () async {
      final (c, phone) = await started();
      final id =
          (await phone.offer(
                1,
                3,
                from: {'id': pixel.id, 'name': 'Pixel 8'},
              ))['id']
              as String;
      await phone.put('a.txt', [1, 2, 3], id);
      await phone.done(id);
      await eventually(() => c.lastArrival != null);
      expect(c.knownDevices.keys, [pixel.id]);
    });

    test('a device that asks to send is heard at once: who it is, and '
        'where it can be asked back, at the port every device listens '
        'on', () async {
      final (c, phone) = await started();
      final heard = <(Peer, Uri?)>[];
      c.onHeard = (from, address) => heard.add((from, address));
      await phone.offer(1, 3, from: {'id': pixel.id, 'name': 'Pixel 8'});
      expect(heard, hasLength(1));
      expect(heard.single.$1.id, pixel.id);
      expect(heard.single.$1.name, 'Pixel 8');
      expect(heard.single.$2, Uri.parse('https://127.0.0.1:8765'));
      // Seen now, before anything of it has arrived.
      expect(c.knownDevices[pixel.id]!.lastSeen, clock.toUtc());
    });

    test('a device that speaks again and again is not written down each '
        'time', () async {
      final (c, phone) = await started();
      var heard = 0;
      c.onHeard = (_, _) => heard++;
      final first = clock.toUtc();
      await phone.offer(1, 3, from: {'id': pixel.id, 'name': 'Pixel 8'});
      clock = clock.add(const Duration(seconds: 1));
      await phone.offer(1, 3, from: {'id': pixel.id, 'name': 'Pixel 8'});
      expect(heard, 2);
      expect(c.knownDevices[pixel.id]!.lastSeen, first);
      clock = clock.add(const Duration(seconds: 10));
      await phone.offer(1, 3, from: {'id': pixel.id, 'name': 'Pixel 8'});
      expect(c.knownDevices[pixel.id]!.lastSeen, clock.toUtc());
    });

    test('a sender that names itself with no device id is not heard', () async {
      final (c, phone) = await started();
      var heard = 0;
      c.onHeard = (_, _) => heard++;
      await phone.offer(1, 3);
      expect(heard, 0);
    });

    test('while a device is asked about, and while its files arrive, it '
        'is the one that is talking to this device', () async {
      final (c, phone) = await started(
        saved: Settings(folder: folder.path, askFirst: true),
      );
      expect(c.receivingFrom, isNull);
      final from = {'id': pixel.id, 'name': 'Pixel 8'};
      final id = (await phone.offer(2, 6, from: from))['id'] as String;
      expect(c.receivingFrom, pixel.id);
      shell.answer(true);
      await pumpEventQueue();
      await phone.put('a.txt', [1, 2, 3], id);
      await eventually(() => c.arrival != null);
      expect(c.receivingFrom, pixel.id);
      await phone.done(id);
      await eventually(() => c.lastArrival != null);
      expect(c.receivingFrom, isNull);
    });

    test('a request that is declined leaves nobody talking', () async {
      final (c, phone) = await started(
        saved: Settings(folder: folder.path, askFirst: true),
      );
      await phone.offer(1, 3, from: {'id': pixel.id, 'name': 'Pixel 8'});
      expect(c.receivingFrom, pixel.id);
      shell.answer(false);
      await pumpEventQueue();
      expect(c.receivingFrom, isNull);
    });

    test('a sender that names itself with no device id is not written '
        'down', () async {
      final (c, phone) = await started();
      final id = (await phone.offer(1, 3))['id'] as String;
      await phone.put('a.txt', [1, 2, 3], id);
      await phone.done(id);
      await eventually(() => c.lastArrival != null);
      expect(c.knownDevices, isEmpty);
    });

    test('a device whose text arrived is known from then', () async {
      final (c, phone) = await started();
      final id =
          (await phone.offer(
                1,
                2,
                kind: 'text',
                from: {'id': tablet.id, 'name': 'iPad'},
              ))['id']
              as String;
      await phone.put('Text.txt', utf8.encode('hi'), id);
      await phone.done(id);
      await eventually(() => shell.shownTexts.isNotEmpty);
      expect(c.knownDevices.keys, [tablet.id]);
    });

    test('a device whose request saved nothing was there all the same: it '
        'is written down as seen when it asked', () async {
      final (c, phone) = await started(
        saved: Settings(folder: folder.path, askFirst: true),
      );
      final id =
          (await phone.offer(
                1,
                3,
                from: {'id': pixel.id, 'name': 'Pixel 8'},
              ))['id']
              as String;
      await eventually(() => shell.askOpen);
      shell.answer(false);
      await eventually(() => !shell.askOpen);
      await phone.state(id);
      await pumpEventQueue();
      // It asked, so it was there: since 2.2.1 that is a contact.
      expect(c.knownDevices.keys, [pixel.id]);
    });

    test('Reset encryption: the known devices of the old circle '
        'and the ticks go; the saved files stay', () async {
      final db = memoryStore();
      known = KnownDevices(store: db);
      final (c, _) = await started(
        saved: Settings(folder: folder.path, targets: ticked),
      );
      folder.createSync(recursive: true);
      File('${folder.path}/kept.txt').writeAsStringSync('kept');
      c.sawDevice(pixel);
      c.sawDevice(tablet);
      await c.startOver();
      expect(c.knownDevices, isEmpty);
      expect(db.devices(testKey.tag), isEmpty);
      expect(c.settings.targets, isEmpty);
      expect((await store.load()).targets, isEmpty);
      expect(File('${folder.path}/kept.txt').readAsStringSync(), 'kept');
    });

    test('added to other devices: the same', () async {
      final (c, _) = await started(
        saved: Settings(folder: folder.path, targets: ticked),
      );
      c.sawDevice(pixel);
      await c.takeKey(otherKey);
      expect(c.knownDevices, isEmpty);
      expect(c.settings.targets, isEmpty);
      // Back in the first circle, nothing of before is there.
      await c.takeKey(testKey);
      expect(c.knownDevices, isEmpty);
    });

    test('the same key again changes nothing', () async {
      final (c, _) = await started(
        saved: Settings(folder: folder.path, targets: ticked),
      );
      c.sawDevice(pixel);
      await c.takeKey(testKey);
      expect(c.knownDevices, hasLength(1));
      expect(c.settings.targets, hasLength(2));
    });

    test('a first key keeps the ticks the device had', () async {
      store.file.writeAsStringSync(
        jsonEncode({
          'targets': [for (final device in ticked) device.toJson()],
        }),
      );
      final c = build();
      await c.start();
      await c.startFirstDevice();
      expect(c.settings.targets, hasLength(2));
      expect((await store.load()).targets, hasLength(2));
    });

    test('a new key that cannot be saved leaves the ticks and the known '
        'devices as they were', () async {
      final (c, _) = await started(
        saved: Settings(folder: folder.path, targets: ticked),
      );
      c.sawDevice(pixel);
      final support = store.file.parent.path;
      await Process.run('chmod', ['555', support]);
      addTearDown(() => Process.run('chmod', ['755', support]));
      await expectLater(c.startOver(), throwsA(isA<FileSystemException>()));
      expect(c.settings.targets, hasLength(2));
      expect(c.knownDevices.keys, [pixel.id]);
    });

    test('a device that has another id now is forgotten', () async {
      final (c, _) = await started();
      c.sawDevice(pixel);
      c.sawDevice(tablet);
      c.forgetDevice(pixel.id);
      expect(c.knownDevices.keys, [tablet.id]);
    });
  });

  group('Add another device', () {
    const newDevice = Peer(id: 'a1b2c3d4e5f60011', name: 'Pixel 8');
    late PeerClient guest;

    setUp(() => guest = PeerClient(access: () => null));
    tearDown(() => guest.close());

    Uri baseOf(AppController c) =>
        Uri.parse('https://127.0.0.1:${c.listeningPort}');

    /// Digits other than [digits].
    String other(String digits) => digits == '418205' ? '418206' : '418205';

    /// The new device's handshake with [c], with [digits]: the key it gets,
    /// or what [c] refuses it with.
    Future<CircleKey> handshake(AppController c, String digits) async {
      final join = JoinGuest(
        digits: digits,
        me: newDevice,
        host: c.settings.me,
      );
      final start = await guest.joinStart(baseOf(c), newDevice, join.share);
      return join.open(
        await guest.joinFinish(
          baseOf(c),
          start.session,
          join.confirmFor(start),
        ),
      );
    }

    /// What [c] answers when it is asked who it is.
    Future<Map<String, dynamic>> who(AppController c) async {
      final client = circleClient(c.identity);
      try {
        final request = await client.getUrl(baseOf(c).replace(path: '/who'));
        final response = await request.close();
        return jsonDecode(await response.transform(utf8.decoder).join())
            as Map<String, dynamic>;
      } finally {
        client.close(force: true);
      }
    }

    const longer = Duration(hours: 1);

    test('asked who it is, it says its type, as that is now', () async {
      final (c, _) = await started();
      expect((await who(c))['type'], 'phone');
      await c.setDeviceType(DeviceType.tablet);
      expect((await who(c))['type'], 'tablet');
    });

    test('opens with six new digits for five minutes, announces join and '
        'says join when asked', () async {
      final (c, _) = await started();
      expect(c.adding, isNull);
      expect(await who(c), isNot(contains('join')));
      var told = 0;
      c.addListener(() => told++);
      await c.openAdding();
      expect(told, greaterThan(0));
      final adding = c.adding!;
      expect(adding.digits, matches(RegExp(r'^[0-9]{6}$')));
      expect(adding.left, kJoinOpenFor);
      expect(adding.state, JoinHostState.open);
      expect((adding.failures, adding.addedName), (0, null));
      expect(announcer.joinings, [false, true]);
      expect(announcer.tags.last, testKey.tag);
      expect((await who(c))['join'], isTrue);
    });

    test('it counts down every second', () async {
      final (c, _) = await started();
      await c.openAdding();
      final adding = c.adding!;
      var told = 0;
      adding.addListener(() => told++);
      clock = clock.add(const Duration(seconds: 8));
      await eventually(
        () => adding.left == const Duration(minutes: 4, seconds: 52),
      );
      expect(told, greaterThan(0));
      expect(adding.state, JoinHostState.open);
    });

    test('it closes when a device was added, which it names at once, and '
        'then announces without join', () async {
      final (c, _) = await started(countdownEvery: longer);
      await c.openAdding();
      final adding = c.adding!;
      expect(await handshake(c, adding.digits), testKey);
      expect(adding.state, JoinHostState.added);
      expect(adding.addedName, 'Pixel 8');
      expect(adding.left, Duration.zero);
      expect(announcer.joinings, [false, true, false]);
      expect(await who(c), isNot(contains('join')));
      await expectLater(
        handshake(c, adding.digits),
        throwsA(isA<JoinClosed>()),
      );
      // It stays, to say so, until it is closed.
      expect(c.adding, same(adding));
    });

    test('it closes after three failures, and then announces without '
        'join', () async {
      final (c, _) = await started(countdownEvery: longer);
      await c.openAdding();
      final adding = c.adding!;
      for (var i = 1; i <= kJoinTries; i++) {
        await expectLater(
          handshake(c, other(adding.digits)),
          throwsA(isA<JoinNoMatch>()),
        );
        expect(adding.failures, i);
      }
      expect(adding.state, JoinHostState.tooManyTries);
      expect(announcer.joinings, [false, true, false]);
      expect(await who(c), isNot(contains('join')));
      await expectLater(
        handshake(c, adding.digits),
        throwsA(isA<JoinClosed>()),
      );
    });

    test('it closes after five minutes, and then announces without '
        'join', () async {
      final (c, _) = await started();
      await c.openAdding();
      final adding = c.adding!;
      clock = clock.add(kJoinOpenFor);
      await eventually(() => adding.state == JoinHostState.expired);
      expect(adding.left, Duration.zero);
      expect(announcer.joinings, [false, true, false]);
      expect(await who(c), isNot(contains('join')));
      await expectLater(
        handshake(c, adding.digits),
        throwsA(isA<JoinClosed>()),
      );
    });

    test('closeAdding closes it, and then it announces without join', () async {
      final (c, _) = await started();
      await c.openAdding();
      final digits = c.adding!.digits;
      var told = 0;
      c.addListener(() => told++);
      c.closeAdding();
      expect(c.adding, isNull);
      expect(told, greaterThan(0));
      await pumpEventQueue();
      expect(announcer.joinings, [false, true, false]);
      expect(await who(c), isNot(contains('join')));
      await expectLater(handshake(c, digits), throwsA(isA<JoinClosed>()));
    });

    test('closed when its time has just run out, before the countdown has '
        'noticed, it is announced without join all the same', () async {
      final (c, _) = await started(countdownEvery: longer);
      await c.openAdding();
      clock = clock.add(kJoinOpenFor);
      c.closeAdding();
      await pumpEventQueue();
      expect(announcer.joinings, [false, true, false]);
    });

    test('once the five minutes are over nothing says join, also before the '
        'countdown has noticed', () async {
      final (c, _) = await started(countdownEvery: longer);
      await c.openAdding();
      clock = clock.add(kJoinOpenFor);
      expect(await who(c), isNot(contains('join')));
      await c.setName('Desk');
      expect(announcer.joinings.last, isFalse);
    });

    test('a new key closes it: the old digits hand nothing over', () async {
      final (c, _) = await started();
      await c.openAdding();
      final digits = c.adding!.digits;
      await c.startOver();
      expect(c.adding, isNull);
      expect(announcer.joinings.last, isFalse);
      await expectLater(handshake(c, digits), throwsA(isA<JoinClosed>()));
    });

    test('it keeps the screen on while it is open: on when it opens; off '
        'once a device was added, after three wrong tries, after five '
        'minutes, when it is closed, with a new key, and when the app '
        'closes', () async {
      final (c, _) = await started();
      final kept = shell.keptAwake;

      await c.openAdding();
      expect(kept, [true]);
      await handshake(c, c.adding!.digits);
      expect(kept, [true, false]);
      // Done: it stays off.
      c.closeAdding();
      expect(kept, [true, false]);

      await c.openAdding();
      for (var i = 0; i < kJoinTries; i++) {
        await expectLater(
          handshake(c, other(c.adding!.digits)),
          throwsA(isA<JoinNoMatch>()),
        );
      }
      expect(kept, [true, false, true, false]);
      c.closeAdding();

      await c.openAdding();
      clock = clock.add(kJoinOpenFor);
      await eventually(() => c.adding!.state == JoinHostState.expired);
      expect(kept, [true, false, true, false, true, false]);
      c.closeAdding();

      // Cancel, or the box closed while it is open.
      kept.clear();
      await c.openAdding();
      c.closeAdding();
      expect(kept, [true, false]);

      await c.openAdding();
      await c.startOver();
      expect(kept, [true, false, true, false]);

      await c.openAdding();
      await c.close();
      expect(kept, [true, false, true, false, true, false]);
    });

    test('off the screen, a phone that receives in the background keeps the '
        'locks while Add another device is open: the join it still offers reaches '
        'it there', () async {
      // The countdown does not come by on its own here.
      final (c, _) = await started(countdownEvery: longer);
      expect(c.settings.background, isTrue);
      final kept = shell.keptAwake;

      await c.openAdding();
      expect(kept, [true]);
      await c.leftScreen();
      expect(kept, [true]);
      await c.backOnScreen();
      expect(kept, [true]);
      // A device that joins while the phone is off the screen.
      await c.leftScreen();
      expect(await handshake(c, c.adding!.digits), testKey);
      expect(kept, [true, false]);
      await c.backOnScreen();
      expect(kept, [true, false]);
      c.closeAdding();

      // Opened off the screen, it is taken there too.
      kept.clear();
      await c.leftScreen();
      await c.openAdding();
      expect(kept, [true]);
      // Its five minutes went by while it was off the screen: on return it
      // is closed, and lets go.
      clock = clock.add(kJoinOpenFor);
      await c.backOnScreen();
      expect(c.adding!.state, JoinHostState.expired);
      expect(kept, [true, false]);
      c.closeAdding();
    });

    test('off the screen, a phone that does not receive in the background '
        'lets the screen and the locks go, and takes them again on its '
        'return while Add another device is still open', () async {
      // The countdown does not come by on its own here.
      final (c, _) = await started(
        saved: Settings(folder: folder.path, background: false),
        countdownEvery: longer,
      );
      final kept = shell.keptAwake;

      await c.openAdding();
      expect(kept, [true]);
      await c.leftScreen();
      expect(kept, [true, false]);
      await c.backOnScreen();
      expect(kept, [true, false, true]);
      c.closeAdding();
      expect(kept, [true, false, true, false]);

      // Closed while it was off the screen: nothing is taken on return.
      kept.clear();
      await c.openAdding();
      await c.leftScreen();
      c.closeAdding();
      await c.backOnScreen();
      expect(kept, [true, false]);

      // Its five minutes went by while it was off the screen, where the
      // countdown may not have run: on return it is closed, and stays off.
      kept.clear();
      await c.openAdding();
      await c.leftScreen();
      clock = clock.add(kJoinOpenFor);
      await c.backOnScreen();
      expect(c.adding!.state, JoinHostState.expired);
      expect(kept, [true, false]);
      c.closeAdding();

      // Off the screen it is not taken, even when Add another device opens there.
      kept.clear();
      await c.leftScreen();
      await c.openAdding();
      expect(kept, isEmpty);
      await c.backOnScreen();
      expect(kept, [true]);
      c.closeAdding();
    });

    test('it is open as soon as it is asked for, before the announcing is '
        'through; closing one that was opened before leaves the one open '
        'now as it is', () async {
      final (c, _) = await started();
      final opening = c.openAdding();
      final first = c.adding;
      expect(first, isNotNull);
      expect(first!.state, JoinHostState.open);
      await opening;
      expect(c.adding, same(first));

      // A box that goes away while another one opens closes only its own.
      await c.openAdding();
      final second = c.adding!;
      c.closeAdding(only: first);
      expect(c.adding, same(second));
      expect(second.state, JoinHostState.open);
      expect(announcer.joinings.last, isTrue);
      expect(await who(c), contains('join'));
      c.closeAdding(only: second);
      expect(c.adding, isNull);
      await eventually(() => announcer.joinings.last == false);
    });

    test('a controller started anew has nothing open', () async {
      final (first, _) = await started();
      await first.openAdding();
      final digits = first.adding!.digits;
      // The system ends the app while Add another device is open; it starts
      // again from its settings.
      await first.close();
      final c = build();
      await c.start();
      expect(c.adding, isNull);
      expect(announcer.joinings.last, isFalse);
      expect(await who(c), isNot(contains('join')));
      await expectLater(handshake(c, digits), throwsA(isA<JoinClosed>()));
    });
  });

  group('the code of version 1', () {
    test(
      'oldTag is the old code\'s tag only when the code was chosen',
      () async {
        Future<String?> oldTagOf(Map<String, Object?> saved) async {
          store.file.writeAsStringSync(
            jsonEncode({'key': testKey.encode(), ...saved}),
          );
          final c = build();
          await c.start();
          final tag = c.oldTag;
          await c.close();
          return tag;
        }

        expect(
          await oldTagOf({'code': '483920', 'codeChosen': true}),
          codeTag('t0k', '483920'),
        );
        // A code the device made for itself, which no other device had.
        expect(await oldTagOf({'code': '483920', 'codeChosen': false}), isNull);
        // A device that never had a code.
        expect(await oldTagOf({}), isNull);
      },
    );
  });

  group('the look of the app', () {
    test('a choice is saved, told to who listens and given to the window; '
        'the same choice again does nothing', () async {
      final (c, _) = await started();
      expect(c.settings.appearance, Appearance.system);
      // What the window has at the start: the stored choice.
      expect(shell.appearances, [Appearance.system]);
      var told = 0;
      c.addListener(() => told++);
      await c.setAppearance(Appearance.dark);
      expect(c.settings.appearance, Appearance.dark);
      expect((await store.load()).appearance, Appearance.dark);
      expect(told, 1);
      expect(shell.appearances.last, Appearance.dark);
      await c.setAppearance(Appearance.dark);
      expect(told, 1);
      expect(shell.appearances, hasLength(2));
      await c.setAppearance(Appearance.system);
      expect((await store.load()).appearance, Appearance.system);
      expect(shell.appearances.last, Appearance.system);
    });

    test('a window that cannot take it does not stop the choice', () async {
      final (c, _) = await started();
      shell.appearanceFails = true;
      await c.setAppearance(Appearance.light);
      expect(c.settings.appearance, Appearance.light);
      expect((await store.load()).appearance, Appearance.light);
    });
  });

  group('looking for a newer version', () {
    test('the switch is saved', () async {
      final (c, _) = await started();
      expect(c.settings.autoUpdate, isTrue);
      var told = 0;
      c.addListener(() => told++);
      await c.setAutoUpdate(false);
      expect(c.settings.autoUpdate, isFalse);
      expect((await store.load()).autoUpdate, isFalse);
      expect(told, greaterThan(0));
    });

    test('when it was last checked is saved', () async {
      final (c, _) = await started();
      final at = DateTime.utc(2026, 12, 7, 10);
      await c.setUpdateChecked(at);
      expect(c.settings.updateCheckedAt, at);
      expect(
        (await store.load()).updateCheckedAt!.isAtSameMomentAs(at),
        isTrue,
      );
    });

    test(
      'the version an update was begun to is saved, and forgotten',
      () async {
        final (c, _) = await started();
        await c.setUpdateTarget(12);
        expect(c.settings.updateTarget, 12);
        expect((await store.load()).updateTarget, 12);
        await c.setUpdateTarget(null);
        expect(c.settings.updateTarget, isNull);
        expect((await store.load()).updateTarget, isNull);
      },
    );

    test('the version it asked about, and when, are saved', () async {
      final (c, _) = await started();
      final at = DateTime.utc(2026, 12, 10, 9);
      await c.setUpdateOffered(6, at);
      expect(c.settings.updateOffered, (6, at));
      final (number, moment) = (await store.load()).updateOffered!;
      expect(number, 6);
      expect(moment.isAtSameMomentAs(at), isTrue);
    });
  });
}
