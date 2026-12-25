import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';

import 'design.dart';
import 'line_art.dart';

/// The drawing a device of [type] is shown with: a phone, a tablet, a
/// laptop for a computer, and a laptop with a phone before it for a
/// device whose type is not known.
LineArt deviceLineArt(DeviceType type) => switch (type) {
  DeviceType.phone => LineArt.phone,
  DeviceType.tablet => LineArt.tablet,
  DeviceType.pc => LineArt.laptop,
  DeviceType.unknown => LineArt.devices,
};

/// The picture of a device of [type]: its line drawing ([LineArt]) in the
/// accent, in the middle of a box [width] wide and two thirds of that
/// high (the box the pictures before it had, so that what stands round it
/// keeps its place). A device that is not there ([away]) is drawn in the
/// quiet colour. It says nothing to a screen reader: what it stands in
/// has the words.
class DeviceArt extends StatelessWidget {
  const DeviceArt(this.type, {super.key, this.width = 72, this.away = false});

  final DeviceType type;
  final double width;
  final bool away;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      width: width,
      height: width * 2 / 3,
      child: Center(
        child: LineArtIcon(
          deviceLineArt(type),
          size: width * 2 / 3,
          color: away ? p.muted : p.accent,
        ),
      ),
    );
  }
}
