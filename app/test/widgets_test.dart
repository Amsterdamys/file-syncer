import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/circle_screens.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/joiner.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/settings_parts.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/transfer_parts.dart';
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
        fit.wordsWhole(tester, 'here');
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
        // The first start and the settings name it the same since 2.1.1.
        expect(find.text('Join other devices'), findsOneWidget);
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

      // The phone's field is `.aux input` with `.aux-code-input`
      // (`settings.css:19-20`): 32, weight 650, .12em, figures of one
      // width. The computer's is `.dp-field input` with `.dp-code-input`
      // (`preferences.css:57-59`): 16, .12em, and the weight of
      // `.dp-field`, 560, which the input inherits (`font:inherit`,
      // `preferences.css:11`). Flutter's nearest weight is 600 for both.
      testWidgets('the field is the design\'s: its size, weight and spacing', (
        tester,
      ) async {
        await open(tester);
        final style = tester.widget<TextField>(find.byType(TextField)).style!;
        final size = phone ? 32.0 : 16.0;
        expect(style.fontSize, size);
        expect(style.fontWeight, FontWeight.w600);
        expect(style.letterSpacing, closeTo(size * 0.12, 0.001));
        expect(
          style.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );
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

      testWidgets('leaving it while it looks stops the search at once: a key '
          'that comes while the ${phone ? 'page' : 'box'} goes away is not '
          'taken', (tester) async {
        await open(tester);
        final key = app.current.key;
        await type(tester);
        joiner.hold = Completer<void>();
        await tester.tap(button('Join'));
        await tester.pump();
        // Cancel on a computer, the arrow on a phone; then one frame of
        // the way out, while the box is still there.
        await tester.tap(
          phone
              ? find.byTooltip('Back')
              : find.widgetWithText(AppButton, 'Cancel'),
        );
        await tester.pump();
        // The other device answers now, and hands its key over.
        joiner.result = JoinResult.added;
        joiner.hold!.complete();
        await tester.pumpAndSettle();
        expect(app.calls, isEmpty, reason: 'no key taken');
        expect(app.current.key, key, reason: 'the key it had');
        expect(joiner.cancels, 1);
        expect(await result, isFalse);
      });

      testWidgets('taken down while it looks without being left, it stops the '
          'search all the same', (tester) async {
        await open(tester);
        await type(tester);
        joiner.hold = Completer<void>();
        await tester.tap(button('Join'));
        await tester.pump();
        // Something else takes the place of every screen.
        final navigator = tester.state<NavigatorState>(
          find.byType(Navigator).first,
        );
        unawaited(
          navigator.pushAndRemoveUntil(
            MaterialPageRoute<void>(builder: (_) => const Text('elsewhere')),
            (_) => false,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);
        expect(joiner.cancels, 1);
        joiner.hold!.complete();
        await tester.pumpAndSettle();
        expect(app.calls, isEmpty);
      });

      testWidgets('an error of any kind says it did not work, and the digits '
          'can be tried again', (tester) async {
        await open(tester);
        await type(tester);
        joiner.error = StateError('an error nobody thought of');
        await tester.tap(button('Join'));
        await tester.pumpAndSettle();
        expect(find.text(en.joinFailed), findsOneWidget);
        expect(find.text(en.joinLooking), findsNothing);
        expect(on(tester, 'Join'), isTrue);
        expect(
          tester.widget<TextField>(find.byType(TextField)).enabled,
          isTrue,
        );
        expect(app.calls, isEmpty);
      });

      testWidgets('after digits that did not match, or were tried too often, '
          'the field has the focus again', (tester) async {
        await open(tester);
        bool focused() => tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus;
        for (final end in [JoinResult.noMatch, JoinResult.newDigits]) {
          await type(tester);
          joiner.result = end;
          joiner.hold = Completer<void>();
          await tester.tap(button('Join'));
          await tester.pump();
          // While it looks the field is off, and loses the focus.
          expect(focused(), isFalse, reason: '$end, looking');
          joiner.hold!.complete();
          joiner.hold = null;
          await tester.pumpAndSettle();
          expect(focused(), isTrue, reason: '$end');
        }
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

    group('the adding box ($where)', () {
      Future<void> open(WidgetTester tester) async {
        await pump(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showAddingBox(context, app),
              child: const Text('open'),
            ),
          ),
          phone: phone,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
      }

      Finder button(String label) =>
          find.widgetWithText(phone ? TxButton : AppButton, label);

      testWidgets('the adding box shows the digits, counts down, and says '
          'Added: Pixel 8', (tester) async {
        await open(tester);
        expect(app.calls, ['openAdding']);
        expect(find.byType(phone ? AuxPage : Panel), findsOneWidget);
        expect(find.text('Add a device'), findsOneWidget);
        expect(find.text(en.addingText), findsOneWidget);
        expect(find.text(en.addingAlready), findsOneWidget);
        expect(
          tester.widget<CodeTicket>(find.byType(CodeTicket)).code,
          '418205',
        );
        expect(find.text('418 205'), findsOneWidget);
        expect(find.text('These digits work for 5:00'), findsOneWidget);
        expect(find.text('Waiting for the new device…'), findsOneWidget);
        expect(button('Cancel'), findsOneWidget);
        expect(button('Done'), findsNothing);
        // What to do comes first, the digits under it, then the time.
        expect(
          tester.getBottomLeft(find.text(en.addingText)).dy,
          lessThanOrEqualTo(tester.getTopLeft(find.byType(CodeTicket)).dy),
        );
        expect(
          tester.getTopLeft(find.text('These digits work for 5:00')).dy,
          greaterThanOrEqualTo(
            tester.getBottomLeft(find.byType(CodeTicket)).dy,
          ),
        );

        app.opened!.update(left: const Duration(minutes: 4, seconds: 52));
        await tester.pump();
        expect(find.text('These digits work for 4:52'), findsOneWidget);
        app.opened!.update(left: const Duration(seconds: 9));
        await tester.pump();
        expect(find.text('These digits work for 0:09'), findsOneWidget);

        app.opened!.update(
          state: JoinHostState.added,
          left: Duration.zero,
          addedName: 'Pixel 8',
        );
        await tester.pump();
        expect(find.text('Added: Pixel 8'), findsOneWidget);
        expect(find.byType(CodeTicket), findsNothing);
        expect(find.textContaining('Open for'), findsNothing);
        expect(find.text('Waiting for the new device…'), findsNothing);
        expect(button('Cancel'), findsNothing);
        await tester.tap(button('Done'));
        await tester.pumpAndSettle();
        expect(find.text('Added: Pixel 8'), findsNothing);
        expect(app.calls, ['openAdding', 'closeAdding']);
      });

      testWidgets('three wrong tries and five minutes each say so', (
        tester,
      ) async {
        await open(tester);
        app.opened!.update(
          state: JoinHostState.tooManyTries,
          failures: 3,
          left: Duration.zero,
        );
        await tester.pump();
        expect(find.text(en.addingTooMany), findsOneWidget);
        // The wrong tries may not have been the user's own.
        expect(find.text(en.addingStrangers), findsOneWidget);
        expect(find.byType(CodeTicket), findsNothing);
        expect(button('Cancel'), findsNothing);
        await tester.tap(button('Done'));
        await tester.pumpAndSettle();
        expect(app.calls, ['openAdding', 'closeAdding']);

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        app.opened!.update(state: JoinHostState.expired, left: Duration.zero);
        await tester.pump();
        expect(find.text(en.addingExpired), findsOneWidget);
        expect(find.text(en.addingStrangers), findsNothing);
        expect(find.byType(CodeTicket), findsNothing);
        expect(button('Done'), findsOneWidget);
      });

      testWidgets('Cancel closes adding', (tester) async {
        await open(tester);
        await tester.tap(button('Cancel'));
        await tester.pumpAndSettle();
        expect(app.calls, ['openAdding', 'closeAdding']);
        expect(find.byType(CodeTicket), findsNothing);
      });

      testWidgets('leaving it closes the adding it opened at once; opened '
          'again while the last one goes away, the new one keeps its digits', (
        tester,
      ) async {
        late BuildContext home;
        await pump(
          tester,
          Builder(
            builder: (context) {
              home = context;
              return TextButton(
                onPressed: () => showAddingBox(context, app),
                child: const Text('open'),
              );
            },
          ),
          phone: phone,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        final first = app.opened;
        expect(first, isNotNull);
        await tester.tap(button('Cancel'));
        await tester.pump();
        // Closed when it was left, not once it has gone: its digits take
        // no new device while it fades.
        expect(app.calls, ['openAdding', 'closeAdding']);
        expect(app.opened, isNull);
        // It goes away as it was: with its digits, not as an empty box.
        expect(find.text('418 205'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 40));
        // Add a device again, while the last box is still going away.
        unawaited(showAddingBox(home, app));
        await tester.pumpAndSettle();
        expect(app.calls, ['openAdding', 'closeAdding', 'openAdding']);
        expect(app.opened, isNotNull);
        expect(app.opened, isNot(same(first)));
        expect(find.text('418 205'), findsOneWidget);
        expect(button('Cancel'), findsOneWidget);
      });

      testWidgets('taken down without being left, it closes what it opened '
          'all the same', (tester) async {
        await open(tester);
        final navigator = tester.state<NavigatorState>(
          find.byType(Navigator).first,
        );
        unawaited(
          navigator.pushAndRemoveUntil(
            MaterialPageRoute<void>(builder: (_) => const Text('elsewhere')),
            (_) => false,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(CodeTicket), findsNothing);
        expect(app.calls, ['openAdding', 'closeAdding']);
        expect(app.opened, isNull);
      });

      testWidgets('leaving it any other way closes adding too', (tester) async {
        await open(tester);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(app.calls, ['openAdding', 'closeAdding']);
        expect(find.byType(CodeTicket), findsNothing);
      });
    });

    group('Start over ($where)', () {
      Finder button(String label) =>
          find.widgetWithText(phone ? TxButton : AppButton, label);

      testWidgets('asks first: Cancel keeps the key; Start over makes a new '
          'one', (tester) async {
        final key = app.current.key;
        await pump(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => startOverWithNewKey(context, app),
              child: const Text('open'),
            ),
          ),
          phone: phone,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.byType(phone ? AuxPage : Panel), findsOneWidget);
        expect(find.text('Start over with a new key'), findsOneWidget);
        expect(
          find.text('Every other device will have to be added again.'),
          findsOneWidget,
        );
        // Drawn as what cannot be undone.
        expect(
          phone
              ? tester.widget<TxButton>(button('Start over')).kind
              : tester.widget<AppButton>(button('Start over')).kind,
          phone ? AppButtonKind.stop : AppButtonKind.danger,
        );
        await tester.tap(button('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Start over with a new key'), findsNothing);
        expect(app.calls, isEmpty);
        expect(app.current.key, key);

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.tap(button('Start over'));
        await tester.pumpAndSettle();
        expect(app.calls, ['startOver']);
        expect(app.current.key, isNot(key));
      });
    });
  }
}
