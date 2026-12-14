/// Looking into a source folder of auto-sync: which files are in it now,
/// which are left out, and whether two folders overlap.
library;

import 'dart:io';

import 'sync_store.dart';

/// What one look into a folder found.
class ScanResult {
  const ScanResult(this.files, {this.problem, this.complete = true});

  /// The files, by their paths inside the folder (parts joined with `/`).
  final Map<String, SyncFile> files;

  /// The folder itself could not be read: nothing is known of it, and
  /// [files] is empty for that reason alone.
  final SourceProblem? problem;

  /// Whether all of the folder was seen. A folder inside it that could
  /// not be read, or a file that could not be looked at, makes the look
  /// incomplete: what was found is there, and what was not found may be.
  final bool complete;

  /// Whether the look proves what is not there: only then may a file
  /// that was not found count as gone.
  bool get ok => problem == null && complete;

  int get count => files.length;
  int get bytes => files.values.fold(0, (all, file) => all + file.bytes);
}

/// The deepest folder inside a source folder whose files are sent: the
/// receiver takes no folder deeper than this.
const int kSyncMaxDepth = 24;

const _tempEndings = [
  '.screensync.part',
  '.crdownload',
  '.part',
  '.partial',
  '.download',
  '.tmp',
  '.temp',
];

/// Whether a file or folder of this [name] is left out: hidden ones,
/// half-written and temporary files (this app's own `*.screensync.part`,
/// a browser's `.crdownload`, `.part`, `.download`, an editor's `~$…`).
bool syncLeavesOut(String name) {
  if (name.isEmpty || name.startsWith('.') || name.startsWith('~\$')) {
    return true;
  }
  final lower = name.toLowerCase();
  return _tempEndings.any(lower.endsWith) ||
      lower == 'thumbs.db' ||
      lower == 'desktop.ini';
}

String _sep(String path) => path.replaceAll(r'\', '/');

/// [path] as it is compared: absolute, with links followed where it
/// exists, `/` between its parts, no `/` at its end, and in lower case
/// on the systems whose disks do not tell cases apart.
String syncPathKey(String path, {bool? foldCase}) {
  var full = _sep(Directory(path).absolute.path);
  while (full.length > 1 && full.endsWith('/')) {
    full = full.substring(0, full.length - 1);
  }
  // Links are followed in the part of the path that exists; what is
  // not there (yet) is compared as it is written.
  var head = full;
  var tail = '';
  while (true) {
    try {
      if (FileSystemEntity.typeSync(head) != FileSystemEntityType.notFound) {
        head = _sep(Directory(head).resolveSymbolicLinksSync());
        break;
      }
    } on FileSystemException {
      // Compared as written.
    }
    final cut = head.lastIndexOf('/');
    if (cut <= 0) break;
    tail = '${head.substring(cut)}$tail';
    head = head.substring(0, cut);
  }
  full = '$head$tail';
  return (foldCase ?? (Platform.isMacOS || Platform.isWindows))
      ? full.toLowerCase()
      : full;
}

/// Whether the folders [a] and [b] are the same, or one lies in the
/// other.
bool syncFoldersOverlap(String a, String b, {bool? foldCase}) {
  final x = syncPathKey(a, foldCase: foldCase);
  final y = syncPathKey(b, foldCase: foldCase);
  return x == y || x.startsWith('$y/') || y.startsWith('$x/');
}

/// Looks into [root] and everything under it: names, sizes and times of
/// change; no file is opened. [skip] are whole paths that are left out
/// (as [syncPathKey] writes them): what auto-sync itself saved.
///
/// Left out: what [syncLeavesOut] names, folders that are links, links
/// to files outside [root], and everything deeper than [kSyncMaxDepth].
/// Never throws.
Future<ScanResult> scanSyncFolder(
  Directory root, {
  Set<String> skip = const {},
  bool? foldCase,
}) async {
  final String top;
  try {
    if (!await root.exists()) {
      return const ScanResult({}, problem: SourceProblem.gone);
    }
    top = _sep(await root.resolveSymbolicLinks());
  } on FileSystemException {
    return const ScanResult({}, problem: SourceProblem.noAccess);
  }
  final files = <String, SyncFile>{};
  var complete = true;
  final fold = foldCase ?? (Platform.isMacOS || Platform.isWindows);

  Future<void> look(Directory dir, String prefix, int depth) async {
    final List<FileSystemEntity> entries;
    try {
      entries = await dir.list(followLinks: false).toList();
    } on FileSystemException {
      complete = false;
      return;
    }
    for (final entry in entries) {
      final name = _sep(entry.path).split('/').last;
      if (syncLeavesOut(name)) continue;
      final rel = '$prefix$name';
      try {
        if (entry is Directory) {
          if (depth < kSyncMaxDepth) await look(entry, '$rel/', depth + 1);
          continue;
        }
        final path = entry.path;
        if (entry is Link) {
          // A link counts when it leads to a file inside the folder.
          final target = _sep(await entry.resolveSymbolicLinks());
          if (!target.startsWith('$top/')) continue;
          if (await FileSystemEntity.type(target) !=
              FileSystemEntityType.file) {
            continue;
          }
        }
        if (skip.isNotEmpty) {
          final whole = '$top/$rel';
          if (skip.contains(fold ? whole.toLowerCase() : whole)) continue;
        }
        final stat = await File(path).stat();
        if (stat.type != FileSystemEntityType.file) continue;
        files[rel] = SyncFile(
          rel,
          stat.size,
          stat.modified.millisecondsSinceEpoch,
        );
      } on FileSystemException {
        // A link that leads nowhere is no file; anything else that
        // cannot be looked at may be one.
        if (entry is! Link) complete = false;
      }
    }
  }

  // The folder itself must be listable: else nothing is known.
  try {
    await root.list(followLinks: false).take(1).toList();
  } on FileSystemException {
    return const ScanResult({}, problem: SourceProblem.noAccess);
  }
  await look(root, '', 0);
  return ScanResult(files, complete: complete);
}

/// The folder's own name: the last part of [path].
String syncFolderName(String path) {
  final parts = _sep(path).split('/').where((part) => part.isNotEmpty);
  return parts.isEmpty ? '' : parts.last;
}

/// The path of the folder that [path] lies in; empty when it has none.
String syncParentPath(String path) {
  var clean = _sep(path);
  while (clean.length > 1 && clean.endsWith('/')) {
    clean = clean.substring(0, clean.length - 1);
  }
  final cut = clean.lastIndexOf('/');
  if (cut < 0) return '';
  final parent = cut == 0 ? '/' : clean.substring(0, cut);
  return path.contains(r'\') ? parent.replaceAll('/', r'\') : parent;
}
