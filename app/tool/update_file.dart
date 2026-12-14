// Makes the two small files that tell the installed apps of a new
// version: update.json and update.json.sig (docs/releasing.md).
//
//   dart run tool/update_file.dart key          once: makes the key
//   dart run tool/update_file.dart sign [dist]  for every release
//
// The key signs every update. It is made once, lies outside the
// repository and is never printed; only its public half is, which is
// built into the app (lib/src/update_info.dart).
//
// To try the updater without publishing (docs/lessons.md), both commands
// take --key=FILE (another key than the real one), and sign also takes
// --trust=PUBLIC (the public half a try-out build was given) and
// --version=1.3.0+4 (instead of the pubspec's).
//
// sign also puts into the file what is new in the version: a few lines
// in each language of the app, which the installed apps show when they
// offer it. They are written by version in ../tool/whats_new.json;
// --news=FILE names another list, --news=none signs without lines.

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/update_info.dart';

/// The published files, by the system they are for.
const Map<String, String> kReleaseFiles = {
  'windows': 'FileSyncer-windows-setup.exe',
  'android': 'FileSyncer-android.apk',
  'macos': 'FileSyncer-macos.dmg',
};

/// Where the key lies on the build Mac, beside the key that signs the
/// Android app.
File defaultKeyFile() => File(
  '${Platform.environment['HOME']}/.config/file-syncer/update-signing.key',
);

/// Makes the key and writes it to [file], readable by its owner alone;
/// gives back its public half, in base64. Never over a key that is
/// there: the apps people have trust the first one.
Future<String> makeKey(File file) async {
  if (file.existsSync()) {
    throw StateError(
      'There is a key already. The published apps trust it: making another '
      'would cut them off from every later version.',
    );
  }
  final random = Random.secure();
  final seed = [for (var i = 0; i < 32; i++) random.nextInt(256)];
  file.parent.createSync(recursive: true);
  // Made empty and closed to others first, filled after.
  file.writeAsStringSync('', flush: true);
  final closed = Process.runSync('/bin/chmod', ['600', file.path]);
  if (closed.exitCode != 0) {
    file.deleteSync();
    throw FileSystemException(
      'The key file cannot be closed to others',
      file.path,
    );
  }
  file.writeAsStringSync('${base64.encode(seed)}\n', flush: true);
  return publicKeyOf(seed);
}

/// The version and its number in a `pubspec.yaml` ("version: 1.3.0+4").
(String, int) versionOf(File pubspec) {
  final found = pubspec
      .readAsLinesSync()
      .map(RegExp(r'^version:\s*(\S+)\s*$').firstMatch)
      .nonNulls
      .firstOrNull;
  if (found == null) {
    throw FormatException('No "version: 1.2.3+4" in ${pubspec.path}');
  }
  return versionFrom(found.group(1)!);
}

/// The version and its number in "1.3.0+4".
(String, int) versionFrom(String text) {
  final found = RegExp(r'^(\d+\.\d+\.\d+)\+(\d+)$').firstMatch(text);
  if (found == null) {
    throw FormatException('"$text" is not a version like 1.2.3+4');
  }
  return (found.group(1)!, int.parse(found.group(2)!));
}

/// The options the tool knows.
const Set<String> kOptions = {'key', 'trust', 'version', 'news'};

/// The languages the lines of what is new are written in: the app's.
final List<String> kNewsLanguages = [for (final lang in Lang.values) lang.code];

/// The list the lines of what is new are taken from: the repository's,
/// or the one `--news=` names ([option]); `null` when that says "none",
/// for a version signed without lines.
File? newsFile(String? option) => switch (option) {
  null => File('../tool/whats_new.json'),
  'none' => null,
  final path => File(path),
};

