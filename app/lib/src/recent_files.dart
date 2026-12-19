/// The files that came to this device or were changed on it last, whatever
/// kind they are: what the page **Recent files** lists (`recent_page.dart`).
///
/// An Android phone asks the system's media store ([recentOfRows]); a
/// computer looks into the user's own folders ([recentInFolders]). Nothing
/// of it is kept.
library;

import 'dart:io';
import 'dart:isolate';

import 'recent_system.dart';
import 'sync_scan.dart' show syncLeavesOut;

/// How many files are listed: the newest.
const int kRecentMost = 300;

/// One file of the list.
class RecentFile {
  const RecentFile({required this.path, required this.bytes, required this.at});

  final String path;
  final int bytes;

  /// When it came to this device or was last changed, whichever is later.
  final DateTime at;

  static List<String> _parts(String path) => path.split(RegExp(r'[/\\]'));

  String get name => _parts(path).last;

  /// The name of the folder it lies in; none at the top of a phone's
  /// storage, whose own name is only a number.
  String get folder {
    if (_atTheTop.hasMatch(path)) return '';
    final parts = _parts(path);
    return parts.length < 2 ? '' : parts[parts.length - 2];
  }

  static final _atTheTop = RegExp(r'^/storage/(emulated/\d+|[^/]+)/[^/]+$');
}

/// What was found.
class RecentFound {
  const RecentFound(this.files, {this.closed = const []});

  /// The newest first.
  final List<RecentFile> files;

  /// The folders, by their own names, that the system does not let the app
  /// look into.
  final List<String> closed;
}

/// Folders of programs' parts and source code.
const _neverIn = {'node_modules', '__pycache__'};

/// What a Mac shows as one thing though it is a folder: what lies in it is
/// nobody's to send.
const _packages = [
  '.app',
  '.appex',
  '.bundle',
  '.framework',
  '.plugin',
  '.photoslibrary',
  '.photolibrary',
  '.aplibrary',
  '.imovielibrary',
  '.fcpbundle',
  '.tvlibrary',
  '.musiclibrary',
  '.logicx',
  '.band',
  '.rtfd',
  '.pages',
  '.numbers',
  '.key',
  '.sparsebundle',
  '.xcodeproj',
  '.xcworkspace',
];

/// The backups of its messages that WhatsApp writes every night.
final _backup = RegExp(r'\.crypt\d+$', caseSensitive: false);

/// What an Android app keeps for itself, and the logs a Xiaomi phone writes
/// beside the user's files, some every day.
final _ofApps = RegExp(
  r'/(Android/(data|obb)|MIUI/(debug_log|BugReportCache))/',
  caseSensitive: false,
);

