/// What auto-sync folders keep in the app's database (`local.db`): the
/// rules of this device (which folder goes to which devices), what waits
/// and what was delivered for each device, and, for the receiving side,
/// the rules of other devices that this one was asked about, with the
/// book of what it saved for them.
///
/// Everything is kept inside a circle (its public tag, never its key):
/// a new circle is new trust, and what was agreed in another one is
/// dropped with it ([clearSyncExcept]).
///
/// The tables hold folders' paths and files' names and digests, which is
/// what a rule is made of; they hold no contents, no key and no code.
library;

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:sqlite3/sqlite3.dart';

/// The step of `LocalStore` that adds the tables of auto-sync. It stands
/// by itself: it reads and changes no table of another step.
void syncSchemaStep(Database db) {
  for (final sql in _syncTables) {
    db.execute(sql);
  }
}

/// The names of the tables of auto-sync, for the cleanups below and for
/// tests.
const List<String> kSyncTables = [
  'sync_rules',
  'sync_destinations',
  'sync_baseline',
  'sync_pending',
  'sync_delivered',
  'sync_incoming',
  'sync_book',
  'sync_arrived',
  'sync_peers',
];

const List<String> _syncTables = [
  // A rule of this device: one of its folders is copied to other devices.
  // `scope` is `new` or `all`; `problem` is NULL, `gone`, `noAccess` or
  // `empty`;
  // `ended` is 1 once the user stopped it, while a device still has to
  // be told.
  '''
  CREATE TABLE sync_rules (
    circle TEXT NOT NULL,
    id TEXT NOT NULL,
    path TEXT NOT NULL,
    name TEXT NOT NULL,
    scope TEXT NOT NULL,
    paused INTEGER NOT NULL DEFAULT 0,
    ended INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL,
    last_scan_at INTEGER,
    last_scan_ok INTEGER,
    problem TEXT,
    PRIMARY KEY (circle, id)
  )
  ''',
  // One device a rule copies to. `state`: asking, allowed, declined,
  // stopped. `end_due` is 1 while the device still has to be told that
  // the rule ended for it. `again`: the user asked once more by hand.
  '''
  CREATE TABLE sync_destinations (
    circle TEXT NOT NULL,
    rule TEXT NOT NULL,
    device TEXT NOT NULL,
    name TEXT NOT NULL,
    state TEXT NOT NULL,
    scope_allowed TEXT,
    wider TEXT,
    baseline_at INTEGER NOT NULL,
    asked_at INTEGER,
    again INTEGER NOT NULL DEFAULT 0,
    last_confirmed_at INTEGER,
    saved_count INTEGER NOT NULL DEFAULT 0,
    matched_count INTEGER NOT NULL DEFAULT 0,
    end_due INTEGER NOT NULL DEFAULT 0,
    problem TEXT,
    PRIMARY KEY (circle, rule, device)
  )
  ''',
  // What was in the folder when the device was added to the rule.
  '''
  CREATE TABLE sync_baseline (
    circle TEXT NOT NULL,
    rule TEXT NOT NULL,
    device TEXT NOT NULL,
    rel_path TEXT NOT NULL,
    bytes INTEGER NOT NULL,
    modified INTEGER NOT NULL,
    PRIMARY KEY (circle, rule, device, rel_path)
  )
  ''',
  // What waits to go to a device: references only, never a copy.
  // `existing` is 1 for a file from before the rule (it needs the scope
  // `all`); `tried` is 1 once an upload of it was started and its end is
  // not known.
  '''
  CREATE TABLE sync_pending (
    circle TEXT NOT NULL,
    rule TEXT NOT NULL,
    device TEXT NOT NULL,
    rel_path TEXT NOT NULL,
    bytes INTEGER NOT NULL,
    modified INTEGER NOT NULL,
    delivery TEXT NOT NULL,
    existing INTEGER NOT NULL DEFAULT 0,
    tries INTEGER NOT NULL DEFAULT 0,
    tried INTEGER NOT NULL DEFAULT 0,
    last_error TEXT,
    PRIMARY KEY (circle, rule, device, rel_path)
  )
  ''',
  // What a device has: `how` is `saved` (it confirmed the save) or
  // `matched` (the same file was there). `gone` is 1 once the file left
  // that path on this device.
  '''
  CREATE TABLE sync_delivered (
    circle TEXT NOT NULL,
    rule TEXT NOT NULL,
    device TEXT NOT NULL,
    rel_path TEXT NOT NULL,
    bytes INTEGER NOT NULL,
    modified INTEGER NOT NULL,
    sha256 TEXT,
    delivery TEXT NOT NULL,
    saved_as TEXT,
    how TEXT NOT NULL,
    at INTEGER NOT NULL,
    gone INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (circle, rule, device, rel_path)
  )
  ''',
  // A rule of another device that this one was asked about: the
  // receiver's `SyncRecord`, and what the user chose here.
  '''
  CREATE TABLE sync_incoming (
    circle TEXT NOT NULL,
    sender TEXT NOT NULL,
    rule TEXT NOT NULL,
    sender_name TEXT NOT NULL,
    folder TEXT NOT NULL,
    state TEXT NOT NULL,
    scope TEXT,
    wider TEXT,
    asked_scope TEXT NOT NULL,
    count INTEGER NOT NULL DEFAULT 0,
    bytes INTEGER NOT NULL DEFAULT 0,
    destination TEXT,
    after_arrival TEXT NOT NULL DEFAULT 'notify',
    saved_count INTEGER NOT NULL DEFAULT 0,
    last_saved_at INTEGER,
    asked_at INTEGER,
    PRIMARY KEY (circle, sender, rule)
  )
  ''',
  // The book: each delivery that was saved here, and under which path.
  '''
  CREATE TABLE sync_book (
    circle TEXT NOT NULL,
    sender TEXT NOT NULL,
    rule TEXT NOT NULL,
    delivery TEXT NOT NULL,
    saved_as TEXT NOT NULL,
    destination TEXT NOT NULL,
    at INTEGER NOT NULL,
    PRIMARY KEY (circle, sender, rule, delivery)
  )
  ''',
  // Every path auto-sync saved a file under: never sent on by a rule.
  '''
  CREATE TABLE sync_arrived (
    circle TEXT NOT NULL,
    path TEXT NOT NULL,
    PRIMARY KEY (circle, path)
  )
  ''',
  // The devices that said they can be asked to receive a folder.
  '''
  CREATE TABLE sync_peers (
    circle TEXT NOT NULL,
    device TEXT NOT NULL,
    PRIMARY KEY (circle, device)
  )
  ''',
];