/// What is new in [version], by language, as the list in [file] has it.
///
/// Checked strictly, unlike the app's reading: this is where the lines
/// are written. Every language of the app must have its lines, at most
/// [kNewsMost], each one text the app shows exactly as it stands (at
/// most [kNewsLineLength] signs, on one line). What is wrong is said.
Map<String, List<String>> newsOf(File file, String version) {
  final Object? all;
  try {
    all = jsonDecode(file.readAsStringSync());
  } on FormatException {
    throw FormatException('${file.path} is not a list of what is new');
  }
  if (all is! Map) {
    throw FormatException('${file.path} is not a list of what is new');
  }
  final entry = all[version];
  if (entry == null) {
    throw FormatException(
      'No lines of what is new for version $version in ${file.path}. '
      'Write them first (docs/releasing.md).',
    );
  }
  if (entry is! Map) {
    throw FormatException(
      'What ${file.path} has for version $version is not lines by language',
    );
  }
  for (final language in entry.keys) {
    if (!kNewsLanguages.contains(language)) {
      throw FormatException(
        'Version $version: "$language" is not a language of the app '
        '(${kNewsLanguages.join(', ')})',
      );
    }
  }
  final news = <String, List<String>>{};
  for (final language in kNewsLanguages) {
    final lines = entry[language];
    if (lines is! List || lines.isEmpty) {
      throw FormatException('Version $version has no lines in "$language"');
    }
    if (lines.length > kNewsMost) {
      throw FormatException(
        'Version $version has ${lines.length} lines in "$language": '
        'at most $kNewsMost',
      );
    }
    final taken = <String>[];
    for (final (index, line) in lines.indexed) {
      final where = 'Version $version, "$language", line ${index + 1}';
      if (line is! String) throw FormatException('$where is not text');
      if (line.runes.length > kNewsLineLength) {
        throw FormatException(
          '$where has ${line.runes.length} signs: at most $kNewsLineLength',
        );
      }
      // The app shows a line as it reads it: it must read this one as
      // it is written.
      final shown = readNews({
        language: [line],
      })[language]?.single;
      if (shown != line) {
        throw FormatException(
          '$where must say something, on one line, with single spaces '
          'and no empty room around it',
        );
      }
      taken.add(line);
    }
    news[language] = taken;
  }
  return news;
}

/// The words of a command line and its options (`--name=value`).
/// What was new in the versions of [file] before [version], the newest
/// first, at most [kEarlierMost]: an app that skipped them shows their
/// lines with this update. Each is checked as [newsOf] checks.
List<VersionNews> earlierOf(File file, String version) {
  final Object? all;
  try {
    all = jsonDecode(file.readAsStringSync());
  } on FormatException {
    throw FormatException('${file.path} is not a list of what is new');
  }
  if (all is! Map) {
    throw FormatException('${file.path} is not a list of what is new');
  }
  final before = [
    for (final key in all.keys)
      if (key is String && versionAfter(version, key)) key,
  ]..sort((a, b) => versionAfter(a, b) ? -1 : (versionAfter(b, a) ? 1 : 0));
  return [
    for (final one in before.take(kEarlierMost))
      VersionNews(one, newsOf(file, one)),
  ];
}

(List<String>, Map<String, String>) splitArgs(List<String> args) {
  final words = <String>[];
  final options = <String, String>{};
  for (final arg in args) {
    if (!arg.startsWith('--')) {
      words.add(arg);
      continue;
    }
    final equals = arg.indexOf('=');
    final name = equals < 0 ? '' : arg.substring(2, equals);
    final value = equals < 0 ? '' : arg.substring(equals + 1);
    if (!kOptions.contains(name) || value.isEmpty) {
      throw FormatException('Not an option of this tool: $arg');
    }
    options[name] = value;
  }
  return (words, options);
}

/// What the release in [dist] is: its three files with their sizes and
/// SHA-256 sums, and what is new in it ([news], by language).
Future<UpdateInfo> describe(
  Directory dist, {
  required String version,
  required int build,
  Map<String, List<String>> news = const {},
  List<VersionNews> earlier = const [],
}) async {
  final files = <String, UpdateFile>{};
  for (final MapEntry(key: system, value: name) in kReleaseFiles.entries) {
    final file = File('${dist.path}/$name');
    final sum = await sha256.bind(file.openRead()).first;
    files[system] = UpdateFile(
      name: name,
      bytes: file.lengthSync(),
      sha256: '$sum',
    );
  }
  return UpdateInfo(
    version: version,
    build: build,
    files: files,
    news: news,
    earlier: earlier,
  );
}

