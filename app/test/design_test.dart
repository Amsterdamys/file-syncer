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
    expect(p.paper, const Color(0xFFF6FAFD));
    expect(p.bar, const Color(0xFFF6FAFD));
    expect(p.surface, const Color(0xFFFFFFFF));
    expect(p.soft, const Color(0xFFF0F2F8));
    expect(p.ink, const Color(0xFF142C46));
    expect(p.muted, const Color(0xFF606F81));
    expect(p.line, const Color(0xFFDCE6EE));
    expect(p.accent, const Color(0xFF1166BD));
    expect(p.onAccent, const Color(0xFFFFFFFF));
    expect(p.tint, const Color(0xFFE0EFFF));
    expect(p.good, const Color(0xFF008060));
    expect(p.warning, const Color(0xFFA35409));
    expect(p.danger, const Color(0xFFBE363D));
    expect(p.goodSoft, const Color(0xFFE9F9F2));
    expect(p.warningSoft, const Color(0xFFFFF4EC));
    expect(p.dangerSoft, const Color(0xFFFFF1F1));
    expect(p.fileCard, const Color(0xFFDAEAFF));
    expect(p.fileInk, const Color(0xFF1454B6));
    expect(p.textCard, const Color(0xFFE8EBFF));
    expect(p.textInk, const Color(0xFF4D55AE));
    expect(p.incoming, const Color(0xFF5159AF));
    expect(p.onIncoming, const Color(0xFFFFFFFF));
    expect(p.incomingSoft, const Color(0xFFE8EBFF));
    expect(p.goodTile, const Color(0xFFDFF7EC));
    expect(p.goodTileInk, const Color(0xFF07644C));
    expect(p.goodTileLine, const Color(0xFF99DABF));
    expect(p.warningTile, const Color(0xFFFFF4EC));
    expect(p.warningTileInk, const Color(0xFF91440B));
    expect(p.warningTileLine, const Color(0xFFEFD7C8));
    expect(p.outgoing, p.accent);
    expect(p.onOutgoing, p.onAccent);
    expect(p.outgoingSoft, p.tint);
  });

  test('the dark palette has the colours derived for it', () {
    const p = Palette.dark;
    expect(p.paper, const Color(0xFF0C1725));
    expect(p.bar, const Color(0xFF0C1725));
    expect(p.surface, const Color(0xFF14243A));
    expect(p.soft, const Color(0xFF1D2F47));
    expect(p.ink, const Color(0xFFE6EEF7));
    expect(p.muted, const Color(0xFFA3B3C6));
    expect(p.line, const Color(0xFF2B3F58));
    expect(p.accent, const Color(0xFF6FB3F7));
    expect(p.onAccent, const Color(0xFF04203C));
    expect(p.tint, const Color(0xFF16365A));
    expect(p.good, const Color(0xFF5FD4A9));
    expect(p.warning, const Color(0xFFF2B56E));
    expect(p.danger, const Color(0xFFFF9BA2));
    expect(p.goodSoft, const Color(0xFF11362C));
    expect(p.warningSoft, const Color(0xFF3D2B14));
    expect(p.dangerSoft, const Color(0xFF42232A));
    expect(p.fileCard, const Color(0xFF17355A));
    expect(p.fileInk, const Color(0xFF9CC8FC));
    expect(p.textCard, const Color(0xFF292D5A));
    expect(p.textInk, const Color(0xFFBDC2FF));
    expect(p.incoming, const Color(0xFFA7ADF8));
    expect(p.onIncoming, const Color(0xFF15183F));
    expect(p.incomingSoft, const Color(0xFF292D5A));
    expect(p.goodTile, const Color(0xFF11362C));
    expect(p.goodTileInk, const Color(0xFF8FE3C2));
    expect(p.goodTileLine, const Color(0xFF1F5E4B));
    expect(p.warningTile, const Color(0xFF3D2B14));
    expect(p.warningTileInk, const Color(0xFFF5C48A));
    expect(p.warningTileLine, const Color(0xFF6A4A22));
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
    ];
    expect(all(a.copyWith()), all(a));
    expect(all(a.lerp(b, 0)), all(a));
    expect(all(a.lerp(b, 1)), all(b));
    expect(a.copyWith(fileCard: b.fileCard).fileCard, b.fileCard);
    expect(a.copyWith(incoming: b.incoming).incoming, b.incoming);
  });

  test('the shapes are the design\'s', () {
    expect(Tide.cardRadius, 20);
    expect(Tide.deviceRadius, 18);
    expect(Tide.actionRadius, 24);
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
