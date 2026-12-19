/// What Activity keeps in the app's database (`local.db`): one record for
/// each thing that was sent or received and has reached its end, with its
/// files and, for each file and each device, how it went.
///
/// A record is made of names, sizes, times, paths on this device and the
/// names devices gave themselves. It never holds a text that was sent or
/// received, anything made from one, a file's contents, a picture of a
/// file, a key, a code or a token. It never leaves this device.
///
/// Everything is kept inside a circle (its public tag, never its key),
/// like the order of the devices: the records of a circle that was left
/// go with it ([clearActivityExcept]).
library;

import 'package:sqlite3/sqlite3.dart';

import 'file_names.dart';

/// The step of `LocalStore` that adds the tables of Activity (schema
/// 5 → 6). It stands by itself: it reads and changes no table of another
/// step.
void activitySchemaStep(Database db) {
  for (final sql in _activityTables) {
    db.execute(sql);
  }
}

/// The names of the tables of Activity, for the cleanups and for tests.
const List<String> kActivityTables = [
  'activity_ops',
  'activity_files',
  'activity_outcomes',
];

/// How many operations are kept: the newest. What is older goes when a
/// new one is written, in the same change. There is no end by age.
const int kActivityKeep = 2000;

const List<String> _activityTables = [
  // One thing the user sent with one Send, one request that arrived, or
  // one batch of an auto-sync folder, once it is over. `key` is what the
  // job was given when it began (random, said to nobody): writing it
  // again is the same operation. `at` is when it ended, UTC ms; `seq`
  // orders two of the same moment. `direction`: sent, received. `kind`:
  // files, folder, text, autoSync. `result`: done, partial, failed,
  // declined, stopped, notSaved. `folder` is the folder's own name for a
  // folder or a rule; `rule` the id of the auto-sync rule; `retry_of`
  // the `id` of the operation that this one tries again. `search` is
  // `folder` in small letters. `attention` is 1 when not everything went.
  '''
  CREATE TABLE activity_ops (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    circle TEXT NOT NULL,
    key TEXT NOT NULL,
    at INTEGER NOT NULL,
    seq INTEGER NOT NULL,
    direction TEXT NOT NULL,
    kind TEXT NOT NULL,
    result TEXT NOT NULL,
    attention INTEGER NOT NULL DEFAULT 0,
    file_count INTEGER NOT NULL DEFAULT 0,
    bytes INTEGER NOT NULL DEFAULT 0,
    folder TEXT,
    rule TEXT,
    retry_of INTEGER,
    search TEXT NOT NULL DEFAULT '',
    UNIQUE (circle, key)
  )
  ''',
  'CREATE INDEX activity_ops_order ON activity_ops (circle, at, seq)',
  // One file of an operation. `item` is the file's identity inside the
  // operation (its place in what was confirmed, as text; never made
  // from its name); `place` its order. `name` is the name it was sent
  // under (NULL when the other device never said it), `folder` the
  // folder it lies in below what was sent, parts joined with `/`.
  // `local_name` is the name it has on this device, `local_path` where
  // it is on this device, when it is here. `category`: media, document,
  // other. `search` is the names and the folder in small letters.
  '''
  CREATE TABLE activity_files (
    op INTEGER NOT NULL,
    item TEXT NOT NULL,
    place INTEGER NOT NULL,
    name TEXT,
    folder TEXT,
    bytes INTEGER,
    local_name TEXT,
    local_path TEXT,
    category TEXT NOT NULL,
    search TEXT NOT NULL DEFAULT '',
    PRIMARY KEY (op, item)
  )
  ''',
  // How one file went for one device; for a text `item` is ''. `peer`
  // is the device's id, `peer_name` its name at that time. `outcome`:
  // delivered, alreadyThere, received, notSent, declined, stopped,
  // notSaved. `why` says more where it is known. `saved_as` is the name
  // the other device said it saved the file under. `copy` is 1 for a
  // copy the user asked for of a file that was there.
  '''
  CREATE TABLE activity_outcomes (
    op INTEGER NOT NULL,
    item TEXT NOT NULL,
    peer TEXT NOT NULL,
    peer_name TEXT NOT NULL,
    outcome TEXT NOT NULL,
    why TEXT,
    saved_as TEXT,
    copy INTEGER NOT NULL DEFAULT 0,
    search TEXT NOT NULL DEFAULT '',
    PRIMARY KEY (op, item, peer)
  )
  ''',
];

