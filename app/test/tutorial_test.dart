import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/tutorial.dart';

/// The app's assets as they lie in the project, read from the disk.
class DiskBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(File(key).readAsBytesSync());
}

void main() {
  final bundle = DiskBundle();

  test('each language has its film: en, ru, and sr-Latn for Serbian', () {
    expect(filmKey(Lang.en), 'en');
    expect(filmKey(Lang.ru), 'ru');
    expect(filmKey(Lang.sr), 'sr-Latn');
  });

  test('the time is said in minutes and seconds', () {
    expect(clock(Duration.zero), '0:00');
    expect(clock(const Duration(seconds: 27)), '0:27');
    expect(clock(const Duration(seconds: 75)), '1:15');
    expect(clock(const Duration(milliseconds: 6500)), '0:06');
  });

  for (final lang in Lang.values) {
    test('the film in ${lang.code}: 75 seconds, eight steps from zero on, '
        'and every file it names is there', () async {
      final film = await loadFilm(bundle, lang);
      final folder = 'assets/tutorial/${filmKey(lang)}';
      expect(film.video, '$folder/tutorial.mp4');
      expect(film.poster, '$folder/poster.jpg');
      expect(film.captions, '$folder/captions.vtt');
      for (final path in [film.video, film.poster, film.captions]) {
        expect(File(path).existsSync(), isTrue, reason: path);
      }
      expect(film.length, const Duration(seconds: 75));
      expect(film.chapters, hasLength(8));
      expect(film.chapters.first.start, Duration.zero);
      for (final (i, chapter) in film.chapters.indexed) {
        expect(chapter.title.trim(), isNotEmpty);
        expect(chapter.start, lessThan(film.length));
        if (i > 0) {
          expect(chapter.start, greaterThan(film.chapters[i - 1].start));
        }
      }
    });
  }

  test('the steps are named in the film\'s own language', () async {
    final english = await loadFilm(bundle, Lang.en);
    expect(english.chapters[2].title, 'Step 1 • Install File Syncer');
    expect(english.chapters[2].start, const Duration(seconds: 13));
    for (final lang in [Lang.ru, Lang.sr]) {
      final film = await loadFilm(bundle, lang);
      expect(film.chapters[2].title, isNot(english.chapters[2].title));
    }
  });

  test('every file of the films is packed into the app', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- assets/tutorial/manifest.json'));
    final manifest = jsonDecode(
      File('assets/tutorial/manifest.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(manifest, hasLength(Lang.values.length));
    for (final film in manifest.values) {
      final folder = ((film as Map)['video'] as String).split('/').first;
      expect(folder, film['locale']);
      expect(pubspec, contains('- assets/tutorial/$folder/'));
    }
  });

  test('a manifest without the language is an error, not another film', () {
    expect(loadFilm(_Fixed('{}'), Lang.en), throwsFormatException);
    expect(
      loadFilm(_Fixed('{"en": {"locale": "en"}}'), Lang.en),
      throwsFormatException,
    );
  });
}

class _Fixed extends CachingAssetBundle {
  _Fixed(this.text);

  final String text;

  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(utf8.encode(text));
}
