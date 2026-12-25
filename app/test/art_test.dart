import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/art.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/line_art.dart';

void main() {
  Widget host(Brightness brightness, Widget child) => MaterialApp(
    theme: appTheme(brightness),
    home: Center(child: RepaintBoundary(child: child)),
  );

  /// Makes a picture of what is shown, so that it is really painted.
  Future<void> paint(WidgetTester tester) => tester.runAsync(
    () async =>
        (await tester
                .renderObject<RenderRepaintBoundary>(
                  find.byType(RepaintBoundary).first,
                )
                .toImage())
            .dispose(),
  );

  for (final brightness in Brightness.values) {
    for (final kind in SendArtKind.values) {
      testWidgets('${kind.name} paints at every size, ${brightness.name}', (
        tester,
      ) async {
        final p = brightness == Brightness.dark ? Palette.dark : Palette.light;
        for (final size in [16.0, 39.0, 64.0, 80.0, 160.0]) {
          await tester.pumpWidget(
            host(brightness, SendArt(kind, size: size, color: p.fileInk)),
          );
          expect(tester.takeException(), isNull);
          expect(tester.getSize(find.byType(SendArt)), Size(size, size));
          await paint(tester);
          expect(tester.takeException(), isNull);
        }
      });
    }
  }

  testWidgets('each picture has its own name', (tester) async {
    const ink = Color(0xFF1454B6);
    expect(
      const SendArt.filesAndFolders(color: ink).kind,
      SendArtKind.filesAndFolders,
    );
    expect(const SendArt.folder(color: ink).kind, SendArtKind.filesAndFolders);
    expect(const SendArt.text(color: ink).kind, SendArtKind.text);
    expect(const SendArt.files(color: ink).kind, SendArtKind.files);
    expect(const SendArt.media(color: ink).kind, SendArtKind.media);
    expect(const SendArt.text(color: ink).size, 64);
  });

  test('every picture is drawn inside its 64-unit box, lines and all', () {
    for (final kind in SendArtKind.values) {
      final box = sendArtBounds(kind).inflate(kSendArtStroke / 2);
      expect(box.left, greaterThanOrEqualTo(0), reason: kind.name);
      expect(box.top, greaterThanOrEqualTo(0), reason: kind.name);
      expect(box.right, lessThanOrEqualTo(64), reason: kind.name);
      expect(box.bottom, lessThanOrEqualTo(64), reason: kind.name);
      expect(box.shortestSide, greaterThan(40), reason: kind.name);
    }
    expect(kSendArtStroke, 2.65);
  });

  testWidgets('the lines have the colour given, the fills are mixed from it '
      'and the ground', (tester) async {
    const ink = Color(0xFF1454B6);
    await tester.pumpWidget(
      host(Brightness.light, const SendArt.text(color: ink)),
    );
    final painter =
        tester
                .widget<CustomPaint>(
                  find.descendant(
                    of: find.byType(SendArt),
                    matching: find.byType(CustomPaint),
                  ),
                )
                .painter!
            as SendArtPainter;
    expect(painter.color, ink);
    // Without a ground, what the cards lie on.
    expect(painter.ground, Palette.light.surface);
    expect(painter.face, Color.lerp(painter.ground, ink, 0.06));
    expect(painter.back, Color.lerp(painter.ground, ink, 0.28));

    await tester.pumpWidget(
      host(
        Brightness.dark,
        const SendArt.text(color: ink, ground: Color(0xFF102030)),
      ),
    );
    expect(
      (tester
                  .widget<CustomPaint>(
                    find.descendant(
                      of: find.byType(SendArt),
                      matching: find.byType(CustomPaint),
                    ),
                  )
                  .painter!
              as SendArtPainter)
          .ground,
      const Color(0xFF102030),
    );
  });

  testWidgets('a picture says nothing to a screen reader', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      host(Brightness.light, const SendArt.files(color: Color(0xFF1454B6))),
    );
    expect(
      find.descendant(
        of: find.byType(SendArt),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  group('the pictures of Home\'s cards', () {
    test('the cards stand in the design\'s order, after the one for recent '
        'files', () {
      expect(ActionKind.values, [
        ActionKind.recent,
        ActionKind.files,
        ActionKind.text,
        ActionKind.media,
        ActionKind.folders,
      ]);
    });

    for (final brightness in Brightness.values) {
      for (final kind in ActionKind.values) {
        testWidgets('${kind.name} paints at every size as a line drawing in '
            'the accent, ${brightness.name}', (tester) async {
          for (final size in [16.0, 43.0, 54.0, 68.0, 160.0]) {
            await tester.pumpWidget(
              host(brightness, ActionArt(kind, size: size)),
            );
            await tester.pumpAndSettle();
            expect(tester.getSize(find.byType(ActionArt)), Size(size, size));
            await paint(tester);
            expect(tester.takeException(), isNull);
          }
          final painter =
              tester
                      .widget<CustomPaint>(
                        find.descendant(
                          of: find.byType(ActionArt),
                          matching: find.byType(CustomPaint),
                        ),
                      )
                      .painter!
                  as LineArtPainter;
          expect(painter.kind.name, kind.name);
          // One colour for all five: the pastel pictures are gone.
          final p = brightness == Brightness.dark
              ? Palette.dark
              : Palette.light;
          expect(painter.color, p.accent);
        });
      }
    }

    testWidgets('a picture says nothing to a screen reader', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        host(Brightness.light, const ActionArt(ActionKind.media)),
      );
      expect(tester.getSemantics(find.byType(ActionArt)).label, isEmpty);
      handle.dispose();
    });
  });
}
