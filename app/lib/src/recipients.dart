import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:screensync_protocol/protocol.dart' show DeviceType;

import 'art.dart';
import 'connection_page.dart';
import 'design.dart';
import 'device_art.dart';
import 'fit_column.dart';
import 'known_devices.dart';
import 'l10n.dart';
import 'send_controller.dart';
import 'symbols.dart';

/// The last four characters of a device's id, upper-case: what tells two
/// devices of one name apart.
String _tail(String id) =>
    (id.length <= 4 ? id : id.substring(id.length - 4)).toUpperCase();

/// A computer's window this wide or wider has the devices and the two
/// cards side by side (the design's `wide`); from [kDeskBroad] everything
/// is a little larger (`broad`). Under [kDeskWide] home is one column
/// (`compact`). The design measures the window's whole width.
const double kDeskWide = 760;
const double kDeskBroad = 1100;

double _windowWidth(BuildContext context) => MediaQuery.sizeOf(context).width;

/// A phone screen this narrow has tighter cards.
const double _narrow = 345;

/// How a tile is laid out and how large its parts are, as the design
/// "V03 Soft Colors" has them: a phone's tile with the picture over the
/// name and a mark in each upper corner, or a computer's with the picture
/// at the left of the words.
class TileStyle {
  const TileStyle({
    required this.desktop,
    required this.name,
    required this.presence,
    required this.seen,
    required this.padX,
    required this.padTop,
    required this.padBottom,
    required this.gap,
    required this.cell,
    required this.radius,
    this.corner = 9,
    this.mark = 17,
    this.dot = 10,
    this.picture = 44,
    this.pictureGap = 8,
    this.pictureShare = 0.72,
    this.pictureMost = 81,
  });

  /// The style of a list of [count] devices under [panels] of Home's
  /// panels.
  factory TileStyle.of(
    BuildContext context, {
    required bool desktop,
    int count = 4,
    int panels = 0,
  }) {
    if (!desktop) {
      if (panels > 0) {
        // The tiles are lower while something runs above them.
        return TileStyle(
          desktop: false,
          name: 14,
          presence: 12.75,
          seen: 12,
          padX: 3,
          padTop: 15,
          padBottom: 8,
          gap: 0,
          cell: panels > 1 ? 86 : 93,
          radius: 16,
          corner: 7,
          mark: 15,
          dot: 9,
        );
      }
      final few = count <= 3;
      return TileStyle(
        desktop: false,
        name: 14,
        presence: 12.75,
        seen: 12,
        padX: 3,
        padTop: few ? 26 : 22,
        padBottom: few ? 17 : 10,
        gap: 3,
        cell: few ? 146 : 126,
        radius: Tide.deviceRadius,
        pictureShare: few ? 0.8 : 0.72,
        pictureMost: few ? 93 : 81,
      );
    }
    final window = _windowWidth(context);
    if (window >= kDeskBroad) {
      return TileStyle(
        desktop: true,
        name: 16,
        presence: 14,
        seen: 12.5,
        padX: 13,
        padTop: 5,
        padBottom: 5,
        gap: 5,
        cell: panels > 0 ? 94 : 102,
        radius: Tide.deviceRadius,
        mark: 16,
        dot: 6.5,
        picture: 60,
        pictureGap: 11,
      );
    }
    final wide = window >= kDeskWide;
    return TileStyle(
      desktop: true,
      name: 14,
      presence: 12.75,
      seen: wide ? 12 : 11.5,
      padX: wide ? 9 : 8,
      padTop: wide ? 5 : 3,
      padBottom: wide ? 5 : 3,
      gap: wide ? 3 : 1,
      cell: wide ? (panels > 0 ? 82 : 88) : 66,
      radius: Tide.deviceRadius,
      mark: 16,
      dot: 6.5,
      picture: wide ? 44 : 38,
    );
  }

  final bool desktop;
  final double name;
  final double presence;
  final double seen;
  final double padX;
  final double padTop;
  final double padBottom;

  /// Between the lines of a tile.
  final double gap;

  /// How high the design has the tile; larger text makes it higher.
  final double cell;
  final double radius;

  /// A phone's two upper corners: how far in from the edges each stands,
  /// the side of the corner, and of the dot in the left one. On a
  /// computer [mark] is the side of the tick and [dot] that of the dot
  /// before **Online**.
  final double corner;
  final double mark;
  final double dot;

  /// A computer's picture: how wide, and the room after it.
  final double picture;
  final double pictureGap;

  /// A phone's picture: its share of the tile's width, and the most it is
  /// wide.
  final double pictureShare;
  final double pictureMost;

  /// The room after the dot before **Online**.
  static const double dotGap = 5;

  /// How far in from a computer's tile's corner the tick stands, and the
  /// room a chosen tile's name leaves for it.
  static const double markInset = 6;
  static const double markRoom = 13;

  /// The least a phone's picture is high.
  static const double pictureLeast = 22;

  TextStyle nameStyle(Color color) => TextStyle(
    fontSize: name,
    height: 18 / 14,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.35,
    color: color,
  );

  TextStyle presenceStyle(Color color) => TextStyle(
    fontSize: presence,
    height: 16 / 12.75,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.12,
    color: color,
  );

  TextStyle seenStyle(Color color) => TextStyle(
    fontSize: seen,
    height: 14 / 12,
    letterSpacing: -0.12,
    color: color,
  );

  /// The room the words of a tile [width] wide have.
  double room(double width) =>
      width - 2 * padX - 2 - (desktop ? picture + pictureGap : 0);
}

