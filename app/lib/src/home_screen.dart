import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show HitTestResult;
import 'package:flutter/rendering.dart' show RenderMetaData, ScrollDirection;
import 'package:flutter/scheduler.dart';

import 'compose_page.dart';
import 'activity_page.dart';
import 'home_panels.dart';
import 'circle_screens.dart';
import 'controller.dart';
import 'design.dart';
import 'fit_column.dart';
import 'joiner.dart';
import 'l10n.dart';
import 'link_page.dart';
import 'parts.dart';
import 'phone_settings.dart';
import 'phone_shell.dart';
import 'popups.dart';
import 'home_sync_line.dart';
import 'recipients.dart';
import 'send_controller.dart';
import 'shared_panel.dart';
import 'shell.dart';
import 'symbols.dart';
import 'sync_parts.dart';
import 'updater.dart';
import 'widgets.dart';

/// The phone's one screen: where to send, the two things to send, and how
/// things stand.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.app,
    required this.send,
    required this.joiner,
    required this.hasAccess,
    required this.askAccess,
    this.updater,
  });

  final AppController app;
  final SendController send;

  /// Adds this phone to the user's other devices, with the six digits that
  /// one of them shows.
  final Joiner joiner;

  /// Looks for newer versions of the app; `null` on a device that has no
  /// updates from inside the app (an iPhone, an iPad).
  final Updater? updater;

  /// Whether the app may read and write the phone's files.
  final Future<bool> Function() hasAccess;

  /// Takes the user to where they can allow it.
  final Future<void> Function() askAccess;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  bool? _hasAccess; // null until checked

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // While the app is on the screen, the devices are looked for again
    // every so often: nothing else brings news of them.
    widget.send.onScreen(onScreenIn(WidgetsBinding.instance.lifecycleState));
    widget.send.addListener(_sharedText);
    // A text the app was started with may be there already.
    WidgetsBinding.instance.addPostFrameCallback((_) => _sharedText());
    _checkAccess();
  }

  @override
  void didUpdateWidget(HomeScreen old) {
    super.didUpdateWidget(old);
    if (old.send != widget.send) {
      old.send.removeListener(_sharedText);
      widget.send.addListener(_sharedText);
    }
  }

  @override
  void dispose() {
    widget.send.removeListener(_sharedText);
    _activityButton.dispose();
    WidgetsBinding.instance.removeObserver(this);
    widget.send.onScreen(false);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    widget.send.onScreen(onScreenIn(state));
    if (state != AppLifecycleState.resumed) return;
    // The user may be coming back from the system's settings.
    _checkAccess();
    // And the chosen device may be somewhere else by now.
    widget.send.cameToFront();
    // Home has opened again: the ticked devices stand first.
    widget.send.homeOpened();
    // And a day may have gone by since a newer version was looked for.
    widget.updater?.cameToFront();
  }

  Future<void> _checkAccess() async {
    final has = await widget.hasAccess();
    if (!mounted) return;
    setState(() => _hasAccess = has);
  }

  Future<void> _askAccess() async {
    await widget.askAccess();
    await _checkAccess();
  }

  /// Under so much room under the top bar, Home is laid out for a low
  /// screen.
  static const double _lowBelow = 640;

  /// What is chosen is listed on a page; nothing is sent before the user
  /// says so there.
  Future<void> _sendFiles() => chooseFilesToSend(widget.app, widget.send);
  Future<void> _sendFolder() => chooseFolderToSend(widget.app, widget.send);
  Future<void> _sendMedia() => chooseMediaToSend(widget.app, widget.send);
  Future<void> _sendRecent() =>
      chooseRecentToSend(context, widget.app, widget.send);

  /// Whether the box for texts is open.
  bool _composing = false;

  Future<void> _sendText() {
    // While the box is open the ticked devices are asked whether they
    // are there.
    widget.send.checkChosen();
    return _compose();
  }

  /// Opens the box for texts: with [shared], a text another app handed
  /// over, in it, or else with the text that was not sent. Nothing is
  /// sent before **Send** there.
  Future<void> _compose([String? shared]) async {
    final targets = widget.send.targets;
    if (targets.isEmpty || _composing) {
      // Not now: the text waits on Home.
      if (shared != null) unawaited(widget.send.share(Shared.text(shared)));
      return;
    }
    // What the box shows now: a text that comes back while it is open
    // was not seen in it, and must not be lost with the one sent from it.
    final draft = shared ?? widget.send.unsentText ?? '';
    final s = widget.app.strings;
    _composing = true;
    final String? text;
    try {
      text = await showComposer(
        context,
        s: s,
        recipients: [for (final device in targets) device.name],
        initial: draft,
      );
    } finally {
      _composing = false;
    }
    if (text != null) await widget.send.sendText(text, draft: draft);
  }

  /// A text another app handed over asks for the box for texts
  /// ([SendController.sharedText]): it opens with it, over whatever page
  /// is shown. While the box is open with another text, that one is not
  /// touched: the new text is held on Home.
  void _sharedText() {
    if (!mounted || widget.send.sharedText == null) return;
    // No page can be opened while the frame is being built.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _sharedText());
      return;
    }
    if (_composing) return widget.send.holdSharedText();
    final text = widget.send.takeSharedText();
    if (text != null) unawaited(_compose(text));
  }

  final _activityButton = FocusNode(debugLabel: 'Activity button');

  /// Opens Activity over Home, which stays as it is under it: the
  /// devices, their ticks and order, and where the list stands. Coming
  /// back puts the focus on the clock again when it was there: the
  /// clock was reached with a keyboard. After a tap the focus was not on
  /// it, and nothing is drawn as focused afterwards.
  Future<void> _openActivity() async {
    final focused = _activityButton.hasFocus;
    await ActivityScreen.open(context, widget.app, widget.send);
    if (focused && mounted) _activityButton.requestFocus();
  }

  void _openSettings() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PhoneSettings(
        app: widget.app,
        send: widget.send,
        joiner: widget.joiner,
        updater: widget.updater,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => PopupHost(
    app: widget.app,
    send: widget.send,
    updater: widget.updater,
    child: _page(context),
  );

  Widget _page(BuildContext context) => ListenableBuilder(
    listenable: widget.app,
    builder: (context, _) {
      final s = widget.app.strings;
      final p = Palette.of(context);
      return Scaffold(
        backgroundColor: p.paper,
        body: switch (_hasAccess) {
          null => Center(child: CircularProgressIndicator(color: p.accent)),
          false => IntroPage(
            emblem: SymbolIcon(Symbol.folder, size: 34, color: p.accent),
            title: s.accessTitle,
            text: s.needsAccess(phoneFolderShown(widget.app.settings.folder)),
            actions: [
              IntroAction(
                s.allowAccess,
                primary: true,
                symbol: Symbol.folder,
                onPressed: _askAccess,
              ),
            ],
          ),
          // Nothing else until the phone has its key: it reaches no
          // device without one. The key, once there, starts a search of
          // its own (`SendController`).
          true when !widget.app.hasKey => CircleSetup(
            app: widget.app,
            joiner: widget.joiner,
          ),
          // Home alone stands on the design's wash.
          true => PageGround(child: _home(context, s)),
        },
      );
    },
  );

  Widget _home(BuildContext context, Strings s) {
    final pad = pageGutter(context);
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Masthead(
            inset: pad,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              // Each button answers on 48 and is drawn 44: 8 between them.
              spacing: BarButton.gap(context, 8),
              children: [
                AppearanceButton(app: widget.app),
                MastheadButton(
                  key: const ValueKey('home-activity'),
                  symbol: Symbol.history,
                  label: s.activity,
                  focusNode: _activityButton,
                  onPressed: _openActivity,
                ),
                MastheadButton(
                  symbol: Symbol.settings,
                  label: s.settings,
                  onPressed: _openSettings,
                ),
              ],
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => ListenableBuilder(
                listenable: Listenable.merge([
                  widget.app,
                  widget.send,
                  ?widget.app.links,
                  ?AutoSyncScope.maybeOf(context)?.changes,
                ]),
                builder: (context, _) =>
                    _body(context, s, pad: pad, height: box.maxHeight),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// What runs or needs a look, the devices with their ticks, and the
  /// four cards at the foot (beside the devices on a phone held
  /// sideways). The cards stay at the foot: where the screen is too low
  /// for everything, the grid of devices shows fewer rows and scrolls
  /// inside itself. The page scrolls as a whole only where even one row
  /// has no room; pulled down, it searches again.
  Widget _body(
    BuildContext context,
    Strings s, {
    required double pad,
    required double height,
  }) {
    final send = widget.send;
    final canSend = send.sendable.isNotEmpty && !send.running;
    final size = MediaQuery.sizeOf(context);
    // No design for a phone held sideways: the cards stand beside the
    // devices, so that both are in view.
    final sideways = size.width >= 620 && size.height < 520;
    final panelCount = homePanelCount(
      widget.app,
      send,
      AutoSyncScope.maybeOf(context),
    );
    final recent = widget.app.shell.listsRecent;
    // A screen too low for two rows of devices over the cards at their
    // full height (an iPhone SE, a split screen): the cards and the room
    // around them are as under a panel, so that a row of devices and all
    // the cards are in view at once. With the card of recent files there
    // is one more to fit: as under two.
    final low = !sideways && height < _lowBelow;
    // The row of auto-sync stands at the foot, under the cards, where
    // there are devices, and not under a panel: there Home has no room
    // to give, and what runs comes first.
    final syncLine = panelCount > 0
        ? null
        : HomeSyncLine.of(context, widget.app, send);
    final lined = syncLine != null && send.recipients.isNotEmpty;
    // On a low screen the line is one more thing to fit, as the card of
    // recent files is: the cards are as under two panels.
    // With large text it is the same: the devices are short of the room
    // of a second row.
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    final tight = low || large
        ? math.max(panelCount, recent || lined ? 2 : 1)
        : panelCount;
    final panels = HomePanels(
      app: widget.app,
      send: send,
      // A phone says in its settings that notifications are off.
      hints: false,
    );
    final list = RecipientList(
      send: send,
      s: s,
      // On a low screen the five cards need the room: the tiles are as
      // low as under a panel.
      panels: low && recent ? math.max(panelCount, 1) : panelCount,
      onAddDevice: () => showAddDevice(context, widget.app),
    );
    final shell = widget.app.shell;
    final links = widget.app.links;
    final why = SendActions.cardsOff(send, s);
    final actions = SendActions(
      s: s,
      folder: shell.sendsFolders,
      media: shell.sendsMedia,
      recent: recent,
      panels: tight,
      onFile: canSend ? _sendFiles : null,
      onFolder: canSend ? _sendFolder : null,
      onMedia: canSend ? _sendMedia : null,
      onText: canSend ? _sendText : null,
      onRecent: canSend ? _sendRecent : null,
      onLink: links == null ? null : () => shareByLink(widget.app),
      off: why,
    );
    // What another app handed over stands in place of the cards until
    // the user says where it goes, or lets go of it.
    final held = send.held;
    final Widget what = held == null
        ? actions
        : SharedPanel(
            s: s,
            held: held,
            hint: send.sendable.isEmpty
                ? s.sharedChoose
                : (send.canReviewHeld ? null : s.sharedBusy),
            onReview: send.canReviewHeld ? send.reviewHeld : null,
            onCancel: send.dropHeld,
            onLink: links == null || held.files.isEmpty
                ? null
                : () => giveToLink(context, widget.app, send.takeHeld),
          );
    final strip = widget.app.problem != null;
    final above = panelCount > 0 || strip;
    // The design's `.home`: less air under panels, and with the card of
    // recent files, so that a second row of devices keeps its room on a
    // phone of the usual size.
    // The line of auto-sync is 44 more under the devices (40, and 4 for
    // a finger under it), and the devices give none of it: a phone as
    // large as a Pixel 8 shows two rows of three with 5 to 10 to spare,
    // and the line about their order grows by as much while a tile is
    // moved (with less, the second row went away under the finger). So
    // with the line there is the air of a Home under two panels above
    // and under, and none between the line and the heading but the
    // line's own: 13 + 22 + 9 = 44.
    final (top, air, foot) = switch (tight) {
      _ when large && lined => (4.0, 6.0, 8.0),
      0 when !recent && !lined => (23.0, 22.0, 22.0),
      0 when !recent => (10.0, 22.0, 13.0),
      0 => (16.0, 16.0, 16.0),
      1 => (16.0, 16.0, 14.0),
      _ => (10.0, 10.0, 13.0),
    };
    // The line that says why the cards are off takes its room from the
    // air over the heading: a tick moves no row of the devices.
    final between = why == null || send.held != null
        ? air
        : math.max(2.0, air - SendActions.offRoom(context));
    // What stands at the foot: the cards (or what another app handed
    // over), and under them the row of auto-sync.
    final footed = lined
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [what, const SizedBox(height: 10), syncLine],
          )
        : what;
    final Widget content;
    if (sideways) {
      // The cards stand beside the devices, and the page scrolls.
      content = ConstrainedBox(
        constraints: BoxConstraints(minHeight: height - foot),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (above) ...[const SizedBox(height: 10), panels],
            SizedBox(height: top),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 125, child: list),
                const SizedBox(width: 22),
                Expanded(flex: 100, child: footed),
              ],
            ),
          ],
        ),
      );
    } else {
      // The cards stand at the foot of the screen and stay there: the
      // list of devices gives way first, and scrolls inside its grid.
      // Only where even one row of devices has no room does the page
      // scroll as a whole.
      final before = <Widget>[
        if (above) ...[const SizedBox(height: 10), panels],
        SizedBox(height: top),
      ];
      content = FitColumn(
        extent: height - foot,
        flex: before.length,
        anchorLast: true,
        children: [
          ...before,
          list,
          Padding(
            padding: EdgeInsets.only(top: between),
            child: footed,
          ),
        ],
      );
    }
    return PullToSearch(
      onSearch: send.search,
      child: SingleChildScrollView(
        // A page shorter than the screen can be pulled too.
        physics: const AlwaysScrollableScrollPhysics(),
        child: Padding(
          padding: EdgeInsets.fromLTRB(pad, 0, pad, foot),
          child: content,
        ),
      ),
    );
  }
}

