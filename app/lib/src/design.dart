import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';

/// The colours of the app, by what they are for: "Iris", a violet without
/// pink and with plain greys, which the owner chose on 2026-12-27 in place
/// of the blue of "Cobalt" (2026-12-25; before that the violet and pink of
/// "V03 Soft Colors"). `docs/decisions.md`, "Iris in place of Cobalt".
/// There is one set for a light screen and one for a dark one; which is
/// shown is the user's choice ([Appearance] in the settings: as the
/// system, light, dark). A phone and a computer have the same colours.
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
    required this.selection,
    required this.online,
    required this.onlineDot,
    required this.offline,
    required this.offlineDot,
    required this.actionLabel,
    required this.outgoingPanel,
    required this.incomingPanel,
    required this.heldPanel,
    required this.onPanel,
    required this.page,
    required this.chosen,
    required this.action,
    required this.actionRim,
    required this.shade,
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

  /// The border and the tick of what is chosen: a device's tile, a choice
  /// of the settings.
  final Color selection;

  /// Whether a device is there, on its tile: the word **Online** and the
  /// count of those that are, the dot before it, and the same two for a
  /// device that is not there. Deeper than [good] and [danger], which
  /// are for what went well and what went wrong.
  final Color online;
  final Color onlineDot;
  final Color offline;
  final Color offlineDot;

  /// The words on a card that sends ([action]).
  final Color actionLabel;

  /// The panel of what is being sent, of what is being received and of
  /// what waits (the page of a transfer, and Home's panels), and the words
  /// on each. On a dark screen they are deeper than [outgoing] and
  /// [incoming], which colour the lists.
  final Color outgoingPanel;
  final Color incomingPanel;
  final Color heldPanel;
  final Color onPanel;

  /// Home's ground, from its lower left corner to its upper right
  /// ([PageGround]): three colours, at [pageStops].
  final List<Color> page;

  /// The fill of a tile that is chosen, from its lower left corner.
  final List<Color> chosen;

  /// A card that sends: its surface, and the thin rim round it, each from
  /// the lower left corner.
  final List<Color> action;
  final List<Color> actionRim;

  /// The shadow of a card (`--shade`).
  final List<BoxShadow> shade;

  /// The symbol of a top bar's button.
  Color get glyph => fileInk;

  /// The ground under the devices in a computer's wide window: a little
  /// deeper than the page in both looks, so that the cards on it are the
  /// lighter ones.
  Color get rail => paper.computeLuminance() < 0.2
      ? const Color(0xFF0B0B10)
      : Color.lerp(paper, soft, 0.75)!;

  /// What is being sent: its bar and its panel, the text on the panel, and
  /// the soft ground of its icon.
  Color get outgoing => accent;
  Color get onOutgoing => onAccent;
  Color get outgoingSoft => tint;

  /// Iris on a light screen. The panels of a transfer are soft grounds
  /// with dark words on them, not solid blocks: the owner found the solid
  /// ones too heavy.
  static const Palette light = Palette(
    paper: Color(0xFFF6F6F9),
    bar: Color(0xFFF6F6F9),
    surface: Color(0xFFFFFFFF),
    soft: Color(0xFFEDEDF3),
    ink: Color(0xFF1A1929),
    muted: Color(0xFF52526A),
    line: Color(0xFFE1E1EB),
    accent: Color(0xFF5540C4),
    onAccent: Color(0xFFFFFFFF),
    tint: Color(0xFFECE9FF),
    good: Color(0xFF087A55),
    warning: Color(0xFF98570A),
    danger: Color(0xFFBF3440),
    goodSoft: Color(0xFFE3F6EE),
    warningSoft: Color(0xFFFFF2DD),
    dangerSoft: Color(0xFFFDEBEC),
    fileCard: Color(0xFFECE9FF),
    fileInk: Color(0xFF5540C4),
    textCard: Color(0xFFECE9FF),
    textInk: Color(0xFF5540C4),
    incoming: Color(0xFF372D8D),
    onIncoming: Color(0xFFFFFFFF),
    incomingSoft: Color(0xFFECE9FF),
    goodTile: Color(0xFFDBF3E9),
    goodTileInk: Color(0xFF066043),
    goodTileLine: Color(0xFF9BD5BA),
    warningTile: Color(0xFFFFF2DD),
    warningTileInk: Color(0xFF854C08),
    warningTileLine: Color(0xFFEBD2AB),
    selection: Color(0xFF5540C4),
    online: Color(0xFF096B4B),
    onlineDot: Color(0xFF0A9562),
    offline: Color(0xFFB6313E),
    offlineDot: Color(0xFFE0434F),
    actionLabel: Color(0xFF1A1929),
    outgoingPanel: Color(0xFFECE9FF),
    incomingPanel: Color(0xFFECE9FF),
    heldPanel: Color(0xFFFFF2DD),
    onPanel: Color(0xFF1A1929),
    page: [Color(0xFFEDEDF6), Color(0xFFF5F5F9), Color(0xFFF9F9FC)],
    chosen: [Color(0xFFECE9FF), Color(0xFFECE9FF)],
    action: [Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
    actionRim: [Color(0xFFE1E1EB), Color(0xFFE1E1EB)],
    shade: Tide.cardShadow,
  );

  /// Iris on a dark screen.
  static const Palette dark = Palette(
    paper: Color(0xFF111117),
    bar: Color(0xFF111117),
    surface: Color(0xFF1B1B25),
    soft: Color(0xFF282836),
    ink: Color(0xFFF3F3F9),
    muted: Color(0xFFAFAFC3),
    line: Color(0xFF303044),
    accent: Color(0xFFB4A9FF),
    onAccent: Color(0xFF15113B),
    tint: Color(0xFF2A2760),
    good: Color(0xFF62DDAE),
    warning: Color(0xFFFFC982),
    danger: Color(0xFFFF9AA3),
    goodSoft: Color(0xFF14362C),
    warningSoft: Color(0xFF3E2D17),
    dangerSoft: Color(0xFF452029),
    fileCard: Color(0xFF2A2760),
    fileInk: Color(0xFFD5D2FA),
    textCard: Color(0xFF2A2760),
    textInk: Color(0xFFD5D2FA),
    incoming: Color(0xFFCBC4FE),
    onIncoming: Color(0xFF15113B),
    incomingSoft: Color(0xFF2B2B5A),
    goodTile: Color(0xFF14362C),
    goodTileInk: Color(0xFF62DDAE),
    goodTileLine: Color(0xFF2E6852),
    warningTile: Color(0xFF3E2D17),
    warningTileInk: Color(0xFFFFC982),
    warningTileLine: Color(0xFF71542F),
    selection: Color(0xFFB4A9FF),
    online: Color(0xFF73E4B9),
    onlineDot: Color(0xFF46D29C),
    offline: Color(0xFFFFA3AB),
    offlineDot: Color(0xFFFF8090),
    actionLabel: Color(0xFFF3F3F9),
    outgoingPanel: Color(0xFF2A2760),
    incomingPanel: Color(0xFF2A2760),
    heldPanel: Color(0xFF3E2D17),
    onPanel: Color(0xFFF3F3F9),
    page: [Color(0xFF191926), Color(0xFF12121A), Color(0xFF111117)],
    chosen: [Color(0xFF2A2760), Color(0xFF2A2760)],
    action: [Color(0xFF1B1B25), Color(0xFF1B1B25)],
    actionRim: [Color(0xFF303044), Color(0xFF303044)],
    shade: Tide.cardShadowDark,
  );

  /// A warning in words that stand on Home's wash ([page]) and not on a
  /// card or the paper. On a light screen the wash is darker than both,
  /// and [warning] falls under 4.5 : 1 on it; this one, the ink of a
  /// waiting device's tile, does not.
  Color get warningOnWash => warningTileInk;

  /// Where the three colours of [page] stand along its line. The design
  /// starts the first 6 % before the corner; the line here starts there.
  static const List<double> pageStops = [0, 0.5 / 1.06, 0.84 / 1.06];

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
    Color? selection,
    Color? online,
    Color? onlineDot,
    Color? offline,
    Color? offlineDot,
    Color? actionLabel,
    Color? outgoingPanel,
    Color? incomingPanel,
    Color? heldPanel,
    Color? onPanel,
    List<Color>? page,
    List<Color>? chosen,
    List<Color>? action,
    List<Color>? actionRim,
    List<BoxShadow>? shade,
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
    selection: selection ?? this.selection,
    online: online ?? this.online,
    onlineDot: onlineDot ?? this.onlineDot,
    offline: offline ?? this.offline,
    offlineDot: offlineDot ?? this.offlineDot,
    actionLabel: actionLabel ?? this.actionLabel,
    outgoingPanel: outgoingPanel ?? this.outgoingPanel,
    incomingPanel: incomingPanel ?? this.incomingPanel,
    heldPanel: heldPanel ?? this.heldPanel,
    onPanel: onPanel ?? this.onPanel,
    page: page ?? this.page,
    chosen: chosen ?? this.chosen,
    action: action ?? this.action,
    actionRim: actionRim ?? this.actionRim,
    shade: shade ?? this.shade,
  );

  @override
  Palette lerp(Palette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    List<Color> mixAll(List<Color> a, List<Color> b) => [
      for (var i = 0; i < a.length; i++) mix(a[i], b[i]),
    ];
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
      selection: mix(selection, other.selection),
      online: mix(online, other.online),
      onlineDot: mix(onlineDot, other.onlineDot),
      offline: mix(offline, other.offline),
      offlineDot: mix(offlineDot, other.offlineDot),
      actionLabel: mix(actionLabel, other.actionLabel),
      outgoingPanel: mix(outgoingPanel, other.outgoingPanel),
      incomingPanel: mix(incomingPanel, other.incomingPanel),
      heldPanel: mix(heldPanel, other.heldPanel),
      onPanel: mix(onPanel, other.onPanel),
      page: mixAll(page, other.page),
      chosen: mixAll(chosen, other.chosen),
      action: mixAll(action, other.action),
      actionRim: mixAll(actionRim, other.actionRim),
      shade: BoxShadow.lerpList(shade, other.shade, t)!,
    );
  }
}

