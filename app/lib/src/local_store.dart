import 'dart:io';

import 'package:screensync_protocol/protocol.dart';
import 'package:sqlite3/sqlite3.dart';

import 'activity_store.dart';
import 'sync_store.dart';

/// A device of the user's that this one has reached at some time.
class KnownDevice {
  const KnownDevice({
    required this.id,
    required this.name,
    required this.added,
    this.lastSeen,
    this.type = DeviceType.unknown,
    this.folders,
    this.checks,
  });

  /// It said that it answers the check for duplicates (`true`); `null`
  /// when it never said so: it cannot be asked.
  final bool? checks;

  /// What kind of device it said it is when it last said so: its
  /// picture while it is not there. [DeviceType.unknown] for one that
  /// never said.
  final DeviceType type;

  /// It said that it keeps the folders of what it is sent (`true`);
  /// `null` when it never said so, which is "not known": a version from
  /// before may keep them or not.
  final bool? folders;

  final String id;

  /// The name it gave itself when it was last reached.
  final String name;

  /// When it last answered as a device of the circle (UTC); `null` when
  /// that is not known.
  final DateTime? lastSeen;

  /// When it was first written down (UTC).
  final DateTime added;
}

/// The app's own small database: one SQLite file beside the settings
/// file. It holds what the app has learned and could learn again, never
/// what it was told in confidence: no key, no code, no digits, no token,
/// nothing of a file's contents. Today that is the devices of the user's
/// circle that were reached ([devices]), each with what it said of
/// itself to anyone on the network: its name, its type, that it keeps
/// folders; the order the user gave them on Home ([order]): ids and
/// places; the folders of auto-sync ([sync]); and the history of what was
/// sent and received ([activity]): names, sizes, times and how it went,
/// never a text.
///
/// The schema has a number (`PRAGMA user_version`); [_steps] brings a file
/// of an earlier one up to [newest], a step at a time. A later table is
/// one more step.
///
/// Every method here can throw a [SqliteException]; `KnownDevices` is what
/// the app talks to, and it goes on without the database then.
class LocalStore {
  LocalStore._(this._db);

  final Database _db;

  /// The number of the schema this version of the app works with.
  static const int newest = 6;

  /// Step `n` takes a database from schema `n` to `n + 1`. A step is
  /// never changed once it was published: a later change is a new step.
  static final List<void Function(Database db)> _steps = [
    // 0 → 1: the devices of the circle that were reached. `circle` is the
    // circle's public tag (what its devices announce), never its key.
    (db) => db.execute('''
      CREATE TABLE known_devices (
        circle TEXT NOT NULL,
        id TEXT NOT NULL,
        name TEXT NOT NULL,
        last_seen INTEGER,
        added INTEGER NOT NULL,
        PRIMARY KEY (circle, id)
      )
    '''),
    // 1 → 2: what a device said of itself when it was last reached: its
    // type (`phone`, `tablet`, `pc`; NULL when it never said) and that it
    // keeps folders (1; NULL when it never said). The rows stay.
    (db) => db
      ..execute('ALTER TABLE known_devices ADD COLUMN type TEXT')
      ..execute('ALTER TABLE known_devices ADD COLUMN folders INTEGER'),
    // 2 → 3: that a device said it answers the check for duplicates (1;
    // NULL when it never said). The rows stay.
    (db) => db.execute('ALTER TABLE known_devices ADD COLUMN checks INTEGER'),
    // 3 → 4: the order the user gave the devices of a circle on Home:
    // ids and their places, nothing else. A circle without rows has no
    // order of the user's. The devices stay as they are.
    (db) => db.execute('''
      CREATE TABLE device_order (
        circle TEXT NOT NULL,
        id TEXT NOT NULL,
        place INTEGER NOT NULL,
        PRIMARY KEY (circle, id)
      )
    '''),
    // 4 → 5: the tables of auto-sync folders (`sync_store.dart`). It
    // touches no table of another step.
    syncSchemaStep,
    // 5 → 6: the tables of Activity, the history of what was sent and
    // received (`activity_store.dart`). It touches no table of another
    // step.
    activitySchemaStep,
  ];

