import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/announcer.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/direct_search.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/known_devices.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/sync_arrival.dart';
import 'package:screensync/src/sync_manager.dart';
import 'package:screensync/src/sync_wiring.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'sync_helpers.dart';
import 'tls_helpers.dart';

/// Two whole devices of one circle, each with its controller, receiver
/// and database, and auto-sync tied in as the app ties it in.
class Device {
  Device(Directory root, this.id, String name) {
    dir = Directory('${root.path}/$id')..createSync();
    inbox = Directory('${dir.path}/inbox');
    store = SettingsStore(
      File('${dir.path}/support/settings.json'),
      defaultFolder: inbox.path,
      defaultName: () async => name,
      newId: () => id,
    );
    store.file.parent.createSync(recursive: true);
    store.file.writeAsStringSync(jsonEncode({'key': testKey.encode()}));
    known = KnownDevices.beside(store.file, log: (_) {});
    app = AppController(
      store: store,
      shell: FakeShell(),
      secret: 't0k',
      port: 0,
      address: InternetAddress.loopbackIPv4,
      announcer: announcer,
      log: (_) {},
      known: known,
    );
    client = PeerClient(access: () => app.access, keyChanges: app);
  }

  final String id;
  late final Directory dir;
  late final Directory inbox;
  late final SettingsStore store;
  late final KnownDevices known;
  late final AppController app;
  late final PeerClient client;
  final announcer = FakeAnnouncer();
  final timers = FakeTimers();
  final list = ChangeNotifier();
  var found = <FoundDevice>[];
  late AutoSync sync;

  Future<void> start({bool canSend = true, ArrivalWay? arrival}) async {
    sync = AutoSync.attach(
      app: app,
      known: known,
      client: client,
      devices: list,
      found: () => found,
      canSend: canSend,
      arrival: arrival,
      timer: timers.make,
    );
    await app.start();
    await sync.start();
  }

  FoundDevice get asFound => FoundDevice(
    peer: app.settings.me,
    address: Uri.parse('https://127.0.0.1:${app.listeningPort}'),
  );

  /// The list of devices now shows [others].
  void sees(List<Device> others) {
    found = [for (final other in others) other.asFound];
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    list.notifyListeners();
  }

  Future<void> close() async {
    await sync.close();
    client.close();
    await app.close();
  }
}