/// The shapes of the approved design: how round things are, and the
/// shadow under what lies on the page. The name is that of the design
/// before "V03 Soft Colors", whose shapes these still are.
abstract final class Tide {
  /// A card or a panel on the page (`--radius`).
  static const double cardRadius = 20;

  /// The tile of a device (`.people .peer`).
  static const double deviceRadius = 18;

  /// The cards that send (`.four .action`): in a computer's small window
  /// they are less round, in its broadest more.
  static const double actionRadius = 21;
  static const double actionRadiusCompact = 17;
  static const double actionRadiusBroad = 24;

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

  /// The shadow of a card on a dark screen.
  static const List<BoxShadow> cardShadowDark = [
    BoxShadow(color: Color(0x22090717), offset: Offset(0, 2), blurRadius: 5),
  ];

  /// The shadow of a card on a light screen. What is drawn takes
  /// [Palette.shade], which is this or [cardShadowDark].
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
    boxShadow: shadow ? p.shade : null,
  );

  /// The shadow alone, for a card that is drawn by something else (a
  /// [Material] with a shape): what stands round it.
  static BoxDecoration shadowOf(Palette p, double radius) => BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    boxShadow: p.shade,
  );

  /// The shadow of a box in the middle of a computer's window
  /// (`.sourceBox`).
  static const List<BoxShadow> boxShadow = [
    BoxShadow(color: Color(0x290B255F), offset: Offset(0, 22), blurRadius: 80),
  ];
}

