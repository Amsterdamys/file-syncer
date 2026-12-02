import 'package:flutter/material.dart';

/// The picture of crossing routes in the "Send to" panel.
const String kRouteAsset = 'assets/route.webp';

/// The design's colours, by what they are for. There is one set for a light
/// screen and one for a dark one; the app follows the system.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.paper,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.night,
    required this.onNight,
    required this.orange,
    required this.good,
    required this.danger,
  });

  /// The page.
  final Color paper;

  /// What lies on the page: rows, buttons, fields.
  final Color surface;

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

  /// The "Send to" panel, and what is written on it.
  final Color night;
  final Color onNight;

  /// The warm colour of the pictures.
  final Color orange;

  /// It went well; something is wrong.
  final Color good;
  final Color danger;

  static const Palette light = Palette(
    paper: Color(0xFFF8F6F1),
    surface: Color(0xFFFFFEFA),
    ink: Color(0xFF19283B),
    muted: Color(0xFF596371),
    line: Color(0xFFD8DAD7),
    accent: Color(0xFFAC3E17),
    onAccent: Color(0xFFFFFEFA),
    night: Color(0xFF19283B),
    onNight: Color(0xFFFFF8EC),
    orange: Color(0xFFFF9B63),
    good: Color(0xFF27664D),
    danger: Color(0xFFA33436),
  );

  static const Palette dark = Palette(
    paper: Color(0xFF19212D),
    surface: Color(0xFF222E3B),
    ink: Color(0xFFF3F1E9),
    muted: Color(0xFFB1BCC8),
    line: Color(0xFF42505C),
    accent: Color(0xFFFFA877),
    onAccent: Color(0xFF26190F),
    night: Color(0xFF142237),
    onNight: Color(0xFFFFF8EC),
    orange: Color(0xFFFF9B63),
    good: Color(0xFF9ED9B9),
    danger: Color(0xFFFFACAB),
  );

  static Color _mix(Color top, double share, Color under) =>
      Color.alphaBlend(top.withValues(alpha: share), under);

  /// A quiet patch on the page: the back of an icon, a round button.
  Color get soft => _mix(ink, 0.05, paper);

  /// The warm back of an action's icon.
  Color get tint => _mix(orange, 0.14, surface);

  /// The back of a status symbol in the colour [of] its meaning.
  Color wash(Color of, [double share = 0.12]) => _mix(of, share, paper);

  /// The palette of the screen [context] is on.
  static Palette of(BuildContext context) =>
      Theme.of(context).extension<Palette>() ??
      (Theme.of(context).brightness == Brightness.dark ? dark : light);

  @override
  Palette copyWith({
    Color? paper,
    Color? surface,
    Color? ink,
    Color? muted,
    Color? line,
    Color? accent,
    Color? onAccent,
    Color? night,
    Color? onNight,
    Color? orange,
    Color? good,
    Color? danger,
  }) => Palette(
    paper: paper ?? this.paper,
    surface: surface ?? this.surface,
    ink: ink ?? this.ink,
    muted: muted ?? this.muted,
    line: line ?? this.line,
    accent: accent ?? this.accent,
    onAccent: onAccent ?? this.onAccent,
    night: night ?? this.night,
    onNight: onNight ?? this.onNight,
    orange: orange ?? this.orange,
    good: good ?? this.good,
    danger: danger ?? this.danger,
  );

  @override
  Palette lerp(Palette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      paper: mix(paper, other.paper),
      surface: mix(surface, other.surface),
      ink: mix(ink, other.ink),
      muted: mix(muted, other.muted),
      line: mix(line, other.line),
      accent: mix(accent, other.accent),
      onAccent: mix(onAccent, other.onAccent),
      night: mix(night, other.night),
      onNight: mix(onNight, other.onNight),
      orange: mix(orange, other.orange),
      good: mix(good, other.good),
      danger: mix(danger, other.danger),
    );
  }
}

/// How much the system's text size may enlarge a heading. Headings are
/// large already; grown as much as ordinary text they leave a small screen
/// with one word to a line.
/// What draws the code's digits where there is no Menlo: Windows has
/// Consolas.
const List<String> kFixedWidthFallback = ['Consolas', 'monospace'];

TextScaler headingScaler(BuildContext context) =>
    MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);

/// The app's look for a light or a dark screen: the design's colours, and
/// the system's own typeface.
ThemeData appTheme(Brightness brightness) {
  final p = brightness == Brightness.dark ? Palette.dark : Palette.light;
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
    outline: p.muted,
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