/// What a tile says: the device's name, whether it is there, when it last
/// was, what is wrong with it.
class TileWords {
  TileWords(
    DeviceChoice choice,
    Strings s, {
    required DateTime now,
    required this.sameName,
  }) : name = choice.device.name,
       tail = s.sameNameId(_tail(choice.device.id)),
       outdated = choice.outdated,
       online = choice.online,
       presence = choice.outdated
           ? s.outdatedHint
           : (choice.online ? s.online : s.offline),
       ago = choice.online || choice.outdated
           ? null
           : seenAgo(now, choice.lastSeen) {
    final ago = this.ago;
    final at = choice.lastSeen?.toLocal();
    seen = ago == null ? null : s.seenTile(ago, now: now);
    exact = ago == null || at == null ? null : s.lastSeen(s.seenExact(at));
    label = [
      name,
      if (sameName) tail,
      // A type that is not known is not said.
      if (choice.type != DeviceType.unknown) s.typeName(choice.type),
      presence,
      if (ago != null) s.lastSeen(s.seenLong(ago, now: now)),
      if (at != null && ago != null) s.seenExact(at),
    ].join(', ');
  }

  final String name;
  final String tail;
  final bool sameName;
  final bool outdated;
  final bool online;

  /// **Online**, **Offline**, or what to do about a device of version 1.
  final String presence;
  final SeenAgo? ago;

  /// "12 min ago", or `null` for a device that is there or was never
  /// reached.
  late final String? seen;

  /// "Last seen Dec 14, 2026, 09:29": for the tooltip.
  late final String? exact;

  /// Everything, for a screen reader.
  late final String label;

  /// What stands under the name on a phone, where no word says whether
  /// the device is there: when it was last there, or what is wrong.
  String? get under => outdated ? presence : seen;

  /// Every text that must not have a word cut in two, with its size.
  Iterable<(String, TextStyle)> texts(TileStyle style) {
    const ink = Color(0xFF000000);
    return [
      (name, style.nameStyle(ink)),
      if (style.desktop || outdated)
        (
          presence,
          style.desktop ? style.presenceStyle(ink) : style.seenStyle(ink),
        ),
      if (seen case final seen?) (seen, style.seenStyle(ink)),
      if (sameName) (tail, style.seenStyle(ink)),
    ];
  }
}

double _height(
  BuildContext context,
  String text,
  TextStyle style,
  double width, {
  int? maxLines,
}) {
  var drawn = DefaultTextStyle.of(context).style.merge(style);
  if (MediaQuery.boldTextOf(context)) {
    drawn = drawn.merge(const TextStyle(fontWeight: FontWeight.bold));
  }
  final painter = TextPainter(
    text: TextSpan(text: text, style: drawn),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
    maxLines: maxLines,
  )..layout(maxWidth: math.max(1, width));
  final height = painter.height;
  painter.dispose();
  return height;
}

/// How high the lines of the tiles of one grid are, so that every tile
/// has them at the same place: the name (one line or two), what tells
/// two devices of one name apart, and what stands under the name.
class TileSlots {
  const TileSlots({this.name = 18, this.tail = 0, this.under = 14});

  /// Measured for [words] in tiles [width] wide.
  factory TileSlots.of(
    BuildContext context,
    List<TileWords> words,
    TileStyle style,
    double width,
  ) {
    const ink = Color(0xFF000000);
    final room = style.room(width);
    var name = 0.0;
    var tail = 0.0;
    // A phone keeps the line under the name also where nothing stands
    // on it: the names of a row then stand on one line.
    var under = style.desktop
        ? 0.0
        : _height(context, ' ', style.seenStyle(ink), room);
    for (final tile in words) {
      name = math.max(
        name,
        _height(context, tile.name, style.nameStyle(ink), room, maxLines: 2),
      );
      if (tile.sameName) {
        tail = math.max(
          tail,
          _height(context, tile.tail, style.seenStyle(ink), room),
        );
      }
      final said = style.desktop ? tile.seen : tile.under;
      if (said != null) {
        under = math.max(
          under,
          _height(context, said, style.seenStyle(ink), room),
        );
      }
    }
    return TileSlots(
      name: name.ceilToDouble(),
      tail: tail.ceilToDouble(),
      under: under.ceilToDouble(),
    );
  }

  final double name;
  final double tail;
  final double under;
}

/// How high a tile [width] wide has to be for [words], with [slots].
double _tileNeed(
  BuildContext context,
  TileWords words,
  TileStyle style,
  TileSlots slots,
  double width,
) {
  if (!style.desktop) {
    return style.padTop +
        TileStyle.pictureLeast +
        style.gap +
        slots.name +
        (slots.tail > 0 ? style.gap + slots.tail : 0) +
        style.gap +
        slots.under +
        style.padBottom +
        2;
  }
  const ink = Color(0xFF000000);
  final room = style.room(width);
  // As a ticked tile has it, with the tick beside the name: a tick does
  // not make the tiles higher.
  var height = _height(
    context,
    words.name,
    style.nameStyle(ink),
    room - TileStyle.markRoom,
    maxLines: 2,
  );
  if (words.sameName) height += 1 + slots.tail;
  height +=
      style.gap +
      _height(
        context,
        words.presence,
        style.presenceStyle(ink),
        room - (words.outdated ? 0 : style.dot + TileStyle.dotGap),
      );
  if (words.seen case final seen?) {
    height += 2 + _height(context, seen, style.seenStyle(ink), room);
  }
  return height + style.padTop + style.padBottom + 2;
}

/// The devices to send to, as home shows them (the design's
/// `.recipients`): the heading with how many are ticked and **Select
/// all**, one tile for each device with the picture of its type, and
/// under them a quiet line with how many are there and **Search again**.
/// Ticks apply at once ([SendController.toggle]).
///
/// A phone has tiles with the picture over the name, three to a row (one
/// or two devices share the row), and shows two rows; a computer
/// ([desktop]) has two to a row, the picture at the left, and shows
/// three. While [panels] stand above, the tiles are lower, and a
/// computer's small window shows fewer rows. More devices than show
/// scroll inside the grid, a row at a time, and the line under it says
/// which are in view; a tap on that goes to the next ones, or from the
/// last back to the first. Larger text makes the tiles higher, and fewer
/// to a row where a word would not fit.
///
/// In a place of a set height (Home gives it one) the grid gives way
/// first: it shows fewer rows, down to one, before anything else is cut
/// ([FitColumn]).
class RecipientList extends StatefulWidget {
  const RecipientList({
    super.key,
    required this.send,
    required this.s,
    this.desktop = false,
    this.panels = 0,
    this.onAddDevice,
  });

