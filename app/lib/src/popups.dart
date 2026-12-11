import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'arrival_page.dart';
import 'controller.dart';
import 'send_controller.dart';
import 'send_page.dart';
import 'sheets.dart';
import 'transfer_parts.dart';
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
    _timer = Timer(kPopupSettle, () => _steady = true);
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
  Widget build(BuildContext context) => widget.builder(context, _late);
}

/// Puts the popups on the screen, over whatever [child] (the app's home)
/// and the pages above it show, and takes them away again: the popup of a
/// send for as long as [SendController.shown] has something to show, the
/// page of an arrival for as long as [AppController.arrival] has, and
/// the popup of an update for as long as [Updater.shown] has. The one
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
  Route<void>? _sending;
  Route<void>? _arriving;
  Route<void>? _updating;

  @override
  void initState() {
    super.initState();
    widget.send.addListener(_sync);
    widget.app.addListener(_sync);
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
      widget.app.addListener(_sync);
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
    widget.updater?.removeListener(_sync);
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
      open: () => pageRoute<void>(
        context,
        builder: (_) => SendPage(app: widget.app, send: widget.send),
      ),
    );
    _arriving = _put(
      navigator,
      _arriving,
      wanted: widget.app.arrival != null,
      open: () => pageRoute<void>(
        context,
        builder: (context) => ArrivalPage(
          app: widget.app,
          folderName: (path) =>
              folderShown(context, widget.app, path, home: widget.home),
        ),
      ),
    );
    final updater = widget.updater;
    _updating = _put(
      navigator,
      _updating,
      wanted: updater?.shown != null,
      // A page on a phone, a box on a computer.
      open: () => Device.phoneOf(context)
          ? pageRoute<void>(
              context,
              builder: (_) => UpdatePopup(app: widget.app, updater: updater!),
            )
          : panelRoute<void>(
              context,
              dismissible: false,
              builder: (_) => UpdatePopup(app: widget.app, updater: updater!),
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
  }) {
    if (wanted && route == null) {
      final opened = open();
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
