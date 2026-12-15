/// Activity: the history of what this device sent and received, as the
/// app talks to it. The flows tell it of everything that reached its end
/// ([Activity.record]); the pages read it and listen to it.
///
/// Nothing here throws, and nothing here waits: a history that cannot be
/// written or read never holds up a transfer. Nothing of it is logged but
/// that it failed, and nothing of it leaves the device.
library;

import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'activity_store.dart';

export 'activity_store.dart'
    hide activitySchemaStep, clearActivityExcept, kActivityTables;

final _random = Random();

/// A new identity for a job that begins: random, said to nobody, and made
/// of nothing the job is about.
String newActivityKey() => [
  for (var i = 0; i < 4; i++)
    _random.nextInt(1 << 32).toRadixString(16).padLeft(8, '0'),
].join();

/// The folder that all of [folders] lie in or below, by its own name:
/// what makes files "a folder" in the history. `null` when one of them
/// lies in no folder, when they lie in different ones, and for none.
String? sharedTopFolder(Iterable<String?> folders) {
  String? top;
  for (final folder in folders) {
    if (folder == null || folder.isEmpty) return null;
    final first = folder.split('/').first;
    if (first.isEmpty || (top != null && top != first)) return null;
    top = first;
  }
  return top;
}

/// Which heading a day gets.
enum ActivityDayKind { today, yesterday, earlier }

/// One day of the history: its date where the device is, and how many
/// transfers of it match.
class ActivityDay {
  const ActivityDay({
    required this.date,
    required this.kind,
    required this.thisYear,
    this.transfers = 0,
  });

  /// The day on the calendar, as a UTC midnight: only its year, month
  /// and day mean anything.
  final DateTime date;
  final ActivityDayKind kind;

  /// It is of the year that is now: its heading needs no year.
  final bool thisYear;

  /// How many operations of that day match the filter that was asked
  /// with: all of them, not those of one page.
  final int transfers;
}

/// Whether the file a record names is where the record says.
enum ActivityFileState {
  /// It is there.
  here,

  /// Nothing is at that path now (moved, deleted, or its disk is away).
  gone,

  /// The record holds no path on this device: there never was one to
  /// come back to (a copy made for sending, a file that was not saved).
  unknown,
}

/// The history of this installation, for the circle the device is in
/// now. It tells its listeners when a record was written, when the
/// history was cleared and when the circle changed.
class Activity extends ChangeNotifier {
  Activity({
    required this._store,
    required this._circle,
    this._now = DateTime.now,
    DateTime Function(DateTime utc)? localOf,
    bool Function(String path)? exists,
    this._log,
    this.keep = kActivityKeep,
  }) : _localOf = localOf ?? ((utc) => utc.toLocal()),
       _exists = exists ?? _onDisk;

  final ActivityStore? _store;
  final String? Function() _circle;
  final DateTime Function() _now;
  final DateTime Function(DateTime utc) _localOf;
  final bool Function(String path) _exists;
  final void Function(String line)? _log;

  /// How many operations are kept.
  final int keep;

  bool _disposed = false;
  bool _failed = false;

  static bool _onDisk(String path) {
    try {
      return FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound;
    } on Object {
      return false;
    }
  }

  /// There is a database and a circle: records are written and read.
  bool get available => _store != null && _circle() != null;

  /// The last read or write failed: the list is not "empty", it could
  /// not be read. Reading again tries again.
  bool get failed => _failed;

  /// What [record] is given to say "this end was seen now": a write that
  /// was made ready before the history was cleared is then dropped.
  int get generation => _store?.generation ?? 0;

  void _tell() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  T? _do<T>(String what, T Function(ActivityStore store, String circle) work) {
    final store = _store;
    final circle = _circle();
    if (store == null || circle == null) return null;
    try {
      final result = work(store, circle);
      _failed = false;
      return result;
    } on Object catch (e) {
      _failed = true;
      // What went wrong, never what it was about.
      _log?.call('activity: could not be $what (${e.runtimeType})');
      return null;
    }
  }

  /// Writes down an operation that reached its end and returns its id;
  /// `null` when it was not written (no database, no circle, a failure,
  /// or [generation] is from before a clearing). The same key again is
  /// the same record, brought up to what [draft] says. Never throws.
  int? record(ActivityDraft draft, {int? generation}) {
    final id = _do(
      'written',
      (store, circle) =>
          store.put(circle, draft, generation: generation, keep: keep),
    );
    if (id != null) _tell();
    return id;
  }

  /// The circle is another one (a new key, or none): what the pages show
  /// is of the one before.
  void circleChanged() => _tell();

