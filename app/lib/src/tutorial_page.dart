import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'controller.dart';
import 'design.dart';
import 'film_player.dart';
import 'l10n.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'tutorial.dart';

/// How long the controls stay over a film that plays, after the last
/// touch.
const kFilmControlsStay = Duration(seconds: 3);

/// The page the tutorial plays on: the film of the app's language, its
/// poster until it plays, and over it the way out, play and pause, the
/// time and its bar, the captions, the sound and the list of **Steps**.
///
/// Nothing plays before the user says so, and the sound is off until they
/// turn it on; that choice holds until the app is closed ([sound]). On an
/// Android phone and an iPhone the page turns the screen sideways and
/// hides the system's bars, and puts both back when it is left ([turn]).
///
/// The film pauses when the app leaves the screen, and when anything
/// comes over this page: the question about arriving files, their page, a
/// text, an update. It knows by its own route no longer being the one on
/// top, so whatever the app puts above it counts.
class TutorialPage extends StatefulWidget {
  const TutorialPage({
    super.key,
    required this.app,
    this.player,
    this.turn = true,
  });

  final AppController app;

  /// What plays the film; [newPlayer] makes one without it. The page
  /// closes it when it goes.
  final FilmPlayer? player;

  /// Whether a phone is turned sideways for the film.
  final bool turn;

  /// Whether the film's sound is on. Off when the app starts, and then
  /// what the user chose last, on any opening of the page.
  static bool sound = false;

  /// Makes the player of a page that was given none.
  @visibleForTesting
  static FilmPlayer Function() newPlayer = VideoFilmPlayer.new;

  /// Opens the tutorial over what is on the screen.
  static Future<void> open(BuildContext context, AppController app) =>
      showPage<void>(context, builder: (_) => TutorialPage(app: app));

  @override
  State<TutorialPage> createState() => _TutorialPageState();
}

