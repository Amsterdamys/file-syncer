import 'package:flutter/material.dart';

import 'controller.dart';
import 'l10n.dart';
import 'popups.dart';
import 'send_page.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'tide_page.dart';
import 'transfer.dart';
import 'transfer_detail.dart';

/// The heading of the page of [arrival], by how it stands.
String arrivalHeading(Arrival arrival, Strings s) {
  if (!arrival.over) return s.receivingTitle;
  if (arrival.ok) return s.filesSaved;
  return arrival.stopped ? s.receivingStopped : s.receivingInterrupted;
}

/// What the big panel says about [arrival] (`overview` in the design's
/// `views.js`): while it comes in, how far it is, as [progress] measured
/// it; once it is over, how many files were saved, and [where].
HeroView arrivalHero(
  Arrival arrival,
  Strings s, {
  Transfer? progress,
  String? where,
}) {
  final from = s.fromDevice(arrival.from);
  if (!arrival.over) {
    final saved = arrival.files
        .where((file) => file.stage == FileStage.done)
        .length;
    return HeroView(
      tone: HeroTone.moving,
      title: from,
      info: progress == null
          ? null
          : s.meter(
              done: progress.done,
              total: progress.total,
              speed: progress.speed,
            ),
      percent: progress == null
          ? null
          : s.percent(progress.done, progress.total),
      fraction: progress?.fraction,
      count: s.savedCount(saved, arrival.count),
      left: switch (progress?.left) {
        final left? => s.timeLeftLine(left),
        null => null,
      },
    );
  }
  final counts = s.savedCount(arrival.saved, arrival.count);
  if (arrival.ok) {
    return HeroView(
      tone: HeroTone.good,
      title: from,
      info: counts,
      notes: [if (where != null) s.savedIn(where)],
    );
  }
  return HeroView(
    tone: HeroTone.held,
    title: from,
    info: counts,
    notes: [
      if (arrival.saved > 0) ...[
        if (where != null) s.savedIn(where),
        s.receivedKept,
      ],
    ],
  );
}

/// One arrival as it comes in and as it ended, drawn from
/// [AppController.arrival] (`slot` in the design's `views.js`): the
/// heading, the big panel of the sender, its files in groups, and **Stop
/// receiving** and **Hide**; once it is over **Done**, and, where the
/// device can show a folder, the button that shows the files where they
/// were saved.
///
/// **Stop receiving** asks first, and stops this request alone. **Hide**
/// and **Done** are [AppController.closeArrival]: the files go on
/// arriving without their page.
class ArrivalDetail extends StatefulWidget {
  const ArrivalDetail({
    super.key,
    required this.app,
    required this.folderName,
    this.tight = false,
    this.dual = false,
  });

  final AppController app;

  /// The folder as the user knows it (see `folderShown`).
  final String Function(String path) folderName;

  /// Under the two tabs of a phone: the smaller heading.
  final bool tight;

  /// Beside the other direction, in a computer's window.
  final bool dual;

  @override
  State<ArrivalDetail> createState() => ArrivalDetailState();
}

class ArrivalDetailState extends State<ArrivalDetail> {
  AppController get app => widget.app;

  /// The groups of files the user opened.
  final _opened = <String>{};
  final _scroll = ScrollController();

  /// What a screen reader was told last, and what the page last looked
  /// at, to tell what changed.
  String _said = '';
  var _failed = <int>{};
  bool _over = false;
  Object? _of;

  @override
  void initState() {
    super.initState();
    app.addListener(_changed);
    _note(first: true);
  }

