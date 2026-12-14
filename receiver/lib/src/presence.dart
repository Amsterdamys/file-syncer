import 'dart:async';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';

import 'filename.dart';
import 'free_name.dart';

/// Suffix of the temporary file an upload is written to before its rename.
const String kPartSuffix = '.screensync.part';

/// Works out the SHA-256 of a file, as `sha256OfFile` does: what a
/// receiver reads its files with, so that a test can put its own in.
typedef FileHasher = Future<String> Function(
  File file, {
  bool Function()? cancelled,
  void Function(int bytes)? onProgress,
});

/// What stands where a file a sender names would be saved.
class Located {
  const Located._(this.why, this.path, this.dir, this.name, this.size, this.at);

  /// It cannot be told, and why.
  const Located.unknown(CheckWhy why) : this._(why, null, null, null, -1, null);

  /// Why it cannot be told; `null` when it can.
  final CheckWhy? why;

  /// The file's whole path, the folder it lies in and its name there,
  /// when it can be told.
  final String? path;
  final String? dir;
  final String? name;

  /// Its size when it is there; -1 when nothing has that name.
  final int size;

  /// When it was last changed, when it is there.
  final DateTime? at;

  bool get exists => why == null && size >= 0;
}

/// The names in the folders that were listed for one request: a folder is
/// listed once, however many of its files are asked about.
typedef Listings = Map<String, Set<String>?>;

/// Whether nothing in the folder [dir] is called [name], by the folder's
/// own list: a name that cannot be looked at (the folder may not be
/// searched) is in the list all the same, and a folder that cannot be
/// listed says nothing.
bool _absent(String dir, String name, Listings listings) {
  final names = listings.putIfAbsent(dir, () {
    // A folder that is not there holds nothing.
    if (FileSystemEntity.typeSync(dir) == FileSystemEntityType.notFound) {
      return const {};
    }
    try {
      return {
        for (final entity in Directory(dir).listSync(followLinks: false))
          entity.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
      };
    } on FileSystemException {
      return null;
    }
  });
  return names != null && !names.contains(name);
}

/// Looks where the file [rawName] in the folder [rawFolder] would be
/// saved inside [root], by the rules of the disk [root] is on (whether
/// capitals count is the disk's to say), and never anywhere else: the
/// name and each part of the folder must be ones a file can be saved
/// under, and a link is never followed, wherever it leads.
///
/// With [windowsNames] the names are the ones Windows can store, as they
/// are when a file is saved.
Located locate(
  Directory root,
  String rawName,
  String? rawFolder, {
  required bool windowsNames,
  Listings? listings,
}) {
  final listed = listings ?? {};
  final asked = safeFileName(rawName);
  // A half file is nobody's file.
  if (asked == null || asked.endsWith(kPartSuffix)) {
    return const Located.unknown(CheckWhy.path);
  }
  final name = windowsNames ? windowsFileName(asked) : asked;
  var parts = const <String>[];
  if (rawFolder != null) {
    final safe = safeFolderPath(rawFolder, deepest: kMaxFolderDepth);
    if (safe == null) return const Located.unknown(CheckWhy.path);
    parts = windowsNames ? [for (final p in safe) windowsFileName(p)] : safe;
  }
  var dir = root.path;
  for (final (i, part) in parts.indexed) {
    final path = '$dir/$part';
    switch (FileSystemEntity.typeSync(path, followLinks: false)) {
      case FileSystemEntityType.directory:
        dir = path;
      case FileSystemEntityType.link:
        return const Located.unknown(CheckWhy.path);
      case FileSystemEntityType.notFound:
        if (!_absent(dir, part, listed)) {
          return const Located.unknown(CheckWhy.access);
        }
        // The folder is not there, so nothing in it is.
        final rest = [dir, ...parts.skip(i)].join('/');
        return Located._(null, '$rest/$name', rest, name, -1, null);
      default:
        return const Located.unknown(CheckWhy.conflict);
    }
  }
  final path = '$dir/$name';
  switch (FileSystemEntity.typeSync(path, followLinks: false)) {
    case FileSystemEntityType.file:
      final stat = FileStat.statSync(path);
      if (stat.type != FileSystemEntityType.file) {
        return const Located.unknown(CheckWhy.access);
      }
      return Located._(null, path, dir, name, stat.size, stat.modified);
    case FileSystemEntityType.link:
      return const Located.unknown(CheckWhy.path);
    case FileSystemEntityType.notFound:
      if (!_absent(dir, name, listed)) {
        return const Located.unknown(CheckWhy.access);
      }
      return Located._(null, path, dir, name, -1, null);
    default:
      return const Located.unknown(CheckWhy.conflict);
  }
}

