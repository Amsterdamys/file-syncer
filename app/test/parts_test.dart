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

    testWidgets('with a title it is the top of an inner page', (tester) async {
      var back = 0;
      await tester.pumpWidget(
        on(
          phone: true,
          child: Masthead(
            title: 'Settings',
            backLabel: 'Back',
            onBack: () => back++,
          ),
        ),
      );
      expect(find.text('Settings'), findsOneWidget);
      expect(find.byType(BrandMark), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      expect(back, 1);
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
