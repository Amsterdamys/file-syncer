import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity.dart';
import 'package:screensync/src/activity_recording.dart';
import 'package:screensync/src/local_store.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'store_helpers.dart';

/// The recorder of what arrives by hand, told by hand what a receiver
/// would tell: the orders and repeats that are hard to get from a real
/// one.
void main() {
  const pad = Peer(id: 'pad-1', name: 'iPad');
  late LocalStore local;
  late Activity activity;
  late ArrivalRecorder recorder;
  late DateTime clock;
  final folder = Directory('/in');

  Offer offer(String id, List<OfferFile> files, {int? count}) => Offer(
    id: id,
    count: count ?? files.length,
    bytes: files.fold(0, (all, f) => all + f.bytes),
    kind: OfferKind.files,
    from: pad,
    files: files,
  );

  setUp(() {
    local = memoryStore();
    clock = DateTime.utc(2026, 12, 15, 9, 12);
    activity = Activity(
      store: local.activity,
      circle: () => 'aaaaaaaaaaaaaaaa',
      now: () => clock,
    );
    addTearDown(activity.dispose);
    recorder = ArrivalRecorder(() => activity, () => clock);
  });

  List<ActivityOp> ops() => activity.page()!.ops;

  Map<String, ActivityOutcome> outcomes(int op) => {
    for (final o in activity.outcomes(op)) o.item: o.outcome,
  };

  test('an end that is told twice is one record', () {
    recorder
      ..offered(offer('r1', const [OfferFile('a.jpg', 1)]))
      ..accepted('r1')
      ..saved('r1', 0, 1, 'a.jpg')
      ..finished('r1', folder, ['a.jpg'])
      ..finished('r1', folder, ['a.jpg']);
    expect(ops(), hasLength(1));
  });

  test('the files are saved in another order than they were listed in: '
      'each keeps its own name and place', () {
    recorder
      ..offered(
        offer('r1', const [OfferFile('a.jpg', 1), OfferFile('b.jpg', 2)]),
      )
      ..accepted('r1')
      ..saved('r1', 1, 1, 'b (2).jpg')
      ..saved('r1', 0, 2, 'a.jpg')
      ..finished('r1', folder, ['b (2).jpg', 'a.jpg']);
    final files = activity.files(ops().single.id);
    expect(
      [for (final f in files) (f.name, f.localName, f.localPath)],
      [
        ('a.jpg', 'a.jpg', '/in/a.jpg'),
        ('b.jpg', 'b (2).jpg', '/in/b (2).jpg'),
      ],
    );
  });

  test('a file that broke off and came again is received', () {
    recorder
      ..offered(offer('r1', const [OfferFile('a.jpg', 1)]))
      ..accepted('r1')
      ..arriving('r1', 0, 'a.jpg', 1)
      // Dropped: provisional, the sender tries the file again.
      ..arriving('r1', 0, 'a.jpg', 1)
      ..saved('r1', 0, 1, 'a.jpg')
      ..finished('r1', folder, ['a.jpg']);
    expect(outcomes(ops().single.id), {'0': ActivityOutcome.received});
  });

  test('a save that completed during the stop counts: the request ends '
      'with its name, and it is recorded as received', () {
    recorder
      ..offered(
        offer('r1', const [OfferFile('a.jpg', 1), OfferFile('b.jpg', 2)]),
      )
      ..accepted('r1')
      ..saved('r1', 0, 1, 'a.jpg')
      ..stoppedHere()
      // The second was past stopping; nothing told of it but the end.
      ..finished('r1', folder, ['a.jpg', 'b.jpg']);
    final op = ops().single;
    final files = activity.files(op.id);
    expect(files.where((f) => f.localName == 'b.jpg'), hasLength(1));
    expect(op.count(ActivityOutcome.received), 2);
    // The listed second file was never told as saved: it says stopped,
    // and nothing is guessed about which name is whose.
    expect(op.count(ActivityOutcome.stopped), 1);
    expect(op.result, ActivityResult.stopped);
  });

  test('nothing was listed and nothing came: the request itself says how '
      'it went, and no file is made up from its count', () {
    recorder
      ..offered(offer('r1', const [], count: 5))
      ..accepted('r1')
      ..finished('r1', folder, const []);
    final op = ops().single;
    expect(op.fileCount, 0);
    expect(activity.files(op.id), isEmpty);
    expect(outcomes(op.id), {'': ActivityOutcome.notSaved});
    expect(op.result, ActivityResult.notSaved);
    expect(op.kind, ActivityKind.files);
  });

  test('a question that was withdrawn and then closed is no decline', () {
    recorder
      ..offered(offer('r1', const [OfferFile('a.jpg', 1)]))
      ..withdrawn('r1')
      ..declined('r1');
    expect(ops(), isEmpty);
  });

  test('a decline is recorded once, and a later end of that request adds '
      'nothing', () {
    recorder
      ..offered(offer('r1', const [OfferFile('a.jpg', 1)]))
      ..declined('r1')
      ..declined('r1')
      ..finished('r1', folder, const []);
    expect(ops().single.result, ActivityResult.declined);
  });

  test('the app stops listening: an open question is no decline, and a '
      'request that was arriving is recorded with why', () {
    recorder
      ..offered(offer('asked', const [OfferFile('q.jpg', 1)]))
      ..offered(
        offer('going', const [OfferFile('a.jpg', 1), OfferFile('b.jpg', 2)]),
      )
      ..accepted('going')
      ..saved('going', 0, 1, 'a.jpg')
      ..cutOff('/in')
      ..declined('asked')
      ..finished('going', folder, ['a.jpg']);
    final op = ops().single;
    expect(outcomes(op.id), {
      '0': ActivityOutcome.received,
      '1': ActivityOutcome.notSaved,
    });
    expect(activity.outcomes(op.id).last.why, ActivityWhy.cutOff);
    expect(activity.files(op.id).first.localPath, '/in/a.jpg');
  });

  test('a request that began before midnight and ended after it is one '
      'record, on the day it ended', () {
    clock = DateTime.utc(2026, 12, 14, 23, 59);
    recorder
      ..offered(
        offer('r1', const [OfferFile('a.jpg', 1), OfferFile('b.jpg', 1)]),
      )
      ..accepted('r1')
      ..saved('r1', 0, 1, 'a.jpg');
    clock = DateTime.utc(2026, 12, 15, 0, 2);
    recorder
      ..saved('r1', 1, 2, 'b.jpg')
      ..finished('r1', folder, ['a.jpg', 'b.jpg']);
    final op = ops().single;
    expect(op.at, clock);
    expect(op.fileCount, 2);
  });

  test('a text is a fact and nothing more', () {
    recorder.text(pad);
    final op = ops().single;
    expect(op.kind, ActivityKind.text);
    expect(op.peers, const [ActivityPeer('pad-1', 'iPad')]);
  });

  test('without a history nothing fails', () {
    final none = ArrivalRecorder(() => null, () => clock)
      ..offered(offer('r1', const [OfferFile('a.jpg', 1)]))
      ..accepted('r1')
      ..finished('r1', folder, const [])
      ..text(pad);
    none.cutOff('/in');
    expect(ops(), isEmpty);
  });

  group('A batch of an auto-sync folder that was copied', () {
    const mac = ActivityPeer('mac-1', 'MacBook Pro');
    SyncBatchFile file(String rel, {bool matched = false}) => SyncBatchFile(
      relPath: rel,
      bytes: 3,
      path: '/src/$rel',
      matched: matched,
      savedAs: matched ? null : rel,
    );

    test('with nothing confirmed, or only files that were there, is no '
        'record', () {
      ActivityDraft? of(List<SyncBatchFile> files) => syncBatchRecord(
        at: clock,
        to: mac,
        rule: '00000000000000c1',
        folderName: 'Screenshots',
        files: files,
      );
      expect(of(const []), isNull);
      expect(of([file('a.png', matched: true)]), isNull);
      expect(of([file('a.png'), file('b.png', matched: true)]), isNotNull);
    });
  });
}
