import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:screensync/src/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/login_item.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';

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
  AppController? controller;

  AppController build({int port = 0}) => controller = AppController(
    windows: windows,
    progressEvery: Duration.zero,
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
  );

  Future<(AppController, Phone)> started({Settings? saved}) async {
    if (saved != null) await store.save(saved);
    final c = build();
    await c.start();
    return (c, Phone(c.listeningPort!));
  }

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('controller_test');
    folder = Directory('${tmp.path}/phone-screenshots');
    store = SettingsStore(
      File('${tmp.path}/support/settings.json'),
      defaultFolder: folder.path,
      defaultName: () async => "Eugene's MacBook Pro",
      newId: () => 'mac1',
      newCode: () => '123456',
    );
    loginItem = LoginItem(
      launchAgentsDir: Directory('${tmp.path}/LaunchAgents'),
      appPath: '/Applications/File Syncer.app',
    );
    shell = FakeShell();
    announcer = FakeAnnouncer();
    awake = [];
    system = ['en'];
    windows = false;
    clock = DateTime(2026, 11, 28, 14, 9);
  });

  tearDown(() async {
    await controller?.close();
    controller = null;
    tmp.deleteSync(recursive: true);
  });

  test(
    'start loads settings, listens, announces on its port, status Ready.',
    () async {
      final (c, _) = await started(
        saved: Settings(folder: folder.path, askFirst: true),
      );
      expect(c.settings.askFirst, isTrue);
      expect(c.listeningPort, greaterThan(0));
      expect(announcer.starts, [
        (
          const Peer(id: 'mac1', name: "Eugene's MacBook Pro"),
          c.listeningPort!,
        ),
      ]);
      announcer.say(true);
      await pumpEventQueue();
      expect(c.status, 'Ready to send and receive.');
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

  test('while files arrive the status is Receiving i of N…', () async {
    final (c, phone) = await started();
    final seen = <String>[];
    c.addListener(() => seen.add(c.status));
    final id = (await phone.offer(3, 30))['id'] as String;
    await phone.put('a.jpg', [1], id);
    await phone.put('b.jpg', [1], id);
    await pumpEventQueue();
    expect(
      seen,
      containsAllInOrder(['Receiving file 1 of 3…', 'Receiving file 2 of 3…']),
    );
    expect(c.status, 'Receiving file 2 of 3…');
  });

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
      expect(c.status, 'Last received: 1 file from Phone, today at 14:09.');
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
      expect(c.status, 'Last received: 3 files from Phone, today at 14:09.');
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
    expect(c.status, 'Ready to send and receive.');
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

  test('the menu\'s Show folder reaches the controller', () async {
    await started();
    shell.onShowFolder!();
    await pumpEventQueue();
    expect(shell.shown, hasLength(1));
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
      expect(c.status, "Can't save to this folder. Choose another one.");
      shell.nextFolder = folder.path;
      await c.chooseFolder();
      expect((await phone.offer(1, 10))['state'], 'accepted');
      await pumpEventQueue();
      expect(c.status, 'Ready to send and receive.');
    },
  );

  test(
    'port in use → status says so, and it recovers when the port frees up',
    () async {
      final squatter = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final c = build(port: squatter.port);
      await c.start();
      expect(
        c.status,
        'Port ${squatter.port} is in use. Quit the other copy of File Syncer.',
      );
      expect(c.listeningPort, isNull);
      expect(announcer.starts, isEmpty);
      await squatter.close();
      await eventually(() => c.listeningPort != null);
      expect(c.status, 'Ready to send and receive.');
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
    expect(c.status, cantFind);
    announcer.say(true);
    expect(c.status, 'Ready to send and receive.');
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

  test('an unchanged name is not announced again', () async {
    final (c, _) = await started();
    await c.setName("Eugene's MacBook Pro");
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
    expect(c.settings.name, "Eugene's MacBook Pro");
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
    expect(c.settings.name, "Eugene's MacBook Pro");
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
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        phone.port,
      );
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
      expect(c.receiving, isNull);
    });

    test('the status names the file that is arriving, from its first '
        'bytes, and the screen knows how far the whole request is', () async {
      final (c, phone) = await started();
      final id = (await phone.offer(2, 3000))['id'] as String;
      expect(await phone.put('a.bin', List.filled(1000, 1), id), 200);
      await half(phone, 'b.bin', id, 2000, List.filled(500, 2));
      await eventually(() => c.receivingProgress?.done == 1500);
      expect(c.receiving, 'Receiving file 2 of 2…');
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
        expect(c.receiving, 'Receiving file 1 of 1…');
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
      await eventually(() => c.receiving == null);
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
      expect(c.receiving, isNull);
      expect(c.receivingProgress, isNull);
      expect(c.canCancelReceiving, isFalse);
      expect(await phone.state(id), 'declined');
      await eventually(() => shell.notifications.isNotEmpty);
      expect(shell.notifications.single.names, ['a.bin']);
      expect(c.status, 'Last received: 1 file from Phone, today at 14:09.');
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
        expect(c.receiving, isNull);
        expect(shell.notifications, isEmpty);
      },
    );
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
      final (c, _) = await withText('Buy milk\nand eggs');
      expect(shell.shownTexts.single, (
        from: 'Phone',
        text: 'Buy milk\nand eggs',
      ));
      expect(inFolder(), isEmpty);
      expect(shell.copied, isEmpty);
      expect(shell.notifications, isEmpty);
      expect(c.status, 'Last received: text from Phone, today at 14:09.');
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
      shell.clickText(TextAction.save);
      await eventually(() => c.problem != null);
      expect(c.status, "Can't save to this folder. Choose another one.");
    });

    test('a Copy that fails shows the text again, and later texts still '
        'come', () async {
      final (_, phone) = await withText('first');
      shell.copyError = StateError('the clipboard said no');
      shell.clickText(TextAction.copy);
      await eventually(() => shell.shownTexts.length == 2);
      expect(shell.shownTexts.last, (from: 'Phone', text: 'first'));
      expect(shell.copied, isEmpty);
      shell.clickText(TextAction.close);

      final bytes = utf8.encode('second');
      final id =
          (await phone.offer(1, bytes.length, kind: 'text'))['id'] as String;
      await phone.put('Text 2026-11-29 12.31.00.txt', bytes, id);
      await phone.done(id);
      await eventually(() => shell.shownTexts.length == 3);
      expect(shell.shownTexts.last.text, 'second');
      shell.clickText(TextAction.copy);
      await eventually(() => shell.copied.isNotEmpty);
      expect(shell.copied, ['second']);
    });

    test('Close does nothing', () async {
      await withText('hello');
      shell.clickText(TextAction.close);
      await pumpEventQueue();
      expect(inFolder(), isEmpty);
      expect(shell.copied, isEmpty);
      expect(shell.notifications, isEmpty);
    });

    test('a second text waits until the first one\'s window is '
        'closed', () async {
      final (_, phone) = await withText('first');
      final bytes = utf8.encode('second');
      final id =
          (await phone.offer(1, bytes.length, kind: 'text'))['id'] as String;
      await phone.put('Text 2026-11-29 12.31.00.txt', bytes, id);
      await phone.done(id);
      await pumpEventQueue();
      expect(shell.shownTexts, hasLength(1));
      shell.clickText(TextAction.close);
      await eventually(() => shell.shownTexts.length == 2);
      expect(shell.shownTexts.last.text, 'second');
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
    expect(answer['who'], {'id': 'mac1', 'name': "Eugene's MacBook Pro"});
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

  test('problem, receiving and lastReceived say how receiving '
      'stands', () async {
    final (c, phone) = await started();
    expect((c.problem, c.receiving, c.lastReceived), (null, null, null));

    announcer.say(false);
    expect(c.problem, startsWith("Other devices can't find this Mac."));
    announcer.say(true);
    expect(c.problem, isNull);

    final id = (await phone.offer(2, 100))['id'] as String;
    await phone.put('a.jpg', [1], id);
    await eventually(() => c.receiving != null);
    expect(c.receiving, 'Receiving file 1 of 2…');
    await phone.put('b.jpg', [1], id);
    await phone.done(id);
    await eventually(() => c.lastReceived != null);
    expect(c.receiving, isNull);
    expect(c.lastReceived, ('2 files from Phone', clock));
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
      expect(c.status, 'Ready to send and receive.');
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
    expect(c.status, contains("can't find this iPad"));
    expect(c.status, contains('Local Network'));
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
      c.status,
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
      expect(c.status, 'Можно отправлять и принимать.');
    });

    test('a system language the app doesn\'t have → English', () async {
      system = ['de'];
      final (c, _) = await started();
      expect(c.status, 'Ready to send and receive.');
    });

    test('a saved choice wins over the system', () async {
      system = ['ru'];
      final (c, _) = await started(
        saved: Settings(folder: folder.path, language: 'sr'),
      );
      expect(c.status, 'Spremno za slanje i prijem.');
    });

    test('setLanguage changes it at once, saves it, tells the screen and '
        'the menu', () async {
      final (c, _) = await started();
      var told = 0;
      c.addListener(() => told++);
      shell.menus.clear();
      await c.setLanguage('ru');
      expect(c.status, 'Можно отправлять и принимать.');
      expect(told, greaterThan(0));
      expect(shell.menus, [Lang.ru]);
      expect((await store.load()).language, 'ru');

      system = ['sr'];
      await c.setLanguage(null);
      expect(c.status, 'Spremno za slanje i prijem.');
      expect(shell.menus, [Lang.ru, Lang.sr]);
      expect((await store.load()).language, isNull);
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

    test('what arrived last is said in the language of now, not of '
        'then', () async {
      final (c, phone) = await started();
      final id = (await phone.offer(1, 3))['id'] as String;
      await phone.put('a.jpg', [1, 2, 3], id);
      await phone.done(id);
      await eventually(() => c.lastReceived != null);
      expect(c.status, 'Last received: 1 file from Phone, today at 14:09.');
      await c.setLanguage('ru');
      expect(
        c.status,
        'Последнее получение: 1 файл от Phone, сегодня в 14:09.',
      );
      expect(shell.notifications.single.title, 'File received from Phone');
    });

    test('a problem is said in the language', () async {
      system = ['sr'];
      final (c, _) = await started();
      announcer.say(false);
      expect(c.status, startsWith('Drugi uređaji ne vide ovaj Mac.'));
    });
  });

  group('the code', () {
    test('requests need the token of this device\'s code: the token of '
        'another code, or the build\'s bare secret, is refused', () async {
      final (c, phone) = await started();
      expect(c.token, codeToken('t0k', '123456'));
      expect((await phone.offer(1, 10))['state'], 'accepted');
      await phone.done('x');
      final port = c.listeningPort!;
      expect(
        await Phone(port, codeToken('t0k', '654321')).put('a', [1], 'x'),
        401,
      );
      expect(await Phone(port, 't0k').put('a', [1], 'x'), 401);
    });

    test('the announcement carries the tag of the code', () async {
      final (c, _) = await started();
      expect(c.tag, codeTag('t0k', '123456'));
      expect(announcer.tags, [codeTag('t0k', '123456')]);
    });

    test('a new device has a code of its own that the user has yet to '
        'choose', () async {
      final (c, _) = await started();
      expect(c.settings.code, '123456');
      expect(c.settings.codeChosen, isFalse);
    });

    test('setCode: the code is saved as chosen, the device is announced '
        'under its tag, and requests need its token from then on', () async {
      final (c, phone) = await started();
      expect(await c.setCode(' 654 321 '), isTrue);
      expect(c.settings.code, '654321');
      expect(c.settings.codeChosen, isTrue);
      final saved = await store.load();
      expect(saved.code, '654321');
      expect(saved.codeChosen, isTrue);
      expect(announcer.tags.last, codeTag('t0k', '654321'));
      expect(announcer.starts, hasLength(2));
      expect(await phone.put('a', [1], 'x'), 401);
      final joined = Phone(c.listeningPort!, codeToken('t0k', '654321'));
      expect((await joined.offer(1, 10))['state'], 'accepted');
    });

    test(
      'setCode with the code the device has only marks it as chosen',
      () async {
        final (c, phone) = await started();
        expect(await c.setCode('123456'), isTrue);
        expect(c.settings.codeChosen, isTrue);
        expect((await store.load()).codeChosen, isTrue);
        expect(announcer.starts, hasLength(1));
        expect((await phone.offer(1, 10))['state'], 'accepted');
      },
    );

    test(
      'setCode with something that isn\'t six digits changes nothing',
      () async {
        final (c, _) = await started();
        for (final not in ['', '12345', '1234567', 'abcdef']) {
          expect(await c.setCode(not), isFalse, reason: not);
        }
        expect(c.settings.code, '123456');
        expect(c.settings.codeChosen, isFalse);
        expect(announcer.starts, hasLength(1));
      },
    );
  });
}