/// Drops the records of Activity of every circle but [circle]; with
/// `null`, of every circle. No file is touched.
void clearActivityExcept(Database db, String? circle) {
  if (circle == null) {
    db.execute('DELETE FROM activity_ops');
  } else {
    db.execute('DELETE FROM activity_ops WHERE circle <> ?', [circle]);
  }
  _dropOrphans(db);
}

void _dropOrphans(Database db) {
  for (final table in const ['activity_files', 'activity_outcomes']) {
    db.execute(
      'DELETE FROM $table WHERE op NOT IN (SELECT id FROM activity_ops)',
    );
  }
}

/// Which way an operation went, seen from this device.
enum ActivityDirection { sent, received }

/// What an operation was.
enum ActivityKind {
  /// Files that were picked one by one.
  files,

  /// One folder, sent or received as a folder.
  folder,

  /// A text: only that there was one.
  text,

  /// A batch of an auto-sync folder.
  autoSync,
}

/// How an operation went, all of it.
enum ActivityResult {
  /// Everything got where it was meant to, or was there already.
  done,

  /// Some of it did and some did not.
  partial,

  /// Nothing was sent.
  failed,

  /// The other device's user said no (sent), or this device's (received).
  declined,

  /// It was stopped; what got there before stays.
  stopped,

  /// Nothing that arrived was saved on this device.
  notSaved,
}

/// How one file went for one device.
enum ActivityOutcome {
  /// The device confirmed that it has the file.
  delivered,

  /// The check found the same file on the device: nothing was sent, and
  /// it counts as there.
  alreadyThere,

  /// It was saved on this device (a text: it arrived here).
  received,

  /// It did not get to the device.
  notSent,

  /// The request was declined.
  declined,

  /// The transfer was stopped before this file got there.
  stopped,

  /// It was on its way to this device and was not saved.
  notSaved;

  /// The file is where it was meant to be.
  bool get ok => this == delivered || this == alreadyThere || this == received;
}

/// What more is known about an outcome that is not a success. Never a
/// guess: where nothing is known there is none.
enum ActivityWhy {
  /// The device was not found.
  notFound,

  /// The connection broke off.
  connectionLost,

  /// Nobody answered the request there.
  noAnswer,

  /// The device could not save.
  cantSave,

  /// The device was busy.
  busy,

  /// The device has a version this one does not talk to.
  outdated,

  /// The files were checked against a folder the device no longer has.
  stale,

  /// The other device's user stopped it.
  stoppedThere,

  /// This device got a new key.
  keyChanged,

  /// The file could not be read on this device.
  unreadable,

  /// This device stopped receiving (the app left the screen, the key
  /// changed) while it arrived.
  cutOff;

  static ActivityWhy? read(Object? value) =>
      value is String ? values.asNameMap()[value] : null;
}

/// What a file is, for the filter.
enum FileCategory { media, document, other }

const _documents = {
  'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'txt', 'rtf', 'odt',
  'ods', 'odp', 'pages', 'numbers', 'key', 'csv', 'md', 'epub', //
};

/// The category of the file named [name], by its ending.
FileCategory fileCategory(String name) {
  if (fileKind(name) != FileKind.other) return FileCategory.media;
  final dot = name.lastIndexOf('.');
  if (dot < 0) return FileCategory.other;
  return _documents.contains(name.substring(dot + 1).toLowerCase())
      ? FileCategory.document
      : FileCategory.other;
}

/// The one category the filter shows.
enum ActivityCategory {
  all,

  /// Photos & videos.
  media,
  documents,
  text,
  folders,
  autoSync,

  /// Needs attention: what failed, went in part, was declined, stopped
  /// or not saved. That a file is no longer where it was is not kept:
  /// the page looks (`Activity.fileState`).
  attention,
}

