import 'package:screensync/src/l10n.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/home_panels.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/known_devices.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'store_helpers.dart';

/// The panel [id] of home, as it would stand now, or `null`.
HomePanelView? panelOf(AppController app, SendController send, String id) =>
    homePanelsOf(app, send).where((panel) => panel.id == id).firstOrNull;

FoundDevice device(String id, String name, [String host = '192.168.1.23']) =>
    FoundDevice(
      peer: Peer(id: id, name: name),
      address: Uri.parse('http://$host:8765'),
    );

/// The other device: accepts every request and records what it was sent.
class FakePeer {
  FakePeer(this.who);

  final Peer who;
  final asked = <(OfferKind, Peer, String?, int)>[];
  final uploads = <(String name, String content)>[];

  /// What each upload answers; `saved` once used up.
  final outcomes = <UploadOutcome>[];

  /// When set, every upload waits for it.
  Completer<void>? hold;

  /// When set, a request throws.
  bool broken = false;

  /// What an upload does before it answers: it is handed the way to say
  /// how far it is.
  FutureOr<void> Function(void Function(int sent) say)? during;

  /// The stop signal the last upload was handed.
  CancelSignal? signal;

  /// The ids of the devices that don't answer, of those that answer
  /// "busy", of those whose user says no, and of those whose user is
  /// asked first and has not answered yet.
  final away = <String>{};
  final busy = <String>{};
  final declining = <String>{};
  final asking = <String>{};

  /// How often a device was asked, answered or not, and which devices
  /// were, in that order.
  int tried = 0;
  final offered = <String?>[];

  /// Which device got which file.
  final sentTo = <(String to, String name)>[];

  /// The folder each file that was saved came with.
  final sentFolders = <String?>[];
  final _askedOf = <String, String>{};

  /// When set, a device that is there answers only once this completes;
  /// [inTheAir] counts the requests that wait for it.
  Completer<void>? answering;
  int inTheAir = 0;

  /// The requests that were ended from the sending side, in order.
  final dones = <String>[];

  /// When set, the next request throws, and only that one.
  bool brokenOnce = false;

  /// When set, the only address at which a device answers: it has moved,
  /// and nothing is where it was.
  Uri? only;

  /// The plan each request carried, or none, and the list of its files.
  final plans = <OfferPlan?>[];
  final lists = <List<OfferFile>>[];

  /// The name the device says it saved a file under, by the name it was
  /// sent with.
  final savedAs = <String, String>{};

