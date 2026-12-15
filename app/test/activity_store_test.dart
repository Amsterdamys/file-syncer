import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity_store.dart';
import 'package:screensync/src/local_store.dart';
import 'package:sqlite3/sqlite3.dart';

import 'store_helpers.dart';

const circle = 'aaaaaaaaaaaaaaaa';
const other = 'bbbbbbbbbbbbbbbb';
const mac = ActivityPeer('mac-1', 'MacBook Pro');
const pad = ActivityPeer('pad-1', 'iPad');

DateTime at(int minute, {int day = 15, int hour = 10}) =>
    DateTime.utc(2026, 12, day, hour, minute);

/// A send of [names] to [to], every file delivered unless [outcomes] says
/// otherwise for a (name, peer id).
ActivityDraft sent(
  String key,
  DateTime when,
  List<String> names, {
  List<ActivityPeer> to = const [mac],
  Map<(String, String), ActivityOutcome> outcomes = const {},
  ActivityKind kind = ActivityKind.files,
  String? folder,
  int? retryOf,
}) => ActivityDraft(
  key: key,
  at: when,
  direction: ActivityDirection.sent,
  kind: kind,
  folder: folder,
  retryOf: retryOf,
  files: [
    for (final (i, name) in names.indexed)
      ActivityDraftFile(
        item: '$i',
        place: i,
        name: name,
        folder: folder,
        bytes: 1000 + i,
        localName: name,
        localPath: '/src/$name',
      ),
  ],
  outcomes: [
    for (final (i, name) in names.indexed)
      for (final peer in to)
        ActivityDraftOutcome(
          item: '$i',
          peer: peer,
          outcome: outcomes[(name, peer.id)] ?? ActivityOutcome.delivered,
        ),
  ],
);

ActivityDraft received(
  String key,
  DateTime when,
  Map<String, String> savedAs, {
  ActivityPeer from = pad,
}) => ActivityDraft(
  key: key,
  at: when,
  direction: ActivityDirection.received,
  kind: ActivityKind.files,
  files: [
    for (final (i, MapEntry(key: name, value: saved))
        in savedAs.entries.indexed)
      ActivityDraftFile(
        item: '$i',
        place: i,
        name: name,
        bytes: 500,
        localName: saved,
        localPath: '/in/$saved',
      ),
  ],
  outcomes: [
    for (var i = 0; i < savedAs.length; i++)
      ActivityDraftOutcome(
        item: '$i',
        peer: from,
        outcome: ActivityOutcome.received,
      ),
  ],
);

ActivityDraft text(
  String key,
  DateTime when, {
  ActivityDirection direction = ActivityDirection.sent,
  ActivityPeer peer = pad,
  ActivityOutcome outcome = ActivityOutcome.delivered,
}) => ActivityDraft(
  key: key,
  at: when,
  direction: direction,
  kind: ActivityKind.text,
  outcomes: [ActivityDraftOutcome(item: '', peer: peer, outcome: outcome)],
);

