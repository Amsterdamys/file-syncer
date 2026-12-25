/// The pictures of auto-sync folders: the row of the settings, the page
/// of the folders this device copies from, adding a folder, one folder's
/// page with every state it has, the receiving side (**Allow
/// auto-sync?**, **Incoming folders**), and what Home says of it.
///
/// The pages are the app's own; the rules come from the `FakeManager` of
/// `test/sync_fakes.dart`, the receiving side is the real one on a
/// database in memory. Nothing is copied.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/home_screen.dart';
import 'package:screensync/src/phone_settings.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/settings_page.dart';
import 'package:screensync/src/sync_arrival.dart';
import 'package:screensync/src/sync_incoming.dart';
import 'package:screensync/src/sync_incoming_pages.dart';
import 'package:screensync/src/sync_manager.dart';
import 'package:screensync/src/sync_pages.dart';
import 'package:screensync/src/sync_parts.dart';
import 'package:screensync/src/window.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import '../test/fakes.dart';
import '../test/review_samples.dart';
import '../test/sync_fakes.dart';
import 'stage.dart';

const laptop = Peer(id: 'aaaaaaaaaaaaaa04', name: 'Windows laptop');
const studio = Peer(id: 'aaaaaaaaaaaaaa05', name: 'Studio');
const ruleC = '00000000000000c3';
const ruleD = '00000000000000c4';

Finder key(String name) => find.byKey(ValueKey(name));

/// One device with auto-sync and the devices around it: the phone
/// "Pixel 8" or the Mac "MacBook Pro".
class World {
  World(this.mac, {bool dark = false, String language = 'en'})
    : app = appOf(mac ? On.mac : On.android),
      manager = FakeManager(),
      news = SyncNews() {
    app.current = look(
      app.current.copyWith(deviceType: mac ? DeviceType.pc : DeviceType.phone),
      dark: dark,
      language: language,
    );
    app.fakeShell
      ..sendsMedia = !mac
      ..listsRecent = mac;
    // The times of the lists are counted from the app's own clock.
    send = FakeSend(app, connection: quietTools(), now: app.now);
    manager.measured = sizeOf(folder);
    incoming = incomingOf(app, canOpen: mac);
    // What each device said it is: its picture.
    for (final (peer, type) in [
      (near, mac ? DeviceType.phone : DeviceType.pc),
      (ipad, DeviceType.tablet),
      (laptop, DeviceType.pc),
      (studio, DeviceType.pc),
    ]) {
      app.sawDevice(peer, type: type);
    }
    send
      ..found = [
        for (final peer in [near, ipad])
          FoundDevice(
            peer: peer,
            address: Uri.parse('https://192.168.1.2:8765'),
            syncs: true,
          ),
        // A version from before auto-sync.
        FoundDevice(
          peer: studio,
          address: Uri.parse('https://192.168.1.5:8765'),
        ),
      ]
      ..rows = [
        row(near, mac ? DeviceType.phone : DeviceType.pc),
        row(ipad, DeviceType.tablet),
        row(studio, DeviceType.pc),
        row(laptop, DeviceType.pc, found: false),
      ];
  }

  final bool mac;
  final FakeApp app;
  final FakeManager manager;
  final SyncNews news;
  late final FakeSend send;
  late final SyncIncoming incoming;

  /// The device this one has most to do with: the Mac for the phone, the
  /// phone for the Mac.
  Peer get near => mac ? pixel : macbook;

  String get home => mac ? '/Users/me' : '';

  /// Where the sample folder [name] lies on this device.
  String parentOf(String name) => switch (name) {
    'Screenshots' when !mac => '/storage/emulated/0/Pictures',
    'Camera' when !mac => '/storage/emulated/0/DCIM',
    'Trip' when !mac => '/storage/emulated/0/Documents',
    'Trip' => '/Users/me/Documents',
    _ => '/Users/me/Pictures',
  };

  String pathOf(String name) => '${parentOf(name)}/$name';

  /// The folder this device mostly copies, Screenshots on the phone and
  /// Trip on the Mac, and the folder it mostly receives: the other's.
  String get folder => mac ? 'Trip' : 'Screenshots';
  String get theirs => mac ? 'Screenshots' : 'Trip';

  /// How much the sample folder [name] holds.
  SyncCount sizeOf(String name) => switch (name) {
    'Trip' => const SyncCount(8, 1212000000),
    'Camera' => const SyncCount(318, 1264000000),
    _ => const SyncCount(42, 86000000),
  };

  /// A batch of all of [folder] on its way, a third of it there.
  SyncProgressView get underWay {
    final all = sizeOf(folder);
    return SyncProgressView(
      done: all.count ~/ 3,
      count: all.count,
      sent: all.bytes ~/ 3,
      bytes: all.bytes,
    );
  }

  /// The device nearby asks to copy its folder here: all of it, or only
  /// what is new.
  void asked({bool all = true}) {
    final size = sizeOf(theirs);
    asks(
      incoming,
      from: near,
      folder: theirs,
      scope: all ? SyncScope.all : SyncScope.fresh,
      count: all ? size.count : 0,
      bytes: all ? size.bytes : 0,
    );
  }

  /// Where a folder that arrives is saved.
  String savedIn(String name) => '${app.settings.folder}/$name';

  DeviceChoice row(Peer peer, DeviceType type, {bool found = true}) =>
      DeviceChoice(
        SavedDevice(id: peer.id, name: peer.name),
        found: found,
        chosen: false,
        lastSeen: found ? null : DateTime(2026, 11, 29, 14, 48),
        type: type,
      );

