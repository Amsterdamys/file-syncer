import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'package:screensync_protocol/protocol.dart';

import 'arrival_page.dart';
import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'send_controller.dart';
import 'send_runner.dart';
import 'send_page.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'transfer.dart';
import 'transfer_parts.dart';

/// What kind of news an Activity card is, which decides its sign and
/// colour: something under way, something that waits, a result that went
/// well, a result that did not.
enum ActivityTone { live, wait, good, bad }

/// The files a result is about, for the list that stands under the card
/// on a wide computer window.
class ActivityFiles {
  const ActivityFiles({
    required this.count,
    required this.bytes,
    required this.files,
  });

  final int count;
  final int bytes;
  final List<FileView> files;
}

/// What the Activity card says, with what a tap or a stop does.
class ActivityView {
  const ActivityView({
    required this.title,
    this.subtitle = '',
    required this.tone,
    required this.symbol,
    this.fraction,
    this.barLabel,
    this.notes = const [],
    this.alert,
    this.stopLabel,
    this.onStop,
    this.onOpen,
    this.files,
  });

  final String title;
  final String subtitle;
  final ActivityTone tone;
  final Symbol symbol;

  /// How far the files are, when they travel; the bar is named
  /// [barLabel].
  final double? fraction;
  final String? barLabel;

  /// Lines under the bar, in the muted colour.
  final List<String> notes;

  /// What went wrong while the card says something else: in red, under
  /// the notes.
  final String? alert;

  /// The link that stops what the card is about, and what it does.
  final String? stopLabel;
  final VoidCallback? onStop;

  /// What opens the page of what the card is about; the whole top of the
  /// card is a button when it is set.
  final VoidCallback? onOpen;

  /// The files of a result, for a wide window.
  final ActivityFiles? files;
}

/// When each result of a transfer ended: the last send, a line that has
/// no send behind it (that send's own is said by it), the last arrival.
({DateTime? latest, DateTime? line, DateTime? arrived}) _resultTimes(
  AppController app,
  SendController send,
) {
  final never = DateTime.fromMillisecondsSinceEpoch(0);
  final latest = send.latest;
  final line = send.lastSent;
  final arrived = app.lastArrival;
  final latestAt = latest == null ? null : (latest.ended ?? never);
  return (
    latest: latestAt,
    line: line != null && (latestAt == null || line.$2.isAfter(latestAt))
        ? line.$2
        : null,
    arrived: arrived == null ? null : (arrived.ended ?? never),
  );
}

/// Whether a result that ended [at] is still news: there is one, and it
/// is newer than what was shown long enough (`resultsGoneAt`: an arrival
/// that went well, a while after it ended, and with it every result from
/// before it, so that no older one comes back in its place).
bool _isNews(AppController app, DateTime? at) {
  if (at == null) return false;
  final gone = app.resultsGoneAt;
  return gone == null || at.isAfter(gone);
}