  final SendController send;
  final Strings s;
  final bool desktop;

  /// How many panels stand above on home.
  final int panels;

  /// Opens **Add another device**, from the card that stands for no devices.
  final VoidCallback? onAddDevice;

  /// The room the grid keeps above and below its tiles inside what
  /// scrolls, for what a tile draws around itself.
  static const double gridPad = 3;

  @override
  State<RecipientList> createState() => _RecipientListState();
}

class _RecipientListState extends State<RecipientList> {
  final _scroll = ScrollController();

  /// A search the user asked for here is under way.
  bool _manual = false;

  /// The first row in view, and whether the last one is.
  int _firstRow = 0;
  bool _atEnd = false;

  /// How far one row is from the next, as last laid out.
  double _rowStep = 1;

  /// How many rows show, as the grid was last laid out, and how many the
  /// line under it was built for.
  int _shownRows = 0;

  SendController get send => widget.send;
  Strings get s => widget.s;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_scrolled);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scrolled() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final first = (position.pixels / _rowStep).round();
    final atEnd =
        position.maxScrollExtent > 0 &&
        position.pixels >= position.maxScrollExtent - 1;
    if (first != _firstRow || atEnd != _atEnd) {
      setState(() {
        _firstRow = first;
        _atEnd = atEnd;
      });
    }
  }

  Future<void> _search() async {
    if (_manual) return;
    setState(() => _manual = true);
    try {
      await send.search();
    } finally {
      if (mounted) setState(() => _manual = false);
    }
  }

  /// The next rows, or the first ones again from the end.
  void _jump(int rows) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final to = _atEnd
        ? 0.0
        : math.min(position.maxScrollExtent, (_firstRow + rows) * _rowStep);
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(to);
    } else {
      _scroll.animateTo(
        to,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  /// The grid was laid out with [rows] rows in view: the line under it,
  /// which was built before, is built again when it counted otherwise.
  void _laidOut(int rows) {
    if (rows == _shownRows) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || rows == _shownRows) return;
      setState(() => _shownRows = rows);
      _scrolled();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: send,
    builder: (context, _) => LayoutBuilder(
      builder: (context, box) => _section(context, box.maxWidth),
    ),
  );

  Widget _section(BuildContext context, double width) {
    final p = Palette.of(context);
    final desktop = widget.desktop;
    final window = _windowWidth(context);
    final compact = desktop && window < kDeskWide;
    final rows = send.recipients;
    final n = rows.length;
    final ticked = rows.where((row) => row.chosen).length;
    final eligible = rows.where((row) => row.selectable).length;
    final all = eligible > 0 && ticked >= eligible;
    final sending = send.running;
    final searching = _manual || (rows.isEmpty && send.searching);
    final panels = widget.panels;

    final heading = Semantics(
      header: true,
      child: Text(
        sending ? s.nextSend : s.sendTo,
        textScaler: headingScaler(context),
        style: TextStyle(
          fontSize: desktop
              ? (compact ? 24.0 : 30.0)
              : (panels > 1 ? 26.0 : (window * 0.085).clamp(28.0, 34.0)),
          fontWeight: FontWeight.w700,
          letterSpacing: -0.9,
          height: 1.12,
          color: p.ink,
        ),
      ),
    );
    final header = Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 4,
          children: [
            heading,
            if (ticked > 0)
              Semantics(
                liveRegion: true,
                child: Container(
                  key: const ValueKey('selected-count'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: p.tint,
                    borderRadius: BorderRadius.circular(26),
                  ),
                  child: Text(
                    s.selectedCount(ticked),
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                      color: p.accent,
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (n > 1)
          HomeLink(
            key: const ValueKey('select-all'),
            label: all ? s.clearAll : s.selectAll,
            color: p.accent,
            fontSize: 15,
            compact: compact,
            onPressed: all
                ? send.clearAll
                : (eligible > ticked ? send.selectAll : null),
          ),
      ],
    );
    final find = HomeLink(
      key: const ValueKey('search-again'),
      label: searching ? s.searchingShort : s.searchAgain,
      color: p.muted,
      hover: p.accent,
      fontSize: 13.5,
      weight: FontWeight.w500,
      compact: compact,
      live: true,
      trailing: searching ? SearchDots(color: p.muted) : null,
      onPressed: searching ? null : _search,
    );
    final headerGap = SizedBox(
      height: compact
          ? (panels > 0 ? 5 : 10)
          : (desktop ? 18 : (panels > 1 ? 10 : 14)),
    );

    if (n == 0) {
      // Nothing in it gives way: where it has no room, Home's page is
      // higher by what it is short.
      return FitColumn(
        children: [
          header,
          headerGap,
          // While the first search runs, nothing is known yet: the card
          // would say what may not be so.
          if (!send.searching) _empty(context, p),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 14,
            children: [
              find,
              if (send.connection != null && !send.searching)
                HomeLink(
                  key: const ValueKey('check-connection'),
                  label: s.checkConnection,
                  color: p.muted,
                  hover: p.accent,
                  fontSize: 13.5,
                  weight: FontWeight.w500,
                  compact: compact,
                  onPressed: () => ConnectionPage.open(context, send.app, send),
                ),
            ],
          ),
        ],
      );
    }

    final style = TileStyle.of(
      context,
      desktop: desktop,
      count: n,
      panels: panels,
    );
    final now = send.now();
    final names = <String, int>{};
    for (final row in rows) {
      names[row.device.name] = (names[row.device.name] ?? 0) + 1;
    }
    final words = [
      for (final row in rows)
        TileWords(row, s, now: now, sameName: names[row.device.name]! > 1),
    ];
    final broad = desktop && window >= kDeskBroad;
    final gap = desktop ? (broad ? 14.0 : (compact ? 8.0 : 11.0)) : 9.0;
    // As many to a row as the design has, fewer where a word of a tile
    // would be cut in two at this text size.
    var cols = math.min(n, desktop ? 2 : 3);
    double tileWidth(int cols) =>
        ((width - (cols - 1) * gap) / cols).floorToDouble();
    bool fits(int cols) {
      final room = style.room(tileWidth(cols));
      for (final tile in words) {
        for (final (text, textStyle) in tile.texts(style)) {
          final extra =
              desktop && identical(text, tile.presence) && !tile.outdated
              ? style.dot + TileStyle.dotGap
              : 0.0;
          if (!wordsFit(context, text, textStyle, room - extra)) return false;
        }
      }
      return true;
    }

    while (cols > 1 && !fits(cols)) {
      cols--;
    }
    final tileW = tileWidth(cols);
    final slots = TileSlots.of(context, words, style, tileW);
    // The design's height; larger text makes a tile as high as its words
    // need.
    var cell = style.cell;
    for (final tile in words) {
      cell = math.max(cell, _tileNeed(context, tile, style, slots, tileW));
    }
    cell = cell.ceilToDouble();
    // How many rows show at the most: two on a phone; three on a
    // computer, and in its small window two under one panel and one
    // under two.
    final mostRows = !desktop
        ? 2
        : (!compact || panels == 0 ? 3 : (panels > 1 ? 1 : 2));
    final totalRows = (n / cols).ceil();
    final step = cell + gap;
    if (step != _rowStep && _firstRow > 0 && _scroll.hasClients) {
      // The tiles are of another height now (the window's size, the
      // panels above): the row that was first in view stays so.
      final row = _firstRow;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        final position = _scroll.position;
        _scroll.jumpTo(
          (row * step).clamp(
            position.minScrollExtent,
            position.maxScrollExtent,
          ),
        );
      });
    }
    _rowStep = step;

    // The tiles are gone through together, in their order: those below
    // what shows are not mixed with the links under the grid.
    final tiles = FocusTraversalGroup(
      child: Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (i, row) in rows.indexed)
            RecipientTile(
              choice: row,
              s: s,
              words: words[i],
              style: style,
              slots: slots,
              width: tileW,
              height: cell,
              // An outdated device is not ticked; one ticked from before can
              // be unticked.
              onTap: row.selectable ? () => send.toggle(row.device.id) : null,
            ),
        ],
      ),
    );
    const pad = RecipientList.gridPad;
    double viewport(int rows) => rows * cell + (rows - 1) * gap + 2 * pad;
    // The rows that show are settled when the grid is laid out, by the
    // room it is given then.
    final grid = LayoutBuilder(
      builder: (context, box) {
        final fit = box.maxHeight.isFinite
            ? ((box.maxHeight - 2 * pad + gap) / (cell + gap)).floor()
            : mostRows;
        final shown = fit.clamp(1, mostRows);
        _laidOut(shown);
        if (totalRows <= shown) {
          return Semantics(
            container: true,
            explicitChildNodes: true,
            child: KeyedSubtree(
              key: const ValueKey('recipients-grid'),
              child: tiles,
            ),
          );
        }
        final scroller = SingleChildScrollView(
          controller: _scroll,
          physics: RowSnapPhysics(cell + gap),
          padding: const EdgeInsets.symmetric(vertical: pad),
          child: tiles,
        );
        return Semantics(
          container: true,
          explicitChildNodes: true,
          child: SizedBox(
            key: const ValueKey('recipients-grid'),
            // No higher than its place, when even one row has no room.
            height: math.min(viewport(shown), box.maxHeight),
            child: desktop
                ? Scrollbar(controller: _scroll, child: scroller)
                : Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: ScrollConfiguration(
                          behavior: ScrollConfiguration.of(context)
                              .copyWith(scrollbars: false),
                          child: scroller,
                        ),
                      ),
                      // The design's quiet mark of where the grid is, in
                      // the gutter beside it.
                      PositionedDirectional(
                        end: -9,
                        top: 8,
                        bottom: 8,
                        width: 3,
                        child: ListenableBuilder(
                          listenable: _scroll,
                          builder: (context, _) => GridThumb(
                            key: const ValueKey('grid-thumb'),
                            visible: shown / totalRows,
                            offset: _scroll.hasClients
                                ? (_scroll.offset / (cell + gap)).clamp(
                                        0,
                                        totalRows - shown,
                                      ) /
                                      totalRows
                                : 0,
                            color: p.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        );
      },
    );

    final shownRows = (_shownRows == 0 ? mostRows : _shownRows).clamp(
      1,
      mostRows,
    );
    final many = totalRows > shownRows;
    final online = rows.where((row) => row.online).length;
    final totals = Text.rich(
      key: const ValueKey('device-totals'),
      TextSpan(
        children: [
          // With none of them there, only how many are away.
          if (online > 0 || n == 0)
            TextSpan(
              text: s.onlineCount(online),
              style: TextStyle(color: p.online),
            ),
          if (n > online) ...[
            if (online > 0) const TextSpan(text: ' · '),
            TextSpan(text: s.offlineCount(n - online)),
          ],
        ],
      ),
      style: TextStyle(
        fontSize: many && !desktop ? 13 : 14,
        height: 1.36,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.27,
        color: p.muted,
      ),
    );
    final Widget? range;
    if (many) {
      final first = math.min(_firstRow, math.max(0, totalRows - shownRows));
      final from = first * cols + 1;
      final to = math.min(n, from + cols * shownRows - 1);
      range = HomeLink(
        key: const ValueKey('range'),
        label: s.rangeOf(from, to, n),
        semanticLabel: '${s.rangeOf(from, to, n)}, ${s.showMoreDevices}',
        color: p.accent,
        fontSize: 14,
        compact: compact,
        trailing: SymbolIcon(
          _atEnd ? Symbol.chevronUp : Symbol.chevronDown,
          size: 16,
          color: p.accent,
        ),
        onPressed: () => _jump(shownRows),
      );
    } else {
      range = null;
    }
    final waits = rows.any((row) => row.chosen && !row.online && !row.outdated);
    return FitColumn(
      flex: 2,
      minFlex: viewport(1),
      children: [
        header,
        headerGap,
        grid,
        SizedBox(height: compact || panels > 0 ? 3 : 6),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: compact ? 32 : 40),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              ?range,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Semantics(liveRegion: true, child: totals),
              ),
              find,
            ],
          ),
        ),
        if (waits)
          Padding(
            padding: const EdgeInsets.only(top: 1, left: 2, right: 2),
            child: Text(
              s.waitsForSelected,
              key: const ValueKey('wait-note'),
              style: TextStyle(
                fontSize: compact && panels > 0 ? 12 : 13,
                height: 1.35,
                color: p.warning,
              ),
            ),
          ),
      ],
    );
  }

  /// What stands for no devices, as the design's `.noPeers`: what to do,
  /// and the way to add one.
  Widget _empty(BuildContext context, Palette p) => CustomPaint(
    foregroundPainter: _DashedBorder(color: p.line, radius: 19),
    child: Container(
      key: const ValueKey('no-devices'),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(19),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: SymbolIcon(Symbol.search, size: 32, color: p.accent),
          ),
          const SizedBox(height: 12),
          Text(
            s.noDevices,
            textAlign: TextAlign.center,
            textScaler: headingScaler(context),
            style: TextStyle(
              fontSize: 20,
              height: 1.2,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            s.noDevicesHelp,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, height: 1.4, color: p.muted),
          ),
          if (widget.onAddDevice != null) ...[
            const SizedBox(height: 4),
            HomeLink(
              key: const ValueKey('add-device'),
              label: s.addDevice,
              color: p.accent,
              fontSize: 15,
              leading: SymbolIcon(Symbol.plus, size: 17, color: p.accent),
              onPressed: widget.onAddDevice,
            ),
          ],
        ],
      ),
    ),
  );
}

