import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/help_page.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/tutorial_page.dart';

import 'fakes.dart';
import 'fit.dart' as fit;

/// The short guide the question mark opens.
void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakePlayer player;

  setUp(() {
    app = FakeApp();
    player = FakePlayer();
    TutorialPage.newPlayer = () => player;
    rootBundle.clear();
  });

  /// A home with a button that opens the guide, as the app's do.
  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(396, 840),
    bool phone = true,
    bool wordFont = false,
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
                  onPressed: () => HelpPage.open(context, app),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  const watch = ValueKey('help-watch');
  const another = ValueKey('help-setup');

  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';
    final size = phone ? const Size(396, 840) : const Size(810, 620);

    testWidgets('on $where: "Help" in the bar with the way back, the '
        'heading, four numbered steps in their order, Watch how it works '
        'and Set up another device', (tester) async {
      await pump(tester, phone: phone, size: size);
      expect(find.byType(HelpPage), findsOneWidget);
      expect(find.text('Help'), findsOneWidget);
      expect(find.text('How to use File Syncer'), findsOneWidget);
      final titles = [
        'Connect your devices',
        'Choose who gets a copy',
        'Pick what to send',
        'Review and send',
      ];
      for (final (i, title) in titles.indexed) {
        final step = find.byKey(ValueKey('help-step-${i + 1}'));
        expect(
          find.descendant(of: step, matching: find.text(title)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: step, matching: find.text('${i + 1}')),
          findsOneWidget,
        );
      }
      final tops = [
        for (final title in titles) tester.getTopLeft(find.text(title)).dy,
      ];
      expect(tops, [...tops]..sort());
      expect(
        find.text(
          'Use the same Wi-Fi. Open Settings → Setup on both devices. '
          'Choose Add another device on the first and Join my devices on '
          'the new one.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'Under Send to, select one or more devices. A green dot means a '
          'device is online.',
        ),
        findsOneWidget,
      );
      expect(find.text('Watch how it works'), findsOneWidget);
      expect(find.text('Set up another device'), findsOneWidget);
      // Nothing plays, and nothing was asked of the app.
      expect(player.calls, isEmpty);
      expect(app.calls, isEmpty);
    });

    testWidgets('on $where: Watch how it works opens the film, which does '
        'not start by itself; back from it is the guide', (tester) async {
      await pump(tester, phone: phone, size: size);
      await tester.ensureVisible(find.byKey(watch));
      await tester.tap(find.byKey(watch));
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsOneWidget);
      expect(player.calls, ['open']);
      expect(player.playing, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsNothing);
      expect(find.byType(HelpPage), findsOneWidget);
    });

    testWidgets('on $where: Set up another device opens Add another '
        'device', (tester) async {
      await pump(tester, phone: phone, size: size);
      await tester.ensureVisible(find.byKey(another));
      await tester.tap(find.byKey(another));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(app.calls, contains('openAdding'));
      expect(find.text('Add another device'), findsWidgets);
    });

    testWidgets('on $where: the arrow, Back and Escape leave it', (
      tester,
    ) async {
      await pump(tester, phone: phone, size: size);
      await tester.tap(
        find.byTooltip(
          MaterialLocalizations.of(tester.element(find.byType(HelpPage)))
              .backButtonTooltip,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HelpPage), findsNothing);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(HelpPage), findsNothing);
      if (!phone) {
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(HelpPage), findsNothing);
      }
    });
  }

  testWidgets('the third step names the cards. A computer has three, '
      'without Media, and it is clicked', (tester) async {
    app.fakeShell.sendsMedia = false;
    await pump(tester, phone: false, size: const Size(810, 620));
    expect(find.text('Choose Files, Text and Folders.'), findsOneWidget);
    expect(find.textContaining('Media'), findsNothing);
    expect(
      find.text(
        'Check the names, then click Send. Click Hide to keep working. '
        'Click the progress bar on Home to return.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('an Android phone: all four cards, and it is tapped', (
    tester,
  ) async {
    app.fakeShell.sendsMedia = true;
    await pump(tester);
    expect(
      find.text(
        'Choose Files, Text, Media and Folders. Media opens photos and '
        'videos.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Check the names, then tap Send. Tap Hide to keep working. Tap the '
        'progress bar on Home to return.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('an iPhone: all four cards too', (tester) async {
    app = FakeApp(apple: 'iPhone');
    await pump(tester);
    expect(
      find.text(
        'Choose Files, Text, Media and Folders. Media opens photos and '
        'videos.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a device that is not set up has no link to add another', (
    tester,
  ) async {
    app.current = Settings(
      id: 'p1',
      name: 'Pixel 8',
      folder: '/storage/emulated/0/Download/File Syncer',
    );
    await pump(tester);
    expect(find.byKey(watch), findsOneWidget);
    expect(find.byKey(another), findsNothing);
  });

  test('the steps in the other languages name the app\'s own buttons', () {
    for (final s in [ru, sr]) {
      expect(s.helpConnectText, contains(s.addDevice));
      expect(s.helpConnectText, contains(s.joinMine));
      expect(s.helpConnectText, contains(s.tabSetup));
      expect(s.helpChooseText, contains(s.sendTo));
      expect(s.helpReviewText(desktop: false), contains(s.hide));
      expect(
        s.helpPickText(s.names([s.sendFiles, s.sendMedia]), media: true),
        contains(s.sendMedia),
      );
    }
    expect(ru.help, 'Справка');
    expect(sr.help, 'Pomoć');
    expect(ru.setUpAnother, 'Настроить ещё одно устройство');
    expect(sr.setUpAnother, 'Podesi još jedan uređaj');
  });

  for (final (where, phone, size) in [
    ('a phone', true, const Size(396, 840)),
    ('a small phone', true, const Size(320, 568)),
    ('a small window', false, const Size(420, 540)),
    ('a standard window', false, const Size(810, 620)),
    ('a wide window', false, const Size(1190, 735)),
  ]) {
    for (final lang in Lang.values) {
      testWidgets('on $where in "${lang.code}" with the text twice as '
          'large: no word is cut, and both links take a tap', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        app.current = app.current.copyWith(language: lang.code);
        app.fakeShell.sendsMedia = phone;
        await pump(tester, phone: phone, size: size, wordFont: true);
        final what = '$where ${lang.code}';
        expect(tester.takeException(), isNull, reason: what);
        fit.wordsWhole(tester, what);
        for (final key in [watch, another]) {
          await fit.reachable(tester, find.byKey(key), size, '$what $key');
        }
      });
    }
  }
}
