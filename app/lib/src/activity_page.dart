import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'activity.dart';
import 'activity_detail.dart';
import 'activity_parts.dart';
import 'controller.dart';
import 'design.dart';
import 'home_panels.dart';
import 'l10n.dart';
import 'parts.dart';
import 'prefs_parts.dart';
import 'send_controller.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'sync_parts.dart';
import 'tide_page.dart';
import 'widgets.dart';

// Activity: the history of what this device sent and received, as a
// page. It opens from the clock on Send, over Home, which stays as it is
// under it. What it is made of is in `activity_parts.dart`, one record
// read in full in `activity_detail.dart`; the records themselves and
// what can be asked of them, in `activity.dart`.

/// From this much room a computer's window shows the list and what is
/// read side by side (the guide's 690).
const double kActivitySplit = 690;

/// How much of a wide window the list takes, and its least width.
const double kActivityListShare = 0.41;
const double kActivityListLeast = 320;

/// How many transfers are read at a time.
const int kActivityPageSize = 50;

/// The three ways the list is narrowed by direction.
enum _Way { all, sent, received }

/// The history: the way back to Send, a search, **All / Sent /
/// Received**, the filter, and under them, scrolling by themselves, the
/// days with one card for each transfer. A transfer of several files
/// opens and closes where it stands; a file, a text and a transfer of
/// one file open their record: a page on a phone and in a narrow window,
/// the pane beside the list in a wide one.
///
/// The list is read in pages as it is scrolled. What is written while
/// older rows are read waits until the list is back at its top: nothing
/// on the screen moves. A clearing shows at once.
class ActivityScreen extends StatefulWidget {
  const ActivityScreen({
    super.key,
    required this.app,
    required this.send,
    this.home = '',
  });

  final AppController app;

  /// What runs or waits stands above the results, as on Home.
  final SendController send;

  /// On a computer, the user's home folder: folders are shown without it.
  final String home;

  /// Opens the history over what is on the screen.
  static Future<void> open(
    BuildContext context,
    AppController app,
    SendController send, {
    String home = '',
  }) => showPage<void>(
    context,
    builder: (_) => ActivityScreen(app: app, send: send, home: home),
  );

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen>
    with WidgetsBindingObserver {
  AppController get app => widget.app;

  Activity? _activity;
  final _search = TextEditingController();
  final _scroll = ScrollController();

  ActivityDirection? _direction;
  String? _peer;
  String? _peerName;
  var _category = ActivityCategory.all;

  /// The transfers read so far, the newest first, and where the next
  /// page begins.
  var _ops = <ActivityOp>[];
  ActivityCursor? _next;

  /// How many transfers each day has, over all records.
  var _days = <DateTime, int>{};

  /// The history could not be read; there is no record at all.
  bool _unread = false;
  bool _none = true;

  /// Something was written while older rows were read: it is shown when
  /// the list is back at its top.
  bool _stale = false;

  /// The groups the user has open, while nothing narrows the list by
  /// name, device or kind; and, apart, those closed while something
  /// does: there every match starts open, and leaving the filter brings
  /// the first set back.
  final _open = <int>{};
  final _closed = <int>{};
  bool _seeded = false;

  /// The files and outcomes of the groups that were opened, as read.
  final _files = <int, List<ActivityFile>>{};
  final _outcomes = <int, Map<String, List<ActivityFileOutcome>>>{};

  /// In a wide window, what is read beside the list: the record that
  /// was chosen, and over it what was opened from it.
  final _pane = <ActivityTarget>[];
  bool _wide = false;

  Timer? _midnight;

  ActivityFilter get _filter => ActivityFilter(
    direction: _direction,
    peer: _peer,
    category: _category,
    query: _search.text,
  );

  /// Narrowed by more than the direction: matches open by themselves.
  bool get _narrowed =>
      _peer != null ||
      _category != ActivityCategory.all ||
      _filter.needle.isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _activity = app.activity?..addListener(_changed);
    _scroll.addListener(_scrolled);
    _read(fresh: true);
    _atMidnight();
  }

  @override
  void didUpdateWidget(ActivityScreen old) {
    super.didUpdateWidget(old);
    if (app.activity != _activity) {
      _activity?.removeListener(_changed);
      _activity = app.activity?..addListener(_changed);
      _read(fresh: true);
    }
  }

