import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/symbols.dart';

Widget on({required bool phone, required Widget child, double? width}) =>
    Device(
      phone: phone,
      child: MaterialApp(
        theme: appTheme(Brightness.light),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: SingleChildScrollView(child: child),
            ),
          ),
        ),
      ),
    );

void size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The symbols drawn inside the widgets [finder] finds.
List<Symbol> symbolsIn(WidgetTester tester, Finder finder) => [
  for (final icon in tester.widgetList<SymbolIcon>(
    find.descendant(of: finder, matching: find.byType(SymbolIcon)),
  ))
    icon.symbol,
];

void main() {
  group('TransferBar', () {
    Widget bar(bool phone, double fraction) => on(
      phone: phone,
      width: 300,
      child: TransferBar(fraction: fraction, color: Colors.blue),
    );

    for (final phone in [true, false]) {
      final where = phone ? 'a phone' : 'a computer';

      testWidgets('on $where: a bar as far as the transfer is', (tester) async {
        await tester.pumpWidget(bar(phone, 0.42));
        final track = tester.getRect(find.byType(TransferBar));
        final filled = tester.getRect(
          find.byKey(const ValueKey('transfer-bar-fill')),
        );
        expect(filled.left, track.left);
        expect(filled.width / track.width, closeTo(0.42, 0.005));
        expect(track.height, lessThanOrEqualTo(6));
      });

      testWidgets('on $where: a bar that is full or empty stays inside its '
          'track', (tester) async {
        for (final fraction in [0.0, 1.0, 1.7, -0.3]) {
          await tester.pumpWidget(bar(phone, fraction));
          final track = tester.getRect(find.byType(TransferBar));
          final filled = tester.getRect(
            find.byKey(const ValueKey('transfer-bar-fill')),
          );
          expect(
            filled.width,
            closeTo(track.width * fraction.clamp(0, 1), 0.5),
          );
          expect(tester.takeException(), isNull);
        }
      });
    }
  });

  group('Masthead', () {
    testWidgets('shows the app\'s name and what is put at its end', (
      tester,
    ) async {
      size(tester, const Size(390, 844));
      await tester.pumpWidget(
        on(phone: true, child: const Masthead(trailing: Text('gear'))),
      );
      expect(find.text('File Syncer'), findsOneWidget);
      // The app's icon on its gradient, before the name.
      expect(find.byType(AppIcon), findsOneWidget);
      expect(tester.getSize(find.byType(AppIcon)), const Size(32, 32));
      expect(
        tester.getRect(find.byType(AppIcon)).right,
        lessThan(tester.getTopLeft(find.text('File Syncer')).dx),
      );
      expect(find.text('gear'), findsOneWidget);
      final name = tester.widget<Text>(find.text('File Syncer')).style!;
      expect(name.fontSize, 19);
      expect(name.fontWeight, FontWeight.w700);
    });

    testWidgets('with a way back it is the top of an inner page: the arrow '
        'in its white square, and the app\'s name', (tester) async {
      var back = 0;
      size(tester, const Size(390, 844));
      await tester.pumpWidget(
        on(
          phone: true,
          child: Masthead(backLabel: 'Back', onBack: () => back++),
        ),
      );
      expect(find.text('File Syncer'), findsOneWidget);
      expect(find.byType(AppIcon), findsNothing);
      expect(
        tester.widget<BarButton>(find.byType(BarButton)).symbol,
        Symbol.arrowLeft,
      );
      final arrow = tester.getRect(find.byTooltip('Back'));
      expect(arrow.size, const Size(44, 44));
      // The whole of its box stands inside the bar, so a tap anywhere in it
      // goes back.
      expect(arrow.left, 0);
      expect(
        tester.getSize(find.byType(Masthead)).height,
        greaterThanOrEqualTo(58),
      );
      final name = tester.widget<Text>(find.text('File Syncer')).style!;
      expect(name.fontSize, 19);
      expect(name.fontWeight, FontWeight.w700);
      await tester.tap(find.byTooltip('Back'));
      expect(back, 1);
    });
  });

  group('BarButton', () {
    Future<void> pumpButton(
      WidgetTester tester, {
      required bool phone,
      bool showLabel = false,
      Brightness brightness = Brightness.light,
      VoidCallback? onPressed,
    }) => tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          theme: appTheme(brightness, desktop: !phone),
          home: Scaffold(
            body: Center(
              child: BarButton(
                symbol: Symbol.settings,
                label: 'Settings',
                showLabel: showLabel,
                onPressed: onPressed ?? () {},
              ),
            ),
          ),
        ),
      ),
    );

    ButtonStyle styleOf(WidgetTester tester) => tester
        .widget<ButtonStyleButton>(
          find.descendant(
            of: find.byType(BarButton),
            matching: find.bySubtype<ButtonStyleButton>(),
          ),
        )
        .style!;

    for (final brightness in Brightness.values) {
      testWidgets('on a phone it is a 44 square of the surface with a '
          'hairline, rounded 15, over the card\'s shadow, ${brightness.name}', (
        tester,
      ) async {
        var taps = 0;
        await pumpButton(
          tester,
          phone: true,
          brightness: brightness,
          onPressed: () => taps++,
        );
        final p = brightness == Brightness.dark ? Palette.dark : Palette.light;
        expect(tester.getSize(find.byType(BarButton)), const Size(44, 44));
        final style = styleOf(tester);
        expect(style.backgroundColor!.resolve({}), p.surface);
        expect(style.side!.resolve({}), BorderSide(color: p.line));
        expect(
          style.shape!.resolve({}),
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        );
        final shadow =
            tester
                    .widget<DecoratedBox>(
                      find
                          .descendant(
                            of: find.byType(BarButton),
                            matching: find.byType(DecoratedBox),
                          )
                          .first,
                    )
                    .decoration
                as BoxDecoration;
        expect(shadow.boxShadow, p.shade);
        expect(shadow.borderRadius, BorderRadius.circular(15));
        // The words are its tooltip, not drawn.
        expect(find.text('Settings'), findsNothing);
        await tester.tap(find.byTooltip('Settings'));
        expect(taps, 1);
      });
    }

    for (final (edge, name) in [
      (BarEdge.start, 'start'),
      (BarEdge.end, 'end'),
    ]) {
      testWidgets('on a phone a button at the $name of a bar answers a '
          'finger on 48 by 48, and is drawn 44 square at that edge: the '
          'room it gains lies in the gap beside it', (tester) async {
        var taps = 0;
        await tester.pumpWidget(
          Device(
            phone: true,
            child: MaterialApp(
              theme: appTheme(Brightness.light),
              home: Scaffold(
                body: Center(
                  child: BarButton(
                    symbol: Symbol.settings,
                    label: 'Settings',
                    edge: edge,
                    onPressed: () => taps++,
                  ),
                ),
              ),
            ),
          ),
        );
        final whole = tester.getRect(find.byType(BarButton));
        expect(whole.size, const Size(48, 48));
        final drawn = tester.getRect(
          find.descendant(
            of: find.byType(BarButton),
            matching: find.bySubtype<ButtonStyleButton>(),
          ),
        );
        expect(drawn.size, const Size(44, 44));
        expect(drawn.center.dy, whole.center.dy);
        if (edge == BarEdge.start) {
          expect(drawn.left, whole.left);
        } else {
          expect(drawn.right, whole.right);
        }
        // A finger in the gained room, outside what is drawn.
        final beside = edge == BarEdge.start
            ? Offset(whole.right - 1, whole.center.dy)
            : Offset(whole.left + 1, whole.center.dy);
        await tester.tapAt(beside);
        expect(taps, 1);
        await tester.tapAt(Offset(whole.center.dx, whole.top + 1));
        expect(taps, 2);
      });
    }

    testWidgets('in a computer\'s window an edge changes nothing: a pointer '
        'needs no more room', (tester) async {
      await tester.pumpWidget(
        Device(
          phone: false,
          child: MaterialApp(
            theme: appTheme(Brightness.light, desktop: true),
            home: Scaffold(
              body: Center(
                child: BarButton(
                  symbol: Symbol.settings,
                  label: 'Settings',
                  edge: BarEdge.end,
                  onPressed: () {},
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byType(BarButton)), const Size(36, 36));
    });

    testWidgets('on a computer it is 36 high, rounded 12, and can show its '
        'words beside the symbol', (tester) async {
      var taps = 0;
      await pumpButton(tester, phone: false);
      expect(tester.getSize(find.byType(BarButton)), const Size(36, 36));
      await pumpButton(
        tester,
        phone: false,
        showLabel: true,
        onPressed: () => taps++,
      );
      final box = tester.getRect(find.byType(BarButton));
      expect(box.height, 36);
      expect(box.width, greaterThan(60));
      expect(
        styleOf(tester).shape!.resolve({}),
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      );
      final symbol = tester.getRect(find.byType(SymbolIcon));
      expect(
        symbol.right,
        lessThan(tester.getRect(find.text('Settings')).left),
      );
      await tester.tap(find.text('Settings'));
      expect(taps, 1);
    });

    testWidgets('the keyboard\'s focus shows as a ring in the accent', (
      tester,
    ) async {
      await pumpButton(tester, phone: false, showLabel: true);
      expect(
        styleOf(tester).side!.resolve({WidgetState.focused}),
        anyOf(
          BorderSide(color: Palette.light.accent, width: 2),
          BorderSide(color: Palette.light.line),
        ),
      );
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      await tester.pump();
      expect(
        styleOf(tester).side!.resolve({WidgetState.focused}),
        BorderSide(color: Palette.light.accent, width: 2),
      );
    });
  });

  group('BarBrand', () {
    testWidgets('is the icon and the name; with no room for the name the '
        'icon alone, with none for the icon nothing', (tester) async {
      Future<void> at(double width, {bool phone = false}) => tester.pumpWidget(
        Device(
          phone: phone,
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(width: width, child: const BarBrand()),
              ),
            ),
          ),
        ),
      );
      await at(300);
      expect(tester.getSize(find.byType(AppIcon)), const Size(28, 28));
      expect(find.text('File Syncer'), findsOneWidget);
      expect(tester.widget<Text>(find.text('File Syncer')).style!.fontSize, 16);
      await at(300, phone: true);
      expect(tester.getSize(find.byType(AppIcon)), const Size(32, 32));
      await at(40);
      expect(find.byType(AppIcon), findsOneWidget);
      expect(find.text('File Syncer'), findsNothing);
      expect(tester.takeException(), isNull);
      await at(20);
      expect(find.byType(AppIcon), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a name that nearly fits is drawn a little smaller, whole; '
        'one that would have to be much smaller is cut short', (tester) async {
      Future<void> at(double room) => tester.pumpWidget(
        Device(
          phone: false,
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(width: 28 + 8 + room, child: const BarBrand()),
              ),
            ),
          ),
        ),
      );
      final fitted = find.descendant(
        of: find.byType(BarBrand),
        matching: find.byType(FittedBox),
      );
      // In the test font the eleven letters are 16 wide each: 176.
      await at(176);
      expect(fitted, findsNothing);
      expect(tester.getSize(find.text('File Syncer')).width, 176);
      // Room for most of it: all of it, smaller.
      await at(150);
      expect(fitted, findsOneWidget);
      expect(tester.getSize(fitted).width, lessThanOrEqualTo(150));
      expect(
        tester
            .renderObject<RenderParagraph>(find.text('File Syncer'))
            .didExceedMaxLines,
        isFalse,
      );
      // Far too little: cut short at its own size, as before.
      await at(100);
      expect(fitted, findsNothing);
      expect(
        tester
            .renderObject<RenderParagraph>(find.text('File Syncer'))
            .didExceedMaxLines,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('AuxPage', () {
    Widget whole(Widget page) => Device(
      phone: true,
      child: MaterialApp(theme: appTheme(Brightness.light), home: page),
    );

    Future<void> pumpPage(WidgetTester tester, Size screen) async {
      size(tester, screen);
      await tester.pumpWidget(
        whole(
          AuxPage(
            title: 'Settings',
            backLabel: 'Back',
            onBack: () {},
            body: const [Text('one'), Text('two')],
          ),
        ),
      );
    }

    testWidgets('the way back, the big title, then the body', (tester) async {
      await pumpPage(tester, const Size(390, 844));
      final nav = tester.getTopLeft(find.text('File Syncer')).dy;
      final title = tester.getTopLeft(find.text('Settings')).dy;
      final one = tester.getTopLeft(find.text('one')).dy;
      expect(title, greaterThan(nav));
      expect(one, greaterThan(title));
      final style = tester.widget<Text>(find.text('Settings')).style!;
      // `clamp(28px, 7.8cqw, 36px)` of the screen's width.
      expect(style.fontSize, closeTo(390 * 0.078, 0.01));
      expect(style.fontWeight, FontWeight.w700);
      expect(tester.getTopLeft(find.text('Settings')).dx, 23);
    });

    testWidgets('at 320 the title is 28 and on a tablet the page is 720 wide '
        '(kPageWidth) with 23 on each side', (tester) async {
      await pumpPage(tester, const Size(320, 568));
      expect(tester.widget<Text>(find.text('Settings')).style!.fontSize, 28);
      await pumpPage(tester, const Size(1024, 1366));
      expect(tester.widget<Text>(find.text('Settings')).style!.fontSize, 36);
      expect(
        tester.getTopLeft(find.text('Settings')).dx,
        (1024 - kPageWidth) / 2 + 23,
      );
    });

    testWidgets('the arrow answers across all of its 44 square, near its left '
        'edge too', (tester) async {
      var back = 0;
      size(tester, const Size(390, 844));
      await tester.pumpWidget(
        whole(
          AuxPage(
            title: 'Settings',
            backLabel: 'Back',
            onBack: () => back++,
            body: const [],
          ),
        ),
      );
      final arrow = tester.getRect(find.byTooltip('Back'));
      // It starts where the page's cards do.
      expect(arrow.left, 23);
      expect(arrow.width, 44);
      var taps = 0;
      for (final x in [
        arrow.left + 1,
        arrow.left + 5,
        arrow.left + 9,
        arrow.left + 22,
        arrow.right - 1,
      ]) {
        await tester.tapAt(Offset(x, arrow.center.dy));
        expect(back, ++taps, reason: 'a tap at x = $x');
      }
    });

    testWidgets('a long body scrolls, the way back stays', (tester) async {
      size(tester, const Size(320, 400));
      await tester.pumpWidget(
        whole(
          AuxPage(
            title: 'Settings',
            backLabel: 'Back',
            onBack: () {},
            body: [for (var i = 0; i < 30; i++) Text('row $i')],
          ),
        ),
      );
      expect(find.text('row 29').hitTestable(), findsNothing);
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -3000),
      );
      await tester.pump();
      expect(find.text('row 29').hitTestable(), findsOneWidget);
      expect(find.byTooltip('Back').hitTestable(), findsOneWidget);
    });
  });
  group('something that opens when pressed', () {
    Future<List<String>> pump(WidgetTester tester) async {
      final opened = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light),
          home: Scaffold(
            body: Column(
              children: [
                TextButton(onPressed: () {}, child: const Text('before')),
                Openable(
                  radius: 13,
                  onOpen: () => opened.add('row'),
                  child: const SizedBox(
                    key: ValueKey('row'),
                    width: 200,
                    height: 44,
                    child: Text('Beach.jpg'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return opened;
    }

    BoxDecoration ringOf(WidgetTester tester) =>
        tester
                .widget<DecoratedBox>(
                  find.descendant(
                    of: find.byType(Openable),
                    matching: find.byType(DecoratedBox),
                  ),
                )
                .decoration
            as BoxDecoration;

    testWidgets('a tap opens it', (tester) async {
      final opened = await pump(tester);
      await tester.tap(find.text('Beach.jpg'));
      expect(opened, ['row']);
    });

    testWidgets('Tab reaches it, a ring shows where the keyboard is, and '
        'Enter and Space open it', (tester) async {
      final opened = await pump(tester);
      expect(ringOf(tester).border, isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(
        Focus.of(tester.element(find.byKey(const ValueKey('row')))).hasFocus,
        isTrue,
      );
      final p = Palette.of(tester.element(find.byType(Openable)));
      expect(ringOf(tester).border, Border.all(color: p.ink, width: 2));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(opened, ['row', 'row']);
    });
  });

  group('how far a page stands from the sides', () {
    Future<double> gutterAt(
      WidgetTester tester,
      double width, {
      double height = 900,
    }) async {
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late double gutter;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              gutter = pageGutter(context);
              return const SizedBox();
            },
          ),
        ),
      );
      return gutter;
    }

    testWidgets('on a phone: as before', (tester) async {
      expect(await gutterAt(tester, 320), 15);
      expect(await gutterAt(tester, 390), 22);
      expect(await gutterAt(tester, 600), 30);
      expect(await gutterAt(tester, 720), 30);
    });

    testWidgets('a phone held sideways is wide too, but it is no tablet: its '
        'page fills the screen as before', (tester) async {
      expect(await gutterAt(tester, 874, height: 402), 30);
      expect(await gutterAt(tester, 932, height: 430), 30);
    });

    testWidgets('on a tablet the page keeps a width one can read, in the '
        'middle of the screen', (tester) async {
      expect(kPageWidth, 720);
      // What is left of the screen beside the page, and the page's own 30.
      expect(await gutterAt(tester, 744), 42);
      expect(await gutterAt(tester, 1024), 182);
      expect(await gutterAt(tester, 1366), 353);
    });
  });
}