  /// A rule of this device: [folder] unless [name] says another one.
  SyncRuleView rule({
    String id = ruleA,
    String? name,
    SyncScope scope = SyncScope.fresh,
    bool paused = false,
    SyncRuleState? state,
    bool scanIncomplete = false,
    Duration checked = const Duration(minutes: 2),
    required List<SyncDestinationView> to,
  }) => ruleView(
    id: id,
    name: name ?? folder,
    parent: parentOf(name ?? folder),
    scope: scope,
    paused: paused,
    state: state,
    scanIncomplete: scanIncomplete,
    lastCheck: DateTime(2026, 11, 29, 15).subtract(checked),
    destinations: to,
  );

  /// Three folders, each standing another way: one that works, one that
  /// is paused, one that needs the user.
  List<SyncRuleView> get three => [
    rule(to: [to(near, saved: 12), to(ipad, saved: 12)]),
    rule(
      id: ruleC,
      name: mac ? 'Camera' : 'Trip',
      scope: SyncScope.all,
      to: [
        to(ipad, state: SyncDestState.declined),
        to(laptop, state: SyncDestState.offline, reachable: false, saved: 8),
      ],
    ),
    rule(
      id: ruleB,
      name: mac ? 'Screenshots' : 'Camera',
      paused: true,
      to: [to(near, state: SyncDestState.paused, saved: 30, pending: 2)],
    ),
  ];

  /// The same three, all at work.
  List<SyncRuleView> get threeActive => [
    three[0],
    rule(
      id: ruleC,
      name: mac ? 'Camera' : 'Trip',
      scope: SyncScope.all,
      to: [
        to(ipad, saved: 8),
        to(laptop, state: SyncDestState.offline, reachable: false, saved: 8),
      ],
    ),
    rule(
      id: ruleB,
      name: mac ? 'Screenshots' : 'Camera',
      to: [to(near, saved: 30)],
    ),
  ];

  Stage stage([Size? size]) =>
      mac ? Stage.mac(size: size ?? Stage.usual) : Stage.phone();

