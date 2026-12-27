import 'package:flutter/widgets.dart';
import 'package:path_parsing/path_parsing.dart';

/// The design's own icons: lines of one width on a 24-unit grid.
enum Symbol {
  settings,
  arrowRight,
  arrowLeft,
  chevronDown,
  laptop,
  phone,
  file,
  text,
  check,
  copy,
  folder,
  close,
  wifi,
  info,
  alert,
  download,
  upload,
  globe,
  edit,
  plus,
  link,
  search,
  bell,
  clock,
  image,
  chevronRight,
  chevronUp,
  film,
  checkCircle,
  stop,
  send,
  minus,
  refresh,
  activity,
  help,
  play,
  pause,
  sound,
  soundOff,
  captions,
  list,
  clipboard,
  keypad,
  shield,
  save,
  arrowUp,
  arrowDown,
  moon,
  sun,
  contrast,
  move,
  history,
  arrowUpRight,
  arrowDownLeft,
  sliders,
  expand,
  grid,
}

/// One piece of an icon, in the 24-unit grid.
class _Piece {
  /// SVG path data.
  const _Piece.path(this.data, {this.dy = 0, this.filled = false})
    : box = null,
      radius = 0,
      oval = false;

  const _Piece.rect(double x, double y, double w, double h, this.radius)
    : box = (x, y, w, h),
      data = null,
      dy = 0,
      filled = false,
      oval = false;

  const _Piece.oval(
    double cx,
    double cy,
    double rx,
    double ry, {
    this.filled = false,
  }) : box = (cx - rx, cy - ry, rx * 2, ry * 2),
       data = null,
       dy = 0,
       radius = 0,
       oval = true;

  final String? data;

  /// Moves a path down by this much.
  final double dy;
  final (double, double, double, double)? box;
  final double radius;
  final bool oval;

  /// Painted solid instead of as a line.
  final bool filled;

  Path build() {
    final path = Path();
    final box = this.box;
    if (box != null) {
      final rect = Rect.fromLTWH(box.$1, box.$2, box.$3, box.$4);
      if (oval) {
        path.addOval(rect);
      } else {
        path.addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
      }
      return path;
    }
    writeSvgPathDataToPath(data, _Into(path));
    path.fillType = PathFillType.evenOdd;
    return dy == 0 ? path : path.shift(Offset(0, dy));
  }
}

/// The path that SVG path [data] describes.
Path svgPath(String data) {
  final path = Path();
  writeSvgPathDataToPath(data, _Into(path));
  return path;
}

class _Into extends PathProxy {
  _Into(this.path);

  final Path path;

  @override
  void moveTo(double x, double y) => path.moveTo(x, y);

  @override
  void lineTo(double x, double y) => path.lineTo(x, y);

  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => path.cubicTo(x1, y1, x2, y2, x3, y3);

  @override
  void close() => path.close();
}

