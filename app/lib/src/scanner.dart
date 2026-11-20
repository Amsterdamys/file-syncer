import 'dart:io';

/// How long a screenshot must sit untouched before it is sent; a younger file
/// may still be being written.
const Duration kMinAge = Duration(seconds: 2);

/// The part of [f]'s path after the last `/`.
String fileName(File f) => f.path.substring(f.path.lastIndexOf('/') + 1);

/// The screenshots in [dir] to send now, oldest first (ties by name).
///
/// Skips names starting with a dot (Android keeps in-progress and trashed
/// screenshots as `.pending-…` and `.trashed-…`), files modified less than
/// [kMinAge] before [now], names [isSent] knows, and anything that isn't a
/// plain file. A missing folder has nothing to send.
Future<List<File>> filesToSend(
  Directory dir,
  bool Function(String name) isSent,
  DateTime now,
) async {
  if (!await dir.exists()) return [];
  final found = <(File, DateTime)>[];
  await for (final entity in dir.list(followLinks: false)) {
    if (entity is! File) continue;
    final name = fileName(entity);
    if (name.startsWith('.') || isSent(name)) continue;
    final modified = (await entity.stat()).modified;
    if (now.difference(modified) < kMinAge) continue;
    found.add((entity, modified));
  }
  found.sort((a, b) {
    final byTime = a.$2.compareTo(b.$2);
    return byTime != 0 ? byTime : fileName(a.$1).compareTo(fileName(b.$1));
  });
  return [for (final (file, _) in found) file];
}
