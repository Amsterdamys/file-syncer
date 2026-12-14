import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:screensync_protocol/protocol.dart';

import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'popups.dart';
import 'review_sort.dart';
import 'send_controller.dart';
import 'send_runner.dart';
import 'symbols.dart';
import 'tide_page.dart';
import 'transfer.dart';
import 'transfer_detail.dart';
import 'transfer_parts.dart';
import 'widgets.dart';

/// Whether [row] ended because its device did not come back in time: it
/// was not found, or stayed busy, and got nothing.
bool _timedOut(DeviceView row) =>
    row.stage == DeviceStage.failed &&
    (row.result?.end == SendEnd.notFound || row.result?.end == SendEnd.busy) &&
    (row.result?.sent ?? 0) == 0;

/// The heading of the page of [view], by what the send does: the first
/// rule that fits.
String sendHeading(SendView view, Strings s) {
  if (view.phase == SendPhase.choosing) return s.reviewFiles;
  final rows = view.devices;
  bool under(DeviceView row) => row.stage == DeviceStage.underWay;
  if (rows.any((row) => under(row) && row.step != SendStage.asking)) {
    return view.resending ? s.resendingTitle : s.sendingTitle;
  }
  if (rows.any(under)) return s.waitingForApproval;
  final waits = [
    for (final row in rows)
      if (row.stage == DeviceStage.waiting) row,
  ];
  if (waits.isNotEmpty) {
    // The owner's rule: what the user can do something about comes first.
    if (waits.any((row) => row.away && !row.busy)) return s.waitingForDevice;
    if (waits.any((row) => row.busy)) return s.waitingForBusy;
    return s.waitingTurn;
  }
  final sent = rows.where((row) => row.stage == DeviceStage.sent).length;
  if (rows.isEmpty ? view.ok : sent == rows.length) return s.deviceSent;
  if (sendWasStopped(view)) return s.sendingStopped;
  final failed = [
    for (final row in rows)
      if (row.stage == DeviceStage.failed) row,
  ];
  // Every device that has not got it did not come back in time.
  if (failed.isNotEmpty && failed.every(_timedOut)) return s.timedOut;
  return s.deliveryIncomplete;
}

/// Whether [view] was stopped before it was over, by the user's Stop or by
/// this device's new key: what [sendHeading] says as "Sending stopped",
/// once nothing is under way or waiting and not every device has it.
bool sendWasStopped(SendView view) {
  if (view.phase == SendPhase.choosing) return false;
  final rows = view.devices;
  if (rows.any(
    (row) =>
        row.stage == DeviceStage.underWay || row.stage == DeviceStage.waiting,
  )) {
    return false;
  }
  final sent = rows.where((row) => row.stage == DeviceStage.sent).length;
  if (rows.isEmpty ? view.ok : sent == rows.length) return false;
  return rows.any(
    (row) => switch (row.result?.end) {
      SendEnd.cancelled || SendEnd.keyChanged => true,
      _ => false,
    },
  );
}

/// The device of [view] the page looks at while the user has chosen none
/// (`current` in the design's `queue.js`): the one that is under way;
/// else the first that is not over; else the first that did not get
/// everything; else the last.
DeviceView? currentDevice(SendView view) {
  final rows = view.devices;
  if (rows.isEmpty) return null;
  return rows.where((row) => row.stage == DeviceStage.underWay).firstOrNull ??
      rows.where((row) => !row.over).firstOrNull ??
      rows.where((row) => row.stage != DeviceStage.sent).firstOrNull ??
      rows.last;
}

/// How far the files of [row] are, in bytes: what the controller measured
/// for the device that is under way, else what is known of its files.
Transfer deviceProgress(DeviceView row) =>
    row.progress ?? Transfer(done: row.through, total: row.bytes);