  /// The steps, for a test of one that fails.
  static List<void Function(Database db)> get steps =>
      List.unmodifiable(_steps);

  /// A database that lives in memory and goes with it: for tests, and for
  /// nothing else.
  factory LocalStore.memory() => LocalStore._(_ready(sqlite3.openInMemory()));

  /// Opens the database in [file], making it and its folder when they are
  /// not there. A file that cannot be used (damaged, no database at all,
  /// or of a later version of the app) is moved aside under the name
  /// `<name>.damaged-<time>` in the same folder, never deleted, and a new
  /// one is started in its place; [log] gets one line about it, which
  /// names no folder. `null` when even that fails: the app then runs
  /// without a database. Never throws.
  static LocalStore? open(File file, {required void Function(String) log}) {
    try {
      file.parent.createSync(recursive: true);
      return _open(file);
    } on Object catch (first) {
      try {
        if (file.existsSync()) {
          _moveAside(file);
          final store = _open(file)..startedAnew = true;
          log(
            'local database: could not be used (${_why(first)}); it was '
            'moved aside and a new one started',
          );
          return store;
        }
      } on Object {
        // Said below.
      }
      log(
        'local database: cannot be opened (${_why(first)}); going on '
        'without it',
      );
      return null;
    }
  }

  /// What went wrong, without the path that an error's own text may hold.
  static String _why(Object error) => switch (error) {
    SqliteException(:final resultCode) => 'SQLite error $resultCode',
    FileSystemException(:final osError) =>
      'file error ${osError?.errorCode ?? '?'}',
    _ => '${error.runtimeType}',
  };

  static LocalStore _open(File file) {
    final db = sqlite3.open(file.path);
    try {
      return LocalStore._(_ready(db));
    } on Object {
      db.dispose();
      rethrow;
    }
  }

  /// [db] at the newest schema, checked: throws for one that is damaged
  /// or of a later version.
  static Database _ready(Database db) => bringUp(db, _steps);

  /// [db] brought up to the schema that [steps] end at, checked. All of
  /// the steps it still needs are one change: when one fails, the
  /// database is as it was before the first of them.
  static Database bringUp(Database db, List<void Function(Database db)> steps) {
    final newest = steps.length;
    final check = db.select('PRAGMA quick_check');
    if (check.length != 1 || check.single.values.single != 'ok') {
      throw StateError('damaged');
    }
    final at = db.userVersion;
    if (at > newest) throw StateError('of a later version');
    if (at < newest) {
      db.execute('BEGIN');
      try {
        for (var step = at; step < newest; step++) {
          steps[step](db);
        }
        db.userVersion = newest;
        db.execute('COMMIT');
      } on Object {
        db.execute('ROLLBACK');
        rethrow;
      }
    }
    return db;
  }

  /// Renames [file], and what SQLite keeps beside it, out of the way.
  static void _moveAside(File file) {
    final mark = '.damaged-${DateTime.now().toUtc().millisecondsSinceEpoch}';
    file.renameSync('${file.path}$mark');
    for (final tail in const ['-journal', '-wal', '-shm']) {
      final beside = File('${file.path}$tail');
      if (beside.existsSync()) beside.renameSync('${file.path}$mark$tail');
    }
  }

  /// The file that was there could not be used and was moved aside:
  /// this database began empty in this run, and what the one before held
  /// (the rules of auto-sync among it) is not in it.
  bool startedAnew = false;

  /// The database itself, for a test that looks into it.
  Database get database => _db;

  /// The tables of auto-sync folders.
  late final SyncStore sync = SyncStore(_db);

  /// The tables of Activity.
  late final ActivityStore activity = ActivityStore(_db);

  /// The number of the schema the database is at.
  int get schema => _db.userVersion;

  /// The names of the columns of [table], in their order.
  List<String> columns(String table) => [
    for (final row in _db.select(
      'SELECT name FROM pragma_table_info(?) ORDER BY cid',
      [table],
    ))
      row['name'] as String,
  ];

