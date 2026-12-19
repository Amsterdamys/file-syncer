import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/recent_files.dart';
import 'package:screensync/src/recent_page.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/tide_page.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync/src/view_page.dart';

import 'fakes.dart';
import 'fit.dart' as fit;

/// The page **Recent files**: what it lists, what is ticked, and what the
/// caller gets.
void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;

  /// What the page was closed with, once it is.
  List<PickedFile>? chosen;

  final now = DateTime(2026, 12, 19, 12);

  RecentFile file(String path, {int mb = 1, required DateTime at}) =>
      RecentFile(path: path, bytes: mb * 1000000, at: at);

  final photo = file(
    '/s/DCIM/Camera/IMG_2031.jpg',
    mb: 3,
    at: DateTime(2026, 12, 19, 10, 24),
  );
  final report = file(
    '/s/Download/Report.pdf',
    mb: 2,
    at: DateTime(2026, 12, 19, 9, 50),
  );
  final film = file(
    '/s/DCIM/Camera/VID_0007.mp4',
    mb: 48,
    at: DateTime(2026, 12, 18, 21, 15),
  );
  final old = file('/s/Documents/Taxes.xlsx', at: DateTime(2025, 11, 2, 8));

  setUp(() {
    app = FakeApp();
    app.fakeShell.recent = RecentFound([photo, report, film, old]);
    chosen = null;
  });
  tearDown(() => app.dispose());

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 900),
    bool desktop = false,
    bool wordFont = false,
    double textScale = 1,
    String Function(Strings s, int count)? action,
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final theme = appTheme(Brightness.light, desktop: desktop);
    await tester.pumpWidget(
      Device(
        phone: !desktop,
        child: MaterialApp(
          theme: wordFont ? fit.inWordFont(theme) : theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async => chosen = await RecentPage.choose(
                  context,
                  app,
                  action: action ?? recentReviewAction,
                  now: () => now,
                ),
                child: const Text('home'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('home'));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  Finder key(String name) => find.byKey(ValueKey(name));
  Finder row(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(FileRow));

  Future<void> tick(WidgetTester tester, String name) async {
    await tester.tap(row(name));
    await tester.pumpAndSettle();
  }

  bool ticked(WidgetTester tester, String name) =>
      tester.widget<FileRow>(row(name)).checked!;

  String next(WidgetTester tester) =>
      tester.widget<TxButton>(key('recent-next')).label;
  bool nextIsOn(WidgetTester tester) =>
      tester.widget<TxButton>(key('recent-next')).onPressed != null;

  testWidgets('lists the newest first under the day they came, each with its '
      'size, the time and its folder', (tester) async {
    await open(tester);
    expect(app.fakeShell.calls, ['recentFiles ${app.settings.folder}']);
    expect(find.text('Recent files'), findsOneWidget);
    for (final (name, detail) in [
      ('IMG_2031.jpg', '3.0 MB · 10:24 · Camera'),
      ('Report.pdf', '2.0 MB · 09:50 · Download'),
      ('VID_0007.mp4', '48.0 MB · 21:15 · Camera'),
      ('Taxes.xlsx', '1.0 MB · 08:00 · Documents'),
    ]) {
      expect(
        find.descendant(of: row(name), matching: find.text(detail)),
        findsOneWidget,
        reason: name,
      );
      expect(ticked(tester, name), isFalse);
    }
    final tops = [
      for (final words in [
        'Today',
        'IMG_2031.jpg',
        'Report.pdf',
        'Yesterday',
        'VID_0007.mp4',
        '2 November 2025',
        'Taxes.xlsx',
      ])
        tester.getTopLeft(find.text(words)).dy,
    ];
    expect(tops, [...tops]..sort());
    // A picture shows itself.
    expect(
      tester.widget<FileRow>(row('IMG_2031.jpg')).source,
      '/s/DCIM/Camera/IMG_2031.jpg',
    );
  });

  testWidgets('with nothing ticked it says what to do, and does not go '
      'on', (tester) async {
    await open(tester);
    expect(find.text('Tick the files you want'), findsOneWidget);
    expect(next(tester), 'Review');
    expect(nextIsOn(tester), isFalse);
    expect(key('recent-clear'), findsNothing);
  });

  testWidgets('a tap on a row ticks it, another takes the tick away; the '
      'ticked ones go on, in the order of the list', (tester) async {
    await open(tester);
    await tick(tester, 'VID_0007.mp4');
    expect(find.text('1 selected · 48.0 MB'), findsOneWidget);
    expect(next(tester), 'Review 1 file');
    await tick(tester, 'IMG_2031.jpg');
    await tick(tester, 'Report.pdf');
    expect(find.text('3 selected · 53.0 MB'), findsOneWidget);
    await tick(tester, 'Report.pdf');
    expect(ticked(tester, 'Report.pdf'), isFalse);
    expect(next(tester), 'Review 2 files');
    expect(nextIsOn(tester), isTrue);
    await tester.tap(key('recent-next'));
    await tester.pumpAndSettle();
    expect(find.byType(RecentPage), findsNothing);
    expect(chosen!.map((f) => (f.file.path, f.temporary, f.folder)), [
      ('/s/DCIM/Camera/IMG_2031.jpg', false, null),
      ('/s/DCIM/Camera/VID_0007.mp4', false, null),
    ]);
  });

  testWidgets('Clear selection takes every tick away, and nothing moves when '
      'it comes and goes', (tester) async {
    await open(tester, wordFont: true);
    final before = tester.getRect(find.byType(FileList));
    await tick(tester, 'Report.pdf');
    await tick(tester, 'Taxes.xlsx');
    expect(tester.getRect(find.byType(FileList)), before);
    await tester.tap(key('recent-clear'));
    await tester.pumpAndSettle();
    expect(nextIsOn(tester), isFalse);
    expect(ticked(tester, 'Report.pdf'), isFalse);
    expect(tester.getRect(find.byType(FileList)), before);
  });

  for (final (how, leave) in <(String, Future<void> Function(WidgetTester))>[
    ('Cancel', (t) => t.tap(find.text('Cancel'))),
    ('the way back', (t) => t.tap(find.byTooltip('Back'))),
    ('the system\'s way back', (t) => t.binding.handlePopRoute()),
    ('Escape', (t) => t.sendKeyEvent(LogicalKeyboardKey.escape)),
  ]) {
    testWidgets('$how leaves without anything', (tester) async {
      await open(tester, desktop: how == 'Escape', size: const Size(810, 620));
      await tick(tester, 'Report.pdf');
      await leave(tester);
      await tester.pumpAndSettle();
      expect(find.byType(RecentPage), findsNothing);
      expect(chosen, isEmpty);
    });
  }

  testWidgets('another caller has another word for going on', (tester) async {
    await open(tester, action: recentShareAction);
    expect(next(tester), 'Share by link');
    await tick(tester, 'Report.pdf');
    expect(next(tester), 'Share 1 file');
  });

  testWidgets('while it looks, and where it takes long, it says so; then the '
      'files are there', (tester) async {
    final later = Completer<RecentFound>();
    app.fakeShell.recent = later;
    await open(tester, settle: false);
    expect(key('recent-looking'), findsOneWidget);
    expect(find.text('No recent files'), findsNothing);
    later.complete(RecentFound([report]));
    await tester.pumpAndSettle();
    expect(key('recent-looking'), findsNothing);
    expect(find.text('Report.pdf'), findsOneWidget);
  });

  testWidgets('with nothing to list it says what will stand here', (
    tester,
  ) async {
    app.fakeShell.recent = const RecentFound([]);
    await open(tester);
    expect(find.text('No recent files'), findsOneWidget);
    expect(key('recent-next'), findsNothing);
    expect(find.byType(FileList), findsNothing);
  });

  testWidgets('files that cannot be listed: it says so, and Retry looks '
      'again', (tester) async {
    app.fakeShell.recent = PlatformException(code: 'recent');
    await open(tester);
    expect(find.text('The files can’t be shown right now.'), findsOneWidget);
    expect(find.text('No recent files'), findsNothing);
    app.fakeShell.recent = RecentFound([report]);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Report.pdf'), findsOneWidget);
  });

  testWidgets('folders the system keeps closed are named under the '
      'list', (tester) async {
    app.fakeShell.recent = RecentFound(
      [report],
      closed: const ['Desktop', 'Documents'],
    );
    await open(tester, desktop: true, size: const Size(810, 620));
    expect(
      find.text(
        'File Syncer can’t look into Desktop, Documents. Allow it in System '
        'Settings › Privacy & Security › Files and Folders.',
      ),
      findsOneWidget,
    );
    expect(find.text('Report.pdf'), findsOneWidget);
  });

  testWidgets('also when nothing else was found', (tester) async {
    app.fakeShell.recent = const RecentFound([], closed: ['Desktop']);
    await open(tester, desktop: true, size: const Size(810, 620));
    expect(find.textContaining('can’t look into Desktop'), findsOneWidget);
  });

  testWidgets('back on the screen it looks again: what came meanwhile is on '
      'top, the ticks stay, and what is gone takes its tick with it', (
    tester,
  ) async {
    await open(tester);
    await tick(tester, 'Report.pdf');
    await tick(tester, 'VID_0007.mp4');
    final shot = file(
      '/s/Pictures/Screenshots/new.png',
      at: DateTime(2026, 12, 19, 11, 59),
    );
    app.fakeShell.recent = RecentFound([shot, photo, report]);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text('new.png'), findsOneWidget);
    expect(ticked(tester, 'Report.pdf'), isTrue);
    expect(ticked(tester, 'new.png'), isFalse);
    expect(find.text('1 selected · 2.0 MB'), findsOneWidget);
    // That it fails this time takes nothing away.
    app.fakeShell.recent = PlatformException(code: 'recent');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('new.png'), findsOneWidget);
  });

  testWidgets('a Mac that asks the user about a folder takes the focus '
      'away and gives it back: that starts no second look', (tester) async {
    final later = Completer<RecentFound>();
    app.fakeShell.recent = later;
    await open(tester, settle: false);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(app.fakeShell.calls, hasLength(1));
    later.complete(RecentFound([report]));
    await tester.pumpAndSettle();
    expect(find.text('Report.pdf'), findsOneWidget);
  });

  group('a long name, as phones give their screenshots,', () {
    const long =
        'Screenshot_2026-11-20-16-56-22-379_dev.aicodestudio.medslabs-edit.jpg';

    /// The heading of the day is row 0.
    String shown(WidgetTester tester) =>
        tester.widget<Text>(key('file-name-1')).data!;

    /// How many lines the name on row [place] takes.
    int lines(WidgetTester tester, int place) {
      final name = key('file-name-$place');
      final style = tester.widget<Text>(name).style!;
      final scale = MediaQuery.textScalerOf(tester.element(name));
      return (tester.getSize(name).height /
              (scale.scale(style.fontSize!) * style.height!))
          .round();
    }

    setUp(
      () => app.fakeShell.recent = RecentFound([
        file('/s/Pictures/Screenshots/$long', at: photo.at),
        report,
      ]),
    );

    for (final textScale in [1.0, 1.3]) {
      testWidgets('takes two lines and loses its middle, so that more files '
          'are in view; what is said aloud is all of it, text '
          '×$textScale', (tester) async {
        await open(tester, wordFont: true, textScale: textScale);
        expect(shown(tester), startsWith('Screenshot_2026-11'));
        expect(shown(tester), endsWith('s-edit.jpg'));
        expect(shown(tester), contains('…'));
        expect(lines(tester, 1), 2);
        expect(shown(tester).length, greaterThan(30), reason: 'both are full');
        expect(tester.widget<FileRow>(key('file-name-1').row).name, long);
        expect(
          tester.widget<FileRow>(key('file-name-1').row).checkLabel,
          contains(long),
        );
        // One that fits is as it was.
        expect(tester.widget<Text>(key('file-name-2')).data, 'Report.pdf');
        expect(lines(tester, 2), 1);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('is whole where there is room', (tester) async {
      await open(
        tester,
        size: const Size(1000, 700),
        desktop: true,
        wordFont: true,
      );
      expect(shown(tester), long);
      expect(lines(tester, 1), lessThanOrEqualTo(2));
    });

    testWidgets('and goes on to the caller as it is', (tester) async {
      await open(tester, wordFont: true);
      await tester.tap(key('pick-1'));
      await tester.pumpAndSettle();
      await tester.tap(key('recent-next'));
      await tester.pumpAndSettle();
      expect(chosen!.single.file.path, endsWith('/$long'));
    });
  });

  testWidgets('no dot, dash or space stands beside what stands for the '
      'middle', (tester) async {
    const name = 'com.example. - . - . - . - . - . - .other.program.file.jpg';
    for (var width = 90.0; width < 400; width += 7) {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: width,
              child: const ShortName(
                name,
                lines: 1,
                textKey: ValueKey('name'),
                style: TextStyle(fontSize: 16),
              ),
            ),
          ),
        ),
      );
      final shown = tester.widget<Text>(key('name')).data!;
      expect(shown, contains('…'));
      expect(shown, isNot(matches(RegExp(r'[\s._-]…|…[\s._-]'))));
    }
  });

  testWidgets('a short name is never made longer by what stands for its '
      'middle, however little room it has', (tester) async {
    for (final name in ['Report.pdf', 'Отчёт 26.pdf', 'Обзор 2026.pdf']) {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 40,
              child: ShortName(
                name,
                lines: 1,
                textKey: const ValueKey('name'),
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ),
        ),
      );
      final shown = tester.widget<Text>(key('name')).data!;
      expect(shown.length, lessThanOrEqualTo(name.length), reason: shown);
      expect(shown, isNot(startsWith('…')));
    }
  });

  testWidgets('three hundred files are built as they come into view', (
    tester,
  ) async {
    app.fakeShell.recent = RecentFound([
      for (var i = 0; i < 300; i++)
        file('/s/$i.txt', at: now.subtract(Duration(minutes: i))),
    ]);
    await open(tester);
    expect(tester.widgetList(find.byType(FileRow)).length, lessThan(30));
    await tester.drag(find.byType(FileList), const Offset(0, -4000));
    await tester.pumpAndSettle();
    expect(find.text('0.txt'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('the sign with the two arrows', () {
    Finder sign(String name) => find.descendant(
      of: row(name),
      matching: find.byWidgetPredicate(
        (w) => w.key is ValueKey && '${w.key}'.contains('file-view-'),
      ),
    );

    testWidgets('shows the file in full size, and ticks nothing', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      expect(sign('IMG_2031.jpg'), findsOneWidget);
      expect(sign('Taxes.xlsx'), findsOneWidget);
      expect(
        tester.getSize(sign('Report.pdf')).shortestSide,
        greaterThanOrEqualTo(44),
      );
      // A screen reader finds it beside the row's own tick.
      expect(
        find.bySemanticsLabel('Show Report.pdf in full size'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Include Report.pdf'), findsOneWidget);
      await tester.tap(sign('Report.pdf'));
      await tester.pumpAndSettle();
      expect(find.byType(ViewPage), findsOneWidget);
      expect(find.text('2.0 MB · Today, 09:50 · Download'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(RecentPage), findsOneWidget);
      expect(ticked(tester, 'Report.pdf'), isFalse);
      semantics.dispose();
    });

    testWidgets('with large text it stands over the checkbox, so that the '
        'names keep their room', (tester) async {
      Rect box(String name) => tester.getRect(
        find.descendant(of: row(name), matching: find.byType(PlanCheckbox)),
      );
      await open(tester, wordFont: true);
      var place = tester.getRect(sign('Report.pdf'));
      expect(place.center.dy, closeTo(box('Report.pdf').center.dy, 1));
      expect(place.right, lessThanOrEqualTo(box('Report.pdf').left));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await open(tester, wordFont: true, textScale: 2);
      place = tester.getRect(sign('Report.pdf'));
      expect(place.center.dx, closeTo(box('Report.pdf').center.dx, 1));
      expect(place.bottom, lessThanOrEqualTo(box('Report.pdf').top));
      expect(tester.getRect(row('Report.pdf')).top, lessThan(place.top));
    });

    testWidgets('what is ticked there is ticked in the list, and the other '
        'way round', (tester) async {
      await open(tester);
      await tick(tester, 'IMG_2031.jpg');
      await tester.tap(sign('IMG_2031.jpg'));
      await tester.pumpAndSettle();
      bool on() => tester
          .widget<PlanCheckbox>(
            find.descendant(
              of: key('view-tick'),
              matching: find.byType(PlanCheckbox),
            ),
          )
          .on;
      expect(on(), isTrue);
      // On to the next of the list, over the end of a day as well.
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 900);
      await tester.pumpAndSettle();
      expect(find.text('2.0 MB · Today, 09:50 · Download'), findsOneWidget);
      expect(on(), isFalse);
      await tester.tap(key('view-tick'));
      await tester.pumpAndSettle();
      expect(on(), isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(ticked(tester, 'IMG_2031.jpg'), isTrue);
      expect(ticked(tester, 'Report.pdf'), isTrue);
      expect(next(tester), 'Review 2 files');
    });

    testWidgets('says the day of a file from before, as the list does', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(sign('Taxes.xlsx'));
      await tester.pumpAndSettle();
      expect(
        find.text('1.0 MB · 2 November 2025, 08:00 · Documents'),
        findsOneWidget,
      );
    });
  });

  group('as squares', () {
    Finder square(String name) =>
        find.ancestor(of: find.text(name), matching: find.byType(FileSquare));
    bool on(WidgetTester tester, String name) =>
        tester.widget<FileSquare>(square(name)).checked;

    /// The same four files, and two more of today.
    void six() => app.fakeShell.recent = RecentFound([
      photo,
      file('/s/Pictures/Plan.png', at: DateTime(2026, 12, 19, 10)),
      report,
      film,
      old,
      file('/s/Documents/Old.txt', at: DateTime(2025, 11, 2, 7)),
    ]);

    testWidgets('a button in the bar shows them so, two in a row on a '
        'phone, and as a list again; the app remembers it', (tester) async {
      six();
      await open(tester);
      expect(find.byType(FileSquare), findsNothing);
      await tester.tap(find.byTooltip('Show as squares'));
      await tester.pumpAndSettle();
      expect(find.byType(FileRow), findsNothing);
      expect(app.settings.recentSquares, isTrue);
      Rect at(String name) => tester.getRect(square(name));
      // Two beside each other; the third begins a row of its own.
      expect(at('Plan.png').top, at('IMG_2031.jpg').top);
      expect(at('Plan.png').left, greaterThan(at('IMG_2031.jpg').right));
      expect(at('Report.pdf').top, greaterThan(at('IMG_2031.jpg').bottom));
      expect(at('Report.pdf').left, at('IMG_2031.jpg').left);
      expect(at('Report.pdf').width, at('IMG_2031.jpg').width);
      // Half of the room each.
      expect(at('IMG_2031.jpg').width, greaterThan(390 * 0.4));
      // A day begins a row too, under its name.
      expect(
        tester.getTopLeft(find.text('Yesterday')).dy,
        greaterThan(at('Report.pdf').bottom),
      );
      await tester.tap(find.byTooltip('Show as a list'));
      await tester.pumpAndSettle();
      expect(find.byType(FileSquare), findsNothing);
      expect(find.byType(FileRow), findsWidgets);
      expect(app.settings.recentSquares, isFalse);
    });

    testWidgets('each is a square of the picture itself, with its name and '
        'its size under it; another kind has its sign', (tester) async {
      app.current = app.current.copyWith(recentSquares: true);
      await open(tester);
      final picture = tester.getSize(key('square-picture-0'));
      expect(picture.width, picture.height);
      final image = tester.widget<Image>(
        find.descendant(
          of: square('IMG_2031.jpg'),
          matching: find.byType(Image),
        ),
      );
      final sized = image.image as ResizeImage;
      expect((sized.imageProvider as FileImage).file.path, photo.path);
      // Read as large as it is shown, not whole.
      expect(sized.width, picture.width.round());
      expect(image.fit, BoxFit.cover);
      expect(
        find.descendant(
          of: square('IMG_2031.jpg'),
          matching: find.text('3.0 MB · 10:24'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: square('Report.pdf'), matching: find.byType(Image)),
        findsNothing,
      );
    });

    testWidgets('a tap ticks one, and its sign shows it in full size', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      app.current = app.current.copyWith(recentSquares: true);
      await open(tester, wordFont: true);
      final before = tester.getRect(square('Report.pdf'));
      await tester.tap(square('IMG_2031.jpg'));
      await tester.pumpAndSettle();
      expect(on(tester, 'IMG_2031.jpg'), isTrue);
      expect(on(tester, 'Report.pdf'), isFalse);
      expect(find.text('1 selected · 3.0 MB'), findsOneWidget);
      // Nothing moves by it.
      expect(tester.getRect(square('Report.pdf')), before);
      // Its words tick it as well.
      await tester.tap(find.text('Report.pdf'));
      await tester.pumpAndSettle();
      expect(on(tester, 'Report.pdf'), isTrue);
      final sign = find.bySemanticsLabel('Show Report.pdf in full size');
      expect(sign, findsOneWidget);
      expect(tester.getSize(sign).shortestSide, greaterThanOrEqualTo(44));
      await tester.tap(sign);
      await tester.pumpAndSettle();
      expect(find.byType(ViewPage), findsOneWidget);
      await tester.tap(key('view-tick'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(on(tester, 'Report.pdf'), isFalse);
      await tester.tap(key('recent-next'));
      await tester.pumpAndSettle();
      expect(chosen!.map((f) => f.file.path), [photo.path]);
      semantics.dispose();
    });

    testWidgets('a name too long for its line keeps its end, which says the '
        'kind', (tester) async {
      app.current = app.current.copyWith(recentSquares: true);
      app.fakeShell.recent = RecentFound([
        file('/s/Camera/IMG_20261219_101500.jpg', at: now),
        file('/s/Documents/Invoice December 2026, final.pdf', at: now),
      ]);
      await open(tester, wordFont: true);
      final names = [
        for (final text in tester.widgetList<Text>(
          find.descendant(
            of: find.byType(ShortName),
            matching: find.byType(Text),
          ),
        ))
          text.data!,
      ];
      expect(names, hasLength(2));
      expect(names[0], matches(r'^IMG_.+…1500\.jpg$'));
      expect(names[1], matches(r'^Invoice.+…inal\.pdf$'));
    });

    testWidgets('three stand in a row in a computer\'s window', (tester) async {
      app.current = app.current.copyWith(recentSquares: true);
      six();
      await open(tester, desktop: true, size: const Size(1012, 775));
      final tops = {
        for (final name in ['IMG_2031.jpg', 'Plan.png', 'Report.pdf'])
          tester.getTopLeft(square(name)).dy,
      };
      expect(tops, hasLength(1));
    });

    testWidgets('three hundred are built as they come into view', (
      tester,
    ) async {
      app.current = app.current.copyWith(recentSquares: true);
      app.fakeShell.recent = RecentFound([
        for (var i = 0; i < 300; i++)
          file('/s/$i.txt', at: now.subtract(Duration(minutes: i))),
      ]);
      await open(tester);
      expect(tester.widgetList(find.byType(FileSquare)).length, lessThan(16));
      await tester.drag(find.byType(FileList), const Offset(0, -4000));
      await tester.pumpAndSettle();
      expect(find.text('0.txt'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('with nothing to list there is no such button', (tester) async {
      app.fakeShell.recent = const RecentFound([]);
      await open(tester);
      expect(find.byTooltip('Show as squares'), findsNothing);
    });
  });

  for (final (lang, squares) in [
    for (final lang in Lang.values)
      for (final squares in [false, true]) (lang, squares),
  ]) {
    for (final (size, scale, desktop) in [
      (const Size(320, 640), 1.0, false),
      (const Size(360, 740), 2.0, false),
      (const Size(420, 540), 1.0, true),
    ]) {
      testWidgets('in ${lang.code} at ${size.width.toInt()} wide, text '
          '×$scale, ${squares ? 'as squares' : 'as a list'}, every word is '
          'whole', (tester) async {
        app.current = app.current.copyWith(
          language: lang.code,
          recentSquares: squares,
        );
        app.fakeShell.recent = RecentFound([
          photo,
          report,
          film,
          old,
        ], closed: desktop ? const ['Desktop', 'Documents'] : const []);
        await open(
          tester,
          size: size,
          textScale: scale,
          desktop: desktop,
          wordFont: true,
        );
        expect(tester.takeException(), isNull);
        fit.wordsWhole(tester, 'nothing ticked');
        await tester.tap(find.byType(squares ? FileSquare : FileRow).first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        fit.wordsWhole(tester, 'one ticked');
        await fit.reachable(
          tester,
          key('recent-next'),
          size,
          'the button that goes on',
        );
      });
    }
  }
}

extension on Finder {
  /// The row this stands in.
  Finder get row => find.ancestor(of: this, matching: find.byType(FileRow));
}
