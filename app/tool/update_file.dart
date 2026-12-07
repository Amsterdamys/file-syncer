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

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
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
const Set<String> kOptions = {'key', 'trust', 'version'};

/// The words of a command line and its options (`--name=value`).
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
/// SHA-256 sums.
Future<UpdateInfo> describe(
  Directory dist, {
  required String version,
  required int build,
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
  return UpdateInfo(version: version, build: build, files: files);
}

/// Writes `update.json` and its signature into [dist], signed with the
/// key in [keyFile]. Nothing is written unless the result is one the
/// apps will take: a file they can read, signed with the key they trust
/// ([trusted], its public half).
Future<void> publish(
  Directory dist,
  File keyFile, {
  required String version,
  required int build,
  String trusted = kUpdateKey,
}) async {
  final seed = base64.decode(keyFile.readAsStringSync().trim());
  final bytes = (await describe(dist, version: version, build: build)).encode();
  if (UpdateInfo.parse(bytes) == null) {
    throw FormatException('"$version" with the number $build is no version');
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
      await publish(
        dist,
        keyFile,
        version: version,
        build: build,
        trusted: options['trust'] ?? kUpdateKey,
      );
      stdout.writeln(
        'Made: $kUpdateInfoName and $kUpdateSignatureName in ${dist.path}, '
        'for version $version ($build)',
      );
    default:
      stderr.writeln('usage: dart run tool/update_file.dart key | sign [dist]');
      exitCode = 64;
  }
}