/// Drops everything of auto-sync of every circle but [circle]; with
/// `null`, of every circle. Saved files are never touched.
void clearSyncExcept(Database db, String? circle) {
  for (final table in kSyncTables) {
    if (circle == null) {
      db.execute('DELETE FROM $table');
    } else {
      db.execute('DELETE FROM $table WHERE circle <> ?', [circle]);
    }
  }
}

/// Drops what auto-sync keeps of the device [id] of [circle]: it is no
/// destination of a rule any more, and its own rules and their book are
/// forgotten. The paths that were saved for it stay known
/// (`sync_arrived`), so that they are still never sent on.
void forgetSyncDevice(Database db, String circle, String id) {
  for (final table in const [
    'sync_destinations',
    'sync_baseline',
    'sync_pending',
    'sync_delivered',
    'sync_peers',
  ]) {
    db.execute('DELETE FROM $table WHERE circle = ? AND device = ?', [
      circle,
      id,
    ]);
  }
  for (final table in const ['sync_incoming', 'sync_book']) {
    db.execute('DELETE FROM $table WHERE circle = ? AND sender = ?', [
      circle,
      id,
    ]);
  }
}

/// Why a rule's folder cannot be looked into.
enum SourceProblem {
  /// It is not there (moved, deleted, or its disk is not connected).
  gone,

  /// It is there and this app may not read it.
  noAccess,

  /// It had files and lists none, and that is doubted.
  empty;

  static SourceProblem? read(Object? value) =>
      value is String ? values.asNameMap()[value] : null;
}

/// A rule of this device as it is kept.
class SyncRuleRow {
  const SyncRuleRow({
    required this.id,
    required this.path,
    required this.name,
    required this.scope,
    required this.createdAt,
    this.paused = false,
    this.ended = false,
    this.lastScanAt,
    this.lastScanOk,
    this.problem,
  });

  final String id;

  /// The source folder, and its own name (what the other devices see).
  final String path;
  final String name;
  final SyncScope scope;
  final bool paused;

  /// The user stopped it; it stays only until every device was told.
  final bool ended;
  final DateTime createdAt;

  /// When the folder was last looked into with success.
  final DateTime? lastScanAt;

