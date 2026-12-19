import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/art.dart';
import 'package:screensync/src/design.dart';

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
        testWidgets('${kind.name} paints at every size in its own colours, '
            '${brightness.name}', (tester) async {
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
                  as ActionArtPainter;
          expect(painter.kind, kind);
          expect(painter.paints, same(ActionPaints.of(kind, brightness)));
        });
      }
    }

    test('the colours are the design\'s, light and dark', () {
      ActionPaints of(ActionKind kind, Brightness brightness) =>
          ActionPaints.of(kind, brightness);
      const light = Brightness.light;
      const dark = Brightness.dark;
      // Blue pages.
      expect(of(ActionKind.files, light).ink, const Color(0xFF40699E));
      expect(of(ActionKind.files, light).face, const Color(0xFFE0EEFF));
      expect(of(ActionKind.files, light).back, const Color(0xFFA6C7EC));
      expect(of(ActionKind.files, dark).ink, const Color(0xFFB0D6FF));
      expect(of(ActionKind.files, dark).face, const Color(0xFF424E74));
      expect(of(ActionKind.files, dark).back, const Color(0xFF617AA5));
      // Lilac bubbles.
      expect(of(ActionKind.text, light).ink, const Color(0xFF705299));
      expect(of(ActionKind.text, light).face, const Color(0xFFEEE5FF));
      expect(of(ActionKind.text, light).back, const Color(0xFFC8B5ED));
      expect(of(ActionKind.text, dark).ink, const Color(0xFFDFC7FF));
      expect(of(ActionKind.text, dark).face, const Color(0xFF584575));
      expect(of(ActionKind.text, dark).back, const Color(0xFF8061AA));
      // A landscape with its sun and a play badge.
      final media = of(ActionKind.media, light);
      expect(media.ink, const Color(0xFF426782));
      expect(media.face, const Color(0xFFD8EDFB));
      expect(media.back, const Color(0xFF93C6A4));
      expect(media.sun, const Color(0xFFFFCF6C));
      expect(media.sunRim, const Color(0xFFC58C33));
      expect(media.badge, const Color(0xFFFFFFFF));
      expect(media.play, const Color(0xFF426782));
      final mediaDark = of(ActionKind.media, dark);
      expect(mediaDark.ink, const Color(0xFFC0DDFA));
      expect(mediaDark.face, const Color(0xFF385778));
      expect(mediaDark.back, const Color(0xFF669D83));
      expect(mediaDark.sun, const Color(0xFFFFDA88));
      expect(mediaDark.sunRim, const Color(0xFFFFDA88));
      expect(mediaDark.badge, const Color(0xFF354466));
      expect(mediaDark.play, const Color(0xFFC0DDFA));
      // Mint pages with a clock.
      final recent = of(ActionKind.recent, light);
      expect(recent.ink, const Color(0xFF2E7671));
      expect(recent.face, const Color(0xFFDDF5EF));
      expect(recent.back, const Color(0xFF95D4C6));
      expect(recent.badge, const Color(0xFFFFFFFF));
      final recentDark = of(ActionKind.recent, dark);
      expect(recentDark.ink, const Color(0xFFAEEBDD));
      expect(recentDark.face, const Color(0xFF2F5C5E));
      expect(recentDark.back, const Color(0xFF4F8F86));
      expect(recentDark.badge, const Color(0xFF274650));
      // A butter-yellow folder.
      expect(of(ActionKind.folders, light).ink, const Color(0xFF95691F));
      expect(of(ActionKind.folders, light).face, const Color(0xFFFFE499));
      expect(of(ActionKind.folders, light).back, const Color(0xFFEEC36E));
      expect(of(ActionKind.folders, dark).ink, const Color(0xFFFFDB90));
      expect(of(ActionKind.folders, dark).face, const Color(0xFF846136));
      expect(of(ActionKind.folders, dark).back, const Color(0xFFA57A43));
    });

    test('every picture is drawn inside its 64-unit box, lines and all', () {
      for (final kind in ActionKind.values) {
        final box = actionArtBounds(kind).inflate(kSendArtStroke / 2);
        expect(box.left, greaterThanOrEqualTo(0), reason: kind.name);
        expect(box.top, greaterThanOrEqualTo(0), reason: kind.name);
        expect(box.right, lessThanOrEqualTo(64), reason: kind.name);
        expect(box.bottom, lessThanOrEqualTo(64), reason: kind.name);
      }
    });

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
