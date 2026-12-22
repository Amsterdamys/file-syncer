/// The picture of a file where files are listed: a photo is read by the
/// app itself; of a film and of a document the system makes one, where it
/// knows how (`Shell.smallPicture`).
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'file_names.dart';
import 'symbols.dart';

/// Asks the system for the pictures it makes of files, a few at a time,
/// and remembers of which it makes none.
class SystemPictures {
  SystemPictures(this._make, {this._only});

  /// Whether the app cannot read the file at a path itself, so that also
  /// a photo's picture is the system's to make: a document of an Android
  /// phone, which the app reads only through the phone.
  final bool Function(String path)? _only;

  /// Whether only the system has a picture of the file at [path].
  bool only(String path) => _only?.call(path) ?? false;

  /// A picture of the file at a path, at most so wide and so high, as a
  /// file of a picture holds it; `null` where there is none.
  final Future<Uint8List?> Function(String path, int side) _make;

  /// How many are made at once: each opens a file and reads a piece of a
  /// film.
  static const _atOnce = 3;

  int _going = 0;
  final _waiting = <Completer<void>>[];
  final _none = <String>{};

  /// The picture of the file at [path]; `null` where there is none. Never
  /// throws. Of those that wait the one asked for last is next: who goes
  /// through a long list looks at what came into view last.
  Future<Uint8List?> make(String path, int side) async {
    if (_none.contains(path)) return null;
    if (_going < _atOnce) {
      _going++;
    } else {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    }
    Uint8List? made;
    try {
      made = await _make(path, side);
    } on Object {
      // None, then.
    }
    if (made == null) _none.add(path);
    if (_waiting.isEmpty) {
      _going--;
    } else {
      _waiting.removeLast().complete();
    }
    return made;
  }
}

/// The [SystemPictures] for everything under the app. Without one above,
/// only photos have a picture.
class SystemPicturesScope extends InheritedWidget {
  const SystemPicturesScope({
    super.key,
    required this.pictures,
    required super.child,
  });

  final SystemPictures pictures;

  static SystemPictures? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<SystemPicturesScope>()
      ?.pictures;

  @override
  bool updateShouldNotify(SystemPicturesScope old) => old.pictures != pictures;
}

/// A picture the system makes of the file at [path], at most [side] wide
/// and high.
@immutable
class SystemPicture extends ImageProvider<SystemPicture> {
  const SystemPicture(this.pictures, this.path, this.side);

  final SystemPictures pictures;
  final String path;
  final int side;

  @override
  Future<SystemPicture> obtainKey(ImageConfiguration configuration) =>
      // At once: one that is kept is there with the first frame.
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    SystemPicture key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(
    codec: _load(decode),
    scale: 1,
    debugLabel: 'a picture of a file',
  );

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final made = await pictures.make(path, side);
    if (made == null) throw const FileSystemException('no picture of it');
    return decode(await ui.ImmutableBuffer.fromUint8List(made));
  }

  @override
  bool operator ==(Object other) =>
      other is SystemPicture && other.path == path && other.side == side;

  @override
  int get hashCode => Object.hash(path, side);
}

/// The picture of the file at [path], called [name], filling [width] by
/// [height]; [sign] stands there until it is ready, and for a file that
/// has none. A film has the sign that it plays over its picture.
class FilePicture extends StatelessWidget {
  const FilePicture({
    super.key,
    required this.path,
    required this.name,
    required this.width,
    required this.height,
    required this.sign,
    this.imageKey,
  });

  final String path;
  final String name;
  final double width;
  final double height;
  final Widget sign;

  /// The key of the picture itself.
  final Key? imageKey;

  /// The largest picture the system is asked for: no square is larger.
  static const most = 1024;

  @override
  Widget build(BuildContext context) {
    final kind = fileKind(name);
    final dots = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
    final ImageProvider image;
    final system = SystemPicturesScope.maybeOf(context);
    if (kind == FileKind.image && !(system?.only(path) ?? false)) {
      // Read as wide as it is shown; its height follows.
      image = ResizeImage(
        FileImage(File(path)),
        width: (width * dots).round(),
        policy: ResizeImagePolicy.fit,
      );
    } else {
      if (system == null) return sign;
      // A film that lies on its side fills a square with its height.
      final long = math.max(width, height) * dots * 16 / 9;
      image = SystemPicture(system, path, math.min(most, long.round()));
    }
    final film = kind == FileKind.video;
    return Image(
      key: imageKey,
      image: image,
      width: width,
      height: height,
      fit: BoxFit.cover,
      // A page is known by its top.
      alignment: kind == FileKind.other
          ? Alignment.topCenter
          : Alignment.center,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      filterQuality: FilterQuality.medium,
      frameBuilder: (context, child, frame, atOnce) {
        if (frame == null && !atOnce) return sign;
        if (!film) return child;
        final size = (height * 0.36).clamp(15.0, 46.0);
        return Stack(
          alignment: Alignment.center,
          children: [
            child,
            Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Color(0x99000000),
                shape: BoxShape.circle,
              ),
              child: SymbolIcon(
                Symbol.play,
                size: size * 0.56,
                color: Colors.white,
              ),
            ),
          ],
        );
      },
      errorBuilder: (context, _, _) => sign,
    );
  }
}
