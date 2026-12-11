import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'design.dart';
import 'l10n.dart';
import 'send_controller.dart';
import 'sheets.dart';
import 'symbols.dart';

/// The last four characters of a device's id, upper-case: what tells two
/// devices of one name apart.
String _tail(String id) =>
    (id.length <= 4 ? id : id.substring(id.length - 4)).toUpperCase();

/// A computer's window this wide or wider has roomier rows and cards;
/// under [_compact] home is one column with tighter ones; at [_noArrows]
/// or less the action cards lose their arrows. The design's container
/// queries measure the window's whole width, not the list's own column.
const double _roomy = 955;
const double _compact = 680;
const double _noArrows = 410;

double _windowWidth(BuildContext context) => MediaQuery.sizeOf(context).width;

/// A phone screen this narrow has tighter rows and cards.
const double _narrow = 345;

/// The devices to send to, as home shows them: a heading, a count, one
/// row for each device with a box to tick, and what to do when there is
/// none or one was not found. Ticks apply at once ([SendController.toggle]).
///
/// On a phone it is a card whose rows scroll when the height it is given
/// is bounded; on a computer ([desktop]) it is a box under a heading with
/// a refresh button, a footer with the count, and a list that scrolls at
/// 320 high.
class RecipientList extends StatelessWidget {
  const RecipientList({
    super.key,
    required this.send,
    required this.s,
    this.desktop = false,
  });

  final SendController send;
  final Strings s;
  final bool desktop;