/// The dashed line around the card that stands for no devices.
class _DashedBorder extends CustomPainter {
  const _DashedBorder({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.5),
          Radius.circular(radius),
        ),
      );
    for (final metric in path.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 7) {
        canvas.drawPath(metric.extractPath(at, at + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) =>
      old.color != color || old.radius != radius;

  @override
  bool hitTest(Offset position) => false;
}

/// A link of home, as the design's `.link` and `.find`: words alone, 40
/// high for a finger (32 in a computer's small window, [compact]), with
/// something before or after them. Without [onPressed] it is off, and
/// keeps its colour: **Searching** is not faded.
class HomeLink extends StatelessWidget {
  const HomeLink({
    super.key,
    required this.label,
    required this.color,
    required this.onPressed,
    this.hover,
    this.fontSize = 14,
    this.weight = FontWeight.w600,
    this.compact = false,
    this.live = false,
    this.leading,
    this.trailing,
    this.semanticLabel,
  });

  final String label;
  final Color color;

  /// The colour under a pointer; [color] when not set.
  final Color? hover;
  final VoidCallback? onPressed;
  final double fontSize;
  final FontWeight weight;
  final bool compact;

  /// A change of its words is announced.
  final bool live;
  final Widget? leading;
  final Widget? trailing;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      liveRegion: live,
      child: TextButton(
        onPressed: onPressed,
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.hovered) ? (hover ?? color) : color,
          ),
          overlayColor: WidgetStatePropertyAll(
            p.accent.withValues(alpha: 0.08),
          ),
          minimumSize: WidgetStatePropertyAll(Size(0, compact ? 32 : 40)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          ),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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
                  fontSize: fontSize,
                  height: 1.25,
                  fontWeight: weight,
                  letterSpacing: -0.1,
                ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading case final leading?) ...[
              ExcludeSemantics(child: leading),
              const SizedBox(width: 6),
            ],
            Flexible(child: Text(label, semanticsLabel: semanticLabel)),
            if (trailing case final trailing?) ...[
              const SizedBox(width: 5),
              ExcludeSemantics(child: trailing),
            ],
          ],
        ),
      ),
    );
  }
}