/// Writes `update.json` and its signature into [dist], signed with the
/// key in [keyFile]. Nothing is written unless the result is one the
/// apps will take: a file they can read, with the lines of what is new
/// ([news]) as they will show them, signed with the key they trust
/// ([trusted], its public half).
Future<void> publish(
  Directory dist,
  File keyFile, {
  required String version,
  required int build,
  String trusted = kUpdateKey,
  Map<String, List<String>> news = const {},
  List<VersionNews> earlier = const [],
}) async {
  final seed = base64.decode(keyFile.readAsStringSync().trim());
  final info = await describe(
    dist,
    version: version,
    build: build,
    news: news,
    earlier: earlier,
  );
  final bytes = info.encode();
  final read = UpdateInfo.parse(bytes);
  if (read == null) {
    throw FormatException('"$version" with the number $build is no version');
  }
  if (jsonEncode(read.news) != jsonEncode(news) ||
      jsonEncode(read.earlier) != jsonEncode(earlier)) {
    throw const FormatException(
      'The apps would not show the lines of what is new as they are '
      'written. Nothing was written.',
    );
  }
  final signature = await sign(bytes, seed);
  if (!await signedBy(bytes, signature, trusted)) {
    throw StateError(
      'This key is not the one the published apps trust. '
      'Nothing was written.',
    );
  }
  File('${dist.path}/$kUpdateInfoName').writeAsBytesSync(bytes, flush: true);
  File('${dist.path}/$kUpdateSignatureName')
      .writeAsStringSync('$signature\n', flush: true);
}

Future<void> main(List<String> args) async {
  final (words, options) = splitArgs(args);
  final keyFile = options['key'] == null
      ? defaultKeyFile()
      : File(options['key']!);
  switch (words) {
    case ['key']:
      final public = await makeKey(keyFile);
      stdout
        ..writeln('The key was made. Keep a copy of the file somewhere safe.')
        ..writeln(
          'Its public half, for kUpdateKey in lib/src/update_info.dart:',
        )
        ..writeln('  $public');
    case ['sign', ...final rest] when rest.length <= 1:
      final dist = Directory(rest.isEmpty ? '../dist' : rest.single);
      final (version, build) = options['version'] == null
          ? versionOf(File('pubspec.yaml'))
          : versionFrom(options['version']!);
      final list = newsFile(options['news']);
      final news = list == null
          ? const <String, List<String>>{}
          : newsOf(list, version);
      final earlier = list == null
          ? const <VersionNews>[]
          : earlierOf(list, version);
      await publish(
        dist,
        keyFile,
        version: version,
        build: build,
        trusted: options['trust'] ?? kUpdateKey,
        news: news,
        earlier: earlier,
      );
      stdout.writeln(
        'Made: $kUpdateInfoName and $kUpdateSignatureName in ${dist.path}, '
        'for version $version ($build)',
      );
      if (news.isEmpty) {
        stdout.writeln('Without lines of what is new.');
      } else {
        stdout.writeln('What is new, as the apps will show it:');
        for (final MapEntry(key: language, value: lines) in news.entries) {
          for (final line in lines) {
            stdout.writeln('  $language: $line');
          }
        }
      }
      if (earlier.isNotEmpty) {
        stdout.writeln(
          'With the lines of the versions before it, for apps that '
          'skipped them: ${earlier.map((e) => e.version).join(', ')}',
        );
      }
    default:
      stderr.writeln(
        'usage: dart run tool/update_file.dart key | sign [dist] '
        '[--news=FILE|none]',
      );
      exitCode = 64;
  }
}
