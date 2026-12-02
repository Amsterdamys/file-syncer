import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/phone_settings.dart';
import 'package:screensync/src/settings_parts.dart';
import 'package:screensync/src/sheets.dart';

import 'fakes.dart';

void main() {
  late FakeApp app;

  setUp(
    () =>
        app = FakeApp()..current = FakeApp().current.copyWith(name: 'Pixel 8'),
  );

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
  }) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      Device(
        phone: true,
        child: MaterialApp(
          theme: appTheme(brightness),
          home: PhoneSettings(app: app),
        ),
      ),
    );
  }

  SwitchRow background(WidgetTester tester) =>
      tester.widget<SwitchRow>(find.byType(SwitchRow));

  ChoiceRow choice(WidgetTester tester, String label) =>
      tester.widget<ChoiceRow>(find.widgetWithText(ChoiceRow, label));

  testWidgets('the page has its parts, in the design\'s order', (tester) async {
    await pump(tester);
    final labels = [
      'Settings',
      'This phone',
      'Device name',
      'Device code',
      en.codeNote,
      'When files arrive',
      'Save automatically',
      'Ask me first',
      'Save files to',
      'Background receiving',
      'Receive when closed',
      en.phoneNoteBackground,
      'Language',
    ];
    var above = -1.0;
    for (final label in labels) {
      await tester.ensureVisible(find.text(label));
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // Scrolled back to the top to compare where things stand.
    await tester.ensureVisible(find.text('This phone'));
    await tester.pump();
    for (final label in labels.take(9)) {
      final top = tester.getTopLeft(find.text(label)).dy;
      expect(top, greaterThan(above), reason: '$label is below the last');
      above = top;
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('the name is on the page; a tap opens the box, and Save hands '
      'the new name to the app', (tester) async {
    await pump(tester);
    expect(find.text('Pixel 8'), findsOneWidget);
    await tester.tap(find.text('Pixel 8'));
    await tester.pumpAndSettle();
    expect(find.text('Shown on your other devices'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'My phone');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(app.calls, ['setName My phone']);
    expect(find.text('My phone'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('leaving the name box changes nothing', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Pixel 8'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'My phone');
    await tester.tap(find.byTooltip('Cancel'));
    await tester.pumpAndSettle();
    expect(app.calls, isEmpty);
    expect(find.text('Pixel 8'), findsOneWidget);
  });

  testWidgets('the code is on the page, with what it is for and a way to '
      'change it', (tester) async {
    await pump(tester);
    expect(find.text('483 920'), findsOneWidget);
    expect(find.text(en.codeNote), findsOneWidget);
    await tester.tap(find.text('483 920'));
    await tester.pumpAndSettle();
    expect(find.text('Change device code'), findsOneWidget);
    expect(find.text('New code'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '654321');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(app.calls, ['setCode 654321']);
    expect(find.text('654 321'), findsOneWidget);
  });

  testWidgets('"When files arrive": the choice in force is marked, and a tap '
      'on the other tells the app', (tester) async {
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

  testWidgets('receiving in the background is a switch, on at first, with '
      'a note that says what it means', (tester) async {
    await pump(tester);
    expect(find.text(en.backgroundTitle), findsOneWidget);
    expect(background(tester).value, isTrue);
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
    // Said once, by its row: the notes no longer name a folder.
    expect(find.textContaining('Download/File Syncer'), findsOneWidget);
    app.nextFolder = '/storage/emulated/0/Documents/Received';
    await tester.ensureVisible(find.text('Download/File Syncer'));
    await tester.tap(find.text('Download/File Syncer'));
    await tester.pumpAndSettle();
    expect(app.calls, ['chooseFolder']);
    expect(find.text('Documents/Received'), findsOneWidget);
    expect(find.text('Download/File Syncer'), findsNothing);
  });

  testWidgets('turning it off tells the app, and the note says the phone '
      'receives only while the app is open', (tester) async {
    await pump(tester);
    await tester.ensureVisible(find.byType(SwitchRow));
    await tester.tap(find.byType(SwitchRow));
    await tester.pumpAndSettle();
    expect(app.calls, ['setBackground false']);
    expect(background(tester).value, isFalse);
    expect(find.text(en.phoneNote), findsOneWidget);
    expect(find.text(en.phoneNoteBackground), findsNothing);
  });

  testWidgets('with notifications off, the page says what that costs', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text(en.noticesOff), findsNothing);
    app.set(hint: en.noticesOff);
    await tester.pump();
    expect(find.text(en.noticesOff), findsOneWidget);
  });

  testWidgets('the language: the row shows the choice, the sheet offers the '
      'system\'s and the three by their own names', (tester) async {
    await pump(tester);
    await tester.ensureVisible(find.text('Language'));
    expect(find.text('System default'), findsOneWidget);
    await tester.tap(find.text('System default'));
    await tester.pumpAndSettle();
    for (final name in ['System default', 'English', 'Русский', 'Srpski']) {
      expect(find.widgetWithText(ChoiceRow, name), findsOneWidget);
    }
    expect(choice(tester, 'System default').selected, isTrue);
    await tester.tap(find.text('Русский'));
    await tester.pumpAndSettle();
    expect(app.calls, ['setLanguage ru']);
    // The sheet is gone and the page is in Russian.
    expect(find.text('English'), findsNothing);
    expect(find.text('Настройки'), findsOneWidget);
    expect(find.text('Язык'), findsOneWidget);
    expect(find.text('Русский'), findsOneWidget);
    expect(find.text('Сначала спрашивать'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final lang in Lang.values) {
    testWidgets('everything fits in "${lang.code}": upright, narrow, '
        'sideways, dark, with a long name', (tester) async {
      app.current = app.current.copyWith(
        language: lang.code,
        name: 'W' * 30,
        folder: '/storage/1A2B-3C4D/${'A long folder name/' * 4}Received',
      );
      app.set(hint: stringsOf(lang).noticesOff);
      await pump(tester);
      expect(tester.takeException(), isNull);
      await pump(tester, size: const Size(320, 640));
      expect(tester.takeException(), isNull);
      await pump(
        tester,
        size: const Size(800, 360),
        brightness: Brightness.dark,
      );
      expect(tester.takeException(), isNull);
      // The sheets too.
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
      await pump(tester);
      final labels = [
        'Settings',
        'This iPad',
        'Device name',
        'Device code',
        en.codeNote,
        'When files arrive',
        'Save automatically',
        'Ask me first',
        'Save files to',
        'This iPad receives only while File Syncer is on screen.',
        'Language',
      ];
      var above = -1.0;
      for (final label in labels) {
        await tester.ensureVisible(find.text(label));
        expect(find.text(label), findsOneWidget, reason: label);
      }
      await tester.ensureVisible(find.text('This iPad'));
      await tester.pump();
      for (final label in labels) {
        final top = tester.getTopLeft(find.text(label)).dy;
        expect(top, greaterThan(above), reason: '$label is below the last');
        above = top;
      }
      expect(find.text('Files app › File Syncer'), findsOneWidget);
      expect(find.textContaining('Containers'), findsNothing);
      expect(find.byType(SwitchRow), findsNothing);
      expect(find.text(en.backgroundTitle), findsNothing);
      expect(find.text(en.receiveInBackground), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a tap on the folder opens it; there is no other to '
        'choose', (tester) async {
      await pump(tester);
      await tester.ensureVisible(find.text('Files app › File Syncer'));
      await tester.tap(find.text('Files app › File Syncer'));
      await tester.pump();
      expect(app.calls, ['showFolder']);
    });

    testWidgets('on an iPad\'s wide screen the page is 720 wide, in the '
        'middle', (tester) async {
      await pump(tester, size: const Size(1024, 1366));
      final group = tester.getRect(find.byType(SettingsGroup).first);
      expect(group.left, 182);
      expect(group.right, 1024 - 182);
      expect(tester.getRect(find.byType(Masthead)).left, 182);
      expect(tester.takeException(), isNull);
    });

    for (final lang in Lang.values) {
      testWidgets('on the narrowest iPhone, in "${lang.code}", with the '
          'system\'s text large: nothing runs over', (tester) async {
        app.current = app.current.copyWith(language: lang.code);
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pump(tester, size: const Size(320, 568));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
