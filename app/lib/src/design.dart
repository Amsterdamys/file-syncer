import 'package:flutter/material.dart';

/// The design's colours, by what they are for. There is one set for a light
/// screen and one for a dark one; the app follows the system.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.paper,
    required this.bar,
    required this.surface,
    required this.soft,
    required this.ink,
    required this.muted,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.tint,
    required this.good,
    required this.warning,
    required this.danger,
    required this.goodSoft,
    required this.warningSoft,
    required this.dangerSoft,
  });

  /// The page.
  final Color paper;

  /// Top bars and footers.
  final Color bar;

  /// What lies on the page: cards, rows, fields.
  final Color surface;

  /// A quiet patch on the page: the back of an icon, a round button.
  final Color soft;

  /// Text.
  final Color ink;

  /// Text that matters less: labels, notes.
  final Color muted;

  /// Borders and dividers.
  final Color line;

  /// Icons of actions, links, what is switched on.
  final Color accent;

  /// Text on [accent].
  final Color onAccent;

  /// The back of what is chosen, and of an action's icon.
  final Color tint;

  /// It went well; it needs a look; something is wrong. Each has a soft
  /// ground that its words can stand on.
  final Color good;
  final Color warning;
  final Color danger;
  final Color goodSoft;
  final Color warningSoft;
  final Color dangerSoft;

  static const Palette mobileLight = Palette(
    paper: Color(0xFFF7F7F4),
    bar: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    soft: Color(0xFFF1F1F5),
    ink: Color(0xFF181C26),
    muted: Color(0xFF596172),
    line: Color(0xFFD9DCE2),
    accent: Color(0xFF5046BD),
    onAccent: Color(0xFFFFFFFF),
    tint: Color(0xFFEEEDFF),
    good: Color(0xFF097256),
    warning: Color(0xFF87500B),
    danger: Color(0xFFAF323C),
    goodSoft: Color(0xFFE7F4EF),
    warningSoft: Color(0xFFFFF2D9),
    dangerSoft: Color(0xFFFFF0F0),
  );

  static const Palette mobileDark = Palette(
    paper: Color(0xFF181A21),
    bar: Color(0xFF21242D),
    surface: Color(0xFF21242D),
    soft: Color(0xFF2B2E38),
    ink: Color(0xFFF3F2F8),
    muted: Color(0xFFB3B6C6),
    line: Color(0xFF424550),
    accent: Color(0xFFB0A6FF),
    onAccent: Color(0xFF211C3B),
    tint: Color(0xFF35314F),
    good: Color(0xFF83DBB9),
    warning: Color(0xFFF1C278),
    danger: Color(0xFFFF9CA6),
    goodSoft: Color(0xFF203B34),
    warningSoft: Color(0xFF423621),
    dangerSoft: Color(0xFF432A31),
  );

  static const Palette desktopLight = Palette(
    paper: Color(0xFFF7F7F5),
    bar: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    soft: Color(0xFFF1F1F5),
    ink: Color(0xFF181C26),
    muted: Color(0xFF596172),
    line: Color(0xFFD9DCE2),
    accent: Color(0xFF4D43AC),
    onAccent: Color(0xFFFFFFFF),
    tint: Color(0xFFEFEDFC),
    good: Color(0xFF097256),
    warning: Color(0xFF87500B),
    danger: Color(0xFFAF323C),
    goodSoft: Color(0xFFE7F4EF),
    warningSoft: Color(0xFFFFF2D9),
    dangerSoft: Color(0xFFFFF0F0),
  );

  static const Palette desktopDark = Palette(
    paper: Color(0xFF191A21),
    bar: Color(0xFF252630),
    surface: Color(0xFF22242E),
    soft: Color(0xFF2B2E38),
    ink: Color(0xFFF3F2F8),
    muted: Color(0xFFB3B6C6),
    line: Color(0xFF424550),
    accent: Color(0xFFB2A7FF),
    onAccent: Color(0xFF211C3B),
    tint: Color(0xFF312E47),
    good: Color(0xFF83DBB9),
    warning: Color(0xFFF1C278),
    danger: Color(0xFFFF9CA6),
    goodSoft: Color(0xFF203B34),
    warningSoft: Color(0xFF423621),
    dangerSoft: Color(0xFF432A31),
  );

  /// The palette of the screen [context] is on.
  static Palette of(BuildContext context) =>
      Theme.of(context).extension<Palette>() ??
      (Theme.of(context).brightness == Brightness.dark
          ? mobileDark
          : mobileLight);

  @override
  Palette copyWith({
    Color? paper,
    Color? bar,
    Color? surface,
    Color? soft,
    Color? ink,
    Color? muted,
    Color? line,
    Color? accent,
    Color? onAccent,
    Color? tint,
    Color? good,
    Color? warning,
    Color? danger,
    Color? goodSoft,
    Color? warningSoft,
    Color? dangerSoft,
  }) => Palette(
    paper: paper ?? this.paper,
    bar: bar ?? this.bar,
    surface: surface ?? this.surface,
    soft: soft ?? this.soft,
    ink: ink ?? this.ink,
    muted: muted ?? this.muted,
    line: line ?? this.line,
    accent: accent ?? this.accent,
    onAccent: onAccent ?? this.onAccent,
    tint: tint ?? this.tint,
    good: good ?? this.good,
    warning: warning ?? this.warning,
    danger: danger ?? this.danger,
    goodSoft: goodSoft ?? this.goodSoft,
    warningSoft: warningSoft ?? this.warningSoft,
    dangerSoft: dangerSoft ?? this.dangerSoft,
  );

  @override
  Palette lerp(Palette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      paper: mix(paper, other.paper),
      bar: mix(bar, other.bar),
      surface: mix(surface, other.surface),
      soft: mix(soft, other.soft),
      ink: mix(ink, other.ink),
      muted: mix(muted, other.muted),
      line: mix(line, other.line),
      accent: mix(accent, other.accent),
      onAccent: mix(onAccent, other.onAccent),
      tint: mix(tint, other.tint),
      good: mix(good, other.good),
      warning: mix(warning, other.warning),
      danger: mix(danger, other.danger),
      goodSoft: mix(goodSoft, other.goodSoft),
      warningSoft: mix(warningSoft, other.warningSoft),
      dangerSoft: mix(dangerSoft, other.dangerSoft),
    );
  }
}

