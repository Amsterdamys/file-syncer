import 'connection_page.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'art.dart';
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
/// under [_compact] home is one column with tighter ones. The design's
/// container queries measure the window's whole width, not the list's own
/// column.
const double _roomy = 955;
const double _compact = 680;

double _windowWidth(BuildContext context) => MediaQuery.sizeOf(context).width;

/// How many of [rows] Select all ticks ([DeviceChoice.selectable]). It is
/// offered from two of them, while one is not ticked.
int _selectable(List<DeviceChoice> rows) =>
    rows.where((row) => row.selectable).length;

/// A phone screen this narrow has tighter rows and cards.
const double _narrow = 345;

/// The devices to send to, as home shows them: a heading, a count, one
/// row for each device with a box to tick, another search under them,
/// and what to do when there is none or one was not found. Ticks apply at once ([SendController.toggle]).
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
          // An outdated device is not ticked; one ticked from before can
          // be unticked.
          onTap: rows[i].outdated && !rows[i].chosen
              ? null
              : () => send.toggle(rows[i].device.id),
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
    final selectable = _selectable(rows);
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
            Semantics(
              header: true,
              child: Text(
                s.sendTo,
                style: TextStyle(
                  fontSize: (size.width * 0.075).clamp(28, 35),
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                  height: 1.1,
                  color: p.ink,
                ),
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
        if (selectable >= 2)
          AppButton(
            label: s.selectAll,
            kind: AppButtonKind.link,
            onPressed: ticked == selectable ? null : send.selectAll,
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
            child: DecoratedBox(
              decoration: Tide.shadowOf(Tide.deviceRadius),
              child: Material(
                key: const ValueKey('recipients-card'),
                color: p.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(Tide.deviceRadius),
                  side: BorderSide(color: p.line),
                ),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  child: _Rows(lines),
                ),
              ),
            ),
          );
    final waits = rows.any((row) => row.chosen && row.missing);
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
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: _empty(context, p),
        ),
      // Another search is always at hand under the devices; with none,
      // the empty card has its own.
      if (rows.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          // The link at the end of the line, after what is waited for
          // when something is; under it where the two do not fit.
          child: Wrap(
            alignment: waits ? WrapAlignment.spaceBetween : WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              if (waits)
                Text(
                  s.waitsForSelected,
                  style: TextStyle(fontSize: 13, color: p.muted),
                ),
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
  Widget _empty(BuildContext context, Palette p) => Material(
    color: p.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Tide.cardRadius),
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
              borderRadius: BorderRadius.circular(Tide.rowRadius),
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
          if (send.connection != null) ...[
            const SizedBox(height: 10),
            _checkLink(context),
          ],
        ],
      ),
    ),
  );

  /// The way to **Check connection**, where no device was found.
  Widget _checkLink(BuildContext context) => AppButton(
    label: s.checkConnection,
    kind: AppButtonKind.link,
    onPressed: () => ConnectionPage.open(context, send.app, send),
  );

  Widget _computer(BuildContext context, List<DeviceChoice> rows) {
    final p = Palette.of(context);
    final ticked = rows.where((row) => row.chosen).length;
    final selectable = _selectable(rows);
    final searching = send.searching;
    final compactPad = _windowWidth(context) < _compact ? 14.0 : 16.0;
    final Widget body;
    if (rows.isNotEmpty) {
      // At most [_deskRowsMost] high, but never lower than the first two
      // rows: those stand whole, and the room the compact home keeps for
      // the list counts them (desktopListMinimum).
      body = LayoutBuilder(
        builder: (context, box) => ConstrainedBox(
          key: const ValueKey('recipients-rows'),
          constraints: BoxConstraints(
            maxHeight: math.max(
              _deskRowsMost,
              _firstTwoRows(context, s, rows, box.maxWidth),
            ),
          ),
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: _rows(rows, p),
          ),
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
            if (send.connection != null) ...[
              const SizedBox(height: 8),
              _checkLink(context),
            ],
          ],
        ),
      );
    }
    final compact = _windowWidth(context) < _compact;
    final footer = Container(
      constraints: BoxConstraints(minHeight: compact ? _deskFooterMinimum : 0),
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(
        horizontal: _deskFooterPadX,
        vertical: _deskFooterPadY,
      ),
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
                style: _footerStyle(p.muted),
              ),
            ),
          ),
          if (selectable >= 2 && ticked < selectable)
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
              child: Semantics(
                header: true,
                child: Text(s.sendTo, style: _headingStyle(p)),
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
        SizedBox(height: _deskHeadingGap(compact)),
        Flexible(
          child: Material(
            color: p.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Tide.deviceRadius),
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

/// The computer's device row, drawn and measured from the same numbers.
double _deskRowPadX(double window) => window >= _roomy ? 18 : 14;
const double _deskRowPadY = 6;
const double _deskRowIcon = 34;
const double _deskRowGap = 12;
const double _deskRowTick = 19;
const double _deskRowFont = 15;
const double _deskNoteIcon = 14;
const double _deskNoteGap = 4;

double _deskRowMinimum(double window) =>
    window < _compact ? 49 : (window >= _roomy ? 62 : 57);

TextStyle _rowNameStyle(Palette p, double fontSize) => TextStyle(
  fontSize: fontSize,
  fontWeight: FontWeight.w600,
  height: 1.25,
  color: p.ink,
);

TextStyle _rowNoteStyle(Color color) =>
    TextStyle(fontSize: 12, height: 1.3, color: color);

/// [style] as a text under a card draws it: with what the theme gives.
TextStyle _inherited(BuildContext context, TextStyle style) =>
    (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).merge(style);

/// The height of [text] in [style], wrapped at [width], at the user's text
/// size and language.
double _measured(
  BuildContext context,
  String text,
  TextStyle style,
  double width, {
  int? maxLines,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: _inherited(context, style)),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
    maxLines: maxLines,
  )..layout(maxWidth: math.max(1, width));
  final height = painter.height;
  painter.dispose();
  return height;
}

/// How high one computer row is, with the line under it, in a card
/// [rowWidth] wide.
double desktopRowHeight(
  BuildContext context,
  Strings s,
  DeviceChoice choice,
  bool sameName,
  double rowWidth,
) {
  final window = _windowWidth(context);
  final p = Palette.of(context);
  final room =
      rowWidth -
      2 * _deskRowPadX(window) -
      _deskRowIcon -
      2 * _deskRowGap -
      _deskRowTick;
  var height = _measured(
    context,
    choice.device.name,
    _rowNameStyle(p, _deskRowFont),
    room,
    maxLines: 2,
  );
  final note = _rowNoteStyle(p.muted);
  if (choice.found && choice.outdated) {
    // "update File Syncer there", with no sign, in place of the state.
    height += 2 + _measured(context, s.outdatedHint, note, room);
  } else if (choice.missing) {
    height +=
        2 +
        _measured(
          context,
          s.notFoundInLastSearch,
          note,
          room - _deskNoteIcon - _deskNoteGap,
        );
  }
  if (sameName) {
    height +=
        2 +
        _measured(context, s.sameNameId(_tail(choice.device.id)), note, room);
  }
  return math.max(_deskRowMinimum(window), height + 2 * _deskRowPadY) + 1;
}

/// How high the computer's list rows take at most, as the design has it,
/// unless the first two need more.
const double _deskRowsMost = 320;

/// How high the first two of [rows] are, each with the line under it, in a
/// card [rowWidth] wide: what the computer's list always shows whole.
double _firstTwoRows(
  BuildContext context,
  Strings s,
  List<DeviceChoice> rows,
  double rowWidth,
) {
  final names = <String, int>{};
  for (final row in rows) {
    names[row.device.name] = (names[row.device.name] ?? 0) + 1;
  }
  var height = 0.0;
  for (final row in rows.take(2)) {
    height += desktopRowHeight(
      context,
      s,
      row,
      names[row.device.name]! > 1,
      rowWidth,
    );
  }
  return height;
}

/// What the computer's device list needs at least: the heading, the card's
/// footer and two whole rows (fewer when there are fewer devices). The
/// compact home reserves this much, so that the page scrolls rather than
/// the rows shrinking to nothing. It is the height of the list drawn with
/// two rows showing; with only one or two devices it also keeps the line
/// under the last, which is not drawn.
double desktopListMinimum(
  BuildContext context,
  Strings s,
  List<DeviceChoice> rows,
  double rowWidth,
) {
  final window = _windowWidth(context);
  final compact = window < _compact;
  final heading = math.max(
    kIconActionSize,
    _measured(
      context,
      s.sendTo,
      _headingStyle(Palette.of(context)),
      rowWidth - kIconActionSize,
    ),
  );
  final body = _firstTwoRows(context, s, rows, rowWidth);
  // The footer: its words, which share the line with the link when there
  // is one, and the line over it. The card's own border takes no room.
  final ticked = rows.where((row) => row.chosen).length;
  final selectable = _selectable(rows);
  final inside = rowWidth - 2 * _deskFooterPadX;
  var link = 0.0;
  var linkWidth = 0.0;
  if (selectable >= 2 && ticked < selectable) {
    linkWidth = math.min(
      inside,
      _measuredWidth(context, s.selectAll, _linkStyle(context), inside),
    );
    link =
        _measured(context, s.selectAll, _linkStyle(context), linkWidth) +
        _deskLinkTop;
  }
  final words = _measured(
    context,
    s.selectedCount(ticked),
    _footerStyle(Palette.of(context).muted),
    inside - linkWidth,
  );
  final footer = math.max(
    _deskFooterMinimum,
    math.max(words, link) + 2 * _deskFooterPadY + _deskFooterLine,
  );
  return heading + _deskHeadingGap(compact) + body + footer;
}

/// The heading's style and the gap under it, drawn and measured from these.
TextStyle _headingStyle(Palette p) => TextStyle(
  fontSize: 30,
  fontWeight: FontWeight.w700,
  letterSpacing: -0.6,
  height: 1.15,
  color: p.ink,
);

double _deskHeadingGap(bool compact) => compact ? 10 : 12;

/// The gap between the devices' card and the two action cards.
double deskActionsGap(bool compact) => compact ? 9 : 12;

const double _deskFooterMinimum = 32;
const double _deskFooterPadX = 14;
const double _deskFooterPadY = 6;

/// The line over the footer, inside the card's height.
const double _deskFooterLine = 1;

/// The room over the words of the footer's link: a compact `AppButton`
/// has that much, and no least height.
const double _deskLinkTop = 3;

TextStyle _footerStyle(Color color) => TextStyle(fontSize: 12, color: color);

/// The text style of the compact link in the footer, as `AppButton` sets it.
TextStyle _linkStyle(BuildContext context) =>
    (Theme.of(context).textTheme.labelLarge ?? const TextStyle()).copyWith(
      fontSize: 11.5,
      fontWeight: FontWeight.w600,
      letterSpacing: 0,
      height: 1.22,
    );

double _measuredWidth(
  BuildContext context,
  String text,
  TextStyle style,
  double width,
) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
  )..layout(maxWidth: math.max(1, width));
  final measured = painter.width;
  painter.dispose();
  return measured;
}

