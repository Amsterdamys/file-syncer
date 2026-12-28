import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart' show ShownText, TextAction;

import 'package:screensync/src/design.dart';
import 'package:screensync/src/ios_shell.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/phone_shell.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/transfer_parts.dart';

import 'fit.dart' as fit;

const _folder = '/var/mobile/Containers/Data/Application/NOW/Documents';

const _three = Incoming(
  from: 'MacBook Pro',
  count: 3,
  bytes: 4200000,
  folder: _folder,
);

void main() {
  setUpAll(fit.loadWordFont);

  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;

  /// What iOS answers to a call; a test sets its own.
  late Future<Object?> Function(MethodCall call) answer;
  late GlobalKey<NavigatorState> navigator;
  late IosShell shell;

  /// Each time the shell said that it began, or ended, work that the
  /// device must stay awake for.
  late List<bool> busy;

  /// iOS says that it is copying the picked photos out of the library.
  Future<void> sayPreparing() => messenger.handlePlatformMessage(
    phoneChannel.name,
    phoneChannel.codec.encodeMethodCall(const MethodCall('preparing')),
    (_) {},
  );

  setUp(() {
    calls = [];
    answer = (call) async => switch (call.method) {
      'model' => 'iPad',
      'deviceName' => 'iPad',
      'pickFiles' => {
        'paths': ['/tmp/picked/1/IMG_0001.HEIC', '/tmp/picked/2/film.mov'],
        'failed': 0,
      },
      _ => null,
    };
    navigator = GlobalKey<NavigatorState>();
    busy = [];
    shell = IosShell(navigator, busy: busy.add);
    messenger.setMockMethodCallHandler(phoneChannel, (call) {
      calls.add(call);
      return answer(call);
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(phoneChannel, null));

  Future<void> pump(WidgetTester tester, {Size size = const Size(390, 844)}) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      Device(
        phone: true,
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          navigatorKey: navigator,
          home: const Scaffold(body: Text('home')),
        ),
      ),
    );
  }

  group('iosModel', () {
    test('an iPad is an iPad', () async {
      expect(await iosModel(), 'iPad');
    });

    test('anything else is an iPhone: one, an iPod, nothing, a device that '
        'can\'t say', () async {
      for (final said in <Object?>['iPhone', 'iPod touch', '', null]) {
        answer = (_) async => said;
        expect(await iosModel(), 'iPhone', reason: '$said');
      }
      answer = (_) async => throw PlatformException(code: 'no');
      expect(await iosModel(), 'iPhone');
      messenger.setMockMethodCallHandler(phoneChannel, null);
      expect(await iosModel(), 'iPhone');
    });
  });

  test('a text goes to the system\'s own share sheet; a link that is open '
      'keeps the screen on', () async {
    final sharing = <bool>[];
    final shell = IosShell(navigator, sharing: sharing.add);
    expect(shell.sharesText, isTrue);
    await shell.shareText('the link');
    expect(calls.single.method, 'shareText');
    expect(calls.single.arguments, {'text': 'the link'});
    await shell.keepSharing(true, en);
    await shell.keepSharing(false, en);
    expect(sharing, [true, false]);
  });

  test(
    'deviceName asks the device; one that says nothing has no name',
    () async {
      expect(await shell.deviceName(), 'iPad');
      answer = (_) async => null;
      expect(await shell.deviceName(), '');
    },
  );

  group('choosing what to send', () {
    testWidgets('an iPhone has the cards Files, Media and Folders', (
      tester,
    ) async {
      expect(shell.sendsMedia, isTrue);
      expect(shell.sendsFolders, isTrue);
    });

    testWidgets('it has none for recent files: the system lets no app list '
        'them', (tester) async {
      expect(shell.listsRecent, isFalse);
      expect((await shell.recentFiles('/in')).files, isEmpty);
    });

    testWidgets('Folders: the system\'s folder picker, at once; what comes '
        'back is the copy of the folder made for sending, its files each '
        'with where it lies, as on the other systems', (tester) async {
      final tmp = Directory.systemTemp.createTempSync('fs_ios_folder');
      addTearDown(() => tmp.deleteSync(recursive: true));
      File('${tmp.path}/Trip/a.jpg')
        ..createSync(recursive: true)
        ..writeAsStringSync('a');
      File('${tmp.path}/Trip/day 1/b.jpg')
        ..createSync(recursive: true)
        ..writeAsStringSync('b');
      File('${tmp.path}/Trip/.hidden').writeAsStringSync('h');
      answer = (_) async => {'path': '${tmp.path}/Trip', 'failed': 0};
      await pump(tester);
      final files = await shell.chooseFolderToSend(en);
      await tester.pumpAndSettle();
      expect(calls.single.method, 'pickFolder');
      expect(
        [for (final f in files!) (f.file.path, f.folder)],
        [
          ('${tmp.path}/Trip/a.jpg', 'Trip'),
          ('${tmp.path}/Trip/day 1/b.jpg', 'Trip/day 1'),
        ],
      );
      // Copies: they are cleared away after the send.
      expect(files.every((f) => f.temporary), isTrue);
      expect(find.byType(StepScaffold), findsNothing);
      expect(find.byType(Panel), findsNothing);
    });

    testWidgets('a folder with nothing to send in it → an empty list, '
        'which Home then says', (tester) async {
      final tmp = Directory.systemTemp.createTempSync('fs_ios_folder');
      addTearDown(() => tmp.deleteSync(recursive: true));
      Directory('${tmp.path}/Empty/inner').createSync(recursive: true);
      answer = (_) async => {'path': '${tmp.path}/Empty', 'failed': 0};
      await pump(tester);
      expect(await shell.chooseFolderToSend(en), isEmpty);
    });

    testWidgets('the folder picker left without a choice, or one that '
        'fails → nothing chosen', (tester) async {
      await pump(tester);
      for (final Future<Object?> Function(MethodCall) said in [
        (_) async => {'path': null, 'failed': 0},
        (_) async => null,
        (_) async => 'nonsense',
        (_) async => throw PlatformException(code: 'pick', message: 'busy'),
      ]) {
        answer = said;
        expect(await shell.chooseFolderToSend(en), isNull);
        expect(find.byType(Panel), findsNothing);
      }
    });

    testWidgets('a folder iOS could not hand over is said, and nothing is '
        'chosen', (tester) async {
      answer = (_) async => {'path': null, 'failed': 1};
      await pump(tester);
      final chosen = shell.chooseFolderToSend(en);
      await tester.pumpAndSettle();
      expect(find.text(en.folderNotRead), findsOneWidget);
      await tester.tap(find.text(en.close).last);
      await tester.pumpAndSettle();
      expect(await chosen, isNull);
    });

    testWidgets('while a large folder is copied the preparing page is up, '
        'and Cancel stops it', (tester) async {
      final copied = Completer<Object?>();
      answer = (call) async =>
          call.method == 'pickFolder' ? await copied.future : null;
      await pump(tester);
      final chosen = shell.chooseFolderToSend(en);
      await tester.pumpAndSettle();
      await sayPreparing();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(en.preparingTitle), findsOneWidget);
      expect(busy, [true]);
      await tester.tap(find.text(en.cancel));
      await tester.pump();
      expect(calls.map((c) => c.method), ['pickFolder', 'cancelPick']);
      copied.complete({'path': null, 'failed': 0});
      await tester.pumpAndSettle();
      expect(await chosen, isNull);
      expect(find.text(en.preparingTitle), findsNothing);
      expect(busy, [true, false]);
    });

    testWidgets('Media: the system\'s photo picker, at once and with no '
        'question before it; what comes back are copies made for sending', (
      tester,
    ) async {
      await pump(tester);
      final files = await shell.chooseMediaToSend(en);
      await tester.pumpAndSettle();
      expect(calls.single.method, 'pickFiles');
      expect(calls.single.arguments, {'from': 'photos'});
      expect(
        [for (final f in files) f.file.path],
        ['/tmp/picked/1/IMG_0001.HEIC', '/tmp/picked/2/film.mov'],
      );
      expect(files.every((f) => f.temporary), isTrue);
      // No page of the app's own came up.
      expect(find.byType(StepScaffold), findsNothing);
      expect(find.byType(Panel), findsNothing);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('Files: the system\'s document picker, at once', (
      tester,
    ) async {
      await pump(tester);
      final files = await shell.chooseFiles(en);
      await tester.pumpAndSettle();
      expect(calls.single.method, 'pickFiles');
      expect(calls.single.arguments, {'from': 'files'});
      expect(files, hasLength(2));
      expect(find.byType(StepScaffold), findsNothing);
      expect(find.text('Photos and videos'), findsNothing);
    });

    testWidgets('a picker left without a choice, or one that fails → no '
        'files', (tester) async {
      await pump(tester);
      for (final Future<Object?> Function(MethodCall) said in [
        (_) async => {'paths': <String>[], 'failed': 0},
        (_) async => null,
        (_) async => 'nonsense',
        (_) async => throw PlatformException(code: 'pick', message: 'busy'),
      ]) {
        answer = said;
        expect(await shell.chooseFiles(en), isEmpty);
        expect(await shell.chooseMediaToSend(en), isEmpty);
      }
    });
  });

  group('while picked photos are copied out of the library', () {
    late Completer<Object?> copied;

    /// iOS answers only when the test says so. Called inside each test: a
    /// future made outside it is not driven by the test's clock.
    void holdTheAnswer() {
      copied = Completer<Object?>();
      answer = (call) => copied.future;
    }

    testWidgets(
      'preparing has its page, and it goes when the copies are there',
      (tester) async {
        holdTheAnswer();
        await pump(tester);
        final chosen = shell.chooseMediaToSend(en);
        await tester.pumpAndSettle();
        expect(find.text('Getting your selection ready…'), findsNothing);

        await sayPreparing();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Getting your selection ready…'), findsOneWidget);
        expect(find.text('Preparing files'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.byType(Panel), findsNothing);
        expect(tester.getSize(find.byType(StepScaffold)), const Size(390, 844));

        copied.complete({
          'paths': ['/tmp/picked/1/film.mov'],
          'failed': 0,
        });
        await tester.pumpAndSettle();
        expect(find.text('Getting your selection ready…'), findsNothing);
        expect((await chosen).single.file.path, '/tmp/picked/1/film.mov');
      },
    );

    for (final lang in Lang.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('the preparing page in "${lang.code}" at text ×$scale on '
            'a 320 × 568 phone: nothing overflows, Cancel is reachable', (
          tester,
        ) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final s = stringsOf(lang, apple: 'iPhone');
          holdTheAnswer();
          await pump(tester, size: const Size(320, 568));
          final chosen = shell.chooseMediaToSend(s);
          await tester.pumpAndSettle();
          await sayPreparing();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(tester.takeException(), isNull);
          fit.wordsWhole(tester, 'here');
          expect(find.text(s.preparingTitle), findsOneWidget);
          expect(find.text(s.preparingFiles), findsOneWidget);
          expect(find.text(s.cancel).hitTestable(), findsOneWidget);
          copied.complete({'paths': <String>[], 'failed': 0});
          await tester.pumpAndSettle();
          await chosen;
        });
      }
    }

    testWidgets('it can\'t be closed: not by Back, not by a tap beside it', (
      tester,
    ) async {
      holdTheAnswer();
      await pump(tester);
      final chosen = shell.chooseMediaToSend(en);
      await tester.pumpAndSettle();
      await sayPreparing();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tapAt(const Offset(195, 60));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Getting your selection ready…'), findsOneWidget);

      copied.complete({'paths': <String>[], 'failed': 0});
      await tester.pumpAndSettle();
      expect(await chosen, isEmpty);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('said twice, it is one sheet', (tester) async {
      holdTheAnswer();
      await pump(tester);
      final chosen = shell.chooseMediaToSend(en);
      await tester.pumpAndSettle();
      await sayPreparing();
      await sayPreparing();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Getting your selection ready…'), findsOneWidget);
      copied.complete({'paths': <String>[], 'failed': 0});
      await tester.pumpAndSettle();
      await chosen;
      expect(find.byType(Panel), findsNothing);
    });

    testWidgets('Cancel tells iOS to stop; the pick then ends with nothing', (
      tester,
    ) async {
      holdTheAnswer();
      final held = answer;
      answer = (call) async {
        if (call.method != 'cancelPick') return held(call);
        // iOS answers the pick with nothing once it has stopped.
        copied.complete({'paths': <String>[], 'failed': 0});
        return null;
      };
      await pump(tester);
      final chosen = shell.chooseMediaToSend(en);
      await tester.pumpAndSettle();
      await sayPreparing();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(calls.last.method, 'cancelPick');
      expect(await chosen, isEmpty);
      expect(find.byType(Panel), findsNothing);
    });

    testWidgets('the device is kept awake from the first word of it to the '
        'answer: a long video takes longer than the screen stays on', (
      tester,
    ) async {
      holdTheAnswer();
      await pump(tester);
      final chosen = shell.chooseMediaToSend(en);
      await tester.pumpAndSettle();
      expect(busy, isEmpty);
      await sayPreparing();
      await sayPreparing();
      await tester.pump();
      expect(busy, [true]);
      copied.complete({'paths': <String>[], 'failed': 0});
      await tester.pumpAndSettle();
      await chosen;
      expect(busy, [true, false]);
    });

    testWidgets('a pick that needs no copying keeps nothing awake', (
      tester,
    ) async {
      await pump(tester);
      await shell.chooseFiles(en);
      await tester.pumpAndSettle();
      expect(busy, isEmpty);
    });

    testWidgets('said while nothing is being picked, nothing shows', (
      tester,
    ) async {
      await pump(tester);
      await sayPreparing();
      await tester.pumpAndSettle();
      expect(find.byType(Panel), findsNothing);
    });
  });

  group('picked items that iOS could not hand over (still in iCloud, say)', () {
    testWidgets('a sheet says how many and what to do; the others are '
        'sent all the same', (tester) async {
      answer = (_) async => {
        'paths': ['/tmp/picked/1/IMG_0001.HEIC'],
        'failed': 2,
      };
      await pump(tester);
      final chosen = shell.chooseMediaToSend(en);
      await tester.pumpAndSettle();
      expect(find.text("Couldn't read 2 files"), findsOneWidget);
      expect(find.text(en.notReadText), findsOneWidget);
      expect(en.notReadText, contains('iCloud'));

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect((await chosen).single.file.path, '/tmp/picked/1/IMG_0001.HEIC');
      expect(find.byType(Panel), findsNothing);
    });

    testWidgets('none could be read: the sheet, and nothing to send', (
      tester,
    ) async {
      answer = (_) async => {'paths': <String>[], 'failed': 1};
      await pump(tester);
      final chosen = shell.chooseMediaToSend(en);
      await tester.pumpAndSettle();
      expect(find.text("Couldn't read 1 file"), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(await chosen, isEmpty);
    });

    for (final lang in Lang.values) {
      testWidgets('on the narrowest iPhone, in "${lang.code}": the sheet '
          'holds, and says it in that language', (tester) async {
        final s = stringsOf(lang, apple: 'iPhone');
        answer = (_) async => {'paths': <String>[], 'failed': 12};
        await pump(tester, size: const Size(320, 568));
        final chosen = shell.chooseMediaToSend(s);
        await tester.pumpAndSettle();
        expect(find.text(s.notRead(12)), findsOneWidget);
        expect(find.text(s.notReadText), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text(s.close));
        await tester.pumpAndSettle();
        await chosen;
      });
    }
  });

  group('a web page', () {
    test('is opened by the device, in its browser, which says whether it '
        'did', () async {
      answer = (call) async => call.method == 'openAddress';
      expect(await shell.openAddress('https://example.com/a?b=1'), isTrue);
      expect(calls.single.method, 'openAddress');
      expect(calls.single.arguments, {'address': 'https://example.com/a?b=1'});
    });

    test('a device that can\'t open it says so and doesn\'t stop the '
        'app', () async {
      answer = (_) async => throw PlatformException(code: 'open');
      expect(await shell.openAddress('https://example.com/'), isFalse);
      messenger.setMockMethodCallHandler(phoneChannel, null);
      expect(await shell.openAddress('https://example.com/'), isFalse);
    });
  });

  group('the folder', () {
    test('is opened in the Files app', () async {
      await shell.showInFinder(_folder, const ['a.jpg']);
      expect(calls.single.method, 'openFolder');
      expect(calls.single.arguments, {'path': _folder});
    });

    test('a device that can\'t open it doesn\'t stop the app', () async {
      answer = (_) async => throw PlatformException(code: 'open');
      await shell.showInFinder(_folder, const []);
      messenger.setMockMethodCallHandler(phoneChannel, null);
      await shell.showInFinder(_folder, const []);
    });

    test('there is no other one to choose', () async {
      expect(await shell.chooseFolder(_folder, en), isNull);
      expect(calls, isEmpty);
    });
  });

  group('what arrives', () {
    testWidgets('the question names the folder as the Files app shows it; '
        'Save → true', (tester) async {
      await pump(tester);
      final saved = shell.ask(_three, en);
      await tester.pumpAndSettle();
      expect(find.text('Save incoming files?'), findsOneWidget);
      expect(find.text('MacBook Pro'), findsOneWidget);
      expect(find.text('3 files'), findsOneWidget);
      expect(find.text('4.2 MB'), findsOneWidget);
      expect(find.text('Save to Files app › File Syncer'), findsOneWidget);
      expect(find.textContaining('Containers'), findsNothing);
      await tester.pump(kPopupSettle);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(await saved, isTrue);
    });

    testWidgets('Decline → false; closeAsk closes the question → false', (
      tester,
    ) async {
      await pump(tester);
      final declined = shell.ask(_three, en);
      await tester.pumpAndSettle();
      await tester.pump(kPopupSettle);
      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      expect(await declined, isFalse);

      final withdrawn = shell.ask(_three, en);
      await tester.pumpAndSettle();
      await shell.closeAsk();
      await tester.pumpAndSettle();
      expect(await withdrawn, isFalse);
      expect(find.text('Decline'), findsNothing);
    });

    test('a question with no screen to ask on → false', () async {
      expect(await shell.ask(_three, en), isFalse);
    });

    testWidgets('a text shows with its sender; each button says what was '
        'tapped', (tester) async {
      await pump(tester);
      for (final (label, action) in [
        ('Copy', TextAction.copy),
        ('Save as file', TextAction.save),
        ('Close', TextAction.close),
      ]) {
        final clicked = shell.shownText(
          from: 'Pixel 8',
          text: 'Buy milk',
          s: en,
        );
        await tester.pumpAndSettle();
        expect(find.text('Buy milk'), findsOneWidget);
        expect(find.text('Pixel 8'), findsOneWidget);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        // Copy and Save as file leave the page open.
        if (action != TextAction.close) {
          expect(find.text('Buy milk'), findsOneWidget);
          await tester.tap(find.text('Close'));
          await tester.pumpAndSettle();
        }
        expect(await clicked, [
          if (action != TextAction.close) action,
          TextAction.close,
        ]);
      }
    });

    test('there is nothing to notify with, and nothing to ask about it: the '
        'app runs only on the screen', () async {
      expect(await shell.allowNotifications(), isTrue);
      expect(
        await shell.notify(
          title: '3 files from MacBook Pro',
          body: 'in Documents',
          folder: _folder,
          names: const ['a.jpg'],
        ),
        isTrue,
      );
      await shell.setBackground(true, en);
      await shell.setMenu(en);
      expect(calls, isEmpty);
    });
  });

  test('copyText puts the text on the clipboard', () async {
    final copied = <String>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await shell.copyText('Buy milk');
    expect(copied, ['Buy milk']);
  });
}
