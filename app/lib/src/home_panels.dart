import 'dart:async';

import 'package:flutter/material.dart';

import 'package:screensync_protocol/protocol.dart';

import 'arrival_page.dart';
import 'circle_screens.dart';
import 'controller.dart';
import 'design.dart';
import 'send_controller.dart';
import 'send_runner.dart';
import 'sheets.dart';
import 'symbols.dart';

/// What kind of news a panel on home is, which decides its colour: files
/// going out, files coming in, something that waits or needs a look, and
/// an arrival that went well, for the moment it is said.
enum PanelTone { outgoing, incoming, held, good }

/// What one panel on home says, and what a tap on it does.
class HomePanelView {
  const HomePanelView({
    required this.id,
    required this.title,
    required this.tone,
    required this.symbol,
    this.meta = '',
    this.fraction,
    this.percent,
    this.onOpen,
    this.hint,
    this.counts = false,
  });

  /// Which panel it is: `sending`, `receiving`, `approval`, `waiting`,
  /// `unsent`, `arrival`, `notice`. Its key on the screen is
  /// `panel-<id>`.
  final String id;
  final String title;
  final PanelTone tone;
  final Symbol symbol;

  /// The line under the title (under the bar, when there is one).
  final String meta;

  /// How far the files are, when that is known: the bar, and the same as
  /// a percentage beside the title.
  final double? fraction;
  final String? percent;

  /// What a tap does; without it the panel only says something.
  final VoidCallback? onOpen;

  /// What the tap does, for a screen reader.
  final String? hint;

  /// Its [meta] counts time down: home asks again every second.
  final bool counts;
}

/// Whether a result that ended [at] is still news: there is one, and it
/// is newer than what was shown long enough (`resultsGoneAt`).
bool _isNews(AppController app, DateTime? at) {
  if (at == null) return false;
  final gone = app.resultsGoneAt;
  return gone == null || at.isAfter(gone);
}

/// How many files of [view] are on no device they were meant for, counted
/// once for each such device; for a text, one for each device.
int unsentCount(SendView view) {
  var count = 0;
  for (final row in view.devices) {
    if (row.stage != DeviceStage.failed) continue;
    final result = row.result;
    final missing = result == null ? 0 : result.total - result.sent;
    count += missing < 1 ? 1 : missing;
  }
  return count < 1 ? 1 : count;
}