  /// The rows, with a line between each two. Rows are keyed, so that one
  /// keeps its focus when a search adds another.
  List<Widget> _rows(List<DeviceChoice> rows, Palette p) {
    final names = <String, int>{};
    for (final row in rows) {
      names[row.device.name] = (names[row.device.name] ?? 0) + 1;
    }
    return [
      for (var i = 0; i < rows.length; i++) ...[
        RecipientRow(
          choice: rows[i],
          s: s,
          onTap: () => send.toggle(rows[i].device.id),
          sameName: names[rows[i].device.name]! > 1,
          desktop: desktop,
        ),
        if (i < rows.length - 1) Container(height: 1, color: p.line),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: send,
    builder: (context, _) {
      final rows = send.recipients;
      return desktop ? _computer(context, rows) : _phone(context, rows);
    },
  );

  Widget _phone(BuildContext context, List<DeviceChoice> rows) {
    final p = Palette.of(context);
    final size = MediaQuery.sizeOf(context);
    final ticked = rows.where((row) => row.chosen).length;
    final searching = send.searching;
    // A heading and the link beside it; where they do not fit side by
    // side (long words, large text) the link goes under the heading.
    final header = Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.sendTo,
              style: TextStyle(
                fontSize: (size.width * 0.075).clamp(28, 35),
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
                height: 1.1,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 4),
            Semantics(
              liveRegion: true,
              child: Text(
                s.selectedCount(ticked),
                style: TextStyle(fontSize: 13, color: p.muted),
              ),
            ),
          ],
        ),
        if (rows.length >= 2)
          AppButton(
            label: s.selectAll,
            kind: AppButtonKind.link,
            onPressed: ticked == rows.length ? null : send.selectAll,
          ),
      ],
    );
    final rowHeight = _phoneRowHeight(size);
    final lines = _rows(rows, p);
    final card = rows.isEmpty
        ? null
        : ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: math.min(rows.length, 2) * rowHeight,
            ),
            child: Material(
              key: const ValueKey('recipients-card'),
              color: p.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: p.line),
              ),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 9),
                child: _Rows(lines),
              ),
            ),
          );
    final missing = rows.any((row) => !row.found);
    final waits = rows.any((row) => row.chosen && !row.found);
    final under = <Widget>[
      if (searching)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Row(
            children: [
              _Spinner(color: p.accent, line: p.line),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    s.searching,
                    style: TextStyle(fontSize: 14, color: p.muted),
                  ),
                ),
              ),
            ],
          ),
        ),
      if (rows.isEmpty && !searching)
        Padding(padding: const EdgeInsets.only(top: 14), child: _empty(p)),
      if (missing)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              Expanded(
                child: waits
                    ? Text(
                        s.waitsForSelected,
                        style: TextStyle(fontSize: 13, color: p.muted),
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(width: 8),
              AppButton(
                label: s.searchAgain,
                kind: AppButtonKind.link,
                onPressed: searching ? null : send.search,
              ),
            ],
          ),
        ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final bounded = constraints.maxHeight.isFinite;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            const SizedBox(height: 16),
            if (card != null) bounded ? Flexible(child: card) : card,
            ...under,
          ],
        );
      },
    );
  }

  /// The empty card of a phone: what to check, and another search.
  Widget _empty(Palette p) => Material(
    color: p.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: p.line),
    ),
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: p.soft,
              borderRadius: BorderRadius.circular(13),
            ),
            child: SymbolIcon(Symbol.search, size: 23, color: p.muted),
          ),
          const SizedBox(height: 12),
          Text(
            s.noDevices,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            s.noDevicesHelp,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, height: 1.42, color: p.muted),
          ),
          const SizedBox(height: 14),
          AppButton(
            label: s.searchAgain,
            kind: AppButtonKind.primary,
            symbol: Symbol.search,
            onPressed: send.search,
          ),
        ],
      ),
    ),
  );

  Widget _computer(BuildContext context, List<DeviceChoice> rows) {
    final p = Palette.of(context);
    final ticked = rows.where((row) => row.chosen).length;
    final searching = send.searching;
    final compactPad = _windowWidth(context) < _compact ? 14.0 : 16.0;
    final Widget body;
    if (rows.isNotEmpty) {
      body = ConstrainedBox(
        key: const ValueKey('recipients-rows'),
        constraints: const BoxConstraints(maxHeight: 320),
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: _rows(rows, p),
        ),
      );
    } else if (searching) {
      body = const SizedBox.shrink();
    } else {
      // What to check scrolls in a card that has no room for it all.
      body = SingleChildScrollView(
        padding: EdgeInsets.all(compactPad),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.noDevices,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              s.noDevicesHelp,
              style: TextStyle(fontSize: 13, height: 1.5, color: p.muted),
            ),
          ],
        ),
      );
    }
    final compact = _windowWidth(context) < _compact;
    final footer = Container(
      constraints: BoxConstraints(minHeight: compact ? 32 : 0),
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: p.soft,
        border: rows.isEmpty && searching
            ? null
            : Border(top: BorderSide(color: p.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                searching ? s.searching : s.selectedCount(ticked),
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
            ),
          ),
          if (rows.length >= 2 && ticked < rows.length)
            AppButton(
              label: s.selectAll,
              kind: AppButtonKind.link,
              compact: true,
              onPressed: send.selectAll,
            ),
        ],
      ),
    );
    // Given a height (a compact window), the card takes what is left and
    // its rows scroll inside it; the heading and the footer keep their
    // size.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                s.sendTo,
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                  height: 1.15,
                  color: p.ink,
                ),
              ),
            ),
            IconAction(
              symbol: Symbol.refresh,
              label: s.searchForDevices,
              onPressed: searching ? null : send.search,
              turning: searching,
            ),
          ],
        ),
        SizedBox(height: compact ? 10 : 12),
        Flexible(
          child: Material(
            color: p.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
              side: BorderSide(color: p.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(child: body),
                footer,
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The rows of a card: all of them when the height is not bounded, else
/// as many as fit, and the rest by scrolling.
class _Rows extends StatelessWidget {
  const _Rows(this.rows);

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxHeight.isFinite
        ? ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: rows)
        : Column(mainAxisSize: MainAxisSize.min, children: rows),
  );
}

double _phoneRowHeight(Size screen) => screen.shortestSide >= 600
    ? 71
    : screen.width < _narrow
    ? 58
    : 64;

class _Spinner extends StatelessWidget {
  const _Spinner({required this.color, required this.line});

  final Color color;
  final Color line;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 16,
    child: CircularProgressIndicator(
      strokeWidth: 2,
      color: color,
      backgroundColor: line,
      // Stands still where the system asks for less motion.
      value: MediaQuery.disableAnimationsOf(context) ? 0.25 : null,
    ),
  );
}

