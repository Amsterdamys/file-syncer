import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:screensync_protocol/protocol.dart' show DeviceType;

import 'art.dart';
import 'connection_page.dart';
import 'design.dart';
import 'device_art.dart';
import 'fit_column.dart';
import 'known_devices.dart';
import 'l10n.dart';
import 'once.dart';
import 'own_bar.dart';
import 'prefs_parts.dart';
import 'send_controller.dart';
import 'parts.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'transfer_parts.dart';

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

/// How large the parts of a device's row are: a line drawing of its
/// type, its name with what is to be known about it under the name, and
/// at the end the ring that a tick fills. A phone and a computer have the
/// same row, in their own sizes.
class TileStyle {
  const TileStyle({
    required this.desktop,
    required this.name,
    required this.presence,
    required this.padX,
    required this.gap,
    required this.cell,
    required this.picture,
    required this.pictureGap,
    this.padY = 6,
    this.mark = 22,
    this.dot = 8,
    this.radius = 13,
  });

  /// The style of a list under [panels] of Home's panels.
  factory TileStyle.of(
    BuildContext context, {
    required bool desktop,
    int panels = 0,
  }) {
    if (!desktop) {
      return TileStyle(
        desktop: false,
        name: 15,
        presence: 13,
        padX: 14,
        gap: 2,
        // A little lower while something runs above the list.
        cell: panels > 0 ? 52 : 56,
        picture: 42,
        pictureGap: 11,
      );
    }
    final window = _windowWidth(context);
    if (window >= kDeskBroad) {
      return const TileStyle(
        desktop: true,
        name: 15.5,
        presence: 13.5,
        padX: 14,
        gap: 2,
        cell: 56,
        picture: 45,
        pictureGap: 12,
      );
    }
    final wide = window >= kDeskWide;
    return TileStyle(
      desktop: true,
      name: 14,
      presence: 12.75,
      padX: 12,
      // A small window's rows are lower: less air over and under.
      padY: wide ? 6 : 5,
      gap: 1,
      cell: wide ? 50 : 48,
      picture: 39,
      pictureGap: 10,
    );
  }

  final bool desktop;
  final double name;

  /// The size of what stands under the name.
  final double presence;

  /// The room before the picture and after the ring.
  final double padX;
  final double padY;

  /// Between the name and the line under it.
  final double gap;

  /// How high the design has the row; larger text makes it higher.
  final double cell;

  /// The side of the ring at the row's end, and of the dot before
  /// **Online**.
  final double mark;
  final double dot;

  /// The corners of a row that is drawn by itself: lifted, or with the
  /// keyboard's ring.
  final double radius;

  /// The box of the picture: how wide (the drawing is two thirds of it),
  /// and the room after it.
  final double picture;
  final double pictureGap;

  /// The room after the dot before **Online**.
  static const double dotGap = 5;

  /// The room before the ring at the row's end.
  static const double markGap = 10;

  TextStyle nameStyle(Color color) => TextStyle(
    fontSize: name,
    height: 1.25,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
    color: color,
  );

  TextStyle presenceStyle(Color color) => TextStyle(
    fontSize: presence,
    height: 1.25,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.1,
    color: color,
  );

  TextStyle seenStyle(Color color) => TextStyle(
    fontSize: presence,
    height: 1.25,
    letterSpacing: -0.1,
    color: color,
  );

  /// The room the words of a row [width] wide have.
  double room(double width) =>
      width - 2 * padX - picture - pictureGap - markGap - mark;

  /// The same row without its picture: for text so large that a word
  /// would be cut in two beside it.
  TileStyle withoutPicture() => TileStyle(
    desktop: desktop,
    name: name,
    presence: presence,
    padX: padX,
    padY: padY,
    gap: gap,
    cell: cell,
    mark: mark,
    dot: dot,
    radius: radius,
    picture: 0,
    pictureGap: 0,
  );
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

/// What stands after a part of the line under a name, before the next.
const String _sep = '·';

/// Marks a part of Home on which a swipe down does not pull the page
/// to search again (`PullToSearch` in `home_screen.dart`): the list of
/// devices. The owner on 2026-12-25: scrolling the devices back to
/// their top went on into a search far too easily; the pull should
/// work "only if I swipe on empty place, not on the devices".
class NoPull {
  const NoPull();
}

/// The room between two parts of the line under a name.
const double _partGap = 5;

/// How wide the point before a later part of that line is, with its
/// space.
double _pointWidth(BuildContext context, TileStyle style) => textWidths(
  context,
  '$_sep ',
  style.seenStyle(const Color(0xFF000000)),
).line.ceilToDouble();

/// How high the line under a name is in [room]: its parts (whether the
/// device is there, when it last was, what tells it from another of its
/// name) stand beside each other while they have room, and go on in a
/// next line as wholes where they have not; a part that is wider than
/// the room is broken as any words. It is counted as it is laid out
/// ([RecipientTile]), a little on the careful side.
double _underHeight(
  BuildContext context,
  TileWords words,
  TileStyle style,
  double room,
) {
  const ink = Color(0xFF000000);
  // The point before a later part is a text of its own, and the part
  // has the room that is left beside it.
  final point = _pointWidth(context, style);
  final parts = <(String, TextStyle, double)>[
    (
      words.presence,
      style.presenceStyle(ink),
      words.outdated ? 0 : style.dot + TileStyle.dotGap,
    ),
    if (words.seen case final seen?) (seen, style.seenStyle(ink), point),
    if (words.sameName) (words.tail, style.seenStyle(ink), point),
  ];
  var height = 0.0;
  var lineWidth = 0.0;
  var lineHeight = 0.0;
  for (final (text, textStyle, lead) in parts) {
    final wide = math.min(
      room,
      lead + textWidths(context, text, textStyle).line.ceilToDouble() + 2,
    );
    final high = _height(context, text, textStyle, room - lead);
    if (lineWidth > 0 && lineWidth + _partGap + wide > room) {
      height += lineHeight;
      lineWidth = 0;
      lineHeight = 0;
    }
    lineWidth += (lineWidth > 0 ? _partGap : 0) + wide;
    lineHeight = math.max(lineHeight, high);
  }
  return height + lineHeight;
}

/// How high a row [width] wide has to be for [words]: its name (two
/// lines at the most) and the line under it.
double _tileNeed(
  BuildContext context,
  TileWords words,
  TileStyle style,
  double width,
) {
  const ink = Color(0xFF000000);
  final room = style.room(width);
  return style.padY * 2 +
      _height(context, words.name, style.nameStyle(ink), room, maxLines: 2) +
      style.gap +
      _underHeight(context, words, style, room) +
      2;
}

/// The devices to send to, as home shows them: the heading with how many
/// are ticked and **Select all**, a list with one row for each device,
/// and under it a quiet line with how many are there and **Search
/// again**. Ticks apply at once ([SendController.toggle]).
///
/// The rows lie in one card, one under the other with a thin line
/// between them (the owner chose the list on 2026-12-25, in place of the
/// tiles that stood two and three to a row: `docs/decisions.md`, "Cobalt,
/// line icons and a list of devices"). A row has the line drawing of the
/// device's type, its name, under the name whether it is there, when it
/// last was and what tells it from another of the same name, and at its
/// end a ring that a tick fills.
///
/// A phone shows four rows at the most; a computer ([desktop]) as many as
/// its window has room for, and in its small window three, two under one
/// of Home's [panels] and one under two. More devices than show scroll
/// inside the list, a row at a time; its scroll bar stands beside it, in
/// room of its own that is there whether the list scrolls or not; and
/// the line under it says which are in view: a tap on that goes to the
/// next ones, or from the last back to the first. Larger text makes the
/// rows higher.
///
/// In a place of a set height (Home gives it one) the list gives way
/// first: it shows fewer rows, down to one, before anything else is cut
/// ([FitColumn]).
///
/// With two devices or more the user gives them an order of their own by
/// exchanging two (the design "Device order"): a finger holds a row
/// until it lifts ([liftAfter]) and drags it onto another, a mouse drags
/// it at once; or two rows are tapped one after the other
/// ([SendController.reordering]); or Alt and an arrow exchange the row
/// that has the keyboard with its neighbour. A line under the list says
/// what is going on, offers **Undo** after a move, and says when the
/// order could not be saved. The ticks are never touched by any of it.
///
/// The words of a device's name that must not be cut in two: those that
/// are not codes. A code has a digit, a hyphen, a line, a dot or a slash
/// in it, or more than 12 letters ("DESKTOP-4F2K9QZ", "5G").
String nameWords(String name) => name
    .split(RegExp(r'\s+'))
    .where(
      (word) => word.length <= 12 && !word.contains(RegExp(r'[0-9_./\\-]')),
    )
    .join(' ');

class RecipientList extends StatefulWidget {
  const RecipientList({
    super.key,
    required this.send,
    required this.s,
    this.desktop = false,
    this.panels = 0,
    this.onAddDevice,
    this.under,
  });

  final SendController send;
  final Strings s;
  final bool desktop;

  /// How many panels stand above on home.
  final int panels;

  /// Opens **Add another device**, from the card that stands for no devices.
  final VoidCallback? onAddDevice;

  /// What stands under the devices, where there are any: Home's line of
  /// auto-sync.
  final Widget? under;

  /// The room the list keeps above and below its rows inside what
  /// scrolls: none, the rows fill their card.
  static const double gridPad = 0;

  /// The corners of the card the rows lie in.
  static const double cardRadius = 16;

  /// How many rows a phone shows at the most.
  static const int phoneRows = 4;

  /// How many rows a computer's wide window [height] high shows at the
  /// most, each [cell] high: as many as fit beside what stands over and
  /// under the list (the bar, the heading, the lines under the list, and
  /// Home's [panels] when there are any), three at the least and twelve
  /// at the most.
  static int deskRows(double height, double cell, {int panels = 0}) =>
      ((height - 310 - (panels > 0 ? 100 : 0)) / cell).floor().clamp(3, 12);