/// The panels home shows above the devices, the first to be looked at
/// first: what was said with no send behind it, the send that runs, the
/// files that come in, a send that needs the other device's yes, a send
/// that ended with something unsent, an arrival that did not all come,
/// the sends that wait for their devices, and an arrival that went well
/// for as long as the app keeps it (`AppController.resultStays`).
///
/// A send or an arrival that went well leaves nothing here. [composeText]
/// opens the box for a text, for one that was not sent; [stopWaiting]
/// asks whether to give up texts that wait, which have no page.
List<HomePanelView> homePanelsOf(
  AppController app,
  SendController send, {
  VoidCallback? composeText,
  VoidCallback? stopWaiting,
}) {
  final s = app.strings;
  final panels = <HomePanelView>[];
  String join(Iterable<String> parts) =>
      parts.where((part) => part.isNotEmpty).join(' · ');

  final notice = send.notice;
  if (notice != null) {
    panels.add(
      HomePanelView(
        id: 'notice',
        title: notice,
        tone: PanelTone.held,
        symbol: Symbol.alert,
        onOpen: send.dismissNotice,
        hint: s.close,
      ),
    );
  }

  final active = send.active;
  if (active != null) {
    final rows = active.devices;
    final row =
        rows.where((row) => row.stage == DeviceStage.underWay).firstOrNull ??
        rows.firstOrNull;
    final name = row?.name ?? active.target;
    final text = active.kind == OfferKind.text;
    final more = rows
        .where((other) => other != row && other.stage == DeviceStage.waiting)
        .length;
    final note = more > 0 ? s.moreDevices(more) : '';
    // A text has no page; and `showCurrent` opens the send in front only
    // when it is files.
    final open = !text && send.canShowCurrent ? send.showCurrent : null;
    if (row?.step == SendStage.asking) {
      panels.add(
        HomePanelView(
          id: 'approval',
          title: s.needsToAccept(name),
          meta: join([s.waitingForApproval, note]),
          tone: PanelTone.held,
          symbol: Symbol.clock,
          onOpen: open,
          hint: s.showDetails,
        ),
      );
    } else {
      // Only what was measured: no bar before the first bytes, no time
      // before the speed is known.
      final progress = text ? null : row?.progress;
      panels.add(
        HomePanelView(
          id: 'sending',
          title: text ? s.sendingTextTo(name) : s.sendingTo(name),
          meta: join([
            if (text) s.textMessage,
            if (progress != null) s.bytesLeft(progress.total - progress.done),
            if (progress?.left case final left?) s.etaShort(left),
            note,
          ]),
          tone: PanelTone.outgoing,
          symbol: Symbol.arrowUp,
          fraction: progress?.fraction,
          percent: progress == null
              ? null
              : s.percent(progress.done, progress.total),
          onOpen: open,
          hint: s.showDetails,
        ),
      );
    }
  }

  final incoming = app.incoming;
  if (incoming != null) {
    final progress = app.receivingProgress;
    panels.add(
      HomePanelView(
        id: 'receiving',
        title: s.receivingFrom(incoming.from),
        meta: join([
          if (progress != null) s.bytesLeft(progress.total - progress.done),
          if (progress?.left case final left?) s.etaShort(left),
        ]),
        tone: PanelTone.incoming,
        symbol: Symbol.arrowDown,
        fraction: progress?.fraction,
        percent: progress == null
            ? null
            : s.percent(progress.done, progress.total),
        onOpen: app.canShowArrival ? app.showArrival : null,
        hint: s.showDetails,
      ),
    );
  }

  final unsent = send.undelivered;
  if (unsent != null) {
    final text = unsent.kind == OfferKind.text;
    panels.add(
      HomePanelView(
        id: 'unsent',
        title: s.deliveryIncomplete,
        meta: text ? s.textUnsentReview : s.unsentReview(unsentCount(unsent)),
        tone: PanelTone.held,
        symbol: Symbol.alert,
        onOpen: text
            ? () {
                send.dismissUndelivered();
                composeText?.call();
              }
            : (send.canShowUndelivered ? send.showUndelivered : null),
        hint: s.showDetails,
      ),
    );
  }

  final arrived = app.lastArrival;
  final arrivedNews =
      arrived != null && incoming == null && _isNews(app, arrived.ended);
  if (arrivedNews && !arrived.ok) {
    panels.add(
      HomePanelView(
        id: 'arrival',
        title: arrivalHeading(arrived, s),
        meta: join([
          s.fromDevice(arrived.from),
          s.savedCount(arrived.saved, arrived.count),
        ]),
        tone: PanelTone.held,
        symbol: Symbol.alert,
        onOpen: app.canShowLastArrival ? app.showLastArrival : null,
        hint: s.showDetails,
      ),
    );
  }

  final waiting = send.waitingApart;
  if (waiting != null) {
    final everyBusy = waiting.targets.every(waiting.busy.contains);
    final clock = s.clock(waiting.left);
    panels.add(
      HomePanelView(
        id: 'waiting',
        title: s.waitingFor(s.names(waiting.targets)),
        meta: join([
          everyBusy ? s.busyLeft(clock) : s.leftToReconnect(clock),
          if (waiting.count > 1) s.sendsWaiting(waiting.count),
        ]),
        tone: PanelTone.held,
        symbol: Symbol.clock,
        onOpen: send.canShowWaiting ? send.showWaiting : stopWaiting,
        hint: send.canShowWaiting ? s.showDetails : s.stopAllWaiting,
        counts: true,
      ),
    );
  }

  if (arrivedNews && arrived.ok) {
    panels.add(
      HomePanelView(
        id: 'arrival',
        title: arrivalHeading(arrived, s),
        meta: s.fromDevice(arrived.from),
        tone: PanelTone.good,
        symbol: Symbol.check,
        onOpen: app.canShowLastArrival ? app.showLastArrival : null,
        hint: s.showDetails,
      ),
    );
  }
  return panels;
}

/// How many panels home shows at most; the rest is behind **View all N
/// transfers**.
const int kHomePanelsShown = 2;

/// How many panels [HomePanels] would show now: what the devices under
/// them make room for.
int homePanelCount(AppController app, SendController send) {
  final count = homePanelsOf(app, send).length;
  return count > kHomePanelsShown ? kHomePanelsShown : count;
}

/// What stands above the devices on home: a problem of this device, one
/// at a time, and the panels of what runs, waits or needs a look
/// ([homePanelsOf]): at most [kHomePanelsShown], and a line that opens
/// the next one when there are more. Nothing at all when there is nothing
/// to say.
///
/// On a roomy computer window ([sideBySide]) two panels stand beside each
/// other; elsewhere one under the other. [compact] closes them up, as a
/// computer's small window has them.
class HomePanels extends StatefulWidget {
  const HomePanels({
    super.key,
    required this.app,
    required this.send,
    this.composeText,
    this.compact = false,
    this.sideBySide = false,
    this.hints = true,
  });

  final AppController app;
  final SendController send;

