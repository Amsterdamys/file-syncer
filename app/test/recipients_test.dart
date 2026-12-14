import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/art.dart';
import 'package:screensync/src/connection_page.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/known_devices.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/recipients.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/sheets.dart';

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
}) => DeviceChoice(
  SavedDevice(id: id, name: name),
  found: found,
  chosen: chosen,
  outdated: outdated,
  lastSeen: seen == null ? null : now.toUtc().subtract(seen),
);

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
      expect(find.text('Tap to select'), findsOneWidget);
      expect(find.text('4 online · 2 offline'), findsNothing);

      send.rows = devices(6, chosen: 2);
      send.set();
      await tester.pump();
      expect(find.text('2 selected'), findsOneWidget);
      expect(find.text('4 online · 2 offline'), findsOneWidget);
      expect(find.text('Tap to select'), findsNothing);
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
      expect(find.text('1 online'), findsNothing);
      expect(find.text('Tap to select'), findsOneWidget);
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
      expect(find.text('Offline'), findsOneWidget);
      expect(find.textContaining('Last seen'), findsNothing);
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

    testWidgets('a ticked tile has the tick in its corner, and no other tile '
        'has anything there', (tester) async {
      send.rows = devices(3, chosen: 1);
      await pump(tester, list());
      final mark = find.byKey(const ValueKey('tile-mark'));
      expect(mark, findsOneWidget);
      expect(find.descendant(of: tile('d0'), matching: mark), findsOneWidget);
      // At the top right corner.
      final corner = tester.getTopRight(tile('d0'));
      expect(tester.getTopRight(mark).dx, closeTo(corner.dx, 2));
      expect(tester.getTopRight(mark).dy, closeTo(corner.dy, 2));
      expect(find.byKey(const ValueKey('tile-box')), findsNothing);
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
        'Last seen just now',
        'Last seen 12m ago',
        'Last seen 2h ago',
        'Last seen 3d ago',
        'Last seen Nov 9',
      ]) {
        expect(find.text(words), findsOneWidget, reason: words);
      }
    });

    testWidgets('three rows show, and the rest is reached inside the grid; '
        'the line says which are in view, and a tap on it goes to the next '
        'ones and from the end back to the first', (tester) async {
      send.rows = devices(12, chosen: 1);
      await pump(tester, list());
      expect(find.text('1–9 of 12'), findsOneWidget);
      expect(find.text('8 online · 4 offline'), findsOneWidget);
      final grid = find.byKey(const ValueKey('recipients-grid'));
      final rowHigh = tester.getSize(tile('d0')).height;
      expect(tester.getSize(grid).height, closeTo(3 * rowHigh + 2 * 9, 0.5));
      // The fourth row is not in view.
      expect(
        tester.getTopLeft(tile('d9')).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(grid).dy),
      );

      await tester.tap(find.byKey(const ValueKey('range')));
      await tester.pumpAndSettle();
      expect(find.text('4–12 of 12'), findsOneWidget);
      expect(
        tester.getBottomLeft(tile('d9')).dy,
        lessThanOrEqualTo(tester.getBottomLeft(grid).dy + 0.5),
      );

      await tester.tap(find.byKey(const ValueKey('range')));
      await tester.pumpAndSettle();
      expect(find.text('1–9 of 12'), findsOneWidget);
    });

    testWidgets('nine devices fit in the three rows: no range', (tester) async {
      send.rows = devices(9, chosen: 1);
      await pump(tester, list());
      expect(find.byKey(const ValueKey('range')), findsNothing);
      expect(find.text('6 online · 3 offline'), findsOneWidget);
    });

    testWidgets('under panels two rows show', (tester) async {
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
    testWidgets('two tiles to a row, each with a box at its end, ticked or '
        'empty; one device has the row to itself', (tester) async {
      send.rows = devices(6, chosen: 1);
      await pump(tester, list(desktop: true), desktop: true);
      expect(find.byKey(const ValueKey('tile-box')), findsNWidgets(6));
      expect(find.byKey(const ValueKey('tile-mark')), findsNothing);
      final tops = {
        for (var i = 0; i < 6; i++) tester.getTopLeft(tile('d$i')).dy,
      };
      expect(tops, hasLength(3));
      final box = find.descendant(
        of: tile('d0'),
        matching: find.byKey(const ValueKey('tile-box')),
      );
      expect(
        tester.getCenter(box).dx,
        greaterThan(tester.getCenter(tile('d0')).dx),
      );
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

    testWidgets('a tile says when its device was last seen, in the longer '
        'form; in a small window in the short one', (tester) async {
      send.rows = [
        row('b', 'Travel', found: false, seen: const Duration(minutes: 12)),
        row('c', 'Studio', found: false, seen: const Duration(hours: 2)),
        row('d', 'Tablet', found: false, seen: const Duration(days: 1)),
        row('e', 'Desk', found: false, seen: const Duration(days: 3)),
      ];
      await pump(tester, list(desktop: true), desktop: true);
      for (final words in [
        'Last seen 12 min ago',
        'Last seen 2 hr ago',
        'Last seen 1 day ago',
        'Last seen 3 days ago',
      ]) {
        expect(find.text(words), findsOneWidget, reason: words);
      }
      await pump(
        tester,
        list(desktop: true),
        desktop: true,
        size: const Size(420, 540),
      );
      expect(find.text('Last seen 12m ago'), findsOneWidget);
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
