import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'controller.dart';
import 'design.dart';
import 'file_names.dart';
import 'film_parts.dart';
import 'film_player.dart';
import 'l10n.dart';
import 'parts.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'system_pictures.dart';
import 'tide_page.dart';
import 'transfer_parts.dart';
import 'tutorial.dart' show clock;

/// The longest side a picture is read at: enough to come near on any
/// screen. A phone's largest photos are three times as long and would
/// fill its memory.
const int kViewMost = 4096;

/// One file that [ViewPage] shows: where it is, its name, and the line
/// that is said of it.
class ViewItem {
  const ViewItem({
    required this.path,
    required this.name,
    required this.detail,
  });

  final String path;
  final String name;
  final String detail;
}

/// How large a document's first page is asked for: enough to be read.
const int kPageMost = 2048;

/// One file over the whole screen, to see what it is: a picture, which
/// can be brought near; a film, which plays; and of anything else its
/// first page, where the system draws one, or the sign of its kind, with
/// a button that opens it in the app for it. From there one goes to the
/// file before or after it, and ticks any of them as in the list the page
/// was opened from.
///
/// It is dark in both looks, as pictures are looked at.
class ViewPage extends StatefulWidget {
  const ViewPage({
    super.key,
    required this.app,
    required this.items,
    required this.first,
    required this.ticked,
    required this.onTick,
  });

  final AppController app;
  final List<ViewItem> items;

  /// The place of the file that is shown first.
  final int first;

  /// Whether the file at a place is ticked, and what ticks it.
  final bool Function(int place) ticked;
  final void Function(int place, bool on) onTick;

  /// Makes the player of a film.
  @visibleForTesting
  static FilmPlayer Function() newPlayer = VideoFilmPlayer.new;

  /// Opens the page over what is on the screen, until it is left.
  static Future<void> open(
    BuildContext context,
    AppController app, {
    required List<ViewItem> items,
    required int first,
    required bool Function(int place) ticked,
    required void Function(int place, bool on) onTick,
  }) => showPage<void>(
    context,
    builder: (_) => ViewPage(
      app: app,
      items: items,
      first: first,
      ticked: ticked,
      onTick: onTick,
    ),
  );

  @override
  State<ViewPage> createState() => _ViewPageState();
}

class _ViewPageState extends State<ViewPage> {
  late final _pages = PageController(initialPage: widget.first);
  late int _at = widget.first;

