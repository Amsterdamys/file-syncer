import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/arrival_page.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/transfer_detail.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'transfer_samples.dart';

// The page that follows a transfer of many files (the design's "batch"):
// the files that move now stay in sight, and the others are one list
// that scrolls under them.

SendView sending(List<FileView> files) =>
    sendOf([sendingTo('MacBook Pro', files), next('iPad', batch())]);

int _all(List<FileView> files) => files.fold(0, (sum, f) => sum + f.bytes);

Arrival arriving(List<FileView> files, {bool over = false, bool ok = false}) =>
    Arrival(
      id: 'arrival-1',
      from: 'iPad',
      count: files.length,
      bytes: _all(files),
      files: files,
      over: over,
      ok: ok,
      saved: files.where((f) => f.stage == FileStage.done).length,
      canShowSaved: over,
    );

/// A device that the try ended for with [files] as they are.
DeviceView endedWith(String name, List<FileView> files) =>
    ended(name, SendEnd.connectionLost, files);

void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakeSend send;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
  });
  tearDown(() => send.dispose());

  Finder within(Type detail, Finder what) =>
      find.descendant(of: find.byType(detail), matching: what);

  /// The list of one direction that scrolls.
  ScrollableState queue(WidgetTester tester, [Type detail = SendDetail]) =>
      tester.state<ScrollableState>(
        find.descendant(
          of: within(detail, find.byKey(const ValueKey('queue-list'))),
          matching: find.byType(Scrollable),
        ),
      );

  /// The page of one direction, which stays where it is.
  ScrollableState page(WidgetTester tester, [Type detail = SendDetail]) =>
      tester.state<ScrollableState>(
        find
            .descendant(
              of: within(detail, find.byKey(const ValueKey('detail-scroll'))),
              matching: find.byType(Scrollable),
            )
            .first,
      );

  /// The names of the rows of the list that are in sight, from the top.
  List<String> listed(WidgetTester tester, [Type detail = SendDetail]) {
    final rows = <(double, String)>[];
    final list = within(detail, find.byKey(const ValueKey('queue-list')));
    for (final element
        in find
            .descendant(of: list, matching: find.byType(FileLine))
            .evaluate()) {
      final line = element.widget as FileLine;
      rows.add((tester.getTopLeft(find.byWidget(line)).dy, line.view.name));
    }
    rows.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final (_, name) in rows) name];
  }

  /// The names of the files that move, in their own place over the list.
  List<String> moving(WidgetTester tester, [Type detail = SendDetail]) => [
    for (final element
        in find
            .descendant(
              of: within(detail, find.byKey(const ValueKey('active-files'))),
              matching: find.byType(FileLine),
            )
            .evaluate())
      (element.widget as FileLine).view.name,
  ];

  Future<void> toEnd(WidgetTester tester, ScrollableState list) async {
    // How long a list is, is only known where it ends.
    for (var i = 0; i < 5; i++) {
      list.position.jumpTo(list.position.maxScrollExtent);
      await tester.pumpAndSettle();
    }
  }

  /// Where what does not scroll stands.
  Map<String, Rect> fixedOfSend(WidgetTester tester) => {
    'title': tester.getRect(find.byKey(const ValueKey('detail-title'))),
    'tile': tester.getRect(find.byKey(const ValueKey('tile-MacBook Pro'))),
    'hero': tester.getRect(find.byKey(const ValueKey('hero'))),
    'active': tester.getRect(find.byKey(const ValueKey('active-files'))),
    'head': tester.getRect(find.byKey(const ValueKey('queue-head'))),
    'list': tester.getRect(find.byKey(const ValueKey('queue-list'))),
    'stop': tester.getRect(find.byKey(const ValueKey('send-stop'))),
    'hide': tester.getRect(find.byKey(const ValueKey('send-hide'))),
  };

  group('a send of eighteen files', () {
    for (final (desktop, size) in [
      (false, phoneSize),
      (true, standardSize),
      (true, wideSize),
    ]) {
      testWidgets('on ${size.width.toInt()} x ${size.height.toInt()} the '
          'three files that move stand under the panel, and the others '
          'are one list under them that scrolls alone: what waits first, '
          'as it was picked, then what is there', (tester) async {
        await pumpHost(
          tester,
          app,
          send,
          desktop: desktop,
          size: size,
          wordFont: true,
        );
        send.show(sending(midway()));
        await rest(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Sending now · 3'), findsOneWidget);
        expect(moving(tester), ['Beach.jpg', 'Sunset.mov', 'City.jpg']);
        expect(find.text('Up next · 8'), findsOneWidget);
        expect(find.text('Sent · 7'), findsOneWidget);
        expect(find.text('Show all'), findsNothing);
        expect(listed(tester).take(2), ['Route.pdf', 'Day two.mov']);
        // No file is in both places.
        expect(listed(tester), isNot(contains('Beach.jpg')));

        // The rows end where those that move end; the bar's own room is
        // in the margin of the page.
        final row = tester.getRect(
          find
              .descendant(
                of: find.byKey(const ValueKey('queue-list')),
                matching: find.byType(FileLine),
              )
              .first,
        );
        final active = tester.getRect(
          find.byKey(const ValueKey('active-files')),
        );
        expect((row.left, row.right), (active.left, active.right));
        final whole = tester.getRect(find.byKey(const ValueKey('queue-list')));
        expect(whole.right, greaterThanOrEqualTo(row.right + 9));
        expect(whole.right, lessThanOrEqualTo(size.width));

        final before = fixedOfSend(tester);
        for (final rect in before.values) {
          expect(rect.top, greaterThanOrEqualTo(0));
          expect(rect.bottom, lessThanOrEqualTo(size.height));
        }
        expect(before['list']!.bottom, lessThanOrEqualTo(before['stop']!.top));
        expect(before['list']!.height, greaterThanOrEqualTo(80));
        expect(page(tester).position.maxScrollExtent, 0);
        final list = queue(tester);
        expect(list.position.maxScrollExtent, greaterThan(0));

        await tester.drag(
          find.byKey(const ValueKey('queue-list')),
          const Offset(0, -120),
        );
        await tester.pumpAndSettle();
        expect(list.position.pixels, greaterThan(0));
        expect(fixedOfSend(tester), before);
        expect(moving(tester), ['Beach.jpg', 'Sunset.mov', 'City.jpg']);

        // At its end: what is there, in the order it was picked.
        await toEnd(tester, list);
        expect(listed(tester).last, 'Ferry.mov');
        final shown = listed(tester);
        expect(shown.sublist(shown.length - 2), ['Marina.jpg', 'Ferry.mov']);
        expect(fixedOfSend(tester), before);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('all of them, each once: three that move, then eight that '
        'wait and seven that are there', (tester) async {
      await pumpHost(tester, app, send, size: const Size(396, 3000));
      send.show(sending(midway()));
      await rest(tester);
      expect(moving(tester), ['Beach.jpg', 'Sunset.mov', 'City.jpg']);
      expect(listed(tester), [
        for (var i = 10; i < 18; i++) batchFiles[i].$1,
        for (var i = 0; i < 7; i++) batchFiles[i].$1,
      ]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a file that is there moves under what waits, and the next '
        'one moves up among those that move, at once', (tester) async {
      await pumpHost(tester, app, send, size: const Size(396, 3000));
      send.show(sending(midway()));
      await rest(tester);
      send.show(sending(oneMore()));
      await tester.pump();
      expect(find.text('Sending now · 3'), findsOneWidget);
      expect(moving(tester), ['Sunset.mov', 'City.jpg', 'Route.pdf']);
      expect(find.text('Up next · 7'), findsOneWidget);
      expect(find.text('Sent · 8'), findsOneWidget);
      expect(listed(tester), [
        for (var i = 11; i < 18; i++) batchFiles[i].$1,
        for (var i = 0; i < 8; i++) batchFiles[i].$1,
      ]);
    });

    testWidgets('"Sent" goes to the files that are there, "Up next" back to '
        'the front; the arrows say where there is something to go to', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpHost(tester, app, send, wordFont: true);
      send.show(sending(midway()));
      await rest(tester);
      final list = queue(tester);
      final toSent = find.byKey(const ValueKey('queue-jump-done'));
      final toNext = find.byKey(const ValueKey('queue-jump-pending'));
      expect(
        tester.getSemantics(toSent),
        isSemantics(
          label: 'Go to Sent · 7',
          isButton: true,
          hasTapAction: true,
        ),
      );
      // At the front there is nothing to go back to.
      expect(
        find.descendant(of: toNext, matching: find.byType(SymbolIcon)),
        findsNothing,
      );
      expect(
        find.descendant(of: toSent, matching: find.byType(SymbolIcon)),
        findsOneWidget,
      );
      await tester.tap(toSent);
      await tester.pumpAndSettle();
      expect(list.position.pixels, greaterThan(0));
      // The first file that is there stands at the top of the list.
      final top = tester.getRect(find.byKey(const ValueKey('queue-list'))).top;
      expect(
        tester.getRect(find.byKey(const ValueKey('file-0'))).top,
        closeTo(top, 8),
      );
      expect(listed(tester).first, 'Itinerary.pdf');
      expect(
        find.descendant(of: toNext, matching: find.byType(SymbolIcon)),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(toNext),
        isSemantics(
          label: 'Go to Up next · 8',
          isButton: true,
          hasTapAction: true,
        ),
      );
      await tester.tap(toNext);
      await tester.pumpAndSettle();
      expect(list.position.pixels, 0);
      expect(listed(tester).first, 'Route.pdf');
      handle.dispose();
    });

    testWidgets('on a phone a heading that jumps takes a finger 48 high', (
      tester,
    ) async {
      await pumpHost(tester, app, send, wordFont: true);
      send.show(sending(midway()));
      await rest(tester);
      final list = queue(tester);
      final jump = tester.getRect(
        find.byKey(const ValueKey('queue-jump-done')),
      );
      final under = tester
          .getRect(find.byKey(const ValueKey('queue-list')))
          .top;
      for (final y in [under - 47.5, under - 0.5]) {
        list.position.jumpTo(0);
        await tester.pump();
        await tester.tapAt(Offset(jump.center.dx, y));
        await tester.pumpAndSettle();
        expect(list.position.pixels, greaterThan(0), reason: '$y');
      }
    });

    testWidgets('while the list is read further down, a file that gets '
        'there does not move what is read; at the front the list follows '
        'what comes next', (tester) async {
      await pumpHost(tester, app, send, wordFont: true);
      send.show(sending(midway()));
      await rest(tester);
      final list = queue(tester);
      await tester.tap(find.byKey(const ValueKey('queue-jump-done')));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const ValueKey('queue-list')),
        const Offset(0, -57),
      );
      await tester.pumpAndSettle();
      final read = find.byKey(const ValueKey('file-3'));
      final at = tester.getRect(read);
      final before = fixedOfSend(tester);
      final first = listed(tester).first;
      send.show(sending(oneMore()));
      await tester.pump();
      await tester.pump();
      expect(tester.getRect(read).top, closeTo(at.top, 0.5));
      expect(listed(tester).first, first);
      final after = fixedOfSend(tester);
      for (final part in ['title', 'tile', 'hero', 'list', 'stop', 'hide']) {
        expect(after[part], before[part], reason: part);
      }
      // Again, and again it holds.
      send.show(sending(batch(done: upTo(9), going: {9, 10, 11})));
      await tester.pump();
      await tester.pump();
      expect(tester.getRect(read).top, closeTo(at.top, 0.5));

      // At the front: the list shows what is next now.
      await tester.tap(find.byKey(const ValueKey('queue-jump-pending')));
      await tester.pumpAndSettle();
      expect(list.position.pixels, 0);
      send.show(sending(batch(done: upTo(10), going: {10, 11, 12})));
      await tester.pump();
      await tester.pump();
      expect(list.position.pixels, 0);
      expect(listed(tester).first, 'Sailing.mov');
    });

    testWidgets('another device\'s tile shows that device\'s files from '
        'their start, and changes nothing about the send', (tester) async {
      await pumpHost(tester, app, send, wordFont: true);
      send.show(sending(midway()));
      await rest(tester);
      final list = queue(tester);
      await tester.tap(find.byKey(const ValueKey('queue-jump-done')));
      await tester.pumpAndSettle();
      expect(list.position.pixels, greaterThan(0));
      await tester.tap(find.byKey(const ValueKey('tile-iPad')));
      await tester.pumpAndSettle();
      expect(find.text('To iPad'), findsOneWidget);
      expect(find.byKey(const ValueKey('active-files')), findsNothing);
      expect(find.text('Up next · 18'), findsOneWidget);
      expect(queue(tester).position.pixels, 0);
      expect(listed(tester).first, 'Itinerary.pdf');
      expect(send.calls, isEmpty);
      // And back: from the front again.
      await tester.tap(find.byKey(const ValueKey('tile-MacBook Pro')));
      await tester.pumpAndSettle();
      expect(queue(tester).position.pixels, 0);
      expect(moving(tester), ['Beach.jpg', 'Sunset.mov', 'City.jpg']);
    });

    testWidgets('when the send goes on to the next device by itself, that '
        'device\'s files are shown from their start', (tester) async {
      await pumpHost(tester, app, send, wordFont: true);
      send.show(sending(midway()));
      await rest(tester);
      await tester.tap(find.byKey(const ValueKey('queue-jump-done')));
      await tester.pumpAndSettle();
      expect(queue(tester).position.pixels, greaterThan(0));
      final there = batch(done: upTo(18));
      send.show(
        sendOf([
          delivered('MacBook Pro', there),
          sendingTo('iPad', batch(going: {0, 1, 2})),
        ], files: there),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('To iPad'), findsOneWidget);
      expect(queue(tester).position.pixels, 0);
      expect(listed(tester).first, 'Coast.jpg');
    });

    testWidgets('two thousand files: a row is made when it comes into '
        'view', (tester) async {
      await pumpHost(tester, app, send, wordFont: true);
      send.show(sending(midway(count: 2000)));
      await rest(tester);
      expect(find.text('Up next · 1990'), findsOneWidget);
      expect(
        tester.widgetList(find.byType(FileLine, skipOffstage: false)).length,
        lessThan(40),
      );
      await toEnd(tester, queue(tester));
      expect(listed(tester).last, 'Ferry.mov');
      expect(tester.takeException(), isNull);
    });

    testWidgets('with less motion asked for, the list is at once where '
        '"Sent" leads; else it moves there', (tester) async {
      await pumpHost(tester, app, send, lessMotion: true, wordFont: true);
      send.show(sending(midway()));
      await rest(tester);
      await tester.tap(find.byKey(const ValueKey('queue-jump-done')));
      await tester.pump();
      await tester.pump();
      final there = queue(tester).position.pixels;
      expect(there, greaterThan(0));
      await tester.pumpAndSettle();
      expect(queue(tester).position.pixels, there);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('else the list moves there in a moment', (tester) async {
      await pumpHost(tester, app, send, wordFont: true);
      send.show(sending(midway()));
      await rest(tester);
      await tester.tap(find.byKey(const ValueKey('queue-jump-done')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      final onTheWay = queue(tester).position.pixels;
      await tester.pumpAndSettle();
      expect(queue(tester).position.pixels, greaterThan(onTheWay));
    });
  });

  group('how it ended', () {
    testWidgets('delivered: nothing moves, and the files are one list '
        'under "Sent"', (tester) async {
      await pumpHost(tester, app, send, wordFont: true);
      final files = batch(done: upTo(18));
      send.show(sendOf([delivered('MacBook Pro', files)], files: files));
      await rest(tester);
      expect(find.byKey(const ValueKey('active-files')), findsNothing);
      expect(find.text('Sent · 18'), findsOneWidget);
      expect(find.byKey(const ValueKey('queue-jump-done')), findsNothing);
      expect(listed(tester).first, 'Itinerary.pdf');
      expect(page(tester).position.maxScrollExtent, 0);
      expect(queue(tester).position.maxScrollExtent, greaterThan(0));
      expect(find.byKey(const ValueKey('send-done')).hitTestable(), findsOne);
      expect(tester.takeException(), isNull);
    });

    testWidgets('incomplete: what did not get there stands over what did, '
        'each with Resend, and "Sent" leads to the rest', (tester) async {
      await pumpHost(tester, app, send, wordFont: true);
      final files = batch(done: upTo(13), failed: {13, 14});
      send.show(sendOf([endedWith('MacBook Pro', files)], files: files));
      await rest(tester);
      expect(find.text('Delivery incomplete'), findsOneWidget);
      expect(find.byKey(const ValueKey('active-files')), findsNothing);
      expect(find.text('Not sent · 5'), findsOneWidget);
      expect(find.text('Sent · 13'), findsOneWidget);
      expect(find.textContaining('Up next'), findsNothing);
      expect(listed(tester).take(5), [
        'Sailing.mov',
        'Dunes.jpg',
        'Lookout.jpg',
        'Hike.mov',
        'Trail.jpg',
      ]);
      expect(find.byKey(const ValueKey('file-action-13')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('queue-jump-done')));
      await tester.pumpAndSettle();
      expect(listed(tester).first, 'Itinerary.pdf');
      await tester.tap(find.byKey(const ValueKey('queue-jump-failed')));
      await tester.pumpAndSettle();
      expect(queue(tester).position.pixels, 0);
      for (final key in ['send-done', 'send-resend-all']) {
        expect(find.byKey(ValueKey(key)).hitTestable(), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('stopped while files moved: what moved is not sent, over '
        'what is there', (tester) async {
      await pumpHost(tester, app, send, wordFont: true);
      final files = batch(done: upTo(7), going: {7, 8, 9});
      send.show(
        sendOf([ended('MacBook Pro', SendEnd.cancelled, files)], files: files),
      );
      await rest(tester);
      expect(find.text('Sending stopped'), findsOneWidget);
      expect(find.byKey(const ValueKey('active-files')), findsNothing);
      expect(find.text('Not sent · 11'), findsOneWidget);
      expect(find.text('Sent · 7'), findsOneWidget);
      expect(listed(tester).first, 'Beach.jpg');
    });
  });

  group('an arrival of eighteen files', () {
    Map<String, Rect> fixed(WidgetTester tester) => {
      'title': tester.getRect(find.byKey(const ValueKey('detail-title'))),
      'hero': tester.getRect(find.byKey(const ValueKey('hero'))),
      'active': tester.getRect(find.byKey(const ValueKey('active-files'))),
      'head': tester.getRect(find.byKey(const ValueKey('queue-head'))),
      'list': tester.getRect(find.byKey(const ValueKey('queue-list'))),
      'stop': tester.getRect(find.byKey(const ValueKey('arrival-stop'))),
      'hide': tester.getRect(find.byKey(const ValueKey('arrival-hide'))),
    };

    for (final (desktop, size) in [
      (false, phoneSize),
      (true, standardSize),
      (true, wideSize),
    ]) {
      testWidgets('on ${size.width.toInt()} x ${size.height.toInt()} the '
          'files that come in now stay in sight over one list: what is '
          'next, then what is saved', (tester) async {
        await pumpHost(
          tester,
          app,
          send,
          desktop: desktop,
          size: size,
          wordFont: true,
        );
        app.arriving = receivingProgress;
        app.show(arriving(midway()));
        await rest(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Receiving now · 3'), findsOneWidget);
        expect(moving(tester, ArrivalDetail), [
          'Beach.jpg',
          'Sunset.mov',
          'City.jpg',
        ]);
        expect(find.text('Up next · 8'), findsOneWidget);
        expect(find.text('Saved · 7'), findsOneWidget);
        final before = fixed(tester);
        expect(page(tester, ArrivalDetail).position.maxScrollExtent, 0);
        final list = queue(tester, ArrivalDetail);
        await tester.tap(find.byKey(const ValueKey('queue-jump-done')));
        await tester.pumpAndSettle();
        expect(list.position.pixels, greaterThan(0));
        expect(listed(tester, ArrivalDetail).first, 'Itinerary.pdf');
        expect(fixed(tester), before);
        // One more is saved: what is read stays.
        final read = find.byKey(const ValueKey('file-2'));
        final at = tester.getRect(read).top;
        app.show(arriving(oneMore()));
        await tester.pump();
        await tester.pump();
        expect(tester.getRect(read).top, closeTo(at, 0.5));
        expect(find.text('Saved · 8'), findsOneWidget);
        expect(moving(tester, ArrivalDetail), [
          'Sunset.mov',
          'City.jpg',
          'Route.pdf',
        ]);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('all saved: one list under "Saved"; cut off: what was not '
        'received over what is saved', (tester) async {
      await pumpHost(tester, app, send, wordFont: true);
      app.show(arriving(batch(done: upTo(18)), over: true, ok: true));
      await rest(tester);
      expect(find.byKey(const ValueKey('active-files')), findsNothing);
      expect(find.text('Saved · 18'), findsOneWidget);
      expect(listed(tester, ArrivalDetail).first, 'Itinerary.pdf');
      expect(
        find.byKey(const ValueKey('arrival-done')).hitTestable(),
        findsOneWidget,
      );
      app.show(arriving(batch(done: upTo(7), going: {7, 8}), over: true));
      await rest(tester);
      expect(find.byKey(const ValueKey('active-files')), findsNothing);
      expect(find.text('Not received · 11'), findsOneWidget);
      expect(find.text('Saved · 7'), findsOneWidget);
      expect(listed(tester, ArrivalDetail).first, 'Beach.jpg');
      expect(tester.takeException(), isNull);
    });
  });

  group('both directions', () {
    Future<void> both(WidgetTester tester) async {
      send.show(sending(midway()));
      await rest(tester);
      app.arriving = receivingProgress;
      app.show(arriving(midway()));
      await rest(tester);
    }

    testWidgets('side by side each has its own list: one that is scrolled '
        'leaves the other where it is', (tester) async {
      await pumpHost(
        tester,
        app,
        send,
        desktop: true,
        size: wideSize,
        wordFont: true,
      );
      await both(tester);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('queue-list')), findsNWidgets(2));
      expect(moving(tester, SendDetail), hasLength(3));
      expect(moving(tester, ArrivalDetail), hasLength(3));
      await tester.tap(
        within(ArrivalDetail, find.byKey(const ValueKey('queue-jump-done'))),
      );
      await tester.pumpAndSettle();
      expect(queue(tester, ArrivalDetail).position.pixels, greaterThan(0));
      expect(queue(tester, SendDetail).position.pixels, 0);
      expect(listed(tester, SendDetail).first, 'Route.pdf');
      expect(listed(tester, ArrivalDetail).first, 'Itinerary.pdf');
      // A file gets there on the sending side: the other side holds.
      final at = queue(tester, ArrivalDetail).position.pixels;
      send.show(sending(oneMore()));
      await tester.pump();
      await tester.pump();
      expect(queue(tester, ArrivalDetail).position.pixels, at);
      expect(listed(tester, SendDetail).first, 'Day two.mov');
    });

    for (final (desktop, size) in [(false, phoneSize), (true, compactSize)]) {
      testWidgets('under the two tabs on ${size.width.toInt()} x '
          '${size.height.toInt()} each direction keeps its own list where '
          'it was read', (tester) async {
        await pumpHost(
          tester,
          app,
          send,
          desktop: desktop,
          size: size,
          wordFont: true,
        );
        await both(tester);
        expect(tester.takeException(), isNull);
        // The arrival is in front. In the small window its page may
        // scroll as a whole: the headings of the list are brought in.
        await tester.ensureVisible(
          within(ArrivalDetail, find.byKey(const ValueKey('queue-jump-done'))),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          within(ArrivalDetail, find.byKey(const ValueKey('queue-jump-done'))),
        );
        await tester.pumpAndSettle();
        final at = queue(tester, ArrivalDetail).position.pixels;
        expect(at, greaterThan(0));
        await tester.tap(find.byKey(const ValueKey('tab-out')));
        await tester.pumpAndSettle();
        expect(queue(tester, SendDetail).position.pixels, 0);
        expect(listed(tester, SendDetail).first, 'Route.pdf');
        await tester.tap(find.byKey(const ValueKey('tab-incoming')));
        await tester.pumpAndSettle();
        expect(queue(tester, ArrivalDetail).position.pixels, at);
        expect(listed(tester, ArrivalDetail).first, 'Itinerary.pdf');
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('little room', () {
    testWidgets('where the three files that move would leave the list too '
        'little, only the first of them is shown, with how many more', (
      tester,
    ) async {
      await pumpHost(
        tester,
        app,
        send,
        size: const Size(396, 600),
        wordFont: true,
      );
      send.show(sending(midway()));
      await rest(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Sending now · 3'), findsOneWidget);
      expect(moving(tester), ['Beach.jpg']);
      expect(find.byKey(const ValueKey('active-more')), findsOneWidget);
      expect(find.text('and 2 more'), findsOneWidget);
      // The others are not in the list either: they move.
      expect(listed(tester).first, 'Route.pdf');
      expect(find.byKey(const ValueKey('send-stop')).hitTestable(), findsOne);
    });

    testWidgets('a tall phone shows all three', (tester) async {
      await pumpHost(tester, app, send, wordFont: true);
      send.show(sending(midway()));
      await rest(tester);
      expect(moving(tester), hasLength(3));
      expect(find.byKey(const ValueKey('active-more')), findsNothing);
    });

    for (final (desktop, size, scale) in [
      (false, const Size(396, 380), 1.0),
      (false, const Size(320, 568), 2.0),
      (true, const Size(420, 300), 1.0),
    ]) {
      testWidgets('with still less (${size.width.toInt()} x '
          '${size.height.toInt()} at x$scale) the whole page scrolls, the '
          'list keeps a little room, and Stop and Hide stay', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpHost(
          tester,
          app,
          send,
          desktop: desktop,
          size: size,
          wordFont: true,
        );
        send.show(sending(midway()));
        await rest(tester);
        expect(tester.takeException(), isNull);
        expect(page(tester).position.maxScrollExtent, greaterThan(0));
        expect(moving(tester), ['Beach.jpg']);
        final list = tester.getSize(
          find.byKey(const ValueKey('queue-list'), skipOffstage: false),
        );
        // A row at the least, and never more than the page shows.
        expect(list.height, greaterThanOrEqualTo(40));
        expect(
          list.height,
          lessThanOrEqualTo(page(tester).position.viewportDimension),
        );
        for (final key in ['send-stop', 'send-hide']) {
          expect(find.byKey(ValueKey(key)).hitTestable(), findsOneWidget);
          expect(
            tester.getRect(find.byKey(ValueKey(key))).bottom,
            lessThanOrEqualTo(size.height),
          );
        }
        page(tester).position.jumpTo(page(tester).position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('queue-list')).hitTestable(),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('it holds', () {
    for (final (code, s) in [('en', en), ('ru', ru), ('sr', sr)]) {
      for (final (desktop, size, scale, theme) in [
        (false, phoneSize, 1.0, Brightness.light),
        (false, phoneSize, 2.0, Brightness.dark),
        (false, const Size(320, 568), 1.0, Brightness.dark),
        (false, const Size(320, 568), 2.0, Brightness.light),
        (true, compactSize, 1.0, Brightness.light),
        (true, compactSize, 2.0, Brightness.dark),
        (true, standardSize, 1.0, Brightness.dark),
        (true, standardSize, 2.0, Brightness.light),
        (true, wideSize, 1.0, Brightness.light),
        (true, wideSize, 2.0, Brightness.dark),
      ]) {
        testWidgets('in "$code" at x$scale on ${size.width.toInt()} x '
            '${size.height.toInt()} (${theme.name}): a send and an arrival '
            'of eighteen files, under way and over', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          app.current = app.current.copyWith(language: code);
          await pumpHost(
            tester,
            app,
            send,
            desktop: desktop,
            size: size,
            brightness: theme,
          );
          Future<void> check(String what, List<String> buttons) async {
            expect(tester.takeException(), isNull, reason: '$what $code');
            fit.wordsWhole(
              tester,
              '$what $code',
              names: [for (final (name, _) in batchFiles) name],
            );
            for (final key in buttons) {
              final button = find.byKey(ValueKey(key));
              expect(button.hitTestable(), findsOneWidget, reason: key);
              expect(
                tester.getRect(button).bottom,
                lessThanOrEqualTo(size.height),
                reason: key,
              );
            }
            for (final group in ['pending', 'failed', 'done']) {
              final jump = find.byKey(ValueKey('queue-jump-$group'));
              if (jump.evaluate().isEmpty) continue;
              await fit.reachable(tester, jump, size, '$what: to $group');
              await tester.tap(jump);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull, reason: '$what $group');
            }
          }

          send.show(sending(midway()));
          await rest(tester);
          expect(
            find.text(s.upNextCount(8), skipOffstage: false),
            findsOneWidget,
          );
          await check('sending', ['send-stop', 'send-hide']);

          final failed = batch(done: upTo(13), failed: {13, 14});
          send.show(
            sendOf([
              endedWith('MacBook Pro', failed),
              delivered('iPad', batch(done: upTo(18))),
            ], files: failed),
          );
          await rest(tester);
          await check('incomplete', ['send-done', 'send-resend-all']);
          send.show(null);
          await rest(tester);

          app.arriving = receivingProgress;
          app.show(arriving(midway()));
          await rest(tester);
          await check('receiving', ['arrival-stop', 'arrival-hide']);
          app.show(arriving(batch(done: upTo(18)), over: true, ok: true));
          await rest(tester);
          await check('saved', ['arrival-done']);
        });
      }
    }
  });
}
