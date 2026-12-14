import 'package:flutter/material.dart';

/// The colours of the approved design "Tide", by what they are for. There
/// is one set for a light screen and one for a dark one; the app follows
/// the system. A phone and a computer have the same colours.
///
/// The light set is the design's own (`designs/latest/styles.json` and its
/// prototype). The design has no dark set: [dark] was derived from the
/// light one, in the same blue.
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
    required this.fileCard,
    required this.fileInk,
    required this.textCard,
    required this.textInk,
    required this.incoming,
    required this.onIncoming,
    required this.incomingSoft,
    required this.goodTile,
    required this.goodTileInk,
    required this.goodTileLine,
    required this.warningTile,
    required this.warningTileInk,
    required this.warningTileLine,
  });

  /// The page.
  final Color paper;

  /// Top bars: the page goes on under them.
  final Color bar;

  /// What lies on the page: cards, tiles, fields, footers.
  final Color surface;

  /// A quiet patch: the back of an icon, a round button, the fill of a
  /// button that is not the main one.
  final Color soft;

  /// Text.
  final Color ink;

  /// Text that matters less: labels, notes.
  final Color muted;

  /// Borders and dividers.
  final Color line;

  /// Icons of actions, links, what is switched on, the main button, and
  /// what is being sent ([outgoing]).
  final Color accent;

  /// Text on [accent].
  final Color onAccent;

  /// The back of what is chosen, and of an action's icon.
  final Color tint;

  /// It went well; it needs a look; something is wrong. Each has a soft
  /// ground that its words can stand on. [dangerSoft] is also the fill of
  /// a button that stops something.
  final Color good;
  final Color warning;
  final Color danger;
  final Color goodSoft;
  final Color warningSoft;
  final Color dangerSoft;

  /// The card that sends files and folders, and what is drawn and written
  /// on it.
  final Color fileCard;
  final Color fileInk;

  /// The card that sends a text, and what is drawn and written on it.
  final Color textCard;
  final Color textInk;

  /// What is being received: its bar and its panel, the text on the panel,
  /// and the soft ground of its icon. What is being sent uses [outgoing].
  final Color incoming;
  final Color onIncoming;
  final Color incomingSoft;

  /// The tile of a device that has everything: its fill, its words, its
  /// border.
  final Color goodTile;
  final Color goodTileInk;
  final Color goodTileLine;

  /// The tile of a device that waits or was missed: its fill, its words,
  /// its border.
  final Color warningTile;
  final Color warningTileInk;
  final Color warningTileLine;

  /// What is being sent: its bar and its panel, the text on the panel, and
  /// the soft ground of its icon.
  Color get outgoing => accent;
  Color get onOutgoing => onAccent;
  Color get outgoingSoft => tint;

  /// Tide on a light screen: the design's own colours. [goodSoft] alone is
  /// a little lighter than the design's green tile ([goodTile]), so that
  /// [good] can be read on it.
  static const Palette light = Palette(
    paper: Color(0xFFF6FAFD),
    bar: Color(0xFFF6FAFD),
    surface: Color(0xFFFFFFFF),
    soft: Color(0xFFF0F2F8),
    ink: Color(0xFF142C46),
    muted: Color(0xFF606F81),
    line: Color(0xFFDCE6EE),
    accent: Color(0xFF1166BD),
    onAccent: Color(0xFFFFFFFF),
    tint: Color(0xFFE0EFFF),
    good: Color(0xFF008060),
    warning: Color(0xFFA35409),
    danger: Color(0xFFBE363D),
    goodSoft: Color(0xFFE9F9F2),
    warningSoft: Color(0xFFFFF4EC),
    dangerSoft: Color(0xFFFFF1F1),
    fileCard: Color(0xFFDAEAFF),
    fileInk: Color(0xFF1454B6),
    textCard: Color(0xFFE8EBFF),
    textInk: Color(0xFF4D55AE),
    incoming: Color(0xFF5159AF),
    onIncoming: Color(0xFFFFFFFF),
    incomingSoft: Color(0xFFE8EBFF),
    goodTile: Color(0xFFDFF7EC),
    goodTileInk: Color(0xFF07644C),
    goodTileLine: Color(0xFF99DABF),
    warningTile: Color(0xFFFFF4EC),
    warningTileInk: Color(0xFF91440B),
    warningTileLine: Color(0xFFEFD7C8),
  );

  /// Tide on a dark screen. Not in the design: derived from [light].
  static const Palette dark = Palette(
    paper: Color(0xFF0C1725),
    bar: Color(0xFF0C1725),
    surface: Color(0xFF14243A),
    soft: Color(0xFF1D2F47),
    ink: Color(0xFFE6EEF7),
    muted: Color(0xFFA3B3C6),
    line: Color(0xFF2B3F58),
    accent: Color(0xFF6FB3F7),
    onAccent: Color(0xFF04203C),
    tint: Color(0xFF16365A),
    good: Color(0xFF5FD4A9),
    warning: Color(0xFFF2B56E),
    danger: Color(0xFFFF9BA2),
    goodSoft: Color(0xFF11362C),
    warningSoft: Color(0xFF3D2B14),
    dangerSoft: Color(0xFF42232A),
    fileCard: Color(0xFF17355A),
    fileInk: Color(0xFF9CC8FC),
    textCard: Color(0xFF292D5A),
    textInk: Color(0xFFBDC2FF),
    incoming: Color(0xFFA7ADF8),
    onIncoming: Color(0xFF15183F),
    incomingSoft: Color(0xFF292D5A),
    goodTile: Color(0xFF11362C),
    goodTileInk: Color(0xFF8FE3C2),
    goodTileLine: Color(0xFF1F5E4B),
    warningTile: Color(0xFF3D2B14),
    warningTileInk: Color(0xFFF5C48A),
    warningTileLine: Color(0xFF6A4A22),
  );

  /// The names the phone's and the computer's palettes had while they
  /// differed. They are the same two palettes now.
  static const Palette mobileLight = light;
  static const Palette mobileDark = dark;
  static const Palette desktopLight = light;
  static const Palette desktopDark = dark;

  /// The palette of the screen [context] is on.
  static Palette of(BuildContext context) =>
      Theme.of(context).extension<Palette>() ??
      (Theme.of(context).brightness == Brightness.dark ? dark : light);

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
    Color? fileCard,
    Color? fileInk,
    Color? textCard,
    Color? textInk,
    Color? incoming,
    Color? onIncoming,
    Color? incomingSoft,
    Color? goodTile,
    Color? goodTileInk,
    Color? goodTileLine,
    Color? warningTile,
    Color? warningTileInk,
    Color? warningTileLine,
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
    fileCard: fileCard ?? this.fileCard,
    fileInk: fileInk ?? this.fileInk,
    textCard: textCard ?? this.textCard,
    textInk: textInk ?? this.textInk,
    incoming: incoming ?? this.incoming,
    onIncoming: onIncoming ?? this.onIncoming,
    incomingSoft: incomingSoft ?? this.incomingSoft,
    goodTile: goodTile ?? this.goodTile,
    goodTileInk: goodTileInk ?? this.goodTileInk,
    goodTileLine: goodTileLine ?? this.goodTileLine,
    warningTile: warningTile ?? this.warningTile,
    warningTileInk: warningTileInk ?? this.warningTileInk,
    warningTileLine: warningTileLine ?? this.warningTileLine,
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
      fileCard: mix(fileCard, other.fileCard),
      fileInk: mix(fileInk, other.fileInk),
      textCard: mix(textCard, other.textCard),
      textInk: mix(textInk, other.textInk),
      incoming: mix(incoming, other.incoming),
      onIncoming: mix(onIncoming, other.onIncoming),
      incomingSoft: mix(incomingSoft, other.incomingSoft),
      goodTile: mix(goodTile, other.goodTile),
      goodTileInk: mix(goodTileInk, other.goodTileInk),
      goodTileLine: mix(goodTileLine, other.goodTileLine),
      warningTile: mix(warningTile, other.warningTile),
      warningTileInk: mix(warningTileInk, other.warningTileInk),
      warningTileLine: mix(warningTileLine, other.warningTileLine),
    );
  }
}

