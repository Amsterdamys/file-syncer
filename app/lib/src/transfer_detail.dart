import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'design.dart';
import 'l10n.dart';
import 'parts.dart' show HitSlack, Openable;
import 'own_bar.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'tide_page.dart';
import 'transfer_parts.dart';

// What the page that follows a transfer is made of, in the design "Tide"
// (`designs/latest/prototype/views.js`, `progress.css`): the tiles of the
// devices, the big panel of the one that is looked at, the groups of its
// files, and the column that holds them over its own foot. A send and an
// arrival are drawn from the same pieces, in their own colours.

/// Which way a transfer goes: it decides the colour of what moves.
enum Way { out, incoming }

/// The colour of what moves in [way], and the colour of words on it.
(Color tone, Color on) flowColors(Palette p, Way way) => switch (way) {
  Way.out => (p.outgoing, p.onOutgoing),
  Way.incoming => (p.incoming, p.onIncoming),
};

/// The ground of the big panel of a transfer that goes this [way], and
/// the colour of what is written on it. It is a soft ground with dark
/// words, as Home's panels are (the owner, 2026-12-25: a solid panel was
/// too heavy); the arrow, the percentage and the bar on it are in
/// [Palette.accent].
(Color panel, Color on) panelColors(Palette p, Way way) => switch (way) {
  Way.out => (p.outgoingPanel, p.onPanel),
  Way.incoming => (p.incomingPanel, p.onPanel),
};

/// How long a bar or a fill takes to reach its new place; no time at all
/// where the system asks for less motion.
Duration barMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 240);

/// A bar that shows how far something is (`.meter`): [height] high, the
/// part that is through in [color] on [track]. It glides to a new place,
/// and jumps there where the system asks for less motion. A screen reader
/// hears [label] with [value] ("57%"), and is not told of every step.
class TransferBar extends StatelessWidget {
  const TransferBar({
    super.key,
    required this.fraction,
    required this.color,
    required this.track,
    required this.label,
    required this.value,
    this.height = 10,
  });

  final double fraction;
  final Color color;
  final Color track;
  final String label;
  final String value;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    value: value,
    child: ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: Container(
          height: height,
          color: track,
          alignment: AlignmentDirectional.centerStart,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: fraction.clamp(0.0, 1.0)),
            duration: barMotion(context),
            builder: (context, part, _) => FractionallySizedBox(
              key: const ValueKey('bar-fill'),
              widthFactor: part,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(height),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// What a device's tile is like: as any other, with everything delivered
/// (green), or with something that did not get there (amber).
enum TileTone { plain, good, missed }

/// One device of a send, for its tile.
class TileView {
  const TileView({
    required this.id,
    required this.name,
    required this.state,
    this.tone = TileTone.plain,
  });

  /// The device's id: what the page remembers as the one looked at.
  final String id;
  final String name;

  /// How it stands, under its name: "Sending · 28%", "Next", "Delivered".
  final String state;
  final TileTone tone;
}

/// The devices of a send as tiles (`.targets`): two beside each other,
/// each with its name over how it stands; one under the other where the
/// words would not fit two columns. More than two rows scroll in a box of
/// their own. Choosing one looks at that device's files and changes
/// nothing else; the one that is looked at has the stronger frame,
/// whatever its colour says about it.
class RecipientTiles extends StatelessWidget {
  const RecipientTiles({
    super.key,
    required this.tiles,
    required this.chosen,
    required this.onChoose,
    this.way = Way.out,
    this.dense = false,
  });

  /// Lower tiles, for a window with little room.
  final bool dense;

  final List<TileView> tiles;

  /// The id of the tile that is looked at.
  final String? chosen;
  final void Function(String id) onChoose;
  final Way way;

  static const _stateStyle = TextStyle(
    fontSize: 13,
    height: 1.25,
    fontWeight: FontWeight.w500,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = 9.0;
      // More than two rows scroll: then a bar stands beside them.
      double half(double lane) => (box.maxWidth - lane - gap) / 2;
      // Two columns while every tile's words keep whole in half the row.
      final two =
          tiles.length > 1 &&
          tiles.every(
            (tile) => wordsFit(
              context,
              tile.state,
              _stateStyle,
              half(tiles.length > 4 ? kBarLane : 0) -
                  28 -
                  (tile.tone == TileTone.good ? 21 : 0),
            ),
          );
      final columns = two ? 2 : 1;
      final rows = <Widget>[
        for (var i = 0; i < tiles.length; i += columns)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = i; j < i + columns; j++) ...[
                    if (j > i) const SizedBox(width: gap),
                    Expanded(
                      child: j < tiles.length
                          ? RecipientTile(
                              key: ValueKey('tile-${tiles[j].id}'),
                              view: tiles[j],
                              chosen: tiles[j].id == chosen,
                              onTap: () => onChoose(tiles[j].id),
                              way: way,
                              dense: dense,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ];
      final grid = Column(mainAxisSize: MainAxisSize.min, children: rows);
      if (rows.length <= 2) return grid;
      // The design shows two rows and the top of a third (147 high);
      // larger text gets more.
      final scale = MediaQuery.textScalerOf(context).scale(100) / 100;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: 147 * math.max(1.0, scale)),
        child: OwnBar(
          builder: (context, scroll) => SingleChildScrollView(
            key: const ValueKey('tiles-scroll'),
            controller: scroll,
            primary: false,
            padding: const EdgeInsets.only(right: kBarLane),
            child: grid,
          ),
        ),
      );
    },
  );
}

/// One device's tile (`.targets button`): a button of two lines. A long
/// name is cut at the tile's end; pointing at the tile shows all of it,
/// and a screen reader hears all of it.
class RecipientTile extends StatefulWidget {
  const RecipientTile({
    super.key,
    required this.view,
    required this.chosen,
    required this.onTap,
    this.way = Way.out,
    this.dense = false,
  });

  final bool dense;
  final TileView view;
  final bool chosen;
  final VoidCallback onTap;
  final Way way;

