/// The small file that says which version of the app is the newest, and
/// the signature that says the file is the owner's.
///
/// Plain Dart, no Flutter: `tool/update_file.dart` writes and signs the
/// file with the same code that the app reads and checks it with.
library;

import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

/// Where the published versions are: the repository's releases. A build
/// made only to try the updater can look elsewhere (`--dart-define`); the
/// packaging scripts never set that.
const String kUpdateFrom = String.fromEnvironment(
  'FS_UPDATE_FROM',
  defaultValue: 'https://github.com/Amsterdamys/file-syncer/releases/',
);

/// The public half of the key that signs every update, in base64. The
/// private half is on the build Mac and nowhere else
/// (`docs/releasing.md`). The app installs nothing that is not signed
/// with it. A build made only to try the updater can trust another key.
const String kUpdateKey = String.fromEnvironment(
  'FS_UPDATE_KEY',
  defaultValue: 'dtO/4kuOfXfut/qGNVsLSAHziltlKiStrnZmsKav7nY=',
);

/// No file of an update is bigger than this.
const int kUpdateMaxBytes = 500 * 1024 * 1024;

/// The names of the two small files of a release.
const String kUpdateInfoName = 'update.json';
const String kUpdateSignatureName = 'update.json.sig';

/// The address of the file that says which version is the newest, among
/// the releases at [from].
Uri infoAddress(String from) =>
    Uri.parse('${from}latest/download/$kUpdateInfoName');

/// The address of its signature.
Uri signatureAddress(String from) =>
    Uri.parse('${from}latest/download/$kUpdateSignatureName');

/// The address of the file called [name] of the release [version].
Uri fileAddress(String from, String version, String name) =>
    Uri.parse('${from}download/v$version/$name');

/// The page of the newest release, for a person to read and download from.
Uri pageAddress(String from) => Uri.parse('${from}latest');

/// One file of a release: what it is called, how big it is, and the
/// SHA-256 of what is in it, in small hex letters.
class UpdateFile {
  const UpdateFile({
    required this.name,
    required this.bytes,
    required this.sha256,
  });

  final String name;
  final int bytes;
  final String sha256;

  Map<String, Object?> toJson() => {
    'name': name,
    'bytes': bytes,
    'sha256': sha256,
  };

  static final _name = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$');
  static final _sum = RegExp(r'^[0-9a-f]{64}$');

  /// The file in [json]; `null` when anything about it is not as it must
  /// be. The name becomes part of an address and of a path: it has no
  /// way out of either.
  static UpdateFile? fromJson(Object? json) {
    if (json is! Map) return null;
    final name = json['name'];
    final bytes = json['bytes'];
    final sha256 = json['sha256'];
    if (name is! String || !_name.hasMatch(name)) return null;
    if (bytes is! int || bytes < 1 || bytes > kUpdateMaxBytes) return null;
    if (sha256 is! String || !_sum.hasMatch(sha256)) return null;
    return UpdateFile(name: name, bytes: bytes, sha256: sha256);
  }
}

/// How many lines of what is new a version shows at most.
const int kNewsMost = 5;

/// How many signs one such line has at most.
const int kNewsLineLength = 120;

final _newsLanguage = RegExp(r'^[a-z]{2,3}$');
final _notOneLine = RegExp(r'[\s\u0000-\u001f\u007f]+');

/// One line of what is new, as it is shown: on one line, without empty
/// room around it, and no longer than [kNewsLineLength]. `null` when
/// [json] is no text or says nothing.
String? _newsLine(Object? json) {
  if (json is! String) return null;
  final line = json.replaceAll(_notOneLine, ' ').trim();
  if (line.isEmpty) return null;
  // Counted and cut by whole signs, so that none is cut in two.
  final signs = line.runes;
  if (signs.length <= kNewsLineLength) return line;
  return '${String.fromCharCodes(signs.take(kNewsLineLength)).trimRight()}…';
}

/// What is new in a version, by language ("en", "ru"), as [json] has it.
///
/// Read forgivingly, unlike the rest of the file: these are words for
/// the pop-up, and words that are not as they must be must never stop
/// an update. What is no text is left out, as are the lines after the
/// first [kNewsMost]; a language left with no line is not there.
Map<String, List<String>> readNews(Object? json) {
  if (json is! Map) return const {};
  final read = <String, List<String>>{};
  for (final MapEntry(:key, :value) in json.entries) {
    if (key is! String || !_newsLanguage.hasMatch(key)) continue;
    if (value is! List) continue;
    final lines = value.map(_newsLine).nonNulls.take(kNewsMost).toList();
    if (lines.isNotEmpty) read[key] = lines;
  }
  return read;
}

/// The lines of [news] for somebody who reads [language]: in that
/// language, else in English, else none.
List<String> newsFor(Map<String, List<String>> news, String language) =>
    news[language] ?? news['en'] ?? const [];

/// A published version: its name ("1.3.0"), the number that tells which
/// version is newer, its file for each system ("windows", "android",
/// "macos"), and in a few lines what is new in it, by language.
/// The most versions before the newest whose lines a file brings along.
const int kEarlierMost = 10;

