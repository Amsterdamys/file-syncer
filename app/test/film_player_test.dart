import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/film_player.dart';
import 'package:video_player/video_player.dart';

/// What the systems' players say of a film once it is opened, and whether
/// there is anything to show then.
void main() {
  const good = VideoPlayerValue(
    duration: Duration(seconds: 12),
    size: Size(1920, 1080),
    isInitialized: true,
  );

  test('a film with a length and a picture can be shown', () {
    expect(filmTrouble(good), isNull);
  });

  test('one that the system names an error for cannot', () {
    expect(
      filmTrouble(const VideoPlayerValue.erroneous('no decoder')),
      'no decoder',
    );
  });

  test('nor one the player on Windows could not read: it says that it is '
      'ready, and nothing more', () {
    expect(
      filmTrouble(
        const VideoPlayerValue(duration: Duration.zero, isInitialized: false),
      ),
      isNotNull,
    );
  });

  test('nor one that has sound alone', () {
    expect(filmTrouble(good.copyWith(size: Size.zero)), isNotNull);
  });
}
