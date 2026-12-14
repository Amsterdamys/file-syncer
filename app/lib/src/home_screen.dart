import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;

import 'compose_page.dart';
import 'help_page.dart';
import 'home_panels.dart';
import 'circle_screens.dart';
import 'controller.dart';
import 'design.dart';
import 'joiner.dart';
import 'l10n.dart';
import 'parts.dart';
import 'phone_settings.dart';
import 'phone_shell.dart';
import 'popups.dart';
import 'recipients.dart';
import 'send_controller.dart';
import 'symbols.dart';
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
    _checkAccess();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // The user may be coming back from the system's settings.
    _checkAccess();
    // And the chosen device may be somewhere else by now.
    widget.send.cameToFront();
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

  /// What is chosen is listed on a page; nothing is sent before the user
  /// says so there.
  Future<void> _sendFiles() => chooseFilesToSend(widget.app, widget.send);
  Future<void> _sendFolder() => chooseFolderToSend(widget.app, widget.send);
  Future<void> _sendMedia() => chooseMediaToSend(widget.app, widget.send);

  Future<void> _sendText() async {
    final targets = widget.send.targets;
    if (targets.isEmpty) return;
    // What the box shows now: a text that comes back while it is open
    // was not seen in it, and must not be lost with the one sent from it.
    final draft = widget.send.unsentText ?? '';
    final s = widget.app.strings;
    final text = await showComposer(
      context,
      s: s,
      recipients: [for (final device in targets) device.name],
      initial: draft,
    );
    if (text != null) await widget.send.sendText(text, draft: draft);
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
              spacing: 8,
              children: [
                AppearanceButton(app: widget.app),
                MastheadButton(
                  symbol: Symbol.help,
                  label: s.tutorialTitle,
                  onPressed: () => HelpPage.open(context, widget.app),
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
                listenable: Listenable.merge([widget.app, widget.send]),
                builder: (context, _) =>
                    _body(context, s, pad: pad, height: box.maxHeight),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// What runs or needs a look, the devices with their ticks, and the two
  /// cards at the foot (beside the devices on a phone held sideways).
  /// The page is as high as the screen at least, and scrolls where that
  /// is not enough; pulled down, it searches again.
  Widget _body(
    BuildContext context,
    Strings s, {
    required double pad,
    required double height,
  }) {
    final p = Palette.of(context);
    final send = widget.send;
    final canSend = send.sendable.isNotEmpty && !send.running;
    final size = MediaQuery.sizeOf(context);
    // No design for a phone held sideways: the cards stand beside the
    // devices, so that both are in view.
    final sideways = size.width >= 620 && size.height < 520;
    final panelCount = homePanelCount(widget.app, send);
    final devices = send.recipients.length;
    final panels = HomePanels(
      app: widget.app,
      send: send,
      // A phone says in its settings that notifications are off.
      hints: false,
    );
    final list = RecipientList(
      send: send,
      s: s,
      panels: panelCount,
      onAddDevice: () => showAddDevice(context, widget.app),
    );
    final shell = widget.app.shell;
    final actions = SendActions(
      s: s,
      folder: shell.sendsFolders,
      media: shell.sendsMedia,
      panels: panelCount,
      onFile: canSend ? _sendFiles : null,
      onFolder: canSend ? _sendFolder : null,
      onMedia: canSend ? _sendMedia : null,
      onText: canSend ? _sendText : null,
    );
    // The design's `.home`: more air with few devices, less under panels.
    final few = devices > 0 && devices <= 3 && panelCount == 0;
    final top = panelCount > 1 ? 13.0 : (panelCount == 1 ? 21.0 : 30.0);
    final strip = widget.app.problem != null;
    final head = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (panelCount > 0 || strip) ...[const SizedBox(height: 10), panels],
        SizedBox(height: top),
        if (sideways)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 125, child: list),
              const SizedBox(width: 22),
              Expanded(flex: 100, child: actions),
            ],
          )
        else
          list,
      ],
    );
    final foot = Padding(
      padding: EdgeInsets.only(top: panelCount > 0 ? 14 : 28),
      // With few devices a line parts the cards from them.
      child: few
          ? DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: p.line)),
              ),
              child: Padding(
                padding: const EdgeInsets.only(top: 26),
                child: actions,
              ),
            )
          : actions,
    );
    return PullToSearch(
      onSearch: send.search,
      child: SingleChildScrollView(
        // A page shorter than the screen can be pulled too.
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height),
          child: Padding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, 22),
            child: Column(
              // The cards stand at the foot of the screen.
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [head, if (!sideways) foot],
            ),
          ),
        ),
      ),
    );
  }
}

/// The pull that searches again: the whole [child] comes down with the
/// finger, as a web page does, stays down a little under the turning sign
/// while the search runs, and goes back when it has ended.
///
/// The pull may start on the page or on anything that scrolls inside it
/// once that is at its top; nothing inside stretches or glows by itself.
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

  /// How far down the page stands for a pull of [_pull].
  double get _pulled => math.min(PullToSearch.most, _pull * 0.6);

  bool _seen(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    var pull = _pull;
    var dragging = _dragging;
    var search = false;
    if (n is OverscrollNotification &&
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
    return NotificationListener<ScrollNotification>(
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
    );
  }
}
