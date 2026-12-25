import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/desk_home.dart';
import 'package:screensync/src/home_panels.dart';
import 'package:screensync/src/home_screen.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/recipients.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/sync_manager.dart';
import 'package:screensync/src/sync_pages.dart';
import 'package:screensync/src/sync_parts.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'sync_fakes.dart';

const line = ValueKey('home-auto-sync');

List<DeviceChoice> rows(int count) => [
  for (var i = 0; i < count; i++)
    DeviceChoice(
      SavedDevice(id: 'd$i', name: 'Device $i'),
      found: true,
      chosen: i == 0,
    ),
];

/// The row of Home that opens **Auto-sync folders**: what tells File
/// Syncer from the others had no way in from Home, only from the
/// settings (the critique of 2026-12-24, and the owner's word that day).
/// Since 2026-12-25 it is a row of its own, at the foot of a phone's
/// Home.
void main() {
  setUpAll(fit.loadWordFont);

  Widget homeOf(SyncBench bench) => bench.phone
      ? HomeScreen(
          app: bench.app,
          send: bench.send,
          joiner: FakeJoiner(bench.app),
          hasAccess: () async => true,
          askAccess: () async {},
        )
      : Scaffold(
          body: DeskHome(
            app: bench.app,
            send: bench.send,
            onSendFiles: () {},
            onSendText: () {},
            onAddDevice: () {},
          ),
        );

  Future<SyncBench> home(
    WidgetTester tester,
    On system, {
    int devices = 3,
    void Function(SyncBench bench)? before,
    String lang = 'en',
    Size? size,
    double scale = 1,
    bool wordFont = false,
  }) async {
    final bench = SyncBench(system, lang: lang);
    // A phone has no card of recent files (Android since 2.7.9).
    if (bench.phone) bench.app.fakeShell.listsRecent = false;
    bench.send.rows = rows(devices);
    before?.call(bench);
    await bench.pump(
      tester,
      homeOf(bench),
      size: size,
      textScale: scale,
      wordFont: wordFont,
    );
    await tester.pumpAndSettle();
    return bench;
  }

  /// The colour of the row's words.
  Color colourOf(WidgetTester tester) => tester
      .widget<Text>(
        find.descendant(of: find.byKey(line), matching: find.byType(Text)),
      )
      .style!
      .color!;

  /// The colour of the sign before them.
  Color signOf(WidgetTester tester) => tester
      .widget<SymbolIcon>(
        find
            .descendant(of: find.byKey(line), matching: find.byType(SymbolIcon))
            .first,
      )
      .color!;

  for (final system in [On.android, On.mac]) {
    testWidgets('with no folder yet it offers to set auto-sync up, in the '
        'accent: a row at the foot of a phone\'s Home, under the cards, and '
        'under the devices on a computer; a press opens the first folder '
        '(${system.name})', (tester) async {
      await home(tester, system);
      expect(find.byKey(line), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(line),
          matching: find.text('Set up auto-sync'),
        ),
        findsOneWidget,
      );
      expect(colourOf(tester), Palette.light.accent);
      final at = tester.getRect(find.byKey(line));
      expect(
        at.top,
        greaterThanOrEqualTo(
          tester.getRect(find.byKey(const ValueKey('recipients-grid'))).bottom,
        ),
      );
      if (system == On.android) {
        expect(
          at.top,
          greaterThanOrEqualTo(tester.getRect(find.byType(SendActions)).bottom),
        );
      }
      expect(signOf(tester), Palette.light.accent);
      await tester.tap(find.byKey(line));
      await tester.pumpAndSettle();
      expect(find.byType(SyncEditorPage), findsOneWidget);
    });

    testWidgets('with folders it says how many and how they stand, as the '
        'settings do, quietly; a press opens their list (${system.name})', (
      tester,
    ) async {
      await home(
        tester,
        system,
        before: (bench) => bench.manager.shown = [
          ruleView(),
          ruleView(id: 'rule-b', name: 'Camera'),
        ],
      );
      expect(find.text('Auto-sync: 2 folders · Active'), findsOneWidget);
      expect(colourOf(tester), Palette.light.ink);
      expect(signOf(tester), Palette.light.accent);
      await tester.tap(find.byKey(line));
      await tester.pumpAndSettle();
      expect(find.byType(SyncListPage), findsOneWidget);
    });

    testWidgets('where a folder needs a look it says so, in the colour of '
        'a warning (${system.name})', (tester) async {
      await home(
        tester,
        system,
        before: (bench) => bench.manager
          ..shown = [ruleView()]
          ..lost = true,
      );
      expect(
        find.text('Auto-sync: 1 folder · Needs attention'),
        findsOneWidget,
      );
      // The row is a card: the warning of a card, on its words and on
      // its sign.
      expect(colourOf(tester), Palette.light.warning);
      expect(signOf(tester), Palette.light.warning);
    });
  }

  test('what the line says is what the row of the settings says', () {
    final bench = SyncBench(On.android);
    expect(syncStanding(bench.manager, en), isNull);
    bench.manager.shown = [ruleView(paused: true), ruleView(id: 'rule-b')];
    expect(syncStanding(bench.manager, en), (
      words: '2 folders · Paused',
      attention: false,
    ));
    bench.manager.onHold = true;
    expect(syncStanding(bench.manager, en), (
      words: '2 folders · Needs attention',
      attention: true,
    ));
  });

  testWidgets('an iPhone, which copies no folder of its own, has no such '
      'line', (tester) async {
    await home(tester, On.iphone);
    expect(find.byKey(line), findsNothing);
  });

  testWidgets('with no device yet there is no such line: first a device is '
      'added', (tester) async {
    await home(tester, On.android, devices: 0);
    expect(find.byKey(line), findsNothing);
  });

  testWidgets('under a panel of what runs there is no such line: Home has '
      'no room to give there', (tester) async {
    await home(
      tester,
      On.android,
      before: (bench) => bench.manager
        ..shown = [ruleView()]
        ..moving = [
          const SyncTransferView(
            rule: ruleA,
            folder: 'Screenshots',
            device: 'aaaaaaaaaaaaaa02',
            deviceName: 'MacBook Pro',
            progress: SyncProgressView(
              done: 1,
              count: 3,
              sent: 500,
              bytes: 1000,
            ),
          ),
        ],
    );
    expect(find.byType(HomePanel), findsWidgets);
    expect(find.byKey(line), findsNothing);
  });

  testWidgets('on a phone of the usual height the cards give the row none '
      'of their room: with it they are as large as without it, and the '
      'list of devices is what gives way', (tester) async {
    for (final high in [829.0, 840.0, 873.0]) {
      final size = Size(411, high);
      await home(tester, On.iphone, devices: 6, size: size, wordFont: true);
      final without = tester.getSize(find.byType(SendActions));
      await tester.pumpWidget(const SizedBox());
      await home(tester, On.android, devices: 6, size: size, wordFont: true);
      expect(
        tester.getSize(find.byType(SendActions)),
        without,
        reason: 'at $high',
      );
      expect(find.byKey(line), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a finger has all of it: the row is 48 high or more, and a '
      'tap near its edge opens the folders', (tester) async {
    await home(tester, On.android);
    final at = tester.getRect(find.byKey(line));
    expect(at.height, greaterThanOrEqualTo(48));
    await tester.tapAt(Offset(at.right - 6, at.bottom - 3));
    await tester.pumpAndSettle();
    expect(find.byType(SyncEditorPage), findsOneWidget);
  });

  testWidgets('with twelve devices a phone shows four rows of them, the '
      'cards under the list, and the row of auto-sync at the foot', (
    tester,
  ) async {
    const size = Size(396, 840);
    await home(tester, On.android, devices: 12, size: size, wordFont: true);
    expect(tester.takeException(), isNull);
    expect(find.text('1–4 of 12'), findsOneWidget);
    expect(find.text('Device 3').hitTestable(), findsOneWidget);
    expect(find.text('Device 4').hitTestable(), findsNothing);
    final cards = tester.getRect(find.byType(SendActions));
    final row = tester.getRect(find.byKey(line));
    expect(row.top, greaterThan(cards.bottom));
    expect(row.bottom, size.height - 13);
    await fit.reachable(tester, find.byKey(line), size, 'the row');
  });

  testWidgets('a phone as large as a Pixel 8, with its bars, shows four of '
      'six devices with the hint about their order, the cards and the row', (
    tester,
  ) async {
    // 1080 by 2400 at 2.625, less the emulator's bars (132 and 65 of its
    // pixels), and 10 less: so much higher the heading of the cards is
    // in the phone's own font than in the tests'.
    const size = Size(411, 829);
    await home(tester, On.android, devices: 6, size: size, wordFont: true);
    expect(tester.takeException(), isNull);
    expect(find.text('Device 3').hitTestable(), findsOneWidget);
    expect(find.text('1–4 of 6'), findsOneWidget);
    await fit.reachable(tester, find.byKey(line), size, 'the row');
  });

  testWidgets("at twice the system's text a phone as large as a Pixel 8 "
      'shows two devices, not one over an empty place, and a tick takes '
      'none of them away (A5)', (tester) async {
    for (final ticked in [true, false]) {
      final bench = await home(
        tester,
        On.android,
        before: (bench) {
          if (!ticked) {
            bench.send.rows = [
              for (final row in rows(3))
                DeviceChoice(row.device, found: true, chosen: false),
            ];
          }
        },
        // A Pixel 8 less the bars of the system.
        size: const Size(411, 839),
        scale: 2,
        wordFont: true,
      );
      expect(find.text('1–2 of 3'), findsOneWidget, reason: 'ticked: $ticked');
      expect(find.byKey(line).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(bench.phone, isTrue);
    }
  });

  testWidgets('on a low phone the list gives way to fewer rows, and the '
      'devices, all the cards and the row are in view at once: the page '
      'does not scroll', (tester) async {
    const size = Size(375, 667);
    await home(tester, On.android, devices: 12, size: size, wordFont: true);
    expect(tester.takeException(), isNull);
    expect(find.text('1–2 of 12'), findsOneWidget);
    final page = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(page.maxScrollExtent, 0);
    await fit.reachable(tester, find.byKey(line), size, 'the row');
    await fit.reachable(tester, find.text('Folders'), size, 'Folders');
  });

  for (final lang in ['en', 'ru', 'sr']) {
    for (final (system, size, scale) in [
      (On.android, smallPhone, 1.0),
      (On.android, smallPhone, 2.0),
      (On.android, phoneSize, 1.3),
      (On.mac, deskSize, 1.0),
      (On.windows, smallDesk, 2.0),
    ]) {
      testWidgets('the line holds: $lang on ${system.name} at '
          '${size.width.round()} ×$scale', (tester) async {
        for (final fill in <void Function(SyncBench)>[
          (bench) {},
          (bench) => bench.manager
            ..shown = [
              ruleView(),
              ruleView(id: 'rule-b', name: 'Camera'),
              ruleView(id: 'rule-c', name: 'Documents'),
            ]
            ..lost = true,
        ]) {
          await home(
            tester,
            system,
            before: fill,
            lang: lang,
            size: size,
            scale: scale,
            wordFont: true,
          );
          expect(tester.takeException(), isNull);
          fit.wordsWhole(
            tester,
            '$lang ${system.name}',
            names: [for (var i = 0; i < 3; i++) 'Device $i'],
          );
          await fit.reachable(tester, find.byKey(line), size, 'the line');
          await tester.pumpWidget(const SizedBox());
        }
      });
    }
  }
}
