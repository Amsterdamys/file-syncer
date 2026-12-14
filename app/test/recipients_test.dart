import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/art.dart';
import 'package:screensync/src/connection_page.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/device_art.dart';
import 'package:screensync/src/known_devices.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/recipients.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'fit.dart' as fit;

/// The moment the tests look at the list.
final now = DateTime(2026, 11, 29, 15);

DeviceChoice row(
  String id,
  String name, {
  bool found = true,
  bool chosen = false,
  bool outdated = false,
  Duration? seen,
  DeviceType type = DeviceType.unknown,
}) => DeviceChoice(
  SavedDevice(id: id, name: name),
  found: found,
  chosen: chosen,
  outdated: outdated,
  lastSeen: seen == null ? null : now.toUtc().subtract(seen),
  type: type,
);

/// A [FakeSend] whose ticks take: a tap on a tile ticks its row, and
/// Select all every row that can be ticked.
class TickingSend extends FakeSend {
  TickingSend(super.app, {super.now});

  DeviceChoice _with(DeviceChoice row, bool chosen) => DeviceChoice(
    row.device,
    found: row.found,
    chosen: chosen,
    outdated: row.outdated,
    lastSeen: row.lastSeen,
    type: row.type,
  );

  @override
  Future<void> toggle(String id) async {
    await super.toggle(id);
    rows = [
      for (final row in rows)
        row.device.id == id ? _with(row, !row.chosen) : row,
    ];
    set();
  }

  @override
  Future<void> selectAll() async {
    await super.selectAll();
    rows = [for (final row in rows) row.selectable ? _with(row, true) : row];
    set();
  }
}

SeenAgo seenAgoOf(DateTime now, Duration ago) =>
    seenAgo(now, now.subtract(ago))!;

const names = [
  'MacBook Pro', 'iPad', 'Studio', 'Tablet', 'Windows laptop', 'Desk', //
  'Work laptop', 'Living room', 'Travel', 'Pixel 8', 'Kitchen', 'Old phone',
];

/// [count] devices as the design's samples have them: two thirds there,
/// the rest seen a while ago; the first [chosen] ticked.
List<DeviceChoice> devices(int count, {int chosen = 0}) => [
  for (var i = 0; i < count; i++)
    row(
      'd$i',
      names[i],
      found: i < (count * 2 / 3).ceil(),
      chosen: i < chosen,
      seen: i < (count * 2 / 3).ceil()
          ? null
          : Duration(minutes: 12 + 60 * (i % 3)),
    ),
];

