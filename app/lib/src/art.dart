import 'package:flutter/material.dart';

import 'design.dart';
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
enum ActionKind { recent, files, text, media, folders }

/// The colours of one card's picture ("V03 Porcelain, soft colours",
/// `styles.json` and `styles-dark.json`, `artwork.actions`): its lines,
/// its front shape, the shape behind. Media has four more: its sun and
/// the sun's rim, the round badge and the play mark on it; recent files,
/// made after the design in the same hand, have the badge.
@immutable
class ActionPaints {
  const ActionPaints({
    required this.ink,
    required this.face,
    required this.back,
    this.sun = const Color(0x00000000),
    this.sunRim = const Color(0x00000000),
    this.badge = const Color(0x00000000),
    this.play = const Color(0x00000000),
  });

  final Color ink;
  final Color face;
  final Color back;
  final Color sun;
  final Color sunRim;
  final Color badge;
  final Color play;

  /// The colours of [kind]'s picture on a light or a dark screen.
  static ActionPaints of(ActionKind kind, Brightness brightness) =>
      (brightness == Brightness.dark ? _dark : _light)[kind]!;

  static const Map<ActionKind, ActionPaints> _light = {
    // Mint pages with a white clock.
    ActionKind.recent: ActionPaints(
      ink: Color(0xFF2E7671),
      face: Color(0xFFDDF5EF),
      back: Color(0xFF95D4C6),
      badge: Color(0xFFFFFFFF),
    ),
    // Blue pages.
    ActionKind.files: ActionPaints(
      ink: Color(0xFF40699E),
      face: Color(0xFFE0EEFF),
      back: Color(0xFFA6C7EC),
    ),
    // Lilac bubbles.
    ActionKind.text: ActionPaints(
      ink: Color(0xFF705299),
      face: Color(0xFFEEE5FF),
      back: Color(0xFFC8B5ED),
    ),
    // A sky, green hills, a sun, a white badge.
    ActionKind.media: ActionPaints(
      ink: Color(0xFF426782),
      face: Color(0xFFD8EDFB),
      back: Color(0xFF93C6A4),
      sun: Color(0xFFFFCF6C),
      sunRim: Color(0xFFC58C33),
      badge: Color(0xFFFFFFFF),
      play: Color(0xFF426782),
    ),
    // A butter-yellow folder.
    ActionKind.folders: ActionPaints(
      ink: Color(0xFF95691F),
      face: Color(0xFFFFE499),
      back: Color(0xFFEEC36E),
    ),
  };

  static const Map<ActionKind, ActionPaints> _dark = {
    ActionKind.recent: ActionPaints(
      ink: Color(0xFFAEEBDD),
      face: Color(0xFF2F5C5E),
      back: Color(0xFF4F8F86),
      badge: Color(0xFF274650),
    ),
    ActionKind.files: ActionPaints(
      ink: Color(0xFFB0D6FF),
      face: Color(0xFF424E74),
      back: Color(0xFF617AA5),
    ),
    ActionKind.text: ActionPaints(
      ink: Color(0xFFDFC7FF),
      face: Color(0xFF584575),
      back: Color(0xFF8061AA),
    ),
    ActionKind.media: ActionPaints(
      ink: Color(0xFFC0DDFA),
      face: Color(0xFF385778),
      back: Color(0xFF669D83),
      sun: Color(0xFFFFDA88),
      sunRim: Color(0xFFFFDA88),
      badge: Color(0xFF354466),
      play: Color(0xFFC0DDFA),
    ),
    ActionKind.folders: ActionPaints(
      ink: Color(0xFFFFDB90),
      face: Color(0xFF846136),
      back: Color(0xFFA57A43),
    ),
  };
}

/// What a shape of a card's picture is filled with, and the colour of its
/// line where that is not the picture's own.
enum _Part { line, back, face, sun, badge, play }

class _ActionShape {
  const _ActionShape(this.path, [this.part = _Part.line, this.stroke]);

  final Path path;
  final _Part part;

  /// How wide its line is; the picture's own ([kSendArtStroke]) unless
  /// given.
  final double? stroke;
}

Path _disc(double cx, double cy, double r) =>
    Path()..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r));