  /// The room at the end of the list, on a computer, that belongs to the
  /// grid's scroll bar alone. It is there whether the grid scrolls or not,
  /// so that nothing moves when a device comes. Who places the list gives
  /// it this much more width.
  static const double lane = kBarLane;

  /// How long a finger rests on a tile before the tile lifts. A finger
  /// that moves before that scrolls.
  static const Duration liftAfter = Duration(milliseconds: 650);

  /// A lifted row held this near the top or the foot of a list that
  /// scrolls moves the list; less where the rows are low ([edgeBandOf]).
  static const double edgeBand = 36;

  /// The band for rows [cell] high: three tenths of a row at the most,
  /// so that the middle of the first and of the last row in view is
  /// outside it, and a row can be carried onto either without the list
  /// moving away under it.
  static double edgeBandOf(double cell) => math.min(edgeBand, cell * 0.3);

  /// How far beyond its place the middle of a lifted row may go before
  /// the row it is held over is given up.
  static const double holdMargin = 5;

  /// How long **Undo** is offered after a move, and how long where the
  /// system says the user needs more time.
  static const Duration undoFor = Duration(seconds: 6);
  static const Duration undoForLonger = Duration(seconds: 30);

  /// How long the two tiles of a move travel to their new places.
  static const Duration travel = Duration(milliseconds: 200);

  @override
  State<RecipientList> createState() => _RecipientListState();
}

/// A tile that is lifted: which, under which circle, the order of the
/// tiles as they stood then (it stays so until the tile is let go of),
/// where the pointer is, and which tile it is over.
class _Drag {
  _Drag({
    required this.id,
    required this.group,
    required this.order,
    required this.pointer,
    required this.grab,
    required this.touch,
  });

  final String id;
  final String? group;
  final List<String> order;

  /// Where the pointer is, in the window.
  Offset pointer;

  /// Where in the tile it was taken.
  final Offset grab;
  final bool touch;
  String? target;
}

/// How far outside a place the dashed rim is drawn that marks where the
/// lifted tile would land: as far as the grid keeps free around its
/// tiles ([RecipientList.gridPad]). In a list the rows touch: the rim lies
/// inside the place.
const double kSlotRim = -3;

/// A tile on its way to the place the lifted tile left, or back home:
/// how far from its own place it is drawn, from where to where.
class _Slide {
  _Slide(this.clock);

  final AnimationController clock;
  Offset from = Offset.zero;
  Offset to = Offset.zero;

  Offset get now =>
      Offset.lerp(from, to, Curves.easeOutCubic.transform(clock.value))!;
}

class _RecipientListState extends State<RecipientList>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final _scroll = ScrollController();

  /// The grid as it shows, and the tiles inside it: where a pointer is
  /// among them is worked out from these.
  final _paneKey = GlobalKey();
  final _wrapKey = GlobalKey();

  /// The tile that is lifted, what draws it over the page, and what
  /// moves the grid while it is held near an edge.
  _Drag? _drag;
  OverlayEntry? _lifted;
  Timer? _edge;

  /// The first of the two tiles that are tapped to exchange them.
  String? _picked;

  /// The notice whose time is running, and its clock.
  OrderNotice? _noticeSeen;
  Timer? _noticeTimer;

  /// The two tiles of the last move on their way, each from where it
  /// stood.
  late final AnimationController _travel = AnimationController(
    vsync: this,
    duration: RecipientList.travel,
  )..addListener(() => setState(() {}));
  Map<String, Offset> _travelFrom = const {};

  /// The tile the lifted one is over, shown where it would go: at the
  /// place the lifted tile left. And the one that was there a moment
  /// ago, on its way home. Never the lifted tile itself.
  final _slides = <String, _Slide>{};

