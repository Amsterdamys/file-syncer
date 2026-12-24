import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'controller.dart';
import 'link_page.dart';
import 'send_controller.dart';
import 'send_page.dart';
import 'sheets.dart';
import 'transfers_page.dart';
import 'update_parts.dart';
import 'updater.dart';

/// How long buttons that have just appeared wait before they act: the
/// buttons of a popup that opened by itself, and those that took the
/// place of the list's. A tap that was on its way to what stood there a
/// moment ago (a second tap on **Send**) must not stop a transfer.
const kPopupSettle = Duration(milliseconds: 600);

/// Hands its [builder] a way to make a button's action wait: the action
/// does nothing until what is shown has stood for [kPopupSettle]. When
/// [mark] changes, what is shown counts as new and the wait starts again.
class Steady extends StatefulWidget {
  const Steady({super.key, required this.mark, required this.builder});

  final Object mark;
  final Widget Function(
    BuildContext context,
    VoidCallback Function(VoidCallback act) late,
  )
  builder;

  @override
  State<Steady> createState() => _SteadyState();
}

class _SteadyState extends State<Steady> {
  Timer? _timer;
  bool _steady = false;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  @override
  void didUpdateWidget(Steady old) {
    super.didUpdateWidget(old);
    if (old.mark != widget.mark) _wait();
  }

  void _wait() {
    _steady = false;
    _timer?.cancel();
    // What stands under it is told ([LeaveScope]): built anew.
    _timer = Timer(kPopupSettle, () {
      if (mounted) setState(() => _steady = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  VoidCallback _late(VoidCallback act) => () {
    if (_steady) act();
  };

  @override
  Widget build(BuildContext context) => _SteadyScope(
    steady: _steady,
    child: Builder(builder: (context) => widget.builder(context, _late)),
  );
}

/// Tells what stands under a [Steady] whether the page has settled.
class _SteadyScope extends InheritedWidget {
  const _SteadyScope({required this.steady, required super.child});

  final bool steady;

  /// Whether the page [context] is on has settled; `true` where no
  /// [Steady] stands above.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SteadyScope>()?.steady ??
      true;

  @override
  bool updateShouldNotify(_SteadyScope old) => old.steady != steady;
}

/// Keeps what a page showed on the screen while the page goes. A page
/// that a controller owns shows nothing as soon as the controller has
/// nothing for it; taken away by the system (a swipe from the edge,
/// Android's Back) it slides out for a moment longer, and would slide out
/// empty. Around the page in its route, it draws the page from then on
/// as it was at that moment ([LeavingState.hold]).
class Leaving extends StatefulWidget {
  const Leaving({super.key, required this.child});

  final Widget child;

  /// The one around the page [context] is on; `null` when there is none.
  static LeavingState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<LeavingState>();

  @override
  State<Leaving> createState() => LeavingState();
}

class LeavingState extends State<Leaving> {
  final _picture = SnapshotController();

  /// From the next frame on the page is drawn as that frame shows it,
  /// whatever it turns into.
  void hold() => _picture.allowSnapshotting = true;

  @override
  void dispose() {
    _picture.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
    controller: _picture,
    // What cannot be drawn into a picture (a film) is drawn as it is.
    mode: SnapshotMode.permissive,
    child: widget.child,
  );
}

/// The way back out of a page that a controller owns, by the system's
/// own means: Android's Back, and the swipe from the edge of an iPhone or
/// iPad. [onLeave] is what the page's own way back does; it tells the
/// controller.
///
/// A page that [leaves] by it is taken away by the system itself, so the
/// swipe works and Android shows the page behind while its Back gesture
/// is held; [onLeave] is called a frame later, when a [Leaving] around
/// the page holds what it showed. A page that does not leave (a step
/// back inside it, one of two things it shows put away) stays: [onLeave]
/// alone is called. So does a page that has not settled yet under a
/// [Steady], and the only page there is.
class LeaveScope extends StatelessWidget {
  const LeaveScope({
    super.key,
    required this.onLeave,
    this.leaves = true,
    required this.child,
  });

  final VoidCallback onLeave;
  final bool leaves;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final behind = !(ModalRoute.of(context)?.isFirst ?? true);
    return PopScope(
      canPop: leaves && behind && _SteadyScope.of(context),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) return onLeave();
        final leaving = Leaving.maybeOf(context);
        if (leaving == null) return onLeave();
        leaving.hold();
        WidgetsBinding.instance
          ..addPostFrameCallback((_) => onLeave())
          ..ensureVisualUpdate();
      },
      child: child,
    );
  }
}

/// Puts the pages on the screen, over whatever [child] (the app's home)
/// and the pages above it show, and takes them away again: the review of
/// the chosen files while [SendController.shown] is a list; the page that
/// follows what travels (`TransfersPage`) for as long as there is a send
/// that was made to show, or [AppController.arrival] has an arrival, or
/// both; the page of sharing by link while `LinkShare.shown` says so; and
/// the popup of an update for as long as [Updater.shown] has one. The one
/// that came last lies on top.
///
/// A popup does not go by a tap beside it: only its own buttons, through
/// the controllers, close it.
class PopupHost extends StatefulWidget {
  const PopupHost({
    super.key,
    required this.app,
    required this.send,
    this.updater,
    this.home = '',
    required this.child,
  });