const Map<Symbol, List<_Piece>> _pieces = {
  Symbol.settings: [
    _Piece.path(
      'm9.4 4 .6-2h4l.6 2 2 .9 2.1-.5 2 3.4-1.4 1.6.2 2.4 1.2 1.8-2 3.5-2.1-.4'
      '-2 1-.6 2h-4l-.6-2-2-1-2.1.4-2-3.5 1.3-1.8.1-2.4-1.4-1.6 2-3.4 2.1.5Z',
      dy: 1,
    ),
    _Piece.oval(12, 12, 3, 3),
  ],
  Symbol.arrowRight: [_Piece.path('M4 12h15m-6-6 6 6-6 6')],
  Symbol.arrowLeft: [_Piece.path('M20 12H5m6 6-6-6 6-6')],
  Symbol.chevronDown: [_Piece.path('m6 9 6 6 6-6')],
  Symbol.laptop: [
    _Piece.rect(4.7, 4, 14.6, 12, 1.5),
    _Piece.path('M2 19h20l-2.6-3H4.6Z'),
  ],
  Symbol.phone: [
    _Piece.rect(6.4, 2, 11.2, 20, 2.7),
    _Piece.path('M10.5 18.8h3'),
  ],
  Symbol.file: [
    _Piece.path(
      'M6 2.7h7.6L19 8.1v12.1c0 .7-.6 1.3-1.3 1.3H6c-.8 0-1.3-.6-1.3-1.3V4'
      'c0-.8.5-1.3 1.3-1.3Z',
    ),
    _Piece.path('M13 3v5.8h5.8'),
  ],
  Symbol.text: [
    _Piece.path(
      'M4 5.2c0-1 .7-1.7 1.7-1.7h12.6c1 0 1.7.7 1.7 1.7v10c0 1-.7 1.7-1.7 1.7'
      'h-7l-5.7 4v-4H5.7c-1 0-1.7-.7-1.7-1.7Z',
    ),
    _Piece.path('M8 8h8m-8 4h5'),
  ],
  Symbol.check: [_Piece.path('m4.5 12 5 5L20 6.5')],
  Symbol.copy: [
    _Piece.rect(8, 8, 12.5, 13, 2),
    _Piece.path(
      'M16 5V4.5A1.5 1.5 0 0 0 14.5 3h-10A1.5 1.5 0 0 0 3 4.5v10'
      'A1.5 1.5 0 0 0 4.5 16H5',
    ),
  ],
  Symbol.folder: [
    _Piece.path(
      'M3 7V5c0-1 .7-1.7 1.7-1.7h5L12 6h7.3c1 0 1.7.7 1.7 1.7V18'
      'c0 1-.7 1.7-1.7 1.7H4.7C3.7 19.7 3 19 3 18Z',
    ),
    _Piece.path('M3 9h18'),
  ],
  Symbol.close: [_Piece.path('m6 6 12 12m0-12L6 18')],
  Symbol.wifi: [
    _Piece.path(
      'M2.2 8.5a15 15 0 0 1 19.6 0M5.7 12.5a9.5 9.5 0 0 1 12.6 0'
      'M9.3 16a4.1 4.1 0 0 1 5.4 0',
    ),
    _Piece.oval(12, 19, 0.9, 0.9, filled: true),
  ],
  Symbol.info: [_Piece.oval(12, 12, 9, 9), _Piece.path('M12 11.3v5m0-9h.01')],
  Symbol.alert: [
    _Piece.path(
      'm10.5 4-8 14a1.6 1.6 0 0 0 1.4 2.4h16.2a1.6 1.6 0 0 0 1.4-2.4l-8-14'
      'a1.7 1.7 0 0 0-3 0Z',
    ),
    _Piece.path('M12 9v4.2m0 3.3h.01'),
  ],
  Symbol.download: [_Piece.path('M12 3v12m-5-5 5 5 5-5M4 16v4h16v-4')],
  Symbol.upload: [_Piece.path('M12 16V4m-5 5 5-5 5 5M4 16v4h16v-4')],
  Symbol.globe: [
    _Piece.oval(12, 12, 9, 9),
    _Piece.oval(12, 12, 4, 9),
    _Piece.path('M3 12h18'),
  ],
  Symbol.edit: [
    _Piece.path(
      'm15.3 4.4 4.2 4.2-10.9 11L3 21l1.5-5.5ZM14 5.7l4.2 4.2M16 3.7l.8-.8'
      'a2.2 2.2 0 0 1 3.1 0l1.2 1.2a2.2 2.2 0 0 1 0 3.1l-.8.8',
    ),
  ],
  Symbol.plus: [_Piece.path('M12 4v16M4 12h16')],
  Symbol.link: [
    _Piece.path(
      'm10 14 4-4m-6.5 2-2 2a4.2 4.2 0 0 0 6 6l3-3a4.2 4.2 0 0 0 0-6m2-1 2-2'
      'a4.2 4.2 0 0 0-6-6l-3 3a4.2 4.2 0 0 0 0 6',
    ),
  ],
  Symbol.search: [_Piece.oval(10.5, 10.5, 6.7, 6.7), _Piece.path('m16 16 5 5')],
  Symbol.bell: [
    _Piece.path(
      'M4.5 17c2-2.2 2.2-4.5 2.2-7a5.3 5.3 0 0 1 10.6 0c0 2.5.2 4.8 2.2 7Z'
      'm5.3 3a2.7 2.7 0 0 0 4.4 0',
    ),
  ],
  Symbol.clock: [_Piece.oval(12, 12, 9, 9), _Piece.path('M12 6.5V12l3.5 2')],
  Symbol.image: [
    _Piece.rect(3, 3, 18, 18, 2.5),
    _Piece.oval(8, 8, 1.2, 1.2),
    _Piece.path('m4 18 5-5 3 3 4.5-6 4 5'),
  ],
  Symbol.chevronRight: [_Piece.path('m9 5 7 7-7 7')],
  Symbol.chevronUp: [_Piece.path('m6 15 6-6 6 6')],
  Symbol.film: [
    _Piece.rect(3, 4, 18, 16, 2),
    _Piece.path('M7 4v16M17 4v16M3 9h4m-4 6h4m10-6h4m-4 6h4'),
  ],
  Symbol.checkCircle: [
    _Piece.oval(12, 12, 9, 9),
    _Piece.path('m7.5 12 3 3L17 8.8'),
  ],
  Symbol.stop: [_Piece.rect(5, 5, 14, 14, 2.5)],
  Symbol.send: [
    _Piece.path('m3 10 18-7-7 18-3.5-7.5Z'),
    _Piece.path('M10.5 13.5 21 3'),
  ],
  Symbol.minus: [_Piece.path('M5 12h14')],
  Symbol.refresh: [_Piece.path('M20 10a8 8 0 1 0-.5 6m.5-6v-6m0 6h-6')],
  Symbol.activity: [_Piece.path('M2 12h5l3-7 4 14 2.8-7H22')],
  Symbol.help: [
    _Piece.oval(12, 12, 9, 9),
    _Piece.path('M9.2 9.3a2.9 2.9 0 0 1 5.6 1c0 1.9-2.8 2.3-2.8 3.7m0 3h.01'),
  ],
  Symbol.play: [_Piece.path('M7 4.5v15l12-7.5Z')],
  Symbol.pause: [
    _Piece.rect(6.5, 5, 3.5, 14, 1),
    _Piece.rect(14, 5, 3.5, 14, 1),
  ],
  Symbol.sound: [
    _Piece.path('M3.5 9.5H7l4.5-4v13l-4.5-4H3.5Z'),
    _Piece.path('M15 9a4.2 4.2 0 0 1 0 6m2.6-8.6a8 8 0 0 1 0 11.2'),
  ],
  Symbol.soundOff: [
    _Piece.path('M3.5 9.5H7l4.5-4v13l-4.5-4H3.5Z'),
    _Piece.path('m15.5 9.5 5 5m0-5-5 5'),
  ],
  Symbol.captions: [
    _Piece.rect(3, 5, 18, 14, 2.5),
    _Piece.path('M7 10.5h4m3 0h3M7 14.5h2m3 0h5'),
  ],
  Symbol.list: [
    _Piece.path(
      'M9 6.5h11M9 12h11M9 17.5h11M4.5 6.5h.01m-.01 5.5h.01'
      'm-.01 5.5h.01',
    ),
  ],
  Symbol.clipboard: [
    _Piece.rect(5, 4.5, 14, 17, 2),
    _Piece.rect(8.5, 2.5, 7, 4, 1.2),
  ],
  // Not in the design's sheet: ten keys, as dots.
  Symbol.keypad: [
    _Piece.oval(6, 4.5, 1.3, 1.3, filled: true),
    _Piece.oval(12, 4.5, 1.3, 1.3, filled: true),
    _Piece.oval(18, 4.5, 1.3, 1.3, filled: true),
    _Piece.oval(6, 9.8, 1.3, 1.3, filled: true),
    _Piece.oval(12, 9.8, 1.3, 1.3, filled: true),
    _Piece.oval(18, 9.8, 1.3, 1.3, filled: true),
    _Piece.oval(6, 15.1, 1.3, 1.3, filled: true),
    _Piece.oval(12, 15.1, 1.3, 1.3, filled: true),
    _Piece.oval(18, 15.1, 1.3, 1.3, filled: true),
    _Piece.oval(12, 20.4, 1.3, 1.3, filled: true),
  ],
  Symbol.shield: [
    _Piece.path('m12 2 8 3v6.5c0 5-3.3 8.1-8 10-4.7-1.9-8-5-8-10V5Z'),
    _Piece.path('m8.5 11.6 2.4 2.4 4.6-5'),
  ],
  Symbol.save: [
    _Piece.path('M4 3.5h12l4.5 4.6V20H4Z'),
    _Piece.path('M7 3.5v5h9v-5M7.5 20v-7h9v7'),
  ],
  // Not in the design's sheet: its arrows to the sides, turned.
  Symbol.arrowUp: [_Piece.path('M12 20V5m-6 6 6-6 6 6')],
  Symbol.arrowDown: [_Piece.path('M12 4v15m6-6-6 6-6-6')],
  // The looks of the app (`assets/appearance-*.svg`): dark, light, and
  // the system's, a disc that is half of each.
  Symbol.moon: [
    _Piece.path('M20.8 14.3A9.1 9.1 0 0 1 9.7 3.2 9.1 9.1 0 1 0 20.8 14.3Z'),
  ],
  Symbol.sun: [
    _Piece.oval(12, 12, 4, 4),
    _Piece.path(
      'M12 2v2m0 16v2M2 12h2m16 0h2M4.93 4.93l1.41 1.41m11.32 11.32 1.41 1.41'
      'm0-14.14-1.41 1.41M6.34 17.66l-1.41 1.41',
    ),
  ],
  Symbol.contrast: [
    _Piece.oval(12, 12, 9, 9),
    _Piece.path('M12 3a9 9 0 0 1 0 18Z', filled: true),
  ],
  // The design's sign of the hint under the devices: arrows to the four
  // sides.
  Symbol.move: [
    _Piece.path(
      'M12 3v18M3 12h18M9 6l3-3 3 3M9 18l3 3 3-3M6 9l-3 3 3 3M18 9l3 3-3 3',
    ),
  ],
  // Activity's: a clock that runs back, the two arrows of what was sent
  // and what was received, and the sliders of its filter.
  Symbol.history: [
    _Piece.path('M3.5 12a8.5 8.5 0 1 0 2.7-6.2L3.5 8.5M3.5 4v4.5H8'),
    _Piece.path('M12 7.5V12l3.2 1.9'),
  ],
  Symbol.arrowUpRight: [_Piece.path('M7 17 17 7M8.5 7H17v8.5')],
  Symbol.arrowDownLeft: [_Piece.path('M17 7 7 17M15.5 17H7V8.5')],
  Symbol.sliders: [_Piece.path('M4 7h8m4 0h4M4 17h4m4 0h8M14 4.5v5M10 14.5v5')],
  // Recent files': a file over the whole screen, and the files as squares.
  Symbol.expand: [
    _Piece.path('M14 4h6v6M20 4l-6.6 6.6M10 20H4v-6M4 20l6.6-6.6'),
  ],
  Symbol.grid: [
    _Piece.rect(4, 4, 6.4, 6.4, 1.6),
    _Piece.rect(13.6, 4, 6.4, 6.4, 1.6),
    _Piece.rect(4, 13.6, 6.4, 6.4, 1.6),
    _Piece.rect(13.6, 13.6, 6.4, 6.4, 1.6),
  ],
};

