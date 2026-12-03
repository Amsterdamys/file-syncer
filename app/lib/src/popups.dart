import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'parts.dart';
import 'send_controller.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'transfer.dart';

/// One file of a send or of an arrival: its name, and where it stands.
///
/// Not started, it shows its size; going, a bar and how much of it is
/// through, with the time left once that can be told; through, a tick;
/// lost, that it was, in the colour of a problem. With [onLeaveOut] it is
/// a file of a list that is not sent yet, and has a cross that takes it
/// out. [arriving] chooses the words of the receiving side, and [over]
/// says that the transfer has ended: a file that never went then says so.
class FileRow extends StatelessWidget {
  const FileRow({
    super.key,
    required this.file,
    required this.s,
    this.onLeaveOut,
    this.arriving = false,
    this.over = false,
  });

  final FileView file;
  final Strings s;
  final VoidCallback? onLeaveOut;
  final bool arriving;
  final bool over;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final small = TextStyle(
      fontSize: phone ? 13 : 12,
      height: 1.3,
      color: p.muted,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final progress = file.progress;
    final going = file.stage == FileStage.going;
    final Widget? end = switch (file.stage) {
      // A sign alone is not read out: it says in a word what it means.
      FileStage.done => Semantics(
        container: true,
        label: arriving ? s.fileSaved : s.fileSent,
        child: SymbolIcon(Symbol.check, size: phone ? 19 : 16, color: p.good),
      ),
      FileStage.failed => Text(
        arriving ? s.fileNotReceived : s.fileFailed,
        style: small.copyWith(color: p.danger),
      ),
      FileStage.going => null,
      FileStage.waiting => Text(
        over
            ? (arriving ? s.fileNotReceived : s.fileNotSent)
            : s.size(file.bytes),
        style: small,
      ),
    };
    final leaveOut = onLeaveOut;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: leaveOut == null ? 8 : 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: phone ? 15 : 13,
                    height: 1.3,
                    color: p.ink,
                  ),
                ),
              ),
              if (end != null) ...[const SizedBox(width: 10), end],
              if (leaveOut != null)
                IconButton(
                  tooltip: s.leaveOut(file.name),
                  onPressed: leaveOut,
                  icon: SymbolIcon(
                    Symbol.close,
                    size: phone ? 17 : 14,
                    color: p.muted,
                  ),
                  style: IconButton.styleFrom(
                    fixedSize: Size.square(phone ? 44 : 30),
                    minimumSize: Size.square(phone ? 44 : 30),
                    padding: EdgeInsets.zero,
                  ),
                ),
            ],
          ),
          if (going) ...[
            const SizedBox(height: 6),
            TransferBar(
              fraction: file.bytes > 0 ? file.through / file.bytes : 0,
              color: p.accent,
            ),
            const SizedBox(height: 4),
            Text(
              s.fileProgress(
                done: file.through,
                total: file.bytes,
                left: progress?.left,
              ),
              style: small,
            ),
          ],
        ],
      ),
    );
  }
}

/// The files of a send or of an arrival, one [FileRow] each, with a line
/// between them. A long list scrolls by itself, inside the height it is
/// given here, so that what stands under it stays in reach.
class FileRows extends StatelessWidget {
  const FileRows({
    super.key,
    required this.files,
    required this.s,
    this.onLeaveOut,
    this.arriving = false,
    this.over = false,
  });

  final List<FileView> files;
  final Strings s;

  /// For a list that is not sent yet: takes the file at this place out.
  final void Function(int index)? onLeaveOut;
  final bool arriving;
  final bool over;

  /// Up to this many rows are laid out at once; more are built as they
  /// are scrolled to.
  static const _few = 6;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final room = phone ? MediaQuery.sizeOf(context).height * 0.36 : 230.0;
    final leaveOut = onLeaveOut;
    final list = ListView.separated(
      shrinkWrap: files.length <= _few,
      padding: EdgeInsets.zero,
      itemCount: files.length,
      separatorBuilder: (_, _) =>
          Divider(height: 1, thickness: 1, color: p.line),
      itemBuilder: (_, i) => FileRow(
        file: files[i],
        s: s,
        onLeaveOut: leaveOut == null ? null : () => leaveOut(i),
        arriving: arriving,
        over: over,
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.symmetric(horizontal: BorderSide(color: p.line)),
      ),
      child: files.length <= _few
          ? ConstrainedBox(
              constraints: BoxConstraints(maxHeight: room),
              child: list,
            )
          : SizedBox(
              height: room,
              child: Scrollbar(child: list),
            ),
    );
  }
}

/// What a popup says above its files: the [line], in the colour of a
/// problem when it is one, and what stands under it.
class _Line extends StatelessWidget {
  const _Line({required this.line, this.detail, this.problem = false});

  final String line;
  final String? detail;
  final bool problem;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            line,
            style: TextStyle(
              fontSize: phone ? 15 : 13,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: problem ? p.danger : p.ink,
            ),
          ),
        ),
        if (detail case final detail?)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              detail,
              style: TextStyle(
                fontSize: phone ? 13 : 12,
                height: 1.4,
                color: p.muted,
              ),
            ),
          ),
      ],
    );
  }
}

/// The popup of a send, drawn from [SendController.shown]: the list of
/// the chosen files with Cancel and Send; then the send they became, with
/// how each file stands, and Close and Stop sending.
///
/// Leaving it (the cross, Cancel, Android's back button) is
/// [SendController.closeShown]; the popup itself goes when the controller
/// has nothing more to show.
class SendPopup extends StatelessWidget {
  const SendPopup({super.key, required this.app, required this.send});