/// What Activity says about transfers: the first that applies of the send
/// that runs, the files that arrive, the sends that wait, and then the
/// newest of the last send, the last line that has no send behind it, and
/// the last arrival; `null` when there is nothing yet, or nothing newer
/// than an arrival that went well and was shown long enough. What was done with
/// a text is not a card: see [receiptOf].
///
/// A problem of the device (`app.problem`) is not part of it: it stands
/// above the card and never hides a transfer.
ActivityView? activityOf(AppController app, SendController send) {
  final s = app.strings;
  String names(Iterable<DeviceView> rows) =>
      s.names([for (final row in rows) row.name]);
  String delivered(SendView view) {
    final sent = view.devices.where((row) => row.stage == DeviceStage.sent);
    return sent.isEmpty ? '' : ' · ${s.deliveredTo(names(sent))}';
  }

  final active = send.active;
  if (active != null) {
    final rows = active.devices;
    final row =
        rows.where((row) => row.stage == DeviceStage.underWay).firstOrNull ??
        rows.firstOrNull;
    final asking = row?.step == SendStage.asking;
    final progress = active.kind == OfferKind.files ? row?.progress : null;
    return ActivityView(
      title: sendHeading(active, s),
      subtitle: row == null
          ? ''
          : '${s.toTarget(row.name)}${delivered(active)}',
      tone: asking ? ActivityTone.wait : ActivityTone.live,
      symbol: asking ? Symbol.clock : Symbol.send,
      fraction: progress?.fraction,
      barLabel: row?.name,
      stopLabel: s.stopSending,
      onStop: send.cancel,
      // A text has no page. And `showCurrent` opens the send in front only
      // when it is files, so the card never opens another send's page.
      onOpen: active.kind == OfferKind.files && send.canShowCurrent
          ? send.showCurrent
          : null,
    );
  }

  final incoming = app.incoming;
  if (incoming != null) {
    return ActivityView(
      title: s.receivingFiles,
      subtitle: s.fromDevice(incoming.from),
      tone: ActivityTone.live,
      symbol: Symbol.download,
      fraction: app.receivingProgress?.fraction,
      barLabel: incoming.from,
      stopLabel: app.canCancelReceiving ? s.stopReceiving : null,
      onStop: app.canCancelReceiving ? app.cancelReceiving : null,
      onOpen: app.canShowArrival ? app.showArrival : null,
    );
  }

  final waiting = send.waiting;
  if (waiting != null) {
    final sent = send.lastSent;
    final failed =
        sent != null &&
        !send.lastSentOk &&
        (waiting.since == null || !sent.$2.isBefore(waiting.since!));
    final everyBusy = waiting.targets.every(waiting.busy.contains);
    return ActivityView(
      title: everyBusy ? s.waitingForBusy : s.waitingForDevice,
      subtitle: [
        s.names(waiting.targets),
        s.timeLeft(waiting.left),
        if (waiting.have.isNotEmpty) s.deliveredTo(s.names(waiting.have)),
      ].join(' · '),
      tone: ActivityTone.wait,
      symbol: Symbol.clock,
      notes: [
        if (waiting.count > 1) s.sendsWaiting(waiting.count),
        if (waiting.vpn) s.vpnMayHide,
      ],
      alert: failed ? sent.$1 : null,
      stopLabel: s.stopAllWaiting,
      onStop: send.cancelWaiting,
      onOpen: send.canShowCurrent ? send.showCurrent : null,
    );
  }

  // The newest result; on a tie the one listed first.
  final latest = send.latest;
  final line = send.lastSent;
  final arrived = app.lastArrival;
  final times = _resultTimes(app, send);
  final latestAt = _isNews(app, times.latest) ? times.latest : null;
  final lineAt = _isNews(app, times.line) ? times.line : null;
  final arrivedAt = _isNews(app, times.arrived) ? times.arrived : null;
  DateTime? newest;
  for (final at in [latestAt, lineAt, arrivedAt]) {
    if (at != null && (newest == null || at.isAfter(newest))) newest = at;
  }
  if (newest == null) return null;

  if (latestAt == newest && latest != null) {
    final ok = latest.ok;
    final failedRows = latest.devices.where(
      (row) => row.stage == DeviceStage.failed,
    );
    final advice = notFoundAdvice(latest, s);
    return ActivityView(
      title: sendHeading(latest, s),
      subtitle: ok
          ? s.toTarget(s.names(latest.targets))
          : '${[for (final row in failedRows) s.failedDevice(row.name, row.line(s))].join(' · ')}'
                '${delivered(latest)}',
      tone: ok ? ActivityTone.good : ActivityTone.bad,
      symbol: ok ? Symbol.check : Symbol.alert,
      notes: [?advice],
      onOpen: send.canShowLatest ? send.showLatest : null,
      files: ok && latest.kind == OfferKind.files
          ? ActivityFiles(
              count: latest.files.length,
              bytes: latest.bytes,
              files: latest.files,
            )
          : null,
    );
  }
  if (lineAt == newest && line != null) {
    final ok = send.lastSentOk;
    return ActivityView(
      title: line.$1,
      tone: ok ? ActivityTone.good : ActivityTone.bad,
      symbol: ok ? Symbol.check : Symbol.alert,
    );
  }
  if (arrivedAt == newest && arrived != null) {
    final ok = arrived.ok;
    return ActivityView(
      title: arrivalHeading(arrived, s),
      subtitle:
          '${s.fromDevice(arrived.from)}'
          '${ok ? '' : ' · ${s.savedCount(arrived.saved, arrived.count)}'}',
      tone: ok ? ActivityTone.good : ActivityTone.bad,
      symbol: ok ? Symbol.check : Symbol.alert,
      onOpen: app.canShowLastArrival ? app.showLastArrival : null,
      // As a send's, its files are listed when all of them came.
      files: ok
          ? ActivityFiles(
              count: arrived.count,
              bytes: arrived.bytes,
              files: arrived.files,
            )
          : null,
    );
  }
  return null;
}