/// One device in the list: its name, what is wrong with it (it runs
/// version 1, or it was not found in the last search), what tells it from
/// another device of the same name, and a box that is ticked when it is
/// chosen. It is one control for a screen reader, and for the keyboard
/// (Enter and Space); without [onTap] it is off, its box faded.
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
  final VoidCallback? onTap;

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
    final outdated = choice.found && choice.outdated;
    final label = [
      choice.device.name,
      if (outdated)
        s.outdatedHint
      else if (choice.missing)
        s.notFoundInLastSearch,
      if (widget.sameName) s.sameNameId(tail),
    ].join(', ');
    final off = widget.onTap == null;
    // The keyboard's ring, and not after a tap.
    final ring =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final fontSize = desktop
        ? 15.0
        : (screen.width * 0.046).clamp(17.0, 20.0).toDouble();
    final iconBox = desktop ? 34.0 : 39.0;
    final tick = Opacity(
      // A box that cannot be ticked, as a control that is off.
      opacity: off ? 0.42 : 1,
      child: Container(
        width: desktop ? 19 : 23,
        height: desktop ? 19 : 23,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: chosen ? p.accent : null,
          borderRadius: BorderRadius.circular(7),
          border: chosen ? null : Border.all(color: p.muted, width: 1.5),
        ),
        child: chosen
            ? SymbolIcon(
                Symbol.check,
                size: desktop ? 13 : 15,
                color: p.onAccent,
              )
            : null,
      ),
    );
    final notes = <Widget>[
      if (outdated)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(s.outdatedHint, style: _rowNoteStyle(p.warning)),
        )
      else if (choice.missing)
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
                  style: _rowNoteStyle(p.warning),
                ),
              ),
            ],
          ),
        ),
      if (widget.sameName)
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(s.sameNameId(tail), style: _rowNoteStyle(p.muted)),
        ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final double minHeight = desktop
            ? _deskRowMinimum(_windowWidth(context))
            : _phoneRowHeight(screen);
        return MergeSemantics(
          child: Semantics(
            button: true,
            checked: chosen,
            enabled: off ? false : null,
            label: label,
            child: InkWell(
              onTap: widget.onTap,
              onFocusChange: (focused) => setState(() => _focused = focused),
              child: ExcludeSemantics(
                child: Container(
                  constraints: BoxConstraints(minHeight: minHeight),
                  padding: EdgeInsets.symmetric(
                    horizontal: desktop
                        ? _deskRowPadX(_windowWidth(context))
                        : 4,
                    vertical: desktop ? _deskRowPadY : 8,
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
                          borderRadius: BorderRadius.circular(Tide.iconRadius),
                        ),
                        child: BrandMark(
                          size: desktop ? 20 : 22,
                          color: desktop && chosen ? p.accent : p.muted,
                        ),
                      ),
                      SizedBox(width: desktop ? _deskRowGap : 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              choice.device.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: _rowNameStyle(p, fontSize),
                            ),
                            ...notes,
                          ],
                        ),
                      ),
                      SizedBox(width: desktop ? _deskRowGap : 13),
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

/// **Send file** and **Send text**: two cards beside each other, as the
/// design's `.action`: each in its own colour, its picture above its
/// words. A null callback turns that card off. On a phone, where a word of
/// either would not fit in half the row, they stand one under the other
/// instead ([phoneStacks]), each as wide as the row: a word is never cut in
/// two.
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

  /// The gap between a phone's two cards, beside each other or one under
  /// the other.
  static const double _phoneGap = 10;

  /// Whether a phone's two cards, in a row [width] wide, stand one under
  /// the other: a word of one would not fit in half of it.
  static bool phoneStacks(BuildContext context, Strings s, double width) {
    final style = _actionStyle(context, Palette.of(context).ink, false);
    final room = (width - _phoneGap) / 2 - 2 * _cardPadX;
    return ![
      s.sendFiles,
      s.sendTextButton,
    ].every((label) => wordsFit(context, label, style, room));
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final p = Palette.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final window = _windowWidth(context);
        final double height;
        final double art;
        if (!desktop) {
          height = screen.width < _narrow ? 84 : 108;
          art = screen.width < _narrow ? 30 : 40;
        } else {
          height = _deskCardMinimum(window);
          art = _deskCardArt(window);
        }
        Widget card(
          String key,
          SendArtKind picture,
          String label,
          Color fill,
          Color ink,
          VoidCallback? tap,
        ) => _ActionCard(
          key: ValueKey(key),
          picture: picture,
          label: label,
          fill: fill,
          ink: ink,
          onTap: tap,
          height: height,
          art: art,
          desktop: desktop,
        );
        final file = card(
          'action-file',
          SendArtKind.filesAndFolders,
          s.sendFiles,
          p.fileCard,
          p.fileInk,
          onFile,
        );
        final text = card(
          'action-text',
          SendArtKind.text,
          s.sendTextButton,
          p.textCard,
          p.textInk,
          onText,
        );
        if (!desktop && phoneStacks(context, s, constraints.maxWidth)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              file,
              const SizedBox(height: _phoneGap),
              text,
            ],
          );
        }
        final cards = [
          Expanded(child: file),
          SizedBox(width: desktop ? _deskCardsGap : _phoneGap),
          Expanded(child: text),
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

/// An action card, drawn and measured from the same numbers.
const double _cardPadX = 12;
const double _deskCardPadY = 8;
const double _deskCardsGap = 9;

/// The computer's card at a window width: its minimum height, the side of
/// its picture, the gap between the picture and the words.
double _deskCardMinimum(double window) =>
    window < _compact ? 66 : (window >= _roomy ? 92 : 82);
double _deskCardArt(double window) =>
    window < _compact ? 24 : (window >= _roomy ? 36 : 30);
const double _deskCardArtGap = 6;

/// The words of an action card as drawn: what the card inherits from the
/// theme (its text style, letter spacing and font) with the card's own.
TextStyle _actionStyle(BuildContext context, Color ink, bool desktop) =>
    (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).merge(
      TextStyle(
        fontSize: desktop ? 15 : 17,
        fontWeight: FontWeight.w600,
        height: 1.2,
        color: ink,
      ),
    );

/// How high the computer's two action cards are when the row they stand in
/// is [rowWidth] wide: as high as the picture and the words of the taller
/// one need, at least the card's own height. The compact home reserves
/// this much.
double desktopActionsHeight(BuildContext context, Strings s, double rowWidth) {
  final window = _windowWidth(context);
  final room = (rowWidth - _deskCardsGap) / 2 - 2 * _cardPadX;
  final style = _actionStyle(context, Palette.of(context).ink, true);
  var tallest = 0.0;
  for (final label in [s.sendFiles, s.sendTextButton]) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textAlign: TextAlign.center,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    )..layout(maxWidth: math.max(1, room));
    tallest = math.max(tallest, painter.height);
    painter.dispose();
  }
  // The card's own padding, top and bottom. Its border is drawn inside it.
  return math.max(
    _deskCardMinimum(window),
    _deskCardArt(window) + _deskCardArtGap + tallest + 2 * _deskCardPadY,
  );
}

