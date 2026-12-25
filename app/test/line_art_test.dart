import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/line_art.dart';

/// The colour of the pixel at [at] of what [finder]'s nearest repaint
/// boundary drew.
Future<Color> pixel(WidgetTester tester, Finder finder, Offset at) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.ancestor(of: finder, matching: find.byType(RepaintBoundary)).first,
  );
  late Color color;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final i = (at.dy.floor() * image.width + at.dx.floor()) * 4;
    color = Color.fromARGB(
      bytes.getUint8(i + 3),
      bytes.getUint8(i),
      bytes.getUint8(i + 1),
      bytes.getUint8(i + 2),
    );
    image.dispose();
  });
  return color;
}

Widget host(Widget child) => Directionality(
  textDirection: TextDirection.ltr,
  child: Center(child: RepaintBoundary(child: child)),
);

void main() {
  const blue = Color(0xFF1F57D6);

  test('every drawing stays inside its 24-unit box, lines and all', () {
    for (final kind in LineArt.values) {
      final box = lineArtBounds(kind).inflate(kLineArtStroke / 2);
      expect(box.left, greaterThanOrEqualTo(0), reason: kind.name);
      expect(box.top, greaterThanOrEqualTo(0), reason: kind.name);
      expect(box.right, lessThanOrEqualTo(24), reason: kind.name);
      expect(box.bottom, lessThanOrEqualTo(24), reason: kind.name);
    }
  });

  for (final kind in LineArt.values) {
    testWidgets('${kind.name} paints at every size in the colour given, and '
        'in no other', (tester) async {
      for (final size in [14.0, 24.0, 29.0, 40.0, 96.0]) {
        await tester.pumpWidget(
          host(LineArtIcon(kind, size: size, color: blue)),
        );
        expect(tester.getSize(find.byType(LineArtIcon)), Size(size, size));
        await pixel(tester, find.byType(LineArtIcon), Offset.zero);
        expect(tester.takeException(), isNull);
      }
      // Every pixel that is drawn at all is the one colour.
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byType(RepaintBoundary),
      );
      var drawn = 0;
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final bytes = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        for (var i = 0; i < image.width * image.height * 4; i += 4) {
          if (bytes.getUint8(i + 3) < 255) continue;
          drawn++;
          expect(bytes.getUint8(i), closeTo(0x1F, 2));
          expect(bytes.getUint8(i + 1), closeTo(0x57, 2));
          expect(bytes.getUint8(i + 2), closeTo(0xD6, 2));
        }
        image.dispose();
      });
      expect(drawn, greaterThan(50));
    });
  }

  testWidgets('what lies in front hides what lies behind, on any ground: '
      'the page behind the page of Files has no line where the front page '
      'is', (tester) async {
    await tester.pumpWidget(
      host(const LineArtIcon(LineArt.files, size: 96, color: blue)),
    );
    final art = find.byType(LineArtIcon);
    // The back page's right edge, at x = 15 of 24, where the front page
    // lies over it: nothing is drawn there, and nothing is filled.
    expect((await pixel(tester, art, const Offset(60, 48))).a, 0);
    // The back page's left edge, which nothing covers.
    expect((await pixel(tester, art, const Offset(16, 40))).a, 1);
    // Beside the pages: nothing.
    expect((await pixel(tester, art, const Offset(90, 8))).a, 0);
  });

  test('the lines do not grow with the drawing: 1.5 wide in a small one, '
      'a little more in a large one, and never more than 2.25', () {
    expect(lineArtStroke(16), 1.5);
    expect(lineArtStroke(20), 1.5);
    var last = 0.0;
    for (var size = 16.0; size <= 160; size += 2) {
      final wide = lineArtStroke(size);
      expect(wide, greaterThanOrEqualTo(last), reason: '$size');
      expect(wide, inInclusiveRange(1.5, 2.25), reason: '$size');
      last = wide;
    }
    // A card's drawing: far thinner than the 3.4 a scaled line had.
    expect(lineArtStroke(54), lessThan(2.3));
  });

  testWidgets('a large drawing has thin lines: the foot of a laptop 96 '
      'large is a line some 2 wide, not 6', (tester) async {
    await tester.pumpWidget(
      host(const LineArtIcon(LineArt.laptop, size: 96, color: blue)),
    );
    final art = find.byType(LineArtIcon);
    // The foot lies at 18.8 of 24: 75.2 of 96.
    expect((await pixel(tester, art, const Offset(48, 75))).a, 1);
    expect((await pixel(tester, art, const Offset(48, 72))).a, 0);
    expect((await pixel(tester, art, const Offset(48, 78))).a, 0);
  });

  testWidgets('what lies in front has a little air round it: the line of '
      'the page behind stops short of the front page of Files', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(const LineArtIcon(LineArt.files, size: 96, color: blue)),
    );
    final art = find.byType(LineArtIcon);
    // The back page's foot lies at 17 of 24 (68 of 96) and the front
    // page's left edge at 8 of 24 (32 of 96).
    // (Its straight part begins at 24.8, after the corner.)
    expect((await pixel(tester, art, const Offset(26, 68))).a, 1);
    expect((await pixel(tester, art, const Offset(29.5, 68))).a, 0);
    expect((await pixel(tester, art, const Offset(32, 60))).a, 1);
  });

  testWidgets('a drawing says nothing to a screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(host(const LineArtIcon(LineArt.laptop)));
    expect(tester.getSemantics(find.byType(LineArtIcon)).label, isEmpty);
    handle.dispose();
  });
}