/// [row] as its tile says it (`jobnav` in the design's `views.js`).
TileView deviceTile(DeviceView row, Strings s, {required bool text}) {
  TileView tile(String state, [TileTone tone = TileTone.plain]) =>
      TileView(id: row.id, name: row.name, state: state, tone: tone);
  // Version 1 there: nothing reaches it, whatever the send does.
  if (row.outdated && row.stage != DeviceStage.sent) {
    return tile(s.outdatedHint, TileTone.missed);
  }
  switch (row.stage) {
    case DeviceStage.sent:
      return tile(s.deviceSent, TileTone.good);
    case DeviceStage.underWay:
      if (row.step == SendStage.looking) return tile(s.deviceLooking);
      if (row.step == SendStage.asking) return tile(s.needsApproval);
      if (text) return tile(s.sendingNow);
      final progress = deviceProgress(row);
      final percent = s.percent(progress.done, progress.total);
      return tile(
        row.resending ? s.resendingPercent(percent) : s.sendingPercent(percent),
      );
    case DeviceStage.waiting:
      if (row.busy) return tile(s.briefBusy);
      if (row.away) return tile(s.offline);
      return tile(s.deviceWaits);
    case DeviceStage.failed:
      final missing = row.missing.length;
      return tile(
        text || missing == 0 ? row.line(s) : s.notSentCount(missing),
        TileTone.missed,
      );
  }
}

/// What the big panel says about [row] (`overview` in the design's
/// `views.js`). Only what was measured: no percentage while a device is
/// looked for, asked or waited for, and no time before the speed is
/// known.
HeroView deviceHero(DeviceView row, Strings s, {required bool text}) {
  final name = row.name;
  final to = s.toDevice(name);
  final total = row.files.length;
  if (row.outdated && row.stage != DeviceStage.sent) {
    return HeroView(tone: HeroTone.held, title: to, info: s.outdatedHint);
  }
  switch (row.stage) {
    case DeviceStage.sent:
      return HeroView(
        tone: HeroTone.good,
        title: s.deliveredTo(name),
        info: text ? s.textKind : s.briefPart(row.sentCount, total),
      );
    case DeviceStage.underWay:
      if (row.step == SendStage.looking) {
        return HeroView(
          tone: HeroTone.moving,
          title: to,
          info: s.deviceLooking,
        );
      }
      if (row.step == SendStage.asking) {
        return HeroView(
          tone: HeroTone.held,
          title: to,
          info: s.needsToAcceptFiles(name),
        );
      }
      if (text) {
        return HeroView(tone: HeroTone.moving, title: to, info: s.textKind);
      }
      final progress = deviceProgress(row);
      return HeroView(
        tone: HeroTone.moving,
        title: to,
        info: s.meter(
          done: progress.done,
          total: progress.total,
          speed: progress.speed,
        ),
        percent: s.percent(progress.done, progress.total),
        fraction: progress.fraction,
        count: s.briefPart(row.sentCount, total),
        left: switch (progress.left) {
          final left? => s.timeLeftLine(left),
          null => null,
        },
      );
    case DeviceStage.waiting:
      final left = row.left;
      if (row.busy) {
        return HeroView(
          tone: HeroTone.held,
          title: to,
          info: s.busyNow(name),
          clock: left == null ? null : s.busyLeft(s.clock(left)),
        );
      }
      if (row.away) {
        return HeroView(
          tone: HeroTone.held,
          title: to,
          info: s.openAppOn(name),
          clock: left == null ? null : s.leftToReconnect(s.clock(left)),
          notes: [s.sameWifiVpn],
        );
      }
      return HeroView(
        tone: HeroTone.moving,
        title: to,
        info: s.startsAfterCurrent,
      );
    case DeviceStage.failed:
      final result = row.result;
      final missing = row.missing.length;
      final counts = [
        s.briefPart(row.sentCount, total),
        if (missing > 0) s.notSentCount(missing),
      ].join(' · ');
      if (_timedOut(row)) {
        return HeroView(
          tone: HeroTone.held,
          title: to,
          info: s.didNotReturn,
          notes: result!.end == SendEnd.notFound
              ? notFoundSentences(s, [name], vpn: result.vpn)
              : const [],
        );
      }
      // Why, where the device said so, or the connection did.
      final String? why = switch (result?.end) {
        SendEnd.declined ||
        SendEnd.noAnswer ||
        SendEnd.cantSave ||
        SendEnd.outdated => result!.message(s),
        SendEnd.cancelledThere => text ? null : s.briefStoppedThere,
        SendEnd.connectionLost => s.briefLost,
        SendEnd.notFound => s.briefNotFound,
        SendEnd.busy => s.briefBusy,
        _ => null,
      };
      return HeroView(
        tone: HeroTone.held,
        title: to,
        info: text ? (why ?? row.line(s)) : counts,
        notes: [if (!text && why != null) why],
      );
  }
}