/// Three faint dots after **Searching**, one after the other a little
/// brighter; they stand still where the system asks for less motion.
class SearchDots extends StatefulWidget {
  const SearchDots({super.key, required this.color});

  final Color color;

  @override
  State<SearchDots> createState() => _SearchDotsState();
}

class _SearchDotsState extends State<SearchDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _turn.stop();
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _turn,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++)
            Padding(
              padding: EdgeInsets.only(left: i == 0 ? 0 : 3, top: 4),
              child: Opacity(
                opacity: still
                    ? 0.65
                    : 0.35 +
                          0.6 *
                              math
                                  .sin(
                                    math.pi * ((_turn.value - i * 0.15) % 1.0),
                                  )
                                  .abs(),
                child: Container(
                  width: 3,
                  height: 3,
                  decoration: BoxDecoration(
                    color: widget.color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The physics of the grid of devices: it comes to rest at a whole row,
/// [step] from one to the next.
class RowSnapPhysics extends ScrollPhysics {
  const RowSnapPhysics(this.step, {super.parent});

  final double step;

  @override
  RowSnapPhysics applyTo(ScrollPhysics? ancestor) =>
      RowSnapPhysics(step, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    // Outside its ends the grid goes back as any list does.
    if (step <= 0 ||
        position.pixels < position.minScrollExtent ||
        position.pixels > position.maxScrollExtent) {
      return super.createBallisticSimulation(position, velocity);
    }
    final tolerance = toleranceFor(position);
    var row = position.pixels / step;
    if (velocity < -tolerance.velocity) {
      row -= 0.5;
    } else if (velocity > tolerance.velocity) {
      row += 0.5;
    }
    final target = (row.roundToDouble() * step).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: tolerance,
    );
  }

  @override
  bool get allowImplicitScrolling => false;
}

/// The quiet mark beside a phone's grid of where it stands among its
/// rows: a faint line, and on it a stronger piece as long as the part in
/// view ([visible] of the whole), [offset] of the whole down from the top.
class GridThumb extends StatelessWidget {
  const GridThumb({
    super.key,
    required this.visible,
    required this.offset,
    required this.color,
  });

  final double visible;
  final double offset;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(
      child: CustomPaint(painter: _ThumbPainter(visible, offset, color)),
    ),
  );
}

class _ThumbPainter extends CustomPainter {
  const _ThumbPainter(this.visible, this.offset, this.color);

  final double visible;
  final double offset;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.width);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, radius),
      Paint()..color = color.withValues(alpha: 0.12),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          0,
          size.height * offset,
          size.width,
          size.height * visible,
        ),
        radius,
      ),
      Paint()..color = color.withValues(alpha: 0.6),
    );
  }

  @override
  bool shouldRepaint(_ThumbPainter old) =>
      old.visible != visible || old.offset != offset || old.color != color;
}

