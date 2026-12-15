import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity.dart';
import 'package:screensync/src/local_store.dart';

import 'store_helpers.dart';

const mac = ActivityPeer('mac-1', 'MacBook Pro');
const pad = ActivityPeer('pad-1', 'iPad');

ActivityDraft sent(
  String key,
  DateTime when, {
  List<String> names = const ['a.txt'],
  List<ActivityPeer> to = const [mac],
  ActivityOutcome outcome = ActivityOutcome.delivered,
  String? path,
}) => ActivityDraft(
  key: key,
  at: when,
  direction: ActivityDirection.sent,
  kind: ActivityKind.files,
  files: [
    for (final (i, name) in names.indexed)
      ActivityDraftFile(
        item: '$i',
        place: i,
        name: name,
        localName: name,
        localPath: path,
      ),
  ],
  outcomes: [
    for (var i = 0; i < names.length; i++)
      for (final peer in to)
        ActivityDraftOutcome(item: '$i', peer: peer, outcome: outcome),
  ],
);

/// A zone that is two hours ahead of UTC until 2026-10-25 01:00 UTC and
/// one hour after it, as Central Europe was: a day there has 25 hours.
DateTime europe(DateTime utc) {
  final change = DateTime.utc(2026, 10, 25, 1);
  return utc.add(Duration(hours: utc.isBefore(change) ? 2 : 1));
}