/// The files of a device or of an arrival as their page shows them
/// (`fileGroups` in the design's `views.js`): what moves now, which stays
/// in sight, and the rest for the list under it, in this order: what is
/// next, what did not get there, what is there, each as it was picked.
/// [modeOf] says where a file stands. A file that got there is at once
/// among those that are there, and the next one among those that move:
/// only where they are shown changes, never what is sent, nor in which
/// order.
QueueView fileGroupsOf(
  List<FileView> files, {
  required FileMode Function(FileView file) modeOf,
  required Strings s,
  required String Function(int count) activeTitle,
  required String Function(int count) doneTitle,
  required String Function(int count) failedTitle,
  required String doneWord,
  required String failedWord,
  String? lostWord,
  String? resendWord,
  String Function(FileView file)? resendLabel,
  void Function(FileView file)? onResend,
}) {
  final heap = {for (final mode in FileMode.values) mode: <FileLineView>[]};
  int? goingBytes;
  for (final file in files) {
    final mode = modeOf(file);
    if (mode == FileMode.active) goingBytes = file.bytes;
    heap[mode]!.add(
      FileLineView(
        index: file.index,
        name: file.name,
        size: s.size(file.bytes),
        mode: mode,
        state: switch (mode) {
          FileMode.active => s.percent(file.through, file.bytes),
          FileMode.pending => s.fileQueued,
          FileMode.done => doneWord,
          FileMode.failed => file.lost ? (lostWord ?? failedWord) : failedWord,
        },
        // A file that did not get there and can still be read has the
        // button that sends it again.
        action: mode == FileMode.failed && !file.lost ? resendWord : null,
        actionLabel: resendLabel?.call(file),
        onAction: mode == FileMode.failed && !file.lost && onResend != null
            ? () => onResend(file)
            : null,
        fraction: file.bytes <= 0
            ? 0
            : (file.through / file.bytes).clamp(0.0, 1.0).toDouble(),
      ),
    );
  }
  final active = heap[FileMode.active]!;
  final pending = heap[FileMode.pending]!;
  final failed = heap[FileMode.failed]!;
  final done = heap[FileMode.done]!;
  // One file alone on its way, and over the size from which a file goes
  // alone: the others wait for it.
  final large =
      active.length == 1 &&
      goingBytes != null &&
      goingBytes > SendRunner.kAloneOver;
  return QueueView(
    active: active.isEmpty
        ? null
        : FileGroupView(
            id: 'active',
            title: activeTitle(active.length),
            lines: active,
            note: large && pending.isNotEmpty ? s.largeAlone : null,
          ),
    groups: [
      if (pending.isNotEmpty)
        FileGroupView(
          id: 'pending',
          title: s.upNextCount(pending.length),
          lines: pending,
        ),
      if (failed.isNotEmpty)
        FileGroupView(
          id: 'failed',
          title: failedTitle(failed.length),
          lines: failed,
        ),
      if (done.isNotEmpty)
        FileGroupView(id: 'done', title: doneTitle(done.length), lines: done),
    ],
    goTo: s.goTo,
    more: s.moreFiles,
  );
}

/// The files of [plan] as the question about sending again lists them,
/// by device. A name that several of the files have is said with its
/// folder, so that no two lines read the same.
List<ResendLines> resendLines(ResendPlan plan) {
  // A name counts once for each place it has, not once for each device.
  final places = <String, Set<int>>{};
  for (final part in plan.parts) {
    for (final file in part.files) {
      places.putIfAbsent(file.name, () => {}).add(file.index);
    }
  }
  return [
    for (final part in plan.parts)
      ResendLines(
        device: part.name,
        files: [
          for (final file in part.files)
            (places[file.name]?.length ?? 1) > 1 ? file.path : file.name,
        ],
      ),
  ];
}

