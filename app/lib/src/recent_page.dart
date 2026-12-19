import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'parts.dart';
import 'prefs_parts.dart';
import 'recent_files.dart';
import 'sheets.dart';
import 'shell.dart';
import 'symbols.dart';
import 'tide_page.dart';
import 'transfer_parts.dart';
import 'view_page.dart';

/// What the button of [RecentPage] says with [count] files ticked: to the
/// user's own devices they go through the review.
String recentReviewAction(Strings s, int count) =>
    count == 0 ? s.sharedReview : s.reviewCount(count);

/// The same where they go into a link.
String recentShareAction(Strings s, int count) =>
    count == 0 ? s.linkTitle : s.recentShare(count);

/// **Recent files**: what came to this device or was changed on it last,
/// whatever kind it is, the newest first and under its day: one under the
/// other, or as squares, as the user likes it. A tap on a file ticks it,
/// and the sign with the two arrows shows it in full size ([ViewPage]). It
/// is a chooser and nothing else: the caller gets the ticked files and
/// goes on with them.
class RecentPage extends StatefulWidget {
  const RecentPage({
    super.key,
    required this.app,
    required this.action,
    this.goOn,
    this.now = DateTime.now,
  });

  final AppController app;

  /// What the button that goes on says with so many files ticked.
  final String Function(Strings s, int count) action;

  /// What is done with the ticked files while the page still stands. When
  /// another page comes over this one by it (the review), this one goes
  /// unseen from under it: what lies below does not show in between.
  final Future<void> Function(List<PickedFile> picked)? goOn;
  final DateTime Function() now;

  /// Shows the page; what was ticked when the user went on, and nothing
  /// when the page was left, or when [goOn] has brought another page.
  static Future<List<PickedFile>> choose(
    BuildContext context,
    AppController app, {
    required String Function(Strings s, int count) action,
    Future<void> Function(List<PickedFile> picked)? goOn,
    DateTime Function() now = DateTime.now,
  }) async =>
      await showPage<List<PickedFile>>(
        context,
        builder: (_) =>
            RecentPage(app: app, action: action, goOn: goOn, now: now),
      ) ??
      const [];

  @override
  State<RecentPage> createState() => _RecentPageState();
}

class _RecentPageState extends State<RecentPage> with WidgetsBindingObserver {
  AppController get app => widget.app;

  /// What was found; `null` until the first look is over.
  RecentFound? _found;

  /// The paths of the ticked files.
  final _ticked = <String>{};

  bool _looking = false;
  bool _failed = false;

  /// The user went on; a second tap meanwhile is for nobody.
  bool _going = false;