/// The name a copy of the file [name] in [dir] would get now: the next
/// one nothing has. Only an example for the sender to show.
String copyNameIn(String dir, String name) {
  var first = true;
  return freeName(name, (candidate) {
    // The file itself has its name.
    if (first) {
      first = false;
      return true;
    }
    return FileSystemEntity.typeSync('$dir/$candidate', followLinks: false) !=
        FileSystemEntityType.notFound;
  });
}

/// How one file's reading stands.
class HashJob {
  HashJob._(this._key, this._path);

  final String _key;
  final String _path;

  /// The checks that asked for it: it ends when each of them has ended.
  final _checks = <String>{};
  final _done = Completer<void>();
  bool _cancelled = false;
  bool _running = false;
  DateTime _asked = DateTime.now();

  /// The digest, once it is read.
  String? digest;

  /// Why there is none, once it is over without one.
  CheckWhy? why;

  bool get over => _done.isCompleted;
  Future<void> get whenOver => _done.future;
}

/// The files a receiver reads to compare them, for all its senders: at
/// most [atOnce] at the same time, at most [most] reading or waiting to
/// be read, each given up when nobody has asked about it for [idle] or
/// when the check that wanted it has ended. A digest is kept, for the
/// life of the process, for as long as its file keeps its size and its
/// time of change.
class HashJobs {
  HashJobs({
    FileHasher? hasher,
    this.atOnce = 2,
    this.most = 16,
    this.idle = const Duration(seconds: 15),
  }) : _hasher = hasher ?? sha256OfFile;

  final FileHasher _hasher;
  final int atOnce;
  final int most;
  final Duration idle;

  /// The most digests that are kept.
  static const int kept = 20000;

  final _digests = <String, String>{};
  final _jobs = <String, HashJob>{};
  Timer? _reaper;
  bool _closed = false;

  static String _keyOf(Located file) =>
      '${file.path}\n${file.size}\n${file.at?.microsecondsSinceEpoch}';

  /// The digest of [file] when it is known: [file] must be there.
  String? known(Located file) => _digests[_keyOf(file)];

  /// The reading of [file], begun now if nobody began it, for the check
  /// [check]; `null` when too many are waiting already.
  HashJob? want(Located file, String check) {
    if (_closed) return null;
    final key = _keyOf(file);
    var job = _jobs[key];
    if (job == null) {
      if (_jobs.length >= most) return null;
      job = _jobs[key] = HashJob._(key, file.path!);
      _reaper ??= Timer.periodic(
        idle < const Duration(seconds: 2)
            ? idle ~/ 2
            : const Duration(seconds: 1),
        (_) => _reap(),
      );
    }
    job
      .._checks.add(check)
      .._asked = DateTime.now();
    _pump();
    return job;
  }

  void _pump() {
    var running = _jobs.values.where((job) => job._running).length;
    for (final job in _jobs.values.toList()) {
      if (running >= atOnce) return;
      if (job._running || job.over) continue;
      job._running = true;
      running++;
      unawaited(_read(job));
    }
  }

  Future<void> _read(HashJob job) async {
    try {
      final digest = await _hasher(
        File(job._path),
        cancelled: () => job._cancelled,
      );
      if (!job._cancelled) {
        job.digest = digest;
        if (_digests.length >= kept) _digests.remove(_digests.keys.first);
        _digests[job._key] = digest;
      }
    } on HashCancelled {
      // Given up: nobody waits for it.
    } on FileChanged {
      job.why = CheckWhy.unstable;
    } on FileSystemException {
      job.why = CheckWhy.access;
    } on Object {
      job.why = CheckWhy.access;
    } finally {
      if (job.digest == null && job.why == null) job.why = CheckWhy.busy;
      _jobs.remove(job._key);
      if (!job._done.isCompleted) job._done.complete();
      if (_jobs.isEmpty) {
        _reaper?.cancel();
        _reaper = null;
      }
      _pump();
    }
  }

  void _drop(HashJob job) {
    job._cancelled = true;
    if (job._running) return;
    // It never began: it is over here.
    job.why = CheckWhy.busy;
    _jobs.remove(job._key);
    if (!job._done.isCompleted) job._done.complete();
  }

  void _reap() {
    final now = DateTime.now();
    for (final job in _jobs.values.toList()) {
      if (now.difference(job._asked) >= idle) _drop(job);
    }
    if (_jobs.isEmpty) {
      _reaper?.cancel();
      _reaper = null;
    }
  }

  /// The check [check] is over: what was read only for it is given up.
  void end(String check) {
    for (final job in _jobs.values.toList()) {
      if (job._checks.remove(check) && job._checks.isEmpty) _drop(job);
    }
  }

  /// Gives up everything.
  void close() {
    _closed = true;
    for (final job in _jobs.values.toList()) {
      _drop(job);
    }
    _reaper?.cancel();
    _reaper = null;
  }
}