/// One device, as the design's `.peer`: the picture of its type, its
/// name, whether it is there, when it last was, what tells it from
/// another of the same name. The whole tile takes the tap. Chosen, it has
/// the violet rim, the chosen fill and a white tick in a violet circle at
/// its upper right corner; not chosen, nothing stands there.
///
/// On a phone the picture stands over the name, a dot at the upper left
/// corner is green for a device that is there and red for one that is
/// not, and when it was last there stands under the name. On a computer
/// the picture is at the left, and beside it the name, **Online** or
/// **Offline** with its dot, and when it was last there.
///
/// It is one checkbox for a screen reader, with its name, its type,
/// whether it is there and when it was last seen, and for the keyboard
/// (Enter and Space, and the arrows from tile to tile) with a ring around
/// it. The exact moment it was last seen, and the whole name, also come
/// up when the pointer rests on it or a finger is held on it. Without
/// [onTap] it is off.
class RecipientTile extends StatefulWidget {
  RecipientTile({
    required this.choice,
    required this.s,
    required this.words,
    required this.style,
    required this.width,
    required this.height,
    required this.onTap,
    this.slots = const TileSlots(),
  }) : super(key: ValueKey(choice.device.id));

  final DeviceChoice choice;
  final Strings s;

  /// What it says, and how large.
  final TileWords words;
  final TileStyle style;

  /// How high its lines are, the same in every tile of the grid.
  final TileSlots slots;
  final double width;
  final double height;
  final VoidCallback? onTap;

  @override
  State<RecipientTile> createState() => _RecipientTileState();
}

class _RecipientTileState extends State<RecipientTile> {
  bool _focused = false;
  bool _hover = false;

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

  /// The dot that says whether the device is there, [side] wide, with
  /// the soft ring a phone's has.
  Widget _dot(Color color, double side, {bool ring = false}) => Container(
    key: const ValueKey('tile-dot'),
    width: side,
    height: side,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      boxShadow: ring
          ? [BoxShadow(color: color.withValues(alpha: 0.1), spreadRadius: 3)]
          : null,
    ),
  );

  /// The tick of a chosen tile, [side] wide.
  Widget _mark(Palette p, double side) => Container(
    key: const ValueKey('tile-mark'),
    width: side,
    height: side,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: p.selection, shape: BoxShape.circle),
    child: SymbolIcon(Symbol.check, size: side * 0.72, color: p.onAccent),
  );

  Widget _phone(Palette p, Color dotColor) {
    final choice = widget.choice;
    final words = widget.words;
    final style = widget.style;
    final slots = widget.slots;
    final away = !choice.online || choice.outdated;
    return Stack(
      fit: StackFit.expand,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            style.padX,
            style.padTop,
            style.padX,
            style.padBottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: style.gap,
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => Center(
                    child: DeviceArt(
                      choice.type,
                      away: away,
                      width: math.max(
                        0,
                        [
                          widget.width * style.pictureShare,
                          style.pictureMost,
                          box.maxWidth,
                          box.maxHeight * 1.5,
                        ].reduce(math.min),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: slots.name,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Text(
                    words.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: style.nameStyle(p.ink),
                  ),
                ),
              ),
              if (slots.tail > 0)
                SizedBox(
                  height: slots.tail,
                  child: words.sameName
                      ? Text(
                          words.tail,
                          textAlign: TextAlign.center,
                          style: style.seenStyle(p.muted),
                        )
                      : null,
                ),
              SizedBox(
                height: slots.under,
                child: switch (words.under) {
                  final under? => Text(
                    under,
                    key: const ValueKey('tile-seen'),
                    textAlign: TextAlign.center,
                    style: style.seenStyle(
                      choice.outdated ? p.warning : p.muted,
                    ),
                  ),
                  null => null,
                },
              ),
            ],
          ),
        ),
        // The two corners: whether it is there, and whether it is chosen.
        PositionedDirectional(
          top: style.corner,
          start: style.corner,
          width: style.mark,
          height: style.mark,
          child: Center(child: _dot(dotColor, style.dot, ring: true)),
        ),
        if (choice.chosen)
          PositionedDirectional(
            top: style.corner,
            end: style.corner,
            child: _mark(p, style.mark),
          ),
      ],
    );
  }

  Widget _desk(Palette p, Color dotColor, Color presenceColor) {
    final choice = widget.choice;
    final words = widget.words;
    final style = widget.style;
    final away = !choice.online || choice.outdated;
    final copy = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          // The tick's room.
          padding: EdgeInsetsDirectional.only(
            end: choice.chosen ? TileStyle.markRoom : 0,
          ),
          child: Text(
            words.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: style.nameStyle(p.ink),
          ),
        ),
        if (words.sameName)
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(words.tail, style: style.seenStyle(p.muted)),
          ),
        SizedBox(height: style.gap),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!choice.outdated) ...[
              _dot(dotColor, style.dot),
              const SizedBox(width: TileStyle.dotGap),
            ],
            Flexible(
              child: Text(
                words.presence,
                style: style.presenceStyle(presenceColor),
              ),
            ),
          ],
        ),
        if (words.seen case final seen?)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              seen,
              key: const ValueKey('tile-seen'),
              style: style.seenStyle(p.muted),
            ),
          ),
      ],
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            style.padX,
            style.padTop,
            style.padX,
            style.padBottom,
          ),
          child: Row(
            children: [
              DeviceArt(choice.type, away: away, width: style.picture),
              SizedBox(width: style.pictureGap),
              Expanded(child: copy),
            ],
          ),
        ),
        if (choice.chosen)
          PositionedDirectional(
            top: TileStyle.markInset,
            end: TileStyle.markInset,
            child: _mark(p, style.mark),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final choice = widget.choice;
    final words = widget.words;
    final style = widget.style;
    final chosen = choice.chosen;
    final off = widget.onTap == null;
    // The keyboard's ring, and not after a tap.
    final ring =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final Color presenceColor;
    final Color dotColor;
    if (choice.outdated) {
      presenceColor = p.warning;
      dotColor = p.warning;
    } else if (choice.online) {
      presenceColor = p.online;
      dotColor = p.onlineDot;
    } else {
      presenceColor = p.offline;
      dotColor = p.offlineDot;
    }
    final Color edge = ring
        ? p.ink
        : (chosen
              ? p.selection
              : (_hover && !off
                    ? Color.lerp(p.selection, p.surface, 0.5)!
                    : p.line));
    final tile = DecoratedBox(
      decoration: Tide.shadowOf(p, style.radius),
      child: CustomPaint(
        key: const ValueKey('tile-surface'),
        painter: SoftPainter(
          fill: chosen ? p.chosen : [p.surface, p.surface],
          degrees: 40,
          radius: style.radius,
          border: edge,
          borderWidth: ring ? 2.5 : (chosen ? 2 : 1),
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(style.radius),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onHover: (over) => setState(() => _hover = over),
            onFocusChange: (focused) => setState(() => _focused = focused),
            child: ExcludeSemantics(
              child: style.desktop
                  ? _desk(p, dotColor, presenceColor)
                  : _phone(p, dotColor),
            ),
          ),
        ),
      ),
    );
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: Tooltip(
        message: [words.name, ?words.exact].join('\n'),
        excludeFromSemantics: true,
        waitDuration: const Duration(milliseconds: 600),
        child: MergeSemantics(
          child: Semantics(
            checked: chosen,
            enabled: off ? false : null,
            label: words.label,
            child: tile,
          ),
        ),
      ),
    );
  }
}

