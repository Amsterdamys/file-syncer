import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/settings_parts.dart';
import 'package:screensync/src/sheets.dart';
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

  for (final phone in [true, false]) {
    group('the text box (phone: $phone)', () {
      late Future<String?> result;
      final sendLabel = phone ? 'Send text' : 'Send';

      Future<void> open(WidgetTester tester, {String initial = ''}) async {
        await pump(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => result = showSendText(
                context,
                s: en,
                target: 'MacBook Pro',
                initial: initial,
              ),
              child: const Text('open'),
            ),
          ),
          phone: phone,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
      }

      Finder sendButton() => find.widgetWithText(AppButton, sendLabel);

      testWidgets('says where the text goes; sending is off while it is '
          'blank', (tester) async {
        await open(tester);
        expect(
          find.text(phone ? 'TO MACBOOK PRO' : 'To MacBook Pro'),
          findsOneWidget,
        );
        expect(find.text('Type or paste text…'), findsOneWidget);
        expect(tester.widget<AppButton>(sendButton()).onPressed, isNull);
        await tester.enterText(find.byType(TextField), '  \n ');
        await tester.pump();
        expect(tester.widget<AppButton>(sendButton()).onPressed, isNull);
        await tester.enterText(find.byType(TextField), 'hi');
        await tester.pump();
        expect(tester.widget<AppButton>(sendButton()).onPressed, isNotNull);
      });

      testWidgets('opens with a text that is waiting to be sent again, ready '
          'to send', (tester) async {
        await open(tester, initial: 'Buy milk\nand bread');
        expect(find.text('Buy milk\nand bread'), findsOneWidget);
        await tester.tap(sendButton());
        await tester.pumpAndSettle();
        expect(await result, 'Buy milk\nand bread');
      });

      testWidgets('sending returns the text as typed', (tester) async {
        await open(tester);
        await tester.enterText(find.byType(TextField), 'Buy milk\nand bread');
        await tester.pump();
        await tester.tap(sendButton());
        await tester.pumpAndSettle();
        expect(await result, 'Buy milk\nand bread');
        expect(find.byType(TextField), findsNothing);
      });

      testWidgets('leaving it returns nothing', (tester) async {
        await open(tester);
        await tester.enterText(find.byType(TextField), 'hi');
        await cancel(tester, phone: phone);
        expect(await result, isNull);
      });
    });
  }

  testWidgets('the text box, held sideways with the keyboard up: the text '
      'being typed is on screen and sending is reached by scrolling', (
    tester,
  ) async {
    late Future<String?> result;
    await pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              result = showSendText(context, s: ru, target: 'MacBook Pro'),
          child: const Text('open'),
        ),
      ),
    );
    tester.view.physicalSize = const Size(800, 360);
    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.enterText(find.byType(TextField), 'Купить молоко');
    await tester.pumpAndSettle();
    final field = tester.getRect(find.byType(TextField));
    expect(field.height, greaterThanOrEqualTo(40));
    expect(field.top, greaterThanOrEqualTo(0));
    expect(field.bottom, lessThanOrEqualTo(160));
    expect(find.text('Купить молоко').hitTestable(), findsOneWidget);
    await tester.ensureVisible(find.text('Отправить текст').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Отправить текст').last);
    await tester.pumpAndSettle();
    expect(await result, 'Купить молоко');
    expect(tester.takeException(), isNull);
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

  group('the name box', () {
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
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('opens with the name, and Save returns what was typed', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Device name'), findsOneWidget);
      expect(find.text('Shown on your other devices'), findsOneWidget);
      expect(find.text('Pixel 8'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'My phone');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(await result, 'My phone');
    });

    testWidgets('a blank name cannot be saved, and no name is longer than '
        'thirty letters', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(button(tester, 'Save').onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'W' * 40);
      await tester.pump();
      expect(find.text('W' * 30), findsOneWidget);
      await cancel(tester, phone: true);
      expect(await result, isNull);
    });
  });

  for (final phone in [true, false]) {
    group('CodeSetup (phone: $phone)', () {
      late int done;

      Future<void> open(WidgetTester tester, {Size? size}) async {
        done = 0;
        app.current = app.current.copyWith(codeChosen: false);
        await pump(
          tester,
          LocalizedSetup(app: app, onDone: () => done++),
          phone: phone,
        );
        if (size != null) {
          tester.view.physicalSize = size;
          await tester.pump();
        }
      }

      final next = phone ? 'Continue' : 'Done';

      testWidgets('says what a code is for and offers the two ways', (
        tester,
      ) async {
        await open(tester);
        expect(find.text('Connect your devices'), findsOneWidget);
        expect(find.text(en.codeSetupText), findsOneWidget);
        expect(find.text('Create a new code'), findsOneWidget);
        expect(find.text('I have a code'), findsOneWidget);
        expect(find.byType(phone ? Schematic : PairArt), findsOneWidget);
      });

      testWidgets('"Create a new code" shows the code the device made for '
          'itself, big; it is kept once that was seen', (tester) async {
        await open(tester);
        await tester.tap(find.text('Create a new code'));
        await tester.pumpAndSettle();
        expect(find.text('Your device code'), findsOneWidget);
        expect(
          tester.widget<CodeTicket>(find.byType(CodeTicket)).code,
          '483920',
        );
        expect(
          find.text(phone ? en.codeCreatedText : en.codeCreatedTextDesktop),
          findsOneWidget,
        );
        expect(app.calls, isEmpty);
        expect(done, 0);
        await tester.tap(find.text(next));
        await tester.pumpAndSettle();
        expect(app.calls, ['setCode 483920']);
        expect(app.settings.codeChosen, isTrue);
        expect(done, 1);
      });

      testWidgets('"I have a code" takes the typed one', (tester) async {
        await open(tester);
        await tester.tap(find.text('I have a code'));
        await tester.pumpAndSettle();
        expect(find.text('New code'), findsNothing);
        await tester.enterText(find.byType(TextField), '654321');
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(app.calls, ['setCode 654321']);
        expect(done, 1);
      });

      testWidgets('"I have a code", then out again: nothing is chosen', (
        tester,
      ) async {
        await open(tester);
        await tester.tap(find.text('I have a code'));
        await tester.pumpAndSettle();
        await cancel(tester, phone: phone);
        expect(app.calls, isEmpty);
        expect(app.settings.codeChosen, isFalse);
        expect(done, 0);
      });

      for (final lang in Lang.values) {
        testWidgets('fits a small screen in "${lang.code}"', (tester) async {
          app.current = app.current.copyWith(language: lang.code);
          for (final size
              in phone
                  ? const [Size(320, 480), Size(760, 360)]
                  : const [Size(460, 720)]) {
            await open(tester, size: size);
            expect(tester.takeException(), isNull, reason: '$size');
            await tester.ensureVisible(find.text(stringsOf(lang).createCode));
            await tester.tap(find.text(stringsOf(lang).createCode));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: '$size, created');
            // A fresh screen for the next size.
            await tester.pumpWidget(const SizedBox());
          }
        });
      }
    });
  }

  testWidgets('on the phone, Back from the new code returns to the two ways', (
    tester,
  ) async {
    app.current = app.current.copyWith(codeChosen: false);
    await pump(tester, LocalizedSetup(app: app));
    await tester.tap(find.text('Create a new code'));
    await tester.pumpAndSettle();
    expect(find.byType(CodeTicket), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(CodeTicket), findsNothing);
    expect(find.text('Create a new code'), findsOneWidget);
    expect(app.calls, isEmpty);
  });

  group('NameField', () {
    testWidgets('hands a changed name over on Enter, once', (tester) async {
      final names = <String>[];
      await pump(
        tester,
        NameField(
          name: 'MacBook Pro',
          label: 'Device name',
          onSubmit: names.add,
        ),
        phone: false,
      );
      expect(find.text('MacBook Pro'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Studio');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      expect(names, ['Studio']);
    });

    testWidgets('is only as wide as the name, up to the room there is', (
      tester,
    ) async {
      await pump(
        tester,
        SizedBox(
          width: 200,
          child: Align(
            alignment: Alignment.centerRight,
            child: NameField(
              name: 'Mac',
              label: 'Device name',
              onSubmit: (_) {},
            ),
          ),
        ),
        phone: false,
      );
      expect(tester.getSize(find.byType(NameField)).width, lessThan(120));
      await tester.enterText(find.byType(TextField), 'W' * 30);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(NameField)).width,
        lessThanOrEqualTo(200),
      );
    });
  });
}

/// [CodeSetup] as the app shows it: in the language of [app].
class LocalizedSetup extends StatelessWidget {
  const LocalizedSetup({super.key, required this.app, this.onDone});

  final FakeApp app;
  final void Function()? onDone;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) => CodeSetup(app: app, onDone: onDone),
  );
}