/// What takes most of the colour out of a card that is off, as the
/// design's `saturate(.6)`.
const ColorFilter _paler = ColorFilter.matrix(<double>[
  0.6851, 0.2861, 0.0289, 0, 0, //
  0.0851, 0.8861, 0.0289, 0, 0, //
  0.0851, 0.2861, 0.6289, 0, 0, //
  0, 0, 0, 1, 0,
]);

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    super.key,
    required this.picture,
    required this.label,
    required this.fill,
    required this.ink,
    required this.onTap,
    required this.height,
    required this.art,
    required this.desktop,
  });

  final SendArtKind picture;
  final String label;

  /// The card's own colour, and that of what is drawn and written on it.
  final Color fill;
  final Color ink;
  final VoidCallback? onTap;
  final double height;

  /// The side of the picture.
  final double art;
  final bool desktop;

  @override
  Widget build(BuildContext context) {
    final compact = desktop && _windowWidth(context) < _compact;
    final text = Text(
      label,
      textAlign: TextAlign.center,
      // The computer's words wrap with no limit, as the design has them;
      // the card grows to hold them. A phone's card keeps two lines.
      maxLines: desktop ? null : 2,
      overflow: desktop ? TextOverflow.clip : TextOverflow.ellipsis,
      style: _actionStyle(context, ink, desktop),
    );
    final card = Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      child: Material(
        color: fill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            compact ? Tide.actionRadiusCompact : Tide.actionRadius,
          ),
          side: BorderSide(color: ink.withValues(alpha: 0.09)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ExcludeSemantics(
            child: Container(
              constraints: BoxConstraints(minHeight: height),
              padding: EdgeInsets.symmetric(
                horizontal: _cardPadX,
                vertical: desktop ? _deskCardPadY : 12,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: SendArt(picture, size: art, color: ink),
                  ),
                  SizedBox(height: desktop ? _deskCardArtGap : 8),
                  text,
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (onTap != null) return card;
    return Opacity(
      opacity: 0.58,
      child: ColorFiltered(colorFilter: _paler, child: card),
    );
  }
}
