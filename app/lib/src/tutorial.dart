/// The film that shows how the app is used: which one a language gets,
/// and what `assets/tutorial/manifest.json` says of it.
library;

import 'dart:convert';

import 'package:flutter/services.dart';

import 'l10n.dart';

/// Where the films are among the app's assets.
const _folder = 'assets/tutorial';

/// One step of the film: where it starts and what it is called, in the
/// film's language.
class Chapter {
  const Chapter(this.start, this.title);

  final Duration start;
  final String title;
}

/// The film of one language. [video], [poster] and [captions] are the
/// names of assets.
class Film {
  const Film({
    required this.video,
    required this.poster,
    required this.captions,
    required this.length,
    required this.chapters,
  });

  final String video;

  /// The picture shown until the film plays.
  final String poster;

  /// The film's words as WebVTT.
  final String captions;
  final Duration length;
  final List<Chapter> chapters;
}

/// How the manifest names the language of the film of [lang] (its
/// `locale`), which is also the film's folder.
String filmKey(Lang lang) => switch (lang) {
  Lang.en => 'en',
  Lang.ru => 'ru',
  Lang.sr => 'sr-Latn',
};

/// The film of [lang], as the manifest in [bundle] describes it. A
/// manifest that does not have it, or not in the form expected, is a
/// [FormatException].
Future<Film> loadFilm(AssetBundle bundle, Lang lang) async {
  final text = await bundle.loadString('$_folder/manifest.json');
  try {
    final all = jsonDecode(text) as Map<String, dynamic>;
    // The manifest lists Serbian under "sr" and names it "sr-Latn".
    final film = all.values.cast<Map<String, dynamic>>().firstWhere(
      (film) => film['locale'] == filmKey(lang),
      orElse: () =>
          throw FormatException('No film for ${filmKey(lang)} in the manifest'),
    );
    return Film(
      video: '$_folder/${film['video'] as String}',
      poster: '$_folder/${film['poster'] as String}',
      captions: '$_folder/${film['captions'] as String}',
      length: Duration(milliseconds: film['durationMs'] as int),
      chapters: [
        for (final chapter in film['chapters'] as List<dynamic>)
          Chapter(
            Duration(milliseconds: (chapter as Map)['startMs'] as int),
            chapter['title'] as String,
          ),
      ],
    );
  } on TypeError {
    throw FormatException('No film for ${filmKey(lang)} in the manifest');
  }
}

/// [at] as a player shows it: minutes and two digits of seconds, "0:27".
String clock(Duration at) {
  final seconds = at.inSeconds < 0 ? 0 : at.inSeconds;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}
