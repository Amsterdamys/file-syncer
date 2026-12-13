import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/symbols.dart';

void main() {
  for (final symbol in Symbol.values) {
    test('${symbol.name} is drawn inside its 24-unit box', () {
      final box = boundsOf(symbol);
      // A flat line (minus) has no height, so the box is not asked to
      // have an area.
      expect(box.width + box.height, greaterThan(0));
      expect(box.left, greaterThanOrEqualTo(0));
      expect(box.top, greaterThanOrEqualTo(0));
      expect(box.right, lessThanOrEqualTo(24));
      expect(box.bottom, lessThanOrEqualTo(24));
      // Not a speck in a corner either.
      expect(box.longestSide, greaterThanOrEqualTo(10));
    });
  }

  test('the new symbols have the design\'s shapes', () {
    expect(boundsOf(Symbol.minus), const Rect.fromLTRB(5, 12, 19, 12));
    expect(boundsOf(Symbol.stop), const Rect.fromLTWH(5, 5, 14, 14));
    expect(boundsOf(Symbol.chevronRight), const Rect.fromLTRB(9, 5, 16, 19));
    expect(boundsOf(Symbol.checkCircle), const Rect.fromLTWH(3, 3, 18, 18));
    expect(boundsOf(Symbol.image), const Rect.fromLTWH(3, 3, 18, 18));
    expect(boundsOf(Symbol.film), const Rect.fromLTWH(3, 4, 18, 16));
  });

  test('the tutorial\'s symbols: help, and what a film is played with', () {
    expect(boundsOf(Symbol.help), const Rect.fromLTWH(3, 3, 18, 18));
    expect(boundsOf(Symbol.captions), const Rect.fromLTWH(3, 5, 18, 14));
    expect(boundsOf(Symbol.pause), const Rect.fromLTRB(6.5, 5, 17.5, 19));
    expect(boundsOf(Symbol.play), const Rect.fromLTRB(7, 4.5, 19, 19.5));
    // The speaker is the same with its sound on and off.
    expect(boundsOf(Symbol.sound).left, boundsOf(Symbol.soundOff).left);
    expect(boundsOf(Symbol.list).left, lessThan(6));
  });

  testWidgets('every symbol paints, at the size asked for', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Wrap(
          children: [
            for (final symbol in Symbol.values)
              SymbolIcon(symbol, size: 30, key: ValueKey(symbol)),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    for (final symbol in Symbol.values) {
      expect(tester.getSize(find.byKey(ValueKey(symbol))), const Size(30, 30));
    }
  });

  testWidgets('a symbol takes the colour of the icons around it', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: IconTheme(
          data: IconThemeData(color: Color(0xFF123456)),
          child: Column(
            children: [
              SymbolIcon(Symbol.file),
              SymbolIcon(Symbol.text, color: Color(0xFF654321)),
            ],
          ),
        ),
      ),
    );
    final painters = [
      for (final paint in tester.widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(SymbolIcon),
          matching: find.byType(CustomPaint),
        ),
      ))
        paint.painter! as SymbolPainter,
    ];
    expect(painters[0].color, const Color(0xFF123456));
    expect(painters[1].color, const Color(0xFF654321));
    expect(tester.getSize(find.byType(SymbolIcon).first), const Size(20, 20));
  });

  testWidgets('symbols say nothing to a screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Row(children: [SymbolIcon(Symbol.wifi), BrandMark()]),
      ),
    );
    expect(
      find.descendant(
        of: find.byType(SymbolIcon),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(BrandMark),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('the mark paints at the size asked for', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: BrandMark(size: 40)),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(BrandMark)), const Size(40, 40));
  });
}
