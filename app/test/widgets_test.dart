import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/joiner.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync/src/widgets.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';

FoundDevice device(String id, String name) => FoundDevice(
  peer: Peer(id: id, name: name),
  address: Uri.parse('http://192.168.1.23:8765'),
);

void main() {
  late FakeApp app;

  setUp(() {
    app = FakeApp();
  });

  /// [child] in the middle of a phone's screen, or of a computer's window.
  Future<void> pump(WidgetTester tester, Widget child, {bool phone = true}) {
    tester.view.physicalSize = phone
        ? const Size(390, 844)
        : const Size(460, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          home: Scaffold(body: Center(child: child)),
        ),
      ),
    );
  }

  /// Leaves a pop-up without an answer: the cross on a phone, the button
  /// on a computer.
  Future<void> cancel(WidgetTester tester, {required bool phone}) async {
    await tester.tap(phone ? find.byTooltip('Cancel') : find.text('Cancel'));
    await tester.pumpAndSettle();
  }

  AppButton button(WidgetTester tester, String label) =>
      tester.widget<AppButton>(find.widgetWithText(AppButton, label));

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

  for (final phone in [true, false]) {
    group('the code box (phone: $phone)', () {
      late Future<String?> result;

      Future<void> open(WidgetTester tester, {bool change = false}) async {
        await pump(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  result = showCodeBox(context, s: en, change: change),
              child: const Text('open'),
            ),
          ),
          phone: phone,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
      }

      testWidgets('Save is off until there are six digits, and returns '
          'them', (tester) async {
        await open(tester);
        expect(find.text('Enter your code'), findsOneWidget);
        expect(find.text(en.enterCodeHelp), findsOneWidget);
        expect(button(tester, 'Save').onPressed, isNull);
        await tester.enterText(find.byType(TextField), '65432');
        await tester.pump();
        expect(button(tester, 'Save').onPressed, isNull);
        await tester.enterText(find.byType(TextField), '654321');
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(await result, '654321');
      });

      testWidgets('the digits stand in two groups; only digits get in, and '
          'no more than six', (tester) async {
        await open(tester);
        await tester.enterText(find.byType(TextField), '6543');
        await tester.pump();
        expect(find.text('654 3'), findsOneWidget);
        await tester.enterText(find.byType(TextField), '654 321');
        await tester.pump();
        expect(find.text('654 321'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'ab12cd345678');
        await tester.pump();
        expect(find.text('123 456'), findsOneWidget);
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(await result, '123456');
      });

      testWidgets('Enter on the keyboard saves six digits', (tester) async {
        await open(tester);
        await tester.enterText(find.byType(TextField), '654321');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(await result, '654321');
      });

      testWidgets('leaving it returns nothing', (tester) async {
        await open(tester);
        await tester.enterText(find.byType(TextField), '654321');
        await cancel(tester, phone: phone);
        expect(await result, isNull);
      });

      testWidgets('changing a code: says what follows, and "New code" puts '
          'six digits into the field', (tester) async {
        await open(tester);
        expect(find.text('New code'), findsNothing);
        await cancel(tester, phone: phone);
        await open(tester, change: true);
        expect(find.text('Change device code'), findsOneWidget);
        expect(
          find.text(phone ? en.changeCodeHelp : en.changeCodeHelpDesktop),
          findsOneWidget,
        );
        await tester.tap(find.text('New code'));
        await tester.pump();
        final typed = tester
            .widget<TextField>(find.byType(TextField))
            .controller!
            .text;
        expect(typed, matches(RegExp(r'^\d{3} \d{3}$')));
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(await result, cleanCode(typed));
      });
    });
  }

  group('changeCode', () {
    Future<void> open(WidgetTester tester) async {
      await pump(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => changeCode(context, app),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('Save hands the new code to the app', (tester) async {
      await open(tester);
      expect(find.text('New code'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '654321');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(app.calls, ['setCode 654321']);
    });

    testWidgets('leaving the box changes nothing', (tester) async {
      await open(tester);
      await cancel(tester, phone: true);
      expect(app.calls, isEmpty);
    });
  });

  for (final phone in [true, false]) {
    // A page on a phone, a box on a computer; the same signature and result.
    group('the name box on ${phone ? 'a phone' : 'a computer'}', () {
      late Future<String?> result;

      Future<void> open(WidgetTester tester) async {
        await pump(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  result = showNameBox(context, s: en, name: 'Pixel 8'),
              child: const Text('open'),
            ),
          ),
          phone: phone,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
      }

      /// The button that saves: a page's own button on a phone, the box's
      /// on a computer.
      Finder save() =>
          find.widgetWithText(phone ? TxButton : AppButton, 'Save');

      bool? saveOn(WidgetTester tester) => phone
          ? tester.widget<TxButton>(save()).onPressed != null
          : tester.widget<AppButton>(save()).onPressed != null;

      Future<void> leave(WidgetTester tester) async {
        await tester.tap(phone ? find.byTooltip('Back') : find.text('Cancel'));
        await tester.pumpAndSettle();
      }

      testWidgets('is a ${phone ? 'page' : 'Panel'}', (tester) async {
        await open(tester);
        expect(find.byType(Panel), phone ? findsNothing : findsOneWidget);
        expect(find.byType(AuxPage), phone ? findsOneWidget : findsNothing);
      });

      testWidgets('opens with the name, and Save returns what was typed', (
        tester,
      ) async {
        await open(tester);
        expect(find.text('Device name'), findsOneWidget);
        expect(find.text('Shown on your other devices'), findsOneWidget);
        expect(find.text('Pixel 8'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'My phone');
        await tester.pump();
        await tester.tap(save());
        await tester.pumpAndSettle();
        expect(await result, 'My phone');
      });

      testWidgets('leaving it (the arrow on a phone, Cancel on a computer) '
          'keeps the old name', (tester) async {
        await open(tester);
        await tester.enterText(find.byType(TextField), 'My phone');
        await tester.pump();
        await leave(tester);
        expect(await result, isNull);
        expect(find.byType(TextField), findsNothing);
      });

      testWidgets('a blank name cannot be saved, and no name is longer than '
          'thirty letters', (tester) async {
        await open(tester);
        await tester.enterText(find.byType(TextField), '   ');
        await tester.pump();
        expect(saveOn(tester), isFalse);
        await tester.enterText(find.byType(TextField), 'W' * 40);
        await tester.pump();
        expect(find.text('W' * 30), findsOneWidget);
        await leave(tester);
        expect(await result, isNull);
      });
    });
  }

  // Review focus 3: the computer's name box in the smallest window, with a
  // name of thirty letters.
  for (final lang in Lang.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('the name box in a 420 × 540 window in "${lang.code}", '
          'text ×$scale: nothing runs over and its buttons can be hit', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final s = stringsOf(lang);
        await pump(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showNameBox(context, s: s, name: 'W' * 30),
              child: const Text('open'),
            ),
          ),
          phone: false,
        );
        tester.view.physicalSize = const Size(420, 540);
        await tester.pump();
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (final one in [
          find.byType(TextField),
          find.widgetWithText(AppButton, s.save),
          find.text(s.cancel),
        ]) {
          await tester.ensureVisible(one);
          await tester.pump();
          expect(one.hitTestable(), findsOneWidget, reason: '$one');
        }
        expect(tester.getSize(find.byType(TextField)).width, greaterThan(60));
      });
    }
  }

  for (final phone in [true, false]) {
    final where = phone ? 'phone' : 'computer';

    // Joining: on the first start (Add to my devices) and in the settings
    // (Join other devices).
    group('the join box ($where)', () {
      late FakeJoiner joiner;
      late Future<bool> result;

      Future<void> open(WidgetTester tester, {int leaving = 0}) async {
        joiner = FakeJoiner(app);
        await pump(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  result = showJoinBox(context, app, joiner, leaving: leaving),
              child: const Text('open'),
            ),
          ),
          phone: phone,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
      }

      /// A button of the page (phone) or of the box (computer).
      Finder button(String label) =>
          find.widgetWithText(phone ? TxButton : AppButton, label);

      bool on(WidgetTester tester, String label) => phone
          ? tester.widget<TxButton>(button(label)).onPressed != null
          : tester.widget<AppButton>(button(label)).onPressed != null;

      Future<void> type(WidgetTester tester, [String digits = '418205']) async {
        await tester.enterText(find.byType(TextField), digits);
        await tester.pump();
      }

      /// Leaves it the way its kind is left: the arrow, or Cancel.
      Future<void> leave(WidgetTester tester) async {
        await tester.tap(
          phone
              ? find.byTooltip('Back')
              : find.widgetWithText(AppButton, 'Cancel'),
        );
        await tester.pumpAndSettle();
      }

      testWidgets('is a ${phone ? 'page' : 'Panel'}, named after the button '
          'that led to it', (tester) async {
        await open(tester);
        expect(find.byType(Panel), phone ? findsNothing : findsOneWidget);
        expect(find.byType(AuxPage), phone ? findsOneWidget : findsNothing);
        expect(find.text('Join other devices'), findsOneWidget);
        await leave(tester);
        app.current = Settings(
          id: app.current.id,
          name: app.current.name,
          folder: app.current.folder,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.text('Add to my devices'), findsOneWidget);
        expect(find.text('Join other devices'), findsNothing);
      });

      testWidgets('Join is on only with six digits, which stand in two '
          'groups of three', (tester) async {
        await open(tester);
        expect(find.text('Six-digit code'), findsOneWidget);
        expect(find.text(en.joinText), findsOneWidget);
        expect(on(tester, 'Join'), isFalse);
        await type(tester, '4182');
        expect(find.text('418 2'), findsOneWidget);
        expect(on(tester, 'Join'), isFalse);
        await type(tester, 'ab41820567');
        expect(find.text('418 205'), findsOneWidget);
        expect(on(tester, 'Join'), isTrue);
        // Done on the keyboard joins too.
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(joiner.typed, ['418 205']);
      });

      testWidgets('while it looks it says so, and neither the digits nor '
          'Join can be used; other digits put the answer away', (tester) async {
        await open(tester);
        await type(tester);
        joiner.hold = Completer<void>();
        await tester.tap(button('Join'));
        await tester.pump();
        expect(find.text('Looking for your other device…'), findsOneWidget);
        expect(on(tester, 'Join'), isFalse);
        expect(
          tester.widget<TextField>(find.byType(TextField)).enabled,
          isFalse,
        );
        expect(joiner.running, isTrue);
        joiner.result = JoinResult.noMatch;
        joiner.hold!.complete();
        await tester.pumpAndSettle();
        expect(find.text('Looking for your other device…'), findsNothing);
        expect(find.text(en.joinNoMatch), findsOneWidget);
        expect(on(tester, 'Join'), isTrue);
        await type(tester, '418206');
        expect(find.text(en.joinNoMatch), findsNothing);
      });

      testWidgets('leaving it while it looks (${phone ? 'the arrow' : 'Cancel'}'
          ') stops the search, and nothing comes of it', (tester) async {
        await open(tester);
        await type(tester);
        joiner.hold = Completer<void>();
        await tester.tap(button('Join'));
        await tester.pump();
        await leave(tester);
        expect(joiner.cancels, 1);
        expect(joiner.running, isFalse);
        expect(find.byType(TextField), findsNothing);
        expect(await result, isFalse);
        joiner.hold!.complete();
        await tester.pumpAndSettle();
        expect(app.calls, isEmpty);
      });

      testWidgets('each way it can end has its words; digits that were tried '
          'too often ask for new ones', (tester) async {
        await open(tester);
        await type(tester);
        for (final (end, words) in [
          (JoinResult.noMatch, en.joinNoMatch),
          (JoinResult.nobodyAdding, en.joinNobody),
          (JoinResult.failed, en.joinFailed),
          (JoinResult.newDigits, en.joinNewDigits),
        ]) {
          joiner.result = end;
          await tester.tap(button('Join'));
          await tester.pumpAndSettle();
          expect(find.text(words), findsOneWidget, reason: '$end');
          expect(on(tester, 'Join'), isTrue, reason: '$end');
        }
        expect(
          en.joinNewDigits,
          contains('"Add a device" again for new digits'),
        );
        expect(app.calls, isEmpty);
      });

      testWidgets('a key that could not be kept says that it did not work, '
          'and the digits can be tried again', (tester) async {
        await open(tester);
        await type(tester);
        joiner.error = const FileSystemException('cannot write');
        await tester.tap(button('Join'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(en.joinFailed), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        expect(on(tester, 'Join'), isTrue);
      });

      testWidgets('once added it says so with this device\'s name, and is '
          'left with Done or any other way', (tester) async {
        await open(tester);
        await type(tester);
        await tester.tap(button('Join'));
        await tester.pumpAndSettle();
        expect(find.text("Added: Jordan's MacBook Pro"), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(button('Join'), findsNothing);
        expect(app.calls, ['takeKey']);
        await tester.tap(button('Done'));
        await tester.pumpAndSettle();
        expect(await result, isTrue);

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await type(tester);
        await tester.tap(button('Join'));
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);
        expect(await result, isTrue);
      });

      testWidgets('a device with a key whose last search found 2 of its '
          'devices warns first: Cancel leaves the key as it was, Continue '
          'goes on to the digits', (tester) async {
        final key = app.current.key;
        await open(tester, leaving: 2);
        expect(
          find.text(
            'This device will leave its 2 devices and join the new ones.',
          ),
          findsOneWidget,
        );
        expect(find.text('Join other devices'), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        await tester.tap(button('Cancel'));
        await tester.pumpAndSettle();
        expect(await result, isFalse);
        expect(find.byType(TextField), findsNothing);
        expect(joiner.typed, isEmpty);
        expect(app.calls, isEmpty);
        expect(app.current.key, key);

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.tap(button('Continue'));
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsOneWidget);
        await type(tester);
        await tester.tap(button('Join'));
        await tester.pumpAndSettle();
        await tester.tap(button('Done'));
        await tester.pumpAndSettle();
        expect(await result, isTrue);
        expect(app.calls, ['takeKey']);
      });

      testWidgets('without devices found, or without a key, it warns of '
          'nothing', (tester) async {
        await open(tester);
        expect(find.byType(TextField), findsOneWidget);
        await leave(tester);
        app.current = Settings(
          id: app.current.id,
          name: app.current.name,
          folder: app.current.folder,
        );
        await open(tester, leaving: 2);
        expect(find.byType(TextField), findsOneWidget);
      });
    });
  }
}
