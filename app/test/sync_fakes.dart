/// What the tests of the pages of auto-sync folders share: a rule
/// manager that shows what a test sets and remembers what a page asked
/// of it, the real receiving side on a database in memory, and the app
/// around a page.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/sync_arrival.dart';
import 'package:screensync/src/sync_incoming.dart';
import 'package:screensync/src/sync_manager.dart';
import 'package:screensync/src/sync_parts.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'store_helpers.dart';

const pixel = Peer(id: 'aaaaaaaaaaaaaa01', name: 'Pixel 8');
const macbook = Peer(id: 'aaaaaaaaaaaaaa02', name: 'MacBook Pro');
const ipad = Peer(id: 'aaaaaaaaaaaaaa03', name: 'iPad');
const ruleA = '00000000000000c1';
const ruleB = '00000000000000c2';

/// The systems the pages are drawn for.
enum On { android, iphone, mac, windows }

const phoneSize = Size(396, 840);
const smallPhone = Size(320, 640);
const deskSize = Size(810, 620);
const smallDesk = Size(420, 540);

bool isPhone(On system) => system == On.android || system == On.iphone;

FakeApp appOf(On system, {String lang = 'en'}) => switch (system) {
  On.android =>
    FakeApp()
      ..current = FakeApp().current.copyWith(
        name: 'Pixel 8',
        folder: '/storage/emulated/0/Download/File Syncer',
        language: lang,
      ),
  On.iphone =>
    FakeApp(apple: 'iPad')
      ..current = FakeApp().current.copyWith(
        name: 'iPad',
        folder: '/var/mobile/Containers/Data/Application/NOW/Documents',
        background: false,
        language: lang,
      ),
  On.mac =>
    FakeApp()
      ..current = FakeApp().current.copyWith(
        name: 'MacBook Pro',
        folder: '/Users/me/Documents/File Syncer',
        language: lang,
      ),
  On.windows =>
    FakeApp(windows: true)
      ..current = FakeApp().current.copyWith(
        name: 'Windows laptop',
        folder: r'C:\Users\me\Downloads\File Syncer',
        language: lang,
      ),
};

String homeOf(On system) => switch (system) {
  On.mac => '/Users/me',
  On.windows => r'C:\Users\me',
  _ => '',
};

/// A device of a rule as a page shows it.
SyncDestinationView dest(
  Peer device, {
  SyncDestState state = SyncDestState.upToDate,
  bool reachable = true,
  bool needsApproval = false,
  int pending = 0,
  int saved = 5,
  int matched = 0,
  int unreadable = 0,
  bool earlierAsked = false,
  bool earlierDeclined = false,
  SyncProgressView? progress,
}) => SyncDestinationView(
  device: device.id,
  name: device.name,
  state: state,
  reachable: reachable,
  needsApproval: needsApproval,
  pending: pending,
  pendingBytes: pending * 1000000,
  earlierWaiting: 0,
  saved: saved,
  matched: matched,
  unreadable: unreadable,
  earlierAsked: earlierAsked,
  earlierDeclined: earlierDeclined,
  progress: progress,
);

/// A rule as a page shows it: the folder Screenshots, copied to
/// [destinations].
SyncRuleView ruleView({
  String id = ruleA,
  String name = 'Screenshots',
  String parent = '/storage/emulated/0/Pictures',
  SyncScope scope = SyncScope.fresh,
  bool paused = false,
  SyncRuleState? state,
  bool scanIncomplete = false,
  DateTime? lastCheck,
  List<SyncDestinationView>? destinations,
}) => SyncRuleView(
  id: id,
  name: name,
  parent: parent,
  path: '$parent/$name',
  scope: scope,
  paused: paused,
  state: state ?? (paused ? SyncRuleState.paused : SyncRuleState.watching),
  scanIncomplete: scanIncomplete,
  lastCheck: lastCheck ?? DateTime(2026, 11, 29, 15),
  destinations: destinations ?? [dest(macbook), dest(ipad)],
);

