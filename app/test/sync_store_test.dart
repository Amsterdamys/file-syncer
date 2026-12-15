import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/local_store.dart';
import 'package:screensync/src/sync_store.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:sqlite3/sqlite3.dart';

import 'store_helpers.dart';

const rule = '00000000000000c1';
final at = DateTime.utc(2026, 12, 15, 9);

SyncRuleRow aRule([String id = rule]) => SyncRuleRow(
  id: id,
  path: '/sample/Screenshots',
  name: 'Screenshots',
  scope: SyncScope.fresh,
  createdAt: at,
);

SyncDestRow aDest(String device, [String id = rule]) => SyncDestRow(
  rule: id,
  device: device,
  name: 'MacBook Pro',
  state: DestState.asking,
  baselineAt: at,
);

SyncPendingRow aPending(String path) =>
    SyncPendingRow(path, 10, 1000, delivery: 'd-$path'.replaceAll('/', '_'));

SyncRecord aRecord(String sender, {SyncState state = SyncState.asking}) =>
    SyncRecord(
      sender: Peer(id: sender, name: 'Pixel 8'),
      rule: rule,
      folder: 'Screenshots',
      state: state,
      askedScope: SyncScope.fresh,
      scope: state == SyncState.allowed ? SyncScope.fresh : null,
    );

/// Something of every table, for [circle].
void fill(SyncStore sync, String circle) {
  sync.putRule(circle, aRule());
  sync.putDestination(circle, aDest('mac1'));
  sync.putDestination(circle, aDest('ipad1'));
  for (final device in ['mac1', 'ipad1']) {
    sync.setBaseline(circle, rule, device, const [SyncFile('old.png', 1, 2)]);
    sync.putPending(circle, rule, device, aPending('new.png'));
    sync.putPending(circle, rule, device, aPending('sent.png'));
    sync.deliver(
      circle,
      rule,
      device,
      aPending('sent.png'),
      matched: false,
      at: at,
      sha256: 'a' * 64,
      savedAs: 'sent.png',
    );
    sync.setSaidSync(circle, device);
  }
  for (final sender in ['mac1', 'p1']) {
    sync.saveIncoming(circle, aRecord(sender), askedAt: at);
    sync.bookDeliver(
      circle,
      sender,
      rule,
      'd1',
      'a.png',
      destination: '/in/$sender',
      path: '/in/$sender/a.png',
      at: at,
    );
  }
}

int rowsOf(LocalStore store, String table, [String? circle]) {
  final where = circle == null ? '' : " WHERE circle = '$circle'";
  return store.database
          .select('SELECT COUNT(*) AS n FROM $table$where')
          .single['n']
      as int;
}

