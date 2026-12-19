import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/system_pictures.dart';
import 'package:screensync/src/tide_page.dart';
import 'package:screensync/src/view_page.dart';

import 'fakes.dart';
import 'fit.dart' as fit;

/// A red picture, four by four.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAQAAAAEAQMAAACTPww9AAAAIGNIUk0AAHomAACAhAAA+g'
  'AAAIDoAAB1MAAA6mAAADqYAAAXcJy6UTwAAAADUExURf8AABniCTcAAAAHdElNRQfqDBMR'
  'AjD1XBxdAAAAJXRFWHRkYXRlOmNyZWF0ZQAyMDI2LTEyLTE5VDE3OjAyOjQ4KzAwOjAwZk'
  '+z1gAAACV0RVh0ZGF0ZTptb2RpZnkAMjAyNi0xMi0xOVQxNzowMjo0OCswMDowMBcSC2oA'
  'AAAodEVYdGRhdGU6dGltZXN0YW1wADIwMjYtMTItMTlUMTc6MDI6NDgrMDA6MDBAByq1AA'
  'AAC0lEQVQI12NggAAAAAgAAS8g3TEAAAAASUVORK5CYII=',
);

/// The page that shows one file over the whole screen: a picture, a film,
/// the first page of a document, or the sign of a kind the app cannot show
/// itself.
void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;

  /// The places of the files that are ticked.
  late Set<int> ticked;

  /// The players the page made, in order.
  late List<FakePlayer> players;
  bool noDecoder = false;

  const items = [
    ViewItem(
      path: '/s/DCIM/Camera/IMG_2031.jpg',
      name: 'IMG_2031.jpg',
      detail: '3.0 MB · Today, 10:24 · Camera',
    ),
    ViewItem(
      path: '/s/Download/Report.pdf',
      name: 'Report.pdf',
      detail: '2.0 MB · Today, 09:50 · Download',
    ),
    ViewItem(
      path: '/s/DCIM/Camera/VID_0007.mp4',
      name: 'VID_0007.mp4',
      detail: '48.0 MB · Yesterday, 21:15 · Camera',
    ),
    ViewItem(
      path: '/s/Pictures/Plan.png',
      name: 'Plan.png',
      detail: '1.0 MB · Yesterday, 08:00 · Pictures',
    ),
  ];

  setUp(() {
    app = FakeApp();
    ticked = {};
    players = [];
    noDecoder = false;
    final before = ViewPage.newPlayer;
    ViewPage.newPlayer = () {
      final player = FakePlayer()..failing = noDecoder;
      players.add(player);
      return player;
    };
    addTearDown(() => ViewPage.newPlayer = before);
  });
  tearDown(() => app.dispose());

  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> open(
    WidgetTester tester, {
    int first = 0,
    Size size = const Size(390, 844),
    bool desktop = false,
    bool wordFont = false,
    double textScale = 1,
    Brightness look = Brightness.light,
    SystemPictures? system,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final theme = appTheme(look, desktop: desktop);
    await tester.pumpWidget(
      Device(
        phone: !desktop,
        child: MaterialApp(
          theme: wordFont ? fit.inWordFont(theme) : theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: system == null
                ? child!
                : SystemPicturesScope(pictures: system, child: child!),
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => ViewPage.open(
                  context,
                  app,
                  items: items,
                  first: first,
                  ticked: ticked.contains,
                  onTick: (i, on) => on ? ticked.add(i) : ticked.remove(i),
                ),
                child: const Text('home'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('home'));
    await tester.pumpAndSettle();
  }

  /// The picture that is drawn, and how far it is zoomed in.
  Finder picture(String path) => key('view-picture $path');
  double zoom(WidgetTester tester) => tester
      .widget<InteractiveViewer>(find.byType(InteractiveViewer))
      .transformationController!
      .value
      .getMaxScaleOnAxis();

  bool tickedOnPage(WidgetTester tester) => tester
      .widget<PlanCheckbox>(
        find.descendant(
          of: key('view-tick'),
          matching: find.byType(PlanCheckbox),
        ),
      )
      .on;

  Future<void> doubleTap(WidgetTester tester, Offset at) async {
    await tester.tapAt(at);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(at);
    await tester.pumpAndSettle();
  }

  group('a picture', () {
    testWidgets('has the screen to itself, with its name above and what is '
        'said of it below', (tester) async {
      await open(tester);
      expect(picture(items[0].path), findsOneWidget);
      expect(find.text('IMG_2031.jpg'), findsOneWidget);
      expect(find.text(items[0].detail), findsOneWidget);
      // As wide as the screen, and nearly as high.
      final box = tester.getSize(find.byType(InteractiveViewer));
      expect(box.width, 390);
      expect(box.height, greaterThan(844 * 0.8));
      // On black, in the light look too.
      expect(
        tester
            .widget<Scaffold>(
              find.descendant(
                of: find.byType(ViewPage),
                matching: find.byType(Scaffold),
              ),
            )
            .backgroundColor,
        Colors.black,
      );
    });

    testWidgets('is read no bigger than the app can hold, and never made '
        'bigger than it is', (tester) async {
      await open(tester);
      final image = tester.widget<Image>(picture(items[0].path));
      final sized = image.image as ResizeImage;
      expect((sized.imageProvider as FileImage).file.path, items[0].path);
      expect(sized.width, kViewMost);
      expect(sized.height, kViewMost);
      expect(sized.policy, ResizeImagePolicy.fit);
      expect(sized.allowUpscaling, isFalse);
      expect(image.fit, BoxFit.contain);
    });

    testWidgets('two taps bring it near, where they were; two more put it '
        'back', (tester) async {
      await open(tester);
      expect(zoom(tester), 1);
      await doubleTap(tester, const Offset(100, 300));
      expect(zoom(tester), greaterThan(2));
      await doubleTap(tester, const Offset(100, 300));
      expect(zoom(tester), 1);
    });

    testWidgets('two fingers bring it near; then a finger moves it and does '
        'not go to the next file', (tester) async {
      await open(tester);
      final middle = tester.getCenter(find.byType(InteractiveViewer));
      final one = await tester.startGesture(middle - const Offset(30, 0));
      final two = await tester.startGesture(middle + const Offset(30, 0));
      for (var i = 0; i < 8; i++) {
        await one.moveBy(const Offset(-10, 0));
        await two.moveBy(const Offset(10, 0));
        await tester.pump();
      }
      await one.up();
      await two.up();
      await tester.pumpAndSettle();
      expect(zoom(tester), greaterThan(1.5));
      expect(find.text('IMG_2031.jpg'), findsOneWidget);
      await tester.fling(
        find.byType(InteractiveViewer),
        const Offset(-300, 0),
        900,
      );
      await tester.pumpAndSettle();
      expect(find.text('IMG_2031.jpg'), findsOneWidget);
      expect(find.text('Report.pdf'), findsNothing);
    });
  });

  group('from one file to the next', () {
    testWidgets('a finger goes on and back, and the name, the line and the '
        'tick follow', (tester) async {
      ticked = {1};
      await open(tester);
      expect(tickedOnPage(tester), isFalse);
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 900);
      await tester.pumpAndSettle();
      expect(find.text(items[1].detail), findsOneWidget);
      expect(find.text(items[0].detail), findsNothing);
      expect(tickedOnPage(tester), isTrue);
      await tester.fling(find.byType(PageView), const Offset(300, 0), 900);
      await tester.pumpAndSettle();
      expect(find.text(items[0].detail), findsOneWidget);
      // There is none before the first.
      await tester.fling(find.byType(PageView), const Offset(300, 0), 900);
      await tester.pumpAndSettle();
      expect(find.text(items[0].detail), findsOneWidget);
    });

    testWidgets('a computer has a button at each side and the arrow keys; a '
        'phone has neither button', (tester) async {
      await open(tester, desktop: true, size: const Size(1000, 760));
      expect(key('view-before'), findsNothing);
      await tester.tap(key('view-next'));
      await tester.pumpAndSettle();
      expect(find.text(items[1].detail), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text(items[2].detail), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text(items[3].detail), findsOneWidget);
      // The last: nothing more.
      expect(key('view-next'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text(items[3].detail), findsOneWidget);
      await tester.tap(key('view-before'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(find.text(items[1].detail), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(ViewPage), findsNothing);

      await open(tester);
      expect(key('view-next'), findsNothing);
      expect(key('view-before'), findsNothing);
    });

    testWidgets('a picture that was near is whole again when one comes back '
        'to it', (tester) async {
      await open(tester, desktop: true, size: const Size(1000, 760));
      await doubleTap(tester, const Offset(400, 300));
      expect(zoom(tester), greaterThan(2));
      await tester.tap(key('view-next'));
      await tester.pumpAndSettle();
      await tester.tap(key('view-before'));
      await tester.pumpAndSettle();
      expect(zoom(tester), 1);
    });
  });

  testWidgets('Select ticks the file and unticks it, and a screen reader '
      'hears which', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    expect(find.text('Select'), findsOneWidget);
    await tester.tap(key('view-tick'));
    await tester.pumpAndSettle();
    expect(ticked, {0});
    expect(tickedOnPage(tester), isTrue);
    expect(
      tester.getSemantics(key('view-tick')),
      isSemantics(
        label: 'Include IMG_2031.jpg',
        hasCheckedState: true,
        isChecked: true,
        hasTapAction: true,
      ),
    );
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    expect(ticked, isEmpty);
    semantics.dispose();
  });

  for (final (how, leave) in <(String, Future<void> Function(WidgetTester))>[
    ('the arrow', (tester) => tester.tap(find.byTooltip('Back'))),
    ('the way back', (tester) => tester.binding.handlePopRoute()),
  ]) {
    testWidgets('$how closes it', (tester) async {
      await open(tester);
      await leave(tester);
      await tester.pumpAndSettle();
      expect(find.byType(ViewPage), findsNothing);
      expect(find.text('home'), findsOneWidget);
    });
  }

  group('a film', () {
    testWidgets('stands at its first picture; a tap plays it, with its '
        'sound, and another stops it', (tester) async {
      await open(tester, first: 2);
      final player = players.single;
      expect(player.path, items[2].path);
      expect(player.calls, ['openFile']);
      expect(key('film'), findsOneWidget);
      expect(find.text('0:00 / 1:30'), findsOneWidget);
      await tester.tap(key('view-play'));
      await tester.pump();
      expect(player.calls.last, 'play');
      expect(player.calls, isNot(contains('sound false')));
      // The big sign is gone while it plays.
      expect(key('view-play'), findsNothing);
      player.reach(const Duration(seconds: 12));
      await tester.pump();
      expect(find.text('0:12 / 1:30'), findsOneWidget);
      await tester.tapAt(tester.getCenter(key('film')));
      await tester.pump();
      expect(player.calls.last, 'pause');
      expect(key('view-play'), findsOneWidget);
    });

    testWidgets('at its end it starts again', (tester) async {
      await open(tester, first: 2);
      final player = players.single
        ..reach(const Duration(seconds: 90), playing: false);
      await tester.pump();
      await tester.tap(key('view-play'));
      await tester.pump();
      expect(player.calls, ['openFile', 'seek 0', 'play']);
    });

    testWidgets('its bar goes to any place in it', (tester) async {
      await open(tester, first: 2);
      final bar = tester.getRect(find.byType(Slider));
      await tester.tapAt(bar.center);
      await tester.pump();
      final seek = players.single.calls.last;
      expect(seek, startsWith('seek '));
      expect(int.parse(seek.substring(5)), closeTo(45000, 4000));
    });

    testWidgets('ends when the page goes to another file, or closes', (
      tester,
    ) async {
      await open(tester, first: 2);
      await tester.tap(key('view-play'));
      await tester.pump();
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 900);
      await tester.pumpAndSettle();
      expect(find.text(items[3].detail), findsOneWidget);
      expect(players.single.closed, isTrue);
      await tester.fling(find.byType(PageView), const Offset(300, 0), 900);
      await tester.pumpAndSettle();
      expect(players, hasLength(2));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(players.last.closed, isTrue);
    });

    testWidgets('waits while the app is away', (tester) async {
      await open(tester, first: 2);
      await tester.tap(key('view-play'));
      await tester.pump();
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(players.single.calls.last, 'pause');
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(players.single.playing, isFalse);
    });

    testWidgets('waits under what comes over the page', (tester) async {
      await open(tester, first: 2);
      await tester.tap(key('view-play'));
      await tester.pump();
      final context = tester.element(find.byType(ViewPage));
      showPage<void>(context, builder: (_) => const Scaffold());
      await tester.pumpAndSettle();
      expect(players.single.calls.last, 'pause');
    });

    testWidgets('that this device cannot play shows its sign and opens in '
        'another app', (tester) async {
      noDecoder = true;
      await open(tester, first: 2);
      expect(key('film'), findsNothing);
      await tester.tap(find.text('Open in another app'));
      await tester.pumpAndSettle();
      expect(app.fakeShell.opened, [items[2].path]);
    });
  });

  group('a document whose first page the system draws', () {
    late List<(String, int)> asked;
    SystemPictures drawing(Uint8List? page) {
      asked = [];
      return SystemPictures((path, side) async {
        asked.add((path, side));
        return page;
      });
    }

    testWidgets('shows that page as large as it can, to be brought near, and '
        'under it the button that opens it in another app', (tester) async {
      await open(tester, first: 1, desktop: true, system: drawing(_png));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      // Large enough to be read.
      expect(asked, [('/s/Download/Report.pdf', 2048)]);
      expect(key('view-page'), findsOneWidget);
      expect(key('view-sign'), findsNothing);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      final page = tester.getRect(find.byType(InteractiveViewer));
      final button = tester.getRect(key('view-open'));
      expect(page.height, greaterThan(400));
      expect(page.bottom, lessThanOrEqualTo(button.top));
      await tester.tap(key('view-open'));
      await tester.pumpAndSettle();
      expect(app.fakeShell.opened, ['/s/Download/Report.pdf']);
    });

    testWidgets('has the sign of its kind where there is no such page', (
      tester,
    ) async {
      await open(tester, first: 1, system: drawing(null));
      expect(asked, hasLength(1));
      expect(key('view-page'), findsNothing);
      expect(key('view-sign'), findsOneWidget);
      expect(key('view-open'), findsOneWidget);
    });
  });

  group('a file the app cannot show itself', () {
    testWidgets('has the sign of its kind, its name, and a button that opens '
        'it in the app for it', (tester) async {
      await open(tester, first: 1);
      // In the bar, and under the sign.
      expect(find.text('Report.pdf'), findsNWidgets(2));
      final sign = tester.getSize(key('view-sign'));
      expect(sign.shortestSide, greaterThan(90));
      await tester.tap(find.text('Open in another app'));
      await tester.pumpAndSettle();
      expect(app.fakeShell.opened, [items[1].path]);
      expect(find.text('No app on this device opens this file.'), findsNothing);
    });

    testWidgets('says so when no app here opens it', (tester) async {
      app.fakeShell.opens = false;
      await open(tester, first: 1);
      await tester.tap(find.text('Open in another app'));
      await tester.pumpAndSettle();
      expect(
        find.text('No app on this device opens this file.'),
        findsOneWidget,
      );
    });
  });

  for (final lang in Lang.values) {
    for (final (size, scale, desktop) in [
      (const Size(320, 640), 1.0, false),
      (const Size(360, 740), 2.0, false),
      (const Size(740, 360), 1.0, false),
      (const Size(420, 540), 1.0, true),
      (const Size(1012, 775), 1.0, true),
    ]) {
      testWidgets('in ${lang.code} at ${size.width.toInt()} wide, text '
          '×$scale, every word is whole and every button in reach', (
        tester,
      ) async {
        app.current = app.current.copyWith(language: lang.code);
        for (var i = 0; i < items.length; i++) {
          await open(
            tester,
            first: i,
            size: size,
            textScale: scale,
            desktop: desktop,
            wordFont: true,
          );
          final name = items[i].name;
          expect(tester.takeException(), isNull, reason: name);
          fit.wordsWhole(tester, name);
          await fit.reachable(tester, key('view-tick'), size, 'Select, $name');
          if (i == 1) {
            await fit.reachable(tester, key('view-open'), size, 'Open');
          }
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
      });
    }
  }
}