/// The shapes of the approved design "Tide": how round things are, and the
/// shadow under what lies on the page.
abstract final class Tide {
  /// A card or a panel on the page (`--radius`).
  static const double cardRadius = 20;

  /// The tile of a device (`.people .peer`).
  static const double deviceRadius = 18;

  /// The cards that send files and a text (`.action`); in a computer's
  /// narrow window they are a little less round.
  static const double actionRadius = 24;
  static const double actionRadiusCompact = 19;

  /// A button with words on it (`.big`, `.footbar button`). A computer's
  /// lower button is less round, or it would be a pill.
  static const double buttonRadius = 14;
  static const double buttonRadiusDesktop = 10;

  /// A small button inside something else (`.padHeader .paste`,
  /// `.resendOne`), and a small card inside a card.
  static const double smallRadius = 12;

  /// The square button of a top bar (`.square`): on a phone and on a
  /// computer.
  static const double barButtonRadius = 15;
  static const double barButtonRadiusDesktop = 12;

  /// The tile of one device of a transfer (`.slot .targets button`) and a
  /// row of a list that stands alone (`.layout-c .fileLine` is 13).
  static const double tileRadius = 16;
  static const double rowRadius = 13;

  /// The back of an icon (`.dir`).
  static const double iconRadius = 11;

