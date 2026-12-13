import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;

import 'compose_page.dart';
import 'activity.dart';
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
import 'tutorial_page.dart';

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

  /// The chosen files are listed in a popup; nothing is sent before the
  /// user says so there.
  Future<void> _sendFiles() async {
    final picked = await widget.app.shell.chooseFiles(widget.app.strings);
    if (picked.isNotEmpty) await widget.send.prepare(picked);
  }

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
            emblem: SymbolIcon(Symbol.folder, size: 30, color: p.accent),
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
          true => _home(context, s),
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
                MastheadButton(
                  symbol: Symbol.help,
                  label: s.tutorialTitle,
                  onPressed: () => TutorialPage.open(context, widget.app),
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

  /// A body shorter than this scrolls as a whole, and the rows do not
  /// scroll inside their card.
  static const double _scrollsBelow = 430;

  /// The devices with their ticks, the two actions under them (beside
  /// them on a phone held sideways), and how things stand at the foot.
  Widget _body(
    BuildContext context,
    Strings s, {
    required double pad,
    required double height,
  }) {
    final send = widget.send;
    final canSend = send.sendable.isNotEmpty && !send.running;
    final size = MediaQuery.sizeOf(context);
    final sideways = size.width >= 620 && size.shortestSide < 600;
    // About what the heading, two rows and the actions need, at this
    // text size; what is left is for the status. When even a little
    // status does not fit, the page scrolls as a whole.
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 3.0);
    final narrow = size.width < 345;
    final rows = send.recipients;
    // With no rows the card is the empty one, as tall as a few rows; a
    // search adds a line under the card, and so does the link to search
    // again, which stands under any rows.
    final extra = (rows.isEmpty ? 260 * scale : 34) + (send.searching ? 34 : 0);
    // Where a word of the two actions would not fit beside the other, they
    // stand one under the other.
    final stacked = SendActions.phoneStacks(context, s, size.width - 2 * pad);
    final needed =
        extra +
        22 +
        (80 + 2 * (narrow ? 58 : 64)) * scale +
        14 +
        (narrow ? 84 : 108) * scale * (stacked ? 2 : 1) +
        (stacked ? 10 : 0);
    final whole = sideways
        ? height < _scrollsBelow
        : height < math.max(_scrollsBelow, needed + 72);
    final list = RecipientList(send: send, s: s);
    final actions = SendActions(
      s: s,
      onFile: canSend ? _sendFiles : null,
      onText: canSend ? _sendText : null,
    );
    final Widget top = sideways
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 125, child: list),
              const SizedBox(width: 22),
              Expanded(
                flex: 100,
                child: Padding(
                  padding: const EdgeInsets.only(top: 56),
                  child: actions,
                ),
              ),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              whole ? list : Flexible(child: list),
              const SizedBox(height: 14),
              actions,
            ],
          );
    final status = StatusArea(app: widget.app, send: send);
    // Pulled down, the page searches again, and says so until the search
    // has ended. The pull may start anywhere: on the page itself, or on
    // what scrolls inside it (the devices, the status) once that is at
    // its top.
    Widget pulls(Widget page) =>
        PullToSearch(onSearch: send.search, child: page);
    if (whole) {
      return pulls(
        SingleChildScrollView(
          // A page shorter than the screen can be pulled too.
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(pad, 22, pad, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              top,
              const SizedBox(height: 18),
              Padding(padding: const EdgeInsets.only(top: 12), child: status),
            ],
          ),
        ),
      );
    }
    // The page fills the screen and does not scroll: it stands in a
    // scroll view of exactly its height, for the pull alone.
    return pulls(
      SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: SizedBox(
          height: height,
          child: _fitted(pad, height, needed, top, status),
        ),
      ),
    );
  }

  /// The body of a screen that has room for it: the devices and the
  /// actions at the top, the status at the foot.
  Widget _fitted(
    double pad,
    double height,
    double needed,
    Widget top,
    Widget status,
  ) {
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 22, pad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Align(alignment: Alignment.topCenter, child: top),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: math.min(height / 3, height - needed),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(top: 12, bottom: 16),
              child: status,
            ),
          ),
        ],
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
    final down = _dragging
        ? _pulled
        : (_searching ? PullToSearch.held : 0.0);
    return NotificationListener<ScrollNotification>(
      onNotification: _seen,
      child: ScrollConfiguration(
        // The same on every system: the page moves, not its parts.
        behavior: ScrollConfiguration.of(context).copyWith(
          overscroll: false,
          physics: const ClampingScrollPhysics(),
        ),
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
