/// What plays the film of the tutorial: the little the page needs of a
/// player, and the one that the systems' own decoders stand behind.
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

import 'tutorial.dart';

/// A player of one [Film]. It tells its listeners when what it says of
/// itself has changed. Nothing plays before [play].
abstract class FilmPlayer extends ChangeNotifier {
  /// Makes [film] ready to play, from its start, and does not play it.
  /// Throws when this device cannot play it.
  Future<void> open(Film film);

  bool get playing;

  /// How far the film is.
  Duration get position;

  /// The film's words at [position]; `null` where it has none.
  String? get caption;

  /// The picture, in the film's own shape.
  Widget view();

  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration to);

  /// Lets the film's sound be heard ([on]), or not.
  Future<void> setSound(bool on);
}

/// The film played by the system the app runs on, through `video_player`
/// (on Windows `video_player_win`, which uses Media Foundation).
class VideoFilmPlayer extends FilmPlayer {
  VideoFilmPlayer({this.bundle});

  /// Where the captions are read from; the app's own assets without one.
  final AssetBundle? bundle;

  VideoPlayerController? _video;
  bool _closed = false;

  @override
  Future<void> open(Film film) async {
    final video = VideoPlayerController.asset(
      film.video,
      closedCaptionFile: (bundle ?? rootBundle)
          .loadString(film.captions)
          .then<ClosedCaptionFile>(WebVTTCaptionFile.new),
      // Opening the film does not stop the music the user listens to.
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    try {
      // Silent from the first frame on: the sound is the user's to turn on.
      await video.setVolume(0);
      await video.initialize();
      if (video.value.hasError) {
        throw StateError(video.value.errorDescription ?? 'The film failed');
      }
    } on Object {
      await video.dispose();
      rethrow;
    }
    if (_closed) {
      await video.dispose();
      return;
    }
    _video = video..addListener(notifyListeners);
  }

  @override
  bool get playing => _video?.value.isPlaying ?? false;

  @override
  Duration get position => _video?.value.position ?? Duration.zero;

  @override
  String? get caption {
    final text = _video?.value.caption.text ?? '';
    return text.isEmpty ? null : text;
  }

  @override
  Widget view() {
    final video = _video;
    if (video == null) return const SizedBox.shrink();
    return AspectRatio(
      aspectRatio: video.value.aspectRatio,
      child: VideoPlayer(video),
    );
  }

  @override
  Future<void> play() async => _video?.play();

  @override
  Future<void> pause() async => _video?.pause();

  @override
  Future<void> seek(Duration to) async => _video?.seekTo(to);

  @override
  Future<void> setSound(bool on) async => _video?.setVolume(on ? 1 : 0);

  @override
  void dispose() {
    _closed = true;
    final video = _video;
    _video = null;
    video?.removeListener(notifyListeners);
    video?.dispose();
    super.dispose();
  }
}
