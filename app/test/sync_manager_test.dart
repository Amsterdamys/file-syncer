import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity.dart';
import 'package:screensync/src/local_store.dart';
import 'package:screensync/src/peer_client.dart' show OfferState;
import 'package:screensync/src/sync_manager.dart';
import 'package:screensync/src/sync_scan.dart';
import 'package:screensync/src/sync_store.dart' show AfterArrival;
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'sync_helpers.dart';

/// The rule manager against real receivers on this machine. No test
/// waits for a clock: timers fire when the test lets time pass, and
/// every look into a folder is asked for.
const pixel = Peer(id: 'aaaaaaaaaaaaaa01', name: 'Pixel 8');
const macPeer = Peer(id: 'bbbbbbbbbbbbbb01', name: 'MacBook Pro');
const ipadPeer = Peer(id: 'bbbbbbbbbbbbbb02', name: 'iPad');
const thirdPeer = Peer(id: 'bbbbbbbbbbbbbb03', name: "Jordan's MacBook Pro");

void main() {
  late Directory tmp;
  late Directory src;
  late File dbFile;
  late LocalStore store;
  late SyncManager m;

  /// The history of the device that copies.
  late Activity history;
  late FakeTimers timers;
  late LossyClient client;
  late Dev mac;
  late Dev ipad;
  late Map<String, Dev> devs;
  late Set<String> manual;

  /// The devices the list of devices does not show (its search runs
  /// only while the window is open), and each search the manager made
  /// by itself.
  late Set<String> unlisted;
  late List<String> seeks;
  late StreamController<void> changes;
  late List<String> log;
  var clock = DateTime.utc(2026, 12, 15, 9);

  Future<void> openSender({
    bool canSend = true,
    int batchFiles = 50,
    Future<ScanResult> Function(String path, {Set<String> skip})? scan,
    File Function(String path)? fileAt,
    bool doubtsEmpty = false,
  }) async {
    store = LocalStore.open(dbFile, log: (_) {})!;
    timers = FakeTimers();
    changes = StreamController<void>.broadcast();
    m = SyncManager(
      store: store.sync,
      circle: () => 'tag',
      me: () => pixel,
      client: client,
      find: (id) => unlisted.contains(id) ? null : devs[id]?.base,
      lookFor: (id) async {
        seeks.add(id);
        return devs[id]?.base;
      },
      receivingFolder: () => '${tmp.path}/phone-inbox',
      manualBusy: manual.contains,
      canSend: canSend,
      databaseLost: store.startedAnew,
      batchFiles: batchFiles,
      now: () => clock,
      timer: timers.make,
      watch: (_) => changes.stream,
      scan: scan,
      fileAt: fileAt,
      doubtsEmpty: doubtsEmpty,
      log: log.add,
    );
    history = Activity(
      store: store.activity,
      circle: () => 'tag',
      now: () => clock,
    );
    m.activity = () => history;
    await m.start();
  }

  Future<void> closeSender() async {
    await m.close();
    await changes.close();
    store.close();
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('sync_manager_test');
    src = Directory('${tmp.path}/Pictures/Screenshots')
      ..createSync(recursive: true);
    dbFile = File('${tmp.path}/phone/local.db');
    client = LossyClient();
    mac = Dev(macPeer, tmp);
    ipad = Dev(ipadPeer, tmp);
    devs = {mac.id: mac, ipad.id: ipad};
    manual = {};
    unlisted = {};
    seeks = [];
    log = [];
    clock = DateTime.utc(2026, 12, 15, 9);
    await mac.start();
    await ipad.start();
    await openSender();
  });

  tearDown(() async {
    await closeSender();
    client.close();
    for (final dev in devs.values) {
      await dev.stop();
    }
    Process.runSync('chmod', ['-R', 'u+rwx', tmp.path]);
    tmp.deleteSync(recursive: true);
  });

  /// A file in the source folder. An [old] one was there for an hour.
  File put(String rel, {String text = 'x', bool old = false}) {
    final file = File('${src.path}/$rel')
      ..createSync(recursive: true)
      ..writeAsStringSync(text);
    if (old) {
      file.setLastModifiedSync(
        DateTime.now().subtract(const Duration(hours: 1)),
      );
    }
    return file;
  }

  void put42() {
    for (var i = 1; i <= 42; i++) {
      put('old ${'$i'.padLeft(2, '0')}.png', text: 'old $i', old: true);
    }
  }

  /// Looks into the folders [times] times (a file counts as written on
  /// the second look) and gives every device its turn.
  Future<void> look([int times = 2]) async {
    for (var i = 0; i < times; i++) {
      await m.checkNow();
    }
    await pumpEventQueue();
  }

  Future<String> rule({
    SyncScope scope = SyncScope.fresh,
    List<Dev>? to,
  }) async {
    final made = await m.createRule(
      path: src.path,
      scope: scope,
      destinations: [
        for (final dev in to ?? [mac]) SyncTarget(dev.id, dev.peer.name),
      ],
    );
    expect(made.issue, isNull);
    await m.settled();
    await pumpEventQueue();
    return made.rule!;
  }

  SyncDestinationView dest(String rule, Dev dev) => m.rules
      .singleWhere((r) => r.id == rule)
      .destinations
      .singleWhere((d) => d.device == dev.id);

  void allow(Dev dev, String rule) =>
      expect(dev.incoming.allow(pixel.id, rule), isNull);

  group('A device that reads no folder by itself (an Android phone)', () {
    test('looks into the rule\'s folder and reads its files through what '
        'it was given for that; the folder itself it never opens', () async {
      // Where the files really lie, and what the rule calls the folder:
      // nothing is at that path.
      final real = Directory('${tmp.path}/behind/Camera')
        ..createSync(recursive: true);
      final named = '${tmp.path}/storage/DCIM/Camera';
      final looked = <String>[];
      final opened = <String>[];
      await closeSender();
      await openSender(
        scan: (path, {skip = const {}}) {
          looked.add(path);
          return scanSyncFolder(real, skip: skip);
        },
        fileAt: (path) {
          opened.add(path);
          return File(path.replaceFirst(named, real.path));
        },
      );
      File('${real.path}/a.jpg')
        ..writeAsStringSync('photo a')
        ..setLastModifiedSync(
          DateTime.now().subtract(const Duration(hours: 1)),
        );
      File('${real.path}/day/b.jpg')
        ..createSync(recursive: true)
        ..writeAsStringSync('photo b')
        ..setLastModifiedSync(
          DateTime.now().subtract(const Duration(hours: 1)),
        );
      expect((await m.measure(named)).count, 2);
      final made = await m.createRule(
        path: named,
        scope: SyncScope.all,
        destinations: [SyncTarget(mac.id, mac.peer.name)],
      );
      expect(made.issue, isNull);
      await m.settled();
      await pumpEventQueue();
      allow(mac, made.rule!);
      await look();
      expect(
        File('${mac.inbox.path}/Camera/a.jpg').readAsStringSync(),
        'photo a',
      );
      expect(
        File('${mac.inbox.path}/Camera/day/b.jpg').readAsStringSync(),
        'photo b',
      );
      expect(looked.toSet(), {named});
      expect(opened.toSet(), {'$named/a.jpg', '$named/day/b.jpg'});
      expect(Directory(named).existsSync(), isFalse);
    });

    test('a folder it was given no leave for is said to be one it cannot '
        'read, and nothing is sent', () async {
      final named = '${tmp.path}/storage/DCIM/Camera';
      await closeSender();
      await openSender(
        scan: (path, {skip = const {}}) async =>
            const ScanResult({}, problem: SourceProblem.noAccess),
        fileAt: (path) => fail('no file is opened'),
      );
      expect((await m.measure(named)).readable, isFalse);
    });
  });

  group('A folder that had files and suddenly lists none, on a system that '
      'can answer so without an error (an Android phone, 2026-12-24)', () {
    late bool blind;
    Future<ScanResult> look(String path, {Set<String> skip = const {}}) async =>
        blind
        ? const ScanResult({})
        : await scanSyncFolder(Directory(path), skip: skip);

    Future<void> reopen({bool doubts = true}) async {
      await closeSender();
      await openSender(scan: look, doubtsEmpty: doubts);
    }

    setUp(() async {
      blind = false;
      await reopen();
    });

    test('is not taken for empty: nothing that waits is dropped, it does '
        'not say "Up to date", and it goes on by itself', () async {
      put42();
      final id = await rule();
      allow(mac, id);
      mac.online = false;
      put('waits.png');
      await m.checkNow();
      await m.checkNow();
      expect(dest(id, mac).pending, 1);
      blind = true;
      await m.checkNow();
      expect(m.rules.single.state, SyncRuleState.sourceEmpty);
      expect(dest(id, mac).state, SyncDestState.sourceLost);
      expect(dest(id, mac).pending, 1);
      // The same after the app was started again: what it knows of the
      // folder is in its database.
      await reopen();
      expect(m.rules.single.state, SyncRuleState.sourceEmpty);
      blind = false;
      mac.online = true;
      await m.checkNow();
      await m.checkNow();
      await pumpEventQueue();
      expect(m.rules.single.state, SyncRuleState.watching);
      expect(mac.files(), ['waits.png']);
    });

    test('the user can say that it is empty: then it is watched as '
        'before, and a new file goes', () async {
      put42();
      final id = await rule();
      allow(mac, id);
      for (final file in src.listSync()) {
        file.deleteSync();
      }
      await m.checkNow();
      expect(m.rules.single.state, SyncRuleState.sourceEmpty);
      await m.folderIsEmpty(id);
      expect(m.rules.single.state, SyncRuleState.watching);
      expect(dest(id, mac).state, SyncDestState.upToDate);
      // Not asked again, also not after a new start.
      await m.checkNow();
      await reopen();
      await m.checkNow();
      expect(m.rules.single.state, SyncRuleState.watching);
      put('new.png');
      await m.checkNow();
      await m.checkNow();
      await pumpEventQueue();
      expect(mac.files(), ['new.png']);
    });

    test('said of a folder that has files again, it changes nothing of '
        'what is known of them', () async {
      put42();
      final id = await rule();
      allow(mac, id);
      blind = true;
      await m.checkNow();
      blind = false;
      await m.folderIsEmpty(id);
      await m.checkNow();
      await m.checkNow();
      await pumpEventQueue();
      expect(m.rules.single.state, SyncRuleState.watching);
      expect(mac.files(), isEmpty);
    });

    test('a folder that never had a file is simply empty', () async {
      final id = await rule();
      allow(mac, id);
      await m.checkNow();
      expect(m.rules.single.state, SyncRuleState.watching);
    });

    test('a computer, which says when it cannot read a folder, takes an '
        'empty one for empty', () async {
      await reopen(doubts: false);
      put42();
      await rule();
      blind = true;
      await m.checkNow();
      expect(m.rules.single.state, SyncRuleState.watching);
    });
  });

  group('Setting up', () {
    test('a rule asks its device once, sends nothing before the answer, '
        'and shows "waiting for approval"', () async {
      put42();
      final id = await rule();
      final question = mac.incoming.questions.single;
      expect(question.folder, 'Screenshots');
      expect((question.scope, question.count), (SyncScope.fresh, 0));
      final view = m.rules.single;
      expect(view.name, 'Screenshots');
      expect(view.parent, '${tmp.path}/Pictures');
      expect(view.scope, SyncScope.fresh);
      expect(view.state, SyncRuleState.watching);
      expect(dest(id, mac).state, SyncDestState.waitingForApproval);
      expect(dest(id, mac).needsApproval, isTrue);
      put('new.png');
      await look();
      expect(mac.files(), isEmpty);
      expect(mac.events.whereType<SyncBatchStarted>(), isEmpty);
      // No check for duplicates before approval either.
      expect(mac.log.where((line) => line.contains('check')), isEmpty);
      expect(dest(id, mac).pending, 1);
      // Asked again and again: one question there.
      expect(mac.incoming.questions, hasLength(1));
    });

    test('new files only, with 42 files there: none of them is sent; a '
        'new file is, once', () async {
      put42();
      final id = await rule();
      allow(mac, id);
      await look();
      expect(mac.files(), isEmpty);
      expect(dest(id, mac).state, SyncDestState.upToDate);
      put('new.png');
      await look();
      expect(mac.files(), ['new.png']);
      expect(dest(id, mac).saved, 1);
      expect(dest(id, mac).matched, 0);
      expect(dest(id, mac).state, SyncDestState.upToDate);
      expect(dest(id, mac).lastConfirmed, clock);
      await look();
      expect(mac.files(), ['new.png']);
      expect(mac.told, ['new.png']);
      expect(m.rules.single.lastCheck, clock);
    });

    test('existing and new, with 42 files there: the question says 42, '
        'and after the yes each is copied once, in batches', () async {
      await closeSender();
      await openSender(batchFiles: 20);
      put42();
      final id = await rule(scope: SyncScope.all);
      final question = mac.incoming.questions.single;
      expect((question.scope, question.count), (SyncScope.all, 42));
      expect(question.bytes, greaterThan(42));
      expect(mac.files(), isEmpty);
      allow(mac, id);
      await look();
      expect(mac.files(), hasLength(42));
      expect(mac.events.whereType<SyncBatchStarted>(), hasLength(3));
      expect(dest(id, mac).saved, 42);
      expect(mac.told, hasLength(42));
      // Nothing starts it again: a look, a restart, a deleted copy.
      File('${mac.inbox.path}/Screenshots/old 01.png').deleteSync();
      await look();
      await closeSender();
      await openSender();
      await look();
      expect(mac.files(), hasLength(41));
      expect(mac.told, hasLength(42));
      expect(mac.events.whereType<SyncBatchStarted>(), hasLength(3));
    });

    test('the earlier files can be included later: counted for each '
        'device first, asked for, and copied once', () async {
      put42();
      final id = await rule(to: [mac, ipad]);
      allow(mac, id);
      allow(ipad, id);
      put('new.png');
      await look();
      expect(mac.files(), ['new.png']);
      // One of the earlier files is gone meanwhile.
      File('${src.path}/old 07.png').deleteSync();
      final counts = await m.existingFor(id);
      expect(counts[mac.id]!.count, 41);
      expect(counts[ipad.id]!.count, 41);
      expect(counts[mac.id]!.bytes, greaterThan(41));

      await m.includeExisting(id);
      await pumpEventQueue();
      expect(m.rules.single.scope, SyncScope.all);
      final asked = mac.incoming.questions.single;
      expect((asked.wider, asked.count), (true, 41));
      expect(dest(id, mac).earlierAsked, isTrue);
      // Meanwhile new files go on.
      put('newer.png');
      await look();
      expect(mac.files(), ['new.png', 'newer.png']);

      allow(mac, id);
      expect(ipad.incoming.decline(pixel.id, id), isNull);
      await look();
      expect(mac.files(), hasLength(43));
      expect(dest(id, mac).scopeAllowed, SyncScope.all);
      expect(ipad.files(), ['new.png', 'newer.png']);
      expect(dest(id, ipad).earlierDeclined, isTrue);
      expect(dest(id, ipad).state, SyncDestState.upToDate);
      // The no is not asked about again by itself.
      final asks = client.asks;
      await look();
      timers.elapse(const Duration(minutes: 30));
      await m.settled();
      expect(client.asks, asks);
      expect(ipad.incoming.questions, isEmpty);
      // New files still reach the device that said no.
      put('last.png');
      await look();
      expect(ipad.files(), ['last.png', 'new.png', 'newer.png']);
      // Asked again only on the user's wish.
      await m.askAgain(id, ipad.id);
      await pumpEventQueue();
      expect(ipad.incoming.questions.single.wider, isTrue);
      allow(ipad, id);
      await look();
      expect(ipad.files(), hasLength(44));
      // Once: nothing of it comes again.
      await look();
      expect(mac.files(), hasLength(44));
      expect(mac.files().where((f) => f.contains('(2)')), isEmpty);
    });

    test('a file made while the folder was written down, or before the '
        'device answered, goes after the yes', () async {
      put42();
      // Written this very moment: not part of what was there before.
      put('during.png');
      final id = await rule();
      put('before approval.png');
      await look();
      expect(mac.files(), isEmpty);
      allow(mac, id);
      await look();
      expect(mac.files(), ['before approval.png', 'during.png']);
    });

    test('an empty folder is a rule for what comes', () async {
      expect((await m.measure(src.path)).count, 0);
      expect((await m.measure(src.path)).readable, isTrue);
      final id = await rule();
      allow(mac, id);
      put('first.png');
      await look();
      expect(mac.files(), ['first.png']);
    });

    test('the editor gets the count and the size, and "not readable" is '
        'never "empty"', () async {
      put42();
      put('Trip/a.png', text: 'abcd', old: true);
      final count = await m.measure(src.path);
      expect((count.count, count.readable, count.complete), (43, true, true));
      expect(count.bytes, greaterThan(43));
      final none = await m.measure('${tmp.path}/nowhere');
      expect((none.count, none.readable), (0, false));
      Directory('${src.path}/locked').createSync();
      Process.runSync('chmod', ['000', '${src.path}/locked']);
      final part = await m.measure(src.path);
      expect((part.count, part.readable, part.complete), (43, true, false));
    });

    test('a folder cannot be a source when it overlaps the receiving '
        'folder, an incoming folder or another rule, or has a rule', () async {
      Future<SyncFolderIssue?> tryRule(String path) async =>
          (await m.createRule(
            path: path,
            scope: SyncScope.fresh,
            destinations: [SyncTarget(mac.id, 'MacBook Pro')],
          )).issue;
      final inbox = Directory('${tmp.path}/phone-inbox/sub')
        ..createSync(recursive: true);
      expect(await tryRule(inbox.path), SyncFolderIssue.overlapsReceiving);
      expect(await tryRule(tmp.path), SyncFolderIssue.overlapsReceiving);
      final incoming = Directory('${tmp.path}/From Mac')..createSync();
      m.incomingFolders = () => [incoming.path];
      expect(await tryRule(incoming.path), SyncFolderIssue.overlapsIncoming);
      expect(await tryRule('${tmp.path}/nowhere'), SyncFolderIssue.unreadable);
      final id = await rule();
      expect(await tryRule(src.path), SyncFolderIssue.alreadySetUp);
      expect(m.ruleFor('${src.path}/'), id);
      final inside = Directory('${src.path}/Trip')..createSync();
      expect(await tryRule(inside.path), SyncFolderIssue.overlapsRule);
      expect(await tryRule(src.parent.path), SyncFolderIssue.overlapsRule);
      expect(m.rules, hasLength(1));
      expect(m.sources, [src.path]);
    });

    test('an iPhone or iPad is never a source', () async {
      await closeSender();
      await openSender(canSend: false);
      final made = await m.createRule(
        path: src.path,
        scope: SyncScope.fresh,
        destinations: [SyncTarget(mac.id, 'MacBook Pro')],
      );
      expect(made.issue, SyncFolderIssue.notHere);
      expect(timers.waits, isEmpty);
    });

    test('a device added later gets a baseline and a question of its '
        'own, and nothing of another device\'s permission', () async {
      final id = await rule();
      allow(mac, id);
      put('one.png');
      await look();
      expect(mac.files(), ['one.png']);
      expect(await m.addDestination(id, SyncTarget(ipad.id, 'iPad')), isTrue);
      await m.settled();
      await pumpEventQueue();
      expect(ipad.incoming.questions, hasLength(1));
      put('two.png');
      await look();
      // Not allowed there: nothing arrived, whatever the Mac allows.
      expect(ipad.files(), isEmpty);
      expect(ipad.events.whereType<SyncBatchStarted>(), isEmpty);
      expect(dest(id, ipad).state, SyncDestState.waitingForApproval);
      allow(ipad, id);
      await look();
      // Its baseline is the moment it was added: "one" was there.
      expect(ipad.files(), ['two.png']);
      expect(mac.files(), ['one.png', 'two.png']);
    });
  });

  group('Several devices', () {
    late Dev third;

    setUp(() async {
      third = Dev(thirdPeer, tmp);
      devs[third.id] = third;
      await third.start();
      third.online = false;
    });

    test('one allows, one declines, one is away: each by itself; then '
        'the third comes back and allows late', () async {
      final id = await rule(to: [mac, ipad, third]);
      allow(mac, id);
      expect(ipad.incoming.decline(pixel.id, id), isNull);
      put('a.png');
      put('b.png');
      await look();
      expect(mac.files(), ['a.png', 'b.png']);
      expect(dest(id, mac).state, SyncDestState.upToDate);
      expect(ipad.files(), isEmpty);
      expect(dest(id, ipad).state, SyncDestState.declined);
      expect(dest(id, ipad).pending, 0);
      final away = dest(id, third);
      expect(away.state, SyncDestState.offline);
      expect(
        (away.pending, away.needsApproval, away.reachable),
        (2, true, false),
      );
      expect(third.incoming.questions, isEmpty);

      // No request loops: the device that said no hears nothing more.
      final asks = client.asks;
      await look();
      timers.elapse(const Duration(hours: 1));
      await m.settled();
      expect(ipad.incoming.questions, isEmpty);
      expect(ipad.events.whereType<SyncAsked>(), hasLength(1));

      // The third is found again: asked at once.
      third.online = true;
      await m.deviceSeen(third.id);
      await pumpEventQueue();
      expect(client.asks, greaterThan(asks));
      expect(third.incoming.questions, hasLength(1));
      expect(dest(id, third).state, SyncDestState.waitingForApproval);
      put('c.png');
      await look();
      expect(third.files(), isEmpty);
      // It allows much later; the next question finds the yes, without
      // anyone doing anything here.
      allow(third, id);
      timers.elapse(const Duration(minutes: 10));
      await m.settled();
      expect(third.files(), ['a.png', 'b.png', 'c.png']);
      expect(mac.files(), ['a.png', 'b.png', 'c.png']);
      expect(dest(id, third).state, SyncDestState.upToDate);
    });

    test('ask again after a no: only on the user\'s wish, as a new '
        'question from a baseline of now', () async {
      final id = await rule(to: [ipad]);
      ipad.incoming.decline(pixel.id, id);
      put('while declined.png');
      await look();
      expect(dest(id, ipad).state, SyncDestState.declined);
      await m.askAgain(id, ipad.id);
      await pumpEventQueue();
      expect(ipad.incoming.questions, hasLength(1));
      expect(dest(id, ipad).state, SyncDestState.waitingForApproval);
      allow(ipad, id);
      put('after.png');
      await look();
      expect(ipad.files(), ['after.png']);
    });

    test('a device that is away shows what waits for it and catches up '
        'alone when it returns', () async {
      final id = await rule(to: [mac, ipad]);
      allow(mac, id);
      allow(ipad, id);
      await look();
      ipad.online = false;
      for (final name in ['1.png', '2.png', '3.png']) {
        put(name);
      }
      await look();
      expect(mac.files(), hasLength(3));
      expect(dest(id, ipad).state, SyncDestState.offline);
      expect(
        (dest(id, ipad).pending, dest(id, ipad).needsApproval),
        (3, false),
      );
      final batches = mac.events.whereType<SyncBatchStarted>().length;
      ipad.online = true;
      await m.deviceSeen(ipad.id);
      await pumpEventQueue();
      expect(ipad.files(), hasLength(3));
      expect(dest(id, ipad).saved, 3);
      // No repeat for the Mac.
      expect(mac.events.whereType<SyncBatchStarted>(), hasLength(batches));
      expect(mac.told, hasLength(3));
    });
  });

  group('Pause, stop, revoke', () {
    test('pause blocks asking and sending, also when a device comes '
        'back; resume sends what appeared and is still there', () async {
      final id = await rule(to: [mac, ipad]);
      allow(mac, id);
      await look();
      m.pause(id);
      expect(m.rules.single.paused, isTrue);
      expect(m.rules.single.state, SyncRuleState.paused);
      expect(dest(id, mac).state, SyncDestState.paused);
      put('kept.png');
      put('deleted.png');
      await look();
      final asks = client.asks;
      await m.deviceSeen(mac.id);
      await m.deviceSeen(ipad.id);
      timers.elapse(const Duration(minutes: 10));
      await m.settled();
      expect(mac.files(), isEmpty);
      expect(client.asks, asks);
      expect(dest(id, mac).pending, 2);
      File('${src.path}/deleted.png').deleteSync();
      await m.resume(id);
      await pumpEventQueue();
      expect(mac.files(), ['kept.png']);
      expect(m.rules.single.paused, isFalse);
    });

    test('stop: nothing more is looked at or sent, each device is told '
        '(one that is away, when it returns), files stay', () async {
      final id = await rule(to: [mac, ipad]);
      allow(mac, id);
      allow(ipad, id);
      put('a.png');
      await look();
      ipad.online = false;
      put('never.png');
      await look(1);
      await m.stopRule(id);
      await pumpEventQueue();
      expect(m.rules, isEmpty);
      expect(mac.incoming.folders.single.state, SyncState.ended);
      expect(ipad.incoming.folders.single.state, SyncState.allowed);
      expect(store.sync.rules('tag', ended: true), hasLength(1));
      await look();
      expect(mac.files(), ['a.png']);
      // Told when it is back; then nothing of the rule is kept.
      ipad.online = true;
      await m.deviceSeen(ipad.id);
      await pumpEventQueue();
      expect(ipad.incoming.folders.single.state, SyncState.ended);
      expect(store.sync.rules('tag', ended: true), isEmpty);
      expect(ipad.files(), ['a.png']);
      // The folder can be set up anew, as another rule.
      final again = await rule();
      expect(again, isNot(id));
      expect(mac.incoming.questions, hasLength(1));
    });

    test('removing one device leaves the others; it is told', () async {
      final id = await rule(to: [mac, ipad]);
      allow(mac, id);
      allow(ipad, id);
      await look();
      await m.removeDestination(id, ipad.id);
      await pumpEventQueue();
      expect(m.rules.single.destinations.map((d) => d.device), [mac.id]);
      expect(ipad.incoming.folders.single.state, SyncState.ended);
      put('a.png');
      await look();
      expect(mac.files(), ['a.png']);
      expect(ipad.files(), isEmpty);
    });

    test('stop receiving on the other device: the sender learns it at '
        'its next batch, drops what waited and stops trying', () async {
      final id = await rule();
      allow(mac, id);
      put('a.png');
      await look();
      expect(mac.incoming.stopReceiving(pixel.id, id), isNull);
      put('b.png');
      await look();
      expect(mac.files(), ['a.png']);
      expect(dest(id, mac).state, SyncDestState.stopped);
      expect(dest(id, mac).pending, 0);
      final asks = client.asks;
      put('c.png');
      await look();
      timers.elapse(const Duration(hours: 1));
      await m.settled();
      expect(client.asks, asks);
      expect(mac.files(), ['a.png']);
      expect(mac.incoming.questions, isEmpty);
    });

    test('the other device holds the rule for ended: it is asked like a '
        'first time', () async {
      final id = await rule();
      allow(mac, id);
      put('a.png');
      await look();
      final book = mac.incoming.bookFor('tag')!;
      book.save(book.rule(pixel.id, id)!.endedBySender());
      put('b.png');
      await look();
      expect(mac.files(), ['a.png']);
      timers.elapse(const Duration(minutes: 1));
      await m.settled();
      await pumpEventQueue();
      expect(mac.incoming.questions, hasLength(1));
      expect(dest(id, mac).needsApproval, isTrue);
      allow(mac, id);
      await look();
      expect(mac.files(), ['a.png', 'b.png']);
    });

    test('a device that allows new files only refuses a batch of earlier '
        'ones: they wait, new files go on', () async {
      put42();
      final id = await rule(scope: SyncScope.all);
      allow(mac, id);
      // The sender learns of the yes while a send by hand is in the way.
      manual.add(mac.id);
      await look();
      expect(dest(id, mac).scopeAllowed, SyncScope.all);
      expect(dest(id, mac).pending, 42);
      // The permission there is narrowed behind the sender's back.
      final book = mac.incoming.bookFor('tag')!;
      final record = book.rule(pixel.id, id)!;
      book.save(
        SyncRecord(
          sender: record.sender,
          rule: id,
          folder: record.folder,
          state: SyncState.allowed,
          scope: SyncScope.fresh,
          wider: SyncWider.declined,
          askedScope: SyncScope.all,
          destination: record.destination,
        ),
      );
      manual.clear();
      put('new.png');
      await look();
      expect(mac.files(), ['new.png']);
      expect(dest(id, mac).scopeAllowed, SyncScope.fresh);
      expect(dest(id, mac).earlierWaiting, 42);
      timers.elapse(const Duration(hours: 1));
      await m.settled();
      expect(dest(id, mac).earlierDeclined, isTrue);
      expect(dest(id, mac).state, SyncDestState.upToDate);
      expect(client.uploads, 1);
      expect(mac.files(), ['new.png']);
    });

    test('the other device forgot the rule (its database was lost): it '
        'is asked like a first time, never taken for a yes', () async {
      final id = await rule();
      allow(mac, id);
      put('a.png');
      await look();
      mac.store!.keepOnly(null);
      put('b.png');
      await look();
      expect(mac.files(), ['a.png']);
      timers.elapse(const Duration(minutes: 1));
      await m.settled();
      await pumpEventQueue();
      expect(mac.incoming.questions, hasLength(1));
      expect(dest(id, mac).state, SyncDestState.waitingForApproval);
      allow(mac, id);
      await look();
      // What it had is not sent again.
      expect(mac.files(), ['a.png', 'b.png']);
    });
  });

  group('Files', () {
    late String id;

    setUp(() async {
      id = await rule();
      allow(mac, id);
      await look();
    });

    File there(String rel, String text) =>
        File('${mac.inbox.path}/Screenshots/$rel')
          ..createSync(recursive: true)
          ..writeAsStringSync(text);

    test('a file that is there already, byte for byte, is "already '
        'there": no upload, no message, counted apart', () async {
      there('same.png', 'the very same');
      put('same.png', text: 'the very same');
      await look();
      expect(mac.files(), ['same.png']);
      expect(client.uploads, 0);
      expect((dest(id, mac).saved, dest(id, mac).matched), (0, 1));
      expect(dest(id, mac).state, SyncDestState.upToDate);
      expect(mac.sink.arrivals, isEmpty);
      expect(mac.events.whereType<SyncBatchStarted>(), isEmpty);
    });

    test('the same name and size with other contents, or another size: '
        'both files are kept, under the next free name', () async {
      there('shot.png', 'AAAA');
      there('note.txt', 'short');
      put('shot.png', text: 'BBBB');
      put('note.txt', text: 'much longer');
      await look();
      expect(mac.files(), [
        'note (2).txt',
        'note.txt',
        'shot (2).png',
        'shot.png',
      ]);
      expect(
        File('${mac.inbox.path}/Screenshots/shot.png').readAsStringSync(),
        'AAAA',
      );
      expect(dest(id, mac).saved, 2);
      // And not once more on the next look.
      await look();
      expect(mac.files().where((f) => f.contains('(3)')), isEmpty);
    });

    test('files keep their folders inside the rule\'s folder, batch '
        'after batch', () async {
      put('Trip/day 1/a.png');
      await look();
      put('Trip/day 1/b.png');
      put('Trip/c.png');
      await look();
      expect(mac.files(), [
        'Trip/c.png',
        'Trip/day 1/a.png',
        'Trip/day 1/b.png',
      ]);
    });

    test('a file that cannot be read stays waiting and is said; the '
        'others go', () async {
      final locked = put('locked.png');
      put('fine.png');
      Process.runSync('chmod', ['000', locked.path]);
      await look();
      expect(mac.files(), ['fine.png']);
      expect((dest(id, mac).pending, dest(id, mac).unreadable), (1, 1));
      expect(dest(id, mac).state, SyncDestState.waiting);
      Process.runSync('chmod', ['644', locked.path]);
      await look();
      expect(mac.files(), ['fine.png', 'locked.png']);
    });

    test('a file that is still being written waits until it is the '
        'same on two looks, and goes as it is then', () async {
      final file = put('big.mov', text: 'part 1');
      await look(1);
      file.writeAsStringSync('part 1, part 2', flush: true);
      await look(1);
      expect(mac.files(), isEmpty);
      expect(dest(id, mac).pending, 0);
      await look(1);
      expect(mac.files(), ['big.mov']);
      expect(
        File('${mac.inbox.path}/Screenshots/big.mov').readAsStringSync(),
        'part 1, part 2',
      );
    });

    test('a waiting file that changes goes in its latest form, once', () async {
      mac.online = false;
      final file = put('draft.txt', text: 'one');
      await look();
      expect(dest(id, mac).pending, 1);
      file.writeAsStringSync('one and two', flush: true);
      await look();
      mac.online = true;
      await look();
      expect(mac.files(), ['draft.txt']);
      expect(
        File('${mac.inbox.path}/Screenshots/draft.txt').readAsStringSync(),
        'one and two',
      );
    });

    test('a file deleted before it was delivered is dropped, but only '
        'by a look that could read the folder', () async {
      mac.online = false;
      final file = put('gone.png');
      put('stays.png');
      await look();
      expect(dest(id, mac).pending, 2);
      // The folder cannot be read: that proves nothing.
      Process.runSync('chmod', ['000', src.path]);
      await look();
      expect(m.rules.single.state, SyncRuleState.sourceNoAccess);
      expect(dest(id, mac).state, SyncDestState.sourceLost);
      expect(dest(id, mac).pending, 2);
      Process.runSync('chmod', ['755', src.path]);
      file.deleteSync();
      await look();
      expect(m.rules.single.state, SyncRuleState.watching);
      expect(dest(id, mac).pending, 1);
      mac.online = true;
      await look();
      expect(mac.files(), ['stays.png']);
    });

    test('the folder is gone (its disk is away): what waits is kept, '
        'and goes when the folder is back', () async {
      mac.online = false;
      put('a.png');
      await look();
      final parked = '${tmp.path}/parked';
      src.renameSync(parked);
      mac.online = true;
      await look();
      expect(m.rules.single.state, SyncRuleState.sourceGone);
      expect(dest(id, mac).state, SyncDestState.sourceLost);
      expect(mac.files(), isEmpty);
      expect(
        await m.folderChosenAgain(id, parked),
        SyncFolderIssue.anotherFolder,
      );
      expect(
        await m.folderChosenAgain(id, src.path),
        SyncFolderIssue.unreadable,
      );
      Directory(parked).renameSync(src.path);
      expect(await m.folderChosenAgain(id, src.path), isNull);
      await look();
      expect(mac.files(), ['a.png']);
    });

    test('a delivered file that is renamed, moved or edited in place is '
        'not sent again; nor is a deletion mirrored', () async {
      final file = put('IMG_1.png', text: 'picture one');
      put('other.png', text: 'picture two');
      await look();
      expect(mac.files(), ['IMG_1.png', 'other.png']);
      file.renameSync('${src.path}/Holiday.png');
      await look();
      Directory('${src.path}/Album').createSync();
      File('${src.path}/Holiday.png').renameSync('${src.path}/Album/H.png');
      await look();
      File('${src.path}/other.png').writeAsStringSync('edited in place');
      await look();
      File('${src.path}/Album/H.png').deleteSync();
      await look();
      expect(mac.files(), ['IMG_1.png', 'other.png']);
      expect(dest(id, mac).saved, 2);
      expect(client.uploads, 2);
      expect(
        File('${mac.inbox.path}/Screenshots/other.png').readAsStringSync(),
        'picture two',
      );
    });

    test('a new file under the name of a delivered one that was deleted '
        'is a new file', () async {
      put('shot.png', text: 'first');
      await look();
      File('${src.path}/shot.png').deleteSync();
      await look();
      put('shot.png', text: 'second picture');
      await look();
      expect(mac.files(), ['shot (2).png', 'shot.png']);
    });

    test('an earlier file that is renamed stays an earlier file', () async {
      await m.stopRule(id);
      put('old.png', text: 'from before', old: true);
      final second = await rule();
      allow(mac, second);
      await look();
      final old = File('${src.path}/old.png');
      final time = old.lastModifiedSync();
      old.renameSync('${src.path}/renamed.png');
      File('${src.path}/renamed.png').setLastModifiedSync(time);
      await look();
      expect(mac.files(), isEmpty);
      expect(dest(second, mac).pending, 0);
    });

    test('links that leave the folder, hidden and half-written files '
        'are never sent', () async {
      File('${tmp.path}/secret.txt').writeAsStringSync('secret');
      Link('${src.path}/leak.txt').createSync('${tmp.path}/secret.txt');
      put('.hidden');
      put('movie.mov.crdownload');
      put('x.png.screensync.part');
      put('ok.png');
      await look();
      expect(mac.files(), ['ok.png']);
    });

    test('what auto-sync saved on this device is never sent on by a '
        'rule', () async {
      final arrived = put('from the Mac.png');
      store.sync.bookDeliver(
        'tag',
        mac.id,
        '00000000000000ff',
        'd1',
        'from the Mac.png',
        destination: src.path,
        path: syncPathKey(arrived.path),
        at: clock,
      );
      put('mine.png');
      await look();
      expect(mac.files(), ['mine.png']);
    });
  });

  group('Interruptions', () {
    test('the answer to a save is lost: the device\'s book is asked, '
        'nothing is written twice and nothing is told twice', () async {
      final id = await rule();
      allow(mac, id);
      await look();
      put('a.png');
      put('b.png');
      client.loseAnswerOf = 1;
      await look();
      // Both are there; the sender knows of one end only.
      expect(mac.files(), ['a.png', 'b.png']);
      expect(dest(id, mac).pending, greaterThanOrEqualTo(1));
      expect(dest(id, mac).state, SyncDestState.waiting);
      final uploads = client.uploads;
      // The user deletes the copy meanwhile: it is not brought back.
      for (final name in mac.files()) {
        File('${mac.inbox.path}/Screenshots/$name').deleteSync();
      }
      timers.elapse(const Duration(seconds: 5));
      await m.settled();
      await pumpEventQueue();
      expect(client.uploads, uploads);
      expect(dest(id, mac).pending, 0);
      expect(dest(id, mac).saved, 2);
      expect(mac.files(), isEmpty);
      expect(mac.told..sort(), ['a.png', 'b.png']);
      expect(dest(id, mac).state, SyncDestState.upToDate);
    });

    test('the device goes away before a file is saved: it is sent when '
        'the device is back, once', () async {
      final id = await rule();
      allow(mac, id);
      await look();
      put('a.png');
      await mac.stop();
      await look();
      expect(dest(id, mac).pending, 1);
      await mac.start();
      await m.deviceSeen(mac.id);
      await pumpEventQueue();
      expect(mac.files(), ['a.png']);
      expect(mac.told, ['a.png']);
    });

    test('both sides restart in the middle of a first import of 42 '
        'files: every file arrives once, and is told once', () async {
      await closeSender();
      await openSender(batchFiles: 10);
      put42();
      final id = await rule(scope: SyncScope.all);
      allow(mac, id);
      // The answer to the 14th upload is lost, and the app is closed.
      client.loseAnswerOf = 14;
      await look(1);
      expect(mac.files().length, inInclusiveRange(14, 20));
      await closeSender();
      await mac.stop();
      await mac.start();
      await openSender(batchFiles: 10);
      await look();
      expect(mac.files(), hasLength(42));
      expect(mac.files().where((f) => f.contains('(2)')), isEmpty);
      expect(dest(id, mac).saved, 42);
      expect(dest(id, mac).pending, 0);
      expect(mac.told.toSet(), hasLength(42));
      expect(mac.told, hasLength(42));
      // And after one more restart nothing moves.
      final uploads = client.uploads;
      await closeSender();
      await openSender();
      await look();
      expect(client.uploads, uploads);
      expect(mac.told, hasLength(42));
    });

    test('the user of the other device stops one batch: that is no '
        'revocation, and the rest comes later', () async {
      final id = await rule();
      allow(mac, id);
      await look();
      for (var i = 0; i < 6; i++) {
        put('$i.bin', text: 'x' * (512 * 1024));
      }
      var cancelled = false;
      mac.receiver!.syncEvents.listen((event) {
        if (event is SyncProgress && event.done >= 1 && !cancelled) {
          cancelled = true;
          mac.receiver!.cancel();
        }
      });
      await look();
      expect(cancelled, isTrue);
      expect(dest(id, mac).needsApproval, isFalse);
      expect(mac.incoming.folders.single.state, SyncState.allowed);
      // Later, by itself.
      timers.elapse(const Duration(minutes: 1));
      await m.settled();
      expect(mac.files(), hasLength(6));
      expect(dest(id, mac).state, SyncDestState.upToDate);
    });
  });

  group('Other devices and limits', () {
    test('a device that does not say it knows auto-sync never gets a '
        'question or a file of a rule; it needs an update', () async {
      await mac.stop();
      mac.hasBook = false;
      await mac.start();
      final id = await rule();
      put('a.png');
      await look();
      timers.elapse(const Duration(hours: 1));
      await m.settled();
      expect(client.asks, 0);
      expect(client.uploads, 0);
      expect(mac.manual, isEmpty);
      expect(mac.files(), isEmpty);
      expect(mac.inbox.listSync(), isEmpty);
      expect(dest(id, mac).state, SyncDestState.needsUpdate);
      expect(dest(id, mac).pending, 1);
      // It is updated: asked like any other.
      await mac.stop();
      mac.hasBook = true;
      await mac.start();
      await m.deviceSeen(mac.id);
      await pumpEventQueue();
      expect(mac.incoming.questions, hasLength(1));
      expect(dest(id, mac).state, SyncDestState.waitingForApproval);
    });

    test('a device that is busy with a request by hand is tried again '
        'later, with growing waits; a reconnect tries at once', () async {
      final id = await rule();
      allow(mac, id);
      await look();
      // Someone sends to the Mac by hand, and it asks its user.
      final answer = Completer<bool>();
      mac.decide = (_) => answer.future;
      final other = LossyClient();
      addTearDown(other.close);
      final byHand = await other.offer(
        mac.base!,
        count: 1,
        bytes: 1,
        kind: OfferKind.files,
        from: ipadPeer,
      );
      expect(byHand!.state, OfferState.asking);
      put('a.png');
      await look();
      expect(mac.files(), isEmpty);
      expect(dest(id, mac).state, SyncDestState.waiting);
      expect(timers.waits, contains(const Duration(seconds: 5)));
      timers.elapse(const Duration(seconds: 5));
      await m.settled();
      expect(mac.files(), isEmpty);
      expect(timers.waits, contains(const Duration(seconds: 15)));
      expect(mac.incoming.folders.single.state, SyncState.allowed);
      // The request by hand is over.
      answer.complete(false);
      await pumpEventQueue();
      await m.deviceSeen(mac.id);
      await pumpEventQueue();
      expect(mac.files(), ['a.png']);
      expect(timers.waits, isNot(contains(const Duration(seconds: 45))));
    });

    test('a send by hand from this device comes first: no batch starts '
        'to that device meanwhile', () async {
      final id = await rule(to: [mac, ipad]);
      allow(mac, id);
      allow(ipad, id);
      await look();
      manual.add(mac.id);
      put('a.png');
      await look();
      expect(mac.files(), isEmpty);
      expect(ipad.files(), ['a.png']);
      manual.clear();
      timers.elapse(const Duration(minutes: 1));
      await m.settled();
      expect(mac.files(), ['a.png']);
    });

    test('the other device cannot save there: "free up space", what '
        'waits is kept and goes when it can', () async {
      final id = await rule(to: [mac, ipad]);
      allow(mac, id);
      allow(ipad, id);
      await look();
      final folder = Directory('${mac.inbox.path}/Screenshots')..createSync();
      Process.runSync('chmod', ['555', folder.path]);
      put('a.png');
      await look();
      expect(dest(id, mac).state, SyncDestState.receiverFull);
      expect(dest(id, mac).pending, 1);
      expect(ipad.files(), ['a.png']);
      Process.runSync('chmod', ['755', folder.path]);
      timers.elapse(const Duration(minutes: 1));
      await m.settled();
      expect(mac.files(), ['a.png']);
      expect(dest(id, mac).state, SyncDestState.upToDate);
    });

    test('a batch that moves is shown with real progress, for the rule '
        'and for the home indicator', () async {
      final id = await rule();
      allow(mac, id);
      await look();
      put('film.bin', text: 'x' * (3 * 1024 * 1024));
      final seen = <SyncTransferView>[];
      final states = <SyncDestState>{};
      m.addListener(() {
        seen.addAll(m.transfers);
        states.add(dest(id, mac).state);
      });
      await look();
      expect(states, contains(SyncDestState.copying));
      expect(seen, isNotEmpty);
      expect(seen.first.folder, 'Screenshots');
      expect(seen.first.deviceName, 'MacBook Pro');
      expect(seen.first.progress.count, 1);
      expect(seen.first.progress.bytes, 3 * 1024 * 1024);
      expect(seen.last.progress.sent, greaterThan(0));
      expect(m.transfers, isEmpty);
      expect(dest(id, mac).progress, isNull);
    });
  });

  group('Looking by itself', () {
    test('a device the list does not show is looked for when there is '
        'work for it, less and less often while it stays away, and not '
        'at all when there is none', () async {
      final id = await rule();
      allow(mac, id);
      await look();
      unlisted.add(mac.id);
      seeks.clear();
      final asks = client.asks;
      // Nothing to do: nobody is looked for.
      timers.elapse(const Duration(minutes: 5));
      await m.settled();
      expect(seeks, isEmpty);
      expect(client.asks, asks);
      // Something to send, and the device is there.
      put('a.png');
      await look();
      expect(seeks, isNotEmpty);
      expect(mac.files(), ['a.png']);
      expect(dest(id, mac).reachable, isTrue);
      // It goes away with a file waiting.
      await mac.stop();
      put('b.png');
      await look();
      expect(dest(id, mac).state, SyncDestState.offline);
      seeks.clear();
      for (var minute = 0; minute < 30; minute++) {
        timers.elapse(const Duration(minutes: 1));
        await m.settled();
      }
      // Sixty looks into the folder in that time; far fewer searches.
      expect(seeks.length, inInclusiveRange(4, 12));
      await mac.start();
      await m.deviceSeen(mac.id);
      expect(mac.files(), ['a.png', 'b.png']);
    });

    test('a change in the folder is gathered for two seconds, then '
        'looked at; the file goes once it is the same on two looks', () async {
      final id = await rule();
      allow(mac, id);
      await look();
      put('a.png');
      changes.add(null);
      changes.add(null);
      await pumpEventQueue();
      expect(
        timers.waits.where((w) => w == const Duration(seconds: 2)),
        hasLength(1),
      );
      timers.elapse(const Duration(seconds: 2));
      await m.settled();
      expect(mac.files(), isEmpty);
      timers.elapse(const Duration(seconds: 2));
      await m.settled();
      expect(mac.files(), ['a.png']);
    });

    test('without any event, the folder is looked into every half '
        'minute', () async {
      final id = await rule();
      allow(mac, id);
      await look();
      put('a.png');
      timers.elapse(const Duration(seconds: 29));
      await m.settled();
      expect(dest(id, mac).pending, 0);
      timers.elapse(const Duration(seconds: 1));
      await m.settled();
      timers.elapse(const Duration(seconds: 2));
      await m.settled();
      expect(mac.files(), ['a.png']);
    });

    test('the log names no file and no folder', () async {
      final id = await rule();
      allow(mac, id);
      put('private name.png');
      await look();
      expect(log, isNotEmpty);
      for (final line in log) {
        expect(line, isNot(contains('private')));
        expect(line, isNot(contains('Screenshots')));
        expect(line, isNot(contains(tmp.path)));
      }
    });
  });

  group('The database', () {
    test('a database that had to be started anew says so once; nothing '
        'is copied until a folder is set up again', () async {
      final id = await rule();
      allow(mac, id);
      await closeSender();
      dbFile.writeAsStringSync('this is no database, ' * 300);
      await openSender();
      expect(m.lostRules, isTrue);
      expect(m.rules, isEmpty);
      put('a.png');
      await look();
      expect(mac.files(), isEmpty);
      expect(client.uploads, 0);
      m.acknowledgeLoss();
      expect(m.lostRules, isFalse);
    });

    test('a database that fails suspends auto-sync; it can be tried '
        'again', () async {
      final id = await rule();
      allow(mac, id);
      await look();
      store.database.execute('DROP TABLE sync_pending');
      put('a.png');
      await look();
      expect(m.suspended, isTrue);
      expect(m.available, isFalse);
      expect(mac.files(), isEmpty);
      expect(m.rules, isEmpty);
      syncSchemaStepForTest(store);
      expect(m.recover(), isTrue);
      expect(m.suspended, isFalse);
      await look();
      expect(mac.files(), ['a.png']);
    });

    test(
      'without a database there are no rules, and none can be made',
      () async {
        final none = SyncManager(
          store: null,
          circle: () => 'tag',
          me: () => pixel,
          client: client,
          find: (_) => null,
          receivingFolder: () => tmp.path,
          timer: timers.make,
        );
        addTearDown(none.close);
        expect(none.available, isFalse);
        expect(none.canUse(src.path), SyncFolderIssue.unavailable);
        expect(none.rules, isEmpty);
      },
    );

    test('a new key: the rules of the circle before are dropped with '
        'it', () async {
      await rule();
      store.keepOnly('another');
      m.keyChanged();
      expect(m.rules, isEmpty);
      expect(store.sync.rules('tag'), isEmpty);
    });
  });

  group('Activity', () {
    late String id;

    setUp(() async {
      id = await rule();
      allow(mac, id);
      await look();
    });

    List<ActivityOp> sentOps() => history.page()!.ops;
    List<ActivityOp> gotOps() => mac.activity.page()!.ops;

    test('a batch is one record on the device that copies and one on the '
        'device that receives, each marked as auto-sync', () async {
      put('a.png', text: 'aa');
      put('Trip/b.png', text: 'bbb');
      await look();
      final sent = sentOps().single;
      expect(sent.direction, ActivityDirection.sent);
      expect(sent.kind, ActivityKind.autoSync);
      expect(sent.folder, 'Screenshots');
      expect(sent.rule, id);
      expect(sent.result, ActivityResult.done);
      expect(sent.at, clock);
      expect(sent.peers, [ActivityPeer(mac.id, 'MacBook Pro')]);
      final files = history.files(sent.id);
      expect(
        {for (final f in files) (f.folder, f.name, f.bytes)},
        {(null, 'a.png', 2), ('Trip', 'b.png', 3)},
      );
      expect(
        files.firstWhere((f) => f.name == 'a.png').localPath,
        '${src.path}/a.png',
      );
      final outcomes = history.outcomes(sent.id);
      expect(outcomes.map((o) => o.outcome).toSet(), {
        ActivityOutcome.delivered,
      });
      expect(outcomes.map((o) => o.savedAs).toSet(), {'a.png', 'Trip/b.png'});

      final got = gotOps().single;
      expect(got.direction, ActivityDirection.received);
      expect(got.kind, ActivityKind.autoSync);
      expect(got.folder, 'Screenshots');
      expect(got.rule, id);
      expect(got.peers, [ActivityPeer(pixel.id, 'Pixel 8')]);
      final saved = mac.activity.files(got.id);
      expect(
        {for (final f in saved) (f.folder, f.localName, f.bytes)},
        {(null, 'a.png', 2), ('Trip', 'b.png', 3)},
      );
      expect(
        saved.firstWhere((f) => f.localName == 'a.png').localPath,
        '${mac.inbox.path}/Screenshots/a.png',
      );
      expect(mac.activity.fileState(saved.first), ActivityFileState.here);
    });

    test('a batch that is saved quietly is in the history all the '
        'same', () async {
      mac.incoming.changeAfterArrival(pixel.id, id, AfterArrival.quiet);
      put('a.png');
      await look();
      expect(mac.sink.arrivals, isEmpty);
      expect(gotOps().single.fileCount, 1);
    });

    test('a look that copies nothing records nothing, however often', () async {
      await look();
      await look();
      expect(sentOps(), isEmpty);
      expect(gotOps(), isEmpty);
      put('a.png');
      await look();
      await look();
      await look();
      expect(sentOps(), hasLength(1));
      expect(gotOps(), hasLength(1));
    });

    test('files that are all there already are no transfer: nothing is '
        'recorded on either device', () async {
      File('${mac.inbox.path}/Screenshots/same.png')
        ..createSync(recursive: true)
        ..writeAsStringSync('the very same');
      put('same.png', text: 'the very same');
      await look();
      expect(dest(id, mac).matched, 1);
      expect(sentOps(), isEmpty);
      expect(gotOps(), isEmpty);
    });

    test('in a batch that copies something, a file that was there is '
        '"already there"', () async {
      File('${mac.inbox.path}/Screenshots/same.png')
        ..createSync(recursive: true)
        ..writeAsStringSync('the very same');
      put('same.png', text: 'the very same');
      put('new.png');
      await look();
      final op = sentOps().single;
      final names = {for (final f in history.files(op.id)) f.item: f.name};
      expect(
        {for (final o in history.outcomes(op.id)) names[o.item]: o.outcome},
        {
          'new.png': ActivityOutcome.delivered,
          'same.png': ActivityOutcome.alreadyThere,
        },
      );
      // The device that receives tells of what it wrote, and no more.
      expect(
        mac.activity.files(gotOps().single.id).single.localName,
        'new.png',
      );
    });

    test('an answer that is lost: each file is in each history once, and '
        'nothing is recorded as arriving twice', () async {
      put('a.png');
      put('b.png');
      client.loseAnswerOf = 1;
      await look();
      timers.elapse(const Duration(seconds: 5));
      await m.settled();
      await pumpEventQueue();
      expect(dest(id, mac).saved, 2);
      final sent = [
        for (final op in sentOps())
          for (final f in history.files(op.id)) f.name,
      ]..sort();
      expect(sent, ['a.png', 'b.png']);
      final got = [
        for (final op in gotOps())
          for (final f in mac.activity.files(op.id)) f.localName,
      ]..sort();
      expect(got, ['a.png', 'b.png']);
    });

    test('clearing the history on both devices copies nothing again and '
        'leaves what auto-sync keeps', () async {
      put('a.png');
      await look();
      int rows(LocalStore s, String table) =>
          s.database.select('SELECT COUNT(*) AS n FROM $table').single['n']
              as int;
      final delivered = rows(store, 'sync_delivered');
      final book = rows(mac.store!, 'sync_book');
      expect(history.clear(), isTrue);
      expect(mac.activity.clear(), isTrue);
      final uploads = client.uploads;
      await look();
      await look();
      expect(client.uploads, uploads);
      expect(mac.files(), ['a.png']);
      expect(rows(store, 'sync_delivered'), delivered);
      expect(rows(mac.store!, 'sync_book'), book);
      expect(m.rules.single.destinations.single.saved, 1);
      expect(sentOps(), isEmpty);
      expect(gotOps(), isEmpty);
      // What is copied after the clearing is recorded anew.
      put('b.png');
      await look();
      expect(sentOps(), hasLength(1));
      expect(gotOps(), hasLength(1));
    });

    test('a history that cannot be written holds up neither device', () async {
      store.activity.failNextWrite();
      mac.store!.activity.failNextWrite();
      put('a.png');
      await look();
      expect(mac.files(), ['a.png']);
      expect(dest(id, mac).saved, 1);
      expect(dest(id, mac).state, SyncDestState.upToDate);
      expect(mac.told, ['a.png']);
      expect(sentOps(), isEmpty);
      expect(gotOps(), isEmpty);
    });

    test('the history says nothing in the log', () async {
      put('holiday secret.png');
      await look();
      expect(sentOps(), hasLength(1));
      expect(log.join('\n'), isNot(contains('holiday')));
      expect(mac.log.where((l) => l.contains('activity')), isEmpty);
    });
  });
}

/// Puts back the one table a test dropped.
void syncSchemaStepForTest(LocalStore store) => store.database.execute('''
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
''');
