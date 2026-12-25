import 'package:flutter/material.dart';

import 'design.dart';
import 'line_art.dart';
import 'symbols.dart';

/// The line pictures of what can be sent, in one colour, from the design
/// before "V03 Soft Colors" (`prototype/art.js`): a folder with a file in
/// it, two speech bubbles, a stack of pages. The four cards of Home have
/// pictures of their own, in their own colours: [ActionArt].
enum SendArtKind { filesAndFolders, text, files, media }

/// How wide the lines of a picture are, in its 64 units.
const double kSendArtStroke = 2.65;

/// One shape of a picture: its outline, and what it is filled with.
enum _Fill { none, back, face, ground }

class _Shape {
  const _Shape(this.path, [this.fill = _Fill.none]);

  final Path path;
  final _Fill fill;
}

Path _rounded(double x, double y, double w, double h, double r) => Path()
  ..addRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
  );

/// [path] turned by [degrees] round ([cx], [cy]), as SVG's `rotate`.
Path _turned(Path path, double degrees, double cx, double cy) {
  final turn = Matrix4.identity()
    ..translateByDouble(cx, cy, 0, 1)
    ..rotateZ(degrees * 3.141592653589793 / 180)
    ..translateByDouble(-cx, -cy, 0, 1);
  return path.transform(turn.storage);
}

final Map<SendArtKind, List<_Shape>> _shapes = {
  // The folder's back, a sheet standing in it, the folder's front.
  SendArtKind.filesAndFolders: [
    _Shape(
      svgPath('M6 47V17a5 5 0 0 1 5-5h13l6 6h19a5 5 0 0 1 5 5v21'),
      _Fill.back,
    ),
    _Shape(_turned(_rounded(14, 13, 31, 32, 4), 9, 29, 28), _Fill.ground),
    _Shape(svgPath('m21 20 14 2')),
    _Shape(
      svgPath(
        'M6 46V30a4 4 0 0 1 4-4h45c2.6 0 4.2 2.1 3.7 4.6L55 48'
        'c-.8 3.5-2.6 5-6.2 5H13c-4 0-7-3-7-7Z',
      ),
      _Fill.face,
    ),
    _Shape(svgPath('M15 35h11')),
  ],
  // A bubble behind, a bubble in front with two lines of writing.
  SendArtKind.text: [
    _Shape(
      svgPath(
        'M21 33a9 9 0 0 1 9-9h19a9 9 0 0 1 9 9v10c0 2.5-1 5-3 6.7l1.4 6.3'
        '-9.7-5H30a9 9 0 0 1-9-9Z',
      ),
      _Fill.back,
    ),
    _Shape(
      svgPath(
        'M6 21a10 10 0 0 1 10-10h21a10 10 0 0 1 10 10v11a10 10 0 0 1-10 10'
        'H20L8 49l2.3-9A10 10 0 0 1 6 32Z',
      ),
      _Fill.face,
    ),
    _Shape(svgPath('M16 23h21M16 31h13')),
  ],
  // A page behind, a page in front with its corner folded.
  SendArtKind.files: [
    _Shape(_rounded(11, 15, 33, 41, 5), _Fill.back),
    _Shape(
      svgPath('M24 8h17l12 12v22q0 6-6 6H24q-5 0-5-5V13q0-5 5-5Z'),
      _Fill.face,
    ),
    _Shape(svgPath('M40 9v8a4 4 0 0 0 4 4h8M27 28h17m-17 8h11')),
  ],
  // A photo with its sun and hills, and a play mark in front of it.
  SendArtKind.media: [
    _Shape(_rounded(6, 10, 46, 37, 6), _Fill.face),
    _Shape(
      Path()..addOval(Rect.fromCircle(center: Offset(19, 22), radius: 3.6)),
    ),
    _Shape(svgPath('M7 40l12-10 8 7 6-5 4 3')),
    _Shape(
      Path()..addOval(Rect.fromCircle(center: Offset(44, 43), radius: 14)),
      _Fill.back,
    ),
    _Shape(svgPath('M40 36.5v13l10.5-6.5Z'), _Fill.ground),
  ],
};

