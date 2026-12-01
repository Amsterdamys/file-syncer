import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';

/// How much two colours differ in brightness, as the accessibility rules
/// measure it: 1 (none) to 21 (black on white).
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final light = la > lb ? la : lb;
  final dark = la > lb ? lb : la;
  return (light + 0.05) / (dark + 0.05);
}

void main() {
  test('the light colours are the design\'s', () {
    const p = Palette.light;
    expect(p.paper, const Color(0xFFF8F6F1));
    expect(p.surface, const Color(0xFFFFFEFA));
    expect(p.ink, const Color(0xFF19283B));
    expect(p.muted, const Color(0xFF596371));
    expect(p.line, const Color(0xFFD8DAD7));
    expect(p.accent, const Color(0xFFAC3E17));
    expect(p.night, const Color(0xFF19283B));
    expect(p.onNight, const Color(0xFFFFF8EC));
    expect(p.orange, const Color(0xFFFF9B63));
    expect(p.good, const Color(0xFF27664D));
    expect(p.danger, const Color(0xFFA33436));
  });

  test('the dark colours are the design\'s', () {
    const p = Palette.dark;
    expect(p.paper, const Color(0xFF19212D));
    expect(p.surface, const Color(0xFF222E3B));
    expect(p.ink, const Color(0xFFF3F1E9));
    expect(p.muted, const Color(0xFFB1BCC8));
    expect(p.line, const Color(0xFF42505C));
    expect(p.accent, const Color(0xFFFFA877));
    expect(p.night, const Color(0xFF142237));
    expect(p.onNight, const Color(0xFFFFF8EC));
    expect(p.orange, const Color(0xFFFF9B63));
    expect(p.good, const Color(0xFF9ED9B9));
    expect(p.danger, const Color(0xFFFFACAB));
  });

  for (final (name, p) in [('light', Palette.light), ('dark', Palette.dark)]) {
    test('$name: text can be read on every background it sits on', () {
      for (final background in [p.paper, p.surface, p.soft, p.tint]) {
        expect(contrast(p.ink, background), greaterThanOrEqualTo(4.5));
        expect(contrast(p.muted, background), greaterThanOrEqualTo(4.5));
      }
      for (final background in [p.paper, p.surface]) {
        expect(contrast(p.accent, background), greaterThanOrEqualTo(4.5));
        expect(contrast(p.good, background), greaterThanOrEqualTo(4.5));
        expect(contrast(p.danger, background), greaterThanOrEqualTo(4.5));
      }
      expect(contrast(p.onNight, p.night), greaterThanOrEqualTo(4.5));
      expect(contrast(p.onAccent, p.accent), greaterThanOrEqualTo(4.5));
      expect(contrast(p.paper, p.ink), greaterThanOrEqualTo(4.5));
    });

    test('$name: the mixed colours are solid', () {
      expect(p.soft.a, 1.0);
      expect(p.tint.a, 1.0);
    });
  }

  test('the theme carries the palette of its brightness', () {
    final light = appTheme(Brightness.light);
    final dark = appTheme(Brightness.dark);
    expect(light.extension<Palette>(), Palette.light);
    expect(dark.extension<Palette>(), Palette.dark);
    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(light.scaffoldBackgroundColor, Palette.light.paper);
    expect(dark.scaffoldBackgroundColor, Palette.dark.paper);
    expect(light.colorScheme.primary, Palette.light.accent);
    expect(light.colorScheme.error, Palette.light.danger);
  });

  testWidgets('Palette.of finds the palette of the screen', (tester) async {
    late Palette found;
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.dark),
        home: Builder(
          builder: (context) {
            found = Palette.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(found, Palette.dark);
  });

  testWidgets('the route picture is part of the app', (tester) async {
    final data = await rootBundle.load(kRouteAsset);
    expect(data.lengthInBytes, greaterThan(1000));
  });

  testWidgets('a heading grows with the system\'s text, but by no more than '
      'a third', (tester) async {
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (system, heading) in [(1.0, 10.0), (1.15, 11.5), (2.0, 13.0)]) {
      tester.platformDispatcher.textScaleFactorTestValue = system;
      late TextScaler scaler;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              scaler = headingScaler(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(scaler.scale(10), closeTo(heading, 0.001), reason: '$system');
    }
  });
}