  /// Whether the last look saw all of it; `null` before the first one.
  final bool? lastScanOk;
  final SourceProblem? problem;
}

/// How a device of a rule stands, as this device knows it.
enum DestState {
  /// It has to be asked, or its user is being asked.
  asking,
  allowed,
  declined,
  stopped;

  static DestState read(Object? value) =>
      (value is String ? values.asNameMap()[value] : null) ?? asking;
}

/// One device a rule copies to.
class SyncDestRow {
  const SyncDestRow({
    required this.rule,
    required this.device,
    required this.name,
    required this.state,
    required this.baselineAt,
    this.scopeAllowed,
    this.wider,
    this.askedAt,
    this.again = false,
    this.lastConfirmedAt,
    this.saved = 0,
    this.matched = 0,
    this.endDue = false,
    this.problem,
  });

  final String rule;
  final String device;

  /// The device's name when it was last known.
  final String name;
  final DestState state;

  /// What the device allowed, when it did.
  final SyncScope? scopeAllowed;

  /// How its question for the earlier files stands.
  final SyncWider? wider;
  final DateTime baselineAt;
  final DateTime? askedAt;

  /// The user asked once more by hand: the next question says so.
  final bool again;

  /// When the device last confirmed a save or a match.
  final DateTime? lastConfirmedAt;
  final int saved;
  final int matched;

  /// The device still has to be told that the rule ended for it.
  final bool endDue;

  /// `full` while the device said it cannot save there; else `null`.
  final String? problem;

  SyncDestRow copyWith({
    String? name,
    DestState? state,
    SyncScope? Function()? scopeAllowed,
    SyncWider? Function()? wider,
    DateTime? baselineAt,
    DateTime? askedAt,
    bool? again,
    DateTime? lastConfirmedAt,
    int? saved,
    int? matched,
    bool? endDue,
    String? Function()? problem,
  }) => SyncDestRow(
    rule: rule,
    device: device,
    name: name ?? this.name,
    state: state ?? this.state,
    scopeAllowed: scopeAllowed == null ? this.scopeAllowed : scopeAllowed(),
    wider: wider == null ? this.wider : wider(),
    baselineAt: baselineAt ?? this.baselineAt,
    askedAt: askedAt ?? this.askedAt,
    again: again ?? this.again,
    lastConfirmedAt: lastConfirmedAt ?? this.lastConfirmedAt,
    saved: saved ?? this.saved,
    matched: matched ?? this.matched,
    endDue: endDue ?? this.endDue,
    problem: problem == null ? this.problem : problem(),
  );
}

/// A file of a source folder as it was at one look: its path inside the
/// folder (parts joined with `/`), its size and its time of change (ms).
class SyncFile {
  const SyncFile(this.relPath, this.bytes, this.modified);

  final String relPath;
  final int bytes;
  final int modified;

  bool sameAs(SyncFile other) =>
      bytes == other.bytes && modified == other.modified;
}

/// A file that waits to go to a device.
class SyncPendingRow extends SyncFile {
  const SyncPendingRow(
    super.relPath,
    super.bytes,
    super.modified, {
    required this.delivery,
    this.existing = false,
    this.tries = 0,
    this.tried = false,
    this.lastError,
  });

  final String delivery;

  /// It was there before the rule: it goes only under the scope `all`.
  final bool existing;

  /// How many times it did not go through.
  final int tries;

  /// An upload of it was started and its end is not known: the device's
  /// book is asked before it goes again.
  final bool tried;

  /// `unreadable`, `refused`, `unsure`; `null` when nothing went wrong.
  final String? lastError;
}

/// A file a device has.
class SyncDeliveredRow extends SyncFile {
  const SyncDeliveredRow(
    super.relPath,
    super.bytes,
    super.modified, {
    required this.delivery,
    required this.how,
    required this.at,
    this.sha256,
    this.savedAs,
    this.gone = false,
  });

  final String? sha256;
  final String delivery;
  final String? savedAs;

  /// `saved` or `matched`.
  final String how;
  final DateTime at;
  final bool gone;
}

/// What the user chose to happen on this device after files of an
/// incoming folder were saved.
enum AfterArrival {
  /// One message for a batch.
  notify,

  /// The folder is shown once for a batch (computers only).
  open,

  /// Nothing is shown; the count stays to be looked at.
  quiet;

  static AfterArrival read(Object? value) =>
      (value is String ? values.asNameMap()[value] : null) ?? notify;
}

