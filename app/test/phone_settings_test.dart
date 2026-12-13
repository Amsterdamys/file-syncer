import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/connection_page.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/phone_settings.dart';
import 'package:screensync/src/settings_parts.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync/src/tutorial_page.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'fit.dart' as fit;

/// A device of this phone's that the last search found; one that still
/// has version 1 is [outdated].
FoundDevice found(String id, String name, {bool outdated = false}) =>
    FoundDevice(
      peer: Peer(id: id, name: name),
      address: Uri.parse('https://192.168.1.23:8765'),
      outdated: outdated,
    );

void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakeSend send;
  late FakeJoiner joiner;
  late FakeUpdater updater;

  setUp(() {
    app = FakeApp()..current = FakeApp().current.copyWith(name: 'Pixel 8');
    send = FakeSend(app, connection: quietTools());
    joiner = FakeJoiner(app);
    updater = FakeUpdater();
  });
  tearDown(() => updater.dispose());

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
    bool withUpdater = true,
    bool wordFont = false,
  }) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      Device(
        phone: true,
        child: MaterialApp(
          theme: wordFont
              ? fit.inWordFont(appTheme(brightness))
              : appTheme(brightness),
          home: PhoneSettings(
            app: app,
            send: send,
            joiner: joiner,
            updater: withUpdater ? updater : null,
          ),
        ),
      ),
    );
  }

  SwitchRow switchRow(WidgetTester tester, String label) =>
      tester.widget<SwitchRow>(find.widgetWithText(SwitchRow, label));

  ChoiceRow choice(WidgetTester tester, String label) =>
      tester.widget<ChoiceRow>(find.widgetWithText(ChoiceRow, label));

  Future<void> show(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
  }

  /// The labels stand one under the other, in this order, as the page is
  /// laid out from its top (all of it is built, scrolled or not).
  Future<void> inOrder(WidgetTester tester, List<String> labels) async {
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await tester.pump();
    var above = -1.0;
    for (final label in labels) {
      expect(find.text(label), findsOneWidget, reason: label);
      final top = tester.getTopLeft(find.text(label)).dy;
      expect(top, greaterThan(above), reason: '$label is below the last');
      above = top;
    }
  }

  testWidgets('the settings come in four sections in the design\'s order', (
    tester,
  ) async {
    await pump(tester);
    await inOrder(tester, [
      'This phone',
      'Receiving',
      'Preferences',
      'Updates',
    ]);
    // What the old layout had as headings is gone.
    expect(find.text('When files arrive'), findsNothing);
    expect(find.text('Background receiving'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('each section holds its rows', (tester) async {
    await pump(tester);
    final order = [
      'Settings',
      'This phone',
      'Device name',
      'Add a device',
      'Join other devices',
      'Start over with a new key',
      en.circleNote,
      'Receiving',
      'Save automatically',
      'Ask me first',
      'Save files to',
      'Receive when closed',
      en.phoneNoteBackground,
      'Preferences',
      'Language',
      'How to use File Syncer (video)',
      'Updates',
      'Version 1.2.0',
      en.autoUpdate,
    ];
    await inOrder(tester, order);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an iPhone without an updater has no Updates and no switch for '
      'the background', (tester) async {
    app = FakeApp(apple: 'iPhone')
      ..current = FakeApp().current.copyWith(name: 'iPhone');
    await pump(tester, withUpdater: false);
    expect(find.text('This iPhone'), findsOneWidget);
    await show(tester, find.text('Preferences'));
    expect(find.text('Updates'), findsNothing);
    expect(find.text('Receive when closed'), findsNothing);
    expect(find.byType(SwitchRow), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the name has its own page; Cancel or a blank name keep the old '
      'one', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Pixel 8'));
    await tester.pumpAndSettle();
    // A page of its own, with the way back, the title and the field.
    expect(find.byType(PhoneSettings), findsNothing);
    expect(find.text('Device name'), findsOneWidget);
    expect(find.text('Shown on your other devices'), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'Pixel 8');
    expect(field.focusNode?.hasFocus ?? field.autofocus, isTrue);
    expect(field.maxLength, 30);
    await tester.enterText(find.byType(TextField), 'My phone');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(app.calls, isEmpty);
    expect(find.text('Pixel 8'), findsOneWidget);

    // A blank name cannot be saved.
    await tester.tap(find.text('Pixel 8'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    expect(
      tester.widget<TxButton>(find.widgetWithText(TxButton, 'Save')).onPressed,
      isNull,
    );
    await tester.tap(find.widgetWithText(TxButton, 'Save'));
    await tester.pump();
    expect(app.calls, isEmpty);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(app.calls, isEmpty);
    expect(find.text('Pixel 8'), findsOneWidget);
  });

  testWidgets('Save on the name page saves the name', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Pixel 8'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Pixel 9');
    await tester.pump();
    await tester.tap(find.widgetWithText(TxButton, 'Save'));
    await tester.pumpAndSettle();
    expect(app.calls, ['setName Pixel 9']);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Pixel 9'), findsOneWidget);
  });

  testWidgets('the phone\'s settings have the three rows; Start over asks '
      'first', (tester) async {
    await pump(tester);
    await inOrder(tester, [
      'This phone',
      'Device name',
      'Add a device',
      'Join other devices',
      'Start over with a new key',
      en.circleNote,
      'Receiving',
    ]);
    // The code of version 1 is not shown any more.
    expect(find.text('Device code'), findsNothing);
    expect(find.text('483 920'), findsNothing);
    final key = app.current.key;
    await tester.tap(find.text('Start over with a new key'));
    await tester.pumpAndSettle();
    expect(
      find.text('Every other device will have to be added again.'),
      findsOneWidget,
    );
    expect(app.calls, isEmpty);
    await tester.tap(find.widgetWithText(TxButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(PhoneSettings), findsOneWidget);
    expect(app.calls, isEmpty);
    expect(app.current.key, key);

    await tester.tap(find.text('Start over with a new key'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TxButton, 'Start over'));
    await tester.pumpAndSettle();
    expect(app.calls, ['startOver']);
    expect(app.current.key, isNot(key));
    expect(find.byType(PhoneSettings), findsOneWidget);
  });

  testWidgets('Start over says what it did, in its own row; a Start over '
      'given up says nothing', (tester) async {
    await pump(tester);
    const done = 'New key made. Add your other devices again.';
    final row = find.widgetWithText(SettingRow, 'Start over with a new key');
    // Nothing is said of it before: it is no live region yet.
    expect(
      tester.getSemantics(row),
      isSemantics(
        label: 'Start over with a new key',
        isButton: true,
        isLiveRegion: false,
      ),
    );
    await tester.tap(find.text('Start over with a new key'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TxButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.text(done), findsNothing);
    expect(
      tester.getSemantics(row),
      isSemantics(
        label: 'Start over with a new key',
        isButton: true,
        isLiveRegion: false,
      ),
    );

    await tester.tap(find.text('Start over with a new key'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TxButton, 'Start over'));
    await tester.pumpAndSettle();
    expect(find.byType(PhoneSettings), findsOneWidget);
    expect(find.descendant(of: row, matching: find.text(done)), findsOneWidget);
    // And it is said when it appears.
    expect(
      tester.getSemantics(row),
      isSemantics(
        label: 'Start over with a new key, $done',
        isButton: true,
        isLiveRegion: true,
      ),
    );
  });

  testWidgets('Add a device shows its digits on a page; leaving it closes '
      'adding', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Add a device'));
    await tester.pumpAndSettle();
    expect(app.calls, ['openAdding']);
    expect(find.text('418 205'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(app.calls, ['openAdding', 'closeAdding']);
    expect(find.byType(PhoneSettings), findsOneWidget);
  });

  testWidgets('Join other devices asks for the digits at once while the last '
      'search found none of this phone\'s devices', (tester) async {
    send.found = [found('old', 'Pixel 6', outdated: true)];
    await pump(tester);
    await tester.tap(find.text('Join other devices'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.textContaining('will leave'), findsNothing);
  });

  testWidgets('the warning names the number of devices and Cancel leaves the '
      'key as it was', (tester) async {
    // A device of version 1 is not one of its devices: it is not left.
    send.found = [
      found('mac1', 'MacBook Pro'),
      found('tab3', 'iPad'),
      found('old', 'Pixel 6', outdated: true),
    ];
    final key = app.current.key;
    await pump(tester);
    await tester.tap(find.text('Join other devices'));
    await tester.pumpAndSettle();
    expect(
      find.text('This device will leave its 2 devices and join the new ones.'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.widgetWithText(TxButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(PhoneSettings), findsOneWidget);
    expect(joiner.typed, isEmpty);
    expect(app.calls, isEmpty);
    expect(app.current.key, key);

    // Continue goes on to the digits.
    await tester.tap(find.text('Join other devices'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TxButton, 'Continue'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('Ask me first is a radio row; the choice in force is marked', (
    tester,
  ) async {
    await pump(tester);
    expect(choice(tester, 'Save automatically').selected, isTrue);
    expect(choice(tester, 'Ask me first').selected, isFalse);
    await tester.tap(find.text('Ask me first'));
    await tester.pump();
    expect(app.calls, ['setAskFirst true']);
    expect(choice(tester, 'Ask me first').selected, isTrue);
    await tester.tap(find.text('Save automatically'));
    await tester.pump();
    expect(app.calls.last, 'setAskFirst false');
  });

  testWidgets('the two ways files arrive stay one group for a screen reader, '
      'named "When files arrive"', (tester) async {
    await pump(tester);
    final group = find.byWidgetPredicate(
      (w) =>
          w is Semantics &&
          w.container &&
          w.properties.label == en.whenFilesArrive,
    );
    expect(group, findsOneWidget);
    expect(
      find.descendant(of: group, matching: find.byType(ChoiceRow)),
      findsNWidgets(2),
    );
  });

  testWidgets('receiving in the background is a switch, on at first, with '
      'a note that says what it means', (tester) async {
    await pump(tester);
    await show(tester, find.text('Receive when closed'));
    expect(switchRow(tester, 'Receive when closed').value, isTrue);
    expect(find.text(en.phoneNoteBackground), findsOneWidget);
    expect(find.text(en.phoneNote), findsNothing);
  });

  testWidgets('where files are saved is on the page, the way the phone\'s '
      'file manager shows it; a tap lets the user choose another folder', (
    tester,
  ) async {
    app.current = app.current.copyWith(
      folder: '/storage/emulated/0/Download/File Syncer',
    );
    await pump(tester);
    expect(find.text('Save files to'), findsOneWidget);
    expect(find.textContaining('Download/File Syncer'), findsOneWidget);
    app.nextFolder = '/storage/emulated/0/Documents/Received';
    await show(tester, find.text('Download/File Syncer'));
    await tester.tap(find.text('Download/File Syncer'));
    await tester.pumpAndSettle();
    expect(app.calls, ['chooseFolder']);
    expect(find.text('Documents/Received'), findsOneWidget);
    expect(find.text('Download/File Syncer'), findsNothing);
  });

  testWidgets('turning it off tells the app, and the note says the phone '
      'receives only while the app is open', (tester) async {
    await pump(tester);
    await show(tester, find.text('Receive when closed'));
    await tester.tap(find.text('Receive when closed'));
    await tester.pumpAndSettle();
    expect(app.calls, ['setBackground false']);
    expect(switchRow(tester, 'Receive when closed').value, isFalse);
    expect(find.text(en.phoneNote), findsOneWidget);
    expect(find.text(en.phoneNoteBackground), findsNothing);
  });

  testWidgets('with notifications off, the page says what that costs, in the '
      'colour of a warning', (tester) async {
    await pump(tester);
    expect(find.text(en.noticesOff), findsNothing);
    app.set(hint: en.noticesOff);
    await tester.pump();
    await show(tester, find.text(en.noticesOff));
    expect(find.text(en.noticesOff), findsOneWidget);
    final style = tester.widget<Text>(find.text(en.noticesOff)).style!;
    expect(style.color, Palette.mobileLight.danger);
  });

  testWidgets('Check connection is a row under the tutorial, and opens its '
      'page', (tester) async {
    await pump(tester);
    final row = find.widgetWithText(SettingRow, 'Check connection');
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: find.byType(SettingsGroup).at(2), matching: row),
      findsOneWidget,
    );
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(ConnectionPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(PhoneSettings), findsOneWidget);
  });

  testWidgets('the tutorial is a row under the language, and opens the film '
      'without playing it', (tester) async {
    final player = fakeFilm();
    await pump(tester);
    final row = find.widgetWithText(
      SettingRow,
      'How to use File Syncer (video)',
    );
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: find.byType(SettingsGroup).at(2), matching: row),
      findsOneWidget,
    );
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(TutorialPage), findsOneWidget);
    expect(player.calls, ['open']);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(PhoneSettings), findsOneWidget);
  });

  testWidgets('the language is a row with a page of its own', (tester) async {
    await pump(tester);
    await show(tester, find.text('Language'));
    expect(find.text('System default'), findsOneWidget);
    await tester.tap(find.text('System default'));
    await tester.pumpAndSettle();
    expect(find.byType(PhoneSettings), findsNothing);
    for (final name in ['System default', 'English', 'Русский', 'Srpski']) {
      expect(find.widgetWithText(ChoiceRow, name), findsOneWidget);
    }
    expect(choice(tester, 'System default').selected, isTrue);
    // System default first.
    expect(
      tester.getTopLeft(find.text('System default')).dy,
      lessThan(tester.getTopLeft(find.text('English')).dy),
    );
  });

  testWidgets('a tap on a language applies it at once and returns to Settings, '
      'now in that language', (tester) async {
    await pump(tester);
    await show(tester, find.text('Language'));
    await tester.tap(find.text('System default'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Русский'));
    await tester.pumpAndSettle();
    expect(app.calls, ['setLanguage ru']);
    // The language page is gone and Settings stands, in Russian, with the
    // choice named in its row.
    expect(find.byType(PhoneSettings), findsOneWidget);
    expect(find.widgetWithText(ChoiceRow, 'Как в системе'), findsNothing);
    expect(find.text('Настройки'), findsOneWidget);
    expect(find.text('Сначала спрашивать'), findsOneWidget);
    await show(tester, find.text('Язык'));
    expect(find.text('Русский'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Back from the language page changes nothing', (tester) async {
    await pump(tester);
    await show(tester, find.text('Language'));
    await tester.tap(find.text('System default'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(app.calls, isEmpty);
    expect(find.byType(PhoneSettings), findsOneWidget);
  });

  group('the Updates section', () {
    testWidgets('names the version, looks for a newer one on a tap, has the '
        'switch, and no note under it', (tester) async {
      await pump(tester);
      final row = find.widgetWithText(SettingRow, 'Version 1.2.0');
      await show(tester, row);
      expect(tester.widget<SettingRow>(row).value, 'Check for updates');
      await tester.tap(row);
      expect(updater.calls, ['checkNow']);
      // The design has no note under the switch.
      expect(find.textContaining('every two hours'), findsNothing);
      expect(switchRow(tester, en.autoUpdate).value, isTrue);
      await tester.tap(find.text(en.autoUpdate));
      await tester.pump();
      expect(app.calls, ['setAutoUpdate false']);
    });
  });

  testWidgets('on a wide screen the page is at most 720 wide, in the middle', (
    tester,
  ) async {
    await pump(tester, size: const Size(1024, 1366));
    final group = tester.getRect(find.byType(SettingsGroup).first);
    expect(group.left, (1024 - kPageWidth) / 2 + 23);
    expect(group.right, 1024 - (1024 - kPageWidth) / 2 - 23);
    expect(tester.takeException(), isNull);
  });

  // Review focus 3: the phone's pages at 320 × 568, in each language, with
  // the text at 1.0 and at 2.0 and a name of 30 letters. The settings at
  // 2.0 also in Roboto, where a row decides what fits beside its words as
  // a phone does.
  for (final lang in Lang.values) {
    for (final scale in [1.0, 2.0]) {
      final where = '"${lang.code}", text ×$scale';
      final long = 'W' * 30;

      Future<void> setUp320(WidgetTester tester, {bool roboto = false}) async {
        app.current = app.current.copyWith(
          language: lang.code,
          name: long,
          folder: '/storage/1A2B-3C4D/${'A long folder name/' * 4}Received',
        );
        app.set(hint: stringsOf(lang).noticesOff);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pump(tester, size: const Size(320, 568), wordFont: roboto);
      }

      /// Every row and button of what is on the screen can be tapped, once
      /// scrolled to.
      Future<void> allHit(WidgetTester tester, Iterable<Finder> all) async {
        for (final finder in all) {
          await tester.ensureVisible(finder);
          await tester.pump();
          expect(finder.hitTestable(), findsOneWidget, reason: '$finder');
        }
      }

      for (final roboto in scale == 2 ? const [false, true] : const [false]) {
        testWidgets('${roboto ? 'in Roboto: ' : ''}'
            'the settings at 320 × 568 in $where: nothing runs over, '
            'every row can be hit, the name is not cut away', (tester) async {
          await setUp320(tester, roboto: roboto);
          expect(tester.takeException(), isNull);
          fit.wordsWhole(tester, 'here');
          final rows = [
            for (final type in [SettingRow, ChoiceRow, SwitchRow])
              ...find
                  .byType(type)
                  .evaluate()
                  .map((e) => find.byWidget(e.widget)),
          ];
          expect(rows.length, 13);
          await allHit(tester, rows);
          await tester.ensureVisible(find.text(long));
          expect(tester.getSize(find.text(long)).width, greaterThan(60));
          expect(tester.takeException(), isNull);
          fit.wordsWhole(tester, 'here');
        });
      }

      testWidgets('the name page at 320 × 568 in $where', (tester) async {
        await setUp320(tester);
        await tester.ensureVisible(find.text(long));
        await tester.tap(find.text(long));
        await tester.pumpAndSettle();
        final s = stringsOf(lang);
        expect(find.text(s.deviceName), findsOneWidget);
        await allHit(tester, [
          find.byType(TextField),
          find.widgetWithText(TxButton, s.save),
          find.byTooltip(
            MaterialLocalizations.of(tester.element(find.byType(TextField)))
                .backButtonTooltip,
          ),
        ]);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the language page at 320 × 568 in $where', (tester) async {
        await setUp320(tester);
        final s = stringsOf(lang);
        final row = find.widgetWithText(SettingRow, s.language);
        await tester.ensureVisible(row);
        await tester.tap(row);
        await tester.pumpAndSettle();
        final rows = find.byType(ChoiceRow);
        expect(rows, findsNWidgets(4));
        await allHit(tester, [
          for (final e in rows.evaluate()) find.byWidget(e.widget),
        ]);
        expect(tester.takeException(), isNull);
      });
    }
  }

  // Review Focus 3: Add a device in each of its states, the warning,
  // joining and Start over, on small phones, in each language, with the
  // system's text as it is and twice as large, and a name of 30 letters.
  for (final size in const [Size(320, 568), Size(320, 640)]) {
    for (final lang in Lang.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('Add a device, the warning, joining and Start over hold '
            'at ${size.width.round()} × ${size.height.round()} in '
            '"${lang.code}" at text ×$scale', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final long = 'W' * 30;
          app.current = app.current.copyWith(language: lang.code, name: long);
          send.found = [found('mac1', long), found('tab3', 'iPad')];
          final s = app.strings;
          await pump(tester, size: size);
          void holds(String where) {
            expect(tester.takeException(), isNull, reason: where);
            fit.wordsWhole(tester, where);
          }

          Future<void> reachable(String label) => fit.reachable(
            tester,
            find.widgetWithText(TxButton, label),
            size,
            label,
          );
          void whole(String text) => fit.whole(tester, find.text(text), text);
          // The arrow is named in the language of the app.
          Future<void> back() async {
            final arrow = MaterialLocalizations.of(
              tester.element(find.byType(AuxPage).last),
            ).backButtonTooltip;
            await tester.tap(find.byTooltip(arrow));
            await tester.pumpAndSettle();
          }

          Future<void> open(String row) async {
            final finder = find.widgetWithText(SettingRow, row);
            await tester.ensureVisible(finder);
            await tester.pumpAndSettle();
            await tester.tap(finder);
            await tester.pumpAndSettle();
          }

          holds('the settings');
          for (final row in [s.addDevice, s.joinOther, s.startOver]) {
            await fit.reachable(
              tester,
              find.widgetWithText(SettingRow, row),
              size,
              row,
            );
            whole(row);
          }
          whole(s.circleNote);

          // Add a device: open, then each way it ends.
          await open(s.addDevice);
          holds('adding');
          whole(s.addingText);
          whole(s.addingOpenFor(kJoinOpenFor));
          whole(s.addingWaiting);
          whole(s.addingAlready);
          await reachable(s.cancel);
          for (final (state, words) in [
            (JoinHostState.added, s.addedName(long)),
            (JoinHostState.tooManyTries, s.addingTooMany),
            (JoinHostState.expired, s.addingExpired),
          ]) {
            app.opened = Adding(
              digits: '418205',
              left: Duration.zero,
              state: state,
              addedName: long,
            );
            app.set();
            await tester.pump();
            holds(state.name);
            whole(words);
            if (state == JoinHostState.tooManyTries) whole(s.addingStrangers);
            await reachable(s.done);
          }
          await back();

          // The warning, then the digits.
          await open(s.joinOther);
          holds('the warning');
          whole(s.leaveWarning(2));
          await reachable(s.continueButton);
          await reachable(s.cancel);
          await tester.ensureVisible(
            find.widgetWithText(TxButton, s.continueButton),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(TxButton, s.continueButton));
          await tester.pumpAndSettle();
          holds('joining');
          whole(s.joinOther);
          whole(s.joinText);
          await fit.reachable(tester, find.byType(TextField), size, 'field');
          await back();

          // Start over.
          await open(s.startOver);
          holds('start over');
          whole(s.startOverWarning);
          await reachable(s.startOverButton);
          await reachable(s.cancel);
          holds('start over, reached');
          await tester.tap(find.widgetWithText(TxButton, s.startOverButton));
          await tester.pumpAndSettle();
          holds('started over');
          whole(s.startOverDone);
        });
      }
    }
  }

  // What the old "everything fits" test also looked at: upright, and held
  // sideways in the dark, with a long name and the longest words.
  for (final lang in Lang.values) {
    testWidgets('the settings in "${lang.code}" upright and sideways in the '
        'dark: nothing runs over', (tester) async {
      app.current = app.current.copyWith(
        language: lang.code,
        name: 'W' * 30,
        folder: '/storage/1A2B-3C4D/${'A long folder name/' * 4}Received',
      );
      app.set(hint: stringsOf(lang).noticesOff);
      await pump(tester);
      expect(tester.takeException(), isNull);
      await pump(
        tester,
        size: const Size(800, 360),
        brightness: Brightness.dark,
      );
      expect(tester.takeException(), isNull);
      final s = stringsOf(lang);
      await tester.ensureVisible(find.text(s.language));
      await tester.tap(find.text(s.language));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  group('on an iPhone or iPad', () {
    setUp(
      () => app = FakeApp(apple: 'iPad')
        ..current = FakeApp().current.copyWith(
          name: 'iPad',
          folder: '/var/mobile/Containers/Data/Application/NOW/Documents',
          background: false,
        ),
    );

    testWidgets('the page has its parts: no switch for the background, the '
        'folder as the Files app shows it, and when it receives', (
      tester,
    ) async {
      await pump(tester, withUpdater: false);
      final labels = [
        'Settings',
        'This iPad',
        'Device name',
        'Add a device',
        'Join other devices',
        'Start over with a new key',
        en.circleNote,
        'Receiving',
        'Save automatically',
        'Ask me first',
        'Save files to',
        'This iPad receives only while File Syncer is on screen.',
        'Preferences',
        'Language',
      ];
      for (final label in labels) {
        await show(tester, find.text(label));
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Files app › File Syncer'), findsOneWidget);
      expect(find.textContaining('Containers'), findsNothing);
      expect(find.byType(SwitchRow), findsNothing);
      expect(find.text(en.receiveInBackground), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a tap on the folder opens it; there is no other to '
        'choose', (tester) async {
      await pump(tester, withUpdater: false);
      await show(tester, find.text('Files app › File Syncer'));
      await tester.tap(find.text('Files app › File Syncer'));
      await tester.pump();
      expect(app.calls, ['showFolder']);
    });

    testWidgets('on an iPad\'s wide screen the page is 720 wide, in the '
        'middle, under the way back', (tester) async {
      await pump(tester, size: const Size(1024, 1366), withUpdater: false);
      final group = tester.getRect(find.byType(SettingsGroup).first);
      expect(group.left, 175);
      expect(group.right, 1024 - 175);
      // The arrow's box stands 10 before the cards, as the design's does.
      expect(tester.getRect(find.byTooltip('Back')).left, 165);
      expect(tester.takeException(), isNull);
    });

    for (final lang in Lang.values) {
      testWidgets('on the narrowest iPhone, in "${lang.code}", with the '
          'system\'s text large: nothing runs over', (tester) async {
        app.current = app.current.copyWith(language: lang.code);
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pump(tester, size: const Size(320, 568), withUpdater: false);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