/// The design's own drawings (`assets/action-*.svg`), shape for shape;
/// the one of recent files is drawn after them: the pages of Files, with
/// a clock where Media has its play mark.
final Map<ActionKind, List<_ActionShape>> _actionShapes = {
  ActionKind.recent: [
    _ActionShape(_rounded(7, 14, 32, 40, 5), _Part.back),
    _ActionShape(
      svgPath('M20 7h17l12 12v22q0 6-6 6H20q-5 0-5-5V12q0-5 5-5Z'),
      _Part.face,
    ),
    _ActionShape(svgPath('M36 8v8a4 4 0 0 0 4 4h8M23 27h10')),
    _ActionShape(_disc(46, 45, 12.5), _Part.badge),
    _ActionShape(svgPath('M46 38v7.2l5 3')),
  ],
  ActionKind.files: [
    _ActionShape(_rounded(11, 15, 33, 41, 5), _Part.back),
    _ActionShape(
      svgPath('M24 8h17l12 12v22q0 6-6 6H24q-5 0-5-5V13q0-5 5-5Z'),
      _Part.face,
    ),
    _ActionShape(svgPath('M40 9v8a4 4 0 0 0 4 4h8M27 28h17m-17 8h11')),
  ],
  ActionKind.text: [
    _ActionShape(
      svgPath(
        'M21 33a9 9 0 0 1 9-9h19a9 9 0 0 1 9 9v10c0 2.5-1 5-3 6.7l1.4 6.3'
        '-9.7-5H30a9 9 0 0 1-9-9Z',
      ),
      _Part.back,
    ),
    _ActionShape(
      svgPath(
        'M6 21a10 10 0 0 1 10-10h21a10 10 0 0 1 10 10v11a10 10 0 0 1-10 10'
        'H20L8 49l2.3-9A10 10 0 0 1 6 32Z',
      ),
      _Part.face,
    ),
    _ActionShape(svgPath('M16 23h21M16 31h13')),
  ],
  ActionKind.media: [
    _ActionShape(_rounded(7, 10, 45, 40, 7), _Part.face),
    _ActionShape(_disc(21, 23, 4), _Part.sun, 1.6),
    _ActionShape(
      svgPath(
        'm7 41 9.5-9a4 4 0 0 1 5.5 0l5 4.5L37 26a4 4 0 0 1 5.7 0L52 36v7'
        'a7 7 0 0 1-7 7H14a7 7 0 0 1-7-7Z',
      ),
      _Part.back,
    ),
    _ActionShape(_disc(46, 44, 12.5), _Part.badge),
    _ActionShape(svgPath('M43 38.8 51.3 44 43 49.2Z'), _Part.play, 1.7),
  ],
  ActionKind.folders: [
    _ActionShape(
      svgPath(
        'M6 46V17a6 6 0 0 1 6-6h11.2a6 6 0 0 1 4.2 1.8l4 4A4.5 4.5 0 0 0 35 18'
        'h14a6 6 0 0 1 6 6v20',
      ),
      _Part.back,
    ),
    _ActionShape(
      svgPath(
        'M6 46l3-16a5 5 0 0 1 5-4h40a4.5 4.5 0 0 1 4.5 5.5L55 48'
        'a6.4 6.4 0 0 1-6.3 5H13a6.6 6.6 0 0 1-7-7Z',
      ),
      _Part.face,
    ),
    _ActionShape(svgPath('M18 35h10')),
  ],
};

/// The box that holds everything [kind]'s picture draws, in its 64 units,
/// without the width of its lines.
@visibleForTesting
Rect actionArtBounds(ActionKind kind) => _actionShapes[kind]!
    .map((shape) => shape.path.getBounds())
    .reduce((a, b) => a.expandToInclude(b));

/// Paints a card's picture, scaled from its 64 units to the size given:
/// flat fills and rounded lines, in [paints].
class ActionArtPainter extends CustomPainter {
  const ActionArtPainter(this.kind, this.paints);

  final ActionKind kind;
  final ActionPaints paints;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.shortestSide / 64);
    for (final shape in _actionShapes[kind]!) {
      final fill = switch (shape.part) {
        _Part.line => null,
        _Part.back => paints.back,
        _Part.face => paints.face,
        _Part.sun => paints.sun,
        _Part.badge => paints.badge,
        _Part.play => paints.play,
      };
      if (fill != null) canvas.drawPath(shape.path, Paint()..color = fill);
      canvas.drawPath(
        shape.path,
        Paint()
          ..color = shape.part == _Part.sun ? paints.sunRim : paints.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = shape.stroke ?? kSendArtStroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ActionArtPainter old) =>
      old.kind != kind || !identical(old.paints, paints);
}

/// The picture of one of Home's four cards, [size] wide and high, in the
/// colours of the screen's look. It says nothing to a screen reader: the
/// card has the words.
class ActionArt extends StatelessWidget {
  const ActionArt(this.kind, {super.key, this.size = 54});

  final ActionKind kind;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: ActionArtPainter(
          kind,
          ActionPaints.of(kind, Theme.of(context).brightness),
        ),
      ),
    ),
  );
}