class _TutorialPageState extends State<TutorialPage>
    with WidgetsBindingObserver {
  late final FilmPlayer _player = widget.player ?? TutorialPage.newPlayer();

  /// The film, once it is ready to play.
  Film? _film;
  bool _failed = false;

  /// Play was asked for once: from then on the film shows, not its poster.
  bool _started = false;
  bool _captions = false;
  bool _steps = false;

  /// Whether the controls are over the film.
  bool _bar = true;
  Timer? _idle;

  /// Where the time bar is held while it is dragged, in milliseconds.
  double? _dragging;

  bool _begun = false;
  bool _turned = false;
  bool _onTop = true;

  /// A screen reader is on: the controls stay.
  bool _keepBar = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _player.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _keepBar = MediaQuery.accessibleNavigationOf(context);
    if (!_begun) {
      _begun = true;
      _turn();
      unawaited(_load(DefaultAssetBundle.of(context), widget.app.strings.lang));
    }
    // Something came over the page: the film waits under it.
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    if (_onTop && !onTop) _pause();
    _onTop = onTop;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _idle?.cancel();
    _player.removeListener(_changed);
    _player.dispose();
    _turnBack();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _pause();
    }
  }

  Future<void> _load(AssetBundle bundle, Lang lang) async {
    try {
      final film = await loadFilm(bundle, lang);
      await _player.open(film);
      if (mounted) setState(() => _film = film);
    } on Object {
      if (mounted) setState(() => _failed = true);
    }
  }

  /// On an Android phone and an iPhone: sideways, without the system's
  /// bars. A tablet and a computer stay as they are.
  void _turn() {
    if (!widget.turn || !Device.phoneOf(context)) return;
    final apple = widget.app.apple;
    final phone = apple != null
        ? apple == 'iPhone'
        : MediaQuery.sizeOf(context).shortestSide < 600;
    if (!phone) return;
    _turned = true;
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  /// Back to what the app has everywhere else: any way the system lets
  /// the device be held (the app names none of its own), and the system's
  /// bars as an app has them before it asks for anything.
  void _turnBack() {
    if (!_turned) return;
    _turned = false;
    SystemChrome.setPreferredOrientations(const []);
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
  }

  void _changed() {
    if (!mounted) return;
    setState(() {
      // A film that stands has its controls over it.
      if (!_player.playing) {
        _idle?.cancel();
        _bar = true;
      }
    });
  }

  void _pause() {
    if (_player.playing) unawaited(_player.pause());
  }

  /// Shows the controls, and lets them go again after a while when the
  /// film plays.
  void _wake() {
    _idle?.cancel();
    if (!_bar) setState(() => _bar = true);
    if (!_player.playing) return;
    _idle = Timer(kFilmControlsStay, () {
      if (!mounted || !_player.playing) return;
      if (_keepBar || _steps || _dragging != null) return;
      setState(() => _bar = false);
    });
  }

  void _tapFilm() {
    if (_bar && _player.playing && !_keepBar) {
      _idle?.cancel();
      setState(() => _bar = false);
    } else {
      _wake();
    }
  }

  /// Plays from [from], or from where the film is; one that is at its end
  /// starts again.
  Future<void> _play({Duration? from}) async {
    final film = _film;
    if (film == null) return;
    // The sound is as the user left it, before anything is heard.
    await _player.setSound(TutorialPage.sound);
    final ended =
        _player.position >= film.length - const Duration(milliseconds: 300);
    if (from != null || ended) await _player.seek(from ?? Duration.zero);
    if (!mounted) return;
    setState(() => _started = true);
    await _player.play();
    if (mounted) _wake();
  }

  Future<void> _playOrPause() async {
    if (_player.playing) {
      await _player.pause();
    } else {
      await _play();
    }
  }

  void _toggleSound() {
    setState(() => TutorialPage.sound = !TutorialPage.sound);
    unawaited(_player.setSound(TutorialPage.sound));
    _wake();
  }

  void _toggleCaptions() {
    setState(() => _captions = !_captions);
    _wake();
  }

  void _openSteps(bool open) {
    setState(() => _steps = open);
    _wake();
  }

  void _seekTo(double milliseconds) {
    setState(() {
      _dragging = null;
      // The picture of that moment, not the poster.
      _started = true;
    });
    unawaited(_player.seek(Duration(milliseconds: milliseconds.round())));
    _wake();
  }

  void _close() {
    _turnBack();
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.app.strings;
    return PopScope(
      // Upright again as the page starts to go, not after it has gone.
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _turnBack();
      },
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
        child: Focus(
          autofocus: true,
          skipTraversal: true,
          child: _failed ? _sorry(context, s) : _stage(context, s),
        ),
      ),
    );
  }

  /// The film cannot be played here: one line, and the way out.
  Widget _sorry(BuildContext context, Strings s) {
    final p = Palette.of(context);
    return Scaffold(
      backgroundColor: p.paper,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  s.tutorialFailed,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, height: 1.5, color: p.ink),
                ),
                const SizedBox(height: 16),
                AppButton(label: s.close, onPressed: _close),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _stage(BuildContext context, Strings s) {
    final film = _film;
    final caption = _captions ? _player.caption : null;
    return Scaffold(
      backgroundColor: Colors.black,
      body: MouseRegion(
        onHover: (_) {
          if (_player.playing) _wake();
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              container: true,
              label: s.tutorialTitle,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _tapFilm,
                child: film == null
                    ? const Center(
                        child: SizedBox.square(
                          dimension: 28,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        ),
                      )
                    : Center(
                        child: _started
                            ? _player.view()
                            : AspectRatio(
                                aspectRatio: 16 / 9,
                                child: Image.asset(
                                  film.poster,
                                  fit: BoxFit.contain,
                                  excludeFromSemantics: true,
                                  errorBuilder: (_, _, _) =>
                                      const SizedBox.shrink(),
                                ),
                              ),
                      ),
              ),
            ),
            if (film != null && !_started && !_steps)
              Center(
                child: _FilmButton(
                  key: const ValueKey('tutorial-start'),
                  symbol: Symbol.play,
                  label: s.play,
                  size: 72,
                  onPressed: _play,
                ),
              ),
            if (caption != null)
              Positioned(
                left: 16,
                right: 16,
                bottom: _bar && !_steps ? 112 : 20,
                child: IgnorePointer(child: _Caption(caption)),
              ),
            if (_bar && !_steps)
              Positioned(
                top: 0,
                left: 0,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: _FilmButton(
                      symbol: Symbol.close,
                      label: s.close,
                      backed: true,
                      onPressed: _close,
                    ),
                  ),
                ),
              ),
            if (film != null && _bar && !_steps)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _controls(s, film),
              ),
            if (film != null && _steps) ...[
              // A tap beside the list puts it away.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _openSteps(false),
                child: const ColoredBox(color: Color(0x73000000)),
              ),
              _StepList(
                s: s,
                film: film,
                at: _player.position,
                onClose: () => _openSteps(false),
                onStep: (chapter) {
                  _openSteps(false);
                  unawaited(_play(from: chapter.start));
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// The time bar, and under it play or pause, the time, and the three
  /// switches, on a shade that lets them be read over any picture.
  Widget _controls(Strings s, Film film) {
    final length = film.length.inMilliseconds.toDouble();
    final at = (_dragging ?? _player.position.inMilliseconds.toDouble()).clamp(
      0.0,
      length,
    );
    final time =
        '${clock(Duration(milliseconds: at.round()))} / ${clock(film.length)}';
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Color(0xCC000000)],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 18, 8, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                container: true,
                label: s.tutorialPosition,
                child: SliderTheme(
                  data: SliderThemeData(
                    trackHeight: 3,
                    activeTrackColor: Colors.white,
                    inactiveTrackColor: Colors.white30,
                    thumbColor: Colors.white,
                    overlayColor: Colors.white24,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 14,
                    ),
                  ),
                  child: Slider(
                    max: length,
                    value: at,
                    semanticFormatterCallback: (value) =>
                        clock(Duration(milliseconds: value.round())),
                    onChanged: (value) {
                      _idle?.cancel();
                      setState(() => _dragging = value);
                    },
                    onChangeEnd: _seekTo,
                  ),
                ),
              ),
              Row(
                children: [
                  _FilmButton(
                    key: const ValueKey('tutorial-play'),
                    symbol: _player.playing ? Symbol.pause : Symbol.play,
                    label: _player.playing ? s.pause : s.play,
                    onPressed: _playOrPause,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          time,
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ),
                  _FilmButton(
                    symbol: Symbol.captions,
                    label: _captions
                        ? s.tutorialCaptionsOff
                        : s.tutorialCaptionsOn,
                    lit: _captions,
                    onPressed: _toggleCaptions,
                  ),
                  _FilmButton(
                    symbol: TutorialPage.sound ? Symbol.sound : Symbol.soundOff,
                    label: TutorialPage.sound
                        ? s.tutorialSoundOff
                        : s.tutorialSoundOn,
                    onPressed: _toggleSound,
                  ),
                  _FilmButton(
                    symbol: Symbol.list,
                    label: s.tutorialSteps,
                    onPressed: () => _openSteps(true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A round-cornered square button over the film: a white symbol, named
/// by its [label] for a long press, a pointer and a screen reader.
class _FilmButton extends StatelessWidget {
  const _FilmButton({
    super.key,
    required this.symbol,
    required this.label,
    required this.onPressed,
    this.size = 44,
    this.lit = false,
    this.backed = false,
  });

  final Symbol symbol;
  final String label;
  final VoidCallback onPressed;
  final double size;

  /// What it switches is on.
  final bool lit;

  /// Stands alone over the picture, on a shade of its own.
  final bool backed;

  @override
  Widget build(BuildContext context) {
    final big = size > 44;
    return IconButton(
      tooltip: label,
      onPressed: onPressed,
      icon: SymbolIcon(symbol, size: big ? 30 : 22, color: Colors.white),
      style: IconButton.styleFrom(
        fixedSize: Size.square(size),
        minimumSize: Size.square(size),
        padding: EdgeInsets.zero,
        backgroundColor: big || backed
            ? const Color(0x99000000)
            : (lit ? Colors.white24 : Colors.transparent),
        highlightColor: Colors.white24,
        hoverColor: Colors.white12,
        focusColor: Colors.white24,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(big ? size / 2 : 10),
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
      ),
    );
  }
}

/// The film's words, at the foot of the picture.
class _Caption extends StatelessWidget {
  const _Caption(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xB3000000),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 15,
            height: 1.35,
            color: Colors.white,
          ),
        ),
      ),
    ),
  );
}