/// Whether the file at [path] is one that nobody sends: hidden, half-written
/// or temporary, in a hidden folder, in one of a program's parts, a log of
/// the phone, or a backup an app writes for itself.
bool recentLeavesOut(String path) {
  final whole = path.replaceAll(r'\', '/');
  if (_backup.hasMatch(whole) || _ofApps.hasMatch(whole)) return true;
  return whole
      .split('/')
      .where((part) => part.isNotEmpty)
      .any((part) => syncLeavesOut(part) || _neverIn.contains(part));
}

/// The latest of [times]. One that lies in the future says nothing (a
/// camera with a wrong clock): such a file would be on top for years.
/// `null` when none is left.
DateTime? recentTime(DateTime now, List<DateTime?> times) {
  final latest = now.add(const Duration(minutes: 5));
  DateTime? best;
  for (final time in times) {
    if (time == null || time.isAfter(latest)) continue;
    if (best == null || time.isAfter(best)) best = time;
  }
  return best;
}

/// The newest [most] of [files], the newest first; of two of the same
/// moment the one whose name comes first.
List<RecentFile> _newest(List<RecentFile> files, int most) {
  files.sort((a, b) {
    final byTime = b.at.compareTo(a.at);
    return byTime != 0 ? byTime : a.path.compareTo(b.path);
  });
  return files.length > most ? files.sublist(0, most) : files;
}

/// What an Android phone's media store says of its files ([rows]: `path`,
/// `bytes`, and `added` and `modified` in milliseconds), as a list.
RecentFound recentOfRows(
  List<Object?> rows, {
  DateTime? now,
  int most = kRecentMost,
}) {
  final at = now ?? DateTime.now();
  final files = <String, RecentFile>{};
  // A file may say any number, also one that no calendar has.
  DateTime? time(Object? ms) => ms is int && ms > 0 && ms <= 8640000000000000
      ? DateTime.fromMillisecondsSinceEpoch(ms)
      : null;
  for (final row in rows) {
    if (row is! Map) continue;
    final path = row['path'];
    final bytes = row['bytes'];
    if (path is! String || bytes is! int || bytes <= 0) continue;
    if (recentLeavesOut(path)) continue;
    final when = recentTime(at, [time(row['added']), time(row['modified'])]);
    if (when == null) continue;
    files[path] = RecentFile(path: path, bytes: bytes, at: when);
  }
  return RecentFound(_newest(files.values.toList(), most));
}

/// The newest files of [folders] and all below them. It reads names,
/// sizes and times; no file is opened, no link is followed. It stops
/// after [patience], or after [entries] files and folders, with what it
/// has found by then, so the folders that matter most come first. (The time
/// in which a Mac asks the user about one of them does not count.)
///
/// [cameAt] says when a file came to this computer, where the system knows
/// ([cameHere]).
RecentFound lookForRecent(
  List<String> folders, {
  int most = kRecentMost,
  Duration patience = const Duration(seconds: 12),
  int entries = 300000,
  DateTime? now,
  DateTime? Function(String path, FileStat stat) cameAt = cameHere,
}) {
  final at = now ?? DateTime.now();
  final since = Stopwatch()..start();
  var left = entries;
  var files = <RecentFile>[];
  final closed = <String>[];
  // Nothing older is of use once the list is full.
  DateTime? oldest;

  bool over() => left <= 0 || since.elapsed > patience;

  void keep(RecentFile file) {
    if (oldest case final limit? when file.at.isBefore(limit)) return;
    files.add(file);
    if (files.length < most * 4) return;
    files = _newest(files, most);
    oldest = files.last.at;
  }

  void look(Directory folder, {bool top = false}) {
    if (over()) return;
    final List<FileSystemEntity> inside;
    // Here a Mac asks the user whether the app may look into the folder, and
    // waits for the answer. That is the user's time, not this look's.
    if (top) since.stop();
    try {
      inside = folder.listSync(followLinks: false);
    } on FileSystemException catch (error) {
      // Not there: nothing to say. Kept closed: it is named.
      if (top && !_notThere.contains(error.osError?.errorCode)) {
        closed.add(RecentFile(path: folder.path, bytes: 0, at: at).name);
      }
      return;
    } finally {
      since.start();
    }
    String nameOf(FileSystemEntity one) =>
        one.path.split(Platform.pathSeparator).last;
    // Source code: everything in it changes all the time.
    if (!top && inside.any((one) => nameOf(one) == '.git')) return;
    final deeper = <Directory>[];
    for (final one in inside) {
      if (--left <= 0 || over()) return;
      final name = nameOf(one);
      if (syncLeavesOut(name)) continue;
      if (one is Directory) {
        if (_neverIn.contains(name)) continue;
        final lower = name.toLowerCase();
        if (Platform.isMacOS && _packages.any(lower.endsWith)) continue;
        deeper.add(one);
      } else if (one is File) {
        if (_backup.hasMatch(name)) continue;
        final FileStat stat;
        try {
          stat = one.statSync();
        } on FileSystemException {
          continue;
        }
        if (stat.type != FileSystemEntityType.file || stat.size <= 0) continue;
        final when = recentTime(at, [stat.modified, cameAt(one.path, stat)]);
        if (when == null) continue;
        keep(RecentFile(path: one.path, bytes: stat.size, at: when));
      }
    }
    for (final one in deeper) {
      look(one);
    }
  }

  for (final (i, folder) in folders.indexed) {
    // One that lies in another of the list is seen there.
    final inAnother = folders.indexed.any(
      (other) =>
          other.$1 != i &&
          (folder == other.$2
              ? other.$1 < i
              : folder.startsWith('${other.$2}${Platform.pathSeparator}')),
    );
    if (!inAnother) look(Directory(folder), top: true);
  }
  return RecentFound(_newest(files, most), closed: closed);
}

/// What a system says of a path that is not there.
const _notThere = {2, 3};

/// [lookForRecent] in an isolate of its own: a large folder takes a while,
/// and a Mac asks the user before it lets the app look into some of them.
Future<RecentFound> recentInFolders(List<String> folders) =>
    Isolate.run(() => lookForRecent(folders));