/// **What to send**: a card for each thing this device can send, in the
/// order of the design "V03 Soft Colors": Files, Text, Media, Folders.
/// Files and Text are everywhere; [folder] and [media] say whether the
/// system has a chooser of its own for a folder and for photos and
/// videos (a computer has no Media: three cards). A card without its
/// callback is there and off.
///
/// Four stand two by two (in a row in a computer's small window, while
/// their words fit), three in a row; where a word would not fit there
/// are fewer in a row, down to one. Under Home's panels ([panels] of
/// them) a phone's cards are lower.
class SendActions extends StatelessWidget {
  const SendActions({
    super.key,
    required this.s,
    this.onFile,
    this.onFolder,
    this.onMedia,
    this.onText,
    this.folder = false,
    this.media = false,
    this.desktop = false,
    this.heading = true,
    this.panels = 0,
  });

  /// How many panels Home has above: with them the cards are lower.
  final int panels;

  final Strings s;
  final VoidCallback? onFile;
  final VoidCallback? onFolder;
  final VoidCallback? onMedia;
  final VoidCallback? onText;

  /// Whether there is a card **Folder**, and one **Media**.
  final bool folder;
  final bool media;
  final bool desktop;

  /// Whether **What to send** stands above the cards; a computer's small
  /// window has the cards alone.
  final bool heading;

  /// The widest the cards are together, as the design's `.twins`; in a
  /// computer's small window a card is at most [_sideCompact] wide.
  static const double _widest = 438;
  static const double _sideCompact = 112;

  static double _gap(BuildContext context, bool desktop) {
    if (!desktop) return 12;
    final window = _windowWidth(context);
    return window >= kDeskBroad ? 14 : (window >= kDeskWide ? 12 : 8);
  }

  static TextStyle _labelStyle(BuildContext context, bool desktop) {
    final window = _windowWidth(context);
    return TextStyle(
      fontSize: desktop
          ? (window >= kDeskBroad ? 20 : (window >= kDeskWide ? 17 : 15))
          : 17,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.38,
      height: 1.2,
    );
  }

