import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/art.dart';
import 'package:screensync/src/compose_page.dart';
import 'package:screensync/src/desk_home.dart';
import 'package:screensync/src/desk_settings.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/home_screen.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/phone_settings.dart';
import 'package:screensync/src/prefs_parts.dart';
import 'package:screensync/src/recipients.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/settings_page.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/widgets.dart';
import 'package:screensync/src/window.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'tls_helpers.dart';

/// The look of the app: the system's, Light or Dark (the design "V03 Soft
/// Colors", `FEATURES.md`, general-settings): the choice in Settings →
/// App, the button of the top bar, and that a change leaves everything on
/// screen where it was.
void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakeSend send;
  late FakeJoiner joiner;

  const phoneSize = Size(396, 840);
  const deskSizes = [Size(420, 540), Size(810, 620), Size(1190, 735)];
  final button = find.byKey(const ValueKey('bar-appearance'));

  DeviceChoice row(String id, String name, {bool chosen = false}) =>
      DeviceChoice(
        SavedDevice(id: id, name: name),
        found: true,
        chosen: chosen,
      );

  setUp(() {
    app = FakeApp()
      ..current = Settings(
        id: 'p1',
        name: 'Pixel 8',
        folder: '/storage/emulated/0/Download/File Syncer',
        targets: const [SavedDevice(id: 'mac1', name: 'MacBook Pro')],
        key: testKey.encode(),
        language: 'en',
      );
    app.fakeShell.sendsMedia = true;
    send = FakeSend(app);
    joiner = FakeJoiner(app);
    send.rows = [
      row('mac1', 'MacBook Pro', chosen: true),
      row('ipad', 'iPad'),
      row('win', 'Windows laptop'),
    ];
  });

  void system(WidgetTester tester, Brightness brightness) {
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  }

  void sized(WidgetTester tester, Size size, {double textScale = 1}) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  Future<void> pumpPhone(
    WidgetTester tester, {
    Size size = phoneSize,
    double textScale = 1,
    Widget? home,
  }) async {
    sized(tester, size, textScale: textScale);
    await tester.pumpWidget(
      LocalizedApp(
        app: app,
        phone: true,
        home:
            home ??
            HomeScreen(
              app: app,
              send: send,
              joiner: joiner,
              hasAccess: () async => true,
              askAccess: () async {},
            ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpDesk(
    WidgetTester tester, {
    Size size = const Size(810, 620),
    double textScale = 1,
  }) async {
    sized(tester, size, textScale: textScale);
    await tester.pumpWidget(
      LocalizedApp(
        app: app,
        phone: false,
        home: DesktopWindow(
          app: app,
          send: send,
          joiner: joiner,
          home: '/Users/me',
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The look what is on screen has.
  Brightness shown(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(Scaffold).first)).brightness;

  Symbol signOf(WidgetTester tester) => tester
      .widget<SymbolIcon>(
        find.descendant(of: button, matching: find.byType(SymbolIcon)),
      )
      .symbol;

  Finder tile(Appearance look) =>
      find.byKey(ValueKey('appearance-${look.name}'));

  /// Whether the tile of [look] has the tick.
  bool ticked(Appearance look) => find
      .descendant(
        of: tile(look),
        matching: find.byKey(const ValueKey('appearance-tick')),
      )
      .evaluate()
      .isNotEmpty;

  group('the choice', () {
    testWidgets('System follows the system at once, each way; Light and '
        'Dark hold through its changes; System again follows at once', (
      tester,
    ) async {
      system(tester, Brightness.light);
      await pumpPhone(tester);
      expect(app.settings.appearance, Appearance.system);
      expect(shown(tester), Brightness.light);
      expect(
        Palette.of(tester.element(find.byType(Scaffold).first)).paper,
        Palette.light.paper,
      );

      system(tester, Brightness.dark);
      await tester.pumpAndSettle();
      expect(shown(tester), Brightness.dark);
      expect(
        Palette.of(tester.element(find.byType(Scaffold).first)).paper,
        Palette.dark.paper,
      );
      system(tester, Brightness.light);
      await tester.pumpAndSettle();
      expect(shown(tester), Brightness.light);

      await app.setAppearance(Appearance.dark);
      await tester.pumpAndSettle();
      expect(shown(tester), Brightness.dark);
      for (final change in [Brightness.dark, Brightness.light]) {
        system(tester, change);
        await tester.pumpAndSettle();
        expect(shown(tester), Brightness.dark, reason: 'Dark, system $change');
      }

      await app.setAppearance(Appearance.light);
      await tester.pumpAndSettle();
      for (final change in [
        Brightness.dark,
        Brightness.light,
        Brightness.dark,
      ]) {
        system(tester, change);
        await tester.pumpAndSettle();
        expect(shown(tester), Brightness.light, reason: 'Light, $change');
      }

      // The system is dark now.
      await app.setAppearance(Appearance.system);
      await tester.pumpAndSettle();
      expect(shown(tester), Brightness.dark);
    });

    testWidgets('a stored choice is the look from the first frame, '
        'whatever the system has', (tester) async {
      system(tester, Brightness.light);
      app.current = app.current.copyWith(appearance: Appearance.dark);
      await pumpPhone(tester);
      expect(shown(tester), Brightness.dark);
    });

    test('each choice has Flutter\'s name for it', () {
      expect(themeModeOf(Appearance.system), ThemeMode.system);
      expect(themeModeOf(Appearance.light), ThemeMode.light);
      expect(themeModeOf(Appearance.dark), ThemeMode.dark);
    });

    testWidgets('the system\'s bars follow the chosen look, not the '
        'system\'s', (tester) async {
      system(tester, Brightness.light);
      app.current = app.current.copyWith(appearance: Appearance.dark);
      await pumpPhone(tester);
      var style = SystemChrome.latestStyle!;
      expect(style.statusBarIconBrightness, Brightness.light);
      expect(style.statusBarBrightness, Brightness.dark);
      expect(style.systemNavigationBarIconBrightness, Brightness.light);
      expect(style.systemNavigationBarColor, Palette.dark.paper);

      system(tester, Brightness.dark);
      await app.setAppearance(Appearance.light);
      await tester.pumpAndSettle();
      style = SystemChrome.latestStyle!;
      expect(style.statusBarIconBrightness, Brightness.dark);
      expect(style.statusBarBrightness, Brightness.light);
      expect(style.systemNavigationBarColor, Palette.light.paper);
    });
  });

  group('the button of the top bar', () {
    testWidgets('on a phone it stands before Activity: a moon that sets Dark, '
        'then a sun that sets Light; each is a choice that stays', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      system(tester, Brightness.light);
      await pumpPhone(tester);
      expect(button, findsOneWidget);
      final help = find.byTooltip(en.activity);
      final gear = find.byTooltip(en.settings);
      expect(tester.getRect(button).right, lessThan(tester.getRect(help).left));
      expect(tester.getRect(help).right, lessThan(tester.getRect(gear).left));
      // Drawn 44 square, as its neighbours, and 8 from the next one; a
      // finger has 48 by 48 of it.
      expect(tester.getSize(button), const Size(48, 48));
      Rect drawn(Finder of) => tester.getRect(
        find.descendant(of: of, matching: find.bySubtype<ButtonStyleButton>()),
      );
      expect(drawn(button).size, const Size(44, 44));
      expect(tester.getRect(help).left - drawn(button).right, 8);

      expect(signOf(tester), Symbol.moon);
      expect(find.byTooltip('Switch to dark mode'), findsOneWidget);
      expect(
        tester.getSemantics(find.byTooltip('Switch to dark mode')),
        matchesSemantics(
          tooltip: 'Switch to dark mode',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(app.calls, ['setAppearance dark']);
      expect(app.settings.appearance, Appearance.dark);
      expect(shown(tester), Brightness.dark);

      expect(signOf(tester), Symbol.sun);
      expect(find.byTooltip('Switch to light mode'), findsOneWidget);
      expect(find.byTooltip('Switch to dark mode'), findsNothing);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(app.calls.last, 'setAppearance light');
      expect(app.settings.appearance, Appearance.light);
      expect(shown(tester), Brightness.light);
      expect(signOf(tester), Symbol.moon);
      handle.dispose();
    });

    testWidgets('from System on a dark system it is a sun, and a tap sets '
        'Light, which then stays when the system changes', (tester) async {
      system(tester, Brightness.dark);
      await pumpPhone(tester);
      expect(shown(tester), Brightness.dark);
      expect(signOf(tester), Symbol.sun);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(app.settings.appearance, Appearance.light);
      expect(shown(tester), Brightness.light);
      system(tester, Brightness.light);
      await tester.pumpAndSettle();
      system(tester, Brightness.dark);
      await tester.pumpAndSettle();
      expect(shown(tester), Brightness.light);
    });

    for (final lang in Lang.values) {
      testWidgets('it says what a tap does in ${lang.code}', (tester) async {
        system(tester, Brightness.light);
        app.current = app.current.copyWith(language: lang.code);
        final s = stringsOf(lang);
        await pumpPhone(tester);
        expect(find.byTooltip(s.switchToDark), findsOneWidget);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.byTooltip(s.switchToLight), findsOneWidget);
        expect(s.switchToDark, isNot(s.switchToLight));
      });
    }

    testWidgets('a page over home covers it: the settings\' bar has none', (
      tester,
    ) async {
      await pumpPhone(tester);
      await tester.tap(find.byTooltip(en.settings));
      await tester.pumpAndSettle();
      expect(find.byType(PhoneSettings), findsOneWidget);
      expect(button.hitTestable(), findsNothing);
    });

    for (final size in deskSizes) {
      testWidgets('in a computer\'s window ${size.width.toInt()} wide it '
          'stands before Activity and Settings, and a click sets the look', (
        tester,
      ) async {
        system(tester, Brightness.light);
        await pumpDesk(tester, size: size);
        expect(
          find.descendant(of: find.byType(DeskBar), matching: button),
          findsOneWidget,
        );
        final help = find.byKey(const ValueKey('bar-activity'));
        final gear = find.byKey(const ValueKey('bar-settings'));
        expect(
          tester.getRect(button).right,
          lessThan(tester.getRect(help).left),
        );
        expect(tester.getRect(help).right, lessThan(tester.getRect(gear).left));
        // A small window has the gear alone, the others its word too.
        expect(
          find.descendant(of: gear, matching: find.text('Settings')),
          size.width < kDeskWide ? findsNothing : findsOneWidget,
        );
        expect(signOf(tester), Symbol.moon);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(app.settings.appearance, Appearance.dark);
        expect(shown(tester), Brightness.dark);
        expect(signOf(tester), Symbol.sun);
        expect(tester.takeException(), isNull);
        // Over Settings the bar has the way back alone.
        await tester.tap(gear);
        await tester.pumpAndSettle();
        expect(find.byType(DeskSettings), findsOneWidget);
        expect(button, findsNothing);
      });
    }
  });

  group('a change of the look leaves everything where it was', () {
    testWidgets('on a phone: the ticked device, the place the list of '
        'devices was scrolled to, and home itself', (tester) async {
      system(tester, Brightness.light);
      send.rows = [
        for (var i = 0; i < 12; i++)
          row('d$i', i == 1 ? 'MacBook Pro' : 'Device $i', chosen: i == 1),
      ];
      await pumpPhone(tester);
      final list = find
          .descendant(
            of: find.byType(RecipientList),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.drag(list, const Offset(0, -90));
      await tester.pumpAndSettle();
      final at = tester.state<ScrollableState>(list).position.pixels;
      expect(at, greaterThan(0));
      final home = tester.state(find.byType(HomeScreen));
      final recipients = tester.state(find.byType(RecipientList));
      int chosen() => tester
          .widgetList<RecipientTile>(find.byType(RecipientTile))
          .where((tile) => tile.choice.chosen)
          .length;
      final before = chosen();

      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(shown(tester), Brightness.dark);
      expect(tester.state(find.byType(HomeScreen)), same(home));
      expect(tester.state(find.byType(RecipientList)), same(recipients));
      expect(tester.state<ScrollableState>(list).position.pixels, at);
      expect(chosen(), before);
      expect(send.calls.where((call) => call.startsWith('toggle')), isEmpty);
    });

    testWidgets('a draft that is being typed: its words, its caret and the '
        'keyboard stay, when the system changes under System and when a '
        'look is set', (tester) async {
      system(tester, Brightness.light);
      await pumpPhone(tester);
      await tester.tap(find.text(en.sendTextButton));
      await tester.pumpAndSettle();
      expect(find.byType(ComposePage), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'A draft to keep');
      await tester.pump();
      final page = tester.state(find.byType(ComposePage));
      final focus = FocusManager.instance.primaryFocus;
      expect(focus, isNotNull);
      TextEditingValue value() =>
          tester.widget<TextField>(find.byType(TextField)).controller!.value;
      final typed = value();

      system(tester, Brightness.dark);
      await tester.pumpAndSettle();
      expect(shown(tester), Brightness.dark);
      expect(find.byType(ComposePage), findsOneWidget);
      expect(tester.state(find.byType(ComposePage)), same(page));
      expect(value(), typed);
      expect(FocusManager.instance.primaryFocus, same(focus));

      await app.setAppearance(Appearance.light);
      await tester.pumpAndSettle();
      expect(shown(tester), Brightness.light);
      expect(tester.state(find.byType(ComposePage)), same(page));
      expect(value().text, 'A draft to keep');
      expect(value().selection, typed.selection);
      expect(FocusManager.instance.primaryFocus, same(focus));
    });

    testWidgets('in a computer\'s Settings: the section, the place it was '
        'scrolled to, and a send that is under way', (tester) async {
      system(tester, Brightness.light);
      await pumpDesk(tester, size: const Size(420, 540));
      await tester.tap(find.byKey(const ValueKey('bar-settings')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('segment-SettingsTab.app')));
      await tester.pumpAndSettle();
      final scroller = find
          .descendant(
            of: find.byType(SettingsBody),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.drag(scroller, const Offset(0, -40));
      await tester.pumpAndSettle();
      final at = tester.state<ScrollableState>(scroller).position.pixels;
      expect(at, greaterThan(0));
      final settings = tester.state(find.byType(SettingsBody));
      send.busySending = true;
      send.set();
      await tester.pump();

      await tester.ensureVisible(tile(Appearance.dark));
      await tester.pumpAndSettle();
      final scrolled = tester.state<ScrollableState>(scroller).position.pixels;
      await tester.tap(tile(Appearance.dark));
      await tester.pumpAndSettle();
      expect(app.settings.appearance, Appearance.dark);
      expect(shown(tester), Brightness.dark);
      expect(tester.state(find.byType(SettingsBody)), same(settings));
      expect(
        tester
            .widget<Segmented<SettingsTab>>(
              find.byKey(const ValueKey('settings-tabs')),
            )
            .value,
        SettingsTab.app,
      );
      expect(tester.state<ScrollableState>(scroller).position.pixels, scrolled);
      expect(send.running, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('Appearance in Settings → App', () {
    Future<void> openApp(WidgetTester tester, {bool phone = true}) async {
      if (phone) {
        await tester.tap(find.byTooltip(app.strings.settings));
      } else {
        await tester.tap(find.byKey(const ValueKey('bar-settings')));
      }
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('segment-SettingsTab.app')));
      await tester.pumpAndSettle();
    }

    testWidgets('App starts with it: System, Light and Dark side by side, '
        'System ticked on a new device though it looks as Light does; a tap '
        'sets a look at once, moves the tick and says what it does', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      system(tester, Brightness.light);
      await pumpPhone(tester);
      await openApp(tester);
      // The first heading of the section, over the three tiles, over the
      // rest.
      final heading = find.text('Appearance');
      expect(heading, findsOneWidget);
      expect(
        tester.getSemantics(heading),
        matchesSemantics(label: 'Appearance', isHeader: true),
      );
      expect(
        tester.getRect(heading).bottom,
        lessThan(tester.getRect(tile(Appearance.system)).top),
      );
      expect(
        tester.getRect(tile(Appearance.system)).bottom,
        lessThan(tester.getRect(find.text(en.preferences)).top),
      );
      final boxes = [
        for (final look in Appearance.values) tester.getRect(tile(look)),
      ];
      expect(boxes[1].top, boxes[0].top);
      expect(boxes[2].top, boxes[0].top);
      expect(boxes[1].left, greaterThan(boxes[0].right));
      expect(boxes[2].left, greaterThan(boxes[1].right));
      expect(boxes[1].size, boxes[0].size);
      expect(boxes[2].size, boxes[0].size);
      for (final (look, words, sign) in [
        (Appearance.system, 'System', Symbol.contrast),
        (Appearance.light, 'Light', Symbol.sun),
        (Appearance.dark, 'Dark', Symbol.moon),
      ]) {
        expect(
          find.descendant(of: tile(look), matching: find.text(words)),
          findsOneWidget,
        );
        expect(
          tester
              .widget<SymbolIcon>(
                find
                    .descendant(
                      of: tile(look),
                      matching: find.byType(SymbolIcon),
                    )
                    .first,
              )
              .symbol,
          sign,
        );
      }

      // System and Light look the same here; the tick says which it is.
      expect(shown(tester), Brightness.light);
      expect(ticked(Appearance.system), isTrue);
      expect(ticked(Appearance.light), isFalse);
      expect(ticked(Appearance.dark), isFalse);
      expect(
        find.text('Matches this device’s light or dark mode.'),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(tile(Appearance.system)),
        matchesSemantics(
          label: 'System',
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );

      await tester.tap(tile(Appearance.light));
      await tester.pumpAndSettle();
      expect(app.calls.last, 'setAppearance light');
      expect(shown(tester), Brightness.light);
      expect(ticked(Appearance.system), isFalse);
      expect(ticked(Appearance.light), isTrue);
      expect(
        find.text('Always use light mode on this device.'),
        findsOneWidget,
      );

      await tester.tap(tile(Appearance.dark));
      await tester.pumpAndSettle();
      expect(app.calls.last, 'setAppearance dark');
      expect(shown(tester), Brightness.dark);
      expect(ticked(Appearance.dark), isTrue);
      expect(ticked(Appearance.light), isFalse);
      expect(find.text('Always use dark mode on this device.'), findsOneWidget);

      // System follows the system again, at once: it is light.
      await tester.tap(tile(Appearance.system));
      await tester.pumpAndSettle();
      expect(app.settings.appearance, Appearance.system);
      expect(shown(tester), Brightness.light);
      expect(ticked(Appearance.system), isTrue);
      handle.dispose();
    });

    testWidgets('what the bar\'s button set is ticked there', (tester) async {
      system(tester, Brightness.light);
      await pumpPhone(tester);
      await tester.tap(button);
      await tester.pumpAndSettle();
      await openApp(tester);
      expect(ticked(Appearance.dark), isTrue);
      expect(ticked(Appearance.system), isFalse);
    });

    testWidgets('the chosen tile has the design\'s fill and border in each '
        'look; the others are cards', (tester) async {
      for (final brightness in Brightness.values) {
        system(tester, brightness);
        await pumpPhone(tester);
        await openApp(tester);
        final p = brightness == Brightness.dark ? Palette.dark : Palette.light;
        SoftPainter painter(Appearance look) =>
            tester
                    .widget<CustomPaint>(
                      find
                          .descendant(
                            of: tile(look),
                            matching: find.byWidgetPredicate(
                              (w) =>
                                  w is CustomPaint && w.painter is SoftPainter,
                            ),
                          )
                          .first,
                    )
                    .painter!
                as SoftPainter;
        expect(painter(Appearance.system).fill, p.chosen);
        expect(painter(Appearance.system).border, p.selection);
        expect(painter(Appearance.system).borderWidth, 2);
        expect(painter(Appearance.light).fill, everyElement(p.surface));
        expect(painter(Appearance.light).border, p.line);
        final tick = tester.widget<Container>(
          find.byKey(const ValueKey('appearance-tick')),
        );
        expect((tick.decoration! as BoxDecoration).color, p.selection);
        // A new app for the other look.
        await tester.pumpWidget(const SizedBox());
      }
    });

    for (final lang in Lang.values) {
      testWidgets('its words in ${lang.code}', (tester) async {
        app.current = app.current.copyWith(language: lang.code);
        final s = stringsOf(lang);
        await pumpPhone(tester);
        await openApp(tester);
        for (final words in [
          s.appearance,
          s.appearanceSystem,
          s.appearanceLight,
          s.appearanceDark,
          s.appearanceSystemNote,
        ]) {
          expect(find.text(words), findsOneWidget, reason: words);
        }
        await tester.tap(tile(Appearance.dark));
        await tester.pumpAndSettle();
        expect(find.text(s.appearanceDarkNote), findsOneWidget);
        await tester.tap(tile(Appearance.light));
        await tester.pumpAndSettle();
        expect(find.text(s.appearanceLightNote), findsOneWidget);
        expect({
          s.appearanceSystem,
          s.appearanceLight,
          s.appearanceDark,
        }, hasLength(3));
      });
    }

    testWidgets('where a name would be cut in two the three stand one '
        'under the other, the sign before the name', (tester) async {
      var set = Appearance.system;
      tester.view.physicalSize = const Size(260, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light),
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: StatefulBuilder(
                builder: (context, setState) => AppearanceChoice(
                  s: ru,
                  value: set,
                  onChanged: (look) => setState(() => set = look),
                ),
              ),
            ),
          ),
        ),
      );
      final boxes = [
        for (final look in Appearance.values) tester.getRect(tile(look)),
      ];
      expect(boxes[1].top, greaterThan(boxes[0].bottom));
      expect(boxes[2].top, greaterThan(boxes[1].bottom));
      expect(boxes[1].width, boxes[0].width);
      await tester.tap(tile(Appearance.dark));
      await tester.pump();
      expect(set, Appearance.dark);
      expect(ticked(Appearance.dark), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the keyboard reaches each look, and Enter sets it', (
      tester,
    ) async {
      final set = <Appearance>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light),
          home: Scaffold(
            body: AppearanceChoice(
              s: en,
              value: Appearance.system,
              onChanged: set.add,
            ),
          ),
        ),
      );
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
      }
      expect(set, Appearance.values);
    });
  });

  group('everything fits', () {
    for (final lang in Lang.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('a phone of 396 × 840 in ${lang.code} at text ×$scale: '
            'home with its three buttons and four cards, and Settings → App '
            'with Appearance, in both looks', (tester) async {
          app.current = app.current.copyWith(language: lang.code);
          final s = stringsOf(lang);
          await pumpPhone(tester, textScale: scale);
          expect(tester.takeException(), isNull);
          for (final look in [Appearance.light, Appearance.dark]) {
            await app.setAppearance(look);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: 'home, $look');
            fit.wordsWhole(
              tester,
              'home ${lang.code} ×$scale',
              names: [for (final row in send.rows) row.device.name],
            );
            await fit.reachable(tester, button, phoneSize, 'look');
            await fit.reachable(
              tester,
              find.byTooltip(s.activity),
              phoneSize,
              'activity',
            );
            await fit.reachable(
              tester,
              find.byTooltip(s.settings),
              phoneSize,
              'settings',
            );
            for (final label in [
              s.sendFiles,
              s.sendTextButton,
              s.sendMedia,
              s.sendFolder,
            ]) {
              fit.whole(tester, find.text(label), label);
              await fit.reachable(tester, find.text(label), phoneSize, label);
            }
          }
          await tester.tap(find.byTooltip(s.settings));
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const ValueKey('segment-SettingsTab.app')),
          );
          await tester.pumpAndSettle();
          for (final look in Appearance.values) {
            await fit.reachable(tester, tile(look), phoneSize, look.name);
            await tester.tap(tile(look));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: 'App, $look');
            expect(ticked(look), isTrue);
            fit.wordsWhole(tester, 'App ${lang.code} ×$scale, $look');
          }
          for (final words in [
            s.appearance,
            s.appearanceSystem,
            s.appearanceLight,
            s.appearanceDark,
            // Dark was set last.
            s.appearanceDarkNote,
          ]) {
            fit.whole(tester, find.text(words), words);
          }
        });
      }
    }

    for (final size in deskSizes) {
      for (final lang in Lang.values) {
        for (final scale in [1.0, 2.0]) {
          testWidgets('a window of ${size.width.toInt()} × '
              '${size.height.toInt()} in ${lang.code} at text ×$scale: home '
              'with its bar and cards, and Settings → App with Appearance, '
              'in both looks', (tester) async {
            app.current = app.current.copyWith(language: lang.code);
            final s = stringsOf(lang);
            final gear = find.byKey(const ValueKey('bar-settings'));
            await pumpDesk(tester, size: size, textScale: scale);
            expect(tester.takeException(), isNull);
            for (final look in [Appearance.light, Appearance.dark]) {
              await app.setAppearance(look);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull, reason: 'home, $look');
              fit.wordsWhole(
                tester,
                'home ${lang.code} ×$scale',
                names: [for (final row in send.rows) row.device.name],
              );
              await fit.reachable(tester, button, size, 'look');
              await fit.reachable(
                tester,
                find.byKey(const ValueKey('bar-activity')),
                size,
                'activity',
              );
              await fit.reachable(tester, gear, size, 'settings');
              // A computer has four cards: no Media.
              expect(find.text(s.sendMedia), findsNothing);
              expect(
                tester
                    .widgetList(
                      find.descendant(
                        of: find.byType(SendActions),
                        matching: find.byType(ActionArt),
                      ),
                    )
                    .length,
                4,
              );
              for (final label in [
                s.sendFiles,
                s.sendTextButton,
                s.sendFolder,
              ]) {
                fit.whole(tester, find.text(label), label);
                await fit.reachable(tester, find.text(label), size, label);
              }
            }
            await tester.tap(gear);
            await tester.pumpAndSettle();
            await tester.ensureVisible(
              find.byKey(const ValueKey('segment-SettingsTab.app')),
            );
            await tester.pump();
            await tester.tap(
              find.byKey(const ValueKey('segment-SettingsTab.app')),
            );
            await tester.pumpAndSettle();
            for (final look in Appearance.values) {
              await fit.reachable(tester, tile(look), size, look.name);
              await tester.tap(tile(look));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull, reason: 'App, $look');
              expect(ticked(look), isTrue);
              fit.wordsWhole(tester, 'App ${lang.code} ×$scale, $look');
            }
            for (final words in [
              s.appearance,
              s.appearanceSystem,
              s.appearanceLight,
              s.appearanceDark,
            ]) {
              fit.whole(tester, find.text(words), words);
            }
          });
        }
      }
    }
  });
}
