import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/home_panels.dart';
import 'package:screensync/src/art.dart';
import 'package:screensync/src/circle_screens.dart';
import 'package:screensync/src/connection_page.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/compose_page.dart';
import 'package:screensync/src/desk_home.dart';
import 'package:screensync/src/desk_settings.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/joiner.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/l10n.dart';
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
import 'package:screensync/src/tutorial_page.dart';
import 'package:screensync/src/update_parts.dart';
import 'package:screensync/src/widgets.dart';
import 'package:screensync/src/window.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'tls_helpers.dart';

const phone = SavedDevice(id: 'p1', name: 'Pixel 8');

/// A device of this computer's that the last search found; one that still
/// has version 1 is [outdated].
FoundDevice found(String id, String name, {bool outdated = false}) =>
    FoundDevice(
      peer: Peer(id: id, name: name),
      address: Uri.parse('https://192.168.1.23:8765'),
      outdated: outdated,
    );
const notificationsOff =
    'Notifications are off. Turn them on in System Settings › Notifications.';
const notFindable =
    "Other devices can't find this Mac. Allow File Syncer under "
    'System Settings › Privacy & Security › Local Network.';

/// The window's usual size and its smallest one.
const usual = Size(810, 620);
const smallest = Size(420, 540);

/// What a computer's window still cuts inside a word with the system's text
/// large in a narrow window, exactly as `docs/open-items.md` lists it
/// ("Words cut in two on the computer"): in Russian, words of the
/// settings' rows. Each goes from here when it is fixed. A cut of any other
/// text, or in another language, fails.
final knownCuts = {
  for (final s in [stringsOf(Lang.ru), stringsOf(Lang.ru, windows: true)]) ...[
    s.afterSaved,
    s.saveAutomatically,
    s.joinButton,
    s.addDevice,
  ],
};

