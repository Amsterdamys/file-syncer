import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/compose_page.dart';
import 'package:screensync/src/desk_home.dart';
import 'package:screensync/src/desk_settings.dart';
import 'package:screensync/src/recipients.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/settings_parts.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync/src/update_parts.dart';
import 'package:screensync/src/widgets.dart';
import 'package:screensync/src/window.dart';

import 'fakes.dart';

const phone = SavedDevice(id: 'p1', name: 'Pixel 8');
const notificationsOff =
    'Notifications are off. Turn them on in System Settings › Notifications.';
const notFindable =
    "Other devices can't find this Mac. Allow File Syncer under "
    'System Settings › Privacy & Security › Local Network.';

/// The window's usual size and its smallest one.
const usual = Size(810, 620);
const smallest = Size(420, 540);

void main() {
  late FakeApp app;
  late FakeSend send;

  DesktopWindow window() =>
      DesktopWindow(app: app, send: send, home: '/Users/me');

  void sized(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// The window as the app shows it: it is the whole page, drawn for a
  /// computer.
  Future<void> pump(
    WidgetTester tester, {
    Size size = usual,
    Brightness brightness = Brightness.light,
  }) async {
    sized(tester, size);
    await tester.pumpWidget(
      Device(
        phone: false,
        child: MaterialApp(
          theme: appTheme(brightness, desktop: true),
          home: window(),
        ),
      ),
    );
  }

  /// The window in the app's own frame, which follows the language.
  Future<void> pumpLocalized(WidgetTester tester, {Size size = usual}) async {
    sized(tester, size);
    await tester.pumpWidget(
      LocalizedApp(app: app, phone: false, home: window()),
    );
  }

  /// Scrolls to what [finder] finds, then clicks it.
  Future<void> click(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
  }

  /// Clicks what the select named [label] shows, then picks [option] from
  /// what it offers.
  Future<void> choose<T>(
    WidgetTester tester,
    String label,
    String option,
  ) async {
    final select = find.widgetWithText(DeskSelect<T>, label);
    final shown = tester.widget<DeskSelect<T>>(select);
    await click(
      tester,
      find.descendant(
        of: select,
        matching: find.text(shown.options[shown.value]!),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  /// Chooses a section on the Settings page that is open.
  Future<void> goTo(WidgetTester tester, DeskSection section) async {
    final name = switch (section) {
      DeskSection.device => app.strings.thisComputer,
      DeskSection.receiving => app.strings.receivingGroup,
      DeskSection.general => app.strings.general,
    };
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
  }

  /// Opens the Settings page, and in it the section [section].
  Future<void> openSettings(
    WidgetTester tester, [
    DeskSection section = DeskSection.device,
  ]) async {
    await tester.tap(find.text(app.strings.settings));
    await tester.pumpAndSettle();
    await goTo(tester, section);
  }

  /// [text] inside the group of settings headed [title].
  Finder inGroup(String title, String text) => find.descendant(
    of: find.widgetWithText(DeskGroup, title.toUpperCase()),
    matching: find.text(text),
  );

  List<Symbol> symbolsOf(WidgetTester tester, Finder near) => [
    for (final icon in tester.widgetList<SymbolIcon>(
      find.descendant(
        of: find.ancestor(of: near, matching: find.byType(Row)).first,
        matching: find.byType(SymbolIcon),
      ),
    ))
      icon.symbol,
  ];

  SendActions actions(WidgetTester tester) =>
      tester.widget<SendActions>(find.byType(SendActions));

  ActivityView card(WidgetTester tester) =>
      tester.widget<ActivityCard>(find.byType(ActivityCard)).view;

  SendView going(String name, {Transfer? progress, SendStage? step}) =>
      SendView(
        targets: [name],
        files: const [FileView(name: 'a.pdf', bytes: 1200000)],
        phase: SendPhase.underWay,
        devices: [
          DeviceView(
            name: name,
            stage: DeviceStage.underWay,
            step: step ?? SendStage.sending,
            progress: progress,
          ),
        ],
        id: 'one',
      );

  SendView finished(String name) => SendView(
    targets: [name],
    files: const [
      FileView(name: 'Itinerary.pdf', bytes: 2400000),
      FileView(name: 'Coast.jpg', bytes: 5800000),
    ],
    phase: SendPhase.over,
    ok: true,
    ended: DateTime(2026, 11, 29, 14),
    devices: [DeviceView(name: name, stage: DeviceStage.sent)],
  );

  setUp(() {
    app = FakeApp();
    app.current = app.current.copyWith(name: 'MacBook Pro');
    send = FakeSend(app);
  });

  group('what the window holds', () {
    testWidgets('home shows Send to, the two actions and Activity', (
      tester,
    ) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      for (final label in [
        'Send to',
        'Send file',
        'Send text',
        'Activity',
        'Settings',
        'File Syncer',
        'No transfers yet',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.byType(RecipientList), findsOneWidget);
      expect(find.byType(SendActions), findsOneWidget);
      expect(
        find.byType(DeskGroup),
        findsNothing,
        reason: 'settings are apart',
      );
      expect(find.text('Done'), findsNothing);
      expect(tester.takeException(), isNull, reason: 'fits the window');
    });

    testWidgets('the bar is 44 high with a line under it', (tester) async {
      await pump(tester);
      final bar = tester.getRect(find.byType(DeskBar));
      expect(bar.top, 0);
      expect(bar.height, 44);
      expect(bar.width, usual.width);
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: find.byType(DeskBar),
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      expect(decoration.color, Palette.desktopLight.bar);
      expect(
        (decoration.border! as Border).bottom.color,
        Palette.desktopLight.line,
      );
    });

    testWidgets('at 810 wide Activity stands beside the sending controls', (
      tester,
    ) async {
      await pump(tester);
      expect(
        tester.getTopLeft(find.text('Activity')).dx,
        greaterThan(tester.getTopRight(find.text('Send to')).dx),
      );
      expect(
        tester.getTopLeft(find.text('Activity')).dy,
        closeTo(tester.getTopLeft(find.text('Send to')).dy, 8),
      );
    });

    testWidgets('at 600 wide Activity is under them', (tester) async {
      await pump(tester, size: const Size(600, 620));
      expect(
        tester.getTopLeft(find.text('Activity')).dy,
        greaterThan(tester.getRect(find.byType(SendActions)).bottom),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('the content stands as drawn: 24 under the bar and 4% of the '
        'window from the sides (16 to 42), and in a compact window 16 under '
        'the bar and 4% (14 to 22)', (tester) async {
      await pump(tester);
      expect(tester.getTopLeft(find.text('Send to')).dx, closeTo(32.4, 0.01));
      expect(
        tester.getRect(find.byType(SendActions)).left,
        closeTo(32.4, 0.01),
      );
      expect(
        tester.getRect(find.byType(RecipientList)).top,
        closeTo(44 + 24, 0.01),
      );
      await pump(tester, size: const Size(1300, 800));
      expect(tester.getRect(find.byType(RecipientList)).left, 42);
      await pump(tester, size: const Size(420, 540));
      expect(
        tester.getRect(find.byType(RecipientList)).left,
        closeTo(16.8, 0.01),
      );
      expect(tester.getRect(find.byType(RecipientList)).top, 44 + 16);
      await pump(tester, size: const Size(300, 540));
      expect(tester.getRect(find.byType(RecipientList)).left, 14);
    });

    testWidgets('two columns from 680 of the window\'s width, one under', (
      tester,
    ) async {
      await pump(tester, size: const Size(680, 620));
      expect(
        tester.getTopLeft(find.text('Activity')).dx,
        greaterThan(tester.getTopRight(find.text('Send to')).dx),
      );
      await pump(tester, size: const Size(679, 620));
      expect(
        tester.getTopLeft(find.text('Activity')).dy,
        greaterThan(tester.getRect(find.byType(SendActions)).bottom),
      );
    });

    testWidgets('a compact window fills its height: Activity is at the foot, '
        'its heading 17, and the devices scroll inside their card', (
      tester,
    ) async {
      send.rows = [
        for (var i = 0; i < 12; i++)
          DeviceChoice(
            SavedDevice(id: 'd$i', name: 'Device $i'),
            found: true,
            chosen: false,
          ),
      ];
      await pump(tester, size: smallest);
      expect(tester.takeException(), isNull);
      final heading = find.text('Activity');
      expect(tester.widget<Text>(heading).style!.fontSize, 17);
      // The status stands at the window's foot, 12 above it.
      expect(
        tester.getRect(find.byType(ActivityPane)).bottom,
        closeTo(smallest.height - 12, 0.5),
      );
      // The actions and the heading can be hit where they are.
      for (final target in [
        find.byKey(const ValueKey('action-file')),
        find.byKey(const ValueKey('action-text')),
        heading,
      ]) {
        final box = tester.getRect(target);
        expect(
          box.bottom,
          lessThanOrEqualTo(smallest.height),
          reason: '$target',
        );
        expect(target.hitTestable(), findsOneWidget, reason: '$target');
      }
      // Not all rows fit: the rows scroll in their card.
      final rows = tester.getRect(
        find.byKey(const ValueKey('recipients-rows')),
      );
      expect(
        rows.bottom,
        lessThan(tester.getRect(find.byType(SendActions)).top),
      );
      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(const ValueKey('recipients-rows')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scrollable.position.pixels, 0);
      await tester.drag(
        find.byKey(const ValueKey('recipients-rows')),
        const Offset(0, -200),
      );
      await tester.pump();
      expect(scrollable.position.pixels, greaterThan(0));
      expect(tester.getTopLeft(heading).dy, greaterThan(rows.bottom));
      expect(tester.takeException(), isNull);
    });
    testWidgets('a much larger window keeps its content centred, at most '
        '1300 wide', (tester) async {
      await pump(tester, size: const Size(1800, 900));
      expect(tester.takeException(), isNull);
      final left = tester.getTopLeft(find.text('Send to')).dx;
      final right = tester.getTopRight(find.text('Activity')).dx;
      expect(left, closeTo(1800 - right, 40));
      expect(left, greaterThan(28));
    });

    for (final brightness in Brightness.values) {
      testWidgets('in the ${brightness.name} look home lays out without '
          'errors, on that look\'s paper', (tester) async {
        app.current = app.current.copyWith(target: phone);
        await pump(tester, size: smallest, brightness: brightness);
        app.set(problem: notFindable, hint: notificationsOff);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text(notFindable), findsOneWidget);
        expect(find.text(notificationsOff), findsOneWidget);
        final page = tester.widget<Material>(
          find
              .descendant(
                of: find.byType(DesktopWindow),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(
          page.color,
          brightness == Brightness.dark
              ? Palette.desktopDark.paper
              : Palette.desktopLight.paper,
        );
      });
    }
  });

  group('the settings page', () {
    testWidgets('Settings opens its own page and Back to home returns', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Back to home'), findsNothing);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsOneWidget);
      expect(find.text('Back to home'), findsOneWidget);
      expect(find.text('Send to'), findsNothing);
      expect(find.text('Activity'), findsNothing);
      expect(find.byType(SendActions), findsNothing);
      await tester.tap(find.text('Back to home'));
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsNothing);
      expect(find.text('Send to'), findsOneWidget);
    });

    testWidgets('Escape leaves the settings', (tester) async {
      await pump(tester);
      await openSettings(tester, DeskSection.receiving);
      expect(find.byType(DeskSettings), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsNothing);
      expect(find.text('Send to'), findsOneWidget);
    });

    testWidgets('opening Settings focuses the chosen section, coming back '
        'focuses the Settings button', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      InkWell nav(String name) => tester.widget<InkWell>(
        find
            .ancestor(of: find.text(name), matching: find.byType(InkWell))
            .first,
      );
      expect(nav('This Mac').focusNode!.hasFocus, isTrue);
      await goTo(tester, DeskSection.general);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      final button = tester.widget<TextButton>(
        find.ancestor(
          of: find.text('Settings'),
          matching: find.byType(TextButton),
        ),
      );
      expect(button.focusNode!.hasFocus, isTrue);
    });

    testWidgets('Escape works after a click inside the name field and one '
        'outside it', (tester) async {
      // On a Mac a click outside a text field takes its focus away.
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      await pump(tester);
      await openSettings(tester);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      // Anywhere else on the page: the name field lets go of the focus.
      await tester.tap(find.text('Settings'));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      debugDefaultTargetPlatformOverride = null;
      expect(find.byType(DeskSettings), findsNothing);
    });

    testWidgets('Escape hands a typed name over, as leaving the field '
        'does', (tester) async {
      await pump(tester);
      await openSettings(tester);
      await tester.enterText(find.byType(TextField), 'Work Mac');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsNothing);
      expect(app.calls, ['setName Work Mac']);
    });

    testWidgets('only the chosen section has a ground, after clicks too; '
        'the keyboard alone gets a ring', (tester) async {
      await pump(tester);
      await openSettings(tester);
      await tester.tap(find.text('Receiving'));
      await tester.pumpAndSettle();
      for (final name in ['This Mac', 'Receiving', 'General']) {
        final item = find
            .ancestor(of: find.text(name), matching: find.byType(InkWell))
            .first;
        expect(tester.widget<InkWell>(item).focusColor, Colors.transparent);
        final ground = tester
            .widget<Material>(
              find.ancestor(of: item, matching: find.byType(Material)).first,
            )
            .color;
        expect(
          ground,
          name == 'Receiving' ? Palette.desktopLight.tint : Colors.transparent,
          reason: name,
        );
      }
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      await tester.pump();
      final focused = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.foregroundDecoration is BoxDecoration &&
            ((w.foregroundDecoration! as BoxDecoration).border != null),
      );
      expect(focused, findsOneWidget, reason: 'one ring, on the focused tab');
    });

    testWidgets('the Settings button is on home only', (tester) async {
      await pump(tester);
      expect(find.text('Settings'), findsOneWidget);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(
        find.byType(DeskBar),
        findsOneWidget,
        reason: 'a Mac keeps its bar',
      );
      expect(
        find.descendant(
          of: find.byType(DeskBar),
          matching: find.text('Settings'),
        ),
        findsNothing,
      );
      expect(find.text('Settings'), findsOneWidget, reason: 'the heading');
    });

    testWidgets('below 760 of the window the sections are tabs, from 760 a '
        'sidebar: 810 has one', (tester) async {
      Future<(Offset, Offset)> at(double width) async {
        await pump(tester, size: Size(width, 620));
        await openSettings(tester);
        expect(tester.takeException(), isNull);
        return (
          tester.getTopLeft(find.text('This Mac')),
          tester.getTopLeft(find.text('Receiving')),
        );
      }

      for (final width in [700.0, 759.0]) {
        final (first, second) = await at(width);
        expect(second.dy, first.dy, reason: '$width: a row of tabs');
        expect(second.dx, greaterThan(first.dx));
      }
      for (final width in [760.0, 810.0, 900.0]) {
        final (first, second) = await at(width);
        expect(second.dx, first.dx, reason: '$width: a column');
        expect(second.dy, greaterThan(first.dy));
      }
      // The sidebar is 165 wide, with 28 before the section.
      await pump(tester, size: const Size(810, 620));
      await openSettings(tester, DeskSection.receiving);
      final group = tester.getRect(find.byType(DeskGroup));
      final nav = tester.getRect(
        find
            .ancestor(of: find.text('This Mac'), matching: find.byType(InkWell))
            .first,
      );
      expect(nav.width, 165);
      expect(group.left, nav.right + 28);
    });

    testWidgets('the page is at most 860 wide with 3.5% of the window '
        'round it (16 to 36)', (tester) async {
      await pump(tester, size: const Size(1400, 800));
      await openSettings(tester);
      expect(
        tester.getTopLeft(find.text('Back to home')).dx,
        greaterThan(1400 / 2 - 860 / 2 + 36 - 0.01),
      );
      expect(
        tester.getRect(find.byType(DeskGroup)).right,
        closeTo(1400 / 2 + 860 / 2 - 36, 0.01),
      );
      await pump(tester, size: const Size(420, 540));
      await openSettings(tester);
      expect(
        tester.getRect(find.byType(DeskGroup)).left,
        closeTo(420 * 0.035 < 16 ? 16 : 420 * 0.035, 0.01),
      );
    });

    testWidgets('up to 435 wide the tabs lose their signs, and the rows put '
        'their control under their name, a switch excepted', (tester) async {
      Iterable<Symbol> navSigns(WidgetTester tester) => tester
          .widgetList<SymbolIcon>(
            find.descendant(
              of: find.byType(InkWell),
              matching: find.byType(SymbolIcon),
            ),
          )
          .map((icon) => icon.symbol)
          .where((s) => s == Symbol.laptop || s == Symbol.download);
      await pump(tester, size: const Size(436, 620));
      await openSettings(tester);
      expect(navSigns(tester), hasLength(2));
      final side = tester.getTopLeft(find.text('Device name'));
      expect(
        tester.getTopLeft(find.byType(TextField)).dy,
        closeTo(side.dy, 12),
        reason: 'beside its name at 436',
      );
      expect(
        tester.getTopLeft(find.byType(TextField)).dx,
        greaterThan(side.dx + 60),
      );

      await pump(tester, size: const Size(435, 620));
      await openSettings(tester);
      expect(navSigns(tester), isEmpty);
      final label = tester.getRect(find.text('Device name'));
      final field = tester.getRect(find.byType(TextField));
      expect(field.top, greaterThanOrEqualTo(label.bottom));
      expect(field.left, label.left);
      final card = tester.getRect(find.byType(DeskGroup));
      expect(
        field.right,
        closeTo(card.right - 1 - 13, 1),
        reason: 'full width',
      );

      await goTo(tester, DeskSection.general);
      final login = tester.getRect(find.text('Start at login'));
      final toggle = tester.getRect(
        find.descendant(
          of: find.widgetWithText(DeskSwitch, 'Start at login'),
          matching: find.byType(HotFrame),
        ),
      );
      expect(toggle.center.dy, closeTo(login.center.dy, 4), reason: 'one row');
      final language = tester.getRect(find.text('Language'));
      expect(
        tester.getTopLeft(find.text('System default')).dy,
        greaterThan(language.bottom - 1),
        reason: 'a select stacks',
      );
    });

    testWidgets('each section holds what it held before', (tester) async {
      await pump(tester);
      await openSettings(tester);
      for (final label in [
        'Device name',
        'MacBook Pro',
        'Your code',
        '483 920',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Save files to'), findsNothing);

      await goTo(tester, DeskSection.receiving);
      for (final label in [
        'Save files to',
        '~/Documents/phone-screenshots',
        'Show in Finder',
        'When files arrive',
        'After saving',
        'Save automatically',
        'Just notify me',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Your code'), findsNothing);
      expect(find.byType(DeskSelect<bool>), findsNWidgets(2));

      await goTo(tester, DeskSection.general);
      for (final label in ['Start at login', 'Language', 'System default']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(
        find.text('Quit'),
        findsNothing,
        reason: 'a Mac has it in its menu',
      );
    });

    testWidgets('the update row and its switch are in General when there is '
        'an updater', (tester) async {
      final updater = FakeUpdater();
      sized(tester, usual);
      await tester.pumpWidget(
        Device(
          phone: false,
          child: MaterialApp(
            theme: appTheme(Brightness.light, desktop: true),
            home: DesktopWindow(
              app: app,
              send: send,
              home: '/Users/me',
              updater: updater,
            ),
          ),
        ),
      );
      await openSettings(tester, DeskSection.general);
      expect(find.byType(DeskUpdateRow), findsOneWidget);
      expect(find.text('Check for updates automatically'), findsOneWidget);
    });
  });

  group('coming back to the window', () {
    /// The user goes to another program and comes back.
    Future<void> leaveAndReturn(WidgetTester tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
    }

    testWidgets('each time, it looks for the devices again, without a '
        'word: the chosen one may have moved', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      expect(send.calls, isNot(contains('search')));
      final before = find.byType(Text).evaluate().length;
      await leaveAndReturn(tester);
      expect(send.calls.where((c) => c == 'search'), hasLength(1));
      expect(find.byType(Text).evaluate().length, before);
      await leaveAndReturn(tester);
      expect(send.calls.where((c) => c == 'search'), hasLength(2));
    });

    testWidgets('a window that was hidden and is shown again does too', (
      tester,
    ) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      final binding = tester.binding;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      expect(send.calls, isNot(contains('search')));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(send.calls.where((c) => c == 'search'), hasLength(1));
    });

    testWidgets('before the code is chosen, it starts no search', (
      tester,
    ) async {
      app.current = app.current.copyWith(codeChosen: false);
      await pump(tester);
      await leaveAndReturn(tester);
      expect(send.calls, isNot(contains('search')));
    });
  });

  group('sending', () {
    testWidgets('Send file and Send text are off without a target', (
      tester,
    ) async {
      await pump(tester);
      expect(actions(tester).onFile, isNull);
      expect(actions(tester).onText, isNull);
      await tester.tap(find.text('Send file'));
      await tester.tap(find.text('Send text'));
      await tester.pumpAndSettle();
      expect(app.fakeShell.calls, isEmpty);
      expect(send.calls, isEmpty);
      expect(find.byType(TextField), findsNothing, reason: 'no text box');
    });

    testWidgets('…and off while a send runs', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      expect(actions(tester).onFile, isNotNull);
      expect(actions(tester).onText, isNotNull);
      send.set(running: true);
      send.activeView = going('Pixel 8');
      await tester.pump();
      expect(actions(tester).onFile, isNull);
      expect(actions(tester).onText, isNull);
      expect(find.text('Sending files'), findsOneWidget);
    });

    testWidgets('a tick on a device is applied at once, without Done', (
      tester,
    ) async {
      send.rows = [
        const DeviceChoice(phone, found: true, chosen: false),
        const DeviceChoice(
          SavedDevice(id: 'pc2', name: 'PC'),
          found: true,
          chosen: false,
        ),
      ];
      await pump(tester);
      await tester.tap(find.text('Pixel 8'));
      await tester.pump();
      expect(send.calls, ['toggle p1']);
    });

    testWidgets('the two actions carry the design\'s signs', (tester) async {
      await pump(tester);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('action-file')),
          matching: find.byType(SymbolIcon),
        ),
        findsWidgets,
      );
      expect(
        tester
            .widget<SymbolIcon>(
              find
                  .descendant(
                    of: find.byKey(const ValueKey('action-file')),
                    matching: find.byType(SymbolIcon),
                  )
                  .first,
            )
            .symbol,
        Symbol.file,
      );
      expect(
        tester
            .widget<SymbolIcon>(
              find
                  .descendant(
                    of: find.byKey(const ValueKey('action-text')),
                    matching: find.byType(SymbolIcon),
                  )
                  .first,
            )
            .symbol,
        Symbol.text,
      );
    });

    testWidgets('Send file lists what the file chooser returned', (
      tester,
    ) async {
      app.current = app.current.copyWith(target: phone);
      app.fakeShell.nextFiles = [
        PickedFile(File('/Users/me/a.pdf')),
        PickedFile(File('/Users/me/b.pdf')),
      ];
      await pump(tester);
      await tester.tap(find.text('Send file'));
      await tester.pump();
      expect(app.fakeShell.calls, ['chooseFiles']);
      // They are listed for the user to look at, not sent.
      expect(send.calls, ['prepare 2']);
      expect(send.prepared.map((f) => f.file.path), [
        '/Users/me/a.pdf',
        '/Users/me/b.pdf',
      ]);
    });

    testWidgets('the popup of a send comes up in the window', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      expect(find.byType(SendPage), findsNothing);
      send.show(
        const SendView(
          targets: ['Pixel 8'],
          phase: SendPhase.choosing,
          files: [FileView(name: 'a.pdf', bytes: 1200000)],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SendPage), findsOneWidget);
      expect(find.text('Review files'), findsOneWidget);
      expect(find.widgetWithText(NameChip, 'Pixel 8'), findsOneWidget);
      send.show(null);
      await tester.pumpAndSettle();
      expect(find.byType(SendPage), findsNothing);
    });

    testWidgets('a tap on the status opens the popup of the send it is '
        'about', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      send.set(running: true);
      send.activeView = going('Pixel 8');
      await tester.pump();
      await tester.tap(find.text('Sending files'));
      expect(send.calls, ['showCurrent']);
    });

    testWidgets('Send file cancelled sends nothing', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      await tester.tap(find.text('Send file'));
      await tester.pump();
      expect(app.fakeShell.calls, ['chooseFiles']);
      expect(send.calls, isEmpty);
    });

    testWidgets('Send text says where the text goes, and opens with the text '
        'that was not sent', (tester) async {
      app.current = app.current.copyWith(target: phone);
      send.unsent = 'Buy milk';
      await pump(tester);
      await tester.tap(find.text('Send text'));
      await tester.pumpAndSettle();
      expect(find.byType(ComposePage), findsOneWidget);
      expect(find.widgetWithText(NameChip, 'Pixel 8'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Buy milk'), findsOneWidget);
    });

    testWidgets('Send text names every chosen device', (tester) async {
      app.current = app.current.copyWith(
        targets: [
          phone,
          const SavedDevice(id: 'pc2', name: 'PC'),
        ],
      );
      await pump(tester);
      await tester.tap(find.text('Send text'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(NameChip, 'Pixel 8'), findsOneWidget);
      expect(find.widgetWithText(NameChip, 'PC'), findsOneWidget);
    });

    testWidgets('Send text opens the composer and sends what it gives back, '
        'with the draft it showed', (tester) async {
      app.current = app.current.copyWith(target: phone);
      send.unsent = 'draft';
      await pump(tester);
      await tester.tap(find.text('Send text'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Buy milk');
      await tester.pump();
      await tester.tap(find.widgetWithText(AppButton, 'Send text'));
      await tester.pumpAndSettle();
      expect(send.sentText, 'Buy milk');
      expect(send.sentDraft, 'draft');
    });

    testWidgets('Send text sends the typed text', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      await tester.tap(find.text('Send text'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Buy milk');
      await tester.pump();
      await tester.tap(find.widgetWithText(AppButton, 'Send text'));
      await tester.pumpAndSettle();
      expect(send.calls, ['sendText']);
      expect(send.sentText, 'Buy milk');
      expect(send.sentDraft, '');
    });

    testWidgets('Send text says what the box showed when it was opened', (
      tester,
    ) async {
      app.current = app.current.copyWith(target: phone);
      send.unsent = 'Buy milk';
      await pump(tester);
      await tester.tap(find.text('Send text'));
      await tester.pumpAndSettle();
      send.unsent = 'came back meanwhile';
      await tester.enterText(find.byType(TextField).last, 'Buy milk and bread');
      await tester.pump();
      await tester.tap(find.widgetWithText(AppButton, 'Send text'));
      await tester.pumpAndSettle();
      expect(send.sentText, 'Buy milk and bread');
      expect(send.sentDraft, 'Buy milk');
    });

    testWidgets('Send text cancelled sends nothing', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      await tester.tap(find.text('Send text'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(send.calls, isEmpty);
    });
  });

  group('this Mac', () {
    testWidgets('the name field shows the name and saves on submit', (
      tester,
    ) async {
      await pump(tester);
      await openSettings(tester, DeskSection.device);
      expect(find.widgetWithText(TextField, 'MacBook Pro'), findsOne);
      await tester.enterText(find.byType(TextField), 'Work Mac');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(app.calls, ['setName Work Mac']);
    });

    testWidgets('the name field saves on losing focus, and not when '
        'unchanged', (tester) async {
      await pump(tester);
      await openSettings(tester, DeskSection.device);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      expect(app.calls, isEmpty, reason: 'nothing changed');

      await tester.enterText(find.byType(TextField), 'Desk');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      expect(app.calls, ['setName Desk']);
    });

    testWidgets('the code is in the window, in two halves, with a way to '
        'change it', (tester) async {
      await pump(tester);
      await openSettings(tester, DeskSection.device);
      expect(inGroup('This Mac', 'Your code'), findsOneWidget);
      expect(inGroup('This Mac', '483 920'), findsOneWidget);
      await click(tester, inGroup('This Mac', 'Change'));
      await tester.pumpAndSettle();
      expect(find.text('Change device code'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '654321');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(app.calls, ['setCode 654321']);
      expect(inGroup('This Mac', '654 321'), findsOneWidget);
    });

    testWidgets('leaving the code box changes nothing', (tester) async {
      await pump(tester);
      await openSettings(tester, DeskSection.device);
      await click(tester, inGroup('This Mac', 'Change'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(app.calls, isEmpty);
      expect(find.text('483 920'), findsOneWidget);
    });
  });

  group('receiving', () {
    testWidgets('a folder outside the home folder is shown in full', (
      tester,
    ) async {
      app.current = app.current.copyWith(folder: '/Volumes/Big Disk/shots');
      await pump(tester);
      await openSettings(tester, DeskSection.receiving);
      expect(find.text('/Volumes/Big Disk/shots'), findsOneWidget);
    });

    testWidgets('the home folder itself is "~", and a folder that only '
        'starts like it is shown in full', (tester) async {
      app.current = app.current.copyWith(folder: '/Users/me');
      await pump(tester);
      await openSettings(tester, DeskSection.receiving);
      expect(inGroup('Receiving', '~'), findsOneWidget);
      app.current = app.current.copyWith(folder: '/Users/media/shots');
      app.set();
      await tester.pump();
      expect(find.text('/Users/media/shots'), findsOneWidget);
    });

    testWidgets('a long folder goes on in the next line instead of being '
        'cut', (tester) async {
      app.current = app.current.copyWith(
        folder: '/Users/me/${'long-folder-name/' * 8}',
      );
      await pump(tester);
      await openSettings(tester, DeskSection.receiving);
      final path = find.text('~/${'long-folder-name/' * 8}');
      expect(path, findsOneWidget);
      final shown = tester.renderObject<RenderParagraph>(path);
      expect(shown.didExceedMaxLines, isFalse);
      expect(shown.size.height, greaterThan(12 * 1.45 * 2 - 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the folder: what it is for with Change at the end of the '
        'line, the path under it, Show in Finder under the path', (
      tester,
    ) async {
      await pump(tester);
      await openSettings(tester, DeskSection.receiving);
      final group = tester.getRect(find.widgetWithText(DeskGroup, 'RECEIVING'));
      final title = tester.getRect(find.text('Save files to'));
      final change = tester.getRect(inGroup('Receiving', 'Change'));
      final path = tester.getRect(find.text('~/Documents/phone-screenshots'));
      final show = tester.getRect(find.text('Show in Finder'));
      // The frame's line and the room inside it.
      const inset = 1 + 13;
      expect(title.left, group.left + inset);
      expect(change.right, group.right - inset);
      expect(change.center.dy, closeTo(title.center.dy, 1));
      expect(path.top, greaterThan(title.bottom));
      expect(path.left, greaterThan(title.left), reason: 'after its icon');
      expect(show.top, greaterThan(path.bottom));
      expect(show.left, title.left);
      expect(
        tester.getRect(find.text('When files arrive')).top,
        greaterThan(show.bottom),
      );
    });

    testWidgets('Change calls chooseFolder and the new folder appears', (
      tester,
    ) async {
      await pump(tester);
      await openSettings(tester, DeskSection.receiving);
      app.nextFolder = '/Users/me/Pictures/From phone';
      await click(tester, inGroup('Receiving', 'Change'));
      await tester.pump();
      expect(app.calls, ['chooseFolder']);
      expect(find.text('~/Pictures/From phone'), findsOneWidget);
    });

    testWidgets('Show in Finder calls showFolder', (tester) async {
      await pump(tester);
      await openSettings(tester, DeskSection.receiving);
      await click(tester, find.text('Show in Finder'));
      expect(app.calls, ['showFolder']);
    });

    testWidgets(
      'Save automatically is chosen by default; Ask me first sets it',
      (tester) async {
        await pump(tester);
        await openSettings(tester, DeskSection.receiving);
        expect(find.text('Save automatically'), findsOneWidget);
        expect(find.text('Ask me first'), findsNothing);
        await choose<bool>(tester, 'When files arrive', 'Ask me first');
        expect(app.calls, ['setAskFirst true']);
        expect(find.text('Ask me first'), findsOneWidget);
        expect(find.text('Save automatically'), findsNothing);
        await choose<bool>(tester, 'When files arrive', 'Save automatically');
        expect(app.calls.last, 'setAskFirst false');
      },
    );

    testWidgets(
      'after saving: Just notify me by default; Show in Finder sets it',
      (tester) async {
        await pump(tester);
        await openSettings(tester, DeskSection.receiving);
        final select = find.widgetWithText(DeskSelect<bool>, 'After saving');
        Finder shows(String words) =>
            find.descendant(of: select, matching: find.text(words));
        expect(shows('Just notify me'), findsOneWidget);
        expect(shows('Show in Finder'), findsNothing);
        await choose<bool>(tester, 'After saving', 'Show in Finder');
        expect(app.calls, ['setShowOnReceive true']);
        expect(shows('Show in Finder'), findsOneWidget);
        await choose<bool>(tester, 'After saving', 'Just notify me');
        expect(app.calls.last, 'setShowOnReceive false');
        expect(shows('Just notify me'), findsOneWidget);
      },
    );
  });

  group('general', () {
    testWidgets('the Start at login switch calls setStartAtLogin', (
      tester,
    ) async {
      await pump(tester);
      await openSettings(tester, DeskSection.general);
      DeskSwitch toggle() => tester.widget<DeskSwitch>(find.byType(DeskSwitch));
      expect(toggle().value, isTrue);
      await click(tester, find.text('Start at login'));
      await tester.pump();
      expect(app.calls, ['setStartAtLogin false']);
      expect(toggle().value, isFalse);
    });

    testWidgets('the language can be changed in the window', (tester) async {
      await pumpLocalized(tester);
      await openSettings(tester, DeskSection.general);
      await choose<String>(tester, 'Language', 'Srpski');
      expect(app.calls, ['setLanguage sr']);
      expect(find.text('Podešavanja'), findsOneWidget);
      expect(inGroup('Opšte', 'Srpski'), findsOneWidget);
      await choose<String>(tester, 'Jezik', 'Kao u sistemu');
      expect(app.calls.last, 'setLanguage null');
      expect(find.text('Settings'), findsOneWidget);
    });
  });

  group('Activity', () {
    const far = Transfer(
      done: 4200000000,
      total: 10000000000,
      speed: 31000000,
      left: Duration(minutes: 3, seconds: 10),
    );

    testWidgets('while a send runs it shows how far it is, and Stop sending '
        'stops the send', (tester) async {
      await pump(tester);
      expect(find.text('Stop sending'), findsNothing);
      send.set(running: true);
      send.activeView = going('Pixel 8', progress: far);
      await tester.pump();
      expect(card(tester).fraction, 0.42);
      await tester.tap(find.text('Stop sending'));
      expect(send.calls, contains('cancel'));
      expect(app.calls, isNot(contains('cancelReceiving')));
    });

    testWidgets('a send can be stopped before there is anything to '
        'measure', (tester) async {
      await pump(tester);
      send.set(running: true);
      send.activeView = going('Pixel 8', step: SendStage.looking);
      await tester.pump();
      expect(card(tester).fraction, isNull);
      await tester.tap(find.text('Stop sending'));
      expect(send.calls, contains('cancel'));
    });

    testWidgets('while files arrive it shows how far they are, and Stop '
        'stops them', (tester) async {
      await pump(tester);
      app.arriving = const Transfer(done: 1000000000, total: 4000000000);
      app.set(receiving: 'Receiving file 1 of 2…');
      await tester.pump();
      expect(card(tester).fraction, 0.25);
      await tester.tap(find.text('Stop receiving'));
      expect(app.calls, contains('cancelReceiving'));
      expect(send.calls, isNot(contains('cancel')));
    });

    testWidgets('when it is over the bar and Stop are gone', (tester) async {
      await pump(tester);
      send.set(running: true);
      send.activeView = going('Pixel 8', progress: far);
      await tester.pump();
      send.activeView = null;
      send.set(
        running: false,
        lastSent: ('Cancelled. Nothing was sent.', DateTime(2026, 12, 2, 10)),
        lastSentOk: false,
      );
      await tester.pump();
      expect(find.text('Cancelled. Nothing was sent.'), findsOneWidget);
      expect(find.text('Stop sending'), findsNothing);
      expect(find.byType(Meter), findsNothing);
    });

    testWidgets('a computer with nothing yet says No transfers yet', (
      tester,
    ) async {
      await pump(tester);
      expect(find.byType(ActivityCard), findsNothing);
      expect(find.text('No transfers yet'), findsOneWidget);
      expect(symbolsOf(tester, find.text('No transfers yet')), [
        Symbol.activity,
      ]);
    });

    testWidgets('says news of both directions, and its sign follows the '
        'kind of news', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      app.set(receiving: 'Receiving file 2 of 5…');
      await tester.pump();
      expect(find.text('Receiving files'), findsOneWidget);
      expect(card(tester).tone, ActivityTone.live);

      app
        ..lastEnded = Arrival(
          from: 'Pixel 8',
          count: 3,
          bytes: 3000,
          files: const [],
          over: true,
          ok: true,
          saved: 3,
          ended: DateTime(2026, 11, 29, 14, 9),
        )
        ..set();
      await tester.pump();
      expect(find.text('Files saved'), findsOneWidget);
      expect(card(tester).tone, ActivityTone.good);

      send.set(running: true);
      send.activeView = going('Pixel 8');
      await tester.pump();
      expect(find.text('Sending files'), findsOneWidget);
      expect(card(tester).tone, ActivityTone.live);

      send.activeView = null;
      send.set(
        running: false,
        lastSent: ('No answer from Pixel 8.', DateTime(2026, 11, 29, 14, 40)),
        lastSentOk: false,
      );
      await tester.pump();
      expect(find.text('No answer from Pixel 8.'), findsOneWidget);
      expect(card(tester).tone, ActivityTone.bad);
    });

    testWidgets('the computer shows a problem and the notifications hint '
        'above the card', (tester) async {
      app.current = app.current.copyWith(target: phone);
      send.set(
        lastSent: ('Sent 4 to Pixel 8.', DateTime(2026, 11, 29, 14, 30)),
      );
      await pump(tester);
      app.set(problem: 'Port 8765 is in use.', hint: notificationsOff);
      await tester.pump();
      final top = tester.getRect(find.text('Sent 4 to Pixel 8.')).top;
      expect(find.text('Port 8765 is in use.'), findsOneWidget);
      expect(
        tester.getRect(find.text('Port 8765 is in use.')).bottom,
        lessThan(tester.getRect(find.text(notificationsOff)).top),
      );
      expect(tester.getRect(find.text(notificationsOff)).bottom, lessThan(top));
      expect(tester.takeException(), isNull, reason: 'still fits the window');
      app.set();
      await tester.pump();
      expect(find.text(notificationsOff), findsNothing);
      expect(find.text('Sent 4 to Pixel 8.'), findsOneWidget);
    });

    testWidgets('the last files are listed at 810 wide and not at 600', (
      tester,
    ) async {
      send.latestView = finished('Pixel 8');
      send.latestShowable = true;
      await pump(tester);
      expect(find.text('Files sent'), findsOneWidget);
      expect(find.text('Itinerary.pdf'), findsOneWidget);
      expect(find.text('2 files · 8.2 MB'), findsOneWidget);
      await pump(tester, size: const Size(600, 620));
      expect(find.text('Itinerary.pdf'), findsNothing);
      // Compact: the count stands beside the heading.
      expect(find.text('2 files'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final code in ['ru', 'sr']) {
      testWidgets('the whole column at text x2 in "$code" in a 420 x 540 '
          'window: a problem, the hint and a waiting card with long names; '
          'Stop and Send file can be reached', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        app.current = app.current.copyWith(language: code, target: phone);
        final s = app.strings;
        send.waits = Waiting(
          targets: ['A', 'B', 'C'].map((c) => c * 30).toList(),
          count: 12,
          left: const Duration(minutes: 10),
          since: DateTime(2026, 12, 3, 10),
          vpn: true,
          have: ['D' * 30],
        );
        send.set(
          lastSent: (s.notFound('E' * 30), DateTime(2026, 12, 3, 10, 5)),
          lastSentOk: false,
        );
        app.set(problem: s.computerNotFindable, hint: s.notificationsOff);
        await pumpLocalized(tester, size: smallest);
        expect(tester.takeException(), isNull);
        for (final target in [
          find.text(s.stopAllWaiting),
          find.text(s.sendFiles),
        ]) {
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          expect(target.hitTestable(), findsOneWidget);
        }
        await tester.tap(find.text(s.stopAllWaiting));
        expect(send.calls, contains('cancelWaiting'));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a result with a 75-character file name fits at 810 x 620 '
        'in Russian', (tester) async {
      app.current = app.current.copyWith(language: 'ru', target: phone);
      send.latestView = SendView(
        targets: const ['MacBook Pro'],
        files: [FileView(name: '${'long-file-name-' * 5}.pdf', bytes: 2400000)],
        phase: SendPhase.over,
        ok: true,
        ended: DateTime(2026, 11, 29, 14),
        devices: const [
          DeviceView(name: 'MacBook Pro', stage: DeviceStage.sent),
        ],
      );
      await pumpLocalized(tester);
      expect(find.text('long-file-name-' * 5 + '.pdf'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the card opens the details of the last result', (
      tester,
    ) async {
      send.latestView = finished('Pixel 8');
      send.latestShowable = true;
      await pump(tester);
      await tester.tap(find.text('Files sent'));
      expect(send.calls, contains('showLatest'));
    });
  });

  for (final code in ['en', 'ru', 'sr']) {
    testWidgets('in "$code" the window is in that language, and at its '
        'smallest nothing overflows on home or in any section', (tester) async {
      app.current = app.current.copyWith(
        language: code,
        name: 'W' * 30,
        target: SavedDevice(id: 'p1', name: 'W' * 30),
        folder: '/Users/me/${'long-folder-name/' * 8}',
      );
      final s = app.strings;
      expect(s.lang.code, code);
      await pumpLocalized(tester, size: smallest);
      expect(tester.takeException(), isNull);
      for (final label in [
        s.sendTo,
        s.sendFiles,
        s.sendTextButton,
        s.activity,
        s.settings,
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text(s.noTransfersYet), findsOneWidget);

      app.set(problem: s.computerNotFindable, hint: s.notificationsOff);
      send.set(
        lastSent: (s.notFoundVpn('W' * 30), DateTime(2026, 11, 29, 14, 30)),
        lastSentOk: false,
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      // Everything on home is reachable by scrolling.
      await tester.ensureVisible(find.text(s.notificationsOff));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text(s.sendFiles));
      await tester.pump();

      await tester.tap(find.text(s.settings));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(s.backToHome), findsOneWidget);
      // The three tabs fit side by side.
      final tabs = [
        for (final name in [s.thisComputer, s.receivingGroup, s.general])
          tester.getRect(
            find
                .ancestor(of: find.text(name), matching: find.byType(InkWell))
                .first,
          ),
      ];
      expect(tabs[0].top, tabs[1].top);
      expect(tabs[1].top, tabs[2].top);
      expect(tabs[2].right, lessThanOrEqualTo(smallest.width));

      for (final (section, labels) in [
        (DeskSection.device, [s.deviceName, s.yourCode]),
        (
          DeskSection.receiving,
          [s.saveTo, s.showInFinder, s.whenFilesArrive, s.afterSaved],
        ),
        (DeskSection.general, [s.startAtLogin, s.language, s.languageName]),
      ]) {
        await goTo(tester, section);
        expect(tester.takeException(), isNull, reason: section.name);
        for (final label in labels) {
          expect(find.text(label), findsOneWidget, reason: label);
          await tester.ensureVisible(find.text(label));
        }
        await tester.pump();
        expect(tester.takeException(), isNull, reason: section.name);
      }
      await goTo(tester, DeskSection.device);
      // The code is never broken in two.
      expect(
        tester.getSize(find.text('483 920')).height,
        lessThan(13 * 1.4 * 2 - 1),
      );
      expect(find.text(s.change), findsOneWidget);
    });
  }

  for (final code in ['en', 'ru', 'sr']) {
    testWidgets('in "$code" with the system\'s text twice as large, nothing '
        'overflows at 420 x 540 on home or in any section', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      app.current = app.current.copyWith(
        language: code,
        name: 'W' * 30,
        target: SavedDevice(id: 'p1', name: 'W' * 30),
        folder: '/Users/me/${'long-folder-name/' * 8}',
      );
      send.rows = [
        DeviceChoice(
          SavedDevice(id: 'p1', name: 'W' * 30),
          found: true,
          chosen: true,
        ),
        const DeviceChoice(phone, found: false, chosen: false),
      ];
      final s = app.strings;
      await pumpLocalized(tester, size: smallest);
      expect(tester.takeException(), isNull, reason: 'home');
      app.set(problem: s.computerNotFindable, hint: s.notificationsOff);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'home with news');
      await tester.tap(find.text(s.settings));
      await tester.pumpAndSettle();
      for (final section in DeskSection.values) {
        await goTo(tester, section);
        expect(tester.takeException(), isNull, reason: section.name);
      }
    });
  }

  group('a new device', () {
    testWidgets('asks about the code first: nothing else is in the window '
        'until it is chosen, then a search starts', (tester) async {
      app.current = app.current.copyWith(codeChosen: false);
      await pump(tester);
      expect(find.text('Create a new code'), findsOneWidget);
      expect(find.text('Send file'), findsNothing);
      expect(find.text('Your code'), findsNothing);
      expect(find.byType(ActivityPane), findsNothing);
      expect(
        tester.getSize(find.byType(CodeSetup)),
        usual,
        reason: 'the whole window is its',
      );
      await tester.tap(find.text('Create a new code'));
      await tester.pumpAndSettle();
      expect(find.text('483 920'), findsOneWidget);
      expect(send.calls, isEmpty, reason: 'not chosen yet');
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Create a new code'), findsNothing);
      expect(find.text('Send file'), findsOneWidget);
      expect(send.calls, contains('search'));
    });

    testWidgets('with a device already chosen, choosing the code starts no '
        'search', (tester) async {
      app.current = app.current.copyWith(codeChosen: false, target: phone);
      await pump(tester);
      await tester.tap(find.text('I have a code'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '654321');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(app.calls, ['setCode 654321']);
      expect(find.text('Send file'), findsOneWidget);
      expect(send.calls, isNot(contains('search')));
    });

    for (final brightness in Brightness.values) {
      testWidgets('its first screen fits the smallest window in the '
          '${brightness.name} look', (tester) async {
        app.current = app.current.copyWith(codeChosen: false);
        await pump(tester, size: smallest, brightness: brightness);
        expect(tester.takeException(), isNull);
        expect(find.text('Connect your devices'), findsOneWidget);
      });
    }
  });

  group('on Windows', () {
    late int quits;
    const home = r'C:\Users\me';

    DesktopWindow pc() => DesktopWindow(
      app: app,
      send: send,
      home: home,
      windows: true,
      onQuit: () => quits++,
    );

    Future<void> pumpPc(WidgetTester tester, {Size size = usual}) async {
      sized(tester, size);
      await tester.pumpWidget(LocalizedApp(app: app, phone: false, home: pc()));
    }

    setUp(() {
      quits = 0;
      app = FakeApp(windows: true);
      app.current = app.current.copyWith(
        name: 'SAMPLE-PC',
        folder: '$home\\Downloads\\File Syncer',
      );
      send = FakeSend(app);
    });

    testWidgets('the window names the PC and Explorer, and shows the folder '
        'as Explorer would call it', (tester) async {
      await pumpPc(tester);
      await openSettings(tester, DeskSection.device);
      expect(find.text('THIS PC'), findsOneWidget);
      await goTo(tester, DeskSection.receiving);
      expect(find.text('Show in Explorer'), findsOneWidget);
      expect(find.text(r'Downloads\File Syncer'), findsOneWidget);
      expect(inGroup('Receiving', 'Do nothing'), findsOneWidget);
      expect(find.textContaining('Mac'), findsNothing);
      expect(find.textContaining('Finder'), findsNothing);
    });

    testWidgets('home has a bar for the Settings button alone, and Settings '
        'has none', (tester) async {
      await pumpPc(tester);
      expect(find.byType(DeskBar), findsOneWidget);
      expect(find.text('File Syncer'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(DeskBar),
          matching: find.byType(BrandMark),
        ),
        findsNothing,
      );
      expect(find.text('Settings'), findsOneWidget);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.byType(DeskBar), findsNothing);
      expect(find.text('Back to home'), findsOneWidget);
    });

    testWidgets('a folder outside the user\'s own is shown whole', (
      tester,
    ) async {
      app.current = app.current.copyWith(folder: r'D:\Films');
      await pumpPc(tester);
      await openSettings(tester, DeskSection.receiving);
      expect(find.text(r'D:\Films'), findsOneWidget);
    });

    testWidgets('the last row of General says that closing keeps the app '
        'running, with Quit beside it; Quit quits', (tester) async {
      await pumpPc(tester);
      await openSettings(tester, DeskSection.general);
      expect(
        inGroup('General', 'Closing the window keeps the app running'),
        findsOneWidget,
      );
      final quit = inGroup('General', 'Quit');
      expect(
        tester.getTopLeft(quit).dy,
        greaterThan(tester.getTopLeft(find.text('Language')).dy),
      );
      await click(tester, quit);
      await tester.pump();
      expect(quits, 1);
    });

    testWidgets('the sentence beside Quit takes all the room Quit leaves, '
        'not just half the row', (tester) async {
      await pumpPc(tester);
      await openSettings(tester, DeskSection.general);
      final words = tester.getRect(
        find.text('Closing the window keeps the app running'),
      );
      final button = tester.getRect(inGroup('General', 'Quit'));
      final row = tester.getRect(
        find.ancestor(of: find.text('Quit'), matching: find.byType(DeskRow)),
      );
      expect(words.width, greaterThan(row.width * 0.7));
      expect(button.left - words.right, greaterThanOrEqualTo(12));
    });

    for (final code in ['en', 'ru', 'sr']) {
      testWidgets('in "$code" the smallest window still lays out, with the '
          'row of Quit whole', (tester) async {
        app.current = app.current.copyWith(language: code);
        final s = app.strings;
        await pumpPc(tester, size: smallest);
        expect(tester.takeException(), isNull);
        await openSettings(tester, DeskSection.general);
        await tester.ensureVisible(find.text(s.quit));
        await tester.pump();
        expect(tester.takeException(), isNull);
        final row = tester.getRect(
          find.ancestor(
            of: find.text(s.keepsRunning),
            matching: find.byType(DeskRow),
          ),
        );
        final words = tester.getRect(find.text(s.keepsRunning));
        final button = tester.getRect(find.text(s.quit));
        // At 420 the row is stacked: the button stands under the words.
        expect(button.top, greaterThanOrEqualTo(words.bottom - 1));
        expect(button.left, words.left);
        expect(button.right, lessThanOrEqualTo(row.right));
        expect(
          tester
              .renderObject<RenderParagraph>(find.text(s.keepsRunning))
              .didExceedMaxLines,
          isFalse,
        );
      });
    }

    testWidgets('the code is in a type Windows has', (tester) async {
      await pumpPc(tester);
      await openSettings(tester);
      final code = tester.widget<Text>(find.text('483 920'));
      expect(code.style!.fontFamilyFallback, contains('Consolas'));
    });
  });

  testWidgets('on a Mac the window has no Quit: the menu bar has it', (
    tester,
  ) async {
    await pump(tester);
    await openSettings(tester, DeskSection.general);
    expect(find.text('Quit'), findsNothing);
    expect(find.text('Closing the window keeps the app running'), findsNothing);
  });

  group('sends that wait for their device', () {
    const waiting = Waiting(
      targets: ['Pixel 8'],
      count: 2,
      left: Duration(minutes: 9),
    );
    const line = 'Waiting for a device';

    setUp(() => app.current = app.current.copyWith(target: phone));

    testWidgets('the status says whom they wait for and for how long, and '
        'Stop all waiting sends gives them up', (tester) async {
      await pump(tester);
      send.waits = waiting;
      send.set();
      await tester.pump();
      expect(find.text(line), findsOneWidget);
      expect(find.text('Pixel 8 · about 9 min left'), findsOneWidget);
      expect(find.text('2 sends waiting'), findsOneWidget);
      expect(card(tester).tone, ActivityTone.wait);
      await tester.tap(find.text('Stop all waiting sends'));
      expect(send.calls, contains('cancelWaiting'));
      expect(send.calls, isNot(contains('cancel')));
    });

    testWidgets('more can be sent meanwhile, also to another device', (
      tester,
    ) async {
      await pump(tester);
      send.waits = waiting;
      send.set();
      await tester.pump();
      expect(actions(tester).onFile, isNotNull);
      expect(actions(tester).onText, isNotNull);
    });

    testWidgets('what did not go meanwhile stands under the waiting', (
      tester,
    ) async {
      await pump(tester);
      send.waits = Waiting(
        targets: const ['Pixel 8'],
        count: 1,
        left: const Duration(minutes: 6),
        since: DateTime(2026, 12, 3, 10),
      );
      send.set(
        lastSent: (
          'Sent 0 of 2. The connection was lost.',
          DateTime(2026, 12, 3, 10, 4),
        ),
        lastSentOk: false,
      );
      await tester.pump();
      expect(find.text(line), findsOneWidget);
      expect(
        find.text('Sent 0 of 2. The connection was lost.'),
        findsOneWidget,
      );
      expect(card(tester).alert, 'Sent 0 of 2. The connection was lost.');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a send in front is said first, with its own Stop', (
      tester,
    ) async {
      await pump(tester);
      send.waits = waiting;
      send.set(running: true);
      send.activeView = going('Pixel 8');
      await tester.pump();
      expect(find.text('Sending files'), findsOneWidget);
      expect(find.text(line), findsNothing);
      await tester.tap(find.text('Stop sending'));
      expect(send.calls, contains('cancel'));
      expect(send.calls, isNot(contains('cancelWaiting')));
    });
  });
}