/// One device in the list: its name, what is wrong with it (it was not
/// found in the last search), what tells it from another device of the
/// same name, and a box that is ticked when it is chosen. It is one
/// control for a screen reader, and for the keyboard (Enter and Space).
class RecipientRow extends StatefulWidget {
  RecipientRow({
    required this.choice,
    required this.s,
    required this.onTap,
    this.sameName = false,
    this.desktop = false,
  }) : super(key: ValueKey(choice.device.id));

  final DeviceChoice choice;
  final Strings s;
  final VoidCallback onTap;

  /// Another listed device has this one's name.
  final bool sameName;
  final bool desktop;

  @override
  State<RecipientRow> createState() => _RecipientRowState();
}

class _RecipientRowState extends State<RecipientRow> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_highlight);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_highlight);
    super.dispose();
  }

  void _highlight(FocusHighlightMode _) {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = widget.s;
    final choice = widget.choice;
    final desktop = widget.desktop;
    final screen = MediaQuery.sizeOf(context);
    final chosen = choice.chosen;
    final tail = _tail(choice.device.id);
    final label = [
      choice.device.name,
      if (!choice.found) s.notFoundInLastSearch,
      if (widget.sameName) s.sameNameId(tail),
    ].join(', ');
    // The keyboard's ring, and not after a tap.
    final ring =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final fontSize = desktop
        ? 15.0
        : (screen.width * 0.046).clamp(17.0, 20.0).toDouble();
    final iconBox = desktop ? 34.0 : 39.0;
    final tick = Container(
      width: desktop ? 19 : 23,
      height: desktop ? 19 : 23,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: chosen ? p.accent : null,
        borderRadius: BorderRadius.circular(desktop ? 5 : 7),
        border: chosen ? null : Border.all(color: p.muted, width: 1.5),
      ),
      child: chosen
          ? SymbolIcon(Symbol.check, size: desktop ? 13 : 15, color: p.onAccent)
          : null,
    );
    final notes = <Widget>[
      if (!choice.found)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: SymbolIcon(Symbol.clock, size: 14, color: p.warning),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  s.notFoundInLastSearch,
                  style: TextStyle(fontSize: 12, height: 1.3, color: p.warning),
                ),
              ),
            ],
          ),
        ),
      if (widget.sameName)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            s.sameNameId(tail),
            style: TextStyle(fontSize: 12, height: 1.3, color: p.muted),
          ),
        ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final double minHeight;
        if (!desktop) {
          minHeight = _phoneRowHeight(screen);
        } else if (_windowWidth(context) < _compact) {
          minHeight = 49;
        } else if (_windowWidth(context) >= _roomy) {
          minHeight = 62;
        } else {
          minHeight = 57;
        }
        return MergeSemantics(
          child: Semantics(
            button: true,
            checked: chosen,
            label: label,
            child: InkWell(
              onTap: widget.onTap,
              onFocusChange: (focused) => setState(() => _focused = focused),
              child: ExcludeSemantics(
                child: Container(
                  constraints: BoxConstraints(minHeight: minHeight),
                  padding: EdgeInsets.symmetric(
                    horizontal: desktop
                        ? (_windowWidth(context) >= _roomy ? 18 : 14)
                        : 4,
                    vertical: desktop ? 6 : 8,
                  ),
                  foregroundDecoration: ring
                      ? BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: p.accent, width: 2),
                        )
                      : null,
                  child: Row(
                    children: [
                      Container(
                        width: iconBox,
                        height: iconBox,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: desktop && chosen ? p.tint : p.soft,
                          borderRadius: BorderRadius.circular(desktop ? 9 : 11),
                        ),
                        child: BrandMark(
                          size: desktop ? 20 : 22,
                          color: desktop && chosen ? p.accent : p.muted,
                        ),
                      ),
                      SizedBox(width: desktop ? 12 : 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              choice.device.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: fontSize,
                                fontWeight: desktop
                                    ? FontWeight.w600
                                    : FontWeight.w600,
                                height: 1.25,
                                color: p.ink,
                              ),
                            ),
                            ...notes,
                          ],
                        ),
                      ),
                      SizedBox(width: desktop ? 12 : 13),
                      tick,
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// **Send file** and **Send text**: two cards beside each other. A null
/// callback turns that card off.
class SendActions extends StatelessWidget {
  const SendActions({
    super.key,
    required this.s,
    this.onFile,
    this.onText,
    this.desktop = false,
  });

