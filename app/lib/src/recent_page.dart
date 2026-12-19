import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'prefs_parts.dart';
import 'recent_files.dart';
import 'sheets.dart';
import 'shell.dart';
import 'tide_page.dart';
import 'transfer_parts.dart';

/// What the button of [RecentPage] says with [count] files ticked: to the
/// user's own devices they go through the review.
String recentReviewAction(Strings s, int count) =>
    count == 0 ? s.sharedReview : s.reviewCount(count);

/// The same where they go into a link.
String recentShareAction(Strings s, int count) =>
    count == 0 ? s.linkTitle : s.recentShare(count);

/// **Recent files**: what came to this device or was changed on it last,
/// whatever kind it is, the newest first and under its day. A tap on a
/// file ticks it. It is a chooser and nothing else: the caller gets the
/// ticked files and goes on with them.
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

  /// The rows of the list: a day, then its files.
  var _rows = const <Object>[];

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
      _rows = _byDay(found.files);
      final there = {for (final file in found.files) file.path};
      _ticked.retainWhere(there.contains);
    });
  }

  static DateTime _dayOf(DateTime at) => DateTime(at.year, at.month, at.day);

  static List<Object> _byDay(List<RecentFile> files) {
    final rows = <Object>[];
    DateTime? day;
    for (final file in files) {
      final of = _dayOf(file.at);
      if (of != day) rows.add(day = of);
      rows.add(file);
    }
    return rows;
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
      return TidePage(
        title: s.recentTitle,
        onBack: _leave,
        onEscape: _leave,
        body: [_count(context, s)],
        list: FileList(
          count: _rows.length,
          label: s.recentTitle,
          rowBuilder: (context, i) => switch (_rows[i]) {
            final RecentFile file => _row(s, i, file),
            final row => _DayRow(_dayName(s, row as DateTime)),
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

  Widget _row(Strings s, int place, RecentFile file) => FileRow(
    place: place,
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
    onCheck: (on) => setState(() {
      on ? _ticked.add(file.path) : _ticked.remove(file.path);
    }),
  );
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