  @override
  State<RecipientTile> createState() => _RecipientTileState();
}

class _RecipientTileState extends State<RecipientTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final view = widget.view;
    final chosen = widget.chosen;
    final (tone, _) = flowColors(p, widget.way);
    final soft = widget.way == Way.out ? p.outgoingSoft : p.incomingSoft;
    final (
      Color back,
      Color ink,
      Color quiet,
      Color line,
      Color strong,
    ) = switch (view.tone) {
      TileTone.plain => (
        chosen ? soft : p.surface,
        chosen ? tone : p.ink,
        chosen ? tone : p.muted,
        p.line,
        tone,
      ),
      TileTone.good => (
        p.goodTile,
        p.goodTileInk,
        p.goodTileInk,
        p.goodTileLine,
        p.good,
      ),
      TileTone.missed => (
        p.warningTile,
        p.warningTileInk,
        p.warningTileInk,
        p.warningTileLine,
        p.warning,
      ),
    };
    final ring =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final state = Text(
      view.state,
      style: RecipientTiles._stateStyle.copyWith(
        color: quiet,
        fontWeight: chosen ? FontWeight.w600 : FontWeight.w500,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return Semantics(
      button: true,
      selected: chosen,
      label: view.name,
      value: view.state,
      child: Tooltip(
        message: view.name,
        excludeFromSemantics: true,
        child: Material(
          color: back,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Tide.tileRadius),
            side: ring
                ? BorderSide(color: p.ink, width: 2)
                : BorderSide(
                    color: chosen ? strong : line,
                    width: chosen ? 1.6 : 1,
                  ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onFocusChange: (focused) => setState(() => _focused = focused),
            child: ExcludeSemantics(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: widget.dense ? 6 : 11,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      view.name,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.2,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.39,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (view.tone == TileTone.good)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SymbolIcon(
                            Symbol.checkCircle,
                            size: 16,
                            color: p.good,
                          ),
                          const SizedBox(width: 5),
                          Flexible(child: state),
                        ],
                      )
                    else
                      state,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What the big panel is like: something moves out or comes in (a solid
/// panel in the direction's colour), something is waited for or did not
/// all get there (amber), or everything is there (green).
enum HeroTone { moving, held, good }

/// What the numbers of a big panel are at their widest, so that the
/// panel can be laid out once for all of them: its lines must not come
/// and go while a transfer runs.
class HeroSteady {
  const HeroSteady({
    required this.info,
    required this.count,
    required this.left,
  });

  /// For a panel whose files move, in the language of [s]. [count] is the
  /// line of the files when all of them are through ("5 of 5 sent").
  HeroSteady.of(Strings s, {required this.count})
    : info = [
        // Megabytes of megabytes, megabytes of gigabytes, gigabytes of
        // gigabytes: the units are not equally wide.
        for (final (done, total) in const [
          (999900000, 999900000),
          (999900000, 999900000000),
          (999900000000, 999900000000),
        ])
          s.meter(done: done, total: total, speed: 999900000),
      ],
      left = [
        s.timeLeftLine(const Duration(hours: 23, minutes: 59)),
        s.timeLeftLine(Duration.zero),
      ];

  /// [HeroView.info] with the largest numbers and its speed, once for
  /// each set of units it can have: "999.9 MB of 999.9 GB · 999.9 MB/s".
  final List<String> info;

  /// [HeroView.count] at its longest.
  final String count;

  /// The shapes [HeroView.left] can have, each at its longest.
  final List<String> left;
}

/// What the big panel of the device that is looked at says.
class HeroView {
  const HeroView({
    required this.tone,
    required this.title,
    this.info,
    this.infoInParts = false,
    this.steady,
    this.percent,
    this.fraction,
    this.count,
    this.left,
    this.clock,
    this.notes = const [],
  });

  final HeroTone tone;

  /// [info] is made of parts with " · " between them, each of which
  /// stays whole where it is drawn ("56.3 MB of 200.0 MB", "14.0 MB/s"):
  /// a line ends only between two of them ([partsWhole]).
  final bool infoInParts;

  /// For a panel whose numbers change while it is shown: what they are at
  /// their widest. The panel is then laid out by these and by the room
  /// alone, and stands still: [info] is one line where the widest fits,
  /// else the amount and the speed on lines of their own, and the room
  /// of the speed and of [left] is kept before they are known.
  final HeroSteady? steady;

  /// "To iPad", "From iPad", "Delivered to iPad".
  final String title;

  /// Under the title: "56.3 MB of 200 MB · 14 MB/s", or what is the
  /// matter.
  final String? info;

  /// How far it is, as "28%" and as a part of 1: only while something
  /// moves and that was measured.
  final String? percent;
  final double? fraction;

  /// Under the bar: "0 of 5 sent", and "Less than a minute left" once
  /// that can be told.
  final String? count;
  final String? left;

  /// How long a device is still waited for: "7:48 left to reconnect".
  final String? clock;

  /// More lines under all of that: advice, a reason, where files went.
  final List<String> notes;
}

/// The big panel (`.hero`): a badge with the direction's arrow, the
/// title with what is under it, the percentage, the bar, and what stands
/// under the bar. Its bar is one thing for a screen reader, named by the
/// title, with the percentage as its value.
class TransferHero extends StatelessWidget {
  const TransferHero({
    super.key,
    required this.view,
    required this.way,
    this.dense = false,
  });

  /// A lower panel, for a window with little room.
  final bool dense;
  final HeroView view;
  final Way way;

  /// What stands under the bar of a panel that stands still, [width]
  /// wide: how many files are through, and how long it still takes. Both
  /// on one line where they fit at their widest ([steady]); else one
  /// under the other, each in the room it takes at its widest, which the
  /// time has before it is known.
  Widget _steadyUnder(
    BuildContext context,
    HeroSteady steady,
    double width,
    TextStyle countStyle,
    TextStyle leftStyle,
  ) {
    final count = view.count ?? '';
    final left = view.left;
    final wideCount = widestDigits(context, steady.count, countStyle);
    final wideLeft = [
      for (final shape in steady.left) widestDigits(context, shape, leftStyle),
    ];
    final leftWidth = wideLeft.fold(
      0.0,
      (most, shape) => [
        most,
        textWidths(context, shape, leftStyle).line,
      ].reduce((a, b) => a > b ? a : b),
    );
    final together =
        textWidths(context, wideCount, countStyle).line + 12 + leftWidth <=
        width;
    final countText = Text(
      count,
      key: const ValueKey('hero-count'),
      style: countStyle,
      maxLines: together ? 1 : null,
      softWrap: !together,
    );
    final leftText = left == null
        ? null
        : Text(
            left,
            key: const ValueKey('hero-left'),
            style: leftStyle,
            maxLines: together ? 1 : null,
            softWrap: !together,
          );
    if (together) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [countText, ?leftText],
      );
    }
    final leftHeight = wideLeft.fold(
      0.0,
      (most, shape) => [
        most,
        textHeight(context, shape, leftStyle, width),
      ].reduce((a, b) => a > b ? a : b),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: width,
          height: textHeight(context, wideCount, countStyle, width),
          child: countText,
        ),
        const SizedBox(height: 2),
        SizedBox(width: width, height: leftHeight, child: leftText),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (tone, onTone) = panelColors(p, way);
    final (Color back, Color ink, Color? line) = switch (view.tone) {
      HeroTone.moving => (tone, onTone, null),
      HeroTone.held => (p.warningTile, p.warningTileInk, p.warningTileLine),
      HeroTone.good => (p.goodTile, p.goodTileInk, p.goodTileLine),
    };
    // What stands out on the panel: its sign, its percentage, its bar.
    final mark = view.tone == HeroTone.moving ? p.accent : ink;
    final arrow = way == Way.out ? Symbol.arrowUp : Symbol.arrowDown;
    final badge = switch (view.tone) {
      HeroTone.good => Container(
        width: 39,
        height: 39,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: p.good, shape: BoxShape.circle),
        child: SymbolIcon(Symbol.check, size: 22, color: p.goodTile),
      ),
      HeroTone.moving => Container(
        width: 39,
        height: 39,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(14),
        ),
        child: SymbolIcon(arrow, size: 21, color: mark),
      ),
      HeroTone.held => Container(
        width: 39,
        height: 39,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(14),
        ),
        child: SymbolIcon(arrow, size: 21, color: ink),
      ),
    };
    const titleStyle = TextStyle(
      fontSize: 18,
      height: 1.25,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.55,
    );
    const infoStyle = TextStyle(
      fontSize: 13.5,
      height: 1.4,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    const countStyle = TextStyle(
      fontSize: 13,
      height: 1.35,
      fontWeight: FontWeight.w600,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    const leftStyle = TextStyle(
      fontSize: 13,
      height: 1.35,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    final percentStyle = TextStyle(
      fontSize: 23,
      height: 1.15,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.9,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: mark,
    );
    final percent = view.percent;
    final plain = view.info;
    final steady = view.steady;
    return Container(
      key: const ValueKey('hero'),
      padding: EdgeInsets.symmetric(
        horizontal: 17,
        vertical: dense ? 10 : (Device.phoneOf(context) ? 14 : 17),
      ),
      decoration: BoxDecoration(
        color: back,
        borderRadius: BorderRadius.circular(Tide.cardRadius),
        border: line == null ? null : Border.all(color: line),
        boxShadow: p.shade,
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: ink),
        child: LayoutBuilder(
          builder: (context, box) {
            // Of a panel that stands still, the percentage at its widest:
            // three digits.
            final percentWide = percent == null
                ? 0.0
                : textWidths(
                        context,
                        steady == null
                            ? percent
                            : widestDigits(
                                context,
                                percent.replaceFirst(RegExp(r'\d+'), '000'),
                                percentStyle,
                              ),
                        percentStyle,
                      ).line +
                      11;
            // The room the words have beside the badge; where the title's
            // longest word does not fit beside the percentage, that
            // stands under the words; where it still does not fit, the
            // badge makes way too.
            var room = box.maxWidth - 39 - 11;
            final sign = wordsFit(context, view.title, titleStyle, room);
            if (!sign) room = box.maxWidth;
            // Its parts whole; where one of them is wider than the panel,
            // at least each number with its unit; else as any words.
            var info = plain;
            // What decides where the words go: of a panel that stands
            // still, its numbers at their widest, not those of now.
            final wide = plain == null || steady == null
                ? null
                : [
                    for (final sample in steady.info)
                      widestDigits(context, sample, infoStyle),
                  ];
            if (wide != null) {
              // One under the other: the longest word of them all counts.
              info = wide.map(unitsWhole).join('\n');
            } else if (plain != null && view.infoInParts) {
              info =
                  [partsWhole(plain), unitsWhole(plain)]
                      .where(
                        (glued) => wordsFit(context, glued, infoStyle, room),
                      )
                      .firstOrNull ??
                  plain;
            }
            // The percentage stands beside the words where the title has
            // room for it and what is under the title does not need its
            // place: of a panel that stands still, where the widest
            // amount is one line beside it.
            final beside =
                percent != null &&
                wordsFit(context, view.title, titleStyle, room - percentWide) &&
                (wide != null
                    ? wide.every(
                        (sample) =>
                            textWidths(
                              context,
                              partsWhole(sample.split(' · ').first),
                              infoStyle,
                            ).line <=
                            room - percentWide,
                      )
                    : (info == null ||
                          wordsFit(
                            context,
                            info,
                            infoStyle,
                            room - percentWide,
                          )));
            // The lines of the numbers, each drawn as one line.
            final infoRoom = beside ? room - percentWide : room;
            final lines = plain == null || wide == null
                ? null
                : steadyLines(
                    plain,
                    wide,
                    (text) =>
                        textWidths(context, text, infoStyle).line <= infoRoom,
                  );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    if (sign) ...[
                      ExcludeSemantics(child: badge),
                      const SizedBox(width: 11),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(view.title, style: titleStyle),
                          if (lines != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Semantics(
                                label: plain,
                                child: ExcludeSemantics(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      for (final (i, line) in lines.indexed)
                                        Text(
                                          line,
                                          key: ValueKey('hero-info-$i'),
                                          style: infoStyle,
                                          maxLines: 1,
                                          softWrap: false,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            )
                          else if (info != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                info,
                                style: infoStyle,
                                semanticsLabel: plain,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (percent != null && beside) ...[
                      const SizedBox(width: 11),
                      ExcludeSemantics(
                        // As wide as it gets, so that the words beside
                        // it keep their room while it grows.
                        child: SizedBox(
                          width: steady == null ? null : percentWide - 11,
                          child: Text(
                            percent,
                            key: const ValueKey('hero-percent'),
                            style: percentStyle,
                            textAlign: TextAlign.end,
                            maxLines: steady == null ? null : 1,
                            softWrap: steady == null,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (percent != null && !beside)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: ExcludeSemantics(
                      child: Text(
                        percent,
                        key: const ValueKey('hero-percent'),
                        style: percentStyle,
                      ),
                    ),
                  ),
                if (view.fraction case final fraction?)
                  Padding(
                    padding: EdgeInsets.only(top: dense ? 8 : 14),
                    child: TransferBar(
                      key: const ValueKey('hero-bar'),
                      fraction: fraction,
                      color: mark,
                      track: Color.lerp(back, mark, 0.2)!,
                      label: view.title,
                      value: percent ?? '',
                    ),
                  ),
                if (steady != null && view.count != null)
                  Padding(
                    padding: EdgeInsets.only(top: dense ? 5 : 9),
                    child: _steadyUnder(
                      context,
                      steady,
                      box.maxWidth,
                      countStyle,
                      leftStyle,
                    ),
                  )
                else if (view.count != null || view.left != null)
                  Padding(
                    padding: EdgeInsets.only(top: dense ? 5 : 9),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 12,
                      runSpacing: 2,
                      children: [
                        if (view.count case final count?)
                          Text(count, style: countStyle),
                        if (view.left case final left?)
                          Text(left, style: leftStyle),
                      ],
                    ),
                  ),
                if (view.clock case final clock?)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: ExcludeSemantics(
                            child: SymbolIcon(
                              Symbol.clock,
                              size: 17,
                              color: ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            clock,
                            key: const ValueKey('hero-clock'),
                            style: const TextStyle(
                              fontSize: 15,
                              height: 1.3,
                              fontWeight: FontWeight.w600,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                for (final note in view.notes)
                  Padding(
                    padding: const EdgeInsets.only(top: 9),
                    child: Text(
                      note,
                      style: const TextStyle(fontSize: 14, height: 1.4),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Where one file stands in its group.
enum FileMode { active, pending, done, failed }

/// One file of the device that is looked at, for its line.
class FileLineView {
  const FileLineView({
    required this.index,
    required this.name,
    required this.size,
    required this.mode,
    required this.state,
    this.fraction = 0,
    this.action,
    this.actionLabel,
    this.onAction,
    this.source,
    this.onOpen,
    this.openHint,
  });

  /// Where the file can be read on this device, for a small picture of
  /// its own in place of the drawn one (a picture that arrived).
  final String? source;

  /// What a tap on the line does: opens the file, as a tap on a file in
  /// Activity does. [openHint] says so to a screen reader.
  final VoidCallback? onOpen;
  final String? openHint;

  /// With [onAction], the button that stands in place of [state]:
  /// "Resend" beside a file that did not get there. [actionLabel] is what
  /// a screen reader says of it ("Resend Beach.jpg to iPad"). Its key on
  /// the screen is `file-action-<index>`.
  final String? action;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Its place among the files of the transfer: its key on the screen is
  /// `file-<index>`.
  final int index;
  final String name;

  /// "18 MB".
  final String size;
  final FileMode mode;

  /// "80%", "Queued", "Sent", "Not sent".
  final String state;

  /// How far it is, while it is [FileMode.active].
  final double fraction;
}

/// One file (`.fileLine`): its small picture, its name over its size, and
/// how it stands at the right. One that is on its way is filled from the
/// left as far as it is, with its percentage; one that waits is flat.
/// The fill glides, and jumps where the system asks for less motion.
///
/// A [dense] one is lower: its name and its size share a line where they
/// fit one, and its picture is smaller. The list under the files that
/// move is made of these where room is short.
class FileLine extends StatelessWidget {
  const FileLine({
    super.key,
    required this.view,
    required this.way,
    this.dense = false,
  });

  final FileLineView view;
  final Way way;
  final bool dense;

  /// The small picture, smaller in a [dense] line.
  Widget _thumb() => dense
      ? SizedBox(
          width: 35,
          height: 32,
          child: FittedBox(child: FileThumb(view.name, source: view.source)),
        )
      : FileThumb(view.name, source: view.source);

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (tone, _) = flowColors(p, way);
    final active = view.mode == FileMode.active;
    final phone = Device.phoneOf(context);
    final stateStyle = switch (view.mode) {
      FileMode.active => TextStyle(
        fontSize: 15,
        height: 1.3,
        fontWeight: FontWeight.w600,
        color: tone,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      FileMode.pending => TextStyle(
        fontSize: 13,
        height: 1.3,
        fontWeight: FontWeight.w500,
        color: p.muted,
      ),
      FileMode.done => TextStyle(
        fontSize: 13,
        height: 1.3,
        fontWeight: FontWeight.w600,
        color: p.good,
      ),
      FileMode.failed => TextStyle(
        fontSize: 13,
        height: 1.3,
        fontWeight: FontWeight.w600,
        color: p.danger,
      ),
    };
    final done = view.mode == FileMode.done;
    Widget stateOf({required bool beside}) {
      final words = Text(
        view.state,
        key: ValueKey('file-state-${view.index}'),
        textAlign: beside ? TextAlign.end : TextAlign.start,
        style: stateStyle,
      );
      if (!done) return words;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SymbolIcon(Symbol.check, size: 15, color: p.good),
          const SizedBox(width: 3),
          Flexible(child: words),
        ],
      );
    }

    final action = view.action;
    final onAction = view.onAction;
    if (action != null && onAction != null) {
      return _withAction(context, p, action, onAction);
    }
    final onOpen = view.onOpen;
    return MergeSemantics(
      child: Semantics(
        label: view.name,
        value: '${view.size} · ${view.state}',
        button: onOpen != null,
        onTap: onOpen,
        onTapHint: onOpen == null ? null : view.openHint,
        child: ExcludeSemantics(
          child: _tappable(
            onOpen,
            Container(
              key: ValueKey('file-${view.index}'),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: view.mode == FileMode.pending ? null : p.surface,
                borderRadius: BorderRadius.circular(Tide.rowRadius),
                border: Border.all(color: p.line),
              ),
              child: Stack(
                children: [
                  if (active)
                    Positioned.fill(
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: view.fraction.clamp(0.0, 1.0)),
                        duration: barMotion(context),
                        builder: (context, part, _) => Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: FractionallySizedBox(
                            key: ValueKey('file-fill-${view.index}'),
                            widthFactor: part,
                            heightFactor: 1,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Color.alphaBlend(
                                  tone.withValues(alpha: 0.13),
                                  p.surface,
                                ),
                                border: BorderDirectional(
                                  end: BorderSide(
                                    color: tone.withValues(alpha: 0.6),
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: dense ? 3 : (active ? (phone ? 7 : 9) : 4),
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: dense ? 34 : 40),
                      child: LayoutBuilder(
                        builder: (context, box) {
                          // Beside the name in at most 0.42 of the line;
                          // under it where a word of it would not fit
                          // there.
                          final beside = wordsFit(
                            context,
                            view.state,
                            stateStyle,
                            box.maxWidth * 0.42 - (done ? 18 : 0),
                          );
                          final name = Text(
                            view.name,
                            style: TextStyle(
                              fontSize: 14.5,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.3,
                              color: p.ink,
                            ),
                          );
                          final size = Text(
                            view.size,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.35,
                              color: p.muted,
                            ),
                          );
                          return Row(
                            children: [
                              _thumb(),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (dense)
                                      // On one line where both fit it.
                                      Wrap(
                                        spacing: 8,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [name, size],
                                      )
                                    else ...[
                                      name,
                                      size,
                                    ],
                                    if (!beside)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: stateOf(beside: false),
                                      ),
                                  ],
                                ),
                              ),
                              if (beside) ...[
                                const SizedBox(width: 8),
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: box.maxWidth * 0.42,
                                  ),
                                  child: stateOf(beside: true),
                                ),
                              ],
                            ],
                          );
                        },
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

  /// [line], which a tap, a click or the keyboard opens when there is
  /// something to open.
  static Widget _tappable(VoidCallback? onOpen, Widget line) => onOpen == null
      ? line
      : Openable(onOpen: onOpen, radius: Tide.rowRadius, child: line);

  /// The line of a file with a button of its own in place of its state.
  /// The button stands beside the name where its word fits in 0.42 of the
  /// line, else under it. A screen reader hears the file, then the button
  /// by what it does.
  Widget _withAction(
    BuildContext context,
    Palette p,
    String action,
    VoidCallback onAction,
  ) {
    const style = TextStyle(
      fontSize: 13.5,
      height: 1.2,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.1,
    );
    final button = Semantics(
      button: true,
      label: view.actionLabel ?? action,
      excludeSemantics: true,
      child: TextButton(
        key: ValueKey('file-action-${view.index}'),
        onPressed: onAction,
        style: TextButton.styleFrom(
          backgroundColor: p.fileCard,
          foregroundColor: p.fileInk,
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Tide.rowRadius - 2),
          ),
          textStyle: style,
        ),
        child: Text(action),
      ),
    );
    final words = MergeSemantics(
      child: Semantics(
        label: view.name,
        value: '${view.size} · ${view.state}',
        child: ExcludeSemantics(
          child: Row(
            children: [
              FileThumb(view.name),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      view.name,
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.25,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.3,
                        color: p.ink,
                      ),
                    ),
                    Text(
                      view.size,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Container(
      key: ValueKey('file-${view.index}'),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(Tide.rowRadius),
        border: Border.all(color: p.line),
      ),
      padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
      // The button is 40 high; the room over and under it counts too.
      child: HitSlack.onPhone(
        context,
        over: 4,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: LayoutBuilder(
            builder: (context, box) {
              final beside = wordsFit(
                context,
                action,
                style,
                box.maxWidth * 0.42 - 30,
              );
              if (beside) {
                return Row(
                  children: [
                    Expanded(child: words),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: box.maxWidth * 0.42,
                      ),
                      child: button,
                    ),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  words,
                  Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 2),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: button,
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// One group of files, with its heading.
class FileGroupView {
  const FileGroupView({
    required this.id,
    required this.title,
    required this.lines,
    this.note,
  });

  /// `active`, `pending`, `failed` or `done`: the key of its heading on
  /// the screen is `group-<id>`.
  final String id;

  /// "Sending now · 3".
  final String title;
  final List<FileLineView> lines;

  /// A line under the group: "Large files transfer one at a time."
  final String? note;
}

/// The files of the device that is looked at, or of an arrival, as the
/// page shows them (`fileGroups` in the design's `views.js`): what moves
/// now ([active]), which stays in sight, and the rest in the groups of
/// one list that scrolls ([groups]): what is next, what did not get
/// there, what is there, in that order, each as it was picked. Groups
/// with nothing in them are not there.
class QueueView {
  const QueueView({
    required this.active,
    required this.groups,
    required this.goTo,
    required this.more,
  });

  final FileGroupView? active;
  final List<FileGroupView> groups;

  /// What a screen reader says of the button that goes to a group:
  /// "Go to Sent · 7".
  final String Function(String title) goTo;

  /// Under the one file that is shown of those that move, where there is
  /// no room for all: "and 2 more".
  final String Function(int count) more;

  bool get isEmpty => active == null && groups.isEmpty;
}

/// The files that move now, in their own place over the list
/// (`.filesBlock.active`): the heading with how many, and each of them
/// with its fill and percentage. With [single] only the first is shown,
/// and a line says how many more move: where the page is short.
class ActiveFiles extends StatelessWidget {
  const ActiveFiles({
    super.key,
    required this.view,
    required this.way,
    required this.more,
    this.single = false,
    this.dense = false,
    this.low = false,
  });

  /// Lower rows, as the list under them has.
  final bool low;

  final FileGroupView view;
  final Way way;
  final String Function(int count) more;
  final bool single;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final short = single && view.lines.length > 1;
    final lines = short ? view.lines.take(1).toList() : view.lines;
    final low = dense || short || (this.low && !Device.phoneOf(context));
    return Column(
      key: const ValueKey('active-files'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          key: const ValueKey('group-active'),
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 12,
            children: [
              Semantics(
                header: true,
                child: Text(
                  view.title,
                  style: TextStyle(
                    fontSize: dense ? 14.5 : 16,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.4,
                    color: p.ink,
                  ),
                ),
              ),
              // Beside the heading: the others move too.
              if (short)
                Text(
                  more(view.lines.length - 1),
                  key: const ValueKey('active-more'),
                  style: TextStyle(fontSize: 13, height: 1.5, color: p.muted),
                ),
            ],
          ),
        ),
        for (final (i, line) in lines.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? (low ? 5 : 8) : 6),
            child: FileLine(view: line, way: way, dense: low),
          ),
        if (view.note case final note?)
          Padding(
            padding: const EdgeInsets.fromLTRB(3, 8, 3, 0),
            child: Text(
              note,
              key: const ValueKey('solo-note'),
              style: TextStyle(fontSize: 14, height: 1.35, color: p.muted),
            ),
          ),
      ],
    );
  }
}

/// The files that do not move, as one list that scrolls by itself
/// (`.queuePanel`): over it the groups it has, each with how many ("Up
/// next · 8", "Sent · 7"), and under that every file of them, group after
/// group. A row is made when it comes into view.
///
/// With several groups and more rows than fit, the headings are buttons:
/// one goes to its group, and the first goes back to the front. An arrow
/// says that there is somewhere to go.
///
/// The list keeps what is read where it is: while it is scrolled away
/// from its front and files change their group (one that got there moves
/// down, the next moves up among those that move), the first row in
/// sight stays in its place. At its front it follows what comes next.
class FileQueue extends StatefulWidget {
  const FileQueue({
    super.key,
    required this.view,
    required this.way,
    required this.builder,
    this.controller,
    this.dense = false,
  });

  final QueueView view;
  final Way way;
  final ScrollController? controller;
  final bool dense;

  /// Puts the two parts where they belong: [head], the headings of the
  /// groups, which stays where it is, and [list], which wants a height
  /// and scrolls in it.
  final Widget Function(BuildContext context, Widget head, Widget list) builder;

  /// The room of the bar beside the rows; a phone's bar is a thin one.
  /// Whoever places the list gives it this much more at the right.
  static double lane(BuildContext context) =>
      Device.phoneOf(context) ? 9 : kBarLane;

  @override
  State<FileQueue> createState() => _FileQueueState();
}

class _FileQueueState extends State<FileQueue> {
  ScrollController? _own;
  ScrollController get _scroll =>
      widget.controller ?? (_own ??= ScrollController());

  /// The rows that are made, by the file's place in the transfer.
  final _keys = <int, GlobalKey>{};
  final _listKey = GlobalKey();

  /// The files of the list, group after group, and where each group
  /// starts.
  var _rows = <FileLineView>[];
  var _starts = <String, int>{};

  /// Which groups lie further down than the list shows, and whether the
  /// list is away from its front: what the arrows say.
  var _below = <String>{};
  bool _away = false;
  bool _overflows = false;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _flatten();
    _scroll.addListener(_check);
  }

  @override
  void didUpdateWidget(FileQueue old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      (old.controller ?? _own)?.removeListener(_check);
      _scroll.addListener(_check);
    }
    final before = _rows;
    _flatten();
    if (!_sameOrder(before, _rows)) _hold(before);
  }

  @override
  void dispose() {
    _scroll.removeListener(_check);
    _own?.dispose();
    super.dispose();
  }

  void _flatten() {
    final rows = <FileLineView>[];
    final starts = <String, int>{};
    for (final group in widget.view.groups) {
      starts[group.id] = rows.length;
      rows.addAll(group.lines);
    }
    _rows = rows;
    _starts = starts;
  }

  static bool _sameOrder(List<FileLineView> a, List<FileLineView> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].index != b[i].index) return false;
    }
    return true;
  }

  /// Where the row of the file at [index] stands under the top of the
  /// list, and how high it is; `null` while it is not made.
  ({double top, double height})? _place(int index) {
    final row = _keys[index]?.currentContext?.findRenderObject();
    final list = _listKey.currentContext?.findRenderObject();
    if (row is! RenderBox || list is! RenderBox) return null;
    if (!row.attached || !row.hasSize || !list.attached) return null;
    return (
      top: row.localToGlobal(Offset.zero, ancestor: list).dy,
      height: row.size.height,
    );
  }

  /// The rows change their order while the list is read: the first row
  /// in sight stays where it is. Nothing at the front of the list, which
  /// follows what comes next.
  void _hold(List<FileLineView> before) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels < 2) return;
    final high = position.viewportDimension;
    // The rows in sight, from the top: the first that is still in the
    // list afterwards is held.
    final seen = <(int, double, double)>[];
    for (final row in before) {
      final at = _place(row.index);
      if (at == null || at.top + at.height <= 0 || at.top >= high) continue;
      seen.add((row.index, at.top, at.height));
    }
    seen.sort((a, b) => a.$2.compareTo(b.$2));
    final now = {for (final (i, row) in _rows.indexed) row.index: i};
    final held = seen.where((row) => now.containsKey(row.$1)).firstOrNull;
    if (held == null) return;
    final (index, top, height) = held;
    final was = before.indexWhere((row) => row.index == index);
    // As many rows further as it moved, each about as high as it is: the
    // list is laid out there at once, and set right after that where the
    // rows between were of another height.
    final moved = (now[index]! - was) * (height + _gap);
    final from = position.pixels;
    if (moved != 0) {
      // Never before the list's start; its end is known once it is laid
      // out.
      position.correctBy(math.max(position.minScrollExtent - from, moved));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      // Somebody else moved the list meanwhile: it is left there.
      if ((position.pixels - (from + moved)).abs() > 0.5 &&
          (position.pixels - math.max(position.minScrollExtent, from + moved))
                  .abs() >
              0.5) {
        return;
      }
      final at = _place(index);
      final off = at == null ? 0.0 : at.top - top;
      final to = (position.pixels + off).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if ((to - position.pixels).abs() >= 0.5) position.jumpTo(to);
    });
  }

  static const double _gap = 6;

  /// Works out what the arrows say, after the list is laid out.
  void _check() {
    if (_checking) return;
    _checking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checking = false;
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      if (!position.hasContentDimensions) return;
      final overflows = position.maxScrollExtent > 1;
      final away = position.pixels > 2;
      final high = position.viewportDimension;
      // The furthest row that is in sight.
      var last = -1;
      for (final (i, row) in _rows.indexed) {
        final at = _place(row.index);
        if (at != null && at.top < high - 1 && i > last) last = i;
      }
      final below = <String>{
        for (final MapEntry(key: id, value: start) in _starts.entries)
          if (start > last) id,
      };
      if (overflows == _overflows &&
          away == _away &&
          below.length == _below.length &&
          below.containsAll(_below)) {
        return;
      }
      setState(() {
        _overflows = overflows;
        _away = away;
        _below = below;
      });
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Brings the first row of the group [id] to the top of the list; the
  /// first group is the front of the list.
  Future<void> _goTo(String id) async {
    final start = _starts[id];
    if (start == null || !_scroll.hasClients) return;
    final position = _scroll.position;
    final still = MediaQuery.disableAnimationsOf(context);
    Future<void> to(double offset) async {
      final target = offset.clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if (still) {
        position.jumpTo(target);
      } else {
        await position.animateTo(
          target,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
    }

    if (start == 0) return to(0);
    final first = _rows[start].index;
    if (_place(first) case final at?) {
      if (at.top.abs() >= 0.5) await to(position.pixels + at.top);
      return;
    }
    // Its row is not made yet: about where it is, by the rows that are,
    // and then exactly, once it is there.
    final known = [
      for (final row in _rows)
        if (_place(row.index) case final at?) at.height + _gap,
    ];
    final each = known.isEmpty
        ? 50.0
        : known.reduce((a, b) => a + b) / known.length;
    await to(start * each);
    for (var i = 0; i < 4; i++) {
      if (!mounted || !_scroll.hasClients) return;
      final at = _place(first);
      if (at != null && at.top.abs() < 0.5) return;
      position.jumpTo(
        (position.pixels + (at?.top ?? each * 3)).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  @override
  Widget build(BuildContext context) {
    _check();
    final p = Palette.of(context);
    final groups = widget.view.groups;
    final dense = widget.dense;
    final phone = Device.phoneOf(context);
    final double least = phone ? 40 : (dense ? 30 : 36);
    final titleStyle = TextStyle(
      fontSize: dense ? 14.5 : 16,
      height: 1.3,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.4,
    );
    Color colorOf(FileGroupView group, {required bool first}) =>
        switch (group.id) {
          'done' => p.good,
          'failed' => p.danger,
          _ => first && _away && _overflows ? p.accent : p.ink,
        };
    Widget heading(FileGroupView group, {required bool first}) {
      final color = colorOf(group, first: first);
      final words = Text(group.title, style: titleStyle.copyWith(color: color));
      // One group, or nothing to go to: a heading and no more.
      if (groups.length < 2 || !_overflows) {
        return ConstrainedBox(
          constraints: BoxConstraints(minHeight: least),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: 1,
            child: Semantics(header: true, child: words),
          ),
        );
      }
      final arrow = first
          ? (_away ? Symbol.arrowUp : null)
          : (_below.contains(group.id) ? Symbol.arrowDown : null);
      return Semantics(
        button: true,
        label: widget.view.goTo(group.title),
        child: InkWell(
          key: ValueKey('queue-jump-${group.id}'),
          onTap: () => _goTo(group.id),
          borderRadius: BorderRadius.circular(8),
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: least),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (first && arrow != null) ...[
                    SymbolIcon(arrow, size: 15, color: color),
                    const SizedBox(width: 4),
                  ],
                  Flexible(child: words),
                  if (!first && arrow != null) ...[
                    const SizedBox(width: 4),
                    SymbolIcon(arrow, size: 15, color: color),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    return widget.builder(
      context,
      // On a phone: 40 as drawn, and 8 over it.
      HitSlack.onPhone(
        context,
        over: 8,
        child: Padding(
          key: const ValueKey('queue-head'),
          padding: EdgeInsets.fromLTRB(2, 0, 2, phone ? 0 : 2),
          child: Material(
            type: MaterialType.transparency,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 14,
              children: [
                for (final (i, group) in groups.indexed)
                  KeyedSubtree(
                    key: ValueKey('group-${group.id}'),
                    child: heading(group, first: i == 0),
                  ),
              ],
            ),
          ),
        ),
      ),
      ScrollConfiguration(
        // The one bar is this list's own.
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: Scrollbar(
          key: _listKey,
          controller: _scroll,
          thumbVisibility: true,
          child: ListView.builder(
            key: const ValueKey('queue-list'),
            controller: _scroll,
            primary: false,
            padding: EdgeInsets.only(right: FileQueue.lane(context), bottom: 2),
            itemCount: _rows.length,
            itemBuilder: (context, i) {
              final row = _rows[i];
              return Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : _gap),
                child: KeyedSubtree(
                  key: _keys.putIfAbsent(row.index, GlobalKey.new),
                  child: FileLine(view: row, way: widget.way, dense: dense),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// [top], and under it [roomy] where both fit [room], else [tight]: the
/// files that move, all of them or the first alone. Both are laid out,
/// and the one that is not shown is neither drawn, nor touched, nor read.
class RoomyOrTight extends MultiChildRenderObjectWidget {
  RoomyOrTight({
    super.key,
    required this.room,
    required Widget top,
    required Widget roomy,
    required Widget tight,
  }) : super(children: [top, roomy, tight]);

  /// How high the two may be together.
  final double room;

  @override
  MultiChildRenderObjectElement createElement() => _RoomyElement(this);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderRoomy(room);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderRoomy).room = room;
  }
}

class _RoomyElement extends MultiChildRenderObjectElement {
  _RoomyElement(RoomyOrTight super.widget);

  @override
  void debugVisitOnstageChildren(ElementVisitor visitor) {
    final hidden = (renderObject as _RenderRoomy).hidden;
    for (final child in children) {
      if (hidden == null || child.renderObject != hidden) visitor(child);
    }
  }
}

class _RoomyData extends ContainerBoxParentData<RenderBox> {}

class _RenderRoomy extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _RoomyData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _RoomyData> {
  _RenderRoomy(this._room);

  double _room;
  set room(double value) {
    if (value == _room) return;
    _room = value;
    markNeedsLayout();
  }

  /// The one of the two that is not shown.
  RenderBox? hidden;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _RoomyData) child.parentData = _RoomyData();
  }

  (RenderBox, RenderBox, RenderBox) get _parts {
    final top = firstChild!;
    final roomy = childAfter(top)!;
    return (top, roomy, childAfter(roomy)!);
  }

  @override
  void performLayout() {
    final (top, roomy, tight) = _parts;
    final inner = BoxConstraints(
      minWidth: constraints.minWidth,
      maxWidth: constraints.maxWidth,
    );
    for (final child in [top, roomy, tight]) {
      child.layout(inner, parentUsesSize: true);
    }
    final fits = top.size.height + roomy.size.height <= _room;
    final shown = fits ? roomy : tight;
    hidden = fits ? tight : roomy;
    (top.parentData! as _RoomyData).offset = Offset.zero;
    final under = Offset(0, top.size.height);
    (roomy.parentData! as _RoomyData).offset = under;
    (tight.parentData! as _RoomyData).offset = under;
    size = constraints.constrain(
      Size(
        [top, shown].map((box) => box.size.width).reduce(math.max),
        top.size.height + shown.size.height,
      ),
    );
  }

  Iterable<RenderBox> get _shown sync* {
    final (top, roomy, tight) = _parts;
    yield top;
    yield hidden == roomy ? tight : roomy;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final child in _shown) {
      context.paintChild(
        child,
        offset + (child.parentData! as _RoomyData).offset,
      );
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final child in _shown.toList().reversed) {
      final at = (child.parentData! as _RoomyData).offset;
      final hit = result.addWithPaintOffset(
        offset: at,
        position: position,
        hitTest: (result, moved) => child.hitTest(result, position: moved),
      );
      if (hit) return true;
    }
    return false;
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    _shown.forEach(visitor);
  }
}

/// What was written, on the page of a text that is sent (`.sentMessage`).
class SentMessage extends StatelessWidget {
  const SentMessage(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      key: const ValueKey('sent-message'),
      padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 17),
      decoration: Tide.card(p),
      child: Text(
        text,
        style: TextStyle(fontSize: 16, height: 1.5, color: p.ink),
      ),
    );
  }
}

/// The link under the panel that goes back to the device that moves.
class FollowLink extends StatelessWidget {
  const FollowLink({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton(
        key: const ValueKey('follow-current'),
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: p.accent,
          minimumSize: Size(0, Device.phoneOf(context) ? 48 : 40),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle:
              (Theme.of(context).textTheme.labelLarge ?? const TextStyle())
                  .copyWith(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        child: Text(label),
      ),
    );
  }
}

/// Whether the page that follows a transfer is drawn closer together: a
/// computer's window that is low. Its tiles, its panel and its rows are
/// then lower.
bool denseDetail(BuildContext context) =>
    !Device.phoneOf(context) && MediaQuery.sizeOf(context).height < 600;

/// One direction of the page that follows a transfer (`.slot`): its
/// heading with what it comes to, what stands over the files ([summary]:
/// the tiles, the panel, the link), the files ([queue]), and its own foot
/// with the [actions].
///
/// Of the files, those that move stay in sight under the summary, and
/// the others are one list that scrolls by itself ([FileQueue]) in the
/// room that is left: the heading, the summary, the files that move and
/// the foot stay where they are. Where all the files that move would
/// leave the list less than a row, only the first of them is shown,
/// with how many more move; and where that is still too much (a
/// short phone, large text), the list keeps that little room and the
/// whole page scrolls over the foot.
///
/// A page without files (a text) has [items] in their place, and scrolls
/// as a whole.
///
/// In a computer's window from 760 wide the files stand beside the
/// summary; anywhere else under it. [tight] is the smaller heading a
/// phone has under the two tabs.
///
/// [announce] is what a screen reader is told when it changes: that a
/// device has everything, that a file did not get there, how it ended.
/// Never how far a bar is.
class DetailSlot extends StatelessWidget {
  const DetailSlot({
    super.key,
    required this.title,
    required this.sub,
    required this.summary,
    required this.actions,
    this.items = const [],
    this.queue,
    this.way = Way.out,
    this.lead = 1,
    this.announce = '',
    this.tight = false,
    this.controller,
    this.queueController,
    this.dual = false,
  });

  /// Beside the other direction, in a computer's window: the rows of its
  /// files are lower, as where room is short.
  final bool dual;

  final String title;
  final String sub;
  final List<Widget> summary;

  /// What stands in the place of the files on a page that has none.
  final List<Widget> items;

  /// The files, in the colour of [way].
  final QueueView? queue;
  final Way way;
  final List<TideAction> actions;

  /// How wide the first button of a phone's foot is beside the others.
  final double lead;
  final String announce;
  final bool tight;

  /// What scrolls the page, where it scrolls as a whole.
  final ScrollController? controller;

  /// What scrolls the list of the files that do not move.
  final ScrollController? queueController;

  /// From how wide a computer's column has the files beside the summary.
  static const double kTwoColumns = 760;

  /// How high the list is at the least, at the usual size of text: one
  /// row.
  static const double kLeastQueue = 48;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final dense = denseDetail(context);
    return LayoutBuilder(
      builder: (context, box) {
        final two = !phone && box.maxWidth >= kTwoColumns;
        final small = tight || !phone;
        final titleStyle = TextStyle(
          fontSize: tight ? 24 : (phone ? 29 : (dense ? 22 : 26)),
          height: 1.15,
          fontWeight: FontWeight.w700,
          letterSpacing: tight ? -0.8 : -1.1,
        );
        final pad = phone
            ? const EdgeInsets.fromLTRB(kTidePagePad, 7, kTidePagePad, 16)
            : two
            ? EdgeInsets.fromLTRB(31, dense ? 18 : 28, 31, dense ? 14 : 24)
            : EdgeInsets.fromLTRB(
                kTidePagePad,
                dense ? 9 : 20,
                kTidePagePad,
                dense ? 9 : 16,
              );
        final inner = box.maxWidth - pad.horizontal;
        final heading = Semantics(
          header: true,
          child: Text(
            title,
            key: const ValueKey('detail-title'),
            textScaler: wholeWordScaler(
              context,
              title,
              titleStyle,
              math.min(inner, 1100),
              wanted: headingScaler(context),
            ),
            style: titleStyle.copyWith(color: p.ink),
          ),
        );
        final under = Text(
          sub,
          key: const ValueKey('detail-sub'),
          style: TextStyle(
            fontSize: tight ? 13 : 14,
            height: 1.36,
            color: p.muted,
          ),
        );
        final headline = small
            ? Wrap(
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 12,
                runSpacing: 3,
                children: [
                  heading,
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: under,
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [heading, const SizedBox(height: 3), under],
              );
        // What changed, for a screen reader: one line that is not seen.
        final said = Semantics(
          key: const ValueKey('transfer-announce'),
          liveRegion: true,
          label: announce,
          child: const SizedBox(height: 1, width: double.infinity),
        );
        final top = Padding(
          padding: EdgeInsets.only(bottom: two ? (dense ? 14 : 22) : 12),
          child: headline,
        );
        final foot = actions.isEmpty
            ? null
            : TideFoot(actions: actions, lead: lead);
        final queue = this.queue;
        final Widget over;
        if (queue == null || queue.isEmpty) {
          // No files: the page scrolls as a whole.
          over = SingleChildScrollView(
            key: const ValueKey('detail-scroll'),
            controller: controller,
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: two ? 1100 : kTidePageWidth,
                ),
                child: Padding(
                  padding: pad,
                  child: column([
                    said,
                    top,
                    if (two)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 100, child: column(summary)),
                          const SizedBox(width: 28),
                          Expanded(flex: 119, child: column(items)),
                        ],
                      )
                    else ...[
                      ...summary,
                      if (summary.isNotEmpty && items.isNotEmpty)
                        const SizedBox(height: 14),
                      ...items,
                    ],
                  ]),
                ),
              ),
            ),
          );
        } else if (two) {
          over = Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: Padding(
                // The bar of the files stands in the margin.
                padding: pad.copyWith(bottom: 0, right: pad.right - kBarLane),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    said,
                    top,
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) => Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // As wide as with the files under each other
                            // (100 to 119), and the bar in the gap.
                            SizedBox(
                              width:
                                  (box.maxWidth - kBarLane - 28) * 100 / 219 +
                                  kBarLane,
                              child: SingleChildScrollView(
                                primary: false,
                                padding: EdgeInsets.only(
                                  right: kBarLane,
                                  bottom: pad.bottom,
                                ),
                                child: column(summary),
                              ),
                            ),
                            const SizedBox(width: 28 - kBarLane),
                            Expanded(
                              child: _files(
                                context,
                                queue,
                                before: const SizedBox(width: double.infinity),
                                left: 0,
                                right: kBarLane,
                                bottom: pad.bottom,
                                dense: dense,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        } else {
          final side = math.max(
            pad.left,
            (box.maxWidth - kTidePageWidth) / 2 + pad.left,
          );
          over = _files(
            context,
            queue,
            before: Padding(
              padding: EdgeInsets.only(top: pad.top),
              child: column([
                said,
                top,
                ...summary,
                if (summary.isNotEmpty) SizedBox(height: dense ? 9 : 14),
              ]),
            ),
            left: side,
            right: side,
            bottom: pad.bottom,
            dense: dense || phone || dual,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: over),
            ?foot,
          ],
        );
      },
    );
  }

  /// [before], the files of [queue] that move, and the list of the
  /// others, which takes the room that is left and never less than
  /// [kLeastQueue]: with less than that left, what is here is higher than
  /// its room and scrolls as a whole.
  Widget _files(
    BuildContext context,
    QueueView queue, {
    required Widget before,
    required double left,
    required double right,
    required double bottom,
    required bool dense,
  }) => LayoutBuilder(
    builder: (context, box) {
      final scale = math.max(
        1.0,
        MediaQuery.textScalerOf(context).scale(100) / 100,
      );
      // The list: a row, and never more than is in sight at once; no
      // room at all with nothing in it.
      final least = queue.groups.isEmpty
          ? bottom
          : math.min(
                  kLeastQueue * scale,
                  math.max(40.0, box.maxHeight - bottom),
                ) +
                bottom;
      final active = queue.active;
      Widget moving({required bool single}) => active == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              // A phone's headings under it have more air of their own.
              padding: EdgeInsets.only(
                bottom: Device.phoneOf(context) ? 2 : (dense ? 8 : 12),
              ),
              child: ActiveFiles(
                view: active,
                way: way,
                more: queue.more,
                single: single,
                dense: dense && !Device.phoneOf(context),
                low: dense,
              ),
            );
      // One shape whatever the files do, so that what is drawn keeps
      // its place, and a bar glides on, when a group comes or goes.
      Widget fixed(Widget head) => Padding(
        padding: EdgeInsets.only(left: left, right: right),
        child: column([
          RoomyOrTight(
            // What the headings of the list take is not known before
            // they are laid out: about a line.
            room:
                box.maxHeight - least - (queue.groups.isEmpty ? 0 : 38 * scale),
            top: before,
            roomy: moving(single: false),
            tight: moving(single: true),
          ),
          head,
        ]),
      );
      return FileQueue(
        view: queue,
        way: way,
        controller: queueController,
        dense: dense,
        builder: (context, head, list) => CustomScrollView(
          key: const ValueKey('detail-scroll'),
          controller: controller,
          primary: false,
          slivers: [
            SliverToBoxAdapter(child: fixed(head)),
            SliverFillRemaining(
              hasScrollBody: false,
              child: LeastHeight(
                height: least,
                child: Padding(
                  // Its rows end where all else ends, and its bar has
                  // its room in the margin.
                  padding: EdgeInsets.fromLTRB(
                    left,
                    0,
                    right - FileQueue.lane(context),
                    bottom,
                  ),
                  child: list,
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  static Widget column(List<Widget> parts) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: parts,
  );
}

/// Asks before something that runs is stopped (`confirmStop` in the
/// design): [title], what will happen ([text]), and two buttons, the one
/// that keeps it running first. `true` only for [stop]: a
/// tap beside the box, Back and Escape keep it running.
Future<bool> confirmStop(
  BuildContext context, {
  required String title,
  required String text,
  required String keep,
  required String stop,
}) async {
  final yes = await showDialog<bool>(
    context: context,
    barrierColor: veilOf(context),
    builder: (context) {
      final p = Palette.of(context);
      return Dialog(
        key: const ValueKey('stop-question'),
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(22),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Tide.boxRadius),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(23),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    textScaler: headingScaler(context),
                    style: TextStyle(
                      fontSize: 22,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.7,
                      color: p.ink,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  text,
                  style: TextStyle(fontSize: 15, height: 1.5, color: p.muted),
                ),
                const SizedBox(height: 20),
                TxButton(
                  key: const ValueKey('stop-keep'),
                  label: keep,
                  kind: AppButtonKind.primary,
                  onPressed: () => Navigator.of(context).pop(false),
                ),
                const SizedBox(height: 9),
                TxButton(
                  key: const ValueKey('stop-confirm'),
                  label: stop,
                  kind: AppButtonKind.stop,
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  return yes ?? false;
}

/// One device of the question [confirmResend] asks, with the names of
/// the files that would go to it again.
class ResendLines {
  const ResendLines({required this.device, required this.files});

  final String device;
  final List<String> files;
}

/// Asks before files are sent again (`retryDialog` in the design):
/// [title], what will happen ([text]), then for each device a box with its
/// name and exactly the files that would go to it ([parts]), and [lost],
/// which names what cannot be read any more. `true` only for [resend]:
/// [cancel], a tap beside the box, Back and Escape change nothing. With
/// nothing that could go, there is no [resend] to press.
Future<bool> confirmResend(
  BuildContext context, {
  required String title,
  required String text,
  required List<ResendLines> parts,
  required String resend,
  required String cancel,
  String? lost,
}) async {
  final yes = await showDialog<bool>(
    context: context,
    barrierColor: veilOf(context),
    builder: (context) {
      final p = Palette.of(context);
      return Dialog(
        key: const ValueKey('resend-question'),
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(22),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Tide.boxRadius),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(23),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    textScaler: headingScaler(context),
                    style: TextStyle(
                      fontSize: 22,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.7,
                      color: p.ink,
                    ),
                  ),
                ),
                if (parts.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    text,
                    style: TextStyle(fontSize: 15, height: 1.5, color: p.muted),
                  ),
                ],
                for (final (i, part) in parts.indexed)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 16 : 8),
                    child: Container(
                      key: ValueKey('resend-part-$i'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: p.paper,
                        borderRadius: BorderRadius.circular(Tide.rowRadius),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            part.device,
                            style: TextStyle(
                              fontSize: 14.5,
                              height: 1.3,
                              fontWeight: FontWeight.w700,
                              color: p.ink,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            part.files.join(', '),
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.4,
                              color: p.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (lost != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      lost,
                      key: const ValueKey('resend-lost'),
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: p.danger,
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                if (parts.isNotEmpty) ...[
                  TxButton(
                    key: const ValueKey('resend-confirm'),
                    label: resend,
                    kind: AppButtonKind.primary,
                    onPressed: () => Navigator.of(context).pop(true),
                  ),
                  const SizedBox(height: 9),
                ],
                TxButton(
                  key: const ValueKey('resend-cancel'),
                  label: cancel,
                  onPressed: () => Navigator.of(context).pop(false),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  return yes ?? false;
}