  /// The grid as it was last built: the ids in their places, how many
  /// to a row, and how large a tile is.
  List<String> _ids = const [];
  int _cols = 1;
  double _tileW = 0;
  double _cell = 0;
  double _gap = 0;
  Map<String, RecipientTile> _tiles = const {};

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
    send.addListener(_sendChanged);
    HardwareKeyboard.instance.addHandler(_key);
    WidgetsBinding.instance.addObserver(this);
    // Home has opened: the ticked devices stand first. The list is
    // built after this anyway, so nobody else need be told.
    send.homeOpened(quiet: true);
  }

  /// Whether Home's page was the one on top when last looked.
  bool? _onTop;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A page over Home has closed: Home has opened again.
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    if (onTop && _onTop == false) send.homeOpened(quiet: true);
    _onTop = onTop;
  }

  @override
  void didUpdateWidget(RecipientList old) {
    super.didUpdateWidget(old);
    if (old.send != widget.send) {
      old.send.removeListener(_sendChanged);
      widget.send.addListener(_sendChanged);
      _abandon();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_key);
    send.removeListener(_sendChanged);
    _noticeTimer?.cancel();
    _edge?.cancel();
    _lifted?.remove();
    _lifted?.dispose();
    _travel.dispose();
    for (final slide in _slides.values) {
      slide.clock.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  /// The window changed its size, or the screen was turned: a tile that
  /// is lifted goes back.
  @override
  void didChangeMetrics() => _abandon();

  /// The app is not in front any more: the same.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _abandon();
  }

  void _sendChanged() {
    if (!send.reordering) _picked = null;
    final notice = send.orderNotice;
    if (identical(notice, _noticeSeen)) return;
    _noticeSeen = notice;
    _noticeTimer?.cancel();
    _noticeTimer = null;
    // Undo is offered for a while; a failure waits for its answer.
    if (notice == null || !notice.saved || !mounted) return;
    final longer = MediaQuery.maybeAccessibleNavigationOf(context) ?? false;
    _noticeTimer = Timer(
      longer ? RecipientList.undoForLonger : RecipientList.undoFor,
      () => send.orderNoticeExpired(notice),
    );
  }

  /// Escape gives up a lifted tile, or ends the choosing of two.
  bool _key(KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape ||
        !mounted) {
      return false;
    }
    if (_drag != null) {
      _abandon();
      return true;
    }
    if (send.reordering && (ModalRoute.of(context)?.isCurrent ?? true)) {
      send.endReorder();
      return true;
    }
    return false;
  }

  void _say(String text) {
    if (!mounted) return;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        text,
        Directionality.of(context),
      ),
    );
  }

  /// Where the tile at [index] stands among the tiles.
  Offset _place(int index) => Offset(
    (index % _cols) * (_tileW + _gap),
    (index ~/ _cols) * (_cell + _gap),
  );

  /// The id of the tile under [global], a point of the window; `null`
  /// between the tiles, outside the grid, and outside what shows of it.
  String? _tileAt(Offset global) {
    final pane = _paneKey.currentContext?.findRenderObject();
    final wrap = _wrapKey.currentContext?.findRenderObject();
    if (pane is! RenderBox || wrap is! RenderBox) return null;
    if (!pane.hasSize || !wrap.hasSize) return null;
    if (!(pane.localToGlobal(Offset.zero) & pane.size).contains(global)) {
      return null;
    }
    final at = wrap.globalToLocal(global);
    if (at.dx < 0 || at.dy < 0) return null;
    final col = at.dx ~/ (_tileW + _gap);
    final row = at.dy ~/ (_cell + _gap);
    if (col >= _cols) return null;
    if (at.dx - col * (_tileW + _gap) > _tileW) return null;
    if (at.dy - row * (_cell + _gap) > _cell) return null;
    final index = row * _cols + col;
    return index < _ids.length ? _ids[index] : null;
  }

  /// The tile [id] lifts under the pointer at [global].
  void _lift(String id, Offset global, {required bool touch}) {
    if (_drag != null || send.reordering || _ids.length < 2) return;
    final index = _ids.indexOf(id);
    final wrap = _wrapKey.currentContext?.findRenderObject();
    if (index < 0 || wrap is! RenderBox) return;
    final drag = _drag = _Drag(
      id: id,
      group: send.orderGroup,
      order: [..._ids],
      pointer: global,
      grab: global - wrap.localToGlobal(_place(index)),
      touch: touch,
    );
    if (touch) unawaited(HapticFeedback.lightImpact());
    final overlay = Overlay.of(context);
    final themes = InheritedTheme.capture(from: context, to: overlay.context);
    final entry = _lifted = OverlayEntry(
      builder: (context) => _liftedTile(context, drag, themes),
    );
    overlay.insert(entry);
    _edge = Timer.periodic(const Duration(milliseconds: 16), _edgeTick);
    drag.target = _targetOf(drag);
    _preview(drag, null, drag.target);
    setState(() {});
  }

  /// Where the lifted tile is drawn, in the window: a little above the
  /// pointer, so that a finger does not hide it.
  Offset _liftedAt(_Drag drag) =>
      drag.pointer - drag.grab - Offset(0, drag.touch ? 10 : 4);

  /// The tile the lifted one is over: the one whose place holds the
  /// middle of the lifted tile as it is drawn. The eye follows the tile,
  /// not the finger under it, which may hold it by a corner. The places
  /// are those of the grid as it stood when the tile lifted, wherever
  /// the tiles are drawn meanwhile: a tile that has gone to the free
  /// place is still found at its own. And it stays the one until the
  /// middle is clearly out of its place ([RecipientList.holdMargin]
  /// beyond it: the rows of the list touch, so half the gap is nothing),
  /// so that a hand resting on an edge does not send it back and forth.
  String? _targetOf(_Drag drag) {
    final middle = _liftedAt(drag) + Offset(_tileW / 2, _cell / 2);
    final held = drag.target;
    final pane = _paneKey.currentContext?.findRenderObject();
    final wrap = _wrapKey.currentContext?.findRenderObject();
    if (held != null &&
        pane is RenderBox &&
        wrap is RenderBox &&
        pane.hasSize &&
        wrap.hasSize) {
      final index = _ids.indexOf(held);
      if (index >= 0 &&
          (pane.localToGlobal(Offset.zero) & pane.size).contains(middle) &&
          (_place(index) & Size(_tileW, _cell))
              .inflate(math.max(_gap / 2, RecipientList.holdMargin))
              .contains(wrap.globalToLocal(middle))) {
        return held;
      }
    }
    final under = _tileAt(middle);
    return under == drag.id ? null : under;
  }

  void _retarget() {
    final drag = _drag;
    if (drag == null) return;
    final target = _targetOf(drag);
    if (target == drag.target) return;
    final before = drag.target;
    setState(() => drag.target = target);
    _preview(drag, before, target);
  }

  /// The tile the lifted one came over goes to the place that is free,
  /// and the one it left goes home. Where the system asks for less
  /// motion nothing travels: the rim and the words say it.
  void _preview(_Drag drag, String? before, String? target) {
    if (before != null) _slideTo(before, Offset.zero);
    if (target == null || MediaQuery.disableAnimationsOf(context)) return;
    final from = drag.order.indexOf(target);
    final to = drag.order.indexOf(drag.id);
    if (from < 0 || to < 0) return;
    _slideTo(target, _place(to) - _place(from));
  }

  /// The tile [id] travels from where it is drawn now to [to], measured
  /// from its own place.
  void _slideTo(String id, Offset to) {
    var slide = _slides[id];
    if (slide == null) {
      if (to == Offset.zero) return;
      slide = _slides[id] = _Slide(
        AnimationController(vsync: this, duration: RecipientList.travel),
      );
      slide.clock.addListener(() => setState(() {}));
    }
    final from = slide.now;
    slide
      ..from = from
      ..to = to;
    if (from == to) {
      slide.clock.value = 1;
    } else {
      slide.clock.forward(from: 0);
    }
  }

  /// Every tile that is drawn apart from its place goes home.
  void _slidesHome() {
    for (final id in [..._slides.keys]) {
      _slideTo(id, Offset.zero);
    }
  }

  void _dragTo(Offset global) {
    final drag = _drag;
    if (drag == null) return;
    drag.pointer = global;
    _retarget();
    _lifted?.markNeedsBuild();
  }

  /// The lifted tile is let go of: over another tile, the two exchange
  /// their places; anywhere else nothing happens.
  void _drop() {
    final drag = _drag;
    if (drag == null) return;
    _retarget();
    final target = drag.target;
    final wrap = _wrapKey.currentContext?.findRenderObject();
    final held = wrap is RenderBox && wrap.hasSize
        ? wrap.globalToLocal(_liftedAt(drag))
        : null;
    _endDrag(keep: target);
    if (target == null) return;
    final done = _move(
      drag.id,
      target,
      shown: drag.order,
      group: drag.group,
      held: held,
    );
    // Not exchanged after all: the other tile goes home.
    if (!done) _slidesHome();
  }

  /// The lifted tile goes back to its place, and nothing is written.
  void _abandon() {
    if (_drag == null) return;
    _endDrag();
    if (mounted) _say(s.moveCancelled);
  }

  /// The lifted tile is gone from over the page. A tile that was shown
  /// at the free place goes home, but for [keep], which is let go over.
  void _endDrag({String? keep}) {
    for (final id in [..._slides.keys]) {
      if (id != keep) _slideTo(id, Offset.zero);
    }
    _edge?.cancel();
    _edge = null;
    _lifted?.remove();
    _lifted?.dispose();
    _lifted = null;
    _drag = null;
    if (!mounted) return;
    // The grid comes to rest at a whole row again.
    if (_scroll.hasClients) {
      final position = _scroll.position;
      if (position is ScrollPositionWithSingleContext) position.goBallistic(0);
    }
    setState(() {});
  }

  /// While a tile is held near the top or the foot of a grid that
  /// scrolls, the grid moves under it, faster the nearer the edge, and
  /// the tile under the pointer is looked up again.
  void _edgeTick(Timer _) {
    final drag = _drag;
    if (drag == null || !mounted) return;
    // Another page lies over Home.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return _abandon();
    final pane = _paneKey.currentContext?.findRenderObject();
    if (!_scroll.hasClients || pane is! RenderBox || !pane.hasSize) return;
    final box = pane.localToGlobal(Offset.zero) & pane.size;
    if (!box.contains(drag.pointer)) return;
    final band = RecipientList.edgeBandOf(_cell);
    final y = drag.pointer.dy;
    var by = 0.0;
    if (y < box.top + band) {
      by = -(1.5 + 5 * (box.top + band - y) / band);
    } else if (y > box.bottom - band) {
      by = 1.5 + 5 * (y - (box.bottom - band)) / band;
    }
    if (by == 0) return;
    final position = _scroll.position;
    final to = (position.pixels + by).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (to == position.pixels) return;
    _scroll.jumpTo(to);
    _retarget();
  }

  /// The lifted tile as it is drawn over the page: the tile itself, a
  /// little above the finger, tilted and larger unless the system asks
  /// for less motion. It takes no pointer and is nothing to a screen
  /// reader.
  Widget _liftedTile(BuildContext context, _Drag drag, CapturedThemes themes) {
    final tile = _tiles[drag.id];
    final overlay = context.findAncestorRenderObjectOfType<RenderBox>();
    if (tile == null) return const SizedBox.shrink();
    var at = _liftedAt(drag);
    if (overlay != null && overlay.hasSize) at = overlay.globalToLocal(at);
    final still = MediaQuery.disableAnimationsOf(context);
    final Widget copy = RecipientTile(
      choice: tile.choice,
      s: tile.s,
      words: tile.words,
      style: tile.style,
      width: tile.width,
      height: tile.height,
      onTap: null,
      lifted: true,
    );
    return Positioned(
      left: at.dx,
      top: at.dy,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: themes.wrap(
            still
                ? copy
                : Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.rotationZ(0.035)
                      ..scaleByDouble(1.05, 1.05, 1, 1),
                    child: copy,
                  ),
          ),
        ),
      ),
    );
  }

  /// [a] and [b] exchange their places. When that is saved, a screen
  /// reader is told once, the two tiles travel to their places (unless
  /// the system asks for less motion), and [a] is brought into view.
  ///
  /// A tile that was carried and let go of at [held] (among the tiles)
  /// settles from there, and [b], which was shown at its new place
  /// already, is not moved a second time. Whether they were exchanged.
  bool _move(
    String a,
    String b, {
    List<String>? shown,
    String? group,
    Offset? held,
  }) {
    final before = [...(shown ?? _ids)];
    final done = send.swapDevices(
      a,
      b,
      shown: before,
      group: group ?? send.orderGroup,
    );
    if (done) _moved(before, a, b, held: held);
    return done;
  }

  void _undo() {
    final notice = send.orderNotice;
    final before = [..._ids];
    if (notice != null && send.undoOrder()) _moved(before, notice.a, notice.b);
  }

  void _retry() {
    final notice = send.orderNotice;
    final before = [..._ids];
    if (notice != null && send.retryOrder()) _moved(before, notice.a, notice.b);
  }

  void _moved(List<String> before, String a, String b, {Offset? held}) {
    if (!mounted) return;
    final rows = send.recipients;
    final after = [for (final row in rows) row.device.id];
    final ia = after.indexOf(a);
    final ib = after.indexOf(b);
    if (ia < 0 || ib < 0) return;
    _say(
      s.swappedPlaces(
        rows[ia].device.name,
        ia + 1,
        rows[ib].device.name,
        ib + 1,
        after.length,
      ),
    );
    final wasA = before.indexOf(a);
    final wasB = before.indexOf(b);
    final still = MediaQuery.disableAnimationsOf(context);
    if (!still && held != null && wasB >= 0) {
      // Let go of: the carried tile comes down from where it was held.
      // The other is drawn where it is this moment, now measured from
      // its new place, and finishes its way if it was still on it.
      _travelFrom = {a: held - _place(ia)};
      _travel.forward(from: 0);
      final slide = _slides[b];
      if (slide != null) {
        final now = slide.now + _place(wasB) - _place(ib);
        slide
          ..from = now
          ..to = now;
        slide.clock.value = 1;
        _slideTo(b, Offset.zero);
      } else {
        _slidesHome();
      }
    } else if (!still && wasA >= 0 && wasB >= 0) {
      _slidesHome();
      _travelFrom = {
        a: _place(wasA) - _place(ia),
        b: _place(wasB) - _place(ib),
      };
      _travel.forward(from: 0);
    }
    SchedulerBinding.instance.addPostFrameCallback((_) => _reveal(a));
  }

  /// Brings the row of the tile [id] into what shows of the grid.
  void _reveal(String id) {
    final index = _ids.indexOf(id);
    if (!mounted || index < 0 || !_scroll.hasClients || _shownRows == 0) return;
    final row = index ~/ _cols;
    final position = _scroll.position;
    final first = (position.pixels / _rowStep).round();
    final double to;
    if (row < first) {
      to = row * _rowStep;
    } else if (row >= first + _shownRows) {
      to = (row - _shownRows + 1) * _rowStep;
    } else {
      return;
    }
    final target = to.clamp(position.minScrollExtent, position.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      _scroll.jumpTo(target);
    } else {
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  /// Alt and an arrow: the tile [id] and the one beside it in the grid
  /// as it stands, [dx] to the side or [dy] down, exchange their places.
  /// Nothing at the end of a row, and where a row has no tile there.
  void _nudge(String id, int dx, int dy) {
    if (_drag != null || _ids.length < 2) return;
    final index = _ids.indexOf(id);
    if (index < 0) return;
    final col = index % _cols + dx;
    if (col < 0 || col >= _cols) return;
    final other = index + dx + dy * _cols;
    if (other < 0 || other >= _ids.length) return;
    _move(id, _ids[other]);
  }

  /// A screen reader's actions: with the device before, or after.
  void _step(String id, int by) {
    final index = _ids.indexOf(id);
    final other = index + by;
    if (index < 0 || other < 0 || other >= _ids.length) return;
    _move(id, _ids[other]);
  }

  /// A screen reader's action: this tile is the first of two to
  /// exchange.
  void _partnerFor(String id) {
    send.beginReorder();
    if (!send.reordering) return;
    setState(() => _picked = id);
    _say(s.swapWhich(_nameOf(id)));
  }

  String _nameOf(String id) => _tiles[id]?.choice.device.name ?? '';

  /// A tap on the tile [id] while two are chosen by tapping: the first
  /// tap marks it, a tap on it again unmarks it, a tap on another
  /// exchanges the two and ends the choosing.
  void _tapToMove(String id) {
    final first = _picked;
    if (first == null) {
      setState(() => _picked = id);
      _say(s.swapWhich(_nameOf(id)));
    } else if (first == id) {
      setState(() => _picked = null);
      _say(s.chooseToMove);
    } else {
      final before = [..._ids];
      send.endReorder();
      _move(first, id, shown: before);
    }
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
      builder: (context, box) => _section(
        context,
        box.maxWidth - (widget.desktop ? RecipientList.lane : 0),
      ),
    ),
  );

  Widget _section(BuildContext context, double width) {
    final p = Palette.of(context);
    final desktop = widget.desktop;
    final window = _windowWidth(context);
    final compact = desktop && window < kDeskWide;
    var rows = send.recipients;
    final drag = _drag;
    if (drag != null) {
      // While a tile is lifted every tile keeps its place: who is there
      // changes in place, and a device that is new waits.
      final now = {for (final row in rows) row.device.id: row};
      if (now.containsKey(drag.id)) {
        rows = [for (final id in drag.order) ?now[id]];
      } else {
        // The lifted device is gone for good.
        SchedulerBinding.instance.addPostFrameCallback((_) => _abandon());
      }
    }
    final n = rows.length;
    final choosing = send.reordering && n > 1;
    if (_picked != null &&
        (!choosing || rows.every((row) => row.device.id != _picked))) {
      _picked = null;
    }
    final ticked = rows.where((row) => row.chosen).length;
    final eligible = rows.where((row) => row.selectable).length;
    final all = eligible > 0 && ticked >= eligible;
    final sending = send.running;
    final searching = _manual || (rows.isEmpty && send.searching);
    final panels = widget.panels;

    final title = sending ? s.nextSend : s.sendTo;
    final titleStyle = TextStyle(
      fontSize: desktop
          ? (compact ? 24.0 : 30.0)
          : (panels > 1 ? 26.0 : (window * 0.085).clamp(28.0, 34.0)),
      fontWeight: FontWeight.w700,
      letterSpacing: -0.9,
      height: 1.12,
      color: p.ink,
    );
    final countStyle = TextStyle(
      fontSize: 13,
      height: 1.25,
      fontWeight: FontWeight.w600,
      color: p.accent,
    );
    const allSize = 15.0;
    final heading = Semantics(
      header: true,
      child: Text(title, textScaler: headingScaler(context), style: titleStyle),
    );
    final count = ticked == 0
        ? null
        : Semantics(
            liveRegion: true,
            child: Container(
              key: const ValueKey('selected-count'),
              padding: const EdgeInsets.symmetric(
                horizontal: _countPad,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: p.tint,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Text(s.selectedCount(ticked), style: countStyle),
            ),
          );
    final allLink = n < 2
        ? null
        : HomeLink(
            key: const ValueKey('select-all'),
            label: all ? s.clearAll : s.selectAll,
            color: p.accent,
            fontSize: allSize,
            compact: compact,
            onPressed: all
                ? send.clearAll
                : (eligible > ticked ? send.selectAll : null),
          );
    final twoColumns = desktop && !compact;
    // Whether all of it has room in one line is settled by the most it
    // can ever say, ticked or not: a first tick would otherwise push the
    // tiles down under the finger that set it.
    final allStyle = HomeLink.styleOf(context, allSize, FontWeight.w600);
    final countMost = widestDigits(context, s.selectedCount(n), countStyle);
    final oneLine =
        textWidths(
              context,
              title,
              titleStyle,
              scaler: headingScaler(context),
            ).line +
            _headingGap +
            textWidths(context, countMost, countStyle).line +
            2 * _countPad +
            (n < 2
                ? 0
                : _headingGap +
                      math.max(
                        textWidths(context, s.selectAll, allStyle).line,
                        textWidths(context, s.clearAll, allStyle).line,
                      ) +
                      2 * HomeLink.padX) +
            1 <=
        width;
    Widget header = Row(
      children: [
        heading,
        if (count != null) ...[const SizedBox(width: _headingGap), count],
        const Spacer(),
        ?allLink,
      ],
    );
    if (!oneLine) header = heading;
    if (twoColumns) {
      header = ConstrainedBox(
        constraints: _columnHeading,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          heightFactor: 1,
          child: header,
        ),
      );
    }
    if (!oneLine && (count != null || allLink != null)) {
      // The count and the button share a line under the heading.
      header = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: compact ? 32 : 40),
            child: Wrap(
              alignment: count == null
                  ? WrapAlignment.end
                  : WrapAlignment.spaceBetween,
              runAlignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: _headingGap,
              children: [?count, ?allLink],
            ),
          ),
        ],
      );
    }
    final find = HomeLink(
      key: const ValueKey('search-again'),
      label: searching ? s.searchingShort : s.searchAgain,
      // A link as the others on the page; quiet only while it cannot be
      // pressed.
      color: searching ? p.muted : p.accent,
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
          : (twoColumns ? _columnGap : (panels > 1 ? 10 : 14)),
    );

    // Everything but the grid ends where its tiles do, beside the lane.
    Widget beside(Widget child) => desktop
        ? Padding(
            padding: const EdgeInsets.only(right: RecipientList.lane),
            child: child,
          )
        : child;

    if (n == 0) {
      // Nothing in it gives way: where it has no room, Home's page is
      // higher by what it is short.
      return FitColumn(
        children: [
          beside(HomeLink.slackOf(context, header)),
          headerGap,
          // While the first search runs, nothing is known yet: the card
          // would say what may not be so.
          if (!send.searching) beside(_empty(context, p)),
          const SizedBox(height: 4),
          beside(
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
                    onPressed: () =>
                        ConnectionPage.open(context, send.app, send),
                  ),
              ],
            ),
          ),
        ],
      );
    }

    var style = TileStyle.of(context, desktop: desktop, panels: panels);
    final now = send.now();
    final names = <String, int>{};
    for (final row in rows) {
      names[row.device.name] = (names[row.device.name] ?? 0) + 1;
    }
    final words = [
      for (final row in rows)
        TileWords(row, s, now: now, sameName: names[row.device.name]! > 1),
    ];
    // The rows touch: one under the other in their card.
    const gap = 0.0;
    const cols = 1;
    final tileW = width;
    // Where a word of a row would be cut in two at this text size, the
    // pictures make way for the words. The codes in a device's name have
    // no say ([nameWords]): a name can be one long code ("DESKTOP-…"),
    // and a code that has no room is cut.
    bool wordsWhole(TileStyle style) {
      const ink = Color(0xFF000000);
      final room = style.room(tileW);
      for (final tile in words) {
        final name = nameWords(tile.name);
        if (name.isNotEmpty &&
            !wordsFit(context, name, style.nameStyle(ink), room)) {
          return false;
        }
        final dot = tile.outdated ? 0.0 : style.dot + TileStyle.dotGap;
        if (!wordsFit(
          context,
          tile.presence,
          style.presenceStyle(ink),
          room - dot,
        )) {
          return false;
        }
        // When it was last there, and what tells it from another of its
        // name, stand after a point on the same line.
        final point = _pointWidth(context, style);
        for (final after in [tile.seen, if (tile.sameName) tile.tail]) {
          if (after != null &&
              !wordsFit(context, after, style.seenStyle(ink), room - point)) {
            return false;
          }
        }
      }
      return true;
    }

    if (!wordsWhole(style)) style = style.withoutPicture();
    // The design's height; larger text makes a row as high as its words
    // need, and every row as high as the highest.
    var cell = style.cell;
    for (final tile in words) {
      cell = math.max(cell, _tileNeed(context, tile, style, tileW));
    }
    cell = cell.ceilToDouble();
    // How many rows show at the most: four on a phone; on a computer as
    // many as there is room for, and in its small window three, two
    // under one panel and one under two.
    final mostRows = !desktop
        ? RecipientList.phoneRows
        : (!compact
              ? RecipientList.deskRows(
                  MediaQuery.sizeOf(context).height,
                  cell,
                  panels: panels,
                )
              : (panels == 0 ? 3 : (panels > 1 ? 1 : 2)));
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
    _ids = [for (final row in rows) row.device.id];
    _cols = cols;
    _tileW = tileW;
    _cell = cell;
    _gap = gap;

    final onWay = _travel.isAnimating
        ? 1 - Curves.easeOutCubic.transform(_travel.value)
        : 0.0;
    // How far the place the lifted tile would land at is from its own,
    // while it is over a tile that has gone there.
    Offset? landing;
    if (drag != null && !MediaQuery.disableAnimationsOf(context)) {
      final from = _ids.indexOf(drag.id);
      final to = drag.target == null ? -1 : _ids.indexOf(drag.target!);
      if (from >= 0 && to >= 0) landing = _place(to) - _place(from);
    }
    final built = [
      for (final (i, row) in rows.indexed)
        RecipientTile(
          choice: row,
          s: s,
          words: words[i],
          style: style,
          last: i == n - 1,
          width: tileW,
          height: cell,
          // An outdated device is not ticked; one ticked from before can
          // be unticked. While two are chosen to exchange, a tap chooses,
          // whatever the device is, and its tick stays.
          onTap: choosing
              ? () => _tapToMove(row.device.id)
              : (row.selectable ? () => send.toggle(row.device.id) : null),
          // One device alone has nothing to exchange places with.
          reorder: n < 2
              ? null
              : TileReorder(
                  position: s.positionOf(i + 1, n),
                  choosing: choosing,
                  faded: drag?.id == row.device.id,
                  target: drag != null && drag.target == row.device.id,
                  // Its place has gone to where it would land, while
                  // the tile that stands there is shown at this one.
                  slot: drag?.id == row.device.id ? landing : null,
                  picked: _picked == row.device.id,
                  quiet: drag != null,
                  shift:
                      (onWay == 0
                          ? Offset.zero
                          : (_travelFrom[row.device.id] ?? Offset.zero) *
                                onWay) +
                      (_slides[row.device.id]?.now ?? Offset.zero),
                  onLift: choosing
                      ? null
                      : (at, {required touch}) =>
                            _lift(row.device.id, at, touch: touch),
                  onDragTo: _dragTo,
                  onDrop: _drop,
                  onDragCancel: _abandon,
                  onNudge: (dx, dy) => _nudge(row.device.id, dx, dy),
                  onEarlier: i > 0 ? () => _step(row.device.id, -1) : null,
                  onLater: i < n - 1 ? () => _step(row.device.id, 1) : null,
                  onPartner: choosing ? null : () => _partnerFor(row.device.id),
                ),
        ),
    ];
    _tiles = {for (final tile in built) tile.choice.device.id: tile};
    // The tiles are gone through together, in their order: those below
    // what shows are not mixed with the links under the grid.
    final tiles = FocusTraversalGroup(
      child: Wrap(
        key: _wrapKey,
        spacing: gap,
        runSpacing: gap,
        children: built,
      ),
    );
    const pad = RecipientList.gridPad;
    double viewport(int rows) => rows * cell + (rows - 1) * gap + 2 * pad;
    // The card the rows lie in: as wide as they are, so that on a
    // computer the room of the scroll bar stays outside it. What scrolls
    // is cut at its rounded corners.
    final corners = BorderRadius.circular(RecipientList.cardRadius);
    Widget card(Widget child) => Align(
      alignment: AlignmentDirectional.topStart,
      heightFactor: 1,
      child: SizedBox(
        width: tileW,
        // A swipe down that starts on the devices is theirs alone.
        child: MetaData(
          metaData: const NoPull(),
          behavior: HitTestBehavior.translucent,
          child: DecoratedBox(
            key: const ValueKey('recipients-card'),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: corners,
              boxShadow: p.shade,
            ),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: corners,
                border: Border.all(color: p.line),
              ),
              child: ClipRRect(borderRadius: corners, child: child),
            ),
          ),
        ),
      ),
    );
    // The rows that show are settled when the grid is laid out, by the
    // room it is given then.
    final grid = LayoutBuilder(
      key: _paneKey,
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
              child: card(tiles),
            ),
          );
        }
        final scroller = card(
          SingleChildScrollView(
            controller: _scroll,
            physics: RowSnapPhysics(cell + gap),
            padding: const EdgeInsets.symmetric(vertical: pad),
            child: tiles,
          ),
        );
        return Semantics(
          container: true,
          explicitChildNodes: true,
          child: SizedBox(
            key: const ValueKey('recipients-grid'),
            // No higher than its place, when even one row has no room.
            height: math.min(viewport(shown), box.maxHeight),
            child: desktop
                ? OwnBar(controller: _scroll, builder: (_, _) => scroller)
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
                      // The quiet mark of where the list is, in the
                      // gutter beside it: a place of its own, never over
                      // the rows.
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
    final orderLine = _orderLine(p, rows, compact: compact);
    return FitColumn(
      flex: 2,
      minFlex: viewport(1),
      children: [
        beside(HomeLink.slackOf(context, header)),
        headerGap,
        grid,
        SizedBox(height: compact || panels > 0 ? 3 : 6),
        beside(
          HomeLink.slackOf(
            context,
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
          ),
        ),
        if (waits)
          beside(
            Padding(
              padding: const EdgeInsets.only(top: 1, left: 2, right: 2),
              child: Text(
                s.waitsForSelected,
                key: const ValueKey('wait-note'),
                style: TextStyle(
                  fontSize: compact && panels > 0 ? 12 : 13,
                  height: 1.35,
                  // It stands on Home's wash.
                  color: p.warningOnWash,
                ),
              ),
            ),
          ),
        if (orderLine != null) beside(orderLine),
        if (widget.under case final under?) beside(under),
      ],
    );
  }

  /// The line under the devices about their order, as the design's
  /// `.orderStatus`: before the first move a quiet hint, which is also
  /// the way to choose two devices by tapping; while a tile is lifted,
  /// where it would go; while two are chosen, which, and **Done**; after
  /// a move that it is saved on this device, and **Undo**; and that the
  /// order could not be saved, with **Retry** and **Dismiss**. Nothing
  /// with fewer than two devices, and nothing once an order is saved and
  /// nothing is going on.
  Widget? _orderLine(
    Palette p,
    List<DeviceChoice> rows, {
    required bool compact,
  }) {
    final drag = _drag;
    final notice = send.orderNotice;
    final least = compact ? 38.0 : 44.0;
    String name(String? id) =>
        rows.where((row) => row.device.id == id).firstOrNull?.device.name ?? '';
    Widget link(String key, String label, VoidCallback onPressed) => HomeLink(
      key: ValueKey(key),
      label: label,
      color: p.accent,
      fontSize: 15,
      compact: compact,
      onPressed: onPressed,
    );
    Widget box({
      required String text,
      Color? color,
      bool centre = false,
      bool live = false,
      List<Widget> actions = const [],
    }) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Container(
        key: const ValueKey('order-line'),
        width: double.infinity,
        constraints: BoxConstraints(minHeight: least),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Wrap(
          alignment: centre ? WrapAlignment.center : WrapAlignment.spaceBetween,
          runAlignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Semantics(
                liveRegion: live,
                child: Text(
                  text,
                  key: const ValueKey('order-text'),
                  textAlign: centre ? TextAlign.center : TextAlign.start,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.36,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                    color: color ?? p.muted,
                  ),
                ),
              ),
            ),
            if (actions.isNotEmpty) Wrap(spacing: 8, children: actions),
          ],
        ),
      ),
    );

    if (rows.length < 2) return null;
    if (drag != null) {
      final target = drag.target;
      return box(
        text: target == null ? s.dropOnAnother : s.swapWith(name(target)),
        color: p.accent,
        centre: true,
      );
    }
    if (send.reordering) {
      final picked = _picked;
      return box(
        text: picked == null ? s.chooseToMove : s.swapWhich(name(picked)),
        actions: [link('reorder-done', s.done, send.endReorder)],
      );
    }
    if (notice != null && !notice.saved) {
      return box(
        text: s.orderNotSaved,
        color: p.danger,
        live: true,
        actions: [
          link('order-retry', s.retry, _retry),
          link('order-dismiss', s.dismiss, send.dismissOrderNotice),
        ],
      );
    }
    if (notice != null) {
      return box(
        text: s.orderSaved(send.app.settings.name),
        actions: [link('order-undo', s.undo, _undo)],
      );
    }
    if (send.hasDeviceOrder) return null;
    // With large text on a phone the hint takes two lines, the room of a
    // device: the devices come first, and they can still be held.
    if (!widget.desktop && MediaQuery.textScalerOf(context).scale(1) >= 1.5) {
      return null;
    }
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: least),
        child: Center(
          child: HomeLink(
            key: const ValueKey('reorder-hint'),
            label: s.reorderHint(touch: !widget.desktop),
            color: p.muted,
            hover: p.accent,
            fontSize: 13.5,
            compact: compact,
            leading: SymbolIcon(Symbol.move, size: 16, color: p.muted),
            onPressed: send.beginReorder,
          ),
        ),
      ),
    );
  }

  /// What stands for no devices, as the design's `.noPeers`. On Home,
  /// where a device can be added: that none is added yet and how one is,
  /// with **Add another device** as the main button, and a line for a
  /// device that was added and is not seen. (A device knows every device
  /// it was added with, so a list without any means that none was; "No
  /// devices nearby" promised that one would come by itself.) Where
  /// nothing can be added, only that none is near.
  Widget _empty(BuildContext context, Palette p) {
    final add = widget.onAddDevice;
    return add == null ? _noneNear(context, p) : _noneYet(context, p, add);
  }

  Widget _noneYet(BuildContext context, Palette p, VoidCallback add) =>
      CustomPaint(
        foregroundPainter: _DashedBorder(color: p.line, radius: 19),
        child: Container(
          key: const ValueKey('no-devices'),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(19),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Where the words and the button leave it room.
              if (MediaQuery.sizeOf(context).height >=
                      (widget.desktop ? 600 : 700) &&
                  MediaQuery.textScalerOf(context).scale(1) < 1.3) ...[
                DevicesMeet(widget.send.app.settings.deviceType),
                const SizedBox(height: 10),
              ],
              SectionTitle(
                s.noDevicesYet,
                align: TextAlign.center,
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
                s.noDevicesYetHelp,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, height: 1.4, color: p.muted),
              ),
              const SizedBox(height: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: TxButton(
                  key: const ValueKey('add-device'),
                  label: s.addDevice,
                  symbol: Symbol.plus,
                  kind: AppButtonKind.primary,
                  onPressed: add,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                s.alreadyAddedHelp,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, height: 1.4, color: p.muted),
              ),
            ],
          ),
        ),
      );

  Widget _noneNear(BuildContext context, Palette p) => CustomPaint(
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
          SectionTitle(
            s.noDevices,
            align: TextAlign.center,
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
        ],
      ),
    ),
  );
}

