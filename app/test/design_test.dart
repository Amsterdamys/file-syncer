import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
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
  test('the light palette has the design\'s colours', () {
    const p = Palette.light;
    expect(p.paper, const Color(0xFFF5F7FB));
    expect(p.bar, const Color(0xFFF5F7FB));
    expect(p.surface, const Color(0xFFFFFFFF));
    expect(p.soft, const Color(0xFFECF0F7));
    expect(p.ink, const Color(0xFF131A2B));
    expect(p.muted, const Color(0xFF4A5469));
    expect(p.line, const Color(0xFFDDE3EE));
    expect(p.accent, const Color(0xFF1F57D6));
    expect(p.onAccent, const Color(0xFFFFFFFF));
    expect(p.tint, const Color(0xFFE6EEFF));
    expect(p.good, const Color(0xFF0A7A4B));
    expect(p.warning, const Color(0xFF925500));
    expect(p.danger, const Color(0xFFC0352B));
    expect(p.goodSoft, const Color(0xFFE4F6EC));
    expect(p.warningSoft, const Color(0xFFFFF3DC));
    expect(p.dangerSoft, const Color(0xFFFDECEA));
    expect(p.fileCard, const Color(0xFFE6EEFF));
    expect(p.fileInk, const Color(0xFF1F57D6));
    expect(p.textCard, const Color(0xFFE6EEFF));
    expect(p.textInk, const Color(0xFF1F57D6));
    expect(p.incoming, const Color(0xFF17409E));
    expect(p.onIncoming, const Color(0xFFFFFFFF));
    expect(p.incomingSoft, const Color(0xFFE6EEFF));
    expect(p.goodTile, const Color(0xFFDCF3E6));
    expect(p.goodTileInk, const Color(0xFF07603B));
    expect(p.goodTileLine, const Color(0xFF9AD5B5));
    expect(p.warningTile, const Color(0xFFFFF3DC));
    expect(p.warningTileInk, const Color(0xFF7F4A00));
    expect(p.warningTileLine, const Color(0xFFEBD3A6));
    expect(p.selection, const Color(0xFF1F57D6));
    // Whether a device is there: the word and its dot.
    expect(p.online, const Color(0xFF0A6B42));
    expect(p.onlineDot, const Color(0xFF0E9557));
    expect(p.offline, const Color(0xFFB7322A));
    expect(p.offlineDot, const Color(0xFFE0483C));
    expect(p.actionLabel, const Color(0xFF131A2B));
    expect(p.outgoingPanel, const Color(0xFFE6EEFF));
    expect(p.incomingPanel, const Color(0xFFE6EEFF));
    expect(p.heldPanel, const Color(0xFFFFF3DC));
    expect(p.onPanel, const Color(0xFF131A2B));
    expect(p.outgoing, p.accent);
    expect(p.onOutgoing, p.onAccent);
    expect(p.outgoingSoft, p.tint);
    expect(p.glyph, p.fileInk);
  });

  test('the dark palette has the design\'s colours', () {
    const p = Palette.dark;
    expect(p.paper, const Color(0xFF0D121C));
    expect(p.bar, const Color(0xFF0D121C));
    expect(p.surface, const Color(0xFF171E2C));
    expect(p.soft, const Color(0xFF222B3D));
    expect(p.ink, const Color(0xFFF1F4FA));
    expect(p.muted, const Color(0xFFA7B1C5));
    expect(p.line, const Color(0xFF2B3549));
    expect(p.accent, const Color(0xFF8DB1FF));
    expect(p.onAccent, const Color(0xFF0A1838));
    expect(p.tint, const Color(0xFF1B2C52));
    expect(p.good, const Color(0xFF5FD9A0));
    expect(p.warning, const Color(0xFFFFC978));
    expect(p.danger, const Color(0xFFFF9D94));
    expect(p.goodSoft, const Color(0xFF12342A));
    expect(p.warningSoft, const Color(0xFF3E2E14));
    expect(p.dangerSoft, const Color(0xFF45221F));
    expect(p.fileCard, const Color(0xFF1B2C52));
    expect(p.fileInk, const Color(0xFFC5D6FF));
    expect(p.textCard, const Color(0xFF1B2C52));
    expect(p.textInk, const Color(0xFFC5D6FF));
    expect(p.incoming, const Color(0xFFAFC8FF));
    expect(p.onIncoming, const Color(0xFF0A1838));
    expect(p.incomingSoft, const Color(0xFF1F2E4E));
    expect(p.goodTile, const Color(0xFF12342A));
    expect(p.goodTileInk, const Color(0xFF5FD9A0));
    expect(p.goodTileLine, const Color(0xFF2C6650));
    expect(p.warningTile, const Color(0xFF3E2E14));
    expect(p.warningTileInk, const Color(0xFFFFC978));
    expect(p.warningTileLine, const Color(0xFF71552A));
    expect(p.selection, const Color(0xFF8DB1FF));
    expect(p.online, const Color(0xFF6FE0AC));
    expect(p.onlineDot, const Color(0xFF45CF8E));
    expect(p.offline, const Color(0xFFFFA69E));
    expect(p.offlineDot, const Color(0xFFFF7F74));
    expect(p.actionLabel, const Color(0xFFF1F4FA));
    expect(p.outgoingPanel, const Color(0xFF1B2C52));
    expect(p.incomingPanel, const Color(0xFF1B2C52));
    expect(p.heldPanel, const Color(0xFF3E2E14));
    expect(p.onPanel, const Color(0xFFF1F4FA));
    expect(p.outgoing, p.accent);
    expect(p.onOutgoing, p.onAccent);
    expect(p.outgoingSoft, p.tint);
    expect(p.glyph, p.fileInk);
  });

  test('a phone and a computer have the same colours', () {
    expect(Palette.mobileLight, same(Palette.light));
    expect(Palette.desktopLight, same(Palette.light));
    expect(Palette.mobileDark, same(Palette.dark));
    expect(Palette.desktopDark, same(Palette.dark));
  });

  test('copyWith and lerp keep every colour', () {
    const a = Palette.light;
    const b = Palette.dark;
    List<Color> all(Palette p) => [
      p.paper,
      p.bar,
      p.surface,
      p.soft,
      p.ink,
      p.muted,
      p.line,
      p.accent,
      p.onAccent,
      p.tint,
      p.good,
      p.warning,
      p.danger,
      p.goodSoft,
      p.warningSoft,
      p.dangerSoft,
      p.fileCard,
      p.fileInk,
      p.textCard,
      p.textInk,
      p.incoming,
      p.onIncoming,
      p.incomingSoft,
      p.goodTile,
      p.goodTileInk,
      p.goodTileLine,
      p.warningTile,
      p.warningTileInk,
      p.warningTileLine,
      p.selection,
      p.actionLabel,
      p.outgoingPanel,
      p.incomingPanel,
      p.heldPanel,
      p.onPanel,
      ...p.page,
      ...p.chosen,
      ...p.action,
      ...p.actionRim,
    ];
    expect(all(a.copyWith()), all(a));
    expect(all(a.lerp(b, 0)), all(a));
    expect(all(a.lerp(b, 1)), all(b));
    expect(a.copyWith(fileCard: b.fileCard).fileCard, b.fileCard);
    expect(a.copyWith(incoming: b.incoming).incoming, b.incoming);
    expect(a.copyWith(page: b.page).page, b.page);
    expect(a.copyWith(shade: b.shade).shade, b.shade);
    expect(a.lerp(b, 0).shade, a.shade);
    expect(a.lerp(b, 1).shade.first.color, b.shade.first.color);
  });

  test('the shapes are the design\'s', () {
    expect(Tide.cardRadius, 20);
    expect(Tide.deviceRadius, 18);
    expect(Tide.actionRadius, 21);
    expect(Tide.actionRadiusCompact, 17);
    expect(Tide.buttonRadius, 14);
    expect(Tide.cardShadow, const [
      BoxShadow(
        color: Color(0x111C2868),
        offset: Offset(0, 3),
        blurRadius: 12,
        spreadRadius: -4,
      ),
      BoxShadow(color: Color(0x09172458), offset: Offset(0, 1), blurRadius: 2),
    ]);
    expect(Tide.cardShadowDark, const [
      BoxShadow(color: Color(0x22090717), offset: Offset(0, 2), blurRadius: 5),
    ]);
    expect(Palette.light.shade, Tide.cardShadow);
    expect(Palette.dark.shade, Tide.cardShadowDark);
  });

  final palettes = {'light': Palette.light, 'dark': Palette.dark};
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
      expect(contrast(p.onAccent, p.accent), greaterThanOrEqualTo(4.5));
      // The cards that send, and what is drawn and written on them.
      expect(contrast(p.fileInk, p.fileCard), greaterThanOrEqualTo(4.5));
      expect(contrast(p.textInk, p.textCard), greaterThanOrEqualTo(4.5));
      // What is received: its panel with its words, and its number and
      // its icon on the page, on a card and on its soft ground.
      expect(contrast(p.onIncoming, p.incoming), greaterThanOrEqualTo(4.5));
      for (final background in [p.paper, p.surface, p.incomingSoft]) {
        expect(contrast(p.incoming, background), greaterThanOrEqualTo(4.5));
      }
      // The tiles of a device that has everything, and of one that waits.
      expect(contrast(p.goodTileInk, p.goodTile), greaterThanOrEqualTo(4.5));
      expect(
        contrast(p.warningTileInk, p.warningTile),
        greaterThanOrEqualTo(4.5),
      );
      // The name of what is chosen stands on the tint.
      expect(contrast(p.ink, p.tint), greaterThanOrEqualTo(4.5));
      // A panel of a transfer and its words; a number in a list beside it.
      for (final panel in [p.outgoingPanel, p.incomingPanel, p.heldPanel]) {
        expect(contrast(p.onPanel, panel), greaterThanOrEqualTo(4.5));
      }
      for (final background in [p.paper, p.surface, p.outgoingSoft]) {
        expect(contrast(p.outgoing, background), greaterThanOrEqualTo(4.5));
      }
      // A card that sends: its words at both ends of its surface.
      for (final end in p.action) {
        expect(contrast(p.actionLabel, end), greaterThanOrEqualTo(4.5));
      }
      // A chosen tile: its name and its states at both ends of its fill,
      // its border against the page.
      for (final end in p.chosen) {
        expect(contrast(p.ink, end), greaterThanOrEqualTo(4.5));
        expect(contrast(p.muted, end), greaterThanOrEqualTo(4.5));
        // Whether the device is there, in the words' own colours.
        expect(contrast(p.online, end), greaterThanOrEqualTo(4.5));
        expect(contrast(p.offline, end), greaterThanOrEqualTo(4.5));
        expect(contrast(p.selection, end), greaterThanOrEqualTo(3));
        // Whether the device is there, as a word and as a dot.
        expect(contrast(p.online, end), greaterThanOrEqualTo(4.5));
        expect(contrast(p.offline, end), greaterThanOrEqualTo(4.5));
        expect(contrast(p.onlineDot, end), greaterThanOrEqualTo(3));
        expect(contrast(p.offlineDot, end), greaterThanOrEqualTo(3));
      }
      for (final ground in [p.surface, p.paper]) {
        expect(contrast(p.online, ground), greaterThanOrEqualTo(4.5));
        expect(contrast(p.offline, ground), greaterThanOrEqualTo(4.5));
        expect(contrast(p.onlineDot, ground), greaterThanOrEqualTo(3));
        expect(contrast(p.offlineDot, ground), greaterThanOrEqualTo(3));
      }
      expect(contrast(p.selection, p.surface), greaterThanOrEqualTo(3));
      expect(contrast(p.onAccent, p.selection), greaterThanOrEqualTo(4.5));
      // The symbol of a top bar's button on the button.
      expect(contrast(p.glyph, p.surface), greaterThanOrEqualTo(4.5));
      // Home's ground: headings at its darkest corner; the quieter words
      // and the links from where they can stand, two fifths of the way to its middle
      // colour. Nothing green stands on it yet.
      expect(contrast(p.ink, p.page.first), greaterThanOrEqualTo(4.5));
      final inward = Color.lerp(p.page[0], p.page[1], 0.4)!;
      for (final words in [p.muted, p.accent, p.warningOnWash]) {
        expect(contrast(words, inward), greaterThanOrEqualTo(4.5));
        expect(contrast(words, p.page.last), greaterThanOrEqualTo(4.5));
      }
      // Buttons that are not the main one, and the one that stops.
      expect(contrast(p.ink, p.soft), greaterThanOrEqualTo(4.5));
      expect(contrast(p.danger, p.dangerSoft), greaterThanOrEqualTo(4.5));
    });

    test('$name: the ground under a computer\'s devices is deeper than the '
        'page, and the cards on it are lighter than it', () {
      double light(Color c) => c.computeLuminance();
      expect(light(p.rail), lessThan(light(p.paper)));
      expect(light(p.surface), greaterThan(light(p.rail)));
      expect(contrast(p.ink, p.rail), greaterThanOrEqualTo(4.5));
      expect(contrast(p.muted, p.rail), greaterThanOrEqualTo(4.5));
      expect(contrast(p.accent, p.rail), greaterThanOrEqualTo(4.5));
      expect(contrast(p.online, p.rail), greaterThanOrEqualTo(4.5));
      expect(contrast(p.warningOnWash, p.rail), greaterThanOrEqualTo(4.5));
    });

    test('$name: every colour is solid', () {
      for (final c in [
        p.soft,
        p.tint,
        p.goodSoft,
        p.warningSoft,
        p.dangerSoft,
        p.fileCard,
        p.textCard,
        p.incoming,
        p.incomingSoft,
        p.goodTile,
        p.warningTile,
      ]) {
        expect(c.a, 1.0);
      }
    });
  }

  test('appTheme gives a computer the colours of a phone', () {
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

  test('Home\'s ground has its three colours where the design has them', () {
    expect(Palette.pageStops, hasLength(3));
    expect(Palette.pageStops.first, 0);
    expect(Palette.pageStops[1], closeTo(0.4717, 0.0001));
    expect(Palette.pageStops[2], closeTo(0.7925, 0.0001));
  });

  testWidgets('PageGround paints the palette\'s wash under its child', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(brightness),
          home: const PageGround(child: SizedBox.expand()),
        ),
      );
      await tester.pumpAndSettle();
      final paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(PageGround),
          matching: find.byType(CustomPaint),
        ),
      );
      final painter = paint.painter! as SoftPainter;
      final p = brightness == Brightness.dark ? Palette.dark : Palette.light;
      expect(painter.fill, p.page);
      expect(painter.degrees, 36);
      expect(painter.stops, Palette.pageStops);
    }
  });

  testWidgets('the veil over a window is the design\'s in each theme', (
    tester,
  ) async {
    for (final (brightness, veil) in [
      (Brightness.light, const Color(0x5218213C)),
      (Brightness.dark, const Color(0xA6080615)),
    ]) {
      late Color found;
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(brightness),
          home: Builder(
            builder: (context) {
              found = veilOf(context);
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(found, veil);
    }
  });

  testWidgets('the button that cannot be undone and the PDF badge can be '
      'read in each look', (tester) async {
    for (final brightness in Brightness.values) {
      late Color fill;
      late (Color, Color) badge;
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(brightness),
          home: Builder(
            builder: (context) {
              fill = dangerFillOf(context);
              badge = pdfBadgeOf(context);
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        contrast(const Color(0xFFFFFFFF), fill),
        greaterThanOrEqualTo(4.5),
        reason: brightness.name,
      );
      expect(
        contrast(badge.$2, badge.$1),
        greaterThanOrEqualTo(4.5),
        reason: brightness.name,
      );
    }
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

  testWidgets('plain text has no spacing of its own where the system\'s '
      'letters need none (Roboto keeps Material\'s)', (tester) async {
    for (final (platform, spaced) in [
      (TargetPlatform.macOS, false),
      (TargetPlatform.iOS, false),
      (TargetPlatform.windows, false),
      (TargetPlatform.android, true),
    ]) {
      debugDefaultTargetPlatformOverride = platform;
      late TextTheme words;
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(platform),
          theme: appTheme(Brightness.light),
          home: Builder(
            builder: (context) {
              words = Theme.of(context).textTheme;
              return const SizedBox();
            },
          ),
        ),
      );
      debugDefaultTargetPlatformOverride = null;
      for (final style in [
        words.bodyMedium!,
        words.bodyLarge!,
        words.labelLarge!,
        words.titleMedium!,
      ]) {
        expect(
          style.letterSpacing,
          spaced ? greaterThan(0) : 0,
          reason: '$platform',
        );
        expect(style.fontSize, isNotNull);
      }
    }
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

  testWidgets('wholeWordScaler keeps the wanted scale where the longest '
      'word has room, and gives a smaller one where it has not, so that '
      'the word fits', (tester) async {
    const style = TextStyle(fontSize: 20);
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Builder(
            builder: (inner) {
              context = inner;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    // In the test font every letter is as wide as the text is high: the
    // longest word, of ten letters, is 400 wide at twice the size.
    const text = 'Join abcdefghij now';
    expect(wholeWordScaler(context, text, style, 400).scale(10), 20);
    final less = wholeWordScaler(context, text, style, 300);
    expect(less.scale(20) * 10, lessThanOrEqualTo(300));
    expect(less.scale(20) * 10, greaterThan(290));
    // A heading's own, smaller scale is what it starts from.
    final heading = TextScaler.linear(1.3);
    expect(
      wholeWordScaler(context, text, style, 260, wanted: heading).scale(10),
      13,
    );
    final cut = wholeWordScaler(context, text, style, 130, wanted: heading);
    expect(cut.scale(20) * 10, lessThanOrEqualTo(130));
    expect(cut.scale(20) * 10, greaterThan(125));
  });
}
