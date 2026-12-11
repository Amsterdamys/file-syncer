import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'popups.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'transfer_parts.dart';

/// The heading of the page of [arrival], by how it stands.
String arrivalHeading(Arrival arrival, Strings s) {
  if (!arrival.over) return s.receivingFiles;
  if (arrival.ok) return s.filesSaved;
  return arrival.stopped ? s.receivingStopped : s.receivingInterrupted;
}

/// The page of an arrival, drawn from [AppController.arrival]: who sends,
/// how far it is, and how each file stands; **Stop receiving** and
/// **Hide** while it comes in, **Close** once it is over, with where the
/// files are when all of them were saved.
///
/// Leaving it (Hide, Close, Back, Escape) is [AppController.closeArrival]:
/// the files go on arriving without it. The page itself goes when the
/// controller has none to show.
class ArrivalPage extends StatefulWidget {
  const ArrivalPage({super.key, required this.app, required this.folderName});

  final AppController app;

  /// The folder as the user knows it (see `folderShown`).
  final String Function(String path) folderName;

  @override
  State<ArrivalPage> createState() => _ArrivalPageState();
}

class _ArrivalPageState extends State<ArrivalPage> {
  AppController get app => widget.app;

  /// Whether the sender's row shows its files, on a narrow screen.
  bool _open = true;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final arrival = app.arrival;
      // Gone a moment before the page is taken away.
      if (arrival == null) return const SizedBox.shrink();
      // What comes new (the end of the arrival) waits again before its
      // buttons act.
      return Steady(
        mark: arrival.over,
        builder: (context, late) =>
            _framed(late(app.closeArrival), _page(context, arrival, late)),
      );
    },
  );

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

  Widget _page(
    BuildContext context,
    Arrival arrival,
    VoidCallback Function(VoidCallback act) late,
  ) {
    final s = app.strings;
    final p = Palette.of(context);
    final over = arrival.over;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final progress = app.receivingProgress;

    final (String label, RowTone tone) = !over
        ? (s.percent(progress?.done ?? 0, progress?.total ?? 0), RowTone.live)
        : arrival.ok
        ? (s.fileSaved, RowTone.good)
        : (s.savedCount(arrival.saved, arrival.count), RowTone.bad);
    final sender = StatusRow(
      name: arrival.from,
      label: label,
      tone: tone,
      under: over ? null : s.savingNow,
      meter: over
          ? null
          : Meter(
              fraction: progress?.fraction ?? 0,
              line: progress?.meter(s) ?? '',
              label: arrival.from,
            ),
      open: wide ? null : _open,
      onTap: wide ? null : () => setState(() => _open = !_open),
      files: !wide && _open
          ? ArrivalFileList(
              files: arrival.files,
              over: over,
              s: s,
              inline: true,
            )
          : null,
    );
    final devices = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHead(s.fromHeading),
        DecoratedBox(
          decoration: BoxDecoration(
            color: p.surface,
            border: Border.all(color: p.line),
            borderRadius: BorderRadius.circular(15),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: sender,
          ),
        ),
      ],
    );
    final files = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHead(s.filesHeading, trailing: s.files(arrival.count)),
        ArrivalFileList(files: arrival.files, over: over, s: s),
      ],
    );
    final folder = over && arrival.ok
        ? Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                SymbolIcon(Symbol.folder, size: 16, color: p.muted),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    widget.folderName(app.settings.folder),
                    // A path reads from the left in every language.
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: p.muted,
                    ),
                  ),
                ),
              ],
            ),
          )
        : null;
    return TransferScaffold(
      title: arrivalHeading(arrival, s),
      meta: s.batchMeta(arrival.count, arrival.bytes, perDevice: false),
      note: over && !arrival.ok ? s.receivedKept : null,
      body: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide)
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
            ?folder,
          ],
        ),
      ],
      actions: [
        if (over)
          TxButton(label: s.close, onPressed: late(app.closeArrival))
        else ...[
          TxButton(
            label: s.stopReceiving,
            kind: AppButtonKind.stop,
            symbol: Symbol.stop,
            onPressed: late(app.cancelReceiving),
          ),
          TxButton(label: s.hide, onPressed: late(app.closeArrival)),
        ],
      ],
    );
  }
}