  final AppController app;
  final SendController send;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app, send]),
    builder: (context, _) {
      final view = send.shown;
      // Gone a moment before the popup is taken away.
      if (view == null) return const SizedBox.shrink();
      final s = app.strings;
      final phone = Device.phoneOf(context);
      final p = Palette.of(context);
      final choosing = view.phase == SendPhase.choosing;
      final over = view.phase == SendPhase.over;
      final count = view.files.length;
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) send.closeShown();
        },
        child: Panel(
          title: choosing
              ? s.sendFilesQuestion(count)
              : s.filesOf(count, view.bytes),
          kicker: s.toTarget(view.target),
          symbol: Symbol.file,
          cancelLabel: choosing ? s.cancel : null,
          actions: choosing
              ? [
                  AppButton(
                    label: s.send,
                    kind: AppButtonKind.primary,
                    symbol: Symbol.arrowRight,
                    symbolAfter: !phone,
                    onPressed: send.sendPrepared,
                  ),
                ]
              : [
                  AppButton(
                    label: s.close,
                    kind: AppButtonKind.primary,
                    onPressed: send.closeShown,
                  ),
                  if (!over)
                    AppButton(label: s.stopSending, onPressed: send.stopShown),
                ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (choosing)
                Text(
                  s.total(s.size(view.bytes)),
                  style: TextStyle(
                    fontSize: phone ? 14 : 13,
                    height: 1.4,
                    color: p.muted,
                  ),
                )
              else
                _Line(
                  line: view.line?.call(s) ?? '',
                  detail: view.detail?.call(s),
                  problem: over && !view.ok,
                ),
              SizedBox(height: phone ? 12 : 10),
              FileRows(
                files: view.files,
                s: s,
                onLeaveOut: choosing ? send.leaveOut : null,
                over: over,
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// The popup of an arrival, drawn from [AppController.arrival]: who sends,
/// how many files and how big, and how each file stands, with Close and
/// Stop; once it is over, how many were saved.
///
/// Leaving it (Close, Android's back button) is
/// [AppController.closeArrival]: the files go on arriving without it. The
/// popup itself goes when the controller has none to show.
class ArrivalPopup extends StatelessWidget {
  const ArrivalPopup({super.key, required this.app});

  final AppController app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final arrival = app.arrival;
      // Gone a moment before the popup is taken away.
      if (arrival == null) return const SizedBox.shrink();
      final s = app.strings;
      final phone = Device.phoneOf(context);
      final over = arrival.over;
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) app.closeArrival();
        },
        child: Panel(
          title: s.filesOf(arrival.count, arrival.bytes),
          kicker: s.fromDevice(arrival.from),
          symbol: Symbol.download,
          actions: [
            AppButton(
              label: s.close,
              kind: AppButtonKind.primary,
              onPressed: app.closeArrival,
            ),
            if (!over && app.canCancelReceiving)
              AppButton(label: s.stopReceiving, onPressed: app.cancelReceiving),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _Line(
                line: over
                    ? s.savedOf(arrival.saved, arrival.count)
                    : app.receiving ?? '',
                problem: over && !arrival.ok,
              ),
              SizedBox(height: phone ? 12 : 10),
              FileRows(files: arrival.files, s: s, arriving: true, over: over),
            ],
          ),
        ),
      );
    },
  );
}

/// Puts the popups on the screen, over whatever [child] (the app's home)
/// and the pages above it show, and takes them away again: the popup of a
/// send for as long as [SendController.shown] has something to show, and
/// the popup of an arrival for as long as [AppController.arrival] has.
/// The one that came last lies on top.
///
/// A popup does not go by a tap beside it: only its own buttons, through
/// the controllers, close it.
class PopupHost extends StatefulWidget {
  const PopupHost({
    super.key,
    required this.app,
    required this.send,
    required this.child,
  });

  final AppController app;
  final SendController send;
  final Widget child;

  @override
  State<PopupHost> createState() => _PopupHostState();
}

class _PopupHostState extends State<PopupHost> {
  Route<void>? _sending;
  Route<void>? _arriving;

  @override
  void initState() {
    super.initState();
    widget.send.addListener(_sync);
    widget.app.addListener(_sync);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void didUpdateWidget(PopupHost old) {
    super.didUpdateWidget(old);
    if (old.send != widget.send) {
      old.send.removeListener(_sync);
      widget.send.addListener(_sync);
    }
    if (old.app != widget.app) {
      old.app.removeListener(_sync);
      widget.app.addListener(_sync);
    }
  }

  @override
  void dispose() {
    widget.send.removeListener(_sync);
    widget.app.removeListener(_sync);
    super.dispose();
  }

  /// Makes what is on the screen what the controllers say. Routes can't
  /// be pushed while the frame is being built: then right after it.
  void _sync() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
      return;
    }
    final navigator = Navigator.of(context);
    _sending = _put(
      navigator,
      _sending,
      wanted: widget.send.shown != null,
      builder: (_) => SendPopup(app: widget.app, send: widget.send),
    );
    _arriving = _put(
      navigator,
      _arriving,
      wanted: widget.app.arrival != null,
      builder: (_) => ArrivalPopup(app: widget.app),
    );
  }

  /// Opens a popup that is [wanted] and not there, takes away one that is
  /// there and not wanted; gives back what is on the screen then.
  Route<void>? _put(
    NavigatorState navigator,
    Route<void>? route, {
    required bool wanted,
    required WidgetBuilder builder,
  }) {
    if (wanted && route == null) {
      final opened = panelRoute<void>(
        context,
        dismissible: false,
        builder: builder,
      );
      navigator.push(opened);
      return opened;
    }
    if (!wanted && route != null) {
      if (route.isActive) navigator.removeRoute(route);
      return null;
    }
    return route;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