  Future<OfferReply?> offer(
    Uri base, {
    required int count,
    required int bytes,
    required OfferKind kind,
    required Peer from,
    String? to,
    List<OfferFile> files = const [],
    OfferPlan? plan,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    plans.add(plan);
    lists.add(files);
    if (broken) throw StateError('boom');
    if (brokenOnce) {
      brokenOnce = false;
      throw StateError('boom, once');
    }
    tried++;
    offered.add(to);
    if (away.contains(to)) return null;
    if (only != null && base != only) return null;
    final slow = answering;
    if (slow != null) {
      inTheAir++;
      await slow.future;
      inTheAir--;
    }
    // It answers as the device that was asked for.
    final whoAnswers = Peer(id: to ?? who.id, name: who.name);
    if (busy.contains(to)) return OfferReply(OfferState.busy, null, whoAnswers);
    if (declining.contains(to)) {
      return OfferReply(OfferState.declined, null, whoAnswers);
    }
    asked.add((kind, from, to, count));
    final id = 'r${asked.length}';
    _askedOf[id] = whoAnswers.id;
    final state = asking.contains(to) ? OfferState.asking : OfferState.accepted;
    return OfferReply(state, id, whoAnswers);
  }

  /// When set, the device is no longer there: it says nothing of a
  /// request when it is asked.
  bool gone = false;

  Future<OfferState?> check(Uri base, String id) async => gone
      ? null
      : asking.contains(_askedOf[id])
      ? OfferState.asking
      : OfferState.accepted;

  Future<void> done(Uri base, String id) async => dones.add(id);

  Future<UploadOutcome> upload(
    Uri base,
    File file,
    String id, {
    int? index,
    int sharing = 1,
    String? folder,
    void Function(int sent)? onProgress,
    void Function(String savedAs)? onSaved,
    CancelSignal? cancel,
  }) async {
    signal = cancel;
    await during?.call(onProgress ?? (_) {});
    await hold?.future;
    // As the real upload: stopped is stopped, whatever else would be.
    if (cancel?.cancelled ?? false) return UploadOutcome.cancelled;
    final outcome = outcomes.isEmpty
        ? UploadOutcome.saved
        : outcomes.removeAt(0);
    if (outcome == UploadOutcome.saved) {
      uploads.add((fileName(file), utf8.decode(file.readAsBytesSync())));
      sentTo.add((_askedOf[id] ?? who.id, fileName(file)));
      sentFolders.add(folder);
      final name = savedAs[fileName(file)];
      if (name != null) onSaved?.call(name);
    }
    return outcome;
  }
}

void main() {
  const mac = Peer(id: 'mac1', name: 'Mac');
  late Directory tmp;
  late Directory temp;
  late SettingsStore store;
  late AppController app;
  late FakePeer peer;
  late List<FoundDevice> onWifi;
  late List<bool> awake;
  late DateTime clock;
  late int browses;

  /// Searches for one device that a test holds open, by the device's id,
  /// and how many searches are being held right now.
  late Map<String, Completer<Uri?>> finding;
  late int held;

  /// Without [waitFor] a device that is not there is given up at once.
  /// [around] says what a search finds, in place of [onWifi]: it may
  /// depend on this device's key. [browsing] makes the search's stream
  /// itself. A search lasts [searchFor]; a device that was not there is
  /// tried again after [retryEvery].
  Future<SendController> build({
    Duration waitFor = Duration.zero,
    Future<bool> Function()? vpnOn,
    DateTime Function()? now,
    List<FoundDevice> Function()? around,
    Stream<FoundDevice> Function()? browsing,
    Duration searchFor = const Duration(milliseconds: 50),
    Duration retryEvery = const Duration(milliseconds: 1),
    bool ticks = true,
    KnownDevices? known,
    int retries = 0,
    Duration retryWait = const Duration(milliseconds: 20),
    Duration searchEvery = const Duration(seconds: 60),
    Duration touchSearchAfter = const Duration(seconds: 5),
    Future<FoundDevice?> Function(String id, Uri address)? isThere,
    String? Function()? receivingFrom,
  }) async {
    app = AppController(
      known: known,
      now: now ?? () => clock,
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
      browse: () {
        browses++;
        return browsing?.call() ??
            Stream.fromIterable(around?.call() ?? onWifi);
      },
      runner: SendRunner(
        me: () => const Peer(id: 'me1', name: 'This phone'),
        find: (id) async {
          final search = finding[id];
          if (search != null) {
            held++;
            return search.future.whenComplete(() => held--);
          }
          // As the real search: a device of version 1 is never found for
          // a send.
          return (around?.call() ?? onWifi)
              .where((d) => d.peer.id == id && !d.outdated)
              .firstOrNull
              ?.address;
        },
        offer: peer.offer,
        check: peer.check,
        done: peer.done,
        upload: peer.upload,
        vpnOn: vpnOn,
        // A broken file is not sent again here: these tests are about
        // what the controller does with a send that was lost.
        retries: retries,
        retryWait: retryWait,
        pollEvery: const Duration(milliseconds: 2),
      ),
      tempDir: temp,
      now: now ?? () => clock,
      keepAwake: awake.add,
      searchFor: searchFor,
      waitFor: waitFor,
      retryEvery: retryEvery,
      searchEvery: searchEvery,
      touchSearchAfter: touchSearchAfter,
      isThere: isThere,
      receivingFrom: receivingFrom,
    );
    // The user of most of these tests: who ticks the one device that can
    // be sent to as soon as a search has found it alone, once, and only
    // while nothing was ever ticked. The app itself ticks nothing.
    var ticked = !ticks;
    Future<void>? ticking;
    send.addListener(() {
      if (app.settings.targets.isNotEmpty) ticked = true;
      if (ticked || send.searching) return;
      final reachable = [
        for (final device in send.devices)
          if (!device.outdated) device,
      ];
      if (reachable.length != 1) return;
      ticked = true;
      ticking = send.choose(reachable.single).catchError((Object _) {});
    });
    addTearDown(() async {
      await ticking;
      send.dispose();
      await app.close();
    });
    return send;
  }

  List<String> leftIn(Directory dir) => dir
      .listSync(recursive: true)
      .map((e) => e.path.substring(dir.path.length + 1))
      .toList();

  /// The send in front as its page shows it: each device's name, how it
  /// stands, and the step of the one under way. Empty when no send is in
  /// front.
  List<(String, DeviceStage, SendStage?)> inFront(SendController send) => [
    for (final row in send.active?.devices ?? const <DeviceView>[])
      (row.name, row.stage, row.step),
  ];

  /// Whether the send in front is under way to [name], at [step].
  bool underWay(SendController send, String name, SendStage step) =>
      inFront(send).contains((name, DeviceStage.underWay, step));

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('send_controller_test');
    temp = Directory('${tmp.path}/temp')..createSync();
    store = SettingsStore(
      File('${tmp.path}/settings.json'),
      defaultFolder: '${tmp.path}/in',
      defaultName: () async => 'This phone',
      newId: () => 'me1',
    );
    peer = FakePeer(mac);
    onWifi = [device('mac1', 'Mac')];
    awake = [];
    browses = 0;
    finding = {};
    held = 0;
    clock = DateTime(2026, 11, 29, 12, 30, 5);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  group('choosing', () {
    test('search lists the found devices without this one', () async {
      onWifi = [
        device('me1', 'This phone'),
        device('mac1', 'Mac'),
        device('pc2', 'PC'),
      ];
      final send = await build();
      final states = <bool>[];
      send.addListener(() => states.add(send.searching));
      await send.search();
      expect(send.devices.map((d) => d.peer.id), ['mac1', 'pc2']);
      expect(states.first, isTrue);
      expect(send.searching, isFalse);
    });

    test('one device and nothing chosen → it is listed, and not ticked by '
        'itself', () async {
      final send = await build(ticks: false);
      await send.search();
      expect(send.target, isNull);
      expect(send.recipients.single.chosen, isFalse);
      expect((await store.load()).targets, isEmpty);
      // Not by a later search either.
      await send.search();
      expect(send.target, isNull);
    });

    test('choose makes a found device the one device, and saves it', () async {
      final send = await build(ticks: false);
      await send.search();
      await send.choose(send.devices.single);
      expect(send.target!.id, 'mac1');
      final saved = (await store.load()).target!;
      expect(
        (saved.id, saved.name, '${saved.address}'),
        ('mac1', 'Mac', 'http://192.168.1.23:8765'),
      );
    });

    test('two devices and nothing chosen → nothing is chosen', () async {
      onWifi = [device('mac1', 'Mac'), device('pc2', 'PC')];
      final send = await build();
      await send.search();
      expect(send.target, isNull);
    });

    test('one device found while another is chosen → the choice '
        'stays', () async {
      final send = await build();
      await send.choose(device('pc2', 'PC'));
      await send.search();
      expect(send.target!.id, 'pc2');
    });

    test('the chosen device found under a new name or address → the saved '
        'one follows', () async {
      final send = await build();
      await send.search();
      onWifi = [device('mac1', 'Desk', '192.168.1.99')];
      await send.search();
      expect(send.target!.name, 'Desk');
      expect('${send.target!.address}', 'http://192.168.1.99:8765');
      expect((await store.load()).target!.name, 'Desk');
    });

    test('the chosen device not found now stays chosen', () async {
      final send = await build();
      await send.search();
      onWifi = [];
      await send.search();
      expect(send.devices, isEmpty);
      expect(send.target!.id, 'mac1');
    });

    test('coming to the front looks for the devices again: the chosen one '
        'found at another address is remembered there', () async {
      final send = await build();
      await app.startFirstDevice();
      await send.search();
      final before = browses;
      onWifi = [device('mac1', 'Mac', '192.168.1.99')];
      send.cameToFront();
      await eventually(() => browses == before + 1 && !send.searching);
      expect(send.target!.name, 'Mac');
      expect('${send.target!.address}', 'http://192.168.1.99:8765');
      expect(
        '${(await store.load()).target!.address}',
        'http://192.168.1.99:8765',
      );
    });

    test('coming to the front with the chosen device not answering leaves '
        'it as it was', () async {
      final send = await build();
      await app.startFirstDevice();
      await send.search();
      final before = browses;
      onWifi = [];
      send.cameToFront();
      await eventually(() => browses == before + 1 && !send.searching);
      expect('${send.target!.address}', 'http://192.168.1.23:8765');
    });

    test('before this device has its key, coming to the front starts no '
        'search, whatever code it has from version 1', () async {
      // A device updated from version 1: its code, chosen, and no key.
      await store.save(
        Settings(
          id: 'me1',
          name: 'This phone',
          folder: '${tmp.path}/in',
          code: '483920',
        ),
      );
      final send = await build();
      expect((app.settings.codeChosen, app.hasKey), (true, false));
      send.cameToFront();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(browses, 0);
      expect(send.searching, isFalse);
    });

    test('a second search while one runs doesn\'t start another', () async {
      final send = await build();
      await Future.wait([send.search(), send.search()]);
      expect(browses, 1);
    });
  });

  group('the devices that were reached before', () {
    const wait = Duration(minutes: 10);

    List<String> names(SendController send) => [
      for (final row in send.recipients) row.device.name,
    ];
    List<String> targetIds() => [for (final t in app.settings.targets) t.id];

    /// A device that has its key, and whose first search is over.
    Future<SendController> withKey({
      KnownDevices? known,
      Duration waitFor = Duration.zero,
    }) async {
      final send = await build(ticks: false, known: known, waitFor: waitFor);
      await app.startFirstDevice();
      await eventually(() => !send.searching);
      await send.search();
      return send;
    }

    test('a device that a search finds is online, and seen at that '
        'moment', () async {
      final send = await withKey();
      final row = send.recipients.single;
      expect((row.online, row.found, row.chosen), (true, true, false));
      expect(row.lastSeen, clock.toUtc());
      expect(app.knownDevices.keys, ['mac1']);
    });

    test('a search that does not find it changes nothing about it: it '
        'stays in the list, offline, with the time it was seen at', () async {
      final send = await withKey();
      final seen = clock.toUtc();
      clock = clock.add(const Duration(minutes: 12));
      onWifi = [];
      await send.search();
      final row = send.recipients.single;
      expect(row.device.name, 'Mac');
      expect((row.online, row.missing, row.chosen), (false, true, false));
      expect(row.lastSeen, seen);
      // And again: it is neither dropped nor moved in time.
      await send.search();
      expect(send.recipients.single.lastSeen, seen);
      expect(app.knownDevices['mac1']!.lastSeen, seen);
    });

    group('the picture of a device', () {
      FoundDevice typed(
        String id,
        String name,
        DeviceType type, {
        bool folders = false,
      }) => FoundDevice(
        peer: Peer(id: id, name: name),
        address: Uri.parse('http://192.168.1.23:8765'),
        type: type,
        folders: folders,
      );

      test('a device has the type it said in this search; one that said '
          'nothing has none', () async {
        onWifi = [
          typed('mac1', 'MacBook Pro', DeviceType.pc),
          typed('tab3', 'iPad', DeviceType.tablet),
          device('pc2', 'Windows laptop'),
        ];
        final send = await withKey();
        expect(
          {for (final row in send.recipients) row.device.name: row.type},
          {
            'MacBook Pro': DeviceType.pc,
            'iPad': DeviceType.tablet,
            'Windows laptop': DeviceType.unknown,
          },
        );
      });

      test('gone, it keeps the type it last said, also after a restart; '
          'two devices of one name keep each their own', () async {
        final db = memoryStore();
        final known = KnownDevices(store: db);
        onWifi = [
          typed('mac1', 'Desk', DeviceType.pc),
          typed('tab3', 'Desk', DeviceType.tablet),
        ];
        var send = await withKey(known: known);
        onWifi = [];
        await send.search();
        expect(
          {for (final row in send.recipients) row.device.id: row.type},
          {'mac1': DeviceType.pc, 'tab3': DeviceType.tablet},
        );
        expect(send.recipients.every((row) => !row.online), isTrue);
        // The next run of the app, which finds nobody.
        send = await build(ticks: false, known: KnownDevices(store: db));
        await send.search();
        expect(
          {for (final row in send.recipients) row.device.id: row.type},
          {'mac1': DeviceType.pc, 'tab3': DeviceType.tablet},
        );
      });

      // Seen on a laptop: its app ran while the other devices were
      // replaced by builds that say their type, and its tiles kept the
      // neutral picture until it was started again. Nothing had looked.
      test('while the app is on the screen it looks again every so often, '
          'without a word: a device that now says its type, has another '
          'name and keeps folders is shown so with nobody asking', () async {
        onWifi = [device('mac1', 'Mac')];
        final send = await build(
          ticks: false,
          searchEvery: const Duration(milliseconds: 20),
        );
        await app.startFirstDevice();
        await send.search();
        expect(send.recipients.single.type, DeviceType.unknown);
        var shown = false;
        send.addListener(() => shown = shown || send.searching);
        onWifi = [typed('mac1', 'MacBook Pro', DeviceType.pc, folders: true)];
        send.onScreen(true);
        await eventually(() => send.recipients.single.type == DeviceType.pc);
        expect(send.recipients.single.device.name, 'MacBook Pro');
        expect(app.knownDevices['mac1']!.folders, isTrue);
        // And one that is gone is offline.
        onWifi = [];
        await eventually(() => !send.recipients.single.online);
        expect(send.recipients.single.type, DeviceType.pc);
        expect(shown, isFalse, reason: 'these searches say nothing');
        // Off the screen, nothing looks.
        send.onScreen(false);
        await eventually(() => !send.searching);
        final before = browses;
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(browses, before);
        // Back on it, it looks again.
        send.onScreen(true);
        await eventually(() => browses > before);
      });

      test('a search that was asked for while one of these runs is shown '
          'as searching', () async {
        final holding = StreamController<FoundDevice>();
        addTearDown(holding.close);
        var hold = false;
        final send = await build(
          ticks: false,
          browsing: () => hold ? holding.stream : const Stream.empty(),
          searchFor: const Duration(seconds: 5),
          searchEvery: const Duration(milliseconds: 5),
        );
        await app.startFirstDevice();
        await eventually(() => !send.searching);
        await send.search();
        hold = true;
        final before = browses;
        send.onScreen(true);
        await eventually(() => browses > before);
        expect(send.searching, isFalse);
        final asked = send.search();
        expect(send.searching, isTrue);
        await holding.close();
        await asked;
        send.onScreen(false);
      });

      test('while something is sent or waits to be, nothing looks by '
          'itself: a send finds its own device', () async {
        onWifi = [device('mac1', 'Mac')];
        final send = await build(searchEvery: const Duration(milliseconds: 5));
        await app.startFirstDevice();
        await send.search();
        await eventually(() => send.target != null);
        final file = File('${tmp.path}/a.pdf')..writeAsStringSync('a');
        peer.hold = Completer<void>();
        final sending = send.sendFiles([PickedFile(file)]);
        await eventually(() => send.running && !send.searching);
        send.onScreen(true);
        final before = browses;
        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(browses, before);
        peer.hold!.complete();
        await sending;
        await eventually(() => browses > before);
      });

      test('before this device has its key nothing looks, on the screen '
          'or not', () async {
        final send = await build(
          ticks: false,
          searchEvery: const Duration(milliseconds: 5),
        );
        send.onScreen(true);
        await Future<void>.delayed(const Duration(milliseconds: 40));
        expect(browses, 0);
      });

      test('back with another type, it has the new one at once and keeps '
          'its tick; only the type changed', () async {
        onWifi = [typed('mac1', 'iPad', DeviceType.phone)];
        final send = await withKey();
        await send.toggle('mac1');
        var told = 0;
        send.addListener(() => told++);
        onWifi = [typed('mac1', 'iPad', DeviceType.tablet)];
        await send.search();
        expect(told, greaterThan(0));
        final row = send.recipients.single;
        expect(
          (row.type, row.chosen, row.online),
          (DeviceType.tablet, true, true),
        );
        expect(app.knownDevices['mac1']!.type, DeviceType.tablet);
      });

      test('a device that once said its type and is found by a contact '
          'that says none keeps it', () async {
        onWifi = [typed('mac1', 'Mac', DeviceType.pc)];
        final send = await withKey();
        onWifi = [device('mac1', 'Mac')];
        await send.search();
        expect(send.recipients.single.type, DeviceType.pc);
      });
    });

    test('a device that said it keeps folders is not named as one that '
        'may lose them in a later run of the app in which it was not '
        'seen; one that never said so still is', () async {
      final db = memoryStore();
      final known = KnownDevices(store: db);
      onWifi = [
        FoundDevice(
          peer: const Peer(id: 'mac1', name: 'Mac'),
          address: Uri.parse('http://192.168.1.23:8765'),
          folders: true,
        ),
        device('pc2', 'PC'),
      ];
      var send = await withKey(known: known);
      await send.selectAll();
      expect(app.knownDevices['mac1']!.folders, isTrue);
      expect(app.knownDevices['pc2']!.folders, isNull);
      // The next run: nobody is there.
      onWifi = [];
      send = await build(ticks: false, known: KnownDevices(store: db));
      await send.search();
      final inFolder = PickedFile(
        File('${tmp.path}/in.pdf')..writeAsStringSync('x'),
        folder: 'Trip/Day 1',
      );
      await send.prepare([inFolder]);
      expect(send.shown!.targets, ['Mac', 'PC']);
      expect(send.shown!.mayLoseFolders, ['PC']);
    });

    test('found again, its time moves on', () async {
      final send = await withKey();
      clock = clock.add(const Duration(hours: 3));
      await send.search();
      expect(send.recipients.single.lastSeen, clock.toUtc());
    });

    test('a known device that shows a new name is known under it, also '
        'once it is gone', () async {
      final send = await withKey();
      onWifi = [device('mac1', 'Desk')];
      await send.search();
      expect(app.knownDevices['mac1']!.name, 'Desk');
      onWifi = [];
      await send.search();
      expect(names(send), ['Desk']);
    });

    test('a device of version 1 is listed while it is found, and never '
        'written down', () async {
      onWifi = [
        FoundDevice(
          peer: const Peer(id: 'tab3', name: 'iPad'),
          address: Uri.parse('http://192.168.1.24:8765'),
          outdated: true,
        ),
        device('mac1', 'Mac'),
      ];
      final send = await withKey();
      expect(names(send), ['iPad', 'Mac']);
      expect(app.knownDevices.keys, ['mac1']);
      expect(send.recipients.first.lastSeen, isNull);
      onWifi = [];
      await send.search();
      expect(names(send), ['Mac']);
    });

    test('a device without its key writes nothing down', () async {
      final send = await build(ticks: false);
      await send.search();
      expect(send.devices, hasLength(1));
      expect(app.knownDevices, isEmpty);
      expect(send.recipients.single.lastSeen, isNull);
    });

    test('online first, then offline; each part in the order its rows '
        'were first listed in', () async {
      onWifi = [
        device('mac1', 'MacBook Pro'),
        device('pc2', 'Windows laptop'),
        device('tab3', 'iPad'),
        device('p4', 'Pixel 8'),
      ];
      final send = await withKey();
      // A search lists what it finds by name.
      expect(names(send), ['iPad', 'MacBook Pro', 'Pixel 8', 'Windows laptop']);
      onWifi = [device('p4', 'Pixel 8'), device('pc2', 'Windows laptop')];
      await send.search();
      expect(names(send), ['Pixel 8', 'Windows laptop', 'iPad', 'MacBook Pro']);
      expect(
        [for (final row in send.recipients) row.online],
        [true, true, false, false],
      );
      // Back again, each is where it was.
      onWifi = [
        device('tab3', 'iPad'),
        device('p4', 'Pixel 8'),
        device('pc2', 'Windows laptop'),
        device('mac1', 'MacBook Pro'),
      ];
      await send.search();
      expect(names(send), ['iPad', 'MacBook Pro', 'Pixel 8', 'Windows laptop']);
    });

    test('how many are ticked, online and offline', () async {
      onWifi = [
        device('mac1', 'MacBook Pro'),
        device('pc2', 'Windows laptop'),
        device('tab3', 'iPad'),
      ];
      final send = await withKey();
      expect(
        (send.selectedCount, send.onlineCount, send.offlineCount),
        (0, 3, 0),
      );
      onWifi = [device('mac1', 'MacBook Pro')];
      await send.search();
      await send.toggle('tab3');
      expect(
        (send.selectedCount, send.onlineCount, send.offlineCount),
        (1, 1, 2),
      );
    });

    test('Select all ticks the offline devices too; Clear all unticks '
        'every one, and both are saved', () async {
      onWifi = [
        device('mac1', 'MacBook Pro'),
        device('pc2', 'Windows laptop'),
        device('tab3', 'iPad'),
      ];
      final send = await withKey();
      onWifi = [device('pc2', 'Windows laptop')];
      await send.search();
      var told = 0;
      send.addListener(() => told++);
      await send.selectAll();
      expect(targetIds(), ['pc2', 'tab3', 'mac1']);
      expect(send.selectedCount, 3);
      expect((await store.load()).targets, hasLength(3));
      expect(told, greaterThan(0));

      told = 0;
      await send.clearAll();
      expect(targetIds(), isEmpty);
      expect(send.selectedCount, 0);
      expect((await store.load()).targets, isEmpty);
      expect(told, greaterThan(0));
      // The rows are all still there.
      expect(names(send), ['Windows laptop', 'iPad', 'MacBook Pro']);
      // With nothing ticked it does nothing.
      told = 0;
      await send.clearAll();
      expect(told, 0);
    });

    test('Clear all keeps the row of a ticked device that was never '
        'reached, until the next search ends', () async {
      final send = await withKey();
      await app.setTargets([const SavedDevice(id: 'tab3', name: 'iPad')]);
      expect(names(send), ['Mac', 'iPad']);
      await send.clearAll();
      expect(names(send), ['Mac', 'iPad']);
      await send.search();
      expect(names(send), ['Mac']);
    });

    test('an offline device can be ticked, and what is sent to it waits '
        'for it', () async {
      final send = await withKey(waitFor: wait);
      onWifi = [];
      await send.search();
      await send.toggle('mac1');
      expect(targetIds(), ['mac1']);
      expect(send.recipients.single.chosen, isTrue);
      peer.away.add('mac1');
      final sending = send.sendFiles([
        PickedFile(File('${tmp.path}/a.pdf')..writeAsStringSync('a')),
      ]);
      await eventually(() => send.waiting != null);
      expect(send.waiting!.targets, ['Mac']);
      send.cancelWaiting();
      await sending;
    });

    test('a send that reaches a device is contact too: it is seen at that '
        'moment', () async {
      final send = await withKey();
      await send.toggle('mac1');
      final found = clock.toUtc();
      clock = clock.add(const Duration(minutes: 30));
      await send.sendFiles([
        PickedFile(File('${tmp.path}/a.pdf')..writeAsStringSync('a')),
      ]);
      expect(peer.uploads, hasLength(1));
      expect(app.knownDevices['mac1']!.lastSeen, clock.toUtc());
      expect(app.knownDevices['mac1']!.lastSeen, isNot(found));
    });

    test('a send that does not reach its device is none', () async {
      final send = await withKey();
      await send.toggle('mac1');
      final found = clock.toUtc();
      clock = clock.add(const Duration(minutes: 30));
      peer.away.add('mac1');
      await send.sendFiles([
        PickedFile(File('${tmp.path}/a.pdf')..writeAsStringSync('a')),
      ]);
      expect(app.knownDevices['mac1']!.lastSeen, found);
    });

    test('after a restart the known devices are listed before any search, '
        'and the ticks are on the same devices', () async {
      final db = memoryStore();
      onWifi = [device('mac1', 'MacBook Pro'), device('pc2', 'Windows laptop')];
      final first = await withKey(known: KnownDevices(store: db));
      await first.toggle('pc2');
      final seen = clock.toUtc();

      // The app again, with nobody around; its search has not ended.
      final never = Completer<void>();
      addTearDown(never.complete);
      final again = await build(
        ticks: false,
        known: KnownDevices(store: db),
        browsing: () =>
            Stream.fromFuture(never.future).map((_) => device('x', 'x')),
      );
      final rows = again.recipients;
      expect(
        [for (final row in rows) row.device.name],
        ['Windows laptop', 'MacBook Pro'],
      );
      expect([for (final row in rows) row.chosen], [true, false]);
      expect([for (final row in rows) row.online], [false, false]);
      // Nothing was looked for yet: not "not found".
      expect([for (final row in rows) row.missing], [false, false]);
      expect([for (final row in rows) row.lastSeen], [seen, seen]);
    });

    test('a ticked device back under a new id: the old id is not left in '
        'the list as an offline one', () async {
      onWifi = [device('mac1', 'MacBook Pro'), device('p1', 'Pixel 8')];
      final send = await withKey();
      await send.toggle('p1');
      onWifi = [device('mac1', 'MacBook Pro'), device('p9', 'Pixel 8')];
      await send.search();
      expect(
        [for (final row in send.recipients) row.device.id],
        ['mac1', 'p9'],
      );
      expect(targetIds(), ['p9']);
      expect(app.knownDevices.keys, ['mac1', 'p9']);
    });

    test('two devices of one name stay two rows, one online and one '
        'offline', () async {
      onWifi = [device('aaaa1111', 'Pixel 8'), device('bbbb2222', 'Pixel 8')];
      final send = await withKey();
      onWifi = [device('bbbb2222', 'Pixel 8')];
      await send.search();
      expect(
        [for (final row in send.recipients) row.device.id],
        ['bbbb2222', 'aaaa1111'],
      );
    });
  });

  group('home rows', () {
    const wait = Duration(minutes: 10);

    List<String> names(SendController send) => [
      for (final row in send.recipients) row.device.name,
    ];
    List<String> targetIds() => [for (final t in app.settings.targets) t.id];

    for (final (how, change) in [
      ('Reset encryption', (AppController app) => app.startOver()),
      ('joining', (AppController app) => app.takeKey(CircleKey.random())),
    ]) {
      test('after $how nothing of the old circle is left: its devices are '
          'not listed and not ticked; a search with the new key starts at '
          'once', () async {
        final first = CircleKey.random();
        final send = await build(
          around: () => app.settings.key == first.encode() ? onWifi : const [],
        );
        await app.takeKey(first);
        await eventually(() => !send.searching);
        await send.search();
        expect(send.devices.map((d) => d.peer.id), ['mac1']);
        // The user ticked the one device found.
        expect(targetIds(), ['mac1']);
        expect(app.knownDevices.keys, ['mac1']);

        final changed = change(app);
        // At once: nothing the old key found stands, and the new key looks.
        expect(send.devices, isEmpty);
        expect(send.searching, isTrue);
        expect(send.recipients, isEmpty);
        expect(targetIds(), isEmpty);
        await changed;
        await eventually(() => !send.searching);
        // The new key finds nobody here.
        expect(send.devices, isEmpty);
        expect(send.recipients, isEmpty);
        expect(app.knownDevices, isEmpty);
        expect((await store.load()).targets, isEmpty);
      });

      test('after $how a send that was made for a device of the old circle '
          'keeps no row in the list', () async {
        final send = await build(ticks: false);
        await app.startFirstDevice();
        await eventually(() => !send.searching);
        await send.toggle('mac1');
        expect(names(send), ['Mac']);
        onWifi = [];
        await change(app);
        await eventually(() => !send.searching);
        expect(send.recipients, isEmpty);
      });
    }

    test('rows keep their places and newcomers go last, unticked', () async {
      onWifi = [device('mac1', 'MacBook Pro'), device('pc2', 'Windows laptop')];
      final send = await build();
      await send.search();
      expect(names(send), ['MacBook Pro', 'Windows laptop']);
      onWifi = [
        device('tab3', 'iPad'),
        device('mac1', 'MacBook Pro'),
        device('pc2', 'Windows laptop'),
      ];
      await send.search();
      expect(names(send), ['MacBook Pro', 'Windows laptop', 'iPad']);
      expect(send.recipients.last.chosen, isFalse);
      expect(send.recipients.last.found, isTrue);
    });

    test('a ticked device that a search misses keeps its row, not '
        'found', () async {
      onWifi = [device('mac1', 'MacBook Pro')];
      final send = await build();
      await app.setTargets([const SavedDevice(id: 'tab3', name: 'iPad')]);
      await send.search();
      final rows = send.recipients;
      expect(names(send), ['MacBook Pro', 'iPad']);
      expect((rows[0].found, rows[0].chosen), (true, false));
      expect((rows[1].found, rows[1].chosen), (false, true));
    });

    test('an unticked row that is not found stays until the next search '
        'ends', () async {
      onWifi = [device('mac1', 'MacBook Pro')];
      final send = await build();
      await app.setTargets([const SavedDevice(id: 'tab3', name: 'iPad')]);
      await send.search();
      await send.toggle('tab3');
      expect(names(send), ['MacBook Pro', 'iPad']);
      expect(send.recipients.last.chosen, isFalse);
      await send.search();
      expect(names(send), ['MacBook Pro']);
    });

    group('a device of one\'s own with version 1 (outdated)', () {
      FoundDevice outdated(String id, String name) => FoundDevice(
        peer: Peer(id: id, name: name),
        address: Uri.parse('http://192.168.1.24:8765'),
        outdated: true,
      );

      test('is listed and marked, but its tick cannot be set: neither one '
          'by one nor with all the others', () async {
        onWifi = [outdated('tab3', 'iPad'), device('mac1', 'MacBook Pro')];
        final send = await build();
        await send.search();
        final rows = send.recipients;
        expect(names(send), ['iPad', 'MacBook Pro']);
        expect([for (final row in rows) row.outdated], [true, false]);

        // The user ticked the one device that can be sent to.
        expect(targetIds(), ['mac1']);
        await send.toggle('tab3');
        expect(targetIds(), ['mac1']);
        expect(send.recipients.first.chosen, isFalse);
        await send.toggle('mac1');
        await send.selectAll();
        expect(targetIds(), ['mac1']);
      });

      test('a row that Select all can tick is one that does not still have '
          'version 1, or one that is ticked already: one rule for the button '
          'and for what it does', () {
        const ipad = SavedDevice(id: 'tab3', name: 'iPad');
        expect(
          const DeviceChoice(ipad, found: true, chosen: false).selectable,
          isTrue,
        );
        expect(
          const DeviceChoice(
            ipad,
            found: true,
            chosen: false,
            outdated: true,
          ).selectable,
          isFalse,
        );
        expect(
          const DeviceChoice(
            ipad,
            found: true,
            chosen: true,
            outdated: true,
          ).selectable,
          isTrue,
        );
      });

      test('a tick from before can be removed', () async {
        onWifi = [outdated('tab3', 'iPad'), device('mac1', 'MacBook Pro')];
        final send = await build();
        await app.setTargets([
          const SavedDevice(id: 'tab3', name: 'iPad'),
          const SavedDevice(id: 'mac1', name: 'MacBook Pro'),
        ]);
        await send.search();
        expect(send.recipients.first.chosen, isTrue);
        // Select all leaves it as it is.
        await send.selectAll();
        expect(targetIds(), ['tab3', 'mac1']);

        await send.toggle('tab3');
        expect(targetIds(), ['mac1']);
        await send.toggle('tab3');
        expect(targetIds(), ['mac1']);
      });

      test('is never chosen by itself: not as the one device found, nor in '
          'place of a chosen device of its name that was not found', () async {
        onWifi = [outdated('tab3', 'iPad')];
        final send = await build();
        await send.search();
        expect(send.target, isNull);

        await app.setTargets([const SavedDevice(id: 'old9', name: 'iPad')]);
        await send.search();
        expect(targetIds(), ['old9']);
      });

      test('beside it, the one device that can be sent to is chosen as the '
          'one device found', () async {
        onWifi = [outdated('tab3', 'iPad'), device('mac1', 'MacBook Pro')];
        final send = await build();
        await send.search();
        expect(targetIds(), ['mac1']);
      });

      test('after an update from version 1, Set up my first device looks '
          'at once: a device of version 1 that was ticked shows as one to '
          'update as soon as that search finds it', () async {
        onWifi = [outdated('tab3', 'iPad')];
        // Without a key, a search finds nobody.
        final send = await build(around: () => app.hasKey ? onWifi : const []);
        await app.setTargets([const SavedDevice(id: 'tab3', name: 'iPad')]);
        // The search the app makes as it starts, before the key exists.
        await send.search();
        expect(send.devices, isEmpty);
        final searches = browses;

        // What the row says at every change from here on: never "Not
        // found in last search".
        final missing = <bool>[];
        send.addListener(() => missing.add(send.recipients.single.missing));
        final made = app.startFirstDevice();
        expect(send.searching, isTrue);
        expect(send.recipients.single.missing, isFalse);
        await made;
        await eventually(() => !send.searching);
        expect(browses, searches + 1);
        final row = send.recipients.single;
        expect(
          (row.device.id, row.chosen, row.found, row.outdated, row.missing),
          ('tab3', true, true, true, false),
        );
        expect(missing, isNotEmpty);
        expect(missing, isNot(contains(true)));
      });

      test('a send to it alone ends at once with its words: it is not looked '
          'for, and nothing waits for it', () async {
        onWifi = [outdated('tab3', 'iPad')];
        // Version 1 does not answer what version 2 asks.
        peer.away.add('tab3');
        final send = await build(waitFor: const Duration(minutes: 10));
        await app.setTargets([const SavedDevice(id: 'tab3', name: 'iPad')]);
        await send.search();
        final waited = <bool>[];
        send.addListener(() => waited.add(send.waiting != null));
        final picked = File('${tmp.path}/a.pdf')..writeAsStringSync('pdf');
        unawaited(send.sendFiles([PickedFile(picked)]));
        await pumpEventQueue();
        expect(waited, isNot(contains(true)));
        expect(send.waiting, isNull);
        final row = send.latest?.devices.single;
        expect(
          (row?.stage, row?.outdated, row?.line(en)),
          (DeviceStage.failed, true, 'update File Syncer there'),
        );
        expect(send.lastSent?.$1, 'iPad: update File Syncer there');
        expect(send.lastSentOk, isFalse);
        send.cancelWaiting();
      });

      for (final text in [false, true]) {
        final what = text ? 'a text' : 'files';
        test('$what to it and to a device of version 2: that device gets '
            '${text ? 'it' : 'them'}, and it ends at once with its words on '
            'its row and on the Activity card, never waited for', () async {
          onWifi = [outdated('tab3', 'iPad'), device('mac1', 'MacBook Pro')];
          // Version 1 does not answer what version 2 asks.
          peer.away.add('tab3');
          final send = await build(waitFor: const Duration(minutes: 10));
          await app.setTargets([
            const SavedDevice(id: 'tab3', name: 'iPad'),
            const SavedDevice(id: 'mac1', name: 'MacBook Pro'),
          ]);
          await send.search();
          final waited = <bool>[];
          send.addListener(() => waited.add(send.waiting != null));
          if (text) {
            unawaited(send.sendText('hello'));
          } else {
            final picked = File('${tmp.path}/a.pdf')..writeAsStringSync('pdf');
            unawaited(send.sendFiles([PickedFile(picked)]));
          }
          await eventually(() => peer.sentTo.isNotEmpty);
          await pumpEventQueue();
          expect(peer.offered, ['mac1']);
          expect(waited, isNot(contains(true)));
          final rows = {
            for (final row in send.latest?.devices ?? const <DeviceView>[])
              row.name: row.stage,
          };
          expect(rows, {
            'iPad': DeviceStage.failed,
            'MacBook Pro': DeviceStage.sent,
          });
          final ipad = send.latest!.devices.first;
          expect(ipad.line(en), 'update File Syncer there');
          expect(panelOf(app, send, 'unsent')?.title, 'Delivery incomplete');
          expect(send.lastSent?.$1, contains('iPad: update File Syncer there'));
          send.cancelWaiting();
        });
      }

      test('a send that waits for a device that the next search finds with '
          'version 1 ends then, with its words', () async {
        onWifi = [];
        // Version 1 does not answer what version 2 asks.
        peer.away.add('tab3');
        final send = await build(waitFor: const Duration(minutes: 10));
        await app.setTargets([const SavedDevice(id: 'tab3', name: 'iPad')]);
        await send.search();
        final picked = File('${tmp.path}/a.pdf')..writeAsStringSync('pdf');
        unawaited(send.sendFiles([PickedFile(picked)]));
        await eventually(() => send.waiting != null);
        onWifi = [outdated('tab3', 'iPad')];
        await send.search();
        await eventually(() => send.waiting == null);
        expect(
          send.latest?.devices.single.line(en),
          'update File Syncer there',
        );
        send.cancelWaiting();
      });

      test('a send that waits for a device ends as soon as a search finds '
          'it with version 1, not at its next try', () async {
        onWifi = [];
        peer.away.add('tab3');
        final send = await build(
          waitFor: const Duration(minutes: 10),
          retryEvery: const Duration(hours: 1),
        );
        await app.setTargets([const SavedDevice(id: 'tab3', name: 'iPad')]);
        await send.search();
        final picked = File('${tmp.path}/a.pdf')..writeAsStringSync('pdf');
        unawaited(send.sendFiles([PickedFile(picked)]));
        await eventually(() => send.waiting != null);
        onWifi = [outdated('tab3', 'iPad')];
        await send.search();
        expect(send.waiting, isNull);
        expect(
          send.latest?.devices.single.line(en),
          'update File Syncer there',
        );
      });

      test(
        'a try under way when a search finds its device with version 1 '
        'ends with those words when it comes back, and does not wait',
        () async {
          onWifi = [];
          peer.away.add('tab3');
          final send = await build(
            waitFor: const Duration(minutes: 10),
            retryEvery: const Duration(hours: 1),
          );
          await app.setTargets([const SavedDevice(id: 'tab3', name: 'iPad')]);
          await send.search();
          // The try looks for the device, and is held there.
          finding['tab3'] = Completer<Uri?>();
          final picked = File('${tmp.path}/a.pdf')..writeAsStringSync('pdf');
          unawaited(send.sendFiles([PickedFile(picked)]));
          await eventually(() => held == 1);
          onWifi = [outdated('tab3', 'iPad')];
          await send.search();
          // The search leaves the send that is being tried to its try.
          expect(send.running, isTrue);
          finding['tab3']!.complete(null);
          await eventually(() => !send.running);
          expect(send.waiting, isNull);
          expect(
            send.latest?.devices.single.line(en),
            'update File Syncer there',
          );
        },
      );
    });

    test('a tick is saved at once, in row order', () async {
      onWifi = [device('mac1', 'MacBook Pro'), device('pc2', 'Windows laptop')];
      final send = await build();
      await send.search();
      await send.toggle('pc2');
      await send.toggle('mac1');
      expect(targetIds(), ['mac1', 'pc2']);
      expect(
        [for (final t in (await store.load()).targets) t.id],
        ['mac1', 'pc2'],
      );
    });

    test('unticking the last device is remembered: a search chooses '
        'nothing', () async {
      onWifi = [device('mac1', 'MacBook Pro')];
      final send = await build();
      await send.search();
      expect(targetIds(), ['mac1']);
      await send.toggle('mac1');
      expect(targetIds(), isEmpty);
      await send.search();
      expect(targetIds(), isEmpty);
      expect(send.recipients.single.chosen, isFalse);
    });

    test('toggling an id that is not listed does nothing', () async {
      onWifi = [device('mac1', 'MacBook Pro'), device('pc2', 'Windows laptop')];
      final send = await build();
      await send.search();
      await send.toggle('nobody');
      expect(targetIds(), isEmpty);
      expect(names(send), ['MacBook Pro', 'Windows laptop']);
    });

    test('Select all ticks every listed row, a missing one too', () async {
      onWifi = [device('mac1', 'MacBook Pro'), device('pc2', 'Windows laptop')];
      final send = await build();
      await app.setTargets([const SavedDevice(id: 'tab3', name: 'iPad')]);
      await send.search();
      await send.selectAll();
      expect(names(send), ['MacBook Pro', 'Windows laptop', 'iPad']);
      expect(send.recipients.every((row) => row.chosen), isTrue);
      expect(targetIds(), ['mac1', 'pc2', 'tab3']);
    });

    test('a device back under a new id takes its old row and its '
        'tick', () async {
      onWifi = [device('mac1', 'MacBook Pro')];
      final send = await build();
      await app.setTargets([const SavedDevice(id: 'p1', name: 'Pixel 8')]);
      await send.search();
      expect(names(send), ['MacBook Pro', 'Pixel 8']);
      onWifi = [device('mac1', 'MacBook Pro'), device('p9', 'Pixel 8')];
      await send.search();
      final rows = send.recipients;
      expect(rows.length, 2);
      expect(rows[1].device.id, 'p9');
      expect((rows[1].found, rows[1].chosen), (true, true));
      expect(rows[0].chosen, isFalse);
      expect(targetIds(), ['p9']);
    });

    test(
      'a device back under a new id keeps its place in the middle',
      () async {
        onWifi = [
          device('mac1', 'MacBook Pro'),
          device('p1', 'Pixel 8'),
          device('pc2', 'Windows laptop'),
        ];
        final send = await build();
        await app.setTargets([const SavedDevice(id: 'p1', name: 'Pixel 8')]);
        await send.search();
        expect(names(send), ['MacBook Pro', 'Pixel 8', 'Windows laptop']);
        onWifi = [
          device('mac1', 'MacBook Pro'),
          device('p9', 'Pixel 8'),
          device('pc2', 'Windows laptop'),
        ];
        await send.search();
        final rows = send.recipients;
        expect(names(send), ['MacBook Pro', 'Pixel 8', 'Windows laptop']);
        expect(rows[1].device.id, 'p9');
        expect((rows[1].found, rows[1].chosen), (true, true));
      },
    );

    test('ticks changed while a send waits leave that send\'s devices '
        'alone', () async {
      onWifi = [device('mac1', 'MacBook Pro'), device('tab3', 'iPad')];
      final send = await build(waitFor: wait);
      await send.search();
      await send.toggle('mac1');
      peer.away.add('mac1');
      final sending = send.sendFiles([
        PickedFile(File('${tmp.path}/a.pdf')..writeAsStringSync('a')),
      ]);
      await eventually(() => send.waiting != null);
      await send.toggle('mac1');
      await send.toggle('tab3');
      expect(send.waiting!.targets, ['MacBook Pro']);
      expect(targetIds(), ['tab3']);
      send.cancelWaiting();
      await sending;
    });
  });

  group('sending', () {
    test(
      'no target → "Choose a recipient to start sending.", nothing sent',
      () async {
        onWifi = [];
        final send = await build();
        final picked = File('${tmp.path}/a.pdf')..writeAsStringSync('pdf');
        await send.sendFiles([PickedFile(picked)]);
        expect(send.lastSent!.$1, 'Choose a recipient to start sending.');
        await send.sendText('hello');
        expect(peer.asked, isEmpty);
        expect(send.lastSent!.$1, 'Choose a recipient to start sending.');
        expect(leftIn(temp), isEmpty);
      },
    );

    test('what the searches and the sends did is written down for Check '
        'connection: who and how much, never a file\'s name, the text or the '
        'key', () async {
      final send = await build();
      final logged = <String>[];
      app.events.sink = (event) => logged.add(event.text);
      await send.search();
      final a = File('${tmp.path}/secret-plan.pdf')..writeAsStringSync('A');
      await send.sendFiles([PickedFile(a)]);
      await send.sendText('the secret text 418205');
      for (var i = 0; i < 50 && send.running; i++) {
        await pumpEventQueue();
      }
      onWifi = [];
      await send.search();
      final lines = [for (final e in app.events.recent) e.text];
      expect(lines.where((l) => l == 'Search started'), hasLength(2));
      expect(lines.where((l) => l.startsWith('Search ended')), [
        'Search ended in 0.0 s: 1 found: Mac (192.168.1.23)',
        'Search ended in 0.0 s: 0 found',
      ]);
      expect(lines, contains('No longer found: Mac'));
      expect(lines, contains('Send to Mac: done (1 files, 0.0 MB)'));
      expect(lines, contains('Send to Mac: done (a text)'));
      // For the log that is copied: all of that, that each was queued,
      // and each try.
      expect(logged, containsAll(lines.where((l) => l.startsWith('Se'))));
      expect(logged, contains('Send to Mac: queued (1 files, 0.0 MB)'));
      expect(logged, contains('Send to Mac: queued (a text)'));
      final tries = logged.where((l) => l.startsWith('Send to Mac: try: '));
      expect(tries, isNotEmpty);
      expect(tries, everyElement(endsWith('ended: done')));
      lines.addAll(logged);
      final all = lines.join('\n');
      for (final secret in [
        'secret-plan',
        'the secret text',
        '418205',
        // The key, when this device has one.
        ?(await store.load()).key,
        ?app.access?.bearer,
      ]) {
        expect(all, isNot(contains(secret)), reason: secret);
      }
    });

    test('sendFiles sends kind files to the target', () async {
      final send = await build();
      await send.search();
      final a = File('${tmp.path}/a.pdf')..writeAsStringSync('A');
      final b = File('${tmp.path}/b.pdf')..writeAsStringSync('B');
      await send.sendFiles([PickedFile(a), PickedFile(b)]);
      expect(peer.asked.single.$1, OfferKind.files);
      expect(peer.asked.single.$3, 'mac1');
      expect(peer.uploads, [('a.pdf', 'A'), ('b.pdf', 'B')]);
      expect(send.lastSent, ('Sent 2 to Mac.', clock));
      expect(send.lastSentOk, isTrue);
      expect(send.running, isFalse);
      expect(send.active, isNull);
    });

    test('no files picked → nothing happens', () async {
      final send = await build();
      await send.search();
      await send.sendFiles([]);
      expect(peer.asked, isEmpty);
      expect(send.lastSent, isNull);
    });

    test('temporary files are deleted after sending, others are '
        'not', () async {
      final send = await build();
      await send.search();
      final own = File('${tmp.path}/keep.pdf')..writeAsStringSync('K');
      final copy = File('${temp.path}/copy.pdf')..writeAsStringSync('C');
      await send.sendFiles([
        PickedFile(own),
        PickedFile(copy, temporary: true),
      ]);
      expect(own.existsSync(), isTrue);
      expect(copy.existsSync(), isFalse);
    });

    test('temporary files are deleted when there is no target, too', () async {
      onWifi = [];
      final send = await build();
      final copy = File('${temp.path}/copy.pdf')..writeAsStringSync('C');
      await send.sendFiles([PickedFile(copy, temporary: true)]);
      expect(copy.existsSync(), isFalse);
    });

    test('sendText sends one file named after the moment, with the text in '
        'UTF-8, and leaves nothing behind', () async {
      final send = await build();
      await send.search();
      await send.sendText('Привет, мир\nline 2 📱');
      expect(peer.asked.single.$1, OfferKind.text);
      expect(peer.asked.single.$4, 1);
      expect(peer.uploads.single, (
        'Text 2026-11-29 12.30.05.txt',
        'Привет, мир\nline 2 📱',
      ));
      expect(send.lastSent!.$1, 'Text sent to Mac.');
      expect(leftIn(temp), isEmpty);
    });

    test('a text over 1 MB is not sent: "Text is too long…"', () async {
      final send = await build();
      await send.search();
      await send.sendText('a' * (1024 * 1024 + 1));
      expect(peer.asked, isEmpty);
      expect(
        send.lastSent!.$1,
        'Text is too long. Shorten your draft in Text and try again.',
      );
      expect(send.lastSentOk, isFalse);
      expect(leftIn(temp), isEmpty);
    });

    test('a text that could not be sent is kept for the next try, and '
        'let go once it is sent', () async {
      final send = await build();
      await send.search();
      expect(send.unsentText, isNull);
      onWifi = [];
      await app.setTarget(const SavedDevice(id: 'mac1', name: 'Mac'));
      await send.sendText('Buy milk\nand bread');
      expect(send.lastSent!.$1, startsWith('Mac wasn’t found.'));
      expect(send.unsentText, 'Buy milk\nand bread');

      onWifi = [device('mac1', 'Mac')];
      peer.outcomes.add(UploadOutcome.networkError);
      await send.sendText(send.unsentText!);
      expect(
        send.lastSent!.$1,
        'Text wasn’t sent. Open Text to try your draft again.',
      );
      expect(send.unsentText, 'Buy milk\nand bread');

      await send.sendText(send.unsentText!);
      expect(send.lastSent!.$1, 'Text sent to Mac.');
      expect(send.unsentText, isNull);
    });

    test('a text that is too long is kept too', () async {
      final send = await build();
      await send.search();
      final long = 'a' * (1024 * 1024 + 1);
      await send.sendText(long);
      expect(send.unsentText, long);
    });

    test('how the last send went is said in the language of now', () async {
      final send = await build();
      await send.search();
      await send.sendText('hello');
      expect(send.lastSent!.$1, 'Text sent to Mac.');
      await app.setLanguage('ru');
      expect(send.lastSent!.$1, 'Текст отправлен на Mac.');
      await app.setLanguage('sr');
      expect(send.lastSent!.$1, 'Tekst je poslat na Mac.');
    });

    test('blank text sends nothing', () async {
      final send = await build();
      await send.search();
      await send.sendText('  \n ');
      expect(peer.asked, isEmpty);
      expect(send.lastSent, isNull);
    });

    test('a second send while one runs goes after it', () async {
      final send = await build();
      await send.search();
      peer.hold = Completer<void>();
      final a = File('${tmp.path}/a.pdf')..writeAsStringSync('A');
      final first = send.sendFiles([PickedFile(a)]);
      // The first send's file is on its way, held there.
      await eventually(() => peer.signal != null);
      expect(send.running, isTrue);
      expect(inFront(send), [('Mac', DeviceStage.underWay, SendStage.sending)]);
      final second = send.sendText('hello');
      // The text waits behind it, and its device is not asked meanwhile.
      await eventually(() => send.waiting != null);
      await pumpEventQueue();
      expect(peer.asked, hasLength(1));
      peer.hold!.complete();
      await Future.wait([first, second]);
      expect(peer.uploads.first, ('a.pdf', 'A'));
      expect(peer.uploads.last.$2, 'hello');
      expect(peer.asked.map((a) => a.$1), [OfferKind.files, OfferKind.text]);
      expect(awake, [true, false]);
    });

    test('keepAwake goes on and off around a send, also when it '
        'fails', () async {
      final send = await build();
      await send.search();
      final a = File('${tmp.path}/a.pdf')..writeAsStringSync('A');
      await send.sendFiles([PickedFile(a)]);
      expect(awake, [true, false]);
      peer.broken = true;
      await send.sendFiles([PickedFile(a)]);
      expect(awake, [true, false, true, false]);
      expect(send.lastSent!.$1, 'Something went wrong. Try again.');
      expect(send.running, isFalse);
    });

    test('the address that answered is stored in the saved target', () async {
      final send = await build();
      await send.choose(device('mac1', 'Mac', '192.168.1.50'));
      onWifi = [device('mac1', 'Mac', '192.168.1.77')];
      final a = File('${tmp.path}/a.pdf')..writeAsStringSync('A');
      await send.sendFiles([PickedFile(a)]);
      expect('${send.target!.address}', 'http://192.168.1.77:8765');
      expect(
        '${(await store.load()).target!.address}',
        'http://192.168.1.77:8765',
      );
    });
  });

  group('how far a send is, and stopping it', () {
    const mb = 1000 * 1000;

    PickedFile sized(String name, int bytes) {
      final file = File('${tmp.path}/$name');
      final raf = file.openSync(mode: FileMode.write);
      raf.truncateSync(bytes);
      raf.closeSync();
      return PickedFile(file);
    }

    test('while a file goes out the screen knows how far it is; before and '
        'after there is nothing to show', () async {
      final send = await build();
      await send.search();
      expect(send.progress, isNull);
      peer.hold = Completer<void>();
      peer.during = (say) => say(2 * mb);
      final sending = send.sendFiles([sized('a.bin', 10 * mb)]);
      await pumpEventQueue();
      final shown = send.progress!;
      expect((shown.done, shown.total), (2 * mb, 10 * mb));
      expect(shown.fraction, 0.2);
      // Too early to name a speed.
      expect((shown.speed, shown.left), (null, null));
      peer.hold!.complete();
      await sending;
      expect(send.progress, isNull);
    });

    test('once two seconds have passed it names the speed and the time '
        'left', () async {
      final send = await build();
      await send.search();
      peer.hold = Completer<void>();
      peer.during = (say) {
        say(0);
        clock = clock.add(const Duration(seconds: 2));
        say(4 * mb);
      };
      final sending = send.sendFiles([sized('a.bin', 10 * mb)]);
      await pumpEventQueue();
      final shown = send.progress!;
      expect(shown.speed, 2 * mb);
      expect(shown.left, const Duration(seconds: 3));
      expect(
        shown.meter(en),
        '4.0 MB of 10.0 MB · 2.0 MB/s · less than a minute left',
      );
      peer.hold!.complete();
      await sending;
    });

    test('the screen is not told more than five times a second, however '
        'often the network takes a piece', () async {
      final send = await build();
      await send.search();
      peer.hold = Completer<void>();
      // How far it was each time the screen was told: of other things too,
      // which changes nothing here.
      final told = <int?>{};
      peer.during = (say) {
        send.addListener(() => told.add(send.progress?.done));
        for (var i = 1; i <= 1000; i++) {
          say(i * 1000);
        }
        clock = clock.add(const Duration(milliseconds: 250));
        say(2 * mb);
      };
      final sending = send.sendFiles([sized('a.bin', 10 * mb)]);
      await pumpEventQueue();
      // The thousand came in the same instant as the file's start, which
      // was told; then a quarter of a second passed.
      expect(told, {2 * mb});
      // What it shows is the latest all the same.
      expect(send.progress!.done, 2 * mb);
      peer.hold!.complete();
      await sending;
    });

    test('Cancel stops the send: the upload is told, the status says so, '
        'and the device may sleep again', () async {
      final send = await build();
      await send.search();
      expect(send.active, isNull);
      peer.hold = Completer<void>();
      final sending = send.sendFiles([sized('a.bin', mb), sized('b.bin', mb)]);
      await pumpEventQueue();
      expect(inFront(send), [('Mac', DeviceStage.underWay, SendStage.sending)]);
      expect(peer.signal!.cancelled, isFalse);

      send.cancel();

      expect(peer.signal!.cancelled, isTrue);
      peer.hold!.complete();
      await sending;
      expect(send.running, isFalse);
      expect(send.active, isNull);
      expect(send.progress, isNull);
      expect(send.lastSent!.$1, 'Cancelled. Nothing was sent.');
      expect(send.lastSentOk, isFalse);
      expect(peer.uploads, isEmpty);
      expect(awake, [true, false]);
    });

    test('a new key stops the send that is under way, and says why: it '
        'may be going to the very device that was lost', () async {
      final send = await build();
      await app.startFirstDevice();
      await send.search();
      for (final (how, change) in [
        ('Reset encryption', app.startOver),
        ('added to other devices', () => app.takeKey(CircleKey.random())),
      ]) {
        // A new key unticks every device: the user ticks it again.
        await app.setTargets([const SavedDevice(id: 'mac1', name: 'Mac')]);
        peer.hold = Completer<void>();
        peer.signal = null;
        final sending = send.sendFiles([
          sized('a.bin', mb),
          sized('b.bin', mb),
        ]);
        await eventually(() => peer.signal != null);
        expect(peer.signal!.cancelled, isFalse, reason: how);

        await change();

        expect(peer.signal!.cancelled, isTrue, reason: how);
        peer.hold!.complete();
        await sending;
        expect(send.running, isFalse, reason: how);
        expect(
          send.lastSent!.$1,
          'Stopped: this device has a new key.',
          reason: how,
        );
        final row = send.latest!.devices.single;
        expect(row.line(en), 'Stopped', reason: how);
        expect(row.result!.end, SendEnd.keyChanged, reason: how);
        expect(peer.uploads, isEmpty, reason: how);
      }
    });

    test(
      'closing Add another device searches again by itself, so that the device '
      'just added is listed; one that closes during a search is followed '
      'by another search',
      () async {
        final send = await build();
        await app.startFirstDevice();
        await send.search();
        await eventually(() => !send.searching);
        final before = browses;

        await app.openAdding();
        await pumpEventQueue();
        expect(browses, before, reason: 'opening searches nothing');
        app.closeAdding();
        await eventually(() => browses == before + 1);
        await eventually(() => !send.searching);

        // Closed while a search runs: that search may have looked before the
        // device joined, so one more follows it.
        await app.openAdding();
        final running = send.search();
        await eventually(() => browses == before + 2);
        app.closeAdding();
        await running;
        await eventually(() => browses == before + 3);
      },
    );

    test('a search under way with no end in sight starts again at once when '
        'the key changes, not when its time is up', () async {
      final first = CircleKey.random();
      final send = await build(
        searchFor: const Duration(seconds: 30),
        browsing: () {
          // It stays open: nothing ends it but its time or a cut.
          final around = StreamController<FoundDevice>();
          addTearDown(around.close);
          return around.stream;
        },
      );
      await app.takeKey(first);
      await eventually(() => browses == 1 && send.searching);
      await app.startOver();
      await eventually(() => browses == 2, timeout: const Duration(seconds: 2));
      expect(send.searching, isTrue);
    });

    test(
      'Reset encryption while a search writes what it found: a search with the '
      'new key follows, and the row shows what it finds',
      () async {
        final first = CircleKey.random();
        final send = await build(
          around: () => app.settings.key == first.encode() ? onWifi : const [],
        );
        // The user presses Reset encryption just as the search, which found one
        // device and chooses it, writes that choice into the settings.
        var pressed = false;
        void pressStartOver() {
          if (!pressed && app.settings.targets.isNotEmpty) {
            pressed = true;
            unawaited(app.startOver());
          }
        }

        app.addListener(pressStartOver);
        addTearDown(() => app.removeListener(pressStartOver));
        await app.takeKey(first);
        await eventually(() => pressed);
        await eventually(() => browses == 2 && !send.searching);
        expect(app.settings.key, isNot(first.encode()));
        // The new key finds nothing here: the chosen Mac says so.
        final row = send.recipients.single;
        expect(
          (row.device.id, row.chosen, row.found, row.missing),
          ('mac1', true, false, true),
        );
      },
    );

    test('a new key that cannot be saved goes back, and a device found with '
        'the key in use is not shown as not found meanwhile', () async {
      final first = CircleKey.random();
      final send = await build(
        browsing: () {
          // It stays open: the search ends when its time is up, or is cut.
          final around = StreamController<FoundDevice>();
          addTearDown(around.close);
          if (app.settings.key == first.encode()) {
            around.add(device('mac1', 'Mac'));
          }
          return around.stream;
        },
      );
      await app.takeKey(first);
      await eventually(() => !send.searching);
      expect([for (final t in app.settings.targets) t.id], ['mac1']);
      // The next save fails: a folder with something in it stands where the
      // save puts its file first.
      // A save that is still under way has its own file there for a
      // moment.
      await eventually(
        () => !File('${tmp.path}/settings.json.tmp').existsSync(),
      );
      final blocker = Directory('${tmp.path}/settings.json.tmp')..createSync();
      File('${blocker.path}/x').writeAsStringSync('x');
      await expectLater(app.startOver(), throwsA(anything));
      expect(app.settings.key, first.encode());
      expect(send.recipients.single.missing, isFalse);
      await eventually(() => !send.searching);
      blocker.deleteSync(recursive: true);
      final row = send.recipients.single;
      expect((row.found, row.missing), (true, false));
    });

    test('a search under way when the key changes starts again with the '
        'new key: what the old key found is never listed', () async {
      final first = CircleKey.random();
      final send = await build(
        browsing: () {
          // It stays open: the search ends when its time is up.
          final around = StreamController<FoundDevice>();
          addTearDown(around.close);
          if (app.settings.key == first.encode()) {
            around.add(device('mac1', 'Mac'));
          }
          return around.stream;
        },
      );
      await app.takeKey(first);
      final searching = send.search();
      await pumpEventQueue();
      await app.startOver();
      await searching;
      await eventually(() => !send.searching);
      expect(send.devices, isEmpty);
    });

    test('a key that stays as it was stops nothing', () async {
      final send = await build();
      await app.startFirstDevice();
      await send.search();
      peer.hold = Completer<void>();
      final sending = send.sendFiles([sized('a.bin', mb)]);
      await eventually(() => peer.signal != null);
      // The app says something changed: another name, not another key.
      await app.setName('Office phone');
      expect(peer.signal!.cancelled, isFalse);
      peer.hold!.complete();
      await sending;
      expect(send.lastSentOk, isTrue);
    });

    test('Cancel with nothing under way does nothing, and does not stop '
        'the next send', () async {
      final send = await build();
      await send.search();
      send.cancel();
      await send.sendFiles([sized('a.bin', 10)]);
      expect(send.lastSentOk, isTrue);
      send.cancel();
      await send.sendFiles([sized('b.bin', 10)]);
      expect(send.lastSentOk, isTrue);
      expect(peer.uploads.map((u) => u.$1), ['a.bin', 'b.bin']);
    });

    test('a text can be stopped too, and stays to be sent again', () async {
      final send = await build();
      await send.search();
      peer.hold = Completer<void>();
      final sending = send.sendText('do not lose me');
      // Stopped while it is on its way, held there.
      await eventually(() => peer.signal != null);
      send.cancel();
      peer.hold!.complete();
      await sending;
      expect(send.unsentText, 'do not lose me');
      expect(send.lastSentOk, isFalse);
    });
  });

  group('a send waits for its device', () {
    const wait = Duration(minutes: 10);
    const pc = '192.168.1.60';

    PickedFile named(String name) =>
        PickedFile(File('${tmp.path}/$name')..writeAsStringSync(name));

    /// A sender with Mac chosen, and Mac not answering.
    Future<SendController> withMacAway() async {
      final send = await build(waitFor: wait);
      await send.search();
      peer.away.add('mac1');
      return send;
    }

    /// The send in front as the screen was told it, each change once: the
    /// device it is under way to and the step, or null while no send is in
    /// front.
    List<(String, SendStage?)?> stepsOf(SendController send) {
      final steps = <(String, SendStage?)?>[];
      send.addListener(() {
        final row = inFront(send)
            .where((row) => row.$2 == DeviceStage.underWay)
            .firstOrNull;
        final now = row == null ? null : (row.$1, row.$3);
        if (steps.isEmpty || steps.last != now) steps.add(now);
      });
      return steps;
    }

    test('a device that does not answer is waited for, and the files go '
        'when it does', () async {
      final send = await withMacAway();
      final sending = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      expect(send.running, isFalse);
      expect(send.active, isNull);
      final waiting = send.waiting!;
      expect(waiting.targets, ['Mac']);
      expect(waiting.count, 1);
      expect(waiting.left, wait);
      expect(waiting.since, clock);
      expect(waiting.busy, isEmpty);
      expect(waiting.vpn, isFalse);
      final card = panelOf(app, send, 'waiting')!;
      expect(card.title, 'Waiting for Mac');
      expect(card.meta, '10:00 left to reconnect');
      expect(card.tone, PanelTone.held);
      expect(send.lastSent, isNull);
      expect(awake, [true]);
      expect(peer.uploads, isEmpty);

      peer.away.clear();
      await sending;
      expect(peer.uploads, [('a.pdf', 'a.pdf')]);
      expect(send.lastSent!.$1, 'Sent 1 to Mac.');
      expect(send.lastSentOk, isTrue);
      expect(send.waiting, isNull);
      expect(awake, [true, false]);
    });

    test('a send that waits goes to where its device was found since: a '
        'device that has moved and sleeps answers no search for it, only '
        'at its new address', () async {
      final send = await build(waitFor: wait);
      await send.search();
      expect('${send.target!.address}', 'http://192.168.1.23:8765');
      const moved = '192.168.1.99';
      finding['mac1'] = Completer<Uri?>()..complete(null);
      peer.only = Uri.parse('http://$moved:8765');
      final sending = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      final then = peer.tried;
      await eventually(() => peer.tried >= then + 2);
      expect(peer.uploads, isEmpty);

      // The app is opened while the device happens to be awake.
      onWifi = [device('mac1', 'Mac', moved)];
      await send.search();
      expect('${send.target!.address}', 'http://$moved:8765');
      await eventually(() => peer.uploads.isNotEmpty);
      await sending;
      expect(peer.uploads, [('a.pdf', 'a.pdf')]);
      expect(send.lastSent!.$1, 'Sent 1 to Mac.');
      expect(send.waiting, isNull);
    });

    test('a send that waits for a device that is no longer the chosen one '
        'keeps the address it was made with', () async {
      final send = await build(waitFor: wait);
      await send.search();
      finding['mac1'] = Completer<Uri?>()..complete(null);
      peer.only = Uri.parse('http://192.168.1.23:8765');
      peer.away.add('mac1');
      final sending = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);

      await send.choose(device('pc2', 'PC', pc));
      peer.away.clear();
      await sending;
      expect(peer.sentTo, [('mac1', 'a.pdf')]);
    });

    test('only the first try says it is looking: the later ones are silent '
        'until the device answers', () async {
      final send = await withMacAway();
      final steps = stepsOf(send);
      final sending = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      final then = peer.tried;
      await eventually(() => peer.tried >= then + 3);
      expect(steps, [('Mac', SendStage.looking), null]);
      expect(send.running, isFalse);

      peer.away.clear();
      await sending;
      expect(steps, [
        ('Mac', SendStage.looking),
        null,
        ('Mac', SendStage.sending),
        null,
      ]);
    });

    test('when the time is up it ends as "wasn\'t found": nothing is sent, '
        'and a copy made for sending is kept for sending again until that '
        'was looked at', () async {
      final send = await withMacAway();
      final copy = File('${tmp.path}/copy.pdf')..writeAsStringSync('x');
      final sending = send.sendFiles([PickedFile(copy, temporary: true)]);
      await eventually(() => send.waiting != null);
      expect(copy.existsSync(), isTrue);

      clock = clock.add(wait);
      await sending;
      expect(send.lastSent!.$1, startsWith('Mac wasn’t found. Check that'));
      expect(send.lastSentOk, isFalse);
      expect(send.waiting, isNull);
      expect(copy.existsSync(), isTrue);
      send.dismissUndelivered();
      expect(copy.existsSync(), isFalse);
      expect(peer.uploads, isEmpty);
      expect(awake, [true, false]);
    });

    test('with a VPN on, the waiting says so, and so does the end', () async {
      final send = await build(waitFor: wait, vpnOn: () async => true);
      await send.search();
      peer.away.add('mac1');
      final sending = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      expect(send.waiting!.vpn, isTrue);
      clock = clock.add(wait);
      await sending;
      expect(send.lastSent!.$1, startsWith('Mac wasn’t found. A VPN is on'));
    });

    test('a busy device is waited for too', () async {
      final send = await build(waitFor: wait);
      await send.search();
      peer.busy.add('mac1');
      final sending = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      expect(send.waiting!.busy, ['Mac']);
      expect(panelOf(app, send, 'waiting')!.title, 'Waiting for Mac');
      expect(panelOf(app, send, 'waiting')!.meta, 'Busy · 10:00 left');
      peer.busy.clear();
      await sending;
      expect(send.lastSent!.$1, 'Sent 1 to Mac.');
      expect(peer.uploads.single.$1, 'a.pdf');
    });

    test('…and when the time is up, "busy" is what it says', () async {
      final send = await build(waitFor: wait);
      await send.search();
      peer.busy.add('mac1');
      final sending = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      clock = clock.add(wait);
      await sending;
      expect(send.lastSent!.$1, 'Mac is busy. Try again in a moment.');
      expect(send.lastSentOk, isFalse);
    });

    test('sends to one device go in the order they were made, one right '
        'after the other', () async {
      final send = await withMacAway();
      final first = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      final second = send.sendFiles([named('b.pdf')]);
      final third = send.sendText('hello');
      await eventually(() => send.waiting!.count == 3);
      expect(send.waiting!.targets, ['Mac']);
      expect(send.waiting!.left, wait);
      expect(
        panelOf(app, send, 'waiting')!.meta,
        '10:00 left to reconnect · 3 sends waiting',
      );
      expect(send.running, isFalse);

      final steps = stepsOf(send);
      peer.away.clear();
      await Future.wait([first, second, third]);
      expect(peer.asked.map((a) => a.$1), [
        OfferKind.files,
        OfferKind.files,
        OfferKind.text,
      ]);
      expect(peer.uploads.map((u) => u.$1).take(2), ['a.pdf', 'b.pdf']);
      expect(peer.uploads.last.$2, 'hello');
      // Once the device is there, the next send does not wait in silence.
      expect(steps.nonNulls, [
        ('Mac', SendStage.sending),
        ('Mac', SendStage.looking),
        ('Mac', SendStage.sending),
        ('Mac', SendStage.looking),
        ('Mac', SendStage.sending),
      ]);
      expect(awake, [true, false]);
    });

    test('a send to another device goes at once while one waits', () async {
      final send = await withMacAway();
      final first = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);

      await send.choose(device('pc1', 'PC', pc));
      final second = send.sendFiles([named('b.pdf')]);
      // From the first moment it is the send in front, not one more that
      // waits.
      expect(send.running, isTrue);
      expect(inFront(send), [('PC', DeviceStage.underWay, SendStage.looking)]);
      expect(send.waiting!.count, 1);
      await second;
      expect(peer.sentTo, [('pc1', 'b.pdf')]);
      expect(send.lastSent!.$1, 'Sent 1 to PC.');
      expect(send.waiting!.targets, ['Mac']);
      expect(send.waiting!.count, 1);
      expect(awake, [true]);

      peer.away.clear();
      await first;
      expect(peer.sentTo, [('pc1', 'b.pdf'), ('mac1', 'a.pdf')]);
      expect(awake, [true, false]);
    });

    test('two devices that are waited for are both named', () async {
      final send = await withMacAway();
      peer.away.add('pc1');
      final first = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      await send.choose(device('pc1', 'PC', pc));
      final second = send.sendFiles([named('b.pdf')]);
      await eventually(() => send.waiting?.count == 2);
      expect(send.waiting!.targets, ['Mac', 'PC']);
      expect(panelOf(app, send, 'waiting')!.title, 'Waiting for Mac and PC');
      peer.away.clear();
      await Future.wait([first, second]);
      expect(peer.sentTo.toSet(), {('mac1', 'a.pdf'), ('pc1', 'b.pdf')});
    });

    test('a silent try makes way for a new send to another device, and its '
        'own send still arrives, once', () async {
      final send = await withMacAway();
      final first = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      // The next silent try for Mac stays in its search.
      final search = finding['mac1'] = Completer<Uri?>();
      await eventually(() => held == 1);

      await send.choose(device('pc1', 'PC', pc));
      await send
          .sendFiles([named('b.pdf')])
          .timeout(const Duration(seconds: 2));
      expect(peer.sentTo, [('pc1', 'b.pdf')]);
      expect(send.waiting!.count, 1);

      finding.remove('mac1');
      search.complete(null);
      peer.away.clear();
      await first;
      expect(peer.sentTo, [('pc1', 'b.pdf'), ('mac1', 'a.pdf')]);
      expect(peer.asked.where((a) => a.$3 == 'mac1'), hasLength(1));
    });

    test(
      'Cancel beside the waiting line drops everything that waits',
      () async {
        final send = await withMacAway();
        final files = send.sendFiles([named('a.pdf')]);
        await eventually(() => send.waiting != null);
        final text = send.sendText('keep me');
        await eventually(() => send.waiting!.count == 2);

        send.cancelWaiting();
        await Future.wait([files, text]);
        expect(send.waiting, isNull);
        expect(send.lastSent!.$1, 'Cancelled. Nothing was sent.');
        expect(send.lastSentOk, isFalse);
        expect(send.unsentText, 'keep me');
        expect(awake, [true, false]);
        expect(leftIn(temp), isEmpty);

        peer.away.clear();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(peer.asked, isEmpty);
        expect(peer.uploads, isEmpty);
      },
    );

    test('…the send that is being tried at that moment too. If the device '
        'takes its request after all, the request is taken back: the send '
        'ends once, and nothing of it goes', () async {
      final send = await withMacAway();
      var ended = 0;
      final sending = send
          .sendFiles([named('a.pdf')])
          .whenComplete(() => ended++);
      await eventually(() => send.waiting != null);
      // The next silent try reaches the device, which is slow to answer.
      final answer = peer.answering = Completer<void>();
      peer.away.clear();
      await eventually(() => peer.inTheAir == 1);

      send.cancelWaiting();
      await sending;
      expect(send.lastSent!.$1, 'Cancelled. Nothing was sent.');
      expect(send.waiting, isNull);
      expect(awake, [true, false]);

      answer.complete();
      await eventually(() => peer.dones.isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 160));
      expect(ended, 1);
      expect(peer.asked, hasLength(1));
      expect(peer.dones, ['r1']);
      expect(peer.uploads, isEmpty);
      expect(send.lastSent!.$1, 'Cancelled. Nothing was sent.');
      expect(awake, [true, false]);
    });