  @override
  void dispose() {
    _midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _activity?.removeListener(_changed);
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The app is back: a day may have passed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) setState(_count);
  }

  /// At midnight today becomes yesterday.
  void _atMidnight() {
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(next.difference(now) + const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(_count);
      _atMidnight();
    });
  }

  void _count() {
    final days = _activity?.days(_filter) ?? const <ActivityDay>[];
    _days = {for (final day in days) day.date: day.transfers};
  }

  /// Reads the list from its top: as many transfers as were shown, or,
  /// [fresh], the first page.
  void _read({bool fresh = false}) {
    final activity = _activity;
    final page = activity == null || !activity.available
        ? null
        : activity.page(
            filter: _filter,
            limit: fresh
                ? kActivityPageSize
                : math.max(kActivityPageSize, _ops.length),
          );
    _files.clear();
    _outcomes.clear();
    _stale = false;
    if (activity == null || page == null) {
      _unread = true;
      _ops = [];
      _next = null;
      _days = {};
      return;
    }
    _unread = false;
    _ops = [...page.ops];
    _next = page.next;
    _count();
    _none = activity.isEmpty;
    if (_none) {
      // A cleared history starts again.
      _open.clear();
      _closed.clear();
      _pane.clear();
      _seeded = false;
    } else if (!_seeded && _ops.isNotEmpty) {
      // The first group of the newest day starts open.
      _seeded = true;
      if (_ops.first.fileCount > 1) _open.add(_ops.first.id);
    }
  }

  void _more() {
    final next = _next;
    if (next == null) return;
    final page = _activity?.page(
      filter: _filter,
      after: next,
      limit: kActivityPageSize,
    );
    if (page == null) return;
    setState(() {
      _ops.addAll(page.ops);
      _next = page.next;
    });
  }

  bool get _atTop => !_scroll.hasClients || _scroll.position.pixels <= 0;

  void _scrolled() {
    // A list that got shorter is put right while the frame is laid out:
    // nothing can be changed then.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) _scrolled();
      });
      return;
    }
    if (_stale && _atTop) {
      setState(_read);
    } else if (_next != null && _scroll.position.extentAfter < 600) {
      _more();
    }
  }

  /// The history changed: a record was written, it was cleared, or the
  /// circle is another one. While older rows are read, what is on the
  /// screen stays; a clearing shows at once.
  void _changed() {
    if (!mounted) return;
    if (_atTop || _ops.isEmpty || (_activity?.isEmpty ?? true)) {
      setState(_read);
    } else {
      setState(() => _stale = true);
    }
  }

  /// What the list is narrowed to changed: it is read again from its
  /// top, and every match starts open.
  void _narrow(VoidCallback change) {
    setState(() {
      change();
      _closed.clear();
      _read(fresh: true);
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _clearFilters() => _narrow(() {
    _search.clear();
    _direction = null;
    _peer = null;
    _peerName = null;
    _category = ActivityCategory.all;
  });

  /// Whether its files can be listed under it: anything but a text.
  static bool _holdsFiles(ActivityOp op) =>
      op.kind != ActivityKind.text && op.fileCount >= 1;

  /// A search opens every group with a match by itself; a transfer of
  /// one file says its file in its own words, and opens when asked.
  bool _opensBySearch(ActivityOp op) => _narrowed && op.fileCount > 1;

  bool _isOpen(ActivityOp op) =>
      _opensBySearch(op) ? !_closed.contains(op.id) : _open.contains(op.id);

  void _setOpen(ActivityOp op, bool open) {
    if (_opensBySearch(op)) {
      open ? _closed.remove(op.id) : _closed.add(op.id);
    } else {
      open ? _open.add(op.id) : _open.remove(op.id);
    }
  }

  List<ActivityFile> _filesOf(ActivityOp op) => _files[op.id] ??=
      _activity?.files(op.id, filter: _filter.isEmpty ? null : _filter) ??
      const [];

  Map<String, List<ActivityFileOutcome>> _outcomesOf(ActivityOp op) =>
      _outcomes[op.id] ??= () {
        final byItem = <String, List<ActivityFileOutcome>>{};
        for (final outcome
            in _activity?.outcomes(op.id) ?? const <ActivityFileOutcome>[]) {
          byItem.putIfAbsent(outcome.item, () => []).add(outcome);
        }
        return byItem;
      }();

  /// What a transfer of one file, or a text, opens.
  ActivityTarget _single(ActivityOp op) {
    final files = op.kind == ActivityKind.text
        ? const <ActivityFile>[]
        : (_activity?.files(op.id) ?? const <ActivityFile>[]);
    return ActivityTarget(op.id, item: files.isEmpty ? null : files.first.item);
  }

  /// Room under the header of a group that was opened, for its first
  /// two files.
  static const double _peek = 112;

  /// After the next frame: when the header at [card] stands so low that
  /// the files under it are out of sight, the list moves up until the
  /// first of them show. Never down, and never past its end.
  void _bringIn(BuildContext card) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !card.mounted || !_scroll.hasClients) return;
      final box = card.findRenderObject();
      if (box is! RenderBox || !box.attached) return;
      final position = _scroll.position;
      final viewport = RenderAbstractViewport.maybeOf(box);
      if (viewport == null) return;
      final wanted = math.min(
        viewport.getOffsetToReveal(box, 1).offset + _peek,
        position.maxScrollExtent,
      );
      if (wanted <= position.pixels) return;
      unawaited(
        position.animateTo(
          wanted,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  /// A tap on a transfer's header opens what is written of it: the
  /// record of its one file or of its text, the transfer's own page for
  /// several files.
  void _tap(ActivityOp op) => _show(
    op.fileCount <= 1 ? _single(op) : ActivityTarget(op.id, transfer: true),
  );

  /// A tap on a transfer's arrow: its files are listed under it, in the
  /// list, or put away again.
  void _toggle(ActivityOp op, BuildContext card) {
    final open = !_isOpen(op);
    if (open) _bringIn(card);
    setState(() {
      _setOpen(op, open);
      // Beside the list, an opened group shows its first match.
      if (open && _wide) {
        final files = _filesOf(op);
        if (files.isNotEmpty) {
          _pane
            ..clear()
            ..add(ActivityTarget(op.id, item: files.first.item));
        }
      }
    });
  }

  void _show(ActivityTarget target) {
    final activity = _activity;
    if (activity == null) return;
    if (_wide) {
      setState(
        () => _pane
          ..clear()
          ..add(target),
      );
      return;
    }
    ActivityRecordPage.open(
      context,
      app,
      widget.send,
      activity,
      target,
      home: widget.home,
    );
  }

  /// What the pane shows: what was chosen, while the list still has it;
  /// else the first match; nothing when there is none.
  List<ActivityTarget> _shown() {
    if (_pane.isNotEmpty) {
      final root = _pane.first;
      final op = _ops.where((op) => op.id == root.op).firstOrNull;
      final item = root.item;
      if (op != null &&
          (item == null ||
              op.fileCount <= 1 ||
              _filesOf(op).any((file) => file.item == item))) {
        return _pane;
      }
    }
    if (_ops.isEmpty) return const [];
    final op = _ops.first;
    if (op.fileCount <= 1) return [_single(op)];
    final files = _filesOf(op);
    return [
      files.isEmpty
          ? ActivityTarget(op.id, transfer: true)
          : ActivityTarget(op.id, item: files.first.item),
    ];
  }

  void _leave() => Navigator.of(context).maybePop();

  /// Escape: a search that holds something is emptied first; then what
  /// was opened in the pane closes; then the page is left.
  void _escape() {
    if (_search.text.isNotEmpty) return _narrow(_search.clear);
    if (_wide && _pane.length > 1) return setState(_pane.removeLast);
    _leave();
  }

  Future<void> _chooseFilter() async {
    final activity = _activity;
    if (activity == null) return;
    final chosen = await showPage<(ActivityPeer?, ActivityCategory)>(
      context,
      builder: (_) => ActivityFilterPage(
        app: app,
        peers: activity.peers(),
        peer: _peer,
        category: _category,
      ),
    );
    // Back gives the choices up.
    if (chosen == null || !mounted) return;
    _narrow(() {
      _peer = chosen.$1?.id;
      _peerName = chosen.$1?.name;
      _category = chosen.$2;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      app,
      widget.send,
      ?AutoSyncScope.maybeOf(context)?.changes,
    ]),
    builder: (context, _) {
      final p = Palette.of(context);
      final s = app.strings;
      final phone = Device.phoneOf(context);
      return CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _escape},
        child: Focus(
          autofocus: true,
          skipTraversal: true,
          child: Scaffold(
            backgroundColor: p.paper,
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, box) {
                  // Larger letters need more room before two panes fit.
                  final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
                  _wide =
                      !phone &&
                      box.maxWidth >= kActivitySplit * math.max(1, scale);
                  final list = _list(context, s);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _bar(context, s, phone: phone),
                      Expanded(
                        child: !_wide
                            ? Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: kPageWidth,
                                  ),
                                  child: list,
                                ),
                              )
                            : Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  SizedBox(
                                    width: math.max(
                                      kActivityListLeast,
                                      box.maxWidth * kActivityListShare,
                                    ),
                                    child: list,
                                  ),
                                  VerticalDivider(
                                    width: 1,
                                    thickness: 1,
                                    color: p.line,
                                  ),
                                  Expanded(child: _paneOf(context, s)),
                                ],
                              ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );
    },
  );

  /// The bar: the way back to Send and the page's name. A wide window
  /// has the word "Send" on the button; everywhere it is called "Back
  /// to Send".
  Widget _bar(BuildContext context, Strings s, {required bool phone}) {
    final p = Palette.of(context);
    if (phone) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kPageWidth),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: kTidePagePad),
            child: Masthead(
              title: s.activity,
              backLabel: s.backToSend,
              onBack: _leave,
            ),
          ),
        ),
      );
    }
    final back = BarButton(
      key: const ValueKey('activity-back'),
      symbol: Symbol.arrowLeft,
      label: _wide ? s.activityBackWord : s.backToSend,
      showLabel: _wide,
      edge: BarEdge.start,
      onPressed: _leave,
    );
    return SizedBox(
      height: 53,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.bar,
          border: Border(bottom: BorderSide(color: p.line)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: kTidePagePad),
          child: Row(
            children: [
              if (_wide)
                Tooltip(
                  message: s.backToSend,
                  child: Semantics(
                    label: s.backToSend,
                    container: true,
                    button: true,
                    excludeSemantics: true,
                    onTap: _leave,
                    child: back,
                  ),
                )
              else
                back,
              // A phone's arrow answers on 48 and is drawn 44.
              SizedBox(width: _wide ? 12 : BarButton.gap(context, 12)),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    s.activity,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: barNameStyle(context),
                    textScaler: headingScaler(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The search, the directions and the filter, which stay, and under
  /// them what runs now and the results, which scroll.
  Widget _list(BuildContext context, Strings s) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final pad = phone ? kTidePagePad : 16.0;
    final summary = [
      if (_peer == kLinkPeerId) s.linkButton else ?_peerName,
      if (_category != ActivityCategory.all) s.activityCategory(_category),
    ].join(' · ');
    final live =
        homePanelCount(app, widget.send, AutoSyncScope.maybeOf(context)) > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, phone ? 4 : 14, pad, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                label: s.activitySearchLabel,
                textField: true,
                child: TextField(
                  key: const ValueKey('activity-search'),
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => _narrow(() {}),
                  style: TextStyle(fontSize: 15, color: p.ink),
                  decoration:
                      fieldDecoration(
                        context,
                        hint: s.activitySearchHint,
                      ).copyWith(
                        prefixIcon: SizedBox(
                          width: 40,
                          child: Center(
                            widthFactor: 1,
                            heightFactor: 1,
                            child: SymbolIcon(
                              Symbol.search,
                              size: 18,
                              color: p.muted,
                            ),
                          ),
                        ),
                        prefixIconConstraints: const BoxConstraints(
                          minWidth: 40,
                          minHeight: 0,
                        ),
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                key: const ValueKey('activity-search-clear'),
                                tooltip: s.clearSearch,
                                onPressed: () => _narrow(_search.clear),
                                icon: SymbolIcon(
                                  Symbol.close,
                                  size: 17,
                                  color: p.muted,
                                ),
                              ),
                      ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Segmented<_Way>(
                      key: const ValueKey('activity-ways'),
                      label: s.activityDirection,
                      value: switch (_direction) {
                        null => _Way.all,
                        ActivityDirection.sent => _Way.sent,
                        ActivityDirection.received => _Way.received,
                      },
                      options: {
                        _Way.all: s.activityAll,
                        _Way.sent: s.activitySent,
                        _Way.received: s.activityReceived,
                      },
                      onChanged: (way) => _narrow(
                        () => _direction = switch (way) {
                          _Way.all => null,
                          _Way.sent => ActivityDirection.sent,
                          _Way.received => ActivityDirection.received,
                        },
                      ),
                    ),
                  ),
                  SizedBox(width: BarButton.gap(context, 8)),
                  BarButton(
                    key: const ValueKey('activity-filter'),
                    symbol: Symbol.sliders,
                    label: s.filterActivity,
                    edge: BarEdge.end,
                    onPressed: _chooseFilter,
                  ),
                ],
              ),
              if (summary.isNotEmpty)
                Row(
                  key: const ValueKey('activity-filter-summary'),
                  children: [
                    Expanded(
                      child: Text(
                        summary,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                          color: p.ink,
                        ),
                      ),
                    ),
                    PrefsLink(
                      key: const ValueKey('activity-filter-clear'),
                      label: s.filterClear,
                      onPressed: () => _narrow(() {
                        _peer = null;
                        _peerName = null;
                        _category = ActivityCategory.all;
                      }),
                    ),
                  ],
                ),
              // What runs or waits stays in reach, whatever the list is
              // narrowed to and also over an empty history. Its panels
              // open the same job as Home's; hiding it stops nothing.
              if (live)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: HomePanels(
                    key: const ValueKey('activity-live'),
                    app: app,
                    send: widget.send,
                    compact: true,
                    hints: false,
                  ),
                ),
              const SizedBox(height: 6),
            ],
          ),
        ),
        Expanded(child: _results(context, s, pad)),
      ],
    );
  }

  Widget _results(BuildContext context, Strings s, double pad) {
    Widget blank(Widget child) => SingleChildScrollView(
      key: const ValueKey('activity-results'),
      padding: EdgeInsets.symmetric(horizontal: pad),
      child: child,
    );
    if (_unread) {
      // Not "empty": it could not be read. Reading again tries again.
      return blank(
        ActivityBlank(
          key: const ValueKey('activity-unread'),
          symbol: Symbol.alert,
          title: s.activityUnreadTitle,
          text: s.activityUnreadText,
          action: s.activityTryAgain,
          actionKey: const ValueKey('activity-try-again'),
          onAction: () => setState(() => _read(fresh: true)),
        ),
      );
    }
    if (_none) {
      return blank(
        ActivityBlank(
          key: const ValueKey('activity-none'),
          symbol: Symbol.history,
          title: s.noActivityTitle,
          text: s.noActivityText,
        ),
      );
    }
    if (_ops.isEmpty) {
      // A miss of the search: the way on clears the filters, never the
      // history.
      return blank(
        ActivityBlank(
          key: const ValueKey('activity-no-match'),
          symbol: Symbol.search,
          title: s.noMatchTitle,
          text: s.noMatchText,
          action: s.clearFilters,
          actionKey: const ValueKey('activity-clear-filters'),
          onAction: _clearFilters,
        ),
      );
    }
    final activity = _activity!;
    final rows = <_Row>[];
    final groups = <DateTime, List<ActivityOp>>{};
    DateTime? date;
    for (final op in _ops) {
      final day = activity.dayOf(op.at);
      if (day.date != date) {
        date = day.date;
        rows.add(_Row.day(day));
      }
      if (_holdsFiles(op)) groups.putIfAbsent(day.date, () => []).add(op);
      final open = _holdsFiles(op) && _isOpen(op);
      rows.add(_Row.head(op, open));
      if (open) {
        final files = _filesOf(op);
        for (final (i, file) in files.indexed) {
          rows.add(_Row.file(op, file, i == 0, i == files.length - 1));
        }
      }
    }
    final shown = _wide ? _shown() : const <ActivityTarget>[];
    final current = shown.isEmpty ? null : shown.first;
    final thumbs = app.settings.activityThumbnails;
    return ListView.builder(
      key: const ValueKey('activity-results'),
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(pad, 0, pad, 24),
      itemCount: rows.length,
      itemBuilder: (context, i) {
        final row = rows[i];
        final op = row.op;
        final file = row.file;
        if (row.day case final day?) {
          return _DayHeading(
            key: ValueKey('activity-day-${_iso(day.date)}'),
            s: s,
            day: day,
            transfers: _days[day.date] ?? 0,
            groups: groups[day.date] ?? const [],
            isOpen: _isOpen,
            onAll: (open) => setState(() {
              for (final op in groups[day.date] ?? const <ActivityOp>[]) {
                _setOpen(op, open);
              }
            }),
          );
        }
        if (file == null) {
          // What it held, to look at: not while its files are listed
          // right under it, and not for a text.
          final held = row.open ? const <ActivityFile>[] : _filesOf(op!);
          return Builder(
            builder: (card) => _TransferCard(
              strip: held.isEmpty
                  ? null
                  : ActivityThumbStrip(
                      key: ValueKey('activity-strip-${op!.id}'),
                      files: held,
                      pictureOf: (file) =>
                          thumbs &&
                          file.category == FileCategory.media &&
                          activity.fileState(file) == ActivityFileState.here,
                    ),
              key: ValueKey('activity-op-${op!.id}'),
              s: s,
              op: op,
              time: s.timeOfDay(activity.localOf(op.at)),
              open: row.open,
              matching: _narrowed,
              current:
                  current != null && current.op == op.id && op.fileCount <= 1,
              onTap: () => _tap(op),
              onToggle: _holdsFiles(op) ? () => _toggle(op, card) : null,
            ),
          );
        }
        return _FileOfCard(
          first: row.first,
          last: row.last,
          child: ActivityFileRow(
            key: ValueKey('activity-file-${op!.id}-${file.item}'),
            s: s,
            file: file,
            outcomes: _outcomesOf(op)[file.item] ?? const [],
            picture:
                thumbs &&
                file.category == FileCategory.media &&
                activity.fileState(file) == ActivityFileState.here,
            current:
                current != null &&
                current.op == op.id &&
                current.item == file.item,
            inset: 13,
            onTap: () => _show(ActivityTarget(op.id, item: file.item)),
          ),
        );
      },
    );
  }

  /// Beside the list, what is read: the record that was chosen, or the
  /// first match; with what was opened from it over it, and a way back.
  Widget _paneOf(BuildContext context, Strings s) {
    final p = Palette.of(context);
    final activity = _activity;
    final shown = _shown();
    final found = activity == null || shown.isEmpty
        ? null
        : ActivityContent.find(activity, shown.last);
    if (activity == null || found == null) {
      return Center(
        key: const ValueKey('activity-pane-empty'),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _ops.isEmpty ? '' : s.selectFileHint,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14.5, color: p.muted),
          ),
        ),
      );
    }
    final target = shown.last;
    return SingleChildScrollView(
      key: const ValueKey('activity-pane'),
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (shown.length > 1) ...[
                BarButton(
                  key: const ValueKey('activity-pane-back'),
                  symbol: Symbol.arrowLeft,
                  label: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: () => setState(_pane.removeLast),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  recordTitle(s, found.$1, transfer: target.transfer),
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: p.muted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ActivityContent(
            app: app,
            send: widget.send,
            activity: activity,
            target: target,
            home: widget.home,
            onOpen: (next) => setState(() {
              // What was shown without having been chosen is chosen now.
              if (_pane.isEmpty) _pane.addAll(shown);
              _pane.add(next);
            }),
          ),
        ],
      ),
    );
  }
}

