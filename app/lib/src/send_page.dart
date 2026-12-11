import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:screensync_protocol/protocol.dart';

import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'popups.dart';
import 'send_controller.dart';
import 'send_runner.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'transfer.dart';
import 'transfer_parts.dart';

export 'transfer_parts.dart' show RowTone;

/// The heading of the page of [view], by what the send does: the first
/// rule that fits.
String sendHeading(SendView view, Strings s) {
  if (view.phase == SendPhase.choosing) return s.reviewFiles;
  final text = view.kind == OfferKind.text;
  final rows = view.devices;
  bool under(DeviceView row) => row.stage == DeviceStage.underWay;
  if (rows.any((row) => under(row) && row.step != SendStage.asking)) {
    return text ? s.sendingTextTitle : s.sendingFilesTitle;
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
  if (rows.isEmpty ? view.ok : sent == rows.length) {
    return text ? s.textSentTitle : s.filesSent;
  }
  final results = [for (final row in rows) ?row.result];
  if (results.any((result) => result.end == SendEnd.cancelled)) {
    return s.sendingStopped;
  }
  if (sent == 0 && results.every((result) => result.sent == 0)) {
    return results.any(
          (result) =>
              result.end == SendEnd.notFound || result.end == SendEnd.busy,
        )
        ? s.waitExpired
        : s.transferIncomplete;
  }
  return s.partiallyDelivered;
}

/// How [row] stands, in a few words, and in what tone.
({String label, RowTone tone}) rowState(DeviceView row, Strings s) {
  switch (row.stage) {
    case DeviceStage.underWay:
      return switch (row.step) {
        SendStage.looking => (label: s.deviceLooking, tone: RowTone.quiet),
        SendStage.asking => (label: s.waitingForApproval, tone: RowTone.wait),
        _ => (
          label: switch (row.progress) {
            final progress? => s.percent(progress.done, progress.total),
            null => s.percent(0, 0),
          },
          tone: RowTone.live,
        ),
      };
    case DeviceStage.waiting:
      if (row.busy) return (label: s.deviceBusyState, tone: RowTone.wait);
      if (row.away) return (label: s.deviceUnavailable, tone: RowTone.wait);
      return (label: s.deviceWaits, tone: RowTone.quiet);
    case DeviceStage.sent:
      return (label: s.deviceSent, tone: RowTone.good);
    case DeviceStage.failed:
      return (label: row.line(s), tone: RowTone.bad);
  }
}

/// What to check about the devices of [view] that were not found, or
/// `null` when there are none.
String? notFoundAdvice(SendView view, Strings s) {
  final missing = [
    for (final row in view.devices)
      if (row.result?.end == SendEnd.notFound) row,
  ];
  if (missing.isEmpty) return null;
  return notFoundSentences(s, [
    for (final row in missing) row.name,
  ], vpn: missing.any((row) => row.result?.vpn ?? false)).join(' ');
}

/// The page of a send, drawn from [SendController.shown]: the review of
/// the chosen files with Cancel and Send; then, on the same page, the send
/// they became: each device with how it stands, its progress and its
/// files, and Stop sending and Hide, or Close once it is over.
///
/// Leaving it (Cancel, Escape, Android's back button) is
/// [SendController.closeShown]; the page itself goes when the controller
/// has nothing more to show. Hiding a send does not stop it.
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

  /// Which device's files are shown, and whether its row is open.
  int _selected = 0;
  bool _open = false;

  /// What the page last looked at, to tell when something starts.
  Object? _of;
  bool _seen = false;
  int _lastSending = -1;
  int _lastAsking = -1;
  bool _lastAway = false;

  static bool _sends(DeviceView row) =>
      row.stage == DeviceStage.underWay &&
      row.step != SendStage.looking &&
      row.step != SendStage.asking;

  /// Chooses what is selected and open as [view] changes: at first the
  /// device that is under way, else the first that waits or failed, else
  /// the first; a device that starts to send is selected and opened; when
  /// a device turns to waiting for its device, or one is asked, the
  /// details close, and not otherwise (as the design does).
  void _follow(SendView view) {
    final rows = view.devices;
    final sending = rows.indexWhere(_sends);
    final asking = rows.indexWhere(
      (row) =>
          row.stage == DeviceStage.underWay && row.step == SendStage.asking,
    );
    final away = rows.any((row) => row.away);
    if (!_seen || view.id != _of) {
      _seen = true;
      _of = view.id;
      var first = rows.indexWhere((row) => row.stage == DeviceStage.underWay);
      if (first < 0) {
        first = rows.indexWhere(
          (row) =>
              row.stage == DeviceStage.failed ||
              row.stage == DeviceStage.waiting,
        );
      }
      _selected = first < 0 ? 0 : first;
      _open = sending >= 0;
    } else if (sending >= 0 && sending != _lastSending) {
      _selected = sending;
      _open = true;
    } else if (asking >= 0 && asking != _lastAsking) {
      _selected = asking;
      _open = false;
    } else if (away && !_lastAway) {
      _open = false;
    }
    _lastSending = sending;
    _lastAsking = asking;
    _lastAway = away;
    if (_selected >= rows.length) _selected = 0;
  }

  void _tap(int row) {
    setState(() {
      if (row == _selected) {
        _open = !_open;
      } else {
        _selected = row;
        _open = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app, send]),
    builder: (context, _) {
      final view = send.shown;
      // Gone a moment before the page is taken away.
      if (view == null) return const SizedBox.shrink();
      if (view.phase == SendPhase.choosing) {
        return _framed(send.closeShown, _review(context, view));
      }
      _follow(view);
      // Back and Escape do what Hide, or Close, does: not while the page
      // settles.
      return Steady(
        mark: false,
        builder: (context, late) =>
            _framed(late(send.closeShown), _sending(context, view, late)),
      );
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

  Widget _review(BuildContext context, SendView view) {
    final s = app.strings;
    final p = Palette.of(context);
    final count = view.files.length;
    return TransferScaffold(
      title: s.reviewFiles,
      meta: s.batchMeta(count, view.bytes, perDevice: view.targets.length > 1),
      note: send.running ? s.afterTransfer : null,
      body: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHead(
              view.targets.length == 1
                  ? s.recipientHeading
                  : s.recipientsHeading,
            ),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [for (final name in view.targets) NameChip(name)],
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHead(s.filesHeading, trailing: s.files(count)),
            DecoratedBox(
              decoration: BoxDecoration(
                color: p.surface,
                border: Border.all(color: p.line),
                borderRadius: BorderRadius.circular(15),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Column(
                  children: [
                    for (final (i, file) in view.files.indexed) ...[
                      if (i > 0)
                        Divider(height: 1, thickness: 1, color: p.line),
                      _ReviewRow(
                        file: file,
                        s: s,
                        onLeaveOut: () => send.leaveOut(i),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
      actions: [
        TxButton(label: s.cancel, onPressed: send.closeShown),
        TxButton(
          label: s.send,
          kind: AppButtonKind.primary,
          symbol: Symbol.send,
          onPressed: send.sendPrepared,
        ),
      ],
    );
  }

  /// What the page holds from Send on: each device with how it stands,
  /// and the files.
  Widget _sending(
    BuildContext context,
    SendView view,
    VoidCallback Function(VoidCallback act) late,
  ) {
    final s = app.strings;
    final p = Palette.of(context);
    final over = view.phase == SendPhase.over;
    final rows = view.devices;
    final several = rows.length > 1;
    final text = view.kind == OfferKind.text;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final heading = sendHeading(view, s);
    final delivered = rows.where((r) => r.stage == DeviceStage.sent).length;
    final advice = notFoundAdvice(view, s);
    final selected = _selected < rows.length ? _selected : 0;

    Widget row(int i) {
      final device = rows[i];
      final state = rowState(device, s);
      final sends = device.stage == DeviceStage.underWay && _sends(device);
      final open = i == selected && _open;
      final String? hint = switch (device.stage) {
        DeviceStage.waiting when device.busy => s.busyHelp(
          device.name,
          device.left ?? Duration.zero,
        ),
        DeviceStage.waiting when device.away => s.waitHelp(
          device.name,
          device.left ?? Duration.zero,
        ),
        DeviceStage.underWay when device.step == SendStage.asking => s.askHelp,
        // The wait ran out: the design says to open the app there and send
        // again.
        DeviceStage.failed
            when device.result?.end == SendEnd.notFound ||
                device.result?.end == SendEnd.busy =>
          s.expiredHelp,
        _ => null,
      };
      return StatusRow(
        name: device.name,
        label: state.label,
        tone: state.tone,
        under: sends ? s.sendingNow : null,
        hint: hint,
        meter: sends
            ? Meter(
                fraction: device.progress?.fraction ?? 0,
                line: device.progress?.meter(s) ?? '',
                label: device.name,
              )
            : null,
        open: text ? null : open,
        onTap: text ? null : () => _tap(i),
        files: !text && !wide && open
            ? FileStatusList(view: view, row: i, s: s, inline: true)
            : null,
      );
    }

    final devices = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHead(
          several ? s.recipientsHeading : s.recipientHeading,
          trailing: several ? s.deliveredCount(delivered, rows.length) : null,
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: p.surface,
            border: Border.all(color: p.line),
            borderRadius: BorderRadius.circular(15),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
                  row(i),
                ],
              ],
            ),
          ),
        ),
        if (advice != null)
          Padding(
            padding: const EdgeInsets.only(top: 9),
            child: Text(
              advice,
              style: TextStyle(fontSize: 13, height: 1.45, color: p.muted),
            ),
          ),
      ],
    );
    // From 600 wide the files of the selected device stand beside the
    // devices, and always are shown.
    final files = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHead(
          several ? s.filesFor(rows[selected].name) : s.filesHeading,
          trailing: s.files(view.files.length),
        ),
        if (rows.isNotEmpty) FileStatusList(view: view, row: selected, s: s),
      ],
    );
    return TransferScaffold(
      title: heading,
      meta: text
          ? s.textKind
          : s.batchMeta(view.files.length, view.bytes, perDevice: several),
      note: over
          ? (heading == s.sendingStopped ? s.completedStay : null)
          : (several ? s.stopsAllRemaining : null),
      body: [
        if (wide && !text && rows.isNotEmpty)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 95, child: devices),
              const SizedBox(width: 19),
              Expanded(flex: 105, child: files),
            ],
          )
        else
          devices,
      ],
      actions: [
        if (over)
          TxButton(label: s.close, onPressed: late(send.closeShown))
        else ...[
          TxButton(
            label: s.stopSending,
            kind: AppButtonKind.stop,
            symbol: Symbol.stop,
            onPressed: late(send.stopShown),
          ),
          TxButton(label: s.hide, onPressed: late(send.closeShown)),
        ],
      ],
    );
  }
}

/// One file of the review: its tile, name and size, and the minus that
/// leaves it out.
class _ReviewRow extends StatelessWidget {
  const _ReviewRow({
    required this.file,
    required this.s,
    required this.onLeaveOut,
  });

  final FileView file;
  final Strings s;
  final VoidCallback onLeaveOut;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final narrow = MediaQuery.sizeOf(context).width <= 350;
    return Padding(
      padding: narrow
          ? const EdgeInsets.symmetric(horizontal: 9, vertical: 7)
          : const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 43),
        child: Row(
          children: [
            FileTile(file.name),
            SizedBox(width: narrow ? 7 : 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.name,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.27,
                      color: p.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    s.size(file.bytes),
                    style: TextStyle(fontSize: 12, height: 1.3, color: p.muted),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: s.leaveOut(file.name),
              onPressed: onLeaveOut,
              icon: SymbolIcon(Symbol.minus, size: 17, color: p.muted),
              style: IconButton.styleFrom(
                fixedSize: const Size(48, 48),
                minimumSize: const Size(48, 48),
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
