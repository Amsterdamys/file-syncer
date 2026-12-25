import 'package:flutter/material.dart';

import 'design.dart';
import 'l10n.dart';
import 'parts.dart' show HitSlack;
import 'settings.dart';
import 'sheets.dart' show Device;
import 'symbols.dart';

// What the settings of the design "Tide" and the pages they open are made
// of (`prefs.css`): the control with a few segments, the headings, the
// cards with their lines, the links, the tinted notes, and the small
// picture of which way the six digits go.

/// How wide the settings' column is at the most (`.prefs`), and the pages
/// they open (`.ps-page`).
const double kPrefsWidth = 620;
const double kPrefsPageWidth = 470;

/// One of a few things to choose, of which one is chosen: the three
/// sections of the settings (`.ps-tabs`), or, [inCard], the two ways of a
/// setting inside its card (`.ps-pick`). The segments are equally wide,
/// side by side; where a word of one would be cut in two, as in very large
/// letters, they stand one under the other.
class Segmented<T> extends StatelessWidget {
  const Segmented({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    required this.label,
    this.inCard = false,
  });

  final T value;

  /// Each choice with its words, in their order.
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  /// What the choice is about, for a screen reader.
  final String label;
  final bool inCard;

  static TextStyle _style(Color color) => TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    height: 1.2,
    color: color,
  );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    // A segment is drawn 44 high; on a phone a finger gets 48: 2 of the
    // frame over and under it, and of the gap to its neighbour.
    Widget segment(T key, String words) => HitSlack.onPhone(
      context,
      over: 2,
      child: _Segment(
        key: ValueKey('segment-$key'),
        words: words,
        selected: key == value,
        inCard: inCard,
        onTap: () => onChanged(key),
      ),
    );
    final lines = LayoutBuilder(
      builder: (context, box) {
        final count = options.length;
        final room = (box.maxWidth - 4 * (count - 1)) / count - 12;
        final beside = options.values.every(
          (words) => wordsFit(context, words, _style(p.ink), room),
        );
        if (!beside) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              for (final MapEntry(:key, value: words) in options.entries)
                segment(key, words),
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 4,
            children: [
              for (final MapEntry(:key, value: words) in options.entries)
                Expanded(child: segment(key, words)),
            ],
          ),
        );
      },
    );
    final body = HitSlack.onPhone(context, over: 2, child: lines);
    return Semantics(
      container: true,
      label: label,
      child: inCard
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: body,
            )
          : Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                // On a dark screen the control is a card, and what is
                // chosen in it is raised (`tones.css`).
                color: Theme.of(context).brightness == Brightness.dark
                    ? p.surface
                    : Color.alphaBlend(
                        p.accent.withValues(alpha: 0.07),
                        p.soft,
                      ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: body,
            ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    super.key,
    required this.words,
    required this.selected,
    required this.inCard,
    required this.onTap,
  });

  final String words;
  final bool selected;
  final bool inCard;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final radius = BorderRadius.circular(12);
    // On a dark screen the grounds are close to each other (1.2 to 1):
    // the chosen one has an edge in the accent too.
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: words,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: selected && !inCard ? p.shade : null,
        ),
        child: Material(
          color: !selected
              ? Colors.transparent
              : inCard || dark
              ? p.tint
              : p.surface,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: selected && dark
                ? BorderSide(color: p.selection, width: 1.2)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ExcludeSemantics(
              child: Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                alignment: Alignment.center,
                child: Text(
                  words,
                  textAlign: TextAlign.center,
                  style: Segmented._style(selected ? p.glyph : p.muted),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// **Appearance**, the first thing of Settings → App: the three looks to
/// choose from, each a tile with its sign and its name, and under them
/// what the chosen one does. The chosen tile has a tick, also where two
/// of them look the same. Side by side; where a name would be cut in two,
/// as in very large letters, one under the other.
class AppearanceChoice extends StatelessWidget {
  const AppearanceChoice({
    super.key,
    required this.s,
    required this.value,
    required this.onChanged,
  });

  final Strings s;
  final Appearance value;
  final ValueChanged<Appearance> onChanged;

  static const double _gap = 10;
  static const double _padX = 8;

  static TextStyle _style(Color color) => TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
    height: 1.2,
    color: color,
  );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final looks = {
      Appearance.system: (Symbol.contrast, s.appearanceSystem),
      Appearance.light: (Symbol.sun, s.appearanceLight),
      Appearance.dark: (Symbol.moon, s.appearanceDark),
    };
    final note = switch (value) {
      Appearance.system => s.appearanceSystemNote,
      Appearance.light => s.appearanceLightNote,
      Appearance.dark => s.appearanceDarkNote,
    };
    Widget tile(Appearance look, {required bool beside}) => _LookTile(
      key: ValueKey('appearance-${look.name}'),
      symbol: looks[look]!.$1,
      words: looks[look]!.$2,
      chosen: look == value,
      beside: beside,
      style: _style,
      onTap: () => onChanged(look),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          label: s.appearance,
          child: LayoutBuilder(
            builder: (context, box) {
              final room = (box.maxWidth - 2 * _gap) / 3 - 2 * _padX;
              final beside = looks.values.every(
                (look) => wordsFit(context, look.$2, _style(p.ink), room),
              );
              if (!beside) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: _gap,
                  children: [
                    for (final look in looks.keys) tile(look, beside: false),
                  ],
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: _gap,
                  children: [
                    for (final look in looks.keys)
                      Expanded(child: tile(look, beside: true)),
                  ],
                ),
              );
            },
          ),
        ),
        Semantics(
          liveRegion: true,
          child: Padding(
            key: const ValueKey('appearance-note'),
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              note,
              style: TextStyle(fontSize: 14.5, height: 1.4, color: p.muted),
            ),
          ),
        ),
      ],
    );
  }
}

