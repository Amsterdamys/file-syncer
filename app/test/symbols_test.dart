import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

  test('the symbols of the Tide screens', () {
    // From the design's own sheet.
    expect(boundsOf(Symbol.clipboard), const Rect.fromLTRB(5, 2.5, 19, 21.5));
    expect(boundsOf(Symbol.shield), const Rect.fromLTRB(4, 2, 20, 21.5));
    expect(boundsOf(Symbol.save), const Rect.fromLTRB(4, 3.5, 20.5, 20));
    // Drawn for the app in the same hand: an arrow is as long as the
    // design's arrows to the sides, and the keypad has its ten keys.
    expect(boundsOf(Symbol.arrowUp), const Rect.fromLTRB(6, 5, 18, 20));
    expect(boundsOf(Symbol.arrowDown), const Rect.fromLTRB(6, 4, 18, 19));
    expect(boundsOf(Symbol.keypad).center.dx, closeTo(12, 0.001));
    expect(boundsOf(Symbol.keypad).height, greaterThan(16));
  });

  testWidgets('the app\'s icon paints at the size asked for, and says '
      'nothing', (tester) async {
    for (final size in [16.0, 28.0, 32.0, 96.0]) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(child: AppIcon(size: size)),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(AppIcon)), Size(size, size));
      // Painting really happens when a picture is made of it.
      await tester.runAsync(
        () async =>
            (await tester
                    .renderObject<RenderRepaintBoundary>(
                      find.byType(RepaintBoundary).first,
                    )
                    .toImage())
                .dispose(),
      );
      expect(tester.takeException(), isNull);
    }
    expect(
      find.descendant(
        of: find.byType(AppIcon),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the app\'s icon is the white mark on the violet square, which '
      'grows deeper towards its lower right corner', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: RepaintBoundary(child: AppIcon(size: 64))),
      ),
    );
    late final ByteData bytes;
    await tester.runAsync(() async {
      final image = await tester
          .renderObject<RenderRepaintBoundary>(
            find.byType(RepaintBoundary).first,
          )
          .toImage();
      bytes = (await image.toByteData())!;
      image.dispose();
    });
    Color at(int x, int y) {
      final i = (y * 64 + x) * 4;
      return Color.fromARGB(
        bytes.getUint8(i + 3),
        bytes.getUint8(i),
        bytes.getUint8(i + 1),
        bytes.getUint8(i + 2),
      );
    }

    // The corner is outside the rounded square.
    expect(at(0, 0).a, 0);
    // Violet in both corners: more blue than red, more red than green. No
    // pink, where red is the most (Iris, the owner, 2026-12-27).
    final upper = at(12, 8);
    final lower = at(54, 56);
    for (final c in [upper, lower]) {
      expect(c.b, greaterThan(c.r));
      expect(c.r, greaterThan(c.g));
    }
    expect(lower.b, lessThan(upper.b));
    // The phone of the mark is all but white: (60..102, 110..196) of 256.
    final phone = at(19, 37);
    expect(phone.r, greaterThan(0.95));
    expect(phone.g, greaterThan(0.95));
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