/// The app's mark: a phone in front of a screen that shows an arrow.
const List<_Piece> _mark = [
  _Piece.path(
    'M6.4 8.3V5.8c0-1 .8-1.8 1.8-1.8h12c1 0 1.8.8 1.8 1.8v9c0 1-.8 1.8-1.8 1.8'
    'h-8M15.6 16.8v2.6m-2.9 0h5.8',
  ),
  _Piece.path('m13 7.6 2.9 2.8-2.9 2.8'),
  _Piece.path(
    'M3.5 10h5A1.9 1.9 0 0 1 10.4 12v7.7a1.9 1.9 0 0 1-1.9 1.9h-5'
    'a1.9 1.9 0 0 1-1.9-1.9V12a1.9 1.9 0 0 1 1.9-2zm1.7 8.7'
    'a.66.66 0 0 0 0 1.3h1.6a.66.66 0 0 0 0-1.3z',
    filled: true,
  ),
];

final Map<Symbol, List<(Path, bool)>> _built = {};

List<(Path, bool)> _pathsOf(Symbol symbol) => _built[symbol] ??= [
  for (final piece in _pieces[symbol]!) (piece.build(), piece.filled),
];

final List<(Path, bool)> _markPaths = [
  for (final piece in _mark) (piece.build(), piece.filled),
];

