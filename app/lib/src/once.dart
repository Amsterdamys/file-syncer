import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';

import 'design.dart';
import 'device_art.dart';

/// Something small that moves a single time when it appears and then
/// rests: [builder] gets how far it is, 0 to 1. Where the system asks for
/// less motion it is at its end from the start.
class Once extends StatefulWidget {
  const Once({super.key, required this.duration, required this.builder});

  final Duration duration;
  final Widget Function(BuildContext context, double t) builder;

  @override
  State<Once> createState() => _OnceState();
}

class _OnceState extends State<Once> with SingleTickerProviderStateMixin {
  late final _run = AnimationController(vsync: this, duration: widget.duration);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _run.value = 1;
    } else if (!_started) {
      _run.forward();
    }
    _started = true;
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _run,
    builder: (context, _) => widget.builder(context, _run.value),
  );
}

/// What stands on Home while no device is added: this device ([own]), a
/// way of dots, and a device of the other kind. When it appears the dots
/// light up one after another from here to there, and the other device
/// with the last of them. Only to look at.
class DevicesMeet extends StatelessWidget {
  const DevicesMeet(this.own, {super.key});

  final DeviceType own;

  static const int _dots = 5;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ExcludeSemantics(
      child: Once(
        duration: const Duration(milliseconds: 900),
        builder: (context, t) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DeviceArt(own, width: 60),
            const SizedBox(width: 6),
            for (var i = 0; i < _dots; i++)
              Container(
                width: 5,
                height: 5,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  // Each has its own sixth of the way.
                  color: Color.lerp(
                    p.line,
                    p.accent,
                    Curves.easeOutCubic.transform(
                      (t * (_dots + 1) - i).clamp(0.0, 1.0),
                    ),
                  ),
                ),
              ),
            const SizedBox(width: 6),
            DeviceArt(
              own == DeviceType.pc ? DeviceType.phone : DeviceType.pc,
              width: 60,
              away: t < _dots / (_dots + 1),
            ),
          ],
        ),
      ),
    );
  }
}
