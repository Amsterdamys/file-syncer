import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';

import 'symbols.dart';

/// The four pictures a device is shown with, from the design "V03 Soft
/// Colors" (`assets/device-*.svg`): a phone, a tablet, a monitor for a
/// PC, and a monitor with a phone before it for a device whose type is
/// not known.
enum DeviceArtKind {
  phone,
  tablet,
  monitor,
  generic;

  /// The picture of a device of [type].
  static DeviceArtKind of(DeviceType type) => switch (type) {
    DeviceType.phone => phone,
    DeviceType.tablet => tablet,
    DeviceType.pc => monitor,
    DeviceType.unknown => generic,
  };
}

/// The colours of the pictures on a light or a dark screen
/// (`styles.json` and `styles-dark.json`, `artwork.deviceTones`): the
/// violet of the screens from [deep] over [mid] to [light], and what
/// stands around the phone of the generic picture ([halo], the colour of
/// the tile it lies on). The frames are the same in both.
@immutable
class DevicePaints {
  const DevicePaints({
    required this.deep,
    required this.mid,
    required this.light,
    required this.halo,
  });

  final Color deep;
  final Color mid;
  final Color light;
  final Color halo;

  static DevicePaints of(Brightness brightness) =>
      brightness == Brightness.dark ? _dark : _light;

  static const _light = DevicePaints(
    deep: Color(0xFF392977),
    mid: Color(0xFF8452CE),
    light: Color(0xFFD5C5FF),
    halo: Color(0xFFFFFFFF),
  );

  static const _dark = DevicePaints(
    deep: Color(0xFF543395),
    mid: Color(0xFFA578ED),
    light: Color(0xFFDFD1FF),
    halo: Color(0xFF222131),
  );

  /// The frame of a device, and the line around it.
  static const Color frame = Color(0xFF1A2032);
  static const Color frameLine = Color(0xFF74798E);

  /// The metal of a monitor's foot and chin, from its top to its bottom.
  static const List<Color> metal = [
    Color(0xFF74778C),
    Color(0xFFD2D6E6),
    Color(0xFF979BB0),
  ];
  static const List<double> metalStops = [0, 0.66, 1];
  static const Color metalLine = Color(0xFF83859B);
}

/// A device with a screen: its frame, the screen in it, and for a phone
/// the notch and the bar on the screen.
class _Body {
  const _Body(
    this.frame,
    this.frameRadius,
    this.screen,
    this.screenRadius, {
    this.notch,
    this.bar,
  });

  final Rect frame;
  final double frameRadius;
  final Rect screen;
  final double screenRadius;
  final Rect? notch;
  final Rect? bar;
}

const _phone = _Body(
  Rect.fromLTWH(33, 3, 30, 55),
  6,
  Rect.fromLTWH(35.2, 5.25, 25.6, 50.5),
  4,
  notch: Rect.fromLTWH(44, 6.2, 8, 2.6),
  bar: Rect.fromLTWH(43, 52.75, 10, 1.25),
);

const _tablet = _Body(
  Rect.fromLTWH(26, 3, 44, 55),
  5.8,
  Rect.fromLTWH(28.8, 5.8, 38.4, 49.4),
  3.5,
);

const _monitor = _Body(
  Rect.fromLTWH(12, 5, 72, 44),
  4,
  Rect.fromLTWH(14.3, 7.3, 67.4, 38),
  2,
);

/// The phone that stands before the monitor of the generic picture, and
/// the room that is kept clear around it.
const _smallPhone = _Body(
  Rect.fromLTWH(5, 19.5, 23, 40),
  6,
  Rect.fromLTWH(7.2, 21.75, 18.6, 35.5),
  4,
  notch: Rect.fromLTWH(12.5, 22.7, 8, 2.6),
  bar: Rect.fromLTWH(11.5, 54.25, 10, 1.25),
);
const _smallPhoneHalo = Rect.fromLTWH(3, 17, 27, 44);