/// The box that holds everything [symbol] draws, in grid units, without
/// the width of its lines.
@visibleForTesting
Rect boundsOf(Symbol symbol) =>
    _pathsOf(symbol)
        .map((p) => p.$1.getBounds())
        .reduce((a, b) => a.expandToInclude(b));

/// Paints an icon's pieces, scaled from the 24-unit grid to the size given.
class SymbolPainter extends CustomPainter {
  const SymbolPainter(this._paths, this.color, this.strokeWidth);

  final List<(Path, bool)> _paths;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.shortestSide / 24);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final solid = Paint()..color = color;
    for (final (path, filled) in _paths) {
      canvas.drawPath(path, filled ? solid : line);
    }
  }

  @override
  bool shouldRepaint(SymbolPainter old) =>
      old.color != color ||
      old.strokeWidth != strokeWidth ||
      !identical(old._paths, _paths);
}

Widget _drawn(
  BuildContext context,
  List<(Path, bool)> paths,
  double size,
  Color? color,
  double strokeWidth,
) => ExcludeSemantics(
  child: SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: SymbolPainter(
        paths,
        color ?? IconTheme.of(context).color ?? const Color(0xFF19283B),
        strokeWidth,
      ),
    ),
  ),
);

/// One of the design's icons, in the colour of the icons around it unless
/// [color] says otherwise. It says nothing to a screen reader: the control
/// it sits in has the words.
class SymbolIcon extends StatelessWidget {
  const SymbolIcon(this.symbol, {super.key, this.size = 20, this.color});