/// What the question about sending again says of the files that cannot
/// be read any more, or `null` when there is none: the files themselves,
/// and apart from them those of which only the copy made for sending is
/// gone.
String? resendLostWords(ResendPlan plan, Strings s) {
  String names(bool copies) => [
    for (final file in plan.lost)
      if (plan.copies.contains(file.index) == copies) file.path,
  ].join(', ');
  final (own, copies) = (names(false), names(true));
  final lines = [
    if (own.isNotEmpty) s.resendLost(own),
    if (copies.isNotEmpty) s.resendLostCopy(copies),
  ];
  return lines.isEmpty ? null : lines.join('\n');
}

/// The review of the chosen files, drawn from [SendController.shown]
/// while nothing of them is sent: who they are for, each file, and Cancel
/// and Send. From Send on the send is followed on the page of the
/// transfers ([SendDetail] in `TransfersPage`).
///
/// Only the rows of the files scroll, in their card; everything round
/// them stays. **Sort by** changes the order the rows are shown in, and
/// nothing else: what is sent, and in which order, is the list as it was
/// picked, and a row's cross leaves out the file it stands beside by its
/// place in that list. The order is the page's own: it stays while files
/// are left out, and files that are chosen anew start as they were
/// picked.
///
/// Leaving it (Cancel, Escape, Android's back button) is
/// [SendController.closeShown]; the page itself goes when the controller
/// has no list to show.
class SendPage extends StatefulWidget {
  const SendPage({super.key, required this.app, required this.send});

  final AppController app;
  final SendController send;

  @override
  State<SendPage> createState() => _SendPageState();
}

class _SendPageState extends State<SendPage> {
  AppController get app => widget.app;
  SendController get send => widget.send;

  /// The order the rows are shown in, of the list [_of].
  var _order = const ReviewOrder();
  Object? _of;

  /// What a screen reader was told of the order last.
  String _said = '';
  final _rows = ScrollController();

  @override
  void dispose() {
    _rows.dispose();
    super.dispose();
  }

  void _sort(ReviewSort by, List<FileView> files) {
    final next = _order.chosen(by);
    setState(() {
      _order = next;
      _said = app.strings.sortedAs(next);
    });
    // A new order is read from its start.
    if (_rows.hasClients) _rows.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app, send]),
    builder: (context, _) {
      final view = send.shown;
      // Gone a moment before the page is taken away.
      if (view == null) return const SizedBox.shrink();
      // From Send on the page of the transfers has it.
      if (view.phase != SendPhase.choosing) return const SizedBox.shrink();
      return _framed(send.closeShown, _review(context, view));
    },
  );

  /// [page] with what leaves it: Back, and Escape on a computer.
  Widget _framed(VoidCallback leave, Widget page) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) leave();
    },
    child: CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): leave},
      child: Focus(autofocus: true, skipTraversal: true, child: page),
    ),
  );

  /// Opens again the chooser the files of [view] were chosen with.
  Future<void> _chooseAgain(SendView view) => switch (view.source) {
    PickSource.files => chooseFilesToSend(app, send),
    PickSource.folder => chooseFolderToSend(app, send),
    PickSource.media => chooseMediaToSend(app, send),
  };

  /// The list of the chosen files, before anything is sent: who they are
  /// for, the folder they were chosen with, each file with where it lies
  /// and its size, and Cancel and Send. With every file left out it says
  /// so, offers to choose again, and Send is off.
  Widget _review(BuildContext context, SendView view) {
    final s = app.strings;
    final p = Palette.of(context);
    final files = view.files;
    final several = view.targets.length > 1;
    final head = folderHead(files);
    // Files that are chosen anew are shown as they were picked.
    if (!identical(view.draft, _of)) {
      _of = view.draft;
      _order = const ReviewOrder();
      _said = '';
    }
    final choices = ReviewOrder.choices(files);
    final order = _order = _order.among(files);
    final shown = order.of(files);
    final folders = {
      for (final file in files)
        if (file.folder case final folder?) folder.split('/').first,
    };
    final loose = files.any((file) => file.folder == null);
    return TidePage(
      title: files.isEmpty ? s.nothingSelected : s.reviewFiles,
      onBack: send.closeShown,
      body: [
        Envelope(label: s.composeTo, names: view.targets),
        if (view.mayLoseFolders.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 15),
            child: Text(
              s.mayLoseFolders(s.names(view.mayLoseFolders)),
              key: const ValueKey('folders-note'),
              style: TextStyle(fontSize: 13.5, height: 1.4, color: p.muted),
            ),
          ),
        if (send.running)
          Padding(
            padding: const EdgeInsets.only(bottom: 15),
            child: Text(
              s.afterTransfer,
              style: TextStyle(fontSize: 13.5, height: 1.4, color: p.muted),
            ),
          ),
        if (files.isEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TxButton(
              key: const ValueKey('choose-more'),
              label: s.chooseMoreFiles,
              symbol: Symbol.plus,
              back: p.fileCard,
              front: p.fileInk,
              onPressed: () => _chooseAgain(view),
            ),
          )
        else ...[
          if (head != null)
            FolderHead(
              name: head,
              kind: loose ? s.folderAndFiles : s.folderKind,
            )
          else if (folders.length > 1)
            // Several folders: how many, and what goes with them.
            FolderHead(
              name: s.foldersCount(folders.length),
              kind: loose ? s.foldersAndFiles : s.includesSubfolders,
            ),
          CountLine(
            count: s.files(files.length),
            total: several ? s.sizePerDevice(view.bytes) : s.size(view.bytes),
          ),
          if (choices.isNotEmpty)
            SortRow(
              label: s.sortBy,
              choices: choices,
              order: order,
              wordOf: s.sortChoice,
              saidOf: s.sortedAs,
              said: _said,
              onChoose: (by) => _sort(by, files),
            ),
        ],
      ],
      list: files.isEmpty
          ? null
          : FileList(
              count: shown.length,
              controller: _rows,
              label: s.files(files.length),
              rowBuilder: (context, i) {
                final file = shown[i];
                return FileRow(
                  place: i,
                  name: file.name,
                  folder: folderUnder(file.folder, head),
                  detail: [
                    s.size(file.bytes),
                    if (file.modified case final at?) s.day(at),
                  ].join(' · '),
                  source: file.source,
                  // Two files of one name are told apart by their
                  // folders, and each is left out by its own place in
                  // the list as it was picked.
                  leaveOutLabel: s.leaveOut(file.path),
                  onLeaveOut: () => send.leaveOut(file.index),
                );
              },
            ),
      actions: [
        TideAction(label: s.cancel, onPressed: send.closeShown),
        TideAction(
          label: s.sendToCount(view.targets.length),
          primary: true,
          symbol: Symbol.send,
          onPressed: files.isEmpty ? null : send.sendPrepared,
        ),
      ],
    );
  }
}