    test('a silent try whose request is in the air makes way too: the '
        'request is taken back, and its send goes afterwards, once', () async {
      final send = await withMacAway();
      final first = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      final answer = peer.answering = Completer<void>();
      peer.away.clear();
      await eventually(() => peer.inTheAir == 1);

      await send.choose(device('pc1', 'PC', pc));
      peer.answering = null;
      await send
          .sendFiles([named('b.pdf')])
          .timeout(const Duration(seconds: 2));
      expect(peer.sentTo, [('pc1', 'b.pdf')]);

      answer.complete();
      await first;
      expect(peer.sentTo, [('pc1', 'b.pdf'), ('mac1', 'a.pdf')]);
      // Mac was asked twice: the first request was taken back unused.
      expect(peer.asked.where((a) => a.$3 == 'mac1'), hasLength(2));
      expect(peer.dones, hasLength(3));
      expect(awake, [true, false]);
    });

    test('Cancel in the last moment of a first try that finds nobody ends '
        'the send: it does not go on to wait', () async {
      final vpn = Completer<bool>();
      var asked = 0;
      final send = await build(
        waitFor: wait,
        vpnOn: () {
          asked++;
          return vpn.future;
        },
      );
      await send.search();
      peer.away.add('mac1');
      final sending = send.sendFiles([named('a.pdf')]);
      await eventually(() => asked == 1);
      expect(inFront(send), [('Mac', DeviceStage.underWay, SendStage.looking)]);

      send.cancel();
      vpn.complete(false);
      await sending.timeout(const Duration(seconds: 2));
      expect(send.lastSent!.$1, 'Cancelled. Nothing was sent.');
      expect(send.waiting, isNull);
      expect(send.running, isFalse);
      expect(awake, [true, false]);
    });

    test('Cancel on a send whose turn has not come yet ends it, and it is '
        'never tried', () async {
      final send = await withMacAway();
      final first = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      // A silent try for Mac is under way and has to end first.
      final search = finding['mac1'] = Completer<Uri?>();
      await eventually(() => held == 1);
      await send.choose(device('pc1', 'PC', pc));
      final second = send.sendFiles([named('b.pdf')]);
      expect(inFront(send), [('PC', DeviceStage.underWay, SendStage.looking)]);

      send.cancel();
      await second;
      expect(send.lastSent!.$1, 'Cancelled. Nothing was sent.');
      expect(send.running, isFalse);
      expect(send.waiting!.count, 1);

      finding.remove('mac1');
      search.complete(null);
      peer.away.clear();
      await first;
      expect(peer.sentTo, [('mac1', 'a.pdf')]);
      expect(peer.asked.where((a) => a.$3 == 'pc1'), isEmpty);
    });

    test('Cancel with nothing waiting does nothing', () async {
      final send = await build(waitFor: wait);
      await send.search();
      send.cancelWaiting();
      expect(send.lastSent, isNull);
      await send.sendFiles([named('a.pdf')]);
      expect(send.lastSent!.$1, 'Sent 1 to Mac.');
    });

    test('Cancel beside a send that travels stops that one: what waits '
        'stays', () async {
      final send = await withMacAway();
      final first = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      await send.choose(device('pc1', 'PC', pc));
      peer.hold = Completer<void>();
      final second = send.sendFiles([named('b.pdf')]);
      await eventually(() => underWay(send, 'PC', SendStage.sending));
      expect(send.running, isTrue);
      expect(inFront(send), [('PC', DeviceStage.underWay, SendStage.sending)]);
      expect(send.waiting!.count, 1);

      send.cancel();
      peer.hold!.complete();
      await second;
      expect(send.lastSent!.$1, 'Cancelled. Nothing was sent.');
      expect(send.running, isFalse);
      expect(send.waiting!.count, 1);
      expect(awake, [true]);

      peer.away.clear();
      await first;
      expect(peer.sentTo, [('mac1', 'a.pdf')]);
    });

    test('a send whose time ran out while another travelled still gets its '
        'try', () async {
      final send = await withMacAway();
      final first = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      await send.choose(device('pc1', 'PC', pc));
      peer.hold = Completer<void>();
      final second = send.sendFiles([named('b.pdf')]);
      await eventually(() => underWay(send, 'PC', SendStage.sending));

      clock = clock.add(wait + const Duration(minutes: 5));
      peer.away.clear();
      peer.hold!.complete();
      await Future.wait([first, second]);
      expect(peer.sentTo, [('pc1', 'b.pdf'), ('mac1', 'a.pdf')]);
    });

    test('a new send to a device gives everything that waits for it ten '
        'more minutes, and they end together', () async {
      final send = await withMacAway();
      final first = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      clock = clock.add(const Duration(minutes: 4));
      final second = send.sendText('later');
      await eventually(() => send.waiting!.count == 2);
      expect(send.waiting!.left, wait);

      // Eleven minutes after the first was made, both still wait.
      clock = clock.add(const Duration(minutes: 7));
      final then = peer.tried;
      await eventually(() => peer.tried >= then + 2);
      expect(send.waiting!.count, 2);
      expect(send.waiting!.left, const Duration(minutes: 3));
      expect(send.lastSent, isNull);

      clock = clock.add(const Duration(minutes: 3));
      await Future.wait([first, second]);
      expect(send.waiting, isNull);
      expect(send.lastSent!.$1, startsWith('Mac wasn’t found.'));
      expect(send.unsentText, 'later');
      expect(peer.uploads, isEmpty);
      expect(awake, [true, false]);
    });

    test('a send to another device does not change that time', () async {
      final send = await withMacAway();
      final first = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      clock = clock.add(const Duration(minutes: 4));
      await send.choose(device('pc1', 'PC', pc));
      await send.sendFiles([named('b.pdf')]);
      expect(send.waiting!.left, const Duration(minutes: 6));
      send.cancelWaiting();
      await first;
    });

    test('a send past its time that is still being tried: the wait is not '
        'said to be less than nothing', () async {
      final send = await withMacAway();
      final sending = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      final search = finding['mac1'] = Completer<Uri?>();
      await eventually(() => held == 1);
      clock = clock.add(wait + const Duration(minutes: 1));
      expect(send.waiting!.left, Duration.zero);
      expect(panelOf(app, send, 'waiting')!.meta, '0:00 left to reconnect');

      finding.remove('mac1');
      search.complete(null);
      await sending;
      expect(send.lastSent!.$1, startsWith('Mac wasn’t found.'));
    });

    test('one device is busy and one does not answer: the line asks for '
        'the one that does not answer', () async {
      final send = await build(waitFor: wait);
      await send.search();
      peer.busy.add('mac1');
      peer.away.add('pc1');
      final first = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      await send.choose(device('pc1', 'PC', pc));
      final second = send.sendFiles([named('b.pdf')]);
      await eventually(() => send.waiting?.count == 2);
      expect(send.waiting!.targets, ['Mac', 'PC']);
      expect(send.waiting!.busy, ['Mac']);
      // One answers busy and one does not answer: what the user can do
      // something about comes first.
      final card = panelOf(app, send, 'waiting')!;
      expect(card.title, 'Waiting for Mac and PC');
      expect(card.meta, endsWith('left to reconnect · 2 sends waiting'));

      peer.busy.clear();
      peer.away.clear();
      await Future.wait([first, second]);
      expect(peer.sentTo.toSet(), {('mac1', 'a.pdf'), ('pc1', 'b.pdf')});
    });

    test('a send made while the first one to that device is still looking '
        'goes after it', () async {
      final send = await build(waitFor: wait);
      await send.search();
      final search = finding['mac1'] = Completer<Uri?>();
      final first = send.sendFiles([named('a.pdf')]);
      await eventually(() => held == 1);
      expect(inFront(send), [('Mac', DeviceStage.underWay, SendStage.looking)]);
      final second = send.sendFiles([named('b.pdf')]);
      await pumpEventQueue();
      expect(inFront(send), [('Mac', DeviceStage.underWay, SendStage.looking)]);
      expect(send.waiting!.count, 1);

      finding.remove('mac1');
      search.complete(null);
      await Future.wait([first, second]);
      expect(peer.uploads.map((u) => u.$1), ['a.pdf', 'b.pdf']);
      expect(awake, [true, false]);
    });

    test('a silent try that goes wrong ends that send, and says so; the '
        'next one for the device goes on', () async {
      final send = await withMacAway();
      final said = <String>[];
      send.addListener(() {
        final line = send.lastSent?.$1;
        if (line != null && (said.isEmpty || said.last != line)) said.add(line);
      });
      final first = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      final second = send.sendFiles([named('b.pdf')]);
      await eventually(() => send.waiting!.count == 2);

      peer.brokenOnce = true;
      peer.away.clear();
      await Future.wait([first, second]);
      expect(said, ['Something went wrong. Try again.', 'Sent 1 to Mac.']);
      expect(peer.uploads.map((u) => u.$1), ['b.pdf']);
      expect(awake, [true, false]);
    });

    group('what did not go while something waits has a panel of its own '
        'beside the waiting one', () {
      test('a send to another device that broke off', () async {
        final send = await withMacAway();
        final first = send.sendFiles([named('a.pdf')]);
        await eventually(() => send.waiting != null);
        expect(panelOf(app, send, 'unsent'), isNull);

        await send.choose(device('pc1', 'PC', pc));
        peer.outcomes.add(UploadOutcome.networkError);
        clock = clock.add(const Duration(seconds: 30));
        await send.sendFiles([named('b.pdf'), named('c.pdf')]);
        final state = panelOf(app, send, 'waiting')!;
        expect(state.title, 'Waiting for Mac');
        expect(state.tone, PanelTone.held);
        final unsent = panelOf(app, send, 'unsent')!;
        expect(unsent.title, 'Delivery incomplete');
        expect(unsent.meta, '2 unsent · Review');

        peer.away.clear();
        await first;
        expect(panelOf(app, send, 'waiting'), isNull);
        // What went well since does not take it away: it was not looked at.
        expect(panelOf(app, send, 'unsent'), isNotNull);
        unsent.onOpen!();
        expect(send.shown!.ok, isFalse);
        send.closeShown();
        expect(homePanelsOf(app, send), isEmpty);
      });

      test('a text that is too long', () async {
        final send = await withMacAway();
        final first = send.sendFiles([named('a.pdf')]);
        await eventually(() => send.waiting != null);
        await send.sendText('a' * (kMaxTextBytes + 1));
        expect(panelOf(app, send, 'waiting')!.title, 'Waiting for Mac');
        final notice = panelOf(app, send, 'notice')!;
        expect(notice.title, startsWith('Text is too long'));
        notice.onOpen!();
        expect(panelOf(app, send, 'notice'), isNull);
        send.cancelWaiting();
        await first;
      });

      test('the sends for one device whose time ran out, while another is '
          'still waited for', () async {
        final send = await withMacAway();
        peer.away.add('pc1');
        final first = send.sendFiles([named('a.pdf')]);
        await eventually(() => send.waiting != null);
        clock = clock.add(const Duration(minutes: 5));
        await send.choose(device('pc1', 'PC', pc));
        final second = send.sendFiles([named('b.pdf')]);
        await eventually(() => send.waiting?.count == 2);

        clock = clock.add(const Duration(minutes: 5));
        await first;
        final state = panelOf(app, send, 'waiting')!;
        expect(state.title, 'Waiting for PC');
        expect(state.meta, '5:00 left to reconnect');
        expect(panelOf(app, send, 'unsent')!.meta, '1 unsent · Review');
        send.cancelWaiting();
        await second;
      });

      test('what went well leaves no panel', () async {
        final send = await withMacAway();
        final first = send.sendFiles([named('a.pdf')]);
        await eventually(() => send.waiting != null);
        await send.choose(device('pc1', 'PC', pc));
        await send.sendFiles([named('b.pdf')]);
        expect(send.lastSent!.$1, 'Sent 1 to PC.');
        expect(panelOf(app, send, 'unsent'), isNull);
        expect(
          [for (final panel in homePanelsOf(app, send)) panel.id],
          ['waiting'],
        );
        send.cancelWaiting();
        await first;
      });
    });

    test('the card of a text in front opens the text\'s page, though a '
        'files send waits; the card of a files send opens that send', () async {
      final send = await withMacAway();
      final first = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      await send.choose(device('pc1', 'PC', pc));
      peer.hold = Completer<void>();
      final text = send.sendText('Buy milk');
      await eventually(() => peer.signal != null);
      expect(send.active!.kind, OfferKind.text);
      // A text has its page from Send on; put away, its card opens it
      // again, and not the files that wait.
      expect(send.shown!.kind, OfferKind.text);
      send.closeShown();
      expect(send.canShowCurrent, isTrue);
      expect(panelOf(app, send, 'sending')!.title, 'Sending text to PC');
      panelOf(app, send, 'sending')!.onOpen!();
      expect(send.shown!.kind, OfferKind.text);
      expect(send.shown!.id, send.active!.id);
      send.closeShown();
      peer.hold!.complete();
      await text;

      peer.hold = Completer<void>();
      peer.signal = null;
      final files = send.sendFiles([named('b.pdf')]);
      await eventually(() => peer.signal != null);
      expect(send.active!.kind, OfferKind.files);
      send.closeShown();
      final open = panelOf(app, send, 'sending')!.onOpen;
      expect(open, isNotNull);
      open!();
      expect(send.shown!.id, send.active!.id);
      peer.hold!.complete();
      peer.away.clear();
      await Future.wait([first, files]);
    });

    test('a text waits too. While it does the Send text box is empty, for '
        'the next text', () async {
      final send = await withMacAway();
      final sending = send.sendText('Buy milk');
      await eventually(() => send.waiting != null);
      expect(send.unsentText, isNull);
      expect(leftIn(temp), isNotEmpty);

      peer.away.clear();
      await sending;
      expect(peer.uploads.single.$2, 'Buy milk');
      expect(send.lastSent!.$1, 'Text sent to Mac.');
      expect(send.unsentText, isNull);
      expect(leftIn(temp), isEmpty);
    });

    test('a text whose time ran out is back in the box', () async {
      final send = await withMacAway();
      final sending = send.sendText('Buy milk');
      await eventually(() => send.waiting != null);
      clock = clock.add(wait);
      await sending;
      expect(send.lastSent!.$1, startsWith('Mac wasn’t found.'));
      expect(send.unsentText, 'Buy milk');
      expect(leftIn(temp), isEmpty);
    });

    test('a text sent while an older one is in the box takes its place: '
        'the box is empty once it is on its way', () async {
      final send = await build();
      await send.search();
      peer.outcomes.add(UploadOutcome.networkError);
      await send.sendText('old');
      expect(send.unsentText, 'old');
      await send.sendText('new');
      expect(send.unsentText, isNull);
      expect(peer.uploads.single.$2, 'new');
    });

    test('a text that waited and was not sent is back in the box when the '
        'box is empty, whatever was in it meanwhile', () async {
      final send = await withMacAway();
      final first = send.sendText('first, to Mac');
      await eventually(() => send.waiting != null);
      await send.choose(device('pc1', 'PC', pc));
      peer.outcomes.add(UploadOutcome.networkError);
      await send.sendText('second, to PC');
      expect(send.unsentText, 'second, to PC');
      await send.sendText(send.unsentText!);
      expect(send.lastSent!.$1, 'Text sent to PC.');
      expect(send.unsentText, isNull);

      clock = clock.add(wait);
      await first;
      expect(send.lastSent!.$1, startsWith('Mac wasn’t found.'));
      expect(send.unsentText, 'first, to Mac');
    });

    test('a text sent from a box that did not show the one that came back '
        'meanwhile leaves that one in the box', () async {
      final send = await withMacAway();
      final first = send.sendText('first, to Mac');
      await eventually(() => send.waiting != null);
      // The box is opened, empty. While the next text is typed the first
      // one's time runs out.
      clock = clock.add(wait);
      await first;
      expect(send.unsentText, 'first, to Mac');
      await send.choose(device('pc1', 'PC', pc));
      await send.sendText('typed meanwhile', draft: '');
      expect(peer.uploads.single.$2, 'typed meanwhile');
      expect(send.unsentText, 'first, to Mac');
    });

    test('a text sent from a box that showed the old one takes its '
        'place', () async {
      final send = await build();
      await send.search();
      peer.outcomes.add(UploadOutcome.networkError);
      await send.sendText('old');
      await send.sendText('old, made better', draft: 'old');
      expect(send.unsentText, isNull);
      expect(peer.uploads.single.$2, 'old, made better');
    });

    test('of two texts that were not sent, the later one is in the '
        'box', () async {
      final send = await withMacAway();
      final first = send.sendText('first');
      await eventually(() => send.waiting != null);
      final second = send.sendText('second');
      await eventually(() => send.waiting!.count == 2);
      // Given up together: the older one ends last.
      send.cancelWaiting();
      await Future.wait([first, second]);
      expect(send.unsentText, 'second');
    });