  /// A sheet that comes up from the bottom of a phone, and a box in the
  /// middle of a computer's window (`.sourceBox`).
  static const double sheetRadius = 29;
  static const double boxRadius = 26;

  /// A button with words on it is at least this high: on a phone, and in a
  /// computer's window. The design's own height for a computer is 42; the
  /// screens there are still laid out for 32.
  static const double buttonHeight = 48;
  static const double buttonHeightDesktop = 32;

  /// The side of a top bar's square button.
  static const double barButton = 44;
  static const double barButtonDesktop = 36;

  /// The side of the app's icon in a top bar.
  static const double barIcon = 32;
  static const double barIconDesktop = 28;

  /// The shadow of a card (`--shade`).
  static const List<BoxShadow> cardShadow = [
    BoxShadow(
      color: Color(0x111C2868),
      offset: Offset(0, 3),
      blurRadius: 12,
      spreadRadius: -4,
    ),
    BoxShadow(color: Color(0x09172458), offset: Offset(0, 1), blurRadius: 2),
  ];

  /// How a card on the page is drawn: its fill ([Palette.surface] unless
  /// [color] is given), a hairline round it, its [radius] and, unless
  /// [shadow] is off, the card's shadow.
  static BoxDecoration card(
    Palette p, {
    double radius = cardRadius,
    Color? color,
    bool shadow = true,
  }) => BoxDecoration(
    color: color ?? p.surface,
    border: Border.all(color: p.line),
    borderRadius: BorderRadius.circular(radius),
    boxShadow: shadow ? cardShadow : null,
  );

  /// The shadow alone, for a card that is drawn by something else (a
  /// [Material] with a shape): what stands round it.
  static BoxDecoration shadowOf(double radius) => BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    boxShadow: cardShadow,
  );

  /// The shadow of a box in the middle of a computer's window
  /// (`.sourceBox`).
  static const List<BoxShadow> boxShadow = [
    BoxShadow(color: Color(0x290B255F), offset: Offset(0, 22), blurRadius: 80),
  ];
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

/// The scale to draw [text] at in [style] within [room]: [wanted], or
/// less where its longest word would not fit, so that no word is cut.
TextScaler wholeWordScaler(
  BuildContext context,
  String text,
  TextStyle style,
  double room, {
  TextScaler? wanted,
}) {
  final scaler = wanted ?? MediaQuery.textScalerOf(context);
  final system = MediaQuery.textScalerOf(context).scale(100) / 100;
  final own = scaler.scale(100) / 100;
  // Measured under the system's scale.
  final word = textWidths(context, text, style).word * own / system;
  // A little room to spare: letters are measured to a fraction.
  if (word <= room || word <= 0) return scaler;
  return TextScaler.linear(own * (room - 1) / word);
}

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
/// the system's own typeface. A computer's window ([desktop]) has the same
/// colours as a phone.
ThemeData appTheme(Brightness brightness, {bool desktop = false}) {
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