/// One send as it goes and as it ended, drawn from [SendController.shown]
/// (`slot` in the design's `views.js`): the heading, the devices as
/// tiles, the big panel of the device that is looked at, its files in
/// groups, and **Stop sending** and **Hide**, or **Done** once it is
/// over. A text has the same page without files: what was written stands
/// in their place.
///
/// The device that is looked at is the one that moves, until the user
/// chooses a tile: from then on the page stays with that device, whatever
/// the send does, and **Follow current transfer** goes back. Choosing
/// changes nothing about the send.
///
/// **Stop sending** asks first. **Hide** and **Done** are
/// [SendController.closeShown]: a send goes on without its page.
class SendDetail extends StatefulWidget {
  const SendDetail({
    super.key,
    required this.app,
    required this.send,
    this.tight = false,
    this.dual = false,
  });

  final AppController app;
  final SendController send;

  /// Under the two tabs of a phone: the smaller heading.
  final bool tight;

  /// Beside the other direction, in a computer's window.
  final bool dual;

  @override
  State<SendDetail> createState() => SendDetailState();
}

class SendDetailState extends State<SendDetail> {
  AppController get app => widget.app;
  SendController get send => widget.send;

  /// The id of the device the user chose to look at; `null` while the
  /// page follows the one that moves.
  String? _inspect;

  final _scroll = ScrollController();

  /// What scrolls the list of the files that do not move.
  final _queue = ScrollController();

  /// The id of the device whose files are shown, to tell when it
  /// changes.
  String? _looked;

  /// What a screen reader was told last.
  String _said = '';

  /// What the page last looked at, to tell what changed.
  Object? _of;
  var _delivered = <String>{};
  var _failedFiles = <String>{};
  bool _over = false;

  /// Counts the time of a device that is waited for down.
  Timer? _tick;

