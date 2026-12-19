import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/tide_page.dart';
import 'package:screensync/src/widgets.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'fit.dart' as fit;

FoundDevice device(String id, String name) => FoundDevice(
  peer: Peer(id: id, name: name),
  address: Uri.parse('http://192.168.1.23:8765'),
);

void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;

  setUp(() {
    app = FakeApp();
  });

  group('languages', () {
    test('the system\'s first, then each under its own name', () {
      expect(languageChoices(en), {
        '': 'System default',
        'en': 'English',
        'ru': 'Русский',
        'sr': 'Srpski',
      });
      expect(languageChoices(ru)[''], 'Как в системе');
    });

    test('which one is in force', () async {
      expect(languageChoice(app), '');
      await app.setLanguage('ru');
      expect(languageChoice(app), 'ru');
      app.current = app.current.copyWith(language: 'xx');
      expect(languageChoice(app), '', reason: 'one the app does not know');
    });

    test('choosing one sets it; the system\'s clears the choice', () async {
      await chooseLanguage(app, 'sr');
      await chooseLanguage(app, '');
      expect(app.calls, ['setLanguage sr', 'setLanguage null']);
    });
  });

  group('LocalizedApp', () {
    String cancelLabel(WidgetTester tester) =>
        MaterialLocalizations.of(tester.element(find.text('home')))
            .cancelButtonLabel;

    testWidgets('Flutter\'s own words follow the language too', (tester) async {
      await tester.pumpWidget(LocalizedApp(app: app, home: const Text('home')));
      await tester.pumpAndSettle();
      expect(cancelLabel(tester), 'Cancel');
      await app.setLanguage('ru');
      await tester.pumpAndSettle();
      expect(cancelLabel(tester), 'Отмена');
      await app.setLanguage('sr');
      await tester.pumpAndSettle();
      expect(cancelLabel(tester), 'Otkaži');
    });

    testWidgets('hands the system\'s small pictures of films and documents '
        'to every list of files', (tester) async {
      await tester.pumpWidget(
        LocalizedApp(
          app: app,
          home: const FileThumb('VID_1.mp4', source: '/s/VID_1.mp4'),
        ),
      );
      await tester.pumpAndSettle();
      expect(app.fakeShell.picturesAsked, ['/s/VID_1.mp4']);
    });

    testWidgets('has the design\'s colours, light and dark, and says which '
        'kind of device it is on', (tester) async {
      for (final (dark, phone) in [(false, true), (true, false)]) {
        tester.platformDispatcher.platformBrightnessTestValue = dark
            ? Brightness.dark
            : Brightness.light;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await tester.pumpWidget(
          LocalizedApp(app: app, phone: phone, home: const Text('home')),
        );
        await tester.pumpAndSettle();
        final context = tester.element(find.text('home'));
        expect(
          Palette.of(context),
          phone
              ? (dark ? Palette.mobileDark : Palette.mobileLight)
              : (dark ? Palette.desktopDark : Palette.desktopLight),
        );
        expect(Device.phoneOf(context), phone);
      }
    });

    testWidgets('the system\'s bars get dark signs over the light paper and '
        'light signs over the dark one', (tester) async {
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      for (final dark in [false, true]) {
        tester.platformDispatcher.platformBrightnessTestValue = dark
            ? Brightness.dark
            : Brightness.light;
        await tester.pumpWidget(
          LocalizedApp(
            app: app,
            phone: true,
            home: const Scaffold(body: Text('home')),
          ),
        );
        await tester.pumpAndSettle();
        final style = SystemChrome.latestStyle!;
        final signs = dark ? Brightness.light : Brightness.dark;
        expect(style.statusBarIconBrightness, signs);
        expect(style.systemNavigationBarIconBrightness, signs);
        expect(
          style.systemNavigationBarColor,
          (dark ? Palette.mobileDark : Palette.mobileLight).paper,
        );
        // No veil of the system's behind the three buttons: the page's
        // own colour is there.
        expect(style.systemNavigationBarContrastEnforced, isFalse);
      }
    });
  });
}