String _iso(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// One row of the list: a day's heading, a transfer's header, or a file
/// of an open group.
class _Row {
  const _Row.day(ActivityDay this.day)
    : op = null,
      file = null,
      open = false,
      first = false,
      last = false;
  const _Row.head(ActivityOp this.op, this.open)
    : day = null,
      file = null,
      first = false,
      last = false;
  const _Row.file(
    ActivityOp this.op,
    ActivityFile this.file,
    this.first,
    this.last,
  ) : day = null,
      open = true;

  final ActivityDay? day;
  final ActivityOp? op;
  final ActivityFile? file;
  final bool open;
  final bool first;
  final bool last;
}

/// A day: its name as a heading, how many transfers it has, and, with
/// two groups or more in view, **Expand all** while one of them is
/// closed, else **Collapse all**.
class _DayHeading extends StatelessWidget {
  const _DayHeading({
    super.key,
    required this.s,
    required this.day,
    required this.transfers,
    required this.groups,
    required this.isOpen,
    required this.onAll,
  });

  final Strings s;
  final ActivityDay day;
  final int transfers;
  final List<ActivityOp> groups;
  final bool Function(ActivityOp op) isOpen;
  final ValueChanged<bool> onAll;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final name = dayName(s, day);
    final expand = groups.any((op) => !isOpen(op));
    final action = expand ? s.expandAll : s.collapseAll;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      // Side by side; where the words are too long for that (large
      // letters, a narrow phone) the action stands under the day.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              runAlignment: WrapAlignment.center,
              spacing: 8,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    name,
                    style: TextStyle(
                      fontSize: 18,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                      color: p.ink,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    s.transfers(transfers),
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.3,
                      color: p.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (groups.length >= 2)
            Semantics(
              // Which day it opens is said with it.
              label: '$action, $name',
              container: true,
              button: true,
              excludeSemantics: true,
              onTap: () => onAll(expand),
              child: TextButton(
                key: ValueKey('activity-day-action-${_iso(day.date)}'),
                onPressed: () => onAll(expand),
                style: TextButton.styleFrom(
                  foregroundColor: p.accent,
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: Text(action, textAlign: TextAlign.center),
              ),
            ),
        ],
      ),
    );
  }
}

