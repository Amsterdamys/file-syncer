import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'popups.dart';
import 'send_controller.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'transfer.dart';
import 'transfer_parts.dart';

/// The page of a send, drawn from [SendController.shown]: the review of
/// the chosen files with Cancel and Send; then, on the same page, the send
/// they became, with how each file stands, and Close and Stop sending.
///
/// Leaving it (Cancel, Escape, Android's back button) is
/// [SendController.closeShown]; the page itself goes when the controller
/// has nothing more to show.
class SendPage extends StatelessWidget {
  const SendPage({super.key, required this.app, required this.send});

  final AppController app;
  final SendController send;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app, send]),
    builder: (context, _) {
      final view = send.shown;
      // Gone a moment before the page is taken away.
      if (view == null) return const SizedBox.shrink();
      final choosing = view.phase == SendPhase.choosing;
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) send.closeShown();
        },
        child: CallbackShortcuts(
          bindings: {
            if (choosing)
              const SingleActivator(LogicalKeyboardKey.escape): send.closeShown,
          },
          child: Focus(
            autofocus: true,
            skipTraversal: true,
            child: choosing ? _review(context, view) : _sending(context, view),
          ),
        ),
      );
    },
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

  /// What the page holds from Send on: the line, the devices and the
  /// files, as the popup held them.
  Widget _sending(BuildContext context, SendView view) {
    final s = app.strings;
    final over = view.phase == SendPhase.over;
    // What was sent to several devices: each one has its row.
    final several = view.devices.isNotEmpty;
    return Steady(
      mark: false,
      builder: (context, late) => TransferScaffold(
        title: s.filesOf(view.files.length, view.bytes),
        meta: several
            ? s.toDevices(view.targets.length)
            : s.toTarget(s.names(view.targets)),
        body: [
          PopupLine(
            line: view.line?.call(s) ?? '',
            detail: view.detail?.call(s),
            problem: over && !view.ok,
          ),
          if (several) ...[
            DeviceRows(devices: view.devices, s: s),
            if (view.current case final current?)
              Kicker(s.goingTo(current), size: 11),
          ],
          FileRows(
            files: view.files,
            s: s,
            // Of a send to several, which file missed which device is said
            // in the devices' rows, not file by file.
            over: over && !several,
          ),
        ],
        actions: [
          TxButton(
            label: s.close,
            kind: AppButtonKind.primary,
            onPressed: late(send.closeShown),
          ),
          if (!over)
            TxButton(label: s.stopSending, onPressed: late(send.stopShown)),
        ],
      ),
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