/// A [SyncManager] that shows what a test sets and remembers what the
/// pages asked of it. Nothing is looked into and nothing is sent.
class FakeManager extends ChangeNotifier implements SyncManager {
  List<SyncRuleView> shown = [];
  List<SyncTransferView> moving = [];
  final calls = <String>[];

  bool source = true;
  bool works = true;
  bool onHold = false;
  bool lost = false;

  /// What [measure] says of any folder, and what [canUse] says of one.
  SyncCount measured = const SyncCount(42, 86000000);
  Completer<void>? measureHold;
  final issues = <String, SyncFolderIssue>{};
  Map<String, SyncCount> existing = {};
  SyncFolderIssue? chosenAgain;

  /// What the last rule was made with.
  ({String path, SyncScope scope, List<SyncTarget> destinations})? created;
  SyncFolderIssue? refuses;

  bool? watched;

  void show(List<SyncRuleView> rules) {
    shown = rules;
    notifyListeners();
  }

  @override
  List<SyncRuleView> get rules => shown;
  @override
  List<SyncTransferView> get transfers => moving;
  @override
  bool get canSend => source;
  @override
  bool get available => works;
  @override
  bool get suspended => onHold;
  @override
  bool get lostRules => lost;
  @override
  void acknowledgeLoss() {
    calls.add('acknowledgeLoss');
    lost = false;
    notifyListeners();
  }

  @override
  bool recover() {
    calls.add('recover');
    onHold = false;
    notifyListeners();
    return true;
  }

  @override
  set watching(bool on) => watched = on;

  @override
  String? ruleFor(String path) =>
      shown.where((rule) => rule.path == path).firstOrNull?.id;

  @override
  SyncFolderIssue? canUse(String path) {
    if (!source) return SyncFolderIssue.notHere;
    if (ruleFor(path) != null) return SyncFolderIssue.alreadySetUp;
    return issues[path];
  }

  @override
  Future<SyncCount> measure(String path) async {
    calls.add('measure $path');
    await measureHold?.future;
    return measured;
  }

  @override
  Future<SyncCreated> createRule({
    required String path,
    required SyncScope scope,
    required List<SyncTarget> destinations,
  }) async {
    calls.add('createRule');
    if (refuses case final issue?) return SyncCreated.refused(issue);
    created = (path: path, scope: scope, destinations: destinations);
    final slash = path.lastIndexOf('/');
    show([
      ...shown,
      ruleView(
        id: ruleB,
        name: path.substring(slash + 1),
        parent: path.substring(0, slash),
        scope: scope,
        destinations: [
          for (final target in destinations)
            dest(
              Peer(id: target.id, name: target.name),
              state: SyncDestState.waitingForApproval,
              needsApproval: true,
              saved: 0,
            ),
        ],
      ),
    ]);
    return const SyncCreated.rule(ruleB);
  }

  @override
  void pause(String rule) {
    calls.add('pause $rule');
    show([
      for (final view in shown)
        view.id == rule
            ? ruleView(
                id: view.id,
                name: view.name,
                parent: view.parent,
                scope: view.scope,
                paused: true,
                destinations: [
                  for (final d in view.destinations)
                    dest(
                      Peer(id: d.device, name: d.name),
                      state: SyncDestState.paused,
                      saved: d.saved,
                    ),
                ],
              )
            : view,
    ]);
  }

  @override
  Future<void> resume(String rule) async => calls.add('resume $rule');
  @override
  Future<void> checkNow([String? rule]) async => calls.add('checkNow $rule');
  @override
  Future<void> folderIsEmpty(String rule) async =>
      calls.add('folderIsEmpty $rule');
  @override
  Future<void> stopRule(String rule) async {
    calls.add('stopRule $rule');
    show([
      for (final view in shown)
        if (view.id != rule) view,
    ]);
  }