  /// Up to [limit] operations that [filter] lets through, the newest
  /// first, after [after]; `null` when they could not be read ([failed])
  /// or there is no database.
  ActivityPage? page({
    ActivityFilter filter = const ActivityFilter(),
    ActivityCursor? after,
    int limit = 50,
  }) => _do(
    'read',
    (store, circle) =>
        store.page(circle, filter: filter, after: after, limit: limit),
  );

  /// There is no record at all: "No activity yet", whatever a filter
  /// finds. Also when nothing can be read: look at [failed] first.
  bool get isEmpty =>
      (_do('read', (store, circle) => store.count(circle)) ?? 0) == 0;

  /// The operation [id]; `null` when it is not kept (any more).
  ActivityOp? op(int id) =>
      _do<ActivityOp?>('read', (store, circle) => store.op(circle, id));

  /// The files of the operation [op], in their order: all of them, or
  /// with [filter] those it lets through.
  List<ActivityFile> files(int op, {ActivityFilter? filter}) =>
      _do('read', (store, circle) => store.files(circle, op, filter: filter)) ??
      const [];

  /// How the operation [op] went for each device: of the file [item], or
  /// of all its files. A text has the one item `''`.
  List<ActivityFileOutcome> outcomes(int op, {String? item}) =>
      _do('read', (store, circle) => store.outcomes(circle, op, item: item)) ??
      const [];

  /// The devices that stand in the history, each once, under the name of
  /// its newest record: what the filter offers.
  List<ActivityPeer> peers() =>
      _do('read', (store, circle) => store.peers(circle)) ?? const [];

  /// The files of the sent operation [op] that did not get to a device,
  /// each with that device: the exact pairs a retry is about. With
  /// [known], only for the devices it says are still devices of the
  /// user's (a retry to one that was forgotten is not offered).
  List<ActivityUnfinished> unfinished(
    int op, {
    bool Function(String peerId)? known,
  }) => [
    for (final pair
        in _do('read', (store, circle) => store.unfinished(circle, op)) ??
            const <ActivityUnfinished>[])
      if (known == null || known(pair.outcome.peer.id)) pair,
  ];

  /// [utc] as the clock where the device is shows it: the time of day a
  /// record is shown with.
  DateTime localOf(DateTime utc) => _localOf(utc.toUtc());

  /// The day [utc] falls on where the device is.
  DateTime _dateOf(DateTime utc) {
    final local = _localOf(utc.toUtc());
    return DateTime.utc(local.year, local.month, local.day);
  }

  ActivityDay _day(DateTime date, int transfers) {
    final today = _dateOf(_now());
    return ActivityDay(
      date: date,
      kind: date == today
          ? ActivityDayKind.today
          : date == DateTime.utc(today.year, today.month, today.day - 1)
          ? ActivityDayKind.yesterday
          : ActivityDayKind.earlier,
      thisYear: date.year == today.year,
      transfers: transfers,
    );
  }

  /// The day an operation that ended at [at] stands under, by the clock
  /// of now ([ActivityDay.transfers] is not counted here).
  ActivityDay dayOf(DateTime at) => _day(_dateOf(at), 0);

  /// The days that have something [filter] lets through, the newest
  /// first, each with how many operations of it match: counted over all
  /// records, not over what a page holds. Asked again at midnight, the
  /// same records stand a day further back.
  List<ActivityDay> days([ActivityFilter filter = const ActivityFilter()]) {
    final times =
        _do('read', (store, circle) => store.times(circle, filter)) ??
        const <DateTime>[];
    final counts = <DateTime, int>{};
    for (final at in times) {
      final date = _dateOf(at);
      counts[date] = (counts[date] ?? 0) + 1;
    }
    final dates = counts.keys.toList()..sort((a, b) => b.compareTo(a));
    return [for (final date in dates) _day(date, counts[date]!)];
  }

  /// Whether [file] is still where its record says, looked at now.
  /// Nothing of the answer is kept: a receipt stays a receipt when its
  /// file is gone.
  ActivityFileState fileState(ActivityFile file) {
    final path = file.localPath;
    if (path == null) return ActivityFileState.unknown;
    return _exists(path) ? ActivityFileState.here : ActivityFileState.gone;
  }

  /// **Clear history**: removes every record of Activity on this device.
  /// `true` when they are gone; `false` when that failed (or there is no
  /// database), and then every record is as it was. No file, no
  /// transfer under way, no device, no order and nothing of auto-sync is
  /// touched. A transfer that ends after this makes a new record.
  bool clear() {
    final store = _store;
    if (store == null) return false;
    try {
      store.clear();
    } on Object catch (e) {
      _log?.call('activity: could not be cleared (${e.runtimeType})');
      return false;
    }
    _failed = false;
    _tell();
    return true;
  }
}
