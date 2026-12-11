import 'package:flutter/material.dart';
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
      expect(find.byType(BrandMark), findsOneWidget);
      expect(find.text('gear'), findsOneWidget);
    });

    testWidgets('with a way back it is the top of an inner page: the arrow '
        'and the app\'s name, a line under them', (tester) async {
      var back = 0;
      size(tester, const Size(390, 844));
      await tester.pumpWidget(
        on(
          phone: true,
          child: Masthead(backLabel: 'Back', onBack: () => back++),
        ),
      );
      expect(find.text('File Syncer'), findsOneWidget);
      expect(find.byType(BrandMark), findsNothing);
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
      expect(name.fontSize, 14);
      expect(name.fontWeight, FontWeight.w600);
      await tester.tap(find.byTooltip('Back'));
      expect(back, 1);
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
      expect(arrow.left, 13);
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