/// One look of [AppearanceChoice]. [beside], it stands in a row of three,
/// its sign over its name; else it is a row of its own, the sign before
/// the name.
class _LookTile extends StatefulWidget {
  const _LookTile({
    super.key,
    required this.symbol,
    required this.words,
    required this.chosen,
    required this.beside,
    required this.style,
    required this.onTap,
  });

  final Symbol symbol;
  final String words;
  final bool chosen;
  final bool beside;
  final TextStyle Function(Color color) style;
  final VoidCallback onTap;

  @override
  State<_LookTile> createState() => _LookTileState();
}

class _LookTileState extends State<_LookTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final chosen = widget.chosen;
    final ring =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final sign = SymbolIcon(widget.symbol, size: 23, color: p.glyph);
    final words = Text(
      widget.words,
      textAlign: widget.beside ? TextAlign.center : TextAlign.start,
      style: widget.style(chosen ? p.glyph : p.ink),
    );
    final tick = Container(
      key: const ValueKey('appearance-tick'),
      width: 17,
      height: 17,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: p.selection, shape: BoxShape.circle),
      child: SymbolIcon(Symbol.check, size: 12, color: p.onAccent),
    );
    return Semantics(
      button: true,
      selected: chosen,
      inMutuallyExclusiveGroup: true,
      label: widget.words,
      child: CustomPaint(
        painter: SoftPainter(
          fill: chosen ? p.chosen : [p.surface, p.surface],
          degrees: 40,
          radius: Tide.deviceRadius,
          border: ring ? p.ink : (chosen ? p.selection : p.line),
          borderWidth: ring || chosen ? 2 : 1,
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Tide.deviceRadius),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onFocusChange: (focused) => setState(() => _focused = focused),
            child: ExcludeSemantics(
              child: Stack(
                children: [
                  Container(
                    constraints: BoxConstraints(
                      minHeight: widget.beside ? 76 : 52,
                    ),
                    padding: EdgeInsets.symmetric(
                      horizontal: widget.beside ? AppearanceChoice._padX : 16,
                      vertical: 12,
                    ),
                    child: widget.beside
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(child: sign),
                              const SizedBox(height: 8),
                              words,
                            ],
                          )
                        : Row(
                            children: [
                              sign,
                              const SizedBox(width: 12),
                              Expanded(child: words),
                              // The tick's room.
                              const SizedBox(width: 22),
                            ],
                          ),
                  ),
                  if (chosen)
                    PositionedDirectional(top: 8, end: 8, child: tick),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small heading over rows of plain text. It grows with the system's
/// text as they do, or it would end up smaller than what it is over; a
/// word that would then be cut is drawn as large as it fits. (The big
/// heading of a page grows less: `headingScaler`.)
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, required this.style, this.align});

  final String text;
  final TextStyle style;
  final TextAlign? align;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Text(
      text,
      textAlign: align,
      textScaler: wholeWordScaler(context, text, style, box.maxWidth),
      style: style,
    ),
  );
}

/// A heading over a card of the settings (`.prefs h3`); [first] has no
/// room above it.
class PrefsHeading extends StatelessWidget {
  const PrefsHeading(this.text, {super.key, this.first = false});

  final String text;
  final bool first;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: first ? 0 : 24, bottom: 11),
    child: Semantics(
      header: true,
      child: SectionTitle(
        text,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.6,
          height: 1.3,
          color: Palette.of(context).ink,
        ),
      ),
    ),
  );
}

