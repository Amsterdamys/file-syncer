import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity_page.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/help_page.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/tutorial_page.dart';

import 'fakes.dart';
import 'fit.dart' as fit;

/// The short guide the question mark opens.
void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakePlayer player;

  /// The list of devices the guide was opened from, when a test has one.
  FakeSend? send;

  setUp(() {
    app = FakeApp();
    send = null;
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
                  onPressed: () => HelpPage.open(context, app, send: send),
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

  testWidgets('opened with the list of devices, the guide says what '
      'Activity is and has View activity, which opens it; opened without, '
      'it has neither', (tester) async {
    await pump(tester, size: const Size(396, 1800));
    expect(find.byKey(const ValueKey('help-activity')), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    send = FakeSend(app);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Activity'), findsOneWidget);
    expect(
      find.text(
        'Tap the clock on Send to see transfers grouped by day. Tap a '
        'transfer to see its files, or use Expand all for that day. You '
        'can search by file, folder or device.',
      ),
      findsOneWidget,
    );
    expect(find.text('View activity'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('help-activity')));
    await tester.pumpAndSettle();
    expect(find.byType(ActivityScreen), findsOneWidget);
    // Back is the guide again.
    await tester.tap(find.byTooltip('Back to home'));
    await tester.pumpAndSettle();
    expect(find.byType(ActivityScreen), findsNothing);
    expect(find.byType(HelpPage), findsOneWidget);
  });

  const watch = ValueKey('help-watch');
  const another = ValueKey('help-setup');

  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';
    final size = phone ? const Size(396, 840) : const Size(810, 620);

    testWidgets('on $where: "Help" in the bar with the way back, the '
        'heading, four numbered steps in their order, Watch how it works '
        'and Add another device, named as everywhere', (tester) async {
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
          'Use the same Wi-Fi. On the first device, open Settings → '
          'Devices → Add another device. On the new one, choose Join my '
          'devices on its first screen.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'Under Send to, select one or more devices. A green dot means a '
          'device is online, a red ring that it is offline.',
        ),
        findsOneWidget,
      );
      expect(find.text('Watch how it works'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(another),
          matching: find.text('Add another device'),
        ),
        findsOneWidget,
      );
      expect(find.text('Set up another device'), findsNothing);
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

    testWidgets('on $where: its Add another device opens Add another '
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
    expect(
      find.text(
        'Choose Recent files, Files, Text and Folders. Recent files lists '
        'the newest files of any kind.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Media'), findsNothing);
    expect(
      find.text(
        'Check the names, then click Send. Click Hide to keep working. '
        'Click the progress bar on Home to return.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('an Android phone: all five cards, and it is tapped', (
    tester,
  ) async {
    app.fakeShell.sendsMedia = true;
    await pump(tester);
    expect(
      find.text(
        'Choose Recent files, Files, Text, Media and Folders. Recent files '
        'lists the newest files of any kind. Media opens photos and videos.',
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

  testWidgets('an iPhone: the four cards, without recent files', (
    tester,
  ) async {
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

  List<DeviceChoice> rows(int count) => [
    for (var i = 0; i < count; i++)
      DeviceChoice(
        SavedDevice(id: 'd$i', name: ['MacBook Pro', 'iPad', 'Studio'][i]),
        found: true,
        chosen: i == 0,
      ),
  ];

  const arrange = ValueKey('help-arrange');
  const reorder = ValueKey('help-reorder');

  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';
    final size = phone ? const Size(396, 840) : const Size(810, 620);

    testWidgets('on $where with two devices or more: Arrange devices says '
        'how, under everything that was there, and Reorder devices goes '
        'back to Home to choose two by tapping', (tester) async {
      send = FakeSend(app)..rows = rows(3);
      await pump(tester, phone: phone, size: size);
      expect(find.byKey(watch), findsOneWidget);
      expect(find.byKey(another), findsOneWidget);
      expect(find.byKey(const ValueKey('help-step-4')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(arrange),
          matching: find.text('Arrange devices'),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          phone
              ? 'Hold a device until it lifts, then drag it onto another '
                    'one to swap their places. Your order stays on this '
                    'device.'
              : 'Drag a device onto another one to swap their places. Your '
                    'order stays on this device.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'Prefer ${phone ? 'tapping' : 'clicking'}? Choose Reorder '
          'devices, then pick any two devices. Your recipients stay '
          'selected.',
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.byKey(arrange)).dy,
        greaterThan(tester.getTopLeft(find.byKey(another)).dy),
      );
      expect(send!.reordering, isFalse);
      await tester.ensureVisible(find.byKey(reorder));
      await tester.tap(find.byKey(reorder));
      await tester.pumpAndSettle();
      expect(find.byType(HelpPage), findsNothing);
      expect(find.text('open'), findsOneWidget);
      expect(send!.reordering, isTrue);
      expect(send!.rows.first.chosen, isTrue);
      expect(send!.calls, isEmpty);
    });
  }

  for (final count in [0, 1]) {
    testWidgets('with $count devices there is nothing to arrange', (
      tester,
    ) async {
      send = FakeSend(app)..rows = rows(count);
      await pump(tester);
      expect(find.byKey(arrange), findsNothing);
      expect(find.byKey(reorder), findsNothing);
      expect(find.byKey(watch), findsOneWidget);
    });
  }

  testWidgets('it stays there after an order was saved', (tester) async {
    app.order = ['d1', 'd0'];
    send = FakeSend(app)..rows = rows(2);
    await pump(tester);
    expect(find.byKey(reorder), findsOneWidget);
  });

  testWidgets('opened from where there is no list, the guide is as it '
      'was', (tester) async {
    await pump(tester);
    expect(find.byKey(arrange), findsNothing);
  });

  test('the part about the order names the button, in every language', () {
    for (final s in [en, ru, sr]) {
      for (final touch in [true, false]) {
        expect(s.helpArrangeTap(touch: touch), contains(s.reorderDevices));
      }
    }
  });

  test('the steps in the other languages name the app\'s own buttons', () {
    for (final s in [ru, sr]) {
      expect(s.helpConnectText, contains(s.addDevice));
      expect(s.helpConnectText, contains(s.joinMine));
      expect(s.helpConnectText, contains(s.tabSetup));
      expect(s.helpChooseText, contains(s.sendTo));
      // The ring of a device that is not there is named beside the dot.
      expect(s.helpChooseText, contains(s == ru ? 'кольцо' : 'prsten'));
      expect(s.helpReviewText(desktop: false), contains(s.hide));
      final cards = s.names([s.recentTitle, s.sendFiles, s.sendMedia]);
      final picks = s.helpPickText(cards, media: true, recent: true);
      expect(picks, startsWith(s == ru ? 'Выберите: $cards.' : 'Izaberite'));
      expect(picks, contains(s.sendMedia));
      // Each of the two is explained, or neither.
      expect('.'.allMatches(picks), hasLength(3));
      final plain = s.helpPickText(cards, media: false, recent: false);
      expect('.'.allMatches(plain), hasLength(1));
    }
    expect(ru.help, 'Справка');
    expect(sr.help, 'Pomoć');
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
          'large: no word is cut, and the three buttons take a tap', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        app.current = app.current.copyWith(language: lang.code);
        app.fakeShell.sendsMedia = phone;
        send = FakeSend(app)..rows = rows(2);
        await pump(tester, phone: phone, size: size, wordFont: true);
        final what = '$where ${lang.code}';
        expect(tester.takeException(), isNull, reason: what);
        fit.wordsWhole(tester, what);
        for (final key in [watch, another, reorder]) {
          await fit.reachable(tester, find.byKey(key), size, '$what $key');
        }
      });
    }
  }
}