  /// Opens the box for a text; for a text that was not sent.
  final VoidCallback? composeText;
  final bool compact;
  final bool sideBySide;

  /// Whether a hint (`AppController.hint`) has the strip when there is no
  /// problem. A phone has it in its settings instead.
  final bool hints;

  @override
  State<HomePanels> createState() => _HomePanelsState();
}

class _HomePanelsState extends State<HomePanels> {
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  /// While a panel counts time down, home asks again every second.
  void _count(bool counts) {
    if (counts == (_tick != null)) return;
    _tick?.cancel();
    _tick = counts
        ? Timer.periodic(const Duration(seconds: 1), (_) {
            if (mounted) setState(() {});
          })
        : null;
  }

  Future<void> _stopWaiting() async {
    final s = widget.app.strings;
    final waiting = widget.send.waitingApart;
    if (waiting == null) return;
    final yes = await confirmBox(
      context,
      s: s,
      title: s.stopWaitingTitle,
      text: s.stopWaitingText(s.names(waiting.targets)),
      action: s.stopAllWaiting,
      danger: true,
    );
    if (yes) widget.send.cancelWaiting();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.app, widget.send]),
    builder: (context, _) => LayoutBuilder(
      builder: (context, box) => _panels(context, box.maxWidth),
    ),
  );

  Widget _panels(BuildContext context, double width) {
    final s = widget.app.strings;
    final all = homePanelsOf(
      widget.app,
      widget.send,
      composeText: widget.composeText,
      stopWaiting: _stopWaiting,
    );
    _count(all.any((panel) => panel.counts));
    final shown = all.take(kHomePanelsShown).toList();
    final problem = widget.app.problem;
    final strip = problem ?? (widget.hints ? widget.app.hint : null);
    if (shown.isEmpty && strip == null) return const SizedBox.shrink();
    final gap = widget.compact ? 6.0 : 9.0;
    final beside = widget.sideBySide && shown.length == 2;
    final panels = [
      for (final view in shown)
        HomePanel(
          key: ValueKey('panel-${view.id}'),
          view: view,
          width: beside ? (width - 15) / 2 : width,
          compact: widget.compact,
        ),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (strip != null)
          Padding(
            padding: EdgeInsets.only(bottom: shown.isEmpty ? 0 : gap),
            child: ProblemStrip(strip),
          ),
        if (beside)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: panels[0]),
                const SizedBox(width: 15),
                Expanded(child: panels[1]),
              ],
            ),
          )
        else
          for (final (i, panel) in panels.indexed) ...[
            if (i > 0) SizedBox(height: gap),
            panel,
          ],
        if (all.length > kHomePanelsShown)
          Center(
            child: TextButton(
              key: const ValueKey('panels-more'),
              onPressed: all[kHomePanelsShown].onOpen,
              style: TextButton.styleFrom(
                foregroundColor: Palette.of(context).accent,
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle:
                    (Theme.of(context).textTheme.labelLarge ??
                            const TextStyle())
                        .copyWith(fontSize: 14, fontWeight: FontWeight.w600),
              ),
              child: Text(
                s.viewAllTransfers(all.length),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }
}

/// One panel, as the design's `.livePanel`: a round sign, the title with
/// the percentage beside it, a thin bar, a line under it, and a chevron
/// when a tap opens something. One button for a screen reader, which
/// hears the title, how far it is and the line, and is told when the
/// title changes, not at every step of the bar.
class HomePanel extends StatefulWidget {
  const HomePanel({
    super.key,
    required this.view,
    required this.width,
    this.compact = false,
  });

  final HomePanelView view;

  /// How wide it is: it decides from this what stands beside what.
  final double width;
  final bool compact;

  @override
  State<HomePanel> createState() => _HomePanelState();
}

class _HomePanelState extends State<HomePanel> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final light = Theme.of(context).brightness == Brightness.light;
    final (Color tone, Color on) = switch (view.tone) {
      PanelTone.outgoing => (p.outgoing, p.onOutgoing),
      PanelTone.incoming => (p.incoming, p.onIncoming),
      // The design's own amber on a light screen; on a dark one the
      // warning colour, with dark words.
      PanelTone.held =>
        light
            ? (const Color(0xFF875012), const Color(0xFFFFFFFF))
            : (p.warning, const Color(0xFF2A1A05)),
      PanelTone.good =>
        light
            ? (p.good, const Color(0xFFFFFFFF))
            : (p.good, const Color(0xFF05261C)),
    };
    final open = view.onOpen;
    final ring =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final held = view.fraction == null;
    final titleStyle = TextStyle(
      fontSize: phone ? 15 : 16,
      height: 1.25,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.4,
      color: on,
    );
    final percentStyle = TextStyle(
      fontSize: 18,
      height: 1.2,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.55,
      color: on,
    );
    final padLeft = phone ? 12.0 : 15.0;
    final between = phone ? 9.0 : 12.0;
    // The room the words have beside the round sign and the chevron.
    // Where the longest word of the title does not fit beside the
    // percentage, as with large text, the percentage stands under it;
    // where it still does not fit, the sign makes way too.
    var room =
        widget.width -
        padLeft -
        12 -
        36 -
        between -
        (open == null ? 0 : between + 18);
    final percentWide = view.percent == null
        ? 0.0
        : textWidths(context, view.percent!, percentStyle).line + 6;
    final sign = wordsFit(context, view.title, titleStyle, room);
    if (!sign) room += 36 + between;
    final percentBeside = wordsFit(
      context,
      view.title,
      titleStyle,
      room - percentWide,
    );
    final copy = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(view.title, style: titleStyle)),
            if (view.percent case final percent? when percentBeside) ...[
              const SizedBox(width: 6),
              Text(percent, style: percentStyle),
            ],
          ],
        ),
        if (view.percent case final percent? when !percentBeside)
          Text(percent, style: percentStyle),
        if (view.fraction case final fraction?) ...[
          SizedBox(height: widget.compact ? 4 : 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Container(
              key: const ValueKey('panel-bar'),
              height: 6,
              color: on.withValues(alpha: 0.3),
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                widthFactor: fraction.clamp(0.0, 1.0),
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: on,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ),
        ],
        if (view.meta.isNotEmpty) ...[
          SizedBox(height: held ? 3 : (widget.compact ? 4 : 6)),
          Text(
            view.meta,
            style: TextStyle(
              fontSize: phone ? 12.5 : 13,
              height: 1.3,
              letterSpacing: -0.15,
              color: on,
            ),
          ),
        ],
      ],
    );
    final body = Padding(
      padding: phone
          ? const EdgeInsets.all(12)
          : EdgeInsets.fromLTRB(
              15,
              widget.compact ? 8 : 14,
              12,
              widget.compact ? 8 : 14,
            ),
      child: Row(
        children: [
          if (sign) ...[
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: on, shape: BoxShape.circle),
              child: SymbolIcon(view.symbol, size: 21, color: tone),
            ),
            SizedBox(width: between),
          ],
          Expanded(child: copy),
          if (open != null) ...[
            SizedBox(width: phone ? 9 : 12),
            SymbolIcon(Symbol.chevronRight, size: 18, color: on),
          ],
        ],
      ),
    );
    return MergeSemantics(
      child: Semantics(
        button: open != null,
        // Told when it appears and when its title changes, not at every
        // step of a bar or a clock.
        liveRegion: view.fraction == null && !view.counts,
        label: view.title,
        value: [?view.percent, if (view.meta.isNotEmpty) view.meta].join(' · '),
        hint: open == null ? null : view.hint,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Tide.deviceRadius),
            boxShadow: [
              BoxShadow(
                color: tone.withValues(alpha: 0.35),
                blurRadius: 13,
                spreadRadius: -8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Material(
            color: tone,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Tide.deviceRadius),
              side: ring ? BorderSide(color: p.ink, width: 2) : BorderSide.none,
            ),
            clipBehavior: Clip.antiAlias,
            child: open == null
                ? ExcludeSemantics(child: body)
                : InkWell(
                    onTap: open,
                    onFocusChange: (focused) =>
                        setState(() => _focused = focused),
                    child: ExcludeSemantics(child: body),
                  ),
          ),
        ),
      ),
    );
  }
}

/// What keeps this device from receiving, or a hint about it, across the
/// top of home: an amber strip with a sign and the words. The design has
/// no place for it; the owner agreed to this one (docs/decisions.md,
/// "Tide: Home").
class ProblemStrip extends StatelessWidget {
  const ProblemStrip(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final style = TextStyle(
      fontSize: 13,
      height: 1.4,
      fontWeight: FontWeight.w500,
      color: p.warningTileInk,
    );
    final sign = SymbolIcon(Symbol.alert, size: 17, color: p.warningTileInk);
    final words = Text(text, style: style);
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        key: const ValueKey('problem-strip'),
        decoration: BoxDecoration(
          color: p.warningTile,
          border: Border.all(color: p.warningTileLine),
          borderRadius: BorderRadius.circular(Tide.smallRadius),
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            // Where a word would not fit beside the sign, as with very
            // large text in a narrow window, the sign stands above the
            // words: no word is cut in two.
            final longest = textWidths(context, text, style).word;
            if (longest > box.maxWidth - 24 - 17 - 8) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ExcludeSemantics(child: sign),
                    const SizedBox(height: 4),
                    words,
                  ],
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: ExcludeSemantics(child: sign),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: words),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
