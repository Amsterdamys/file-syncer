import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'design.dart';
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

/// The colour of the big panel of a transfer that goes this [way], and of
/// what is written on it. On a dark screen it is deeper than the colour
/// of the lists ([flowColors]).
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
  });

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
      final half = (box.maxWidth - gap) / 2;
      // Two columns while every tile's words keep whole in half the row.
      final two =
          tiles.length > 1 &&
          tiles.every(
            (tile) => wordsFit(
              context,
              tile.state,
              _stateStyle,
              half - 28 - (tile.tone == TileTone.good ? 21 : 0),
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
        child: Scrollbar(
          child: SingleChildScrollView(
            key: const ValueKey('tiles-scroll'),
            primary: false,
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
  });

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
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 11,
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

/// What the big panel of the device that is looked at says.
class HeroView {
  const HeroView({
    required this.tone,
    required this.title,
    this.info,
    this.percent,
    this.fraction,
    this.count,
    this.left,
    this.clock,
    this.notes = const [],
  });

  final HeroTone tone;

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
  const TransferHero({super.key, required this.view, required this.way});

  final HeroView view;
  final Way way;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (tone, onTone) = panelColors(p, way);
    final (Color back, Color ink, Color? line) = switch (view.tone) {
      HeroTone.moving => (tone, onTone, null),
      HeroTone.held => (p.warningTile, p.warningTileInk, p.warningTileLine),
      HeroTone.good => (p.goodTile, p.goodTileInk, p.goodTileLine),
    };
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
          color: onTone,
          borderRadius: BorderRadius.circular(14),
        ),
        child: SymbolIcon(arrow, size: 21, color: tone),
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
    const infoStyle = TextStyle(fontSize: 13.5, height: 1.4);
    const percentStyle = TextStyle(
      fontSize: 23,
      height: 1.15,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.9,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    final percent = view.percent;
    final info = view.info;
    return Container(
      key: const ValueKey('hero'),
      padding: EdgeInsets.symmetric(
        horizontal: 17,
        vertical: Device.phoneOf(context) ? 14 : 17,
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
            final percentWide = percent == null
                ? 0.0
                : textWidths(context, percent, percentStyle).line + 11;
            // The room the words have beside the badge; where the title's
            // longest word does not fit beside the percentage, that
            // stands under the words; where it still does not fit, the
            // badge makes way too.
            var room = box.maxWidth - 39 - 11;
            final sign = wordsFit(context, view.title, titleStyle, room);
            if (!sign) room = box.maxWidth;
            final beside =
                percent != null &&
                wordsFit(context, view.title, titleStyle, room - percentWide) &&
                (info == null ||
                    wordsFit(context, info, infoStyle, room - percentWide));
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
                          if (info != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(info, style: infoStyle),
                            ),
                        ],
                      ),
                    ),
                    if (percent != null && beside) ...[
                      const SizedBox(width: 11),
                      ExcludeSemantics(
                        child: Text(percent, style: percentStyle),
                      ),
                    ],
                  ],
                ),
                if (percent != null && !beside)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: ExcludeSemantics(
                      child: Text(percent, style: percentStyle),
                    ),
                  ),
                if (view.fraction case final fraction?)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: TransferBar(
                      key: const ValueKey('hero-bar'),
                      fraction: fraction,
                      color: ink,
                      track: ink.withValues(alpha: 0.28),
                      label: view.title,
                      value: percent ?? '',
                    ),
                  ),
                if (view.count != null || view.left != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 9),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 12,
                      runSpacing: 2,
                      children: [
                        if (view.count case final count?)
                          Text(
                            count,
                            style: const TextStyle(
                              fontSize: 13,
                              height: 1.35,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        if (view.left case final left?)
                          Text(
                            left,
                            style: const TextStyle(fontSize: 13, height: 1.35),
                          ),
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
  });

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
class FileLine extends StatelessWidget {
  const FileLine({super.key, required this.view, required this.way});

  final FileLineView view;
  final Way way;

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
    return MergeSemantics(
      child: Semantics(
        label: view.name,
        value: '${view.size} · ${view.state}',
        child: ExcludeSemantics(
          child: Container(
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
                    vertical: active ? (phone ? 7 : 9) : 4,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 40),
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
                        return Row(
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
    );
  }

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
                    constraints: BoxConstraints(maxWidth: box.maxWidth * 0.42),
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
    );
  }
}

/// How a group of files that can be long is shortened.
enum Fold {
  /// All of it is shown.
  none,

  /// The first few, with **Show all** and **Show fewer**.
  more,

  /// The heading alone, a row with a chevron that opens it: a computer's
  /// window with little room, while files move.
  brief,
}

/// One group of files, with its heading.
class FileGroupView {
  const FileGroupView({
    required this.id,
    required this.title,
    required this.lines,
    this.fold = Fold.none,
    this.limit = 2,
    this.noteBefore,
  });

  /// `active`, `pending`, `failed` or `done`: its key on the screen is
  /// `group-<id>`, and the page remembers by it whether it is open.
  final String id;

  /// "Sending now · 3".
  final String title;
  final List<FileLineView> lines;
  final Fold fold;

  /// How many lines [Fold.more] shows while it is closed.
  final int limit;

  /// A line over the group: "Large files transfer one at a time."
  final String? noteBefore;
}

/// A group of files (`.filesBlock`): its heading, with the link or the
/// chevron that opens and closes a long one, and its lines.
class FileGroup extends StatelessWidget {
  const FileGroup({
    super.key,
    required this.view,
    required this.way,
    required this.open,
    required this.onToggle,
    required this.showAll,
    required this.showFewer,
  });

  final FileGroupView view;
  final Way way;

  /// Whether the user opened it.
  final bool open;
  final VoidCallback onToggle;

  /// The words of the link.
  final String showAll;
  final String showFewer;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final titleStyle = TextStyle(
      fontSize: 16,
      height: 1.3,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.4,
      color: p.ink,
    );
    final brief = view.fold == Fold.brief;
    final more = view.fold == Fold.more && view.lines.length > view.limit;
    final lines = brief
        ? (open ? view.lines : const <FileLineView>[])
        : more && !open
        ? view.lines.take(view.limit).toList()
        : view.lines;
    final Widget head;
    if (brief) {
      head = Semantics(
        button: true,
        expanded: open,
        child: InkWell(
          key: ValueKey('group-toggle-${view.id}'),
          onTap: onToggle,
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Row(
                children: [
                  Expanded(child: Text(view.title, style: titleStyle)),
                  const SizedBox(width: 8),
                  ExcludeSemantics(
                    child: SymbolIcon(
                      open ? Symbol.chevronUp : Symbol.chevronDown,
                      size: 18,
                      color: p.accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } else {
      final heading = Semantics(
        header: true,
        child: Text(view.title, style: titleStyle),
      );
      final link = more
          ? TextButton(
              key: ValueKey('group-toggle-${view.id}'),
              onPressed: onToggle,
              style: TextButton.styleFrom(
                foregroundColor: p.accent,
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle:
                    (Theme.of(context).textTheme.labelLarge ??
                            const TextStyle())
                        .copyWith(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              child: Text(open ? showFewer : showAll),
            )
          : null;
      head = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: link == null
            ? Align(alignment: AlignmentDirectional.centerStart, child: heading)
            : Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [heading, link],
              ),
      );
    }
    return Column(
      key: ValueKey('group-${view.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (view.noteBefore case final note?)
          Padding(
            padding: const EdgeInsets.fromLTRB(3, 0, 3, 12),
            child: Text(
              note,
              key: const ValueKey('solo-note'),
              style: TextStyle(fontSize: 14, height: 1.35, color: p.muted),
            ),
          ),
        head,
        for (final (i, line) in lines.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 8 : 6),
            child: FileLine(view: line, way: way),
          ),
      ],
    );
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
          minimumSize: const Size(0, 40),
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

/// One direction of the page that follows a transfer (`.slot`): its
/// heading with what it comes to, what stands over the files ([summary]:
/// the tiles, the panel, the link), the files ([items]), and its own foot
/// with the [actions]. What is over the foot scrolls.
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
    required this.items,
    required this.actions,
    this.lead = 1,
    this.announce = '',
    this.tight = false,
    this.controller,
  });

  final String title;
  final String sub;
  final List<Widget> summary;
  final List<Widget> items;
  final List<TideAction> actions;

  /// How wide the first button of a phone's foot is beside the others.
  final double lead;
  final String announce;
  final bool tight;
  final ScrollController? controller;

  /// From how wide a computer's column has the files beside the summary.
  static const double kTwoColumns = 760;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final two = !phone && box.maxWidth >= kTwoColumns;
        final small = tight || !phone;
        final titleStyle = TextStyle(
          fontSize: tight ? 24 : (phone ? 29 : 26),
          height: 1.15,
          fontWeight: FontWeight.w700,
          letterSpacing: tight ? -0.8 : -1.1,
        );
        final pad = phone
            ? const EdgeInsets.fromLTRB(kTidePagePad, 7, kTidePagePad, 16)
            : two
            ? const EdgeInsets.fromLTRB(31, 28, 31, 24)
            : const EdgeInsets.fromLTRB(kTidePagePad, 20, kTidePagePad, 16);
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
        Widget column(List<Widget> parts) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: parts,
        );
        final body = column([
          // What changed, for a screen reader: one line that is not seen.
          Semantics(
            key: const ValueKey('transfer-announce'),
            liveRegion: true,
            label: announce,
            child: const SizedBox(height: 1, width: double.infinity),
          ),
          Padding(
            padding: EdgeInsets.only(bottom: two ? 22 : 12),
            child: headline,
          ),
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
        ]);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                key: const ValueKey('detail-scroll'),
                controller: controller,
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: two ? 1100 : kTidePageWidth,
                    ),
                    child: Padding(padding: pad, child: body),
                  ),
                ),
              ),
            ),
            if (actions.isNotEmpty) TideFoot(actions: actions, lead: lead),
          ],
        );
      },
    );
  }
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
