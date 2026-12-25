import 'package:flutter/widgets.dart';

import 'symbols.dart';

/// The drawings of what is sent and of the devices: lines of one width
/// and one colour on a 24-unit grid, in the hand of the small icons of
/// the top bar ([Symbol]). The owner chose them on 2026-12-25 in place of
/// the pastel pictures of the cards and the glossy devices, which "look
/// old-fashioned" and did not fit the line icons beside them
/// (`docs/decisions.md`, "Cobalt, line icons and a list of devices").
enum LineArt {
  /// Two pages.
  files,

  /// Two speech bubbles.
  text,

  /// A picture with a play mark.
  media,

  /// A folder.
  folders,

  /// A page with a clock: the files that were made last.
  recent,

  /// A computer.
  laptop,
  phone,
  tablet,

  /// A laptop with a phone before it: a device whose type is not known.
  devices,
}

/// How wide the lines are at the most, in the grid's units: in a drawing
/// 24 large.
const double kLineArtStroke = 1.5;

/// How wide the lines of a drawing [size] large are, on the screen. They
/// do not grow with the drawing: a card's drawing, twice as large as an
/// icon of the top bar, has lines of nearly the same width, so the two
/// are of one hand. A line that grew with it was 3.4 wide in a card and
/// looked "thick" and without sharpness (the owner, 2026-12-25).
double lineArtStroke(double size) =>
    (1.1 + size * 0.02).clamp(1.5, 2.25).toDouble();

/// The air round a shape that lies in front, on the screen: the lines
/// behind it stop this far from its own.
double lineArtAir(double size) => lineArtStroke(size) * 0.9;

/// What a shape of a drawing is.
enum _As {
  /// A line.
  line,

  /// A line round a shape that hides what was drawn before it.
  front,

  /// Filled with the colour.
  solid,
}

class _Shape {
  const _Shape(this.path, [this.as = _As.line]);

  final Path path;
  final _As as;
}

Path _box(double x, double y, double w, double h, double r) => Path()
  ..addRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
  );

Path _disc(double cx, double cy, double r) =>
    Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r));

final Map<LineArt, List<_Shape>> _shapes = {
  LineArt.files: [
    _Shape(_box(4, 3.5, 11, 13.5, 2.2)),
    _Shape(
      svgPath(
        'M10.2 7h5.3l4 4v7.3a2.2 2.2 0 0 1-2.2 2.2h-7.1A2.2 2.2 0 0 1 8 18.3'
        'V9.2A2.2 2.2 0 0 1 10.2 7z',
      ),
      _As.front,
    ),
    _Shape(svgPath('M15.3 7.2v3.9h4M11.3 14.6h5M11.3 17.4h3')),
  ],
  LineArt.text: [
    _Shape(_box(3.5, 3.5, 12.5, 9, 2.4)),
    _Shape(
      svgPath(
        'M9.4 8.8h8.9a2.2 2.2 0 0 1 2.2 2.2v4.6a2.2 2.2 0 0 1-2.2 2.2h-4.9'
        'l-3.2 2.7v-2.7h-.8a2.2 2.2 0 0 1-2.2-2.2V11a2.2 2.2 0 0 1 2.2-2.2z',
      ),
      _As.front,
    ),
    _Shape(svgPath('M10.6 12.2h6.6M10.6 14.9h4')),
  ],
  LineArt.media: [
    _Shape(_box(3.5, 4.5, 15, 13, 2.4)),
    _Shape(_disc(8, 9.2, 1.45), _As.solid),
    _Shape(svgPath('M3.9 15.4l3.9-3.7 3.4 3.2')),
    _Shape(_disc(17.3, 16.7, 4.5), _As.front),
    _Shape(svgPath('M16.05 14.6v4.2l3.4-2.1z'), _As.solid),
  ],
  LineArt.folders: [
    _Shape(
      svgPath(
        'M3.5 7.2A2.2 2.2 0 0 1 5.7 5h3.4a2 2 0 0 1 1.6.8l1 1.4h6.6'
        'a2.2 2.2 0 0 1 2.2 2.2v8.4a2.2 2.2 0 0 1-2.2 2.2H5.7'
        'a2.2 2.2 0 0 1-2.2-2.2z',
      ),
    ),
    _Shape(svgPath('M3.8 10.7h16.4')),
  ],
  LineArt.recent: [
    _Shape(
      svgPath(
        'M6.2 3.5h6.3l4 4v10.8a2.2 2.2 0 0 1-2.2 2.2H6.2A2.2 2.2 0 0 1 4 18.3'
        'V5.7a2.2 2.2 0 0 1 2.2-2.2z',
      ),
    ),
    _Shape(svgPath('M12.3 3.7v4h4M7 11.5h4M7 14.5h2.5')),
    _Shape(_disc(16.8, 16.8, 4.6), _As.front),
    _Shape(svgPath('M16.8 14.6v2.4l1.5 1')),
  ],
  LineArt.laptop: [
    _Shape(_box(4.5, 5, 15, 10.5, 2)),
    _Shape(svgPath('M2.8 18.8h18.4')),
  ],
  LineArt.phone: [
    _Shape(_box(7, 2.8, 10, 18.4, 2.6)),
    _Shape(svgPath('M10.8 18.2h2.4')),
  ],
  LineArt.tablet: [
    _Shape(_box(4.5, 3.2, 15, 17.6, 2.6)),
    _Shape(svgPath('M10.6 17.8h2.8')),
  ],
  LineArt.devices: [
    _Shape(_box(2.5, 4.5, 14.5, 10, 2)),
    _Shape(svgPath('M1.5 18h10.5')),
    _Shape(_box(14.2, 9.3, 7.4, 12, 1.9), _As.front),
    _Shape(svgPath('M17.2 18.6h1.4')),
  ],
};