/// What the list is narrowed to. [query] is used trimmed and whatever
/// its case.
class ActivityFilter {
  const ActivityFilter({
    this.direction,
    this.peer,
    this.category = ActivityCategory.all,
    this.query = '',
  });

  /// Only this way; `null` for both.
  final ActivityDirection? direction;

  /// Only what went to or came from the device with this id.
  final String? peer;
  final ActivityCategory category;

  /// Looked for in the names of files (as saved here, and as sent), in
  /// folders and in the names of devices. Never in a text or in a file.
  final String query;

  /// [query] as it is looked for.
  String get needle => query.trim().toLowerCase();

  /// Nothing is narrowed.
  bool get isEmpty =>
      direction == null &&
      peer == null &&
      category == ActivityCategory.all &&
      needle.isEmpty;

  ActivityFilter copyWith({
    ActivityDirection? Function()? direction,
    String? Function()? peer,
    ActivityCategory? category,
    String? query,
  }) => ActivityFilter(
    direction: direction == null ? this.direction : direction(),
    peer: peer == null ? this.peer : peer(),
    category: category ?? this.category,
    query: query ?? this.query,
  );

  @override
  bool operator ==(Object other) =>
      other is ActivityFilter &&
      other.direction == direction &&
      other.peer == peer &&
      other.category == category &&
      other.needle == needle;

  @override
  int get hashCode => Object.hash(direction, peer, category, needle);
}

/// The id that stands in a device's place for what was shared by link:
/// who took it is not known. No device has it (theirs are hex digits).
/// The name beside it is only what a search finds; the pages say it in
/// the user's language (`peerName`).
const String kLinkPeerId = 'link';

/// A device as a record names it: its id, and the name it had then.
class ActivityPeer {
  const ActivityPeer(this.id, this.name);

  final String id;
  final String name;

  @override
  bool operator ==(Object other) =>
      other is ActivityPeer && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);

  @override
  String toString() => 'ActivityPeer($id, $name)';
}

/// One file of an operation that is to be written.
class ActivityDraftFile {
  const ActivityDraftFile({
    required this.item,
    required this.place,
    this.name,
    this.folder,
    this.bytes,
    this.localName,
    this.localPath,
  });

  /// Its identity inside the operation: its place in what was confirmed.
  final String item;
  final int place;

  /// The name it was sent under; `null` when that is not known.
  final String? name;

  /// The folder it lies in below what was sent; `null` at the top.
  final String? folder;
  final int? bytes;

  /// The name it has on this device, and where it is, when it is here.
  final String? localName;
  final String? localPath;
}

/// How one file of an operation that is to be written went for one
/// device; for a text [item] is `''`.
class ActivityDraftOutcome {
  const ActivityDraftOutcome({
    required this.item,
    required this.peer,
    required this.outcome,
    this.why,
    this.savedAs,
    this.copy = false,
  });

  final String item;
  final ActivityPeer peer;
  final ActivityOutcome outcome;
  final ActivityWhy? why;
  final String? savedAs;
  final bool copy;
}

/// An operation that has reached its end, as it is written.
class ActivityDraft {
  const ActivityDraft({
    required this.key,
    required this.at,
    required this.direction,
    required this.kind,
    this.folder,
    this.rule,
    this.retryOf,
    this.files = const [],
    this.outcomes = const [],
  });

  /// What the job was given when it began ([newActivityKey]).
  final String key;

  /// When it ended.
  final DateTime at;
  final ActivityDirection direction;
  final ActivityKind kind;
  final String? folder;
  final String? rule;
  final int? retryOf;
  final List<ActivityDraftFile> files;
  final List<ActivityDraftOutcome> outcomes;
}

/// How an operation with these [outcomes] went, all of it.
ActivityResult activityResultOf(
  ActivityDirection direction,
  Iterable<ActivityOutcome> outcomes,
) {
  final all = outcomes.toList();
  final good = all.where((o) => o.ok).length;
  if (good == all.length) return ActivityResult.done;
  if (all.contains(ActivityOutcome.stopped)) return ActivityResult.stopped;
  if (good > 0) return ActivityResult.partial;
  if (all.every((o) => o == ActivityOutcome.declined)) {
    return ActivityResult.declined;
  }
  return direction == ActivityDirection.received
      ? ActivityResult.notSaved
      : ActivityResult.failed;
}

