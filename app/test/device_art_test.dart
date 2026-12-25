import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/device_art.dart';
import 'package:screensync/src/line_art.dart';
import 'package:screensync_protocol/protocol.dart';

Widget host(Brightness brightness, Widget child) => MaterialApp(
  theme: appTheme(brightness),
  home: Scaffold(body: Center(child: child)),
);

LineArtPainter painterOf(WidgetTester tester) =>
    tester
            .widget<CustomPaint>(
              find.descendant(
                of: find.byType(DeviceArt),
                matching: find.byType(CustomPaint),
              ),
            )
            .painter!
        as LineArtPainter;

void main() {
  group('the pictures of the devices', () {
    test('each type has its drawing: a computer is a laptop, and a type '
        'that is not known a laptop with a phone before it', () {
      expect(deviceLineArt(DeviceType.phone), LineArt.phone);
      expect(deviceLineArt(DeviceType.tablet), LineArt.tablet);
      expect(deviceLineArt(DeviceType.pc), LineArt.laptop);
      expect(deviceLineArt(DeviceType.unknown), LineArt.devices);
    });

    for (final brightness in Brightness.values) {
      for (final type in DeviceType.values) {
        testWidgets('${type.name} is a line drawing in the accent, in a box '
            'two thirds as high as wide, ${brightness.name}', (tester) async {
          for (final width in [24.0, 38.0, 44.0, 72.0, 96.0, 192.0]) {
            await tester.pumpWidget(
              host(brightness, DeviceArt(type, width: width)),
            );
            expect(
              tester.getSize(find.byType(DeviceArt)),
              Size(width, width * 2 / 3),
            );
            // The drawing is as high as the box, in its middle.
            final drawing = find.byType(LineArtIcon);
            expect(tester.getSize(drawing), Size(width * 2 / 3, width * 2 / 3));
            expect(
              tester.getCenter(drawing).dx,
              closeTo(tester.getCenter(find.byType(DeviceArt)).dx, 0.01),
            );
            expect(tester.takeException(), isNull);
          }
          final p = brightness == Brightness.dark
              ? Palette.dark
              : Palette.light;
          expect(painterOf(tester).kind, deviceLineArt(type));
          expect(painterOf(tester).color, p.accent);
        });
      }
    }

    testWidgets('a device that is not there is drawn in the quiet colour', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          Brightness.light,
          const DeviceArt(DeviceType.phone, width: 96, away: true),
        ),
      );
      expect(painterOf(tester).color, Palette.light.muted);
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
