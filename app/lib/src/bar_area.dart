import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// What a double-click on the bars of the window does, for all the pages
/// under it: on a Mac it makes the window as large as the screen allows,
/// and small again, as a double-click on the system's own title bar does.
/// The app's bar stands right under that one, in the same colour, and the
/// two read as one. `null` where the system's bar is told apart (Windows)
/// and where there is no window (a phone).
class WindowBar extends InheritedWidget {
  const WindowBar({
    super.key,
    required this.onDoubleClick,
    required super.child,
  });

  final VoidCallback? onDoubleClick;

  static VoidCallback? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WindowBar>()?.onDoubleClick;

  @override
  bool updateShouldNotify(WindowBar old) => old.onDoubleClick != onDoubleClick;
}

/// A bar at the top of a window's page, with [child] in it: a double-click
/// that hits none of its buttons does what [WindowBar] says. What only
/// shows something there (the app's name, a page's title) stands in an
/// [IgnorePointer], so that a click on it is one on the bar.
///
/// It listens to the clicks by itself rather than as a gesture: a gesture
/// for two clicks would make each button of the bar wait for a second one.
class BarArea extends StatefulWidget {
  const BarArea({super.key, required this.child});

  final Widget child;

  @override
  State<BarArea> createState() => _BarAreaState();
}

class _BarAreaState extends State<BarArea> {
  /// How soon the second click has to come: what a Mac is set to at first.
  static const _within = Duration(milliseconds: 500);

  /// How far from the first it may be.
  static const double _near = 8;

  Timer? _waiting;
  Offset? _first;
  int? _pressed;

  void _forget() {
    _waiting?.cancel();
    _first = null;
  }

  void _down(PointerDownEvent event) {
    _pressed = event.buttons == kPrimaryButton ? event.pointer : null;
    if (_pressed == null) _forget();
  }

  void _up(PointerUpEvent event, VoidCallback act) {
    if (event.pointer != _pressed) return;
    final first = _first;
    _forget();
    if (first != null && (event.position - first).distance <= _near) {
      return act();
    }
    _first = event.position;
    _waiting = Timer(_within, () => _first = null);
  }

  @override
  void dispose() {
    _waiting?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final act = WindowBar.of(context);
    if (act == null) return widget.child;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerUp: (event) => _up(event, act),
          ),
        ),
        widget.child,
      ],
    );
  }
}