/// The pull that searches again: the whole [child] comes down with the
/// finger, as a web page does, stays down a little under the turning sign
/// while the search runs, and goes back when it has ended.
///
/// The pull may start anywhere on the page but on the devices
/// ([NoPull]): a swipe down that starts there scrolls their list, or
/// does nothing, and never searches. Nothing inside stretches or glows
/// by itself.
class PullToSearch extends StatefulWidget {
  const PullToSearch({super.key, required this.onSearch, required this.child});

  final Future<void> Function() onSearch;
  final Widget child;

  /// How far the page stays down while the search runs.
  static const double held = 64;

  /// How far it can be pulled at most.
  static const double most = 160;

  @override
  State<PullToSearch> createState() => _PullToSearchState();
}

class _PullToSearchState extends State<PullToSearch> {
  /// How far the finger has pulled past the top.
  double _pull = 0;
  bool _dragging = false;
  bool _searching = false;

  /// Whether the finger that is down came down on a part that does not
  /// pull ([NoPull]).
  bool _barred = false;

  void _down(PointerDownEvent event) {
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, event.position, event.viewId);
    _barred = result.path.any((entry) {
      final target = entry.target;
      return target is RenderMetaData && target.metaData is NoPull;
    });
  }

  /// How far down the page stands for a pull of [_pull].
  double get _pulled => math.min(PullToSearch.most, _pull * 0.6);

  bool _seen(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    var pull = _pull;
    var dragging = _dragging;
    var search = false;
    if (n is OverscrollNotification &&
        !_barred &&
        n.dragDetails != null &&
        n.overscroll < 0 &&
        n.metrics.extentBefore == 0) {
      pull -= n.overscroll;
      dragging = true;
    } else if (n is ScrollUpdateNotification &&
        n.dragDetails != null &&
        pull > 0 &&
        (n.scrollDelta ?? 0) > 0) {
      pull = math.max(0, pull - n.scrollDelta!);
    } else if (n is ScrollEndNotification ||
        (n is UserScrollNotification && n.direction == ScrollDirection.idle)) {
      // Let go far enough down: the search starts in this same moment, so
      // the page goes straight to where it waits and never to the top
      // first.
      search = dragging && _pulled >= PullToSearch.held && !_searching;
      pull = 0;
      dragging = false;
    }
    if (pull != _pull || dragging != _dragging || search) {
      setState(() {
        _pull = pull;
        _dragging = dragging;
        if (search) _searching = true;
      });
      if (search) unawaited(_search());
    }
    return false;
  }

  Future<void> _search() async {
    try {
      await widget.onSearch();
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final down = _dragging ? _pulled : (_searching ? PullToSearch.held : 0.0);
    return Listener(
      onPointerDown: _down,
      child: NotificationListener<ScrollNotification>(
        onNotification: _seen,
        child: ScrollConfiguration(
          // The same on every system: the page moves, not its parts.
          behavior: ScrollConfiguration.of(
            context,
          ).copyWith(overscroll: false, physics: const ClampingScrollPhysics()),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: down),
            duration: _dragging
                ? Duration.zero
                : const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            builder: (context, at, child) {
              final shown = math.max(0.0, at);
              return Stack(
                children: [
                  // The sign stands in the room the page leaves: it fills
                  // as the page is pulled, and turns while the search runs.
                  if (shown > 6)
                    Positioned(
                      top: (shown - 28) / 2,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Opacity(
                          opacity: math.min(1, shown / PullToSearch.held),
                          child: SizedBox(
                            width: 28,
                            height: 28,
                            child: ExcludeSemantics(
                              child: CircularProgressIndicator(
                                key: const ValueKey('pull-sign'),
                                strokeWidth: 3,
                                color: p.accent,
                                value: _searching && !_dragging
                                    ? null
                                    : math.min(1, shown / PullToSearch.held),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Transform.translate(offset: Offset(0, shown), child: child),
                ],
              );
            },
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