/// What lies over the window under a box or a sheet (`.veil`).
Color veilOf(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xA6080615)
    : const Color(0x5218213C);

/// The fill of a button that does what cannot be undone, under white
/// words (`.ps-danger`): the danger colour, deeper on a dark screen, where
/// that colour is a pale one for words.
Color dangerFillOf(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFF982C44)
    : Palette.of(context).danger;

/// The small badge of a PDF in a list of files: its ground and its
/// letters, in each look.
(Color ground, Color letters) pdfBadgeOf(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? (const Color(0xFF462633), const Color(0xFFFF989F))
    : (const Color(0xFFFFEDEF), const Color(0xFFBD3844));

/// A gradient along a line at [degrees] as CSS counts them (0 is upwards,
/// 90 to the right) across [box]: its two ends, as `linear-gradient` has
/// them, with the box's corners on the first and the last colour.
ui.Gradient cssGradient(
  Rect box,
  double degrees,
  List<Color> colors, [
  List<double>? stops,
]) {
  final angle = degrees * math.pi / 180;
  final along = Offset(math.sin(angle), -math.cos(angle));
  final half =
      (box.width * math.sin(angle).abs() + box.height * math.cos(angle).abs()) /
      2;
  return ui.Gradient.linear(
    box.center - along * half,
    box.center + along * half,
    colors,
    stops ?? [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)],
  );
}