  /// The device that is looked at now, by the user's choice; for tests
  /// and for what holds the page.
  String? get inspected => _inspect;

  @override
  void initState() {
    super.initState();
    send.addListener(_changed);
    _note(first: true);
  }

  @override
  void didUpdateWidget(SendDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.send != send) {
      oldWidget.send.removeListener(_changed);
      send.addListener(_changed);
    }
  }

  @override
  void dispose() {
    send.removeListener(_changed);
    _tick?.cancel();
    _scroll.dispose();
    _queue.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    _note();
  }

  SendView? get _view {
    final view = send.shown;
    return view == null || view.phase == SendPhase.choosing ? null : view;
  }

  /// Keeps up with the send: another send starts afresh; and what a
  /// screen reader should hear is worked out, once for each thing that
  /// happened.
  void _note({bool first = false}) {
    final view = _view;
    if (view == null) return;
    final s = app.strings;
    final delivered = {
      for (final row in view.devices)
        if (row.stage == DeviceStage.sent) row.id,
    };
    final failed = {
      for (final row in view.devices)
        for (final file in row.files)
          if (file.stage == FileStage.failed || row.missing.contains(file))
            '${row.id}/${file.index}',
    };
    final over = view.phase == SendPhase.over;
    // The send went on to another device by itself: its files are read
    // from their start.
    final looked =
        (view.devices.where((row) => row.id == _inspect).firstOrNull ??
                currentDevice(view))
            ?.id;
    if (looked != _looked) {
      _looked = looked;
      _toFront();
    }
    if (first || view.id != _of) {
      _of = view.id;
      _inspect = null;
      _said = '';
      _toFront();
    } else {
      String? say;
      if (over && !_over) {
        say = sendHeading(view, s);
      } else {
        final nowThere = delivered.difference(_delivered);
        final nowFailed = failed.difference(_failedFiles);
        if (nowThere.isNotEmpty) {
          final row = view.devices.firstWhere((r) => r.id == nowThere.first);
          say = s.deliveredTo(row.name);
        } else if (nowFailed.isNotEmpty) {
          final [id, index] = nowFailed.first.split('/');
          final row = view.devices.firstWhere((r) => r.id == id);
          final file = row.files.firstWhere((f) => '${f.index}' == index);
          say = s.deviceLine(row.name, s.notSentNamed(file.name));
        }
      }
      if (say != null && say != _said) setState(() => _said = say!);
    }
    _delivered = delivered;
    _failedFiles = failed;
    _over = over;
  }

  /// Another device's files are read from their start.
  void _toFront() {
    if (_queue.hasClients) _queue.jumpTo(0);
  }

  /// Looks at the device [id], or with `null` at the one that moves.
  void _look(String? id) {
    final view = _view;
    final was = view == null
        ? null
        : (view.devices.where((row) => row.id == _inspect).firstOrNull ??
                  currentDevice(view))
              ?.id;
    setState(() => _inspect = id);
    final now = view == null
        ? null
        : (view.devices.where((row) => row.id == id).firstOrNull ??
                  currentDevice(view))
              ?.id;
    _looked = now;
    if (now != was) _toFront();
  }

  /// While a device is waited for, its clock is asked again every second.
  void _count(bool counts) {
    if (counts == (_tick != null)) return;
    _tick?.cancel();
    _tick = counts
        ? Timer.periodic(const Duration(seconds: 1), (_) {
            if (mounted) setState(() {});
          })
        : null;
  }

  Future<void> _stop(SendView view) async {
    final s = app.strings;
    final yes = await confirmStop(
      context,
      title: s.stopSendingTitle,
      text: view.kind == OfferKind.text
          ? s.stopSendingTextOfText
          : s.stopSendingText,
      keep: s.keepSending,
      stop: s.stopSending,
    );
    if (yes && mounted) send.stopShown();
  }

  /// Asks whether to send again what is missing: all of it, or with
  /// [device] and [index] one file of one device. The question lists
  /// exactly what would go; only its **Resend** sends.
  Future<void> _resend({String? device, int? index}) async {
    final s = app.strings;
    final plan = send.resendPlan(device: device, index: index);
    if (plan.parts.isEmpty && plan.lost.isEmpty) return;
    final yes = await confirmResend(
      context,
      title: index == null ? s.resendAllTitle : s.resendOneTitle,
      text: s.resendText,
      parts: resendLines(plan),
      lost: resendLostWords(plan, s),
      resend: s.resend,
      cancel: plan.parts.isEmpty ? s.close : s.cancel,
    );
    if (!yes || !mounted) return;
    unawaited(send.resend(device: device, index: index));
  }

  @override
  Widget build(BuildContext context) {
    final view = _view;
    // Gone a moment before the page is taken away.
    if (view == null || view.devices.isEmpty) return const SizedBox.shrink();
    final s = app.strings;
    final p = Palette.of(context);
    final text = view.kind == OfferKind.text;
    final over = view.phase == SendPhase.over;
    final rows = view.devices;
    final current = currentDevice(view)!;
    final looked =
        rows.where((row) => row.id == _inspect).firstOrNull ?? current;
    _count(!over && looked.stage == DeviceStage.waiting && looked.left != null);
    final head = folderHead(view.files);
    final files = looked.files;
    final dense = denseDetail(context);
    final queue = text
        ? null
        : fileGroupsOf(
            files,
            modeOf: (file) => file.stage == FileStage.done
                ? FileMode.done
                : looked.over || file.stage == FileStage.failed
                ? FileMode.failed
                : file.stage == FileStage.going &&
                      looked.stage == DeviceStage.underWay
                ? FileMode.active
                : FileMode.pending,
            s: s,
            activeTitle: s.sendingNowCount,
            doneTitle: s.sentGroup,
            failedTitle: s.notSentGroup,
            doneWord: s.fileSent,
            failedWord: s.fileNotSent,
            lostWord: s.needsAttention,
            // Once the whole try is over, and not before.
            resendWord: view.canResend ? s.resend : null,
            resendLabel: (file) => s.resendFileTo(file.name, looked.name),
            onResend: view.canResend
                ? (file) => _resend(device: looked.id, index: file.index)
                : null,
          );
    return Steady(
      mark: over,
      builder: (context, late) => DetailSlot(
        title: sendHeading(view, s),
        sub: text
            ? s.textKind
            : [
                ?head,
                if (head == null && view.files.length == 1)
                  view.files.single.name,
                s.files(view.files.length),
                s.deviceCount(rows.length),
              ].join(' · '),
        tight: widget.tight,
        controller: _scroll,
        queueController: _queue,
        dual: widget.dual,
        queue: queue,
        announce: _said,
        summary: [
          if (rows.length > 1)
            Padding(
              padding: EdgeInsets.only(bottom: dense ? 7 : 12),
              child: RecipientTiles(
                tiles: [for (final row in rows) deviceTile(row, s, text: text)],
                chosen: looked.id,
                onChoose: _look,
                dense: dense,
              ),
            ),
          TransferHero(
            view: deviceHero(looked, s, text: text),
            way: Way.out,
            dense: dense,
          ),
          if (!over && looked.id != current.id)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: FollowLink(
                label: s.followCurrent,
                onPressed: () => _look(null),
              ),
            ),
        ],
        items: [
          if (text) ...[
            if (view.text case final written?) SentMessage(written),
            if (over && !view.ok)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  s.textKept,
                  key: const ValueKey('text-kept'),
                  style: TextStyle(fontSize: 14, height: 1.4, color: p.muted),
                ),
              ),
          ],
        ],
        lead: over && view.canResend ? 0.65 : 1,
        actions: over
            ? [
                TideAction(
                  key: const ValueKey('send-done'),
                  label: s.done,
                  primary: !view.canResend,
                  onPressed: late(send.closeShown),
                ),
                if (view.canResend)
                  TideAction(
                    key: const ValueKey('send-resend-all'),
                    label: s.resendAllUnsent,
                    primary: true,
                    onPressed: late(_resend),
                  ),
              ]
            : [
                TideAction(
                  key: const ValueKey('send-stop'),
                  label: s.stopSending,
                  stops: true,
                  symbol: Symbol.stop,
                  onPressed: late(() => _stop(view)),
                ),
                TideAction(
                  key: const ValueKey('send-hide'),
                  label: s.hide,
                  symbol: Symbol.chevronDown,
                  onPressed: late(send.closeShown),
                ),
              ],
      ),
    );
  }
}