  /// How many of the cards named [labels] stand in a row [width] wide:
  /// as many as the layout wants, or fewer where a word of one would not
  /// fit in its share.
  static int columns(
    BuildContext context,
    List<String> labels,
    double width, {
    bool desktop = false,
  }) {
    final style = _labelStyle(context, desktop);
    final gap = _gap(context, desktop);
    final compact = desktop && _windowWidth(context) < kDeskWide;
    bool fits(int cols) {
      final room = (width - (cols - 1) * gap) / cols - 2 * _cardPadX;
      return labels.every((label) => wordsFit(context, label, style, room));
    }

    // Four stand two by two; a computer's small window has them in a row.
    var cols = labels.length == 4 && !compact ? 2 : labels.length;
    while (cols > 1 && !fits(cols)) {
      cols = cols > 2 ? 2 : 1;
    }
    return cols;
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final window = _windowWidth(context);
    final compact = desktop && window < kDeskWide;
    final narrow = !desktop && window < _narrow;
    final title = Semantics(
      header: true,
      child: Text(
        s.whatToSend,
        textScaler: headingScaler(context),
        style: TextStyle(
          fontSize: desktop ? 29 : 25,
          height: 1.17,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.93,
          color: p.ink,
        ),
      ),
    );
    final kinds = [
      ('action-file', ActionKind.files, s.sendFiles, onFile),
      ('action-text', ActionKind.text, s.sendTextButton, onText),
      if (media) ('action-media', ActionKind.media, s.sendMedia, onMedia),
      if (folder) ('action-folder', ActionKind.folders, s.sendFolder, onFolder),
    ];
    final broad = desktop && window >= kDeskBroad;
    final cards = LayoutBuilder(
      builder: (context, box) {
        final gap = _gap(context, desktop);
        final n = kinds.length;
        final labels = [for (final kind in kinds) kind.$3];
        var width = math.min(box.maxWidth, _widest);
        var cols = columns(context, labels, width, desktop: desktop);
        if (compact && cols > 1) {
          // No wider than its cards are at their most.
          width = math.min(width, cols * _sideCompact + (cols - 1) * gap);
          cols = columns(context, labels, width, desktop: desktop);
        }
        final rows = (n / cols).ceil();
        final side = ((width - (cols - 1) * gap) / cols).floorToDouble();
        // In one row a card is as high as it is wide. In more rows it is
        // lower, so that the devices keep their room; in a computer's
        // wide window, where there is room, it stays a square.
        final double height;
        final double art;
        var artGap = 7.0;
        if (cols == 1) {
          // One under the other: low rows.
          height = narrow || compact ? 64 : 72;
          art = (height * 0.36).clamp(24.0, 34.0).toDouble();
          artGap = 6;
        } else if (compact) {
          // A computer's small window: a row of four (`.four .action`).
          height = math.min(side, panels > 0 ? 88 : 102);
          art = (height * 0.42).clamp(24.0, 43.0).toDouble();
        } else if (desktop) {
          height = math.min(side, broad ? 160 : 136);
          art = (height * 0.42).clamp(24.0, broad ? 68.0 : 54.0).toDouble();
          artGap = broad ? 12 : 10;
        } else if (rows == 1) {
          // A phone with two or three cards: as high as wide, to a point.
          height = math.min(side, 112);
          art = (height * 0.48).clamp(24.0, 54.0).toDouble();
        } else {
          // A phone's two rows: lower under Home's panels.
          height = panels > 1 ? 88 : (panels == 1 ? 103 : (narrow ? 96 : 112));
          art = panels > 1 ? 42 : (panels == 1 ? 47 : (narrow ? 46 : 54));
          if (panels > 0) artGap = 4;
        }
        Widget card((String, ActionKind, String, VoidCallback?) kind) =>
            _ActionCard(
              key: ValueKey(kind.$1),
              picture: kind.$2,
              label: kind.$3,
              onTap: kind.$4,
              height: height,
              art: art,
              gap: artGap,
              radius: compact || cols == 1 || panels > 1
                  ? Tide.actionRadiusCompact
                  : (broad ? Tide.actionRadiusBroad : Tide.actionRadius),
              style: _labelStyle(context, desktop),
            );
        final grid = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var row = 0; row < rows; row++) ...[
              if (row > 0) SizedBox(height: gap),
              // The cards of a row are as high as its tallest; a row
              // that is not full is filled by what it has.
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (
                      var i = row * cols;
                      i < math.min(n, (row + 1) * cols);
                      i++
                    ) ...[
                      if (i > row * cols) SizedBox(width: gap),
                      Expanded(child: card(kinds[i])),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
        return Align(
          alignment: compact
              ? Alignment.topCenter
              : AlignmentDirectional.topStart,
          child: SizedBox(width: width, child: grid),
        );
      },
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (heading) ...[title, SizedBox(height: desktop ? 18 : 17)],
        cards,
      ],
    );
  }
}

const double _cardPadX = 10;

/// What takes most of the colour out of a card that is off, as the
/// design's `saturate(.62)`.
const ColorFilter _paler = ColorFilter.matrix(<double>[
  0.7009, 0.2717, 0.0274, 0, 0, //
  0.0809, 0.8917, 0.0274, 0, 0, //
  0.0809, 0.2717, 0.6474, 0, 0, //
  0, 0, 0, 1, 0,
]);

/// One card of **What to send**: its picture over its name, on the
/// design's quiet surface (from white into a breath of violet, at 42
/// degrees) with a thin violet rim. Off, it is paler and takes no tap.
class _ActionCard extends StatefulWidget {
  const _ActionCard({
    super.key,
    required this.picture,
    required this.label,
    required this.onTap,
    required this.height,
    required this.art,
    required this.gap,
    required this.radius,
    required this.style,
  });

  final ActionKind picture;
  final String label;
  final VoidCallback? onTap;

  /// The least it is high.
  final double height;

  /// The side of the picture, and the room between it and the words.
  final double art;
  final double gap;
  final double radius;
  final TextStyle style;

  @override
  State<_ActionCard> createState() => _ActionCardState();
}

class _ActionCardState extends State<_ActionCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final onTap = widget.onTap;
    final ring =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final card = Semantics(
      button: true,
      enabled: onTap != null,
      label: widget.label,
      child: CustomPaint(
        painter: SoftPainter(
          fill: p.action,
          radius: widget.radius,
          rim: ring ? null : p.actionRim,
          border: ring ? p.accent : null,
          borderWidth: 2.5,
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(widget.radius),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            hoverColor: p.ink.withValues(alpha: 0.04),
            onFocusChange: (focused) => setState(() => _focused = focused),
            child: ExcludeSemantics(
              child: Container(
                constraints: BoxConstraints(minHeight: widget.height),
                padding: const EdgeInsets.symmetric(
                  horizontal: _cardPadX,
                  vertical: 10,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: ActionArt(widget.picture, size: widget.art)),
                    SizedBox(height: widget.gap),
                    // The words wrap with no limit; the card grows to
                    // hold them.
                    Text(
                      widget.label,
                      textAlign: TextAlign.center,
                      style: widget.style.copyWith(color: p.actionLabel),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (onTap != null) return card;
    return Opacity(
      opacity: 0.67,
      child: ColorFiltered(colorFilter: _paler, child: card),
    );
  }
}
