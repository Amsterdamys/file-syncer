import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/arrival_page.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/transfer_detail.dart';
import 'package:screensync/src/transfers_page.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'transfer_samples.dart';

// A send and an arrival on one page: two tabs on a phone and in a small
// window, side by side in a roomier one.
void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakeSend send;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
  });
  tearDown(() => send.dispose());

  Future<void> pump(WidgetTester tester, {bool desktop = false, Size? size}) =>
      pumpHost(tester, app, send, desktop: desktop, size: size);

  /// A send and then an arrival, both shown.
  Future<void> both(
    WidgetTester tester, {
    SendView? sending,
    Arrival? arriving,
  }) async {
    send.show(sending ?? parallel(first: 'Pixel 8'));
    await rest(tester);
    app.arriving = receivingProgress;
    app.show(arriving ?? receivingScene());
    await rest(tester);
  }

  Future<void> resize(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }

  bool chosen(WidgetTester tester, String key) => tester
      .getSemantics(find.byKey(ValueKey(key)))
      .flagsCollection
      .isSelected
      .toBoolOrNull()!;

  /// The list of the files of one direction that do not move.
  ScrollableState listOf(WidgetTester tester, Type detail) =>
      tester.state<ScrollableState>(
        find.descendant(
          of: find.descendant(
            of: find.byType(detail, skipOffstage: false),
            matching: find.byKey(
              const ValueKey('queue-list'),
              skipOffstage: false,
            ),
            skipOffstage: false,
          ),
          matching: find.byType(Scrollable, skipOffstage: false),
          skipOffstage: false,
        ),
      );

  group('on a phone', () {
    testWidgets('two tabs at the top say what each direction does; the one '
        'that came last is in front', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      await both(tester, sending: parallel());
      expect(find.byType(TransfersPage), findsOneWidget);
      expect(find.text('Sending · MacBook Pro'), findsOneWidget);
      expect(find.text('Receiving · iPad'), findsOneWidget);
      expect(chosen(tester, 'tab-incoming'), isTrue);
      expect(chosen(tester, 'tab-out'), isFalse);
      expect(find.text('From iPad'), findsOneWidget);
      expect(find.text('To MacBook Pro'), findsNothing);
      expect(find.text('Stop receiving'), findsOneWidget);
      expect(find.text('Stop sending'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('tab-out')));
      await tester.pumpAndSettle();
      expect(chosen(tester, 'tab-out'), isTrue);
      expect(find.text('To MacBook Pro'), findsOneWidget);
      expect(find.text('From iPad'), findsNothing);
      expect(find.text('Stop sending'), findsOneWidget);
      expect(find.text('Stop receiving'), findsNothing);
      handle.dispose();
    });

    testWidgets('one direction alone has no tabs', (tester) async {
      await pump(tester);
      send.show(parallel());
      await rest(tester);
      expect(find.byKey(const ValueKey('tab-out')), findsNothing);
      send.show(null);
      app.show(receivingScene());
      await rest(tester);
      expect(find.byKey(const ValueKey('tab-incoming')), findsNothing);
      expect(find.text('From iPad'), findsOneWidget);
    });

    testWidgets('Hide puts away the direction in front and leaves the '
        'other; Back does the same', (tester) async {
      await pump(tester);
      await both(tester);
      await tester.tap(find.byKey(const ValueKey('arrival-hide')));
      await tester.pump();
      expect(app.calls, ['closeArrival']);
      expect(send.calls, isEmpty);
      // The app takes the arrival off the page: the send has it alone.
      app.show(null);
      await rest(tester);
      expect(find.byType(TransfersPage), findsOneWidget);
      expect(find.byKey(const ValueKey('tab-out')), findsNothing);
      expect(find.text('To Pixel 8'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(send.calls, ['closeShown']);
      send.show(null);
      await rest(tester);
      expect(find.byType(TransfersPage), findsNothing);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('each Stop asks about its own direction, and stops that '
        'alone', (tester) async {
      await pump(tester);
      await both(tester);
      await tester.tap(find.byKey(const ValueKey('arrival-stop')));
      await tester.pumpAndSettle();
      expect(find.text('Stop receiving?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('stop-confirm')));
      await tester.pumpAndSettle();
      expect(app.calls, ['cancelReceiving']);
      expect(send.calls, isEmpty);

      await tester.tap(find.byKey(const ValueKey('tab-out')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('send-stop')));
      await tester.pumpAndSettle();
      expect(find.text('Stop sending?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('stop-confirm')));
      await tester.pumpAndSettle();
      expect(send.calls, ['stopShown']);
      expect(app.calls, ['cancelReceiving']);
    });

    testWidgets('what the tab that is not in front looks at is kept', (
      tester,
    ) async {
      await pump(tester);
      send.show(approvalScene());
      await rest(tester);
      await tester.tap(find.byKey(const ValueKey('tile-iPad')));
      await tester.pumpAndSettle();
      expect(find.byType(FileLine), findsNWidgets(5));
      // An arrival comes and takes the front.
      app.arriving = receivingProgress;
      app.show(receivingScene());
      await rest(tester);
      expect(find.text('From iPad'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tab-out')));
      await tester.pumpAndSettle();
      expect(find.text('To iPad'), findsOneWidget);
      expect(find.text('Follow current transfer'), findsOneWidget);
      // And it goes: still so.
      app.show(null);
      await rest(tester);
      expect(find.text('To iPad'), findsOneWidget);
      expect(find.text('Follow current transfer'), findsOneWidget);
    });
  });

  group('in a computer\'s window', () {
    testWidgets('a small one has the two tabs', (tester) async {
      await pump(tester, desktop: true, size: compactSize);
      await both(tester);
      expect(find.byKey(const ValueKey('tab-out')), findsOneWidget);
      expect(find.byKey(const ValueKey('tab-incoming')), findsOneWidget);
      expect(find.text('Stop receiving'), findsOneWidget);
      expect(find.text('Stop sending'), findsNothing);
    });

    for (final size in [standardSize, wideSize]) {
      testWidgets('one of ${size.width.round()} wide has them side by side, '
          'each over its own foot', (tester) async {
        await pump(tester, desktop: true, size: size);
        await both(tester);
        expect(find.byKey(const ValueKey('tab-out')), findsNothing);
        expect(find.text('Sending'), findsOneWidget);
        expect(find.text('Receiving'), findsOneWidget);
        final out = tester.getRect(find.byType(SendDetail));
        final incoming = tester.getRect(find.byType(ArrivalDetail));
        expect(out.right, lessThanOrEqualTo(incoming.left));
        expect(out.width, closeTo(incoming.width, 2));
        for (final (key, lane) in [
          ('send-stop', out),
          ('send-hide', out),
          ('arrival-stop', incoming),
          ('arrival-hide', incoming),
        ]) {
          final button = tester.getRect(find.byKey(ValueKey(key)));
          expect(button.left, greaterThanOrEqualTo(lane.left), reason: key);
          expect(button.right, lessThanOrEqualTo(lane.right), reason: key);
        }
      });
    }

    testWidgets('each Hide puts away its own direction; the other then has '
        'the window', (tester) async {
      await pump(tester, desktop: true, size: wideSize);
      await both(tester);
      await tester.tap(find.byKey(const ValueKey('send-hide')));
      await tester.pump();
      expect(send.calls, ['closeShown']);
      expect(app.calls, isEmpty);
      await tester.tap(find.byKey(const ValueKey('arrival-hide')));
      await tester.pump();
      expect(app.calls, ['closeArrival']);
      expect(send.calls, ['closeShown']);

      send.show(null);
      await rest(tester);
      expect(find.byType(SendDetail), findsNothing);
      expect(tester.getRect(find.byType(ArrivalDetail)).width, wideSize.width);
      // Alone and wide, its files stand beside its panel.
      final hero = tester.getRect(find.byKey(const ValueKey('hero')));
      final first = tester.getRect(find.byKey(const ValueKey('file-1')));
      expect(first.left, greaterThan(hero.right));
    });

    testWidgets('Escape puts away the direction that was touched last', (
      tester,
    ) async {
      await pump(tester, desktop: true, size: wideSize);
      await both(tester);
      // The arrival came last.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(app.calls, ['closeArrival']);
      expect(send.calls, isEmpty);
      await tester.tap(find.byKey(const ValueKey('tile-iPad')));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(send.calls, ['closeShown']);
      expect(app.calls, ['closeArrival']);
    });

    testWidgets('the device that is looked at and how far each list is '
        'read are kept when the window is made smaller and larger again', (
      tester,
    ) async {
      await pump(tester, desktop: true, size: standardSize);
      final files = batch(done: {0, 1}, going: {2, 3});
      await both(
        tester,
        sending: sendOf([asked('MacBook Pro'), next('iPad', batch())]),
        arriving: Arrival(
          id: 'arrival-1',
          from: 'iPad',
          count: files.length,
          bytes: 600 * mb,
          files: files,
        ),
      );
      // Look at the iPad, and read both lists further down.
      await tester.tap(find.byKey(const ValueKey('tile-iPad')));
      await tester.pumpAndSettle();
      listOf(tester, SendDetail).position.jumpTo(70);
      listOf(tester, ArrivalDetail).position.jumpTo(40);
      await tester.pumpAndSettle();
      final sendState = tester.state(find.byType(SendDetail));
      final arrivalState = tester.state(find.byType(ArrivalDetail));

      // Smaller: two tabs, the direction touched last in front.
      await resize(tester, compactSize);
      expect(find.byKey(const ValueKey('tab-out')), findsOneWidget);
      expect(
        tester.state(find.byType(SendDetail, skipOffstage: false)),
        same(sendState),
      );
      expect(
        tester.state(find.byType(ArrivalDetail, skipOffstage: false)),
        same(arrivalState),
      );
      expect(listOf(tester, SendDetail).position.pixels, 70);
      expect(listOf(tester, ArrivalDetail).position.pixels, 40);
      await tester.tap(find.byKey(const ValueKey('tab-out')));
      await tester.pumpAndSettle();
      expect(find.text('To iPad', skipOffstage: false), findsOneWidget);

      // Larger again: side by side, as it was.
      await resize(tester, wideSize);
      expect(find.byKey(const ValueKey('tab-out')), findsNothing);
      expect(tester.state(find.byType(SendDetail)), same(sendState));
      expect(tester.state(find.byType(ArrivalDetail)), same(arrivalState));
      expect(find.text('To iPad'), findsOneWidget);
      expect(find.text('Follow current transfer'), findsOneWidget);
      expect(listOf(tester, SendDetail).position.pixels, 70);
      expect(listOf(tester, ArrivalDetail).position.pixels, 40);
    });

    testWidgets('they are kept too when the other direction comes and '
        'goes', (tester) async {
      await pump(tester, desktop: true, size: wideSize);
      send.show(approvalScene());
      await rest(tester);
      await tester.tap(find.byKey(const ValueKey('tile-iPad')));
      await tester.pumpAndSettle();
      final state = tester.state(find.byType(SendDetail));
      app.arriving = receivingProgress;
      app.show(receivingScene());
      await rest(tester);
      expect(tester.state(find.byType(SendDetail)), same(state));
      expect(find.text('To iPad'), findsOneWidget);
      app.show(savedScene());
      await rest(tester);
      app.show(null);
      await rest(tester);
      expect(tester.state(find.byType(SendDetail)), same(state));
      expect(find.text('To iPad'), findsOneWidget);
    });

    testWidgets('side by side in a standard window each direction has the '
        'files that move and, under them, the list of the others', (
      tester,
    ) async {
      await pump(tester, desktop: true, size: standardSize);
      await both(tester);
      for (final detail in [SendDetail, ArrivalDetail]) {
        expect(
          find.descendant(
            of: find.byType(detail),
            matching: find.byKey(const ValueKey('active-files')),
          ),
          findsOneWidget,
        );
        expect(listOf(tester, detail), isNotNull);
      }
      expect(tester.takeException(), isNull);
      expect(find.text('Up next · 2'), findsOneWidget);
      expect(find.text('Up next · 1'), findsOneWidget);
      expect(find.text('Saved · 1'), findsOneWidget);
    });
  });

  testWidgets('a send that ends beside an arrival stays with its Done, '
      'while the arrival goes on', (tester) async {
    await pump(tester, desktop: true, size: wideSize);
    await both(tester);
    send.show(doneScene());
    await rest(tester);
    expect(find.text('Delivered to iPad'), findsOneWidget);
    expect(find.text('From iPad'), findsOneWidget);
    expect(find.byKey(const ValueKey('send-done')), findsOneWidget);
    expect(find.byKey(const ValueKey('arrival-stop')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('send-done')));
    await tester.pump();
    expect(send.calls, ['closeShown']);
    expect(app.calls, isEmpty);
  });

  testWidgets('the review of a new list lies over the page of an arrival, '
      'and gives way to both directions at Send', (tester) async {
    await pump(tester);
    app.arriving = receivingProgress;
    app.show(receivingScene());
    await rest(tester);
    send.show(
      const SendView(
        targets: ['MacBook Pro'],
        phase: SendPhase.choosing,
        files: [FileView(name: 'Beach.jpg', bytes: 18 * mb)],
      ),
    );
    await rest(tester);
    expect(find.text('Review before sending'), findsOneWidget);
    send.show(parallel());
    await rest(tester);
    expect(find.text('Review before sending'), findsNothing);
    expect(find.byType(TransfersPage), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-out')), findsOneWidget);
    expect(find.text('To MacBook Pro'), findsOneWidget);
  });

  group('everything holds', () {
    for (final (where, desktop, size) in [
      ('a phone', false, phoneSize),
      ('a small window', true, compactSize),
      ('a standard window', true, standardSize),
      ('a wide window', true, wideSize),
    ]) {
      for (final code in ['en', 'ru', 'sr']) {
        testWidgets('both directions on $where in "$code", with the text '
            'twice as large', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          app.current = app.current.copyWith(language: code);
          await pumpHost(
            tester,
            app,
            send,
            desktop: desktop,
            size: size,
            wordFont: true,
          );
          const long = 'Office laptop with a very long device name';
          final sending = sendOf([
            sendingTo(long, trip(const [14.4, 32.76, 9.12, 0, 0])),
            awaited('Windows laptop'),
          ]);
          final arriving = receivingScene(
            from: 'Jordan’s MacBook Pro with a long name too',
          );
          await both(tester, sending: sending, arriving: arriving);
          final what = '$where $code';
          final names = [
            ...sending.targets,
            arriving.from,
            for (final file in [...sending.files, ...arriving.files]) file.name,
          ];
          Future<void> check(List<String> keys) async {
            expect(tester.takeException(), isNull, reason: what);
            fit.wordsWhole(tester, what, names: names);
            for (final key in keys) {
              await fit.reachable(
                tester,
                find.byKey(ValueKey(key)),
                size,
                '$what: $key',
              );
            }
          }

          final tabs = find
              .byKey(const ValueKey('tab-out'))
              .evaluate()
              .isNotEmpty;
          if (tabs) {
            await check(['tab-out', 'tab-incoming']);
            await check(['arrival-stop', 'arrival-hide']);
            await tester.tap(find.byKey(const ValueKey('tab-out')));
            await tester.pumpAndSettle();
            await check(['send-stop', 'send-hide', 'tile-$long']);
          } else {
            await check([
              'send-stop',
              'send-hide',
              'arrival-stop',
              'arrival-hide',
              'tile-$long',
            ]);
          }
        });
      }
    }
  });

  group('the line that says how far it is', () {
    /// The lines of each panel's "56.3 MB of 200.0 MB · 14.0 MB/s" as
    /// they are drawn, with plain spaces; none is wider than its place.
    List<List<String>> drawn(WidgetTester tester) {
      final all = <List<String>>[];
      // Each line of the numbers is a text of its own, drawn as one
      // line (hero_steady_test.dart): the lines are what they hold.
      for (final hero in find.byKey(const ValueKey('hero')).evaluate()) {
        final lines = find.descendant(
          of: find.byElementPredicate((element) => element == hero),
          matching: find.byWidgetPredicate((widget) {
            final key = widget.key;
            return widget is Text &&
                key is ValueKey<String> &&
                key.value.startsWith('hero-info-');
          }),
        );
        if (lines.evaluate().isEmpty) continue;
        for (final line in lines.evaluate()) {
          final paragraph = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.byElementPredicate((element) => element == line),
              matching: find.byType(RichText),
            ),
          );
          expect(paragraph.didExceedMaxLines, isFalse);
          expect(
            paragraph.getMaxIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(paragraph.size.width + 0.01),
            reason:
                'a line of the numbers is wider than its place: '
                '"${paragraph.text.toPlainText()}"',
          );
        }
        all.add([
          for (final text in tester.widgetList<Text>(lines))
            if (text.data!.trim().isNotEmpty)
              text.data!
                  .replaceAll('\u00A0', ' ')
                  .replaceAll('\u2060', '')
                  .trim(),
        ]);
      }
      return all;
    }

    /// Every part (the amount, the speed) stands whole on one line; where
    /// [parts] is false (a part is wider than the panel), at least no
    /// number is parted from its unit, and no unit is cut.
    void expectWhole(
      WidgetTester tester,
      int panels,
      String where, {
      bool parts = true,
    }) {
      final all = drawn(tester);
      expect(all, hasLength(panels), reason: where);
      for (final lines in all) {
        for (final line in lines) {
          expect(
            RegExp(r'[0-9/]$').hasMatch(line),
            isFalse,
            reason: '$where: a unit is cut off in $lines',
          );
        }
        if (!parts) continue;
        // All of it on one line, or the amount on the first and the
        // speed on the second, each whole.
        expect(lines.length, lessThanOrEqualTo(2), reason: '$where: $lines');
        if (lines.length == 2) {
          expect(lines.first, isNot(contains('/')), reason: '$where: $lines');
          expect(lines.last, contains('/'), reason: '$where: $lines');
          expect(lines.join(), isNot(contains('·')), reason: '$where: $lines');
        }
      }
    }

    for (final code in ['en', 'ru', 'sr']) {
      for (final (name, desktop, size, scale) in [
        ('a standard window', true, standardSize, 1.0),
        ('a small window', true, compactSize, 1.0),
        ('a phone', false, phoneSize, 1.0),
        ('a standard window with large text', true, standardSize, 2.0),
        ('a small window with large text', true, compactSize, 2.0),
        ('a phone with large text', false, phoneSize, 2.0),
      ]) {
        testWidgets('breaks only between its parts: $code, $name', (
          tester,
        ) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          app.current = app.current.copyWith(language: code);
          await pumpHost(
            tester,
            app,
            send,
            desktop: desktop,
            size: size,
            wordFont: true,
          );
          // With text twice as large, the widest amount the line can
          // show ("999.9 MB of 999.9 GB", which decides its lines) is
          // wider than the panel of the standard window and of a phone.
          final parts = !(scale > 1 && (size == standardSize || !desktop));
          // A send alone.
          send.show(parallel(first: 'Pixel 8'));
          await rest(tester);
          expectWhole(tester, 1, 'sending alone', parts: parts);
          // With an arrival: side by side, or the arrival's tab in front.
          app.arriving = const Transfer(
            done: 64400000,
            total: 1120 * mb,
            speed: 109 * mb,
          );
          app.show(receivingScene());
          await rest(tester);
          final beside = find
              .byKey(const ValueKey('tab-out'))
              .evaluate()
              .isEmpty;
          expectWhole(tester, beside ? 2 : 1, 'with an arrival', parts: parts);
        });
      }
    }
  });

  testWidgets('on a phone the page of one direction can be swiped back '
      'from; with two on it, Back puts away the one in front and the page '
      'stays', (tester) async {
    await pump(tester);
    ModalRoute<Object?> route() =>
        ModalRoute.of(tester.element(find.byType(TransfersPage)))!;
    send.show(parallel(first: 'Pixel 8'));
    await tester.pumpAndSettle();
    // It opened by itself: not before it has settled.
    expect(route().popGestureEnabled, isFalse);
    await rest(tester);
    expect(route().popGestureEnabled, isTrue);
    app.arriving = receivingProgress;
    app.show(receivingScene());
    await rest(tester);
    expect(route().popGestureEnabled, isFalse);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(app.calls, ['closeArrival']);
    expect(find.byType(TransfersPage), findsOneWidget);
    app.show(null);
    await rest(tester);
    expect(route().popGestureEnabled, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(send.calls, ['closeShown']);
    expect(find.byType(TransfersPage), findsNothing);
  });

  testWidgets('on a phone a tab is drawn 42 high and a finger up to 3 over '
      'or under it still chooses it', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    await both(tester, sending: parallel());
    final tab = tester.getRect(find.byKey(const ValueKey('tab-out')));
    expect(tab.height, 42);
    expect(chosen(tester, 'tab-out'), isFalse);
    await tester.tapAt(Offset(tab.center.dx, tab.top - 2.5));
    await tester.pumpAndSettle();
    expect(chosen(tester, 'tab-out'), isTrue);
    final other = tester.getRect(find.byKey(const ValueKey('tab-incoming')));
    await tester.tapAt(Offset(other.center.dx, other.bottom + 2.5));
    await tester.pumpAndSettle();
    expect(chosen(tester, 'tab-incoming'), isTrue);
    handle.dispose();
  });
}