/// The film's steps, in a card at the end of the screen: when each
/// starts, and its name in the film's language. A tap on one plays from
/// there.
class _StepList extends StatelessWidget {
  const _StepList({
    required this.s,
    required this.film,
    required this.at,
    required this.onStep,
    required this.onClose,
  });

  final Strings s;
  final Film film;

  /// How far the film is: the step it is in is marked.
  final Duration at;
  final ValueChanged<Chapter> onStep;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final now = film.chapters.lastWhere(
      (chapter) => chapter.start <= at,
      orElse: () => film.chapters.first,
    );
    final width = math.min(MediaQuery.sizeOf(context).width, 360.0);
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: SizedBox(
            width: width - 16,
            child: Material(
              color: p.surface,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
                side: BorderSide(color: p.line),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              s.tutorialSteps,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                height: 1.45,
                                color: p.ink,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: s.close,
                          onPressed: onClose,
                          icon: SymbolIcon(
                            Symbol.close,
                            size: 18,
                            color: p.ink,
                          ),
                          style: IconButton.styleFrom(
                            fixedSize: const Size(44, 44),
                            minimumSize: const Size(44, 44),
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, thickness: 1, color: p.line),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final chapter in film.chapters)
                            Semantics(
                              button: true,
                              selected: identical(chapter, now),
                              child: InkWell(
                                onTap: () => onStep(chapter),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        clock(chapter.start),
                                        style: TextStyle(
                                          fontSize: 14,
                                          height: 1.4,
                                          color: p.muted,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          chapter.title,
                                          style: TextStyle(
                                            fontSize: 14,
                                            height: 1.4,
                                            fontWeight: identical(chapter, now)
                                                ? FontWeight.w700
                                                : FontWeight.w400,
                                            color: identical(chapter, now)
                                                ? p.accent
                                                : p.ink,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