  final AppController app;
  final SendController send;

  /// Looks for newer versions; `null` on a device that has no updates
  /// from inside the app (an iPhone, an iPad).
  final Updater? updater;

  /// The user's home folder on a computer, to write folders short.
  final String home;
  final Widget child;

  @override
  State<PopupHost> createState() => _PopupHostState();
}

class _PopupHostState extends State<PopupHost> {
  Route<void>? _reviewing;
  Route<void>? _following;
  Route<void>? _linking;
  Route<void>? _updating;

  @override
  void initState() {
    super.initState();
    widget.send.addListener(_sync);
    widget.app.addListener(_sync);
    widget.app.links?.addListener(_sync);
    widget.updater?.addListener(_sync);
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
      old.app.links?.removeListener(_sync);
      widget.app.addListener(_sync);
      widget.app.links?.addListener(_sync);
    }
    if (old.updater != widget.updater) {
      old.updater?.removeListener(_sync);
      widget.updater?.addListener(_sync);
    }
  }

  @override
  void dispose() {
    widget.send.removeListener(_sync);
    widget.app.removeListener(_sync);
    widget.app.links?.removeListener(_sync);
    widget.updater?.removeListener(_sync);
    super.dispose();
  }

  /// Pages the system took away while they were still wanted: those that
  /// are looked at again after the frame, and those whose frame is over.
  final _leaving = <Route<void>>{};
  final _ripe = <Route<void>>{};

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
    final shown = widget.send.shown;
    final reviewing = shown != null && shown.phase == SendPhase.choosing;
    final following =
        (shown != null && !reviewing) || widget.app.arrival != null;
    // At Send the review turns into the page that follows the send: that
    // page is there before the review is taken away, so home is not seen
    // in between.
    if (following) {
      _following = _put(
        navigator,
        _following,
        wanted: true,
        open: () => pageRoute<void>(
          context,
          builder: (_) => Leaving(
            child: TransfersPage(
              app: widget.app,
              send: widget.send,
              home: widget.home,
            ),
          ),
        ),
        under: reviewing ? null : _reviewing,
      );
    }
    // Files that go from the review into a link: its page takes the
    // review's place in the same way.
    final links = widget.app.links;
    _linking = _put(
      navigator,
      _linking,
      wanted: links?.shown ?? false,
      open: () => pageRoute<void>(
        context,
        builder: (_) => Leaving(
          child: LinkPage(app: widget.app, links: links!),
        ),
      ),
      under: reviewing ? null : _reviewing,
    );
    _reviewing = _put(
      navigator,
      _reviewing,
      wanted: reviewing,
      open: () => pageRoute<void>(
        context,
        builder: (_) => Leaving(
          child: SendPage(app: widget.app, send: widget.send),
        ),
      ),
    );
    if (!following) {
      _following = _put(
        navigator,
        _following,
        wanted: false,
        open: () => throw StateError('not wanted'),
      );
    }
    final updater = widget.updater;
    _updating = _put(
      navigator,
      _updating,
      wanted: updater?.shown != null,
      // A page in the frame, on a phone and in a computer's window.
      open: () => pageRoute<void>(
        context,
        builder: (_) => Leaving(
          child: UpdatePopup(app: widget.app, updater: updater!),
        ),
      ),
    );
  }

  /// Opens a popup that is [wanted] and not there, takes away one that is
  /// there and not wanted; gives back what is on the screen then.
  Route<void>? _put(
    NavigatorState navigator,
    Route<void>? route, {
    required bool wanted,
    required Route<void> Function() open,
    Route<void>? under,
  }) {
    // Taken away by the system (a swipe, Android's Back), and still
    // wanted. The page's controller hears of it a frame later
    // ([LeaveScope]) and has nothing for it then, as a rule. When it
    // still has (a second thing came onto the page as it went), the page
    // is opened again: looked at once more after this frame.
    if (wanted && route != null && !route.isActive) {
      if (!_ripe.contains(route)) {
        if (_leaving.add(route)) {
          final gone = route;
          WidgetsBinding.instance
            ..addPostFrameCallback((_) {
              _leaving.remove(gone);
              if (!mounted) return;
              _ripe.add(gone);
              _sync();
              _ripe.remove(gone);
            })
            ..ensureVisualUpdate();
        }
        return route;
      }
      route = null;
    }
    if (wanted && route == null) {
      final opened = open();
      // In the place of [under], which is about to go: nothing shows
      // through while the one takes the other's place.
      if (under != null && under.isActive) {
        navigator.replace(oldRoute: under, newRoute: opened);
      } else {
        navigator.push(opened);
      }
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