void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakeSend send;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app, now: () => now);
  });

  /// [child] on a screen of [size], as a phone's or a computer's.
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    bool desktop = false,
    Size? size,
    double textScale = 1,
    Brightness brightness = Brightness.light,
    bool still = false,
    bool wordFont = true,
  }) {
    tester.view.physicalSize =
        size ?? (desktop ? const Size(810, 620) : const Size(396, 840));
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final theme = appTheme(brightness, desktop: desktop);
    return tester.pumpWidget(
      Device(
        phone: !desktop,
        child: MaterialApp(
          theme: wordFont ? fit.inWordFont(theme) : theme,
          builder: (context, page) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: still,
            ),
            child: page!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(padding: const EdgeInsets.all(22), child: child),
            ),
          ),
        ),
      ),
    );
  }

  var added = 0;
  Widget list({bool desktop = false, Strings strings = en, int panels = 0}) =>
      RecipientList(
        send: send,
        s: strings,
        desktop: desktop,
        panels: panels,
        onAddDevice: () => added++,
      );

  Finder tile(String id) => find.byKey(ValueKey(id));

  /// The one node a screen reader has for the tile of device [id].
  Finder checkbox(String id) =>
      find.descendant(of: tile(id), matching: find.byType(MergeSemantics));

  for (final desktop in [false, true]) {
    final where = desktop ? 'computer' : 'phone';

    testWidgets('the Send to heading is marked as a heading for screen '
        'readers ($where)', (tester) async {
      final handle = tester.ensureSemantics();
      send.rows = devices(3);
      await pump(tester, list(desktop: desktop), desktop: desktop);
      expect(
        tester.getSemantics(find.text('Send to')),
        matchesSemantics(label: 'Send to', isHeader: true),
      );
      handle.dispose();
    });

    testWidgets('a tap anywhere on a tile ticks its device ($where)', (
      tester,
    ) async {
      send.rows = devices(6);
      await pump(tester, list(desktop: desktop), desktop: desktop);
      await tester.tapAt(tester.getTopLeft(tile('d2')) + const Offset(6, 14));
      await tester.tap(find.text('Tablet'));
      expect(send.calls, ['toggle d2', 'toggle d3']);
    });

    testWidgets('while a send is under way the heading reads Next send '
        '($where)', (tester) async {
      send
        ..rows = devices(3, chosen: 1)
        ..busySending = true;
      await pump(tester, list(desktop: desktop), desktop: desktop);
      expect(find.text('Next send'), findsOneWidget);
      expect(find.text('Send to'), findsNothing);
    });

    testWidgets('the count of ticked devices stands beside the heading, and '
        'not at all with none ($where)', (tester) async {
      send.rows = devices(6);
      await pump(tester, list(desktop: desktop), desktop: desktop);
      expect(find.byKey(const ValueKey('selected-count')), findsNothing);
      // How many are there stands under the grid, chosen or not.
      expect(find.text('4 online · 2 offline'), findsOneWidget);

      send.rows = devices(6, chosen: 2);
      send.set();
      await tester.pump();
      expect(find.text('2 selected'), findsOneWidget);
      expect(find.text('4 online · 2 offline'), findsOneWidget);
    });

    testWidgets('Select all becomes Clear all once every device that can be '
        'ticked is ($where)', (tester) async {
      send.rows = [...devices(3, chosen: 1), row('old', 'Old', outdated: true)];
      await pump(tester, list(desktop: desktop), desktop: desktop);
      expect(find.text('Clear all'), findsNothing);
      await tester.tap(find.text('Select all'));
      expect(send.calls, ['selectAll']);

      // The outdated one cannot be ticked, and does not count.
      send.rows = [...devices(3, chosen: 3), row('old', 'Old', outdated: true)];
      send.set();
      await tester.pump();
      expect(find.text('Select all'), findsNothing);
      await tester.tap(find.text('Clear all'));
      expect(send.calls, ['selectAll', 'clearAll']);
    });

    testWidgets('one device alone has no Select all ($where)', (tester) async {
      send.rows = devices(1);
      await pump(tester, list(desktop: desktop), desktop: desktop);
      expect(find.text('Select all'), findsNothing);
      expect(find.text('1 online'), findsOneWidget);
    });

    testWidgets('Search again reads Searching with its dots while the search '
        'the user asked for runs, the tiles still take a tap, and it ends '
        'on what was found ($where)', (tester) async {
      send
        ..rows = devices(3)
        ..searchHold = Completer<void>();
      await pump(tester, list(desktop: desktop), desktop: desktop);
      expect(find.byType(SearchDots), findsNothing);
      await tester.tap(find.text('Search again'));
      await tester.pump();
      expect(send.calls, ['search']);
      expect(find.text('Searching'), findsOneWidget);
      expect(find.text('Search again'), findsNothing);
      expect(find.byType(SearchDots), findsOneWidget);
      // A second tap starts no second search.
      await tester.tap(find.text('Searching'), warnIfMissed: false);
      await tester.tap(find.text('iPad'));
      expect(send.calls, ['search', 'toggle d1']);
      // The dots move.
      expect(tester.hasRunningAnimations, isTrue);

      send.rows = devices(6);
      send.searchHold!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Search again'), findsOneWidget);
      expect(find.byType(SearchDots), findsNothing);
      expect(find.byType(RecipientTile), findsNWidgets(6));
    });

    testWidgets('a search the app starts by itself is quiet ($where)', (
      tester,
    ) async {
      send
        ..rows = devices(3)
        ..busySearching = true;
      await pump(tester, list(desktop: desktop), desktop: desktop);
      expect(find.text('Search again'), findsOneWidget);
      expect(find.text('Searching'), findsNothing);
    });

    testWidgets('the dots stand still where the system asks for less motion '
        '($where)', (tester) async {
      send
        ..rows = devices(3)
        ..searchHold = Completer<void>();
      await pump(tester, list(desktop: desktop), desktop: desktop, still: true);
      await tester.tap(find.text('Search again'));
      await tester.pump();
      // The ink of the tap has gone.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(SearchDots), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
      send.searchHold!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('no devices ($where): the card says what to do, Add another '
        'device opens the way to add one, and Search again searches', (
      tester,
    ) async {
      added = 0;
      await pump(tester, list(desktop: desktop), desktop: desktop);
      expect(find.byKey(const ValueKey('no-devices')), findsOneWidget);
      expect(find.text('No devices nearby'), findsOneWidget);
      expect(find.text('Open File Syncer on the same Wi-Fi.'), findsOneWidget);
      expect(find.text('Select all'), findsNothing);
      await tester.tap(find.text('Add another device'));
      expect(added, 1);
      await tester.tap(find.text('Search again'));
      await tester.pumpAndSettle();
      expect(send.calls, ['search']);
    });

    testWidgets('no devices yet and the first search still runs ($where): '
        'the card waits, and the line says Searching', (tester) async {
      send.busySearching = true;
      await pump(tester, list(desktop: desktop), desktop: desktop);
      expect(find.byKey(const ValueKey('no-devices')), findsNothing);
      expect(find.text('Searching'), findsOneWidget);
    });

    testWidgets('no devices ($where): Check connection is at hand, and opens '
        'its page; with devices listed there is no such link', (tester) async {
      send = FakeSend(app, connection: quietTools());
      await pump(tester, list(desktop: desktop), desktop: desktop);
      final link = find.text(en.checkConnection);
      expect(link, findsOneWidget);
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.byType(ConnectionPage), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(ConnectionPage), findsNothing);

      send.rows = devices(2);
      send.set();
      await tester.pump();
      expect(find.text(en.checkConnection), findsNothing);
    });

    testWidgets('two devices of one name are told apart by the end of their '
        'ids ($where)', (tester) async {
      send.rows = [
        row('aaaa1f3c', 'Pixel 8'),
        row('bbbb9d2e', 'Pixel 8'),
        row('mac1', 'MacBook Pro'),
      ];
      await pump(tester, list(desktop: desktop), desktop: desktop);
      expect(find.text('ID ending 1F3C'), findsOneWidget);
      expect(find.text('ID ending 9D2E'), findsOneWidget);
      expect(find.textContaining('MAC1'), findsNothing);
    });

    testWidgets('a device with version 1 stays listed, says what to do, and '
        'cannot be ticked ($where)', (tester) async {
      send.rows = [
        row('mac1', 'MacBook Pro'),
        row('old', 'Old', outdated: true),
      ];
      await pump(tester, list(desktop: desktop), desktop: desktop);
      expect(find.text('update File Syncer there'), findsOneWidget);
      await tester.tap(find.text('Old'), warnIfMissed: false);
      expect(send.calls, isEmpty);
      expect(tester.widget<RecipientTile>(tile('old')).onTap, isNull);
    });

    testWidgets('a ticked device that is not there shows that it is waited '
        'for ($where)', (tester) async {
      send.rows = devices(3, chosen: 2);
      await pump(tester, list(desktop: desktop), desktop: desktop);
      expect(find.byKey(const ValueKey('wait-note')), findsNothing);

      send.rows = devices(3, chosen: 3);
      send.set();
      await tester.pump();
      expect(
        find.text('Wait up to 10 min for offline devices.'),
        findsOneWidget,
      );
    });

    testWidgets('a tile is one checkbox for a screen reader, with its name, '
        'whether it is there, when it was last seen, and the exact time '
        '($where)', (tester) async {
      final handle = tester.ensureSemantics();
      send.rows = [
        row('mac1', 'MacBook Pro', chosen: true),
        row(
          'win',
          'Windows laptop',
          found: false,
          seen: const Duration(minutes: 12),
        ),
      ];
      await pump(tester, list(desktop: desktop), desktop: desktop);
      expect(
        tester.getSemantics(checkbox('mac1')),
        matchesSemantics(
          label: 'MacBook Pro, Online',
          hasCheckedState: true,
          isChecked: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );
      expect(
        tester.getSemantics(checkbox('win')),
        matchesSemantics(
          label:
              'Windows laptop, Offline, Last seen 12 min ago, '
              'Nov 29, 2026, 14:48',
          hasCheckedState: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('the exact time a device was last seen comes up when the '
        'pointer rests on its tile ($where)', (tester) async {
      send.rows = [
        row(
          'win',
          'Windows laptop',
          found: false,
          seen: const Duration(hours: 2),
        ),
      ];
      await pump(tester, list(desktop: desktop), desktop: desktop);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(tile('win')));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.text('Windows laptop\nLast seen Nov 29, 2026, 13:00'),
        findsOneWidget,
      );
    });

    testWidgets('a device that was never reached says only that it is not '
        'there ($where)', (tester) async {
      send.rows = [row('win', 'Windows laptop', found: false)];
      await pump(tester, list(desktop: desktop), desktop: desktop);
      // A computer says it in a word, a phone with its red dot.
      expect(find.text('Offline'), desktop ? findsOneWidget : findsNothing);
      expect(
        (tester
                    .widget<Container>(find.byKey(const ValueKey('tile-dot')))
                    .decoration!
                as BoxDecoration)
            .color,
        Palette.light.offlineDot,
      );
      expect(find.byKey(const ValueKey('tile-seen')), findsNothing);
      expect(find.textContaining('ago'), findsNothing);
    });

    testWidgets('the tiles keep their ticks, and the grid its place, through '
        'a search ($where)', (tester) async {
      send.rows = devices(12, chosen: 2);
      await pump(tester, list(desktop: desktop), desktop: desktop);
      await tester.tap(find.byKey(const ValueKey('range')));
      await tester.pumpAndSettle();
      final scrolled = tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byKey(const ValueKey('recipients-grid')),
              matching: find.byType(Scrollable),
            ),
          )
          .position
          .pixels;
      expect(scrolled, greaterThan(0));
      await tester.tap(find.text('Search again'));
      await tester.pumpAndSettle();
      send.set();
      await tester.pump();
      expect(
        tester
            .state<ScrollableState>(
              find.descendant(
                of: find.byKey(const ValueKey('recipients-grid')),
                matching: find.byType(Scrollable),
              ),
            )
            .position
            .pixels,
        scrolled,
      );
      expect(find.text('2 selected'), findsOneWidget);
    });

    testWidgets('the keyboard ticks a tile with Space and with Enter, and '
        'the focus stays on its device when the list is put in another '
        'order ($where)', (tester) async {
      send.rows = devices(3);
      await pump(tester, list(desktop: desktop), desktop: desktop);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      // Select all first, then the first tile.
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(send.calls, ['toggle d0', 'toggle d0']);

      send.rows = send.rows.reversed.toList();
      send.set();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(send.calls.last, 'toggle d0');
    });

    testWidgets('dark: the list paints, with nothing and with everything '
        '($where)', (tester) async {
      await pump(
        tester,
        list(desktop: desktop),
        desktop: desktop,
        brightness: Brightness.dark,
      );
      expect(tester.takeException(), isNull);
      send.rows = [
        ...devices(12, chosen: 12),
        row('old', 'Old', outdated: true),
      ];
      send.set();
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  group('a phone', () {
    testWidgets('one or two devices share the row; from three there are '
        'three to a row', (tester) async {
      for (final (count, across) in [(1, 1), (2, 2), (3, 3), (9, 3)]) {
        send.rows = devices(count);
        send.set();
        await pump(tester, list());
        final tops = {
          for (var i = 0; i < count; i++) tester.getTopLeft(tile('d$i')).dy,
        };
        expect(tops, hasLength((count / across).ceil()), reason: '$count');
        final widths = {
          for (var i = 0; i < count; i++) tester.getSize(tile('d$i')).width,
        };
        expect(widths, hasLength(1), reason: '$count');
      }
    });

    testWidgets('a tile says when its device was last seen, in the short '
        'form', (tester) async {
      send.rows = [
        row('a', 'Desk', found: false, seen: const Duration(seconds: 20)),
        row('b', 'Travel', found: false, seen: const Duration(minutes: 12)),
        row('c', 'Studio', found: false, seen: const Duration(hours: 2)),
        row('d', 'Tablet', found: false, seen: const Duration(days: 3)),
        row('e', 'Kitchen', found: false, seen: const Duration(days: 20)),
      ];
      await pump(tester, list());
      for (final words in [
        'just now',
        '12 min ago',
        '2 hours ago',
        '3 days ago',
        'Nov 9',
      ]) {
        expect(find.text(words), findsOneWidget, reason: words);
      }
    });

    testWidgets('under panels two rows show too', (tester) async {
      send.rows = devices(9, chosen: 1);
      await pump(tester, list(panels: 1));
      expect(find.text('1–6 of 9'), findsOneWidget);
    });

    for (final lang in Lang.values) {
      testWidgets('at text ×2 in ${lang.code}: fewer tiles to a row, no word '
          'cut in two, and every device still takes its tap', (tester) async {
        final s = stringsOf(lang);
        send.rows = devices(6, chosen: 5);
        const size = Size(396, 840);
        await pump(tester, list(strings: s), size: size, textScale: 2);
        expect(tester.takeException(), isNull);
        fit.wordsWhole(tester, '${lang.code} ×2');
        final across = {
          for (var i = 0; i < 6; i++) tester.getTopLeft(tile('d$i')).dx,
        };
        expect(across.length, lessThan(3));
        for (var i = 0; i < 6; i++) {
          fit.whole(tester, find.text(names[i]), names[i]);
        }
        await fit.reachable(tester, find.text(s.searchAgain), size, 'search');
        await fit.reachable(tester, find.text(s.selectAll), size, 'all');
      });

      testWidgets('the empty card at 320 wide in ${lang.code} at text ×2: no '
          'word is cut, and its links take their tap', (tester) async {
        send = FakeSend(app, connection: quietTools());
        final s = stringsOf(lang);
        const size = Size(320, 568);
        await pump(tester, list(strings: s), size: size, textScale: 2);
        expect(tester.takeException(), isNull);
        fit.wordsWhole(tester, '${lang.code} ×2');
        await fit.reachable(tester, find.text(s.addDevice), size, 'add');
        await fit.reachable(tester, find.text(s.searchAgain), size, 'search');
        await fit.reachable(
          tester,
          find.text(s.checkConnection),
          size,
          'check',
        );
      });
    }
  });

  group('a computer', () {
    testWidgets('two tiles to a row, the tick only in the corner of a '
        'chosen one; one device has the row to itself', (tester) async {
      send.rows = devices(6, chosen: 1);
      await pump(tester, list(desktop: true), desktop: true);
      expect(find.byKey(const ValueKey('tile-box')), findsNothing);
      expect(find.byKey(const ValueKey('tile-mark')), findsOneWidget);
      final tops = {
        for (var i = 0; i < 6; i++) tester.getTopLeft(tile('d$i')).dy,
      };
      expect(tops, hasLength(3));
      // The name stands at the start, over whether the device is there.
      expect(
        tester.getTopLeft(find.text('MacBook Pro')).dx,
        closeTo(tester.getTopLeft(find.text('Online').first).dx, 14),
      );

      send.rows = devices(1);
      send.set();
      await tester.pump();
      expect(tester.getSize(tile('d0')).width, greaterThan(500));
    });

    testWidgets('ticking a tile does not move its name: the name keeps its '
        'lines and its place, whatever its length', (tester) async {
      // Names of every length around the one that just fits a line.
      for (var letters = 30; letters <= 60; letters++) {
        final name = List.filled(letters, 'a').join().replaceRange(3, 4, ' ');
        send.rows = [row('d0', name), row('d1', 'Pixel 8')];
        send.set();
        await pump(tester, list(desktop: true), desktop: true);
        final size = tester.getSize(find.text(name));
        final place = tester.getTopLeft(find.text(name));

        send.rows = [row('d0', name, chosen: true), row('d1', 'Pixel 8')];
        send.set();
        await tester.pump();
        expect(tester.getSize(find.text(name)), size, reason: name);
        expect(tester.getTopLeft(find.text(name)), place, reason: name);
      }
    });

    testWidgets('a tile says when its device was last seen, the time '
        'alone, in a small window too', (tester) async {
      send.rows = [
        row('b', 'Travel', found: false, seen: const Duration(minutes: 12)),
        row('c', 'Studio', found: false, seen: const Duration(hours: 2)),
        row('d', 'Tablet', found: false, seen: const Duration(days: 1)),
        row('e', 'Desk', found: false, seen: const Duration(days: 3)),
      ];
      await pump(tester, list(desktop: true), desktop: true);
      for (final words in [
        '12 min ago',
        '2 hours ago',
        '1 day ago',
        '3 days ago',
      ]) {
        expect(find.text(words), findsOneWidget, reason: words);
      }
      await pump(
        tester,
        list(desktop: true),
        desktop: true,
        size: const Size(420, 540),
      );
      expect(find.text('12 min ago'), findsOneWidget);
    });

    testWidgets('three rows show; in a small window two under one panel and '
        'one under two', (tester) async {
      send.rows = devices(9, chosen: 1);
      await pump(tester, list(desktop: true), desktop: true);
      expect(find.text('1–6 of 9'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('range')));
      await tester.pumpAndSettle();
      // Five rows: the last three.
      expect(find.text('5–9 of 9'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await pump(tester, list(desktop: true, panels: 1), desktop: true);
      expect(find.text('1–6 of 9'), findsOneWidget);
      const small = Size(420, 540);
      await pump(
        tester,
        list(desktop: true, panels: 1),
        desktop: true,
        size: small,
      );
      expect(find.text('1–4 of 9'), findsOneWidget);
      await pump(
        tester,
        list(desktop: true, panels: 2),
        desktop: true,
        size: small,
      );
      expect(find.text('1–2 of 9'), findsOneWidget);
    });

    for (final lang in Lang.values) {
      for (final size in const [Size(420, 540), Size(810, 620)]) {
        testWidgets('at text ×2 in ${lang.code} at ${size.width.toInt()}: no '
            'word cut in two, every name whole', (tester) async {
          final s = stringsOf(lang);
          send.rows = devices(6, chosen: 5);
          await pump(
            tester,
            list(desktop: true, strings: s),
            desktop: true,
            size: size,
            textScale: 2,
          );
          expect(tester.takeException(), isNull);
          fit.wordsWhole(tester, '${lang.code} ×2');
          for (var i = 0; i < 6; i++) {
            fit.whole(tester, find.text(names[i]), names[i]);
          }
          await fit.reachable(tester, find.text(s.searchAgain), size, 'search');
        });
      }
    }
  });

  group('V03, a phone: tiles with pictures', () {
    const types = [DeviceType.pc, DeviceType.tablet, DeviceType.phone];

    /// [count] devices, each with a type; the last third not there.
    List<DeviceChoice> typed(int count, {int chosen = 0}) => [
      for (final (i, one) in devices(count, chosen: chosen).indexed)
        DeviceChoice(
          one.device,
          found: one.found,
          chosen: one.chosen,
          lastSeen: one.lastSeen,
          type: types[i % 3],
        ),
    ];

    Rect rectOf(WidgetTester tester, String id) => tester.getRect(tile(id));

    DeviceArt art(WidgetTester tester, String id) => tester.widget<DeviceArt>(
      find.descendant(of: tile(id), matching: find.byType(DeviceArt)),
    );

    Finder inTile(String id, String key) =>
        find.descendant(of: tile(id), matching: find.byKey(ValueKey(key)));

    testWidgets('each tile has the picture of its device\'s type; a type '
        'that is not known has the monitor with a phone; a device that is '
        'not there is drawn paler', (tester) async {
      send.rows = [
        row('mac', 'MacBook Pro', type: DeviceType.pc),
        row('pad', 'iPad', type: DeviceType.tablet),
        row('px', 'Pixel 8', type: DeviceType.phone),
        row('old', 'Studio'),
        row(
          'win',
          'Windows laptop',
          found: false,
          type: DeviceType.pc,
          seen: const Duration(minutes: 12),
        ),
      ];
      await pump(tester, list());
      expect(art(tester, 'mac').type, DeviceType.pc);
      expect(art(tester, 'pad').type, DeviceType.tablet);
      expect(art(tester, 'px').type, DeviceType.phone);
      expect(art(tester, 'old').type, DeviceType.unknown);
      expect(art(tester, 'mac').away, isFalse);
      expect(art(tester, 'win').type, DeviceType.pc);
      expect(art(tester, 'win').away, isTrue);
      // The picture stands over the name, in the middle.
      final picture = tester.getRect(
        find.descendant(of: tile('mac'), matching: find.byType(DeviceArt)),
      );
      final name = tester.getRect(find.text('MacBook Pro'));
      expect(picture.bottom, lessThanOrEqualTo(name.top));
      expect(picture.center.dx, closeTo(rectOf(tester, 'mac').center.dx, 0.6));
    });

    testWidgets('the dot at the top left says whether the device is there: '
        'green, or red; the violet tick at the top right only when it is '
        'chosen; both on one line', (tester) async {
      send.rows = [
        row('mac', 'MacBook Pro', chosen: true),
        row('pad', 'iPad'),
        row('win', 'Windows laptop', found: false, chosen: true),
        row('desk', 'Desk', found: false),
      ];
      await pump(tester, list());
      Color dot(String id) =>
          (tester.widget<Container>(inTile(id, 'tile-dot')).decoration!
                  as BoxDecoration)
              .color!;
      expect(dot('mac'), Palette.light.onlineDot);
      expect(dot('pad'), Palette.light.onlineDot);
      expect(dot('win'), Palette.light.offlineDot);
      expect(dot('desk'), Palette.light.offlineDot);
      expect(inTile('mac', 'tile-mark'), findsOneWidget);
      expect(inTile('win', 'tile-mark'), findsOneWidget);
      expect(inTile('pad', 'tile-mark'), findsNothing);
      expect(inTile('desk', 'tile-mark'), findsNothing);
      final box = rectOf(tester, 'mac');
      final dotAt = tester.getRect(inTile('mac', 'tile-dot'));
      final markAt = tester.getRect(inTile('mac', 'tile-mark'));
      expect(dotAt.size, const Size(10, 10));
      expect(markAt.size, const Size(21, 21));
      // 21-unit corners, 9 in from the edges.
      expect(dotAt.center - box.topLeft, const Offset(19.5, 19.5));
      expect(box.topRight - markAt.center, const Offset(19.5, -19.5));
      final mark =
          tester.widget<Container>(inTile('mac', 'tile-mark')).decoration!
              as BoxDecoration;
      expect(mark.color, Palette.light.selection);
      // A phone's tile has no word for it: the dot says it, and the
      // screen reader hears it.
      expect(find.text('Online'), findsNothing);
      expect(find.text('Offline'), findsNothing);
    });

    testWidgets('a chosen tile has the violet rim and the chosen fill; '
        'the others the plain surface', (tester) async {
      send.rows = [row('mac', 'MacBook Pro', chosen: true), row('pad', 'iPad')];
      await pump(tester, list());
      SoftPainter painter(String id) =>
          tester.widget<CustomPaint>(inTile(id, 'tile-surface')).painter!
              as SoftPainter;
      expect(painter('mac').border, Palette.light.selection);
      expect(painter('mac').borderWidth, 3);
      expect(painter('mac').fill, Palette.light.chosen);
      expect(painter('pad').border, Palette.light.line);
      expect(painter('pad').borderWidth, 1);
      expect(painter('pad').fill, [
        Palette.light.surface,
        Palette.light.surface,
      ]);
    });

    testWidgets('one or two devices share the row, three or more stand '
        'three to a row: 1, 2, 3 and 6 devices', (tester) async {
      // 396 wide, 22 of room at each side: 352 for the tiles.
      send.rows = typed(1);
      await pump(tester, list());
      expect(rectOf(tester, 'd0').size, const Size(352, 146));
      send.rows = typed(2);
      send.set();
      await tester.pump();
      expect(rectOf(tester, 'd0').size, const Size(171, 146));
      expect(rectOf(tester, 'd1').left - rectOf(tester, 'd0').right, 9);
      expect(rectOf(tester, 'd1').top, rectOf(tester, 'd0').top);
      send.rows = typed(3);
      send.set();
      await tester.pump();
      expect(rectOf(tester, 'd0').size, const Size(111, 146));
      expect(rectOf(tester, 'd2').top, rectOf(tester, 'd0').top);
      send.rows = typed(6);
      send.set();
      await tester.pump();
      expect(rectOf(tester, 'd0').size, const Size(111, 126));
      expect(rectOf(tester, 'd2').top, rectOf(tester, 'd0').top);
      expect(rectOf(tester, 'd3').top, rectOf(tester, 'd0').bottom + 9);
      expect(rectOf(tester, 'd5').top, rectOf(tester, 'd3').top);
      // All six in view: nothing scrolls, and no range.
      expect(find.byKey(const ValueKey('range')), findsNothing);
      expect(find.byKey(const ValueKey('grid-thumb')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('recipients-grid')),
          matching: find.byType(Scrollable),
        ),
        findsNothing,
      );
    });

    for (final count in [7, 12]) {
      testWidgets('$count devices: two rows of three show, the rest is '
          'reached inside the grid, and a small thumb says where', (
        tester,
      ) async {
        send.rows = typed(count);
        await pump(tester, list());
        final grid = tester.getRect(
          find.byKey(const ValueKey('recipients-grid')),
        );
        // Two rows of 126 and the 9 between them, with 3 of room above
        // and below for what the tiles draw around themselves.
        expect(grid.height, 2 * 126 + 9 + 6);
        expect(rectOf(tester, 'd0').size, const Size(111, 126));
        expect(grid.contains(rectOf(tester, 'd5').center), isTrue);
        expect(find.byKey(const ValueKey('grid-thumb')), findsOneWidget);
        expect(find.text('1–6 of $count'), findsOneWidget);
        // The seventh is there, below what shows.
        await tester.drag(
          find.byKey(const ValueKey('recipients-grid')),
          const Offset(0, -400),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .getRect(find.byKey(const ValueKey('recipients-grid')))
              .contains(rectOf(tester, 'd6').center),
          isTrue,
        );
      });
    }

    testWidgets('the range goes on by what shows: 1–6 of 12, 7–12 of 12, '
        'and from the last back to the first', (tester) async {
      send.rows = typed(12);
      await pump(tester, list(), still: true);
      final range = find.byKey(const ValueKey('range'));
      expect(find.text('1–6 of 12'), findsOneWidget);
      await tester.tap(range);
      await tester.pump();
      expect(find.text('7–12 of 12'), findsOneWidget);
      final grid = tester.getRect(
        find.byKey(const ValueKey('recipients-grid')),
      );
      expect(grid.contains(rectOf(tester, 'd6').center), isTrue);
      expect(grid.contains(rectOf(tester, 'd11').center), isTrue);
      expect(grid.contains(rectOf(tester, 'd0').center), isFalse);
      await tester.tap(range);
      await tester.pump();
      expect(find.text('1–6 of 12'), findsOneWidget);
    });

    testWidgets('a last row that is not full: 1–6 of 9, then 4–9 of 9', (
      tester,
    ) async {
      send.rows = typed(9);
      await pump(tester, list(), still: true);
      await tester.tap(find.byKey(const ValueKey('range')));
      await tester.pump();
      expect(find.text('4–9 of 9'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('range')));
      await tester.pump();
      expect(find.text('1–6 of 9'), findsOneWidget);
    });

    testWidgets('a swipe stops at whole rows', (tester) async {
      send.rows = typed(12);
      await pump(tester, list());
      await tester.drag(
        find.byKey(const ValueKey('recipients-grid')),
        const Offset(0, -100),
      );
      await tester.pumpAndSettle();
      final position = tester
          .state<ScrollableState>(
            find.descendant(
              of: find.byKey(const ValueKey('recipients-grid')),
              matching: find.byType(Scrollable),
            ),
          )
          .position;
      expect(position.pixels % 135, closeTo(0, 0.5));
      expect(position.pixels, greaterThan(0));
    });

    testWidgets('the thumb is as long as the part in view, and moves with '
        'it', (tester) async {
      send.rows = typed(12);
      await pump(tester, list(), still: true);
      GridThumb thumb() =>
          tester.widget<GridThumb>(find.byKey(const ValueKey('grid-thumb')));
      expect(thumb().visible, closeTo(0.5, 0.02));
      expect(thumb().offset, 0);
      await tester.tap(find.byKey(const ValueKey('range')));
      await tester.pump();
      expect(thumb().offset, closeTo(0.5, 0.02));
      // It stands in the gutter, outside the tiles.
      expect(
        tester.getRect(find.byKey(const ValueKey('grid-thumb'))).left,
        greaterThanOrEqualTo(rectOf(tester, 'd8').right),
      );
    });

    testWidgets('ticks stay through the ranges, on devices that are not '
        'there too; Select all ticks those out of view and those that are '
        'not there, and the count stays in view', (tester) async {
      final ticking = TickingSend(app, now: () => now)..rows = typed(12);
      send = ticking;
      await pump(tester, list(), still: true);
      await tester.tap(tile('d1'));
      await tester.pump();
      expect(find.text('1 selected'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('range')));
      await tester.pump();
      // An offline one, in the second range.
      expect(ticking.rows[10].online, isFalse);
      await tester.tap(tile('d10'));
      await tester.pump();
      expect(find.text('2 selected'), findsOneWidget);
      expect(inTile('d10', 'tile-mark'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('range')));
      await tester.pump();
      expect(inTile('d1', 'tile-mark'), findsOneWidget);
      expect(find.text('2 selected'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('select-all')));
      await tester.pump();
      expect(find.text('12 selected'), findsOneWidget);
      expect(ticking.rows.every((row) => row.chosen), isTrue);
      expect(find.text('Clear all'), findsOneWidget);
      // Still at the first range: the grid did not move.
      expect(find.text('1–6 of 12'), findsOneWidget);
    });

    testWidgets('under the grid: how many are there in green, how many '
        'are not in grey, counted over all of them, and Search again', (
      tester,
    ) async {
      send.rows = typed(12);
      await pump(tester, list());
      final totals = tester.widget<Text>(
        find.byKey(const ValueKey('device-totals')),
      );
      final spans = (totals.textSpan! as TextSpan).children!.cast<TextSpan>();
      expect(totals.textSpan!.toPlainText(), '8 online · 4 offline');
      expect(spans.first.text, '8 online');
      expect(spans.first.style!.color, Palette.light.online);
      expect(spans.last.text, '4 offline');
      expect(spans.last.style, isNull);
      expect(totals.style!.color, Palette.light.muted);
      expect(find.text('Search again'), findsOneWidget);
      // Nobody away: the second half is not there.
      send.rows = [row('mac', 'MacBook Pro'), row('pad', 'iPad')];
      send.set();
      await tester.pump();
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('device-totals')))
            .textSpan!
            .toPlainText(),
        '2 online',
      );
    });

    testWidgets('a device that is not there says when it was last there, '
        'in the middle under its name; one that is there says nothing '
        'there, and the names of a row stand on one line', (tester) async {
      send.rows = [
        row('mac', 'MacBook Pro'),
        row(
          'win',
          'Windows laptop',
          found: false,
          seen: const Duration(minutes: 12),
        ),
        row('desk', 'Desk', found: false, seen: const Duration(hours: 2)),
        row('trip', 'Travel', found: false, seen: const Duration(days: 1)),
        row('never', 'Guest room', found: false),
      ];
      await pump(tester, list());
      expect(find.text('12 min ago'), findsOneWidget);
      expect(find.text('2 hours ago'), findsOneWidget);
      expect(find.text('1 day ago'), findsOneWidget);
      expect(find.textContaining('Last seen'), findsNothing);
      final seen = tester.getRect(find.text('12 min ago'));
      final name = tester.getRect(find.text('Windows laptop'));
      expect(seen.top, greaterThanOrEqualTo(name.bottom));
      expect(seen.center.dx, closeTo(rectOf(tester, 'win').center.dx, 0.6));
      expect(name.center.dx, closeTo(rectOf(tester, 'win').center.dx, 0.6));
      // With a time under it or without: the same line.
      expect(
        tester.getRect(find.text('MacBook Pro')).top,
        tester.getRect(find.text('Windows laptop')).top,
      );
      expect(
        tester.getRect(find.text('Guest room')).top,
        tester.getRect(find.text('Travel')).top,
      );
    });

    testWidgets('a long name has two lines at the most, cut with "…"; the '
        'whole name is said to a screen reader and comes up when the '
        'tile is held', (tester) async {
      final handle = tester.ensureSemantics();
      const long = 'Office laptop with a very long device name';
      send.rows = [
        row('long', long, type: DeviceType.pc),
        row('mac', 'MacBook Pro'),
        row('pad', 'iPad'),
        row('px', 'Pixel 8'),
      ];
      await pump(tester, list());
      final name = tester.renderObject<RenderParagraph>(find.text(long));
      expect(name.maxLines, 2);
      expect(name.overflow, TextOverflow.ellipsis);
      expect(name.didExceedMaxLines, isTrue);
      expect(name.size.height, closeTo(2 * 14 * 1.28, 1.5));
      // Every tile of the grid is as high as this one, and nothing is
      // outside its tile.
      expect(rectOf(tester, 'long').height, rectOf(tester, 'mac').height);
      expect(
        rectOf(tester, 'long').contains(
          tester.getRect(find.text(long)).bottomCenter - const Offset(0, 1),
        ),
        isTrue,
      );
      expect(tester.getSemantics(checkbox('long')).label, startsWith(long));
      expect(
        tester
            .widget<Tooltip>(
              find.descendant(of: tile('long'), matching: find.byType(Tooltip)),
            )
            .message,
        long,
      );
      handle.dispose();
    });

    testWidgets('a tile is one checkbox for a screen reader: its name, its '
        'type, whether it is there, when it was last seen, and whether it '
        'is chosen', (tester) async {
      final handle = tester.ensureSemantics();
      send.rows = [
        row('mac', 'MacBook Pro', chosen: true, type: DeviceType.pc),
        row(
          'pad',
          'iPad',
          found: false,
          type: DeviceType.tablet,
          seen: const Duration(minutes: 12),
        ),
        row('old', 'Studio'),
      ];
      await pump(tester, list());
      expect(
        tester.getSemantics(checkbox('mac')),
        matchesSemantics(
          label: 'MacBook Pro, PC, Online',
          hasCheckedState: true,
          isChecked: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );
      expect(
        tester.getSemantics(checkbox('pad')),
        matchesSemantics(
          label:
              'iPad, Tablet, Offline, Last seen 12 min ago, '
              'Nov 29, 2026, 14:48',
          hasCheckedState: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );
      // A type that is not known is not made up.
      expect(tester.getSemantics(checkbox('old')).label, 'Studio, Online');
      handle.dispose();
    });

    testWidgets('under Home\'s panels the tiles are lower: 93 under one, '
        '86 under two, with smaller corners', (tester) async {
      send.rows = typed(3, chosen: 1);
      await pump(tester, list(panels: 1));
      expect(rectOf(tester, 'd0').size, const Size(111, 93));
      expect(tester.getRect(inTile('d0', 'tile-dot')).size, const Size(9, 9));
      expect(
        tester.getRect(inTile('d0', 'tile-mark')).size,
        const Size(15, 15),
      );
      await pump(tester, list(panels: 2));
      expect(rectOf(tester, 'd0').size, const Size(111, 86));
      // The picture still has room, over the name.
      final picture = tester.getRect(
        find.descendant(of: tile('d0'), matching: find.byType(DeviceArt)),
      );
      expect(picture.height, greaterThan(20));
      expect(
        picture.bottom,
        lessThanOrEqualTo(tester.getRect(find.text(names[0])).top),
      );
    });

    testWidgets('the arrow keys go from tile to tile, across and down, '
        'and the tile with the focus has a ring', (tester) async {
      send.rows = typed(6);
      await pump(tester, list());
      // Select all first, then the first tile.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      SoftPainter painter(String id) =>
          tester.widget<CustomPaint>(inTile(id, 'tile-surface')).painter!
              as SoftPainter;
      expect(painter('d0').borderWidth, 3);
      expect(painter('d0').border, Palette.light.ink);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(send.calls.last, 'toggle d1');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(send.calls.last, 'toggle d4');
      expect(painter('d4').borderWidth, 3);
      expect(painter('d0').borderWidth, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(send.calls.last, 'toggle d3');
    });

    testWidgets('the keyboard brings a device below what shows into view', (
      tester,
    ) async {
      send.rows = typed(12);
      await pump(tester, list(), still: true);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      for (var i = 0; i < 7; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(send.calls.last, 'toggle d7');
      expect(
        tester
            .getRect(find.byKey(const ValueKey('recipients-grid')))
            .contains(rectOf(tester, 'd7').center),
        isTrue,
      );
    });

    testWidgets('where there is less room than two rows need, one row '
        'shows, and the range counts by it', (tester) async {
      send.rows = typed(12);
      await pump(
        tester,
        // As Home gives it: so much and no more.
        SizedBox(height: 300, child: list()),
        still: true,
      );
      // The line under the grid follows what the grid was given.
      await tester.pump();
      final grid = tester.getRect(
        find.byKey(const ValueKey('recipients-grid')),
      );
      expect(grid.height, 126 + 6);
      expect(find.text('1–3 of 12'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('range')));
      await tester.pump();
      expect(find.text('4–6 of 12'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('dark: the tiles have the dark look\'s dots and tick', (
      tester,
    ) async {
      send.rows = [
        row('mac', 'MacBook Pro', chosen: true),
        row('win', 'Windows laptop', found: false),
      ];
      await pump(tester, list(), brightness: Brightness.dark);
      Color colour(String id, String key) =>
          (tester.widget<Container>(inTile(id, key)).decoration!
                  as BoxDecoration)
              .color!;
      expect(colour('mac', 'tile-dot'), Palette.dark.onlineDot);
      expect(colour('win', 'tile-dot'), Palette.dark.offlineDot);
      expect(colour('mac', 'tile-mark'), Palette.dark.selection);
    });
  });

  group('V03: how many are there', () {
    late FakeApp app;
    late FakeSend send;
    setUp(() {
      app = FakeApp();
      send = FakeSend(app);
    });

    testWidgets('with none of them there, the line says only how many are '
        'away', (tester) async {
      send.rows = [
        for (var i = 0; i < 2; i++)
          DeviceChoice(
            SavedDevice(id: 'd$i', name: 'Device $i'),
            found: false,
            chosen: false,
          ),
      ];
      await tester.pumpWidget(
        Device(
          phone: true,
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            home: Scaffold(
              body: RecipientList(send: send, s: app.strings, desktop: false),
            ),
          ),
        ),
      );
      expect(find.text('2 offline'), findsOneWidget);
      expect(find.textContaining('0 online'), findsNothing);
    });
  });

  group('V03, a computer: tiles with the picture at the left', () {
    Finder inTile(String id, String key) =>
        find.descendant(of: tile(id), matching: find.byKey(ValueKey(key)));

    for (final (size, cell, picture) in [
      (const Size(420, 540), 66.0, 38.0),
      (const Size(810, 620), 88.0, 44.0),
      (const Size(1190, 735), 102.0, 60.0),
    ]) {
      testWidgets('at ${size.width.toInt()}: two to a row; the picture, '
          'then the name, the word with its dot, and when it was last '
          'there; the tick in the corner of a chosen one', (tester) async {
        send.rows = [
          row('px', 'Pixel 8', chosen: true, type: DeviceType.phone),
          row('pad', 'iPad', type: DeviceType.tablet),
          row('st', 'Studio', type: DeviceType.pc),
          row(
            'win',
            'Windows laptop',
            found: false,
            type: DeviceType.pc,
            seen: const Duration(minutes: 12),
          ),
          row('desk', 'Desk', found: false, seen: const Duration(hours: 2)),
        ];
        await pump(tester, list(desktop: true), desktop: true, size: size);
        final first = tester.getRect(tile('px'));
        final second = tester.getRect(tile('pad'));
        final third = tester.getRect(tile('st'));
        expect(first.height, cell);
        expect(second.top, first.top);
        expect(second.left, greaterThan(first.right));
        expect(third.left, first.left);
        expect(third.top, greaterThan(first.bottom));
        // The picture at the left, the words after it.
        final art = tester.getRect(
          find.descendant(of: tile('win'), matching: find.byType(DeviceArt)),
        );
        expect(art.width, picture);
        final name = tester.getRect(find.text('Windows laptop'));
        final word = tester.getRect(
          find.descendant(of: tile('win'), matching: find.text('Offline')),
        );
        final seen = tester.getRect(find.text('12 min ago'));
        expect(art.right, lessThanOrEqualTo(name.left));
        expect(name.left, word.left - 11.5);
        expect(word.top, greaterThanOrEqualTo(name.bottom));
        expect(seen.top, greaterThanOrEqualTo(word.bottom));
        expect(seen.left, name.left);
        // The words in their colours, each with its dot.
        Color wordColour(String id, String text) => tester
            .widget<Text>(
              find.descendant(of: tile(id), matching: find.text(text)),
            )
            .style!
            .color!;
        Color dot(String id) =>
            (tester.widget<Container>(inTile(id, 'tile-dot')).decoration!
                    as BoxDecoration)
                .color!;
        expect(wordColour('px', 'Online'), Palette.light.online);
        expect(wordColour('win', 'Offline'), Palette.light.offline);
        expect(dot('px'), Palette.light.onlineDot);
        expect(dot('win'), Palette.light.offlineDot);
        expect(
          tester.getRect(inTile('px', 'tile-dot')).size,
          const Size(6.5, 6.5),
        );
        // The tick in the corner of the chosen one, nothing in the others.
        final mark = tester.getRect(inTile('px', 'tile-mark'));
        expect(mark.size, const Size(21, 21));
        expect(first.topRight - mark.topRight, const Offset(6, -6));
        expect(inTile('pad', 'tile-mark'), findsNothing);
        expect(find.byKey(const ValueKey('tile-box')), findsNothing);
        expect(
          tester
              .widget<DeviceArt>(
                find.descendant(
                  of: tile('win'),
                  matching: find.byType(DeviceArt),
                ),
              )
              .away,
          isTrue,
        );
      });
    }

    testWidgets('twelve devices: three rows of two show, the rest scrolls '
        'inside the grid, and the range goes by six', (tester) async {
      send.rows = devices(12, chosen: 2);
      await pump(tester, list(desktop: true), desktop: true, still: true);
      expect(
        tester.getRect(find.byKey(const ValueKey('recipients-grid'))).height,
        3 * 88 + 2 * 11 + 6,
      );
      expect(find.text('1–6 of 12'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('range')));
      await tester.pump();
      expect(find.text('7–12 of 12'), findsOneWidget);
      expect(find.text('8 online · 4 offline'), findsOneWidget);
    });
  });

  group('last seen, in words', () {
    final at = DateTime.utc(2026, 11, 29, 12);
    String short(Strings s, Duration ago) =>
        s.seenShort(seenAgoOf(at, ago), now: at);
    String long(Strings s, Duration ago) =>
        s.seenLong(seenAgoOf(at, ago), now: at);

    test('English', () {
      expect(short(en, const Duration(seconds: 5)), 'just now');
      expect(short(en, const Duration(minutes: 1)), '1m ago');
      expect(short(en, const Duration(hours: 23)), '23h ago');
      expect(short(en, const Duration(days: 6)), '6d ago');
      expect(long(en, const Duration(seconds: 5)), 'just now');
      expect(long(en, const Duration(minutes: 1)), '1 min ago');
      expect(long(en, const Duration(hours: 1)), '1 hr ago');
      expect(long(en, const Duration(days: 1)), '1 day ago');
      expect(long(en, const Duration(days: 2)), '2 days ago');
      expect(en.lastSeen('12m ago'), 'Last seen 12m ago');
    });

    test('Russian, with its three forms', () {
      expect(short(ru, const Duration(seconds: 5)), 'только что');
      expect(short(ru, const Duration(minutes: 12)), '12 мин назад');
      expect(short(ru, const Duration(hours: 2)), '2 ч назад');
      expect(short(ru, const Duration(days: 3)), '3 дн. назад');
      expect(long(ru, const Duration(minutes: 1)), '1 минуту назад');
      expect(long(ru, const Duration(minutes: 3)), '3 минуты назад');
      expect(long(ru, const Duration(minutes: 12)), '12 минут назад');
      expect(long(ru, const Duration(minutes: 21)), '21 минуту назад');
      expect(long(ru, const Duration(hours: 1)), '1 час назад');
      expect(long(ru, const Duration(hours: 2)), '2 часа назад');
      expect(long(ru, const Duration(hours: 5)), '5 часов назад');
      expect(long(ru, const Duration(days: 1)), '1 день назад');
      expect(long(ru, const Duration(days: 4)), '4 дня назад');
      expect(long(ru, const Duration(days: 6)), '6 дней назад');
      expect(ru.lastSeen('2 ч назад'), 'Было в сети 2 ч назад');
    });

    test('Serbian, with its three forms', () {
      expect(short(sr, const Duration(seconds: 5)), 'upravo');
      expect(short(sr, const Duration(minutes: 12)), 'pre 12 min');
      expect(short(sr, const Duration(hours: 2)), 'pre 2 h');
      expect(short(sr, const Duration(days: 3)), 'pre 3 d');
      expect(long(sr, const Duration(minutes: 1)), 'pre 1 minut');
      expect(long(sr, const Duration(minutes: 3)), 'pre 3 minuta');
      expect(long(sr, const Duration(minutes: 12)), 'pre 12 minuta');
      expect(long(sr, const Duration(hours: 1)), 'pre 1 sat');
      expect(long(sr, const Duration(hours: 2)), 'pre 2 sata');
      expect(long(sr, const Duration(hours: 5)), 'pre 5 sati');
      expect(long(sr, const Duration(days: 1)), 'pre 1 dan');
      expect(long(sr, const Duration(days: 4)), 'pre 4 dana');
      expect(sr.lastSeen('pre 2 h'), 'Viđen pre 2 h');
    });

    test('a week ago or more it is the day, with its year when that is '
        'another one', () {
      final here = DateTime(2026, 11, 29, 12);
      final sameYear = seenAgoOf(here, const Duration(days: 20));
      final lastYear = seenAgoOf(here, const Duration(days: 400));
      expect(en.seenShort(sameYear, now: here), 'Nov 9');
      expect(en.seenShort(lastYear, now: here), 'Oct 25, 2025');
      expect(ru.seenShort(sameYear, now: here), '9 нояб.');
      expect(ru.seenLong(lastYear, now: here), '25 окт. 2025 г.');
      expect(sr.seenShort(sameYear, now: here), '9. nov');
      expect(sr.seenShort(lastYear, now: here), '25. okt 2025.');
      final moment = DateTime(2026, 12, 3, 9, 5);
      expect(en.seenExact(moment), 'Dec 3, 2026, 09:05');
      expect(ru.seenExact(moment), '3 дек. 2026 г., 09:05');
      expect(sr.seenExact(moment), '3. dec 2026. 09:05');
    });

    test('how many are there and how many are not', () {
      expect(en.devicesCount(4, 2), '4 online · 2 offline');
      expect(en.devicesCount(3, 0), '3 online');
      expect(ru.devicesCount(4, 2), '4 в сети · 2 не в сети');
      expect(sr.devicesCount(4, 2), '4 na mreži · 2 van mreže');
      expect(en.rangeOf(1, 9, 12), '1–9 of 12');
      expect(ru.rangeOf(1, 9, 12), '1–9 из 12');
      expect(sr.rangeOf(1, 9, 12), '1–9 od 12');
    });
  });

  group('What to send', () {
    // In the order they stand in: read across, then down.
    const keys = [
      'action-file',
      'action-text',
      'action-media',
      'action-folder',
    ];

    Widget cards({
      VoidCallback? onFile,
      VoidCallback? onFolder,
      VoidCallback? onMedia,
      VoidCallback? onText,
      bool folder = true,
      bool media = true,
      Strings strings = en,
      bool desktop = false,
      bool heading = true,
    }) => SendActions(
      s: strings,
      folder: folder,
      media: media,
      onFile: onFile,
      onFolder: onFolder,
      onMedia: onMedia,
      onText: onText,
      desktop: desktop,
      heading: heading,
    );

    Finder card(String key) => find.byKey(ValueKey(key));

    ActionKind art(WidgetTester tester, String key) => tester
        .widget<ActionArt>(
          find.descendant(of: card(key), matching: find.byType(ActionArt)),
        )
        .kind;

    /// What paints a card's surface and its rim.
    SoftPainter surface(WidgetTester tester, String key) =>
        tester
                .widget<CustomPaint>(
                  find
                      .descendant(
                        of: card(key),
                        matching: find.byWidgetPredicate(
                          (w) => w is CustomPaint && w.painter is SoftPainter,
                        ),
                      )
                      .first,
                )
                .painter!
            as SoftPainter;

    testWidgets('the heading, and four cards, two by two on a phone: Files, '
        'Text, Media and Folders, each with its picture, the design\'s '
        'surface and rim, and its action', (tester) async {
      final handle = tester.ensureSemantics();
      final taps = <String>[];
      await pump(
        tester,
        cards(
          onFile: () => taps.add('file'),
          onFolder: () => taps.add('folder'),
          onMedia: () => taps.add('media'),
          onText: () => taps.add('text'),
        ),
      );
      expect(
        tester.getSemantics(find.text('What to send')),
        matchesSemantics(label: 'What to send', isHeader: true),
      );
      for (final (key, label) in [
        ('action-file', 'Files'),
        ('action-text', 'Text'),
        ('action-media', 'Media'),
        ('action-folder', 'Folders'),
      ]) {
        expect(
          find.descendant(of: card(key), matching: find.text(label)),
          findsOneWidget,
          reason: label,
        );
      }
      expect(art(tester, 'action-file'), ActionKind.files);
      expect(art(tester, 'action-text'), ActionKind.text);
      expect(art(tester, 'action-media'), ActionKind.media);
      expect(art(tester, 'action-folder'), ActionKind.folders);
      const p = Palette.light;
      for (final key in keys) {
        // One quiet surface for all four, at 42 degrees, inside a thin
        // violet rim; the words in the cards' own violet.
        final painter = surface(tester, key);
        expect(painter.fill, p.action, reason: key);
        expect(painter.rim, p.actionRim, reason: key);
        expect(painter.rimWidth, 1, reason: key);
        expect(painter.degrees, 42, reason: key);
        expect(painter.radius, Tide.actionRadius, reason: key);
        expect(
          tester
              .widget<Text>(
                find.descendant(of: card(key), matching: find.byType(Text)),
              )
              .style!
              .color,
          p.actionLabel,
          reason: key,
        );
        expect(
          tester.getSize(
            find.descendant(of: card(key), matching: find.byType(ActionArt)),
          ),
          const Size(54, 54),
          reason: key,
        );
      }
      // Two rows of two, read across then down, all of one size, and
      // lower than they are wide: the design's 112.
      final boxes = [for (final key in keys) tester.getRect(card(key))];
      expect(boxes[1].top, boxes[0].top);
      expect(boxes[1].left, greaterThan(boxes[0].right));
      expect(boxes[2].top, greaterThan(boxes[0].bottom));
      expect(boxes[2].left, boxes[0].left);
      expect(boxes[3].top, boxes[2].top);
      expect(boxes[3].left, boxes[1].left);
      for (final box in boxes) {
        expect(box.size, boxes[0].size);
      }
      expect(boxes[0].height, lessThan(boxes[0].width));
      expect(boxes[0].height, 112);
      expect(boxes[2].top - boxes[0].bottom, 12);
      expect(boxes[1].left - boxes[0].right, 12);
      expect(
        tester.getSemantics(card('action-media')),
        matchesSemantics(
          label: 'Media',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );
      for (final key in keys) {
        await tester.tap(card(key));
      }
      expect(taps, ['file', 'text', 'media', 'folder']);
      handle.dispose();
    });

    testWidgets('a card is there only where the system offers it: without '
        'Folders (an iPhone) or without Media (a computer) the three stand '
        'in one row', (tester) async {
      await pump(
        tester,
        cards(folder: false, onFile: () {}, onMedia: () {}, onText: () {}),
      );
      expect(card('action-folder'), findsNothing);
      expect(find.text('Folders'), findsNothing);
      var boxes = [
        for (final key in ['action-file', 'action-text', 'action-media'])
          tester.getRect(card(key)),
      ];
      expect(boxes[1].top, boxes[0].top);
      expect(boxes[2].top, boxes[0].top);
      expect(boxes[1].left, greaterThan(boxes[0].right));
      expect(boxes[2].left, greaterThan(boxes[1].right));
      expect(boxes[0].height, closeTo(boxes[0].width, 1));

      await pump(
        tester,
        cards(
          media: false,
          desktop: true,
          onFile: () {},
          onFolder: () {},
          onText: () {},
        ),
        desktop: true,
      );
      expect(card('action-media'), findsNothing);
      expect(find.text('Media'), findsNothing);
      boxes = [
        for (final key in ['action-file', 'action-text', 'action-folder'])
          tester.getRect(card(key)),
      ];
      expect(boxes[1].top, boxes[0].top);
      expect(boxes[2].top, boxes[0].top);
      expect(boxes[2].left, greaterThan(boxes[1].right));
    });

    testWidgets('with no callback a card is off: faded, and a tap does '
        'nothing', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, cards());
      for (final (key, label) in [
        ('action-file', 'Files'),
        ('action-text', 'Text'),
        ('action-media', 'Media'),
        ('action-folder', 'Folders'),
      ]) {
        // Paler and less coloured, as the design's card that is off.
        expect(
          tester
              .widget<Opacity>(
                find.descendant(of: card(key), matching: find.byType(Opacity)),
              )
              .opacity,
          0.67,
          reason: label,
        );
        expect(
          find.descendant(of: card(key), matching: find.byType(ColorFiltered)),
          findsOneWidget,
          reason: label,
        );
        expect(
          tester.getSemantics(
            find
                .descendant(of: card(key), matching: find.byType(Semantics))
                .first,
          ),
          matchesSemantics(label: label, isButton: true, hasEnabledState: true),
        );
        await tester.tap(card(key), warnIfMissed: false);
      }
      expect(tester.takeException(), isNull);
      handle.dispose();
    });

    testWidgets('the keyboard reaches each card in turn, and Enter presses '
        'it', (tester) async {
      final taps = <String>[];
      await pump(
        tester,
        cards(
          onFile: () => taps.add('file'),
          onFolder: () => taps.add('folder'),
          onMedia: () => taps.add('media'),
          onText: () => taps.add('text'),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      }
      expect(taps, ['file', 'text', 'media', 'folder']);
    });

    testWidgets('a computer\'s small window has the three cards alone, in '
        'one row in the middle', (tester) async {
      await pump(
        tester,
        cards(
          desktop: true,
          heading: false,
          media: false,
          onFile: () {},
          onFolder: () {},
          onText: () {},
        ),
        desktop: true,
        size: const Size(420, 540),
      );
      expect(find.text('What to send'), findsNothing);
      final file = tester.getRect(card('action-file'));
      final folder = tester.getRect(card('action-folder'));
      final text = tester.getRect(card('action-text'));
      expect(folder.top, file.top);
      expect(text.top, file.top);
      expect(text.left, greaterThan(file.right));
      expect(folder.left, greaterThan(text.right));
      expect(file.left, closeTo(420 - folder.right, 1));
      // The design's row of a small window: 102 high, 8 apart.
      expect(file.height, 102);
      expect(text.left - file.right, 8);
      expect(surface(tester, 'action-file').radius, Tide.actionRadiusCompact);
    });

    testWidgets('a computer\'s wide window with four cards has them two by '
        'two', (tester) async {
      await pump(
        tester,
        SizedBox(
          width: 330,
          child: cards(
            desktop: true,
            onFile: () {},
            onFolder: () {},
            onMedia: () {},
            onText: () {},
          ),
        ),
        desktop: true,
      );
      final boxes = [for (final key in keys) tester.getRect(card(key))];
      expect(boxes[1].top, boxes[0].top);
      expect(boxes[2].top, greaterThan(boxes[0].bottom));
      expect(boxes[3].left, boxes[1].left);
    });

    for (final lang in Lang.values) {
      for (final desktop in [false, true]) {
        for (final (folder, media) in [
          (true, true),
          (false, true),
          (true, false),
        ]) {
          testWidgets('at text ×2 in ${lang.code} '
              '(${desktop ? 'computer' : 'phone'}, '
              '${folder ? 'Folder' : 'no Folder'}, '
              '${media ? 'Media' : 'no Media'}): the words are whole, the '
              'cards grow to hold them, and each can be reached', (
            tester,
          ) async {
            final s = stringsOf(lang);
            final size = desktop ? const Size(420, 540) : const Size(320, 568);
            await pump(
              tester,
              cards(
                strings: s,
                desktop: desktop,
                folder: folder,
                media: media,
                onFile: () {},
                onFolder: () {},
                onMedia: () {},
                onText: () {},
              ),
              desktop: desktop,
              size: size,
              textScale: 2,
            );
            expect(tester.takeException(), isNull);
            fit.wordsWhole(tester, '${lang.code} ×2');
            for (final label in [
              s.sendFiles,
              s.sendTextButton,
              if (media) s.sendMedia,
              if (folder) s.sendFolder,
            ]) {
              fit.whole(tester, find.text(label), label);
              await fit.reachable(tester, find.text(label), size, label);
            }
          });
        }
      }
    }

    testWidgets('where a word would not fit beside another, the cards '
        'stand one under the other', (tester) async {
      // The test font is near twice as wide as a real one.
      await pump(
        tester,
        cards(strings: sr, onFile: () {}, onText: () {}),
        size: const Size(320, 568),
        textScale: 2,
        wordFont: false,
      );
      final boxes = [for (final key in keys) tester.getRect(card(key))];
      for (var i = 1; i < 4; i++) {
        expect(boxes[i].top, greaterThanOrEqualTo(boxes[i - 1].bottom));
        expect(boxes[i].width, boxes[0].width);
      }
      fit.wordsWhole(tester, 'stacked');
    });

    testWidgets('three cards that do not fit in one row stand two and one, '
        'the third as wide as both', (tester) async {
      await pump(
        tester,
        cards(folder: false, strings: sr, onFile: () {}, onText: () {}),
        size: const Size(320, 568),
        textScale: 1.5,
      );
      final file = tester.getRect(card('action-file'));
      final media = tester.getRect(card('action-media'));
      final text = tester.getRect(card('action-text'));
      expect(text.top, file.top);
      expect(media.top, greaterThan(file.bottom));
      expect(media.left, file.left);
      expect(media.right, text.right);
      fit.wordsWhole(tester, 'two and one');
    });

    testWidgets('dark: the cards paint, on and off, on the dark surface '
        'with its rim', (tester) async {
      await pump(tester, cards(onFile: () {}), brightness: Brightness.dark);
      expect(tester.takeException(), isNull);
      for (final key in keys) {
        expect(surface(tester, key).fill, Palette.dark.action);
        expect(surface(tester, key).rim, Palette.dark.actionRim);
      }
    });

    testWidgets('under Home\'s panels a phone\'s cards are lower: 103 '
        'under one, 88 under two', (tester) async {
      for (final (panels, height, art) in [(1, 103.0, 47.0), (2, 88.0, 42.0)]) {
        await pump(
          tester,
          SendActions(
            s: en,
            folder: true,
            media: true,
            panels: panels,
            onFile: () {},
          ),
        );
        expect(tester.getSize(card('action-file')).height, height);
        expect(
          tester.getSize(
            find.descendant(
              of: card('action-file'),
              matching: find.byType(ActionArt),
            ),
          ),
          Size(art, art),
        );
      }
    });

    for (final lang in Lang.values) {
      test('the fourth card is "Folders", in the plural, in ${lang.code}', () {
        final s = stringsOf(lang);
        expect(s.sendFolder, switch (lang) {
          Lang.en => 'Folders',
          Lang.ru => 'Папки',
          Lang.sr => 'Fascikle',
        });
        // What stands under the name of one folder is another word.
        expect(s.folderKind, isNot(s.sendFolder));
      });

      testWidgets('the four cards read Files, Text, Media, Folders in '
          '${lang.code}', (tester) async {
        final s = stringsOf(lang);
        await pump(tester, cards(strings: s, onFile: () {}));
        final labels = [
          for (final key in keys)
            tester
                .widget<Text>(
                  find.descendant(of: card(key), matching: find.byType(Text)),
                )
                .data,
        ];
        expect(labels, [
          s.sendFiles,
          s.sendTextButton,
          s.sendMedia,
          s.sendFolder,
        ]);
        final boxes = [for (final key in keys) tester.getRect(card(key))];
        expect(boxes[1].top, boxes[0].top);
        expect(boxes[1].left, greaterThan(boxes[0].right));
        expect(boxes[2].top, greaterThan(boxes[0].bottom));
        expect(boxes[3].top, boxes[2].top);
      });
    }
  });
}