/// What was done with the last text, in one line, or `null`: the design's
/// `textReceipt`. It shows while no transfer is live (a send on the wire,
/// files coming in, sends that wait) and only while it is the newest news.
/// A phone names the folder ([folderName] is how the user knows it), a
/// computer says "receiving folder".
String? receiptOf(
  AppController app,
  SendController send, {
  required String Function(String path) folderName,
  required bool desktop,
}) {
  final receipt = app.textReceipt;
  if (receipt == null) return null;
  if (send.active != null || app.incoming != null || send.waiting != null) {
    return null;
  }
  final times = _resultTimes(app, send);
  for (final at in [times.latest, times.line, times.arrived]) {
    if (at != null && !receipt.at.isAfter(at)) return null;
  }
  final s = app.strings;
  final folder = receipt.folder;
  if (folder == null) return s.textCopied;
  return desktop ? s.textSavedToFolder : s.textSavedTo(folderName(folder));
}

/// The one quiet line that says what was done with a text, as the design's
/// `.ms-idle` with a tick (phone, a line above it) and `.dh-receipt`
/// (computer, in the card's place): a live region.
class ReceiptLine extends StatelessWidget {
  const ReceiptLine(this.text, {super.key, required this.desktop});

  final String text;
  final bool desktop;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final line = Semantics(
      liveRegion: true,
      child: Row(
        children: [
          ExcludeSemantics(
            child: SymbolIcon(
              Symbol.checkCircle,
              size: desktop ? 17 : 18,
              color: p.good,
            ),
          ),
          SizedBox(width: desktop ? 10 : 9),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: desktop ? p.good : p.muted,
              ),
            ),
          ),
        ],
      ),
    );
    return desktop
        ? Padding(padding: const EdgeInsets.symmetric(vertical: 9), child: line)
        : DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: p.line)),
            ),
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: line,
            ),
          );
  }
}

/// A problem or a hint, in the colour of one: [danger] for what is wrong,
/// else for what the user should do.
class ProblemNote extends StatelessWidget {
  const ProblemNote(this.text, {super.key, required this.danger});

