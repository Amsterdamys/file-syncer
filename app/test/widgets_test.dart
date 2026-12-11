import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/settings_parts.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/widgets.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';

FoundDevice device(String id, String name) => FoundDevice(
  peer: Peer(id: id, name: name),
  address: Uri.parse('http://192.168.1.23:8765'),
);

void main() {
  late FakeApp app;
  late FakeSend send;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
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

  group('SendToButton', () {
    testWidgets('shows "Choose a device" without a target', (tester) async {
      await pump(tester, SendToButton(send: send));
      expect(find.text('Choose a device'), findsOneWidget);
      expect(find.text('SEND TO'), findsOneWidget);
      expect(
        tester.widget<TargetPanel>(find.byType(TargetPanel)).chosen,
        false,
      );
    });

    testWidgets('shows the target\'s name, and follows a change', (
      tester,
    ) async {
      app.current = app.current.copyWith(
        target: const SavedDevice(id: 'p1', name: 'Xiaomi 11T Pro'),
      );
      await pump(tester, SendToButton(send: send));
      expect(find.text('Xiaomi 11T Pro'), findsOneWidget);
      await app.setTarget(const SavedDevice(id: 'pc2', name: 'PC'));
      await tester.pump();
      expect(find.text('PC'), findsOneWidget);
    });

    testWidgets('with several chosen it names them all, with commas', (
      tester,
    ) async {
      app.current = app.current.copyWith(
        targets: const [
          SavedDevice(id: 'p1', name: 'Pixel 8'),
          SavedDevice(id: 'pc2', name: 'PC'),
          SavedDevice(id: 't3', name: 'iPad'),
        ],
      );
      await pump(tester, SendToButton(send: send));
      expect(find.text('Pixel 8, PC, iPad'), findsOneWidget);
      expect(tester.widget<TargetPanel>(find.byType(TargetPanel)).chosen, true);
    });

    testWidgets('opening it starts a search and shows the list', (
      tester,
    ) async {
      await pump(tester, SendToButton(send: send));
      await tester.tap(find.byType(SendToButton));
      await tester.pumpAndSettle();
      expect(send.calls, ['search']);
      expect(find.byType(DeviceList), findsOneWidget);
    });

    testWidgets('while a send runs the destination cannot be changed', (
      tester,
    ) async {
      send.busySending = true;
      await pump(tester, SendToButton(send: send));
      await tester.tap(find.byType(SendToButton));
      await tester.pumpAndSettle();
      expect(send.calls, isEmpty);
      expect(find.byType(DeviceList), findsNothing);
    });
  });

  for (final phone in [true, false]) {
    group('DeviceList (phone: $phone)', () {
      Future<void> open(WidgetTester tester) async {
        // At the top, clear of the list: a tap that falls through a
        // closing list must not land on the button and open it again.
        await pump(
          tester,
          Align(
            alignment: Alignment.topCenter,
            child: SendToButton(send: send),
          ),
          phone: phone,
        );
        await tester.tap(find.byType(SendToButton));
        // Not "until it settles": the sign of a search never stops turning.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      testWidgets('shows that it is searching, then the names', (tester) async {
        send.busySearching = true;
        await open(tester);
        expect(find.text('Searching your Wi-Fi…'), findsOneWidget);
        expect(find.text('No devices found'), findsNothing);
        send.set(
          searching: false,
          devices: [device('p1', 'Xiaomi 11T Pro'), device('pc2', 'PC')],
        );
        await tester.pump();
        expect(find.text('Searching your Wi-Fi…'), findsNothing);
        expect(find.widgetWithText(DeviceOption, 'Xiaomi 11T Pro'), findsOne);
        expect(find.widgetWithText(DeviceOption, 'PC'), findsOne);
      });

      testWidgets('a device that answered is listed while the search goes '
          'on', (tester) async {
        send.busySearching = true;
        send.found = [device('p1', 'Xiaomi 11T Pro')];
        await open(tester);
        expect(find.widgetWithText(DeviceOption, 'Xiaomi 11T Pro'), findsOne);
        expect(find.text('Searching your Wi-Fi…'), findsOneWidget);
      });

      testWidgets('two devices of one name are both listed', (tester) async {
        send.found = [device('p1', 'Phone'), device('p2', 'Phone')];
        await open(tester);
        expect(find.widgetWithText(DeviceOption, 'Phone'), findsNWidgets(2));
      });

      testWidgets('an empty search says what to check, and searches again', (
        tester,
      ) async {
        await open(tester);
        expect(find.text('No devices found'), findsOneWidget);
        expect(find.text(en.noDevicesHelp), findsOneWidget);
        send.searchFinds = [device('pc2', 'PC')];
        await tester.tap(find.text('Search again'));
        await tester.pump();
        expect(send.calls, ['search', 'search']);
        expect(find.widgetWithText(DeviceOption, 'PC'), findsOne);
        expect(find.text('Search again'), findsNothing);
      });

      DeviceOption option(WidgetTester tester, String name) =>
          tester.widget<DeviceOption>(find.widgetWithText(DeviceOption, name));

      testWidgets('a tap ticks a device and chooses nothing yet; Done '
          'chooses the ticked ones and closes the list', (tester) async {
        send.found = [device('p1', 'Xiaomi 11T Pro'), device('pc2', 'PC')];
        await open(tester);
        expect(find.text('Choose devices'), findsOneWidget);
        await tester.tap(find.widgetWithText(DeviceOption, 'PC'));
        await tester.pump();
        expect(option(tester, 'PC').chosen, isTrue);
        expect(option(tester, 'Xiaomi 11T Pro').chosen, isFalse);
        expect(send.calls, ['search']);
        await tester.tap(find.widgetWithText(DeviceOption, 'Xiaomi 11T Pro'));
        await tester.pump();
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(send.calls, ['search', 'chooseDevices p1 pc2']);
        expect(find.byType(DeviceList), findsNothing);
        expect(
          find.text('Xiaomi 11T Pro, PC'),
          findsOneWidget,
          reason: 'now on the button',
        );
      });

      testWidgets('a second tap on Done while the choice is being saved '
          'leaves the screen underneath alone', (tester) async {
        send.found = [device('p1', 'Xiaomi 11T Pro'), device('pc2', 'PC')];
        send.chooseHold = Completer<void>();
        await open(tester);
        await tester.tap(find.widgetWithText(DeviceOption, 'PC'));
        await tester.pump();
        await tester.tap(find.text('Done'));
        await tester.pump();
        await tester.tap(find.text('Done'), warnIfMissed: false);
        await tester.pump();
        send.chooseHold!.complete();
        await tester.pumpAndSettle();
        expect(find.byType(SendToButton), findsOneWidget);
        expect(send.calls.where((c) => c.startsWith('choose')), [
          'chooseDevices pc2',
        ]);
        expect(find.byType(DeviceList), findsNothing);
      });

      testWidgets('the chosen devices are ticked, and a screen reader '
          'hears it', (tester) async {
        final handle = tester.ensureSemantics();
        app.current = app.current.copyWith(
          target: const SavedDevice(id: 'pc2', name: 'PC'),
        );
        send.found = [device('p1', 'Xiaomi 11T Pro'), device('pc2', 'PC')];
        await open(tester);
        final chosen = find.widgetWithText(DeviceOption, 'PC');
        final other = find.widgetWithText(DeviceOption, 'Xiaomi 11T Pro');
        expect(tester.widget<DeviceOption>(chosen).chosen, isTrue);
        expect(tester.widget<DeviceOption>(other).chosen, isFalse);
        Iterable<Symbol> signs(Finder row) => tester
            .widgetList<SymbolIcon>(
              find.descendant(of: row, matching: find.byType(SymbolIcon)),
            )
            .map((icon) => icon.symbol);
        expect(signs(chosen), contains(Symbol.check));
        expect(signs(other), isNot(contains(Symbol.check)));
        expect(
          tester.getSemantics(chosen),
          matchesSemantics(
            label: 'PC',
            isButton: true,
            hasCheckedState: true,
            isChecked: true,
            hasTapAction: true,
            isFocusable: true,
            hasFocusAction: true,
          ),
        );
        expect(
          tester.getSemantics(other),
          matchesSemantics(
            label: 'Xiaomi 11T Pro',
            isButton: true,
            hasCheckedState: true,
            hasTapAction: true,
            isFocusable: true,
            hasFocusAction: true,
          ),
        );
        handle.dispose();
      });

      testWidgets('a tap on a ticked device unticks it; with none ticked, '
          'Done leaves no device chosen', (tester) async {
        app.current = app.current.copyWith(
          target: const SavedDevice(id: 'pc2', name: 'PC'),
        );
        send.found = [device('p1', 'Xiaomi 11T Pro'), device('pc2', 'PC')];
        await open(tester);
        await tester.tap(find.widgetWithText(DeviceOption, 'PC'));
        await tester.pump();
        expect(option(tester, 'PC').chosen, isFalse);
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(send.calls, ['search', 'chooseDevices']);
        expect(find.text('Choose a device'), findsOneWidget);
      });

      testWidgets('Select all ticks every device that is listed', (
        tester,
      ) async {
        send.found = [
          device('p1', 'Xiaomi 11T Pro'),
          device('pc2', 'PC'),
          device('t3', 'iPad'),
        ];
        await open(tester);
        await tester.tap(find.text('Select all'));
        await tester.pump();
        for (final name in ['Xiaomi 11T Pro', 'PC', 'iPad']) {
          expect(option(tester, name).chosen, isTrue, reason: name);
        }
        expect(send.calls, ['search']);
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(send.calls.last, 'chooseDevices p1 pc2 t3');
      });

      testWidgets('a device ticked here stays listed when the search no '
          'longer finds it, says so, and Done chooses it', (tester) async {
        send.found = [device('p1', 'Xiaomi 11T Pro'), device('t3', 'iPad')];
        await open(tester);
        await tester.tap(find.widgetWithText(DeviceOption, 'iPad'));
        await tester.pump();
        // The search that runs while the list is open ends without it.
        send.set(devices: [device('p1', 'Xiaomi 11T Pro')]);
        await tester.pump();
        final away = find.widgetWithText(DeviceOption, 'iPad');
        expect(option(tester, 'iPad').chosen, isTrue);
        expect(
          find.descendant(of: away, matching: find.text('not found')),
          findsOneWidget,
        );
        // Unticked, it stays, so that it can be ticked again.
        await tester.tap(away);
        await tester.pump();
        expect(option(tester, 'iPad').chosen, isFalse);
        await tester.tap(away);
        await tester.pump();
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(send.calls.last, 'chooseDevices t3');
        expect([for (final t in app.current.targets) t.id], ['t3']);
      });

      testWidgets('a device that shows up after Select all is not ticked by '
          'itself', (tester) async {
        send.found = [device('p1', 'Xiaomi 11T Pro'), device('pc2', 'PC')];
        await open(tester);
        await tester.tap(find.text('Select all'));
        await tester.pump();
        send.set(
          devices: [
            device('p1', 'Xiaomi 11T Pro'),
            device('pc2', 'PC'),
            device('t3', 'iPad'),
          ],
        );
        await tester.pump();
        expect(option(tester, 'iPad').chosen, isFalse);
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(send.calls.last, 'chooseDevices p1 pc2');
      });

      testWidgets('leaving the list without Done leaves the choice as it '
          'was', (tester) async {
        app.current = app.current.copyWith(
          target: const SavedDevice(id: 'pc2', name: 'PC'),
        );
        send.found = [device('p1', 'Xiaomi 11T Pro'), device('pc2', 'PC')];
        await open(tester);
        await tester.tap(find.widgetWithText(DeviceOption, 'Xiaomi 11T Pro'));
        await tester.pump();
        // Android's back button, a swipe, the cross: the list is popped.
        tester.state<NavigatorState>(find.byType(Navigator).last).pop();
        await tester.pumpAndSettle();
        expect(find.byType(DeviceList), findsNothing);
        expect(send.calls.where((c) => c.startsWith('choose')), isEmpty);
        expect([for (final t in app.current.targets) t.id], ['pc2']);
        expect(find.text('PC'), findsOneWidget, reason: 'still on the button');
      });

      testWidgets('a chosen device that was not found is listed, ticked, '
          'and says so; it can be unticked', (tester) async {
        final handle = tester.ensureSemantics();
        app.current = app.current.copyWith(
          targets: const [
            SavedDevice(id: 'pc2', name: 'PC'),
            SavedDevice(id: 't3', name: 'iPad'),
          ],
        );
        send.found = [device('pc2', 'PC')];
        await open(tester);
        final away = find.widgetWithText(DeviceOption, 'iPad');
        expect(option(tester, 'iPad').chosen, isTrue);
        expect(
          find.descendant(of: away, matching: find.text('not found')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.widgetWithText(DeviceOption, 'PC'),
            matching: find.text('not found'),
          ),
          findsNothing,
        );
        expect(tester.getSemantics(away).label, 'iPad, not found');
        await tester.tap(away);
        await tester.pump();
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(send.calls.last, 'chooseDevices pc2');
        handle.dispose();
      });

      testWidgets('a device that is chosen by itself while the list is '
          'open is shown ticked', (tester) async {
        send.busySearching = true;
        await open(tester);
        send.found = [device('pc2', 'PC')];
        await app.setTarget(const SavedDevice(id: 'pc2', name: 'PC'));
        send.set(searching: false);
        await tester.pump();
        expect(option(tester, 'PC').chosen, isTrue);
      });

      testWidgets('with one device listed there is nothing to select '
          'all of', (tester) async {
        send.found = [device('pc2', 'PC')];
        await open(tester);
        expect(find.text('Select all'), findsNothing);
        expect(find.text('Done'), findsOneWidget);
      });

      testWidgets('leaving the list chooses nothing, whatever was '
          'ticked', (tester) async {
        send.found = [device('p1', 'Xiaomi 11T Pro')];
        await open(tester);
        await tester.tap(find.widgetWithText(DeviceOption, 'Xiaomi 11T Pro'));
        await tester.pump();
        await cancel(tester, phone: phone);
        expect(send.calls, ['search']);
        expect(find.byType(DeviceList), findsNothing);
      });

      testWidgets('a name of thirty wide letters fits', (tester) async {
        send.found = [device('p1', 'W' * 30)];
        await open(tester);
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('on a computer the list says whose devices it shows', (
    tester,
  ) async {
    send.found = [device('p1', 'Pixel 8')];
    await pump(tester, SendToButton(send: send), phone: false);
    await tester.tap(find.byType(SendToButton));
    await tester.pumpAndSettle();
    expect(find.text(en.deviceHint), findsOneWidget);
  });

  testWidgets('on a computer the devices stand 15 apart, the buttons 19 '
      'under the last, and the hint right under the title', (tester) async {
    send.found = [device('p1', 'Pixel 8'), device('p2', 'Pixel 7a')];
    await pump(tester, SendToButton(send: send), phone: false);
    await tester.tap(find.byType(SendToButton));
    await tester.pumpAndSettle();
    final options = find.byType(DeviceOption);
    final first = tester.getRect(options.at(0));
    final second = tester.getRect(options.at(1));
    expect(second.top - first.bottom, 15);
    expect(
      tester.getRect(find.widgetWithText(TextButton, 'Cancel')).top -
          second.bottom,
      19,
    );
    expect(first.top - tester.getRect(find.text(en.deviceHint)).bottom, 15);
    // The hint's line begins where the title's row ends: with the title
    // on one line that is 6.5 under its words, on two lines right under
    // them.
    final title = tester.getRect(find.text('Choose devices'));
    final hint = tester.getRect(find.text(en.deviceHint));
    expect(hint.top - title.bottom, inInclusiveRange(0, 6.5));
  });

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