  /// The picture is near, or two fingers are on it: a finger moves the
  /// picture then, and does not go to the next file.
  bool _held = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).maybePop();

  void _step(int by) {
    final to = _at + by;
    if (to < 0 || to >= widget.items.length) return;
    if (MediaQuery.disableAnimationsOf(context)) return _pages.jumpToPage(to);
    _pages.animateToPage(
      to,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final phone = Device.phoneOf(context);
    return Theme(
      data: _dark(context, phone),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
          systemNavigationBarColor: Colors.black,
          systemNavigationBarIconBrightness: Brightness.light,
          systemNavigationBarContrastEnforced: false,
        ),
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): _close,
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                _step(-1),
            const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                _step(1),
          },
          child: Focus(
            autofocus: true,
            skipTraversal: true,
            child: Builder(builder: (context) => _page(context, phone)),
          ),
        ),
      ),
    );
  }

  /// The app's dark look, in the font the page was opened in.
  static ThemeData _dark(BuildContext context, bool phone) {
    final here = Theme.of(context);
    if (here.brightness == Brightness.dark) return here;
    final dark = appTheme(Brightness.dark, desktop: !phone);
    final family = here.textTheme.bodyMedium?.fontFamily;
    return family == null
        ? dark
        : dark.copyWith(textTheme: dark.textTheme.apply(fontFamily: family));
  }

  Widget _page(BuildContext context, bool phone) {
    final s = widget.app.strings;
    final item = widget.items[_at];
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _bar(context, item),
            Expanded(
              child: Stack(
                children: [
                  PageView.builder(
                    controller: _pages,
                    physics: _held
                        ? const NeverScrollableScrollPhysics()
                        : null,
                    itemCount: widget.items.length,
                    onPageChanged: (i) => setState(() {
                      _at = i;
                      _held = false;
                    }),
                    itemBuilder: (context, i) =>
                        _file(context, s, widget.items[i]),
                  ),
                  if (!phone && _at > 0)
                    _side(
                      AlignmentDirectional.centerStart,
                      const ValueKey('view-before'),
                      Symbol.arrowLeft,
                      s.viewBefore,
                      -1,
                    ),
                  if (!phone && _at < widget.items.length - 1)
                    _side(
                      AlignmentDirectional.centerEnd,
                      const ValueKey('view-next'),
                      Symbol.arrowRight,
                      s.viewNext,
                      1,
                    ),
                ],
              ),
            ),
            _foot(context, s, item),
          ],
        ),
      ),
    );
  }

  Widget _bar(BuildContext context, ViewItem item) => Padding(
    padding: const EdgeInsets.fromLTRB(kTidePagePad, 7, kTidePagePad, 7),
    child: Row(
      children: [
        BarButton(
          symbol: Symbol.arrowLeft,
          label: MaterialLocalizations.of(context).backButtonTooltip,
          edge: BarEdge.start,
          onPressed: _close,
        ),
        SizedBox(width: BarButton.gap(context, 12)),
        Expanded(
          child: Semantics(
            header: true,
            child: ShortName(
              item.name,
              lines: 2,
              style: TextStyle(
                fontSize: 16,
                height: 1.28,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.34,
                color: Palette.of(context).ink,
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _side(
    AlignmentGeometry place,
    Key key,
    Symbol symbol,
    String label,
    int by,
  ) => Align(
    alignment: place,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: FilmButton(
        key: key,
        symbol: symbol,
        label: label,
        backed: true,
        onPressed: () => _step(by),
      ),
    ),
  );

  Widget _file(BuildContext context, Strings s, ViewItem item) {
    final plain = _Plain(app: widget.app, item: item);
    final system = SystemPicturesScope.maybeOf(context);
    void onHeld(bool held) {
      if (mounted && held != _held) setState(() => _held = held);
    }

    return switch (fileKind(item.name)) {
      FileKind.image => _Picture(
        key: ValueKey('picture ${item.path}'),
        item: item,
        image: ResizeImage(
          FileImage(File(item.path)),
          width: kViewMost,
          height: kViewMost,
          policy: ResizeImagePolicy.fit,
        ),
        opening: s.viewOpening,
        plain: plain,
        onHeld: onHeld,
      ),
      FileKind.video => _Film(
        key: ValueKey('film ${item.path}'),
        s: s,
        item: item,
        plain: plain,
      ),
      FileKind.other when system != null => _Page(
        key: ValueKey('page ${item.path}'),
        app: widget.app,
        item: item,
        system: system,
        plain: plain,
        onHeld: onHeld,
      ),
      FileKind.other => plain,
    };
  }

  /// What is said of the file, and the box that ticks it.
  Widget _foot(BuildContext context, Strings s, ViewItem item) {
    final p = Palette.of(context);
    final on = widget.ticked(_at);
    void tick() => setState(() => widget.onTick(_at, !on));
    return Padding(
      padding: const EdgeInsets.fromLTRB(kTidePagePad, 6, 9, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              item.detail,
              style: TextStyle(fontSize: 13.5, height: 1.4, color: p.muted),
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            key: const ValueKey('view-tick'),
            container: true,
            checked: on,
            label: s.includeFile(item.name),
            onTap: tick,
            child: ExcludeSemantics(
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: tick,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PlanCheckbox(on: on),
                        const SizedBox(width: 9),
                        Text(
                          s.viewSelect,
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.28,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.34,
                            color: p.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Says [words] when what is waited for takes long enough to ask oneself
/// whether anything comes: most pictures are there before.
class _Opening extends StatefulWidget {
  const _Opening(this.words);

  final String words;

  @override
  State<_Opening> createState() => _OpeningState();
}

class _OpeningState extends State<_Opening> {
  bool _long = false;
  late final Timer _timer = Timer(const Duration(milliseconds: 600), () {
    if (mounted) setState(() => _long = true);
  });

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: !_long
        ? const SizedBox.shrink()
        : Semantics(
            liveRegion: true,
            child: Text(
              widget.words,
              style: TextStyle(
                fontSize: 15,
                height: 1.4,
                color: Palette.of(context).muted,
              ),
            ),
          ),
  );
}

/// A picture as large as the place it has. Two fingers, a wheel or two
/// taps bring it near, and then a finger moves it; two taps more put it
/// back. One that cannot be drawn is [plain].
class _Picture extends StatefulWidget {
  const _Picture({
    super.key,
    required this.item,
    required this.image,
    this.fit = BoxFit.contain,
    required this.opening,
    required this.plain,
    required this.onHeld,
  });

  final ViewItem item;
  final ImageProvider image;
  final BoxFit fit;
  final String opening;
  final Widget plain;

  /// Told when the picture needs the fingers for itself, and when not.
  final ValueChanged<bool> onHeld;

  @override
  State<_Picture> createState() => _PictureState();
}

class _PictureState extends State<_Picture>
    with SingleTickerProviderStateMixin {
  /// How near two taps bring it.
  static const _near = 2.5;

  final _place = TransformationController();
  late final _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  Animation<Matrix4>? _way;

  /// Where the last tap was.
  Offset _spot = Offset.zero;
  int _fingers = 0;
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _place.addListener(_look);
    _move.addListener(() {
      if (_way case final way?) _place.value = way.value;
    });
  }

  @override
  void dispose() {
    _move.dispose();
    _place.dispose();
    super.dispose();
  }

  void _look() {
    final zoomed = _place.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed == _zoomed) return;
    setState(() => _zoomed = zoomed);
    _tell();
  }

  void _tell() => widget.onHeld(_zoomed || _fingers > 1);

  void _count(int by) {
    _fingers = math.max(0, _fingers + by);
    _tell();
  }

  void _twoTaps() {
    final to = Matrix4.identity();
    if (!_zoomed) {
      to
        ..translateByDouble(
          -_spot.dx * (_near - 1),
          -_spot.dy * (_near - 1),
          0,
          1,
        )
        ..scaleByDouble(_near, _near, 1, 1);
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _place.value = to;
      return;
    }
    _way = Matrix4Tween(
      begin: _place.value,
      end: to,
    ).animate(CurvedAnimation(parent: _move, curve: Curves.easeOut));
    _move.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _count(1),
    onPointerUp: (_) => _count(-1),
    onPointerCancel: (_) => _count(-1),
    child: GestureDetector(
      onDoubleTapDown: (details) => _spot = details.localPosition,
      onDoubleTap: _twoTaps,
      child: InteractiveViewer(
        transformationController: _place,
        maxScale: 8,
        minScale: 1,
        panEnabled: _zoomed,
        onInteractionStart: (_) => _move.stop(),
        child: SizedBox.expand(
          child: Image(
            key: ValueKey('view-picture ${widget.item.path}'),
            image: widget.image,
            fit: widget.fit,
            filterQuality: FilterQuality.medium,
            semanticLabel: widget.item.name,
            frameBuilder: (context, child, frame, atOnce) =>
                frame == null && !atOnce ? _Opening(widget.opening) : child,
            errorBuilder: (context, _, _) => widget.plain,
          ),
        ),
      ),
    ),
  );
}

/// A film, at its first picture until the user plays it: the sign over it
/// or a tap anywhere on it does, and a bar under it says how far it is and
/// goes to any place. One this device cannot play is [plain].
class _Film extends StatefulWidget {
  const _Film({
    super.key,
    required this.s,
    required this.item,
    required this.plain,
  });

  final Strings s;
  final ViewItem item;
  final Widget plain;

  @override
  State<_Film> createState() => _FilmState();
}

class _FilmState extends State<_Film> with WidgetsBindingObserver {
  final FilmPlayer _player = ViewPage.newPlayer();
  bool _ready = false;
  bool _failed = false;

  /// Where the bar is held while it is dragged, in milliseconds.
  double? _dragging;
  bool _onTop = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _player.addListener(_changed);
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      await _player.openFile(widget.item.path);
      if (mounted) setState(() => _ready = true);
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Something came over the page: the film waits under it.
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    if (_onTop && !onTop) _pause();
    _onTop = onTop;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _player.removeListener(_changed);
    _player.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _pause() {
    if (_player.playing) unawaited(_player.pause());
  }

  Future<void> _playOrPause() async {
    if (!_ready) return;
    if (_player.playing) return _player.pause();
    final ended =
        _player.position >= _player.length - const Duration(milliseconds: 300);
    if (ended) await _player.seek(Duration.zero);
    if (mounted) await _player.play();
  }

  void _seek(double milliseconds) {
    setState(() => _dragging = null);
    unawaited(_player.seek(Duration(milliseconds: milliseconds.round())));
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return widget.plain;
    if (!_ready) return _Opening(widget.s.viewOpening);
    final s = widget.s;
    final length = math.max(1.0, _player.length.inMilliseconds.toDouble());
    final at = (_dragging ?? _player.position.inMilliseconds.toDouble()).clamp(
      0.0,
      length,
    );
    return Column(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _playOrPause,
                child: Semantics(
                  label: widget.item.name,
                  child: Center(child: _player.view()),
                ),
              ),
              if (!_player.playing)
                Center(
                  child: FilmButton(
                    key: const ValueKey('view-play'),
                    symbol: Symbol.play,
                    label: s.play,
                    size: 72,
                    onPressed: _playOrPause,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(9, 2, 9, 0),
          child: Row(
            children: [
              FilmButton(
                symbol: _player.playing ? Symbol.pause : Symbol.play,
                label: _player.playing ? s.pause : s.play,
                onPressed: _playOrPause,
              ),
              Expanded(
                child: Semantics(
                  container: true,
                  label: s.tutorialPosition,
                  child: FilmSlider(
                    length: length,
                    at: at,
                    onDrag: (value) => setState(() => _dragging = value),
                    onSeek: _seek,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 4, right: 12),
                child: FilmTime(
                  '${clock(Duration(milliseconds: at.round()))} / '
                  '${clock(_player.length)}',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The first page of a document, as the [system] draws it, with the button
/// that opens the document under it. Until the page is there it is waited
/// for; a document without one is [plain].
class _Page extends StatefulWidget {
  const _Page({
    super.key,
    required this.app,
    required this.item,
    required this.system,
    required this.plain,
    required this.onHeld,
  });

  final AppController app;
  final ViewItem item;
  final SystemPictures system;
  final Widget plain;
  final ValueChanged<bool> onHeld;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  /// A picture of the page, as a file of a picture holds it.
  Uint8List? _page;
  bool _answered = false;

  @override
  void initState() {
    super.initState();
    unawaited(_ask());
  }

  Future<void> _ask() async {
    final page = await widget.system.make(widget.item.path, kPageMost);
    if (!mounted) return;
    setState(() {
      _answered = true;
      _page = page;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_answered) return _Opening(widget.app.strings.viewOpening);
    final page = _page;
    if (page == null) return widget.plain;
    return Column(
      key: const ValueKey('view-page'),
      children: [
        Expanded(
          child: _Picture(
            item: widget.item,
            // Windows may have a small one only: never more than twice as
            // large as it is.
            image: MemoryImage(
              page,
              scale: MediaQuery.devicePixelRatioOf(context) / 2,
            ),
            fit: BoxFit.scaleDown,
            opening: widget.app.strings.viewOpening,
            plain: widget.plain,
            onHeld: widget.onHeld,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 10),
          child: _Elsewhere(app: widget.app, item: widget.item),
        ),
      ],
    );
  }
}

/// A file that is not shown here: the sign of its kind, large, its name,
/// and the button that opens it in the app this device has for it.
class _Plain extends StatelessWidget {
  const _Plain({required this.app, required this.item});

  final AppController app;
  final ViewItem item;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              key: const ValueKey('view-sign'),
              width: 110,
              height: 100,
              child: FittedBox(child: FileThumb(item.name)),
            ),
            const SizedBox(height: 16),
            Text(
              item.name,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                height: 1.3,
                fontWeight: FontWeight.w600,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 18),
            _Elsewhere(app: app, item: item),
          ],
        ),
      ),
    );
  }
}

/// The button that opens [item] in the app this device has for it, and
/// under it that there is none, once that was tried.
class _Elsewhere extends StatefulWidget {
  const _Elsewhere({required this.app, required this.item});

  final AppController app;
  final ViewItem item;

  @override
  State<_Elsewhere> createState() => _ElsewhereState();
}

class _ElsewhereState extends State<_Elsewhere> {
  /// The last try found no app for it.
  bool _cant = false;

  Future<void> _open() async {
    final opened = await widget.app.shell.openFile(widget.item.path);
    if (mounted) setState(() => _cant = !opened);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.app.strings;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TxButton(
          key: const ValueKey('view-open'),
          label: s.viewElsewhere,
          onPressed: _open,
        ),
        if (_cant)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(
                s.viewCant,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: Palette.of(context).muted,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
