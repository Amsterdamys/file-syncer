import 'dart:async';
import 'dart:io';

import 'package:screensync/src/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/in_app.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync_protocol/protocol.dart';

const three = Incoming(
  from: 'Phone',
  count: 3,
  bytes: 4200000,
  folder: '/Users/me/Documents/Received',
);

/// Six files the sender listed, the design's three first.
const six = Incoming(
  from: 'Pixel 8',
  count: 6,
  bytes: 61700000,
  folder: '/Users/me/Documents/File Syncer',
  files: [
    OfferFile('Itinerary.pdf', 2400000),
    OfferFile('Coast.jpg', 5800000),
    OfferFile('Harbour walk.mp4', 42000000),
    OfferFile('Boarding pass.png', 1300000),
    OfferFile('Notes.txt', 200000),
    OfferFile('Route.gpx', 10000000),
  ],
);

/// The first [count] files of [six], as the sender would list them.
Incoming firstOf(int count) {
  final files = six.files.take(count).toList();
  return Incoming(
    from: six.from,
    count: count,
    bytes: files.fold(0, (sum, file) => sum + file.bytes),
    folder: six.folder,
    files: files,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('screensync/shell');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  Object? answer;
  late ChannelShell shell;

  setUp(() {
    calls = [];
    answer = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return answer;
    });
    shell = ChannelShell(home: '/Users/me');
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('the small picture of a film or a document is made by the Mac\'s '
      'own part; none where it makes none', () async {
    expect(await shell.smallPicture('/x/a.pdf', 160), isNull);
    answer = Uint8List.fromList([1, 2, 3]);
    expect(await shell.smallPicture('/x/a.pdf', 160), [1, 2, 3]);
    expect(calls.last.method, 'smallPicture');
    expect(calls.last.arguments, {'path': '/x/a.pdf', 'side': 160});
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'no');
    });
    expect(await shell.smallPicture('/x/a.pdf', 160), isNull);
  });

  test('a file of the history is opened by the system\'s own `open`; a '
      'failure is said, never thrown', () async {
    final started = <List<String>>[];
    var code = 0;
    final shell = ChannelShell(
      home: '/Users/me',
      run: (exe, args) async {
        started.add([exe, ...args]);
        if (code < 0) throw const ProcessException('open', []);
        return ProcessResult(1, code, '', '');
      },
    );
    expect(shell.opensFiles, isTrue);
    expect(shell.revealsFiles, isTrue);
    expect(await shell.openFile('/Users/me/in/a b.jpg'), isTrue);
    expect(started, [
      ['/usr/bin/open', '/Users/me/in/a b.jpg'],
    ]);
    code = 1;
    expect(await shell.openFile('/Users/me/in/gone.jpg'), isFalse);
    code = -1;
    expect(await shell.openFile('/Users/me/in/gone.jpg'), isFalse);
  });

  test('a web page is opened in the Mac\'s browser, by the same `open`; a '
      'Mac that cannot is said so', () async {
    final started = <List<String>>[];
    var code = 0;
    final shell = ChannelShell(
      home: '/Users/me',
      run: (exe, args) async {
        started.add([exe, ...args]);
        if (code < 0) throw const ProcessException('open', []);
        return ProcessResult(1, code, '', '');
      },
    );
    expect(await shell.openAddress('https://example.com/a?b=1'), isTrue);
    expect(started, [
      ['/usr/bin/open', 'https://example.com/a?b=1'],
    ]);
    code = 1;
    expect(await shell.openAddress('https://example.com/'), isFalse);
    code = -1;
    expect(await shell.openAddress('https://example.com/'), isFalse);
  });

  test('files shared from Finder come through the window\'s channel of '
      'files: said when they come, a folder as its files, each given once; '
      'an empty folder is not nothing', () async {
    final tmp = Directory.systemTemp.createTempSync('shared');
    addTearDown(() => tmp.deleteSync(recursive: true));
    File('${tmp.path}/a.pdf').writeAsStringSync('a');
    Directory('${tmp.path}/Trip').createSync();
    File('${tmp.path}/Trip/b.jpg').writeAsStringSync('b');
    Directory('${tmp.path}/Empty').createSync();
    var waiting = ['${tmp.path}/a.pdf', '${tmp.path}/Trip'];
    const files = MethodChannel('screensync/drops');
    messenger.setMockMethodCallHandler(files, (call) async {
      if (call.method != 'takeShared') return null;
      final now = waiting;
      waiting = [];
      return now;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(files, null));
    var told = 0;
    shell.onShared = () => told++;
    await messenger.handlePlatformMessage(
      'screensync/drops',
      const StandardMethodCodec().encodeMethodCall(const MethodCall('shared')),
      (_) {},
    );
    expect(told, 1);

    final shared = await shell.takeShared(en);
    expect(
      [
        for (final picked in shared!.files)
          (fileName(picked.file), picked.folder),
      ],
      [('a.pdf', null), ('b.jpg', 'Trip')],
    );
    expect(await shell.takeShared(en), isNull);

    waiting = ['${tmp.path}/Empty'];
    final empty = await shell.takeShared(en);
    expect(empty!.files, isEmpty);
    expect(empty.emptyFolder, isTrue);
  });

  test('zoomWindow asks for the window to be made large', () async {
    await shell.zoomWindow();
    expect(calls.single.method, 'zoomWindow');
  });

  test('setAppearance names the look for the window\'s frame', () async {
    for (final look in Appearance.values) {
      await shell.setAppearance(look);
      expect(calls.last.method, 'setAppearance');
      expect(calls.last.arguments, {'appearance': look.name});
    }
  });

  test(
    'chooseFolder sends the current folder and returns the choice',
    () async {
      answer = '/Users/me/Pictures';
      expect(
        await shell.chooseFolder('/Users/me/Documents', en),
        '/Users/me/Pictures',
      );
      expect(calls.single.method, 'chooseFolder');
      expect(calls.single.arguments, {
        'current': '/Users/me/Documents',
        'prompt': 'Choose',
        'message': 'Choose where received files are saved',
      });
      answer = null;
      expect(await shell.chooseFolder('/x', en), isNull);
    },
  );

  test('showInFinder sends the folder and the names', () async {
    await shell.showInFinder('/f', ['a.jpg', 'b.jpg']);
    expect(calls.single.method, 'showInFinder');
    expect(calls.single.arguments, {
      'folder': '/f',
      'names': ['a.jpg', 'b.jpg'],
    });
  });

  test('copyText sends the text', () async {
    await shell.copyText('Buy milk\nand bread');
    expect(calls.single.method, 'copyText');
    expect(calls.single.arguments, {'text': 'Buy milk\nand bread'});
  });

  test('allowNotifications returns what macOS says', () async {
    answer = true;
    expect(await shell.allowNotifications(), isTrue);
    expect(calls.single.method, 'allowNotifications');
    answer = false;
    expect(await shell.allowNotifications(), isFalse);
  });

  test('notify sends title, body, folder and names', () async {
    answer = true;
    expect(
      await shell.notify(
        title: '3 files received from Phone',
        body: 'in phone-screenshots',
        folder: '/f',
        names: ['a.jpg'],
      ),
      isTrue,
    );
    expect(calls.single.method, 'notify');
    expect(calls.single.arguments, {
      'title': '3 files received from Phone',
      'body': 'in phone-screenshots',
      'folder': '/f',
      'names': ['a.jpg'],
    });
  });

  test('the menu\'s Show folder calls onShowFolder', () async {
    var shown = 0;
    shell.onShowFolder = () => shown++;
    await messenger.handlePlatformMessage(
      'screensync/shell',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('showFolder'),
      ),
      (_) {},
    );
    expect(shown, 1);
  });

  test('openSettings from the menu reaches the handler', () async {
    var opened = 0;
    var shown = 0;
    shell.onOpenSettings = () => opened++;
    shell.onShowFolder = () => shown++;
    await messenger.handlePlatformMessage(
      'screensync/shell',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('openSettings'),
      ),
      (_) {},
    );
    expect(opened, 1);
    expect(shown, 0, reason: 'only the item that was chosen');
    // Without a handler, the menu's Settings… does nothing.
    shell.onOpenSettings = null;
    await messenger.handlePlatformMessage(
      'screensync/shell',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('openSettings'),
      ),
      (_) {},
    );
    expect(opened, 1);
  });

  test('Help from the menu reaches the handler', () async {
    var opened = 0;
    shell.onOpenHelp = () => opened++;
    Future<void> choose() => messenger.handlePlatformMessage(
      'screensync/shell',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('openHelp'),
      ),
      (_) {},
    );
    await choose();
    expect(opened, 1);
    shell.onOpenHelp = null;
    await choose();
    expect(opened, 1);
  });

  test('the menu gets the Settings item\'s words', () async {
    for (final (s, words) in [
      (en, 'Settings…'),
      (ru, 'Настройки…'),
      (sr, 'Podešavanja…'),
    ]) {
      await shell.setMenu(s);
      expect(calls.last.method, 'setMenu');
      expect(
        (calls.last.arguments as Map)['settings'],
        words,
        reason: '${s.lang}',
      );
    }
  });

  test('chooseFiles turns paths into picked files that are not '
      'temporary', () async {
    answer = ['/Users/me/a.pdf', '/Users/me/b c.png'];
    final picked = await shell.chooseFiles(en);
    expect(calls.single.method, 'chooseFiles');
    expect(calls.single.arguments, {
      'prompt': 'Send',
      'message': 'Choose the files or folders to send',
    });
    expect(picked.map((f) => (f.file.path, f.temporary)), [
      ('/Users/me/a.pdf', false),
      ('/Users/me/b c.png', false),
    ]);
  });

  test('a Mac lists the recent files of the user\'s own folders and of the '
      'one for received files', () async {
    final home = Directory.systemTemp.createTempSync('channel_shell');
    addTearDown(() => home.deleteSync(recursive: true));
    for (final path in ['Downloads/a.pdf', 'In/b.txt', 'Private/c.txt']) {
      File('${home.path}/$path')
        ..createSync(recursive: true)
        ..writeAsStringSync('x');
    }
    final own = ChannelShell(home: home.path);
    expect(own.listsRecent, isTrue);
    final found = await own.recentFiles('${home.path}/In');
    expect(found.files.map((f) => f.name).toSet(), {'a.pdf', 'b.txt'});
  });

  test('a Mac has a card for a folder and none for photos and videos: '
      'its dialog of files shows them as well', () async {
    expect(shell.sendsFolders, isTrue);
    expect(shell.sendsMedia, isFalse);
    // Nothing of the Mac is asked for it.
    answer = ['/Users/me/a.jpg'];
    expect(await shell.chooseMediaToSend(en), isEmpty);
    expect(calls, isEmpty);
  });

  test('chooseFolderToSend opens the folder chooser with the words of a '
      'send, and gives the folder\'s files with where they lie', () async {
    final tmp = Directory.systemTemp.createTempSync('fs_folder');
    addTearDown(() => tmp.deleteSync(recursive: true));
    File('${tmp.path}/Trip/a.jpg')
      ..createSync(recursive: true)
      ..writeAsStringSync('a');
    File('${tmp.path}/Trip/day 1/b.jpg')
      ..createSync(recursive: true)
      ..writeAsStringSync('b');
    answer = '${tmp.path}/Trip';
    final picked = await shell.chooseFolderToSend(en);
    expect(calls.single.method, 'chooseFolder');
    expect(calls.single.arguments, {
      'current': '',
      'prompt': 'Send',
      'message': 'Choose the folder to send',
    });
    expect(picked!.map((f) => f.folder).toSet(), {'Trip', 'Trip/day 1'});
    answer = null;
    expect(await shell.chooseFolderToSend(en), isNull);
  });

  test('chooseFolderToSync opens the folder chooser with the words of '
      'auto-sync, and gives the folder itself', () async {
    answer = '/Users/me/Pictures/Screenshots';
    expect(
      await shell.chooseFolderToSync(en),
      '/Users/me/Pictures/Screenshots',
    );
    expect(calls.single.method, 'chooseFolder');
    expect(calls.single.arguments, {
      'current': '',
      'prompt': 'Choose',
      'message': 'Choose the folder to auto-sync',
    });
    answer = null;
    expect(await shell.chooseFolderToSync(en), isNull);
  });

  test('chooseFiles cancelled → no files', () async {
    answer = <String>[];
    expect(await shell.chooseFiles(en), isEmpty);
    answer = null;
    expect(await shell.chooseFiles(en), isEmpty);
  });

  test('setMenu sends the words of the menu bar\'s three lines and of the '
      'app menu\'s Settings…', () async {
    await shell.setMenu(ru);
    expect(calls.single.method, 'setMenu');
    expect(calls.single.arguments, {
      'open': 'Открыть File Syncer',
      'showFolder': 'Показать папку',
      'settings': 'Настройки…',
      'quit': 'Завершить',
      'titles': ru.macMenu,
    });
  });

  test('the Mac\'s own menus have their words in each language: every '
      'item, and none left in English', () {
    expect(
      en.macMenu.keys,
      containsAll(<String>[
        'orderFrontStandardAboutPanel:',
        'menu:Services',
        'hide:',
        'hideOtherApplications:',
        'unhideAllApplications:',
        'terminate:',
        'menu:Edit',
        'undo:',
        'redo:',
        'cut:',
        'copy:',
        'paste:',
        'delete:',
        'selectAll:',
        'menu:View',
        'menu:Window',
        'performMiniaturize:',
        'performZoom:',
        'performClose:',
        'arrangeInFront:',
        'menu:Help',
        'openHelp:',
      ]),
    );
    expect(en.macMenu['performClose:'], 'Close Window');
    expect(en.macMenu['openHelp:'], 'File Syncer Help');
    for (final s in [ru, sr]) {
      expect(
        s.macMenu.keys.toSet(),
        en.macMenu.keys.toSet(),
        reason: '${s.lang}',
      );
      for (final MapEntry(:key, :value) in s.macMenu.entries) {
        expect(value.trim(), isNotEmpty, reason: '${s.lang} $key');
        expect(value, isNot(en.macMenu[key]), reason: '${s.lang} $key');
      }
    }
  });

  // The question and a received text are pages inside the window (the
  // owner's decision of 2026-12-14): macOS is asked only to bring the
  // window forward.
  group('in the window', () {
    late GlobalKey<NavigatorState> navigator;

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(810, 620);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      navigator = GlobalKey<NavigatorState>();
      shell = ChannelShell(navigator: navigator, home: '/Users/me');
      await tester.pumpWidget(
        Device(
          phone: false,
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            navigatorKey: navigator,
            home: const Scaffold(body: Text('home')),
          ),
        ),
      );
    }

    testWidgets('the question is the page inside the window, which is '
        'brought forward; the folder is written short; Save answers', (
      tester,
    ) async {
      await pump(tester);
      final asked = shell.ask(six, en);
      await tester.pumpAndSettle();
      expect([for (final call in calls) call.method], ['showWindow']);
      expect(find.byType(OfferPage), findsOneWidget);
      expect(find.text('Save incoming files?'), findsOneWidget);
      expect(find.text('Pixel 8'), findsOneWidget);
      expect(find.text('Itinerary.pdf'), findsOneWidget);
      // Every file it names is in the list, which scrolls.
      expect(find.byKey(const ValueKey('file-rows-more')), findsNothing);
      expect(find.text('Save to ~/Documents/File Syncer'), findsOneWidget);
      await tester.pump(kPopupSettle);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(await asked, isTrue);
      expect(find.text('home'), findsOneWidget);
      // No panel of macOS was asked for.
      expect(calls.where((call) => call.method == 'ask'), isEmpty);
    });

    testWidgets('Decline answers no; a folder outside the home folder is '
        'written whole', (tester) async {
      await pump(tester);
      final asked = shell.ask(
        const Incoming(
          from: 'Phone',
          count: 1,
          bytes: 1,
          folder: '/Volumes/Disk/Received',
        ),
        ru,
      );
      await tester.pumpAndSettle();
      expect(find.text(ru.askTitle), findsOneWidget);
      expect(
        find.text(ru.saveToFolder('/Volumes/Disk/Received')),
        findsOneWidget,
      );
      await tester.pump(kPopupSettle);
      await tester.tap(find.text(ru.decline));
      await tester.pumpAndSettle();
      expect(await asked, isFalse);
    });

    testWidgets('closeAsk closes the question with no, as when the sender '
        'gives up, and asks nothing of macOS', (tester) async {
      await pump(tester);
      final asked = shell.ask(three, en);
      await tester.pumpAndSettle();
      calls.clear();
      await shell.closeAsk();
      await tester.pumpAndSettle();
      expect(await asked, isFalse);
      expect(find.byType(OfferPage), findsNothing);
      expect(calls, isEmpty);
    });

    testWidgets('the window that cannot be brought forward does not keep '
        'the question from being asked', (tester) async {
      await pump(tester);
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'no');
      });
      final asked = shell.ask(three, en);
      await tester.pumpAndSettle();
      expect(find.byType(OfferPage), findsOneWidget);
      await shell.closeAsk();
      await tester.pumpAndSettle();
      expect(await asked, isFalse);
    });

    testWidgets('a received text is the page inside the window, which is '
        'brought forward; Copy and Save as file call back and it stays; '
        'Close ends it', (tester) async {
      await pump(tester);
      var copies = 0;
      var saves = 0;
      var closed = false;
      final shown = shell
          .showText(
            from: 'Pixel 8',
            text: 'Buy milk',
            s: en,
            copy: () async {
              copies++;
              return true;
            },
            save: () async {
              saves++;
              return 'Text.txt';
            },
            gone: Completer<void>().future,
          )
          .then((_) => closed = true);
      await tester.pumpAndSettle();
      expect([for (final call in calls) call.method], ['showWindow']);
      expect(find.byType(ReceivedTextPage), findsOneWidget);
      expect(find.text('Buy milk'), findsOneWidget);
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(find.text('Copied'), findsOneWidget);
      await tester.tap(find.text('Save as file'));
      await tester.pumpAndSettle();
      expect(find.text('Saved as Text.txt'), findsOneWidget);
      expect((copies, saves, closed), (1, 1, false));
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await shown;
      expect(closed, isTrue);
      expect(calls.where((call) => call.method == 'showText'), isEmpty);
    });
  });

  test(
    'before the window is there nothing is asked and nothing shown',
    () async {
      expect(await shell.ask(three, en), isFalse);
      await shell.showText(
        from: 'P',
        text: 't',
        s: en,
        copy: () async => true,
        save: () async => null,
        gone: Completer<void>().future,
      );
      expect(calls, isEmpty);
    },
  );
}