/// How wide the soft shadow under each picture is, from its middle.
const Map<DeviceArtKind, double> _shadow = {
  DeviceArtKind.phone: 20,
  DeviceArtKind.tablet: 30,
  DeviceArtKind.monitor: 46,
  DeviceArtKind.generic: 46,
};

/// The box that holds everything [kind] draws but its shadow, in the
/// picture's 96 by 64 units, lines and all.
@visibleForTesting
Rect deviceArtBounds(DeviceArtKind kind) {
  Rect of(_Body body) => body.frame.inflate(0.55);
  return switch (kind) {
    DeviceArtKind.phone => of(_phone),
    DeviceArtKind.tablet => of(_tablet),
    DeviceArtKind.monitor => of(
      _monitor,
    ).expandToInclude(const Rect.fromLTRB(36, 42, 60, 57)),
    DeviceArtKind.generic =>
      of(_monitor)
          .expandToInclude(const Rect.fromLTRB(36, 42, 60, 57))
          .expandToInclude(_smallPhoneHalo),
  };
}

/// Paints the picture of a device, scaled from its 96 by 64 units to the
/// size given, as the design's drawings have it shape for shape: the
/// dark frame, the violet screen with its soft wave, a monitor's foot.
class DeviceArtPainter extends CustomPainter {
  const DeviceArtPainter(this.kind, this.paints);

  final DeviceArtKind kind;
  final DevicePaints paints;

  // The wave on a screen, in the screen's own 100 by 100 units.
  static final Path _silk = svgPath('M-6 85C34 78 26 15 105 6V100H-6Z');
  static final Path _shade = svgPath('M-3 93C43 79 51 25 106 39V106H-3Z');
  static final Path _glow = svgPath('M0 99C57 93 72 49 105 46V102H0');
  static final Path _thread = svgPath('M-2 67C28 64 41 10 106 7');
  static final Path _foot = svgPath('M43 42h10l1 12 6 2v1H36v-1l6-2Z');
  static final Path _chin = svgPath('M12 44h72v2q0 4-4 4H16q-4 0-4-4Z');

  /// A gradient across [box] from the point [from] to the point [to],
  /// each given in parts of the box, as SVG's `objectBoundingBox`.
  static ui.Gradient _across(
    Rect box,
    Offset from,
    Offset to,
    List<Color> colors,
    List<double> stops,
  ) => ui.Gradient.linear(
    Offset(box.left + from.dx * box.width, box.top + from.dy * box.height),
    Offset(box.left + to.dx * box.width, box.top + to.dy * box.height),
    colors,
    stops,
  );

  ui.Gradient _screenOver(Rect box) => _across(
    box,
    const Offset(0.1, 0),
    const Offset(0.85, 1),
    [paints.deep, paints.mid, paints.light],
    const [0, 0.55, 1],
  );

  ui.Gradient _metalOver(Rect box) => _across(
    box,
    Offset.zero,
    const Offset(0, 1),
    DevicePaints.metal,
    DevicePaints.metalStops,
  );

  void _shadowUnder(Canvas canvas) {
    final rx = _shadow[kind]!;
    const ry = 4.3;
    canvas.save();
    // A round shadow, made flat.
    canvas.translate(48, 59);
    canvas.scale(1, ry / rx);
    canvas.drawCircle(
      Offset.zero,
      rx,
      Paint()
        ..shader = ui.Gradient.radial(Offset.zero, rx, const [
          Color(0x38252341),
          Color(0x0024223E),
        ]),
    );
    canvas.restore();
  }