    test('closing the app while one send travels and another waits ends '
        'both', () async {
      final send = await withMacAway();
      final first = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      await send.choose(device('pc1', 'PC', pc));
      peer.hold = Completer<void>();
      final second = send.sendFiles([named('b.pdf')]);
      await eventually(() => underWay(send, 'PC', SendStage.sending));

      send.dispose();
      expect(peer.signal!.cancelled, isTrue);
      peer.hold!.complete();
      await Future.wait([first, second]).timeout(const Duration(seconds: 2));
      expect(peer.uploads, isEmpty);
      expect(awake, [true, false]);
    });

    test(
      'closing the app ends what waits, and lets the device sleep',
      () async {
        final send = await withMacAway();
        final sending = send.sendFiles([named('a.pdf')]);
        await eventually(() => send.waiting != null);
        send.dispose();
        await sending.timeout(const Duration(seconds: 2));
        expect(awake, [true, false]);
        // No try comes after it.
        final then = peer.tried;
        await Future<void>.delayed(const Duration(milliseconds: 160));
        expect(peer.tried, then);
      },
    );
  });

  group('the popup of a send', () {
    const wait = Duration(minutes: 10);
    const pc = '192.168.1.60';
    const mb = 1000 * 1000;

    PickedFile named(String name, {bool copy = false}) => PickedFile(
      File('${tmp.path}/$name')..writeAsStringSync(name),
      temporary: copy,
    );

    PickedFile sized(String name, int bytes) {
      final file = File('${tmp.path}/$name');
      final raf = file.openSync(mode: FileMode.write);
      raf.truncateSync(bytes);
      raf.closeSync();
      return PickedFile(file);
    }

    /// A sender with Mac chosen and answering.
    Future<SendController> ready({Duration waitFor = Duration.zero}) async {
      final send = await build(waitFor: waitFor);
      await send.search();
      return send;
    }

    List<(String, int)> listed(SendController send) => [
      for (final file in send.shown!.files) (file.name, file.bytes),
    ];
    List<FileStage> stages(SendController send) => [
      for (final file in send.shown!.files) file.stage,
    ];

    group('the list before sending', () {
      test('shows the chosen files with their sizes, and sends '
          'nothing', () async {
        final send = await ready();
        await send.prepare([sized('a.bin', 3 * mb), named('b.pdf')]);
        final shown = send.shown!;
        expect(shown.phase, SendPhase.choosing);
        expect(shown.target, 'Mac');
        expect(listed(send), [('a.bin', 3 * mb), ('b.pdf', 5)]);
        expect(shown.bytes, 3 * mb + 5);
        expect(stages(send), [FileStage.waiting, FileStage.waiting]);
        await pumpEventQueue();
        expect(peer.asked, isEmpty);
        expect(peer.tried, 0);
        expect(send.running, isFalse);
        expect(send.waiting, isNull);
        expect(awake, isEmpty);
      });

      test('with no device chosen it says so, shows nothing, and deletes '
          'the copies made for sending', () async {
        onWifi = [];
        final send = await build();
        final copy = named('a.pdf', copy: true);
        await send.prepare([copy]);
        expect(send.shown, isNull);
        expect(send.lastSent!.$1, en.chooseDeviceFirst);
        expect(copy.file.existsSync(), isFalse);
      });

      test('nothing chosen: nothing shown', () async {
        final send = await ready();
        await send.prepare([]);
        expect(send.shown, isNull);
      });

      test('a file is left out: it is not sent, and a copy made of it is '
          'deleted', () async {
        final send = await ready();
        final copy = named('b.pdf', copy: true);
        final kept = named('c.pdf', copy: true);
        await send.prepare([named('a.pdf'), copy, kept]);
        send.leaveOut(1);
        expect(listed(send), [('a.pdf', 5), ('c.pdf', 5)]);
        expect(send.shown!.bytes, 10);
        expect(copy.file.existsSync(), isFalse);
        expect(kept.file.existsSync(), isTrue);

        await send.sendPrepared();
        expect(peer.uploads.map((u) => u.$1), ['a.pdf', 'c.pdf']);
      });

      test('each file has the day its own file was last changed, where it '
          'can be read from; a copy made for sending has none, unless the '
          'chooser said the day of what it was copied from', () async {
        final send = await ready();
        final own = named('a.pdf');
        final changed = DateTime(2026, 12, 9, 14, 30);
        own.file.setLastModifiedSync(changed);
        final copy = named('b.jpg', copy: true);
        copy.file.setLastModifiedSync(DateTime(2026, 12, 14));
        final told = PickedFile(
          File('${tmp.path}/c.jpg')..writeAsStringSync('c'),
          temporary: true,
          modified: DateTime(2026, 12, 1, 8),
        );
        await send.prepare([own, copy, told]);
        final files = send.shown!.files;
        expect(files[0].modified, changed);
        expect(files[1].modified, isNull);
        expect(files[2].modified, DateTime(2026, 12, 1, 8));
        expect(
          [for (final file in files) file.source],
          [own.file.path, copy.file.path, told.file.path],
        );
        expect([for (final file in files) file.index], [0, 1, 2]);
      });

      test('a file that is gone since it was picked has no day', () async {
        final send = await ready();
        final gone = PickedFile(File('${tmp.path}/gone.pdf'));
        await send.prepare([gone, named('b.pdf')]);
        expect(send.shown!.files.first.modified, isNull);
      });

      test('with one left out the others keep their days, and each list '
          'that is reviewed is another one', () async {
        final send = await ready();
        final a = named('a.pdf');
        final b = named('b.pdf');
        a.file.setLastModifiedSync(DateTime(2026, 12, 2));
        b.file.setLastModifiedSync(DateTime(2026, 12, 3));
        await send.prepare([a, b]);
        final first = send.shown!.draft;
        expect(first, isNotNull);
        send.leaveOut(0);
        expect(send.shown!.files.single.modified, DateTime(2026, 12, 3));
        expect(send.shown!.files.single.index, 0);
        expect(send.shown!.draft, same(first));
        await send.prepare([a, b]);
        expect(send.shown!.draft, isNot(same(first)));
        await send.sendPrepared();
        expect(send.shown!.draft, isNull);
        expect(send.shown!.files.first.modified, isNull);
      });

      test('a file of the user is never deleted by leaving it out', () async {
        final send = await ready();
        final own = named('a.pdf');
        await send.prepare([own, named('b.pdf')]);
        send.leaveOut(0);
        expect(own.file.existsSync(), isTrue);
      });

      test('the last file left out leaves the list open and empty: nothing '
          'can be sent from it, its copy is deleted, and a new choice '
          'fills it again', () async {
        final send = await ready();
        final copy = named('a.pdf', copy: true);
        await send.prepare([copy], from: PickSource.media);
        send.leaveOut(0);
        expect(send.shown, isNotNull);
        expect(send.shown!.phase, SendPhase.choosing);
        expect(send.shown!.files, isEmpty);
        expect(send.shown!.source, PickSource.media);
        expect(copy.file.existsSync(), isFalse);
        await send.sendPrepared();
        await pumpEventQueue();
        expect(peer.tried, 0);
        expect(send.shown!.phase, SendPhase.choosing);
        await send.prepare([named('b.pdf')]);
        expect(listed(send), [('b.pdf', 5)]);
        expect(send.shown!.source, PickSource.files);
        send.leaveOut(0);
        send.closeShown();
        expect(send.shown, isNull);
      });

      test('each file of the list says the folder it was chosen with; two '
          'of one name in different folders stay two', () async {
        final send = await ready();
        final one = named('a.pdf');
        final other = named('b.pdf');
        await send.prepare([
          PickedFile(one.file, folder: 'Trip/Day 1'),
          PickedFile(other.file, folder: 'Trip/Day 2'),
          named('c.pdf'),
        ], from: PickSource.folder);
        expect(
          [for (final file in send.shown!.files) file.folder],
          ['Trip/Day 1', 'Trip/Day 2', null],
        );
        expect(send.shown!.source, PickSource.folder);
      });

      test('a number that is no file of the list does nothing', () async {
        final send = await ready();
        await send.prepare([named('a.pdf')]);
        send.leaveOut(3);
        send.leaveOut(-1);
        expect(listed(send), [('a.pdf', 5)]);
      });

      test('Cancel sends nothing and deletes the copies; the user\'s own '
          'files stay', () async {
        final send = await ready();
        final own = named('a.pdf');
        final copy = named('b.pdf', copy: true);
        await send.prepare([own, copy]);
        send.closeShown();
        expect(send.shown, isNull);
        await pumpEventQueue();
        expect(peer.tried, 0);
        expect(peer.uploads, isEmpty);
        expect(own.file.existsSync(), isTrue);
        expect(copy.file.existsSync(), isFalse);
        expect(send.lastSent, isNull);
        expect(awake, isEmpty);
      });

      test('Send sends them; the page goes on with that send, says how '
          'it went, and stays until it is closed', () async {
        final send = await ready();
        final copy = named('b.pdf', copy: true);
        await send.prepare([named('a.pdf'), copy]);
        final sending = send.sendPrepared();
        expect(send.shown!.phase, SendPhase.underWay);
        expect(send.shown!.devices.single.step, SendStage.looking);
        await sending;
        expect(peer.uploads.map((u) => u.$1), ['a.pdf', 'b.pdf']);
        final shown = send.shown!;
        expect(shown.phase, SendPhase.over);
        expect(shown.ok, isTrue);
        expect(stages(send), [FileStage.done, FileStage.done]);
        expect(copy.file.existsSync(), isTrue);

        // Nothing closes it by itself: it says "Delivered" until Done.
        await Future<void>.delayed(const Duration(milliseconds: 200));
        expect(send.shown!.id, shown.id);
        send.closeShown();
        expect(send.shown, isNull);
        // Kept while its page drew the file from it; gone with the page.
        expect(copy.file.existsSync(), isFalse);
      });

      test('from Send on there is no moment without the popup: the list '
          'turns into the send', () async {
        final send = await ready();
        peer.hold = Completer<void>();
        await send.prepare([named('a.pdf')]);
        final gone = <bool>[];
        send.addListener(() => gone.add(send.shown == null));
        final sending = send.sendPrepared();
        await eventually(() => send.shown?.phase == SendPhase.underWay);
        expect(gone, isNotEmpty);
        expect(gone, everyElement(isFalse));
        peer.hold!.complete();
        await sending;
      });

      test('the list goes to the device it names, also when another one '
          'was chosen meanwhile', () async {
        final send = await ready();
        await send.prepare([named('a.pdf')]);
        expect(send.shown!.target, 'Mac');
        await send.choose(device('pc1', 'PC', pc));
        expect(send.shown!.target, 'Mac');
        await send.sendPrepared();
        expect(send.shown!.target, 'Mac');
        expect(send.lastSent!.$1, 'Sent 1 to Mac.');
      });

      test('Send with nothing prepared does nothing', () async {
        final send = await ready();
        await send.sendPrepared();
        expect(peer.tried, 0);
        expect(send.shown, isNull);
      });

      test('a new list takes the place of one that is shown, and the '
          'copies of the old one are deleted', () async {
        final send = await ready();
        final old = named('a.pdf', copy: true);
        await send.prepare([old]);
        await send.prepare([named('b.pdf')]);
        expect(listed(send), [('b.pdf', 5)]);
        expect(old.file.existsSync(), isFalse);
      });

      test('closing the app deletes the copies of a list that is '
          'shown', () async {
        final send = await ready();
        final copy = named('a.pdf', copy: true);
        await send.prepare([copy]);
        send.dispose();
        expect(copy.file.existsSync(), isFalse);
      });
    });

    group('while the send is under way', () {
      test('each file says where it stands, and the heading is the line '
          'of the status', () async {
        final send = await ready();
        peer.hold = Completer<void>();
        peer.during = (say) {
          say(0);
          clock = clock.add(const Duration(seconds: 2));
          say(4 * mb);
        };
        await send.prepare([sized('a.bin', 10 * mb), sized('b.bin', mb)]);
        final sending = send.sendPrepared();
        await pumpEventQueue();
        final shown = send.shown!;
        expect(shown.phase, SendPhase.underWay);
        expect(stages(send), [FileStage.going, FileStage.waiting]);
        final first = shown.files.first;
        expect(first.through, 4 * mb);
        // Its own speed and time, as the whole send has them.
        expect(first.progress!.done, 4 * mb);
        expect(first.progress!.total, 10 * mb);
        expect(first.progress!.left, const Duration(seconds: 3));
        expect(shown.files.last.progress, isNull);

        peer.during = null;
        peer.hold!.complete();
        await sending;
        expect(stages(send), [FileStage.done, FileStage.done]);
        expect(send.shown!.files.first.progress, isNull);
      });

      test('a send in which a file did not go stays on the screen until '
          'it is closed', () async {
        final send = await ready();
        peer.outcomes.addAll([UploadOutcome.saved, UploadOutcome.failed]);
        await send.prepare([named('a.pdf'), named('b.pdf')]);
        await send.sendPrepared();
        // Long after it would have closed by itself.
        await Future<void>.delayed(const Duration(milliseconds: 160));
        final shown = send.shown!;
        expect(shown.phase, SendPhase.over);
        expect(shown.ok, isFalse);
        expect(stages(send), [FileStage.done, FileStage.failed]);

        send.closeShown();
        expect(send.shown, isNull);
      });

      test('Close hides it and the send goes on; what follows does not '
          'bring it back', () async {
        final send = await ready();
        peer.hold = Completer<void>();
        await send.prepare([named('a.pdf'), named('b.pdf')]);
        final sending = send.sendPrepared();
        await pumpEventQueue();

        send.closeShown();
        expect(send.shown, isNull);
        expect(send.running, isTrue);
        final seen = <SendView?>[];
        send.addListener(() => seen.add(send.shown));
        peer.hold!.complete();
        await sending;
        await Future<void>.delayed(const Duration(milliseconds: 160));
        expect(seen, everyElement(isNull));
        expect(peer.uploads, hasLength(2));
        expect(send.lastSent!.$1, 'Sent 2 to Mac.');
      });

      test('Stop sending ends it, and it says so until it is closed', () async {
        final send = await ready();
        peer.hold = Completer<void>();
        await send.prepare([named('a.pdf'), named('b.pdf')]);
        final sending = send.sendPrepared();
        await pumpEventQueue();
        send.stopShown();
        peer.hold!.complete();
        await sending;
        await Future<void>.delayed(const Duration(milliseconds: 160));
        final shown = send.shown!;
        expect(shown.phase, SendPhase.over);
        expect(shown.ok, isFalse);
        expect(stages(send), [FileStage.waiting, FileStage.waiting]);
        expect(peer.uploads, isEmpty);
      });

      test('a text has its page too, from Send on: who it goes to, what '
          'was written, and no files', () async {
        final send = await ready();
        peer.hold = Completer<void>();
        final sending = send.sendText('hello');
        await pumpEventQueue();
        expect(send.running, isTrue);
        final shown = send.shown!;
        expect(shown.kind, OfferKind.text);
        expect(shown.text, 'hello');
        expect(shown.phase, SendPhase.underWay);
        expect(shown.devices.single.name, 'Mac');
        expect(shown.devices.single.files, isEmpty);
        // Put away, it goes on, and opens again.
        send.closeShown();
        expect(send.shown, isNull);
        expect(send.canShowCurrent, isTrue);
        send.showCurrent();
        expect(send.shown!.id, shown.id);
        peer.hold!.complete();
        await sending;
        // Over, it stays to say so.
        expect(send.shown!.phase, SendPhase.over);
        expect(send.shown!.ok, isTrue);
        expect(send.shown!.text, 'hello');
        send.closeShown();
        expect(send.shown, isNull);
      });
    });

    group('what the page of a send shows', () {
      test('a send to one device has one row', () async {
        final send = await ready();
        peer.hold = Completer<void>();
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => peer.signal != null);
        final row = send.shown!.devices.single;
        expect(row.name, 'Mac');
        expect(row.stage, DeviceStage.underWay);
        expect(row.step, SendStage.sending);
        expect(row.away, isFalse);
        expect(row.result, isNull);
        peer.hold!.complete();
        await sending;
      });

      test('a row that is asked about there says so', () async {
        final send = await ready();
        peer.asking.add('mac1');
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(
          () => send.shown?.devices.single.step == SendStage.asking,
        );
        expect(send.shown!.devices.single.stage, DeviceStage.underWay);
        send.stopShown();
        await sending;
      });

      test('a device that does not answer waits with its time left', () async {
        final send = await ready(waitFor: wait);
        peer.away.add('mac1');
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => send.shown?.phase == SendPhase.waiting);
        var row = send.shown!.devices.single;
        expect(row.stage, DeviceStage.waiting);
        expect(row.away, isTrue);
        expect(row.busy, isFalse);
        expect(row.left, wait);
        clock = clock.add(const Duration(minutes: 4));
        row = send.shown!.devices.single;
        expect(row.left, const Duration(minutes: 6));
        send.stopShown();
        await sending;
      });

      test('a busy device waits as busy', () async {
        final send = await ready(waitFor: wait);
        peer.busy.add('mac1');
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => send.shown?.phase == SendPhase.waiting);
        final row = send.shown!.devices.single;
        expect(row.away, isTrue);
        expect(row.busy, isTrue);
        send.stopShown();
        await sending;
      });

      test('a finished row carries how it went', () async {
        final send = await ready();
        peer.outcomes.addAll([UploadOutcome.saved, UploadOutcome.networkError]);
        await send.prepare([named('a.pdf'), named('b.pdf'), named('c.pdf')]);
        await send.sendPrepared();
        final row = send.shown!.devices.single;
        expect(row.stage, DeviceStage.failed);
        expect(row.result!.end, SendEnd.connectionLost);
        expect(row.result!.sent, 1);
        expect(row.result!.total, 3);
        expect(row.line(en), 'Connection lost · 1 of 3 sent');
      });

      test(
        'the view tells files from a text and knows when it ended',
        () async {
          final send = await ready();
          peer.hold = Completer<void>();
          await send.prepare([named('a.pdf')]);
          final sending = send.sendPrepared();
          await eventually(() => peer.signal != null);
          expect(send.shown!.kind, OfferKind.files);
          expect(send.shown!.ended, isNull);
          clock = clock.add(const Duration(seconds: 7));
          final endedAt = clock;
          peer.hold!.complete();
          await sending;
          expect(send.shown!.phase, SendPhase.over);
          expect(send.shown!.ended, endedAt);
        },
      );

      test('the last send stays after it ended and opens again', () async {
        final send = await ready();
        expect(send.latest, isNull);
        expect(send.canShowLatest, isFalse);
        await send.prepare([named('a.pdf')]);
        await send.sendPrepared();
        send.closeShown();
        final latest = send.latest!;
        expect(latest.phase, SendPhase.over);
        expect(latest.ok, isTrue);
        expect(latest.targets, ['Mac']);
        expect(send.canShowLatest, isTrue);

        send.showLatest();
        expect(send.shown!.id, latest.id);
        expect(send.canShowLatest, isFalse);
        // It stays until Close: no closing by itself.
        await Future<void>.delayed(const Duration(milliseconds: 200));
        expect(send.shown, isNotNull);

        send.closeShown();
        expect(send.shown, isNull);
        expect(send.canShowLatest, isTrue);
      });

      test('the last send is not offered while a review is open', () async {
        final send = await ready();
        await send.prepare([named('a.pdf')]);
        await send.sendPrepared();
        send.closeShown();
        await send.prepare([named('b.pdf')]);
        expect(send.canShowLatest, isFalse);
        send.showLatest();
        expect(send.shown!.phase, SendPhase.choosing);
        send.closeShown();
        expect(send.canShowLatest, isTrue);
      });

      test('the next send that ends takes its place', () async {
        final send = await ready();
        await send.prepare([named('a.pdf')]);
        await send.sendPrepared();
        send.closeShown();
        final first = send.latest!.id;
        await send.prepare([named('b.pdf')]);
        await send.sendPrepared();
        send.closeShown();
        expect(send.latest!.id, isNot(first));
      });

      test('a text is the latest too, and its page opens again', () async {
        final send = await ready();
        peer.hold = Completer<void>();
        final sending = send.sendText('Buy milk');
        await eventually(() => peer.signal != null);
        expect(send.active!.kind, OfferKind.text);
        expect(send.active!.ended, isNull);
        clock = clock.add(const Duration(seconds: 3));
        final endedAt = clock;
        peer.hold!.complete();
        await sending;
        expect(send.latest!.kind, OfferKind.text);
        expect(send.latest!.ended, endedAt);
        expect(send.latest!.ok, isTrue);
        // Its page stands open from Send on.
        expect(send.canShowLatest, isFalse);
        send.closeShown();
        expect(send.canShowLatest, isTrue);
        send.showLatest();
        expect(send.shown!.kind, OfferKind.text);
      });

      test('a send with something unsent waits to be looked at: it is '
          'kept until its page was opened and closed', () async {
        final send = await ready();
        expect(send.undelivered, isNull);
        peer.outcomes.addAll([UploadOutcome.saved, UploadOutcome.networkError]);
        await send.prepare([named('a.pdf'), named('b.pdf'), named('c.pdf')]);
        final sending = send.sendPrepared();
        // Put away while it runs: its end is not seen.
        send.closeShown();
        await sending;
        expect(send.shown, isNull);
        expect(send.undelivered!.ok, isFalse);
        expect(send.canShowUndelivered, isTrue);

        send.showUndelivered();
        expect(send.shown!.id, send.undelivered!.id);
        expect(send.canShowUndelivered, isFalse);
        send.closeShown();
        expect(send.undelivered, isNull);
        expect(send.canShowUndelivered, isFalse);
      });

      test('a send that failed with its page open is looked at when that '
          'page is closed', () async {
        final send = await ready();
        peer.outcomes.add(UploadOutcome.networkError);
        await send.prepare([named('a.pdf')]);
        await send.sendPrepared();
        expect(send.shown!.phase, SendPhase.over);
        expect(send.undelivered, isNotNull);
        send.closeShown();
        expect(send.undelivered, isNull);
      });

      test('leaving the screen puts away the page of a send that is '
          'over, and what Home says of one with something unsent', () async {
        final send = await ready();
        peer.outcomes.add(UploadOutcome.networkError);
        await send.prepare([named('a.pdf')]);
        await send.sendPrepared();
        expect(send.shown!.phase, SendPhase.over);
        expect(send.undelivered, isNotNull);
        var told = 0;
        send.addListener(() => told++);
        send.leftScreen();
        expect(send.shown, isNull);
        expect(send.undelivered, isNull);
        expect(told, 1);
        // Nothing to put away: nobody is told.
        send.leftScreen();
        expect(told, 1);
      });

      test('leaving the screen lets go of an unsent send whose page was '
          'put away, and of the page of one that went well', () async {
        final send = await ready();
        peer.outcomes.add(UploadOutcome.networkError);
        await send.prepare([named('a.pdf')]);
        final first = send.sendPrepared();
        send.closeShown();
        await first;
        expect(send.undelivered, isNotNull);
        await send.prepare([named('b.pdf')]);
        await send.sendPrepared();
        expect(send.shown!.ok, isTrue);
        send.leftScreen();
        expect(send.shown, isNull);
        expect(send.undelivered, isNull);
      });

      test('leaving the screen keeps the page of a send that runs, and '
          'its end is there to see on the way back', () async {
        final send = await ready();
        peer.hold = Completer<void>();
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await pumpEventQueue();
        send.leftScreen();
        expect(send.shown, isNotNull);
        peer.hold!.complete();
        await sending;
        expect(send.shown!.phase, SendPhase.over);
        send.leftScreen();
        expect(send.shown, isNull);
      });

      test('each file of a send says where it is read from, for its '
          'small picture and for opening it; a copy made for sending is '
          'kept while the page of the send is on the screen, also when '
          'all of it went, and deleted when the page is closed', () async {
        final send = await ready();
        final copy = File('${tmp.path}/copy-of-photo.jpg')
          ..writeAsBytesSync([1, 2, 3]);
        await send.prepare([PickedFile(copy, temporary: true)]);
        await send.sendPrepared();
        expect(send.shown!.phase, SendPhase.over);
        expect(send.shown!.ok, isTrue);
        expect(send.shown!.devices.single.files.single.source, copy.path);
        // The copy lies where no other app reads: drawn, not opened.
        expect(send.shown!.devices.single.files.single.opens, isFalse);
        expect(copy.existsSync(), isTrue);
        send.closeShown();
        expect(copy.existsSync(), isFalse);
      });

      test('a list of chosen files can go somewhere else: its review is '
          'over, nothing is sent, and the copies stay for who has them '
          'now', () async {
        final send = await ready();
        final copy = File('${tmp.path}/copy-of-photo.jpg')
          ..writeAsBytesSync([1, 2, 3]);
        await send.prepare([PickedFile(copy, temporary: true), named('a.pdf')]);
        final taken = send.takeDraft();
        expect(taken.first.file.path, copy.path);
        expect(taken.first.temporary, isTrue);
        expect(taken, hasLength(2));
        expect(send.shown, isNull);
        expect(send.held, isNull);
        expect(copy.existsSync(), isTrue);
        expect(peer.asked, isEmpty);
        expect(send.takeDraft(), isEmpty);
      });

      test('leaving the screen keeps a list of chosen files', () async {
        final send = await ready();
        await send.prepare([named('a.pdf')]);
        send.leftScreen();
        expect(send.shown!.phase, SendPhase.choosing);
      });

      test('a send that went well after one that did not leaves the '
          'unsent one to be looked at', () async {
        final send = await ready();
        peer.outcomes.add(UploadOutcome.networkError);
        await send.prepare([named('a.pdf')]);
        final first = send.sendPrepared();
        send.closeShown();
        await first;
        final failed = send.undelivered!.id;
        await send.prepare([named('b.pdf')]);
        await send.sendPrepared();
        send.closeShown();
        expect(send.latest!.ok, isTrue);
        expect(send.undelivered!.id, failed);
        send.showUndelivered();
        expect(send.shown!.id, failed);
        send.closeShown();
        expect(send.undelivered, isNull);
      });

      test('a text that was not sent is unsent too: its page says so, '
          'closing it is looking at it, and the text is kept for the '
          'box', () async {
        final send = await ready();
        peer.broken = true;
        await send.sendText('Buy milk');
        expect(send.undelivered!.kind, OfferKind.text);
        expect(send.shown!.id, send.undelivered!.id);
        expect(send.shown!.ok, isFalse);
        send.closeShown();
        expect(send.undelivered, isNull);
        expect(send.unsentText, 'Buy milk');
      });

      test('a text that failed with its page put away is opened from '
          'home, and looked at when that page is closed', () async {
        final send = await ready();
        peer.hold = Completer<void>();
        peer.outcomes.add(UploadOutcome.networkError);
        final sending = send.sendText('Buy milk');
        await eventually(() => peer.signal != null);
        send.closeShown();
        peer.hold!.complete();
        await sending;
        expect(send.shown, isNull);
        expect(send.canShowUndelivered, isTrue);
        final panel = panelOf(app, send, 'unsent')!;
        expect(panel.meta, 'Text not sent · Review');
        panel.onOpen!();
        expect(send.shown!.kind, OfferKind.text);
        send.closeShown();
        expect(send.undelivered, isNull);
        expect(panelOf(app, send, 'unsent'), isNull);
      });

      test('what is said with no send behind it is a notice, until it is '
          'dismissed or something is sent', () async {
        final send = await ready();
        expect(send.notice, isNull);
        send.nothingInFolder();
        expect(send.notice, en.folderNothing);
        send.dismissNotice();
        expect(send.notice, isNull);
        send.nothingInFolder();
        await send.sendText('Buy milk');
        expect(send.notice, isNull);
      });

      test('nothing to paste is said the same way', () async {
        final send = await ready();
        send.nothingCopied();
        expect(send.notice, en.nothingCopied);
        send.dismissNotice();
        expect(send.notice, isNull);
      });

      test('sends that wait apart from the send in front are told apart '
          'from it, and open their own page', () async {
        final send = await ready(waitFor: wait);
        peer.away.add('mac1');
        await send.prepare([named('a.pdf')]);
        final first = send.sendPrepared();
        await eventually(() => send.shown?.phase == SendPhase.waiting);
        final waits = send.shown!.id;
        send.closeShown();
        expect(send.waitingApart!.targets, ['Mac']);
        expect(send.canShowWaiting, isTrue);

        await send.choose(device('pc1', 'PC', pc));
        peer.hold = Completer<void>();
        await send.prepare([named('b.pdf')]);
        final second = send.sendPrepared();
        await eventually(() => peer.signal != null);
        send.closeShown();
        expect(send.active!.targets, ['PC']);
        expect(send.waitingApart!.targets, ['Mac']);
        send.showWaiting();
        expect(send.shown!.id, waits);
        expect(send.canShowWaiting, isFalse);
        send.closeShown();
        peer.hold!.complete();
        await second;
        send.cancelWaiting();
        await first;
      });

      test('the devices of the send in front that still wait are not apart '
          'from it', () async {
        final send = await ready(waitFor: wait);
        await app.setTargets([
          const SavedDevice(id: 'mac1', name: 'Mac'),
          const SavedDevice(id: 'tab3', name: 'iPad'),
        ]);
        peer.hold = Completer<void>();
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => peer.signal != null);
        expect(send.waiting, isNotNull);
        expect(send.waitingApart, isNull);
        expect(send.canShowWaiting, isFalse);
        send.stopShown();
        peer.hold!.complete();
        await sending;
      });

      test('the end of a send and its line carry the same moment', () async {
        // A clock that moves on at every reading: two readings in `_finish`
        // would give two moments.
        var reads = 0;
        final send = await build(
          now: () => clock.add(Duration(milliseconds: reads++)),
        );
        await send.search();
        await send.sendText('Buy milk');
        expect(send.latest!.ended, send.lastSent!.$2);
      });

      test('active is the send in front, its page shown or not', () async {
        final send = await ready();
        expect(send.active, isNull);
        peer.hold = Completer<void>();
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => peer.signal != null);
        expect(send.active, isNotNull);
        expect(send.active!.phase, SendPhase.underWay);
        expect(send.active!.id, send.shown!.id);
        send.closeShown();
        expect(send.shown, isNull);
        expect(send.active, isNotNull);
        expect(send.active!.devices.single.stage, DeviceStage.underWay);
        peer.hold!.complete();
        await sending;
        expect(send.active, isNull);
      });
    });

    group('a device that does not answer', () {
      Future<SendController> withMacAway() async {
        final send = await ready(waitFor: wait);
        peer.away.add('mac1');
        return send;
      }

      test('the popup says that it waits, and for how long', () async {
        final send = await withMacAway();
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => send.shown?.phase == SendPhase.waiting);
        expect(send.shown!.devices.single.left, wait);
        expect(stages(send), [FileStage.waiting]);
        clock = clock.add(const Duration(minutes: 4));
        expect(send.shown!.devices.single.left, const Duration(minutes: 6));

        peer.away.clear();
        await sending;
      });

      test('a busy device and a VPN are said as the status says '
          'them', () async {
        final send = await ready(waitFor: wait);
        peer.busy.add('mac1');
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => send.shown?.phase == SendPhase.waiting);
        expect(send.shown!.devices.single.busy, isTrue);
        peer.busy.clear();
        await sending;
      });

      test('closed, the send goes on waiting; the popup opens again by '
          'itself when the device answers', () async {
        final send = await withMacAway();
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => send.shown?.phase == SendPhase.waiting);
        send.closeShown();
        expect(send.shown, isNull);
        expect(send.waiting!.count, 1);
        // Tries that find nobody do not bring it back.
        final before = peer.tried;
        await eventually(() => peer.tried > before + 2);
        expect(send.shown, isNull);

        peer.hold = Completer<void>();
        peer.away.clear();
        await eventually(() => send.shown != null);
        expect(send.shown!.phase, SendPhase.underWay);
        peer.hold!.complete();
        await sending;
        expect(peer.uploads.map((u) => u.$1), ['a.pdf']);
      });

      test('two sends wait for one device, both popups closed: when it '
          'answers each gets its popup as it goes', () async {
        final send = await withMacAway();
        await send.prepare([named('a.pdf')]);
        final first = send.sendPrepared();
        await eventually(() => send.shown?.phase == SendPhase.waiting);
        send.closeShown();
        await send.prepare([named('b.pdf')]);
        final second = send.sendPrepared();
        await eventually(() => send.shown?.phase == SendPhase.waiting);
        expect(listed(send).single.$1, 'b.pdf');
        send.closeShown();
        expect(send.shown, isNull);
        expect(send.waiting!.count, 2);

        final holdFirst = peer.hold = Completer<void>();
        peer.away.clear();
        await eventually(() => send.shown != null);
        expect(listed(send).single.$1, 'a.pdf');
        expect(send.shown!.phase, SendPhase.underWay);

        // The first goes through; the second is held on its way.
        final holdSecond = peer.hold = Completer<void>();
        holdFirst.complete();
        await first;
        await eventually(
          () => send.shown != null && listed(send).single.$1 == 'b.pdf',
        );
        expect(send.shown!.phase, SendPhase.underWay);
        holdSecond.complete();
        await second;
        expect(peer.uploads.map((u) => u.$1), ['a.pdf', 'b.pdf']);
      });

      test('a send that waited and was never closed is not opened a second '
          'time after it was closed on its way', () async {
        final send = await withMacAway();
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => send.shown?.phase == SendPhase.waiting);
        peer.hold = Completer<void>();
        peer.away.clear();
        await eventually(() => send.shown?.phase == SendPhase.underWay);
        send.closeShown();
        await pumpEventQueue(times: 50);
        expect(send.shown, isNull);
        peer.hold!.complete();
        await sending;
        expect(send.shown, isNull);
      });

      test(
        'what waits for the popup gets it in turn: none is forgotten',
        () async {
          const tab = '192.168.1.61';
          final send = await withMacAway();
          peer.away.add('tab1');
          // A, to the Mac: its popup is open, and it waits.
          await send.prepare([named('a.pdf')]);
          final a = send.sendPrepared();
          await eventually(() => send.shown?.phase == SendPhase.waiting);
          // B, to the tablet: waits too, without a popup.
          await send.choose(device('tab1', 'Tab', tab));
          final b = send.sendFiles([named('b.pdf')]);
          await eventually(() => send.waiting?.count == 2);
          // C, to the PC, from a list over A's popup: it does not go, and
          // stays to say so.
          await send.choose(device('pc1', 'PC', pc));
          peer.outcomes.add(UploadOutcome.failed);
          await send.prepare([named('c.pdf')]);
          await send.sendPrepared();
          expect(send.shown!.target, 'PC');
          expect(send.shown!.ok, isFalse);

          // The tablet answers: B travels, behind C's popup.
          peer.hold = Completer<void>();
          peer.away.remove('tab1');
          await eventually(() => underWay(send, 'Tab', SendStage.sending));
          expect(send.shown!.target, 'PC');

          // C is closed: A had the popup first, and still waits.
          send.closeShown();
          expect(send.shown!.target, 'Mac');
          expect(send.shown!.phase, SendPhase.waiting);
          // Then B, on its way.
          send.closeShown();
          expect(send.shown!.target, 'Tab');
          expect(send.shown!.phase, SendPhase.underWay);

          peer.hold!.complete();
          await b;
          send.cancelWaiting();
          await a;
        },
      );

      test('the time ran out: it says so and stays', () async {
        final send = await withMacAway();
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => send.shown?.phase == SendPhase.waiting);
        clock = clock.add(wait);
        await sending;
        await Future<void>.delayed(const Duration(milliseconds: 160));
        final shown = send.shown!;
        expect(shown.phase, SendPhase.over);
        expect(shown.ok, isFalse);
        expect(shown.devices.single.result!.end, SendEnd.notFound);
      });

      test('Stop sending on a send that waits ends that send, and no '
          'other', () async {
        final send = await withMacAway();
        final first = send.sendFiles([named('a.pdf')]);
        await eventually(() => send.waiting != null);
        await send.prepare([named('b.pdf')]);
        final second = send.sendPrepared();
        await eventually(() => send.waiting?.count == 2);
        expect(send.shown!.phase, SendPhase.waiting);

        send.stopShown();
        await second;
        expect(send.waiting!.count, 1);
        expect(send.shown!.phase, SendPhase.over);

        peer.away.clear();
        await first;
        expect(peer.uploads.map((u) => u.$1), ['a.pdf']);
      });

      test('whether a tap would open anything: only with a send of files '
          'that is under way or waits, and whose popup is put away', () async {
        final send = await withMacAway();
        expect(send.canShowCurrent, isFalse);
        await send.prepare([named('a.pdf')]);
        expect(send.canShowCurrent, isFalse, reason: 'a list is open');
        final sending = send.sendPrepared();
        await eventually(() => send.shown?.phase == SendPhase.waiting);
        expect(send.canShowCurrent, isFalse, reason: 'it is shown');
        send.closeShown();
        expect(send.canShowCurrent, isTrue);
        send.showCurrent();
        expect(send.canShowCurrent, isFalse);
        send.stopShown();
        await sending;
        send.closeShown();
        expect(send.canShowCurrent, isFalse, reason: 'nothing is left');
      });

      test('a tap on the status opens it: for the send in front, else for '
          'the oldest that waits', () async {
        final send = await withMacAway();
        send.showCurrent();
        expect(send.shown, isNull);

        final first = send.sendFiles([named('a.pdf')]);
        final second = send.sendFiles([named('b.pdf')]);
        await eventually(() => send.waiting?.count == 2);
        expect(send.shown, isNull);
        send.showCurrent();
        expect(listed(send), [('a.pdf', 5)]);
        expect(send.shown!.phase, SendPhase.waiting);
        send.closeShown();

        // Another device, which is there: its send is the one in front.
        await send.choose(device('pc1', 'PC', pc));
        peer.hold = Completer<void>();
        final third = send.sendFiles([named('c.pdf')]);
        await pumpEventQueue();
        send.showCurrent();
        expect(listed(send), [('c.pdf', 5)]);
        expect(send.shown!.target, 'PC');
        peer.hold!.complete();
        await third;
        peer.away.clear();
        await Future.wait([first, second]);
      });

      test('while a list is open, a send whose device answers travels '
          'without a popup, and gets it when the list is closed', () async {
        final send = await withMacAway();
        final first = send.sendFiles([named('a.pdf')]);
        await eventually(() => send.waiting != null);

        await send.prepare([named('b.pdf')]);
        peer.hold = Completer<void>();
        peer.away.clear();
        await eventually(() => underWay(send, 'Mac', SendStage.sending));
        // The list is still what is shown.
        expect(send.shown!.phase, SendPhase.choosing);
        expect(listed(send), [('b.pdf', 5)]);

        send.closeShown();
        expect(listed(send), [('a.pdf', 5)]);
        expect(send.shown!.phase, SendPhase.underWay);
        peer.hold!.complete();
        await first;
      });

      test('and nothing opens when that send is over by then', () async {
        final send = await withMacAway();
        final first = send.sendFiles([named('a.pdf')]);
        await eventually(() => send.waiting != null);
        await send.prepare([named('b.pdf')]);
        peer.away.clear();
        await first;
        expect(send.shown!.phase, SendPhase.choosing);
        send.closeShown();
        expect(send.shown, isNull);
      });

      test('the popup of a send that did not go is not pushed aside by a '
          'send whose device answers', () async {
        final send = await withMacAway();
        final first = send.sendFiles([named('a.pdf')]);
        await eventually(() => send.waiting != null);

        await send.choose(device('pc1', 'PC', pc));
        peer.outcomes.add(UploadOutcome.failed);
        await send.prepare([named('b.pdf')]);
        await send.sendPrepared();
        expect(send.shown!.ok, isFalse);
        expect(send.shown!.target, 'PC');

        peer.hold = Completer<void>();
        peer.away.clear();
        await eventually(() => underWay(send, 'Mac', SendStage.sending));
        expect(send.shown!.target, 'PC');
        expect(send.shown!.phase, SendPhase.over);

        send.closeShown();
        expect(send.shown!.target, 'Mac');
        expect(send.shown!.phase, SendPhase.underWay);
        peer.hold!.complete();
        await first;
      });

      test('Send while another send travels: it goes after it, and says '
          'so', () async {
        final send = await withMacAway();
        final first = send.sendFiles([named('a.pdf')]);
        await eventually(() => send.waiting != null);
        await send.choose(device('pc1', 'PC', pc));
        await send.prepare([named('b.pdf')]);
        // The Mac answers while the list is open, and its file travels.
        peer.hold = Completer<void>();
        peer.away.clear();
        await eventually(() => underWay(send, 'Mac', SendStage.sending));

        final second = send.sendPrepared();
        final shown = send.shown!;
        expect(shown.target, 'PC');
        expect(shown.phase, SendPhase.waiting);

        peer.hold!.complete();
        await Future.wait([first, second]);
        expect(peer.sentTo, [('mac1', 'a.pdf'), ('pc1', 'b.pdf')]);
      });
    });
  });

  group('to several devices', () {
    const wait = Duration(minutes: 10);
    const pcHost = '192.168.1.60';
    const tabHost = '192.168.1.70';

    PickedFile named(String name, {bool copy = false}) => PickedFile(
      File('${tmp.path}/$name')..writeAsStringSync(name),
      temporary: copy,
    );

    /// A sender that found Mac, PC and Tablet (a search lists devices by
    /// name), with all three chosen.
    Future<SendController> withThree({
      Duration waitFor = Duration.zero,
      Future<bool> Function()? vpnOn,
    }) async {
      onWifi = [
        device('mac1', 'Mac'),
        device('pc2', 'PC', pcHost),
        device('tab3', 'Tablet', tabHost),
      ];
      final send = await build(waitFor: waitFor, vpnOn: vpnOn);
      await send.search();
      await send.selectAll();
      return send;
    }

    /// Makes these devices, among the rows, the chosen ones.
    Future<void> pick(SendController send, List<String> ids) => app.setTargets([
      for (final row in send.recipients)
        if (ids.contains(row.device.id)) row.device,
    ]);

    List<String> names(SendController send) => [
      for (final device in send.shown!.devices) device.name,
    ];
    List<DeviceStage> stages(SendController send) => [
      for (final device in send.shown!.devices) device.stage,
    ];
    List<String> lines(SendController send) => [
      for (final device in send.shown!.devices) device.line(en),
    ];

    group('choosing', () {
      test('several are kept in the order of the list, each with where it '
          'was found', () async {
        final send = await withThree();
        expect([for (final t in send.targets) t.id], ['mac1', 'pc2', 'tab3']);
        final saved = (await store.load()).targets;
        expect([for (final t in saved) t.name], ['Mac', 'PC', 'Tablet']);
        expect('${saved[1].address}', 'http://$pcHost:8765');
      });

      test('each chosen device that is found under a new name or address '
          'is remembered that way; one that is not found stays as it '
          'was', () async {
        final send = await withThree();
        onWifi = [
          device('mac1', 'Desk Mac'),
          device('pc2', 'PC', '192.168.1.61'),
        ];
        await send.search();
        expect(
          [for (final t in send.targets) (t.name, '${t.address}')],
          [
            ('Desk Mac', 'http://192.168.1.23:8765'),
            ('PC', 'http://192.168.1.61:8765'),
            ('Tablet', 'http://$tabHost:8765'),
          ],
        );
      });

      test('with several chosen, a search chooses nothing by '
          'itself', () async {
        final send = await withThree();
        onWifi = [device('new4', 'New phone', '192.168.1.80')];
        await send.search();
        expect([for (final t in send.targets) t.id], ['mac1', 'pc2', 'tab3']);
      });

      // An app that is installed afresh makes itself a new id: the
      // devices that had chosen it keep the old one, which is never
      // found again, and listed it beside the new one under one name.
      group('a chosen device that came back under a new id', () {
        SavedDevice saved(
          String id,
          String name, [
          String host = '192.168.1.23',
        ]) => SavedDevice(
          id: id,
          name: name,
          address: Uri.parse('http://$host:8765'),
        );
        List<String> chosenIds(SendController send) => [
          for (final t in send.targets) t.id,
        ];

        test('the one chosen device becomes the found device of the same '
            'name, and is saved so', () async {
          final send = await build();
          await app.setTargets([saved('hon9', 'HONOR', '192.168.1.40')]);
          onWifi = [
            device('mac1', 'Mac'),
            device('hon2', 'HONOR', '192.168.1.41'),
          ];
          await send.search();
          expect(
            [for (final t in send.targets) (t.id, t.name, '${t.address}')],
            [('hon2', 'HONOR', 'http://192.168.1.41:8765')],
          );
          expect(
            [
              for (final row in send.recipients)
                (row.device.id, row.found, row.chosen),
            ],
            [('hon2', true, true), ('mac1', true, false)],
          );
          expect(
            [for (final t in (await store.load()).targets) t.id],
            ['hon2'],
          );
        });

        test('among several, the found one takes the old one\'s '
            'place', () async {
          final send = await build();
          await app.setTargets([
            saved('mac1', 'Mac'),
            saved('hon9', 'HONOR', '192.168.1.40'),
            saved('pc2', 'PC', pcHost),
          ]);
          onWifi = [
            device('mac1', 'Mac'),
            device('hon2', 'HONOR', '192.168.1.41'),
            device('pc2', 'PC', pcHost),
          ];
          await send.search();
          expect(chosenIds(send), ['mac1', 'hon2', 'pc2']);
        });

        test('when the found one is chosen as well, the old one is '
            'dropped', () async {
          final send = await build();
          await app.setTargets([
            saved('hon9', 'HONOR', '192.168.1.40'),
            saved('mac1', 'Mac'),
            saved('hon2', 'HONOR', '192.168.1.41'),
          ]);
          onWifi = [
            device('mac1', 'Mac'),
            device('hon2', 'HONOR', '192.168.1.41'),
          ];
          await send.search();
          expect(chosenIds(send), ['mac1', 'hon2']);
          expect(
            [for (final row in send.recipients) row.device.id],
            ['hon2', 'mac1'],
          );
        });

        test('two old ones of that name become the one that is '
            'found', () async {
          final send = await build();
          await app.setTargets([
            saved('hon8', 'HONOR', '192.168.1.39'),
            saved('hon9', 'HONOR', '192.168.1.40'),
          ]);
          onWifi = [device('hon2', 'HONOR', '192.168.1.41')];
          await send.search();
          expect(chosenIds(send), ['hon2']);
        });

        test('not when two devices of that name are found: which one it '
            'was cannot be told', () async {
          final send = await build();
          await app.setTargets([saved('hon9', 'HONOR', '192.168.1.40')]);
          onWifi = [
            device('hon2', 'HONOR', '192.168.1.41'),
            device('hon3', 'HONOR', '192.168.1.42'),
          ];
          await send.search();
          expect(chosenIds(send), ['hon9']);
        });

        test('not when it is found itself: two devices of one name are two '
            'devices', () async {
          final send = await build();
          await app.setTargets([saved('hon9', 'HONOR', '192.168.1.40')]);
          onWifi = [
            device('hon9', 'HONOR', '192.168.1.40'),
            device('hon2', 'HONOR', '192.168.1.41'),
          ];
          await send.search();
          expect(chosenIds(send), ['hon9']);
          expect(
            [
              for (final row in send.recipients)
                (row.device.id, row.found, row.chosen),
            ],
            [('hon2', true, false), ('hon9', true, true)],
          );
        });

        test('not a device of another name', () async {
          final send = await build();
          await app.setTargets([saved('hon9', 'HONOR', '192.168.1.40')]);
          onWifi = [device('mac1', 'Mac')];
          await send.search();
          expect(chosenIds(send), ['hon9']);
        });
      });

      test('the address a device answered at is stored with that device, '
          'and the others stay', () async {
        final send = await withThree();
        onWifi = [
          device('mac1', 'Mac'),
          device('pc2', 'PC', '192.168.1.99'),
          device('tab3', 'Tablet', tabHost),
        ];
        await send.sendFiles([named('a.pdf')]);
        expect(
          [for (final t in send.targets) '${t.address}'],
          [
            'http://192.168.1.23:8765',
            'http://192.168.1.99:8765',
            'http://$tabHost:8765',
          ],
        );
      });
    });

    group('files', () {
      test('each chosen device gets them, one device after '
          'another', () async {
        final send = await withThree();
        await send.sendFiles([named('a.pdf'), named('b.pdf')]);
        expect([for (final ask in peer.asked) ask.$3], ['mac1', 'pc2', 'tab3']);
        expect(peer.sentTo, [
          ('mac1', 'a.pdf'),
          ('mac1', 'b.pdf'),
          ('pc2', 'a.pdf'),
          ('pc2', 'b.pdf'),
          ('tab3', 'a.pdf'),
          ('tab3', 'b.pdf'),
        ]);
        expect(send.lastSent!.$1, 'Sent 2 to Mac, PC and Tablet.');
        expect(send.lastSentOk, isTrue);
        expect(send.running, isFalse);
        expect(send.waiting, isNull);
        expect(awake, [true, false]);
      });

      test('the devices the last search found go first', () async {
        final send = await withThree();
        onWifi = [
          device('pc2', 'PC', pcHost),
          device('tab3', 'Tablet', tabHost),
        ];
        await send.search();
        peer.away.add('mac1');
        await send.sendFiles([named('a.pdf')]);
        // Mac, the first of the chosen, is asked only after the two that
        // were found.
        expect(peer.offered.first, 'pc2');
        expect(peer.offered.indexOf('mac1'), greaterThan(1));
        expect(peer.sentTo, [('pc2', 'a.pdf'), ('tab3', 'a.pdf')]);
        expect(
          send.lastSent!.$1,
          'Sent 1 to PC and Tablet. ${en.notFound('Mac')}',
        );
        expect(send.lastSentOk, isFalse);
      });

      test('a device that is off is waited for while the others get '
          'theirs, and the status says who has them already', () async {
        final send = await withThree(waitFor: wait);
        peer.away.add('mac1');
        final sending = send.sendFiles([named('a.pdf')]);
        await eventually(() => peer.sentTo.length == 2 && !send.running);
        expect(send.waiting, isNotNull);
        expect(peer.sentTo, [('pc2', 'a.pdf'), ('tab3', 'a.pdf')]);
        expect(send.running, isFalse);
        final waiting = send.waiting!;
        expect(waiting.targets, ['Mac']);
        expect(waiting.have, ['PC', 'Tablet']);
        expect(panelOf(app, send, 'waiting')!.title, 'Waiting for Mac');
        expect(send.lastSent, isNull);

        peer.away.clear();
        await sending;
        expect(peer.sentTo.last, ('mac1', 'a.pdf'));
        expect(send.lastSent!.$1, 'Sent 1 to Mac, PC and Tablet.');
        expect(send.lastSentOk, isTrue);
        expect(send.waiting, isNull);
      });

      test('what one device does has no effect on the others: one is '
          'busy, the rest get theirs', () async {
        final send = await withThree();
        peer.busy.add('pc2');
        await send.sendFiles([named('a.pdf')]);
        expect(peer.sentTo, [('mac1', 'a.pdf'), ('tab3', 'a.pdf')]);
        expect(
          send.lastSent!.$1,
          'Sent 1 to Mac and Tablet. PC is busy. Try again in a moment.',
        );
        expect(send.lastSentOk, isFalse);
      });

      test('a device whose user says no ends its own part, and is named '
          'with that', () async {
        final send = await withThree();
        peer.declining.add('mac1');
        await send.sendFiles([named('a.pdf')]);
        expect(peer.sentTo, [('pc2', 'a.pdf'), ('tab3', 'a.pdf')]);
        expect(
          send.lastSent!.$1,
          'Sent 1 to PC and Tablet. ${en.declined('Mac')}',
        );
        expect(send.lastSentOk, isFalse);
      });

      test('with a VPN on, devices that were not found are named '
          'together, and the VPN is said once', () async {
        final send = await withThree(vpnOn: () async => true);
        peer.away.addAll(['mac1', 'pc2', 'tab3']);
        await send.sendFiles([named('a.pdf')]);
        expect(
          send.lastSent!.$1,
          'Mac, PC and Tablet weren’t found. ${en.vpnMayHide}',
        );
        // One alone has the sentence a send to one device has.
        peer.away
          ..clear()
          ..add('pc2');
        await send.sendFiles([named('b.pdf')]);
        expect(
          send.lastSent!.$1,
          'Sent 1 to Mac and Tablet. ${en.notFoundVpn('PC')}',
        );
      });

      test('two devices that are waited for are one send that waits, and '
          'Cancel on that line gives both up', () async {
        final send = await withThree(waitFor: wait);
        peer.away.addAll(['mac1', 'tab3']);
        final sending = send.sendFiles([named('a.pdf')]);
        await eventually(() => peer.sentTo.length == 1 && !send.running);
        final waiting = send.waiting!;
        expect(waiting.targets, ['Mac', 'Tablet']);
        expect(waiting.count, 1);
        expect(waiting.have, ['PC']);
        expect(
          panelOf(app, send, 'waiting')!.title,
          'Waiting for Mac and Tablet',
        );
        send.cancelWaiting();
        await sending;
        expect(send.waiting, isNull);
        expect(send.lastSent!.$1, 'Sent 1 to PC. Stopped for Mac and Tablet.');
        expect(send.lastSentOk, isFalse);
      });

      test('when the time for a device is up, the others keep what they '
          'have and it is said who missed it', () async {
        final send = await withThree(waitFor: wait);
        peer.away.add('pc2');
        final sending = send.sendFiles([named('a.pdf')]);
        await eventually(() => peer.sentTo.length == 2 && !send.running);
        clock = clock.add(wait);
        await sending;
        expect(
          send.lastSent!.$1,
          'Sent 1 to Mac and Tablet. ${en.notFound('PC')}',
        );
      });

      test('a send goes to the devices that were chosen when it was made, '
          'also when the choice changes while it is under way', () async {
        final send = await withThree();
        peer.hold = Completer<void>();
        final sending = send.sendFiles([named('a.pdf')]);
        await eventually(() => peer.signal != null);
        await pick(send, ['mac1']);
        peer.hold!.complete();
        await sending;
        expect(
          [for (final sent in peer.sentTo) sent.$1],
          ['mac1', 'pc2', 'tab3'],
        );
        expect(send.lastSent!.$1, 'Sent 1 to Mac, PC and Tablet.');
      });

      test('the second device is the second of three, also when the '
          'first is still waited for', () async {
        final send = await withThree(waitFor: wait);
        peer.away.add('mac1');
        final first = peer.hold = Completer<void>();
        final sending = send.sendFiles([named('a.pdf')]);
        await eventually(() => underWay(send, 'PC', SendStage.sending));
        // Mac was dealt with: it is waited for. The tablet waits its turn.
        expect(inFront(send), [
          ('Mac', DeviceStage.waiting, null),
          ('PC', DeviceStage.underWay, SendStage.sending),
          ('Tablet', DeviceStage.waiting, null),
        ]);
        expect(
          [for (final row in send.active!.devices) row.away],
          [true, false, false],
        );
        final second = peer.hold = Completer<void>();
        first.complete();
        await eventually(() => underWay(send, 'Tablet', SendStage.sending));
        expect(inFront(send), [
          ('Mac', DeviceStage.waiting, null),
          ('PC', DeviceStage.sent, null),
          ('Tablet', DeviceStage.underWay, SendStage.sending),
        ]);
        final third = peer.hold = Completer<void>();
        second.complete();
        await eventually(() => peer.sentTo.length == 2 && !send.running);
        // Tablet and PC have it: Mac, when it comes back, is the last of
        // the three.
        peer.away.clear();
        await eventually(() => underWay(send, 'Mac', SendStage.sending));
        expect(inFront(send), [
          ('Mac', DeviceStage.underWay, SendStage.sending),
          ('PC', DeviceStage.sent, null),
          ('Tablet', DeviceStage.sent, null),
        ]);
        third.complete();
        await sending;
      });

      test('a device that was not found counts as dealt with: the one '
          'after it is the next of three', () async {
        final send = await withThree(waitFor: wait);
        onWifi = [device('mac1', 'Mac')];
        await send.search();
        peer.away.addAll(['pc2', 'tab3']);
        finding['pc2'] = Completer<Uri?>();
        finding['tab3'] = Completer<Uri?>();
        final sending = send.sendFiles([named('a.pdf')]);
        await eventually(() => underWay(send, 'PC', SendStage.looking));
        expect(inFront(send), [
          ('Mac', DeviceStage.sent, null),
          ('PC', DeviceStage.underWay, SendStage.looking),
          ('Tablet', DeviceStage.waiting, null),
        ]);
        finding['pc2']!.complete(null);
        await eventually(() => underWay(send, 'Tablet', SendStage.looking));
        // PC was not found: it is waited for, and dealt with.
        expect(inFront(send), [
          ('Mac', DeviceStage.sent, null),
          ('PC', DeviceStage.waiting, null),
          ('Tablet', DeviceStage.underWay, SendStage.looking),
        ]);
        expect(
          [for (final row in send.active!.devices) row.away],
          [false, true, false],
        );
        finding['tab3']!.complete(null);
        await eventually(() => !send.running && send.waiting != null);
        send.cancelWaiting();
        await sending;
      });

      test('a device that is waited for is not among those that have it, '
          'whatever another send gave it', () async {
        final send = await withThree(waitFor: wait);
        await pick(send, ['mac1', 'tab3']);
        peer.away.add('tab3');
        final first = send.sendFiles([named('a.pdf')]);
        await eventually(() => peer.sentTo.length == 1 && !send.running);
        // Mac has the first send; now it sleeps, and is sent a second.
        peer.away.add('mac1');
        await pick(send, ['mac1', 'pc2']);
        final second = send.sendFiles([named('b.pdf')]);
        await eventually(() => peer.sentTo.length == 2 && !send.running);
        final waiting = send.waiting!;
        expect(waiting.targets, ['Tablet', 'Mac']);
        expect(waiting.have, ['PC']);
        expect(
          panelOf(app, send, 'waiting')!.title,
          'Waiting for Tablet and Mac',
        );
        send.cancelWaiting();
        await Future.wait([first, second]);
      });

      test('the row of the device in front says that it is looked for, '
          'then that it is asked about there', () async {
        final send = await withThree(waitFor: wait);
        finding['mac1'] = Completer<Uri?>();
        peer.asking.add('mac1');
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => held == 1);
        expect(
          [for (final d in send.shown!.devices) d.step],
          [SendStage.looking, null, null],
        );
        finding['mac1']!.complete(onWifi.first.address);
        await eventually(
          () => send.shown!.devices.first.step == SendStage.asking,
        );
        expect(stages(send).first, DeviceStage.underWay);
        send.stopShown();
        await sending;
        expect(send.running, isFalse);
      });

      test('a device that got only some of the files is named with how '
          'many', () async {
        final send = await withThree();
        // Mac takes both; PC loses the connection at its second file.
        peer.outcomes.addAll([
          UploadOutcome.saved,
          UploadOutcome.saved,
          UploadOutcome.saved,
          UploadOutcome.failed,
        ]);
        await send.sendFiles([named('a.pdf'), named('b.pdf')]);
        expect(
          send.lastSent!.$1,
          'Sent 2 to Mac and Tablet. PC: Sent 1 file. 1 file could not be '
          'sent.',
        );
        expect(send.lastSentOk, isFalse);
      });

      test('while a device is being sent to, the send in front names it, '
          'and the others wait their turn', () async {
        final send = await withThree();
        peer.hold = Completer<void>();
        final sending = send.sendFiles([named('a.pdf')]);
        await eventually(() => peer.signal != null);
        expect(inFront(send), [
          ('Mac', DeviceStage.underWay, SendStage.sending),
          ('PC', DeviceStage.waiting, null),
          ('Tablet', DeviceStage.waiting, null),
        ]);
        peer.hold!.complete();
        await sending;
        expect(send.active, isNull);
      });

      test('while the first device is looked for, the send in front says '
          'so, and the others wait their turn', () async {
        final send = await withThree();
        finding['mac1'] = Completer<Uri?>();
        final sending = send.sendFiles([named('a.pdf')]);
        await eventually(() => held == 1);
        expect(inFront(send), [
          ('Mac', DeviceStage.underWay, SendStage.looking),
          ('PC', DeviceStage.waiting, null),
          ('Tablet', DeviceStage.waiting, null),
        ]);
        finding.remove('mac1')!.complete(Uri.parse('http://192.168.1.23:8765'));
        await sending;
      });

      test('Cancel stops the whole send: the device in front and all that '
          'have not had their turn', () async {
        final send = await withThree();
        peer.hold = Completer<void>();
        final sending = send.sendFiles([named('a.pdf')]);
        await eventually(() => peer.signal != null);
        send.cancel();
        peer.hold!.complete();
        await sending;
        expect(peer.sentTo, isEmpty);
        expect([for (final ask in peer.asked) ask.$3], ['mac1']);
        expect(send.lastSent!.$1, 'Cancelled. Nothing was sent.');
        expect(send.running, isFalse);
        expect(send.waiting, isNull);
      });

      test('copies made only for sending are deleted when the last device '
          'is over, not the first', () async {
        final send = await withThree(waitFor: wait);
        peer.away.add('tab3');
        final copy = named('a.pdf', copy: true);
        final sending = send.sendFiles([copy]);
        await eventually(() => peer.sentTo.length == 2 && !send.running);
        expect(send.waiting, isNotNull);
        expect(copy.file.existsSync(), isTrue);
        peer.away.clear();
        await sending;
        expect(peer.sentTo.length, 3);
        send.closeShown();
        expect(copy.file.existsSync(), isFalse);
      });

      test('a send to one device is as it was: no word of other '
          'devices', () async {
        final send = await withThree();
        await pick(send, ['pc2']);
        peer.hold = Completer<void>();
        final sending = send.sendFiles([named('a.pdf')]);
        await eventually(() => peer.signal != null);
        expect(inFront(send), [
          ('PC', DeviceStage.underWay, SendStage.sending),
        ]);
        peer.hold!.complete();
        await sending;
        expect(send.lastSent!.$1, 'Sent 1 to PC.');
      });
    });

    group('the popup', () {
      test('the list of a folder names the devices that have not said '
          'that they keep folders: those that did, now or earlier in this '
          'run, are not named', () async {
        FoundDevice keeps(String id, String name, String host) => FoundDevice(
          peer: Peer(id: id, name: name),
          address: Uri.parse('http://$host:8765'),
          folders: true,
        );
        onWifi = [
          keeps('mac1', 'Mac', '192.168.1.23'),
          device('pc2', 'PC', pcHost),
          keeps('tab3', 'Tablet', tabHost),
        ];
        final send = await build();
        await send.search();
        await send.selectAll();
        final inFolder = PickedFile(
          File('${tmp.path}/in.pdf')..writeAsStringSync('x'),
          folder: 'Trip/Day 1',
        );
        await send.prepare([inFolder, named('a.pdf')]);
        expect(send.shown!.mayLoseFolders, ['PC']);
        // Without a folder there is nothing to lose.
        await send.prepare([named('a.pdf')]);
        expect(send.shown!.mayLoseFolders, isEmpty);
        // The tablet is off now: what it said is still known. The Mac
        // announces as a version from before: it said so once, and no
        // version takes that back.
        onWifi = [device('mac1', 'Mac'), device('pc2', 'PC', pcHost)];
        await send.search();
        await send.prepare([inFolder]);
        expect(send.shown!.mayLoseFolders, ['PC']);
      });

      test('the list before sending names every chosen device', () async {
        final send = await withThree();
        await send.prepare([named('a.pdf')]);
        final shown = send.shown!;
        expect(shown.phase, SendPhase.choosing);
        expect(shown.targets, ['Mac', 'PC', 'Tablet']);
        expect(shown.devices, isEmpty);
      });

      test('a send keeps its devices when the choice changes '
          'afterwards', () async {
        final send = await withThree();
        await send.prepare([named('a.pdf')]);
        await pick(send, ['mac1']);
        await send.sendPrepared();
        expect(
          [for (final sent in peer.sentTo) sent.$1],
          ['mac1', 'pc2', 'tab3'],
        );
      });

      test('it shows every device with how it stands, and the files of '
          'the one that is being sent to', () async {
        final send = await withThree();
        peer.hold = Completer<void>();
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => peer.signal != null);
        var shown = send.shown!;
        expect(shown.phase, SendPhase.underWay);
        expect(shown.targets, ['Mac', 'PC', 'Tablet']);
        expect(names(send), ['Mac', 'PC', 'Tablet']);
        expect(stages(send), [
          DeviceStage.underWay,
          DeviceStage.waiting,
          DeviceStage.waiting,
        ]);
        expect(shown.files.single.name, 'a.pdf');
        expect(shown.files.single.stage, FileStage.going);

        peer.hold!.complete();
        await sending;
        shown = send.shown!;
        expect(shown.phase, SendPhase.over);
        expect(shown.ok, isTrue);
        expect(stages(send), [
          DeviceStage.sent,
          DeviceStage.sent,
          DeviceStage.sent,
        ]);
        expect(lines(send), ['Delivered', 'Delivered', 'Delivered']);
        // Everything went: it stays to say so, until it is closed.
        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(send.shown!.phase, SendPhase.over);
        send.closeShown();
        expect(send.shown, isNull);
      });

      test('every device has its own files, each with where it stands '
          'for that device; a device that has all of them is delivered '
          'while the next goes on', () async {
        final send = await withThree();
        await pick(send, ['mac1', 'pc2']);
        await send.prepare([named('a.pdf'), named('b.pdf')]);
        // The Mac takes both; the PC is held at its first file.
        var uploads = 0;
        final hold = Completer<void>();
        peer.during = (_) async {
          if (++uploads > 2) await hold.future;
        };
        final sending = send.sendPrepared();
        await eventually(() => uploads > 2);
        final shown = send.shown!;
        expect(shown.phase, SendPhase.underWay);
        final [mac, pc] = shown.devices;
        expect(
          (mac.id, mac.name, mac.stage),
          ('mac1', 'Mac', DeviceStage.sent),
        );
        expect(mac.over, isTrue);
        expect(
          [for (final f in mac.files) (f.index, f.name, f.stage)],
          [(0, 'a.pdf', FileStage.done), (1, 'b.pdf', FileStage.done)],
        );
        expect(mac.sentCount, 2);
        expect(mac.through, mac.bytes);
        expect(mac.missing, isEmpty);
        expect((pc.id, pc.stage), ('pc2', DeviceStage.underWay));
        expect(pc.over, isFalse);
        expect(
          [for (final f in pc.files) (f.index, f.name, f.stage)],
          [(0, 'a.pdf', FileStage.going), (1, 'b.pdf', FileStage.waiting)],
        );
        expect(pc.sentCount, 0);
        expect(pc.missing, isEmpty, reason: 'not over yet');
        hold.complete();
        await sending;
        expect(send.shown!.ok, isTrue);
        expect([for (final d in send.shown!.devices) d.sentCount], [2, 2]);
      });

      test('a device that ended with files missing keeps which ones: one '
          'failed file is no delivery', () async {
        final send = await withThree();
        await pick(send, ['mac1', 'pc2']);
        await send.prepare([named('a.pdf'), named('b.pdf'), named('c.pdf')]);
        // Mac: all three. PC: the second breaks off, and the send with it.
        peer.outcomes.addAll([
          UploadOutcome.saved,
          UploadOutcome.saved,
          UploadOutcome.saved,
          UploadOutcome.saved,
          UploadOutcome.networkError,
        ]);
        await send.sendPrepared();
        final shown = send.shown!;
        expect(shown.phase, SendPhase.over);
        expect(shown.ok, isFalse);
        final pc = shown.devices[1];
        expect(pc.stage, DeviceStage.failed);
        expect(pc.sentCount, lessThan(3));
        expect(pc.missing, isNotEmpty);
        expect(
          {for (final f in pc.files) f.index},
          {0, 1, 2},
          reason: 'every file keeps its place',
        );
        expect([
          for (final f in pc.missing) f.stage,
        ], everyElement(isNot(FileStage.done)));
        expect(pc.sentCount + pc.missing.length, 3);
        expect(shown.devices[0].stage, DeviceStage.sent);
        expect(shown.devices[0].missing, isEmpty);
      });

      test('two files of one name in different folders stay two files, '
          'each with its place and its folder', () async {
        final send = await withThree();
        await pick(send, ['mac1']);
        final one = Directory('${tmp.path}/Trip/Day 1')
          ..createSync(recursive: true);
        final two = Directory('${tmp.path}/Trip/Day 2')
          ..createSync(recursive: true);
        await send.prepare([
          PickedFile(
            File('${one.path}/a.jpg')..writeAsStringSync('1'),
            folder: 'Trip/Day 1',
          ),
          PickedFile(
            File('${two.path}/a.jpg')..writeAsStringSync('22'),
            folder: 'Trip/Day 2',
          ),
        ]);
        expect(
          [for (final f in send.shown!.files) (f.index, f.path)],
          [(0, 'Trip/Day 1/a.jpg'), (1, 'Trip/Day 2/a.jpg')],
        );
        await send.sendPrepared();
        final files = send.shown!.devices.single.files;
        expect(
          [for (final f in files) (f.index, f.path, f.bytes, f.stage)],
          [
            (0, 'Trip/Day 1/a.jpg', 1, FileStage.done),
            (1, 'Trip/Day 2/a.jpg', 2, FileStage.done),
          ],
        );
      });

      test('a device that never had its turn has every file missing once '
          'the send was stopped', () async {
        final send = await withThree(waitFor: wait);
        await pick(send, ['mac1', 'tab3']);
        peer.away.add('tab3');
        await send.prepare([named('a.pdf'), named('b.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => peer.sentTo.length == 2 && !send.running);
        final waits = send.shown!.devices[1];
        expect(waits.stage, DeviceStage.waiting);
        expect(waits.away, isTrue);
        expect(
          [for (final f in waits.files) f.stage],
          [FileStage.waiting, FileStage.waiting],
        );
        send.stopShown();
        await sending;
        final ended = send.shown!.devices[1];
        expect(ended.stage, DeviceStage.failed);
        expect(ended.missing.length, 2);
        expect(send.shown!.devices[0].sentCount, 2);
      });

      test('a device that is waited for says so, with the time left; Stop '
          'ends what is left, and what a device has stays there', () async {
        final send = await withThree(waitFor: wait);
        peer.away.add('tab3');
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => peer.sentTo.length == 2 && !send.running);
        expect(send.waiting, isNotNull);
        var shown = send.shown!;
        expect(shown.phase, SendPhase.waiting);
        expect(stages(send), [
          DeviceStage.sent,
          DeviceStage.sent,
          DeviceStage.waiting,
        ]);
        expect(send.shown!.devices.last.away, isTrue);
        expect(send.shown!.devices.last.left, wait);
        expect(shown.files.single.stage, FileStage.waiting);

        send.stopShown();
        await sending;
        shown = send.shown!;
        expect(shown.phase, SendPhase.over);
        expect(shown.ok, isFalse);
        expect(stages(send).last, DeviceStage.failed);
        expect(lines(send), ['Delivered', 'Delivered', 'Stopped']);
        expect(send.lastSent!.$1, 'Sent 1 to Mac and PC. Stopped for Tablet.');
        expect(peer.sentTo, [('mac1', 'a.pdf'), ('pc2', 'a.pdf')]);
        // It did not all go: the popup stays until it is closed.
        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(send.shown, isNotNull);
      });

      test('Stop while a device is being sent to stops that one and all '
          'the others', () async {
        final send = await withThree();
        peer.hold = Completer<void>();
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => peer.signal != null);
        send.stopShown();
        peer.hold!.complete();
        await sending;
        expect(peer.sentTo, isEmpty);
        expect(send.shown!.phase, SendPhase.over);
        expect(lines(send), ['Stopped', 'Stopped', 'Stopped']);
      });

      test('a device that ended its own way says how, in a few '
          'words', () async {
        final send = await withThree();
        peer.busy.add('pc2');
        peer.away.add('tab3');
        await send.prepare([named('a.pdf')]);
        await send.sendPrepared();
        expect(stages(send), [
          DeviceStage.sent,
          DeviceStage.failed,
          DeviceStage.failed,
        ]);
        expect(lines(send), ['Delivered', 'Busy', 'Not found']);
      });

      test('a device that got only some of the files says so in its row '
          'with why, and the files are then a list without marks', () async {
        final send = await withThree();
        // Mac takes both; PC loses the connection at its second file.
        peer.outcomes.addAll([
          UploadOutcome.saved,
          UploadOutcome.saved,
          UploadOutcome.saved,
          UploadOutcome.networkError,
        ]);
        await send.prepare([named('a.pdf'), named('b.pdf')]);
        await send.sendPrepared();
        final shown = send.shown!;
        expect(shown.phase, SendPhase.over);
        expect(shown.ok, isFalse);
        expect(lines(send), [
          'Delivered',
          'Connection lost · 1 of 2 sent',
          'Delivered',
        ]);
        expect(
          [for (final file in shown.files) (file.name, file.stage)],
          [('a.pdf', FileStage.waiting), ('b.pdf', FileStage.waiting)],
        );
      });

      test('while a device is waited for, the line says what to do about '
          'it, and its row how long still', () async {
        final send = await withThree(waitFor: wait);
        peer.away.add('tab3');
        peer.busy.add('pc2');
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => peer.sentTo.length == 1 && !send.running);
        final shown = send.shown!;
        expect(shown.phase, SendPhase.waiting);
        final rows = send.shown!.devices;
        expect(rows[1].busy, isTrue);
        expect(rows[1].left, wait);
        expect(rows[2].away && !rows[2].busy, isTrue);
        expect(rows[2].left, wait);
        send.stopShown();
        await sending;
      });

      test('put away while a device is waited for, it comes back when '
          'that device answers', () async {
        final send = await withThree(waitFor: wait);
        peer.away.add('tab3');
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => peer.sentTo.length == 2 && !send.running);
        expect(send.waiting, isNotNull);
        send.closeShown();
        expect(send.shown, isNull);
        expect(send.canShowCurrent, isTrue);
        peer.hold = Completer<void>();
        peer.away.clear();
        await eventually(() => send.shown != null);
        expect(stages(send).last, DeviceStage.underWay);
        peer.hold!.complete();
        await sending;
      });

      test('a send to one device has the popup it always had', () async {
        final send = await withThree();
        await pick(send, ['pc2']);
        peer.hold = Completer<void>();
        await send.prepare([named('a.pdf')]);
        final sending = send.sendPrepared();
        await eventually(() => peer.signal != null);
        final shown = send.shown!;
        expect(shown.targets, ['PC']);
        expect(shown.target, 'PC');
        expect(shown.devices.single.name, 'PC');
        peer.hold!.complete();
        await sending;
      });
    });

    group('a text', () {
      test('goes to each chosen device', () async {
        final send = await withThree();
        await send.sendText('hello');
        expect(
          [for (final ask in peer.asked) (ask.$1, ask.$3)],
          [
            (OfferKind.text, 'mac1'),
            (OfferKind.text, 'pc2'),
            (OfferKind.text, 'tab3'),
          ],
        );
        expect(send.lastSent!.$1, 'Text sent to Mac, PC and Tablet.');
        expect(send.lastSentOk, isTrue);
        expect(send.unsentText, isNull);
        // Its page names every device, and what was written.
        expect(send.shown!.kind, OfferKind.text);
        expect(send.shown!.text, 'hello');
        expect(names(send), ['Mac', 'PC', 'Tablet']);
        expect(leftIn(temp), isEmpty);
      });

      test('that did not reach every device is back in the box', () async {
        final send = await withThree();
        peer.away.add('tab3');
        await send.sendText('hello');
        expect(peer.uploads.length, 2);
        expect(
          send.lastSent!.$1,
          'Text sent to Mac and PC. ${en.notFound('Tablet')}',
        );
        expect(send.lastSentOk, isFalse);
        expect(send.unsentText, 'hello');
        expect(leftIn(temp), isEmpty);
      });

      test('its file stays until the device that is waited for has it '
          'too', () async {
        final send = await withThree(waitFor: wait);
        peer.away.add('tab3');
        final sending = send.sendText('hello');
        await eventually(() => peer.uploads.length == 2 && !send.running);
        expect(leftIn(temp), isNotEmpty);
        peer.away.clear();
        await sending;
        expect(
          [for (final sent in peer.sentTo) sent.$1],
          ['mac1', 'pc2', 'tab3'],
        );
        expect(
          [for (final up in peer.uploads) up.$2],
          ['hello', 'hello', 'hello'],
        );
        expect(leftIn(temp), isEmpty);
      });

      test('that reached no device says so as before', () async {
        final send = await withThree();
        peer.away.addAll(['mac1', 'pc2', 'tab3']);
        await send.sendText('hello');
        expect(
          send.lastSent!.$1,
          'Mac, PC and Tablet weren’t found. ${en.notFoundCheck}',
        );
        expect(send.unsentText, 'hello');
      });
    });
  });

  group('sending again by hand', () {
    const pcHost = '192.168.1.60';
    const failed = UploadOutcome.failed;
    const saved = UploadOutcome.saved;

    PickedFile named(String name, {bool copy = false, String? folder}) {
      final dir = Directory('${tmp.path}/${folder ?? '.'}')
        ..createSync(recursive: true);
      return PickedFile(
        File('${dir.path}/$name')..writeAsStringSync(name),
        temporary: copy,
        folder: folder,
      );
    }

    /// A sender with Mac and PC chosen, both there.
    Future<SendController> withTwo({Duration waitFor = Duration.zero}) async {
      onWifi = [device('mac1', 'Mac'), device('pc2', 'PC', pcHost)];
      final send = await build(waitFor: waitFor);
      await send.search();
      await send.selectAll();
      return send;
    }

    /// Sends a, b and c to both: Mac misses b, PC misses a and c.
    Future<List<PickedFile>> sendThree(
      SendController send, {
      bool copies = false,
    }) async {
      final files = [
        named('a.pdf', copy: copies),
        named('b.pdf', copy: copies),
        named('c.pdf', copy: copies),
      ];
      peer.outcomes.addAll([saved, failed, saved, failed, saved, failed]);
      await send.prepare(files);
      await send.sendPrepared();
      return files;
    }

    /// The id under which the device [id] knows the last request it got.
    String requestTo(String id) =>
        peer._askedOf.entries.lastWhere((entry) => entry.value == id).key;

    test('a device asks for what it did not get: that goes to it alone, '
        'also when its result was closed here, and after it nothing is '
        'left to ask for', () async {
      final send = await withTwo();
      await sendThree(send);
      final request = requestTo('mac1');
      send.closeShown();
      peer.sentTo.clear();
      const from = Peer(id: 'mac1', name: 'Mac');
      expect(app.onRest!(from, request), RestAnswer.accepted);
      await eventually(() => peer.sentTo.isNotEmpty && !send.running);
      expect(peer.sentTo, [('mac1', 'b.pdf')]);
      expect(app.onRest!(from, request), RestAnswer.gone);
      expect(app.onRest!(from, requestTo('mac1')), RestAnswer.gone);
    });

    test('a request nobody knows, one of another device, and files that '
        'are gone are not sent', () async {
      final send = await withTwo();
      final files = await sendThree(send);
      peer.sentTo.clear();
      const from = Peer(id: 'mac1', name: 'Mac');
      expect(app.onRest!(from, 'nothing'), RestAnswer.gone);
      expect(app.onRest!(from, requestTo('pc2')), RestAnswer.gone);
      files[1].file.deleteSync();
      expect(app.onRest!(from, requestTo('mac1')), RestAnswer.gone);
      expect(send.running, isFalse);
      expect(peer.sentTo, isEmpty);
    });

    test('while the send still runs, also to another device, it says '
        '"later"', () async {
      final send = await withTwo();
      peer.hold = Completer<void>();
      await send.prepare([named('a.pdf')]);
      final sending = send.sendPrepared();
      await eventually(() => peer._askedOf.isNotEmpty);
      final MapEntry(key: request, value: id) = peer._askedOf.entries.first;
      expect(app.onRest!(Peer(id: id, name: 'Mac'), request), RestAnswer.busy);
      peer.hold!.complete();
      await sending;
    });

    test('asking the sender for the rest: at the address it has now; no '
        'answer when it is not there', () async {
      final asked = <(Uri, String, String)>[];
      final send = await withTwo();
      send.restNet = (base, request, ask) async {
        asked.add((base, request, ask.to));
        return RestAnswer.accepted;
      };
      expect(await app.askRest!('mac1', 'r7'), RestAnswer.accepted);
      expect(asked.single.$2, 'r7');
      expect(asked.single.$3, 'mac1');
      expect(await app.askRest!('nobody', 'r7'), isNull);
      expect(asked, hasLength(1));
    });

    // Windows on a network where no announcement comes through: a send
    // looks for its device anew, but nobody is asked again right after the
    // search that the window's coming to the front began.
    test('asking for the rest of a device that is on the list, when '
        'looking for it anew brings nothing', () async {
      final asked = <Uri>[];
      final send = await withTwo();
      final listed = send.devices
          .singleWhere((device) => device.peer.id == 'mac1')
          .address;
      send.restNet = (base, request, ask) async {
        asked.add(base);
        return RestAnswer.accepted;
      };
      onWifi = [];
      expect(await app.askRest!('mac1', 'r7'), RestAnswer.accepted);
      expect(asked, [listed]);
    });

    test('asking for the rest of a device that has another address by '
        'now', () async {
      final asked = <Uri>[];
      final send = await withTwo();
      onWifi = [device('mac1', 'Mac', '192.168.1.77')];
      send.restNet = (base, request, ask) async {
        asked.add(base);
        return base.host == '192.168.1.77' ? RestAnswer.accepted : null;
      };
      expect(await app.askRest!('mac1', 'r7'), RestAnswer.accepted);
      expect(asked.last.host, '192.168.1.77');
    });

    /// The plan as "device: the files' names".
    List<String> pairs(ResendPlan plan) => [
      for (final part in plan.parts)
        '${part.name}: ${[for (final file in part.files) file.name].join(', ')}',
    ];

    DeviceView row(SendController send, String id) =>
        send.shown!.devices.firstWhere((device) => device.id == id);

    test('the devices of a list that is reviewed can be changed there: the '
        'list keeps its files (copies too), is checked for the new '
        'devices, the ticks on Home follow, and Send sends to them; with '
        'no device nothing changes', () async {
      final send = await withTwo();
      final rows = {for (final row in send.recipients) row.device.id: row};
      await app.setTargets([rows['mac1']!.device]);
      final copy = named('a.pdf', copy: true);
      await send.prepare([copy]);
      expect(send.shown!.targets, ['Mac']);
      expect([for (final d in send.draftTargets) d.id], ['mac1']);
      final before = send.shown!.draft;

      final changing = send.changeDraftTargets([rows['pc2']!.device]);
      expect(send.shown!.targets, ['PC']);
      expect(send.shown!.phase, SendPhase.choosing);
      expect(identical(send.shown!.draft, before), isFalse);
      expect(send.shown!.files.single.name, 'a.pdf');
      expect(copy.file.existsSync(), isTrue);
      await changing;
      expect([for (final d in app.settings.targets) d.id], ['pc2']);

      await send.changeDraftTargets([]);
      expect(send.shown!.targets, ['PC']);

      await send.sendPrepared();
      expect({for (final sent in peer.sentTo) sent.$1}, {'pc2'});
    });
    test('nothing can be sent again while the send runs, and all of it '
        'once it has ended with something missing', () async {
      final send = await withTwo();
      peer.hold = Completer<void>();
      await send.prepare([named('a.pdf')]);
      final sending = send.sendPrepared();
      await eventually(() => send.running);
      expect(send.shown!.canResend, isFalse);
      expect(send.resendPlan().parts, isEmpty);
      peer.hold!.complete();
      await sending;
      // All of it went: nothing to send again.
      expect(send.shown!.canResend, isFalse);
      expect(send.resendPlan().parts, isEmpty);
    });

    test('the plan lists exactly the missing files, by device', () async {
      final send = await withTwo();
      await sendThree(send);
      expect(send.shown!.phase, SendPhase.over);
      expect(send.shown!.canResend, isTrue);
      expect(pairs(send.resendPlan()), ['Mac: b.pdf', 'PC: a.pdf, c.pdf']);
      expect(pairs(send.resendPlan(device: 'pc2', index: 2)), ['PC: c.pdf']);
      // A file the device has is in no plan.
      expect(send.resendPlan(device: 'mac1', index: 0).parts, isEmpty);
    });

    test('one file to one device: only that goes, and the result is the '
        'original send with that file there', () async {
      final send = await withTwo();
      await sendThree(send);
      final id = send.shown!.id;
      peer.asked.clear();
      peer.sentTo.clear();
      await send.resend(device: 'mac1', index: 1);
      expect(peer.sentTo, [('mac1', 'b.pdf')]);
      // One request, for one file.
      expect(peer.asked.single.$3, 'mac1');
      expect(peer.asked.single.$4, 1);
      final view = send.shown!;
      expect(view.id, id);
      expect(view.phase, SendPhase.over);
      expect(view.ok, isFalse);
      expect(row(send, 'mac1').stage, DeviceStage.sent);
      expect(row(send, 'mac1').sentCount, 3);
      expect(row(send, 'pc2').stage, DeviceStage.failed);
      expect(
        [for (final f in row(send, 'pc2').missing) f.name],
        ['a.pdf', 'c.pdf'],
      );
      // What is left to send again is the rest.
      expect(pairs(send.resendPlan()), ['PC: a.pdf, c.pdf']);
      // Home's panel counts what is still missing.
      expect(unsentCount(view), 2);
    });

    test('all that is missing: each device gets what it misses, nothing a '
        'device has goes again, and the send ends as delivered', () async {
      final send = await withTwo();
      await sendThree(send);
      peer.asked.clear();
      peer.sentTo.clear();
      await send.resend();
      expect(peer.sentTo, [
        ('mac1', 'b.pdf'),
        ('pc2', 'a.pdf'),
        ('pc2', 'c.pdf'),
      ]);
      expect([for (final ask in peer.asked) ask.$4], [1, 2]);
      final view = send.shown!;
      expect(view.ok, isTrue);
      expect(view.phase, SendPhase.over);
      expect(view.canResend, isFalse);
      expect(view.devices.map((d) => d.stage), [
        DeviceStage.sent,
        DeviceStage.sent,
      ]);
      expect(send.undelivered, isNull);
      expect(send.lastSentOk, isTrue);
    });

    test('a file that fails again can be sent again, and the other '
        'failures stay', () async {
      final send = await withTwo();
      await sendThree(send);
      // PC's a.pdf goes, its c.pdf fails once more.
      peer.outcomes.addAll([saved, failed]);
      await send.resend(device: 'pc2');
      expect(row(send, 'pc2').stage, DeviceStage.failed);
      expect(row(send, 'pc2').sentCount, 2);
      expect(row(send, 'mac1').stage, DeviceStage.failed);
      expect(pairs(send.resendPlan()), ['Mac: b.pdf', 'PC: c.pdf']);
      expect(send.undelivered ?? send.shown, isNotNull);
      await send.resend();
      expect(send.shown!.ok, isTrue);
    });

    test('a file whose connection broke counts as not sent', () async {
      final send = await withTwo();
      peer.outcomes.addAll([saved, UploadOutcome.networkError]);
      await send.prepare([named('a.pdf'), named('b.pdf'), named('c.pdf')]);
      await send.sendPrepared();
      expect(row(send, 'mac1').result!.end, SendEnd.connectionLost);
      expect(pairs(send.resendPlan(device: 'mac1')), ['Mac: b.pdf, c.pdf']);
    });

    test('a file that can no longer be read is named and not sent; the '
        'rest goes', () async {
      final send = await withTwo();
      final files = await sendThree(send);
      files[2].file.deleteSync();
      final plan = send.resendPlan();
      expect(pairs(plan), ['Mac: b.pdf', 'PC: a.pdf']);
      expect([for (final file in plan.lost) file.name], ['c.pdf']);
      peer.sentTo.clear();
      await send.resend();
      expect(peer.sentTo, [('mac1', 'b.pdf'), ('pc2', 'a.pdf')]);
      final pc = row(send, 'pc2');
      expect(pc.stage, DeviceStage.failed);
      expect(pc.missing.single.name, 'c.pdf');
      expect(pc.missing.single.lost, isTrue);
      expect(send.shown!.ok, isFalse);
      // With nothing left that can be read, nothing can be sent again.
      expect(send.shown!.canResend, isFalse);
      expect(send.resendPlan().parts, isEmpty);
      expect(send.resendPlan().lost.single.name, 'c.pdf');
    });

    test(
      'a copy made for sending that the device took away is said as '
      'that, and the log says why it cannot be read, never its name',
      () async {
        final send = await build();
        await send.search();
        await send.selectAll();
        final film = named('Film.mkv', copy: true);
        final own = named('Notes.pdf');
        peer.outcomes.addAll([failed, failed]);
        await send.prepare([film, own]);
        await send.sendPrepared();
        // The phone clears the app's cache; the other file is deleted.
        film.file.deleteSync();
        own.file.deleteSync();
        final plan = send.resendPlan();
        expect(
          [for (final file in plan.lost) file.name],
          ['Film.mkv', 'Notes.pdf'],
        );
        expect(plan.copies, {0});
        List<String> said() => [
          for (final event in app.events.recent)
            if (event.text.startsWith('Resend')) event.text,
        ];
        expect(said(), [
          'Resend: a file cannot be read (the copy made for sending, '
              'not there, error 2)',
          'Resend: a file cannot be read (its own path, not there, error 2)',
        ]);
        expect(said().join(), isNot(contains('Film')));
        // Each file is written down once, however often it is looked at.
        send.resendPlan();
        await send.resend();
        expect(said(), hasLength(2));
      },
    );

    // What the owner did on a phone: one film to a computer whose app
    // was quit in the middle; the result stays on the screen, the
    // computer's app is started again, then Resend.
    for (final copy in [true, false]) {
      test(
        'one file whose connection broke off for good, its result left '
        'open, can be sent again (${copy ? 'a copy' : 'its own path'})',
        () async {
          final send = await build(retries: 3);
          await send.search();
          await send.selectAll();
          final film = named('Film.mkv', copy: copy);
          // The computer's app is quit while the file travels.
          peer.during = (say) {
            say(3);
            peer.gone = true;
          };
          peer.outcomes.add(UploadOutcome.networkError);
          await send.prepare([film]);
          await send.sendPrepared();
          expect(send.shown!.phase, SendPhase.over);
          expect(send.shown!.ok, isFalse);
          expect(send.shown!.canResend, isTrue);
          // Home is looked at meanwhile, and a search finds the computer
          // again.
          peer
            ..gone = false
            ..during = null;
          await send.search();
          send.cameToFront();
          await send.search();
          expect(film.file.existsSync(), isTrue);
          final plan = send.resendPlan();
          expect(plan.lost, isEmpty);
          expect(pairs(plan), ['Mac: Film.mkv']);
          await send.resend();
          expect(send.shown!.ok, isTrue);
          expect(peer.uploads.single.$1, 'Film.mkv');
          // Closed with Done: a copy is needed no more.
          send.closeShown();
          expect(film.file.existsSync(), !copy);
        },
      );
    }

    test('files of one name in different folders stay apart, and go again '
        'with their folders', () async {
      final send = await withTwo();
      await app.setTargets([
        for (final row in send.recipients)
          if (row.device.id == 'mac1') row.device,
      ]);
      peer.outcomes.addAll([saved, failed]);
      await send.prepare([
        named('a.pdf', folder: 'Trip/Day 1'),
        named('a.pdf', folder: 'Trip/Day 2'),
      ]);
      await send.sendPrepared();
      final plan = send.resendPlan();
      expect(plan.parts.single.files.single.path, 'Trip/Day 2/a.pdf');
      expect(plan.parts.single.files.single.index, 1);
      peer.sentFolders.clear();
      await send.resend(device: 'mac1', index: 1);
      expect(peer.sentFolders, ['Trip/Day 2']);
      expect(send.shown!.ok, isTrue);
    });

    test('while it is sent again the send runs as any other: in front, '
        'marked as sent again, and no longer among the unsent', () async {
      final send = await withTwo();
      await sendThree(send);
      peer.hold = Completer<void>();
      peer.signal = null;
      final again = send.resend(device: 'pc2');
      await eventually(() => peer.signal != null && send.running);
      final view = send.shown!;
      expect(view.phase, SendPhase.underWay);
      expect(view.resending, isTrue);
      expect(view.canResend, isFalse);
      expect(send.resendPlan().parts, isEmpty);
      expect(row(send, 'pc2').stage, DeviceStage.underWay);
      expect(row(send, 'pc2').resending, isTrue);
      // The file it has stays as it is; those that go start at nothing.
      expect(
        [for (final f in row(send, 'pc2').files) f.stage],
        [FileStage.going, FileStage.done, FileStage.waiting],
      );
      // Mac is as it ended.
      expect(row(send, 'mac1').stage, DeviceStage.failed);
      expect(row(send, 'mac1').resending, isFalse);
      expect(send.undelivered, isNull);
      expect(send.active!.id, view.id);
      expect(awake.last, isTrue);
      peer.hold!.complete();
      await again;
      expect(send.running, isFalse);
      expect(send.shown!.resending, isFalse);
      expect(awake.last, isFalse);
    });

    test('of one file that goes again, the device\'s other missing files '
        'stay "not sent"', () async {
      final send = await withTwo();
      await sendThree(send);
      peer.hold = Completer<void>();
      peer.signal = null;
      final again = send.resend(device: 'pc2', index: 2);
      await eventually(() => peer.signal != null && send.running);
      expect(
        [for (final f in row(send, 'pc2').files) f.stage],
        [FileStage.failed, FileStage.done, FileStage.going],
      );
      peer.hold!.complete();
      await again;
      expect(row(send, 'pc2').missing.single.name, 'a.pdf');
    });

    test('a device that is away is waited for, as with any send', () async {
      final send = await withTwo(waitFor: const Duration(minutes: 10));
      await sendThree(send);
      peer.away.add('pc2');
      final again = send.resend(device: 'pc2');
      await eventually(
        () =>
            row(send, 'pc2').stage == DeviceStage.waiting &&
            row(send, 'pc2').away,
      );
      expect(send.shown!.phase, SendPhase.waiting);
      expect(send.waiting, isNotNull);
      peer.away.clear();
      await again;
      expect(row(send, 'pc2').stage, DeviceStage.sent);
    });

    test('stopped while it is sent again: what arrived before stays, and '
        'the rest can be sent again', () async {
      final send = await withTwo();
      await sendThree(send);
      peer.hold = Completer<void>();
      peer.signal = null;
      final again = send.resend(device: 'pc2');
      await eventually(() => peer.signal != null && send.running);
      send.stopShown();
      peer.hold!.complete();
      await again;
      final pc = row(send, 'pc2');
      expect(pc.stage, DeviceStage.failed);
      expect(pc.sentCount, 1);
      expect(pairs(send.resendPlan(device: 'pc2')), ['PC: a.pdf, c.pdf']);
    });

    test('a text is never sent again this way', () async {
      final send = await withTwo();
      peer.away.add('pc2');
      await send.sendText('hello');
      expect(send.shown!.phase, SendPhase.over);
      expect(send.shown!.canResend, isFalse);
      expect(send.resendPlan().parts, isEmpty);
      final asked = peer.tried;
      await send.resend();
      expect(peer.tried, asked);
    });

    group('copies made only for sending', () {
      test('are kept while the result with something unsent is there, '
          'and deleted when it is closed', () async {
        final send = await withTwo();
        final files = await sendThree(send, copies: true);
        expect(
          [for (final f in files) f.file.existsSync()],
          [true, true, true],
        );
        send.closeShown();
        expect(
          [for (final f in files) f.file.existsSync()],
          [false, false, false],
        );
      });

      test('are deleted once everything has arrived after all', () async {
        final send = await withTwo();
        final files = await sendThree(send, copies: true);
        await send.resend();
        expect(send.shown!.ok, isTrue);
        send.closeShown();
        expect(files.any((f) => f.file.existsSync()), isFalse);
      });

      test('are deleted at once when all of it went', () async {
        final send = await withTwo();
        final copy = named('a.pdf', copy: true);
        await send.prepare([copy]);
        await send.sendPrepared();
        expect(send.shown!.ok, isTrue);
        // Its page draws the file from the copy: kept while it is up.
        expect(copy.file.existsSync(), isTrue);
        send.closeShown();
        expect(copy.file.existsSync(), isFalse);
      });

      test('of a result that was put away are kept until Home\'s panel is '
          'dismissed', () async {
        final send = await withTwo();
        peer.hold = Completer<void>();
        final copy = named('a.pdf', copy: true);
        peer.outcomes.addAll([failed, failed]);
        await send.prepare([copy]);
        final sending = send.sendPrepared();
        await eventually(() => send.running);
        send.closeShown();
        peer.hold!.complete();
        await sending;
        expect(send.undelivered, isNotNull);
        expect(copy.file.existsSync(), isTrue);
        // Opened again, it can be sent again from the copy.
        send.showUndelivered();
        await send.resend();
        expect(send.shown!.ok, isTrue);
        send.closeShown();
        expect(copy.file.existsSync(), isFalse);
      });

      test('of a result that was put away are deleted when it is '
          'dismissed', () async {
        final send = await withTwo();
        peer.hold = Completer<void>();
        final copy = named('a.pdf', copy: true);
        peer.outcomes.addAll([failed, failed]);
        await send.prepare([copy]);
        final sending = send.sendPrepared();
        await eventually(() => send.running);
        send.closeShown();
        peer.hold!.complete();
        await sending;
        send.dismissUndelivered();
        expect(copy.file.existsSync(), isFalse);
      });

      test('of a result that a later one takes the place of are '
          'deleted', () async {
        final send = await withTwo();
        final first = await sendThree(send, copies: true);
        // The next send, over the result, fails too.
        final second = named('d.pdf', copy: true);
        peer.outcomes.addAll([failed, failed]);
        await send.prepare([second]);
        await send.sendPrepared();
        expect(first.any((f) => f.file.existsSync()), isFalse);
        expect(second.file.existsSync(), isTrue);
      });

      test('are deleted when the app closes', () async {
        final send = await withTwo();
        final files = await sendThree(send, copies: true);
        send.dispose();
        expect(files.any((f) => f.file.existsSync()), isFalse);
      });
    });
  });

  group('what another app shared', () {
    PickedFile named(String name, {bool copy = false}) => PickedFile(
      File('${tmp.path}/$name')..writeAsStringSync(name),
      temporary: copy,
    );

    FakeShell shell() => app.shell as FakeShell;

    /// A device with its key; with [ticked], Mac is found and ticked.
    Future<SendController> set({bool ticked = true}) async {
      final send = await build(ticks: false);
      await app.startFirstDevice();
      await eventually(() => !send.searching);
      await send.search();
      if (ticked) await send.choose(send.devices.single);
      return send;
    }

    test('the share that started the app, with a device ticked: its files '
        'are listed for review and nothing is sent', () async {
      final send = await set();
      shell().nextShared = Shared.files([named('a.jpg'), named('b.pdf')]);
      await send.takeShared();
      final shown = send.shown!;
      expect(shown.phase, SendPhase.choosing);
      expect([for (final file in shown.files) file.name], ['a.jpg', 'b.pdf']);
      expect(send.held, isNull);
      await pumpEventQueue();
      expect(peer.asked, isEmpty);
      expect(peer.tried, 0);
    });

    test('nothing is taken before the app has started; then what waits is '
        'taken, and what comes later when the system says so', () async {
      final send = await set();
      // The system may say so before the app is ready to go on with it.
      shell().share(Shared.files([named('a.jpg')]));
      await pumpEventQueue();
      expect(shell().calls, isNot(contains('takeShared')));
      expect(send.shown, isNull);

      send.listenForShared();
      await eventually(() => send.shown != null);
      expect(send.shown!.files.single.name, 'a.jpg');
      send.closeShown();

      shell().share(Shared.files([named('b.jpg')]));
      await eventually(() => send.shown != null);
      expect(send.shown!.files.single.name, 'b.jpg');
    });

    test('leaving the review of shared files keeps them: they are held '
        'on Home again with their copies, another device can be ticked, '
        'and Review lists them anew', () async {
      final send = await set();
      final copy = named('a.jpg', copy: true);
      shell().nextShared = Shared.files([copy, named('b.pdf')]);
      await send.takeShared();
      expect(send.shown!.source, PickSource.shared);
      send.closeShown();
      expect(send.shown, isNull);
      final held = send.held!;
      expect(
        [for (final one in held.files) fileName(one.file)],
        ['a.jpg', 'b.pdf'],
      );
      expect(held.bytes, 5 + 5);
      expect(copy.file.existsSync(), isTrue);
      expect(send.canReviewHeld, isTrue);
      await send.reviewHeld();
      expect(send.held, isNull);
      expect(send.shown!.source, PickSource.shared);
      expect(send.shown!.files, hasLength(2));
      // Left once more, and then let go of on Home: now the copy goes.
      send.closeShown();
      expect(copy.file.existsSync(), isTrue);
      send.dropHeld();
      expect(send.held, isNull);
      expect(copy.file.existsSync(), isFalse);
    });

    test('the share that started the app is kept the same way when its '
        'review is left', () async {
      final send = await set();
      final copy = named('a.jpg', copy: true);
      shell().nextShared = Shared.files([copy]);
      send.listenForShared();
      await eventually(() => send.shown != null);
      send.closeShown();
      expect(fileName(send.held!.files.single.file), 'a.jpg');
      expect(copy.file.existsSync(), isTrue);
    });

    test('files that were held and then reviewed are held again when the '
        'review is left', () async {
      final send = await set(ticked: false);
      final copy = named('a.jpg', copy: true);
      shell().nextShared = Shared.files([copy]);
      await send.takeShared();
      await send.choose(send.devices.single);
      await send.reviewHeld();
      expect(send.shown, isNotNull);
      send.closeShown();
      expect(send.held!.files, hasLength(1));
      expect(copy.file.existsSync(), isTrue);
    });

    test('shared files can go somewhere else than to a device, from '
        'their review or from Home; their copies stay', () async {
      final send = await set();
      final copy = named('a.jpg', copy: true);
      shell().nextShared = Shared.files([copy]);
      await send.takeShared();
      expect(send.shown!.phase, SendPhase.choosing);
      expect(send.takeDraft().single.file.path, copy.file.path);
      expect(send.shown, isNull);
      expect(send.held, isNull);

      shell().nextShared = Shared.files([copy]);
      await send.takeShared();
      send.closeShown();
      expect(send.held!.files, hasLength(1));
      expect(send.takeHeld().single.file.path, copy.file.path);
      expect(send.held, isNull);
      expect(copy.file.existsSync(), isTrue);
      expect(send.takeHeld(), isEmpty);
    });

    test('a shared file that was taken out of the review is not held '
        'again; the others are', () async {
      final send = await set();
      final out = named('a.jpg', copy: true);
      final stays = named('b.pdf', copy: true);
      shell().nextShared = Shared.files([out, stays]);
      await send.takeShared();
      send.keepOnly([1]);
      send.closeShown();
      expect(fileName(send.held!.files.single.file), 'b.pdf');
      expect(send.held!.bytes, 5);
      expect(out.file.existsSync(), isFalse);
      expect(stays.file.existsSync(), isTrue);
    });

    test('a newer share that waits on Home stays: the older one, whose '
        'review is left, is let go with its copies', () async {
      final send = await set();
      final older = named('a.jpg', copy: true);
      shell().nextShared = Shared.files([older]);
      await send.takeShared();
      final newer = named('b.jpg', copy: true);
      shell().nextShared = Shared.files([newer]);
      await send.takeShared();
      send.closeShown();
      expect(fileName(send.held!.files.single.file), 'b.jpg');
      expect(older.file.existsSync(), isFalse);
      expect(newer.file.existsSync(), isTrue);
    });

    test('shared files that were sent are not held, and their copies are '
        'deleted', () async {
      final send = await set();
      final copy = named('a.jpg', copy: true);
      shell().nextShared = Shared.files([copy]);
      await send.takeShared();
      await send.sendPrepared();
      expect(send.held, isNull);
      send.closeShown();
      expect(send.held, isNull);
      expect(copy.file.existsSync(), isFalse);
    });

    test('the copies of shared files that are reviewed are deleted when '
        'the app closes', () async {
      final send = await set();
      final copy = named('a.jpg', copy: true);
      shell().nextShared = Shared.files([copy]);
      await send.takeShared();
      send.dispose();
      expect(copy.file.existsSync(), isFalse);
    });

    test('files chosen in the app are given up with their review, as '
        'before: nothing is held', () async {
      final send = await set();
      final copy = named('mine.jpg', copy: true);
      await send.prepare([copy]);
      send.closeShown();
      expect(send.held, isNull);
      expect(copy.file.existsSync(), isFalse);
    });

    test('a controller that was closed hears of no share', () async {
      final send = await set();
      send.listenForShared();
      expect(shell().onShared, isNotNull);
      send.dispose();
      expect(shell().onShared, isNull);
    });

    test('a share is handed over once: asked again, nothing comes', () async {
      final send = await set();
      shell().nextShared = Shared.files([named('a.jpg')]);
      await send.takeShared();
      // Left and let go of: nothing of it is anywhere any more.
      send.closeShown();
      send.dropHeld();
      await send.takeShared();
      expect(send.shown, isNull);
      expect(send.held, isNull);
    });

    test(
      'a text, with a device ticked, wants the box for texts, once',
      () async {
        final send = await set();
        var told = 0;
        send.addListener(() => told++);
        shell().nextShared = const Shared.text('https://example.com/a');
        await send.takeShared();
        expect(told, greaterThan(0));
        expect(send.held, isNull);
        expect(send.shown, isNull);
        expect(send.sharedText, 'https://example.com/a');
        expect(send.takeSharedText(), 'https://example.com/a');
        expect(send.sharedText, isNull);
        expect(send.takeSharedText(), isNull);
        await pumpEventQueue();
        expect(peer.tried, 0);
      },
    );

    test('a text that the box cannot take now is held', () async {
      final send = await set();
      shell().nextShared = const Shared.text('hello');
      await send.takeShared();
      send.holdSharedText();
      expect(send.sharedText, isNull);
      expect(send.held!.text, 'hello');
    });

    test('with no device ticked the files are held, with their count and '
        'size; once a device is ticked they can be reviewed, and Review '
        'lists them', () async {
      final send = await set(ticked: false);
      final copy = named('c.bin', copy: true);
      shell().nextShared = Shared.files([named('a.jpg'), named('b.pdf'), copy]);
      await send.takeShared();
      expect(send.shown, isNull);
      expect(send.notice, isNull);
      final held = send.held!;
      expect(held.files, hasLength(3));
      expect(held.bytes, 5 + 5 + 5);
      expect(held.text, isNull);
      expect(send.canReviewHeld, isFalse);
      // Nothing happens before a device is ticked.
      await send.reviewHeld();
      expect(send.shown, isNull);
      expect(send.held, isNotNull);

      await send.choose(send.devices.single);
      expect(send.canReviewHeld, isTrue);
      expect(send.shown, isNull);
      await send.reviewHeld();
      expect(send.held, isNull);
      expect(send.shown!.phase, SendPhase.choosing);
      expect(send.shown!.files, hasLength(3));
      expect(copy.file.existsSync(), isTrue);
      expect(peer.tried, 0);
    });

    test('a held text: Review hands it to the box for texts', () async {
      final send = await set(ticked: false);
      shell().nextShared = const Shared.text('hello');
      await send.takeShared();
      expect(send.held!.text, 'hello');
      expect(send.held!.files, isEmpty);
      expect(send.sharedText, isNull);
      await send.choose(send.devices.single);
      expect(send.sharedText, isNull);
      await send.reviewHeld();
      expect(send.held, isNull);
      expect(send.sharedText, 'hello');
    });

    test('Cancel lets go of what is held: the copies made for sending '
        'are deleted, the user\'s own files stay', () async {
      final send = await set(ticked: false);
      final own = named('a.jpg');
      final copy = named('b.pdf', copy: true);
      shell().nextShared = Shared.files([own, copy]);
      await send.takeShared();
      send.dropHeld();
      expect(send.held, isNull);
      expect(copy.file.existsSync(), isFalse);
      expect(own.file.existsSync(), isTrue);
    });

    test('a share while a list is reviewed leaves the list as it is and '
        'is held until the list is closed', () async {
      final send = await set();
      await send.prepare([named('mine.pdf')]);
      final draft = send.shown!.draft;
      shell().nextShared = Shared.files([named('a.jpg')]);
      await send.takeShared();
      expect(send.shown!.draft, same(draft));
      expect(send.shown!.files.single.name, 'mine.pdf');
      expect(fileName(send.held!.files.single.file), 'a.jpg');
      expect(send.canReviewHeld, isFalse);
      send.closeShown();
      expect(send.canReviewHeld, isTrue);
      await send.reviewHeld();
      expect(send.shown!.files.single.name, 'a.jpg');
    });

    test('a text shared while a list is reviewed is held too', () async {
      final send = await set();
      await send.prepare([named('mine.pdf')]);
      shell().nextShared = const Shared.text('hello');
      await send.takeShared();
      expect(send.sharedText, isNull);
      expect(send.held!.text, 'hello');
    });

    test('before this device has its key a share is held, whatever is '
        'ticked', () async {
      final send = await build();
      await send.search();
      await eventually(() => app.settings.targets.isNotEmpty);
      expect(app.hasKey, isFalse);
      shell().nextShared = Shared.files([named('a.jpg')]);
      await send.takeShared();
      expect(send.shown, isNull);
      expect(send.held, isNotNull);
      expect(send.canReviewHeld, isFalse);
    });

    test('a second share takes the place of what is held, and the first '
        'one\'s copies are deleted', () async {
      final send = await set(ticked: false);
      final first = named('a.jpg', copy: true);
      shell().nextShared = Shared.files([first]);
      await send.takeShared();
      final second = named('b.jpg', copy: true);
      shell().nextShared = Shared.files([second]);
      await send.takeShared();
      expect(fileName(send.held!.files.single.file), 'b.jpg');
      expect(first.file.existsSync(), isFalse);
      expect(second.file.existsSync(), isTrue);
    });

    test('while a send is under way a share is held, and can be reviewed '
        'when it is over', () async {
      final send = await set();
      peer.hold = Completer<void>();
      final sending = send.sendFiles([named('x.pdf')]);
      await eventually(() => send.running);
      shell().nextShared = Shared.files([named('a.jpg')]);
      await send.takeShared();
      expect(send.held, isNotNull);
      expect(send.canReviewHeld, isFalse);
      peer.hold!.complete();
      await sending;
      expect(send.canReviewHeld, isTrue);
    });

    test('the copies of what is held are deleted when the app '
        'closes', () async {
      final send = await set(ticked: false);
      final copy = named('a.jpg', copy: true);
      shell().nextShared = Shared.files([copy]);
      await send.takeShared();
      send.dispose();
      expect(copy.file.existsSync(), isFalse);
    });

    test('a shared folder with nothing in it is said', () async {
      final send = await set(ticked: false);
      shell().nextShared = const Shared.emptyFolder();
      await send.takeShared();
      expect(send.held, isNull);
      expect(send.notice, en.folderNothing);
    });

    test('a share of nothing is nothing', () async {
      final send = await set(ticked: false);
      shell().nextShared = const Shared.files([]);
      await send.takeShared();
      expect(send.held, isNull);
    });
  });

  group('a device that cannot be reached is offline at once', () {
    const wait = Duration(minutes: 10);

    PickedFile named(String name) =>
        PickedFile(File('${tmp.path}/$name')..writeAsStringSync(name));

    DeviceChoice row(SendController send, [String id = 'mac1']) =>
        send.recipients.singleWhere((row) => row.device.id == id);

    /// A device with its key that has found Mac, with Mac ticked.
    Future<SendController> ready({
      Future<FoundDevice?> Function(String id, Uri address)? isThere,
      Duration searchFor = const Duration(milliseconds: 50),
      Stream<FoundDevice> Function()? browsing,
    }) async {
      final send = await build(
        waitFor: wait,
        isThere: isThere,
        searchFor: searchFor,
        browsing: browsing,
      );
      await app.startFirstDevice();
      await eventually(() => !send.searching);
      await send.search();
      await eventually(() => send.targets.isNotEmpty);
      return send;
    }

    /// Mac found, ticked and seen at [clock]; then it sleeps: it answers
    /// nothing, and a search does not find it.
    Future<SendController> withMacAsleep({
      Future<FoundDevice?> Function(String id, Uri address)? isThere,
    }) async {
      final send = await ready(isThere: isThere);
      expect(row(send).online, isTrue);
      peer.away.add('mac1');
      onWifi = [];
      return send;
    }

    group('ticking and unticking look again, without a word', () {
      Future<SendController> found({
        Future<FoundDevice?> Function(String id, Uri address)? isThere,
        Duration after = const Duration(milliseconds: 120),
      }) async {
        final send = await build(
          waitFor: wait,
          isThere: isThere,
          touchSearchAfter: after,
        );
        await app.startFirstDevice();
        await eventually(() => !send.searching);
        await send.search();
        await eventually(() => send.targets.isNotEmpty);
        return send;
      }

      Future<void> pause(int ms) =>
          Future<void>.delayed(Duration(milliseconds: ms));

      test('several taps in a row make one search, that long after the '
          'last of them, and it says nothing', () async {
        // On a busy computer a pause between two taps may last many times
        // what it was asked for.
        final send = await found(after: const Duration(milliseconds: 900));
        final before = browses;
        var shown = false;
        send.addListener(() => shown |= send.searching);
        await send.toggle('mac1');
        await pause(60);
        await send.toggle('mac1');
        await pause(60);
        await send.clearAll();
        await pause(60);
        await send.selectAll();
        expect(browses, before, reason: 'the taps have not stopped yet');
        await pause(90);
        expect(browses, before);
        await eventually(() => browses == before + 1);
        await eventually(() => !send.searching);
        await pause(200);
        expect(browses, before + 1);
        expect(shown, isFalse);
      });

      test('a device that is gone is offline after it, still ticked', () async {
        final send = await found();
        expect(row(send).online, isTrue);
        onWifi = [];
        await send.toggle('mac1');
        await send.toggle('mac1');
        await eventually(() => !row(send).online);
        expect(row(send).chosen, isTrue);
      });

      test('a device that is ticked is asked at once whether it is there: '
          'one that does not answer is offline before any search', () async {
        final asked = <String>[];
        final send = await found(
          isThere: (id, address) async {
            asked.add(id);
            return null;
          },
        );
        await send.toggle('mac1');
        expect(asked, isEmpty, reason: 'unticked: nothing to ask');
        // Its Wi-Fi is switched off.
        onWifi = [];
        final before = browses;
        await send.toggle('mac1');
        await pumpEventQueue();
        expect(asked, ['mac1']);
        expect(row(send).online, isFalse);
        expect(row(send).chosen, isTrue);
        expect(browses, lessThanOrEqualTo(before + 1));
      });

      test('nothing looks after the controller is gone', () async {
        final send = await found();
        final before = browses;
        await send.toggle('mac1');
        send.dispose();
        await pause(250);
        expect(browses, before);
      });
    });

    test(
      'a send that cannot connect turns the tile offline as its waiting '
      'begins, and the devices are looked for again without a word; the '
      'device stays ticked, and last seen stays the last real contact',
      () async {
        final send = await withMacAsleep();
        final seen = row(send).lastSeen;
        expect(seen, isNotNull);
        final before = browses;
        var shownSearching = false;
        send.addListener(() => shownSearching |= send.searching);
        clock = clock.add(const Duration(minutes: 5));
        unawaited(send.sendFiles([named('a.pdf')]));
        await eventually(() => send.waiting != null);
        expect(row(send).online, isFalse);
        expect(row(send).chosen, isTrue);
        expect(row(send).lastSeen, seen);
        expect(send.onlineCount, 0);
        expect(browses, before + 1);
        expect(shownSearching, isFalse);
        // It is tried again and again; the network is swept once only.
        final then = peer.tried;
        await eventually(() => peer.tried >= then + 3);
        expect(browses, before + 1);
        send.cancelWaiting();
      },
    );

    test('a text that cannot connect does the same', () async {
      final send = await withMacAsleep();
      unawaited(send.sendText('hello'));
      await eventually(() => send.waiting != null);
      expect(row(send).online, isFalse);
      send.cancelWaiting();
    });

    test('sending again to a device that has fallen asleep since does the '
        'same', () async {
      final send = await ready();
      peer.outcomes.add(UploadOutcome.failed);
      await send.prepare([named('a.pdf')]);
      await send.sendPrepared();
      expect(send.shown!.canResend, isTrue);
      expect(row(send).online, isTrue);
      peer.away.add('mac1');
      onWifi = [];
      unawaited(send.resend());
      await eventually(() => send.waiting != null);
      expect(row(send).online, isFalse);
      send.cancelWaiting();
    });

    test('the send is cancelled: the tile stays offline until a search '
        'finds the device', () async {
      final send = await withMacAsleep();
      final sending = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      send.cancelWaiting();
      await sending;
      expect(row(send).online, isFalse);
      await send.search();
      expect(row(send).online, isFalse);

      onWifi = [device('mac1', 'Mac')];
      await send.search();
      expect(row(send).online, isTrue);
    });

    test('the device answers the send that waits: online again', () async {
      final send = await withMacAsleep();
      final sending = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      expect(row(send).online, isFalse);
      peer.away.clear();
      await sending;
      expect(peer.uploads, [('a.pdf', 'a.pdf')]);
      expect(row(send).online, isTrue);
    });

    test('any contact with it makes it online again: its files arrive '
        'here', () async {
      final send = await withMacAsleep();
      final sending = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      send.cancelWaiting();
      await sending;
      expect(row(send).online, isFalse);
      clock = clock.add(const Duration(minutes: 1));
      app.sawDevice(mac);
      expect(row(send).online, isTrue);
      expect(row(send).lastSeen, clock.toUtc());
    });

    test('a search that was under way when the device did not answer does '
        'not bring it back: one more follows it, in silence', () async {
      StreamController<FoundDevice>? air;
      final send = await ready(
        searchFor: const Duration(minutes: 1),
        browsing: () => air?.stream ?? Stream.fromIterable(onWifi),
      );
      // A search begins, and hears the device just before it sleeps.
      final first = air = StreamController<FoundDevice>();
      send.cameToFront();
      await eventually(() => first.hasListener);
      first.add(device('mac1', 'Mac'));
      peer.away.add('mac1');
      final second = air = StreamController<FoundDevice>();
      final before = browses;
      unawaited(send.sendFiles([named('a.pdf')]));
      await eventually(() => send.waiting != null);
      expect(row(send).online, isFalse);
      expect(browses, before);
      await first.close();
      await eventually(() => second.hasListener);
      expect(row(send).online, isFalse);
      expect(send.searching, isFalse);
      // The one after it began after the device fell silent: it counts.
      second.add(device('mac1', 'Mac'));
      await second.close();
      await eventually(() => row(send).online);
      send.cancelWaiting();
    });

    test('a device that answers "busy" is not offline', () async {
      final send = await ready();
      peer.busy.add('mac1');
      final before = browses;
      unawaited(send.sendFiles([named('a.pdf')]));
      await eventually(() => send.waiting != null);
      expect(row(send).online, isTrue);
      expect(browses, before);
      send.cancelWaiting();
    });

    test('nor one whose user says no', () async {
      final send = await ready();
      peer.declining.add('mac1');
      final before = browses;
      await send.sendFiles([named('a.pdf')]);
      expect(send.lastSent!.$1, 'Declined on Mac.');
      expect(row(send).online, isTrue);
      expect(browses, before);
    });

    test('nor one whose user is being asked', () async {
      final send = await ready();
      peer.asking.add('mac1');
      final before = browses;
      unawaited(send.sendFiles([named('a.pdf')]));
      await eventually(() => underWay(send, 'Mac', SendStage.asking));
      expect(row(send).online, isTrue);
      expect(browses, before);
      send.cancel();
    });

    test('nor one that refuses a file', () async {
      final asked = <String>[];
      final send = await ready(
        isThere: (id, address) async {
          asked.add(id);
          return null;
        },
      );
      peer.outcomes.add(UploadOutcome.failed);
      final before = browses;
      await send.sendFiles([named('a.pdf')]);
      expect(send.lastSentOk, isFalse);
      expect(row(send).online, isTrue);
      expect(browses, before);
      expect(asked, isEmpty);
    });

    group('the connection breaks in the middle of a file', () {
      Future<(SendController, List<(String, Uri)>)> broken(
        FoundDevice? Function() answer,
      ) async {
        final asked = <(String, Uri)>[];
        final send = await ready(
          isThere: (id, address) async {
            asked.add((id, address));
            return answer();
          },
        );
        peer
          ..outcomes.add(UploadOutcome.networkError)
          ..gone = true;
        await send.sendFiles([named('a.pdf')]);
        expect(send.lastSentOk, isFalse);
        return (send, asked);
      }

      test('the device is asked once whether it is there; it answers: it '
          'is not offline', () async {
        final (send, asked) = await broken(() => device('mac1', 'Mac'));
        final before = browses;
        await eventually(() => asked.isNotEmpty);
        await pumpEventQueue();
        expect(asked, [('mac1', Uri.parse('http://192.168.1.23:8765'))]);
        expect(row(send).online, isTrue);
        expect(browses, before);
      });

      test('it does not answer: offline, and the devices are looked for '
          'again', () async {
        late int before;
        final (send, asked) = await broken(() {
          before = browses;
          // It sleeps: the search that follows does not find it either.
          onWifi = [];
          return null;
        });
        await eventually(() => !row(send).online);
        expect(asked, hasLength(1));
        expect(browses, before + 1);
      });
    });
  });

  group('a device that talks to this one is online', () {
    const wait = Duration(minutes: 10);
    const pc = Peer(id: 'pc2', name: 'PC');
    final pcAt = Uri.parse('https://192.168.1.60:8765');

    PickedFile named(String name) =>
        PickedFile(File('${tmp.path}/$name')..writeAsStringSync(name));

    DeviceChoice row(SendController send, [String id = 'pc2']) =>
        send.recipients.singleWhere((row) => row.device.id == id);

    late List<(String, Uri)> asked;
    late Completer<FoundDevice?> answer;
    String? talking;

    setUp(() {
      asked = [];
      answer = Completer<FoundDevice?>();
      talking = null;
    });

    /// A device with its key that has searched and found Mac (ticked);
    /// nothing has found PC.
    Future<SendController> ready({
      Duration searchFor = const Duration(milliseconds: 50),
      Stream<FoundDevice> Function()? browsing,
    }) async {
      final send = await build(
        waitFor: wait,
        searchFor: searchFor,
        browsing: browsing,
        isThere: (id, address) {
          asked.add((id, address));
          return answer.future;
        },
        receivingFrom: () => talking,
      );
      await app.startFirstDevice();
      await eventually(() => !send.searching);
      await send.search();
      await eventually(() => send.targets.isNotEmpty);
      return send;
    }

    test('something arrives from a device no search has found: its tile '
        'is online at once, where it spoke from is kept, and it is asked '
        'once who it is', () async {
      final send = await ready();
      expect(send.recipients.where((row) => row.device.id == 'pc2'), isEmpty);
      final before = browses;
      send.heardFrom(pc, pcAt);
      expect(row(send).online, isTrue);
      expect(row(send).device.name, 'PC');
      expect(send.devices.singleWhere((d) => d.peer.id == 'pc2').address, pcAt);
      expect(asked, [('pc2', pcAt)]);
      // Each file of it says so again: nothing more is asked or told.
      var told = 0;
      send.addListener(() => told++);
      send.heardFrom(pc, pcAt);
      send.heardFrom(pc, pcAt);
      expect(asked, hasLength(1));
      expect(told, 0);
      expect(browses, before);
      // What it answers is what it is: its name, its picture.
      answer.complete(
        FoundDevice(
          peer: const Peer(id: 'pc2', name: 'Office PC'),
          address: pcAt,
          type: DeviceType.pc,
          folders: true,
        ),
      );
      await eventually(() => row(send).device.name == 'Office PC');
      expect(row(send).type, DeviceType.pc);
      expect(row(send).online, isTrue);
    });

    test('it does not answer the question: it stays online all the same, '
        'and nothing is looked for', () async {
      final send = await ready();
      final before = browses;
      send.heardFrom(pc, pcAt);
      answer.complete(null);
      await pumpEventQueue();
      expect(row(send).online, isTrue);
      expect(browses, before);
    });

    test('a device that was taken for unreachable speaks: online, at the '
        'address it spoke from, which is saved with its tick', () async {
      final send = await ready();
      peer.away.add('mac1');
      onWifi = [];
      final sending = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      send.cancelWaiting();
      await sending;
      expect(row(send, 'mac1').online, isFalse);
      final at = Uri.parse('https://192.168.1.99:8765');
      send.heardFrom(mac, at);
      expect(row(send, 'mac1').online, isTrue);
      expect(send.devices.single.address, at);
      await eventually(() => send.targets.single.address == at);
      expect(asked, [('mac1', at)]);
    });

    test('a device that said it knows auto-sync and then speaks from a new '
        'address still knows it', () async {
      onWifi = [
        FoundDevice(
          peer: mac,
          address: Uri.parse('http://192.168.1.23:8765'),
          syncs: true,
        ),
      ];
      final send = await ready();
      expect(send.devices.single.syncs, isTrue);
      send.heardFrom(mac, Uri.parse('https://192.168.1.99:8765'));
      expect(send.devices.single.syncs, isTrue);
    });

    test('a device that said it knows auto-sync, was taken for '
        'unreachable and answers a send from a new address still knows '
        'it', () async {
      onWifi = [
        FoundDevice(
          peer: mac,
          address: Uri.parse('http://192.168.1.23:8765'),
          syncs: true,
        ),
      ];
      final send = await ready();
      peer.away.add('mac1');
      onWifi = [];
      final sending = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      send.cancelWaiting();
      await sending;
      expect(row(send, 'mac1').online, isFalse);
      // It is back, somewhere else; nothing announces it.
      final at = Uri.parse('https://192.168.1.99:8765');
      peer.away.clear();
      peer.only = at;
      finding['mac1'] = Completer<Uri?>()..complete(at);
      await send.sendFiles([named('b.pdf')]);
      expect(send.devices.single.address, at);
      expect(send.devices.single.syncs, isTrue);
    });

    test('a send to a device that spoke from a new address goes there, '
        'though no search finds it', () async {
      final send = await ready();
      final at = Uri.parse('https://192.168.1.99:8765');
      // It has moved, and nothing announces it.
      onWifi = [];
      peer.only = at;
      await send.search();
      expect(row(send, 'mac1').online, isFalse);
      send.heardFrom(mac, at);
      await eventually(() => send.targets.single.address == at);
      await send.sendFiles([named('a.pdf')]);
      expect(peer.uploads, [('a.pdf', 'a.pdf')]);
      expect(send.waiting, isNull);
    });

    test('a search that began before it spoke and ends without it does '
        'not turn it offline; nor does a later one while its files '
        'arrive; after that, a search that misses it does', () async {
      StreamController<FoundDevice>? air;
      final send = await ready(
        searchFor: const Duration(minutes: 1),
        browsing: () => air?.stream ?? Stream.fromIterable(onWifi),
      );
      final first = air = StreamController<FoundDevice>();
      send.cameToFront();
      await eventually(() => first.hasListener);
      first.add(device('mac1', 'Mac'));
      talking = 'pc2';
      send.heardFrom(pc, pcAt);
      expect(row(send).online, isTrue);
      await first.close();
      await eventually(() => !send.searching);
      await pumpEventQueue();
      expect(row(send).online, isTrue);
      expect(row(send, 'mac1').online, isTrue);
      // Its files still arrive: the next search does not find it either.
      air = null;
      await send.search();
      expect(row(send).online, isTrue);
      // They have arrived. From now on a search decides.
      talking = null;
      await send.search();
      expect(row(send).online, isFalse);
    });

    test('where it spoke from is not known: one that was taken for '
        'unreachable is online again where it was', () async {
      final send = await ready();
      peer.away.add('mac1');
      onWifi = [];
      final sending = send.sendFiles([named('a.pdf')]);
      await eventually(() => send.waiting != null);
      send.cancelWaiting();
      await sending;
      expect(row(send, 'mac1').online, isFalse);
      send.heardFrom(mac, null);
      expect(row(send, 'mac1').online, isTrue);
      expect(asked, isEmpty);
    });

    test('not this device itself, and nothing without a key', () async {
      final send = await build(ticks: false, receivingFrom: () => null);
      send.heardFrom(pc, pcAt);
      expect(send.devices, isEmpty);
      await app.startFirstDevice();
      await eventually(() => !send.searching);
      send.heardFrom(Peer(id: app.settings.id, name: 'Me'), pcAt);
      expect(send.devices.where((d) => d.peer.id == app.settings.id), isEmpty);
    });

    test('the app tells it of each device that speaks', () async {
      final send = await ready();
      app.onHeard!(pc, pcAt);
      expect(row(send).online, isTrue);
    });
  });

  group('the ticked devices are asked as the user chooses what to send', () {
    const wait = Duration(minutes: 10);

    PickedFile named(String name) =>
        PickedFile(File('${tmp.path}/$name')..writeAsStringSync(name));

    DeviceChoice row(SendController send, String id) =>
        send.recipients.singleWhere((row) => row.device.id == id);

    /// Who was asked, at which address, and the answer each waits for.
    late List<(String, Uri)> asked;
    late Map<String, Completer<FoundDevice?>> answers;

    setUp(() {
      asked = [];
      answers = {};
    });

    Future<FoundDevice?> ask(String id, Uri address) {
      asked.add((id, address));
      return (answers[id] = Completer<FoundDevice?>()).future;
    }

    List<String> ids() => [for (final (id, _) in asked) id];

    /// A device with its key that has found Mac, PC and iPad (and, with
    /// [old], a phone with version 1), with those of [ticked] ticked.
    Future<SendController> ready({
      List<String> ticked = const ['mac1', 'pc2'],
      bool old = false,
      bool asks = true,
    }) async {
      onWifi = [
        device('mac1', 'Mac'),
        device('pc2', 'PC', '192.168.1.60'),
        device('pad3', 'iPad', '192.168.1.70'),
        if (old)
          FoundDevice(
            peer: const Peer(id: 'old4', name: 'Pixel 4'),
            address: Uri.parse('http://192.168.1.80:8765'),
            outdated: true,
          ),
      ];
      final send = await build(
        ticks: false,
        waitFor: wait,
        isThere: asks ? ask : null,
      );
      await app.startFirstDevice();
      await eventually(() => !send.searching);
      await send.search();
      // Ticked as from before: a tick made now would itself ask.
      await app.setTargets([
        for (final id in ticked)
          send.recipients.singleWhere((row) => row.device.id == id).device,
      ]);
      return send;
    }

    test('each ticked device that is online is asked once, all at the same '
        'time, and nothing waits for the answers; one that is not ticked is '
        'not asked', () async {
      final send = await ready();
      final before = browses;
      // Nothing to wait for: it hands back nothing.
      send.checkChosen();
      expect(ids(), unorderedEquals(['mac1', 'pc2']));
      expect(
        asked.firstWhere((a) => a.$1 == 'pc2').$2,
        Uri.parse('http://192.168.1.60:8765'),
      );
      // The picker is open, or the page: the list can be made meanwhile.
      await send.prepare([named('a.pdf')]);
      expect(send.shown!.phase, SendPhase.choosing);
      expect(row(send, 'mac1').online, isTrue);
      // Pressed again while they are asked: not asked twice.
      send.checkChosen();
      expect(asked, hasLength(2));
      expect(browses, before);
    });

    test('one that does not answer is offline at once, stays ticked, and '
        'the devices are looked for again without a word', () async {
      final send = await ready();
      final before = browses;
      var shownSearching = false;
      send.addListener(() => shownSearching |= send.searching);
      send.checkChosen();
      // It sleeps: the search that follows does not find it either.
      onWifi = [onWifi[1], onWifi[2]];
      answers['mac1']!.complete(null);
      await eventually(() => !row(send, 'mac1').online);
      expect(row(send, 'mac1').chosen, isTrue);
      expect(row(send, 'pc2').online, isTrue);
      expect(browses, before + 1);
      expect(shownSearching, isFalse);
      // Asked again the next time, once the first asking is over: but it
      // is offline now, and only the other one is asked.
      answers['pc2']!.complete(onWifi[0]);
      await pumpEventQueue();
      asked.clear();
      send.checkChosen();
      expect(ids(), ['pc2']);
    });

    test('one that answers is seen now, under the name and with the '
        'picture it has now', () async {
      final send = await ready();
      expect(row(send, 'pc2').type, DeviceType.unknown);
      final seen = row(send, 'pc2').lastSeen;
      clock = clock.add(const Duration(minutes: 3));
      send.checkChosen();
      answers['mac1']!.complete(device('mac1', 'Mac'));
      answers['pc2']!.complete(
        FoundDevice(
          peer: const Peer(id: 'pc2', name: 'Office PC'),
          address: Uri.parse('http://192.168.1.60:8765'),
          type: DeviceType.pc,
        ),
      );
      await eventually(() => row(send, 'pc2').device.name == 'Office PC');
      expect(row(send, 'pc2').online, isTrue);
      expect(row(send, 'pc2').type, DeviceType.pc);
      expect(row(send, 'pc2').lastSeen, isNot(seen));
      expect(row(send, 'pc2').lastSeen, clock.toUtc());
      expect(row(send, 'mac1').lastSeen, clock.toUtc());
    });

    test('a ticked device that is listed as offline is not asked, nor one '
        'with version 1', () async {
      final send = await ready(ticked: ['mac1', 'pc2'], old: true);
      onWifi = [onWifi[0], onWifi[3]];
      await send.search();
      expect(row(send, 'pc2').online, isFalse);
      send.checkChosen();
      expect(ids(), ['mac1']);
    });

    test('a device something is being sent to, or that is waited for, is '
        'not asked: the send says how it is', () async {
      final send = await ready();
      peer
        ..hold = Completer<void>()
        ..busy.add('pc2');
      unawaited(send.sendFiles([named('a.pdf')]));
      await eventually(() => send.running && send.waiting != null);
      send.checkChosen();
      expect(asked, isEmpty);
      peer.hold!.complete();
      send.cancelWaiting();
    });

    test('an answer that comes after a send to the device began does not '
        'make it offline', () async {
      final send = await ready(ticked: ['mac1']);
      send.checkChosen();
      peer.hold = Completer<void>();
      unawaited(send.sendFiles([named('a.pdf')]));
      await eventually(() => send.running);
      answers['mac1']!.complete(null);
      await pumpEventQueue();
      expect(row(send, 'mac1').online, isTrue);
      peer.hold!.complete();
    });

    test('files that another app hands over ask them too, and so does a '
        'text', () async {
      final send = await ready(ticked: ['mac1']);
      await send.share(Shared.files([named('a.jpg')]));
      expect(ids(), ['mac1']);
      expect(send.shown!.phase, SendPhase.choosing);
      answers['mac1']!.complete(device('mac1', 'Mac'));
      await pumpEventQueue();
      send.closeShown();
      asked.clear();
      await send.share(const Shared.text('hello'));
      expect(ids(), ['mac1']);
    });

    test('Review of what is held asks them', () async {
      final send = await ready(ticked: []);
      await send.share(Shared.files([named('a.jpg')]));
      expect(send.held, isNotNull);
      expect(asked, isEmpty);
      await send.toggle('mac1');
      await send.reviewHeld();
      expect(ids(), ['mac1']);
      expect(send.shown!.phase, SendPhase.choosing);
    });

    test('where nothing can ask, nothing happens', () async {
      final send = await ready(asks: false);
      send.checkChosen();
      await pumpEventQueue();
      expect(row(send, 'mac1').online, isTrue);
    });
  });

  group('the order the user gives the devices', () {
    const wait = Duration(minutes: 10);

    List<String> ids(SendController send) => [
      for (final row in send.recipients) row.device.id,
    ];
    List<String> names(SendController send) => [
      for (final row in send.recipients) row.device.name,
    ];
    List<String> ticked(SendController send) => [
      for (final row in send.recipients)
        if (row.chosen) row.device.id,
    ];
    List<String> targetIds() => [for (final t in app.settings.targets) t.id];

    /// The six devices of the design's example; a search lists them by
    /// name: Desk, iPad, MacBook Pro, Studio, Tablet, Windows laptop.
    List<FoundDevice> six() => [
      device('mac1', 'MacBook Pro'),
      device('pad2', 'iPad', '192.168.1.30'),
      device('stu3', 'Studio', '192.168.1.31'),
      device('tab4', 'Tablet', '192.168.1.32'),
      device('win5', 'Windows laptop', '192.168.1.33'),
      device('dsk6', 'Desk', '192.168.1.34'),
    ];

    /// A device with its key, whose first search is over.
    Future<SendController> withKey({
      KnownDevices? known,
      Duration waitFor = Duration.zero,
    }) async {
      final send = await build(ticks: false, known: known, waitFor: waitFor);
      await app.startFirstDevice();
      await eventually(() => !send.searching);
      await send.search();
      return send;
    }

    test('before the first move the list is as it was: online first, and '
        'no order is saved', () async {
      onWifi = six();
      final send = await withKey();
      expect(send.hasDeviceOrder, isFalse);
      expect(send.orderNotice, isNull);
      expect(ids(send), ['dsk6', 'pad2', 'mac1', 'stu3', 'tab4', 'win5']);
      onWifi = six().where((d) => d.peer.id != 'dsk6').toList();
      await send.search();
      expect(ids(send), ['pad2', 'mac1', 'stu3', 'tab4', 'win5', 'dsk6']);
      expect(app.deviceOrder, isNull);
    });

    test('a move exchanges exactly two devices and is saved; the ticks '
        'and the devices to send to stay as they were', () async {
      onWifi = six();
      final send = await withKey();
      await send.toggle('mac1');
      await send.toggle('pad2');
      final before = targetIds();
      var told = 0;
      send.addListener(() => told++);
      expect(send.swapDevices('pad2', 'stu3'), isTrue);
      expect(told, greaterThan(0));
      expect(ids(send), ['dsk6', 'stu3', 'mac1', 'pad2', 'tab4', 'win5']);
      expect(app.deviceOrder, ids(send));
      expect(send.hasDeviceOrder, isTrue);
      expect(ticked(send), ['mac1', 'pad2']);
      expect(targetIds(), before);
      expect((await store.load()).targets.map((t) => t.id), before);
      final notice = send.orderNotice!;
      expect(notice.saved, isTrue);
      expect({notice.a, notice.b}, {'pad2', 'stu3'});
    });

    test('in the user\'s own order too, a device that is not there '
        'stands after those that are, in that order; one that was just '
        'moved stays where it was put until Home opens again', () async {
      onWifi = six();
      final send = await withKey();
      expect(send.swapDevices('dsk6', 'win5'), isTrue);
      const order = ['win5', 'pad2', 'mac1', 'stu3', 'tab4', 'dsk6'];
      expect(ids(send), order);
      // Gone, right after the move: nothing jumps from where it was put.
      onWifi = six().where((d) => d.peer.id != 'win5').toList();
      await send.search();
      expect(ids(send), order);
      expect(send.recipients.first.online, isFalse);
      // Home opens again: it stands after those that are there.
      var told = 0;
      send.addListener(() => told++);
      send.homeOpened();
      expect(told, greaterThan(0));
      expect(ids(send), ['pad2', 'mac1', 'stu3', 'tab4', 'dsk6', 'win5']);
      expect(send.recipients.last.online, isFalse);
      // A second one goes: after the others, the two in the user's order.
      onWifi = six()
          .where((d) => d.peer.id != 'win5' && d.peer.id != 'mac1')
          .toList();
      await send.search();
      expect(ids(send), ['pad2', 'stu3', 'tab4', 'dsk6', 'win5', 'mac1']);
      // Back again: each in its own place.
      onWifi = six();
      await send.search();
      expect(ids(send), order);
      expect(send.recipients.first.online, isTrue);
      // Nothing of it was saved: the order is the user's.
      expect(app.deviceOrder, order);
    });

    test('a ticked device that is not there still stands first, before '
        'those that are there, in the user\'s own order too', () async {
      onWifi = six();
      final send = await withKey();
      expect(send.swapDevices('dsk6', 'win5'), isTrue);
      await send.toggle('tab4');
      onWifi = six()
          .where((d) => d.peer.id != 'tab4' && d.peer.id != 'pad2')
          .toList();
      await send.search();
      send.homeOpened();
      expect(ids(send), ['tab4', 'win5', 'mac1', 'stu3', 'dsk6', 'pad2']);
    });

    test('when Home opens the ticked devices stand first, offline ones '
        'too, each part in its order; a tick or untick after that moves '
        'nobody', () async {
      onWifi = six();
      final send = await withKey();
      const was = ['dsk6', 'pad2', 'mac1', 'stu3', 'tab4', 'win5'];
      expect(ids(send), was);
      await send.toggle('win5');
      await send.toggle('tab4');
      // Ticking moves nobody.
      expect(ids(send), was);
      onWifi = six().where((d) => d.peer.id != 'win5').toList();
      await send.search();
      var told = 0;
      send.addListener(() => told++);
      send.homeOpened();
      expect(told, greaterThan(0));
      expect(ids(send), ['tab4', 'win5', 'dsk6', 'pad2', 'mac1', 'stu3']);
      expect(send.recipients[1].online, isFalse);
      await send.toggle('mac1');
      await send.toggle('tab4');
      expect(ids(send), ['tab4', 'win5', 'dsk6', 'pad2', 'mac1', 'stu3']);
      send.homeOpened();
      expect(ids(send), ['mac1', 'win5', 'dsk6', 'pad2', 'stu3', 'tab4']);
      // Nothing of it is saved.
      expect(app.deviceOrder, isNull);
    });

    test('in the user\'s own order too, the ticked stand first when Home '
        'opens; a move is saved as the list was seen, and the moved device '
        'stays where it was put', () async {
      onWifi = six();
      final send = await withKey();
      expect(send.swapDevices('dsk6', 'win5'), isTrue);
      expect(ids(send), ['win5', 'pad2', 'mac1', 'stu3', 'tab4', 'dsk6']);
      await send.toggle('stu3');
      send.homeOpened();
      expect(ids(send), ['stu3', 'win5', 'pad2', 'mac1', 'tab4', 'dsk6']);
      expect(send.swapDevices('stu3', 'dsk6'), isTrue);
      const seen = ['dsk6', 'win5', 'pad2', 'mac1', 'tab4', 'stu3'];
      expect(ids(send), seen);
      expect(app.deviceOrder, seen);
      // Until Home opens again.
      send.homeOpened();
      expect(ids(send), ['stu3', 'dsk6', 'win5', 'pad2', 'mac1', 'tab4']);
    });

    test('two devices of one name are told apart by their ids', () async {
      onWifi = [
        device('aaaa1111', 'Pixel 8'),
        device('bbbb2222', 'Pixel 8', '192.168.1.30'),
        device('mac1', 'MacBook Pro', '192.168.1.31'),
      ];
      final send = await withKey();
      final was = ids(send);
      final first = was.indexOf('aaaa1111');
      final second = was.indexOf('bbbb2222');
      expect(send.swapDevices('aaaa1111', 'bbbb2222'), isTrue);
      expect(ids(send).indexOf('aaaa1111'), second);
      expect(ids(send).indexOf('bbbb2222'), first);
      expect(ids(send).indexOf('mac1'), was.indexOf('mac1'));
      expect(names(send).where((n) => n == 'Pixel 8'), hasLength(2));
    });

    test('the order is there after the app is started again, before any '
        'search has found a device', () async {
      final db = memoryStore();
      onWifi = six();
      var send = await withKey(known: KnownDevices(store: db));
      expect(send.swapDevices('pad2', 'stu3'), isTrue);
      final order = ids(send);
      onWifi = [];
      send = await build(ticks: false, known: KnownDevices(store: db));
      expect(send.hasDeviceOrder, isTrue);
      expect(ids(send), order);
      await send.search();
      expect(ids(send), order);
      // Found again, in whatever order: the same.
      onWifi = six().reversed.toList();
      await send.search();
      expect(ids(send), order);
    });

    test('a new device joins at the end and is written down after the '
        'others; one found again keeps its place', () async {
      onWifi = six().take(3).toList();
      final send = await withKey();
      expect(ids(send), ['pad2', 'mac1', 'stu3']);
      expect(send.swapDevices('pad2', 'stu3'), isTrue);
      onWifi = [...six().take(3), device('aaa0', 'Aardvark', '192.168.1.40')];
      await send.search();
      expect(ids(send), ['stu3', 'mac1', 'pad2', 'aaa0']);
      expect(app.deviceOrder, ['stu3', 'mac1', 'pad2', 'aaa0']);
      // Gone and back: the same place.
      onWifi = six().skip(1).take(2).toList();
      await send.search();
      onWifi = six().take(3).toList();
      await send.search();
      expect(ids(send), ['stu3', 'mac1', 'pad2', 'aaa0']);
    });

    test('a device of version 1, which is never written down, stands '
        'after the others while it is found', () async {
      onWifi = six().take(2).toList();
      final send = await withKey();
      expect(send.swapDevices('pad2', 'mac1'), isTrue);
      onWifi = [
        FoundDevice(
          peer: const Peer(id: 'old4', name: 'Aged phone'),
          address: Uri.parse('http://192.168.1.80:8765'),
          outdated: true,
        ),
        ...six().take(2),
      ];
      await send.search();
      expect(ids(send), ['mac1', 'pad2', 'old4']);
      expect(app.deviceOrder, ['mac1', 'pad2']);
    });

    test('a forgotten device leaves the order; back under a new id it '
        'joins at the end', () async {
      onWifi = [
        device('mac1', 'MacBook Pro'),
        device('p1', 'Pixel 8', '192.168.1.30'),
        device('stu3', 'Studio', '192.168.1.31'),
      ];
      final send = await withKey();
      await send.toggle('p1');
      expect(ids(send), ['mac1', 'p1', 'stu3']);
      expect(send.swapDevices('mac1', 'p1'), isTrue);
      expect(ids(send), ['p1', 'mac1', 'stu3']);
      // The phone's app was installed afresh: the same name, a new id.
      onWifi = [
        device('mac1', 'MacBook Pro'),
        device('p9', 'Pixel 8', '192.168.1.30'),
        device('stu3', 'Studio', '192.168.1.31'),
      ];
      await send.search();
      expect(ids(send), ['mac1', 'stu3', 'p9']);
      expect(app.deviceOrder, ['mac1', 'stu3', 'p9']);
      expect(targetIds(), ['p9']);
    });

    for (final (how, change) in [
      ('Reset encryption', (AppController app) => app.startOver()),
      ('joining', (AppController app) => app.takeKey(CircleKey.random())),
    ]) {
      test('$how: the order of the old group goes with it, and a move '
          'that began there is refused', () async {
        onWifi = six();
        final send = await withKey();
        expect(send.swapDevices('pad2', 'stu3'), isTrue);
        send.beginReorder();
        final old = send.orderGroup;
        await change(app);
        await eventually(() => !send.searching);
        expect(send.orderGroup, isNot(old));
        expect(app.deviceOrder, isNull);
        expect(send.hasDeviceOrder, isFalse);
        expect(send.orderNotice, isNull);
        expect(send.reordering, isFalse);
        expect(send.swapDevices('pad2', 'stu3', group: old), isFalse);
        expect(app.deviceOrder, isNull);
        expect(send.orderNotice, isNull);
      });
    }

    test('a move that names a device that is not listed, or the same '
        'device twice, does nothing and writes nothing', () async {
      onWifi = six();
      final send = await withKey();
      expect(send.swapDevices('pad2', 'gone9'), isFalse);
      expect(send.swapDevices('gone9', 'pad2'), isFalse);
      expect(send.swapDevices('pad2', 'pad2'), isFalse);
      expect(app.deviceOrder, isNull);
      expect(send.orderNotice, isNull);
      expect(ids(send), ['dsk6', 'pad2', 'mac1', 'stu3', 'tab4', 'win5']);
    });

    test('a device without its key has nothing to order', () async {
      final send = await build(ticks: false);
      await send.search();
      expect(send.swapDevices('mac1', 'mac1'), isFalse);
      send.beginReorder();
      expect(send.reordering, isFalse);
    });

    test('the move is made in the order the user saw, when the list has '
        'changed under the finger', () async {
      onWifi = six();
      final send = await withKey();
      final shown = ids(send);
      // While the tile is held, one device goes offline: before the
      // first move that would put it last.
      onWifi = six().where((d) => d.peer.id != 'dsk6').toList();
      await send.search();
      expect(ids(send).last, 'dsk6');
      expect(send.swapDevices('pad2', 'stu3', shown: shown), isTrue);
      expect(ids(send), ['dsk6', 'stu3', 'mac1', 'pad2', 'tab4', 'win5']);
    });

    test('Undo puts the two back; a device found meanwhile stays last '
        '(the worked example)', () async {
      onWifi = six();
      final send = await withKey();
      // As the example has them.
      expect(send.swapDevices('dsk6', 'mac1'), isTrue);
      expect(send.swapDevices('dsk6', 'win5'), isTrue);
      expect(send.swapDevices('win5', 'stu3'), isTrue);
      expect(send.swapDevices('win5', 'tab4'), isTrue);
      expect(names(send), [
        'MacBook Pro',
        'iPad',
        'Studio',
        'Tablet',
        'Windows laptop',
        'Desk',
      ]);
      await send.toggle('mac1');
      await send.toggle('pad2');
      expect(send.swapDevices('pad2', 'stu3'), isTrue);
      expect(names(send).sublist(0, 3), ['MacBook Pro', 'Studio', 'iPad']);
      expect(ticked(send), ['mac1', 'pad2']);
      onWifi = [...six(), device('new7', 'Aardvark', '192.168.1.40')];
      await send.search();
      expect(names(send).last, 'Aardvark');
      expect(send.undoOrder(), isTrue);
      expect(names(send), [
        'MacBook Pro',
        'iPad',
        'Studio',
        'Tablet',
        'Windows laptop',
        'Desk',
        'Aardvark',
      ]);
      expect(app.deviceOrder, ids(send));
      expect(send.orderNotice, isNull);
      expect(ticked(send), ['mac1', 'pad2']);
      // Nothing more to undo.
      expect(send.undoOrder(), isFalse);
    });

    test('a later move takes the place of the one that could be undone, '
        'and a notice that was let go of undoes nothing', () async {
      onWifi = six();
      final send = await withKey();
      expect(send.swapDevices('pad2', 'stu3'), isTrue);
      final first = send.orderNotice;
      expect(send.swapDevices('tab4', 'win5'), isTrue);
      // The first line's time ran out late: the second one stays.
      send.orderNoticeExpired(first!);
      expect(send.orderNotice, isNotNull);
      expect(send.undoOrder(), isTrue);
      expect(ids(send), ['dsk6', 'stu3', 'mac1', 'pad2', 'tab4', 'win5']);
      expect(send.swapDevices('tab4', 'win5'), isTrue);
      send.dismissOrderNotice();
      expect(send.orderNotice, isNull);
      expect(send.undoOrder(), isFalse);
      expect(ids(send), ['dsk6', 'stu3', 'mac1', 'pad2', 'win5', 'tab4']);
    });

    test('Undo of a device that was forgotten meanwhile does nothing and '
        'does not bring it back', () async {
      onWifi = six().take(3).toList();
      final send = await withKey();
      expect(send.swapDevices('pad2', 'stu3'), isTrue);
      app.forgetDevice('pad2');
      onWifi = [six()[0], six()[2]];
      await send.search();
      expect(ids(send), ['stu3', 'mac1']);
      expect(send.undoOrder(), isFalse);
      expect(send.orderNotice, isNull);
      expect(ids(send), ['stu3', 'mac1']);
      expect(app.deviceOrder, ['stu3', 'mac1']);
    });

    test('an order that cannot be written: the devices stay where they '
        'were and the ticks too; Retry makes the move', () async {
      final db = memoryStore();
      onWifi = six();
      final send = await withKey(known: KnownDevices(store: db));
      await send.toggle('pad2');
      final before = ids(send);
      db.failNextWrite();
      expect(send.swapDevices('pad2', 'stu3'), isFalse);
      expect(ids(send), before);
      expect(send.hasDeviceOrder, isFalse);
      expect(ticked(send), ['pad2']);
      final notice = send.orderNotice!;
      expect(notice.saved, isFalse);
      // The line stays until it is answered.
      send.orderNoticeExpired(notice);
      expect(send.orderNotice, same(notice));
      expect(send.retryOrder(), isTrue);
      expect(ids(send), ['dsk6', 'stu3', 'mac1', 'pad2', 'tab4', 'win5']);
      expect(send.orderNotice!.saved, isTrue);
      expect(db.order(app.tag!), ids(send));
    });

    test('Dismiss after a failure keeps the order that was saved '
        'before', () async {
      final db = memoryStore();
      onWifi = six();
      final send = await withKey(known: KnownDevices(store: db));
      expect(send.swapDevices('pad2', 'stu3'), isTrue);
      final saved = ids(send);
      db.failNextWrite();
      expect(send.swapDevices('tab4', 'win5'), isFalse);
      send.dismissOrderNotice();
      expect(send.orderNotice, isNull);
      expect(ids(send), saved);
      expect(db.order(app.tag!), saved);
      expect(send.retryOrder(), isFalse);
    });

    test('Retry after one of the two was forgotten does nothing', () async {
      final db = memoryStore();
      onWifi = six().take(3).toList();
      final send = await withKey(known: KnownDevices(store: db));
      db.failNextWrite();
      expect(send.swapDevices('pad2', 'stu3'), isFalse);
      app.forgetDevice('stu3');
      onWifi = six().take(2).toList();
      await send.search();
      expect(send.retryOrder(), isFalse);
      expect(send.orderNotice, isNull);
      expect(app.deviceOrder, isNull);
    });

    test('an Undo that cannot be written keeps the saved order, and '
        'Retry makes the way back', () async {
      final db = memoryStore();
      onWifi = six();
      final send = await withKey(known: KnownDevices(store: db));
      final first = ids(send);
      expect(send.swapDevices('pad2', 'stu3'), isTrue);
      final moved = ids(send);
      db.failNextWrite();
      expect(send.undoOrder(), isFalse);
      expect(ids(send), moved);
      expect(send.orderNotice!.saved, isFalse);
      expect(send.retryOrder(), isTrue);
      expect(ids(send), first);
      expect(send.orderNotice, isNull);
    });

    test('a transfer that is under way goes on to the devices it was '
        'made for, whatever is moved meanwhile', () async {
      onWifi = six().take(3).toList();
      final send = await withKey(waitFor: wait);
      await send.toggle('mac1');
      await send.toggle('pad2');
      peer.hold = Completer<void>();
      final file = File('${tmp.path}/a.pdf')..writeAsStringSync('A');
      final sending = send.sendFiles([PickedFile(file)]);
      await eventually(() => peer.signal != null);
      expect(send.running, isTrue);
      final rows = [for (final row in send.active!.devices) row.name];
      final progress = send.progress;
      expect(send.swapDevices('mac1', 'stu3'), isTrue);
      expect(send.running, isTrue);
      expect([for (final row in send.active!.devices) row.name], rows);
      expect(send.progress, same(progress));
      expect(targetIds(), ['pad2', 'mac1']);
      peer.hold!.complete();
      await sending;
      expect({for (final (to, _) in peer.sentTo) to}, {'mac1', 'pad2'});
      expect(ids(send), ['pad2', 'stu3', 'mac1']);
    });

    test('a draft that is being reviewed keeps its devices', () async {
      onWifi = six().take(3).toList();
      final send = await withKey();
      await send.toggle('mac1');
      await send.toggle('pad2');
      final file = File('${tmp.path}/a.pdf')..writeAsStringSync('A');
      await send.share(Shared.files([PickedFile(file)]));
      final shown = send.shown!;
      expect(shown.phase, SendPhase.choosing);
      expect(send.swapDevices('mac1', 'stu3'), isTrue);
      expect(send.shown!.phase, SendPhase.choosing);
      expect(send.shown!.targets, shown.targets);
      expect(send.shown!.targets, hasLength(2));
      expect(targetIds(), ['pad2', 'mac1']);
    });

    test('choosing two devices by tapping is a state of its own: it '
        'starts with two devices or more, and ends when asked', () async {
      onWifi = six().take(1).toList();
      final send = await withKey();
      send.beginReorder();
      expect(send.reordering, isFalse);
      onWifi = six().take(2).toList();
      await send.search();
      var told = 0;
      send.addListener(() => told++);
      send.beginReorder();
      expect(send.reordering, isTrue);
      expect(told, 1);
      send.endReorder();
      expect(send.reordering, isFalse);
      expect(told, 2);
    });
  });
}
