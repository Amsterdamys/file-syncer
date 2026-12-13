import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/ios_shell.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/phone_shell.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/symbols.dart';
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

  test(
    'deviceName asks the device; one that says nothing has no name',
    () async {
      expect(await shell.deviceName(), 'iPad');
      answer = (_) async => null;
      expect(await shell.deviceName(), '');
    },
  );

  group('choosing files to send', () {
    testWidgets('Send file on an iPhone asks for the source on its own '
        'page', (tester) async {
      await pump(tester);
      unawaited(shell.chooseFiles(en));
      await tester.pumpAndSettle();
      expect(find.text('Choose files'), findsOneWidget);
      expect(find.text('Photos and videos'), findsOneWidget);
      expect(find.text('Files'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      // Nothing was asked of iOS yet.
      expect(calls, isEmpty);
      // A page, not a sheet: it fills the screen.
      expect(find.byType(Panel), findsNothing);
      expect(tester.getSize(find.byType(StepScaffold)), const Size(390, 844));
    });

    testWidgets('Escape on the source page is Cancel', (tester) async {
      await pump(tester);
      final chosen = shell.chooseFiles(en);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(await chosen, isEmpty);
      expect(calls, isEmpty);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('the source rows are buttons with ink arrows, 13 before them', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      unawaited(shell.chooseFiles(en));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.bySemanticsLabel('Photos and videos')),
        matchesSemantics(
          label: 'Photos and videos',
          isButton: true,
          isEnabled: true,
          isFocusable: true,
          hasEnabledState: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      final p = Palette.of(tester.element(find.byType(StepScaffold)));
      final arrow = find.descendant(
        of: find.ancestor(
          of: find.text('Photos and videos'),
          matching: find.byType(InkWell),
        ),
        matching: find.byWidgetPredicate(
          (w) => w is SymbolIcon && w.symbol == Symbol.chevronRight,
        ),
      );
      expect(tester.widget<SymbolIcon>(arrow).color, p.ink);
      expect(
        tester.getTopLeft(arrow).dx -
            tester.getTopRight(find.text('Photos and videos')).dx,
        13,
      );
      handle.dispose();
    });

    for (final lang in Lang.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('the source page in "${lang.code}" at text ×$scale on a '
            '320 × 568 phone: nothing overflows, both rows and Cancel are '
            'reachable', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final s = stringsOf(lang, apple: 'iPhone');
          await pump(tester, size: const Size(320, 568));
          unawaited(shell.chooseFiles(s));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          fit.wordsWhole(tester, 'here');
          for (final label in [s.photosAndVideos, s.fromFiles, s.cancel]) {
            expect(
              find.text(label).hitTestable(),
              findsOneWidget,
              reason: label,
            );
          }
        });
      }
    }

    testWidgets('Cancel on the source page chooses nothing', (tester) async {
      await pump(tester);
      final chosen = shell.chooseFiles(en);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await chosen, isEmpty);
      expect(calls, isEmpty);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('photos: the system\'s photo picker; what comes back are '
        'copies made for sending', (tester) async {
      await pump(tester);
      final chosen = shell.chooseFiles(en);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Photos and videos'));
      await tester.pumpAndSettle();
      final files = await chosen;
      expect(calls.single.method, 'pickFiles');
      expect(calls.single.arguments, {'from': 'photos'});
      expect(
        [for (final f in files) f.file.path],
        ['/tmp/picked/1/IMG_0001.HEIC', '/tmp/picked/2/film.mov'],
      );
      expect(files.every((f) => f.temporary), isTrue);
      expect(find.text('Photos and videos'), findsNothing);
    });

    testWidgets('files: the system\'s document picker', (tester) async {
      await pump(tester);
      final chosen = shell.chooseFiles(en);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Files'));
      await tester.pumpAndSettle();
      await chosen;
      expect(calls.single.arguments, {'from': 'files'});
    });

    testWidgets('the source page left with Back → no files, and iOS is not '
        'asked', (tester) async {
      await pump(tester);
      final chosen = shell.chooseFiles(en);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(await chosen, isEmpty);
      expect(calls, isEmpty);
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
        final chosen = shell.chooseFiles(en);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Files'));
        await tester.pumpAndSettle();
        expect(await chosen, isEmpty);
      }
    });

    test('with no screen to ask on → no files', () async {
      expect(await shell.chooseFiles(en), isEmpty);
      expect(calls, isEmpty);
    });

    testWidgets('the words are in the language given', (tester) async {
      await pump(tester);
      unawaited(shell.chooseFiles(ru));
      await tester.pumpAndSettle();
      expect(find.text('Выберите файлы'), findsOneWidget);
      expect(find.text('Фото и видео'), findsOneWidget);
      expect(find.text('Файлы'), findsOneWidget);
    });

    for (final lang in Lang.values) {
      testWidgets('on the narrowest iPhone, in "${lang.code}": nothing runs '
          'over', (tester) async {
        await pump(tester, size: const Size(320, 568));
        unawaited(shell.chooseFiles(stringsOf(lang, apple: 'iPhone')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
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
        final chosen = shell.chooseFiles(en);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Photos and videos'));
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
          final chosen = shell.chooseFiles(s);
          await tester.pumpAndSettle();
          await tester.tap(find.text(s.photosAndVideos));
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
      final chosen = shell.chooseFiles(en);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Photos and videos'));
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
      final chosen = shell.chooseFiles(en);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Photos and videos'));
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
      final chosen = shell.chooseFiles(en);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Photos and videos'));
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
      final chosen = shell.chooseFiles(en);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Photos and videos'));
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
      final chosen = shell.chooseFiles(en);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Files'));
      await tester.pumpAndSettle();
      await chosen;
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
      final chosen = shell.chooseFiles(en);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Photos and videos'));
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
      final chosen = shell.chooseFiles(en);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Photos and videos'));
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
        final chosen = shell.chooseFiles(s);
        await tester.pumpAndSettle();
        await tester.tap(find.text(s.photosAndVideos));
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
      expect(find.text('3 files · 4.2 MB'), findsOneWidget);
      expect(find.text('Files app › File Syncer'), findsOneWidget);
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
        final clicked = shell.showText(
          from: 'Pixel 8',
          text: 'Buy milk',
          s: en,
        );
        await tester.pumpAndSettle();
        expect(find.text('Buy milk'), findsOneWidget);
        expect(find.text('From Pixel 8'), findsOneWidget);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(await clicked, action);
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
