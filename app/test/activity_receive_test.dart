import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity.dart';
import 'package:screensync/src/activity_recording.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/known_devices.dart';
import 'package:screensync/src/local_store.dart';
import 'package:screensync/src/settings.dart';

import 'fakes.dart';
import 'store_helpers.dart';
import 'tls_helpers.dart';

/// What Activity keeps of what arrives on this device by hand: one
/// record for each request, written when it is over, and one for a
/// request the user declined.
void main() {
  late Directory tmp;
  late Directory folder;
  late SettingsStore store;
  late FakeShell shell;
  late LocalStore local;
  late Activity activity;
  late DateTime clock;
  AppController? controller;

  Future<(AppController, Phone)> started({bool askFirst = false}) async {
    final known = KnownDevices(store: local);
    final c = controller = AppController(
      progressEvery: Duration.zero,
      store: store,
      shell: shell,
      loginItem: null,
      secret: 't0k',
      port: 0,
      address: InternetAddress.loopbackIPv4,
      announcer: FakeAnnouncer(),
      now: () => clock,
      log: (_) {},
      known: known,
    );
    // As the app's start-up makes it: on the database of the known
    // devices, for the circle the app is in.
    activity = attachActivity(c, known, now: () => clock);
    expect(c.activity, same(activity));
    await c.start();
    if (askFirst) await c.setAskFirst(true);
    return (c, Phone(c.listeningPort!));
  }

  List<ActivityOp> ops() => activity.page()!.ops;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('activity_receive_test');
    folder = Directory('${tmp.path}/in');
    store = SettingsStore(
      File('${tmp.path}/support/settings.json'),
      defaultFolder: folder.path,
      defaultName: () async => "Jordan's MacBook Pro",
      newId: () => 'mac1',
    );
    store.file.parent.createSync(recursive: true);
    store.file.writeAsStringSync(jsonEncode({'key': testKey.encode()}));
    shell = FakeShell();
    local = memoryStore();
    clock = DateTime.utc(2026, 12, 15, 9, 12);
  });

  tearDown(() async {
    await controller?.close();
    controller = null;
    activity.dispose();
    tmp.deleteSync(recursive: true);
  });

  test('files that arrive are one record when the request is over: who '
      'sent them, each file, and where it is', () async {
    final (_, phone) = await started();
    final id =
        (await phone.offer(
              2,
              7,
              files: {'Amalfi coast.jpg': 3, 'Train tickets.pdf': 4},
            ))['id']
            as String;
    expect(await phone.put('Amalfi coast.jpg', [1, 2, 3], id, file: 0), 200);
    expect(ops(), isEmpty, reason: 'still arriving');
    expect(
      await phone.put('Train tickets.pdf', [1, 2, 3, 4], id, file: 1),
      200,
    );
    await phone.done(id);
    await eventually(() => ops().isNotEmpty);
    final op = ops().single;
    expect(op.direction, ActivityDirection.received);
    expect(op.kind, ActivityKind.files);
    expect(op.result, ActivityResult.done);
    expect(op.at, clock);
    expect(op.peers, const [ActivityPeer('p1', 'Phone')]);
    expect(op.fileCount, 2);
    expect(op.bytes, 7);
    final files = activity.files(op.id);
    expect(
      [for (final f in files) f.shownName],
      ['Amalfi coast.jpg', 'Train tickets.pdf'],
    );
    expect(files.first.localPath, '${folder.path}/Amalfi coast.jpg');
    expect(activity.fileState(files.first), ActivityFileState.here);
    expect(
      [for (final o in activity.outcomes(op.id)) o.outcome],
      [ActivityOutcome.received, ActivityOutcome.received],
    );
  });

  test('a file whose name was taken is recorded under the name it got, '
      'with the name it was sent under', () async {
    final (_, phone) = await started();
    folder.createSync(recursive: true);
    File('${folder.path}/Train tickets.pdf').writeAsStringSync('older');
    final id =
        (await phone.offer(1, 4, files: {'Train tickets.pdf': 4}))['id']
            as String;
    expect(
      await phone.put('Train tickets.pdf', [1, 2, 3, 4], id, file: 0),
      200,
    );
    await phone.done(id);
    await eventually(() => ops().isNotEmpty);
    final file = activity.files(ops().single.id).single;
    expect(file.name, 'Train tickets.pdf');
    expect(file.localName, 'Train tickets (2).pdf');
    expect(file.renamed, isTrue);
    expect(file.localPath, '${folder.path}/Train tickets (2).pdf');
    // Both are kept: nothing was replaced.
    expect(
      File('${folder.path}/Train tickets.pdf').readAsStringSync(),
      'older',
    );
  });

  test('a folder that arrives is a folder, each file where it was '
      'saved', () async {
    final (_, phone) = await started();
    folder.createSync(recursive: true);
    Directory('${folder.path}/Trip').createSync();
    final id =
        (await phone.offer(
              2,
              2,
              files: {'a.jpg': 1, 'b.jpg': 1},
              folders: {'a.jpg': 'Trip/Day 1', 'b.jpg': 'Trip/Day 2'},
            ))['id']
            as String;
    expect(
      await phone.put('a.jpg', [1], id, file: 0, folder: 'Trip/Day 1'),
      200,
    );
    expect(
      await phone.put('b.jpg', [1], id, file: 1, folder: 'Trip/Day 2'),
      200,
    );
    await phone.done(id);
    await eventually(() => ops().isNotEmpty);
    final op = ops().single;
    expect(op.kind, ActivityKind.folder);
    // A second "Trip" is "Trip (2)": the name it has here.
    expect(op.folder, 'Trip (2)');
    final files = activity.files(op.id);
    expect(
      [for (final f in files) f.folder],
      ['Trip (2)/Day 1', 'Trip (2)/Day 2'],
    );
    expect(files.first.localPath, '${folder.path}/Trip (2)/Day 1/a.jpg');
  });

  test('a request that ends with a file missing: what came is received, '
      'the rest is not saved', () async {
    final (_, phone) = await started();
    final id =
        (await phone.offer(2, 2, files: {'a.jpg': 1, 'b.jpg': 1}))['id']
            as String;
    expect(await phone.put('a.jpg', [1], id, file: 0), 200);
    await phone.done(id);
    await eventually(() => ops().isNotEmpty);
    final op = ops().single;
    expect(op.result, ActivityResult.partial);
    expect(
      {for (final o in activity.outcomes(op.id)) o.item: o.outcome},
      {'0': ActivityOutcome.received, '1': ActivityOutcome.notSaved},
    );
    final missing = activity.files(op.id).last;
    expect(missing.name, 'b.jpg');
    expect(missing.localPath, isNull);
    // What was received is not something to send again from here.
    expect(activity.unfinished(op.id), isEmpty);
  });

  test('stopped here: what was saved stays received, the rest is '
      'stopped', () async {
    final (c, phone) = await started();
    final id =
        (await phone.offer(2, 2, files: {'a.jpg': 1, 'b.jpg': 1}))['id']
            as String;
    expect(await phone.put('a.jpg', [1], id, file: 0), 200);
    await eventually(() => c.incoming != null);
    c.cancelReceiving();
    await eventually(() => ops().isNotEmpty);
    final op = ops().single;
    expect(op.result, ActivityResult.stopped);
    expect(
      {for (final o in activity.outcomes(op.id)) o.item: o.outcome},
      {'0': ActivityOutcome.received, '1': ActivityOutcome.stopped},
    );
    expect(File('${folder.path}/a.jpg').existsSync(), isTrue);
  });

  test('Decline is recorded when the user says it, with what was '
      'offered; no file is saved', () async {
    final (_, phone) = await started(askFirst: true);
    final id =
        (await phone.offer(1, 4, files: {'City guide.pdf': 4}))['id'] as String;
    await eventually(() => shell.askOpen);
    expect(ops(), isEmpty);
    shell.answer(false);
    await eventually(() => ops().isNotEmpty);
    expect(await phone.state(id), 'declined');
    final op = ops().single;
    expect(op.direction, ActivityDirection.received);
    expect(op.result, ActivityResult.declined);
    final file = activity.files(op.id).single;
    expect(file.name, 'City guide.pdf');
    expect(file.localPath, isNull);
    expect(activity.outcomes(op.id).single.outcome, ActivityOutcome.declined);
    expect(folder.existsSync() ? folder.listSync() : const [], isEmpty);
  });

  test('a request the sender gave up while the question was open is no '
      'decline: nothing is recorded', () async {
    final (_, phone) = await started(askFirst: true);
    final id = (await phone.offer(1, 4, files: {'a.pdf': 4}))['id'] as String;
    await eventually(() => shell.askOpen);
    await phone.done(id);
    await eventually(() => shell.calls.contains('closeAsk'));
    await pumpEventQueue(times: 50);
    expect(ops(), isEmpty);
  });

  test('Save, then the files: one record, as without the question', () async {
    final (_, phone) = await started(askFirst: true);
    final id = (await phone.offer(1, 1, files: {'a.jpg': 1}))['id'] as String;
    await eventually(() => shell.askOpen);
    shell.answer(true);
    await pumpEventQueue();
    expect(await phone.state(id), 'accepted');
    expect(await phone.put('a.jpg', [1], id, file: 0), 200);
    await phone.done(id);
    await eventually(() => ops().isNotEmpty);
    expect(ops().single.result, ActivityResult.done);
  });

  test(
    'a sender that lists no files: only what is known is recorded',
    () async {
      final (_, phone) = await started();
      final id = (await phone.offer(2, 2))['id'] as String;
      expect(await phone.put('a.jpg', [1], id), 200);
      await phone.done(id);
      await eventually(() => ops().isNotEmpty);
      final op = ops().single;
      // One file is known, and no second one is made up from the count.
      final file = activity.files(op.id).single;
      expect(file.localName, 'a.jpg');
      expect(file.name, isNull);
      expect(activity.outcomes(op.id).single.outcome, ActivityOutcome.received);
    },
  );

  test('a text that arrives: that it came, from whom and when; nothing '
      'of what it said, anywhere in the database', () async {
    final (_, phone) = await started();
    const secret = 'walrus-9931 behind the shed';
    final id =
        (await phone.offer(1, secret.length, kind: 'text'))['id'] as String;
    await phone.put('Text 2026-12-15 09.12.00.txt', secret.codeUnits, id);
    await eventually(() => ops().isNotEmpty);
    await phone.done(id);
    await pumpEventQueue(times: 30);
    final op = ops().single;
    expect(op.kind, ActivityKind.text);
    expect(op.direction, ActivityDirection.received);
    expect(op.result, ActivityResult.done);
    expect(op.fileCount, 0);
    expect(activity.files(op.id), isEmpty);
    expect(activity.outcomes(op.id).single.outcome, ActivityOutcome.received);
    final everything = [
      for (final table in const [
        'activity_ops',
        'activity_files',
        'activity_outcomes',
      ])
        for (final row in local.database.select('SELECT * FROM $table'))
          row.values.join('|'),
    ].join('\n');
    for (final word in ['walrus', '9931', 'shed', '.txt', 'Text 2026']) {
      expect(everything, isNot(contains(word)), reason: word);
    }
  });

  test('two requests in a row from the same device are two records', () async {
    final (_, phone) = await started();
    for (var i = 0; i < 2; i++) {
      final id = (await phone.offer(1, 1, files: {'a.jpg': 1}))['id'] as String;
      expect(await phone.put('a.jpg', [1], id, file: 0), 200);
      await phone.done(id);
      await eventually(() => ops().length == i + 1);
    }
    expect(
      [for (final op in ops()) activity.files(op.id).single.localName],
      ['a (2).jpg', 'a.jpg'],
    );
  });

  test('a history that cannot be written does not keep a file from '
      'being saved', () async {
    final (c, phone) = await started();
    local.activity.failNextWrite();
    final id = (await phone.offer(1, 1, files: {'a.jpg': 1}))['id'] as String;
    expect(await phone.put('a.jpg', [1], id, file: 0), 200);
    await phone.done(id);
    await eventually(() => c.lastArrival != null);
    expect(c.lastArrival!.ok, isTrue);
    expect(File('${folder.path}/a.jpg').existsSync(), isTrue);
    expect(ops(), isEmpty);
  });

  test('the app stops listening while files arrive: the request is '
      'recorded once, with what was saved', () async {
    final (c, phone) = await started();
    final id =
        (await phone.offer(2, 2, files: {'a.jpg': 1, 'b.jpg': 1}))['id']
            as String;
    expect(await phone.put('a.jpg', [1], id, file: 0), 200);
    await eventually(() => c.incoming != null);
    await c.suspend();
    await pumpEventQueue(times: 30);
    final op = ops().single;
    expect(op.result, ActivityResult.partial);
    expect(op.count(ActivityOutcome.received), 1);
    expect(op.count(ActivityOutcome.notSaved), 1);
  });

  test('Show photo thumbnails is the user\'s to turn off, is saved, and '
      'clearing the history leaves it as it is', () async {
    final (c, _) = await started();
    expect(c.settings.activityThumbnails, isTrue);
    await c.setActivityThumbnails(false);
    expect((await store.load()).activityThumbnails, isFalse);
    expect(activity.clear(), isTrue);
    expect(c.settings.activityThumbnails, isFalse);
    expect((await store.load()).activityThumbnails, isFalse);
  });

  test('a new key: the history of the circle before is gone, and '
      'whoever listens is told', () async {
    final (c, phone) = await started();
    final id = (await phone.offer(1, 1, files: {'a.jpg': 1}))['id'] as String;
    expect(await phone.put('a.jpg', [1], id, file: 0), 200);
    await phone.done(id);
    await eventually(() => ops().isNotEmpty);
    var told = 0;
    activity.addListener(() => told++);
    await c.startOver();
    expect(told, greaterThan(0));
    expect(ops(), isEmpty);
    // The file that was received stays.
    expect(File('${folder.path}/a.jpg').existsSync(), isTrue);
  });
}