/// An operation as it is kept.
class ActivityOp {
  const ActivityOp({
    required this.id,
    required this.at,
    required this.seq,
    required this.direction,
    required this.kind,
    required this.result,
    required this.fileCount,
    required this.bytes,
    required this.matched,
    this.folder,
    this.rule,
    this.retryOf,
    this.peers = const [],
    this.counts = const {},
  });

  /// Its id on this device: stable for as long as the record is kept.
  final int id;

  /// When it ended (UTC).
  final DateTime at;
  final int seq;
  final ActivityDirection direction;
  final ActivityKind kind;
  final ActivityResult result;

  /// How many files it has (each once, whatever the number of devices),
  /// and their sizes together, as far as they are known. 0 for a text.
  final int fileCount;
  final int bytes;

  /// How many of its files match the filter it was read with; all of
  /// them without one, and when the filter matched the operation itself
  /// (its device, its folder).
  final int matched;

  /// The folder's own name, for a folder and for an auto-sync batch.
  final String? folder;

  /// The auto-sync rule it is a batch of.
  final String? rule;

  /// The operation this one tries again ([ActivityStore.op] may find it
  /// gone).
  final int? retryOf;

  /// The devices it went to or came from, under their names of then.
  final List<ActivityPeer> peers;

  /// How many outcomes of each kind it has, over files and devices.
  final Map<ActivityOutcome, int> counts;

  int count(ActivityOutcome outcome) => counts[outcome] ?? 0;

  /// Not everything went: it is under **Needs attention**.
  bool get attention => result != ActivityResult.done;
}

/// A file of an operation as it is kept.
class ActivityFile {
  const ActivityFile({
    required this.op,
    required this.item,
    required this.place,
    required this.category,
    this.name,
    this.folder,
    this.bytes,
    this.localName,
    this.localPath,
  });

  final int op;
  final String item;
  final int place;
  final FileCategory category;
  final String? name;
  final String? folder;
  final int? bytes;
  final String? localName;
  final String? localPath;

  /// The name to show first: the one it has here, else the one it was
  /// sent under.
  String get shownName => localName ?? name ?? '';

  /// It was saved here under another name than it was sent under
  /// (`name (2).ext`): both are shown.
  bool get renamed => name != null && localName != null && name != localName;
}

/// How a file went for a device, as it is kept.
class ActivityFileOutcome {
  const ActivityFileOutcome({
    required this.op,
    required this.item,
    required this.peer,
    required this.outcome,
    this.why,
    this.savedAs,
    this.copy = false,
  });

  final int op;
  final String item;
  final ActivityPeer peer;
  final ActivityOutcome outcome;
  final ActivityWhy? why;

  /// The name the device said it saved the file under, when it said.
  final String? savedAs;
  final bool copy;
}

/// A file that did not get to a device: what a retry would send, and to
/// whom.
class ActivityUnfinished {
  const ActivityUnfinished(this.file, this.outcome);

  final ActivityFile file;
  final ActivityFileOutcome outcome;
}

/// Where a page ended: the next one begins after it.
class ActivityCursor {
  const ActivityCursor(this.at, this.seq);

  final int at;
  final int seq;
}

/// Some operations, the newest first, and where to go on ([next]; `null`
/// when these were the last).
class ActivityPage {
  const ActivityPage(this.ops, this.next);

  final List<ActivityOp> ops;
  final ActivityCursor? next;
}

/// A statement being put together: its text and its values.
class _Sql {
  final args = <Object?>[];

  /// A place for [value] in the statement.
  String p(Object? value) {
    args.add(value);
    return '?${args.length}';
  }
}

/// The reads and writes of Activity. Every method can throw a
/// [SqliteException]; `Activity` is what the app talks to, and nothing
/// it does for a transfer throws.
class ActivityStore {
  ActivityStore(this._db);

