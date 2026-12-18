/// The log the user can copy and send to whoever looks for the cause of
/// a problem (**Settings → App → Logs**): everything `EventLog` writes
/// down, kept in files for a week, where `EventLog` itself keeps an hour
/// in memory.
///
/// Each line is written to its file at once, not gathered first: when
/// the app stands still and is closed by force, the last lines are what
/// is wanted. What may stand in it is what `EventLog` lets in, and every
/// line is passed through `EventLog.scrub` once more.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'events.dart';

/// The periods a log can be copied for.
enum LogPeriod {
  hour(Duration(hours: 1)),
  day(Duration(hours: 24)),
  week(Duration(days: 7));

  const LogPeriod(this.length);

  final Duration length;
}

/// What [Journal.read] gives: the [text] to copy, and how many [lines]
/// of the log are in it.
class LogCopy {
  const LogCopy(this.text, this.lines);

  final String text;
  final int lines;
}

class Journal {
  Journal(
    this.dir, {
    this.now = DateTime.now,
    this.keepDays = 8,
    this.mostBytes = 2 * 1024 * 1024,
    this.mostCopied = 200000,
  });

  /// The folder of the files, one for each day: `2026-12-18.log`.
  final Directory dir;
  final DateTime Function() now;

  /// A day's file is deleted this many days after its day.
  final int keepDays;

  /// A day's file takes no more than this; what comes after is left out,
  /// and one line says so.
  final int mostBytes;

  /// The most characters [read] gives, the newest lines: a phone's
  /// clipboard does not take much more.
  final int mostCopied;

  String? _day;
  RandomAccessFile? _file;
  int _bytes = 0;
  bool _full = false;

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _dayOf(DateTime at) =>
      '${at.year}-${_two(at.month)}-${_two(at.day)}';

  static String _stamp(DateTime at) =>
      '${_dayOf(at)} ${_two(at.hour)}:${_two(at.minute)}:${_two(at.second)}'
      '.${at.millisecond.toString().padLeft(3, '0')}';

  static final _name = RegExp(r'^(\d{4}-\d{2}-\d{2})\.log$');

  File _fileOf(String day) => File('${dir.path}/$day.log');

  /// Writes [text] down as having happened [at], on one line. Never
  /// throws: a log that cannot be written is no reason to stop anything.
  void add(DateTime at, String text) {
    try {
      final day = _dayOf(at);
      if (day != _day) _open(day, at);
      final file = _file;
      if (file == null || _full) return;
      var line = '${_stamp(at)} ${EventLog.scrub(text)}\n';
      if (_bytes + line.length > mostBytes) {
        _full = true;
        line =
            '${_stamp(at)} The log of this day is full: the rest is left out\n';
      }
      file.writeStringSync(line);
      _bytes += line.length;
    } on Object {
      // Not written.
    }
  }

  /// [EventLog.sink]'s shape.
  void take(Event event) => add(event.at, event.text);

  void _open(String day, DateTime at) {
    try {
      _file?.closeSync();
    } on Object {
      // Closed already.
    }
    _file = null;
    _day = day;
    _full = false;
    dir.createSync(recursive: true);
    _prune(at);
    final file = _fileOf(day);
    _bytes = file.existsSync() ? file.lengthSync() : 0;
    _full = _bytes >= mostBytes;
    _file = file.openSync(mode: FileMode.append);
  }

  /// Deletes the files of days more than [keepDays] before [at].
  void _prune(DateTime at) {
    final oldest = _dayOf(at.subtract(Duration(days: keepDays)));
    for (final entity in dir.listSync(followLinks: false)) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      final day = _name.firstMatch(name)?.group(1);
      if (day == null || day.compareTo(oldest) >= 0) continue;
      try {
        entity.deleteSync();
      } on FileSystemException {
        // The next day tries again.
      }
    }
  }

  /// The lines of the last [period], oldest first, under [head]. When
  /// they are more than [mostCopied] characters, the newest of them, and
  /// a line that says how many older ones were left out.
  LogCopy read(LogPeriod period, {String head = ''}) {
    final to = now();
    final from = to.subtract(period.length);
    final first = _dayOf(from);
    final lines = <String>[];
    try {
      final days = [
        for (final entity in dir.listSync(followLinks: false))
          if (entity is File)
            ?_name.firstMatch(entity.uri.pathSegments.last)?.group(1),
      ]..sort();
      for (final day in days) {
        if (day.compareTo(first) < 0) continue;
        final List<String> read;
        try {
          read = _fileOf(day).readAsLinesSync();
        } on Object {
          // Unreadable: the other days are still worth having.
          continue;
        }
        for (final line in read) {
          if (line.length < 23) continue;
          final at = DateTime.tryParse(line.substring(0, 23));
          if (at == null || at.isBefore(from)) continue;
          lines.add(line);
        }
      }
    } on Object {
      // No folder yet: nothing was written.
    }
    var kept = lines.length;
    var size = 0;
    while (kept > 0 && size + lines[kept - 1].length + 1 <= mostCopied) {
      size += lines[--kept].length + 1;
    }
    final out = StringBuffer();
    if (head.isNotEmpty) out.writeln(head);
    out.writeln(
      'Log from ${_stamp(from)} to ${_stamp(to)}: '
      '${lines.length} lines'
      '${kept > 0 ? ', the oldest $kept left out' : ''}',
    );
    for (final line in lines.skip(kept)) {
      out.writeln(line);
    }
    return LogCopy('$out', lines.length - kept);
  }

  void close() {
    try {
      _file?.closeSync();
    } on Object {
      // Closed already.
    }
    _file = null;
    _day = null;
  }
}

/// Writes down when the app stood still: a clock that should tick every
/// [every] and is more than [limit] late. The window of a computer is
/// "not responding" for that long; a phone may also have been asleep, or
/// its system held the app.
class StallWatch {
  StallWatch(
    this.events, {
    this.every = const Duration(seconds: 1),
    this.limit = const Duration(seconds: 3),
  });

  final EventLog events;
  final Duration every;
  final Duration limit;

  Timer? _timer;
  final _since = Stopwatch();

  void start() {
    _timer?.cancel();
    _since
      ..reset()
      ..start();
    _timer = Timer.periodic(every, (_) => tick());
  }

  /// One tick of the clock: for tests.
  @visibleForTesting
  void tick() {
    final gap = _since.elapsed;
    _since.reset();
    if (gap - every >= limit) events.stalled(gap - every);
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _since.stop();
  }
}

/// Makes [journal] the place where everything [events] writes down is
/// kept, says that the app started ([version] on [system]), writes down
/// every error nobody caught, and watches for the app standing still.
StallWatch attachJournal(
  EventLog events,
  Journal journal, {
  required String version,
  required String system,
}) {
  events.sink = journal.take;
  events.appStarted(version, system);
  final flutterError = FlutterError.onError;
  FlutterError.onError = (details) {
    events.error('in a widget', details.exception, details.stack);
    flutterError?.call(details);
  };
  final platformError = PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError = (error, stack) {
    events.error('uncaught', error, stack);
    return platformError?.call(error, stack) ?? false;
  };
  return StallWatch(events)..start();
}