  final Symbol symbol;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      _drawn(context, _pathsOf(symbol), size, color, 1.75);
}

/// The app's mark in one colour, as a line drawing: what stands for a
/// device in a row or a chip. Next to the app's name stands [AppIcon].
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 32, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      _drawn(context, _markPaths, size, color, 1.85);
}

/// The app's icon: the white mark on a rounded violet square that grows
/// deeper towards its lower right corner, as next to the app's name in the
/// top bars. The mark is the one of the design's `app-icon.svg`; the
/// square was violet to pink at first, blue for two days (Cobalt,
/// 2026-12-25), and is the violet of Iris since 2026-12-27.
class AppIcon extends StatelessWidget {
  const AppIcon({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: const CustomPaint(painter: _AppIconPainter()),
    ),
  );
}

/// Paints the icon, scaled from the drawing's 256 units. The drawing keeps
/// 12 units free round its square; here the square fills the box.
class _AppIconPainter extends CustomPainter {
  const _AppIconPainter();

  static const Color _white = Color(0xFFFFFAF9);
  static final RRect _tile = RRect.fromRectAndRadius(
    const Rect.fromLTWH(12, 12, 232, 232),
    const Radius.circular(53),
  );
  static final RRect _screen = RRect.fromRectAndRadius(
    const Rect.fromLTWH(74, 66, 134, 93),
    const Radius.circular(11),
  );

  /// Everything but the room round the phone: the screen and its stand are
  /// not drawn there.
  static final Path _notUnderPhone = Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(const Rect.fromLTWH(0, 0, 256, 256))
    ..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(39, 102, 71, 102),
        const Radius.circular(17),
      ),
    );
  static final Path _stand = svgPath('M142 160v17m-23 1h47');
  static final Path _arrow = svgPath('m134 97 16 16-16 16');
  static final Path _arrowBehind = svgPath('m154 97 16 16-16 16');
  static final Path _phone = svgPath(
    'M60 110h29a13 13 0 0 1 13 13v60a13 13 0 0 1-13 13H60'
    'a13 13 0 0 1-13-13v-60a13 13 0 0 1 13-13zm8 73a3 3 0 0 0 0 6h13'
    'a3 3 0 0 0 0-6z',
  )..fillType = PathFillType.evenOdd;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.shortestSide / 232);
    canvas.translate(-12, -12);
    canvas.clipRRect(_tile);
    canvas.drawRRect(
      _tile,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment(0.76, 1),
          colors: [
            Color(0xFF725FE3),
            Color(0xFF654FD4),
            Color(0xFF4C37B3),
            Color(0xFF3A2A96),
          ],
          stops: [0, 0.46, 0.79, 1],
        ).createShader(_tile.outerRect),
    );
    final line = Paint()
      ..color = _white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.save();
    canvas.clipPath(_notUnderPhone);
    canvas.drawRRect(
      _screen,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment(1, 0.9),
          colors: [Color(0x69DDD7FF), Color(0x0FC9C0FF)],
        ).createShader(_screen.outerRect),
    );
    canvas.drawRRect(_screen, line);
    canvas.drawPath(_stand, line);
    canvas.restore();
    line.strokeWidth = 9;
    canvas.drawPath(_arrow, line..color = const Color(0xFFFFFFFF));
    canvas.drawPath(_arrowBehind, line..color = const Color(0xFFCEC6FF));
    canvas.drawPath(_phone, Paint()..color = _white);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(13, 13, 230, 230),
        const Radius.circular(52),
      ),
      Paint()
        ..color = const Color(0x2EFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AppIconPainter old) => false;
}