  final String text;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final color = danger ? p.danger : p.warning;
    final style = TextStyle(fontSize: 13, height: 1.4, color: color);
    final sign = SymbolIcon(Symbol.alert, size: 16, color: color);
    final words = Text(text, style: style);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: danger ? p.dangerSoft : p.warningSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          // Where a word would not fit beside the sign, as with very large
          // text on a small phone, the sign stands above the words, which
          // then have the note's whole width, 10 from each side, or less
          // where the longest word needs it ("Конфиденциальность" at text
          // ×2 on a 320 wide iPhone): no word is cut in two.
          final longest = textWidths(context, text, style).word;
          if (longest > box.maxWidth - 22 - 16 - 8) {
            final side = ((box.maxWidth - longest.ceilToDouble()) / 2)
                .floorToDouble()
                .clamp(0.0, 10.0);
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: side, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [sign, const SizedBox(height: 4), words],
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(padding: const EdgeInsets.only(top: 1), child: sign),
                const SizedBox(width: 8),
                Expanded(child: words),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The Activity card, as the design's `.tx-summary`: a sign, the title and
/// under it who and how, then perhaps a bar, notes, what went wrong and the
/// link that stops it. On a computer it also holds the list of the files
/// ([showFiles]); in a compact window [compact] closes it up.
class ActivityCard extends StatefulWidget {
  const ActivityCard({
    super.key,
    required this.view,
    required this.s,
    this.compact = false,
    this.showFiles = false,
  });

  final ActivityView view;
  final Strings s;
  final bool compact;
  final bool showFiles;

  @override
  State<ActivityCard> createState() => _ActivityCardState();
}

class _ActivityCardState extends State<ActivityCard> {
  /// The pointer is over the top row of a computer's card.
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    final s = widget.s;
    final compact = widget.compact;
    final showFiles = widget.showFiles;
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final (Color back, Color front) = switch (view.tone) {
      ActivityTone.live => (p.tint, p.accent),
      ActivityTone.wait => (phone ? p.soft : p.warningSoft, p.warning),
      ActivityTone.good => (phone ? p.soft : p.goodSoft, p.good),
      ActivityTone.bad => (phone ? p.soft : p.dangerSoft, p.danger),
    };
    final open = view.onOpen;
    final title = Text(
      view.title,
      style: TextStyle(
        fontSize: 15,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
        // `button:hover b { color: var(--accent) }` on a computer.
        color: _hover && !phone && view.onOpen != null ? p.accent : p.ink,
      ),
    );
    Widget head = ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: phone ? (open == null ? 0 : 48) : 40,
      ),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: back,
                borderRadius: BorderRadius.circular(9),
              ),
              child: SymbolIcon(view.symbol, size: 17, color: front),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // The heading is read first, and is the one part that is
                // announced when it changes; with a page to open it is the
                // card's button.
                Semantics(
                  container: true,
                  liveRegion: true,
                  button: open != null,
                  label: view.title,
                  hint: open == null ? null : s.showDetails,
                  onTap: open,
                  excludeSemantics: true,
                  child: title,
                ),
                if (view.subtitle.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  // A node of its own, read after the heading: what changes
                  // while the state lasts (the minutes left, the count) is
                  // not announced by itself. A value of the heading would be
                  // read before it on Android.
                  Semantics(
                    container: true,
                    child: Text(
                      view.subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: p.muted,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (open != null) ...[
            const SizedBox(width: 10),
            SymbolIcon(Symbol.chevronRight, size: 16, color: p.muted),
          ],
        ],
      ),
    );
    if (open != null) {
      // The whole top row takes a tap, a click and the keyboard, through a
      // layer under its words that a screen reader does not see: for it
      // the heading is the button. A node of the row's own (the focus of
      // an InkWell around it) would hold the line under the heading, and
      // Android would read that line first again.
      head = Stack(
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: InkWell(
                borderRadius: BorderRadius.circular(9),
                onTap: open,
                onHover: (over) => setState(() => _hover = over),
              ),
            ),
          ),
          _SeeThrough(child: head),
        ],
      );
    }
    final gap = SizedBox(height: compact && !phone ? 2 : 6);
    final stop = view.stopLabel;
    final summary = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: phone ? 14 : 15,
        vertical: compact && !phone ? 8 : 12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          head,
          if (view.fraction != null) ...[
            gap,
            Meter(
              fraction: view.fraction!,
              line: '',
              label: view.barLabel ?? view.title,
            ),
          ],
          for (final note in view.notes) ...[
            gap,
            Text(
              note,
              style: TextStyle(fontSize: 12, height: 1.4, color: p.muted),
            ),
          ],
          if (view.alert case final alert?) ...[
            gap,
            // A failure is announced once, when it appears.
            Semantics(
              liveRegion: true,
              child: Text(
                alert,
                style: TextStyle(fontSize: 12, height: 1.4, color: p.danger),
              ),
            ),
          ],
          if (stop != null) ...[
            gap,
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                label: stop,
                kind: AppButtonKind.stopLink,
                onPressed: view.onStop,
              ),
            ),
          ],
        ],
      ),
    );
    final files = showFiles && !phone ? view.files : null;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border.all(color: p.line),
        borderRadius: BorderRadius.circular(13),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            summary,
            if (files != null) _Manifest(files: files, s: s),
          ],
        ),
      ),
    );
  }
}

/// Lets a pointer that lands on [child] go on to what lies under it too:
/// the words of the card's top row are touched, and so is the layer under
/// them that takes the tap.
class _SeeThrough extends SingleChildRenderObjectWidget {
  const _SeeThrough({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSeeThrough();
}

class _RenderSeeThrough extends RenderProxyBox {
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    super.hitTest(result, position: position);
    return false;
  }
}

/// The files of a result inside the card of a computer's window, as the
/// design's `.dh-manifest`.
class _Manifest extends StatelessWidget {
  const _Manifest({required this.files, required this.s});

