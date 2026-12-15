import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/duplicate_check.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/local_store.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync_protocol/protocol.dart';

import 'check_fakes.dart';
import 'fakes.dart';
import 'store_helpers.dart';

/// What Activity keeps of what this device sends: one record for each
/// **Send**, written when all of it is over.
void main() {
  late Directory tmp;
  late SettingsStore store;
  late AppController app;
  late LocalStore local;
  late Activity activity;
  late Map<String, FakeDevice> devices;
  late Set<String> onWifi;
  late DateTime clock;

  FakeDevice at(Uri base) =>
      devices.values.firstWhere((device) => device.base == base);

  FakeDevice add(FakeDevice device, {bool found = true}) {
    devices[device.id] = device;
    if (found) onWifi.add(device.id);
    device.away = !found;
    return device;
  }

  Future<SendController> build({
    bool checker = true,
    Duration waitFor = Duration.zero,
  }) async {
    app = AppController(
      store: store,
      shell: FakeShell(),
      loginItem: null,
      announcer: FakeAnnouncer(),
      secret: 't0k',
      port: 0,
      address: InternetAddress.loopbackIPv4,
      now: () => clock,
      log: (_) {},
    );
    await app.start();
    await app.startFirstDevice();
    activity = Activity(
      store: local.activity,
      circle: () => app.tag,
      now: () => clock,
    );
    app.activity = activity;
    final send = SendController(
      app: app,
      now: () => clock,
      browse: () => Stream.fromIterable([
        for (final id in onWifi)
          FoundDevice(
            peer: devices[id]!.peer,
            address: devices[id]!.base,
            checks: true,
          ),
      ]),
      runner: SendRunner(
        me: () => const Peer(id: 'me1', name: 'Pixel 8'),
        find: (id) async => onWifi.contains(id) ? devices[id]!.base : null,
        offer:
            (
              base, {
              required count,
              required bytes,
              required kind,
              required from,
              to,
              files = const [],
              plan,
              timeout = const Duration(seconds: 5),
            }) => at(base)
                .offer(count: count, bytes: bytes, files: files, plan: plan),
        check: (base, id) async => OfferState.accepted,
        done: (base, id) async => at(base).doneCalls.add(id),
        upload:
            (
              base,
              file,
              id, {
              index,
              sharing = 1,
              folder,
              onProgress,
              onSaved,
              cancel,
            }) => at(base).upload(
              file,
              id,
              folder: folder,
              onSaved: onSaved,
              cancel: cancel,
            ),
        retries: 0,
        pollEvery: const Duration(milliseconds: 2),
      ),
      tempDir: tmp,
      searchFor: const Duration(milliseconds: 30),
      waitFor: waitFor,
      retryEvery: const Duration(milliseconds: 5),
      lookEvery: const Duration(milliseconds: 10),
      checker: checker
          ? CheckNet(
              presence: (base, check, items) => at(base).presence(check, items),
              same: (base, check, items) => at(base).same(check, items),
              end: (base, check) async => at(base).ended.add(check),
              pollEvery: const Duration(milliseconds: 1),
            )
          : null,
    );
    addTearDown(() async {
      send.dispose();
      await app.close();
      activity.dispose();
    });
    await send.search();
    await app.setTargets([
      for (final device in devices.values)
        SavedDevice(id: device.id, name: device.name, address: device.base),
    ]);
    return send;
  }

  List<int> contentOf(String path) => List.filled(10 + path.length, 7);

  List<PickedFile> pick(List<String> paths, {bool temporary = false}) => [
    for (final path in paths)
      PickedFile(
        File('${tmp.path}/src/$path')
          ..createSync(recursive: true)
          ..writeAsBytesSync(contentOf(path)),
        folder: path.contains('/')
            ? path.substring(0, path.lastIndexOf('/'))
            : null,
        temporary: temporary,
      ),
  ];

  Future<void> reviewed(SendController send) => eventually(() {
    final check = send.shown?.check;
    return check == null || !check.checking;
  });

  Future<void> over(SendController send) =>
      eventually(() => send.shown?.phase == SendPhase.over);

  /// Sends [paths] through the review, and waits for the end.
  Future<void> sendAll(SendController send, List<PickedFile> picked) async {
    await send.prepare(picked);
    await reviewed(send);
    expect(send.confirmChecked(), Confirmed.sent);
    await over(send);
  }

  List<ActivityOp> ops() => activity.page()!.ops;

  Map<(String, String), ActivityOutcome> outcomesOf(int op) {
    final names = {for (final f in activity.files(op)) f.item: f.name!};
    return {
      for (final o in activity.outcomes(op))
        (names[o.item] ?? '', o.peer.id): o.outcome,
    };
  }

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('activity_send_test');
    store = SettingsStore(
      File('${tmp.path}/settings.json'),
      defaultFolder: '${tmp.path}/in',
      defaultName: () async => 'Pixel 8',
      newId: () => 'me1',
    );
    local = memoryStore();
    devices = {};
    onWifi = {};
    clock = DateTime.utc(2026, 12, 15, 10, 24);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('one Send to two devices is one record: each file once, and an '
      'outcome for each file and device', () async {
    add(FakeDevice('mac1', 'MacBook Pro'));
    add(FakeDevice('pad1', 'iPad'));
    final send = await build();
    expect(ops(), isEmpty);
    final picked = pick(['Lake Bled.jpg', 'Itinerary.pdf']);
    await sendAll(send, picked);
    final op = ops().single;
    expect(op.direction, ActivityDirection.sent);
    expect(op.kind, ActivityKind.files);
    expect(op.result, ActivityResult.done);
    expect(op.at, clock);
    expect(op.fileCount, 2);
    expect(op.peers, const [
      ActivityPeer('mac1', 'MacBook Pro'),
      ActivityPeer('pad1', 'iPad'),
    ]);
    final files = activity.files(op.id);
    expect([for (final f in files) f.name], ['Lake Bled.jpg', 'Itinerary.pdf']);
    expect(files.first.localPath, picked.first.file.path);
    expect(files.first.bytes, contentOf('Lake Bled.jpg').length);
    expect(outcomesOf(op.id), {
      ('Lake Bled.jpg', 'mac1'): ActivityOutcome.delivered,
      ('Lake Bled.jpg', 'pad1'): ActivityOutcome.delivered,
      ('Itinerary.pdf', 'mac1'): ActivityOutcome.delivered,
      ('Itinerary.pdf', 'pad1'): ActivityOutcome.delivered,
    });
    // What the device said it saved the file as.
    expect(activity.outcomes(op.id, item: '0').first.savedAs, 'Lake Bled.jpg');
  });

  test('nothing is in the history while the send is under way', () async {
    final mac = add(FakeDevice('mac1', 'MacBook Pro'))
      ..uploadHold = Completer<void>();
    final send = await build(checker: false);
    await send.prepare(pick(['a.txt']));
    expect(send.confirmChecked(), Confirmed.sent);
    await eventually(() => mac.plans.isNotEmpty);
    expect(ops(), isEmpty);
    mac.uploadHold!.complete();
    await over(send);
    expect(ops(), hasLength(1));
  });

  test(
    'the same files sent twice to the same device are two records',
    () async {
      add(FakeDevice('mac1', 'MacBook Pro'));
      final send = await build(checker: false);
      final picked = pick(['a.txt']);
      await sendAll(send, picked);
      await sendAll(send, picked);
      expect(ops(), hasLength(2));
      expect(ops().first.id, isNot(ops().last.id));
    },
  );

  test('a file that one of two devices did not get: delivered to one, '
      'not sent to the other, and only that pair is unfinished', () async {
    add(FakeDevice('mac1', 'MacBook Pro'));
    add(FakeDevice('pad1', 'iPad')).failing.add('Studio notes.docx');
    final send = await build();
    await sendAll(send, pick(['Studio notes.docx']));
    final op = ops().single;
    expect(op.result, ActivityResult.partial);
    expect(op.attention, isTrue);
    expect(outcomesOf(op.id), {
      ('Studio notes.docx', 'mac1'): ActivityOutcome.delivered,
      ('Studio notes.docx', 'pad1'): ActivityOutcome.notSent,
    });
    final pair = activity.unfinished(op.id).single;
    expect(pair.outcome.peer.id, 'pad1');
    expect(pair.file.name, 'Studio notes.docx');
  });

  test('sending the missing file again from the result is the same '
      'record, which then says how it stands', () async {
    add(FakeDevice('mac1', 'MacBook Pro')).failing.add('a.txt');
    final send = await build();
    await sendAll(send, pick(['a.txt', 'b.txt']));
    final first = ops().single;
    expect(first.result, ActivityResult.partial);
    clock = clock.add(const Duration(minutes: 3));
    await send.resend();
    final again = ops().single;
    expect(again.id, first.id);
    expect(again.result, ActivityResult.done);
    expect(again.at, clock);
    expect(activity.outcomes(again.id), hasLength(2));
  });

  test('history cleared between the end and a resend: the resend that '
      'ends makes a new record', () async {
    add(FakeDevice('mac1', 'MacBook Pro')).failing.add('a.txt');
    final send = await build();
    await sendAll(send, pick(['a.txt']));
    final first = ops().single.id;
    expect(activity.clear(), isTrue);
    expect(ops(), isEmpty);
    await send.resend();
    expect(ops().single.id, isNot(first));
    expect(ops().single.result, ActivityResult.done);
  });

  test('a file the device has already is "already there": a success, '
      'not sent, and not unfinished', () async {
    final mac = add(
      FakeDevice('mac1', 'MacBook Pro', {
        'Trail map.pdf': contentOf('Trail map.pdf'),
      }),
    );
    final send = await build();
    await sendAll(send, pick(['Pine trail.jpg', 'Trail map.pdf']));
    expect(mac.saved, ['Pine trail.jpg']);
    final op = ops().single;
    expect(op.result, ActivityResult.done);
    expect(outcomesOf(op.id), {
      ('Pine trail.jpg', 'mac1'): ActivityOutcome.delivered,
      ('Trail map.pdf', 'mac1'): ActivityOutcome.alreadyThere,
    });
    expect(op.count(ActivityOutcome.alreadyThere), 1);
    expect(activity.unfinished(op.id), isEmpty);
  });

  test('a copy the user asked for is marked, with the name it got '
      'there', () async {
    add(FakeDevice('mac1', 'MacBook Pro', {'a.pdf': contentOf('a.pdf')}));
    final send = await build();
    await send.prepare(pick(['a.pdf']));
    await reviewed(send);
    send.setCopies('mac1', true);
    expect(send.confirmChecked(), Confirmed.sent);
    await over(send);
    final outcome = activity.outcomes(ops().single.id).single;
    expect(outcome.outcome, ActivityOutcome.delivered);
    expect(outcome.copy, isTrue);
    expect(outcome.savedAs, 'a (2).pdf');
  });

  test('everything is everywhere already: nothing is sent and nothing is '
      'recorded', () async {
    add(FakeDevice('mac1', 'MacBook Pro', {'a.pdf': contentOf('a.pdf')}));
    final send = await build();
    await send.prepare(pick(['a.pdf']));
    await reviewed(send);
    expect(send.confirmChecked(), Confirmed.nothing);
    await pumpEventQueue();
    expect(ops(), isEmpty);
  });

  test('a list that is given up records nothing', () async {
    add(FakeDevice('mac1', 'MacBook Pro'));
    final send = await build();
    await send.prepare(pick(['a.pdf']));
    await reviewed(send);
    send.closeShown();
    await pumpEventQueue();
    expect(ops(), isEmpty);
  });

  test('declined there: the record says who declined', () async {
    add(FakeDevice('mac1', 'MacBook Pro')).offerState = OfferState.declined;
    final send = await build(checker: false);
    await sendAll(send, pick(['City guide.pdf']));
    final op = ops().single;
    expect(op.result, ActivityResult.declined);
    final outcome = activity.outcomes(op.id).single;
    expect(outcome.outcome, ActivityOutcome.declined);
    expect(outcome.peer.name, 'MacBook Pro');
  });

  test('a device that is not there: not sent, with why; never '
      '"declined"', () async {
    add(FakeDevice('mac1', 'MacBook Pro'), found: false);
    final send = await build(checker: false);
    await sendAll(send, pick(['Travel budget.docx']));
    final op = ops().single;
    expect(op.result, ActivityResult.failed);
    final outcome = activity.outcomes(op.id).single;
    expect(outcome.outcome, ActivityOutcome.notSent);
    expect(outcome.why, ActivityWhy.notFound);
  });

  test('stopped here: what was not delivered is stopped', () async {
    final mac = add(FakeDevice('mac1', 'MacBook Pro'))
      ..uploadHold = Completer<void>();
    final send = await build(checker: false);
    await send.prepare(pick(['1.jpg', '2.jpg']));
    expect(send.confirmChecked(), Confirmed.sent);
    await eventually(() => mac.plans.isNotEmpty);
    send.stopShown();
    await over(send);
    final op = ops().single;
    expect(op.result, ActivityResult.stopped);
    expect(op.count(ActivityOutcome.stopped), 2);
    expect(activity.unfinished(op.id), hasLength(2));
  });

  test('a folder is a folder: its name, and each file with the folder it '
      'lies in', () async {
    add(FakeDevice('mac1', 'MacBook Pro'));
    final send = await build(checker: false);
    await send.prepare(
      pick(['Trip/Day 1/a.jpg', 'Trip/Day 2/a.jpg']),
      from: PickSource.folder,
    );
    send.confirmChecked();
    await over(send);
    final op = ops().single;
    expect(op.kind, ActivityKind.folder);
    expect(op.folder, 'Trip');
    expect(
      [for (final f in activity.files(op.id)) (f.folder, f.name)],
      [('Trip/Day 1', 'a.jpg'), ('Trip/Day 2', 'a.jpg')],
    );
  });

  test('a copy that was made only for sending leaves no path behind', () async {
    add(FakeDevice('mac1', 'MacBook Pro'));
    final send = await build(checker: false);
    await sendAll(send, pick(['photo.jpg'], temporary: true));
    final file = activity.files(ops().single.id).single;
    expect(file.name, 'photo.jpg');
    expect(file.localPath, isNull);
    expect(activity.fileState(file), ActivityFileState.unknown);
  });

  test('a text: that it was sent, to whom and when; nothing of what it '
      'said, anywhere in the database', () async {
    add(FakeDevice('mac1', 'MacBook Pro'));
    final send = await build(checker: false);
    const secret = 'zebra-crossing-4471 is the door';
    await send.sendText(secret);
    final op = ops().single;
    expect(op.kind, ActivityKind.text);
    expect(op.result, ActivityResult.done);
    expect(op.fileCount, 0);
    expect(activity.files(op.id), isEmpty);
    final outcome = activity.outcomes(op.id).single;
    expect((outcome.item, outcome.outcome), ('', ActivityOutcome.delivered));
    final everything = [
      for (final table in const [
        'activity_ops',
        'activity_files',
        'activity_outcomes',
      ])
        for (final row in local.database.select('SELECT * FROM $table'))
          row.values.join('|'),
    ].join('\n');
    for (final word in ['zebra', '4471', 'door', '.txt', 'Text 2026']) {
      expect(everything, isNot(contains(word)), reason: word);
    }
  });

  test('a text that did not arrive needs attention', () async {
    add(FakeDevice('mac1', 'MacBook Pro'), found: false);
    final send = await build(checker: false);
    await send.sendText('hello');
    final op = ops().single;
    expect(op.kind, ActivityKind.text);
    expect(op.result, ActivityResult.failed);
    expect(activity.outcomes(op.id).single.why, ActivityWhy.notFound);
  });

  test('a retry from the history is a new record that names the one '
      'before, goes only where it is sent, and leaves the chosen devices '
      'as they were', () async {
    add(FakeDevice('mac1', 'MacBook Pro'));
    final pad = add(FakeDevice('pad1', 'iPad'))..failing.add('notes.docx');
    final send = await build();
    final picked = pick(['notes.docx']);
    await sendAll(send, picked);
    final first = ops().single;
    final chosen = [for (final device in app.settings.targets) device.id];
    final missing = activity.unfinished(first.id).single;
    await send.prepare(
      picked,
      to: [
        SavedDevice(
          id: missing.outcome.peer.id,
          name: missing.outcome.peer.name,
          address: pad.base,
        ),
      ],
      retryOf: first.id,
    );
    expect(send.draftTargets.map((d) => d.id), ['pad1']);
    await reviewed(send);
    expect(send.confirmChecked(), Confirmed.sent);
    await over(send);
    final all = ops();
    expect(all, hasLength(2));
    expect(all.first.retryOf, first.id);
    expect(all.first.peers.map((p) => p.id), ['pad1']);
    expect(all.first.result, ActivityResult.done);
    // The one before still says what happened then.
    expect(all.last.result, ActivityResult.partial);
    expect([for (final device in app.settings.targets) device.id], chosen);
  });

  test('a retry to a device that is away cannot be sent: the review says '
      'which operation it tries again, and Send is refused until the '
      'device is back; its coming back sends nothing by itself', () async {
    final mac = add(FakeDevice('mac1', 'MacBook Pro'), found: false);
    final send = await build();
    final picked = pick(['notes.docx']);
    await sendAll(send, picked);
    final first = ops().single;
    expect(first.result, ActivityResult.failed);
    await send.prepare(
      picked,
      to: [const SavedDevice(id: 'mac1', name: 'MacBook Pro')],
      retryOf: first.id,
    );
    await reviewed(send);
    expect(send.shown!.retryOf, first.id);
    expect(send.shown!.awaited, ['MacBook Pro']);
    expect(send.confirmChecked(), Confirmed.notReady);
    expect(send.shown!.phase, SendPhase.choosing);
    // It is back: the review looks for it by itself.
    onWifi.add('mac1');
    mac.away = false;
    await eventually(() => send.shown!.awaited.isEmpty);
    await reviewed(send);
    await pumpEventQueue();
    expect(send.shown!.awaited, isEmpty);
    expect(send.shown!.phase, SendPhase.choosing);
    expect(ops(), hasLength(1));
    expect(mac.saved, isEmpty);
    expect(send.confirmChecked(), Confirmed.sent);
    await over(send);
    expect(mac.saved, ['notes.docx']);
    expect(ops().first.retryOf, first.id);
  });

  test('an ordinary send to a device that is away can be confirmed as '
      'ever, and names no operation', () async {
    add(FakeDevice('mac1', 'MacBook Pro'), found: false);
    final send = await build();
    await send.prepare(pick(['a.txt']));
    await reviewed(send);
    expect(send.shown!.retryOf, isNull);
    expect(send.shown!.awaited, isEmpty);
    expect(send.confirmChecked(), Confirmed.sent);
  });

  test('a retry that is given up changes nothing', () async {
    add(FakeDevice('mac1', 'MacBook Pro')).failing.add('a.txt');
    final send = await build();
    final picked = pick(['a.txt']);
    await sendAll(send, picked);
    final first = ops().single;
    await send.prepare(picked, to: app.settings.targets, retryOf: first.id);
    send.closeShown();
    await pumpEventQueue();
    expect(ops().single.id, first.id);
    expect(ops().single.result, ActivityResult.failed);
  });

  test('a history that cannot be written does not hold up the send', () async {
    final mac = add(FakeDevice('mac1', 'MacBook Pro'));
    final send = await build(checker: false);
    local.activity.failNextWrite();
    await sendAll(send, pick(['a.txt']));
    expect(mac.saved, ['a.txt']);
    expect(send.shown!.phase, SendPhase.over);
    expect(send.lastSentOk, isTrue);
    expect(ops(), isEmpty);
  });

  test('without Activity a send goes as ever', () async {
    final mac = add(FakeDevice('mac1', 'MacBook Pro'));
    final send = await build(checker: false);
    app.activity = null;
    await sendAll(send, pick(['a.txt']));
    expect(mac.saved, ['a.txt']);
  });
}
