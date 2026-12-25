import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity.dart';
import 'package:screensync/src/activity_detail.dart';
import 'package:screensync/src/activity_page.dart';
import 'package:screensync/src/activity_parts.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/home_panels.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/system_pictures.dart';

import 'activity_samples.dart';
import 'fakes.dart';

/// Activity: the list of what was sent and received, its search and
/// filters, and what a record opens.
void main() {
  late FakeApp app;
  late FakeSend send;
  late History history;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
    history = History();
    app.activity = history.activity;
  });

  // Tall: every sample transfer shows, each with its files at a glance.
  const phoneSize = Size(396, 2300);
  const wideSize = Size(1000, 1700);

  /// A page with a button that opens Activity, as Home does.
  Future<void> pump(
    WidgetTester tester, {
    Size size = phoneSize,
    bool phone = true,
    Brightness brightness = Brightness.light,
    double textScale = 1,
    SystemPictures? system,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          theme: appTheme(brightness, desktop: !phone),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: system == null
                ? child!
                : SystemPicturesScope(pictures: system, child: child!),
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => ActivityScreen.open(
                    context,
                    app,
                    send,
                    home: '/Users/me',
                  ),
                  child: const Text('home'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('home'));
    await tester.pumpAndSettle();
  }

  Finder rich(String text) => find.text(text, findRichText: true);
  Finder card(String key) {
    final id = history.activity
        .page(limit: 500)!
        .ops
        .firstWhere((op) => _keys[key]!(op))
        .id;
    return find.byKey(ValueKey('activity-op-$id'));
  }

  // The arrow of a transfer: lists its files under it, or puts them away.
  Finder arrow(String key) {
    final id = history.activity
        .page(limit: 500)!
        .ops
        .firstWhere((op) => _keys[key]!(op))
        .id;
    return find.byKey(ValueKey('activity-toggle-$id'));
  }

  Finder within(Finder where, String text) =>
      find.descendant(of: where, matching: find.text(text, findRichText: true));

  group('the list', () {
    testWidgets('the way back to Send, the title, the search, All / Sent / '
        'Received and the filter stand over the days; today has three '
        'transfers and the first group is open', (tester) async {
      seed(history);
      await pump(tester);
      expect(find.byTooltip('Back to home'), findsOneWidget);
      expect(find.text('Activity'), findsOneWidget);
      expect(find.text('File, folder or device'), findsOneWidget);
      for (final way in ['All', 'Sent', 'Received']) {
        expect(find.text(way), findsOneWidget);
      }
      expect(find.byTooltip('Filter activity'), findsOneWidget);
      final today = find.byKey(const ValueKey('activity-day-2026-12-15'));
      expect(within(today, 'Today'), findsOneWidget);
      expect(within(today, '3 transfers'), findsOneWidget);
      expect(within(today, 'Expand all'), findsOneWidget);
      final yesterday = find.byKey(const ValueKey('activity-day-2026-12-14'));
      expect(within(yesterday, 'Yesterday'), findsOneWidget);
      expect(within(yesterday, '4 transfers'), findsOneWidget);
      expect(find.text('13 December'), findsOneWidget);
      // Another year is named.
      expect(find.text('2 November 2025'), findsOneWidget);
      expect(within(card('five'), 'Sent to MacBook Pro'), findsOneWidget);
      expect(within(card('five'), '5 files · 11.1 MB'), findsOneWidget);
      expect(within(card('five'), '10:24'), findsOneWidget);
      expect(within(card('ten'), '10 files · 15.8 MB'), findsOneWidget);
      expect(within(card('in'), 'Received from iPad'), findsOneWidget);
      expect(within(card('in'), '09:12'), findsOneWidget);
      // The first group is open, the others are not.
      expect(find.text('Lake Bled.jpg'), findsOneWidget);
      expect(find.text('Meadow.jpg'), findsOneWidget);
      expect(find.text('2.8 MB'), findsOneWidget);
      expect(find.text('Travel notes.docx'), findsNothing);
      expect(find.text('Amalfi coast.jpg'), findsNothing);
      // Newest first.
      final tops = [
        for (final key in ['five', 'ten', 'in'])
          tester.getTopLeft(card(key)).dy,
      ];
      expect(tops, [...tops]..sort());
    });

    testWidgets('a header opens and closes its group alone; Expand all '
        'opens every group of its day, and is Collapse all then', (
      tester,
    ) async {
      seed(history);
      await pump(tester);
      await tester.tap(arrow('ten'));
      await tester.pumpAndSettle();
      expect(find.text('Travel notes.docx'), findsOneWidget);
      expect(find.text('Lake Bled.jpg'), findsOneWidget);
      await tester.tap(arrow('five'));
      await tester.pumpAndSettle();
      expect(find.text('Lake Bled.jpg'), findsNothing);
      expect(find.text('Travel notes.docx'), findsOneWidget);
      const action = ValueKey('activity-day-action-2026-12-15');
      expect(
        find.descendant(
          of: find.byKey(action),
          matching: find.text('Expand all'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(action));
      await tester.pumpAndSettle();
      for (final name in [
        'Lake Bled.jpg',
        'Travel notes.docx',
        'City guide.pdf',
      ]) {
        expect(find.text(name), findsWidgets, reason: name);
      }
      expect(find.text('Amalfi coast.jpg'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(action),
          matching: find.text('Collapse all'),
        ),
        findsOneWidget,
      );
      // Yesterday keeps its own state: its folder is closed.
      expect(find.text('Trail map.pdf'), findsNothing);
      await tester.tap(find.byKey(action));
      await tester.pumpAndSettle();
      expect(find.text('Lake Bled.jpg'), findsNothing);
      expect(find.text('Amalfi coast.jpg'), findsNothing);
    });

    testWidgets('a group that is opened at the lower edge brings its first '
        'files into view', (tester) async {
      seed(history);
      const height = 700.0;
      await pump(tester, size: const Size(396, height));
      final list = find.byKey(const ValueKey('activity-results'));
      // Its header alone shows, at the foot of the list.
      await tester.drag(list, const Offset(0, -270 - 3 * 43 + 30));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(card('in')).dy, greaterThan(height - 120));
      await tester.tap(arrow('in'));
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.text('City guide.pdf')).dy,
        lessThanOrEqualTo(height),
      );
      // The header it belongs to is still there.
      expect(tester.getTopLeft(card('in')).dy, greaterThanOrEqualTo(0));
    });

    testWidgets('a day with one transfer that holds files has no Expand '
        'all; a day with several has, also when each holds one file', (
      tester,
    ) async {
      seed(history);
      await pump(tester);
      expect(
        find.byKey(const ValueKey('activity-day-action-2025-11-02')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('activity-day-action-2026-12-14')),
        findsOneWidget,
      );
    });

    testWidgets('a tap on a transfer opens what is written of it, a tap on '
        'its arrow lists its files under it: the same for one file and for '
        'several; a text has no arrow', (tester) async {
      seed(history);
      await pump(tester);
      // Several files: the arrow lists them, in the list.
      await tester.tap(arrow('ten'));
      await tester.pumpAndSettle();
      expect(find.text('Travel notes.docx'), findsOneWidget);
      expect(find.byType(ActivityRecordPage), findsNothing);
      // One file: the same.
      expect(arrow('copy'), findsOneWidget);
      await tester.tap(arrow('copy'));
      await tester.pumpAndSettle();
      expect(find.byType(ActivityRecordPage), findsNothing);
      expect(
        find.descendant(
          of: find.byType(ActivityFileRow),
          matching: find.byKey(const ValueKey('activity-sign')),
        ),
        findsWidgets,
      );
      await tester.tap(arrow('copy'));
      await tester.pumpAndSettle();
      // A text has nothing to list.
      expect(arrow('text'), findsNothing);
      // The transfer itself opens its page: of all its files.
      await tester.tap(card('ten'));
      await tester.pumpAndSettle();
      expect(find.byType(ActivityRecordPage), findsOneWidget);
      expect(find.text('Transfer details'), findsOneWidget);
    });

    testWidgets('a transfer with a trouble says To or From and what went '
        'wrong; a folder its name and what was there already; a text is a '
        'text message', (tester) async {
      seed(history);
      await pump(tester);
      expect(
        within(card('partial'), 'To 2 devices · 1 failed'),
        findsOneWidget,
      );
      expect(within(card('declined'), 'From iPad · Declined'), findsOneWidget);
      expect(
        within(card('road'), '4 files · 3.6 MB · Road trip · 1 already there'),
        findsOneWidget,
      );
      expect(within(card('text'), 'Received from iPad'), findsOneWidget);
      expect(within(card('text'), 'Text message'), findsOneWidget);
    });

    for (final (lang, head, name) in [
      ('en', 'Sent by link', 'By link'),
      ('ru', 'Отправлено по ссылке', 'По ссылке'),
      ('sr', 'Poslato linkom', 'Linkom'),
    ]) {
      testWidgets('what was shared by link says so in $lang, on the list, on '
          'its page and in the filter, and is not offered again', (
        tester,
      ) async {
        app.current = app.current.copyWith(language: lang);
        history
          ..add(
            transfer(
              'link',
              DateTime.utc(2026, 12, 15, 10, 20),
              names: ['Beach.jpg'],
              peers: const [ActivityPeer(kLinkPeerId, 'By link')],
              dir: camera,
            ),
          )
          ..add(
            transfer(
              'mac',
              DateTime.utc(2026, 12, 15, 9),
              names: ['Notes.txt'],
            ),
          );
        final id = history.activity.page()!.ops.first.id;
        final row = find.byKey(ValueKey('activity-op-$id'));
        await pump(tester);
        expect(within(row, head), findsOneWidget);
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(rich(head), findsWidgets);
        expect(
          within(find.byKey(const ValueKey('activity-outcome-link')), name),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('activity-retry')), findsNothing);
        expect(
          find.byKey(const ValueKey('activity-choose-again')),
          findsNothing,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip(app.strings.filterActivity));
        await tester.pumpAndSettle();
        final choice = find.byKey(const ValueKey('filter-peer-link'));
        expect(within(choice, name), findsOneWidget);
        await tester.tap(choice);
        await tester.pumpAndSettle();
      });
    }

    testWidgets('Sent and Received narrow the list, and the days count '
        'what is left', (tester) async {
      seed(history);
      await pump(tester);
      await tester.tap(find.text('Sent'));
      await tester.pumpAndSettle();
      expect(find.text('2 transfers'), findsWidgets);
      expect(card('five'), findsOneWidget);
      expect(card('in'), findsNothing);
      await tester.tap(find.text('Received'));
      await tester.pumpAndSettle();
      final today = find.byKey(const ValueKey('activity-day-2026-12-15'));
      expect(within(today, '1 transfer'), findsOneWidget);
      expect(card('five'), findsNothing);
      expect(card('in'), findsOneWidget);
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      expect(within(today, '3 transfers'), findsOneWidget);
    });

    testWidgets('an empty history says so, and offers nothing to clear', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('No activity yet'), findsOneWidget);
      expect(
        find.text(
          'Files and text you send or receive on this device will appear '
          'here.',
        ),
        findsOneWidget,
      );
      expect(find.text('Clear filters'), findsNothing);
    });

    testWidgets('a history that cannot be read is not "empty": it says so '
        'and reads again on Try again', (tester) async {
      seed(history);
      history.tag = null;
      await pump(tester);
      expect(find.text('Activity can’t be shown'), findsOneWidget);
      expect(find.text('No activity yet'), findsNothing);
      history.tag = 'aaaaaaaaaaaaaaaa';
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Activity can’t be shown'), findsNothing);
      expect(card('five'), findsOneWidget);
    });

    testWidgets('the list is read in pages as it is scrolled; what is '
        'written while older rows are read waits until the list is back at '
        'its top, and nothing on the screen moves', (tester) async {
      for (var i = 0; i < 120; i++) {
        history.add(
          transfer(
            'k$i',
            sampleNow.subtract(Duration(minutes: 120 - i)),
            names: ['file $i.txt'],
          ),
        );
      }
      await pump(tester, size: const Size(396, 760));
      final list = find.byKey(const ValueKey('activity-results'));
      expect(find.text('120 transfers'), findsOneWidget);
      // The oldest is not read yet: it comes with scrolling.
      await tester.dragUntilVisible(
        rich('1 file · 1.0 MB').last,
        list,
        const Offset(0, -500),
        maxIteration: 2,
      );
      for (var i = 0; i < 40; i++) {
        await tester.drag(list, const Offset(0, -700));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      final scrollable = tester.state<ScrollableState>(
        find.descendant(of: list, matching: find.byType(Scrollable)),
      );
      expect(scrollable.position.extentAfter, 0);
      final shown = tester.getTopLeft(find.byType(InkWell).last).dy;
      history.add(transfer('new', sampleNow, names: ['fresh.txt']));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(InkWell).last).dy, shown);
      expect(find.text('120 transfers'), findsNothing);
      scrollable.position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('121 transfers'), findsOneWidget);
    });

    testWidgets('a clearing shows at once, also while older rows are read', (
      tester,
    ) async {
      seed(history);
      await pump(tester, size: const Size(396, 500));
      await tester.drag(
        find.byKey(const ValueKey('activity-results')),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(history.activity.clear(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('No activity yet'), findsOneWidget);
    });

    testWidgets('a header says what it is once, its arrow whether it is open '
        'and what a tap does; a day is a heading; Expand all names its day', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      seed(history);
      await pump(tester);
      // The transfer is one button, which opens what is written of it.
      final head = tester.getSemantics(
        find.bySemanticsLabel('Sent to MacBook Pro, 5 files · 11.1 MB, 10:24'),
      );
      expect(head.flagsCollection.isButton, isTrue);
      expect(head.flagsCollection.isExpanded.toBoolOrNull(), isNull);
      // Its arrow is another, which says what it does and whether the
      // files are listed.
      final open = tester.getSemantics(arrow('five'));
      expect(open.label, 'Hide files: Sent to MacBook Pro');
      expect(open.flagsCollection.isExpanded.toBoolOrNull(), isTrue);
      expect(open.flagsCollection.isButton, isTrue);
      final closed = tester.getSemantics(arrow('ten'));
      expect(closed.label, startsWith('Show files: '));
      expect(closed.flagsCollection.isExpanded.toBoolOrNull(), isFalse);
      expect(find.bySemanticsLabel(RegExp('1 failed')), findsWidgets);
      expect(
        tester.getSemantics(find.text('Today')).flagsCollection.isHeader,
        isTrue,
      );
      expect(
        tester
            .getSemantics(
              find.byKey(const ValueKey('activity-day-action-2026-12-15')),
            )
            .label,
        'Expand all, Today',
      );
      handle.dispose();
    });

    testWidgets('Enter on a header opens its page, where its files are', (
      tester,
    ) async {
      seed(history);
      await pump(tester, phone: false, size: const Size(480, 1700));
      Focus.of(
        tester.element(
          find.descendant(of: card('ten'), matching: find.byType(Text)).first,
        ),
      ).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Travel notes.docx'), findsOneWidget);
    });
  });

  group('search and filters', () {
    testWidgets('a search opens every group with a match and says how '
        'many of its files match; the × clears it and the earlier '
        'groups are open again', (tester) async {
      seed(history);
      await pump(tester);
      await tester.enterText(
        find.byKey(const ValueKey('activity-search')),
        '  LAKE ',
      );
      await tester.pumpAndSettle();
      expect(find.text('Lake Bled.jpg'), findsOneWidget);
      expect(find.text('Lake view.jpg'), findsOneWidget);
      expect(find.text('Itinerary.pdf'), findsNothing);
      expect(within(card('five'), '1 of 5 files · 11.1 MB'), findsOneWidget);
      expect(within(card('ten'), '1 of 10 files · 15.8 MB'), findsOneWidget);
      expect(card('in'), findsNothing);
      final today = find.byKey(const ValueKey('activity-day-2026-12-15'));
      expect(within(today, '2 transfers'), findsOneWidget);
      // A group closed under the search is closed there alone.
      await tester.tap(arrow('five'));
      await tester.pumpAndSettle();
      expect(find.text('Lake Bled.jpg'), findsNothing);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.text('Lake Bled.jpg'), findsOneWidget);
      expect(find.text('Itinerary.pdf'), findsOneWidget);
      expect(find.text('Lake view.jpg'), findsNothing);
      expect(card('in'), findsOneWidget);
    });

    testWidgets('a device\'s name keeps its whole transfers', (tester) async {
      seed(history);
      await pump(tester);
      await tester.enterText(
        find.byKey(const ValueKey('activity-search')),
        'ipad',
      );
      await tester.pumpAndSettle();
      expect(card('in'), findsOneWidget);
      expect(find.text('Amalfi coast.jpg'), findsOneWidget);
      expect(find.text('City guide.pdf'), findsOneWidget);
      expect(card('five'), findsNothing);
    });

    testWidgets('nothing found: No matching transfers, and Clear filters '
        'brings the list back without touching the history', (tester) async {
      seed(history);
      await pump(tester);
      await tester.tap(find.text('Received'));
      await tester.enterText(
        find.byKey(const ValueKey('activity-search')),
        'nothing like this',
      );
      await tester.pumpAndSettle();
      expect(find.text('No matching transfers'), findsOneWidget);
      expect(find.text('No activity yet'), findsNothing);
      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();
      expect(find.text('No matching transfers'), findsNothing);
      expect(card('five'), findsOneWidget);
      expect(card('in'), findsOneWidget);
      expect(history.activity.isEmpty, isFalse);
    });

    testWidgets('the filter offers the devices of the history and the '
        'seven kinds; Show activity applies them, the summary names them '
        'and Clear lifts them', (tester) async {
      seed(history);
      await pump(tester);
      await tester.tap(find.byTooltip('Filter activity'));
      await tester.pumpAndSettle();
      expect(find.text('Filter activity'), findsOneWidget);
      for (final choice in [
        'All devices',
        'MacBook Pro',
        'iPad',
        'All items',
        'Photos & videos',
        'Documents',
        'Text',
        'Folders',
        'Auto-sync',
        'Needs attention',
      ]) {
        expect(find.text(choice), findsOneWidget, reason: choice);
      }
      await tester.tap(find.text('iPad'));
      await tester.tap(find.text('Needs attention'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show activity'));
      await tester.pumpAndSettle();
      expect(find.byType(ActivityFilterPage), findsNothing);
      expect(find.text('iPad · Needs attention'), findsOneWidget);
      expect(card('partial'), findsOneWidget);
      expect(card('declined'), findsOneWidget);
      expect(card('five'), findsNothing);
      expect(card('in'), findsNothing);
      // The matches are open.
      expect(find.text('One.pdf'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('activity-filter-clear')));
      await tester.pumpAndSettle();
      expect(find.text('iPad · Needs attention'), findsNothing);
      expect(card('five'), findsOneWidget);
      expect(find.text('One.pdf'), findsNothing);
    });

    testWidgets('a choice of the filter is 44 high, and a finger up to 2 '
        'over or under it still chooses it', (tester) async {
      final handle = tester.ensureSemantics();
      seed(history);
      await pump(tester);
      await tester.tap(find.byTooltip('Filter activity'));
      await tester.pumpAndSettle();
      bool chosen(String key) => tester
          .getSemantics(
            find
                .descendant(
                  of: find.byKey(ValueKey(key)),
                  matching: find.byType(Semantics),
                )
                .first,
          )
          .flagsCollection
          .isSelected
          .toBoolOrNull()!;
      final text = tester.getRect(find.byKey(const ValueKey('filter-text')));
      expect(text.height, 44);
      expect(chosen('filter-text'), isFalse);
      await tester.tapAt(Offset(text.center.dx, text.top - 1.5));
      await tester.pumpAndSettle();
      expect(chosen('filter-text'), isTrue);
      final all = tester.getRect(find.byKey(const ValueKey('filter-all')));
      await tester.tapAt(Offset(all.center.dx, all.bottom + 1.5));
      await tester.pumpAndSettle();
      expect(chosen('filter-all'), isTrue);
      handle.dispose();
    });

    testWidgets('the words of a choice of the filter stand in its middle: '
        'as much room over them as under them', (tester) async {
      seed(history);
      await pump(tester);
      await tester.tap(find.byTooltip('Filter activity'));
      await tester.pumpAndSettle();
      for (final key in ['filter-all', 'filter-text']) {
        final tile = tester.getRect(find.byKey(ValueKey(key)));
        final words = tester.getRect(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(Text),
          ),
        );
        // The words are as high as their line, not stretched to the
        // tile's least height with the letters at the top.
        expect(words.height, closeTo(14.5 * 1.25, 0.5), reason: key);
        expect(words.center.dy, closeTo(tile.center.dy, 0.01), reason: key);
      }
    });

    testWidgets('Back from the filter gives the choices up; Reset puts '
        'them back to all', (tester) async {
      seed(history);
      await pump(tester);
      await tester.tap(find.byTooltip('Filter activity'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Text'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('activity-filter-summary')),
        findsNothing,
      );
      expect(card('five'), findsOneWidget);

      await tester.tap(find.byTooltip('Filter activity'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Text'));
      await tester.tap(find.text('iPad'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show activity'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('activity-filter-summary')),
        findsNothing,
      );
      expect(card('five'), findsOneWidget);
    });

    testWidgets('Escape in a computer\'s window empties a search first and '
        'leaves the page then', (tester) async {
      seed(history);
      await pump(tester, phone: false, size: const Size(480, 1700));
      await tester.enterText(
        find.byKey(const ValueKey('activity-search')),
        'lake',
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(ActivityScreen), findsOneWidget);
      expect(find.text('Itinerary.pdf'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(ActivityScreen), findsNothing);
    });
  });

  group('a record', () {
    Future<void> open(WidgetTester tester, String name) async {
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
    }

    testWidgets('a received file: its name, when and how large, from whom, '
        'where it was saved and that it was; View file and the reveal '
        'act on that very file; Back is the list as it was', (tester) async {
      seed(history);
      await pump(tester, phone: false, size: const Size(480, 1700));
      await tester.tap(arrow('in'));
      await tester.pumpAndSettle();
      await open(tester, 'Amalfi coast.jpg');
      expect(find.byType(ActivityRecordPage), findsOneWidget);
      expect(find.text('Received file'), findsOneWidget);
      expect(find.text('Amalfi coast.jpg'), findsOneWidget);
      expect(find.text('15 December · 09:12 · 3.2 MB'), findsOneWidget);
      expect(rich('Received from iPad'), findsOneWidget);
      expect(find.text('Saved in'), findsOneWidget);
      expect(find.text('~/Documents/phone-screenshots'), findsOneWidget);
      expect(find.text('Status'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('activity-chip-received')),
        findsOneWidget,
      );
      await tester.tap(find.text('View file'));
      await tester.pumpAndSettle();
      expect(app.fakeShell.opened, ['$inbox/Amalfi coast.jpg']);
      await tester.tap(find.text('Show in Finder'));
      await tester.pumpAndSettle();
      expect(app.fakeShell.shown.single.$1, inbox);
      expect(app.fakeShell.shown.single.$2, ['Amalfi coast.jpg']);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(ActivityRecordPage), findsNothing);
      // Both groups are still open.
      expect(find.text('Amalfi coast.jpg'), findsOneWidget);
      expect(find.text('Lake Bled.jpg'), findsOneWidget);
    });

    testWidgets('a photo the app cannot read itself (on an Android phone, '
        'one that another app made) shows the picture the system makes of '
        'it; one it can read it reads itself', (tester) async {
      seed(history);
      final asked = <(String, int)>[];
      // A red picture, four by four: of a file the system makes none of
      // it is not asked again.
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAQAAAAEAQMAAACTPww9AAAAIGNIUk0AAHomAACAhAAA'
        '+gAAAIDoAAB1MAAA6mAAADqYAAAXcJy6UTwAAAADUExURf8AABniCTcAAAAHdElNRQfq'
        'DBMRAjD1XBxdAAAAJXRFWHRkYXRlOmNyZWF0ZQAyMDI2LTEyLTE5VDE3OjAyOjQ4KzAw'
        'OjAwZk+z1gAAACV0RVh0ZGF0ZTptb2RpZnkAMjAyNi0xMi0xOVQxNzowMjo0OCswMDow'
        'MBcSC2oAAAAodEVYdGRhdGU6dGltZXN0YW1wADIwMjYtMTItMTlUMTc6MDI6NDgrMDA6'
        'MDBAByq1AAAAC0lEQVQI12NggAAAAAgAAS8g3TEAAAAASUVORK5CYII=',
      );
      SystemPictures system({required bool only}) =>
          SystemPictures((path, side) async {
            asked.add((path, side));
            return png;
          }, only: (_) => only);
      await pump(tester, system: system(only: true));
      await open(tester, 'Lake Bled.jpg');
      expect(find.byKey(const ValueKey('activity-preview')), findsOneWidget);
      // The list under it asks for the small one; the record for one as
      // large as it shows it, and no larger than the system makes them.
      final large = asked.where(
        (one) => one.$1 == '$camera/Lake Bled.jpg' && one.$2 > 200,
      );
      expect(large, isNotEmpty);
      expect(asked.every((one) => one.$2 <= 1024), isTrue);
      asked.clear();
      await tester.pumpWidget(const SizedBox());
      await pump(tester, system: system(only: false));
      await open(tester, 'Lake Bled.jpg');
      expect(find.byKey(const ValueKey('activity-preview')), findsOneWidget);
      expect(asked, isEmpty);
    });

    testWidgets('View all N files shows the exact transfer, whatever the '
        'list is narrowed to, and a file of it opens its record', (
      tester,
    ) async {
      seed(history);
      await pump(tester);
      await tester.enterText(
        find.byKey(const ValueKey('activity-search')),
        'amalfi',
      );
      await tester.pumpAndSettle();
      await open(tester, 'Amalfi coast.jpg');
      await tester.tap(find.text('View all 2 files'));
      await tester.pumpAndSettle();
      expect(find.text('Transfer details'), findsOneWidget);
      expect(find.text('Files in this transfer'), findsOneWidget);
      expect(find.text('City guide.pdf'), findsOneWidget);
      expect(rich('Received from iPad'), findsOneWidget);
      await open(tester, 'City guide.pdf');
      expect(find.text('Received file'), findsOneWidget);
      // That one is not on this device any more.
      expect(find.text('File no longer here'), findsOneWidget);
      expect(find.text('Last location'), findsOneWidget);
      expect(find.text('View file'), findsNothing);
      expect(find.text('Show in folder'), findsNothing);
      expect(
        find.byKey(const ValueKey('activity-chip-received')),
        findsOneWidget,
        reason: 'a receipt stays a receipt',
      );
    });

    testWidgets('a transfer of one file opens its record at once: one '
        'line for each device, how far it got and why not further; no '
        'retry yet', (tester) async {
      seed(history);
      await pump(tester);
      await tester.tap(card('partial'));
      await tester.pumpAndSettle();
      expect(find.text('File details'), findsOneWidget);
      expect(find.text('Studio notes.docx'), findsOneWidget);
      expect(find.text('14 December · 20:46 · 0.1 MB'), findsOneWidget);
      expect(rich('To 1 of 2 devices · 1 failed'), findsOneWidget);
      expect(find.text('Original in'), findsOneWidget);
      final macLine = find.byKey(const ValueKey('activity-outcome-mac-1'));
      final padLine = find.byKey(const ValueKey('activity-outcome-pad-1'));
      expect(within(macLine, 'MacBook Pro'), findsOneWidget);
      expect(within(macLine, 'Delivered'), findsOneWidget);
      expect(within(padLine, 'iPad'), findsOneWidget);
      expect(within(padLine, 'Not sent'), findsOneWidget);
      expect(find.text('The receiving device didn’t respond.'), findsOneWidget);
      expect(find.text('View original'), findsOneWidget);
      expect(find.textContaining('Retry'), findsNothing);
      expect(find.text('Send again'), findsNothing);
      expect(find.textContaining('View all'), findsNothing);
    });

    testWidgets('a numbered copy: the name it has here first, the '
        'original name, and that both were kept', (tester) async {
      seed(history);
      await pump(tester);
      await tester.tap(card('copy'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('activity-name'))).data,
        'Train tickets (2).pdf',
      );
      final original = find.byKey(const ValueKey('activity-original-name'));
      expect(within(original, 'Original name'), findsOneWidget);
      expect(within(original, 'Train tickets.pdf'), findsOneWidget);
      expect(
        find.text(
          'A file with that name was already here. Both copies were kept.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a text is a fact: when, from whom, and that its contents '
        'are not stored; nothing to open, copy or send again', (tester) async {
      seed(history);
      await pump(tester);
      await tester.tap(card('text'));
      await tester.pumpAndSettle();
      expect(find.text('Text details'), findsOneWidget);
      expect(find.text('Text message'), findsOneWidget);
      expect(find.text('14 December · 18:00'), findsOneWidget);
      expect(rich('Received from iPad'), findsOneWidget);
      expect(find.text('Contents not stored'), findsOneWidget);
      expect(
        find.text(
          'Only the time, direction and device are kept. Message contents '
          'aren’t saved in Activity.',
        ),
        findsOneWidget,
      );
      expect(find.byType(TextButton), findsNothing);
      expect(find.text('View file'), findsNothing);
    });

    testWidgets('a file that was there already says so for that device, '
        'and the folder is named', (tester) async {
      seed(history);
      await pump(tester);
      await tester.tap(arrow('road'));
      await tester.pumpAndSettle();
      expect(find.text('Already there'), findsOneWidget);
      await open(tester, 'Trail map.pdf');
      expect(find.text('Sent file'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('activity-chip-alreadyThere')),
        findsOneWidget,
      );
      expect(
        find.text(
          'An identical file was already on MacBook Pro. Nothing was sent '
          'again.',
        ),
        findsOneWidget,
      );
      final folder = find.byKey(const ValueKey('activity-folder'));
      expect(within(folder, 'Folder'), findsOneWidget);
      expect(within(folder, 'Road trip'), findsOneWidget);
      // No path was kept: nothing to open, and no place to name.
      expect(find.text('View original'), findsNothing);
      expect(find.byKey(const ValueKey('activity-place')), findsNothing);
    });

    testWidgets('a declined request keeps its files as declined', (
      tester,
    ) async {
      seed(history);
      await pump(tester);
      await tester.tap(arrow('declined'));
      await tester.pumpAndSettle();
      await open(tester, 'One.pdf');
      expect(
        find.byKey(const ValueKey('activity-chip-declined')),
        findsOneWidget,
      );
      expect(
        find.text('You declined this transfer. No files were saved.'),
        findsOneWidget,
      );
    });

    testWidgets('a sent file whose original is gone says Original '
        'unavailable and offers nothing that opens it', (tester) async {
      seed(history);
      history.onDisk.remove('/Users/me/Documents/Studio notes.docx');
      await pump(tester);
      await tester.tap(card('partial'));
      await tester.pumpAndSettle();
      expect(find.text('Original unavailable'), findsOneWidget);
      expect(find.text('View original'), findsNothing);
    });

    testWidgets('where the system can neither open nor show a file (an '
        'Android phone), the place is written and no button is dead', (
      tester,
    ) async {
      seed(history);
      app.fakeShell
        ..canOpen = false
        ..canReveal = false;
      await pump(tester);
      await tester.tap(card('copy'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('activity-place')), findsOneWidget);
      expect(find.text('Saved in'), findsOneWidget);
      expect(find.text('View file'), findsNothing);
      expect(find.text('Show in folder'), findsNothing);
    });

    testWidgets('a file that went while its record was read: the tap '
        'opens nothing and the record says it is gone', (tester) async {
      seed(history);
      await pump(tester);
      await tester.tap(card('copy'));
      await tester.pumpAndSettle();
      history.onDisk.remove('$inbox/Train tickets (2).pdf');
      await tester.tap(find.text('View file'));
      await tester.pumpAndSettle();
      expect(app.fakeShell.opened, isEmpty);
      expect(find.text('File no longer here'), findsOneWidget);
      expect(find.text('View file'), findsNothing);
    });

    testWidgets('a file the system could not open: it says so and where '
        'the file is', (tester) async {
      seed(history);
      app.fakeShell.opens = false;
      await pump(tester);
      await tester.tap(card('copy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View file'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('activity-cant-open')), findsOneWidget);
    });

    testWidgets('a folder the system could not show: it says so and where '
        'the file is', (tester) async {
      seed(history);
      app.fakeShell.reveals = false;
      await pump(tester);
      await tester.tap(card('copy'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('activity-reveal')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('activity-cant-open')), findsOneWidget);
      expect(find.byKey(const ValueKey('activity-place')), findsOneWidget);
    });

    testWidgets('a long name is shown whole, on as many lines as it needs', (
      tester,
    ) async {
      const long =
          'Quarterly planning notes for the whole team with every appendix '
          'and the final amendments of December (final) (2).docx';
      history.add(
        transfer(
          'long',
          sampleNow,
          direction: ActivityDirection.received,
          peers: [pad],
          names: [long],
          dir: inbox,
        ),
      );
      history.onDisk.add('$inbox/$long');
      await pump(tester, size: const Size(320, 900));
      await tester.tap(
        find.byKey(
          ValueKey('activity-op-${history.activity.page()!.ops.single.id}'),
        ),
      );
      await tester.pumpAndSettle();
      final name = find.byKey(const ValueKey('activity-name'));
      expect(tester.widget<Text>(name).maxLines, isNull);
      expect(tester.getSize(name).height, greaterThan(60));
      expect(tester.takeException(), isNull);
    });
  });

  group('thumbnails', () {
    testWidgets('a photo that is here has its picture in the list while '
        'the setting is on, and the sign of its kind when it is off; a '
        'photo that is gone and a document have the sign', (tester) async {
      seed(history);
      await pump(tester);
      Finder thumbOf(String name) {
        final row = find.ancestor(
          of: find.text(name),
          matching: find.byType(ActivityFileRow),
        );
        return find.descendant(
          of: row,
          matching: find.byKey(const ValueKey('activity-thumb')),
        );
      }

      expect(thumbOf('Lake Bled.jpg'), findsOneWidget);
      expect(thumbOf('Meadow.jpg'), findsNothing, reason: 'it is gone');
      expect(thumbOf('Itinerary.pdf'), findsNothing);
      app.current = app.current.copyWith(activityThumbnails: false);
      app.set();
      await tester.pumpAndSettle();
      expect(thumbOf('Lake Bled.jpg'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(ActivityFileRow),
          matching: find.byKey(const ValueKey('activity-sign')),
        ),
        findsNWidgets(5),
      );
    });

    testWidgets('a closed transfer shows what it held at a glance, under '
        'its words: the first five, a photo that is here as itself while '
        'the setting is on, and "+N" for the rest; an open one and a text '
        'show none', (tester) async {
      seed(history);
      await pump(tester);
      Finder strips() => find.byType(ActivityThumbStrip);
      expect(strips(), findsWidgets);
      // The first group of today is open: its files are listed, not
      // shown small as well.
      final opened = find.ancestor(
        of: find.text('Lake Bled.jpg'),
        matching: find.byType(ActivityFileRow),
      );
      expect(opened, findsOneWidget);
      for (final strip in tester.widgetList<ActivityThumbStrip>(strips())) {
        expect(strip.files, isNotEmpty);
        expect(strip.most, 5);
      }
      // Nothing in a strip is a button of its own.
      expect(
        find.descendant(of: strips(), matching: find.byType(InkWell)),
        findsNothing,
      );
      // A text has none.
      final texts = tester
          .widgetList<ActivityThumbStrip>(strips())
          .where((strip) => strip.files.isEmpty);
      expect(texts, isEmpty);
      // With the setting off no strip draws a file itself.
      app.current = app.current.copyWith(activityThumbnails: false);
      app.set();
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: strips(),
          matching: find.byKey(const ValueKey('activity-thumb')),
        ),
        findsNothing,
      );
    });
  });

  group('what runs now', () {
    testWidgets('a transfer under way stands above the results, also over '
        'an empty history, and opens the same job', (tester) async {
      send
        ..activeView = const SendView(
          targets: ['MacBook Pro'],
          files: [FileView(name: 'a.pdf', bytes: 1200000)],
          phase: SendPhase.underWay,
          devices: [
            DeviceView(
              name: 'MacBook Pro',
              stage: DeviceStage.underWay,
              step: SendStage.sending,
            ),
          ],
          id: 'one',
        )
        ..set(running: true);
      await pump(tester);
      expect(find.text('No activity yet'), findsOneWidget);
      final live = find.byKey(const ValueKey('activity-live'));
      expect(live, findsOneWidget);
      expect(
        tester.getBottomLeft(live).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.text('No activity yet')).dy),
      );
      expect(find.byType(HomePanel), findsOneWidget);
      for (final word in ['Pause', 'Resume', 'Waiting for Wi-Fi']) {
        expect(find.text(word), findsNothing);
      }
      await tester.tap(find.byType(HomePanel));
      await tester.pump();
      expect(send.calls, contains('showCurrent'));
    });

    testWidgets('nothing runs: no panel', (tester) async {
      seed(history);
      await pump(tester);
      expect(find.byKey(const ValueKey('activity-live')), findsNothing);
    });
  });

  group('a wide window', () {
    testWidgets('the list and what is read stand side by side: the list '
        'takes 41 % and the way back says Home; the first match is read '
        'without having been chosen', (tester) async {
      seed(history);
      await pump(tester, phone: false, size: wideSize);
      expect(
        tester.getSize(find.byKey(const ValueKey('activity-results'))).width,
        410,
      );
      expect(find.widgetWithText(BarButton, 'Home'), findsOneWidget);
      final handle = tester.ensureSemantics();
      expect(
        tester.getSemantics(find.byKey(const ValueKey('activity-back'))).label,
        'Back to home',
      );
      handle.dispose();
      final pane = find.byKey(const ValueKey('activity-pane'));
      expect(within(pane, 'Sent file'), findsOneWidget);
      expect(within(pane, 'Lake Bled.jpg'), findsOneWidget);
      expect(within(pane, '~/Pictures/Camera'), findsOneWidget);
      expect(
        tester
            .widget<ActivityFileRow>(
              find.byKey(ValueKey('activity-file-${_idOf(history, 'five')}-0')),
            )
            .current,
        isTrue,
      );
    });

    testWidgets('a file of the list is read beside it, no page opens; '
        'View all and a file of it are read there too, with a way back', (
      tester,
    ) async {
      seed(history);
      await pump(tester, phone: false, size: wideSize);
      final pane = find.byKey(const ValueKey('activity-pane'));
      await tester.tap(find.text('Itinerary.pdf'));
      await tester.pumpAndSettle();
      expect(find.byType(ActivityRecordPage), findsNothing);
      expect(within(pane, 'Itinerary.pdf'), findsOneWidget);
      await tester.tap(find.text('View all 5 files'));
      await tester.pumpAndSettle();
      expect(within(pane, 'Transfer details'), findsOneWidget);
      expect(within(pane, 'Meadow.jpg'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('activity-pane-back')));
      await tester.pumpAndSettle();
      expect(within(pane, 'Transfer details'), findsNothing);
      expect(within(pane, 'Sent file'), findsOneWidget);
    });

    testWidgets('a group that is opened shows its first file; a filter '
        'that leaves the chosen file out shows the first that is left; '
        'with no result nothing is read', (tester) async {
      seed(history);
      await pump(tester, phone: false, size: wideSize);
      final pane = find.byKey(const ValueKey('activity-pane'));
      await tester.tap(arrow('in'));
      await tester.pumpAndSettle();
      expect(within(pane, 'Amalfi coast.jpg'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('activity-search')),
        'itinerary',
      );
      await tester.pumpAndSettle();
      expect(within(pane, 'Itinerary.pdf'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('activity-search')),
        'nothing like this',
      );
      await tester.pumpAndSettle();
      expect(pane, findsNothing);
      expect(find.text('No matching transfers'), findsOneWidget);
    });

    testWidgets('a window that is made narrow and wide again keeps the '
        'search, the open groups and the record that was read', (tester) async {
      seed(history);
      await pump(tester, phone: false, size: wideSize);
      final pane = find.byKey(const ValueKey('activity-pane'));
      await tester.tap(arrow('in'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('City guide.pdf'));
      await tester.pumpAndSettle();
      expect(within(pane, 'City guide.pdf'), findsOneWidget);
      tester.view.physicalSize = const Size(480, 1700);
      await tester.pumpAndSettle();
      expect(pane, findsNothing);
      // The group is still open in the one column.
      expect(find.text('City guide.pdf'), findsOneWidget);
      expect(find.text('Amalfi coast.jpg'), findsOneWidget);
      tester.view.physicalSize = wideSize;
      await tester.pumpAndSettle();
      expect(within(pane, 'City guide.pdf'), findsWidgets);
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: pane,
                matching: find.byKey(const ValueKey('activity-name')),
              ),
            )
            .data,
        'City guide.pdf',
      );
    });

    testWidgets('a narrow window has one stack: a file opens its page', (
      tester,
    ) async {
      seed(history);
      await pump(tester, phone: false, size: const Size(480, 1700));
      expect(find.byKey(const ValueKey('activity-pane')), findsNothing);
      expect(find.byTooltip('Back to home'), findsOneWidget);
      await tester.tap(find.text('Itinerary.pdf'));
      await tester.pumpAndSettle();
      expect(find.byType(ActivityRecordPage), findsOneWidget);
    });
  });

  group('every language, look and size of letters', () {
    for (final language in ['en', 'ru', 'sr']) {
      for (final brightness in Brightness.values) {
        testWidgets('$language, ${brightness.name}: the list, the filter '
            'and a record hold at 320 wide with letters 1.5 times as '
            'large', (tester) async {
          app.current = app.current.copyWith(language: language);
          seed(history);
          await pump(
            tester,
            size: const Size(320, 6000),
            brightness: brightness,
            textScale: 1.5,
          );
          final s = stringsOf(Lang.values.byName(language));
          expect(find.text(s.activity), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.byTooltip(s.filterActivity));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.pageBack();
          await tester.pumpAndSettle();
          await tester.tap(card('partial'));
          await tester.pumpAndSettle();
          expect(find.text(s.fileDetails), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }

    test('the words of the design, and their translations to start from', () {
      expect(en.activity, 'Activity');
      expect(ru.activity, 'История передач');
      expect(sr.activity, 'Istorija prenosa');
      expect(
        ru.activityOutcome(ActivityOutcome.alreadyThere),
        'Уже есть на устройстве',
      );
      expect(
        sr.activityOutcome(ActivityOutcome.alreadyThere),
        'Već postoji na uređaju',
      );
      expect(ru.transfers(1), '1 передача');
      expect(ru.transfers(3), '3 передачи');
      expect(ru.transfers(5), '5 передач');
      expect(sr.transfers(2), '2 prenosa');
      expect(
        en.activityDate(DateTime.utc(2025, 11, 2), year: true),
        '2 November 2025',
      );
      expect(
        ru.activityDate(DateTime.utc(2025, 11, 2), year: true),
        '2 ноября 2025 г.',
      );
      expect(
        sr.activityDate(DateTime.utc(2026, 12, 13), year: false),
        '13. decembar',
      );
      expect(en.timeOfDay(DateTime(2026, 12, 15, 9, 5)), '09:05');
      for (final s in [en, ru, sr]) {
        for (final why in ActivityWhy.values) {
          expect(s.activityWhy(why), isNotEmpty);
        }
        for (final category in ActivityCategory.values) {
          expect(s.activityCategory(category), isNotEmpty);
        }
      }
    });
  });
}

/// Which transfer of the sample history a test means.
final _keys = <String, bool Function(ActivityOp op)>{
  'five': (op) => op.fileCount == 5,
  'ten': (op) => op.fileCount == 10,
  'in': (op) =>
      op.direction == ActivityDirection.received &&
      op.fileCount == 2 &&
      op.result == ActivityResult.done,
  'partial': (op) => op.result == ActivityResult.partial,
  'declined': (op) => op.result == ActivityResult.declined,
  'road': (op) => op.folder == 'Road trip',
  'text': (op) => op.kind == ActivityKind.text,
  'copy': (op) =>
      op.direction == ActivityDirection.received &&
      op.fileCount == 1 &&
      op.kind == ActivityKind.files,
};

int _idOf(History history, String key) =>
    history.activity.page(limit: 500)!.ops.firstWhere(_keys[key]!).id;