  final ActivityFiles files;
  final Strings s;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 12, 15, 5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              // `h3 span { font-weight: 480 }`: the size part is lighter.
              child: Text.rich(
                TextSpan(
                  text: s.files(files.count),
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                    color: p.muted,
                  ),
                  children: [
                    TextSpan(
                      text: ' · ${s.size(files.bytes)}',
                      style: const TextStyle(fontWeight: FontWeight.w400),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            for (final file in files.files)
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 40),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      FileTile(file.name, size: 28),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          file.name,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.35,
                            fontWeight: FontWeight.w500,
                            color: p.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        s.size(file.bytes),
                        style: TextStyle(fontSize: 12, color: p.muted),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The foot of a phone's home: a problem, and under it the Activity card;
/// with no card, one line that says whether to choose a device or that all
/// is ready. Under a problem it never says it is ready.
class StatusArea extends StatelessWidget {
  const StatusArea({super.key, required this.app, required this.send});

  final AppController app;
  final SendController send;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = app.strings;
    final view = activityOf(app, send);
    final receipt = receiptOf(
      app,
      send,
      folderName: (path) => folderShown(context, app, path),
      desktop: false,
    );
    final problem = app.problem;
    // Nothing that can be sent to is ticked.
    final idle = send.sendable.isEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (problem != null) ...[
          ProblemNote(problem, danger: true),
          const SizedBox(height: 8),
        ],
        // The line stands above the card, or instead of the idle line.
        if (receipt != null) ReceiptLine(receipt, desktop: false),
        if (view != null)
          ActivityCard(view: view, s: s)
        // A device that cannot receive does not also say it is ready; what
        // to choose first it still says.
        else if (receipt == null && (idle || problem == null))
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: p.line)),
            ),
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Semantics(
                liveRegion: true,
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: idle
                          ? BrandMark(size: 18, color: p.good)
                          : SymbolIcon(Symbol.wifi, size: 18, color: p.good),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        idle ? s.chooseDeviceFirst : s.ready,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          color: p.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A computer's Activity column, or its foot in a compact window: the
/// heading, the problem and the notifications hint, and the card, or a quiet
/// "No transfers yet". With [wide] the files of the last result are listed
/// in the card; in a compact window their number stands beside the heading.
class ActivityPane extends StatelessWidget {
  const ActivityPane({
    super.key,
    required this.app,
    required this.send,
    required this.wide,
  });

  final AppController app;
  final SendController send;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = app.strings;
    final view = activityOf(app, send);
    final receipt = receiptOf(
      app,
      send,
      folderName: (path) => path,
      desktop: true,
    );
    final problem = app.problem;
    final hint = app.hint;
    final heading = Semantics(
      header: true,
      child: Text(
        s.activity,
        style: TextStyle(
          fontSize: wide ? 30 : 17,
          fontWeight: FontWeight.w700,
          letterSpacing: wide ? -0.6 : -0.4,
          height: wide ? 1.15 : 1.2,
          color: p.ink,
        ),
      ),
    );
    final brief = receipt == null ? view?.files : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: heading),
            if (!wide && brief != null) ...[
              const SizedBox(width: 12),
              Text(
                s.files(brief.count),
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
            ],
          ],
        ),
        SizedBox(height: wide ? 14 : 6),
        if (problem != null) ...[
          ProblemNote(problem, danger: true),
          const SizedBox(height: 8),
        ],
        if (hint != null) ...[
          ProblemNote(hint, danger: false),
          const SizedBox(height: 8),
        ],
        // On a computer the line takes the card's place.
        if (receipt != null)
          ReceiptLine(receipt, desktop: true)
        else if (view != null)
          ActivityCard(view: view, s: s, compact: !wide, showFiles: wide)
        else
          DecoratedBox(
            decoration: BoxDecoration(
              color: p.surface,
              border: Border.all(color: p.line),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: SymbolIcon(
                      Symbol.activity,
                      size: 22,
                      color: p.muted,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.noTransfersYet,
                      style: TextStyle(fontSize: 13, color: p.muted),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