/// A rule of another device, as this device keeps it: the receiver's
/// record and what belongs to this device alone.
class SyncIncomingRow {
  const SyncIncomingRow({
    required this.record,
    this.after = AfterArrival.notify,
    this.saved = 0,
    this.lastSavedAt,
    this.askedAt,
  });

  final SyncRecord record;
  final AfterArrival after;

  /// How many files were saved for it here.
  final int saved;
  final DateTime? lastSavedAt;
  final DateTime? askedAt;
}

DateTime? _time(Object? ms) =>
    ms is int ? DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true) : null;

int? _ms(DateTime? at) => at?.toUtc().millisecondsSinceEpoch;

/// The tables of auto-sync, read and written. Every method answers at
/// once and can throw a [SqliteException]; a write is on the disk when
/// it returns.
class SyncStore {
  SyncStore(this._db);

  final Database _db;

  int _depth = 0;

  /// Does [work] as one change: all of it, or nothing. One inside
  /// another is part of the outer one.
  T transaction<T>(T Function() work) {
    if (_depth > 0) return work();
    _db.execute('BEGIN');
    _depth++;
    try {
      final result = work();
      _db.execute('COMMIT');
      return result;
    } on Object {
      _db.execute('ROLLBACK');
      rethrow;
    } finally {
      _depth--;
    }
  }

  // --- Rules of this device -------------------------------------------

  SyncRuleRow _rule(Row row) => SyncRuleRow(
    id: row['id'] as String,
    path: row['path'] as String,
    name: row['name'] as String,
    scope: SyncScope.read(row['scope']) ?? SyncScope.fresh,
    paused: row['paused'] == 1,
    ended: row['ended'] == 1,
    createdAt: _time(row['created_at'])!,
    lastScanAt: _time(row['last_scan_at']),
    lastScanOk: switch (row['last_scan_ok']) {
      1 => true,
      0 => false,
      _ => null,
    },
    problem: SourceProblem.read(row['problem']),
  );

  /// The rules of [circle], in the order they were made in; those the
  /// user stopped only with [ended].
  List<SyncRuleRow> rules(String circle, {bool ended = false}) => [
    for (final row in _db.select(
      'SELECT * FROM sync_rules WHERE circle = ? AND ended = ? '
      'ORDER BY created_at, rowid',
      [circle, ended ? 1 : 0],
    ))
      _rule(row),
  ];

  SyncRuleRow? rule(String circle, String id) {
    final rows = _db.select(
      'SELECT * FROM sync_rules WHERE circle = ? AND id = ?',
      [circle, id],
    );
    return rows.isEmpty ? null : _rule(rows.single);
  }