  final Strings s;
  final VoidCallback? onFile;
  final VoidCallback? onText;
  final bool desktop;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final double height;
        if (!desktop) {
          height = screen.width < _narrow ? 84 : 108;
        } else if (_windowWidth(context) < _compact) {
          height = 48;
        } else if (_windowWidth(context) >= _roomy) {
          height = 65;
        } else {
          height = 58;
        }
        Widget card(
          String key,
          Symbol symbol,
          String label,
          VoidCallback? tap,
        ) => _ActionCard(
          key: ValueKey(key),
          symbol: symbol,
          label: label,
          onTap: tap,
          height: height,
          desktop: desktop,
          showArrow: !desktop || _windowWidth(context) > _noArrows,
        );
        final cards = [
          Expanded(
            child: card('action-file', Symbol.file, s.sendFiles, onFile),
          ),
          SizedBox(width: desktop ? 9 : 10),
          Expanded(
            child: card('action-text', Symbol.text, s.sendTextButton, onText),
          ),
        ];
        // Both cards are as high as the taller one.
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: cards,
          ),
        );
      },
    );
  }
}

TextStyle _actionStyle(Palette p, bool desktop) => TextStyle(
  fontSize: desktop ? 15 : 17,
  fontWeight: FontWeight.w600,
  height: 1.2,
  color: p.ink,
);

/// How high the computer's two action cards are when the row they stand in
/// is [rowWidth] wide: as high as the words of the taller one need, at
/// least the card's own height. The compact home reserves this much.
double desktopActionsHeight(BuildContext context, Strings s, double rowWidth) {
  final window = _windowWidth(context);
  final minimum = window < _compact ? 48.0 : (window >= _roomy ? 65.0 : 58.0);
  final showArrow = window > _noArrows;
  // The card's padding, the icon with its gap and the arrow with its gap.
  final room = (rowWidth - 9) / 2 - 24 - (34 + 10) - (showArrow ? 8 + 16 : 0);
  final style = _actionStyle(Palette.of(context), true);
  var tallest = 0.0;
  for (final label in [s.sendFiles, s.sendTextButton]) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: math.max(1, room));
    tallest = math.max(tallest, painter.height);
    painter.dispose();
  }
  return math.max(minimum, tallest + 14);
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    super.key,
    required this.symbol,
    required this.label,
    required this.onTap,
    required this.height,
    required this.desktop,
    required this.showArrow,
  });

  final Symbol symbol;
  final String label;
  final VoidCallback? onTap;
  final double height;
  final bool desktop;

  /// A computer's card has no room for it in a narrow window.
  final bool showArrow;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final icon = Container(
      width: desktop ? 34 : 38,
      height: desktop ? 34 : 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.tint,
        borderRadius: BorderRadius.circular(10),
      ),
      child: SymbolIcon(symbol, size: desktop ? 20 : 24, color: p.accent),
    );
    final arrow = SymbolIcon(Symbol.arrowRight, size: 16, color: p.muted);
    final text = Text(
      label,
      // The computer's words wrap with no limit, as the design has them;
      // the card grows to hold them. A phone's card keeps two lines.
      maxLines: desktop ? null : 2,
      overflow: desktop ? TextOverflow.clip : TextOverflow.ellipsis,
      style: _actionStyle(p, desktop),
    );
    return Opacity(
      opacity: onTap == null ? 0.48 : 1,
      child: Semantics(
        button: true,
        enabled: onTap != null,
        label: label,
        child: Material(
          color: p.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(desktop ? 11 : 15),
            side: BorderSide(color: Color.lerp(p.line, p.accent, 0.22)!),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ExcludeSemantics(
              child: Container(
                constraints: BoxConstraints(minHeight: height),
                padding: EdgeInsets.symmetric(
                  horizontal: desktop ? 12 : 12,
                  vertical: desktop ? 6 : 12,
                ),
                child: desktop
                    ? Row(
                        children: [
                          icon,
                          const SizedBox(width: 10),
                          Expanded(child: text),
                          // A narrow card has no room for the arrow.
                          if (showArrow) ...[const SizedBox(width: 8), arrow],
                        ],
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [icon, const Spacer(), arrow]),
                          SizedBox(height: math.max(6, 0)),
                          text,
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