  /// The first look takes long enough to say so: most are over before
  /// anybody could read it.
  bool _long = false;
  Timer? _longTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _look();
  }

  @override
  void dispose() {
    _longTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Whoever comes back has often just made what they want to send.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _look();
  }

  Future<void> _look() async {
    // One at a time: a Mac that asks the user about a folder takes the
    // focus from the app, and gives it back, in the middle of a look.
    if (_looking) return;
    _looking = true;
    if (_found == null) {
      _longTimer = Timer(const Duration(milliseconds: 300), () {
        if (mounted) setState(() => _long = true);
      });
    }
    RecentFound? found;
    try {
      found = await app.shell.recentFiles(app.settings.folder);
    } on Object {
      // What is on the page already stays.
    }
    _looking = false;
    _longTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _long = false;
      _failed = found == null && _found == null;
      if (found == null) return;
      _found = found;
      final there = {for (final file in found.files) file.path};
      _ticked.retainWhere(there.contains);
    });
  }

  static DateTime _dayOf(DateTime at) => DateTime(at.year, at.month, at.day);

  /// The rows of the list: a day, then the places of its files, so many
  /// ([across]) in a row.
  static List<Object> _byDay(List<RecentFile> files, int across) {
    final rows = <Object>[];
    DateTime? day;
    var row = <int>[];
    for (final (place, file) in files.indexed) {
      final of = _dayOf(file.at);
      if (of != day) {
        rows.add(day = of);
        row = [];
      }
      if (row.isEmpty || row.length == across) rows.add(row = []);
      row.add(place);
    }
    return rows;
  }

  /// How many squares stand in a row: two on a phone, more where there is
  /// room for more of the same size.
  static int _across(BuildContext context) {
    final page = math.min(MediaQuery.sizeOf(context).width, kTidePageWidth);
    return math.max(2, (page - 2 * kTidePagePad) ~/ 180);
  }

  String _dayName(Strings s, DateTime day) {
    final today = _dayOf(widget.now());
    if (day == today) return s.activityToday;
    if (day == DateTime(today.year, today.month, today.day - 1)) {
      return s.activityYesterday;
    }
    return s.activityDate(day, year: day.year != today.year);
  }

  List<RecentFile> get _chosen => [
    for (final file in _found?.files ?? const <RecentFile>[])
      if (_ticked.contains(file.path)) file,
  ];

  void _turn(RecentFile file, bool on) => setState(() {
    on ? _ticked.add(file.path) : _ticked.remove(file.path);
  });

  /// Shows the file at [place] over the whole screen, and from there the
  /// ones before and after it.
  void _view(Strings s, int place) {
    // As they are now: the list may be looked up again meanwhile.
    final files = _found!.files;
    ViewPage.open(
      context,
      app,
      items: [
        for (final file in files)
          ViewItem(
            path: file.path,
            name: file.name,
            detail: [
              s.size(file.bytes),
              '${_dayName(s, _dayOf(file.at))}, ${s.timeOfDay(file.at)}',
              if (file.folder.isNotEmpty) file.folder,
            ].join(' · '),
          ),
      ],
      first: place,
      ticked: (i) => _ticked.contains(files[i].path),
      onTick: (i, on) => _turn(files[i], on),
    );
  }

  void _leave() => Navigator.of(context).pop();

  Future<void> _goOn() async {
    if (_going) return;
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context)!;
    final files = [for (final file in _chosen) PickedFile(File(file.path))];
    if (widget.goOn case final goOn?) {
      _going = true;
      await goOn(files);
      _going = false;
      if (!mounted) return;
    }
    if (route.isCurrent) return navigator.pop(files);
    // The other page is coming in over this one. When it is there, this
    // one goes; when it left again before, this one is there as it was.
    final over = route.secondaryAnimation!;
    void look(AnimationStatus status) {
      if (status.isAnimating) return;
      over.removeStatusListener(look);
      if (status.isCompleted && route.isActive) navigator.removeRoute(route);
    }

    over.addStatusListener(look);
    look(over.status);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final s = app.strings;
      final found = _found;
      final closed = [
        if (found != null && found.closed.isNotEmpty)
          NoticeBox(
            s.recentClosed(found.closed),
            key: const ValueKey('recent-closed'),
            warning: true,
          ),
      ];
      if (found == null || found.files.isEmpty) {
        return TidePage(
          title: s.recentTitle,
          onBack: _leave,
          onEscape: _leave,
          body: [
            if (_failed)
              PrefsNote(s.recentFailed, lead: true)
            else if (found == null)
              _wait(context)
            else ...[
              Text(
                s.recentNone,
                style: TextStyle(
                  fontSize: 17,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: Palette.of(context).ink,
                ),
              ),
              PrefsNote(s.recentNoneText),
              ...closed,
            ],
          ],
          actions: [
            TideAction(label: s.cancel, onPressed: _leave),
            if (_failed)
              TideAction(label: s.retry, primary: true, onPressed: _look),
          ],
        );
      }
      final squares = app.settings.recentSquares;
      final across = squares ? _across(context) : 1;
      final rows = _byDay(found.files, across);
      return TidePage(
        title: s.recentTitle,
        onBack: _leave,
        onEscape: _leave,
        barAction: BarButton(
          symbol: squares ? Symbol.list : Symbol.grid,
          label: squares ? s.recentAsList : s.recentAsSquares,
          onPressed: () => app.setRecentSquares(!squares),
        ),
        body: [_count(context, s)],
        list: FileList(
          // The other way of showing them begins at the top.
          key: ValueKey(squares ? 'recent-squares' : 'recent-list'),
          count: rows.length,
          label: s.recentTitle,
          lines: !squares,
          rowBuilder: (context, i) => switch (rows[i]) {
            final DateTime day => _DayRow(_dayName(s, day)),
            final List<int> places when squares => _squares(s, places, across),
            final row => _row(s, i, (row as List<int>).single),
          },
        ),
        after: closed,
        actions: [
          TideAction(label: s.cancel, onPressed: _leave),
          TideAction(
            key: const ValueKey('recent-next'),
            label: widget.action(s, _ticked.length),
            primary: true,
            onPressed: _ticked.isEmpty ? null : _goOn,
          ),
        ],
      );
    },
  );

  Widget _wait(BuildContext context) => SizedBox(
    height: 120,
    child: _long
        ? Center(
            child: CircularProgressIndicator(
              key: const ValueKey('recent-looking'),
              color: Palette.of(context).accent,
            ),
          )
        : null,
  );

  /// How many are ticked and what they come to, and the way to begin
  /// again: one line that is as high without it.
  Widget _count(BuildContext context, Strings s) {
    final p = Palette.of(context);
    final some = _ticked.isNotEmpty;
    final bytes = _chosen.fold(0, (all, file) => all + file.bytes);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        runAlignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 9,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              some
                  ? s.pickedCount(_ticked.length, s.size(bytes))
                  : s.recentPick,
              key: const ValueKey('recent-count'),
              style: TextStyle(
                fontSize: 15,
                height: 1.3,
                fontWeight: FontWeight.w600,
                color: some ? p.ink : p.muted,
              ),
            ),
          ),
          if (some)
            TxButton(
              key: const ValueKey('recent-clear'),
              label: s.clearSelection,
              kind: AppButtonKind.link,
              onPressed: () => setState(_ticked.clear),
            ),
        ],
      ),
    );
  }

  /// The file at [place] as the list's row [row].
  Widget _row(Strings s, int row, int place) {
    final file = _found!.files[place];
    return FileRow(
      place: row,
      name: file.name,
      // To look through many: a phone names its screenshots at length.
      nameLines: 2,
      detail: [
        s.size(file.bytes),
        s.timeOfDay(file.at),
        if (file.folder.isNotEmpty) file.folder,
      ].join(' · '),
      source: file.path,
      checked: _ticked.contains(file.path),
      checkLabel: s.includeFile(file.name),
      onCheck: (on) => _turn(file, on),
      onView: () => _view(s, place),
      viewLabel: s.viewFull(file.name),
    );
  }

  /// The files at [places] beside each other; a row that is not full keeps
  /// the size of the others.
  Widget _squares(Strings s, List<int> places, int across) {
    const gap = 9.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: gap, vertical: gap / 2),
      child: LayoutBuilder(
        builder: (context, box) {
          final side = (box.maxWidth - (across - 1) * gap) / across;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, place) in places.indexed) ...[
                if (i > 0) const SizedBox(width: gap),
                SizedBox(width: side, child: _square(s, place, side)),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _square(Strings s, int place, double side) {
    final file = _found!.files[place];
    return FileSquare(
      place: place,
      name: file.name,
      detail: '${s.size(file.bytes)} · ${s.timeOfDay(file.at)}',
      source: file.path,
      side: side,
      checked: _ticked.contains(file.path),
      checkLabel: s.includeFile(file.name),
      onCheck: (on) => _turn(file, on),
      onView: () => _view(s, place),
      viewLabel: s.viewFull(file.name),
    );
  }
}

/// The day over the files that came on it.
class _DayRow extends StatelessWidget {
  const _DayRow(this.name);

  final String name;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      header: true,
      child: Container(
        color: p.soft,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        child: Text(
          name,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.3,
            fontWeight: FontWeight.w600,
            color: p.muted,
          ),
        ),
      ),
    );
  }
}
