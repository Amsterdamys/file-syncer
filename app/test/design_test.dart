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
  test('mobileLight has the design\'s colours', () {
    const p = Palette.mobileLight;
    expect(p.paper, const Color(0xFFF7F7F4));
    expect(p.bar, const Color(0xFFFFFFFF));
    expect(p.surface, const Color(0xFFFFFFFF));
    expect(p.soft, const Color(0xFFF1F1F5));
    expect(p.ink, const Color(0xFF181C26));
    expect(p.muted, const Color(0xFF596172));
    expect(p.line, const Color(0xFFD9DCE2));
    expect(p.accent, const Color(0xFF5046BD));
    expect(p.onAccent, const Color(0xFFFFFFFF));
    expect(p.tint, const Color(0xFFEEEDFF));
    expect(p.good, const Color(0xFF097256));
    expect(p.warning, const Color(0xFF87500B));
    expect(p.danger, const Color(0xFFAF323C));
    expect(p.goodSoft, const Color(0xFFE7F4EF));
    expect(p.warningSoft, const Color(0xFFFFF2D9));
    expect(p.dangerSoft, const Color(0xFFFFF0F0));
    expect(p.night, const Color(0xFF19283B));
    expect(p.onNight, const Color(0xFFFFF8EC));
    expect(p.orange, const Color(0xFFFF9B63));
  });

  test('mobileDark has the design\'s colours', () {
    const p = Palette.mobileDark;
    expect(p.paper, const Color(0xFF181A21));
    expect(p.bar, const Color(0xFF21242D));
    expect(p.surface, const Color(0xFF21242D));
    expect(p.soft, const Color(0xFF2B2E38));
    expect(p.ink, const Color(0xFFF3F2F8));
    expect(p.muted, const Color(0xFFB3B6C6));
    expect(p.line, const Color(0xFF424550));
    expect(p.accent, const Color(0xFFB0A6FF));
    expect(p.onAccent, const Color(0xFF211C3B));
    expect(p.tint, const Color(0xFF35314F));
    expect(p.good, const Color(0xFF83DBB9));
    expect(p.warning, const Color(0xFFF1C278));
    expect(p.danger, const Color(0xFFFF9CA6));
    expect(p.goodSoft, const Color(0xFF203B34));
    expect(p.warningSoft, const Color(0xFF423621));
    expect(p.dangerSoft, const Color(0xFF432A31));
    expect(p.night, const Color(0xFF142237));
    expect(p.onNight, const Color(0xFFFFF8EC));
    expect(p.orange, const Color(0xFFFF9B63));
  });

  test('desktopLight has the design\'s colours', () {
    const p = Palette.desktopLight;
    expect(p.paper, const Color(0xFFF7F7F5));
    expect(p.bar, const Color(0xFFFFFFFF));
    expect(p.surface, const Color(0xFFFFFFFF));
    expect(p.soft, const Color(0xFFF1F1F5));
    expect(p.ink, const Color(0xFF181C26));
    expect(p.muted, const Color(0xFF596172));
    expect(p.line, const Color(0xFFD9DCE2));
    expect(p.accent, const Color(0xFF4D43AC));
    expect(p.onAccent, const Color(0xFFFFFFFF));
    expect(p.tint, const Color(0xFFEFEDFC));
    expect(p.good, const Color(0xFF097256));
    expect(p.warning, const Color(0xFF87500B));
    expect(p.danger, const Color(0xFFAF323C));
    expect(p.goodSoft, const Color(0xFFE7F4EF));
    expect(p.warningSoft, const Color(0xFFFFF2D9));
    expect(p.dangerSoft, const Color(0xFFFFF0F0));
    expect(p.night, const Color(0xFF19283B));
    expect(p.onNight, const Color(0xFFFFF8EC));
    expect(p.orange, const Color(0xFFFF9B63));
  });

  test('desktopDark has the design\'s colours', () {
    const p = Palette.desktopDark;
    expect(p.paper, const Color(0xFF191A21));
    expect(p.bar, const Color(0xFF252630));
    expect(p.surface, const Color(0xFF22242E));
    expect(p.soft, const Color(0xFF2B2E38));
    expect(p.ink, const Color(0xFFF3F2F8));
    expect(p.muted, const Color(0xFFB3B6C6));
    expect(p.line, const Color(0xFF424550));
    expect(p.accent, const Color(0xFFB2A7FF));
    expect(p.onAccent, const Color(0xFF211C3B));
    expect(p.tint, const Color(0xFF312E47));
    expect(p.good, const Color(0xFF83DBB9));
    expect(p.warning, const Color(0xFFF1C278));
    expect(p.danger, const Color(0xFFFF9CA6));
    expect(p.goodSoft, const Color(0xFF203B34));
    expect(p.warningSoft, const Color(0xFF423621));
    expect(p.dangerSoft, const Color(0xFF432A31));
    expect(p.night, const Color(0xFF142237));
    expect(p.onNight, const Color(0xFFFFF8EC));
    expect(p.orange, const Color(0xFFFF9B63));
  });

  final palettes = {
    'mobileLight': Palette.mobileLight,
    'mobileDark': Palette.mobileDark,
    'desktopLight': Palette.desktopLight,
    'desktopDark': Palette.desktopDark,
  };
  for (final MapEntry(key: name, value: p) in palettes.entries) {
    test('$name: text can be read on every background it sits on', () {
      for (final background in [p.paper, p.bar, p.surface, p.soft]) {
        expect(contrast(p.ink, background), greaterThanOrEqualTo(4.5));
        expect(contrast(p.muted, background), greaterThanOrEqualTo(4.5));
      }
      for (final background in [p.paper, p.surface, p.tint]) {
        expect(contrast(p.accent, background), greaterThanOrEqualTo(4.5));
      }
      for (final background in [p.surface, p.goodSoft]) {
        expect(contrast(p.good, background), greaterThanOrEqualTo(4.5));
      }
      for (final background in [p.surface, p.warningSoft]) {
        expect(contrast(p.warning, background), greaterThanOrEqualTo(4.5));
      }
      for (final background in [p.surface, p.dangerSoft]) {
        expect(contrast(p.danger, background), greaterThanOrEqualTo(4.5));
      }
      expect(contrast(p.onNight, p.night), greaterThanOrEqualTo(4.5));
      expect(contrast(p.onAccent, p.accent), greaterThanOrEqualTo(4.5));
    });

    test('$name: every colour is solid', () {
      for (final c in [
        p.soft,
        p.tint,
        p.goodSoft,
        p.warningSoft,
        p.dangerSoft,
      ]) {
        expect(c.a, 1.0);
      }
    });
  }

  test('appTheme picks the desktop palette only when asked', () {
    expect(
      appTheme(Brightness.light).extension<Palette>(),
      Palette.mobileLight,
    );
    expect(appTheme(Brightness.dark).extension<Palette>(), Palette.mobileDark);
    expect(
      appTheme(Brightness.light, desktop: true).extension<Palette>(),
      Palette.desktopLight,
    );
    expect(
      appTheme(Brightness.dark, desktop: true).extension<Palette>(),
      Palette.desktopDark,
    );
  });

  test('the theme is made of the palette', () {
    final theme = appTheme(Brightness.light);
    const p = Palette.mobileLight;
    expect(theme.brightness, Brightness.light);
    expect(theme.scaffoldBackgroundColor, p.paper);
    expect(theme.colorScheme.primary, p.accent);
    expect(theme.colorScheme.onPrimary, p.onAccent);
    expect(theme.colorScheme.surface, p.paper);
    expect(theme.colorScheme.onSurface, p.ink);
    expect(theme.colorScheme.outline, p.line);
    expect(theme.colorScheme.error, p.danger);
    expect(appTheme(Brightness.dark).brightness, Brightness.dark);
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
    expect(found, Palette.mobileDark);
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
