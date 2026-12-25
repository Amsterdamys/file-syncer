import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';

import 'controller.dart';
import 'l10n.dart';
import 'popups.dart';
import 'prefs_parts.dart';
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
      infoInParts: true,
      steady: HeroSteady.of(
        s,
        count: s.savedCount(arrival.count, arrival.count),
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
  // What the sender left out because it is here already.
  final skipped = arrival.checked && arrival.skipped > 0
      ? s.skippedHere(arrival.skipped)
      : null;
  if (arrival.ok) {
    final (fresh, copied) = (arrival.savedNew, arrival.copied);
    return HeroView(
      tone: HeroTone.good,
      title: from,
      // Of a send that was checked: the new files and the copies apart.
      info: arrival.checked && (copied > 0 || skipped != null)
          ? [
              if (fresh > 0) s.savedOnly(fresh),
              if (copied > 0) s.copiesSaved(copied),
            ].join(' · ')
          : counts,
      notes: [?skipped, if (where != null) s.savedIn(where)],
    );
  }
  return HeroView(
    tone: HeroTone.held,
    title: from,
    info: counts,
    notes: [
      ?skipped,
      if (arrival.saved > 0) ...[
        if (where != null) s.savedIn(where),
        s.receivedKept,
      ],
      if (!arrival.stopped && !arrival.canGetRest) s.receivedAgain,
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

  final _scroll = ScrollController();

  /// What scrolls the list of the files that do not come in right now.
  final _queue = ScrollController();

  /// What a screen reader was told last, and what the page last looked
  /// at, to tell what changed.
  String _said = '';

  /// Whether the sender is being asked for the rest, and once it was:
  /// what came of it, and whether asking again makes sense.
  bool _asking = false;
  String? _restSays;
  bool _restBad = false;
  bool _askAgain = true;

  /// Whether the phone had nothing to show the folder with.
  bool _cannotShow = false;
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
    _queue.dispose();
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
      _said = '';
      _cannotShow = false;
      _asking = false;
      _restSays = null;
      _askAgain = true;
      // Another arrival's files are read from their start.
      if (_queue.hasClients) _queue.jumpTo(0);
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

  /// Opens a file that arrived, with what the system opens it with;
  /// where it cannot, shows it where it was saved.
  Future<void> _open(FileView file) async {
    final path = file.source;
    if (path == null) return;
    var opened = false;
    try {
      opened = await app.shell.openFile(path);
    } on Object {
      opened = false;
    }
    if (!opened) await app.showSaved();
  }

  /// The first file of [arrival] that is on this device.
  String? _saved(Arrival arrival) => arrival.files
      .where((file) => file.stage == FileStage.done)
      .map((file) => file.source)
      .nonNulls
      .firstOrNull;

  /// Opens the folder of what was saved in the phone's own file manager.
  Future<void> _showInFolder(String path) async {
    final shown = await app.shell.revealFile(path);
    if (mounted) setState(() => _cannotShow = !shown);
  }

  /// Asks the sender for what did not arrive. The files come as any
  /// others, with a page of their own.
  Future<void> _getRest(Arrival arrival) async {
    if (_asking) return;
    setState(() {
      _asking = true;
      _restSays = null;
    });
    final answer = await app.getRest(arrival);
    // Another arrival has the page by now.
    if (!mounted || !_asking) return;
    final s = app.strings;
    final from = arrival.from;
    setState(() {
      _asking = false;
      _restBad = answer != RestAnswer.accepted;
      _askAgain = answer == null || answer == RestAnswer.busy;
      _restSays = _said = switch (answer) {
        RestAnswer.accepted => s.restComing(from),
        RestAnswer.busy => s.restBusy(from),
        RestAnswer.gone => s.restGone(from),
        null => s.restNoAnswer(from),
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final arrival = app.arrival;
    // Gone a moment before the page is taken away.
    if (arrival == null) return const SizedBox.shrink();
    final s = app.strings;
    final over = arrival.over;
    final folder = arrival.folder ?? app.settings.folder;
    final dense = denseDetail(context);
    final queue = fileGroupsOf(
      arrival.files,
      modeOf: (file) => switch (file.stage) {
        FileStage.done => FileMode.done,
        // Never said of a file that arrives.
        FileStage.skipped => FileMode.done,
        FileStage.failed => FileMode.failed,
        FileStage.going => over ? FileMode.failed : FileMode.active,
        FileStage.waiting => over ? FileMode.failed : FileMode.pending,
      },
      s: s,
      activeTitle: s.receivingNowCount,
      doneTitle: s.savedGroup,
      failedTitle: s.notReceivedGroup,
      doneWord: s.fileSaved,
      failedWord: s.fileNotSaved,
      // A file that is saved shows itself and opens at a tap, as in
      // Activity; small pictures only where Activity may show them.
      thumbs: app.settings.activityThumbnails,
      openHint: s.viewFile,
      onOpen: _open,
    );
    // Where a device can show a folder: Finder, Explorer, the Files app.
    final String? showLabel = !Device.phoneOf(context)
        ? s.showInFinder
        : app.apple != null
        ? s.openInFiles
        : null;
    final canAsk = arrival.canGetRest && _askAgain;
    // An Android phone opens the folder of one file. Three buttons would
    // stand one under the other there: getting the rest comes first.
    final path = showLabel == null && over && !canAsk && app.shell.revealsFiles
        ? _saved(arrival)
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
        queueController: _queue,
        dual: widget.dual,
        queue: queue,
        way: Way.incoming,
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
            dense: dense,
          ),
          if (_restSays case final says?)
            NoticeBox(
              says,
              key: const ValueKey('arrival-rest-says'),
              warning: _restBad,
            ),
          if (_cannotShow)
            NoticeBox(
              s.cantShowFolder,
              key: const ValueKey('arrival-cannot-show'),
              warning: true,
            ),
        ],
        lead: over && showLabel != null && !canAsk ? 0.65 : 1,
        actions: over
            ? [
                if (showLabel != null && arrival.canShowSaved)
                  TideAction(
                    key: const ValueKey('arrival-show'),
                    label: showLabel,
                    onPressed: late(app.showSaved),
                  )
                else if (path != null)
                  TideAction(
                    key: const ValueKey('arrival-show'),
                    label: s.showInFolder,
                    symbol: Symbol.folder,
                    onPressed: late(() => _showInFolder(path)),
                  ),
                if (canAsk)
                  TideAction(
                    key: const ValueKey('arrival-rest'),
                    label: s.getRest,
                    primary: true,
                    onPressed: _asking ? null : late(() => _getRest(arrival)),
                  ),
                TideAction(
                  key: const ValueKey('arrival-done'),
                  label: s.done,
                  primary: !canAsk,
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