/// Paints a rounded box filled with a gradient ([fill], at [degrees]), and
/// round it either a rim that is a gradient too ([rim], [rimWidth] wide)
/// or a plain [border].
class SoftPainter extends CustomPainter {
  const SoftPainter({
    required this.fill,
    this.stops,
    this.degrees = 42,
    this.radius = 0,
    this.rim,
    this.rimWidth = 1,
    this.border,
    this.borderWidth = 1,
  });

  final List<Color> fill;
  final List<double>? stops;
  final double degrees;
  final double radius;
  final List<Color>? rim;
  final double rimWidth;
  final Color? border;
  final double borderWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    final outer = RRect.fromRectAndRadius(box, Radius.circular(radius));
    final edge = rim != null ? rimWidth : (border != null ? borderWidth : 0.0);
    if (rim case final rim?) {
      canvas.drawRRect(outer, Paint()..shader = cssGradient(box, degrees, rim));
    } else if (border case final border?) {
      canvas.drawRRect(outer, Paint()..color = border);
    }
    final inner = edge > 0 ? outer.deflate(edge) : outer;
    canvas.drawRRect(
      inner,
      Paint()..shader = cssGradient(inner.outerRect, degrees, fill, stops),
    );
  }

  @override
  bool shouldRepaint(SoftPainter old) =>
      !_same(old.fill, fill) ||
      !_same(old.rim, rim) ||
      old.degrees != degrees ||
      old.radius != radius ||
      old.rimWidth != rimWidth ||
      old.border != border ||
      old.borderWidth != borderWidth;

  static bool _same(List<Color>? a, List<Color>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// The ground of Home, on a phone and in a computer's window: the
/// design's soft wash, from the lower left corner into the page's own
/// colour ([Palette.page], at 36 degrees). The design gives it to Home
/// alone; every other page stands on [Palette.paper]. It is the one place
/// that draws it.
class PageGround extends StatelessWidget {
  const PageGround({super.key, this.wash = true, required this.child});

  /// Whether the wash is drawn. Without it the ground is the plain page:
  /// for a frame that holds Home at one time and another page at another,
  /// and must not build what it holds anew between them.
  final bool wash;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return CustomPaint(
      painter: SoftPainter(
        fill: wash ? p.page : [p.paper, p.paper, p.paper],
        stops: Palette.pageStops,
        degrees: 36,
      ),
      child: child,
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
/// word, and all of it on one line. [scaler] is that of the [Text] where
/// it has one of its own.
({double word, double line}) textWidths(
  BuildContext context,
  String text,
  TextStyle style, {
  TextScaler? scaler,
}) {
  var drawn = DefaultTextStyle.of(context).style.merge(style);
  if (MediaQuery.boldTextOf(context)) {
    drawn = drawn.merge(const TextStyle(fontWeight: FontWeight.bold));
  }
  final painter = TextPainter(
    text: TextSpan(text: text, style: drawn),
    textDirection: Directionality.of(context),
    textScaler: scaler ?? MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
  )..layout();
  final widths = (
    word: painter.minIntrinsicWidth,
    line: painter.maxIntrinsicWidth,
  );
  painter.dispose();
  return widths;
}

/// [line], whose parts have " · " between them ("56.3 MB of 200.0 MB ·
/// 14.0 MB/s"), with each part made one word: its spaces are ones that
/// no line ends at, and none ends after its slash. Where it is drawn, a
/// line ends only between two parts.
String partsWhole(String line) => line
    .split(' · ')
    .map((part) => part.replaceAll(' ', '\u00A0').replaceAll('/', '/\u2060'))
    .join(' · ');

/// [line] with each number kept with its unit ("56.3 MB", "14.0 MB/s"):
/// no line ends between the two, nor after a slash. For where a whole
/// part ([partsWhole]) is wider than its place.
String unitsWhole(String line) => line
    .replaceAllMapped(RegExp(r'(\d) (?=\S)'), (found) => '${found[1]}\u00A0')
    .replaceAll('/', '/\u2060');

/// [line] ("56.3 MB of 200.0 MB · 14.0 MB/s", or only its first part,
/// before the speed is known) as the lines it is drawn in, each of which
/// is drawn as one line. Where they end is decided by [samples] alone:
/// the same line with the widest numbers it can show and all its parts,
/// once for each set of units it can have (a megabyte is not as wide as a
/// gigabyte), all of the same words in the same order. And by [fits],
/// which says whether a text fits on one line of the place. So the lines
/// stay as they are while the numbers change.
///
/// Where every one of [samples] fits, [line] is one line ([partsWhole]).
/// Else each part has lines of its own: the samples' parts are cut where
/// one of them must be, between two words and never between a number and
/// its unit ([unitsWhole]), and [line]'s parts are cut after the same
/// words. A part that [line] does not have yet keeps its lines, empty.
List<String> steadyLines(
  String line,
  List<String> samples,
  bool Function(String text) fits,
) {
  if (samples.isEmpty || samples.every((wide) => fits(partsWhole(wide)))) {
    return [partsWhole(line)];
  }
  List<String> words(String part) => unitsWhole(part).split(' ');
  final parts = line.split(' · ');
  // Each sample's parts, as words.
  final wide = [
    for (final sample in samples)
      [for (final part in sample.split(' · ')) words(part)],
  ];
  final lines = <String>[];
  for (var i = 0; i < wide.first.length; i++) {
    final shapes = [
      for (final sample in wide)
        if (i < sample.length) sample[i],
    ];
    final most = shapes.fold(
      0,
      (n, shape) => shape.length > n ? shape.length : n,
    );
    // How many words each line of this part takes.
    final counts = <int>[];
    var from = 0;
    for (var word = 0; word < most; word++) {
      final longer = [
        for (final shape in shapes)
          shape
              .sublist(
                from.clamp(0, shape.length),
                (word + 1).clamp(0, shape.length),
              )
              .join(' '),
      ];
      if (word > from && !longer.every(fits)) {
        counts.add(word - from);
        from = word;
      }
    }
    counts.add(most - from);
    final own = i < parts.length ? words(parts[i]) : const <String>[];
    var at = 0;
    for (final (n, count) in counts.indexed) {
      final end = n == counts.length - 1
          ? own.length
          : (at + count).clamp(0, own.length);
      lines.add(at < end ? own.sublist(at, end).join(' ') : ' ');
      if (end > at) at = end;
    }
  }
  return lines;
}

/// [text] with each of its digits replaced by the digit that is widest
/// in [style] here: as wide as [text] can get while its numbers change.
String widestDigits(BuildContext context, String text, TextStyle style) {
  var widest = '0';
  var width = -1.0;
  for (var digit = 0; digit < 10; digit++) {
    final wide = textWidths(context, '$digit', style).line;
    if (wide > width) {
      width = wide;
      widest = '$digit';
    }
  }
  return text.replaceAll(RegExp(r'\d'), widest);
}

/// How high [text] is in [style] as a [Text] here draws it in a place
/// [width] wide.
double textHeight(
  BuildContext context,
  String text,
  TextStyle style,
  double width,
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
  )..layout(maxWidth: width < 0 ? 0 : width);
  final height = painter.height;
  painter.dispose();
  return height;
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
    scrim: const Color(0xFF18213C),
  );
  // Material spaces its small letters for Roboto, by up to half a point.
  // The letters of a Mac, an iPhone and Windows are drawn to stand
  // without it.
  final platform = defaultTargetPlatform;
  final material = Typography.material2021(
    platform: platform,
    colorScheme: scheme,
  );
  TextTheme plain(TextTheme theme) => theme.apply(letterSpacingFactor: 0);
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    typography: platform == TargetPlatform.android
        ? material
        : material.copyWith(
            englishLike: plain(material.englishLike),
            dense: plain(material.dense),
            tall: plain(material.tall),
          ),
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