void main() {
  group('The tables of auto-sync', () {
    test('a new database has them all, empty', () {
      final store = memoryStore();
      for (final table in kSyncTables) {
        expect(store.columns(table), isNotEmpty, reason: table);
        expect(rowsOf(store, table), 0);
      }
    });

    test('a database of the version before (schema 3) gets them, and keeps '
        'its devices', () {
      final dir = Directory.systemTemp.createTempSync('sync-store');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/local.db');
      final old = rawDatabase(file, version: 0);
      for (var step = 0; step < 3; step++) {
        LocalStore.steps[step](old);
      }
      old.execute(
        'INSERT INTO known_devices (circle, id, name, last_seen, added, '
        'type, folders, checks) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        <Object?>['circle', 'aaaa1111', 'iPad', 5, 5, 'tablet', 1, 1],
      );
      old.execute('PRAGMA user_version = 3');
      old.dispose();

      final lines = <String>[];
      final store = LocalStore.open(file, log: lines.add)!;
      addTearDown(store.close);
      expect(lines, isEmpty, reason: 'nothing was moved aside');
      expect(store.startedAnew, isFalse);
      expect(store.schema, LocalStore.newest);
      expect(store.devices('circle').single.checks, isTrue);
      fill(store.sync, 'circle');
      expect(store.sync.rules('circle').single.name, 'Screenshots');
    });

    test('a step that fails leaves the database as it was', () {
      final db = sqlite3.openInMemory();
      addTearDown(db.dispose);
      for (var step = 0; step < 3; step++) {
        LocalStore.steps[step](db);
      }
      db.execute(
        'INSERT INTO known_devices (circle, id, name, added) '
        "VALUES ('circle', 'aaaa1111', 'iPad', 5)",
      );
      db.userVersion = 3;
      expect(
        () => LocalStore.bringUp(db, [
          ...LocalStore.steps.take(3),
          (db) {
            syncSchemaStep(db);
            throw StateError('the disk is full');
          },
        ]),
        throwsStateError,
      );
      expect(db.userVersion, 3);
      expect(
        db.select("SELECT name FROM sqlite_master WHERE name LIKE 'sync_%'"),
        isEmpty,
      );
      expect(db.select('SELECT * FROM known_devices'), hasLength(1));
      // And it can be brought up afterwards.
      LocalStore.bringUp(db, LocalStore.steps);
      expect(db.userVersion, LocalStore.newest);
    });

    test('the step stands by itself: it runs on a database that has no '
        'other table', () {
      final db = sqlite3.openInMemory();
      addTearDown(db.dispose);
      syncSchemaStep(db);
      expect(
        db.select("SELECT name FROM sqlite_master WHERE type = 'table'"),
        hasLength(kSyncTables.length),
      );
    });

    test('leaving a circle drops everything of it, in every table', () {
      final store = memoryStore();
      fill(store.sync, 'circle');
      fill(store.sync, 'other');
      store.keepOnly('circle');
      for (final table in kSyncTables) {
        expect(rowsOf(store, table, 'other'), 0, reason: table);
        expect(rowsOf(store, table, 'circle'), greaterThan(0), reason: table);
      }
      store.keepOnly(null);
      for (final table in kSyncTables) {
        expect(rowsOf(store, table), 0, reason: table);
      }
    });

    test('forgetting a device drops it as a destination and as a sender, '
        'and keeps the paths that were saved for it', () {
      final store = memoryStore();
      fill(store.sync, 'circle');
      store.forget('circle', 'mac1');
      final sync = store.sync;
      expect(sync.destinations('circle', rule).map((d) => d.device), ['ipad1']);
      expect(sync.pending('circle', rule, 'mac1'), isEmpty);
      expect(sync.baseline('circle', rule, 'mac1'), isEmpty);
      expect(sync.delivered('circle', rule, 'mac1'), isEmpty);
      expect(sync.saidSync('circle', 'mac1'), isFalse);
      expect(sync.pending('circle', rule, 'ipad1'), hasLength(1));
      expect(sync.incoming('circle', 'mac1', rule), isNull);
      expect(sync.bookEntry('circle', 'mac1', rule, 'd1'), isNull);
      expect(sync.incoming('circle', 'p1', rule), isNotNull);
      expect(sync.arrived('circle'), {'/in/mac1/a.png', '/in/p1/a.png'});
    });

    test('a delivery moves a file from waiting to delivered and counts '
        'it, saved and matched apart', () {
      final sync = memoryStore().sync;
      sync.putRule('c', aRule());
      sync.putDestination('c', aDest('mac1'));
      sync.putPending('c', rule, 'mac1', aPending('a.png'));
      sync.putPending('c', rule, 'mac1', aPending('b.png'));
      sync.deliver(
        'c',
        rule,
        'mac1',
        aPending('a.png'),
        matched: false,
        at: at,
      );
      sync.deliver('c', rule, 'mac1', aPending('b.png'), matched: true, at: at);
      final dest = sync.destination('c', rule, 'mac1')!;
      expect((dest.saved, dest.matched), (1, 1));
      expect(dest.lastConfirmedAt, at);
      expect(sync.pending('c', rule, 'mac1'), isEmpty);
      expect(sync.delivered('c', rule, 'mac1')['b.png']!.how, 'matched');
    });

    test('a rule of another device keeps what the user chose here when '
        'its record is written again', () {
      final sync = memoryStore().sync;
      sync.saveIncoming('c', aRecord('p1'), askedAt: at);
      expect(sync.openQuestions('c'), 1);
      sync.setAfterArrival('c', 'p1', rule, AfterArrival.quiet);
      sync.addSaved('c', 'p1', rule, 3, at);
      sync.saveIncoming(
        'c',
        aRecord('p1').answered(true, destination: '/in/Screenshots'),
      );
      final row = sync.incoming('c', 'p1', rule)!;
      expect(row.record.state, SyncState.allowed);
      expect(row.record.destination, '/in/Screenshots');
      expect(row.after, AfterArrival.quiet);
      expect(row.saved, 3);
      expect(row.askedAt, at);
      expect(sync.openQuestions('c'), 0);
    });

    test('a database that was moved aside says that it began anew', () {
      final dir = Directory.systemTemp.createTempSync('sync-store');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/local.db')
        ..writeAsStringSync('no database at all, ' * 200);
      final store = LocalStore.open(file, log: (_) {})!;
      addTearDown(store.close);
      expect(store.startedAnew, isTrue);
    });
  });
}
