import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/device_art.dart';
import 'package:screensync_protocol/protocol.dart';

Widget host(Brightness brightness, Widget child) => MaterialApp(
  theme: appTheme(brightness),
  home: Scaffold(
    body: Center(child: RepaintBoundary(child: child)),
  ),
);

/// The colour in the middle of the pixel at ([x], [y]) of what [finder]'s
/// nearest repaint boundary drew, in the picture's own units.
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

void main() {
  group('the pictures of the devices', () {
    test('each type has its picture, and a type that is not known the '
        'one of a monitor with a phone', () {
      expect(DeviceArtKind.of(DeviceType.phone), DeviceArtKind.phone);
      expect(DeviceArtKind.of(DeviceType.tablet), DeviceArtKind.tablet);
      expect(DeviceArtKind.of(DeviceType.pc), DeviceArtKind.monitor);
      expect(DeviceArtKind.of(DeviceType.unknown), DeviceArtKind.generic);
    });

    test('the colours of the screens are the design\'s, light and dark', () {
      final light = DevicePaints.of(Brightness.light);
      final dark = DevicePaints.of(Brightness.dark);
      expect(light.deep, const Color(0xFF392977));
      expect(light.mid, const Color(0xFF8452CE));
      expect(light.light, const Color(0xFFD5C5FF));
      expect(light.halo, const Color(0xFFFFFFFF));
      expect(dark.deep, const Color(0xFF543395));
      expect(dark.mid, const Color(0xFFA578ED));
      expect(dark.light, const Color(0xFFDFD1FF));
      expect(dark.halo, const Color(0xFF222131));
    });

    test('every picture is drawn inside its 96 by 64 box', () {
      for (final kind in DeviceArtKind.values) {
        final box = deviceArtBounds(kind);
        expect(box.left, greaterThanOrEqualTo(0), reason: kind.name);
        expect(box.top, greaterThanOrEqualTo(0), reason: kind.name);
        expect(box.right, lessThanOrEqualTo(96), reason: kind.name);
        expect(box.bottom, lessThanOrEqualTo(64), reason: kind.name);
      }
    });

    for (final brightness in Brightness.values) {
      for (final type in DeviceType.values) {
        testWidgets('${type.name} paints at every size, ${brightness.name}', (
          tester,
        ) async {
          for (final width in [24.0, 38.0, 44.0, 72.0, 96.0, 192.0]) {
            await tester.pumpWidget(
              host(brightness, DeviceArt(type, width: width)),
            );
            expect(
              tester.getSize(find.byType(DeviceArt)),
              Size(width, width * 2 / 3),
            );
            // Into a real picture: a wrong path or gradient throws here.
            await pixel(tester, find.byType(DeviceArt), Offset.zero);
            expect(tester.takeException(), isNull);
          }
          final painter =
              tester
                      .widget<CustomPaint>(
                        find.descendant(
                          of: find.byType(DeviceArt),
                          matching: find.byType(CustomPaint),
                        ),
                      )
                      .painter!
                  as DeviceArtPainter;
          expect(painter.kind, DeviceArtKind.of(type));
          expect(painter.paints, same(DevicePaints.of(brightness)));
        });
      }
    }

    testWidgets('a phone is a dark body with a violet screen in the middle '
        'of the box, and nothing at its sides', (tester) async {
      await tester.pumpWidget(
        host(Brightness.light, const DeviceArt(DeviceType.phone, width: 96)),
      );
      final art = find.byType(DeviceArt);
      // Beside the phone: nothing.
      expect((await pixel(tester, art, const Offset(10, 30))).a, 0);
      expect((await pixel(tester, art, const Offset(86, 30))).a, 0);
      // Its frame.
      expect(
        await pixel(tester, art, const Offset(34.2, 30)),
        const Color(0xFF1A2032),
      );
      // Its screen: violet, not grey, not dark.
      final screen = await pixel(tester, art, const Offset(48, 16));
      expect(screen.a, 1);
      expect(screen.b, greaterThan(screen.g));
      expect(screen.b, greaterThan(0.4));
    });

    testWidgets('a monitor fills the width; the picture for a type that '
        'is not known has a phone before the monitor', (tester) async {
      await tester.pumpWidget(
        host(Brightness.light, const DeviceArt(DeviceType.pc, width: 96)),
      );
      final art = find.byType(DeviceArt);
      expect(
        await pixel(tester, art, const Offset(13, 26)),
        const Color(0xFF1A2032),
      );
      // Where the generic picture has its phone, the monitor has screen.
      final there = await pixel(tester, art, const Offset(6, 40));
      expect(there.a, 0);
      await tester.pumpWidget(
        host(Brightness.light, const DeviceArt(DeviceType.unknown, width: 96)),
      );
      expect(
        await pixel(tester, art, const Offset(6, 40)),
        const Color(0xFF1A2032),
      );
    });

    testWidgets('a device that is not there is drawn paler', (tester) async {
      await tester.pumpWidget(
        host(Brightness.light, const DeviceArt(DeviceType.phone, width: 96)),
      );
      final art = find.byType(DeviceArt);
      final there = await pixel(tester, art, const Offset(48, 16));
      await tester.pumpWidget(
        host(
          Brightness.light,
          const DeviceArt(DeviceType.phone, width: 96, away: true),
        ),
      );
      final away = await pixel(tester, art, const Offset(48, 16));
      double spread(Color c) =>
          [c.r, c.g, c.b].reduce((a, b) => a > b ? a : b) -
          [c.r, c.g, c.b].reduce((a, b) => a < b ? a : b);
      expect(spread(away), lessThan(spread(there)));
    });

    testWidgets('a picture says nothing to a screen reader', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        host(Brightness.light, const DeviceArt(DeviceType.tablet)),
      );
      expect(tester.getSemantics(find.byType(DeviceArt)).label, isEmpty);
      handle.dispose();
    });
  });
}