/// The dashed line around the card that stands for no devices.
class _DashedBorder extends CustomPainter {
  const _DashedBorder({
    required this.color,
    required this.radius,
    this.width = 1,
    this.dash = 4,
    this.space = 3,
  });

  final Color color;
  final double radius;
  final double width;
  final double dash;
  final double space;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = width > 1 ? StrokeCap.round : StrokeCap.butt
      ..strokeWidth = width;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(width / 2),
          Radius.circular(radius),
        ),
      );
    for (final metric in path.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += dash + space) {
        canvas.drawPath(metric.extractPath(at, at + dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) =>
      old.color != color ||
      old.radius != radius ||
      old.width != width ||
      old.dash != dash ||
      old.space != space;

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

  /// The room at its sides.
  static const double padX = 4;

  /// How its words are drawn, to measure them.
  static TextStyle styleOf(
    BuildContext context,
    double fontSize,
    FontWeight weight,
  ) => (Theme.of(context).textTheme.labelLarge ?? const TextStyle()).copyWith(
    fontSize: fontSize,
    height: 1.25,
    fontWeight: weight,
    letterSpacing: -0.1,
  );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    // 40 high as it is drawn; under a finger it answers 4 further up and
    // down, where what holds it lets a touch through (`slackOf`).
    if (Device.phoneOf(context)) {
      return HitSlack(over: slack, child: _button(context, p));
    }
    return _button(context, p);
  }

  /// What a finger is given over and under a link, and over and under a
  /// line that holds one: with the link's 40, Android's 48.
  static const double slack = 4;

  /// [line], which holds links, so that on a phone a touch just over or
  /// under it reaches them.
  static Widget slackOf(BuildContext context, Widget line) =>
      Device.phoneOf(context) ? HitSlack(over: slack, child: line) : line;

  Widget _button(BuildContext context, Palette p) {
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
            EdgeInsets.symmetric(horizontal: padX, vertical: 4),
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
          textStyle: WidgetStatePropertyAll(styleOf(context, fontSize, weight)),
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
/// up when the pointer rests on it. Without [onTap] it is off.
///
/// With [reorder] it can exchange its place with another tile's: a
/// finger that rests on it lifts it, a mouse drags it, Alt and an arrow
/// move it, and a screen reader has actions for the same. Its tick is
/// never part of that. [lifted] is the copy that is drawn over the page
/// while it is dragged.
class RecipientTile extends StatefulWidget {
  RecipientTile({
    required this.choice,
    required this.s,
    required this.words,
    required this.style,
    required this.width,
    required this.height,
    required this.onTap,
    this.last = false,
    this.reorder,
    this.lifted = false,
  }) : super(
         key: lifted
             ? const ValueKey('lifted-tile')
             : ValueKey(choice.device.id),
       );

  /// How it takes part in giving the devices their order; `null` where
  /// there is nothing to exchange places with.
  final TileReorder? reorder;

  /// Whether it is the copy under the finger.
  final bool lifted;

  final DeviceChoice choice;
  final Strings s;

  /// What it says, and how large.
  final TileWords words;
  final TileStyle style;

  /// Whether it is the last row of the list: no line under it.
  final bool last;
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
  /// the soft ring a phone's has. A device that is not there has a
  /// [hollow] one, a ring: the two are told apart without their colours.
  Widget _dot(
    Color color,
    double side, {
    bool ring = false,
    bool hollow = false,
  }) => Container(
    key: const ValueKey('tile-dot'),
    width: side,
    height: side,
    decoration: BoxDecoration(
      color: hollow ? null : color,
      shape: BoxShape.circle,
      border: hollow
          ? Border.all(color: color, width: side < 8 ? 1.5 : 2)
          : null,
      boxShadow: ring
          ? [BoxShadow(color: color.withValues(alpha: 0.1), spreadRadius: 3)]
          : null,
    ),
  );

  /// Whether the device is known not to be there: its dot is a ring.
  bool get _away => !widget.choice.online && !widget.choice.outdated;

  /// What stands at the row's end, [side] wide: the tick of a chosen
  /// device, an empty ring where a tap would tick it, and nothing for a
  /// device that cannot be ticked.
  ///
  /// [on] is how far it is on, 0 to 1: the tick grows into its place.
  Widget _mark(Palette p, double side, double on) {
    if (widget.choice.chosen) {
      return Transform.scale(
        scale: 0.55 + 0.45 * on,
        child: Container(
          key: const ValueKey('tile-mark'),
          width: side,
          height: side,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.selection, shape: BoxShape.circle),
          child: SymbolIcon(Symbol.check, size: side * 0.72, color: p.onAccent),
        ),
      );
    }
    if (!widget.choice.selectable) return SizedBox.square(dimension: side);
    return Container(
      key: const ValueKey('tile-ring'),
      width: side,
      height: side,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Color.lerp(p.muted, p.surface, 0.35)!,
          width: 1.5,
        ),
      ),
    );
  }

  /// The row: the drawing, the name with what is known about the device
  /// under it, and the ring.
  Widget _row(Palette p, Color dotColor, Color presenceColor, double on) {
    final choice = widget.choice;
    final words = widget.words;
    final style = widget.style;
    final away = !choice.online || choice.outdated;
    Widget part(Widget text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$_sep ', style: style.seenStyle(p.muted)),
        Flexible(child: text),
      ],
    );
    final copy = Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          words.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: style.nameStyle(p.ink),
        ),
        SizedBox(height: style.gap),
        Wrap(
          spacing: _partGap,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!choice.outdated) ...[
                  _dot(dotColor, style.dot, hollow: _away),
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
              part(
                Text(
                  seen,
                  key: const ValueKey('tile-seen'),
                  style: style.seenStyle(p.muted),
                ),
              ),
            if (words.sameName)
              part(Text(words.tail, style: style.seenStyle(p.muted))),
          ],
        ),
      ],
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: style.padX,
            vertical: style.padY,
          ),
          child: Row(
            children: [
              if (style.picture > 0) ...[
                DeviceArt(choice.type, away: away, width: style.picture),
                SizedBox(width: style.pictureGap),
              ],
              Expanded(child: copy),
              const SizedBox(width: TileStyle.markGap),
              _mark(p, style.mark, on),
            ],
          ),
        ),
        // The thin line between two rows of the card.
        if (!widget.last && !widget.lifted)
          PositionedDirectional(
            start: 0,
            end: 0,
            bottom: 0,
            height: 1,
            child: ColoredBox(key: const ValueKey('tile-line'), color: p.line),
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
    final reorder = widget.reorder;
    // Where the lifted row would go: the rim in the accent, on any row.
    final target = reorder?.target ?? false;
    final picked = reorder?.picked ?? false;
    // A row lies in its card without a rim of its own: its tick and its
    // fill say that it is chosen. A rim is drawn for the keyboard, for
    // the row a lifted one is held over, and round the lifted one. The
    // first of two rows tapped to exchange has a dashed one.
    final Color? edge = picked
        ? null
        : (ring ? p.ink : (target || widget.lifted ? p.selection : null));
    final radius = widget.lifted ? style.radius : 0.0;
    final plain = _hover && !off
        ? Color.lerp(p.surface, p.tint, 0.55)!
        : p.surface;
    Widget tile(double on) => DecoratedBox(
      decoration: widget.lifted
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              boxShadow: [
                BoxShadow(
                  color: p.selection.withValues(alpha: 0.28),
                  offset: const Offset(0, 10),
                  blurRadius: 24,
                ),
              ],
            )
          : const BoxDecoration(),
      child: CustomPaint(
        key: const ValueKey('tile-surface'),
        painter: SoftPainter(
          fill: [for (final full in p.chosen) Color.lerp(plain, full, on)!],
          degrees: 40,
          radius: radius,
          border: edge,
          borderWidth: 2,
        ),
        foregroundPainter: picked
            ? _DashedBorder(
                color: p.selection,
                radius: style.radius,
                width: 2,
                dash: 7,
                space: 6,
              )
            : null,
        child: Material(
          type: MaterialType.transparency,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onHover: (over) => setState(() => _hover = over),
            onFocusChange: (focused) => setState(() => _focused = focused),
            child: ExcludeSemantics(
              child: _row(p, dotColor, presenceColor, on),
            ),
          ),
        ),
      ),
    );
    final body = SizedBox.expand(
      child: TooltipVisibility(
        // Nothing comes up over the tiles while one is carried.
        visible: !(reorder?.quiet ?? false) && !widget.lifted,
        child: Tooltip(
          message: [words.name, ?words.exact].join('\n'),
          excludeFromSemantics: true,
          waitDuration: const Duration(milliseconds: 600),
          // A finger that rests on the tile lifts it: the words come up
          // under a pointer only.
          triggerMode: TooltipTriggerMode.manual,
          child: MergeSemantics(
            child: Semantics(
              checked: chosen,
              enabled: off ? false : null,
              label: words.label,
              value: reorder?.position,
              customSemanticsActions: reorder == null
                  ? null
                  : {
                      CustomSemanticsAction(label: widget.s.moveEarlier):
                          ?reorder.onEarlier,
                      CustomSemanticsAction(label: widget.s.moveLater):
                          ?reorder.onLater,
                      CustomSemanticsAction(label: widget.s.reorderDevices):
                          ?reorder.onPartner,
                    },
              child: TweenAnimationBuilder<double>(
                // From how it stands: nothing moves when the list opens.
                tween: Tween(end: chosen ? 1 : 0),
                duration: tickMotion(context, on: chosen),
                curve: Curves.easeOutCubic,
                builder: (context, on, _) => tile(on),
              ),
            ),
          ),
        ),
      ),
    );
    // The tile's own box is its place in the grid, whatever is drawn in
    // it and wherever.
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: reorder == null ? body : _movable(body, reorder),
    );
  }

  /// [body] with what gives it another place: it is drawn on its way
  /// there, paler while it is carried, and takes the finger that rests
  /// on it, the mouse that drags it, and Alt with an arrow.
  Widget _movable(Widget body, TileReorder reorder) {
    final lift = reorder.onLift;
    final slot = reorder.slot;
    return Transform.translate(
      offset: reorder.shift,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Opacity(
            // The place a lifted tile left stays, paler; not while another
            // tile is shown there.
            opacity: slot != null ? 0 : (reorder.faded ? 0.38 : 1),
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: (node, event) => _moveKey(event, reorder),
              child: RawGestureDetector(
                excludeFromSemantics: true,
                // While two tiles are chosen by tapping nothing lifts: a
                // finger that rests and lets go has tapped.
                gestures: lift == null
                    ? const {}
                    : {
                        // A finger: the tile lifts once it has rested; a finger
                        // that moves before that scrolls.
                        LongPressGestureRecognizer:
                            GestureRecognizerFactoryWithHandlers<
                              LongPressGestureRecognizer
                            >(
                              () => LongPressGestureRecognizer(
                                duration: RecipientList.liftAfter,
                                supportedDevices: const {
                                  PointerDeviceKind.touch,
                                },
                              ),
                              (recognizer) {
                                recognizer.onLongPressStart = (details) {
                                  lift(details.globalPosition, touch: true);
                                };
                                recognizer.onLongPressMoveUpdate = (details) {
                                  reorder.onDragTo?.call(
                                    details.globalPosition,
                                  );
                                };
                                recognizer.onLongPressEnd = (_) {
                                  reorder.onDrop?.call();
                                };
                                recognizer.onLongPressCancel =
                                    reorder.onDragCancel;
                              },
                            ),
                        // A mouse or a pen: the tile lifts as soon as it is moved.
                        PanGestureRecognizer:
                            GestureRecognizerFactoryWithHandlers<
                              PanGestureRecognizer
                            >(
                              () => PanGestureRecognizer(
                                supportedDevices: const {
                                  PointerDeviceKind.mouse,
                                  PointerDeviceKind.stylus,
                                  PointerDeviceKind.invertedStylus,
                                },
                              ),
                              (recognizer) {
                                recognizer.onStart = (details) {
                                  lift(details.globalPosition, touch: false);
                                };
                                recognizer.onUpdate = (details) {
                                  reorder.onDragTo?.call(
                                    details.globalPosition,
                                  );
                                };
                                recognizer.onEnd = (_) {
                                  reorder.onDrop?.call();
                                };
                                recognizer.onCancel = reorder.onDragCancel;
                              },
                            ),
                      },
                child: body,
              ),
            ),
          ),
          // Where the lifted tile would land: a dashed rim a little
          // outside that place, so that it shows around the tile held
          // over it.
          if (slot != null)
            Positioned(
              left: slot.dx - kSlotRim,
              top: slot.dy - kSlotRim,
              width: widget.width + 2 * kSlotRim,
              height: widget.height + 2 * kSlotRim,
              child: IgnorePointer(
                child: CustomPaint(
                  key: const ValueKey('drop-slot'),
                  painter: _DashedBorder(
                    color: Palette.of(context).selection,
                    radius: widget.style.radius,
                    width: 2,
                    dash: 7,
                    space: 6,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Alt (Option on a Mac) and an arrow exchange the tile with the one
  /// beside it.
  KeyEventResult _moveKey(KeyEvent event, TileReorder reorder) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    if (!keys.isAltPressed ||
        keys.isControlPressed ||
        keys.isMetaPressed ||
        keys.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    final (dx, dy) = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => (-1, 0),
      LogicalKeyboardKey.arrowRight => (1, 0),
      LogicalKeyboardKey.arrowUp => (0, -1),
      LogicalKeyboardKey.arrowDown => (0, 1),
      _ => (0, 0),
    };
    if (dx == 0 && dy == 0) return KeyEventResult.ignored;
    if (event is KeyDownEvent) reorder.onNudge?.call(dx, dy);
    return KeyEventResult.handled;
  }
}

/// How a tile takes part in giving the devices their order: how it
/// looks while that goes on, and what its gestures, keys and a screen
/// reader's actions do. The list hands it to each tile.
class TileReorder {
  const TileReorder({
    required this.position,
    this.choosing = false,
    this.faded = false,
    this.target = false,
    this.slot,
    this.picked = false,
    this.quiet = false,
    this.shift = Offset.zero,
    this.onLift,
    this.onDragTo,
    this.onDrop,
    this.onDragCancel,
    this.onNudge,
    this.onEarlier,
    this.onLater,
    this.onPartner,
  });

  /// Where the tile stands, for a screen reader: "2 of 6".
  final String position;

  /// Two tiles are being chosen by tapping: a tap chooses.
  final bool choosing;

  /// It is the tile that is lifted: its place stays, paler.
  final bool faded;

  /// The lifted tile is over it.
  final bool target;

  /// It is the tile that is lifted, and it is over another: how far
  /// from its own place the place it would land at is. That place is
  /// marked with a dashed rim, and its own pale copy is not drawn: the
  /// other tile is shown there.
  final Offset? slot;

  /// It is the first of two tiles tapped to exchange.
  final bool picked;

  /// A tile is being carried: no words come up over the tiles.
  final bool quiet;

  /// How far from its place it is drawn, on its way there after a move.
  final Offset shift;

  /// The tile lifts under the pointer at this point of the window;
  /// `null` while lifting is off.
  final void Function(Offset global, {required bool touch})? onLift;
  final void Function(Offset global)? onDragTo;
  final VoidCallback? onDrop;
  final VoidCallback? onDragCancel;

  /// Alt and an arrow: to the side by the first, down by the second.
  final void Function(int dx, int dy)? onNudge;

  /// A screen reader's actions: exchange with the device before, with
  /// the one after, and choose the device to exchange with.
  final VoidCallback? onEarlier;
  final VoidCallback? onLater;
  final VoidCallback? onPartner;
}

/// The line of a heading, and what is under it, where a computer's window
/// has two columns: the same in both, whatever stands beside the heading,
/// so that the headings stand on one line, and the devices and the cards
/// under them too.
const BoxConstraints _columnHeading = BoxConstraints(minHeight: 44);
const double _columnGap = 10;

/// The room between the heading of the devices, the count of the ticked
/// ones and the button that ticks them all; and the sides of the count.
const double _headingGap = 10;
const double _countPad = 10;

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
///
/// **Recent files** ([recent], where the app can see for itself what
/// came last) is a wide, low card over them: what is sent most is
/// something recent, and the others keep their places. The four are a
/// little lower then, so that the devices keep their room. In a
/// computer's small window it is the first of the row, by its short
/// name.
class SendActions extends StatelessWidget {
  const SendActions({
    super.key,
    required this.s,
    this.onFile,
    this.onFolder,
    this.onMedia,
    this.onText,
    this.onRecent,
    this.onLink,
    this.text = true,
    this.folder = false,
    this.media = false,
    this.recent = false,
    this.desktop = false,
    this.heading = true,
    this.panels = 0,
    this.off,
  });

  /// Why the cards are off, in one line ([cardsOff]): over them, or in a
  /// computer's wide window under them, so that no card moves when a
  /// device is ticked. `null` while they are on.
  final String? off;

  /// The line that says why the cards are off, or `null`: while a send
  /// runs, and with nobody ticked. Where there is no device at all, or
  /// none that can be ticked, the list says what to do.
  static String? cardsOff(SendController send, Strings s) => send.running
      ? s.cardsBusy
      : send.sendable.isNotEmpty || !send.recipients.any((r) => r.selectable)
      ? null
      : s.cardsChoose;

  static const TextStyle _offStyle = TextStyle(fontSize: 13.5, height: 1.35);

  /// How high the line [off] is over the cards, where it has one line:
  /// Home takes as much from the air above **What to send**, so that the
  /// devices keep their rows.
  static double offRoom(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(_offStyle.fontSize!) *
      _offStyle.height!;

  /// Opens **Share by link**, which needs no ticked device: so it is not
  /// one of the cards, and stays on while they are off. Beside the
  /// heading, or, with no heading, over the cards. Without it there is no
  /// such button. How it works is said on the page it opens, by the "i"
  /// of that page's bar (on Home until 2026-12-25).
  final VoidCallback? onLink;

  /// How many panels Home has above: with them the cards are lower.
  final int panels;

  final Strings s;
  final VoidCallback? onFile;
  final VoidCallback? onFolder;
  final VoidCallback? onMedia;
  final VoidCallback? onText;
  final VoidCallback? onRecent;

  /// Whether there is a card **Text**, one **Folder**, one **Media**, and
  /// one **Recent files**.
  final bool text;
  final bool folder;
  final bool media;
  final bool recent;
  final bool desktop;

  /// Whether **What to send** stands above the cards; a computer's small
  /// window has the cards alone.
  final bool heading;

  /// The widest the cards are together, as the design's `.twins`; in a
  /// computer's small window a card is at most [_sideCompact] wide. A
  /// computer's row of four may be [_widestFour].
  static const double _widest = 438;
  static const double _widestFour = 584;

  /// From this width on a phone's layout is a tablet's: the four cards
  /// stand in one row over the whole of it.
  static const double _tablet = 560;
  static const double _sideCompact = 112;

  static double _gap(BuildContext context, bool desktop) {
    if (!desktop) return 12;
    final window = _windowWidth(context);
    return window >= kDeskBroad ? 14 : (window >= kDeskWide ? 12 : 8);
  }

  static TextStyle _labelStyle(BuildContext context, bool desktop) {
    final window = _windowWidth(context);
    return TextStyle(
      // A computer's cards stand four in a row: only its broadest
      // window has room for larger words.
      fontSize: desktop ? (window >= kDeskBroad ? 20 : 15) : 17,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.38,
      height: 1.2,
    );
  }

  static Widget _why(Palette p, String off, {bool centre = false}) => Text(
    off,
    key: const ValueKey('cards-off'),
    textAlign: centre ? TextAlign.center : TextAlign.start,
    style: _offStyle.copyWith(color: p.muted),
  );

  /// How many of the cards named [labels] stand in a row [width] wide:
  /// as many as the layout wants, or fewer where a word of one would not
  /// fit in its share.
  static int columns(
    BuildContext context,
    List<String> labels,
    double width, {
    bool desktop = false,
    bool oneRow = false,
  }) {
    final style = _labelStyle(context, desktop);
    final gap = _gap(context, desktop);
    final window = _windowWidth(context);
    final pad = desktop && window < kDeskBroad ? _cardPadSmall : _cardPadX;
    bool fits(int cols) {
      final room = (width - (cols - 1) * gap) / cols - 2 * pad;
      return labels.every((label) => wordsFit(context, label, style, room));
    }

    // A phone's four stand two by two; a computer and a tablet
    // ([oneRow]) have them in a row.
    var cols = labels.length == 4 && !desktop && !oneRow ? 2 : labels.length;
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
    // On a computer it is a card like the others, the first of their
    // row, by its short name; on a phone it lies wide over them.
    final wide = recent && !desktop;
    final kinds = [
      if (recent && desktop)
        ('action-recent', ActionKind.recent, s.recentShort, onRecent),
      ('action-file', ActionKind.files, s.sendFiles, onFile),
      if (text) ('action-text', ActionKind.text, s.sendTextButton, onText),
      if (media) ('action-media', ActionKind.media, s.sendMedia, onMedia),
      if (folder) ('action-folder', ActionKind.folders, s.sendFolder, onFolder),
    ];
    final broad = desktop && window >= kDeskBroad;
    final cards = LayoutBuilder(
      builder: (context, box) {
        final gap = _gap(context, desktop);
        final n = kinds.length;
        final labels = [for (final kind in kinds) kind.$3];
        // A tablet's column is wide enough for one row, as wide as the
        // devices over it.
        final tablet = !desktop && n == 4 && box.maxWidth >= _tablet;
        var width = math.min(
          box.maxWidth,
          tablet
              ? double.infinity
              : (desktop && !compact && n == 4 ? _widestFour : _widest),
        );
        var cols = columns(
          context,
          labels,
          width,
          desktop: desktop,
          oneRow: tablet,
        );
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
        } else if (wide) {
          // A phone's two rows under the card of recent files: as high
          // as the design has them under two panels, so that the five
          // take little more room than the four did.
          height = panels > 1 ? 78 : (panels == 1 ? 83 : 88);
          art = panels > 1 ? 34 : (panels == 1 ? 38 : 42);
          artGap = 4;
        } else {
          // A phone's two rows: lower under Home's panels.
          height = panels > 1 ? 88 : (panels == 1 ? 103 : (narrow ? 96 : 112));
          art = panels > 1 ? 42 : (panels == 1 ? 47 : (narrow ? 46 : 54));
          if (panels > 0) artGap = 4;
        }
        final radius = compact || cols == 1 || panels > 1
            ? Tide.actionRadiusCompact
            : (broad ? Tide.actionRadiusBroad : Tide.actionRadius);
        // A finger needs 48.
        final double low = desktop
            ? (broad ? 72 : 62)
            : (panels > 1 ? 48 : (panels == 1 ? 52 : 54));
        Widget card((String, ActionKind, String, VoidCallback?) kind) =>
            _ActionCard(
              key: ValueKey(kind.$1),
              picture: kind.$2,
              label: kind.$3,
              onTap: kind.$4,
              height: height,
              art: art,
              gap: artGap,
              pad: desktop && !broad ? _cardPadSmall : _cardPadX,
              radius: radius,
              style: _labelStyle(context, desktop),
              // The short name of a small window is said whole.
              said: kind.$2 == ActionKind.recent ? s.recentTitle : null,
            );
        final grid = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide) ...[
              _ActionCard(
                key: const ValueKey('action-recent'),
                picture: ActionKind.recent,
                label: s.recentTitle,
                onTap: onRecent,
                height: low,
                art: (low * 0.66).roundToDouble(),
                gap: broad ? 14 : 11,
                radius: math.min(radius, low / 2 - 6),
                style: _labelStyle(context, desktop),
                beside: true,
              ),
              SizedBox(height: gap),
            ],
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
    final twoColumns = desktop && !compact;
    final link = onLink == null
        ? null
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: PrefsLink(
                  key: const ValueKey('action-link'),
                  // Beside the heading it says what that leaves open;
                  // alone it needs its whole name.
                  label: heading ? s.linkButton : s.linkTitle,
                  semanticLabel: s.linkTitle,
                  symbol: Symbol.link,
                  onPressed: onLink,
                ),
              ),
            ],
          );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (heading && link == null && !twoColumns) ...[
          title,
          const SizedBox(height: 17),
        ] else if (heading) ...[
          // The button is as high as a finger needs, and higher than the
          // heading: less air under both. Where the two do not fit one
          // line it stands under the heading.
          LayoutBuilder(
            builder: (context, box) => ConstrainedBox(
              constraints: _columnHeading.copyWith(
                minWidth: math.min(box.maxWidth, _widest),
                maxWidth: math.min(box.maxWidth, _widest),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                runAlignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [title, ?link],
              ),
            ),
          ),
          SizedBox(height: twoColumns ? _columnGap : (off == null ? 8 : 0)),
        ] else if (link != null) ...[
          Center(child: link),
          const SizedBox(height: 4),
        ],
        if (off case final off? when !twoColumns)
          Padding(
            padding: EdgeInsets.only(bottom: heading ? 8 : 4),
            child: _why(p, off, centre: compact),
          ),
        cards,
        if (off case final off? when twoColumns)
          Padding(
            padding: const EdgeInsets.only(top: 12, left: 2),
            child: _why(p, off),
          ),
      ],
    );
  }
}

