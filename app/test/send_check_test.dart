import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/duplicate_check.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync_protocol/protocol.dart';

import 'check_fakes.dart';
import 'fakes.dart';

/// The sending side with the check for duplicates: from the list of
/// chosen files, through the check and the user's choices, to what is
/// sent to each device and how each file ended.
void main() {
  final en = stringsOf(Lang.en);
  late Directory tmp;
  late SettingsStore store;
  late AppController app;
  late Map<String, FakeDevice> devices;

  /// The ids of the devices a search finds, and of those among them
  /// that say they can check.
  late Set<String> onWifi;
  late Set<String> checking;
  SourceHasher? hasher;

  /// The devices that were asked whether they are there, and what each
  /// answers: those of [onWifi] by default.
  late List<String> askedThere;

  FakeDevice at(Uri base) =>
      devices.values.firstWhere((device) => device.base == base);

  FakeDevice add(FakeDevice device, {bool found = true, bool checks = true}) {
    devices[device.id] = device;
    if (found) onWifi.add(device.id);
    if (checks) checking.add(device.id);
    // One that is not found does not answer either.
    device.away = !found;
    return device;
  }

  /// The device comes: it is found, and answers.
  void arrive(String id) {
    devices[id]!.away = false;
    onWifi.add(id);
  }

  Future<SendController> build({bool checker = true}) async {
    app = AppController(
      store: store,
      shell: FakeShell(),
      loginItem: null,
      announcer: FakeAnnouncer(),
      secret: 't0k',
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: (_) {},
    );
    await app.start();
    final send = SendController(
      app: app,
      browse: () => Stream.fromIterable([
        for (final id in onWifi)
          FoundDevice(
            peer: devices[id]!.peer,
            address: devices[id]!.base,
            checks: checking.contains(id),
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
      waitFor: const Duration(seconds: 30),
      retryEvery: const Duration(milliseconds: 5),
      isThere: (id, address) async {
        askedThere.add(id);
        final device = devices[id]!;
        return device.away
            ? null
            : FoundDevice(
                peer: device.peer,
                address: device.base,
                checks: checking.contains(id),
              );
      },
      checker: checker
          ? CheckNet(
              presence: (base, check, items) => at(base).presence(check, items),
              same: (base, check, items) => at(base).same(check, items),
              end: (base, check) async => at(base).ended.add(check),
              hasher: hasher ?? sha256OfFile,
              pollEvery: const Duration(milliseconds: 1),
            )
          : null,
    );
    addTearDown(() async {
      send.dispose();
      await app.close();
    });
    await send.search();
    await app.setTargets([
      for (final device in devices.values)
        SavedDevice(id: device.id, name: device.name, address: device.base),
    ]);
    return send;
  }

  /// The design's example: the folder Trip with eight files. The five
  /// first are 1200 bytes together, the three last 12.
  const trip = {
    'Trip/Coast.mov': 600,
    'Trip/Sunset.mov': 400,
    'Trip/Day 1/Beach.jpg': 100,
    'Trip/Day 1/Lake.jpg': 60,
    'Trip/Route.pdf': 40,
    'Trip/Day 2/Trail.jpg': 5,
    'Trip/Day 2/Town.jpg': 4,
    'Trip/Guide.pdf': 3,
  };

  List<int> contentOf(String path, int size) =>
      List.filled(size, path.length % 251);

  List<PickedFile> pick(Map<String, int> files) => [
    for (final MapEntry(key: path, value: size) in files.entries)
      PickedFile(
        File('${tmp.path}/src/$path')
          ..createSync(recursive: true)
          ..writeAsBytesSync(contentOf(path, size)),
        folder: path.contains('/')
            ? path.substring(0, path.lastIndexOf('/'))
            : null,
      ),
  ];

  Map<String, List<int>> having(Map<String, int> files, int count) => {
    for (final MapEntry(key: path, value: size) in files.entries.take(count))
      path: contentOf(path, size),
  };

  Future<CheckView> reviewed(SendController send) async {
    await eventually(() => !(send.shown?.check?.checking ?? true));
    return send.shown!.check!;
  }

  Future<SendView> over(SendController send) async {
    await eventually(() => send.shown?.phase == SendPhase.over);
    return send.shown!;
  }

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('send_check_test');
    store = SettingsStore(
      File('${tmp.path}/settings.json'),
      defaultFolder: '${tmp.path}/in',
      defaultName: () async => 'Pixel 8',
      newId: () => 'me1',
    );
    devices = {};
    onWifi = {};
    checking = {};
    hasher = null;
    askedThere = [];
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  group('the review', () {
    test(
      'without a checker there is no check, and a list is sent as ever',
      () async {
        final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
        final send = await build(checker: false);
        await send.prepare(pick(trip), from: PickSource.folder);
        expect(send.shown!.check, isNull);
        expect(send.confirmChecked(), Confirmed.sent);
        await over(send);
        expect(mac.plans, [null]);
        expect(mac.saved, hasLength(8));
        expect(mac.presenceCalls, isEmpty);
      },
    );

    test('each device is asked as soon as the list is made: one that can '
        'check, one from before, one that is not there', () async {
      add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final old = add(FakeDevice('pix1', 'Pixel 7'), checks: false);
      add(FakeDevice('pad1', 'iPad'), found: false);
      final send = await build();
      await send.prepare(pick(trip), from: PickSource.folder);
      expect(send.shown!.check!.of('mac1')!.state, DeviceCheckState.checking);
      final view = await reviewed(send);
      expect(view.of('mac1')!.state, DeviceCheckState.done);
      expect(view.of('mac1')!.matchCount, 5);
      expect(view.of('pix1')!.state, DeviceCheckState.cannotCheck);
      expect(view.of('pad1')!.state, DeviceCheckState.offline);
      expect(old.requests, 0);
      expect(view.canConfirm, isTrue);
      // Nothing was sent, and nobody was asked to take anything.
      expect(devices.values.expand((d) => d.plans), isEmpty);
    });

    test('a device that said in an earlier search that it can check, and '
        'is found without saying it now, is not asked', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro'), checks: false);
      final send = await build();
      await send.prepare(pick(trip));
      expect(
        send.shown!.check!.of('mac1')!.state,
        DeviceCheckState.cannotCheck,
      );
      expect(mac.requests, 0);
    });

    test(
      'a device that was not there is asked when a search finds it',
      () async {
        add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)), found: false);
        final send = await build();
        await send.prepare(pick(trip));
        expect(send.shown!.check!.of('mac1')!.state, DeviceCheckState.offline);
        arrive('mac1');
        await send.search();
        final view = await reviewed(send);
        expect(view.of('mac1')!.state, DeviceCheckState.done);
        expect(view.of('mac1')!.matchCount, 5);
      },
    );

    test('the choice of copies is off, is the user\'s to make for each '
        'device, and the numbers follow it', () async {
      add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final send = await build();
      await send.prepare(pick(trip));
      var view = await reviewed(send);
      expect(view.of('mac1')!.copies, isFalse);
      expect(view.bytesToSend, 12);
      var told = 0;
      send.addListener(() => told++);
      send.setCopies('mac1', true);
      view = send.shown!.check!;
      expect(told, 1);
      expect(view.of('mac1')!.copies, isTrue);
      expect(
        (view.bytesToSend, view.bytesInCopies, view.bytesNew),
        (1212, 1200, 12),
      );
      expect(view.of('mac1')!.copyExample, ('Coast.mov', 'Coast (2).mov'));
    });

    test('taking a file out starts a fresh check with every choice of '
        'copies off', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final send = await build();
      await send.prepare(pick(trip));
      await reviewed(send);
      send.setCopies('mac1', true);
      send.leaveOut(0);
      expect(send.shown!.check!.of('mac1')!.state, DeviceCheckState.checking);
      final view = await reviewed(send);
      expect(view.of('mac1')!.copies, isFalse);
      expect(view.of('mac1')!.matchCount, 4);
      expect(view.of('mac1')!.findings, hasLength(7));
      expect(mac.presenceCalls, hasLength(2));
    });

    test('keeping only some files (Edit selection) takes the others out '
        'at once and starts one fresh check with copies off', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final send = await build();
      await send.prepare(pick(trip));
      await reviewed(send);
      send.setCopies('mac1', true);
      send.keepOnly([7, 0, 5, 0, 99]);
      expect(send.shown!.files.map((f) => f.name), [
        'Coast.mov',
        'Trail.jpg',
        'Guide.pdf',
      ]);
      final view = await reviewed(send);
      expect(view.of('mac1')!.copies, isFalse);
      expect(view.of('mac1')!.matchCount, 1);
      expect(view.of('mac1')!.newCount, 2);
      expect(mac.presenceCalls, hasLength(2));
      // Keeping nothing is not done: the list stays as it is.
      send.keepOnly([]);
      expect(send.shown!.files, hasLength(3));
      expect(mac.presenceCalls, hasLength(2));
    });

    test('answers for a list that was replaced, or closed, are thrown '
        'away, and the device is told to stop', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final send = await build();
      mac.hold = Completer<void>();
      await send.prepare(pick(trip));
      // Another list takes its place while the first is still asked about.
      final held = mac.hold!;
      mac.hold = null;
      await send.prepare(pick({'Other.txt': 2}));
      held.complete();
      final view = await reviewed(send);
      expect(view.of('mac1')!.findings, hasLength(1));
      expect(view.of('mac1')!.newCount, 1);
      await eventually(() => mac.ended.length == 2);
      // Closed in the middle of a check: nothing comes of it.
      mac.hold = Completer<void>();
      await send.prepare(pick(trip));
      send.closeShown();
      mac.hold!.complete();
      await eventually(() => mac.ended.length == 3);
      expect(send.shown, isNull);
      expect(mac.plans, isEmpty);
    });

    test('files that could not be checked keep the list from being '
        'confirmed; checking again asks about them only; taking them out '
        'is the other way', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)))
        ..unknown['Trip/Route.pdf'] = CheckWhy.access;
      final send = await build();
      await send.prepare(pick(trip));
      var view = await reviewed(send);
      expect(view.of('mac1')!.state, DeviceCheckState.unverified);
      expect(view.of('mac1')!.unverified, [4]);
      expect(send.confirmChecked(), Confirmed.notReady);
      expect(mac.plans, isEmpty);
      mac.presenceCalls.clear();
      send.retryCheck();
      view = await reviewed(send);
      expect(mac.presenceCalls.single.map((i) => i.name), ['Route.pdf']);
      expect(view.of('mac1')!.state, DeviceCheckState.unverified);
      send.leaveOut(4);
      view = await reviewed(send);
      expect(view.canConfirm, isTrue);
      expect(send.confirmChecked(), Confirmed.sent);
    });

    test('a device that falls asleep while it is checked is offline in the '
        'review and on Home, not a device with files that could not be '
        'checked: the list can be confirmed', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)))
        ..silentFrom = 1;
      final send = await build();
      expect(send.recipients.single.online, isTrue);
      await send.prepare(pick(trip));
      // The lid is closed: it answers nothing more, and no search finds it.
      mac.away = true;
      onWifi.clear();
      final view = await reviewed(send);
      expect(view.of('mac1')!.state, DeviceCheckState.offline);
      expect(view.of('mac1')!.unverified, isEmpty);
      expect(view.canConfirm, isTrue);
      await eventually(() => !send.recipients.single.online);
      expect(askedThere, ['mac1']);
      expect(send.recipients.single.chosen, isTrue);
    });

    test('a device whose check fails and that says it is there stays '
        'online', () async {
      add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5))).silentFrom = 1;
      final send = await build();
      await send.prepare(pick(trip));
      await reviewed(send);
      await eventually(() => askedThere.isNotEmpty);
      await pumpEventQueue();
      expect(send.recipients.single.online, isTrue);
    });

    test('while a device is being asked nothing can be confirmed', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final send = await build();
      mac.hold = Completer<void>();
      await send.prepare(pick(trip));
      expect(send.confirmChecked(), Confirmed.notReady);
      expect(send.shown!.phase, SendPhase.choosing);
      mac.hold!.complete();
      await reviewed(send);
    });
  });

  group('confirming the example', () {
    test('copies off: the three new files go, into the folder that is '
        'there; five are skipped and count as there', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final send = await build();
      await send.prepare(pick(trip), from: PickSource.folder);
      await reviewed(send);
      expect(send.confirmChecked(), Confirmed.sent);
      final view = await over(send);
      expect(mac.saved, [
        'Trip/Day 2/Trail.jpg',
        'Trip/Day 2/Town.jpg',
        'Trip/Guide.pdf',
      ]);
      final plan = mac.plans.single!;
      expect(
        (plan.place, plan.skipped, plan.skippedBytes),
        ('place-1', 5, 1200),
      );
      expect((plan.copies, plan.copyBytes), (0, 0));
      expect(mac.lists.single.map((f) => f.copy), everyElement(isFalse));
      expect(view.ok, isTrue);
      final device = view.devices.single;
      expect(device.stage, DeviceStage.sent);
      expect(device.files.map((f) => f.stage), [
        ...List.filled(5, FileStage.skipped),
        ...List.filled(3, FileStage.done),
      ]);
      expect(
        (device.sentCount, device.skippedCount, device.copiedCount),
        (3, 5, 0),
      );
      expect(device.missing, isEmpty);
      expect(device.nothingToSend, isFalse);
      expect(view.canResend, isFalse);
      expect(send.lastSent!.$1, 'Sent 3 to MacBook Pro. 5 already there.');
      expect(send.lastSentOk, isTrue);
      expect(device.result!.skipped, 5);
    });

    test('copies on: all eight travel, five of them marked as copies and '
        'saved under numbered names, which the result shows', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final send = await build();
      await send.prepare(pick(trip), from: PickSource.folder);
      await reviewed(send);
      send.setCopies('mac1', true);
      expect(send.confirmChecked(), Confirmed.sent);
      final view = await over(send);
      expect(mac.saved, hasLength(8));
      final plan = mac.plans.single!;
      expect((plan.skipped, plan.copies, plan.copyBytes), (0, 5, 1200));
      expect(mac.lists.single.map((f) => f.copy), [
        ...List.filled(5, true),
        ...List.filled(3, false),
      ]);
      final device = view.devices.single;
      expect(
        (device.sentCount, device.skippedCount, device.copiedCount),
        (8, 0, 5),
      );
      expect(device.newSentCount, 3);
      final coast = device.files.first;
      expect((coast.copy, coast.stage), (true, FileStage.done));
      expect(coast.savedAs, 'Trip/Coast (2).mov');
      expect(device.files[2].savedAs, 'Trip/Day 1/Beach (2).jpg');
      expect(device.files.last.copy, isFalse);
      expect(device.files.last.savedAs, 'Trip/Guide.pdf');
      // The originals are as they were.
      expect(mac.files['Trip/Coast.mov'], contentOf('Trip/Coast.mov', 600));
      expect(send.lastSent!.$1, 'Sent 8 to MacBook Pro.');
    });

    test('all eight are there, copies off: nothing is sent, nobody is '
        'asked, and the list is gone', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 8)));
      final send = await build();
      await send.prepare(pick(trip), from: PickSource.folder);
      final view = await reviewed(send);
      expect(view.nothingToDo, isTrue);
      expect(send.confirmChecked(), Confirmed.nothing);
      expect(send.shown, isNull);
      expect(mac.plans, isEmpty);
      expect(mac.saved, isEmpty);
      expect(send.running, isFalse);
      expect(send.waiting, isNull);
    });

    test(
      'all eight are there, copies on: all eight travel as copies',
      () async {
        final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 8)));
        final send = await build();
        await send.prepare(pick(trip), from: PickSource.folder);
        await reviewed(send);
        send.setCopies('mac1', true);
        expect(send.confirmChecked(), Confirmed.sent);
        final view = await over(send);
        expect(mac.plans.single!.copies, 8);
        expect(mac.saved, hasLength(8));
        expect(mac.saved.first, 'Trip/Coast (2).mov');
        expect(view.devices.single.copiedCount, 8);
        expect(view.devices.single.newSentCount, 0);
      },
    );

    test('a second tap on Send does nothing', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final send = await build();
      await send.prepare(pick(trip));
      await reviewed(send);
      expect(send.confirmChecked(), Confirmed.sent);
      expect(send.confirmChecked(), Confirmed.none);
      await over(send);
      expect(mac.plans, hasLength(1));
      expect(mac.saved, hasLength(3));
    });

    test('a file that changed since it was checked: nothing is sent, the '
        'list is checked again with copies off, and Send is asked for '
        'again', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final send = await build();
      final picked = pick(trip);
      await send.prepare(picked);
      await reviewed(send);
      send.setCopies('mac1', true);
      picked.first.file
        ..writeAsBytesSync(List.filled(700, 3))
        ..setLastModifiedSync(DateTime(2033));
      expect(send.confirmChecked(), Confirmed.changed);
      expect(mac.plans, isEmpty);
      expect(send.shown!.phase, SendPhase.choosing);
      expect(send.shown!.check!.sourcesChanged, isTrue);
      final view = await reviewed(send);
      expect(view.of('mac1')!.copies, isFalse);
      expect(view.of('mac1')!.matchCount, 4);
      expect(view.of('mac1')!.findings.first.finding, Finding.different);
      expect(send.shown!.files.first.bytes, 700);
      expect(send.confirmChecked(), Confirmed.sent);
      await over(send);
      expect(mac.saved.first, 'Trip/Coast (2).mov');
      expect(mac.saved, hasLength(4));
    });
  });

  group('several devices', () {
    test('opposite choices: each device gets its own plan', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final ipad = add(FakeDevice('pad1', 'iPad', having(trip, 2)));
      final send = await build();
      await send.prepare(pick(trip));
      await reviewed(send);
      send.setCopies('pad1', true);
      expect(send.confirmChecked(), Confirmed.sent);
      final view = await over(send);
      expect(mac.saved, hasLength(3));
      expect(mac.plans.single!.skipped, 5);
      expect(ipad.saved, hasLength(8));
      expect((ipad.plans.single!.copies, ipad.plans.single!.skipped), (2, 0));
      final onMac = view.devices.firstWhere((d) => d.id == 'mac1');
      final onPad = view.devices.firstWhere((d) => d.id == 'pad1');
      expect((onMac.skippedCount, onMac.copiedCount), (5, 0));
      expect((onPad.skippedCount, onPad.copiedCount), (0, 2));
      expect(view.ok, isTrue);
    });

    test('a device with nothing to do is asked nothing, and its result '
        'says so', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 8)));
      final ipad = add(FakeDevice('pad1', 'iPad', having(trip, 2)));
      final send = await build();
      await send.prepare(pick(trip));
      final check = await reviewed(send);
      expect(check.working.map((d) => d.name), ['iPad']);
      expect(send.confirmChecked(), Confirmed.sent);
      final view = await over(send);
      expect(mac.plans, isEmpty);
      expect(ipad.saved, hasLength(6));
      final onMac = view.devices.firstWhere((d) => d.id == 'mac1');
      expect(onMac.nothingToSend, isTrue);
      expect(onMac.stage, DeviceStage.sent);
      expect(onMac.skippedCount, 8);
      expect(view.ok, isTrue);
    });

    test('the last line says for each device what was sent and what was '
        'already there', () async {
      add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      add(FakeDevice('pad1', 'iPad', having(trip, 2)));
      final send = await build();
      await send.prepare(pick(trip));
      await reviewed(send);
      expect(send.confirmChecked(), Confirmed.sent);
      final view = await over(send);
      expect(
        send.lastSent!.$1,
        'Sent 3 to MacBook Pro. 5 already there. '
        'Sent 6 to iPad. 2 already there.',
      );
      // What travels is counted without what was left out.
      final mac = view.devices.first;
      expect(mac.plannedCount, 3);
      expect(mac.bytes, 12);
    });

    test('with nothing skipped anywhere the last line is as it was', () async {
      add(FakeDevice('mac1', 'MacBook Pro'));
      add(FakeDevice('pad1', 'iPad'));
      final send = await build();
      await send.prepare(pick(trip));
      await reviewed(send);
      expect(send.confirmChecked(), Confirmed.sent);
      await over(send);
      expect(send.lastSent!.$1, 'Sent 8 to MacBook Pro and iPad.');
    });

    test('a device from before gets everything, with no plan', () async {
      final old = add(
        FakeDevice('pix1', 'Pixel 7', having(trip, 5)),
        checks: false,
      );
      final send = await build();
      await send.prepare(pick(trip));
      await reviewed(send);
      expect(send.confirmChecked(), Confirmed.sent);
      await over(send);
      expect(old.plans, [null]);
      expect(old.saved, hasLength(8));
    });
  });

  group('how each file ended', () {
    test('a file that failed can be sent again; what was skipped or sent '
        'never is, and a copy stays a copy', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)))
        ..failing.addAll(['Coast.mov', 'Guide.pdf']);
      final send = await build();
      await send.prepare(pick(trip));
      await reviewed(send);
      // Sunset.mov and the three others stay skipped; only Coast.mov
      // would be a copy if copies were on. With copies on, all five are.
      send.setCopies('mac1', true);
      expect(send.confirmChecked(), Confirmed.sent);
      var view = await over(send);
      expect(view.ok, isFalse);
      expect(view.canResend, isTrue);
      final device = view.devices.single;
      expect(device.missing.map((f) => f.name), ['Coast.mov', 'Guide.pdf']);
      expect(device.files.first.stage, FileStage.failed);
      final plan = send.resendPlan();
      expect(plan.parts.single.files.map((f) => (f.name, f.copy)), [
        ('Coast.mov', true),
        ('Guide.pdf', false),
      ]);
      final again = send.resend();
      await again;
      view = send.shown!;
      expect(view.ok, isTrue);
      expect(mac.plans, hasLength(2));
      final second = mac.plans.last!;
      expect((second.place, second.copies, second.skipped), ('place-1', 1, 0));
      expect(mac.lists.last.map((f) => (f.name, f.copy)), [
        ('Coast.mov', true),
        ('Guide.pdf', false),
      ]);
      expect(view.devices.single.files.first.savedAs, 'Trip/Coast (2).mov');
      expect(mac.saved, hasLength(8));
    });

    test('with copies off, what was skipped is not in a resend', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)))
        ..failing.add('Guide.pdf');
      final send = await build();
      await send.prepare(pick(trip));
      await reviewed(send);
      expect(send.confirmChecked(), Confirmed.sent);
      final view = await over(send);
      expect(view.devices.single.missing.map((f) => f.name), ['Guide.pdf']);
      expect(send.resendPlan().count, 1);
      expect(view.devices.single.files.first.stage, FileStage.skipped);
      expect(send.lastSentOk, isFalse);
      await send.resend();
      expect(mac.lists.last.map((f) => f.name), ['Guide.pdf']);
      expect(send.shown!.devices.single.skippedCount, 5);
      expect(send.shown!.ok, isTrue);
    });

    test('the device has another receiving folder by the time of Send: '
        'nothing is sent, and its row says so', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final send = await build();
      await send.prepare(pick(trip));
      await reviewed(send);
      mac.place = 'place-2';
      expect(send.confirmChecked(), Confirmed.sent);
      final view = await over(send);
      expect(view.ok, isFalse);
      expect(mac.saved, isEmpty);
      expect(view.devices.single.result!.end, SendEnd.stale);
      expect(view.devices.single.line(en), 'Folder changed');
    });
  });

  group('a device that was not there at the review', () {
    test(
      'is checked by itself when the send to it starts: what it has '
      'is skipped, the rest goes, and the result says what was skipped',
      () async {
        final mac = add(
          FakeDevice('mac1', 'MacBook Pro', having(trip, 5)),
          found: false,
        );
        final send = await build();
        await send.prepare(pick(trip));
        final check = await reviewed(send);
        expect(check.of('mac1')!.state, DeviceCheckState.offline);
        expect(check.canConfirm, isTrue);
        expect(send.confirmChecked(), Confirmed.sent);
        await eventually(() => send.waiting != null);
        expect(mac.plans, isEmpty);
        // It comes.
        arrive('mac1');
        final view = await over(send);
        expect(mac.saved, [
          'Trip/Day 2/Trail.jpg',
          'Trip/Day 2/Town.jpg',
          'Trip/Guide.pdf',
        ]);
        // On a busy computer it may come just between the check and the
        // request: that one is taken back, and the next one counts ("a
        // device that wakes up between the check and the request").
        expect(mac.plans.length, lessThanOrEqualTo(2));
        if (mac.plans.length == 2) {
          expect(mac.plans.first, isNull);
          expect(mac.doneCalls, contains('r1'));
        }
        expect(mac.plans.last!.skipped, 5);
        expect(mac.plans.last!.copies, 0);
        final device = view.devices.single;
        expect((device.sentCount, device.skippedCount), (3, 5));
        expect(view.ok, isTrue);
        expect(send.lastSent!.$1, 'Sent 3 to MacBook Pro. 5 already there.');
      },
    );

    test('and came back before Send says that it is being checked while '
        'it is asked, at the start of its send', () async {
      final mac = add(
        FakeDevice('mac1', 'MacBook Pro', having(trip, 5)),
        found: false,
      );
      final send = await build();
      await send.prepare(pick(trip));
      final check = await reviewed(send);
      expect(check.of('mac1')!.state, DeviceCheckState.offline);
      arrive('mac1');
      mac.hold = Completer<void>();
      expect(send.confirmChecked(), Confirmed.sent);
      await eventually(() => send.shown?.devices.single.checking ?? false);
      expect(send.shown!.devices.single.stage, DeviceStage.underWay);
      mac.hold!.complete();
      mac.hold = null;
      final view = await over(send);
      expect(view.devices.single.checking, isFalse);
      expect(view.devices.single.skippedCount, 5);
    });

    test('that has everything gets nothing, and no request to take '
        'anything stays with it', () async {
      final mac = add(
        FakeDevice('mac1', 'MacBook Pro', having(trip, 8)),
        found: false,
      );
      final send = await build();
      await send.prepare(pick(trip));
      await reviewed(send);
      expect(send.confirmChecked(), Confirmed.sent);
      await eventually(() => send.waiting != null);
      arrive('mac1');
      final view = await over(send);
      // None was made; or one, when it came just between the check and the
      // request: that one was taken back.
      expect(mac.plans.length, lessThanOrEqualTo(1));
      expect(mac.doneCalls, hasLength(mac.plans.length));
      expect(mac.saved, isEmpty);
      expect(view.ok, isTrue);
      expect(view.devices.single.skippedCount, 8);
      expect(send.lastSent!.$1, 'All 8 files are already on MacBook Pro.');
    });

    test('that turns out to be a version from before gets everything, as '
        'ever', () async {
      final old = add(
        FakeDevice('pix1', 'Pixel 7', having(trip, 5))..old = true,
        found: false,
      );
      final send = await build();
      await send.prepare(pick(trip));
      await reviewed(send);
      expect(send.confirmChecked(), Confirmed.sent);
      await eventually(() => send.waiting != null);
      arrive('pix1');
      await over(send);
      // Asked once; or twice, when it came just between the check and the
      // request: that one was taken back.
      expect(old.plans, isNotEmpty);
      expect(old.plans.length, lessThanOrEqualTo(2));
      expect(old.plans, everyElement(isNull));
      expect(old.saved, hasLength(8));
    });

    test('what could not be checked then is sent, never skipped', () async {
      final mac = add(
        FakeDevice('mac1', 'MacBook Pro', having(trip, 5))
          ..unknown['Trip/Coast.mov'] = CheckWhy.access,
        found: false,
      );
      final send = await build();
      await send.prepare(pick(trip));
      await reviewed(send);
      expect(send.confirmChecked(), Confirmed.sent);
      await eventually(() => send.waiting != null);
      arrive('mac1');
      final view = await over(send);
      expect(mac.saved, hasLength(4));
      expect(mac.saved.first, 'Trip/Coast (2).mov');
      expect(view.devices.single.skippedCount, 4);
    });
  });

  group('what stays as it was', () {
    test('Send of the review as it is today sends everything, with no '
        'plan, and ends the check', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro', having(trip, 5)));
      final send = await build();
      await send.prepare(pick(trip));
      await reviewed(send);
      await send.sendPrepared();
      expect(mac.plans, [null]);
      expect(mac.saved, hasLength(8));
      expect(send.shown!.devices.single.skippedCount, 0);
    });

    test('a text is never checked', () async {
      final mac = add(FakeDevice('mac1', 'MacBook Pro'));
      final send = await build();
      await send.sendText('hello');
      expect(mac.requests, 0);
      expect(mac.plans, [null]);
    });
  });

  group('the folder of a list, for auto-sync', () {
    test('a list that is one whole folder names that folder; one a file '
        'was taken out of, or one of loose files, names none', () async {
      add(FakeDevice('mac1', 'MacBook Pro'));
      final send = await build();
      expect(send.draftFolder, isNull);
      await send.prepare(pick(trip), from: PickSource.folder);
      expect(send.draftFolder, '${tmp.path}/src/Trip');
      send.leaveOut(0);
      expect(send.draftFolder, isNull);
      await send.prepare(pick(trip));
      expect(send.draftFolder, isNull);
      await send.prepare(pick(trip), from: PickSource.folder);
      send.keepOnly([0, 1, 2, 3, 4, 5, 6, 7]);
      expect(send.draftFolder, '${tmp.path}/src/Trip');
      send.keepOnly([0, 1]);
      expect(send.draftFolder, isNull);
      send.closeShown();
      expect(send.draftFolder, isNull);
    });

    test('copies made for the send are no folder to come back to', () {
      File at(String path) => File('${tmp.path}/$path');
      expect(
        wholeFolderOf([
          PickedFile(at('Trip/a.jpg'), folder: 'Trip'),
          PickedFile(at('Trip/Day 1/b.jpg'), folder: 'Trip/Day 1'),
        ]),
        '${tmp.path}/Trip',
      );
      expect(
        wholeFolderOf([
          PickedFile(at('Trip/a.jpg'), folder: 'Trip', temporary: true),
        ]),
        isNull,
      );
      expect(wholeFolderOf([PickedFile(at('a.jpg'))]), isNull);
      expect(wholeFolderOf(const []), isNull);
      // Two folders are not one.
      expect(
        wholeFolderOf([
          PickedFile(at('Trip/a.jpg'), folder: 'Trip'),
          PickedFile(at('Other/Trip/b.jpg'), folder: 'Trip'),
        ]),
        isNull,
      );
      // Where the folder said does not fit where the file lies.
      expect(
        wholeFolderOf([PickedFile(at('Else/a.jpg'), folder: 'Trip')]),
        isNull,
      );
    });
  });
}