/// The box that holds everything [kind] draws, in the picture's 64 units,
/// without the width of its lines.
@visibleForTesting
Rect sendArtBounds(SendArtKind kind) => _shapes[kind]!
    .map((shape) => shape.path.getBounds())
    .reduce((a, b) => a.expandToInclude(b));

/// Paints a picture, scaled from its 64 units to the size given: lines in
/// [color], and two flat fills mixed from it and the [ground].
class SendArtPainter extends CustomPainter {
  const SendArtPainter(this.kind, this.color, this.ground);

  final SendArtKind kind;
  final Color color;
  final Color ground;

  /// The front shape's fill, and that of the one behind it.
  Color get face => Color.lerp(ground, color, 0.06)!;
  Color get back => Color.lerp(ground, color, 0.28)!;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.shortestSide / 64);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = kSendArtStroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final shape in _shapes[kind]!) {
      final fill = switch (shape.fill) {
        _Fill.none => null,
        _Fill.back => back,
        _Fill.face => face,
        _Fill.ground => ground,
      };
      if (fill != null) canvas.drawPath(shape.path, Paint()..color = fill);
      canvas.drawPath(shape.path, line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SendArtPainter old) =>
      old.kind != kind || old.color != color || old.ground != ground;
}

/// A picture of what can be sent, [size] wide and high, its lines in
/// [color]. Its fills are mixed from that colour and the [ground], which
/// is what cards lie on unless it is given. It says nothing to a screen
/// reader: what it stands in has the words.
class SendArt extends StatelessWidget {
  const SendArt(
    this.kind, {
    super.key,
    this.size = 64,
    required this.color,
    this.ground,
  });

  /// A folder with a file in it.
  const SendArt.filesAndFolders({
    super.key,
    this.size = 64,
    required this.color,
    this.ground,
  }) : kind = SendArtKind.filesAndFolders;

  /// The same folder, where it stands for a folder alone.
  const SendArt.folder({
    super.key,
    this.size = 64,
    required this.color,
    this.ground,
  }) : kind = SendArtKind.filesAndFolders;

  /// Two speech bubbles: **Text**.
  const SendArt.text({
    super.key,
    this.size = 64,
    required this.color,
    this.ground,
  }) : kind = SendArtKind.text;

  /// A photo with a play mark: photos and videos.
  const SendArt.media({
    super.key,
    this.size = 64,
    required this.color,
    this.ground,
  }) : kind = SendArtKind.media;

  /// A stack of pages: files alone.
  const SendArt.files({
    super.key,
    this.size = 64,
    required this.color,
    this.ground,
  }) : kind = SendArtKind.files;

  final SendArtKind kind;
  final double size;
  final Color color;
  final Color? ground;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: SendArtPainter(
          kind,
          color,
          ground ?? Palette.of(context).surface,
        ),
      ),
    ),
  );
}

/// What the cards of Home send, in the order they stand in.
enum ActionKind {
  recent(LineArt.recent),
  files(LineArt.files),
  text(LineArt.text),
  media(LineArt.media),
  folders(LineArt.folders);

  const ActionKind(this.drawing);

  /// Its line drawing.
  final LineArt drawing;
}

/// The picture of one of Home's cards, [size] wide and high: a line
/// drawing in the accent ([LineArt]), the same hand and the same colour
/// for all of them. It says nothing to a screen reader: the card has the
/// words.
class ActionArt extends StatelessWidget {
  const ActionArt(this.kind, {super.key, this.size = 54});

  final ActionKind kind;
  final double size;

  @override
  Widget build(BuildContext context) =>
      LineArtIcon(kind.drawing, size: size, color: Palette.of(context).accent);
}
