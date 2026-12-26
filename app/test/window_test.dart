import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/tide_page.dart';
import 'package:screensync/src/home_panels.dart';
import 'package:screensync/src/art.dart';
import 'package:screensync/src/activity_page.dart';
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
import 'package:screensync/src/link_share.dart';
import 'package:screensync/src/recent_files.dart';
import 'package:screensync/src/recent_page.dart';
import 'package:screensync/src/recipients.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/transfers_page.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/prefs_parts.dart';
import 'package:screensync/src/settings_page.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync/src/help_page.dart';
import 'package:screensync/src/tutorial_page.dart';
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

  /// Chooses a section on the Settings page that is open.
  Future<void> goTo(WidgetTester tester, SettingsTab tab) async {
    final segment = find.byKey(ValueKey('segment-$tab'));
    await tester.ensureVisible(segment);
    await tester.pump();
    await tester.tap(segment);
    await tester.pumpAndSettle();
  }

  /// The section of the Settings page that is open.
  SettingsTab tabOpen(WidgetTester tester) => tester
      .widget<Segmented<SettingsTab>>(
        find.byKey(const ValueKey('settings-tabs')),
      )
      .value;

  /// The bar's Settings button: the gear, with the word beside it from a
  /// standard window on.
  final settingsButton = find.byKey(const ValueKey('bar-settings'));

  /// Opens the Settings page, and in it the section [tab].
  Future<void> openSettings(
    WidgetTester tester, [
    SettingsTab tab = SettingsTab.setup,
  ]) async {
    await tester.tap(settingsButton);
    await tester.pumpAndSettle();
    if (tab != SettingsTab.setup) await goTo(tester, tab);
  }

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
      // The clock that opens the history is in the bar; nothing of the
      // history is on home.
      expect(find.byKey(const ValueKey('bar-activity')), findsOneWidget);
      expect(find.text('No transfers yet'), findsNothing);
      expect(find.byType(HomePanel), findsNothing);
      expect(find.byType(RecipientList), findsOneWidget);
      expect(find.byType(SendActions), findsOneWidget);
      expect(
        find.byType(DeskSettings),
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
      // Over home the bar is clear: home's wash goes on under it, drawn
      // by the one ground both stand on.
      expect(decoration.color, isNull);
      expect(
        (decoration.border! as Border).bottom.color,
        Palette.desktopLight.line,
      );
      BoxDecoration barDecoration() =>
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
      SoftPainter ground() =>
          tester
                  .widget<CustomPaint>(
                    find
                        .descendant(
                          of: find.byType(PageGround),
                          matching: find.byType(CustomPaint),
                        )
                        .first,
                  )
                  .painter!
              as SoftPainter;
      expect(
        find.ancestor(
          of: find.byType(DeskBar),
          matching: find.byType(PageGround),
        ),
        findsOneWidget,
      );
      expect(ground().fill, Palette.desktopLight.page);
      // Settings stand on the plain page, under a bar of its colour.
      await openSettings(tester);
      expect(barDecoration().color, Palette.desktopLight.bar);
      expect(ground().fill, everyElement(Palette.desktopLight.paper));
    });

    testWidgets('at 810 wide the cards stand beside the devices, a '
        'hairline between them', (tester) async {
      await pump(tester);
      // The ground is found after the first frame.
      await tester.pumpAndSettle();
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
      // It is the edge of the devices' ground, as high as the ground is.
      final rail = tester.getRect(find.byKey(const ValueKey('home-rail')));
      expect((line.top, line.bottom), (rail.top, rail.bottom));
      expect(line.right, rail.right);
      expect(rail.bottom, usual.height);
      // The cards have more of the width than the devices: a row of
      // the list needs less room than four cards.
      expect(list.width, lessThan(cards.width));
    });

    testWidgets('the headings of the two columns stand on one line, and the '
        'devices and the cards under them too, with the button By link '
        'beside the one and Select all beside the other, and without', (
      tester,
    ) async {
      List<DeviceChoice> devices(int n) => [
        for (var i = 0; i < n; i++)
          DeviceChoice(
            SavedDevice(id: 'd$i', name: 'Device $i'),
            found: true,
            chosen: false,
          ),
      ];
      for (final link in [false, true]) {
        app.links = link ? LinkShare(app: app) : null;
        for (final size in [usual, const Size(1190, 735)]) {
          for (final n in [0, 1, 2]) {
            send.rows = devices(n);
            await pump(tester, size: size, wordFont: true);
            final why = 'link $link, $size, $n devices';
            expect(
              find.byKey(const ValueKey('action-link')),
              link ? findsOneWidget : findsNothing,
              reason: why,
            );
            expect(
              tester.getCenter(find.text('What to send')).dy,
              closeTo(tester.getCenter(find.text('Send to')).dy, 0.6),
              reason: why,
            );
            // The first card is the one of recent files.
            final cards = tester.getRect(
              find.byKey(const ValueKey('action-recent')),
            );
            final under = n == 0
                ? find.byKey(const ValueKey('no-devices'))
                : find.byKey(const ValueKey('recipients-grid'));
            expect(
              tester.getRect(under).top,
              closeTo(cards.top, 0.6),
              reason: why,
            );
          }
        }
      }
    });

    for (final lang in Lang.values) {
      testWidgets('the two headings stand on one line in ${lang.code} too, '
          'also where the count and Select all have to go under the one', (
        tester,
      ) async {
        app.current = app.current.copyWith(language: lang.code, target: phone);
        final s = stringsOf(lang);
        send.rows = [
          for (var i = 0; i < 3; i++)
            DeviceChoice(
              SavedDevice(id: 'd$i', name: 'Device $i'),
              found: true,
              chosen: i == 0,
            ),
        ];
        for (final size in [
          const Size(kDeskWide, 620),
          usual,
          const Size(1190, 735),
        ]) {
          await pump(tester, size: size, wordFont: true);
          expect(tester.takeException(), isNull);
          expect(
            tester.getCenter(find.text(s.whatToSend)).dy,
            closeTo(tester.getCenter(find.text(s.sendTo)).dy, 0.6),
            reason: '$size',
          );
        }
      });
    }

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

    /// Home's page, which scrolls as a whole only where the window is
    /// too low for it.
    ScrollPosition homePage(WidgetTester tester) => tester
        .state<ScrollableState>(
          find
              .ancestor(
                of: find.byType(RecipientList),
                matching: find.byType(Scrollable),
              )
              .last,
        )
        .position;

    List<DeviceChoice> twelve({int chosen = 2}) => [
      for (var i = 0; i < 12; i++)
        DeviceChoice(
          SavedDevice(id: 'd$i', name: 'Device $i'),
          found: i < 8,
          chosen: i < chosen,
          type: const [
            DeviceType.phone,
            DeviceType.tablet,
            DeviceType.pc,
          ][i % 3],
        ),
    ];

    /// What the line under the devices says is in view: "1–6 of 12".
    String rangeOf(WidgetTester tester) =>
        tester.widget<HomeLink>(find.byKey(const ValueKey('range'))).label;

    // A small window shows three rows of the list; a wide one as many as
    // it has room for.
    for (final (size, shape, first, last) in [
      (smallest, 'in one row under the devices', '1–3 of 12', '10–12 of 12'),
      (usual, 'in one row beside the devices', '1–6 of 12', '7–12 of 12'),
      (
        const Size(1190, 735),
        'in one row beside the devices',
        '1–7 of 12',
        '6–12 of 12',
      ),
    ]) {
      testWidgets('at ${size.width.toInt()} × ${size.height.toInt()} with '
          'twelve devices: the list shows $first and the rest scrolls '
          'inside it, the four cards of a computer (Recent, Files, Text, '
          'Folders; no Media) stand $shape and do not move, and the window '
          'does not scroll', (tester) async {
        app.current = app.current.copyWith(target: phone);
        // Whatever its shell says: a computer has no card Media.
        app.fakeShell.sendsMedia = true;
        send.rows = twelve();
        await pump(tester, size: size, wordFont: true);
        expect(tester.takeException(), isNull);
        expect(rangeOf(tester), first);
        expect(homePage(tester).maxScrollExtent, 0);
        expect(find.byKey(const ValueKey('action-media')), findsNothing);
        expect(find.text('Media'), findsNothing);
        Rect card(String name) =>
            tester.getRect(find.byKey(ValueKey('action-$name')));
        final before = [
          for (final name in ['recent', 'file', 'text', 'folder']) card(name),
        ];
        // One row of four, equally wide, with no place left empty.
        expect({for (final box in before) box.top}, hasLength(1));
        expect({for (final box in before) box.width.round()}, hasLength(1));
        for (var i = 1; i < 4; i++) {
          expect(before[i].left, greaterThan(before[i - 1].right));
        }
        final all = tester.getRect(find.byType(SendActions));
        if (size == smallest) {
          expect(
            before.first.top,
            greaterThan(tester.getRect(find.byType(RecipientList)).bottom),
          );
        } else {
          final list = tester.getRect(find.byType(RecipientList));
          expect(before[0].left, greaterThan(list.right));
          // The devices' side is the narrower one: a row needs less
          // room than four cards.
          expect(list.width, lessThan(all.width));
          // The row fills the pane from side to side, as far as the
          // cards go at their widest.
          expect(before[0].left, all.left);
          expect(
            before[3].right,
            closeTo(all.left + math.min(all.width, 584), 3),
          );
        }
        for (final box in before) {
          expect((Offset.zero & size).contains(box.center), isTrue);
        }
        await tester.drag(
          find.byKey(const ValueKey('recipients-grid')),
          const Offset(0, -500),
        );
        await tester.pumpAndSettle();
        expect(rangeOf(tester), last);
        expect(find.text('Device 11').hitTestable(), findsOneWidget);
        expect([
          for (final name in ['recent', 'file', 'text', 'folder']) card(name),
        ], before);
        expect(homePage(tester).pixels, 0);
      });
    }

    // By its short name in every window: it is one of a row of four.
    for (final (size, name) in [(smallest, 'Recent'), (usual, 'Recent')]) {
      testWidgets('at ${size.width.toInt()} × ${size.height.toInt()} the '
          'card of recent files says "$name" and opens the app\'s own page '
          'of them; the ticked ones are listed for sending, and no file can '
          'be dropped on that page', (tester) async {
        final drops = app.fakeShell.drops = FileDrops((_) {});
        app.current = app.current.copyWith(target: phone);
        app.fakeShell.recent = RecentFound([
          RecentFile(
            path: '/Users/me/Desktop/a.png',
            bytes: 1000,
            at: DateTime.now(),
          ),
        ]);
        send.rows = twelve(chosen: 1);
        await pump(tester, size: size, wordFont: true);
        await tester.pump();
        expect(drops.taking, isTrue);
        final card = find.byKey(const ValueKey('action-recent'));
        expect(
          find.descendant(of: card, matching: find.text(name)),
          findsOneWidget,
        );
        await tester.tap(card);
        await tester.pumpAndSettle();
        expect(find.byType(RecentPage), findsOneWidget);
        expect(send.chosenChecks, 1);
        expect(drops.taking, isFalse);
        await tester.tap(find.text('a.png'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Review 1 file'));
        await tester.pumpAndSettle();
        expect(find.byType(RecentPage), findsNothing);
        expect(send.prepared.single.file.path, '/Users/me/Desktop/a.png');
        expect(send.preparedFrom, PickSource.recent);
      });
    }

    testWidgets('a small window with two panels above: one row of devices '
        'shows, the cards stay at the foot, and the window does not '
        'scroll', (tester) async {
      app.current = app.current.copyWith(target: phone);
      send.rows = twelve();
      send.set(running: true);
      send.activeView = going(
        'Pixel 8',
        progress: const Transfer(done: 1000, total: 4000),
      );
      app.arriving = const Transfer(done: 1000000000, total: 4000000000);
      app.set(receiving: 'Receiving file 1 of 2…');
      await pump(tester, size: smallest, wordFont: true);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(HomePanel), findsNWidgets(2));
      expect(rangeOf(tester), '1–1 of 12');
      final cards = tester.getRect(find.byType(SendActions));
      expect(cards.bottom, lessThanOrEqualTo(smallest.height));
      expect(homePage(tester).maxScrollExtent, 0);
      expect(
        tester.getRect(find.byKey(const ValueKey('recipients-grid'))).bottom,
        lessThanOrEqualTo(cards.top),
      );
    });

    testWidgets('a window too low for three rows of devices: the list '
        'gives way to fewer, the cards stay at the foot, and the window '
        'does not scroll', (tester) async {
      app.current = app.current.copyWith(target: phone);
      send.rows = twelve();
      const low = Size(420, 400);
      await pump(tester, size: low, wordFont: true);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(rangeOf(tester), '1–2 of 12');
      expect(homePage(tester).maxScrollExtent, 0);
      final cards = tester.getRect(find.byType(SendActions));
      expect(cards.bottom, closeTo(low.height - 12, 0.5));
      expect(
        tester.getRect(find.byKey(const ValueKey('recipients-grid'))).bottom,
        lessThanOrEqualTo(cards.top),
      );
    });

    testWidgets('a window made smaller and larger keeps what is ticked, '
        'the devices in view, and the panels of what runs', (tester) async {
      app.current = app.current.copyWith(target: phone);
      send.rows = twelve();
      send.set(running: true);
      send.activeView = going(
        'Pixel 8',
        progress: const Transfer(done: 1000, total: 4000),
      );
      await pump(tester, wordFont: true);
      // Six rows up.
      final row = tester.getSize(find.byKey(const ValueKey('d0'))).height;
      await tester.drag(
        find.byKey(const ValueKey('recipients-grid')),
        Offset(0, -6 * row),
      );
      await tester.pumpAndSettle();
      expect(rangeOf(tester), '7–10 of 12');
      final list = tester.state(find.byType(RecipientList));
      for (final size in [smallest, const Size(1190, 735), usual]) {
        sized(tester, size);
        await tester.pump();
        await tester.pump();
        expect(tester.takeException(), isNull);
        // The same list, not a new one: it kept where it stood.
        expect(tester.state(find.byType(RecipientList)), same(list));
        // The row that was first in view still is.
        expect(find.text('Device 6').hitTestable(), findsOneWidget);
        expect(find.text('Device 0').hitTestable(), findsNothing);
        expect(find.text('2 selected'), findsOneWidget);
        expect(find.byType(HomePanel), findsOneWidget);
      }
      expect(rangeOf(tester), '7–10 of 12');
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
    testWidgets('Settings opens in the window, under a bar with the way '
        'back and their name; the way back returns to home', (tester) async {
      await pump(tester);
      expect(find.byKey(const ValueKey('bar-back')), findsNothing);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsOneWidget);
      expect(find.text('Send to'), findsNothing);
      expect(find.byType(SendActions), findsNothing);
      // One bar, as on home: the arrow in its square, then "Settings";
      // no brand and no gear in it, and the "?" at its end.
      final bar = find.byType(DeskBar);
      expect(bar, findsOneWidget);
      final back = find.byKey(const ValueKey('bar-back'));
      expect(find.descendant(of: bar, matching: back), findsOneWidget);
      expect(find.byTooltip('Back to home'), findsOneWidget);
      expect(
        find.descendant(of: bar, matching: find.text('Settings')),
        findsOneWidget,
      );
      expect(find.text('File Syncer'), findsNothing);
      expect(
        find.descendant(
          of: bar,
          matching: find.byTooltip('How to use File Syncer'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('bar-activity')), findsNothing);
      expect(
        tester.getRect(find.byType(DeskSettings)).top,
        tester.getRect(bar).bottom,
      );
      // They start on Setup.
      expect(tabOpen(tester), SettingsTab.setup);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsNothing);
      expect(find.text('Send to'), findsOneWidget);
      expect(find.text('File Syncer'), findsOneWidget);
    });

    testWidgets('settings that are opened again start on Setup; a page '
        'opened from a section returns to that section', (tester) async {
      await pump(tester);
      await openSettings(tester, SettingsTab.app);
      await click(tester, find.byKey(const ValueKey('app-language')));
      await tester.pumpAndSettle();
      expect(find.byType(TidePage), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(TidePage), findsNothing);
      expect(find.byType(DeskSettings), findsOneWidget);
      expect(tabOpen(tester), SettingsTab.app);
      await tester.tap(find.byKey(const ValueKey('bar-back')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(tabOpen(tester), SettingsTab.setup);
    });

    testWidgets('Escape leaves the settings', (tester) async {
      await pump(tester);
      await openSettings(tester, SettingsTab.receiving);
      expect(find.byType(DeskSettings), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsNothing);
      expect(find.text('Send to'), findsOneWidget);
    });

    TextButton settingsButton(WidgetTester tester) => tester.widget<TextButton>(
      find.ancestor(
        of: find.text('Settings'),
        matching: find.byType(TextButton),
      ),
    );

    testWidgets(
      'coming back from Settings that were opened with the keyboard focuses the Settings button',
      (tester) async {
        await pump(tester);
        settingsButton(tester).focusNode!.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.byType(DeskSettings), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(settingsButton(tester).focusNode!.hasFocus, isTrue);
      },
    );

    testWidgets(
      'coming back from Settings that were opened with a click leaves the Settings button unfocused',
      (tester) async {
        await pump(tester);
        await openSettings(tester, SettingsTab.app);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(settingsButton(tester).focusNode!.hasFocus, isFalse);
      },
    );

    testWidgets('Enter on the page of the name saves the name', (tester) async {
      await pump(tester);
      await openSettings(tester);
      await click(tester, find.byKey(const ValueKey('setup-rename')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Work Mac');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(app.calls, ['setName Work Mac']);
      expect(find.byType(TidePage), findsNothing);
      expect(find.text('Work Mac'), findsOneWidget);
    });

    testWidgets('Escape over the page of the name closes only that page '
        'and saves nothing; a second Escape leaves Settings', (tester) async {
      await pump(tester);
      await openSettings(tester);
      await click(tester, find.byKey(const ValueKey('setup-rename')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Work Mac');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(TidePage), findsNothing);
      expect(find.byType(DeskSettings), findsOneWidget);
      expect(app.calls, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsNothing);
    });

    testWidgets('the Settings button is on home only', (tester) async {
      await pump(tester);
      expect(find.widgetWithText(BarButton, 'Settings'), findsOneWidget);
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.byType(DeskBar), findsOneWidget);
      expect(find.widgetWithText(BarButton, 'Settings'), findsNothing);
      expect(find.text('Settings'), findsOneWidget, reason: 'the bar\'s name');
    });

    testWidgets('each section holds its parts', (tester) async {
      await pump(tester);
      await openSettings(tester);
      for (final label in [
        'This Mac',
        'MacBook Pro',
        'Rename',
        'Connect your devices',
        'Add another device',
        'Join my devices',
        'Missing a device?',
        'Check connection',
        'Encryption & recovery',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Save files to'), findsNothing);

      await goTo(tester, SettingsTab.receiving);
      for (final label in [
        'When files arrive',
        'Save automatically',
        'Ask me first',
        'Save files to',
        'Documents / phone-screenshots',
        'Change folder',
        'After saving',
        'Just notify me',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Show in Finder'), findsNWidgets(2));
      expect(find.text('Connect your devices'), findsNothing);

      await goTo(tester, SettingsTab.app);
      for (final label in [
        'Preferences',
        'Language',
        'System default',
        'Start at login',
        'File Syncer',
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(
        find.text('Quit File Syncer'),
        findsNothing,
        reason: 'a Mac has it in its menu',
      );
    });

    testWidgets('the check for updates and its switch are in App when '
        'there is an updater', (tester) async {
      final updater = FakeUpdater();
      addTearDown(updater.dispose);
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
      await openSettings(tester, SettingsTab.app);
      expect(find.text('Check for updates'), findsOneWidget);
      expect(find.text('Check automatically'), findsOneWidget);
      await click(tester, find.byKey(const ValueKey('app-update')));
      await tester.pump();
      expect(updater.calls, isNotEmpty);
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

    testWidgets('⌘, opens the settings on a Mac, Ctrl+, on Windows', (
      tester,
    ) async {
      await pump(tester);
      await press(tester, LogicalKeyboardKey.controlLeft);
      expect(find.byType(DeskSettings), findsNothing, reason: 'not a Mac\'s');
      await press(tester, LogicalKeyboardKey.metaLeft);
      expect(find.byType(DeskSettings), findsOneWidget);
      // As from the bar: the first section.
      expect(tabOpen(tester), SettingsTab.setup);
      // Open already, it stays on the section that is open.
      await goTo(tester, SettingsTab.app);
      await press(tester, LogicalKeyboardKey.metaLeft);
      expect(tabOpen(tester), SettingsTab.app);
      expect(find.text('Start at login'), findsOneWidget);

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
      expect(find.text('This PC'), findsOneWidget);
    });

    for (final lang in ['en', 'ru', 'sr']) {
      for (final size in [smallest, usual, const Size(1280, 800)]) {
        for (final count in [2, 12]) {
          testWidgets('where files can be dragged onto the window, the sign '
              'of it fills the room Home leaves free and lies over '
              'nothing: $lang at $size with $count devices', (tester) async {
            app.fakeShell.drops = FileDrops((_) {});
            app.current = app.current.copyWith(language: lang);
            send.rows = [
              for (var i = 0; i < count; i++)
                DeviceChoice(
                  SavedDevice(id: 'd$i', name: 'Device $i'),
                  found: true,
                  chosen: i == 0,
                ),
            ];
            await pump(tester, size: size, wordFont: true);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final invite = find.byKey(const ValueKey('drop-invite'));
            final cards = tester.getRect(find.byType(SendActions));
            final list = tester.getRect(find.byType(RecipientList));
            if (count == 2) {
              // With room to spare it is there, and large.
              expect(invite, findsOneWidget);
              expect(tester.getSize(invite).height, greaterThanOrEqualTo(44));
            }
            if (invite.evaluate().isEmpty) return;
            expect(
              find.descendant(
                of: invite,
                matching: find.text(app.strings.dropInvite),
              ),
              findsOneWidget,
            );
            final box = tester.getRect(invite);
            expect(box.overlaps(cards), isFalse, reason: 'over the cards');
            expect(box.overlaps(list), isFalse, reason: 'over the devices');
            expect(box.bottom, lessThanOrEqualTo(size.height));
            expect(box.left, greaterThanOrEqualTo(0));
            expect(box.right, lessThanOrEqualTo(size.width));
            // What is under it can still be clicked.
            expect(
              find.byKey(const ValueKey('action-file')).hitTestable(),
              findsOneWidget,
            );
          });
        }
      }
    }

    testWidgets('while a send runs nothing invites to drag files here, and '
        'a line at the cards says when more can be sent', (tester) async {
      app.fakeShell.drops = FileDrops((_) {});
      for (final size in [smallest, usual, const Size(1280, 800)]) {
        send.set(running: false);
        await pump(tester, size: size, wordFont: true);
        await tester.pumpAndSettle();
        const busy = 'You can send more when this send ends.';
        expect(find.text(busy), findsNothing);
        send.set(running: true);
        await tester.pumpAndSettle();
        expect(find.text(busy), findsOneWidget, reason: '$size');
        expect(find.byKey(const ValueKey('drop-invite')), findsNothing);
        expect(tester.takeException(), isNull);
      }
      send.set(running: false);
    });

    testWidgets('in a wide window the line stands under the cards, which '
        'stay where they are', (tester) async {
      await pump(tester);
      final files = tester.getRect(find.byKey(const ValueKey('action-file')));
      send.set(running: true);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(const ValueKey('action-file'))), files);
      expect(
        tester.getRect(find.byKey(const ValueKey('cards-off'))).top,
        greaterThan(files.bottom),
      );
      send.set(running: false);
    });

    testWidgets('without it (a phone) Home says nothing of dragging', (
      tester,
    ) async {
      await pump(tester);
      expect(find.byKey(const ValueKey('drop-invite')), findsNothing);
    });

    for (final windows in [false, true]) {
      testWidgets('${windows ? 'Ctrl' : '⌘'}V lists the files that were '
          'copied in another program, as if they were chosen; with none '
          'copied it says so; in Settings the keys stay with the field '
          'that is typed in', (tester) async {
        final tmp = Directory.systemTemp.createTempSync('pasted');
        addTearDown(() => tmp.deleteSync(recursive: true));
        final file = File('${tmp.path}/a.pdf')..writeAsStringSync('a');
        var copied = [file.path];
        var asked = 0;
        app.fakeShell.drops = FileDrops(
          (_) {},
          copied: () async {
            asked++;
            return copied;
          },
        );
        sized(tester, usual);
        await tester.pumpWidget(
          Device(
            phone: false,
            child: MaterialApp(
              theme: appTheme(Brightness.light, desktop: true),
              home: DesktopWindow(
                app: app,
                send: send,
                joiner: joiner,
                home: '/Users/me',
                windows: windows,
              ),
            ),
          ),
        );
        await tester.pump();
        final held = windows
            ? LogicalKeyboardKey.controlLeft
            : LogicalKeyboardKey.metaLeft;
        Future<void> paste() async {
          await tester.sendKeyDownEvent(held);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
          await tester.sendKeyUpEvent(held);
          await tester.pump();
        }

        await paste();
        expect(
          [for (final picked in send.prepared) picked.file.path],
          [file.path],
        );
        expect(send.preparedFrom, PickSource.files);

        copied = [];
        await paste();
        expect(send.calls, contains('nothingCopied'));

        expect(asked, 2);
        app.fakeShell.openSettings();
        await tester.pumpAndSettle();
        await paste();
        expect(asked, 2);
      });
    }

    for (final way in ['Escape', 'its arrow', 'a page over it']) {
      testWidgets('the keys of Home work again after $way closed what was '
          'open', (tester) async {
        var asked = 0;
        app.fakeShell.drops = FileDrops(
          (_) {},
          copied: () async {
            asked++;
            return [];
          },
        );
        await pump(tester);
        await tester.pump();
        Future<void> press(LogicalKeyboardKey key) async {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
          await tester.sendKeyEvent(key);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
          await tester.pumpAndSettle();
        }

        if (way == 'a page over it') {
          await tester.tap(find.byKey(const ValueKey('bar-activity')));
          await tester.pumpAndSettle();
          expect(find.byType(ActivityScreen), findsOneWidget);
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        } else {
          await press(LogicalKeyboardKey.comma);
          expect(find.byType(DeskSettings), findsOneWidget);
          if (way == 'Escape') {
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          } else {
            await tester.tap(find.byKey(const ValueKey('bar-back')));
          }
        }
        await tester.pumpAndSettle();
        expect(find.byType(DeskSettings), findsNothing);
        expect(find.byType(ActivityScreen), findsNothing);
        await press(LogicalKeyboardKey.keyV);
        expect(asked, 1);
        await press(LogicalKeyboardKey.comma);
        expect(find.byType(DeskSettings), findsOneWidget);
      });
    }

    testWidgets('files shared from another program wait on Home, in place '
        'of the cards, until a device is ticked; Settings make way for '
        'them', (tester) async {
      await pump(tester);
      app.fakeShell.openSettings();
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsOneWidget);

      send.handedOver = Held(
        files: [PickedFile(File('/x/Trip.pdf'))],
        bytes: 9,
      );
      send.poke();
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsNothing);
      expect(find.byKey(const ValueKey('shared-panel')), findsOneWidget);
      expect(find.text('Trip.pdf'), findsOneWidget);
      expect(find.text(stringsOf(Lang.en).sharedChooseDesk), findsOneWidget);
      expect(find.byType(SendActions), findsNothing);

      await tester.tap(find.byKey(const ValueKey('shared-cancel')));
      await tester.pumpAndSettle();
      expect(send.calls, contains('dropHeld'));
      expect(find.byKey(const ValueKey('shared-panel')), findsNothing);
    });

    for (final size in [usual, smallest]) {
      for (final lang in Lang.values) {
        testWidgets('what was shared fits a window of '
            '${size.width.toInt()} in $lang', (tester) async {
          app.current = app.current.copyWith(language: lang.name);
          send.handedOver = Held(
            files: [for (var i = 0; i < 21; i++) PickedFile(File('/x/$i.pdf'))],
            bytes: 61700000,
          );
          await pump(tester, size: size, wordFont: true);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final box = tester.getRect(
            find.byKey(const ValueKey('shared-panel')),
          );
          expect(box.bottom, lessThanOrEqualTo(size.height));
          expect(box.right, lessThanOrEqualTo(size.width));
        });
      }
    }

    testWidgets('files dragged onto Home are listed for sending: a hint '
        'says so while they are held over the window; Settings take none, '
        'nor does a send that runs', (tester) async {
      final tmp = Directory.systemTemp.createTempSync('dropped');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final file = File('${tmp.path}/a.pdf')..writeAsStringSync('a');
      final told = <bool>[];
      final drops = app.fakeShell.drops = FileDrops(told.add);
      await pump(tester);
      await tester.pump();
      expect(drops.taking, isTrue);

      drops.entered();
      await tester.pump();
      expect(find.text('Drop the files here to send them'), findsOneWidget);
      drops.dropped([file.path]);
      await tester.pump();
      expect(find.byKey(const ValueKey('drop-hint')), findsNothing);
      expect(
        [for (final picked in send.prepared) picked.file.path],
        [file.path],
      );
      expect(send.preparedFrom, PickSource.files);

      // An empty folder: said, nothing listed.
      final empty = Directory('${tmp.path}/Empty')..createSync();
      drops.dropped([empty.path]);
      await tester.pump();
      expect(send.calls, contains('nothingInFolder'));

      // Settings are not the place for it.
      app.fakeShell.openSettings();
      await tester.pumpAndSettle();
      expect(drops.taking, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(drops.taking, isTrue);

      // Nor a send under way.
      send.set(running: true);
      await tester.pump();
      await tester.pump();
      expect(drops.taking, isFalse);
    });

    testWidgets('the Help of the menu opens the guide, over Home and over '
        'the settings; not over a page that is in front', (tester) async {
      await pump(tester);
      app.fakeShell.openHelp();
      await tester.pumpAndSettle();
      expect(find.byType(HelpPage), findsOneWidget);
      // The guide is in front: once is enough.
      app.fakeShell.openHelp();
      await tester.pumpAndSettle();
      expect(find.byType(HelpPage), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(HelpPage), findsNothing);
      app.fakeShell.openSettings();
      await tester.pumpAndSettle();
      app.fakeShell.openHelp();
      await tester.pumpAndSettle();
      expect(find.byType(HelpPage), findsOneWidget);
    });

    testWidgets('the menu\'s Settings… opens the settings', (tester) async {
      await pump(tester);
      app.fakeShell.openSettings();
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsOneWidget);
      expect(tabOpen(tester), SettingsTab.setup);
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
      await tester.tap(find.text('Set up my first device'));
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
        focused.context!.findAncestorWidgetOfExactType<TransfersPage>(),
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
    testWidgets('a window that was closed and is opened again starts on '
        'home: what is over was put away when it was hidden, not when '
        'another program only came in front', (tester) async {
      await pump(tester);
      final binding = tester.binding;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(send.calls, isNot(contains('leftScreen')));
      expect(app.calls, isNot(contains('putAwayResults')));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      expect(send.calls.where((c) => c == 'leftScreen'), hasLength(1));
      expect(app.calls.where((c) => c == 'putAwayResults'), hasLength(1));
      // Hidden still: once.
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(send.calls.where((c) => c == 'leftScreen'), hasLength(1));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(send.calls.where((c) => c == 'leftScreen'), hasLength(1));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      expect(send.calls.where((c) => c == 'leftScreen'), hasLength(2));
      expect(app.calls.where((c) => c == 'putAwayResults'), hasLength(2));
    });

    testWidgets('old texts are put away when the window comes back, '
        'before anybody reads them', (tester) async {
      await pump(tester);
      final binding = tester.binding;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      app.calls.clear();
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(app.calls, contains('putAwayOldTexts'));
    });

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

    testWidgets('a shown window does not look for the devices again every '
        'so often: not in front, not behind another program, not hidden '
        '(owner: only when the app is opened)', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      final binding = tester.binding;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(send.visible, isNot(isTrue));
      await tester.pumpWidget(const SizedBox());
      expect(send.visible, isNot(isTrue));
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
      ActionArt art(String key) => tester.widget<ActionArt>(
        find.descendant(
          of: find.byKey(ValueKey(key)),
          matching: find.byType(ActionArt),
        ),
      );
      expect(art('action-file').kind, ActionKind.files);
      expect(art('action-text').kind, ActionKind.text);
      expect(art('action-folder').kind, ActionKind.folders);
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

    testWidgets('each of the three cards asks the ticked devices whether '
        'they are there, and opens its chooser or its page without waiting', (
      tester,
    ) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      for (final (n, (label, opens)) in [
        ('Files', 'chooseFiles'),
        ('Folders', 'chooseFolderToSend'),
      ].indexed) {
        app.fakeShell.calls.clear();
        await tester.tap(find.text(label));
        await tester.pump();
        expect(send.chosenChecks, n + 1, reason: label);
        expect(send.shellAtCheck.last, isEmpty, reason: label);
        expect(app.fakeShell.calls, [opens], reason: label);
      }
      await tester.tap(find.byKey(const ValueKey('action-text')));
      await tester.pumpAndSettle();
      expect(send.chosenChecks, 3);
      expect(find.byType(ComposePage), findsOneWidget);
    });

    testWidgets('a computer has three cards in one row: Files, Text and '
        'Folders, and no Media; Folders lists the folder with where its '
        'files lie, and nothing asks which', (tester) async {
      app.current = app.current.copyWith(target: phone);
      app.fakeShell.folderPicked = [
        PickedFile(File(r'C:\Trip\a.jpg'), folder: 'Trip'),
      ];
      await pump(tester, wordFont: true);
      final file = tester.getRect(find.byKey(const ValueKey('action-file')));
      final folder = tester.getRect(
        find.byKey(const ValueKey('action-folder')),
      );
      final text = tester.getRect(find.byKey(const ValueKey('action-text')));
      expect(find.byKey(const ValueKey('action-media')), findsNothing);
      expect(find.text('Media'), findsNothing);
      expect(text.top, file.top);
      expect(text.left, greaterThan(file.right));
      expect(folder.top, file.top);
      expect(folder.left, greaterThan(text.right));
      await tester.tap(find.text('Folders'));
      await tester.pumpAndSettle();
      expect(find.text('What do you want to send?'), findsNothing);
      expect(app.fakeShell.calls, ['chooseFolderToSend']);
      expect(send.calls, ['prepare 1']);
      expect(send.prepared.single.folder, 'Trip');
      send.calls.clear();
      app.fakeShell.folderPicked = [];
      await tester.tap(find.text('Folders'));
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
      expect(find.text('Review before sending'), findsOneWidget);
      expect(find.text('To Pixel 8'), findsOneWidget);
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
      final page = find.byType(SendDetail, skipOffstage: false);
      final state = tester.state(page);
      // Across the window's compact layout (under 680) and the page's own
      // two columns (from 760).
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
      expect(find.widgetWithText(Envelope, 'Pixel 8'), findsOneWidget);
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
      expect(find.widgetWithText(Envelope, 'Pixel 8, PC'), findsOneWidget);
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
      await tester.tap(find.widgetWithText(TxButton, 'Send'));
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
      await tester.tap(find.widgetWithText(TxButton, 'Send'));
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
      await tester.tap(find.widgetWithText(TxButton, 'Send'));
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
    testWidgets('Add another device opens its page over the window, with '
        'the digits; Escape leaves it and closes the adding', (tester) async {
      await pump(tester);
      await openSettings(tester);
      await click(tester, find.byKey(const ValueKey('setup-add')));
      await tester.pumpAndSettle();
      expect(find.byType(TidePage), findsOneWidget);
      expect(app.calls, ['openAdding']);
      expect(find.text('418 205'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(TidePage), findsNothing);
      expect(app.calls, ['openAdding', 'closeAdding']);
      expect(find.byType(DeskSettings), findsOneWidget);
    });

    testWidgets('Join my devices warns on its page while the last search '
        'found devices of this Mac\'s; Cancel leaves the key as it was', (
      tester,
    ) async {
      // A device of version 1 is not one of its devices: it is not left.
      send.found = [found('old', 'Pixel 6', outdated: true)];
      await pump(tester);
      await openSettings(tester);
      await click(tester, find.byKey(const ValueKey('setup-join')));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(find.byKey(const ValueKey('join-leaves')), findsNothing);
      await click(tester, find.byKey(const ValueKey('join-cancel')));
      await tester.pumpAndSettle();
      send.found = [
        found('p1', 'Pixel 8'),
        found('old', 'Pixel 6', outdated: true),
      ];
      final key = app.current.key;
      await click(tester, find.byKey(const ValueKey('setup-join')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('join-leaves')), findsOneWidget);
      await click(tester, find.byKey(const ValueKey('join-cancel')));
      await tester.pumpAndSettle();
      expect(find.byType(TidePage), findsNothing);
      expect(joiner.typed, isEmpty);
      expect(app.calls, isEmpty);
      expect(app.current.key, key);
    });

    testWidgets('Encryption & recovery: Reset encryption asks first, and '
        'confirmed makes a new key', (tester) async {
      final key = app.current.key;
      await pump(tester);
      await openSettings(tester);
      await click(tester, find.byKey(const ValueKey('setup-recovery')));
      await tester.pumpAndSettle();
      await click(tester, find.byKey(const ValueKey('recovery-reset')));
      await tester.pumpAndSettle();
      await click(tester, find.byKey(const ValueKey('reset-cancel')));
      await tester.pumpAndSettle();
      expect(app.calls, isEmpty);
      expect(app.current.key, key);
      await click(tester, find.byKey(const ValueKey('recovery-reset')));
      await tester.pumpAndSettle();
      await click(tester, find.byKey(const ValueKey('reset-confirm')));
      await tester.pumpAndSettle();
      expect(app.calls, ['startOver']);
      expect(app.current.key, isNot(key));
      expect(find.text('New key created'), findsOneWidget);
      await click(tester, find.byKey(const ValueKey('newkey-done')));
      await tester.pumpAndSettle();
      expect(find.byType(DeskSettings), findsOneWidget);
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

    // Review Focus 3, and the window of the brief's own test, which named
    // 460: the three rows, and what each opens, at the smallest window and
    // the usual one, in each language, with the system's text as it is and
    // twice as large, and a name of 30 letters.
  });

  group('receiving', () {});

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

    testWidgets('the ? at the end of the bar of Settings opens the short '
        'guide, and nothing plays or turns; Watch how it works there opens '
        'the film; home has no ?', (tester) async {
      final player = fakeFilm();
      await pump(tester);
      expect(find.byTooltip(help), findsNothing);
      await openSettings(tester);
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
      // At the far end, on the line of the way back.
      final back = tester.getRect(find.byKey(const ValueKey('bar-back')));
      final box = tester.getRect(mark);
      expect(box.left, greaterThan(back.right));
      expect(box.center.dy, back.center.dy);
      expect(
        box.right,
        greaterThan(tester.getRect(find.byType(DeskBar)).right - 40),
      );
      await tester.tap(mark);
      await tester.pumpAndSettle();
      expect(find.byType(HelpPage), findsOneWidget);
      expect(player.calls, isEmpty);
      await tester.ensureVisible(find.byKey(const ValueKey('help-watch')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('help-watch')));
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsOneWidget);
      expect(player.calls, ['open']);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsNothing);
      expect(find.byType(HelpPage), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(HelpPage), findsNothing);
      expect(find.byType(DeskSettings), findsOneWidget);
    });

    testWidgets('the ? is there on every section of Settings, and coming '
        'back from the guide keeps the section', (tester) async {
      await pump(tester);
      await openSettings(tester);
      for (final tab in SettingsTab.values) {
        await goTo(tester, tab);
        expect(find.byTooltip(help), findsOneWidget, reason: '$tab');
        await tester.tap(find.byTooltip(help));
        await tester.pumpAndSettle();
        expect(find.byType(HelpPage), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(HelpPage), findsNothing);
        expect(
          tester
              .widget<Segmented<SettingsTab>>(
                find.byKey(const ValueKey('settings-tabs')),
              )
              .value,
          tab,
        );
      }
    });

    testWidgets('Help → Reorder devices closes Settings too: home, choosing '
        'two devices by clicking', (tester) async {
      send.rows = [
        const DeviceChoice(phone, found: true, chosen: false),
        const DeviceChoice(
          SavedDevice(id: 'pc2', name: 'PC'),
          found: true,
          chosen: false,
        ),
      ];
      await pump(tester);
      await openSettings(tester);
      await tester.tap(find.byTooltip(help));
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('help-reorder'));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(HelpPage), findsNothing);
      expect(find.byType(DeskSettings), findsNothing);
      expect(find.byType(DeskHome), findsOneWidget);
      expect(send.reordering, isTrue);
    });

    testWidgets('the clock in the bar of home, before Settings, opens '
        'Activity over the window; Escape comes back to the same home, '
        'with the focus on the clock', (tester) async {
      await pump(tester);
      final clock = find.byKey(const ValueKey('bar-activity'));
      final look = tester.getRect(find.byKey(const ValueKey('bar-appearance')));
      final gear = tester.getRect(settingsButton);
      final box = tester.getRect(clock);
      expect(look.right, lessThanOrEqualTo(box.left));
      expect(box.right, lessThanOrEqualTo(gear.left));
      expect(
        tester
            .widget<SymbolIcon>(
              find.descendant(of: clock, matching: find.byType(SymbolIcon)),
            )
            .symbol,
        Symbol.history,
      );
      final home = tester.state(find.byType(DeskHome));
      // Reached with the keyboard: the focus is on it, and Enter opens.
      FocusNode focus() => Focus.of(
        tester.element(
          find.descendant(of: clock, matching: find.byType(SymbolIcon)),
        ),
      );
      focus().requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(ActivityScreen), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(ActivityScreen), findsNothing);
      expect(tester.state(find.byType(DeskHome)), same(home));
      expect(focus().hasPrimaryFocus, isTrue);
    });

    testWidgets('a click on the clock and the way back leave nothing '
        'focused: the clock has no ring of the keyboard', (tester) async {
      await pump(tester);
      final clock = find.byKey(const ValueKey('bar-activity'));
      await tester.tap(clock);
      await tester.pumpAndSettle();
      expect(find.byType(ActivityScreen), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(ActivityScreen), findsNothing);
      expect(
        Focus.of(
          tester.element(
            find.descendant(of: clock, matching: find.byType(SymbolIcon)),
          ),
        ).hasFocus,
        isFalse,
      );
    });

    testWidgets('a small window has the clock alone, a wide one the word '
        'Activity beside it', (tester) async {
      await pump(tester, size: const Size(420, 540));
      final clock = find.byKey(const ValueKey('bar-activity'));
      expect(
        find.descendant(of: clock, matching: find.text('Activity')),
        findsNothing,
      );
      expect(find.byTooltip('Activity'), findsOneWidget);
      await pump(tester, size: const Size(1000, 646));
      expect(
        find.descendant(of: clock, matching: find.text('Activity')),
        findsOneWidget,
      );
    });

    testWidgets('the first start offers it, under the two ways', (
      tester,
    ) async {
      final player = fakeFilm();
      keyless();
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('watch-tutorial')));
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsOneWidget);
      expect(player.calls, ['open']);
      expect(app.calls, isEmpty);
    });

    testWidgets('Setup has Check connection in "Missing a device?", which '
        'opens its page', (tester) async {
      await pump(tester);
      await openSettings(tester);
      final check = find.byKey(const ValueKey('setup-check'));
      expect(check, findsOneWidget);
      await click(tester, check);
      await tester.pumpAndSettle();
      expect(find.byType(ConnectionPage), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(ConnectionPage), findsNothing);
      expect(find.byType(DeskSettings), findsOneWidget);
    });

    for (final lang in Lang.values) {
      testWidgets('in ${lang.code} at text ×2 in a 420 × 540 window: the '
          'first start and the bar keep their words whole and take their '
          'clicks', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        const size = Size(420, 540);
        keyless(language: lang.code);
        final s = app.strings;
        await pump(tester, size: size, wordFont: true);
        expect(tester.takeException(), isNull);
        await fit.reachable(
          tester,
          find.byKey(const ValueKey('watch-tutorial')),
          size,
          'watch',
        );
        fit.wordsWhole(tester, 'the first start', known: knownCuts);

        app.current = app.current.copyWith(key: testKey.encode());
        app.set();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(s.activity, isNotEmpty);
        await fit.reachable(
          tester,
          find.byKey(const ValueKey('bar-activity')),
          size,
          'activity',
        );
        await fit.reachable(tester, settingsButton, size, 'Settings');
      });
    }
  });

  group('general', () {
    testWidgets('the language can be changed in the window', (tester) async {
      await pumpLocalized(tester);
      await openSettings(tester, SettingsTab.app);
      await click(tester, find.byKey(const ValueKey('app-language')));
      await tester.pumpAndSettle();
      await click(tester, find.byKey(const ValueKey('language-ru')));
      await tester.pumpAndSettle();
      expect(app.calls, ['setLanguage ru']);
      expect(find.byType(TidePage), findsNothing);
      expect(find.text(stringsOf(Lang.ru).preferences), findsOneWidget);
      expect(find.text(stringsOf(Lang.ru).settings), findsOneWidget);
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
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // A small window has the gear alone: its word is what it tells.
      expect(find.byTooltip(s.settings), findsOneWidget);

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

      await tester.tap(settingsButton);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byTooltip(s.backToHome), findsOneWidget);
      // The three sections stand side by side, or one under the other
      // where a word of one would not fit in a third of the row: the test
      // font is near twice as wide as a computer's. In the window either
      // way.
      final tabs = [
        for (final tab in SettingsTab.values)
          tester.getRect(find.byKey(ValueKey('segment-$tab'))),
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

      for (final (tab, labels) in [
        (
          SettingsTab.setup,
          [s.rename, s.addDevice, s.joinMine, s.missingDevice, s.recoveryTitle],
        ),
        (
          SettingsTab.receiving,
          [s.whenFilesArrive, s.saveTo, s.changeFolder, s.afterSaved],
        ),
        (SettingsTab.app, [s.startAtLogin, s.language, s.languageName]),
      ]) {
        await goTo(tester, tab);
        expect(tester.takeException(), isNull, reason: tab.name);
        for (final label in labels) {
          expect(find.text(label), findsOneWidget, reason: label);
          await tester.ensureVisible(find.text(label));
        }
        await tester.pump();
        expect(tester.takeException(), isNull, reason: tab.name);
      }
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
            await fit.reachable(tester, settingsButton, size, 'Settings');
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
      await tester.tap(settingsButton);
      await tester.pumpAndSettle();
      for (final tab in SettingsTab.values) {
        await goTo(tester, tab);
        expect(tester.takeException(), isNull, reason: tab.name);
        fit.wordsWhole(
          tester,
          tab.name,
          known: knownCuts,
          names: [app.settings.name, app.settings.folder],
        );
      }
    });
  }

  // Review Focus 3: the three sections and the name box, in each language,
  // at the smallest and the usual window, with the system's text as it is
  // and twice as large, a 30-letter name and a long folder.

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
        await reachable(find.text(s.firstDevice), 'Set up my first device');
        await reachable(find.text(s.joinMine), 'Join my devices');
        await tester.ensureVisible(find.text(s.firstDevice));
        await tester.pump();
        await tester.tap(find.text(s.firstDevice));
        await tester.pumpAndSettle();
        expect(find.byType(DeskHome), findsOneWidget);

        // Home with no device.
        holds('home with no device');
        await reachable(find.text(s.searchAgain), 'search again');
        await reachable(settingsButton, 'Settings');
        for (final label in [s.sendFiles, s.sendFolder, s.sendTextButton]) {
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
        ]) {
          await reachable(find.text(label), label);
        }
        await reachable(settingsButton, 'Settings');
        holds('home, reached');

        // Each section of Settings.
        await tester.tap(settingsButton);
        await tester.pumpAndSettle();
        holds('Settings');
        await reachable(find.byTooltip(s.backToHome), 'Back to home');
        Future<void> keys(List<String> names) async {
          for (final key in names) {
            await fit.reachable(
              tester,
              find.byKey(ValueKey(key)),
              smallest,
              key,
            );
          }
        }

        holds('this Mac');
        await keys([
          'setup-rename',
          'setup-add',
          'setup-join',
          'setup-check',
          'setup-recovery',
        ]);
        await goTo(tester, SettingsTab.receiving);
        holds('receiving');
        await keys(['receiving-change', 'receiving-show']);
        for (final control in ['receiving-ask', 'receiving-after']) {
          for (final value in [false, true]) {
            await fit.reachable(
              tester,
              find.descendant(
                of: find.byKey(ValueKey(control)),
                matching: find.byKey(ValueKey('segment-$value')),
              ),
              smallest,
              '$control $value',
            );
          }
        }
        await goTo(tester, SettingsTab.app);
        holds('general');
        await keys(['app-language', 'app-login', 'app-update', 'app-auto']);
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
        // The grid stands on whole rows: the tile is what is reached,
        // and its words with it.
        await fit.reachable(tester, tile, smallest, name);
        await tester.pumpAndSettle();
        expect(hint.hitTestable(), findsOneWidget, reason: name);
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
        // The grid stands on whole rows: a row at a time.
        final step = tester.getSize(find.byKey(const ValueKey('d0'))).height;
        for (var i = 0; i < 20 && !inList(); i++) {
          await tester.drag(rows, Offset(0, -step));
          await tester.pumpAndSettle();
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
      await fit.reachable(tester, settingsButton, smallest, 'Settings');
      for (final label in [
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
    testWidgets('the first start has the two ways and nothing else: words '
        'at the left, the rows at the right in the usual window, one under '
        'the other in the smallest', (tester) async {
      keyless();
      await pump(tester);
      expect(find.text('Connect your devices'), findsOneWidget);
      expect(find.text(en.circleSetupText), findsOneWidget);
      expect(find.text('Set up my first device'), findsOneWidget);
      expect(find.text(en.firstDeviceHint), findsOneWidget);
      expect(find.text('Join my devices'), findsOneWidget);
      expect(find.text(en.joinMineHint), findsOneWidget);
      expect(find.text('Watch how it works'), findsOneWidget);
      expect(find.byTooltip('How to use File Syncer'), findsNothing);
      // Under the bar with the app's mark and name, which has no Settings
      // yet; nothing to send with.
      expect(find.byType(DeskBar), findsOneWidget);
      expect(find.text('File Syncer'), findsOneWidget);
      expect(find.text('Settings'), findsNothing);
      expect(find.text('Files'), findsNothing);
      expect(find.byType(HomePanels), findsNothing);
      expect(find.byType(TextField), findsNothing);
      final bar = tester.getRect(find.byType(DeskBar));
      final setup = tester.getRect(find.byType(CircleSetup));
      expect(setup.top, bar.bottom);
      expect(setup.size, Size(usual.width, usual.height - bar.height));
      // The app's mark in its tinted square, over the title.
      expect(
        find.descendant(
          of: find.byType(CircleSetup),
          matching: find.byType(BrandMark),
        ),
        findsOneWidget,
      );
      final title = tester.getRect(find.text('Connect your devices'));
      var first = tester.getRect(find.byKey(const ValueKey('step-first')));
      var join = tester.getRect(find.byKey(const ValueKey('step-join')));
      expect(first.left, greaterThan(title.right), reason: 'at the right');
      expect(join.top, greaterThan(first.bottom));
      expect(join.left, first.left);
      expect(app.calls, isEmpty);
      expect(send.calls, isEmpty);

      await pump(tester, size: smallest);
      first = tester.getRect(find.byKey(const ValueKey('step-first')));
      join = tester.getRect(find.byKey(const ValueKey('step-join')));
      expect(
        first.top,
        greaterThan(tester.getRect(find.text(en.circleSetupText)).bottom),
      );
      expect(join.top, greaterThan(first.bottom));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Set up my first device makes a key and shows the main '
        'screen', (tester) async {
      keyless();
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('step-first')));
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
        'version 1 has, Set up my first device looks for the devices at '
        'once, with the new key', (tester) async {
      keyless();
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('step-first')));
      await tester.pumpAndSettle();
      expect(app.calls, ['startFirstDevice']);
      expect(find.byType(DeskHome), findsOneWidget);
      expect(send.calls, ['search']);
    });

    testWidgets('Join my devices: wrong digits say so; right ones lead to '
        'the main screen', (tester) async {
      keyless();
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('step-join')));
      await tester.pumpAndSettle();
      expect(find.byType(TidePage), findsOneWidget);
      expect(find.text(en.joinText), findsOneWidget);
      await tester.enterText(find.byType(TextField), '418205');
      await tester.pump();

      joiner.result = JoinResult.noMatch;
      await click(tester, find.byKey(const ValueKey('join-go')));
      await tester.pumpAndSettle();
      expect(find.text(en.joinNoMatch), findsOneWidget);
      expect(joiner.typed, ['418 205']);
      expect(app.hasKey, isFalse);

      joiner.result = JoinResult.added;
      await click(tester, find.byKey(const ValueKey('join-go')));
      await tester.pumpAndSettle();
      expect(find.text('Added: MacBook Pro'), findsOneWidget);
      expect(app.calls, ['takeKey']);
      await click(tester, find.byKey(const ValueKey('join-done')));
      await tester.pumpAndSettle();
      expect(find.byType(TidePage), findsNothing);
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

          Future<void> reachable(String key) =>
              fit.reachable(tester, find.byKey(ValueKey(key)), size, key);
          void whole(String text) => fit.whole(tester, find.text(text), text);
          Future<void> press(String key) async {
            await tester.ensureVisible(find.byKey(ValueKey(key)));
            await tester.pump();
            await tester.tap(find.byKey(ValueKey(key)));
          }

          holds('the first start');
          whole(s.codeSetupTitle);
          whole(s.circleSetupText);
          whole(s.firstDeviceHint);
          whole(s.joinMineHint);
          await reachable('step-first');
          await reachable('step-join');
          await reachable('watch-tutorial');

          // The join page: empty, looking, with its longest answer, and
          // once the computer is in.
          await press('step-join');
          await tester.pumpAndSettle();
          holds('the join page');
          whole(s.sixDigitCode);
          whole(s.joinText);
          await fit.reachable(tester, find.byType(TextField), size, 'field');
          await reachable('join-cancel');
          await tester.enterText(find.byType(TextField), '418205');
          await tester.pump();
          await reachable('join-go');
          joiner.hold = Completer<void>();
          await press('join-go');
          await tester.pump();
          holds('looking');
          whole(s.joinLooking);
          joiner.result = JoinResult.newDigits;
          joiner.hold!.complete();
          joiner.hold = null;
          await tester.pumpAndSettle();
          holds('the answer');
          whole(s.joinNewDigits);
          await reachable('join-go');
          joiner.result = JoinResult.added;
          await press('join-go');
          await tester.pumpAndSettle();
          holds('added');
          whole(s.addedName(name));
          await reachable('join-done');
          await press('join-done');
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
        'by its parts', (tester) async {
      await pumpPc(tester);
      await openSettings(tester);
      expect(find.text('This PC'), findsOneWidget);
      await goTo(tester, SettingsTab.receiving);
      expect(find.text('Show in Explorer'), findsNWidgets(2));
      expect(find.text('Downloads / File Syncer'), findsOneWidget);
      expect(find.text('Just notify me'), findsOneWidget);
      expect(find.textContaining('Mac'), findsNothing);
      expect(find.textContaining('Finder'), findsNothing);
    });

    testWidgets('home has the bar with the app\'s icon and name, as on a '
        'Mac, and Settings the same bar with the way back', (tester) async {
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
      expect(find.byType(DeskBar), findsOneWidget);
      expect(find.byKey(const ValueKey('bar-back')), findsOneWidget);
      expect(find.byTooltip('Back to home'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DeskBar),
          matching: find.text('Settings'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('a folder outside the user\'s own is shown whole', (
      tester,
    ) async {
      app.current = app.current.copyWith(folder: r'D:\Films');
      await pumpPc(tester);
      await openSettings(tester, SettingsTab.receiving);
      expect(find.text('D: / Films'), findsOneWidget);
      expect(find.byTooltip(r'D:\Films'), findsOneWidget);
    });

    testWidgets('App has Quit File Syncer, with what closing the window '
        'does; it quits', (tester) async {
      await pumpPc(tester);
      await openSettings(tester, SettingsTab.app);
      expect(find.text(en.quitNote), findsOneWidget);
      await click(tester, find.byKey(const ValueKey('app-quit')));
      await tester.pump();
      expect(quits, 1);
    });

    testWidgets('its first start has the same bar as a Mac\'s, with the '
        'app\'s icon and name, and the rest of the window under it', (
      tester,
    ) async {
      app.current = Settings(
        id: app.current.id,
        name: app.current.name,
        folder: app.current.folder,
      );
      await pumpPc(tester);
      await tester.pumpAndSettle();
      final bar = tester.getRect(find.byType(DeskBar));
      expect(
        find.descendant(
          of: find.byType(DeskBar),
          matching: find.byType(AppIcon),
        ),
        findsOneWidget,
      );
      expect(find.text('File Syncer'), findsOneWidget);
      expect(
        tester.getSize(find.byType(CircleSetup)),
        Size(usual.width, usual.height - bar.height),
      );
      expect(find.text('Set up my first device'), findsOneWidget);
    });
  });

  testWidgets('on a Mac the window has no Quit: the menu bar has it', (
    tester,
  ) async {
    await pump(tester);
    await openSettings(tester, SettingsTab.app);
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