void main() {
  late LocalStore local;
  late ActivityStore store;

  setUp(() {
    local = memoryStore();
    store = local.activity;
  });

  List<ActivityOp> all([ActivityFilter filter = const ActivityFilter()]) =>
      store.page(circle, filter: filter, limit: 1000).ops;

  group('The schema of Activity', () {
    test('is step 5 → 6, and the database is at 6', () {
      expect(LocalStore.newest, 6);
      expect(local.schema, 6);
      for (final table in kActivityTables) {
        expect(local.columns(table), isNotEmpty, reason: table);
      }
    });

    test('a file of the version before (schema 5) opens and keeps what it '
        'had', () {
      final dir = Directory.systemTemp.createTempSync('activity_schema');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/local.db');
      final old = sqlite3.open(file.path);
      LocalStore.bringUp(old, LocalStore.steps.sublist(0, 5));
      old.execute(
        'INSERT INTO device_order (circle, id, place) VALUES (?, ?, 0)',
        [circle, 'mac-1'],
      );
      expect(old.userVersion, 5);
      old.dispose();
      final opened = LocalStore.open(file, log: (_) {})!;
      addTearDown(opened.close);
      expect(opened.schema, 6);
      expect(opened.order(circle), ['mac-1']);
      expect(opened.activity.count(circle), 0);
    });

    test('holds no column for a text, a key, a code or contents', () {
      final names = [
        for (final table in kActivityTables) ...local.columns(table),
      ];
      for (final bad in [
        'text',
        'body',
        'snippet',
        'token',
        'code',
        'secret',
        'content',
        'thumbnail',
        'image',
      ]) {
        expect(names.where((name) => name.contains(bad)), isEmpty, reason: bad);
      }
      expect(names, isNot(contains('key_text')));
    });
  });

  group('Writing an operation', () {
    test('one operation with its files and one outcome for each file and '
        'peer', () {
      final id = store.put(
        circle,
        sent('k1', at(24), ['Lake Bled.jpg', 'Itinerary.pdf'], to: [mac, pad]),
      )!;
      final op = store.op(circle, id)!;
      expect(op.direction, ActivityDirection.sent);
      expect(op.kind, ActivityKind.files);
      expect(op.result, ActivityResult.done);
      expect(op.attention, isFalse);
      expect(op.at, at(24));
      expect(op.fileCount, 2);
      expect(op.bytes, 2001);
      expect(op.peers, [mac, pad]);
      final files = store.files(circle, id);
      expect(
        [for (final f in files) f.name],
        ['Lake Bled.jpg', 'Itinerary.pdf'],
      );
      expect(files.first.category, FileCategory.media);
      expect(files.last.category, FileCategory.document);
      expect(files.first.localPath, '/src/Lake Bled.jpg');
      expect(store.outcomes(circle, id), hasLength(4));
      expect(store.outcomes(circle, id, item: '0').map((o) => o.peer), [
        mac,
        pad,
      ]);
    });

    test('the same key written again is the same operation: one record, '
        'with what was said last', () {
      final first = store.put(
        circle,
        sent(
          'k1',
          at(1),
          ['a.txt'],
          outcomes: {('a.txt', 'mac-1'): ActivityOutcome.notSent},
        ),
      );
      final again = store.put(circle, sent('k1', at(5), ['a.txt']));
      expect(again, first);
      expect(store.count(circle), 1);
      expect(store.op(circle, first!)!.result, ActivityResult.done);
      expect(store.op(circle, first)!.at, at(5));
      expect(store.outcomes(circle, first), hasLength(1));
      expect(store.files(circle, first), hasLength(1));
    });

    test('two operations of the same moment keep the order they were '
        'written in', () {
      final a = store.put(circle, sent('a', at(1), ['a.txt']))!;
      final b = store.put(circle, sent('b', at(1), ['a.txt']))!;
      expect([for (final op in all()) op.id], [b, a]);
    });

    test('a text has no file and nothing of what was written', () {
      final id = store.put(circle, text('t', at(2)))!;
      final op = store.op(circle, id)!;
      expect(op.kind, ActivityKind.text);
      expect(op.fileCount, 0);
      expect(store.files(circle, id), isEmpty);
      expect(store.outcomes(circle, id).single.item, '');
    });

    test('the real saved name stands beside the original one', () {
      final id = store.put(
        circle,
        received('r', at(3), {'Train tickets.pdf': 'Train tickets (2).pdf'}),
      )!;
      final file = store.files(circle, id).single;
      expect(file.name, 'Train tickets.pdf');
      expect(file.localName, 'Train tickets (2).pdf');
      expect(file.shownName, 'Train tickets (2).pdf');
      expect(file.renamed, isTrue);
    });

    test('two files of one name in different folders stay two', () {
      final id = store.put(
        circle,
        ActivityDraft(
          key: 'f',
          at: at(4),
          direction: ActivityDirection.sent,
          kind: ActivityKind.folder,
          folder: 'Trip',
          files: const [
            ActivityDraftFile(
              item: '0',
              place: 0,
              name: 'a.jpg',
              folder: 'Trip/1',
            ),
            ActivityDraftFile(
              item: '1',
              place: 1,
              name: 'a.jpg',
              folder: 'Trip/2',
            ),
          ],
          outcomes: const [
            ActivityDraftOutcome(
              item: '0',
              peer: mac,
              outcome: ActivityOutcome.delivered,
            ),
            ActivityDraftOutcome(
              item: '1',
              peer: mac,
              outcome: ActivityOutcome.delivered,
            ),
          ],
        ),
      )!;
      expect(
        [for (final f in store.files(circle, id)) f.folder],
        ['Trip/1', 'Trip/2'],
      );
    });

    test('what the peer said it saved the file as is kept, and that it '
        'was a copy', () {
      final id = store.put(
        circle,
        ActivityDraft(
          key: 'c',
          at: at(4),
          direction: ActivityDirection.sent,
          kind: ActivityKind.files,
          files: const [ActivityDraftFile(item: '0', place: 0, name: 'a.pdf')],
          outcomes: const [
            ActivityDraftOutcome(
              item: '0',
              peer: mac,
              outcome: ActivityOutcome.delivered,
              savedAs: 'a (2).pdf',
              copy: true,
            ),
          ],
        ),
      )!;
      final outcome = store.outcomes(circle, id).single;
      expect(outcome.savedAs, 'a (2).pdf');
      expect(outcome.copy, isTrue);
    });

    test('a write that fails leaves nothing half-written', () {
      store.put(circle, sent('a', at(1), ['a.txt']));
      store.failNextWrite();
      expect(
        () => store.put(circle, sent('b', at(2), ['b.txt', 'c.txt'])),
        throwsStateError,
      );
      expect(store.count(circle), 1);
      expect(
        local.database
            .select('SELECT COUNT(*) AS n FROM activity_files')
            .single['n'],
        1,
      );
    });
  });

  group('How an operation went', () {
    ActivityResult of(List<ActivityOutcome> outcomes) =>
        activityResultOf(ActivityDirection.sent, outcomes);

    test('everything there, or found there, is done', () {
      expect(
        of([ActivityOutcome.delivered, ActivityOutcome.alreadyThere]),
        ActivityResult.done,
      );
    });

    test('some there and some not is partial', () {
      expect(
        of([ActivityOutcome.delivered, ActivityOutcome.notSent]),
        ActivityResult.partial,
      );
    });

    test('stopped with something delivered is still stopped', () {
      expect(
        of([ActivityOutcome.delivered, ActivityOutcome.stopped]),
        ActivityResult.stopped,
      );
    });

    test('nothing there: declined, failed, or not saved', () {
      expect(of([ActivityOutcome.declined]), ActivityResult.declined);
      expect(of([ActivityOutcome.notSent]), ActivityResult.failed);
      expect(
        of([ActivityOutcome.notSent, ActivityOutcome.declined]),
        ActivityResult.failed,
      );
      expect(
        activityResultOf(ActivityDirection.received, [
          ActivityOutcome.notSaved,
        ]),
        ActivityResult.notSaved,
      );
    });

    test('declined by one device and delivered to another is partial', () {
      expect(
        of([ActivityOutcome.delivered, ActivityOutcome.declined]),
        ActivityResult.partial,
      );
    });
  });

  group('Pages of operations', () {
    test('newest first, in pages that never repeat or lose one', () {
      for (var i = 0; i < 7; i++) {
        store.put(circle, sent('k$i', at(i), ['f$i.txt']));
      }
      final first = store.page(circle, limit: 3);
      expect([for (final op in first.ops) op.at.minute], [6, 5, 4]);
      expect(first.next, isNotNull);
      final second = store.page(circle, after: first.next, limit: 3);
      expect([for (final op in second.ops) op.at.minute], [3, 2, 1]);
      final third = store.page(circle, after: second.next, limit: 3);
      expect([for (final op in third.ops) op.at.minute], [0]);
      expect(third.next, isNull);
    });

    test('an operation that is written while the list is read does not '
        'move the pages after it', () {
      for (var i = 0; i < 4; i++) {
        store.put(circle, sent('k$i', at(i), ['f$i.txt']));
      }
      final first = store.page(circle, limit: 2);
      store.put(circle, sent('new', at(30), ['new.txt']));
      final second = store.page(circle, after: first.next, limit: 2);
      expect([for (final op in second.ops) op.at.minute], [1, 0]);
    });

    test('another circle sees nothing of it', () {
      store.put(circle, sent('a', at(1), ['a.txt']));
      expect(store.page(other).ops, isEmpty);
      expect(store.count(other), 0);
    });

    test('each operation says how its outcomes count', () {
      store.put(
        circle,
        sent(
          'a',
          at(1),
          ['a.txt', 'b.txt', 'c.txt'],
          outcomes: {
            ('b.txt', 'mac-1'): ActivityOutcome.alreadyThere,
            ('c.txt', 'mac-1'): ActivityOutcome.notSent,
          },
        ),
      );
      final op = all().single;
      expect(op.count(ActivityOutcome.delivered), 1);
      expect(op.count(ActivityOutcome.alreadyThere), 1);
      expect(op.count(ActivityOutcome.notSent), 1);
      expect(op.count(ActivityOutcome.stopped), 0);
    });
  });

  group('Filters', () {
    late int lake, studio, auto, message, trip, inbound;

    setUp(() {
      lake = store.put(
        circle,
        sent('lake', at(1), ['Lake Bled.jpg', 'Itinerary.pdf', 'notes.bin']),
      )!;
      studio = store.put(
        circle,
        sent(
          'studio',
          at(2),
          ['Studio notes.docx'],
          to: [mac, pad],
          outcomes: {('Studio notes.docx', 'pad-1'): ActivityOutcome.notSent},
        ),
      )!;
      auto = store.put(
        circle,
        ActivityDraft(
          key: 'auto',
          at: at(3),
          direction: ActivityDirection.received,
          kind: ActivityKind.autoSync,
          folder: 'Screenshots',
          rule: '0123456789abcdef',
          files: const [
            ActivityDraftFile(item: '0', place: 0, localName: 'Shot 1.png'),
          ],
          outcomes: const [
            ActivityDraftOutcome(
              item: '0',
              peer: ActivityPeer('studio-1', 'Studio'),
              outcome: ActivityOutcome.received,
            ),
          ],
        ),
      )!;
      message = store.put(
        circle,
        text('text', at(4), direction: ActivityDirection.received),
      )!;
      trip = store.put(
        circle,
        sent(
          'trip',
          at(5),
          ['Pine trail.jpg', 'Trail map.pdf'],
          kind: ActivityKind.folder,
          folder: 'Road trip',
        ),
      )!;
      inbound = store.put(
        circle,
        received('in', at(6), {'ПОЕЗД билеты.pdf': 'ПОЕЗД билеты (2).pdf'}),
      )!;
    });

    List<int> ids(ActivityFilter filter) => [
      for (final op in all(filter)) op.id,
    ];

    test('by direction', () {
      expect(ids(const ActivityFilter(direction: ActivityDirection.sent)), [
        trip,
        studio,
        lake,
      ]);
      expect(ids(const ActivityFilter(direction: ActivityDirection.received)), [
        inbound,
        message,
        auto,
      ]);
    });

    test('by one peer: a send to two appears once when either matches', () {
      expect(ids(const ActivityFilter(peer: 'pad-1')), [
        inbound,
        message,
        studio,
      ]);
      expect(ids(const ActivityFilter(peer: 'studio-1')), [auto]);
    });

    test('photos and videos: the operations that hold one, and how many '
        'of their files match', () {
      final ops = all(const ActivityFilter(category: ActivityCategory.media));
      expect([for (final op in ops) op.id], [trip, auto, lake]);
      expect(ops.last.matched, 1);
      expect(ops.last.fileCount, 3);
      expect(
        store
            .files(
              circle,
              lake,
              filter: const ActivityFilter(category: ActivityCategory.media),
            )
            .map((f) => f.name),
        ['Lake Bled.jpg'],
      );
      // "View all" of the same operation, with the filter still on.
      expect(store.files(circle, lake), hasLength(3));
    });

    test('documents, text, folders and auto-sync', () {
      expect(ids(const ActivityFilter(category: ActivityCategory.documents)), [
        inbound,
        trip,
        studio,
        lake,
      ]);
      expect(ids(const ActivityFilter(category: ActivityCategory.text)), [
        message,
      ]);
      expect(ids(const ActivityFilter(category: ActivityCategory.folders)), [
        trip,
      ]);
      expect(ids(const ActivityFilter(category: ActivityCategory.autoSync)), [
        auto,
      ]);
    });

    test('needs attention: only what did not all go, and of it only the '
        'files that did not', () {
      final stopped = store.put(
        circle,
        sent(
          'weekend',
          at(7),
          ['1.jpg', '2.jpg', '3.jpg'],
          outcomes: {
            ('2.jpg', 'mac-1'): ActivityOutcome.stopped,
            ('3.jpg', 'mac-1'): ActivityOutcome.stopped,
          },
        ),
      )!;
      const filter = ActivityFilter(category: ActivityCategory.attention);
      final ops = all(filter);
      expect([for (final op in ops) op.id], [stopped, studio]);
      expect(ops.first.matched, 2);
      expect(store.files(circle, stopped, filter: filter).map((f) => f.name), [
        '2.jpg',
        '3.jpg',
      ]);
    });

    test('a text that was not sent needs attention too', () {
      final failed = store.put(
        circle,
        text('t2', at(8), outcome: ActivityOutcome.notSent),
      )!;
      expect(ids(const ActivityFilter(category: ActivityCategory.attention)), [
        failed,
        studio,
      ]);
    });

    test('search: trimmed, whatever the case, over the names of files', () {
      final ops = all(const ActivityFilter(query: '  lAkE '));
      expect([for (final op in ops) op.id], [lake]);
      expect(ops.single.matched, 1);
      expect(ops.single.fileCount, 3);
    });

    test('search finds letters that are not Latin, whatever the case', () {
      expect(ids(const ActivityFilter(query: 'поезд')), [inbound]);
    });

    test('search finds the original name and the saved one', () {
      expect(ids(const ActivityFilter(query: 'билеты (2)')), [inbound]);
      store.put(
        circle,
        received('r2', at(9), {'Train tickets.pdf': 'Renamed here.pdf'}),
      );
      expect(all(const ActivityFilter(query: 'train tickets')), hasLength(1));
      expect(all(const ActivityFilter(query: 'renamed here')), hasLength(1));
    });

    test('search by a device or a folder keeps the whole operation '
        'together', () {
      final byPeer = all(const ActivityFilter(query: 'ipad'));
      expect([for (final op in byPeer) op.id], [inbound, message, studio]);
      final byFolder = all(const ActivityFilter(query: 'road'));
      expect(byFolder.single.id, trip);
      expect(byFolder.single.matched, 2);
      expect(
        store.files(circle, trip, filter: const ActivityFilter(query: 'road')),
        hasLength(2),
      );
    });

    test('search, direction, peer and category work together', () {
      expect(
        ids(
          const ActivityFilter(
            direction: ActivityDirection.sent,
            peer: 'mac-1',
            category: ActivityCategory.documents,
            query: 'notes',
          ),
        ),
        [studio],
      );
      expect(
        ids(
          const ActivityFilter(
            direction: ActivityDirection.received,
            query: 'notes',
          ),
        ),
        isEmpty,
      );
    });

    test('a query that matches nothing gives nothing, and the records '
        'are still there', () {
      expect(all(const ActivityFilter(query: 'zzz')), isEmpty);
      expect(store.count(circle), 6);
    });

    test('a query is no pattern: its signs are letters like any other', () {
      expect(all(const ActivityFilter(query: '%')), isEmpty);
      expect(all(const ActivityFilter(query: '_')), isEmpty);
    });

    test('the times of everything that matches, for the totals of the '
        'days', () {
      expect(
        store.times(
          circle,
          const ActivityFilter(direction: ActivityDirection.sent),
        ),
        [at(5), at(2), at(1)],
      );
      expect(store.times(circle), hasLength(6));
    });

    test('the peers that stand in the history, each under its last name', () {
      store.put(
        circle,
        sent(
          'late',
          at(20),
          ['x.txt'],
          to: [const ActivityPeer('mac-1', 'Work Mac')],
        ),
      );
      expect(store.peers(circle), [
        const ActivityPeer('mac-1', 'Work Mac'),
        pad,
        const ActivityPeer('studio-1', 'Studio'),
      ]);
      // The record of then keeps the name of then.
      expect(store.op(circle, lake)!.peers, [mac]);
    });
  });

  group('What is unfinished, for a retry', () {
    test('only the pairs of file and peer that did not get there', () {
      final id = store.put(
        circle,
        sent(
          'k',
          at(1),
          ['a.txt', 'b.txt'],
          to: [mac, pad],
          outcomes: {
            ('a.txt', 'pad-1'): ActivityOutcome.notSent,
            ('b.txt', 'mac-1'): ActivityOutcome.alreadyThere,
            ('b.txt', 'pad-1'): ActivityOutcome.stopped,
          },
        ),
      )!;
      final pairs = store.unfinished(circle, id);
      expect(
        [
          for (final p in pairs)
            (p.file.name, p.outcome.peer.id, p.outcome.outcome),
        ],
        [
          ('a.txt', 'pad-1', ActivityOutcome.notSent),
          ('b.txt', 'pad-1', ActivityOutcome.stopped),
        ],
      );
    });

    test('nothing for an operation that all went, for a text and for what '
        'was received', () {
      final ok = store.put(circle, sent('k', at(1), ['a.txt']))!;
      final message = store.put(
        circle,
        text('t', at(2), outcome: ActivityOutcome.notSent),
      )!;
      expect(store.unfinished(circle, ok), isEmpty);
      expect(store.unfinished(circle, message), isEmpty);
    });

    test('a retry names the operation it tries again', () {
      final first = store.put(
        circle,
        sent(
          'k',
          at(1),
          ['a.txt'],
          outcomes: {('a.txt', 'mac-1'): ActivityOutcome.notSent},
        ),
      )!;
      final second = store.put(
        circle,
        sent('k2', at(2), ['a.txt'], retryOf: first),
      )!;
      expect(second, isNot(first));
      expect(store.op(circle, second)!.retryOf, first);
      expect(store.op(circle, first)!.result, ActivityResult.failed);
    });
  });

  group('How much is kept', () {
    test('the newest operations, and what is older goes with its files', () {
      for (var i = 0; i < 6; i++) {
        store.put(circle, sent('k$i', at(i), ['f$i.txt']), keep: 4);
      }
      expect([for (final op in all()) op.at.minute], [5, 4, 3, 2]);
      final db = local.database;
      expect(
        db.select('SELECT COUNT(*) AS n FROM activity_files').single['n'],
        4,
      );
      expect(
        db.select('SELECT COUNT(*) AS n FROM activity_outcomes').single['n'],
        4,
      );
    });

    test('the limit is 2,000 operations', () {
      expect(kActivityKeep, 2000);
    });
  });

  group('Clearing', () {
    test('takes every record, and nothing else of the database', () {
      store.put(circle, sent('a', at(1), ['a.txt']));
      store.put(other, sent('b', at(2), ['b.txt']));
      local.setOrder(circle, ['mac-1', 'pad-1']);
      local.saw(circle, id: 'mac-1', name: 'MacBook Pro', at: at(0));
      local.database.execute(
        'INSERT INTO sync_arrived (circle, path) VALUES (?, ?)',
        [circle, '/in/a.png'],
      );
      store.clear();
      for (final table in kActivityTables) {
        expect(
          local.database.select('SELECT COUNT(*) AS n FROM $table').single['n'],
          0,
          reason: table,
        );
      }
      expect(local.order(circle), ['mac-1', 'pad-1']);
      expect(local.devices(circle), hasLength(1));
      expect(local.sync.arrived(circle), {'/in/a.png'});
    });

    test('a clearing that fails leaves every record, and says so', () {
      final id = store.put(circle, sent('a', at(1), ['a.txt']))!;
      store.failNextWrite();
      expect(store.clear, throwsStateError);
      expect(store.count(circle), 1);
      expect(store.files(circle, id), hasLength(1));
      expect(store.outcomes(circle, id), hasLength(1));
    });

    test('a write from before the clearing is not put back; one from '
        'after it is a new record', () {
      final before = store.generation;
      store.put(circle, sent('a', at(1), ['a.txt']));
      store.clear();
      expect(
        store.put(circle, sent('late', at(2), ['b.txt']), generation: before),
        isNull,
      );
      expect(store.count(circle), 0);
      final now = store.put(
        circle,
        sent('a', at(3), ['a.txt']),
        generation: store.generation,
      );
      expect(now, isNotNull);
      expect(store.count(circle), 1);
    });
  });

  group('Leaving a circle', () {
    test('the records of the circles that were left go; forgetting one '
        'device keeps its records', () {
      final kept = store.put(circle, sent('a', at(1), ['a.txt']))!;
      store.put(other, sent('b', at(2), ['b.txt']));
      local.forget(circle, 'mac-1');
      expect(store.op(circle, kept)!.peers, [mac]);
      local.keepOnly(circle);
      expect(store.count(circle), 1);
      expect(store.count(other), 0);
      expect(
        local.database
            .select('SELECT COUNT(*) AS n FROM activity_files')
            .single['n'],
        1,
      );
      local.keepOnly(null);
      expect(store.count(circle), 0);
      expect(
        local.database
            .select('SELECT COUNT(*) AS n FROM activity_outcomes')
            .single['n'],
        0,
      );
    });
  });
}
