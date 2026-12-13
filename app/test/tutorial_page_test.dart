import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/in_app.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/tutorial_page.dart';

import 'fakes.dart';
import 'fit.dart' as fit;

void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakePlayer player;

  /// What the page asked of the system about the screen: how it may be
  /// held, and its bars.
  late List<String> screen;

  setUp(() {
    app = FakeApp()..current = FakeApp().current.copyWith(language: 'en');
    player = FakePlayer();
    screen = [];
    TutorialPage.sound = false;
    // What an earlier test read of the assets was read in its own time.
    rootBundle.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'SystemChrome.setPreferredOrientations' ||
              call.method == 'SystemChrome.setEnabledSystemUIMode' ||
              call.method == 'SystemChrome.setEnabledSystemUIOverlays') {
            screen.add('${call.method.split('.').last} ${call.arguments}');
          }
          return null;
        });
  });
  tearDown(() {
    TutorialPage.sound = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  const sideways =
      'setPreferredOrientations [DeviceOrientation.landscapeLeft, '
      'DeviceOrientation.landscapeRight]';
  const noBars = 'setEnabledSystemUIMode SystemUiMode.immersiveSticky';
  const anyWay = 'setPreferredOrientations []';
  const bars =
      'setEnabledSystemUIOverlays [SystemUiOverlay.top, '
      'SystemUiOverlay.bottom]';

  /// A home with a button that opens the tutorial, as the app's do.
  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(844, 390),
    bool phone = true,
    bool turn = true,
    bool wordFont = false,
    bool open = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final theme = appTheme(Brightness.light, desktop: !phone);
    await tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          theme: wordFont ? fit.inWordFont(theme) : theme,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showPage<void>(
                    context,
                    builder: (_) =>
                        TutorialPage(app: app, player: player, turn: turn),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (open) {
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }
  }

  Future<void> tapTip(WidgetTester tester, String tip) async {
    await tester.tap(find.byTooltip(tip));
    await tester.pump();
  }

  final start = find.byKey(const ValueKey('tutorial-start'));
  final playButton = find.byKey(const ValueKey('tutorial-play'));
  final picture = find.byKey(const ValueKey('film'));

  testWidgets('the page opens with the poster and a play button, and '
      'nothing plays', (tester) async {
    await pump(tester);
    expect(find.byType(TutorialPage), findsOneWidget);
    expect(player.calls, ['open']);
    expect(player.film!.video, 'assets/tutorial/en/tutorial.mp4');
    expect(start, findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(picture, findsNothing);
    expect(find.text('0:00 / 1:15'), findsOneWidget);
    // Waiting changes nothing: it never starts by itself.
    await tester.pump(const Duration(seconds: 10));
    expect(player.calls, ['open']);
  });

  for (final (code, folder) in [('ru', 'ru'), ('sr', 'sr-Latn')]) {
    testWidgets('with the app in $code the film of that language opens', (
      tester,
    ) async {
      app.current = app.current.copyWith(language: code);
      await pump(tester);
      expect(player.film!.video, 'assets/tutorial/$folder/tutorial.mp4');
      expect(find.byTooltip(app.strings.tutorialSteps), findsOneWidget);
    });
  }

  testWidgets('Play turns the sound off first, then plays, and the film '
      'takes the poster\'s place', (tester) async {
    await pump(tester);
    await tester.tap(start);
    await tester.pump();
    expect(player.calls, ['open', 'sound false', 'play']);
    expect(picture, findsOneWidget);
    expect(find.byType(Image), findsNothing);
    expect(start, findsNothing);
    // The same button pauses now.
    expect(find.byTooltip('Pause'), findsOneWidget);
    await tester.tap(playButton);
    await tester.pump();
    expect(player.calls.last, 'pause');
    expect(find.byTooltip('Play'), findsOneWidget);
  });

  testWidgets('the sound button turns the sound on and off, and the choice '
      'holds for the next opening', (tester) async {
    await pump(tester);
    expect(find.byTooltip('Turn sound off'), findsNothing);
    await tapTip(tester, 'Turn sound on');
    expect(player.calls.last, 'sound true');
    expect(TutorialPage.sound, isTrue);
    expect(find.byTooltip('Turn sound on'), findsNothing);
    expect(find.byTooltip('Turn sound off'), findsOneWidget);

    // The page again, with another player, in the same run of the app.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    player = FakePlayer();
    await pump(tester);
    expect(find.byTooltip('Turn sound off'), findsOneWidget);
    await tester.tap(start);
    await tester.pump();
    expect(player.calls, ['open', 'sound true', 'play']);
    await tapTip(tester, 'Turn sound off');
    expect(player.calls.last, 'sound false');
    expect(TutorialPage.sound, isFalse);
  });

  testWidgets('Steps lists the film\'s eight steps with their times, and a '
      'tap on one plays from its start', (tester) async {
    await pump(tester);
    expect(find.text('Step 1 • Install File Syncer'), findsNothing);
    await tapTip(tester, 'Steps');
    expect(find.text('Steps'), findsOneWidget);
    for (final chapter in player.film!.chapters) {
      expect(find.text(chapter.title), findsOneWidget);
    }
    expect(find.text('0:13'), findsOneWidget);
    await tester.tap(find.text('Step 1 • Install File Syncer'));
    await tester.pump();
    expect(player.calls, ['open', 'sound false', 'seek 13000', 'play']);
    // The list is gone, and the film shows.
    expect(find.text('Step 1 • Install File Syncer'), findsNothing);
    expect(picture, findsOneWidget);
    expect(find.text('0:13 / 1:15'), findsOneWidget);
  });

  testWidgets('the list of steps goes with its own Close and with a tap '
      'beside it, and the film stays where it was', (tester) async {
    await pump(tester, size: const Size(1000, 700), phone: false);
    await tapTip(tester, 'Steps');
    await tapTip(tester, 'Close');
    expect(find.text('Next time'), findsNothing);
    expect(find.byType(TutorialPage), findsOneWidget);
    await tapTip(tester, 'Steps');
    await tester.tapAt(const Offset(100, 350));
    await tester.pump();
    expect(find.text('Next time'), findsNothing);
    expect(player.calls, ['open']);
  });

  testWidgets('the captions are off at first; switched on, the film\'s '
      'words show', (tester) async {
    await pump(tester);
    player.reach(const Duration(seconds: 8), words: 'First connect them.');
    await tester.pump();
    expect(find.text('First connect them.'), findsNothing);
    await tapTip(tester, 'Show captions');
    expect(find.text('First connect them.'), findsOneWidget);
    player.reach(const Duration(seconds: 12));
    await tester.pump();
    expect(find.text('First connect them.'), findsNothing);
    player.reach(const Duration(seconds: 14), words: 'Install it.');
    await tester.pump();
    expect(find.text('Install it.'), findsOneWidget);
    await tapTip(tester, 'Hide captions');
    expect(find.text('Install it.'), findsNothing);
  });

  testWidgets('the time follows the film, and letting go of the time bar '
      'seeks there', (tester) async {
    await pump(tester);
    player.reach(const Duration(seconds: 27));
    await tester.pump();
    expect(find.text('0:27 / 1:15'), findsOneWidget);
    final bar = tester.widget<Slider>(find.byType(Slider));
    expect(bar.max, 75000);
    expect(bar.value, 27000);
    bar.onChanged!(40000);
    await tester.pump();
    expect(find.text('0:40 / 1:15'), findsOneWidget);
    expect(player.calls, ['open']);
    bar.onChangeEnd!(40000);
    await tester.pump();
    expect(player.calls, ['open', 'seek 40000']);
    expect(picture, findsOneWidget);
  });

  testWidgets('a film that has ended plays again from its start', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(start);
    await tester.pump();
    player.reach(const Duration(seconds: 75), playing: false);
    await tester.pump();
    await tester.tap(playButton);
    await tester.pump();
    expect(player.calls.sublist(3), ['sound false', 'seek 0', 'play']);
  });

  testWidgets('while the film plays the controls go after a while, a tap '
      'on the picture brings them back, and a paused film keeps them', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(start);
    await tester.pump();
    expect(playButton, findsOneWidget);
    await tester.pump(kFilmControlsStay + const Duration(milliseconds: 100));
    expect(playButton, findsNothing);
    expect(find.byTooltip('Close'), findsNothing);
    await tester.tapAt(const Offset(400, 150));
    await tester.pump();
    expect(playButton, findsOneWidget);
    await tester.tap(playButton);
    await tester.pump();
    await tester.pump(kFilmControlsStay * 2);
    expect(playButton, findsOneWidget);
  });

  group('a phone is turned sideways for the film and put back', () {
    testWidgets('sideways and without bars on open; on Back, any way and '
        'with the bars again', (tester) async {
      await pump(tester, size: const Size(390, 844));
      expect(screen, [sideways, noBars]);
      // The system's Back.
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(screen, [sideways, noBars, anyWay, bars]);
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsNothing);
      // Once, not again when the page is thrown away.
      expect(screen, hasLength(4));
      expect(player.closed, isTrue);
    });

    testWidgets('the same on Close and on Escape', (tester) async {
      await pump(tester, size: const Size(390, 844));
      await tapTip(tester, 'Close');
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsNothing);
      expect(screen, [sideways, noBars, anyWay, bars]);

      screen.clear();
      player = FakePlayer();
      await pump(tester, size: const Size(390, 844));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsNothing);
      expect(screen, [sideways, noBars, anyWay, bars]);
    });

    testWidgets('and when the page is taken away with everything else', (
      tester,
    ) async {
      await pump(tester, size: const Size(390, 844));
      await tester.pumpWidget(const SizedBox());
      expect(screen, [sideways, noBars, anyWay, bars]);
      expect(player.closed, isTrue);
    });

    testWidgets('an iPhone is turned, whatever its window measures', (
      tester,
    ) async {
      app = FakeApp(apple: 'iPhone');
      await pump(tester, size: const Size(932, 430));
      expect(screen, [sideways, noBars]);
    });

    testWidgets('a tablet, an iPad and a computer are left as they are', (
      tester,
    ) async {
      await pump(tester, size: const Size(800, 1280));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(screen, isEmpty);

      app = FakeApp(apple: 'iPad');
      player = FakePlayer();
      await pump(tester, size: const Size(507, 1024));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(screen, isEmpty);

      app = FakeApp();
      player = FakePlayer();
      await pump(tester, size: const Size(560, 500), phone: false);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsNothing);
      expect(screen, isEmpty);
    });

    testWidgets('a page told not to turn does not', (tester) async {
      await pump(tester, size: const Size(390, 844), turn: false);
      await tester.pumpWidget(const SizedBox());
      expect(screen, isEmpty);
    });
  });

  testWidgets('the film pauses when the app leaves the screen', (tester) async {
    await pump(tester);
    await tester.tap(start);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(player.calls.last, 'play');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(player.calls.where((call) => call == 'pause'), hasLength(1));
    expect(player.playing, isFalse);
    // Coming back does not start it again.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(player.calls.last, 'pause');
  });

  testWidgets('the film pauses when another page comes over it, and does '
      'not start again by itself when that page goes', (tester) async {
    await pump(tester);
    await tester.tap(start);
    await tester.pump();
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => const Text('a question')),
    );
    await tester.pump();
    expect(player.calls.last, 'pause');
    await tester.pumpAndSettle();
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.byType(TutorialPage), findsOneWidget);
    expect(player.calls.last, 'pause');
    expect(playButton, findsOneWidget);
  });

  testWidgets('the question about arriving files comes over the film, which '
      'waits, and is there again once it is answered', (tester) async {
    final navigator = GlobalKey<NavigatorState>();
    final inApp = InApp(navigator);
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Device(
        phone: true,
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          navigatorKey: navigator,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPage<void>(
                context,
                builder: (_) => TutorialPage(app: app, player: player),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(start);
    await tester.pump();
    expect(player.playing, isTrue);

    final answer = inApp.ask(
      const Incoming(
        from: 'MacBook Pro',
        count: 1,
        bytes: 1200000,
        folder: 'x',
      ),
      en,
      folder: 'Download/File Syncer',
    );
    await tester.pump();
    expect(player.playing, isFalse);
    expect(player.calls.last, 'pause');
    await tester.pumpAndSettle();
    // The question is what is seen and tapped, not the film.
    expect(find.text('Decline').hitTestable(), findsOneWidget);
    expect(playButton.hitTestable(), findsNothing);
    await tester.pump(kPopupSettle);
    await tester.tap(find.text('Decline'));
    await tester.pumpAndSettle();
    expect(await answer, isFalse);
    expect(find.byType(TutorialPage), findsOneWidget);
    expect(playButton.hitTestable(), findsOneWidget);
    expect(player.playing, isFalse);
  });

  testWidgets('a film this device cannot play says so in one line, with a '
      'way out, and the app goes on', (tester) async {
    player.failing = true;
    await pump(tester, size: const Size(390, 844));
    expect(tester.takeException(), isNull);
    expect(
      find.text('This video can’t be played on this device.'),
      findsOneWidget,
    );
    expect(start, findsNothing);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(TutorialPage), findsNothing);
    expect(find.text('open'), findsOneWidget);
    expect(screen, [sideways, noBars, anyWay, bars]);
  });

  testWidgets('every control says what it is to a screen reader', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    // A button's tooltip is what a screen reader says of it.
    for (final tip in ['Close', 'Show captions', 'Turn sound on', 'Steps']) {
      expect(find.byTooltip(tip), findsOneWidget, reason: tip);
      expect(
        tester.getSemantics(find.byTooltip(tip)),
        matchesSemantics(
          tooltip: tip,
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          isEnabled: true,
          hasEnabledState: true,
          isFocusable: true,
        ),
        reason: tip,
      );
    }
    // The big one on the poster, and the one in the bar.
    expect(find.byTooltip('Play'), findsNWidgets(2));
    for (final label in ['Position in the video', 'How to use File Syncer']) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
    }
    await tapTip(tester, 'Steps');
    expect(find.byTooltip('Close'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('with a screen reader the controls stay while the film plays', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pump(tester);
    await tester.tap(start);
    await tester.pump();
    await tester.pump(kFilmControlsStay * 2);
    expect(playButton, findsOneWidget);
    await tester.tapAt(const Offset(400, 150));
    await tester.pump();
    expect(playButton, findsOneWidget);
  });

  // Review focus: no cut word and nothing out of the screen in the
  // longest language at twice the text size, upright and sideways.
  for (final lang in Lang.values) {
    for (final size in const [Size(320, 568), Size(568, 320)]) {
      testWidgets('the player at ${size.width.round()} × '
          '${size.height.round()} in ${lang.code} at text ×2: no word is '
          'cut, and every control takes its tap', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        app.current = app.current.copyWith(language: lang.code);
        final s = app.strings;
        await pump(tester, size: size, wordFont: true);
        expect(tester.takeException(), isNull);
        for (final tip in [
          s.close,
          s.tutorialCaptionsOn,
          s.tutorialSoundOn,
          s.tutorialSteps,
        ]) {
          await fit.reachable(tester, find.byTooltip(tip), size, tip);
        }
        await fit.reachable(tester, playButton, size, 'play');
        fit.wordsWhole(tester, '${lang.code} ×2');

        player.reach(
          const Duration(seconds: 8),
          words: 'Сначала подключите телефон и компьютер\nк одной сети.',
        );
        await tapTip(tester, s.tutorialCaptionsOn);
        expect(tester.takeException(), isNull);
        fit.wordsWhole(tester, '${lang.code} ×2, with captions');

        await tapTip(tester, s.tutorialSteps);
        expect(tester.takeException(), isNull);
        fit.wordsWhole(tester, '${lang.code} ×2, the steps');
        await fit.reachable(tester, find.byTooltip(s.close), size, 'close');
        final last = find.text(player.film!.chapters.last.title);
        await fit.reachable(tester, last, size, 'the last step');
        await tester.tap(last);
        await tester.pump();
        expect(player.calls.last, 'play');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('the failure line at 320 × 568 in Russian at text ×2: whole '
      'words, and Close in reach', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    app.current = app.current.copyWith(language: 'ru');
    player.failing = true;
    await pump(tester, size: const Size(320, 568), wordFont: true);
    expect(tester.takeException(), isNull);
    expect(find.text(ru.tutorialFailed), findsOneWidget);
    fit.wordsWhole(tester, 'ru ×2');
    await fit.reachable(
      tester,
      find.text(ru.close),
      const Size(320, 568),
      'Close',
    );
  });
}