/// The header of a transfer, which is its whole card while it is closed:
/// the arrow of its direction, whom it went to or came from with what
/// went wrong, what it held, its time, and a chevron: down for a closed
/// group, up for an open one, forward for what opens a record. All of it
/// answers a tap and the keyboard, and says once what it is.
class _TransferCard extends StatelessWidget {
  const _TransferCard({
    super.key,
    required this.s,
    required this.op,
    required this.time,
    required this.open,
    required this.matching,
    required this.current,
    required this.onTap,
    required this.onToggle,
    this.strip,
  });

  /// Lists its files under it, or puts them away; `null` for what has
  /// no files (a text).
  final VoidCallback? onToggle;

  /// The files at a glance, under the words: while the card is closed.
  final Widget? strip;

  final Strings s;
  final ActivityOp op;
  final String time;
  final bool open;
  final bool matching;
  final bool current;
  final VoidCallback onTap;

  /// The room of the arrow at the card's end: wide enough for a finger.
  static const double _arrow = 44;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final toggle = onToggle;
    final (lead, rest) = headOf(s, op);
    final named = [lead, rest].where((part) => part.isNotEmpty).join(' ');
    final outer = BorderRadius.vertical(
      top: const Radius.circular(17),
      bottom: Radius.circular(open ? 0 : 17),
    );
    final inner = BorderRadius.vertical(
      top: const Radius.circular(16),
      bottom: Radius.circular(open ? 0 : 16),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        decoration: BoxDecoration(
          color: current ? p.accent : p.line,
          borderRadius: outer,
        ),
        padding: const EdgeInsets.all(1),
        child: Material(
          color: current ? p.tint : p.surface,
          borderRadius: inner,
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Semantics(
                button: true,
                selected: current ? true : null,
                label: spokenOf(s, op, time, matching: matching),
                excludeSemantics: true,
                onTap: onTap,
                child: InkWell(
                  onTap: onTap,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 63),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        13,
                        10,
                        toggle == null ? 13 : _arrow,
                        10,
                      ),
                      child: Row(
                        children: [
                          DirectionTile(op.direction),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TransferHead(s: s, op: op),
                                const SizedBox(height: 1),
                                Text(
                                  summaryOf(s, op, matching: matching),
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    height: 1.3,
                                    color: p.muted,
                                  ),
                                ),
                                ?strip,
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            time,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.3,
                              color: p.muted,
                            ),
                          ),
                          if (toggle == null) ...[
                            const SizedBox(width: 6),
                            SymbolIcon(
                              Symbol.chevronRight,
                              size: 16,
                              color: p.muted,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // The arrow is a button of its own, as high as the card.
              if (toggle != null)
                Positioned(
                  top: 0,
                  right: 0,
                  bottom: 0,
                  width: _arrow,
                  child: Semantics(
                    button: true,
                    expanded: open,
                    label: open ? s.hideFilesOf(named) : s.showFilesOf(named),
                    excludeSemantics: true,
                    onTap: toggle,
                    child: Tooltip(
                      message: open ? s.hideFiles : s.showFiles,
                      excludeFromSemantics: true,
                      child: InkWell(
                        key: ValueKey('activity-toggle-${op.id}'),
                        onTap: toggle,
                        child: Center(
                          child: SymbolIcon(
                            open ? Symbol.chevronUp : Symbol.chevronDown,
                            size: 16,
                            color: p.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A file's row as a part of its transfer's card: the card's sides, a
/// hairline over every row but the first, and the card's foot under the
/// last.
class _FileOfCard extends StatelessWidget {
  const _FileOfCard({
    required this.first,
    required this.last,
    required this.child,
  });

  final bool first;
  final bool last;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: p.line,
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(last ? 17 : 0),
        ),
      ),
      padding: EdgeInsets.fromLTRB(1, 0, 1, last ? 1 : 0),
      child: Material(
        color: p.surface,
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(last ? 16 : 0),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!first)
              Divider(
                height: 1,
                thickness: 1,
                indent: 59,
                endIndent: 13,
                color: p.line,
              ),
            child,
          ],
        ),
      ),
    );
  }
}

/// **Filter activity**: one device of those the history has, or all of
/// them, and one kind of thing. **Reset** puts both back, **Show
/// activity** applies them, and going back gives them up.
class ActivityFilterPage extends StatefulWidget {
  const ActivityFilterPage({
    super.key,
    required this.app,
    required this.peers,
    required this.peer,
    required this.category,
  });

  final AppController app;
  final List<ActivityPeer> peers;
  final String? peer;
  final ActivityCategory category;

  @override
  State<ActivityFilterPage> createState() => _ActivityFilterPageState();
}

class _ActivityFilterPageState extends State<ActivityFilterPage> {
  late String? _peer = widget.peer;
  late ActivityCategory _category = widget.category;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.app,
    builder: (context, _) {
      final s = widget.app.strings;
      void close() => Navigator.of(context).maybePop();
      // A choice is drawn 44 high; on a phone a finger gets 48: 2 of the
      // room over and under the choices, and of the gap between two lines.
      Widget choices(Widget lines) =>
          HitSlack.onPhone(context, over: 2, child: lines);
      return TidePage(
        barTitle: s.activity,
        title: s.filterActivity,
        onBack: close,
        onEscape: close,
        barAction: PrefsLink(
          key: const ValueKey('filter-reset'),
          label: s.filterReset,
          onPressed: () => setState(() {
            _peer = null;
            _category = ActivityCategory.all;
          }),
        ),
        actions: [
          TideAction(
            key: const ValueKey('filter-apply'),
            label: s.showActivity,
            primary: true,
            onPressed: () => Navigator.of(context).pop((
              widget.peers.where((peer) => peer.id == _peer).firstOrNull,
              _category,
            )),
          ),
        ],
        body: [
          _FilterHeading(s.filterDevice),
          choices(
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Choice(
                  key: const ValueKey('filter-peer-all'),
                  label: s.allDevices,
                  chosen: _peer == null,
                  onTap: () => setState(() => _peer = null),
                ),
                for (final peer in widget.peers)
                  _Choice(
                    key: ValueKey('filter-peer-${peer.id}'),
                    label: peerName(s, peer),
                    chosen: _peer == peer.id,
                    onTap: () => setState(() => _peer = peer.id),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _FilterHeading(s.filterShow),
          choices(
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final category in ActivityCategory.values)
                  _Choice(
                    key: ValueKey('filter-${category.name}'),
                    label: s.activityCategory(category),
                    chosen: _category == category,
                    onTap: () => setState(() => _category = category),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            s.filterNote,
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              color: Palette.of(context).muted,
            ),
          ),
        ],
      );
    },
  );
}

class _FilterHeading extends StatelessWidget {
  const _FilterHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: Palette.of(context).ink,
        ),
      ),
    ),
  );
}

/// One of the things to choose in the filter: a rounded tile, violet
/// round its edge and on a tinted ground when it is the chosen one.
class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.label,
    required this.chosen,
    required this.onTap,
  });

  final String label;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final radius = BorderRadius.circular(13);
    return HitSlack.onPhone(context, over: 2, child: _tile(p, radius));
  }

  Widget _tile(Palette p, BorderRadius radius) {
    return Semantics(
      button: true,
      selected: chosen,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: chosen ? p.tint : p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: chosen ? p.selection : p.line,
            width: chosen ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              // The tile's least height is more than the words need:
              // without this they are stretched to it and the letters
              // stand at its top, with all the spare room under them.
              child: Align(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.25,
                    fontWeight: FontWeight.w600,
                    color: chosen ? p.accent : p.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