final _versionShape = RegExp(r'^\d{1,4}\.\d{1,4}\.\d{1,4}$');

/// Whether version [a] ("2.1.2") is a later one than [b]; `false` when
/// either is no version.
bool versionAfter(String a, String b) {
  if (!_versionShape.hasMatch(a) || !_versionShape.hasMatch(b)) return false;
  final x = a.split('.').map(int.parse).toList();
  final y = b.split('.').map(int.parse).toList();
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i] > y[i];
  }
  return false;
}

/// What was new in one version, by language.
class VersionNews {
  const VersionNews(this.version, this.news);

  final String version;
  final Map<String, List<String>> news;

  Map<String, Object?> toJson() => {'version': version, 'news': news};
}

/// The lines of the versions before the newest, as a file has them:
/// what can't be read is left out, at most [kEarlierMost] are taken.
List<VersionNews> readEarlier(Object? json) {
  if (json is! List) return const [];
  final read = <VersionNews>[];
  for (final entry in json) {
    if (read.length == kEarlierMost) break;
    if (entry is! Map) continue;
    final version = entry['version'];
    if (version is! String || !_versionShape.hasMatch(version)) continue;
    final news = readNews(entry['news']);
    if (news.isNotEmpty) read.add(VersionNews(version, news));
  }
  return read;
}

class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.build,
    required this.files,
    this.news = const {},
    this.earlier = const [],
  });

  /// What was new in the versions before this one, the newest first: an
  /// app that skipped some shows theirs too.
  final List<VersionNews> earlier;

  /// The lines of the versions before this one that are later than
  /// [version], the app's own.
  List<VersionNews> earlierSince(String version) => [
    for (final one in earlier)
      if (versionAfter(one.version, version) &&
          versionAfter(this.version, one.version))
        one,
  ];

  final String version;
  final int build;
  final Map<String, UpdateFile> files;

  /// What is new, by language; empty when the version says nothing. The
  /// apps up to 1.4.0 do not read it.
  final Map<String, List<String>> news;

  /// What is new, for somebody who reads [language].
  List<String> newsIn(String language) => newsFor(news, language);

  static final _version = RegExp(r'^\d{1,4}\.\d{1,4}\.\d{1,4}$');

  /// Android takes no higher number for a version.
  static const _highest = 2100000000;

  /// What [bytes] say, or `null` when they are not such a file. Checked
  /// strictly: the version becomes part of an address.
  static UpdateInfo? parse(List<int> bytes) {
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      return null;
    }
    if (json is! Map) return null;
    final version = json['version'];
    final build = json['build'];
    final files = json['files'];
    if (version is! String || !_version.hasMatch(version)) return null;
    if (build is! int || build < 1 || build > _highest) return null;
    if (files is! Map) return null;
    final read = <String, UpdateFile>{};
    for (final MapEntry(:key, :value) in files.entries) {
      final file = UpdateFile.fromJson(value);
      if (key is! String || file == null) return null;
      read[key] = file;
    }
    return UpdateInfo(
      version: version,
      build: build,
      files: read,
      news: readNews(json['news']),
      earlier: readEarlier(json['earlier']),
    );
  }

  /// The bytes that are published and signed: text a person can read.
  List<int> encode() => utf8.encode(
    '${const JsonEncoder.withIndent('  ').convert({
      'version': version,
      'build': build,
      'files': {for (final MapEntry(:key, :value) in files.entries) key: value.toJson()},
      // Only when there is something: a version without it is written
      // as it was before there were such lines.
      if (news.isNotEmpty) 'news': news,
      if (earlier.isNotEmpty)
        'earlier': [for (final one in earlier) one.toJson()],
    })}\n',
  );
}

/// Whether [signature] (base64, as the file beside the published one has
/// it) is the Ed25519 signature of exactly [message], made with the
/// private half of [key] (base64). Anything that is no signature or no
/// key fits nothing.
Future<bool> signedBy(List<int> message, String signature, String key) async {
  try {
    final sig = base64.decode(signature.trim());
    final public = base64.decode(key.trim());
    if (sig.length != 64 || public.length != 32) return false;
    return await DartEd25519().verify(
      message,
      signature: Signature(
        sig,
        publicKey: SimplePublicKey(public, type: KeyPairType.ed25519),
      ),
    );
  } catch (_) {
    return false;
  }
}

/// The signature of [message] made with the private key whose 32 bytes
/// are [seed], in base64. Only the tool that publishes has such a key.
Future<String> sign(List<int> message, List<int> seed) async {
  final algorithm = DartEd25519();
  final pair = await algorithm.newKeyPairFromSeed(seed);
  return base64.encode((await algorithm.sign(message, keyPair: pair)).bytes);
}

/// The public half, in base64, of the private key whose 32 bytes are
/// [seed].
Future<String> publicKeyOf(List<int> seed) async {
  final pair = await DartEd25519().newKeyPairFromSeed(seed);
  return base64.encode((await pair.extractPublicKey()).bytes);
}