  void putRule(String circle, SyncRuleRow rule) => _db.execute(
    'INSERT OR REPLACE INTO sync_rules (circle, id, path, name, scope, '
    'paused, ended, created_at, last_scan_at, last_scan_ok, problem) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    [
      circle,
      rule.id,
      rule.path,
      rule.name,
      rule.scope.wire,
      rule.paused ? 1 : 0,
      rule.ended ? 1 : 0,
      _ms(rule.createdAt),
      _ms(rule.lastScanAt),
      switch (rule.lastScanOk) {
        true => 1,
        false => 0,
        null => null,
      },
      rule.problem?.name,
    ],
  );

  void setPaused(String circle, String rule, bool paused) => _db.execute(
    'UPDATE sync_rules SET paused = ? WHERE circle = ? AND id = ?',
    [paused ? 1 : 0, circle, rule],
  );

  void setScope(String circle, String rule, SyncScope scope) => _db.execute(
    'UPDATE sync_rules SET scope = ? WHERE circle = ? AND id = ?',
    [scope.wire, circle, rule],
  );

  void setEnded(String circle, String rule) => _db.execute(
    'UPDATE sync_rules SET ended = 1 WHERE circle = ? AND id = ?',
    [circle, rule],
  );

  /// What the last look into the folder gave: [at] only moves with a
  /// look that could read the folder.
  void setScan(
    String circle,
    String rule, {
    DateTime? at,
    required bool ok,
    SourceProblem? problem,
  }) => _db.execute(
    'UPDATE sync_rules SET last_scan_at = COALESCE(?, last_scan_at), '
    'last_scan_ok = ?, problem = ? WHERE circle = ? AND id = ?',
    [_ms(at), ok ? 1 : 0, problem?.name, circle, rule],
  );

  /// Drops the rule and everything of it.
  void deleteRule(String circle, String rule) => transaction(() {
    for (final table in const [
      'sync_destinations',
      'sync_baseline',
      'sync_pending',
      'sync_delivered',
    ]) {
      _db.execute('DELETE FROM $table WHERE circle = ? AND rule = ?', [
        circle,
        rule,
      ]);
    }
    _db.execute('DELETE FROM sync_rules WHERE circle = ? AND id = ?', [
      circle,
      rule,
    ]);
  });

  // --- The devices of a rule ------------------------------------------

  SyncDestRow _dest(Row row) => SyncDestRow(
    rule: row['rule'] as String,
    device: row['device'] as String,
    name: row['name'] as String,
    state: DestState.read(row['state']),
    scopeAllowed: SyncScope.read(row['scope_allowed']),
    wider: SyncWider.read(row['wider']),
    baselineAt: _time(row['baseline_at'])!,
    askedAt: _time(row['asked_at']),
    again: row['again'] == 1,
    lastConfirmedAt: _time(row['last_confirmed_at']),
    saved: row['saved_count'] as int,
    matched: row['matched_count'] as int,
    endDue: row['end_due'] == 1,
    problem: row['problem'] as String?,
  );

  /// The devices of [rule], in the order they were added in.
  List<SyncDestRow> destinations(String circle, String rule) => [
    for (final row in _db.select(
      'SELECT * FROM sync_destinations WHERE circle = ? AND rule = ? '
      'ORDER BY rowid',
      [circle, rule],
    ))
      _dest(row),
  ];

  SyncDestRow? destination(String circle, String rule, String device) {
    final rows = _db.select(
      'SELECT * FROM sync_destinations '
      'WHERE circle = ? AND rule = ? AND device = ?',
      [circle, rule, device],
    );
    return rows.isEmpty ? null : _dest(rows.single);
  }

  void putDestination(String circle, SyncDestRow d) => _db.execute(
    'INSERT INTO sync_destinations (circle, rule, device, name, state, '
    'scope_allowed, wider, baseline_at, asked_at, again, '
    'last_confirmed_at, saved_count, matched_count, end_due, problem) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) '
    'ON CONFLICT (circle, rule, device) DO UPDATE SET '
    'name = excluded.name, state = excluded.state, '
    'scope_allowed = excluded.scope_allowed, wider = excluded.wider, '
    'baseline_at = excluded.baseline_at, asked_at = excluded.asked_at, '
    'again = excluded.again, '
    'last_confirmed_at = excluded.last_confirmed_at, '
    'saved_count = excluded.saved_count, '
    'matched_count = excluded.matched_count, end_due = excluded.end_due, '
    'problem = excluded.problem',
    [
      circle,
      d.rule,
      d.device,
      d.name,
      d.state.name,
      d.scopeAllowed?.wire,
      d.wider?.name,
      _ms(d.baselineAt),
      _ms(d.askedAt),
      d.again ? 1 : 0,
      _ms(d.lastConfirmedAt),
      d.saved,
      d.matched,
      d.endDue ? 1 : 0,
      d.problem,
    ],
  );

  /// Drops the device from the rule, with what waited for it and what
  /// was known of what it has.
  void deleteDestination(String circle, String rule, String device) =>
      transaction(() {
        for (final table in const [
          'sync_destinations',
          'sync_baseline',
          'sync_pending',
          'sync_delivered',
        ]) {
          _db.execute(
            'DELETE FROM $table WHERE circle = ? AND rule = ? AND device = ?',
            [circle, rule, device],
          );
        }
      });

  // --- The baseline ----------------------------------------------------

  /// Puts [files] in the place of the device's baseline.
  void setBaseline(
    String circle,
    String rule,
    String device,
    Iterable<SyncFile> files,
  ) => transaction(() {
    _db.execute(
      'DELETE FROM sync_baseline WHERE circle = ? AND rule = ? AND device = ?',
      [circle, rule, device],
    );
    final insert = _db.prepare(
      'INSERT OR REPLACE INTO sync_baseline VALUES (?, ?, ?, ?, ?, ?)',
    );
    try {
      for (final file in files) {
        insert.execute([
          circle,
          rule,
          device,
          file.relPath,
          file.bytes,
          file.modified,
        ]);
      }
    } finally {
      insert.dispose();
    }
  });

  Map<String, SyncFile> baseline(String circle, String rule, String device) => {
    for (final row in _db.select(
      'SELECT rel_path, bytes, modified FROM sync_baseline '
      'WHERE circle = ? AND rule = ? AND device = ?',
      [circle, rule, device],
    ))
      row['rel_path'] as String: SyncFile(
        row['rel_path'] as String,
        row['bytes'] as int,
        row['modified'] as int,
      ),
  };

  void putBaseline(String circle, String rule, String device, SyncFile file) =>
      _db.execute(
        'INSERT OR REPLACE INTO sync_baseline VALUES (?, ?, ?, ?, ?, ?)',
        [circle, rule, device, file.relPath, file.bytes, file.modified],
      );

  void dropBaseline(
    String circle,
    String rule,
    String device,
    Iterable<String> relPaths,
  ) {
    for (final path in relPaths) {
      _db.execute(
        'DELETE FROM sync_baseline '
        'WHERE circle = ? AND rule = ? AND device = ? AND rel_path = ?',
        [circle, rule, device, path],
      );
    }
  }

  // --- What waits ------------------------------------------------------

  SyncPendingRow _pending(Row row) => SyncPendingRow(
    row['rel_path'] as String,
    row['bytes'] as int,
    row['modified'] as int,
    delivery: row['delivery'] as String,
    existing: row['existing'] == 1,
    tries: row['tries'] as int,
    tried: row['tried'] == 1,
    lastError: row['last_error'] as String?,
  );

  /// What waits for the device, in the order it was noticed in.
  List<SyncPendingRow> pending(String circle, String rule, String device) => [
    for (final row in _db.select(
      'SELECT * FROM sync_pending '
      'WHERE circle = ? AND rule = ? AND device = ? ORDER BY rowid',
      [circle, rule, device],
    ))
      _pending(row),
  ];

  /// How many files wait for the device, and their bytes: those of
  /// before the rule apart ([existing]).
  ({int count, int bytes}) pendingSum(
    String circle,
    String rule,
    String device, {
    required bool existing,
  }) {
    final row = _db.select(
      'SELECT COUNT(*) AS n, COALESCE(SUM(bytes), 0) AS b FROM sync_pending '
      'WHERE circle = ? AND rule = ? AND device = ? AND existing = ?',
      [circle, rule, device, existing ? 1 : 0],
    ).single;
    return (count: row['n'] as int, bytes: row['b'] as int);
  }

  void putPending(String circle, String rule, String device, SyncPendingRow p) {
    _db.execute(
      'INSERT INTO sync_pending (circle, rule, device, rel_path, bytes, '
      'modified, delivery, existing, tries, tried, last_error) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT (circle, rule, device, rel_path) DO UPDATE SET '
      'bytes = excluded.bytes, modified = excluded.modified, '
      'delivery = excluded.delivery, existing = excluded.existing, '
      'tries = excluded.tries, tried = excluded.tried, '
      'last_error = excluded.last_error',
      [
        circle,
        rule,
        device,
        p.relPath,
        p.bytes,
        p.modified,
        p.delivery,
        p.existing ? 1 : 0,
        p.tries,
        p.tried ? 1 : 0,
        p.lastError,
      ],
    );
  }

  void deletePending(
    String circle,
    String rule,
    String device,
    String relPath,
  ) => _db.execute(
    'DELETE FROM sync_pending '
    'WHERE circle = ? AND rule = ? AND device = ? AND rel_path = ?',
    [circle, rule, device, relPath],
  );

  /// Drops what waits for the device; only the earlier files with
  /// [existingOnly].
  void clearPending(
    String circle,
    String rule,
    String device, {
    bool existingOnly = false,
  }) => _db.execute(
    'DELETE FROM sync_pending WHERE circle = ? AND rule = ? AND device = ?'
    '${existingOnly ? ' AND existing = 1' : ''}',
    [circle, rule, device],
  );

  /// Lets every file of the rule that did not go through be tried anew.
  void resetTries(String circle, String rule) => _db.execute(
    'UPDATE sync_pending SET tries = 0 WHERE circle = ? AND rule = ?',
    [circle, rule],
  );

  // --- What was delivered ---------------------------------------------

  Map<String, SyncDeliveredRow> delivered(
    String circle,
    String rule,
    String device,
  ) => {
    for (final row in _db.select(
      'SELECT * FROM sync_delivered '
      'WHERE circle = ? AND rule = ? AND device = ?',
      [circle, rule, device],
    ))
      row['rel_path'] as String: SyncDeliveredRow(
        row['rel_path'] as String,
        row['bytes'] as int,
        row['modified'] as int,
        sha256: row['sha256'] as String?,
        delivery: row['delivery'] as String,
        savedAs: row['saved_as'] as String?,
        how: row['how'] as String,
        at: _time(row['at'])!,
        gone: row['gone'] == 1,
      ),
  };

  /// Writes down that the device has the pending file [file], and takes
  /// it out of what waits: one change. The device's counts and the time
  /// of its last confirmation move with it.
  void deliver(
    String circle,
    String rule,
    String device,
    SyncPendingRow file, {
    required bool matched,
    required DateTime at,
    String? sha256,
    String? savedAs,
  }) => transaction(() {
    _db.execute(
      'INSERT OR REPLACE INTO sync_delivered (circle, rule, device, '
      'rel_path, bytes, modified, sha256, delivery, saved_as, how, at, gone) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0)',
      [
        circle,
        rule,
        device,
        file.relPath,
        file.bytes,
        file.modified,
        sha256,
        file.delivery,
        savedAs,
        matched ? 'matched' : 'saved',
        _ms(at),
      ],
    );
    deletePending(circle, rule, device, file.relPath);
    final column = matched ? 'matched_count' : 'saved_count';
    _db.execute(
      'UPDATE sync_destinations SET $column = $column + 1, '
      'last_confirmed_at = ? WHERE circle = ? AND rule = ? AND device = ?',
      [_ms(at), circle, rule, device],
    );
  });

  void setGone(
    String circle,
    String rule,
    String device,
    String relPath,
    bool gone,
  ) => _db.execute(
    'UPDATE sync_delivered SET gone = ? '
    'WHERE circle = ? AND rule = ? AND device = ? AND rel_path = ?',
    [gone ? 1 : 0, circle, rule, device, relPath],
  );

  /// The delivered file at [from] is the file [to] now: it was moved or
  /// renamed.
  void moveDelivered(
    String circle,
    String rule,
    String device,
    String from,
    SyncFile to,
  ) => transaction(() {
    _db.execute(
      'DELETE FROM sync_delivered '
      'WHERE circle = ? AND rule = ? AND device = ? AND rel_path = ?',
      [circle, rule, device, to.relPath],
    );
    _db.execute(
      'UPDATE sync_delivered SET rel_path = ?, bytes = ?, modified = ?, '
      'gone = 0 WHERE circle = ? AND rule = ? AND device = ? AND rel_path = ?',
      [to.relPath, to.bytes, to.modified, circle, rule, device, from],
    );
  });

  // --- Devices that can ------------------------------------------------

  bool saidSync(String circle, String device) => _db.select(
    'SELECT 1 FROM sync_peers WHERE circle = ? AND device = ?',
    [circle, device],
  ).isNotEmpty;

  void setSaidSync(String circle, String device) => _db.execute(
    'INSERT OR IGNORE INTO sync_peers (circle, device) VALUES (?, ?)',
    [circle, device],
  );

  // --- Rules of other devices -----------------------------------------

  SyncIncomingRow _incoming(Row row) => SyncIncomingRow(
    record: SyncRecord(
      sender: Peer(
        id: row['sender'] as String,
        name: row['sender_name'] as String,
      ),
      rule: row['rule'] as String,
      folder: row['folder'] as String,
      state: SyncState.read(row['state']) ?? SyncState.ended,
      scope: SyncScope.read(row['scope']),
      wider: SyncWider.read(row['wider']),
      askedScope: SyncScope.read(row['asked_scope']) ?? SyncScope.fresh,
      count: row['count'] as int,
      bytes: row['bytes'] as int,
      destination: row['destination'] as String?,
    ),
    after: AfterArrival.read(row['after_arrival']),
    saved: row['saved_count'] as int,
    lastSavedAt: _time(row['last_saved_at']),
    askedAt: _time(row['asked_at']),
  );

  SyncIncomingRow? incoming(String circle, String sender, String rule) {
    final rows = _db.select(
      'SELECT * FROM sync_incoming '
      'WHERE circle = ? AND sender = ? AND rule = ?',
      [circle, sender, rule],
    );
    return rows.isEmpty ? null : _incoming(rows.single);
  }

  /// The rules of other devices, in the order they were first asked in.
  List<SyncIncomingRow> incomingAll(String circle) => [
    for (final row in _db.select(
      'SELECT * FROM sync_incoming WHERE circle = ? ORDER BY rowid',
      [circle],
    ))
      _incoming(row),
  ];

  /// How many questions the user has to answer.
  int openQuestions(String circle) =>
      _db.select(
            'SELECT COUNT(*) AS n FROM sync_incoming '
            "WHERE circle = ? AND (state = 'asking' OR wider = 'asking')",
            [circle],
          ).single['n']
          as int;

  /// Writes [record] in the place of what was known of its rule; what
  /// the user chose here (after arrival, the count) stays. [askedAt] is
  /// kept for a rule that is new here.
  void saveIncoming(String circle, SyncRecord record, {DateTime? askedAt}) =>
      _db.execute(
        'INSERT INTO sync_incoming (circle, sender, rule, sender_name, '
        'folder, state, scope, wider, asked_scope, count, bytes, '
        'destination, asked_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) '
        'ON CONFLICT (circle, sender, rule) DO UPDATE SET '
        'sender_name = excluded.sender_name, folder = excluded.folder, '
        'state = excluded.state, scope = excluded.scope, '
        'wider = excluded.wider, asked_scope = excluded.asked_scope, '
        'count = excluded.count, bytes = excluded.bytes, '
        'destination = excluded.destination',
        [
          circle,
          record.sender.id,
          record.rule,
          record.sender.name,
          record.folder,
          record.state.name,
          record.scope?.wire,
          record.wider?.name,
          record.askedScope.wire,
          record.count,
          record.bytes,
          record.destination,
          _ms(askedAt),
        ],
      );

  void setAfterArrival(
    String circle,
    String sender,
    String rule,
    AfterArrival after,
  ) => _db.execute(
    'UPDATE sync_incoming SET after_arrival = ? '
    'WHERE circle = ? AND sender = ? AND rule = ?',
    [after.name, circle, sender, rule],
  );

  void addSaved(
    String circle,
    String sender,
    String rule,
    int count,
    DateTime at,
  ) => _db.execute(
    'UPDATE sync_incoming SET saved_count = saved_count + ?, '
    'last_saved_at = ? WHERE circle = ? AND sender = ? AND rule = ?',
    [count, _ms(at), circle, sender, rule],
  );

  void deleteIncoming(String circle, String sender, String rule) => _db.execute(
    'DELETE FROM sync_incoming WHERE circle = ? AND sender = ? AND rule = ?',
    [circle, sender, rule],
  );

  // --- The book --------------------------------------------------------

  String? bookEntry(
    String circle,
    String sender,
    String rule,
    String delivery,
  ) {
    final rows = _db.select(
      'SELECT saved_as FROM sync_book '
      'WHERE circle = ? AND sender = ? AND rule = ? AND delivery = ?',
      [circle, sender, rule, delivery],
    );
    return rows.isEmpty ? null : rows.single['saved_as'] as String;
  }

  /// Writes a delivery into the book, and its whole path ([path]) among
  /// those that are never sent on: one change.
  void bookDeliver(
    String circle,
    String sender,
    String rule,
    String delivery,
    String savedAs, {
    required String destination,
    required String path,
    required DateTime at,
  }) => transaction(() {
    _db.execute(
      'INSERT OR REPLACE INTO sync_book '
      '(circle, sender, rule, delivery, saved_as, destination, at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      [circle, sender, rule, delivery, savedAs, destination, _ms(at)],
    );
    _db.execute(
      'INSERT OR IGNORE INTO sync_arrived (circle, path) VALUES (?, ?)',
      [circle, path],
    );
  });

  /// What the book says was saved for the rule: (folder, path inside
  /// it), the last ones first, at most [limit].
  List<(String, String)> bookSaved(
    String circle,
    String sender,
    String rule, {
    int limit = 500,
  }) => [
    for (final row in _db.select(
      'SELECT destination, saved_as FROM sync_book '
      'WHERE circle = ? AND sender = ? AND rule = ? '
      'ORDER BY at DESC, rowid DESC LIMIT ?',
      [circle, sender, rule, limit],
    ))
      (row['destination'] as String, row['saved_as'] as String),
  ];

  /// Every path auto-sync saved a file under.
  Set<String> arrived(String circle) => {
    for (final row in _db.select(
      'SELECT path FROM sync_arrived WHERE circle = ?',
      [circle],
    ))
      row['path'] as String,
  };
}