  @override
  Future<bool> addDestination(String rule, SyncTarget target) async {
    calls.add('addDestination $rule ${target.id}');
    return true;
  }

  @override
  Future<void> removeDestination(String rule, String device) async =>
      calls.add('removeDestination $rule $device');
  @override
  Future<Map<String, SyncCount>> existingFor(String rule) async => existing;
  @override
  Future<void> includeExisting(String rule) async =>
      calls.add('includeExisting $rule');
  @override
  Future<void> askAgain(String rule, String device) async =>
      calls.add('askAgain $rule $device');
  @override
  Future<SyncFolderIssue?> folderChosenAgain(String rule, String path) async {
    calls.add('folderChosenAgain $rule $path');
    return chosenAgain;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The receiving side as the app has it, on a database in memory.
SyncIncoming incomingOf(FakeApp app, {required bool canOpen}) => SyncIncoming(
  store: memoryStore().sync,
  circle: () => 'tag',
  receivingFolder: () => app.settings.folder,
  canOpenFolder: canOpen,
  windowsNames: app.windows,
  now: () => DateTime(2026, 11, 29, 14, 50),
);

/// The device [from] asks to copy its folder here, as the receiver
/// writes it down and tells of it.
void asks(
  SyncIncoming incoming, {
  Peer from = pixel,
  String rule = ruleA,
  String folder = 'Screenshots',
  SyncScope scope = SyncScope.all,
  int count = 42,
  int bytes = 86000000,
  bool again = false,
}) {
  final book = incoming.bookFor('tag')!;
  final (record, prompt) = SyncRecord.asked(
    book.rule(from.id, rule),
    SyncAsk(
      from: from,
      to: 'me',
      rule: rule,
      folder: folder,
      scope: scope,
      count: count,
      bytes: bytes,
      again: again,
    ),
  );
  book.save(record);
  if (prompt != SyncPrompt.none) {
    incoming.onEvent(SyncAsked(record, fresh: prompt == SyncPrompt.fresh));
  }
}

/// A page of auto-sync on [system], with everything it reads above it.
class SyncBench {
  SyncBench(this.system, {String lang = 'en'})
    : app = appOf(system, lang: lang),
      manager = FakeManager(),
      news = SyncNews() {
    send = FakeSend(app);
    incoming = incomingOf(app, canOpen: !isPhone(system));
    manager.source = system != On.iphone;
  }

  final On system;
  final FakeApp app;
  final FakeManager manager;
  final SyncNews news;
  late final FakeSend send;
  late final SyncIncoming incoming;

  bool get phone => isPhone(system);

  Future<void> pump(
    WidgetTester tester,
    Widget page, {
    Size? size,
    double textScale = 1,
    Brightness brightness = Brightness.light,
    bool wordFont = false,
    GlobalKey<NavigatorState>? navigator,
  }) async {
    final window = size ?? (phone ? phoneSize : deskSize);
    tester.view.physicalSize = window;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final theme = appTheme(brightness, desktop: !phone);
    await tester.pumpWidget(
      AutoSyncScope(
        manager: manager,
        incoming: incoming,
        news: news,
        home: homeOf(system),
        child: Device(
          phone: phone,
          child: MaterialApp(
            navigatorKey: navigator,
            theme: wordFont ? fit.inWordFont(theme) : theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: page,
          ),
        ),
      ),
    );
    await tester.pump();
  }
}

/// How well the words of the button at [where] stand out from its
/// fill, as the accessibility rules measure it: 1 (not at all) to 21.
double wordsOnButton(WidgetTester tester, Finder where) {
  final button = tester.widget<TextButton>(
    find.descendant(of: where, matching: find.byType(TextButton)),
  );
  final words = button.style!.foregroundColor!.resolve({})!;
  final fill = button.style!.backgroundColor!.resolve({})!;
  final a = words.computeLuminance();
  final b = fill.computeLuminance();
  return ((a > b ? a : b) + 0.05) / ((a > b ? b : a) + 0.05);
}