void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakeSend send;

  late FakeJoiner joiner;

  DesktopWindow window() =>
      DesktopWindow(app: app, send: send, joiner: joiner, home: '/Users/me');

  /// This computer as one that has no key yet: new to the user's devices.
  void keyless({String? name, String? language}) => app.current = Settings(
    id: app.current.id,
    name: name ?? app.current.name,
    folder: app.current.folder,
    language: language,
  );

  void sized(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// The window as the app shows it: it is the whole page, drawn for a
  /// computer. [wordFont]: the words in Roboto, so that the window decides
  /// what fits as a computer does (`fit.inWordFont`).
  Future<void> pump(
    WidgetTester tester, {
    Size size = usual,
    Brightness brightness = Brightness.light,
    bool wordFont = false,
  }) async {
    sized(tester, size);
    final theme = appTheme(brightness, desktop: true);
    await tester.pumpWidget(
      Device(
        phone: false,
        child: MaterialApp(
          theme: wordFont ? fit.inWordFont(theme) : theme,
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
  Future<void> goTo(
    WidgetTester tester,
    DeskSection section, {
    FakeApp? of,
  }) async {
    final words = (of ?? app).strings;
    final name = switch (section) {
      DeskSection.device => words.thisComputer,
      DeskSection.receiving => words.receivingGroup,
      DeskSection.general => words.general,
    };
    // The section's name is also its heading: the item is the first. A
    // page that was scrolled has it under the bar.
    await tester.ensureVisible(find.text(name).first);
    await tester.pump();
    await tester.tap(find.text(name).first);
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

  /// [text] inside the cards of the section that is open.
  Finder inCards(String text) =>
      find.descendant(of: find.byType(DeskGroup), matching: find.text(text));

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

  HomePanelView card(WidgetTester tester) =>
      tester.widget<HomePanel>(find.byType(HomePanel)).view;

  List<HomePanelView> panels(WidgetTester tester) => [
    for (final panel in tester.widgetList<HomePanel>(find.byType(HomePanel)))
      panel.view,
  ];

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
    send = FakeSend(app, connection: quietTools());
    joiner = FakeJoiner(app);
  });

  group('what the window holds', () {
    testWidgets('home shows Send to with the devices, and What to send '
        'with its cards; nothing else', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      for (final label in [
        'Send to',
        'What to send',
        'Files',
        'Text',
        'Settings',
        'File Syncer',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Activity'), findsNothing);
      expect(find.text('No transfers yet'), findsNothing);
      expect(find.byType(HomePanel), findsNothing);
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

    testWidgets('the bar is 53 high with a line under it, and holds the '
        'app\'s icon and name', (tester) async {
      await pump(tester);
      final bar = tester.getRect(find.byType(DeskBar));
      expect(bar.top, 0);
      expect(bar.height, kDeskBarHeight);
      expect(kDeskBarHeight, 53);
      expect(bar.width, usual.width);
      expect(
        find.descendant(
          of: find.byType(DeskBar),
          matching: find.byType(AppIcon),
        ),
        findsOneWidget,
      );
      expect(tester.getSize(find.byType(AppIcon)), const Size(28, 28));
      expect(
        tester.getTopLeft(find.text('File Syncer')).dx,
        greaterThan(tester.getRect(find.byType(AppIcon)).right),
      );
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: find.byType(DeskBar),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(decoration.color, Palette.desktopLight.bar);
      expect(
        (decoration.border! as Border).bottom.color,
        Palette.desktopLight.line,
      );
    });

    testWidgets('at 810 wide the cards stand beside the devices, a '
        'hairline between them', (tester) async {
      await pump(tester);
      final list = tester.getRect(find.byType(RecipientList));
      final cards = tester.getRect(find.byType(SendActions));
      expect(cards.left, greaterThan(list.right));
      expect(
        tester.getTopLeft(find.text('What to send')).dy,
        closeTo(tester.getTopLeft(find.text('Send to')).dy, 8),
      );
      final line = tester.getRect(find.byKey(const ValueKey('home-hairline')));
      expect(line.left, greaterThan(list.right));
      expect(line.right, lessThan(cards.left));
      // The devices have a little more of the width than the cards.
      expect(list.width, greaterThan(cards.width));
    });

    testWidgets('at 600 wide the cards are under the devices, without '
        'their heading and without the hairline', (tester) async {
      await pump(tester, size: const Size(600, 620));
      expect(
        tester.getRect(find.byType(SendActions)).top,
        greaterThan(tester.getRect(find.byType(RecipientList)).bottom),
      );
      expect(find.text('What to send'), findsNothing);
      expect(find.byKey(const ValueKey('home-hairline')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the content stands as drawn: 34 from the sides in a wide '
        'window, 42 from 1100, 22 in a compact one', (tester) async {
      await pump(tester);
      expect(tester.getTopLeft(find.text('Send to')).dx, 34);
      expect(tester.getRect(find.byType(RecipientList)).left, 34);
      expect(tester.getRect(find.byType(SendActions)).right, usual.width - 34);
      expect(
        tester.getRect(find.byType(RecipientList)).top,
        kDeskBarHeight + 30,
      );
      await pump(tester, size: const Size(1100, 735));
      expect(tester.getRect(find.byType(RecipientList)).left, 42);
      expect(
        tester.getRect(find.byType(RecipientList)).top,
        kDeskBarHeight + 40,
      );
      await pump(tester, size: const Size(420, 540));
      expect(tester.getRect(find.byType(RecipientList)).left, 22);
      expect(tester.getRect(find.byType(SendActions)).right, 420 - 22);
      expect(
        tester.getRect(find.byType(RecipientList)).top,
        kDeskBarHeight + 12,
      );
    });

    testWidgets('two panes from 760 of the window\'s width, one column '
        'under', (tester) async {
      await pump(tester, size: const Size(760, 620));
      expect(
        tester.getRect(find.byType(SendActions)).left,
        greaterThan(tester.getRect(find.byType(RecipientList)).right),
      );
      await pump(tester, size: const Size(759, 620));
      expect(
        tester.getRect(find.byType(SendActions)).top,
        greaterThan(tester.getRect(find.byType(RecipientList)).bottom),
      );
    });

    testWidgets('a compact window fills its height: the cards are at the '
        'foot, and the devices scroll inside their grid', (tester) async {
      send.rows = [
        for (var i = 0; i < 12; i++)
          DeviceChoice(
            SavedDevice(id: 'd$i', name: 'Device $i'),
            found: true,
            chosen: false,
          ),
      ];
      await pump(tester, size: smallest, wordFont: true);
      expect(tester.takeException(), isNull);
      // The cards stand at the window's foot, 12 above it.
      expect(
        tester.getRect(find.byType(SendActions)).bottom,
        closeTo(smallest.height - 12, 0.5),
      );
      for (final target in [
        find.byKey(const ValueKey('action-file')),
        find.byKey(const ValueKey('action-text')),
      ]) {
        expect(target.hitTestable(), findsOneWidget, reason: '$target');
      }
      // Not all devices fit: they scroll in their grid.
      final grid = find.byKey(const ValueKey('recipients-grid'));
      expect(
        tester.getRect(grid).bottom,
        lessThan(tester.getRect(find.byType(SendActions)).top),
      );
      final scrollable = tester.state<ScrollableState>(
        find.descendant(of: grid, matching: find.byType(Scrollable)),
      );
      expect(scrollable.position.pixels, 0);
      expect(scrollable.position.maxScrollExtent, greaterThan(0));
      await tester.drag(grid, const Offset(0, -200));
      await tester.pump();
      expect(scrollable.position.pixels, greaterThan(0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('maximized, home is centred and at most 1100 wide; the bar '
        'spans the window', (tester) async {
      // A much larger window, and one that fills a screen.
      for (final size in const [Size(1800, 900), Size(1920, 1080)]) {
        await pump(tester, size: size);
        expect(tester.takeException(), isNull, reason: '$size');
        // The panes stand 42 inside the content's edges.
        final left = tester.getRect(find.byType(RecipientList)).left - 42;
        final right = tester.getRect(find.byType(SendActions)).right + 42;
        expect(right - left, closeTo(1100, 0.01), reason: '$size: 1100 wide');
        expect(
          left,
          closeTo(size.width - right, 0.01),
          reason: '$size: in the middle',
        );
        expect(
          tester.getRect(find.byType(DeskBar)).width,
          size.width,
          reason: '$size: the bar',
        );
      }
    });

    for (final brightness in Brightness.values) {
      testWidgets('in the ${brightness.name} look home lays out without '
          'errors, on that look\'s paper', (tester) async {
        app.current = app.current.copyWith(target: phone);
        await pump(tester, size: smallest, brightness: brightness);
        app.set(problem: notFindable, hint: notificationsOff);
        await tester.pump();
        expect(tester.takeException(), isNull);
        // One strip at a time: the problem first, the hint after it.
        expect(find.text(notFindable), findsOneWidget);
        expect(find.text(notificationsOff), findsNothing);
        app.set(hint: notificationsOff);
        await tester.pump();
        expect(tester.takeException(), isNull);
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

    for (final lang in Lang.values) {
      testWidgets('the settings\' sections in "${lang.code}", in Roboto as a '
          'computer decides: tabs side by side at 420 × 540, one under the '
          'other at text ×2 at 436 × 540 where a word would not fit in a '
          'third, a sidebar at 810 × 620, which at text ×2 gives way to '
          'tabs where a word would not fit in it; no word is cut', (
        tester,
      ) async {
        app.current = app.current.copyWith(language: lang.code);
        final s = app.strings;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        Future<List<Rect>> sections(Size size, double scale) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          await pump(tester, size: size, wordFont: true);
          await openSettings(tester);
          expect(tester.takeException(), isNull, reason: '$size ×$scale');
          fit.wordsWhole(tester, '$size ×$scale', known: knownCuts);
          return [
            for (final name in [s.thisComputer, s.receivingGroup, s.general])
              tester.getRect(
                find
                    .ancestor(
                      of: find.text(name).first,
                      matching: find.byType(InkWell),
                    )
                    .first,
              ),
          ];
        }

        var tabs = await sections(const Size(420, 540), 1);
        expect([for (final tab in tabs) tab.top], everyElement(tabs[0].top));

        tabs = await sections(const Size(436, 540), 2);
        // English and Russian have a word too long for a third of the row
        // ("Receiving", "компьютер"); Serbian's fit.
        if (lang == Lang.sr) {
          expect([for (final tab in tabs) tab.top], everyElement(tabs[0].top));
        } else {
          expect(tabs[1].top, greaterThan(tabs[0].bottom));
          expect(tabs[2].top, greaterThan(tabs[1].bottom));
          expect(tabs[0].width, tabs[1].width);
        }

        tabs = await sections(const Size(810, 620), 1);
        expect(tabs[0].width, 165);
        expect(tabs[1].top, greaterThan(tabs[0].bottom));

        tabs = await sections(const Size(810, 620), 2);
        if (tabs[0].width != 165) {
          expect([for (final tab in tabs) tab.top], everyElement(tabs[0].top));
        }
      });
    }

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

    testWidgets('only the chosen section has a ground, after clicks too; '
        'the keyboard alone gets a ring', (tester) async {
      await pump(tester);
      await openSettings(tester);
      await tester.tap(find.text('Receiving').first);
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

    for (final (width, heading) in [
      (420.0, 25.0),
      (600.0, 28.8),
      (810.0, 35.0),
    ]) {
      testWidgets('the Settings heading is $heading in a ${width.round()} '
          'wide window (`preferences.css:7`)', (tester) async {
        await pump(tester, size: Size(width, 620));
        await openSettings(tester);
        final text = tester.widget<Text>(
          find.descendant(
            of: find.byType(DeskSettings),
            matching: find.text('Settings'),
          ),
        );
        expect(text.style!.fontSize, closeTo(heading, 0.001));
      });
    }

    testWidgets('each button of a section is read with the name of its row', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      await openSettings(tester);
      for (final (label, row) in [
        ('Change', 'Device name'),
        ('Add a device', 'Your devices'),
        ('Join', 'Other devices'),
        ('Start over', 'Key'),
      ]) {
        final button = find.descendant(
          of: find.widgetWithText(AppButton, label),
          matching: find.byType(TextButton),
        );
        expect(tester.getSemantics(button).label, '$label · $row');
      }
      await goTo(tester, DeskSection.receiving);
      expect(
        tester
            .getSemantics(
              find.descendant(
                of: find.widgetWithText(AppButton, 'Change'),
                matching: find.byType(TextButton),
              ),
            )
            .label,
        'Change · Receiving folder',
      );
      handle.dispose();
    });

    testWidgets('Enter in the name box saves the name', (tester) async {
      await pump(tester);
      await openSettings(tester);
      await click(tester, find.widgetWithText(AppButton, 'Change').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Work Mac');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(app.calls, ['setName Work Mac']);
      expect(find.byType(Panel), findsNothing);
    });

    testWidgets('Escape over the name box closes only the box and saves '
        'nothing; a second Escape leaves Settings', (tester) async {
      await pump(tester);
      await openSettings(tester);
      await click(tester, find.widgetWithText(AppButton, 'Change').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Work Mac');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(Panel), findsNothing);
      expect(find.byType(DeskSettings), findsOneWidget);
      expect(app.calls, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsNothing);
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
          tester.getTopLeft(find.text('This Mac').first),
          tester.getTopLeft(find.text('Receiving').first),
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
            .ancestor(
              of: find.text('This Mac').first,
              matching: find.byType(InkWell),
            )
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
      await openSettings(tester, DeskSection.receiving);
      expect(navSigns(tester), hasLength(2));
      final side = tester.getRect(find.text('When files arrive'));
      final selectSide = tester.getRect(
        find.descendant(
          of: find.byType(DeskSelect<bool>).first,
          matching: find.byType(PopupMenuButton<bool>),
        ),
      );
      expect(
        selectSide.center.dy,
        closeTo(side.center.dy, 12),
        reason: 'beside its name at 436',
      );
      expect(selectSide.left, greaterThan(side.right));

      await pump(tester, size: const Size(435, 620));
      await openSettings(tester, DeskSection.receiving);
      expect(navSigns(tester), isEmpty);
      final label = tester.getRect(find.text('When files arrive'));
      final select = tester.getRect(
        find.descendant(
          of: find.byType(DeskSelect<bool>).first,
          matching: find.byType(PopupMenuButton<bool>),
        ),
      );
      expect(select.top, greaterThanOrEqualTo(label.bottom));
      expect(select.left, label.left);
      final card = tester.getRect(
        find
            .descendant(
              of: find.byType(DeskGroup),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect(
        select.right,
        closeTo(card.right - 1 - 16, 1),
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
        'Your devices',
        'Add a device',
        'Other devices',
        'Join',
        'Key',
        'Start over',
        en.circleNote,
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Receiving folder'), findsNothing);

      await goTo(tester, DeskSection.receiving);
      for (final label in [
        'Receiving folder',
        '~/Documents/phone-screenshots',
        'Show in Finder',
        'When files arrive',
        'After saving',
        'Save automatically',
        'Just notify me',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Your devices'), findsNothing);
      expect(find.byType(DeskSelect<bool>), findsNWidgets(2));

      await goTo(tester, DeskSection.general);
      for (final label in ['Start at login', 'Language', 'System default']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(
        find.text('Quit File Syncer'),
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
              joiner: FakeJoiner(app),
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

  group('Settings from the keyboard and from the menu', () {
    /// Presses [modifier] and the comma together.
    Future<void> press(WidgetTester tester, LogicalKeyboardKey modifier) async {
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.comma);
      await tester.sendKeyUpEvent(modifier);
      await tester.pumpAndSettle();
    }

    InkWell nav(WidgetTester tester, String name) => tester.widget<InkWell>(
      find.ancestor(of: find.text(name), matching: find.byType(InkWell)).first,
    );

    testWidgets('⌘, opens the settings on a Mac, Ctrl+, on Windows', (
      tester,
    ) async {
      await pump(tester);
      await press(tester, LogicalKeyboardKey.controlLeft);
      expect(find.byType(DeskSettings), findsNothing, reason: 'not a Mac\'s');
      await press(tester, LogicalKeyboardKey.metaLeft);
      expect(find.byType(DeskSettings), findsOneWidget);
      // As from the bar: the first section, with the keyboard on its item.
      expect(find.text('Device name'), findsOneWidget);
      expect(nav(tester, 'This Mac').focusNode!.hasFocus, isTrue);
      // Open already, it stays on the section that is open.
      await goTo(tester, DeskSection.general);
      await press(tester, LogicalKeyboardKey.metaLeft);
      expect(find.text('Start at login'), findsOneWidget);
      expect(find.text('Device name'), findsNothing);

      final pcApp = FakeApp(windows: true);
      sized(tester, usual);
      await tester.pumpWidget(
        LocalizedApp(
          app: pcApp,
          phone: false,
          home: DesktopWindow(
            app: pcApp,
            send: FakeSend(pcApp),
            joiner: FakeJoiner(pcApp),
            home: r'C:\Users\me',
            windows: true,
          ),
        ),
      );
      await press(tester, LogicalKeyboardKey.metaLeft);
      expect(
        find.byType(DeskSettings),
        findsNothing,
        reason: 'the Windows key is not the PC\'s',
      );
      await press(tester, LogicalKeyboardKey.controlLeft);
      expect(find.byType(DeskSettings), findsOneWidget);
      expect(nav(tester, 'This PC').focusNode!.hasFocus, isTrue);
    });

    testWidgets('the menu\'s Settings… opens the settings', (tester) async {
      await pump(tester);
      app.fakeShell.openSettings();
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsOneWidget);
      expect(find.text('Device name'), findsOneWidget);
      expect(nav(tester, 'This Mac').focusNode!.hasFocus, isTrue);
      // Escape still leaves it.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsNothing);
    });

    testWidgets('before this computer has its key neither opens anything, '
        'and once it has one the window shows home', (tester) async {
      keyless();
      await pump(tester);
      app.fakeShell.openSettings();
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.metaLeft);
      expect(find.byType(CircleSetup), findsOneWidget);
      expect(find.byType(DeskSettings), findsNothing);
      await tester.tap(find.text('This is my first device'));
      await tester.pumpAndSettle();
      expect(find.byType(DeskHome), findsOneWidget);
      expect(find.byType(DeskSettings), findsNothing);
    });

    testWidgets('the window lets go of the menu\'s Settings… when it goes, '
        'but not of what a window after it set', (tester) async {
      await pump(tester);
      expect(app.fakeShell.onOpenSettings, isNotNull);
      await tester.pumpWidget(const SizedBox());
      expect(app.fakeShell.onOpenSettings, isNull);
      // A window in another frame takes the first one's place: the new one
      // comes before the old one goes.
      await pump(tester);
      await pumpLocalized(tester);
      app.fakeShell.openSettings();
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsOneWidget);
    });

    testWidgets('with the composer in front the menu\'s Settings… does '
        'nothing: the field keeps the keyboard and its text, and one Escape '
        'closes the composer', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      await tester.tap(find.text('Text'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Buy milk');
      await tester.pump();
      final field = tester
          .widget<EditableText>(find.byType(EditableText).last)
          .focusNode;
      expect(field.hasPrimaryFocus, isTrue);
      app.fakeShell.openSettings();
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings, skipOffstage: false), findsNothing);
      expect(field.hasPrimaryFocus, isTrue);
      expect(find.widgetWithText(TextField, 'Buy milk'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(ComposePage), findsNothing);
      expect(send.sentText, isNull, reason: 'Escape sends nothing');
      // With the window in front again, Settings… opens Settings.
      app.fakeShell.openSettings();
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsOneWidget);
    });

    testWidgets('with the send page in front the menu\'s Settings… does '
        'nothing, and the page keeps the keyboard', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      send.set(running: true);
      send.activeView = going('Pixel 8');
      send.show(going('Pixel 8'));
      await tester.pumpAndSettle();
      final focused = FocusManager.instance.primaryFocus!;
      expect(
        focused.context!.findAncestorWidgetOfExactType<SendPage>(),
        isNotNull,
        reason: 'the page has the keyboard',
      );
      app.fakeShell.openSettings();
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings, skipOffstage: false), findsNothing);
      expect(FocusManager.instance.primaryFocus, same(focused));
      // Once the page has gone, Settings… opens Settings.
      send.show(null);
      await tester.pumpAndSettle();
      app.fakeShell.openSettings();
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsOneWidget);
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

    testWidgets('before this Mac has its key, it starts no search', (
      tester,
    ) async {
      app.current = Settings(
        id: app.current.id,
        name: app.current.name,
        folder: app.current.folder,
      );
      await pump(tester);
      await leaveAndReturn(tester);
      expect(send.calls, isNot(contains('search')));
    });
  });

  group('sending', () {
    testWidgets('Files and Text are off without a target', (tester) async {
      await pump(tester);
      expect(actions(tester).onFile, isNull);
      expect(actions(tester).onText, isNull);
      await tester.tap(find.text('Files'));
      await tester.tap(find.text('Text'));
      await tester.pumpAndSettle();
      expect(app.fakeShell.calls, isEmpty);
      expect(send.calls, isEmpty);
      expect(find.byType(TextField), findsNothing, reason: 'no text box');
    });

    testWidgets('…and off with only a device of version 1 ticked', (
      tester,
    ) async {
      app.current = app.current.copyWith(target: phone);
      send.found = [
        FoundDevice(
          peer: Peer(id: phone.id, name: phone.name),
          address: Uri.parse('https://192.168.1.24:8765'),
          outdated: true,
        ),
      ];
      await pump(tester);
      expect(actions(tester).onFile, isNull);
      expect(actions(tester).onText, isNull);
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
      expect(find.text('Sending to Pixel 8'), findsOneWidget);
      expect(find.text('Next send'), findsOneWidget);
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

    testWidgets('the cards carry the design\'s pictures', (tester) async {
      await pump(tester);
      SendArt art(String key) => tester.widget<SendArt>(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(SendArt),
        ),
      );
      expect(art('action-file').kind, SendArtKind.files);
      expect(art('action-folder').kind, SendArtKind.filesAndFolders);
      expect(art('action-file').color, Palette.light.fileInk);
      expect(art('action-text').kind, SendArtKind.text);
      expect(art('action-text').color, Palette.light.textInk);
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
      await tester.tap(find.text('Files'));
      await tester.pump();
      expect(app.fakeShell.calls, ['chooseFiles']);
      // They are listed for the user to look at, not sent.
      expect(send.calls, ['prepare 2']);
      expect(send.prepared.map((f) => f.file.path), [
        '/Users/me/a.pdf',
        '/Users/me/b.pdf',
      ]);
    });

    testWidgets('a computer has three cards in one row, Files, Folder and '
        'Text, and none for Media; Folder lists the folder with where its '
        'files lie, and nothing asks which', (tester) async {
      app.current = app.current.copyWith(target: phone);
      app.fakeShell.folderPicked = [
        PickedFile(File(r'C:\Trip\a.jpg'), folder: 'Trip'),
      ];
      await pump(tester, wordFont: true);
      expect(find.byKey(const ValueKey('action-media')), findsNothing);
      final file = tester.getRect(find.byKey(const ValueKey('action-file')));
      final folder = tester.getRect(
        find.byKey(const ValueKey('action-folder')),
      );
      final text = tester.getRect(find.byKey(const ValueKey('action-text')));
      expect(folder.top, file.top);
      expect(text.top, file.top);
      expect(folder.left, greaterThan(file.right));
      expect(text.left, greaterThan(folder.right));
      await tester.tap(find.text('Folder'));
      await tester.pumpAndSettle();
      expect(find.text('What do you want to send?'), findsNothing);
      expect(app.fakeShell.calls, ['chooseFolderToSend']);
      expect(send.calls, ['prepare 1']);
      expect(send.prepared.single.folder, 'Trip');
      send.calls.clear();
      app.fakeShell.folderPicked = [];
      await tester.tap(find.text('Folder'));
      await tester.pumpAndSettle();
      expect(send.calls, ['nothingInFolder']);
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

    testWidgets('resizing from 810 to 599, 420 and back during a send keeps '
        'the send, its page and the ticks, and Stop can be hit at each '
        'width', (tester) async {
      const pc = SavedDevice(id: 'pc2', name: 'PC');
      app.current = app.current.copyWith(targets: [phone, pc]);
      send.rows = [
        const DeviceChoice(phone, found: true, chosen: true),
        const DeviceChoice(pc, found: true, chosen: true),
        const DeviceChoice(
          SavedDevice(id: 'ipad', name: 'iPad'),
          found: true,
          chosen: false,
        ),
      ];
      await pump(tester);
      // A send to both ticked devices.
      final both = SendView(
        targets: const ['Pixel 8', 'PC'],
        files: const [FileView(name: 'a.pdf', bytes: 1200000)],
        phase: SendPhase.underWay,
        devices: [
          for (final name in ['Pixel 8', 'PC'])
            DeviceView(
              name: name,
              stage: DeviceStage.underWay,
              step: SendStage.sending,
            ),
        ],
        id: 'one',
      );
      send.set(running: true);
      send.activeView = both;
      send.show(both);
      await tester.pumpAndSettle();
      // One page of the send, whether on the screen or under another, and
      // always the same: what it shows, and which device, stay.
      final page = find.byType(SendPage, skipOffstage: false);
      final state = tester.state(page);
      // Across the window's compact layout (under 680) and the page's own
      // two panes (from 600).
      for (final width in [810.0, 599.0, 420.0, 810.0]) {
        tester.view.physicalSize = Size(width, usual.height);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$width');
        expect(page, findsOneWidget, reason: '$width: one page');
        expect(tester.state(page), same(state), reason: '$width: the page');
        expect(
          find
              .widgetWithText(TextButton, app.strings.stopSending)
              .hitTestable(),
          findsOneWidget,
          reason: '$width: Stop',
        );
      }
      expect(
        send.calls,
        isEmpty,
        reason: 'nothing was stopped, hidden, ticked or chosen',
      );
      expect(app.calls, isEmpty, reason: 'the targets were not set again');
      expect(app.settings.targets, [phone, pc]);
      // Under the page the ticks are as they were.
      send.show(null);
      await tester.pumpAndSettle();
      final ticked = [
        for (final row in tester.widgetList<RecipientTile>(
          find.byType(RecipientTile),
        ))
          if (row.choice.chosen) row.choice.device.id,
      ];
      expect(ticked, [phone.id, pc.id]);
    });

    testWidgets('a tap on a panel opens the page of the send it is '
        'about', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      send.set(running: true);
      send.activeView = going('Pixel 8');
      await tester.pump();
      await tester.tap(find.text('Sending to Pixel 8'));
      expect(send.calls, ['showCurrent']);
    });

    testWidgets('Send file cancelled sends nothing', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      await tester.tap(find.text('Files'));
      await tester.pump();
      expect(app.fakeShell.calls, ['chooseFiles']);
      expect(send.calls, isEmpty);
    });

    testWidgets('Send text says where the text goes, and opens with the text '
        'that was not sent', (tester) async {
      app.current = app.current.copyWith(target: phone);
      send.unsent = 'Buy milk';
      await pump(tester);
      await tester.tap(find.text('Text'));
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
      await tester.tap(find.text('Text'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(NameChip, 'Pixel 8'), findsOneWidget);
      expect(find.widgetWithText(NameChip, 'PC'), findsOneWidget);
    });

    testWidgets('Send text opens the composer and sends what it gives back, '
        'with the draft it showed', (tester) async {
      app.current = app.current.copyWith(target: phone);
      send.unsent = 'draft';
      await pump(tester);
      await tester.tap(find.text('Text'));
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
      await tester.tap(find.text('Text'));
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
      await tester.tap(find.text('Text'));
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
      await tester.tap(find.text('Text'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(send.calls, isEmpty);
    });
  });

  group('this Mac', () {
    testWidgets('This device shows the name and changes it in a box', (
      tester,
    ) async {
      app.current = app.current.copyWith(name: "Jordan's MacBook Pro");
      await pump(tester);
      await openSettings(tester, DeskSection.device);
      expect(inCards("Jordan's MacBook Pro"), findsOneWidget);
      expect(inCards('Device name'), findsOneWidget);
      expect(find.byType(TextField), findsNothing, reason: 'no field on it');
      await click(tester, find.widgetWithText(AppButton, 'Change').first);
      await tester.pumpAndSettle();
      expect(find.byType(Panel), findsOneWidget);
      expect(
        find.widgetWithText(TextField, "Jordan's MacBook Pro"),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'Work Mac');
      await tester.pump();
      await tester.tap(find.widgetWithText(AppButton, 'Save'));
      await tester.pumpAndSettle();
      expect(app.calls, ['setName Work Mac']);
      expect(find.byType(Panel), findsNothing);
    });

    testWidgets('leaving the name box changes nothing', (tester) async {
      await pump(tester);
      await openSettings(tester, DeskSection.device);
      await click(tester, find.widgetWithText(AppButton, 'Change').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Work Mac');
      await tester.tap(find.widgetWithText(AppButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(app.calls, isEmpty);
      expect(find.byType(Panel), findsNothing);
      expect(inCards('MacBook Pro'), findsOneWidget);
    });

    testWidgets('Add a device opens its box over the window; leaving it '
        'closes adding', (tester) async {
      await pump(tester);
      await openSettings(tester, DeskSection.device);
      await click(tester, find.widgetWithText(AppButton, 'Add a device'));
      await tester.pumpAndSettle();
      expect(find.byType(Panel), findsOneWidget);
      expect(app.calls, ['openAdding']);
      expect(find.text('418 205'), findsOneWidget);
      await tester.tap(find.widgetWithText(AppButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(Panel), findsNothing);
      expect(app.calls, ['openAdding', 'closeAdding']);
    });

    testWidgets('Join asks for the digits at once while the last search '
        'found none of this Mac\'s devices', (tester) async {
      send.found = [found('old', 'Pixel 6', outdated: true)];
      await pump(tester);
      await openSettings(tester, DeskSection.device);
      await click(tester, find.widgetWithText(AppButton, 'Join'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Join other devices'), findsOneWidget);
    });

    testWidgets('the warning names the number of devices and Cancel leaves '
        'the key as it was', (tester) async {
      // A device of version 1 is not one of its devices: it is not left.
      send.found = [
        found('p1', 'Pixel 8'),
        found('tab3', 'iPad'),
        found('old', 'Pixel 6', outdated: true),
      ];
      final key = app.current.key;
      await pump(tester);
      await openSettings(tester, DeskSection.device);
      await click(tester, find.widgetWithText(AppButton, 'Join'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This device will leave its 2 devices and join the new ones.',
        ),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.widgetWithText(AppButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(Panel), findsNothing);
      expect(joiner.typed, isEmpty);
      expect(app.calls, isEmpty);
      expect(app.current.key, key);

      // Continue goes on to the digits.
      await click(tester, find.widgetWithText(AppButton, 'Join'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppButton, 'Continue'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('with the system\'s language chosen, a change of the '
        'system\'s language while the app runs is in the window at once', (
      tester,
    ) async {
      tester.platformDispatcher.localesTestValue = const [Locale('en')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      app = FakeApp(
        systemLanguages: () => [
          for (final locale in tester.platformDispatcher.locales)
            locale.languageCode,
        ],
      )..current = app.current.copyWith(language: null);
      send = FakeSend(app);
      joiner = FakeJoiner(app);
      await pumpLocalized(tester);
      await tester.pumpAndSettle();
      expect(find.text(en.sendFiles), findsOneWidget);

      tester.platformDispatcher.localesTestValue = const [Locale('sr')];
      await tester.pumpAndSettle();
      expect(find.text(sr.sendFiles), findsOneWidget);
      expect(find.text(en.sendFiles), findsNothing);
      expect(app.fakeShell.menus.last, Lang.sr);
    });

    testWidgets('Start over asks first; Cancel keeps the key', (tester) async {
      final key = app.current.key;
      await pump(tester);
      await openSettings(tester, DeskSection.device);
      await click(tester, find.widgetWithText(AppButton, 'Start over'));
      await tester.pumpAndSettle();
      expect(
        find.text('Every other device will have to be added again.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(AppButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(app.calls, isEmpty);
      expect(app.current.key, key);
      await click(tester, find.widgetWithText(AppButton, 'Start over'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(Panel),
          matching: find.widgetWithText(AppButton, 'Start over'),
        ),
      );
      await tester.pumpAndSettle();
      expect(app.calls, ['startOver']);
      expect(app.current.key, isNot(key));
    });

    testWidgets('Start over says what it did, under the card of this '
        'computer, as a check for updates does under its own; a Start '
        'over given up says nothing', (tester) async {
      const done = 'New key made. Add your other devices again.';
      await pump(tester);
      await openSettings(tester, DeskSection.device);
      await click(tester, find.widgetWithText(AppButton, 'Start over'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.text(done), findsNothing);

      await click(tester, find.widgetWithText(AppButton, 'Start over'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(Panel),
          matching: find.widgetWithText(AppButton, 'Start over'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(done), findsOneWidget);
      // Between the card and the note under it, with the sign of what
      // went well.
      expect(
        tester.getRect(find.text(done)).top,
        greaterThan(tester.getRect(find.text('Start over')).bottom),
      );
      expect(
        tester.getRect(find.text(done)).bottom,
        lessThan(tester.getRect(find.text(en.circleNote)).top),
      );
      final row = find.ancestor(
        of: find.text(done),
        matching: find.byType(Row),
      );
      expect(
        find.descendant(of: row.first, matching: find.byType(SymbolIcon)),
        findsOneWidget,
      );
      // And it is said when it appears.
      expect(
        tester.getSemantics(find.text(done)),
        isSemantics(label: done, isLiveRegion: true),
      );
    });

    // Review Focus 3, and the window of the brief's own test, which named
    // 460: the three rows, and what each opens, at the smallest window and
    // the usual one, in each language, with the system's text as it is and
    // twice as large, and a name of 30 letters.
    for (final size in const [smallest, usual]) {
      for (final code in ['en', 'ru', 'sr']) {
        for (final scale in [1.0, 2.0]) {
          testWidgets('the window has the three rows, in "$code" at '
              '${size.width.round()} × ${size.height.round()} and text '
              '×$scale, without overflow, and so has what they open', (
            tester,
          ) async {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            final long = 'W' * 30;
            app.current = app.current.copyWith(language: code, name: long);
            send.found = [found('p1', long), found('tab3', 'iPad')];
            final s = app.strings;
            sized(tester, size);
            await tester.pumpWidget(
              LocalizedApp(app: app, phone: false, home: window()),
            );
            await tester.pumpAndSettle();
            void holds(String where) {
              expect(tester.takeException(), isNull, reason: where);
              fit.wordsWhole(tester, where, known: knownCuts);
            }

            Future<void> reachable(String label) => fit.reachable(
              tester,
              find.widgetWithText(AppButton, label).last,
              size,
              label,
            );
            void whole(String text) =>
                fit.whole(tester, find.text(text).last, text);
            // A button of the section, scrolled to first where the section
            // scrolls.
            Future<void> press(String label) async {
              final button = find.widgetWithText(AppButton, label).last;
              await tester.ensureVisible(button);
              await tester.pumpAndSettle();
              await tester.tap(button);
              await tester.pumpAndSettle();
            }

            await tester.tap(find.text(s.settings));
            await tester.pumpAndSettle();
            holds('this device');
            for (final label in [s.yourDevices, s.otherDevices, s.keyLabel]) {
              whole(label);
            }
            for (final label in [
              s.addDevice,
              s.joinButton,
              s.startOverButton,
            ]) {
              await reachable(label);
            }
            whole(s.circleNote);

            // Add a device: open, then each way it ends.
            await press(s.addDevice);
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
              if (state == JoinHostState.tooManyTries) {
                whole(s.addingStrangers);
              }
              await reachable(s.done);
            }
            await press(s.done);

            // The warning, then the digits.
            await press(s.joinButton);
            holds('the warning');
            whole(s.leaveWarning(2));
            await reachable(s.continueButton);
            await reachable(s.cancel);
            await press(s.continueButton);
            holds('joining');
            whole(s.joinText);
            await fit.reachable(tester, find.byType(TextField), size, 'field');
            await reachable(s.cancel);
            await press(s.cancel);

            // Start over.
            await press(s.startOverButton);
            holds('start over');
            whole(s.startOverWarning);
            await reachable(s.startOverButton);
            await reachable(s.cancel);
            holds('start over, reached');
            await press(s.startOverButton);
            holds('started over');
            whole(s.startOverDone);
          });
        }
      }
    }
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
      expect(inCards('~'), findsOneWidget);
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
      expect(shown.size.height, greaterThan(14 * 1.45 * 2 - 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Receiving: the folder, Change and Show in Finder', (
      tester,
    ) async {
      await pump(tester);
      await openSettings(tester, DeskSection.receiving);
      final card = tester.getRect(
        find
            .descendant(
              of: find.byType(DeskGroup),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final title = tester.getRect(find.text('Receiving folder'));
      final path = tester.getRect(find.text('~/Documents/phone-screenshots'));
      final change = tester.getRect(find.widgetWithText(AppButton, 'Change'));
      final show = tester.getRect(
        find.widgetWithText(AppButton, 'Show in Finder'),
      );
      // The card's line and its 19 of room (810 wide), then the words.
      expect(title.left, card.left + 1 + 19);
      expect(
        tester.widget<Text>(find.text('Receiving folder')).style!.fontSize,
        12,
      );
      expect(path.top, greaterThanOrEqualTo(title.bottom));
      expect(
        symbolsOf(tester, find.text('~/Documents/phone-screenshots')),
        contains(Symbol.folder),
      );
      expect(path.left, greaterThan(title.left), reason: 'after its folder');
      // The two ways stand under the path, side by side: the button, then
      // the link with its arrow after the words.
      expect(change.top, greaterThanOrEqualTo(path.bottom));
      expect(show.top, closeTo(change.top, 8));
      expect(show.left, greaterThan(change.right));
      expect(
        tester
            .widgetList<SymbolIcon>(
              find.descendant(
                of: find.widgetWithText(AppButton, 'Show in Finder'),
                matching: find.byType(SymbolIcon),
              ),
            )
            .map((icon) => icon.symbol),
        [Symbol.arrowRight],
      );
      expect(
        tester.getRect(find.text('When files arrive')).top,
        greaterThan(show.bottom),
      );
      expect(find.byType(DeskSelect<bool>), findsNWidgets(2));
    });

    testWidgets('Change calls chooseFolder and the new folder appears', (
      tester,
    ) async {
      await pump(tester);
      await openSettings(tester, DeskSection.receiving);
      app.nextFolder = '/Users/me/Pictures/From phone';
      await click(tester, find.widgetWithText(AppButton, 'Change'));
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

  testWidgets('files that were saved are said in a panel, and once that was '
      'shown long enough it is gone', (tester) async {
    final at = DateTime(2026, 11, 29, 14);
    app.lastEnded = Arrival(
      from: 'Pixel 8',
      count: 1,
      bytes: 1200000,
      over: true,
      ok: true,
      saved: 1,
      ended: at,
      files: const [FileView(name: 'a.pdf', bytes: 1200000)],
    );
    await pump(tester);
    expect(find.text('Files saved'), findsOneWidget);
    expect(card(tester).tone, PanelTone.good);
    app.gone = at;
    app.set();
    await tester.pump();
    expect(find.byType(HomePanel), findsNothing);
  });

  group('the tutorial', () {
    const help = 'How to use File Syncer';

    Finder button(String label) => find.widgetWithText(AppButton, label);

    testWidgets('the ? in the bar, before Settings, opens it, and nothing '
        'plays or turns', (tester) async {
      final player = fakeFilm();
      await pump(tester);
      final mark = find.descendant(
        of: find.byType(DeskBar),
        matching: find.byTooltip(help),
      );
      expect(mark, findsOneWidget);
      expect(
        tester
            .widget<SymbolIcon>(
              find.descendant(of: mark, matching: find.byType(SymbolIcon)),
            )
            .symbol,
        Symbol.help,
      );
      final settings = tester.getRect(
        find.widgetWithText(BarButton, 'Settings'),
      );
      final box = tester.getRect(mark);
      expect(box.right, lessThanOrEqualTo(settings.left));
      expect(box.center.dy, settings.center.dy);
      await tester.tap(mark);
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsOneWidget);
      expect(player.calls, ['open']);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsNothing);
      expect(find.text('Files'), findsOneWidget);
    });

    testWidgets('a Mac keeps the ? in its bar in Settings too', (tester) async {
      await pump(tester);
      await openSettings(tester);
      expect(
        find.descendant(
          of: find.byType(DeskBar),
          matching: find.byTooltip(help),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the first start\'s card offers it, before the two ways', (
      tester,
    ) async {
      final player = fakeFilm();
      keyless();
      await pump(tester);
      await tester.tap(button('Watch how it works · 1 min'));
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsOneWidget);
      expect(player.calls, ['open']);
      expect(app.calls, isEmpty);
    });

    testWidgets('General has Check connection under it, which opens its '
        'page', (tester) async {
      await pump(tester);
      await openSettings(tester, DeskSection.general);
      final check = find.descendant(
        of: find.byType(DeskGroup).first,
        matching: button('Check connection'),
      );
      expect(check, findsOneWidget);
      expect(
        tester.getRect(check).top,
        greaterThan(
          tester.getRect(button('How to use File Syncer (video)')).bottom,
        ),
      );
      await tester.ensureVisible(check);
      await click(tester, check);
      await tester.pumpAndSettle();
      expect(find.byType(ConnectionPage), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(ConnectionPage), findsNothing);
    });

    testWidgets('General has a row for it: a button with its words', (
      tester,
    ) async {
      final player = fakeFilm();
      await pump(tester);
      await openSettings(tester, DeskSection.general);
      final play = find.descendant(
        of: find.byType(DeskGroup).first,
        matching: button('How to use File Syncer (video)'),
      );
      expect(play, findsOneWidget);
      expect(tester.widget<AppButton>(play).symbol, Symbol.play);
      // Under the language and the login switch, at the start of its row.
      expect(
        tester.getRect(play).top,
        greaterThan(tester.getRect(find.text('Start at login')).bottom),
      );
      expect(
        tester.getRect(play).left,
        tester.getRect(find.text('Start at login')).left,
      );
      await click(tester, play);
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsOneWidget);
      expect(player.calls, ['open']);
    });

    for (final lang in Lang.values) {
      testWidgets('in ${lang.code} at text ×2 in a 420 × 540 window: the '
          'card of the first start, the bar and the row keep their words '
          'whole and take their clicks', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        const size = Size(420, 540);
        keyless(language: lang.code);
        final s = app.strings;
        await pump(tester, size: size, wordFont: true);
        expect(tester.takeException(), isNull);
        await fit.reachable(tester, button(s.watchTutorial), size, 'watch');
        fit.wordsWhole(tester, 'the first start', known: knownCuts);

        app.current = app.current.copyWith(key: testKey.encode());
        app.set();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await fit.reachable(
          tester,
          find.byTooltip(s.tutorialTitle),
          size,
          'help',
        );
        await fit.reachable(
          tester,
          find.widgetWithText(BarButton, s.settings),
          size,
          'Settings',
        );
        await openSettings(tester, DeskSection.general);
        expect(tester.takeException(), isNull);
        await fit.reachable(tester, button(s.tutorialRow), size, 'the row');
        fit.wordsWhole(tester, 'General', known: knownCuts);
      });
    }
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

    testWidgets('General: language and login in a card, Updates headed over a '
        'card of its own; a Mac has no Quit', (tester) async {
      sized(tester, usual);
      await tester.pumpWidget(
        Device(
          phone: false,
          child: MaterialApp(
            theme: appTheme(Brightness.light, desktop: true),
            home: DesktopWindow(
              app: app,
              send: send,
              joiner: FakeJoiner(app),
              home: '/Users/me',
              updater: FakeUpdater(),
            ),
          ),
        ),
      );
      await openSettings(tester, DeskSection.general);
      final cards = find.byType(DeskGroup);
      expect(cards, findsNWidgets(2));
      for (final label in ['Language', 'System default', 'Start at login']) {
        expect(
          find.descendant(of: cards.first, matching: find.text(label)),
          findsOneWidget,
          reason: label,
        );
      }
      expect(
        find.descendant(of: cards.last, matching: find.text('Updates')),
        findsOneWidget,
        reason: 'the title belongs to the second card',
      );
      expect(
        find.descendant(of: cards.last, matching: find.byType(DeskUpdateRow)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: cards.last,
          matching: find.text('Check for updates automatically'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: cards.first, matching: find.text('Updates')),
        findsNothing,
      );
      expect(find.widgetWithText(AppButton, 'Quit File Syncer'), findsNothing);
      // The section's heading stands over the first card.
      expect(
        tester.getRect(find.text('General').last).bottom,
        lessThan(tester.getRect(cards.first).top + 1),
      );
    });

    testWidgets('the language can be changed in the window', (tester) async {
      await pumpLocalized(tester);
      await openSettings(tester, DeskSection.general);
      await choose<String>(tester, 'Language', 'Srpski');
      expect(app.calls, ['setLanguage sr']);
      expect(find.text('Podešavanja'), findsOneWidget);
      expect(inCards('Srpski'), findsOneWidget);
      await choose<String>(tester, 'Jezik', 'Kao u sistemu');
      expect(app.calls.last, 'setLanguage null');
      expect(find.text('Settings'), findsOneWidget);
    });
  });

  group('the panels', () {
    const far = Transfer(
      done: 4200000000,
      total: 10000000000,
      speed: 31000000,
      left: Duration(minutes: 3, seconds: 10),
    );

    testWidgets('while a send runs its panel shows how far it is; stopping '
        'it is on its page, not on home', (tester) async {
      await pump(tester);
      send.set(running: true);
      send.activeView = going('Pixel 8', progress: far);
      await tester.pump();
      expect(card(tester).fraction, 0.42);
      expect(card(tester).tone, PanelTone.outgoing);
      expect(find.text('42%'), findsOneWidget);
      expect(find.text('Stop sending'), findsNothing);
    });

    testWidgets('before there is anything to measure the panel has no bar', (
      tester,
    ) async {
      await pump(tester);
      send.set(running: true);
      send.activeView = going('Pixel 8', step: SendStage.looking);
      await tester.pump();
      expect(card(tester).fraction, isNull);
      expect(find.byKey(const ValueKey('panel-bar')), findsNothing);
    });

    testWidgets('while files arrive their panel shows how far they are, and '
        'opens their page', (tester) async {
      await pump(tester);
      app.arriving = const Transfer(done: 1000000000, total: 4000000000);
      app.set(receiving: 'Receiving file 1 of 2…');
      await tester.pump();
      expect(card(tester).fraction, 0.25);
      expect(card(tester).tone, PanelTone.incoming);
      expect(find.text('Stop receiving'), findsNothing);
      await tester.tap(find.byType(HomePanel));
      expect(app.calls, contains('showArrival'));
    });

    testWidgets('when a send is over its panel is gone', (tester) async {
      await pump(tester);
      send.set(running: true);
      send.activeView = going('Pixel 8', progress: far);
      await tester.pump();
      expect(find.byType(HomePanel), findsOneWidget);
      send.activeView = null;
      send.set(
        running: false,
        lastSent: ('Sent 1 to Pixel 8.', DateTime(2026, 12, 2, 10)),
      );
      await tester.pump();
      expect(find.byType(HomePanel), findsNothing);
      expect(find.text('Sent 1 to Pixel 8.'), findsNothing);
    });

    testWidgets('a computer with nothing going on has no panel and no '
        'Activity', (tester) async {
      await pump(tester);
      expect(find.byType(HomePanel), findsNothing);
      expect(find.byType(ProblemStrip), findsNothing);
      expect(find.text('No transfers yet'), findsNothing);
    });

    testWidgets('each direction has its panel and its colour: sending, '
        'receiving, what was saved, what did not go', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      app.set(receiving: 'Receiving file 2 of 5…');
      await tester.pump();
      expect(card(tester).tone, PanelTone.incoming);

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
      expect(card(tester).tone, PanelTone.good);

      send.set(running: true);
      send.activeView = going('Pixel 8');
      await tester.pump();
      expect(find.text('Sending to Pixel 8'), findsOneWidget);
      expect(panels(tester).first.tone, PanelTone.outgoing);

      app
        ..lastEnded = null
        ..set();
      send.activeView = null;
      send.unsentView = const SendView(
        targets: ['Pixel 8'],
        files: [FileView(name: 'a.pdf', bytes: 1200000)],
        phase: SendPhase.over,
        devices: [DeviceView(name: 'Pixel 8', stage: DeviceStage.failed)],
      );
      send.set(running: false);
      await tester.pump();
      expect(find.text('Delivery incomplete'), findsOneWidget);
      expect(card(tester).tone, PanelTone.held);
      await tester.tap(find.byType(HomePanel));
      expect(send.calls, contains('showUndelivered'));
    });

    testWidgets('the computer shows a problem in a strip above the panels, '
        'and the notifications hint when there is no problem', (tester) async {
      app.current = app.current.copyWith(target: phone);
      send.waits = const Waiting(
        targets: ['Pixel 8'],
        count: 1,
        left: Duration(minutes: 9),
      );
      await pump(tester);
      app.set(problem: 'Port 8765 is in use.', hint: notificationsOff);
      await tester.pump();
      final top = tester.getRect(find.byType(HomePanel)).top;
      expect(find.text('Port 8765 is in use.'), findsOneWidget);
      expect(find.text(notificationsOff), findsNothing);
      expect(
        tester.getRect(find.text('Port 8765 is in use.')).bottom,
        lessThan(top),
      );
      expect(tester.takeException(), isNull, reason: 'still fits the window');
      app.set(hint: notificationsOff);
      await tester.pump();
      expect(find.text(notificationsOff), findsOneWidget);
      expect(
        tester.getRect(find.text(notificationsOff)).bottom,
        lessThan(tester.getRect(find.byType(HomePanel)).top),
      );
      app.set();
      await tester.pump();
      expect(find.byType(ProblemStrip), findsNothing);
      expect(find.byType(HomePanel), findsOneWidget);
    });

    testWidgets('two panels stand beside each other at 810 wide and under '
        'each other at 420', (tester) async {
      app.current = app.current.copyWith(target: phone);
      send.set(running: true);
      send.activeView = going('Pixel 8', progress: far);
      app.arriving = const Transfer(done: 1000000000, total: 4000000000);
      app.set(receiving: 'Receiving file 1 of 2…');
      await pump(tester);
      Rect box(String id) => tester.getRect(find.byKey(ValueKey('panel-$id')));
      expect(box('receiving').left, greaterThan(box('sending').right));
      expect(box('receiving').top, box('sending').top);
      expect(
        box('sending').bottom,
        lessThan(tester.getRect(find.byType(RecipientList)).top),
      );
      await pump(tester, size: smallest);
      expect(box('receiving').top, greaterThan(box('sending').bottom));
      expect(tester.takeException(), isNull);
    });

    for (final code in ['ru', 'sr']) {
      testWidgets('everything above the devices at text x2 in "$code" in a '
          '420 x 540 window: a problem, something unsent and a wait with '
          'long names; the panels and Files can be reached', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        app.current = app.current.copyWith(language: code, target: phone);
        final s = app.strings;
        send.waits = Waiting(
          targets: const [
            'Windows laptop of the second floor office',
            'Office laptop with a very long device name',
            "Jordan's MacBook Pro",
          ],
          count: 12,
          left: const Duration(minutes: 10),
          since: DateTime(2026, 12, 3, 10),
          vpn: true,
          have: const ['Pixel 8'],
        );
        send.unsentView = const SendView(
          targets: ['Office laptop with a very long device name'],
          files: [FileView(name: 'a.pdf', bytes: 1200000)],
          phase: SendPhase.over,
          devices: [
            DeviceView(
              name: 'Office laptop with a very long device name',
              stage: DeviceStage.failed,
            ),
          ],
        );
        app.set(problem: s.computerNotFindable, hint: s.notificationsOff);
        await pumpLocalized(tester, size: smallest);
        expect(tester.takeException(), isNull);
        fit.wordsWhole(tester, 'here', known: knownCuts);
        for (final target in [
          find.byKey(const ValueKey('panel-unsent')),
          find.byKey(const ValueKey('panel-waiting')),
          find.text(s.sendFiles),
        ]) {
          await fit.reachable(tester, target, smallest, '$target');
        }
        await tester.ensureVisible(find.byKey(const ValueKey('panel-waiting')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('panel-waiting')));
        expect(send.calls, contains('showWaiting'));
        expect(tester.takeException(), isNull);
        fit.wordsWhole(tester, 'here', known: knownCuts);
      });
    }

    testWidgets('a send that went well leaves nothing on home', (tester) async {
      send.latestView = finished('Pixel 8');
      send.latestShowable = true;
      await pump(tester);
      expect(find.byType(HomePanel), findsNothing);
      expect(find.text('Files sent'), findsNothing);
      expect(find.text('Itinerary.pdf'), findsNothing);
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
        s.sendFolder,
        s.sendTextButton,
        s.settings,
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }

      app.set(problem: s.computerNotFindable, hint: s.notificationsOff);
      send.noticeLine = s.notFoundVpn('W' * 30);
      send.set();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text(s.notFoundVpn('W' * 30)), findsOneWidget);
      // Everything on home is reachable by scrolling.
      await tester.ensureVisible(find.text(s.computerNotFindable));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text(s.sendFiles));
      await tester.pump();

      await tester.tap(find.text(s.settings));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(s.backToHome), findsOneWidget);
      // The three tabs stand side by side, or one under the other where a
      // word of one would not fit in a third of the row: the test font is
      // near twice as wide as a computer's (in Roboto they stand side by
      // side: "the settings' tabs ..." below). In the window either way.
      final tabs = [
        for (final name in [s.thisComputer, s.receivingGroup, s.general])
          tester.getRect(
            find
                .ancestor(
                  of: find.text(name).first,
                  matching: find.byType(InkWell),
                )
                .first,
          ),
      ];
      if (tabs[0].top == tabs[1].top) {
        expect(tabs[1].top, tabs[2].top);
      } else {
        expect(tabs[1].top, greaterThan(tabs[0].bottom));
        expect(tabs[2].top, greaterThan(tabs[1].bottom));
      }
      for (final tab in tabs) {
        expect(tab.right, lessThanOrEqualTo(smallest.width));
      }

      for (final (section, labels) in [
        (
          DeskSection.device,
          [s.deviceName, s.yourDevices, s.otherDevices, s.keyLabel],
        ),
        (
          DeskSection.receiving,
          [s.receivingFolder, s.showInFinder, s.whenFilesArrive, s.afterSaved],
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
      for (final label in [s.change, s.addDevice, s.startOverButton]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text(s.joinButton), findsWidgets);
    });
  }

  // Send file and Send text show their words whole, as the design lets
  // them wrap with no line limit; the cards grow to hold them.
  for (final windows in [false, true]) {
    for (final code in ['en', 'ru', 'sr']) {
      for (final size in [smallest, usual]) {
        for (final scale in [1.0, 2.0]) {
          testWidgets('Send file and Send text are whole in "$code" on '
              '${windows ? 'Windows' : 'a Mac'} at ${size.width.round()} x '
              '${size.height.round()}, text x$scale', (tester) async {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            final pcApp = FakeApp(windows: windows);
            pcApp.current = pcApp.current.copyWith(language: code);
            final pcSend = FakeSend(pcApp);
            pcSend.rows = const [
              DeviceChoice(phone, found: true, chosen: true),
            ];
            final s = pcApp.strings;
            sized(tester, size);
            await tester.pumpWidget(
              LocalizedApp(
                app: pcApp,
                phone: false,
                home: DesktopWindow(
                  app: pcApp,
                  send: pcSend,
                  joiner: FakeJoiner(pcApp),
                  home: windows ? r'C:\Users\me' : '/Users/me',
                  windows: windows,
                  updater: FakeUpdater(),
                ),
              ),
            );
            expect(tester.takeException(), isNull, reason: 'overflow');
            fit.wordsWhole(tester, 'overflow', known: knownCuts);
            for (final label in [s.sendFiles, s.sendFolder, s.sendTextButton]) {
              final words = find.descendant(
                of: find.byType(SendActions),
                matching: find.text(label),
              );
              expect(words, findsOneWidget, reason: label);
              // Guards against a line limit coming back; the real check
              // that the room is enough is the sweep below.
              final shown = tester.renderObject<RenderParagraph>(words);
              expect(
                shown.didExceedMaxLines,
                isFalse,
                reason: '$label has no line limit that cuts it',
              );
              final shownBoxes = shown.getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: label.length),
              );
              expect(
                shownBoxes,
                isNotEmpty,
                reason: '$label has boxes for all its letters',
              );
              await fit.reachable(tester, words, size, label);
            }
            for (final key in ['action-file', 'action-text']) {
              await fit.reachable(tester, find.byKey(ValueKey(key)), size, key);
            }
            await fit.reachable(
              tester,
              find.text(s.settings),
              size,
              'Settings',
            );
            await fit.reachable(
              tester,
              find.text('Pixel 8'),
              size,
              'the device',
            );
            fit.notCutToNothing(tester, find.text('Pixel 8'), 'the device');
            expect(tester.takeException(), isNull, reason: 'after reaching');
            fit.wordsWhole(tester, 'after reaching', known: knownCuts);
          });
        }
      }
    }
  }

  for (final code in ['en', 'ru', 'sr']) {
    testWidgets('in "$code" with the system\'s text twice as large, nothing '
        'overflows at 420 x 540 on home or in any section', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      app.current = app.current.copyWith(
        language: code,
        name: 'W' * 30,
        target: SavedDevice(id: 'w1', name: 'W' * 30),
        folder: '/Users/me/${'long-folder-name/' * 8}',
      );
      send.rows = [
        DeviceChoice(
          SavedDevice(id: 'w1', name: 'W' * 30),
          found: true,
          chosen: true,
        ),
        const DeviceChoice(phone, found: false, chosen: false),
      ];
      final s = app.strings;
      await pumpLocalized(tester, size: smallest);
      expect(tester.takeException(), isNull, reason: 'home');
      fit.wordsWhole(tester, 'home', known: knownCuts);
      app.set(problem: s.computerNotFindable, hint: s.notificationsOff);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'home with news');
      fit.wordsWhole(tester, 'home with news', known: knownCuts);
      await tester.tap(find.text(s.settings));
      await tester.pumpAndSettle();
      for (final section in DeskSection.values) {
        await goTo(tester, section);
        expect(tester.takeException(), isNull, reason: section.name);
        fit.wordsWhole(tester, section.name, known: knownCuts);
      }
    });
  }

  // Review Focus 3: the three sections and the name box, in each language,
  // at the smallest and the usual window, with the system's text as it is
  // and twice as large, a 30-letter name and a long folder.
  for (final code in ['en', 'ru', 'sr']) {
    // 436 to 470 is just above the width where the rows stack.
    for (final size in [
      smallest,
      const Size(436, 540),
      const Size(450, 540),
      const Size(470, 540),
      usual,
    ]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('every section and the name box hold in "$code" at '
            '${size.width.round()} x ${size.height.round()}, text x$scale', (
          tester,
        ) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final pcApp = FakeApp(windows: true);
          pcApp.current = pcApp.current.copyWith(
            language: code,
            name: 'W' * 30,
            folder: 'C:\\Users\\me\\${'long-folder-name\\' * 8}',
          );
          final s = pcApp.strings;
          var quits = 0;
          sized(tester, size);
          await tester.pumpWidget(
            LocalizedApp(
              app: pcApp,
              phone: false,
              home: DesktopWindow(
                app: pcApp,
                send: FakeSend(pcApp),
                joiner: FakeJoiner(pcApp),
                home: r'C:\Users\me',
                windows: true,
                updater: FakeUpdater(),
                onQuit: () => quits++,
              ),
            ),
          );
          await tester.tap(find.text(s.settings));
          await tester.pumpAndSettle();

          Future<void> reachable(Finder finder, String reason) =>
              fit.reachable(tester, finder, size, reason);
          void whole(Finder finder, String reason) =>
              fit.whole(tester, finder, reason);

          final stacked = size.width <= 435;
          Rect rectOf(Finder f) => tester.getRect(f.first);

          // This device.
          await goTo(tester, DeskSection.device, of: pcApp);
          expect(tester.takeException(), isNull, reason: 'device');
          fit.wordsWhole(tester, 'device', known: knownCuts);
          whole(find.text('W' * 30), 'the name');
          for (final change
              in find.widgetWithText(AppButton, s.change).evaluate()) {
            await reachable(find.byWidget(change.widget), 'Change');
          }
          for (final label in [s.addDevice, s.joinButton, s.startOverButton]) {
            await reachable(find.widgetWithText(AppButton, label), label);
          }
          whole(find.text(s.circleNote), 'the note');
          expect(tester.takeException(), isNull, reason: 'device, reached');
          fit.wordsWhole(tester, 'device, reached', known: knownCuts);
          // The name box.
          await tester.ensureVisible(
            find.widgetWithText(AppButton, s.change).first,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(AppButton, s.change).first);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'the name box');
          fit.wordsWhole(tester, 'the name box', known: knownCuts);
          expect(find.byType(Panel), findsOneWidget);
          final box = tester.getRect(find.byType(Panel));
          expect(box.left, greaterThanOrEqualTo(0));
          expect(box.right, lessThanOrEqualTo(size.width));
          expect(box.top, greaterThanOrEqualTo(0));
          expect(box.bottom, lessThanOrEqualTo(size.height));
          await reachable(find.byType(TextField), 'the name field');
          await reachable(find.widgetWithText(AppButton, s.save), 'Save');
          await reachable(find.widgetWithText(AppButton, s.cancel), 'Cancel');
          expect(tester.takeException(), isNull, reason: 'name box, reached');
          fit.wordsWhole(tester, 'name box, reached', known: knownCuts);
          await tester.tap(find.widgetWithText(AppButton, s.cancel));
          await tester.pumpAndSettle();

          // Receiving.
          await goTo(tester, DeskSection.receiving, of: pcApp);
          expect(tester.takeException(), isNull, reason: 'receiving');
          fit.wordsWhole(tester, 'receiving', known: knownCuts);
          whole(find.textContaining('long-folder-name'), 'the folder');
          await reachable(find.widgetWithText(AppButton, s.change), 'Change');
          await reachable(
            find.widgetWithText(AppButton, s.showInFinder),
            'Show in Explorer',
          );
          for (final label in [s.whenFilesArrive, s.afterSaved]) {
            final select = find.widgetWithText(DeskSelect<bool>, label);
            final menu = find.descendant(
              of: select,
              matching: find.byType(PopupMenuButton<bool>),
            );
            await reachable(menu, label);
            final words = rectOf(
              find.descendant(of: select, matching: find.text(label)),
            );
            final row = rectOf(menu);
            if (stacked) {
              expect(
                row.top,
                greaterThanOrEqualTo(words.bottom - 1),
                reason: '$label stands under its name',
              );
            }
            final inner = rectOf(
              find.descendant(of: select, matching: find.byType(DeskRow)),
            );
            if (!stacked) {
              expect(
                row.width,
                lessThanOrEqualTo(inner.width * 0.58 + 0.01),
                reason: label,
              );
            }
          }
          expect(tester.takeException(), isNull, reason: 'receiving, reached');
          fit.wordsWhole(tester, 'receiving, reached', known: knownCuts);

          // General.
          await goTo(tester, DeskSection.general, of: pcApp);
          expect(tester.takeException(), isNull, reason: 'general');
          fit.wordsWhole(tester, 'general', known: knownCuts);
          final language = find.widgetWithText(DeskSelect<String>, s.language);
          await reachable(
            find.descendant(
              of: language,
              matching: find.byType(PopupMenuButton<String>),
            ),
            'the language select',
          );
          if (stacked) {
            expect(
              rectOf(
                find.descendant(
                  of: language,
                  matching: find.byType(PopupMenuButton<String>),
                ),
              ).top,
              greaterThanOrEqualTo(
                rectOf(
                      find.descendant(
                        of: language,
                        matching: find.text(s.language),
                      ),
                    ).bottom -
                    1,
              ),
            );
          }
          await reachable(
            find.widgetWithText(DeskSwitch, s.startAtLogin),
            'login',
          );
          await reachable(
            find.widgetWithText(DeskSwitch, s.autoUpdate),
            'auto update',
          );
          await reachable(
            find.widgetWithText(AppButton, s.updateToLatest),
            'check',
          );
          await reachable(find.widgetWithText(AppButton, s.quitApp), 'Quit');
          whole(find.text(s.quitNote), 'the note under Quit');
          expect(tester.takeException(), isNull, reason: 'general, reached');
          fit.wordsWhole(tester, 'general, reached', known: knownCuts);
          await tester.tap(find.widgetWithText(AppButton, s.quitApp));
          expect(quits, 1);
        });
      }
    }
  }

  // Review Focus 3, what the window itself shows at its smallest, on a Mac:
  // the first screen and the code it made, home with no device and with
  // eight, and each section of Settings, in each language, with the
  // system's text as it is and twice as large, and names of 30 letters,
  // the longest a device may have. Elsewhere: the sections on Windows in
  // the test above; the pages over the window in their own files (the
  // review and the sending page in send_page_test.dart, the composer in
  // compose_page_test.dart, an arrival in arrival_page_test.dart, the
  // question in in_app_test.dart).
  for (final code in ['en', 'ru', 'sr']) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('every page holds at 420 × 540 in "$code" at text '
          '×$scale: the first screen, home with no device and with eight, '
          'and each section', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final name = 'W' * 30;
        keyless(name: name, language: code);
        final s = app.strings;
        sized(tester, smallest);
        await tester.pumpWidget(
          LocalizedApp(
            app: app,
            phone: false,
            home: DesktopWindow(
              app: app,
              send: send,
              joiner: FakeJoiner(app),
              home: '/Users/me',
              updater: FakeUpdater(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        void holds(String where) {
          expect(tester.takeException(), isNull, reason: where);
          fit.wordsWhole(tester, where, known: knownCuts);
        }

        /// [finder] takes a click, and the whole of it is in the window.
        Future<void> reachable(Finder finder, String reason) async {
          await fit.reachable(tester, finder, smallest, reason);
          final rect = tester.getRect(finder.first);
          expect(rect.top, greaterThanOrEqualTo(0), reason: reason);
          expect(
            rect.bottom,
            lessThanOrEqualTo(smallest.height),
            reason: reason,
          );
        }

        // The first screen; joining has a test of its own below.
        holds('the first screen');
        await reachable(find.text(s.firstDevice), 'This is my first device');
        await reachable(find.text(s.addToMine), 'Join other devices');
        await tester.tap(find.text(s.firstDevice));
        await tester.pumpAndSettle();
        expect(find.byType(DeskHome), findsOneWidget);

        // Home with no device.
        holds('home with no device');
        await reachable(find.text(s.searchAgain), 'search again');
        for (final label in [
          s.settings,
          s.sendFiles,
          s.sendFolder,
          s.sendTextButton,
        ]) {
          await reachable(find.text(label), label);
        }

        // Home with eight devices, two of them ticked, the last not found.
        final names = [for (var i = 1; i <= 8; i++) '${'W' * 28} $i'];
        send.rows = [
          for (final (i, device) in names.indexed)
            DeviceChoice(
              SavedDevice(id: 'd$i', name: device),
              found: i < 7,
              chosen: i < 2,
            ),
        ];
        send.set();
        await tester.pump();
        holds('home with eight devices');
        final rows = find.descendant(
          of: find.byKey(const ValueKey('recipients-grid')),
          matching: find.byType(Scrollable),
        );
        // The page scrolls when the cards are tall, and bringing a row
        // into view may carry the page along: the page goes back to its
        // top before each row is looked for.
        final page = find
            .descendant(
              of: find.byType(DeskHome),
              matching: find.byType(Scrollable),
            )
            .first;
        for (final device in names) {
          tester.state<ScrollableState>(page).position.jumpTo(0);
          await tester.pump();
          // The list builds its rows as they come into view.
          await tester.scrollUntilVisible(
            find.text(device),
            40,
            scrollable: rows,
          );
          await tester.pump();
          fit.notCutToNothing(tester, find.text(device), device);
        }
        for (final label in [
          s.selectAll,
          s.sendFiles,
          s.sendFolder,
          s.sendTextButton,
          s.settings,
        ]) {
          await reachable(find.text(label), label);
        }
        holds('home, reached');

        // Each section of Settings.
        await tester.tap(find.text(s.settings));
        await tester.pumpAndSettle();
        holds('Settings');
        await reachable(find.text(s.backToHome), 'Back to home');
        await goTo(tester, DeskSection.device);
        holds('this Mac');
        fit.whole(tester, find.text(name), 'the name');
        for (final change
            in find.widgetWithText(AppButton, s.change).evaluate().toList()) {
          await reachable(find.byWidget(change.widget), 'Change');
        }
        for (final label in [s.addDevice, s.joinButton, s.startOverButton]) {
          await reachable(find.widgetWithText(AppButton, label), label);
        }
        fit.whole(tester, find.text(s.circleNote), 'the note');
        await goTo(tester, DeskSection.receiving);
        holds('receiving');
        await reachable(find.widgetWithText(AppButton, s.change), 'Change');
        await reachable(
          find.widgetWithText(AppButton, s.showInFinder),
          'Show in Finder',
        );
        for (final label in [s.whenFilesArrive, s.afterSaved]) {
          await reachable(
            find.descendant(
              of: find.widgetWithText(DeskSelect<bool>, label),
              matching: find.byType(PopupMenuButton<bool>),
            ),
            label,
          );
        }
        await goTo(tester, DeskSection.general);
        holds('general');
        await reachable(
          find.descendant(
            of: find.widgetWithText(DeskSelect<String>, s.language),
            matching: find.byType(PopupMenuButton<String>),
          ),
          'the language',
        );
        for (final label in [s.startAtLogin, s.autoUpdate]) {
          await reachable(find.widgetWithText(DeskSwitch, label), label);
        }
        await reachable(
          find.widgetWithText(AppButton, s.updateToLatest),
          'Check for updates',
        );
        holds('general, reached');
      });
    }
  }

  // The two cards hold their words at every width of the window, compact
  // and wide.
  final widths = [for (var w = 420; w < 830; w += 3) w, 455, 471, 759, 760]
    ..sort();
  for (final windows in [false, true]) {
    for (final code in ['en', 'ru', 'sr']) {
      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets('the cards hold their words in "$code" at text '
            '×$scale on ${windows ? 'Windows' : 'a Mac'}, at every width '
            'from 420 to 829', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final pcApp = FakeApp(windows: windows);
          pcApp.current = pcApp.current.copyWith(language: code);
          final pcSend = FakeSend(pcApp);
          pcSend.rows = const [DeviceChoice(phone, found: true, chosen: true)];
          final s = pcApp.strings;
          sized(tester, smallest);
          await tester.pumpWidget(
            LocalizedApp(
              app: pcApp,
              phone: false,
              home: DesktopWindow(
                app: pcApp,
                send: pcSend,
                joiner: FakeJoiner(pcApp),
                home: '/Users/me',
                windows: windows,
                updater: FakeUpdater(),
              ),
            ),
          );
          final off = <String>[];
          for (final w in widths) {
            tester.view.physicalSize = Size(w.toDouble(), 540);
            await tester.pump();
            final e = tester.takeException();
            if (e != null) off.add('$w: ${e.toString().split('\n').first}');
            for (final label in [s.sendFiles, s.sendFolder, s.sendTextButton]) {
              final words = tester.renderObject<RenderParagraph>(
                find.descendant(
                  of: find.byType(SendActions),
                  matching: find.text(label),
                ),
              );
              if (words.didExceedMaxLines) off.add('$w: $label is cut');
            }
          }
          expect(off, isEmpty);
        });
      }
    }
  }

  // Eight devices, two ticked, the last not found, and a window that holds
  // the page; with [full] also everything above the devices (a problem, a
  // send with something unsent and a wait). The devices are [named], by default with names of
  // 30 characters; those numbered in [outdated] still run version 1, and
  // those numbered in [missing] were not found either.
  Future<({FakeSend send, List<String> names, Strings s})> pumpEight(
    WidgetTester tester,
    String code,
    double scale, {
    required bool full,
    Set<int> outdated = const {},
    Set<int> missing = const {},
    List<String>? named,
  }) async {
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final pcApp = FakeApp();
    pcApp.current = pcApp.current.copyWith(language: code, name: 'W' * 30);
    final pcSend = FakeSend(pcApp);
    final s = pcApp.strings;
    final names = named ?? [for (var i = 0; i < 8; i++) '${'W' * 28} $i'];
    pcSend.rows = [
      for (final (i, name) in names.indexed)
        DeviceChoice(
          SavedDevice(id: 'd$i', name: name),
          found: i < 7 && !missing.contains(i),
          chosen: i < 2,
          outdated: outdated.contains(i),
        ),
    ];
    if (full) {
      pcSend.waits = Waiting(
        targets: const [
          'Windows laptop of the second floor office',
          'Office laptop with a very long device name',
        ],
        count: 12,
        left: const Duration(minutes: 10),
        since: DateTime(2026, 12, 3, 10),
        vpn: true,
        have: const ['Pixel 8'],
      );
      pcSend.unsentView = const SendView(
        targets: ["Jordan's MacBook Pro"],
        files: [FileView(name: 'a.pdf', bytes: 1200000)],
        phase: SendPhase.over,
        devices: [
          DeviceView(name: "Jordan's MacBook Pro", stage: DeviceStage.failed),
        ],
      );
      pcApp.set(problem: s.computerNotFindable, hint: s.notificationsOff);
    }
    sized(tester, smallest);
    await tester.pumpWidget(
      LocalizedApp(
        app: pcApp,
        phone: false,
        home: DesktopWindow(
          app: pcApp,
          send: pcSend,
          joiner: FakeJoiner(pcApp),
          home: '/Users/me',
          updater: FakeUpdater(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (send: pcSend, names: names, s: s);
  }

  // Moving through the devices with the keyboard keeps the chosen one in
  // sight: whole inside the list, inside the window, and clickable, with
  // the page where it was (it scrolls only as far as the list needs).
  for (final full in [false, true]) {
    for (final code in ['en', 'ru', 'sr']) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('Tab through eight devices in "$code" at text ×$scale '
            '${full ? 'with panels above them ' : ''}at 420 × 540 keeps '
            'the focused tile whole in the grid and in the window', (
          tester,
        ) async {
          final eight = await pumpEight(tester, code, scale, full: full);
          final rows = find.descendant(
            of: find.byKey(const ValueKey('recipients-grid')),
            matching: find.byType(Scrollable),
          );
          Finder rowOf(String name) => find.ancestor(
            of: find.text(name),
            matching: find.byType(RecipientTile),
          );
          // The focused row, by its name, or null.
          String? focused() => FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<RecipientTile>()
              ?.choice
              .device
              .name;

          Future<void> tabTo(String name, {bool back = false}) async {
            for (var i = 0; i < 40 && focused() != name; i++) {
              if (back) {
                await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
                await tester.sendKeyEvent(LogicalKeyboardKey.tab);
                await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
              } else {
                await tester.sendKeyEvent(LogicalKeyboardKey.tab);
              }
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull, reason: 'Tab $i');
            }
            expect(focused(), name, reason: 'Tab reaches ${name.length}');
            final row = tester.getRect(rowOf(name));
            final list = tester.getRect(rows);
            if (row.height <= list.height + 0.5) {
              expect(row.top, greaterThanOrEqualTo(list.top - 0.5));
              expect(row.bottom, lessThanOrEqualTo(list.bottom + 0.5));
            } else {
              // A row taller than the list (the last one has its note)
              // fills the list.
              expect(row.top, lessThanOrEqualTo(list.top + 0.5));
              expect(row.bottom, greaterThanOrEqualTo(list.bottom - 0.5));
            }
            final shownRow = row.intersect(list);
            expect(shownRow.top, greaterThanOrEqualTo(44 - 0.5));
            expect(shownRow.bottom, lessThanOrEqualTo(smallest.height + 0.5));
            expect(
              tester.getRect(rows).top,
              greaterThanOrEqualTo(44 - 0.5),
              reason: 'the list is in the window',
            );
            expect(find.text(name).hitTestable(), findsOneWidget);
          }

          await tabTo(eight.names[0]);
          await tabTo(eight.names[2]);
          await tabTo(eight.names[7]);
          await tabTo(eight.names[5], back: true);
          await tabTo(eight.names[1], back: true);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  // A device row brought into view by Flutter's own scrolling (what the
  // focus traversal and a screen reader use) does not carry the page away.
  for (final code in ['en', 'ru', 'sr']) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('showing the third of eight devices in "$code" at text '
          '×$scale at 420 × 540 leaves it whole in the list and the window', (
        tester,
      ) async {
        final eight = await pumpEight(tester, code, scale, full: true);
        final rows = find.descendant(
          of: find.byKey(const ValueKey('recipients-grid')),
          matching: find.byType(Scrollable),
        );
        final third = find.text(eight.names[2], skipOffstage: false);
        await tester.ensureVisible(third);
        await tester.pumpAndSettle();
        final shown = tester.getRect(third);
        final list = tester.getRect(rows);
        expect(shown.top, greaterThanOrEqualTo(list.top - 0.5));
        expect(shown.bottom, lessThanOrEqualTo(list.bottom + 0.5));
        expect(list.top, greaterThanOrEqualTo(44 - 0.5));
        expect(third.hitTestable(), findsOneWidget);
        await tester.tap(third);
        expect(eight.send.calls, contains('toggle d2'));
      });
    }
  }

  // A device that still runs version 1 says "update File Syncer there"
  // under its name, in place of its presence, and cannot be ticked.
  for (final long in [false, true]) {
    testWidgets('two devices that still run version 1, first of eight, with '
        '${long ? '30-character' : 'sample'} names, in "ru" at text ×2 with '
        'panels above them at 420 × 540: each says so whole, and can be '
        'reached', (tester) async {
      final eight = await pumpEight(
        tester,
        'ru',
        2.0,
        full: true,
        outdated: {0, 1},
        named: long
            ? null
            : ['iPad', 'Pixel 8', for (var i = 2; i < 8; i++) 'Device $i'],
      );
      expect(tester.takeException(), isNull);
      for (final name in eight.names.take(2)) {
        final tile = find.ancestor(
          of: find.text(name),
          matching: find.byType(RecipientTile),
        );
        final hint = find.descendant(
          of: tile,
          matching: find.text(eight.s.outdatedHint),
        );
        expect(hint, findsOneWidget, reason: name);
        await fit.reachable(tester, hint, smallest, name);
      }
      expect(tester.takeException(), isNull);
      fit.wordsWhole(tester, 'here', known: knownCuts);
    });
  }

  // A device that is away says Offline under its name, and a 30-character
  // name at text ×2 takes more than one line.
  for (final code in ['en', 'ru', 'sr']) {
    testWidgets('two devices that are away, first of eight, with '
        '30-character names, in "$code" at text ×2 with panels above them '
        'at 420 × 540: each says so, can be reached and ticked, and nothing '
        'is left blank under the cards', (tester) async {
      final eight = await pumpEight(
        tester,
        code,
        2.0,
        full: true,
        missing: {0, 1},
      );
      expect(tester.takeException(), isNull);
      for (final (i, name) in eight.names.take(2).indexed) {
        final tile = find.ancestor(
          of: find.text(name),
          matching: find.byType(RecipientTile),
        );
        expect(
          find.descendant(
            of: tile,
            matching: find.textContaining(eight.s.offline),
          ),
          findsOneWidget,
          reason: name,
        );
        await fit.reachable(tester, find.text(name), smallest, name);
        eight.send.calls.clear();
        await tester.tap(find.text(name));
        expect(eight.send.calls, ['toggle d$i']);
      }
      // The page ends 12 under the cards.
      final page = find
          .descendant(
            of: find.byType(DeskHome),
            matching: find.byType(Scrollable),
          )
          .first;
      final position = tester.state<ScrollableState>(page).position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pump();
      expect(
        tester.getRect(find.byType(SendActions)).bottom,
        closeTo(smallest.height - (eight.send.waits == null ? 12 : 8), 0.5),
      );
      expect(tester.takeException(), isNull);
    });
  }

  // The same page with eight devices and panels above them: nothing
  // overflows at any of those widths, and a device can be ticked after
  // the grid is scrolled to it.
  for (final code in ['en', 'ru', 'sr']) {
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('eight devices with panels above them in "$code" at '
          'text ×$scale: no overflow from 420 to 829 wide, and at 420 × 540 '
          'a device further down can be scrolled to and ticked', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final pcApp = FakeApp();
        pcApp.current = pcApp.current.copyWith(language: code, name: 'W' * 30);
        final pcSend = FakeSend(pcApp);
        final s = pcApp.strings;
        final names = [for (var i = 0; i < 8; i++) '${'W' * 28} $i'];
        pcSend.rows = [
          for (final (i, name) in names.indexed)
            DeviceChoice(
              SavedDevice(id: 'd$i', name: name),
              found: i < 7,
              chosen: i < 2,
            ),
        ];
        pcSend.waits = Waiting(
          targets: const [
            'Windows laptop of the second floor office',
            'Office laptop with a very long device name',
          ],
          count: 12,
          left: const Duration(minutes: 10),
          since: DateTime(2026, 12, 3, 10),
          vpn: true,
          have: const ['Pixel 8'],
        );
        pcSend.unsentView = const SendView(
          targets: ["Jordan's MacBook Pro"],
          files: [FileView(name: 'a.pdf', bytes: 1200000)],
          phase: SendPhase.over,
          devices: [
            DeviceView(name: "Jordan's MacBook Pro", stage: DeviceStage.failed),
          ],
        );
        pcApp.set(problem: s.computerNotFindable, hint: s.notificationsOff);
        sized(tester, smallest);
        await tester.pumpWidget(
          LocalizedApp(
            app: pcApp,
            phone: false,
            home: DesktopWindow(
              app: pcApp,
              send: pcSend,
              joiner: FakeJoiner(pcApp),
              home: '/Users/me',
              updater: FakeUpdater(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final overflowed = <String>[];
        for (final w in widths) {
          tester.view.physicalSize = Size(w.toDouble(), 540);
          await tester.pump();
          final e = tester.takeException();
          if (e != null) {
            overflowed.add('$w: ${e.toString().split('\n').first}');
          }
        }
        expect(overflowed, isEmpty);

        // At 420 × 540.
        tester.view.physicalSize = smallest;
        await tester.pumpAndSettle();
        final rows = find.descendant(
          of: find.byKey(const ValueKey('recipients-grid')),
          matching: find.byType(Scrollable),
        );
        // The page is scrolled to the grid first: the panels stand above.
        await tester.ensureVisible(rows);
        await tester.pumpAndSettle();
        // Ticked after the list is scrolled to the row.
        final third = find.text(names[2]);
        bool inList() =>
            third.evaluate().isNotEmpty &&
            tester.getRect(third).bottom <= tester.getRect(rows).bottom &&
            tester.getRect(third).top >= tester.getRect(rows).top;
        for (var i = 0; i < 20 && !inList(); i++) {
          await tester.drag(rows, const Offset(0, -40));
          await tester.pump();
        }
        expect(inList(), isTrue, reason: 'the list scrolls to the third row');
        expect(third.hitTestable(), findsOneWidget);
        await tester.tap(third);
        await tester.pump();
        expect(pcSend.calls, contains('toggle d2'));
        expect(tester.takeException(), isNull);
        fit.wordsWhole(tester, 'here', known: knownCuts);
      });
    }
  }

  // Review Focus 3 on Windows: home with eight devices at the smallest
  // window, with the system's text twice as large. Its sections are in the
  // matrix above. Send file and Send text show their words whole there, as
  // on a Mac.
  for (final code in ['en', 'ru', 'sr']) {
    testWidgets('on Windows home with eight devices holds at 420 × 540 in '
        '"$code" at text ×2: Settings, Select all, Send file and Send text '
        'lie wholly in the window and can be hit', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final pcApp = FakeApp(windows: true);
      pcApp.current = pcApp.current.copyWith(language: code, name: 'W' * 30);
      final pcSend = FakeSend(pcApp);
      pcSend.rows = [
        for (var i = 0; i < 8; i++)
          DeviceChoice(
            SavedDevice(id: 'd$i', name: '${'W' * 28} $i'),
            found: i < 7,
            chosen: i < 2,
          ),
      ];
      final s = pcApp.strings;
      sized(tester, smallest);
      await tester.pumpWidget(
        LocalizedApp(
          app: pcApp,
          phone: false,
          home: DesktopWindow(
            app: pcApp,
            send: pcSend,
            joiner: FakeJoiner(pcApp),
            home: r'C:\Users\me',
            windows: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      fit.wordsWhole(tester, 'here', known: knownCuts);
      for (final label in [
        s.settings,
        s.selectAll,
        s.sendFiles,
        s.sendFolder,
        s.sendTextButton,
      ]) {
        final finder = find.text(label);
        await fit.reachable(tester, finder, smallest, label);
        final rect = tester.getRect(finder.first);
        expect(rect.top, greaterThanOrEqualTo(0), reason: label);
        expect(rect.bottom, lessThanOrEqualTo(smallest.height), reason: label);
        fit.notCutToNothing(tester, finder, label);
      }
      expect(tester.takeException(), isNull);
      fit.wordsWhole(tester, 'here', known: knownCuts);
    });
  }

  group('the first start', () {
    Finder button(String label) => find.widgetWithText(AppButton, label);

    testWidgets('the first start has the two ways and nothing else', (
      tester,
    ) async {
      keyless();
      await pump(tester);
      expect(find.text('Connect your devices'), findsOneWidget);
      expect(find.text(en.circleSetupText), findsOneWidget);
      expect(find.byType(AppButton), findsNWidgets(3));
      expect(button('This is my first device'), findsOneWidget);
      expect(button('Join other devices'), findsOneWidget);
      expect(button('Watch how it works · 1 min'), findsOneWidget);
      expect(find.byTooltip('How to use File Syncer'), findsNothing);
      // Under the bar with the app's mark and name, which has no Settings
      // yet; nothing to send with.
      expect(find.byType(DeskBar), findsOneWidget);
      expect(find.text('Settings'), findsNothing);
      expect(find.text('Files'), findsNothing);
      expect(find.byType(HomePanels), findsNothing);
      expect(find.byType(TextField), findsNothing);
      final bar = tester.getRect(find.byType(DeskBar));
      final setup = tester.getRect(find.byType(CircleSetup));
      expect(setup.top, bar.bottom);
      expect(setup.size, Size(usual.width, usual.height - bar.height));
      // The design's card: the app's mark over the title, and the one
      // thing to do last in the row of buttons.
      expect(
        find.descendant(
          of: find.byType(CircleSetup),
          matching: find.byType(BrandMark),
        ),
        findsOneWidget,
      );
      // After the other in reading order: beside it, or under it where the
      // two do not fit side by side, at the end of the row.
      final first = tester.getRect(button('This is my first device'));
      final add = tester.getRect(button('Join other devices'));
      expect(
        first.top > add.top || (first.top == add.top && first.left > add.left),
        isTrue,
      );
      expect(first.right, greaterThanOrEqualTo(add.right - 0.5));
      expect(app.calls, isEmpty);
      expect(send.calls, isEmpty);
    });

    testWidgets('This is my first device makes a key and shows the main '
        'screen', (tester) async {
      keyless();
      await pump(tester);
      await tester.tap(button('This is my first device'));
      await tester.pumpAndSettle();
      expect(app.calls, ['startFirstDevice']);
      expect(app.hasKey, isTrue);
      expect(find.byType(CircleSetup), findsNothing);
      expect(find.byType(DeskHome), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      // With nothing chosen yet, a lone device would be chosen at once.
      expect(send.calls, ['search']);
    });

    testWidgets('with a device chosen before, as a computer updated from '
        'version 1 has, This is my first device looks for the devices at '
        'once, with the new key', (tester) async {
      keyless();
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      await tester.tap(button('This is my first device'));
      await tester.pumpAndSettle();
      expect(app.calls, ['startFirstDevice']);
      expect(find.byType(DeskHome), findsOneWidget);
      expect(send.calls, ['search']);
    });

    testWidgets('Add to my devices: wrong digits say so; right ones lead to '
        'the main screen', (tester) async {
      keyless();
      await pump(tester);
      await tester.tap(button('Join other devices'));
      await tester.pumpAndSettle();
      expect(find.byType(Panel), findsOneWidget);
      expect(find.text(en.joinText), findsOneWidget);
      await tester.enterText(find.byType(TextField), '418205');
      await tester.pump();

      joiner.result = JoinResult.noMatch;
      await tester.tap(button('Join'));
      await tester.pumpAndSettle();
      expect(find.text(en.joinNoMatch), findsOneWidget);
      expect(joiner.typed, ['418 205']);
      expect(app.hasKey, isFalse);

      joiner.result = JoinResult.added;
      await tester.tap(button('Join'));
      await tester.pumpAndSettle();
      expect(find.text('Added: MacBook Pro'), findsOneWidget);
      expect(app.calls, ['takeKey']);
      await tester.tap(button('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(Panel), findsNothing);
      expect(find.byType(CircleSetup), findsNothing);
      expect(find.byType(DeskHome), findsOneWidget);
      expect(send.calls, contains('search'));
    });

    for (final brightness in Brightness.values) {
      testWidgets('its first screen fits the smallest window in the '
          '${brightness.name} look', (tester) async {
        keyless();
        await pump(tester, size: smallest, brightness: brightness);
        expect(tester.takeException(), isNull);
        expect(find.text('Connect your devices'), findsOneWidget);
      });
    }
  });

  // Review Focus 3 for the first start and joining, at the smallest window
  // and the usual one: each language, the system's text as it is and twice
  // as large, and a name of 30 letters.
  for (final size in const [smallest, usual]) {
    for (final code in ['en', 'ru', 'sr']) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('the first start and joining hold at '
            '${size.width.round()} × ${size.height.round()} in "$code" at '
            'text ×$scale', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final name = 'W' * 30;
          keyless(name: name, language: code);
          final s = app.strings;
          sized(tester, size);
          await tester.pumpWidget(
            LocalizedApp(app: app, phone: false, home: window()),
          );
          await tester.pumpAndSettle();
          void holds(String where) {
            expect(tester.takeException(), isNull, reason: where);
            fit.wordsWhole(tester, where, known: knownCuts);
          }

          Future<void> reachable(String label) => fit.reachable(
            tester,
            find.widgetWithText(AppButton, label),
            size,
            label,
          );
          void whole(String text) => fit.whole(tester, find.text(text), text);

          holds('the first start');
          whole(s.codeSetupTitle);
          whole(s.circleSetupText);
          await reachable(s.firstDevice);
          await reachable(s.addToMine);

          // The join box: empty, looking, with its longest answer, and
          // once the computer is in.
          await tester.tap(find.widgetWithText(AppButton, s.addToMine));
          await tester.pumpAndSettle();
          holds('the join box');
          whole(s.addToMine);
          whole(s.sixDigitCode);
          whole(s.joinText);
          await fit.reachable(tester, find.byType(TextField), size, 'field');
          await reachable(s.cancel);
          await tester.enterText(find.byType(TextField), '418205');
          await tester.pump();
          await reachable(s.joinButton);
          joiner.hold = Completer<void>();
          await tester.tap(find.widgetWithText(AppButton, s.joinButton));
          await tester.pump();
          holds('looking');
          whole(s.joinLooking);
          joiner.result = JoinResult.newDigits;
          joiner.hold!.complete();
          joiner.hold = null;
          await tester.pumpAndSettle();
          holds('the answer');
          whole(s.joinNewDigits);
          await reachable(s.joinButton);
          joiner.result = JoinResult.added;
          await tester.tap(find.widgetWithText(AppButton, s.joinButton));
          await tester.pumpAndSettle();
          holds('added');
          whole(s.addedName(name));
          await reachable(s.done);
          await tester.tap(find.widgetWithText(AppButton, s.done));
          await tester.pumpAndSettle();
          expect(find.byType(DeskHome), findsOneWidget);
          holds('home');
        });
      }
    }
  }

  group('on Windows', () {
    late int quits;
    const home = r'C:\Users\me';

    DesktopWindow pc() => DesktopWindow(
      app: app,
      send: send,
      joiner: joiner,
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
      joiner = FakeJoiner(app);
    });

    testWidgets('the window names the PC and Explorer, and shows the folder '
        'as Explorer would call it', (tester) async {
      await pumpPc(tester);
      await openSettings(tester, DeskSection.device);
      expect(
        find.text('This PC'),
        findsNWidgets(2),
        reason: 'item and heading',
      );
      await goTo(tester, DeskSection.receiving);
      expect(find.text('Show in Explorer'), findsOneWidget);
      expect(find.text(r'Downloads\File Syncer'), findsOneWidget);
      expect(inCards('Do nothing'), findsOneWidget);
      expect(find.textContaining('Mac'), findsNothing);
      expect(find.textContaining('Finder'), findsNothing);
    });

    testWidgets('home has the bar with the app\'s icon and name, as on a '
        'Mac, and Settings has none', (tester) async {
      await pumpPc(tester);
      expect(find.byType(DeskBar), findsOneWidget);
      expect(find.text('File Syncer'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DeskBar),
          matching: find.byType(AppIcon),
        ),
        findsOneWidget,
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

    testWidgets('General: Quit File Syncer is a danger button under the cards, '
        'with what closing does under it; Quit quits', (tester) async {
      await pumpPc(tester);
      await openSettings(tester, DeskSection.general);
      final quit = find.widgetWithText(AppButton, 'Quit File Syncer');
      expect(quit, findsOneWidget);
      expect(tester.widget<AppButton>(quit).kind, AppButtonKind.danger);
      final note = find.text(
        'Closing the window keeps File Syncer running: its icon stays next '
        'to the clock. Quit to stop receiving.',
      );
      expect(note, findsOneWidget);
      expect(
        tester.getTopLeft(quit).dy,
        greaterThan(tester.getRect(find.byType(DeskGroup).last).bottom),
      );
      expect(
        tester.getTopLeft(note).dy,
        greaterThan(tester.getRect(quit).bottom),
      );
      expect(tester.getTopLeft(note).dx, tester.getTopLeft(quit).dx);
      await click(tester, quit);
      await tester.pump();
      expect(quits, 1);
    });

    testWidgets('its first start fills the window: Windows keeps its own '
        'title', (tester) async {
      app.current = Settings(
        id: app.current.id,
        name: app.current.name,
        folder: app.current.folder,
      );
      await pumpPc(tester);
      await tester.pumpAndSettle();
      expect(find.byType(DeskBar), findsNothing);
      expect(tester.getSize(find.byType(CircleSetup)), usual);
      expect(find.text('This is my first device'), findsOneWidget);
    });
  });

  testWidgets('on a Mac the window has no Quit: the menu bar has it', (
    tester,
  ) async {
    await pump(tester);
    await openSettings(tester, DeskSection.general);
    expect(find.text('Quit File Syncer'), findsNothing);
    expect(find.textContaining('Closing the window'), findsNothing);
  });

  // Home at the three sizes the design is drawn at, with no device, a few
  // and many, in each language, at the usual text and at twice its size.
  for (final size in const [smallest, usual, Size(1190, 735)]) {
    for (final lang in Lang.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('home at ${size.width.round()} × ${size.height.round()} '
            'in ${lang.code} at text ×$scale with 0, 1, 2, 3, 9 and 12 '
            'devices: no word is cut, and the devices, Search again and the '
            'two cards can be reached', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          app.current = app.current.copyWith(language: lang.code);
          final s = app.strings;
          for (final count in [0, 1, 2, 3, 9, 12]) {
            final where = '$count devices';
            send.rows = [
              for (var i = 0; i < count; i++)
                DeviceChoice(
                  SavedDevice(id: 'd$i', name: fit.sampleNames[i % 4]),
                  found: i.isEven,
                  chosen: i == 0,
                  lastSeen: i.isEven
                      ? null
                      : DateTime.now().toUtc().subtract(
                          Duration(minutes: 12 + i),
                        ),
                ),
            ];
            await pump(tester, size: size, wordFont: true);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: where);
            fit.wordsWhole(tester, where);
            for (final label in [
              s.searchAgain,
              s.sendFiles,
              s.sendFolder,
              s.sendTextButton,
            ]) {
              fit.whole(tester, find.text(label), '$where: $label');
              await fit.reachable(
                tester,
                find.text(label),
                size,
                '$where: $label',
              );
            }
            if (count == 0) {
              await fit.reachable(tester, find.text(s.addDevice), size, where);
            } else {
              if (count > 1) {
                await fit.reachable(
                  tester,
                  find.byKey(const ValueKey('select-all')),
                  size,
                  where,
                );
              }
              await fit.reachable(
                tester,
                find.byKey(const ValueKey('d0')),
                size,
                where,
              );
            }
            expect(tester.takeException(), isNull, reason: where);
            await tester.pumpWidget(const SizedBox());
          }
        });
      }
    }
  }

  group('sends that wait for their device', () {
    const waiting = Waiting(
      targets: ['Pixel 8'],
      count: 2,
      left: Duration(minutes: 9),
    );
    const line = 'Waiting for Pixel 8';

    setUp(() => app.current = app.current.copyWith(target: phone));

    testWidgets('the panel says whom they wait for and for how long, and a '
        'click opens them', (tester) async {
      await pump(tester);
      send.waits = waiting;
      send.set();
      await tester.pump();
      expect(find.text(line), findsOneWidget);
      expect(
        find.text('9:00 left to reconnect · 2 sends waiting'),
        findsOneWidget,
      );
      expect(card(tester).tone, PanelTone.held);
      await tester.tap(find.text(line));
      expect(send.calls, contains('showWaiting'));
      expect(send.calls, isNot(contains('cancelWaiting')));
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
      expect(find.text('Send to'), findsOneWidget);
    });

    testWidgets('what did not go meanwhile has its own panel, before the '
        'waiting', (tester) async {
      await pump(tester);
      send.waits = Waiting(
        targets: const ['Pixel 8'],
        count: 1,
        left: const Duration(minutes: 6),
        since: DateTime(2026, 12, 3, 10),
      );
      send.unsentView = const SendView(
        targets: ['Pixel 8'],
        files: [
          FileView(name: 'a.pdf', bytes: 1200000),
          FileView(name: 'b.pdf', bytes: 1200000),
        ],
        phase: SendPhase.over,
        devices: [DeviceView(name: 'Pixel 8', stage: DeviceStage.failed)],
      );
      send.set();
      await tester.pump();
      expect([for (final p in panels(tester)) p.id], ['unsent', 'waiting']);
      expect(find.text(line), findsOneWidget);
      expect(find.text('Delivery incomplete'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a send in front has its own panel, before the waiting', (
      tester,
    ) async {
      await pump(tester);
      send
        ..waits = waiting
        ..apart = waiting;
      send.set(running: true);
      send.activeView = going('Pixel 8');
      await tester.pump();
      expect([for (final p in panels(tester)) p.id], ['sending', 'waiting']);
      await tester.tap(find.text('Sending to Pixel 8'));
      expect(send.calls, contains('showCurrent'));
      expect(send.calls, isNot(contains('showWaiting')));
    });
  });
}