  final Database _db;

  /// Counts the clearings of this run. A write that was made ready
  /// before a clearing says the number of then and is dropped ([put]).
  int get generation => _generation;
  int _generation = 0;

  bool _failNext = false;

  /// The next write or clearing fails as a full disk would: for tests,
  /// and for nothing else.
  void failNextWrite() => _failNext = true;

  T _change<T>(T Function() work) {
    _db.execute('BEGIN');
    try {
      if (_failNext) {
        _failNext = false;
        throw StateError('asked to fail');
      }
      final result = work();
      _db.execute('COMMIT');
      return result;
    } on Object {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  static const _good = "('delivered', 'alreadyThere', 'received')";

  /// Writes [draft] as an operation of [circle] and returns its id. One
  /// with the same key is the same operation: it keeps its id and says
  /// what [draft] says. All of it or, when it fails, nothing. Of what is
  /// then kept, only the newest [keep] operations stay.
  ///
  /// With [generation] (what [ActivityStore.generation] was when the
  /// operation ended) nothing is written, and `null` returned, when the
  /// history was cleared since.
  int? put(
    String circle,
    ActivityDraft draft, {
    int? generation,
    int keep = kActivityKeep,
  }) {
    if (generation != null && generation != _generation) return null;
    final result = activityResultOf(draft.direction, [
      for (final outcome in draft.outcomes) outcome.outcome,
    ]);
    final bytes = draft.files.fold<int>(0, (all, f) => all + (f.bytes ?? 0));
    return _change(() {
      final seq =
          (_db.select('SELECT MAX(seq) AS s FROM activity_ops').single['s']
                  as int? ??
              0) +
          1;
      final values = [
        draft.at.toUtc().millisecondsSinceEpoch,
        seq,
        draft.direction.name,
        draft.kind.name,
        result.name,
        result == ActivityResult.done ? 0 : 1,
        draft.files.length,
        bytes,
        draft.folder,
        draft.rule,
        draft.retryOf,
        (draft.folder ?? '').toLowerCase(),
      ];
      final before = _db.select(
        'SELECT id FROM activity_ops WHERE circle = ? AND key = ?',
        [circle, draft.key],
      );
      final int id;
      if (before.isEmpty) {
        _db.execute(
          'INSERT INTO activity_ops (at, seq, direction, kind, result, '
          'attention, file_count, bytes, folder, rule, retry_of, search, '
          'circle, key) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [...values, circle, draft.key],
        );
        id = _db.lastInsertRowId;
      } else {
        id = before.single['id'] as int;
        _db.execute(
          'UPDATE activity_ops SET at = ?, seq = ?, direction = ?, kind = ?, '
          'result = ?, attention = ?, file_count = ?, bytes = ?, folder = ?, '
          'rule = ?, retry_of = ?, search = ? WHERE id = ?',
          [...values, id],
        );
        _db.execute('DELETE FROM activity_files WHERE op = ?', [id]);
        _db.execute('DELETE FROM activity_outcomes WHERE op = ?', [id]);
      }
      final file = _db.prepare(
        'INSERT OR REPLACE INTO activity_files (op, item, place, name, '
        'folder, bytes, local_name, local_path, category, search) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      );
      try {
        for (final f in draft.files) {
          file.execute([
            id,
            f.item,
            f.place,
            f.name,
            f.folder,
            f.bytes,
            f.localName,
            f.localPath,
            fileCategory(f.localName ?? f.name ?? '').name,
            [f.localName, f.name, f.folder].nonNulls.join('\n').toLowerCase(),
          ]);
        }
      } finally {
        file.dispose();
      }
      final outcome = _db.prepare(
        'INSERT OR REPLACE INTO activity_outcomes (op, item, peer, '
        'peer_name, outcome, why, saved_as, copy, search) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
      );
      try {
        for (final o in draft.outcomes) {
          outcome.execute([
            id,
            o.item,
            o.peer.id,
            o.peer.name,
            o.outcome.name,
            o.why?.name,
            o.savedAs,
            o.copy ? 1 : 0,
            o.peer.name.toLowerCase(),
          ]);
        }
      } finally {
        outcome.dispose();
      }
      // Only the newest stay.
      _db.execute(
        'DELETE FROM activity_ops WHERE id IN (SELECT id FROM activity_ops '
        'ORDER BY at DESC, seq DESC LIMIT -1 OFFSET ?)',
        [keep],
      );
      if (_db.updatedRows > 0) _dropOrphans(_db);
      return id;
    });
  }

  /// Removes every record of Activity, of every circle: all of it or,
  /// when it fails (it throws then), nothing. No other table and no file
  /// is touched. What was made ready to be written before this is not
  /// written after it ([put]).
  void clear() {
    _change(() {
      for (final table in kActivityTables) {
        _db.execute('DELETE FROM $table');
      }
    });
    _generation++;
  }

  /// How many operations [circle] has: none is "No activity yet",
  /// whatever a filter finds.
  int count(String circle) =>
      _db.select('SELECT COUNT(*) AS n FROM activity_ops WHERE circle = ?', [
            circle,
          ]).single['n']
          as int;

  /// The inner select of every list: the operations of [circle] that
  /// [filter] lets through, each with how many of its files match
  /// (`matched`), in no order.
  String _matching(_Sql sql, String circle, ActivityFilter filter) {
    final where = ['o.circle = ${sql.p(circle)}'];
    if (filter.direction case final direction?) {
      where.add('o.direction = ${sql.p(direction.name)}');
    }
    if (filter.peer case final peer?) {
      where.add(
        'EXISTS (SELECT 1 FROM activity_outcomes x WHERE x.op = o.id '
        'AND x.peer = ${sql.p(peer)})',
      );
    }
    switch (filter.category) {
      case ActivityCategory.text:
        where.add("o.kind = 'text'");
      case ActivityCategory.folders:
        where.add("o.kind = 'folder'");
      case ActivityCategory.autoSync:
        where.add("o.kind = 'autoSync'");
      case ActivityCategory.attention:
        where.add('o.attention = 1');
      case ActivityCategory.all ||
          ActivityCategory.media ||
          ActivityCategory.documents:
        break;
    }
    final files = _fileConditions(filter);
    final needle = filter.needle;
    if (files.isEmpty && needle.isEmpty) {
      return 'SELECT o.*, o.file_count AS matched FROM activity_ops o '
          'WHERE ${where.join(' AND ')}';
    }
    // The operation itself matches the query: its folder, or a device.
    final whole = needle.isEmpty ? '1' : _wholeMatch(sql.p(needle));
    final matched =
        '(SELECT COUNT(*) FROM activity_files f WHERE f.op = o.id'
        '${files.map((c) => ' AND $c').join()}'
        '${needle.isEmpty ? '' : ' AND ($whole OR instr(f.search, ${sql.p(needle)}) > 0)'})';
    // What has no file (a text) is found by the operation alone, and is
    // no photo and no document.
    final fileless =
        filter.category == ActivityCategory.media ||
            filter.category == ActivityCategory.documents
        ? '0'
        : 'm.whole';
    return 'SELECT * FROM (SELECT o.*, $matched AS matched, $whole AS whole '
        'FROM activity_ops o WHERE ${where.join(' AND ')}) m '
        'WHERE m.matched > 0 OR (m.file_count = 0 AND $fileless)';
  }

  static String _wholeMatch(String needle) =>
      '(instr(o.search, $needle) > 0 OR EXISTS (SELECT 1 FROM '
      'activity_outcomes x WHERE x.op = o.id AND instr(x.search, $needle) > 0))';

  /// What [filter] asks of a file itself (`f`), the query apart.
  static List<String> _fileConditions(ActivityFilter filter) =>
      switch (filter.category) {
        ActivityCategory.media => const ["f.category = 'media'"],
        ActivityCategory.documents => const ["f.category = 'document'"],
        ActivityCategory.attention => const [
          'EXISTS (SELECT 1 FROM activity_outcomes y WHERE y.op = f.op '
              'AND y.item = f.item AND y.outcome NOT IN $_good)',
        ],
        _ => const [],
      };

  /// Up to [limit] operations of [circle] that [filter] lets through,
  /// the newest first, after [after] (from the newest without it). An
  /// operation is never split: its files are read with [files].
  ActivityPage page(
    String circle, {
    ActivityFilter filter = const ActivityFilter(),
    ActivityCursor? after,
    int limit = 50,
  }) {
    final sql = _Sql();
    final inner = _matching(sql, circle, filter);
    final from = after == null
        ? ''
        : 'WHERE (q.at < ${sql.p(after.at)} OR (q.at = ${sql.p(after.at)} '
              'AND q.seq < ${sql.p(after.seq)})) ';
    final rows = _db.select(
      'SELECT * FROM ($inner) q ${from}ORDER BY q.at DESC, q.seq DESC '
      'LIMIT ${sql.p(limit + 1)}',
      sql.args,
    );
    final more = rows.length > limit;
    final ops = _ops(more ? rows.take(limit).toList() : rows);
    return ActivityPage(
      ops,
      more
          ? ActivityCursor(ops.last.at.millisecondsSinceEpoch, ops.last.seq)
          : null,
    );
  }

  /// When each operation of [circle] that [filter] lets through ended,
  /// the newest first: all of them, for the totals of the days.
  List<DateTime> times(
    String circle, [
    ActivityFilter filter = const ActivityFilter(),
  ]) {
    final sql = _Sql();
    final inner = _matching(sql, circle, filter);
    return [
      for (final row in _db.select(
        'SELECT q.at FROM ($inner) q ORDER BY q.at DESC, q.seq DESC',
        sql.args,
      ))
        DateTime.fromMillisecondsSinceEpoch(row['at'] as int, isUtc: true),
    ];
  }

  /// The operation [id] of [circle]; `null` when it is not kept (any
  /// more).
  ActivityOp? op(String circle, int id) => _ops(
    _db.select(
      'SELECT o.*, o.file_count AS matched FROM activity_ops o '
      'WHERE o.circle = ? AND o.id = ?',
      [circle, id],
    ),
  ).firstOrNull;

  List<ActivityOp> _ops(List<Row> rows) {
    if (rows.isEmpty) return const [];
    final ids = [for (final row in rows) row['id'] as int].join(', ');
    final peers = <int, List<ActivityPeer>>{};
    final counts = <int, Map<ActivityOutcome, int>>{};
    for (final row in _db.select(
      'SELECT op, peer, peer_name, outcome FROM activity_outcomes '
      'WHERE op IN ($ids) ORDER BY rowid',
    )) {
      final op = row['op'] as int;
      final peer = ActivityPeer(
        row['peer'] as String,
        row['peer_name'] as String,
      );
      final list = peers.putIfAbsent(op, () => []);
      if (!list.contains(peer)) list.add(peer);
      final outcome = ActivityOutcome.values.asNameMap()[row['outcome']];
      if (outcome == null) continue;
      final of = counts.putIfAbsent(op, () => {});
      of[outcome] = (of[outcome] ?? 0) + 1;
    }
    return [
      for (final row in rows)
        ActivityOp(
          id: row['id'] as int,
          at: DateTime.fromMillisecondsSinceEpoch(
            row['at'] as int,
            isUtc: true,
          ),
          seq: row['seq'] as int,
          direction:
              ActivityDirection.values.asNameMap()[row['direction']] ??
              ActivityDirection.sent,
          kind:
              ActivityKind.values.asNameMap()[row['kind']] ??
              ActivityKind.files,
          result:
              ActivityResult.values.asNameMap()[row['result']] ??
              ActivityResult.failed,
          fileCount: row['file_count'] as int,
          bytes: row['bytes'] as int,
          matched: row['matched'] as int,
          folder: row['folder'] as String?,
          rule: row['rule'] as String?,
          retryOf: row['retry_of'] as int?,
          peers: List.unmodifiable(peers[row['id']] ?? const <ActivityPeer>[]),
          counts: Map.unmodifiable(
            counts[row['id']] ?? const <ActivityOutcome, int>{},
          ),
        ),
    ];
  }

  static ActivityFile _file(Row row) => ActivityFile(
    op: row['op'] as int,
    item: row['item'] as String,
    place: row['place'] as int,
    category:
        FileCategory.values.asNameMap()[row['category']] ?? FileCategory.other,
    name: row['name'] as String?,
    folder: row['folder'] as String?,
    bytes: row['bytes'] as int?,
    localName: row['local_name'] as String?,
    localPath: row['local_path'] as String?,
  );

  /// The files of the operation [op] of [circle], in their order: all of
  /// them, or with [filter] those it lets through (as [ActivityOp.matched]
  /// counted them).
  List<ActivityFile> files(String circle, int op, {ActivityFilter? filter}) {
    final sql = _Sql();
    final where = [
      'f.op = ${sql.p(op)}',
      'o.circle = ${sql.p(circle)}',
      if (filter != null) ..._fileConditions(filter),
    ];
    final needle = filter?.needle ?? '';
    if (needle.isNotEmpty) {
      where.add(
        '(${_wholeMatch(sql.p(needle))} OR '
        'instr(f.search, ${sql.p(needle)}) > 0)',
      );
    }
    return [
      for (final row in _db.select(
        'SELECT f.* FROM activity_files f JOIN activity_ops o ON o.id = f.op '
        'WHERE ${where.join(' AND ')} ORDER BY f.place, f.rowid',
        sql.args,
      ))
        _file(row),
    ];
  }

  static ActivityFileOutcome _outcome(Row row) => ActivityFileOutcome(
    op: row['op'] as int,
    item: row['item'] as String,
    peer: ActivityPeer(row['peer'] as String, row['peer_name'] as String),
    outcome:
        ActivityOutcome.values.asNameMap()[row['outcome']] ??
        ActivityOutcome.notSent,
    why: ActivityWhy.read(row['why']),
    savedAs: row['saved_as'] as String?,
    copy: row['copy'] == 1,
  );

  /// How the operation [op] of [circle] went for each device: of the
  /// file [item], or of all its files (a text has the one item `''`).
  /// One line for each file and device, in the order they were written.
  List<ActivityFileOutcome> outcomes(String circle, int op, {String? item}) => [
    for (final row in _db.select(
      'SELECT x.* FROM activity_outcomes x JOIN activity_ops o ON o.id = x.op '
      'WHERE x.op = ? AND o.circle = ? AND (?3 IS NULL OR x.item = ?3) '
      'ORDER BY x.rowid',
      [op, circle, item],
    ))
      _outcome(row),
  ];

  /// The devices that stand in the history of [circle], each once, under
  /// the name of its newest record; the one of the newest record first.
  List<ActivityPeer> peers(String circle) {
    final seen = <String, ActivityPeer>{};
    for (final row in _db.select(
      'SELECT x.peer, x.peer_name FROM activity_outcomes x '
      'JOIN activity_ops o ON o.id = x.op WHERE o.circle = ? '
      'ORDER BY o.at DESC, o.seq DESC, x.rowid',
      [circle],
    )) {
      final id = row['peer'] as String;
      seen.putIfAbsent(id, () => ActivityPeer(id, row['peer_name'] as String));
    }
    return [...seen.values];
  }

  /// The files of the sent operation [op] of [circle] that did not get
  /// to a device, each with that device: what a retry is about. What was
  /// delivered, or found there, is never among them. Nothing for a text
  /// and for what was received.
  List<ActivityUnfinished> unfinished(String circle, int op) => [
    for (final row in _db.select(
      'SELECT f.*, x.peer, x.peer_name, x.outcome, x.why, x.saved_as, x.copy '
      'FROM activity_outcomes x '
      'JOIN activity_ops o ON o.id = x.op '
      'JOIN activity_files f ON f.op = x.op AND f.item = x.item '
      "WHERE x.op = ? AND o.circle = ? AND o.direction = 'sent' "
      'AND x.outcome NOT IN $_good ORDER BY f.place, x.rowid',
      [op, circle],
    ))
      ActivityUnfinished(_file(row), _outcome(row)),
  ];
}