  /// The devices written down for the circle with the tag [circle], in
  /// the order they were first written down in.
  List<KnownDevice> devices(String circle) => [
    for (final row in _db.select(
      'SELECT id, name, last_seen, added, type, folders, checks '
      'FROM known_devices '
      'WHERE circle = ? ORDER BY added, rowid',
      [circle],
    ))
      KnownDevice(
        id: row['id'] as String,
        name: row['name'] as String,
        lastSeen: switch (row['last_seen']) {
          final int ms => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
          _ => null,
        },
        added: DateTime.fromMillisecondsSinceEpoch(
          row['added'] as int,
          isUtc: true,
        ),
        type: DeviceType.read(row['type']),
        folders: row['folders'] == 1 ? true : null,
        checks: row['checks'] == 1 ? true : null,
      ),
  ];

  /// The device [id] of [circle] answered at the moment [at], under
  /// [name]: written down, or its name and time brought up to date.
  /// [type] and [folders] are what it said of itself this time; a
  /// contact in which it said nothing of one ([DeviceType.unknown],
  /// `null` or `false`) keeps what was written down before.
  void saw(
    String circle, {
    required String id,
    required String name,
    required DateTime at,
    DeviceType type = DeviceType.unknown,
    bool? folders,
    bool? checks,
  }) {
    final ms = at.toUtc().millisecondsSinceEpoch;
    _db.execute(
      'INSERT INTO known_devices '
      '(circle, id, name, last_seen, added, type, folders, checks) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?) '
      'ON CONFLICT (circle, id) DO UPDATE SET '
      'name = excluded.name, last_seen = excluded.last_seen, '
      'type = COALESCE(excluded.type, type), '
      'folders = COALESCE(excluded.folders, folders), '
      'checks = COALESCE(excluded.checks, checks)',
      [
        circle,
        id,
        name,
        ms,
        ms,
        type.wire,
        folders == true ? 1 : null,
        checks == true ? 1 : null,
      ],
    );
  }

  /// Drops the device [id] of [circle], and its place in the order. What
  /// Activity recorded of it stays, under the name it had then.
  void forget(String circle, String id) {
    _db.execute('DELETE FROM known_devices WHERE circle = ? AND id = ?', [
      circle,
      id,
    ]);
    _db.execute('DELETE FROM device_order WHERE circle = ? AND id = ?', [
      circle,
      id,
    ]);
    forgetSyncDevice(_db, circle, id);
  }

  /// Drops the devices of every circle but [circle], the orders the
  /// user gave them, their auto-sync folders and their Activity; with
  /// `null`, of every circle.
  void keepOnly(String? circle) {
    if (circle == null) {
      _db.execute('DELETE FROM known_devices');
      _db.execute('DELETE FROM device_order');
    } else {
      _db.execute('DELETE FROM known_devices WHERE circle <> ?', [circle]);
      _db.execute('DELETE FROM device_order WHERE circle <> ?', [circle]);
    }
    clearSyncExcept(_db, circle);
    clearActivityExcept(_db, circle);
  }

  /// The ids of the devices of [circle] in the order the user gave them
  /// on Home; none when they never gave one.
  List<String> order(String circle) => [
    for (final row in _db.select(
      'SELECT id FROM device_order WHERE circle = ? ORDER BY place, rowid',
      [circle],
    ))
      row['id'] as String,
  ];

  /// Writes [ids] as the order of the devices of [circle], in place of
  /// the one before: all of it or, when it fails, nothing. An id that
  /// stands twice is kept at its first place.
  void setOrder(String circle, List<String> ids) {
    _db.execute('BEGIN');
    try {
      if (_failNext) {
        _failNext = false;
        throw StateError('asked to fail');
      }
      _db.execute('DELETE FROM device_order WHERE circle = ?', [circle]);
      final insert = _db.prepare(
        'INSERT OR IGNORE INTO device_order (circle, id, place) '
        'VALUES (?, ?, ?)',
      );
      try {
        for (final (place, id) in ids.indexed) {
          insert.execute([circle, id, place]);
        }
      } finally {
        insert.dispose();
      }
      _db.execute('COMMIT');
    } on Object {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  bool _failNext = false;

  /// The next [setOrder] fails as a full disk would: for tests, and for
  /// nothing else.
  void failNextWrite() => _failNext = true;

  void close() => _db.dispose();
}