  /// The app with auto-sync over it, as `PhoneApp` and `DesktopApp` put
  /// it, and [page] as its first page.
  Future<Stage> open(WidgetTester tester, Widget page, {Size? size}) async {
    final stage = this.stage(size);
    await stage.open(
      tester,
      app: app,
      // The stage makes the app's frame itself, so auto-sync stands under
      // it here, with a navigator of its own for the pages it opens.
      home: AutoSyncScope(
        manager: manager,
        incoming: incoming,
        news: news,
        home: home,
        child: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => SyncHost(app: app, child: page),
          ),
        ),
      ),
    );
    return stage;
  }

  /// Home as the app has it: the phone's first page, or the Mac's window.
  Widget get homePage => mac
      ? DesktopWindow(app: app, send: send, joiner: FakeJoiner(app), home: home)
      : HomeScreen(
          app: app,
          send: send,
          joiner: FakeJoiner(app),
          hasAccess: () async => true,
          askAccess: () async {},
        );

  /// The settings as the app has them: the phone's page, or the Mac's
  /// window with the settings open; and in them the section [tab].
  Future<Stage> openSettings(
    WidgetTester tester, {
    SettingsTab tab = SettingsTab.setup,
  }) async {
    final Stage stage;
    if (mac) {
      stage = await open(tester, homePage);
      await tester.tap(key('bar-settings'));
      await stage.settle(tester);
    } else {
      stage = await open(
        tester,
        PhoneSettings(app: app, send: send, joiner: FakeJoiner(app)),
      );
    }
    if (tab != SettingsTab.setup) {
      await tap(tester, stage, key('segment-$tab'));
      // Reaching for the tab moved the page a little: back to its top.
      tester
          .state<ScrollableState>(
            find
                .ancestor(
                  of: key('settings-tabs'),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position
          .jumpTo(0);
      await stage.settle(tester, frames: 4);
    }
    return stage;
  }

  Future<Stage> openList(WidgetTester tester, {Size? size}) => open(
    tester,
    SyncListPage(app: app, send: send),
    size: size,
  );

  Future<Stage> openRule(WidgetTester tester, {Size? size}) => open(
    tester,
    SyncRulePage(app: app, send: send, rule: ruleA),
    size: size,
  );

  /// The editor of a new rule: with the folder [name] chosen, and the
  /// devices [ticked].
  Future<Stage> openEditor(
    WidgetTester tester, {
    String? name,
    String? path,
    List<Peer> ticked = const [],
  }) => open(
    tester,
    SyncEditorPage(
      app: app,
      send: send,
      initialPath: path ?? (name == null ? null : pathOf(name)),
      suggested: [for (final peer in ticked) SyncTarget(peer.id, peer.name)],
    ),
  );

  /// The devices that are ticked on Home.
  void tick(List<Peer> peers) {
    final ids = {for (final peer in peers) peer.id};
    app.current = app.current.copyWith(
      targets: [
        for (final peer in peers) SavedDevice(id: peer.id, name: peer.name),
      ],
    );
    send.rows = [
      for (final row in send.rows)
        DeviceChoice(
          row.device,
          found: row.found,
          chosen: ids.contains(row.device.id),
          lastSeen: row.lastSeen,
          type: row.type,
        ),
    ];
  }

  /// The folder [name] of [from] is allowed here, and [saved] of its
  /// files were saved.
  void receives(
    String name, {
    Peer? from,
    String rule = ruleA,
    int saved = 0,
    AfterArrival? after,
  }) {
    final sender = from ?? near;
    asks(
      incoming,
      from: sender,
      rule: rule,
      folder: name,
      scope: SyncScope.fresh,
      count: 0,
      bytes: 0,
    );
    incoming.allow(sender.id, rule, after: after);
    if (saved > 0) {
      // Saved quietly: this is what was there before the picture.
      final now = incoming.folders
          .firstWhere((f) => f.sender.id == sender.id && f.rule == rule)
          .after;
      incoming
        ..changeAfterArrival(sender.id, rule, AfterArrival.quiet)
        ..onEvent(
          SyncBatchFinished(
            id: 'earlier-$rule',
            rule: rule,
            from: sender,
            folder: Directory(savedIn(name)),
            names: [for (var i = 1; i <= saved; i++) 'IMG_$i.jpg'],
            already: 0,
          ),
        )
        ..changeAfterArrival(sender.id, rule, now);
    }
  }

  /// A batch of [count] files of that folder is arriving, [done] of them
  /// here.
  void arriving(String name, {Peer? from, int done = 2, int count = 5}) {
    final sender = from ?? near;
    incoming
      ..onEvent(
        SyncBatchStarted(
          id: 'batch',
          rule: ruleA,
          from: sender,
          count: count,
          bytes: count * 2000000,
          folder: Directory(savedIn(name)),
        ),
      )
      ..onEvent(
        SyncProgress(
          id: 'batch',
          rule: ruleA,
          from: sender,
          done: done,
          count: count,
          received: done * 2000000,
          bytes: count * 2000000,
        ),
      );
  }

  /// The last batch that was saved, as the app itself tells of it.
  SyncNotice saved(String name, {int count = 3}) => SyncNotice(
    from: near,
    rule: ruleA,
    folderName: name,
    directory: savedIn(name),
    count: count,
    shown: const [],
  );

  Future<Stage> openIncoming(WidgetTester tester) =>
      open(tester, IncomingFoldersPage(app: app));

  Future<Stage> openIncomingFolder(WidgetTester tester, {Peer? from}) => open(
    tester,
    IncomingFolderPage(app: app, sender: (from ?? near).id, rule: ruleA),
  );

  Future<Stage> openQuestion(WidgetTester tester) =>
      open(tester, AllowSyncPage(app: app, sender: near.id, rule: ruleA));
}

/// A device of a rule, as a page shows it.
SyncDestinationView to(
  Peer device, {
  SyncDestState state = SyncDestState.upToDate,
  bool reachable = true,
  bool needsApproval = false,
  int pending = 0,
  int saved = 0,
  int matched = 0,
  int unreadable = 0,
  bool earlierAsked = false,
  bool earlierDeclined = false,
  SyncProgressView? progress,
}) => dest(
  device,
  state: state,
  reachable: reachable,
  needsApproval: needsApproval,
  pending: pending,
  saved: saved,
  matched: matched,
  unreadable: unreadable,
  earlierAsked: earlierAsked,
  earlierDeclined: earlierDeclined,
  progress: progress,
);

/// Scrolls to what [finder] finds and taps it.
Future<void> tap(WidgetTester tester, Stage stage, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.pump();
  await tester.tap(finder.first);
  await stage.settle(tester);
}

/// The page that is in front, where it scrolls.
ScrollPosition? _page(WidgetTester tester) {
  final scrollables = find.byType(Scrollable);
  if (scrollables.evaluate().isEmpty) return null;
  return tester.state<ScrollableState>(scrollables.first).position;
}

/// The picture [name] of a page from its top, and its foot as
/// `<name>-end` where something of it lies under the screen's end (the
/// last 24 points are only the page's own margin).
Future<void> shots(WidgetTester tester, Stage stage, String name) async {
  final page = _page(tester);
  if (page != null && page.pixels != 0) {
    page.jumpTo(0);
    await stage.settle(tester, frames: 4);
  }
  await stage.shot(tester, name);
  if (page == null || page.maxScrollExtent < 24) return;
  page.jumpTo(page.maxScrollExtent);
  await stage.settle(tester, frames: 4);
  await stage.shot(tester, '$name-end');
}

/// Scrolls just as far as it takes to see all of what [finder] finds.
Future<void> reveal(WidgetTester tester, Stage stage, Finder finder) async {
  final scrollable = find
      .ancestor(of: finder, matching: find.byType(Scrollable))
      .first;
  final position = tester.state<ScrollableState>(scrollable).position;
  final over =
      tester.getRect(finder).bottom + 16 - tester.getRect(scrollable).bottom;
  if (over <= 0) return;
  position.jumpTo(
    (position.pixels + over).clamp(0, position.maxScrollExtent).toDouble(),
  );
  await stage.settle(tester, frames: 4);
}

/// A scene that is painted for the phone and for the Mac.
void both(
  String name,
  Future<void> Function(WidgetTester tester, World world) body, {
  bool dark = false,
  String language = 'en',
}) {
  for (final mac in [false, true]) {
    scene('$name, ${mac ? 'Mac' : 'phone'}', (tester) async {
      await body(tester, World(mac, dark: dark, language: language));
    });
  }
}

/// A scene of the Mac's window at another size than the usual one.
void sized(
  String name,
  Future<void> Function(WidgetTester tester, World world, Size size, String end)
  body,
) {
  for (final (size, end) in [
    (Stage.compact, '-compact'),
    (Stage.wide, '-wide'),
  ]) {
    scene('$name, Mac$end', (tester) async {
      await body(tester, World(true), size, end);
    });
  }
}

void main() {
  setUpAll(loadPaintFonts);

  group('the row of the settings', () {
    Future<void> row(WidgetTester tester, World world, String name) async {
      final stage = await world.openSettings(tester);
      await reveal(tester, stage, key('setup-sync'));
      await stage.shot(tester, name);
    }

    both(
      'no folder yet',
      (tester, world) => row(tester, world, 'autosync-row'),
    );

    both('folders that work', (tester, world) {
      world.manager.shown = world.threeActive;
      return row(tester, world, 'autosync-row-active');
    });

    both('a folder that is paused', (tester, world) {
      world.manager.shown = [world.three[2]];
      return row(tester, world, 'autosync-row-paused');
    });

    both('a folder that waits for its devices', (tester, world) {
      world.manager.shown = [
        world.rule(
          to: [
            to(
              world.near,
              state: SyncDestState.waitingForApproval,
              needsApproval: true,
            ),
          ],
        ),
      ];
      return row(tester, world, 'autosync-row-pending');
    });

    both('a folder that needs the user', (tester, world) {
      world.manager.shown = world.three;
      return row(tester, world, 'autosync-row-attention');
    });
  });

  group('the page of the folders', () {
    both('three folders', (tester, world) async {
      world.manager.shown = world.three;
      final stage = await world.openList(tester);
      await shots(tester, stage, 'autosync');
    });

    both('three folders, dark', dark: true, (tester, world) async {
      world.manager.shown = world.three;
      final stage = await world.openList(tester);
      await shots(tester, stage, 'autosync-dark');
    });

    for (final (language, end) in [('ru', 'russian'), ('sr', 'serbian')]) {
      both('three folders, $end', language: language, (tester, world) async {
        world.manager.shown = world.three;
        final stage = await world.openList(tester);
        await shots(tester, stage, 'autosync-$end');
      });
    }

    sized('three folders', (tester, world, size, end) async {
      world.manager.shown = world.three;
      final stage = await world.openList(tester, size: size);
      await shots(tester, stage, 'autosync$end');
    });

    both('one folder', (tester, world) async {
      world.manager.shown = [world.three.first];
      final stage = await world.openList(tester);
      await shots(tester, stage, 'autosync-one');
    });

    both('a new folder that waits for its devices', (tester, world) async {
      world.manager.shown = [
        world.rule(
          to: [
            to(
              world.near,
              state: SyncDestState.waitingForApproval,
              needsApproval: true,
            ),
            to(
              laptop,
              state: SyncDestState.offline,
              reachable: false,
              needsApproval: true,
            ),
          ],
        ),
      ];
      final stage = await world.openList(tester);
      await shots(tester, stage, 'autosync-pending');
    });

    both('the folders were lost, and then none', (tester, world) async {
      world.manager.lost = true;
      final stage = await world.openList(tester);
      await shots(tester, stage, 'autosync-lost');
      await tap(tester, stage, key('sync-lost-ok'));
      await shots(tester, stage, 'autosync-empty');
    });

    both('on hold', (tester, world) async {
      world.manager
        ..shown = [world.three.first]
        ..onHold = true;
      final stage = await world.openList(tester);
      await shots(tester, stage, 'autosync-on-hold');
    });

    both('How auto-sync works', (tester, world) async {
      world.manager.shown = world.three;
      final stage = await world.openList(tester);
      await tap(tester, stage, key('sync-info'));
      await stage.shot(tester, 'autosync-how');
    });
  });

  group('adding a folder', () {
    both('nothing chosen yet', (tester, world) async {
      final stage = await world.openEditor(tester);
      await shots(tester, stage, 'autosync-new');
    });

    both('the folder is being counted', (tester, world) async {
      world.manager.measureHold = Completer<void>();
      final stage = await world.openEditor(tester, name: world.folder);
      await shots(tester, stage, 'autosync-new-counting');
    });

    both('a folder, New files only', (tester, world) async {
      final stage = await world.openEditor(tester, name: world.folder);
      await shots(tester, stage, 'autosync-new-folder');
    });

    both('All files and two devices', (tester, world) async {
      final stage = await world.openEditor(
        tester,
        name: world.folder,
        ticked: [world.near, ipad],
      );
      await tap(tester, stage, key('sync-scope-all'));
      await shots(tester, stage, 'autosync-new-all');
    });

    both('an empty folder', (tester, world) async {
      world.manager.measured = const SyncCount(0, 0);
      final stage = await world.openEditor(
        tester,
        name: 'Trip',
        ticked: [world.near],
      );
      await shots(tester, stage, 'autosync-new-empty-folder');
    });

    both('a folder that was not seen whole', (tester, world) async {
      // Two files of the folder lie where they could not be counted.
      world.manager.measured = world.mac
          ? const SyncCount(6, 890000000, complete: false)
          : const SyncCount(40, 80000000, complete: false);
      final stage = await world.openEditor(
        tester,
        name: world.folder,
        ticked: [world.near],
      );
      await shots(tester, stage, 'autosync-new-incomplete');
    });

    both('a folder that cannot be read', (tester, world) async {
      world.manager.measured = const SyncCount(0, 0, readable: false);
      final stage = await world.openEditor(
        tester,
        name: world.folder,
        ticked: [world.near],
      );
      await shots(tester, stage, 'autosync-new-unreadable');
    });

    // A folder that may not be a source, and why.
    for (final (issue, name) in [
      (SyncFolderIssue.overlapsReceiving, 'receiving'),
      (SyncFolderIssue.overlapsIncoming, 'incoming'),
      (SyncFolderIssue.overlapsRule, 'inside'),
      (SyncFolderIssue.unavailable, 'unavailable'),
    ]) {
      both('a folder that cannot be used: ${issue.name}', (
        tester,
        world,
      ) async {
        final path = switch (issue) {
          SyncFolderIssue.overlapsReceiving => world.app.settings.folder,
          SyncFolderIssue.overlapsIncoming => world.savedIn(world.theirs),
          SyncFolderIssue.overlapsRule => world.parentOf(world.folder),
          _ => world.pathOf(world.folder),
        };
        world.manager.issues[path] = issue;
        final stage = await world.openEditor(
          tester,
          path: path,
          ticked: [world.near],
        );
        await shots(tester, stage, 'autosync-new-$name');
      });
    }

    both('Copy to', (tester, world) async {
      final stage = await world.openEditor(tester, name: world.folder);
      await tap(tester, stage, key('sync-devices'));
      await shots(tester, stage, 'autosync-devices');
      await tap(tester, stage, key('sync-device-${world.near.id}'));
      await tap(tester, stage, key('sync-device-${laptop.id}'));
      await shots(tester, stage, 'autosync-devices-ticked');
    });

    both('Copy to with no device', (tester, world) async {
      world.send.rows = [];
      final stage = await world.openEditor(tester, name: world.folder);
      await tap(tester, stage, key('sync-devices'));
      await shots(tester, stage, 'autosync-devices-none');
    });

    both('Review auto-sync, new files only', (tester, world) async {
      final stage = await world.openEditor(
        tester,
        name: world.folder,
        ticked: [world.near, laptop],
      );
      await tap(tester, stage, key('sync-review'));
      await shots(tester, stage, 'autosync-review');
    });

    both('Review auto-sync, all files', (tester, world) async {
      final stage = await world.openEditor(
        tester,
        name: world.folder,
        ticked: [world.near, ipad],
      );
      await tap(tester, stage, key('sync-scope-all'));
      await tap(tester, stage, key('sync-review'));
      await shots(tester, stage, 'autosync-review-all');
    });

    both('Review auto-sync, it could not start', (tester, world) async {
      world.manager.refuses = SyncFolderIssue.unavailable;
      final stage = await world.openEditor(
        tester,
        name: world.folder,
        ticked: [world.near],
      );
      await tap(tester, stage, key('sync-review'));
      await tap(tester, stage, key('sync-start'));
      await shots(tester, stage, 'autosync-review-refused');
    });

    both('Auto-sync this folder, on the review of a send', (
      tester,
      world,
    ) async {
      world.tick([world.near]);
      world.manager.measured = world.sizeOf('Trip');
      world.send
        ..folderOfDraft = world.pathOf('Trip')
        ..targetsOfDraft = [
          SavedDevice(id: world.near.id, name: world.near.name),
        ];
      final stage = await world.open(tester, world.homePage);
      world.send.show(
        checkedReview([checkedDevice(world.near.id, world.near.name)]),
      );
      await stage.settle(tester);
      await reveal(tester, stage, key('review-auto-sync'));
      await stage.shot(tester, 'autosync-from-review');
      await tap(tester, stage, key('review-auto-sync'));
      await shots(tester, stage, 'autosync-new-from-review');
    });
  });

  group('one folder', () {
    /// The folder as it stands with all its devices caught up, and its
    /// earlier files still to be had.
    void caughtUp(World world) {
      world.manager
        ..shown = [
          world.rule(
            to: [to(world.near, saved: 12), to(ipad, saved: 12, matched: 3)],
          ),
        ]
        ..existing = {
          world.near.id: world.sizeOf(world.folder),
          ipad.id: SyncCount(
            world.sizeOf(world.folder).count - 3,
            world.sizeOf(world.folder).bytes - 6200000,
          ),
        };
    }

    both('caught up', (tester, world) async {
      caughtUp(world);
      final stage = await world.openRule(tester);
      await shots(tester, stage, 'autosync-folder');
    });

    both('caught up, dark', dark: true, (tester, world) async {
      caughtUp(world);
      final stage = await world.openRule(tester);
      await shots(tester, stage, 'autosync-folder-dark');
    });

    sized('caught up', (tester, world, size, end) async {
      caughtUp(world);
      final stage = await world.openRule(tester, size: size);
      await shots(tester, stage, 'autosync-folder$end');
    });

    // How the folder stands, by its devices.
    final states = <String, (String, SyncRuleView Function(World world))>{
      'its devices are asked': (
        'pending',
        (world) => world.rule(
          checked: Duration.zero,
          to: [
            to(
              world.near,
              state: SyncDestState.waitingForApproval,
              needsApproval: true,
            ),
            to(
              laptop,
              state: SyncDestState.offline,
              reachable: false,
              needsApproval: true,
            ),
          ],
        ),
      ),
      'a batch is copied': (
        'copying',
        (world) => world.rule(
          scope: SyncScope.all,
          checked: Duration.zero,
          to: [
            to(
              world.near,
              state: SyncDestState.copying,
              saved: 14,
              pending: 28,
              progress: world.underWay,
            ),
            to(
              ipad,
              state: SyncDestState.waiting,
              pending: world.underWay.count,
            ),
          ],
        ),
      ),
      'the folder is looked into': (
        'checking',
        (world) => world.rule(
          scanIncomplete: true,
          to: [
            to(world.near, state: SyncDestState.checking, saved: 12),
            to(ipad, state: SyncDestState.checking, saved: 12),
          ],
        ),
      ),
      'a device is away': (
        'away',
        (world) => world.rule(
          to: [
            to(world.near, saved: 12),
            to(
              laptop,
              state: SyncDestState.offline,
              reachable: false,
              saved: 9,
              pending: 3,
            ),
          ],
        ),
      ),
      'files that could not be copied': (
        'not-copied',
        (world) => world.rule(
          to: [
            to(
              world.near,
              state: SyncDestState.waiting,
              saved: 10,
              pending: 2,
              unreadable: 2,
            ),
            to(ipad, saved: 12),
          ],
        ),
      ),
      'the earlier files are asked for, and were declined': (
        'earlier',
        (world) => world.rule(
          scope: SyncScope.all,
          to: [
            to(world.near, saved: 12, earlierAsked: true),
            to(ipad, saved: 12, earlierDeclined: true),
          ],
        ),
      ),
      'a device declined': (
        'declined',
        (world) => world.rule(
          to: [
            to(world.near, saved: 12),
            to(ipad, state: SyncDestState.declined),
          ],
        ),
      ),
      'a device stopped receiving': (
        'receiving-stopped',
        (world) => world.rule(
          to: [
            to(world.near, saved: 12),
            to(ipad, state: SyncDestState.stopped, saved: 7),
          ],
        ),
      ),
      'a device needs an update': (
        'needs-update',
        (world) => world.rule(
          to: [
            to(world.near, saved: 12),
            to(studio, state: SyncDestState.needsUpdate),
          ],
        ),
      ),
      'a device is full': (
        'full',
        (world) => world.rule(
          to: [
            to(
              world.near,
              state: SyncDestState.receiverFull,
              saved: 7,
              pending: 5,
            ),
            to(ipad, saved: 12),
          ],
        ),
      ),
      'paused': (
        'paused',
        (world) => world.rule(
          paused: true,
          to: [
            to(world.near, state: SyncDestState.paused, saved: 12, pending: 2),
            to(ipad, state: SyncDestState.paused, saved: 12, pending: 2),
          ],
        ),
      ),
      'the folder lists nothing': (
        'nothing-found',
        (world) => world.rule(
          state: SyncRuleState.sourceEmpty,
          to: [
            to(world.near, state: SyncDestState.sourceLost, saved: 12),
            to(ipad, state: SyncDestState.sourceLost, saved: 12),
          ],
        ),
      ),
      'the folder cannot be read': (
        'access-lost',
        (world) => world.rule(
          state: SyncRuleState.sourceNoAccess,
          to: [
            to(world.near, state: SyncDestState.sourceLost, saved: 12),
            to(ipad, state: SyncDestState.sourceLost, saved: 12),
          ],
        ),
      ),
      'the folder is not there': (
        'not-found',
        (world) => world.rule(
          state: SyncRuleState.sourceGone,
          to: [
            to(world.near, state: SyncDestState.sourceLost, saved: 12),
            to(ipad, state: SyncDestState.sourceLost, saved: 12),
          ],
        ),
      ),
    };
    for (final MapEntry(key: what, value: (name, build)) in states.entries) {
      both(what, (tester, world) async {
        world.manager.shown = [build(world)];
        final stage = await world.openRule(tester);
        await shots(tester, stage, 'autosync-folder-$name');
      });
    }

    both('another folder was chosen again', (tester, world) async {
      world.manager
        ..shown = [states['the folder cannot be read']!.$2(world)]
        ..chosenAgain = SyncFolderIssue.anotherFolder;
      world.app.fakeShell.nextSyncFolder = world.pathOf('Camera');
      final stage = await world.openRule(tester);
      await tap(tester, stage, key('sync-choose-again'));
      await shots(tester, stage, 'autosync-folder-another');
    });

    scene('a phone that does not run in the background, phone', (tester) async {
      final world = World(false);
      caughtUp(world);
      world.app.current = world.app.current.copyWith(background: false);
      final stage = await world.openRule(tester);
      await shots(tester, stage, 'autosync-folder-catch-up');
    });

    both('Stop asks first, and then it is stopped', (tester, world) async {
      caughtUp(world);
      final stage = await world.openRule(tester);
      await tap(tester, stage, key('sync-stop'));
      await shots(tester, stage, 'autosync-folder-stop');
      await tap(tester, stage, key('sync-stop-confirm'));
      await shots(tester, stage, 'autosync-folder-ended');
    });

    both('Include existing files?', (tester, world) async {
      caughtUp(world);
      final stage = await world.openRule(tester);
      await tap(tester, stage, key('sync-include'));
      await shots(tester, stage, 'autosync-folder-include');
    });

    both('Add a device', (tester, world) async {
      caughtUp(world);
      final stage = await world.openRule(tester);
      await tap(tester, stage, key('sync-add-device'));
      await tap(tester, stage, key('sync-device-${laptop.id}'));
      await shots(tester, stage, 'autosync-folder-add-device');
    });

    both('one device of the folder, and taking it out', (tester, world) async {
      caughtUp(world);
      final stage = await world.openRule(tester);
      await tap(tester, stage, key('sync-dest-${ipad.id}'));
      await shots(tester, stage, 'autosync-device');
      await tap(tester, stage, key('sync-dest-remove'));
      await stage.shot(tester, 'autosync-device-remove');
    });

    both('a device that declined: Ask again', (tester, world) async {
      world.manager.shown = [states['a device declined']!.$2(world)];
      final stage = await world.openRule(tester);
      await tap(tester, stage, key('sync-dest-${ipad.id}'));
      await shots(tester, stage, 'autosync-device-declined');
    });

    both('a device that stopped receiving: Ask again', (tester, world) async {
      world.manager.shown = [states['a device stopped receiving']!.$2(world)];
      final stage = await world.openRule(tester);
      await tap(tester, stage, key('sync-dest-${ipad.id}'));
      await shots(tester, stage, 'autosync-device-stopped');
    });

    both('a device that needs an update', (tester, world) async {
      world.manager.shown = [states['a device needs an update']!.$2(world)];
      final stage = await world.openRule(tester);
      await tap(tester, stage, key('sync-dest-${studio.id}'));
      await shots(tester, stage, 'autosync-device-update');
    });
  });

  group('the receiving side', () {
    both('Allow auto-sync? for all files', (tester, world) async {
      world.asked();
      final stage = await world.openQuestion(tester);
      await shots(tester, stage, 'autosync-allow');
    });

    both('Allow auto-sync? dark', dark: true, (tester, world) async {
      world.asked();
      final stage = await world.openQuestion(tester);
      await shots(tester, stage, 'autosync-allow-dark');
    });

    both('Allow auto-sync? for new files', (tester, world) async {
      world.asked(all: false);
      final stage = await world.openQuestion(tester);
      await shots(tester, stage, 'autosync-allow-new');
    });

    both('Include earlier files?', (tester, world) async {
      world.receives(world.theirs, saved: 12);
      world.asked();
      final stage = await world.openQuestion(tester);
      await shots(tester, stage, 'autosync-allow-earlier');
    });

    both('Save quietly is chosen', (tester, world) async {
      world.asked();
      final stage = await world.openQuestion(tester);
      await tap(tester, stage, key('after-quiet'));
      await shots(tester, stage, 'autosync-allow-quiet');
    });

    scene('Open folder is chosen, Mac', (tester) async {
      final world = World(true);
      world.asked();
      final stage = await world.openQuestion(tester);
      await tap(tester, stage, key('after-open'));
      await shots(tester, stage, 'autosync-allow-open');
    });

    scene('the Mac refuses notifications, Mac', (tester) async {
      final world = World(true);
      world.app.note = world.app.strings.notificationsOff;
      world.asked();
      final stage = await world.openQuestion(tester);
      await shots(tester, stage, 'autosync-allow-notices-off');
    });

    both('a folder this device copies from is refused', (tester, world) async {
      world.incoming.sources = () => [world.app.settings.folder];
      world.asked();
      final stage = await world.openQuestion(tester);
      await tap(tester, stage, key('allow-yes'));
      await shots(tester, stage, 'autosync-allow-refused');
    });

    both('the row Incoming folders', (tester, world) async {
      final stage = await world.openSettings(
        tester,
        tab: SettingsTab.receiving,
      );
      await reveal(tester, stage, key('receiving-incoming'));
      await stage.shot(tester, 'autosync-incoming-row');
    });

    both('the row Incoming folders with a request', (tester, world) async {
      world.asked();
      final stage = await world.openSettings(
        tester,
        tab: SettingsTab.receiving,
      );
      await reveal(tester, stage, key('receiving-incoming'));
      await stage.shot(tester, 'autosync-incoming-row-request');
    });

    both('Incoming folders, nothing yet', (tester, world) async {
      final stage = await world.openIncoming(tester);
      await shots(tester, stage, 'autosync-incoming-empty');
    });

    /// A request that waits, a folder that is received, one that was
    /// stopped here, and one that was declined.
    void several(World world) {
      world
        ..receives(world.theirs, saved: world.mac ? 128 : 8)
        ..receives(
          world.mac ? 'Camera' : 'Screenshots',
          rule: ruleB,
          saved: 64,
        );
      world.incoming.stopReceiving(world.near.id, ruleB);
      asks(
        world.incoming,
        from: laptop,
        rule: ruleC,
        folder: world.mac ? 'Trip' : 'Camera',
        count: 8,
        bytes: 1212000000,
      );
      world.incoming.decline(laptop.id, ruleC);
      asks(
        world.incoming,
        from: laptop,
        rule: ruleD,
        folder: 'Screenshots',
        scope: SyncScope.fresh,
        count: 0,
        bytes: 0,
      );
    }

    both('Incoming folders', (tester, world) async {
      several(world);
      final stage = await world.openIncoming(tester);
      await shots(tester, stage, 'autosync-incoming');
    });

    both('How auto-sync works, for the receiving side', (tester, world) async {
      several(world);
      final stage = await world.openIncoming(tester);
      await tap(tester, stage, key('sync-info'));
      await stage.shot(tester, 'autosync-how-receiving');
    });

    both('an incoming folder', (tester, world) async {
      world.receives(world.theirs, saved: world.mac ? 128 : 8);
      final stage = await world.openIncomingFolder(tester);
      await shots(tester, stage, 'autosync-incoming-folder');
    });

    both('an incoming folder, Save quietly', (tester, world) async {
      world.receives(
        world.theirs,
        saved: world.mac ? 128 : 8,
        after: AfterArrival.quiet,
      );
      final stage = await world.openIncomingFolder(tester);
      await shots(tester, stage, 'autosync-incoming-folder-quiet');
    });

    scene('an incoming folder, Open folder, Mac', (tester) async {
      final world = World(true);
      world.receives(world.theirs, saved: 128, after: AfterArrival.open);
      final stage = await world.openIncomingFolder(tester);
      await shots(tester, stage, 'autosync-incoming-folder-open');
    });

    both('an incoming folder, a batch arrives', (tester, world) async {
      world
        ..receives(world.theirs, saved: world.mac ? 128 : 8)
        ..arriving(world.theirs);
      final stage = await world.openIncomingFolder(tester);
      await shots(tester, stage, 'autosync-incoming-folder-receiving');
    });

    both('an incoming folder, files were saved', (tester, world) async {
      world.receives(world.theirs, saved: world.mac ? 131 : 11);
      world.news.put(world.saved(world.theirs));
      final stage = await world.openIncomingFolder(tester);
      await shots(tester, stage, 'autosync-incoming-folder-saved');
    });

    both('an incoming folder that cannot be saved into', (tester, world) async {
      world.receives(world.theirs, saved: world.mac ? 128 : 8);
      world.incoming.onEvent(
        SyncFolderUnusable(
          ruleA,
          world.near,
          Directory(world.savedIn(world.theirs)),
        ),
      );
      final stage = await world.openIncomingFolder(tester);
      await shots(tester, stage, 'autosync-incoming-folder-cannot-save');
    });

    both('an incoming folder, another place that cannot be used', (
      tester,
      world,
    ) async {
      world.receives(world.theirs, saved: world.mac ? 128 : 8);
      final own = world.pathOf(world.folder);
      world.incoming.sources = () => [own];
      world.app.fakeShell.nextFolder = own;
      final stage = await world.openIncomingFolder(tester);
      await tap(tester, stage, key('incoming-change'));
      await shots(tester, stage, 'autosync-incoming-folder-refused');
    });

    both('Stop receiving? and then stopped', (tester, world) async {
      world.receives(world.theirs, saved: world.mac ? 128 : 8);
      final stage = await world.openIncomingFolder(tester);
      await tap(tester, stage, key('incoming-stop'));
      await shots(tester, stage, 'autosync-incoming-folder-stop');
      await tap(tester, stage, key('incoming-stop-confirm'));
      await shots(tester, stage, 'autosync-incoming-folder-stopped');
    });

    both('an incoming folder that was declined', (tester, world) async {
      world.asked();
      world.incoming.decline(world.near.id, ruleA);
      final stage = await world.openIncomingFolder(tester);
      await shots(tester, stage, 'autosync-incoming-folder-declined');
    });

    both('an incoming folder its sender stopped', (tester, world) async {
      world.receives(world.theirs, saved: world.mac ? 128 : 8);
      final book = world.incoming.bookFor('tag')!;
      final ended = book.rule(world.near.id, ruleA)!.endedBySender();
      book.save(ended);
      world.incoming.onEvent(SyncEnded(ended));
      final stage = await world.openIncomingFolder(tester);
      await shots(tester, stage, 'autosync-incoming-folder-ended');
    });
  });

  group('Home', () {
    Future<void> home(WidgetTester tester, World world, String name) async {
      world.tick([world.near, ipad]);
      final stage = await world.open(tester, world.homePage);
      await stage.shot(tester, name, settled: false);
    }

    /// A batch of this device's folder on its way to the device nearby.
    void copying(World world) {
      world.manager
        ..shown = [
          world.rule(
            scope: SyncScope.all,
            to: [
              to(
                world.near,
                state: SyncDestState.copying,
                saved: world.underWay.done,
                pending: world.underWay.count - world.underWay.done,
                progress: world.underWay,
              ),
            ],
          ),
        ]
        ..moving = [
          SyncTransferView(
            rule: ruleA,
            folder: world.folder,
            device: world.near.id,
            deviceName: world.near.name,
            progress: world.underWay,
          ),
        ];
    }

    both('a request that waits', (tester, world) {
      world.asked();
      return home(tester, world, 'autosync-home-request');
    });

    both('a batch is copied', (tester, world) {
      copying(world);
      return home(tester, world, 'autosync-home-copying');
    });

    both('a batch is received', (tester, world) {
      world
        ..receives(world.theirs, saved: 8)
        ..arriving(world.theirs);
      return home(tester, world, 'autosync-home-receiving');
    });

    both('a batch was saved', (tester, world) {
      world.receives(world.theirs, saved: 11);
      world.news.put(world.saved(world.theirs));
      return home(tester, world, 'autosync-home-saved');
    });

    both('a request, a batch on its way and one that was saved', (
      tester,
      world,
    ) {
      copying(world);
      world.receives(world.theirs, saved: 11);
      world.news.put(world.saved(world.theirs));
      asks(
        world.incoming,
        from: laptop,
        rule: ruleC,
        folder: 'Camera',
        scope: SyncScope.fresh,
        count: 0,
        bytes: 0,
      );
      return home(tester, world, 'autosync-home-all');
    });
  });
}