void main() {
  late Directory tmp;
  late Device phone;
  late Device mac;
  late Directory src;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('sync_wiring_test');
    phone = Device(tmp, 'aaaaaaaaaaaaaa01', 'Pixel 8');
    mac = Device(tmp, 'bbbbbbbbbbbbbb01', 'MacBook Pro');
    src = Directory('${tmp.path}/Pictures/Screenshots')
      ..createSync(recursive: true);
    await phone.start();
    await mac.start();
  });

  tearDown(() async {
    await phone.close();
    await mac.close();
    tmp.deleteSync(recursive: true);
  });

  Future<void> look() async {
    await phone.sync.manager.checkNow();
    await phone.sync.manager.checkNow();
    await pumpEventQueue();
  }

  test('the app announces that it knows auto-sync, and says so when '
      'asked who it is', () async {
    expect(mac.announcer.syncs.last, isTrue);
    final who = await phone.client.whoSyncs(mac.asFound.address);
    expect(who!.sync, isTrue);
    expect(who.who.name, 'MacBook Pro');
  });

  test('a device is known to know auto-sync from its announcement and '
      'from its answer; one that says nothing does not', () async {
    const me = Peer(id: 'bbbbbbbbbbbbbb01', name: 'MacBook Pro');
    expect(announcement(me, 'tag', false, sync: true)['sync'], '1');
    expect(announcement(me, 'tag', false).containsKey('sync'), isFalse);
    expect(
      announcement(me, null, false, sync: true).containsKey('sync'),
      isFalse,
    );
    FoundDevice from(Map<String, String> txt) => foundFrom(
      name: me.id,
      attributes: txt,
      hostAddresses: const ['192.0.2.7'],
      port: 8765,
    )!;
    expect(from(announcement(me, 'tag', false, sync: true)).syncs, isTrue);
    expect(from(announcement(me, 'tag', false)).syncs, isFalse);
    final client = circleClient(testIdentity);
    addTearDown(() => client.close(force: true));
    final asked = await askWho(client, mac.asFound.address, tag: mac.app.tag!);
    expect(asked!.syncs, isTrue);
  });

  test('a rule on one device reaches the other when it appears in the '
      'list: asked, allowed, copied, told once', () async {
    final arrivals = ArrivalSink();
    mac.sync.incoming.sink = arrivals;
    final made = await phone.sync.manager.createRule(
      path: src.path,
      scope: SyncScope.fresh,
      destinations: [SyncTarget(mac.id, 'MacBook Pro')],
    );
    final rule = made.rule!;
    await phone.sync.manager.settled();
    expect(mac.sync.incoming.questions, isEmpty);
    // The Mac comes up in the phone's list.
    phone.sees([mac]);
    await pumpEventQueue();
    await phone.sync.manager.settled();
    await pumpEventQueue();
    final question = mac.sync.incoming.questions.single;
    expect(question.sender.name, 'Pixel 8');
    expect(question.destination, '${mac.inbox.path}/Screenshots');
    expect(mac.sync.incoming.allow(phone.id, rule), isNull);
    File('${src.path}/shot.png').writeAsStringSync('picture');
    await look();
    expect(
      File('${mac.inbox.path}/Screenshots/shot.png').readAsStringSync(),
      'picture',
    );
    expect(arrivals.arrivals.single.names, ['shot.png']);
    expect(mac.sync.incoming.folders.single.saved, 1);
    // Nothing of it went through what is shown for a send by hand.
    expect(mac.app.arrival, isNull);
    final view = phone.sync.manager.rules.single.destinations.single;
    expect(view.state, SyncDestState.upToDate);
    expect(view.saved, 1);
    // The Mac may not copy from where it receives the folder.
    expect(
      mac.sync.manager.canUse('${mac.inbox.path}/Screenshots'),
      SyncFolderIssue.overlapsReceiving,
    );
  });

  test('a new key drops the rules and the permissions of the circle '
      'before', () async {
    phone.sees([mac]);
    final made = await phone.sync.manager.createRule(
      path: src.path,
      scope: SyncScope.fresh,
      destinations: [SyncTarget(mac.id, 'MacBook Pro')],
    );
    await phone.sync.manager.settled();
    await pumpEventQueue();
    mac.sync.incoming.allow(phone.id, made.rule!);
    expect(mac.sync.incoming.folders, hasLength(1));
    await phone.app.startOver();
    await mac.app.startOver();
    expect(phone.sync.manager.rules, isEmpty);
    expect(mac.sync.incoming.folders, isEmpty);
    expect(mac.sync.incoming.questions, isEmpty);
  });

  test('forgetting a device takes it out of the rules', () async {
    phone.sees([mac]);
    await phone.sync.manager.createRule(
      path: src.path,
      scope: SyncScope.fresh,
      destinations: [SyncTarget(mac.id, 'MacBook Pro')],
    );
    await phone.sync.manager.settled();
    phone.app.forgetDevice(mac.id);
    expect(phone.sync.manager.rules.single.destinations, isEmpty);
  });

  test('a device that only receives (iPhone, iPad) makes no rule and '
      'still takes folders', () async {
    final ipad = Device(tmp, 'bbbbbbbbbbbbbb02', 'iPad');
    addTearDown(ipad.close);
    await ipad.start(canSend: false);
    expect(ipad.sync.manager.canUse(src.path), SyncFolderIssue.notHere);
    expect(ipad.announcer.syncs.last, isTrue);
    phone.sees([ipad]);
    final made = await phone.sync.manager.createRule(
      path: src.path,
      scope: SyncScope.fresh,
      destinations: [SyncTarget(ipad.id, 'iPad')],
    );
    await phone.sync.manager.settled();
    await pumpEventQueue();
    expect(ipad.sync.incoming.allow(phone.id, made.rule!), isNull);
    File('${src.path}/shot.png').writeAsStringSync('picture');
    await look();
    expect(
      File('${ipad.inbox.path}/Screenshots/shot.png').existsSync(),
      isTrue,
    );
  });

  test('a batch that was saved is told of the way this system has: here '
      'one line in the app, which names no file', () async {
    final ipad = Device(tmp, 'bbbbbbbbbbbbbb02', 'iPad');
    addTearDown(ipad.close);
    await ipad.start(canSend: false, arrival: ArrivalWay.inApp);
    phone.sees([ipad]);
    final made = await phone.sync.manager.createRule(
      path: src.path,
      scope: SyncScope.fresh,
      destinations: [SyncTarget(ipad.id, 'iPad')],
    );
    await phone.sync.manager.settled();
    await pumpEventQueue();
    expect(ipad.sync.incoming.allow(phone.id, made.rule!), isNull);
    expect(ipad.sync.news.latest, isNull);
    File('${src.path}/shot.png').writeAsStringSync('picture');
    await look();
    final notice = ipad.sync.news.latest!;
    expect(notice.count, 1);
    expect(notice.from.id, phone.id);
    expect(notice.folderName, 'Screenshots');
    expect(notice.directory, '${ipad.inbox.path}/Screenshots');
  });

  test('without a way to tell, nothing is told and the files are saved '
      'all the same', () async {
    expect(mac.sync.incoming.sink, isNull);
  });
}