void main() {
  late LocalStore local;
  String? circle;
  late DateTime clock;
  late List<String> log;
  late Set<String> onDisk;

  Activity make({DateTime Function(DateTime utc)? localOf}) {
    final activity = Activity(
      store: local.activity,
      circle: () => circle,
      now: () => clock,
      localOf: localOf ?? (utc) => utc,
      exists: onDisk.contains,
      log: log.add,
    );
    addTearDown(activity.dispose);
    return activity;
  }

  setUp(() {
    local = memoryStore();
    circle = 'aaaaaaaaaaaaaaaa';
    clock = DateTime.utc(2026, 12, 15, 10, 32);
    log = [];
    onDisk = {};
  });

  test('the time of day of a record is the clock\'s where the device is', () {
    final activity = make(localOf: europe);
    expect(
      activity.localOf(DateTime.utc(2026, 12, 15, 9, 12)),
      DateTime.utc(2026, 12, 15, 10, 12),
    );
    expect(
      activity.localOf(DateTime.utc(2026, 7, 1, 23, 30)),
      DateTime.utc(2026, 7, 2, 1, 30),
    );
  });

  group('Recording', () {
    test('writes the operation and tells whoever listens, once', () {
      final activity = make();
      var told = 0;
      activity.addListener(() => told++);
      final id = activity.record(sent('k', clock));
      expect(id, isNotNull);
      expect(told, 1);
      expect(activity.page()!.ops.single.id, id);
      expect(activity.isEmpty, isFalse);
    });

    test('the same end told twice is one record', () {
      final activity = make();
      final a = activity.record(sent('k', clock));
      final b = activity.record(sent('k', clock));
      expect(b, a);
      expect(activity.page()!.ops, hasLength(1));
    });

    test('without a circle, or without a database, nothing is written and '
        'nothing fails', () {
      circle = null;
      final activity = make();
      expect(activity.record(sent('k', clock)), isNull);
      expect(activity.available, isFalse);
      final none = Activity(store: null, circle: () => 'x', log: log.add);
      addTearDown(none.dispose);
      expect(none.record(sent('k', clock)), isNull);
      expect(none.page(), isNull);
      expect(none.available, isFalse);
      expect(none.clear(), isFalse);
    });

    test('a write that fails is said in the log without a name, and the '
        'caller goes on', () {
      final activity = make();
      local.activity.failNextWrite();
      expect(
        activity.record(sent('k', clock, names: ['Secret plan.pdf'])),
        isNull,
      );
      expect(log.single, contains('activity'));
      expect(log.single, isNot(contains('Secret')));
      expect(log.single, isNot(contains('MacBook')));
      // The next one is written as ever.
      expect(activity.record(sent('k2', clock)), isNotNull);
    });

    test('a database that is gone does not stop anything', () {
      final activity = make();
      local.close();
      expect(activity.record(sent('k', clock)), isNull);
      expect(activity.page(), isNull);
      expect(activity.failed, isTrue);
      expect(activity.days(), isEmpty);
      expect(activity.clear(), isFalse);
    });

    test('every key is another', () {
      expect({for (var i = 0; i < 200; i++) newActivityKey()}, hasLength(200));
    });
  });

  group('Reading', () {
    test('is of this circle only', () {
      final activity = make();
      activity.record(sent('k', clock));
      circle = 'bbbbbbbbbbbbbbbb';
      expect(activity.page()!.ops, isEmpty);
      expect(activity.isEmpty, isTrue);
      expect(activity.peers(), isEmpty);
    });

    test('the files and outcomes of an operation, and the operation by '
        'its id', () {
      final activity = make();
      final id = activity.record(sent('k', clock, to: [mac, pad]))!;
      expect(activity.op(id)!.peers, [mac, pad]);
      expect(activity.files(id).single.name, 'a.txt');
      expect(activity.outcomes(id, item: '0'), hasLength(2));
      expect(activity.peers(), [mac, pad]);
      expect(activity.op(id + 1), isNull);
    });

    test('says that the circle changed', () {
      final activity = make();
      var told = 0;
      activity.addListener(() => told++);
      activity.circleChanged();
      expect(told, 1);
    });
  });

  group('Days', () {
    test('today, yesterday and earlier, by the clock that was given', () {
      final activity = make();
      activity.record(sent('a', DateTime.utc(2026, 12, 15, 10, 24)));
      activity.record(sent('b', DateTime.utc(2026, 12, 15, 9, 12)));
      activity.record(sent('c', DateTime.utc(2026, 12, 14, 21, 8)));
      activity.record(sent('d', DateTime.utc(2026, 12, 13, 17, 24)));
      activity.record(sent('e', DateTime.utc(2025, 12, 31, 23, 59)));
      final days = activity.days();
      expect([for (final d in days) d.transfers], [2, 1, 1, 1]);
      expect(
        [for (final d in days) d.kind],
        [
          ActivityDayKind.today,
          ActivityDayKind.yesterday,
          ActivityDayKind.earlier,
          ActivityDayKind.earlier,
        ],
      );
      expect(days[2].date, DateTime.utc(2026, 12, 13));
      expect(days[2].thisYear, isTrue);
      expect(days[3].thisYear, isFalse);
      // The next day, the same records are a day older.
      clock = DateTime.utc(2026, 12, 16, 0, 1);
      expect(activity.days().first.kind, ActivityDayKind.yesterday);
    });

    test('the totals are of everything that matches, not of a page', () {
      final activity = make();
      for (var i = 0; i < 120; i++) {
        activity.record(sent('k$i', DateTime.utc(2026, 12, 15, 1, 0, i)));
      }
      activity.record(
        sent('other', DateTime.utc(2026, 12, 15, 2), names: ['Lake.jpg']),
      );
      expect(activity.page(limit: 10)!.ops, hasLength(10));
      expect(activity.days().single.transfers, 121);
      expect(
        activity.days(const ActivityFilter(query: 'lake')).single.transfers,
        1,
      );
    });

    test('a day is a day where the device is: midnight there, not in UTC', () {
      final activity = make(localOf: europe);
      // 23:30 UTC on the 14th of December is 00:30 on the 15th there.
      final late = sent('a', DateTime.utc(2026, 12, 14, 23, 30));
      activity.record(late);
      expect(activity.dayOf(late.at).date, DateTime.utc(2026, 12, 15));
      expect(activity.dayOf(late.at).kind, ActivityDayKind.today);
    });

    test('the night the clocks go back, the day has 25 hours and is still '
        'one day', () {
      clock = DateTime.utc(2026, 10, 25, 20);
      final activity = make(localOf: europe);
      // 00:30 local (22:30 UTC the day before) and 23:30 local (22:30 UTC).
      activity.record(sent('first', DateTime.utc(2026, 10, 24, 22, 30)));
      activity.record(sent('twice', DateTime.utc(2026, 10, 25, 0, 30)));
      activity.record(sent('again', DateTime.utc(2026, 10, 25, 1, 30)));
      activity.record(sent('last', DateTime.utc(2026, 10, 25, 22, 30)));
      activity.record(sent('before', DateTime.utc(2026, 10, 24, 21, 30)));
      final days = activity.days();
      expect(
        [for (final d in days) (d.date.day, d.transfers)],
        [(25, 4), (24, 1)],
      );
      expect(days.first.kind, ActivityDayKind.today);
      expect(days.last.kind, ActivityDayKind.yesterday);
    });

    test('yesterday is the day before on the calendar, across a month and '
        'a year', () {
      clock = DateTime.utc(2027, 1, 1, 0, 5);
      final activity = make();
      final day = activity.dayOf(DateTime.utc(2026, 12, 31, 23, 50));
      expect(day.kind, ActivityDayKind.yesterday);
      expect(day.thisYear, isFalse);
    });
  });

  group('Whether a recorded file is still here', () {
    test('here, gone, or never known where', () {
      final activity = make();
      onDisk.add('/in/a.txt');
      final here = activity.record(sent('a', clock, path: '/in/a.txt'))!;
      final gone = activity.record(sent('b', clock, path: '/in/b.txt'))!;
      final none = activity.record(sent('c', clock))!;
      expect(
        activity.fileState(activity.files(here).single),
        ActivityFileState.here,
      );
      expect(
        activity.fileState(activity.files(gone).single),
        ActivityFileState.gone,
      );
      expect(
        activity.fileState(activity.files(none).single),
        ActivityFileState.unknown,
      );
      // Looked at each time: nothing is kept of the answer.
      onDisk.remove('/in/a.txt');
      expect(
        activity.fileState(activity.files(here).single),
        ActivityFileState.gone,
      );
    });
  });

  group('A retry', () {
    test('is offered for the pairs that did not get there, and not to a '
        'device that was forgotten', () {
      final activity = make();
      final id = activity.record(
        sent('k', clock, to: [mac, pad], outcome: ActivityOutcome.notSent),
      )!;
      expect(activity.unfinished(id), hasLength(2));
      final still = activity.unfinished(id, known: (id) => id == 'pad-1');
      expect(still.single.outcome.peer, pad);
    });
  });

  group('Clearing', () {
    test('empties the history and tells whoever listens', () {
      final activity = make();
      activity.record(sent('k', clock));
      var told = 0;
      activity.addListener(() => told++);
      expect(activity.clear(), isTrue);
      expect(told, 1);
      expect(activity.isEmpty, isTrue);
    });

    test('when it fails the records stay and the caller is told', () {
      final activity = make();
      activity.record(sent('k', clock));
      local.activity.failNextWrite();
      expect(activity.clear(), isFalse);
      expect(activity.isEmpty, isFalse);
      expect(activity.page()!.ops, hasLength(1));
    });

    test('an end that was seen before the clearing is not written after '
        'it', () {
      final activity = make();
      final seen = activity.generation;
      activity.clear();
      expect(activity.record(sent('late', clock), generation: seen), isNull);
      expect(activity.isEmpty, isTrue);
    });

    test('the same job ending once more after the clearing is a new '
        'record', () {
      final activity = make();
      final first = activity.record(sent('k', clock));
      activity.clear();
      final second = activity.record(sent('k', clock));
      expect(second, isNotNull);
      expect(second, isNot(first));
      expect(activity.page()!.ops, hasLength(1));
    });
  });
}