  @override
  void didUpdateWidget(ArrivalDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.app != app) {
      oldWidget.app.removeListener(_changed);
      app.addListener(_changed);
    }
  }

  @override
  void dispose() {
    app.removeListener(_changed);
    _scroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) _note();
  }

  /// Works out what a screen reader should hear, once for each thing
  /// that happened: a file that was not saved, and how it ended.
  void _note({bool first = false}) {
    final arrival = app.arrival;
    if (arrival == null) return;
    final s = app.strings;
    final failed = {
      for (final file in arrival.files)
        if (file.stage == FileStage.failed) file.index,
    };
    // Another arrival took the page: it starts afresh.
    final of = arrival.id ?? arrival.from;
    final other = of != _of || (_over && !arrival.over);
    if (first || other) {
      _of = of;
      _opened.clear();
      _said = '';
    } else {
      String? say;
      if (arrival.over && !_over) {
        say = arrivalHeading(arrival, s);
      } else {
        final now = failed.difference(_failed);
        if (now.isNotEmpty) {
          final file = arrival.files.firstWhere((f) => f.index == now.first);
          say = s.notSavedNamed(file.name);
        }
      }
      if (say != null && say != _said) setState(() => _said = say!);
    }
    _failed = failed;
    _over = arrival.over;
  }

  Future<void> _stop(Arrival arrival) async {
    final s = app.strings;
    final yes = await confirmStop(
      context,
      title: s.stopReceivingTitle,
      text: s.stopReceivingText(arrival.from),
      keep: s.keepReceiving,
      stop: s.stopReceiving,
    );
    if (yes && mounted) app.cancelReceiving();
  }

  @override
  Widget build(BuildContext context) {
    final arrival = app.arrival;
    // Gone a moment before the page is taken away.
    if (arrival == null) return const SizedBox.shrink();
    final s = app.strings;
    final over = arrival.over;
    final folder = arrival.folder ?? app.settings.folder;
    final groups = fileGroupsOf(
      arrival.files,
      modeOf: (file) => switch (file.stage) {
        FileStage.done => FileMode.done,
        FileStage.failed => FileMode.failed,
        FileStage.going => over ? FileMode.failed : FileMode.active,
        FileStage.waiting => over ? FileMode.failed : FileMode.pending,
      },
      ended: over,
      brief: briefGroups(context, dual: widget.dual),
      s: s,
      activeTitle: s.receivingNowCount,
      doneTitle: s.savedGroup,
      failedTitle: s.notReceivedGroup,
      doneWord: s.fileSaved,
      failedWord: s.fileNotSaved,
    );
    // Where a device can show a folder: Finder, Explorer, the Files app.
    final String? showLabel = !Device.phoneOf(context)
        ? s.showInFinder
        : app.apple != null
        ? s.openInFiles
        : null;
    // What comes new (the end of the arrival) waits again before its
    // buttons act.
    return Steady(
      mark: over,
      builder: (context, late) => DetailSlot(
        title: arrivalHeading(arrival, s),
        sub: s.files(arrival.count),
        tight: widget.tight,
        controller: _scroll,
        announce: _said,
        summary: [
          TransferHero(
            view: arrivalHero(
              arrival,
              s,
              progress: app.receivingProgress,
              where: widget.folderName(folder),
            ),
            way: Way.incoming,
          ),
        ],
        items: [
          for (final (i, group) in groups.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 16),
              child: FileGroup(
                view: group,
                way: Way.incoming,
                open: _opened.contains(group.id),
                onToggle: () => setState(() {
                  if (!_opened.remove(group.id)) _opened.add(group.id);
                }),
                showAll: s.showAll,
                showFewer: s.showFewer,
              ),
            ),
        ],
        lead: over ? 0.65 : 1,
        actions: over
            ? [
                if (showLabel != null && arrival.canShowSaved)
                  TideAction(
                    key: const ValueKey('arrival-show'),
                    label: showLabel,
                    onPressed: late(app.showSaved),
                  ),
                TideAction(
                  key: const ValueKey('arrival-done'),
                  label: s.done,
                  primary: true,
                  onPressed: late(app.closeArrival),
                ),
              ]
            : [
                TideAction(
                  key: const ValueKey('arrival-stop'),
                  label: s.stopReceiving,
                  stops: true,
                  symbol: Symbol.stop,
                  onPressed: late(() => _stop(arrival)),
                ),
                TideAction(
                  key: const ValueKey('arrival-hide'),
                  label: s.hide,
                  symbol: Symbol.chevronDown,
                  onPressed: late(app.closeArrival),
                ),
              ],
      ),
    );
  }
}