/// The size of the big heading of a computer's page or box: 4.8 % of the
/// window's width between 25 and 35 (`preferences.css:7`, `cqw` being the
/// window's width).
double deskHeadingSize(BuildContext context) =>
    (MediaQuery.sizeOf(context).width * 0.048).clamp(25.0, 35.0);

/// How much the system's text size may enlarge a heading. Headings are
/// large already; grown as much as ordinary text they leave a small screen
/// with one word to a line.
TextScaler headingScaler(BuildContext context) =>
    MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);

/// How wide [text] is in [style] as a [Text] here draws it: its longest
/// word, and all of it on one line.
({double word, double line}) textWidths(
  BuildContext context,
  String text,
  TextStyle style,
) {
  var drawn = DefaultTextStyle.of(context).style.merge(style);
  if (MediaQuery.boldTextOf(context)) {
    drawn = drawn.merge(const TextStyle(fontWeight: FontWeight.bold));
  }
  final painter = TextPainter(
    text: TextSpan(text: text, style: drawn),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
  )..layout();
  final widths = (
    word: painter.minIntrinsicWidth,
    line: painter.maxIntrinsicWidth,
  );
  painter.dispose();
  return widths;
}

/// Whether the longest word of [text], in [style] as a [Text] here draws
/// it, is no wider than [room]. Where it is wider, a line would cut the
/// word in two: what holds it must give it more room.
bool wordsFit(
  BuildContext context,
  String text,
  TextStyle style,
  double room,
) => textWidths(context, text, style).word <= room;

/// The app's look for a light or a dark screen: the design's colours, and
/// the system's own typeface. A computer's window has its own palette.
ThemeData appTheme(Brightness brightness, {bool desktop = false}) {
  final dark = brightness == Brightness.dark;
  final p = desktop
      ? (dark ? Palette.desktopDark : Palette.desktopLight)
      : (dark ? Palette.mobileDark : Palette.mobileLight);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: p.accent,
    onPrimary: p.onAccent,
    secondary: p.ink,
    onSecondary: p.paper,
    error: p.danger,
    onError: p.paper,
    surface: p.paper,
    onSurface: p.ink,
    onSurfaceVariant: p.muted,
    outline: p.line,
    outlineVariant: p.line,
    surfaceContainerLowest: p.surface,
    surfaceContainerLow: p.surface,
    surfaceContainer: p.surface,
    surfaceContainerHigh: p.surface,
    surfaceContainerHighest: p.soft,
    surfaceTint: Colors.transparent,
    scrim: const Color(0xFF0C1725),
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
  );
  return base.copyWith(
    scaffoldBackgroundColor: p.paper,
    canvasColor: p.paper,
    extensions: [p],
    textTheme: base.textTheme.apply(bodyColor: p.ink, displayColor: p.ink),
    iconTheme: IconThemeData(color: p.ink, size: 20),
    dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.accent,
      selectionColor: p.accent.withValues(alpha: 0.25),
      selectionHandleColor: p.accent,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: p.accent,
      circularTrackColor: p.line,
    ),
  );
}