/// The room at the sides of a card; less in a computer's small window,
/// where four stand in a row.
const double _cardPadX = 10;
const double _cardPadSmall = 6;

/// The sign that files can be dragged here: a tray with an arrow into
/// it and what to do, in a frame of dashes, as drop places look
/// everywhere. It fills the room it is given: the sign above the words
/// where that is high enough, beside them where it is low. Only to look
/// at: the whole window takes the files.
class DropInvite extends StatelessWidget {
  const DropInvite(this.text, {super.key});

  final String text;

  /// From this height on the sign stands above the words.
  static const double tall = 104;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        TextStyle style(bool high) => TextStyle(
          fontSize: high ? 15 : 13.5,
          height: 1.25,
          fontWeight: FontWeight.w600,
          color: p.muted,
        );
        final width = math.max(0.0, box.maxWidth - 2 * 14);
        // The sign (30) and 10 stand above the words, 6 above and under
        // it all: with large text that may need more than [tall].
        final high =
            box.maxHeight >= tall &&
            textHeight(context, text, style(true), width) + 30 + 10 + 2 * 6 <=
                box.maxHeight;
        final sign = SymbolIcon(
          Symbol.download,
          size: high ? 30 : 17,
          color: p.accent,
        );
        final words = Text(
          text,
          textAlign: TextAlign.center,
          style: style(high),
        );
        return CustomPaint(
          key: const ValueKey('drop-invite'),
          painter: _Dashes(p.accent.withValues(alpha: 0.55)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Center(
              // Whole, only smaller, where even beside the sign the
              // words are higher than the place.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: width),
                  child: high
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [sign, const SizedBox(height: 10), words],
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            sign,
                            const SizedBox(width: 8),
                            Flexible(child: words),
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

/// A rounded frame of dashes.
class _Dashes extends CustomPainter {
  const _Dashes(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.7),
          const Radius.circular(16),
        ),
      );
    for (final metric in path.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 9) {
        canvas.drawPath(
          metric.extractPath(at, math.min(at + 5, metric.length)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.color != color;
}

/// How long a tick, the ground of its row and the cards that it turns on
/// take to come ([on]) or go; no time where the system asks for less
/// motion.
Duration tickMotion(BuildContext context, {required bool on}) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: on ? 180 : 120);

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
    this.pad = _cardPadX,
    this.beside = false,
    this.said,
  });

  final ActionKind picture;
  final String label;
  final VoidCallback? onTap;

  /// What a screen reader says where that is more than [label].
  final String? said;

  /// The picture stands before the words and not over them: a wide, low
  /// card.
  final bool beside;

  /// The room at its sides.
  final double pad;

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
    final words = Text(
      widget.label,
      textAlign: TextAlign.center,
      style: widget.style.copyWith(color: p.actionLabel),
    );
    final card = CustomPaint(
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
              padding: EdgeInsets.symmetric(
                horizontal: widget.pad,
                vertical: widget.beside ? 6 : 10,
              ),
              // The words wrap with no limit; the card grows to hold
              // them.
              child: widget.beside
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        ActionArt(widget.picture, size: widget.art),
                        SizedBox(width: widget.gap),
                        Flexible(child: words),
                      ],
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: ActionArt(widget.picture, size: widget.art),
                        ),
                        SizedBox(height: widget.gap),
                        words,
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
    // It takes a tap from the first moment; only its colour comes up.
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: widget.said ?? widget.label,
      child: AnimatedOpacity(
        opacity: onTap == null ? 0.67 : 1,
        duration: tickMotion(context, on: onTap != null),
        curve: Curves.easeOutCubic,
        child: onTap == null
            ? ColorFiltered(colorFilter: _paler, child: card)
            : card,
      ),
    );
  }
}