/// A card of the settings (`.ps-box`): white, a hairline round it, its
/// lines one under the other with a hairline between them.
class PrefsCard extends StatelessWidget {
  const PrefsCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: p.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, child) in children.indexed) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
              child,
            ],
          ],
        ),
      ),
    );
  }
}

/// How a line of a card names what it holds.
TextStyle prefsLabel(Palette p) => TextStyle(
  fontSize: 15,
  fontWeight: FontWeight.w600,
  letterSpacing: -0.3,
  height: 1.3,
  color: p.ink,
);

/// A line of a [PrefsCard] (`.ps-line`): what it is at the left, what it
/// holds or does at the right. Where the two do not fit one line, the
/// second stands under the first, and no word is cut.
class PrefsLine extends StatelessWidget {
  const PrefsLine({super.key, required this.label, required this.end});

  final String label;
  final Widget end;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 55),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runAlignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          Text(label, style: prefsLabel(Palette.of(context))),
          end,
        ],
      ),
    ),
  );
}

/// A line of a [PrefsCard] that is on or off (`.ps-toggle`): all of it
/// answers a tap, and a screen reader hears its name and how it stands.
class PrefsSwitch extends StatelessWidget {
  const PrefsSwitch({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final change = onChanged;
    // On a light screen: the accent when on, grey when off, a white knob
    // on both. On a dark one those two are equally light and the white
    // knob is lost on either, so off is a dark track with a rim and a
    // grey knob, and the knob of on is dark: the two differ in how light
    // they are, not in their hue alone.
    final dark = Theme.of(context).brightness == Brightness.dark;
    final track = value ? p.accent : (dark ? p.soft : p.muted);
    final knob = value ? p.onAccent : (dark ? p.muted : Colors.white);
    return Semantics(
      toggled: value,
      label: label,
      child: InkWell(
        onTap: change == null ? null : () => change(!value),
        child: ExcludeSemantics(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 55),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(child: Text(label, style: prefsLabel(p))),
                  const SizedBox(width: 12),
                  AnimatedContainer(
                    key: const ValueKey('switch-track'),
                    duration: const Duration(milliseconds: 120),
                    width: 44,
                    height: 26,
                    alignment: value
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: track,
                      borderRadius: BorderRadius.circular(16),
                      // The rim takes none of the knob's room: it is
                      // drawn on the track's own edge.
                      border: Border.all(
                        color: !value && dark ? p.muted : track,
                        width: 1.5,
                        strokeAlign: BorderSide.strokeAlignInside,
                      ),
                    ),
                    // With the rim, 3 round the knob as before.
                    child: Padding(
                      padding: const EdgeInsets.all(1.5),
                      child: Container(
                        key: const ValueKey('switch-knob'),
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: knob,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Words that do something, without a frame (`.ps-link`): in the accent,
/// or, [quiet], muted (`.ps-recover`); 44 high for a finger. Without
/// [onPressed] it is off.
class PrefsLink extends StatelessWidget {
  const PrefsLink({
    super.key,
    required this.label,
    required this.onPressed,
    this.symbol,
    this.after,
    this.quiet = false,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;

  /// A sign before the words, and one [after] them.
  final Symbol? symbol;
  final Symbol? after;
  final bool quiet;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final color = quiet ? p.muted : p.accent;
    return Opacity(
      opacity: onPressed == null ? 0.5 : 1,
      child: TextButton(
        onPressed: onPressed,
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(color),
          backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
          overlayColor: WidgetStatePropertyAll(color.withValues(alpha: 0.08)),
          // A finger gets Android's 48; a pointer needs less.
          minimumSize: WidgetStatePropertyAll(
            Size(0, Device.phoneOf(context) ? 48 : 44),
          ),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          side: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.focused) &&
                    FocusManager.instance.highlightMode ==
                        FocusHighlightMode.traditional
                ? BorderSide(color: p.accent, width: 2)
                : BorderSide.none,
          ),
          textStyle: WidgetStatePropertyAll(
            (Theme.of(context).textTheme.labelLarge ?? const TextStyle())
                .copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                  height: 1.3,
                ),
          ),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (symbol case final symbol?) ...[
              SymbolIcon(symbol, size: 16, color: color),
              const SizedBox(width: 7),
            ],
            Flexible(
              child: Semantics(
                label: semanticLabel,
                excludeSemantics: semanticLabel != null,
                child: Text(label),
              ),
            ),
            if (after case final after?) ...[
              const SizedBox(width: 6),
              SymbolIcon(after, size: 15, color: color),
            ],
          ],
        ),
      ),
    );
  }
}

/// Muted words that explain (`.ps-note`), 9 under what is above them; as
/// the [lead] of a page they are a little larger, with 19 under them.
class PrefsNote extends StatelessWidget {
  const PrefsNote(this.text, {super.key, this.lead = false});

  final String text;
  final bool lead;

  @override
  Widget build(BuildContext context) => Padding(
    padding: lead
        ? const EdgeInsets.only(bottom: 19)
        : const EdgeInsets.only(top: 9),
    child: Text(
      text,
      style: TextStyle(
        fontSize: lead ? 15 : 14,
        height: 1.48,
        color: Palette.of(context).muted,
      ),
    ),
  );
}

/// Words on a tinted ground that say how something stands: green for what
/// is well (`.ps-feedback`), amber for what to mind (`.ps-warning`). A
/// screen reader hears them when they appear.
class NoticeBox extends StatelessWidget {
  const NoticeBox(
    this.text, {
    super.key,
    this.warning = false,
    this.more = const [],
  });

  final String text;
  final bool warning;

  /// Further lines under [text], each a paragraph of its own.
  final List<String> more;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: warning ? p.warningSoft : p.goodSoft,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            for (final line in [text, ...more])
              Text(
                line,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: warning ? p.warning : p.ink,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Which way the six digits go, drawn (`.ps-map`): this device at the
/// left, named [here], the other at the right, named [other], and an arrow
/// between them. The one that shows the digits is solid, with three dots;
/// the one they are typed on is an outline with three dashes. While a
/// device is added the arrow points away from this one; to [join], at it.
///
/// A [computer] is drawn as one, with the other as a phone; a phone the
/// other way round. Of the colour around it unless [color] is given. For
/// the eye alone: the words beside it say the same.
class CodePath extends StatelessWidget {
  const CodePath({
    super.key,
    required this.join,
    required this.computer,
    required this.here,
    required this.other,
    this.color,
    this.scale = 1,
  });

  final bool join;
  final bool computer;
  final String here;
  final String other;
  final Color? color;

  /// 1 in a card of the settings; larger on the pages of the digits.
  final double scale;

  @override
  Widget build(BuildContext context) {
    final color =
        this.color ??
        DefaultTextStyle.of(context).style.color ??
        Palette.of(context).accent;
    Widget end(bool asComputer, bool origin, String name) => SizedBox(
      width: 52 * scale,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 46 * scale,
            height: 40 * scale,
            child: CustomPaint(
              painter: _ScreenPainter(
                computer: asComputer,
                origin: origin,
                color: color,
                paper: Palette.of(context).surface,
              ),
            ),
          ),
          SizedBox(height: 4 * scale),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              name,
              maxLines: 1,
              softWrap: false,
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: 12 * scale,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.25,
                height: 1.25,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          end(computer, !join, here),
          Padding(
            padding: EdgeInsets.only(top: 10 * scale),
            child: SymbolIcon(
              join ? Symbol.arrowLeft : Symbol.arrowRight,
              size: 20 * scale,
              color: color,
            ),
          ),
          end(!computer, join, other),
        ],
      ),
    );
  }
}

/// One device of a [CodePath], in a box of 46 by 40: a phone 24 by 37, or
/// a computer's screen 39 by 28 on its base.
class _ScreenPainter extends CustomPainter {
  const _ScreenPainter({
    required this.computer,
    required this.origin,
    required this.color,
    required this.paper,
  });

  final bool computer;
  final bool origin;
  final Color color;
  final Color paper;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 46, size.height / 40);
    final solid = Paint()..color = color;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final screen = computer
        ? const Rect.fromLTWH(3.5, 4, 39, 28)
        : const Rect.fromLTWH(11, 1.5, 24, 37);
    final body = RRect.fromRectAndRadius(screen, const Radius.circular(5));
    canvas.drawRRect(body, Paint()..color = origin ? color : paper);
    canvas.drawRRect(body.deflate(1), line);
    final mark = Paint()..color = origin ? paper : color;
    if (computer) {
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          const Rect.fromLTWH(1.5, 35, 43, 3),
          bottomLeft: const Radius.circular(3),
          bottomRight: const Radius.circular(3),
        ),
        solid,
      );
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(19, 33.5, 8, 2),
          const Radius.circular(1),
        ),
        mark,
      );
    }
    // Three dots where the digits are shown, three dashes where they are
    // typed.
    final middle = screen.center.dy - (computer ? 0 : 2);
    for (final dx in const [-6.0, 0.0, 6.0]) {
      final at = Offset(screen.center.dx + dx, middle);
      if (origin) {
        canvas.drawCircle(at, 1.5, mark);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: at.translate(0, 3), width: 4, height: 1.6),
            const Radius.circular(0.8),
          ),
          mark,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ScreenPainter old) =>
      old.computer != computer ||
      old.origin != origin ||
      old.color != color ||
      old.paper != paper;
}