  void _body(Canvas canvas, _Body body) {
    final frame = RRect.fromRectAndRadius(
      body.frame,
      Radius.circular(body.frameRadius),
    );
    canvas.drawRRect(frame, Paint()..color = DevicePaints.frame);
    canvas.drawRRect(
      frame,
      Paint()
        ..color = DevicePaints.frameLine
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );
    final screen = body.screen;
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(screen, Radius.circular(body.screenRadius)),
    );
    // The screen's own units: 100 by 100, whatever its shape.
    canvas.translate(screen.left, screen.top);
    canvas.scale(screen.width / 100, screen.height / 100);
    const whole = Rect.fromLTWH(0, 0, 100, 100);
    canvas.drawRect(whole, Paint()..shader = _screenOver(whole));
    canvas.drawPath(
      _silk,
      Paint()
        ..shader = _across(
          _silk.getBounds(),
          const Offset(0, 0.2),
          const Offset(0.7, 0.85),
          [const Color(0xFFFFFFFF), paints.light, paints.mid],
          const [0, 0.57, 1],
        ),
    );
    canvas.drawPath(
      _shade,
      Paint()..color = paints.deep.withValues(alpha: 0.58),
    );
    canvas.saveLayer(null, Paint()..color = const Color(0xA3FFFFFF));
    canvas.drawPath(_glow, Paint()..shader = _screenOver(_glow.getBounds()));
    canvas.restore();
    canvas.drawPath(
      _thread,
      Paint()
        ..color = const Color(0x78FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
    canvas.restore();
    if (body.notch case final notch?) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(notch, const Radius.circular(1.3)),
        Paint()..color = DevicePaints.frame,
      );
    }
    if (body.bar case final bar?) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(bar, const Radius.circular(0.7)),
        Paint()..color = const Color(0xFFFFFFFF),
      );
    }
  }

  void _monitorOn(Canvas canvas) {
    canvas.drawPath(_foot, Paint()..shader = _metalOver(_foot.getBounds()));
    canvas.drawPath(
      _foot,
      Paint()
        ..color = DevicePaints.metalLine
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.65,
    );
    _body(canvas, _monitor);
    canvas.drawPath(_chin, Paint()..shader = _metalOver(_chin.getBounds()));
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    // Whole in the box given, in its middle.
    final scale = math.min(size.width / 96, size.height / 64);
    canvas.translate(
      (size.width - 96 * scale) / 2,
      (size.height - 64 * scale) / 2,
    );
    canvas.scale(scale);
    _shadowUnder(canvas);
    switch (kind) {
      case DeviceArtKind.phone:
        _body(canvas, _phone);
      case DeviceArtKind.tablet:
        _body(canvas, _tablet);
      case DeviceArtKind.monitor:
        _monitorOn(canvas);
      case DeviceArtKind.generic:
        _monitorOn(canvas);
        canvas.drawRRect(
          RRect.fromRectAndRadius(_smallPhoneHalo, const Radius.circular(6)),
          Paint()..color = paints.halo,
        );
        _body(canvas, _smallPhone);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(DeviceArtPainter old) =>
      old.kind != kind || !identical(old.paints, paints);
}

/// What takes near half of the colour out of the picture of a device that
/// is not there, as the design's `saturate(.55)`.
const ColorFilter _away = ColorFilter.matrix(<double>[
  0.6457, 0.3218, 0.0325, 0, 0, //
  0.0957, 0.8718, 0.0325, 0, 0, //
  0.0957, 0.3218, 0.5825, 0, 0, //
  0, 0, 0, 1, 0,
]);

/// The picture of a device of [type], [width] wide and two thirds of that
/// high (the design's 96 by 64), in the colours of the screen's look. A
/// device that is not there ([away]) is drawn paler. It says nothing to a
/// screen reader: what it stands in has the words.
class DeviceArt extends StatelessWidget {
  const DeviceArt(this.type, {super.key, this.width = 72, this.away = false});

  final DeviceType type;
  final double width;
  final bool away;

  @override
  Widget build(BuildContext context) {
    final picture = SizedBox(
      width: width,
      height: width * 2 / 3,
      child: CustomPaint(
        painter: DeviceArtPainter(
          DeviceArtKind.of(type),
          DevicePaints.of(Theme.of(context).brightness),
        ),
      ),
    );
    return ExcludeSemantics(
      child: away
          ? Opacity(
              opacity: 0.88,
              child: ColorFiltered(colorFilter: _away, child: picture),
            )
          : picture,
    );
  }
}
