import 'dart:io';

import 'package:flutter_test/flutter_test.dart' show addTearDown;
import 'package:screensync/src/local_store.dart';
import 'package:sqlite3/sqlite3.dart';

/// Everything a test needs of SQLite is here. `flutter test` on a Mac
/// loads the system's own SQLite library, which needs no setting up; a
/// test on another system that needs to say where the library is says it
/// in this file.

/// A database in memory, closed when the test ends.
LocalStore memoryStore() {
  final store = LocalStore.memory();
  addTearDown(store.close);
  return store;
}

/// A database file as some version of the app left it: empty, at schema
/// [version]. The caller disposes of it.
Database rawDatabase(File file, {required int version}) {
  file.parent.createSync(recursive: true);
  final db = sqlite3.open(file.path);
  db.execute('PRAGMA user_version = $version');
  return db;
}