/// The box that holds everything [kind] draws, in its 24 units, without
/// the width of its lines.
@visibleForTesting
Rect lineArtBounds(LineArt kind) => _shapes[kind]!
    .map((shape) => shape.path.getBounds())
    .reduce((a, b) => a.expandToInclude(b));

/// Paints a drawing in one [color], scaled from its 24 units to the size
/// given. A shape that lies in front takes away what was drawn where it
/// is, so nothing shows through it, on any ground: on a card, on a
/// ticked row, on the page.
class LineArtPainter extends CustomPainter {
  const LineArtPainter(this.kind, this.color);

  final LineArt kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final shapes = _shapes[kind]!;
    final layered = shapes.any((shape) => shape.as == _As.front);
    if (layered) canvas.saveLayer(Offset.zero & size, Paint());
    canvas.save();
    final side = size.shortestSide;
    final scale = side / 24;
    canvas.scale(scale);
    // The widths are those of the screen, whatever the drawing's size.
    final wide = lineArtStroke(side) / scale;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = wide
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final solid = Paint()..color = color;
    final away = Paint()..blendMode = BlendMode.clear;
    // Takes away a band round the shape too: its line and the air.
    final awayRound = Paint()
      ..blendMode = BlendMode.clear
      ..style = PaintingStyle.stroke
      ..strokeWidth = wide + 2 * lineArtAir(side) / scale
      ..strokeJoin = StrokeJoin.round;
    for (final shape in shapes) {
      switch (shape.as) {
        case _As.line:
          canvas.drawPath(shape.path, line);
        case _As.front:
          canvas.drawPath(shape.path, away);
          canvas.drawPath(shape.path, awayRound);
          canvas.drawPath(shape.path, line);
        case _As.solid:
          canvas.drawPath(shape.path, solid);
      }
    }
    canvas.restore();
    if (layered) canvas.restore();
  }

  @override
  bool shouldRepaint(LineArtPainter old) =>
      old.kind != kind || old.color != color;
}

/// One of the drawings, [size] wide and high, in [color] (the colour of
/// the icons around it where none is given). It says nothing to a screen
/// reader: what it stands in has the words.
class LineArtIcon extends StatelessWidget {
  const LineArtIcon(this.kind, {super.key, this.size = 24, this.color});

  final LineArt kind;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: LineArtPainter(
          kind,
          color ?? IconTheme.of(context).color ?? const Color(0xFF131A2B),
        ),
      ),
    ),
  );
}
