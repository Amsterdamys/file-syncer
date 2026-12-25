import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/sync_manager.dart';
import 'package:screensync/src/sync_pages.dart';
import 'package:screensync/src/tide_page.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fit.dart' as fit;
import 'sync_fakes.dart';

Finder key(String name) => find.byKey(ValueKey(name));

const laptop = Peer(id: 'aaaaaaaaaaaaaa04', name: 'Windows laptop');
const oldPhone = Peer(id: 'aaaaaaaaaaaaaa05', name: 'Pixel 7');
const shots = '/storage/emulated/0/Pictures/Screenshots';

/// The pages of the folders this device copies from: the list, the
/// editor with its two choices and its devices, the review, and one
/// folder's details. The engine is a fake that remembers what a page
/// asked of it.
void main() {
  setUpAll(fit.loadWordFont);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.first);
    await tester.pump();
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  bool enabled(WidgetTester tester, String name) =>
      tester
          .widget<TextButton>(
            find.descendant(
              of: key(name),
              matching: find.byType(TextButton),
              matchRoot: true,
            ),
          )
          .onPressed !=
      null;

  /// The devices of the circle: two that are there and know auto-sync,
  /// one that is away, one that is there with a version from before.
  void devices(SyncBench bench) {
    bench.send
      ..found = [
        FoundDevice(
          peer: macbook,
          address: Uri.parse('https://192.168.1.2:8765'),
          syncs: true,
        ),
        FoundDevice(
          peer: ipad,
          address: Uri.parse('https://192.168.1.3:8765'),
          syncs: true,
        ),
        FoundDevice(
          peer: oldPhone,
          address: Uri.parse('https://192.168.1.5:8765'),
        ),
      ]
      ..rows = [
        DeviceChoice(
          SavedDevice(id: macbook.id, name: macbook.name),
          found: true,
          chosen: true,
          type: DeviceType.pc,
        ),
        DeviceChoice(
          SavedDevice(id: ipad.id, name: ipad.name),
          found: true,
          chosen: false,
          type: DeviceType.tablet,
        ),
        DeviceChoice(
          SavedDevice(id: laptop.id, name: laptop.name),
          found: false,
          chosen: false,
          lastSeen: DateTime(2026, 11, 29, 14, 48),
          type: DeviceType.pc,
        ),
        DeviceChoice(
          SavedDevice(id: oldPhone.id, name: oldPhone.name),
          found: true,
          chosen: false,
          type: DeviceType.phone,
        ),
      ];
  }

  Future<SyncBench> editor(
    WidgetTester tester, {
    On system = On.android,
    String? initial,
    List<SyncTarget> suggested = const [],
    void Function(SyncBench bench)? before,
  }) async {
    final bench = SyncBench(system);
    devices(bench);
    before?.call(bench);
    await bench.pump(
      tester,
      Navigator(
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                key: const ValueKey('open'),
                onPressed: () => setUpFolder(
                  context,
                  bench.app,
                  bench.send,
                  initialPath: initial,
                  suggested: suggested,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tap(tester, key('open'));
    return bench;
  }

  group('the editor', () {
    testWidgets('starts with no folder, nothing chosen and Review off; a '
        'folder brings real counts, and New files only is chosen', (
      tester,
    ) async {
      final bench = await editor(tester);
      expect(find.text('New auto-sync folder'), findsOneWidget);
      expect(find.text('Auto-sync folders'), findsNothing);
      expect(find.text('Choose folder'), findsOneWidget);
      expect(enabled(tester, 'sync-review'), isFalse);
      bench.app.fakeShell.nextSyncFolder = shots;
      await tap(tester, key('sync-folder'));
      expect(find.text('Screenshots'), findsOneWidget);
      expect(find.text('Pictures / Screenshots'), findsOneWidget);
      expect(find.text('Skip the 42 files already here.'), findsOneWidget);
      expect(
        find.text('Copy 42 files (86.0 MB) now and new files as they appear.'),
        findsOneWidget,
      );
      final chosen = tester.getSemantics(key('sync-scope-new'));
      expect(chosen.flagsCollection.isChecked.toString(), contains('isTrue'));
      // A folder alone is not enough: nobody would get it.
      expect(enabled(tester, 'sync-review'), isFalse);
      expect(find.text('Choose devices'), findsOneWidget);
      expect(
        find.text(
          'One-way copies, including subfolders. Each device approves once.',
        ),
        findsOneWidget,
      );
      // Nothing was made and nothing was sent by looking.
      expect(bench.manager.created, isNull);
      expect(bench.send.calls, isEmpty);
    });

    testWidgets('while Review is off a line over it says what is missing: '
        'the folder, then a device; nothing where the page says it already', (
      tester,
    ) async {
      const folder = 'Choose a folder to go on.';
      const device = 'Choose at least one device to go on.';
      final bench = await editor(tester);
      expect(find.text(folder), findsOneWidget);
      expect(
        tester.getRect(find.text(folder)).bottom,
        lessThanOrEqualTo(tester.getRect(key('sync-review')).top),
      );
      bench.app.fakeShell.nextSyncFolder = shots;
      await tap(tester, key('sync-folder'));
      expect(find.text(folder), findsNothing);
      expect(find.text(device), findsOneWidget);
    });

    testWidgets('with all of it chosen no line is missing anything', (
      tester,
    ) async {
      await editor(
        tester,
        initial: shots,
        suggested: [SyncTarget(macbook.id, macbook.name)],
      );
      expect(enabled(tester, 'sync-review'), isTrue);
      expect(key('sync-missing'), findsNothing);
    });

    testWidgets('a chooser that was closed changes nothing', (tester) async {
      final bench = await editor(tester, initial: shots);
      bench.app.fakeShell.nextSyncFolder = null;
      await tap(tester, key('sync-folder'));
      expect(find.text('Screenshots'), findsOneWidget);
      expect(bench.manager.calls.where((c) => c.startsWith('measure')), [
        'measure $shots',
      ]);
    });

    testWidgets('while the folder is counted it says so, and Review '
        'waits', (tester) async {
      final hold = Completer<void>();
      final bench = await editor(
        tester,
        suggested: [SyncTarget(macbook.id, macbook.name)],
        before: (bench) => bench.manager.measureHold = hold,
      );
      bench.app.fakeShell.nextSyncFolder = shots;
      await tester.tap(key('sync-folder'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Counting files…'), findsWidgets);
      expect(enabled(tester, 'sync-review'), isFalse);
      hold.complete();
      await tester.pumpAndSettle();
      expect(find.text('Counting files…'), findsNothing);
    });

    testWidgets('a folder that cannot be read is never shown as empty, '
        'and cannot be reviewed', (tester) async {
      final bench = await editor(
        tester,
        initial: shots,
        suggested: [SyncTarget(macbook.id, macbook.name)],
        before: (bench) =>
            bench.manager.measured = const SyncCount(0, 0, readable: false),
      );
      expect(
        find.text('This folder cannot be read. Choose another folder.'),
        findsOneWidget,
      );
      expect(find.textContaining('empty'), findsNothing);
      expect(find.textContaining('0 files'), findsNothing);
      expect(enabled(tester, 'sync-review'), isFalse);
      expect(bench.manager.created, isNull);
    });

    testWidgets('an empty folder that can be read is fine: it is for the '
        'files to come', (tester) async {
      await editor(
        tester,
        initial: shots,
        suggested: [SyncTarget(macbook.id, macbook.name)],
        before: (bench) => bench.manager.measured = const SyncCount(0, 0),
      );
      expect(find.text('The folder is empty now.'), findsOneWidget);
      expect(enabled(tester, 'sync-review'), isTrue);
    });

    testWidgets('a look that did not see all of the folder says so', (
      tester,
    ) async {
      await editor(
        tester,
        initial: shots,
        before: (bench) => bench.manager.measured = const SyncCount(
          40,
          80000000,
          complete: false,
        ),
      );
      expect(find.textContaining('could not be read'), findsOneWidget);
      expect(find.text('Skip the 40 files already here.'), findsOneWidget);
    });

    testWidgets('another folder starts over: New files only, no devices, '
        'a fresh count', (tester) async {
      final bench = await editor(
        tester,
        initial: shots,
        suggested: [SyncTarget(macbook.id, macbook.name)],
      );
      await tap(tester, key('sync-scope-all'));
      expect(enabled(tester, 'sync-review'), isTrue);
      expect(find.text('MacBook Pro'), findsOneWidget);
      bench.manager.measured = const SyncCount(7, 7000000);
      bench.app.fakeShell.nextSyncFolder = '/storage/emulated/0/DCIM/Camera';
      await tap(tester, key('sync-folder'));
      expect(find.text('Camera'), findsOneWidget);
      expect(find.text('Skip the 7 files already here.'), findsOneWidget);
      expect(
        tester
            .getSemantics(key('sync-scope-new'))
            .flagsCollection
            .isChecked
            .toString(),
        contains('isTrue'),
      );
      expect(find.text('MacBook Pro'), findsNothing);
      expect(find.text('Choose devices'), findsOneWidget);
      expect(enabled(tester, 'sync-review'), isFalse);
      // Switching the choice sent nothing either.
      expect(bench.manager.created, isNull);
      expect(bench.send.calls, isEmpty);
    });

    testWidgets('a folder that may not be a source says why', (tester) async {
      await editor(
        tester,
        initial: shots,
        suggested: [SyncTarget(macbook.id, macbook.name)],
        before: (bench) =>
            bench.manager.issues[shots] = SyncFolderIssue.overlapsReceiving,
      );
      expect(
        find.textContaining('saves received files in this folder'),
        findsOneWidget,
      );
      expect(enabled(tester, 'sync-review'), isFalse);
    });

    testWidgets('a folder that is set up already opens its details: no '
        'second rule for one folder', (tester) async {
      final bench = await editor(
        tester,
        before: (bench) => bench.manager.shown = [ruleView()],
      );
      bench.app.fakeShell.nextSyncFolder = shots;
      await tap(tester, key('sync-folder'));
      expect(key('sync-check'), findsOneWidget);
      expect(key('sync-review'), findsNothing);
      expect(bench.manager.created, isNull);
    });
  });

  group('Copy to', () {
    testWidgets('starts with nobody; devices that are away can be '
        'chosen; Done brings the choice back', (tester) async {
      await editor(tester, initial: shots);
      await tap(tester, key('sync-devices'));
      expect(find.text('Copy to'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      expect(find.text('Online'), findsNWidgets(2));
      expect(find.textContaining('Offline · '), findsOneWidget);
      await tap(tester, key('sync-device-${macbook.id}'));
      await tap(tester, key('sync-device-${laptop.id}'));
      expect(find.text('Done · 2 selected'), findsOneWidget);
      await tap(tester, key('sync-devices-done'));
      expect(find.text('MacBook Pro, Windows laptop'), findsOneWidget);
      expect(find.text('Change devices'), findsOneWidget);
      expect(enabled(tester, 'sync-review'), isTrue);
    });

    testWidgets('leaving without Done keeps what was chosen before', (
      tester,
    ) async {
      await editor(
        tester,
        initial: shots,
        suggested: [SyncTarget(macbook.id, macbook.name)],
      );
      await tap(tester, key('sync-devices'));
      await tap(tester, key('sync-device-${ipad.id}'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('MacBook Pro'), findsOneWidget);
      expect(find.textContaining('iPad'), findsNothing);
    });

    testWidgets('a device that does not know auto-sync needs an update '
        'and cannot be chosen', (tester) async {
      await editor(tester, initial: shots);
      await tap(tester, key('sync-devices'));
      expect(find.text('Needs an update'), findsOneWidget);
      await tap(tester, key('sync-device-${oldPhone.id}'));
      expect(find.text('Done'), findsOneWidget);
      expect(find.textContaining('selected'), findsNothing);
    });
  });

  group('Review auto-sync', () {
    Future<SyncBench> review(WidgetTester tester, {bool all = false}) async {
      final bench = await editor(
        tester,
        initial: shots,
        suggested: [
          SyncTarget(macbook.id, macbook.name),
          SyncTarget(laptop.id, laptop.name),
        ],
        before: (bench) {
          bench.send
            ..view = null
            ..folderOfDraft = shots;
        },
      );
      if (all) await tap(tester, key('sync-scope-all'));
      await tap(tester, key('sync-review'));
      return bench;
    }

    testWidgets('names the folder, every device, who is asked when it is '
        'back, and what comes first', (tester) async {
      await review(tester);
      expect(find.text('Review auto-sync'), findsOneWidget);
      expect(find.text('Screenshots'), findsOneWidget);
      expect(find.text('MacBook Pro'), findsOneWidget);
      expect(find.text('Windows laptop'), findsOneWidget);
      expect(find.text('When online'), findsOneWidget);
      expect(find.text('New files only'), findsOneWidget);
      expect(
        find.text('Files here before setup stay on this device.'),
        findsOneWidget,
      );
      expect(find.textContaining('Identical files are skipped'), findsOne);
      expect(find.textContaining('never removes a saved copy'), findsOne);
    });

    testWidgets('with the earlier files it says how many go first, '
        'counted again', (tester) async {
      await review(tester, all: true);
      expect(
        find.text('42 files (86.0 MB) copy first, then new files.'),
        findsOneWidget,
      );
    });

    testWidgets('Cancel goes back to the editor as it was; nothing is '
        'made and nothing is sent', (tester) async {
      final bench = await review(tester, all: true);
      await tap(tester, key('sync-cancel'));
      expect(key('sync-review'), findsOneWidget);
      expect(find.text('MacBook Pro, Windows laptop'), findsOneWidget);
      expect(bench.manager.created, isNull);
      expect(bench.manager.calls, isNot(contains('createRule')));
      expect(bench.send.calls, isEmpty);
    });

    testWidgets('Start auto-sync makes the rule for that folder, that '
        'choice and those devices, and shows it; the list that was '
        'reviewed for sending is not sent', (tester) async {
      final bench = await review(tester, all: true);
      await tap(tester, key('sync-start'));
      final made = bench.manager.created!;
      expect(made.path, shots);
      expect(made.scope, SyncScope.all);
      expect(made.destinations.map((d) => d.id), [macbook.id, laptop.id]);
      expect(made.destinations.map((d) => d.name), [
        'MacBook Pro',
        'Windows laptop',
      ]);
      // The folder's own page, with each device still asked.
      expect(key('sync-check'), findsOneWidget);
      expect(find.text('Waiting for approval'), findsNWidgets(2));
      expect(bench.send.calls, isEmpty);
      expect(bench.send.sentFiles, isEmpty);
    });

    testWidgets('a rule that could not be made says why and stays', (
      tester,
    ) async {
      final bench = await review(tester);
      bench.manager.refuses = SyncFolderIssue.unreadable;
      await tap(tester, key('sync-start'));
      expect(
        find.text('This folder cannot be read. Choose another folder.'),
        findsOneWidget,
      );
      expect(key('sync-start'), findsOneWidget);
    });
  });

  group('the list', () {
    Future<SyncBench> list(
      WidgetTester tester, {
      void Function(SyncBench bench)? before,
    }) async {
      final bench = SyncBench(On.android);
      devices(bench);
      bench.manager.shown = [
        ruleView(),
        ruleView(
          id: ruleB,
          name: 'Projects',
          parent: '/storage/emulated/0/Documents',
          paused: true,
          destinations: [dest(macbook, state: SyncDestState.paused)],
        ),
      ];
      before?.call(bench);
      await bench.pump(
        tester,
        Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => SyncListPage(app: bench.app, send: bench.send),
          ),
        ),
      );
      return bench;
    }

    testWidgets('shows each folder with its devices and how it stands, '
        'and Add folder', (tester) async {
      final bench = await list(tester);
      expect(find.text('From Pixel 8'), findsOneWidget);
      expect(find.text('Screenshots'), findsOneWidget);
      expect(find.text('MacBook Pro, iPad'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Projects'), findsOneWidget);
      expect(find.text('Paused'), findsOneWidget);
      expect(bench.manager.watched, isTrue);
      await tap(tester, key('sync-add'));
      expect(key('sync-review'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, key('sync-rule-$ruleA'));
      expect(key('sync-check'), findsOneWidget);
      // The bar names what these pages belong to, wherever they were
      // opened from.
      expect(
        tester.widget<TidePage>(find.byType(TidePage).last).barTitle,
        'Auto-sync',
      );
      // The page of one folder is headed by its name, said once; its
      // card says where it is.
      expect(find.text('Screenshots').hitTestable(), findsOneWidget);
      expect(
        tester.widget<TidePage>(find.byType(TidePage).last).title,
        'Screenshots',
      );
      expect(find.text('Pictures / Screenshots'), findsOneWidget);
      expect(find.text('Auto-sync folders').hitTestable(), findsNothing);
    });

    testWidgets('with no folder yet it says in three steps what to do and '
        'what happens then, over the button that starts it', (tester) async {
      await list(tester, before: (bench) => bench.manager.shown = []);
      final steps = [
        'Choose a folder',
        'Choose your devices',
        'New files copy themselves',
      ];
      var last = 0.0;
      for (final step in steps) {
        final at = tester.getRect(find.text(step));
        expect(at.top, greaterThan(last), reason: step);
        last = at.bottom;
      }
      expect(find.text('Screenshots or the camera, for example.'), findsOne);
      expect(find.text('Each one is asked once.'), findsOneWidget);
      expect(
        find.text('Whenever both devices are on the same Wi\u2011Fi.'),
        findsOneWidget,
      );
      // The sign of what happens by itself turned once, and rests.
      expect(key('sync-turns'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
      await tap(tester, key('sync-add'));
      expect(key('sync-review'), findsOneWidget);
    });

    testWidgets('with a folder the steps are gone', (tester) async {
      await list(tester);
      expect(find.text('Choose your devices'), findsNothing);
    });

    testWidgets('leaving the pages tells the engine nobody is looking', (
      tester,
    ) async {
      final bench = await list(tester);
      await tester.pumpWidget(const SizedBox());
      expect(bench.manager.watched, isFalse);
    });

    testWidgets('folders that were lost with the database are said once', (
      tester,
    ) async {
      final bench = await list(
        tester,
        before: (bench) => bench.manager
          ..shown = []
          ..lost = true,
      );
      expect(find.text('Set your folders up again'), findsOneWidget);
      await tap(tester, key('sync-lost-ok'));
      expect(bench.manager.calls, contains('acknowledgeLoss'));
      expect(find.text('Set your folders up again'), findsNothing);
    });

    testWidgets('a database that failed puts auto-sync on hold, with a '
        'way to try again', (tester) async {
      final bench = await list(
        tester,
        before: (bench) => bench.manager.onHold = true,
      );
      expect(find.text('Auto-sync is on hold'), findsOneWidget);
      await tap(tester, key('sync-recover'));
      expect(bench.manager.calls, contains('recover'));
      expect(find.text('Auto-sync is on hold'), findsNothing);
    });
  });

  group('a folder\'s details', () {
    Future<SyncBench> details(
      WidgetTester tester,
      SyncRuleView rule, {
      On system = On.android,
      void Function(SyncBench bench)? before,
    }) async {
      final bench = SyncBench(system);
      devices(bench);
      bench.manager.shown = [rule];
      before?.call(bench);
      await bench.pump(
        tester,
        Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) =>
                SyncRulePage(app: bench.app, send: bench.send, rule: rule.id),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return bench;
    }

    testWidgets('caught up: the folder, the last local check, what is '
        'copied, and each device with what it saved', (tester) async {
      await details(
        tester,
        ruleView(destinations: [dest(macbook), dest(ipad, matched: 3)]),
      );
      expect(find.text('Screenshots'), findsOneWidget);
      expect(find.text('Pictures / Screenshots'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Last checked just now'), findsOneWidget);
      expect(find.text('New files only'), findsOneWidget);
      expect(find.text('From the day you started auto-sync.'), findsOneWidget);
      expect(find.text('Up to date'), findsNWidgets(2));
      expect(find.text('5 files saved'), findsOneWidget);
      // What it saved and what it had already are said apart.
      expect(find.text('5 files saved · 3 already there'), findsOneWidget);
      expect(find.text('All connected devices are up to date'), findsOneWidget);
    });

    testWidgets('each state of a device has its words', (tester) async {
      final cases = <(SyncDestinationView, String, String)>[
        (
          dest(
            macbook,
            state: SyncDestState.waitingForApproval,
            needsApproval: true,
            saved: 0,
          ),
          'Pending',
          'Waiting for approval',
        ),
        (
          dest(
            macbook,
            state: SyncDestState.offline,
            reachable: false,
            needsApproval: true,
            saved: 0,
          ),
          'Offline',
          'Approve when online',
        ),
        (
          dest(
            macbook,
            state: SyncDestState.offline,
            reachable: false,
            pending: 2,
            saved: 3,
          ),
          'Offline',
          '2 files waiting',
        ),
        (
          dest(
            macbook,
            state: SyncDestState.copying,
            pending: 2,
            progress: const SyncProgressView(
              done: 0,
              count: 2,
              sent: 500,
              bytes: 1000,
            ),
          ),
          'Syncing',
          'Copying 2 files…',
        ),
        (
          dest(macbook, state: SyncDestState.waiting, pending: 1),
          'Waiting',
          '1 file waiting',
        ),
        (
          dest(macbook, state: SyncDestState.checking),
          'Checking',
          'Looking into the folder…',
        ),
        (
          dest(macbook, state: SyncDestState.paused, pending: 1),
          'Paused',
          '1 file waiting',
        ),
        (
          dest(macbook, state: SyncDestState.declined, saved: 0),
          'Declined',
          'Declined there',
        ),
        (
          dest(macbook, state: SyncDestState.stopped),
          'Stopped',
          'Receiving stopped there',
        ),
        (
          dest(macbook, state: SyncDestState.needsUpdate, saved: 0),
          'Needs an update',
          'Auto-sync starts there once it is updated.',
        ),
        (
          dest(macbook, state: SyncDestState.receiverFull, pending: 2),
          'Storage full',
          '2 files waiting',
        ),
        (
          dest(macbook, state: SyncDestState.sourceLost),
          'Paused',
          'Checks stopped',
        ),
      ];
      for (final (device, mark, line) in cases) {
        await details(
          tester,
          ruleView(
            paused: device.state == SyncDestState.paused,
            state: device.state == SyncDestState.sourceLost
                ? SyncRuleState.sourceNoAccess
                : null,
            destinations: [device],
          ),
        );
        final row = key('sync-dest-${macbook.id}');
        expect(
          find.descendant(of: row, matching: find.text(mark)),
          findsOneWidget,
          reason: '${device.state}: $mark',
        );
        expect(
          find.descendant(of: row, matching: find.text(line)),
          findsOneWidget,
          reason: '${device.state}: $line',
        );
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('what needs the user is said under the devices', (
      tester,
    ) async {
      Future<void> shows(SyncRuleView rule, String title) async {
        await details(tester, rule);
        expect(find.text(title), findsOneWidget, reason: title);
        await tester.pumpWidget(const SizedBox());
      }

      await shows(
        ruleView(
          destinations: [
            dest(
              macbook,
              state: SyncDestState.waitingForApproval,
              needsApproval: true,
            ),
          ],
        ),
        'Approve on MacBook Pro',
      );
      await shows(
        ruleView(
          destinations: [
            dest(macbook, state: SyncDestState.receiverFull, pending: 2),
            dest(ipad),
          ],
        ),
        'Free up space on MacBook Pro',
      );
      await shows(
        ruleView(
          destinations: [dest(macbook, state: SyncDestState.needsUpdate)],
        ),
        'Update File Syncer on MacBook Pro',
      );
      await shows(
        ruleView(destinations: [dest(macbook, state: SyncDestState.declined)]),
        'MacBook Pro declined this folder',
      );
      await shows(
        ruleView(
          paused: true,
          destinations: [dest(macbook, state: SyncDestState.paused)],
        ),
        'Auto-sync is paused',
      );
      await shows(
        ruleView(
          state: SyncRuleState.sourceNoAccess,
          destinations: [dest(macbook, state: SyncDestState.sourceLost)],
        ),
        'Folder access lost',
      );
      await shows(
        ruleView(
          state: SyncRuleState.sourceGone,
          destinations: [dest(macbook, state: SyncDestState.sourceLost)],
        ),
        'Folder not found',
      );
    });

    testWidgets('Pause pauses, Resume resumes, Check now checks', (
      tester,
    ) async {
      final bench = await details(tester, ruleView());
      await tap(tester, key('sync-check'));
      expect(bench.manager.calls, contains('checkNow $ruleA'));
      await tap(tester, key('sync-pause'));
      expect(bench.manager.calls, contains('pause $ruleA'));
      expect(find.text('Auto-sync is paused'), findsOneWidget);
      expect(key('sync-pause'), findsNothing);
      await tap(tester, key('sync-resume'));
      expect(bench.manager.calls, contains('resume $ruleA'));
    });

    testWidgets('the button that stops says what it stops, as the '
        'question after it does', (tester) async {
      await details(tester, ruleView());
      expect(
        find.descendant(of: key('sync-stop'), matching: find.text('Stop sync')),
        findsOneWidget,
      );
    });

    testWidgets('Stop asks first: Cancel stops nothing; Stop sync ends '
        'the rule and says that saved files stay', (tester) async {
      final bench = await details(tester, ruleView());
      await tap(tester, key('sync-stop'));
      expect(find.text('Stop auto-sync?'), findsOneWidget);
      expect(find.text('New files will stay here'), findsOneWidget);
      await tap(tester, key('sync-stop-cancel'));
      expect(bench.manager.calls, isNot(contains('stopRule $ruleA')));
      await tap(tester, key('sync-stop'));
      await tap(tester, key('sync-stop-confirm'));
      expect(bench.manager.calls, contains('stopRule $ruleA'));
      expect(find.text('Auto-sync stopped'), findsOneWidget);
      expect(
        find.text('Files already saved on your devices stay in place.'),
        findsOneWidget,
      );
      await tap(tester, key('sync-set-up'));
      expect(key('sync-review'), findsOneWidget);
    });

    testWidgets('Include existing files shows the count for each device '
        'first, and includes them on Include N files only', (tester) async {
      final bench = await details(
        tester,
        ruleView(),
        before: (bench) => bench.manager.existing = {
          macbook.id: const SyncCount(42, 86000000),
          ipad.id: const SyncCount(40, 80000000),
        },
      );
      expect(find.text('Include existing files'), findsOneWidget);
      expect(find.text('42 files · 86.0 MB · One time'), findsOneWidget);
      await tap(tester, key('sync-include'));
      expect(find.text('Include existing files?'), findsOneWidget);
      expect(find.text('42 existing files · 86.0 MB'), findsOneWidget);
      // The counts differ: each device has its own.
      expect(find.text('42 files · 86.0 MB'), findsOneWidget);
      expect(find.text('40 files · 80.0 MB'), findsOneWidget);
      await tap(tester, key('sync-include-cancel'));
      expect(bench.manager.calls, isNot(contains('includeExisting $ruleA')));
      await tap(tester, key('sync-include'));
      await tap(tester, key('sync-include-confirm'));
      expect(bench.manager.calls, contains('includeExisting $ruleA'));
      expect(key('sync-check'), findsOneWidget);
    });

    testWidgets('with no earlier file left there is nothing to include', (
      tester,
    ) async {
      await details(tester, ruleView());
      expect(find.text('Include existing files'), findsNothing);
    });

    testWidgets('a device that said no can be asked again, and any '
        'device can be taken out, after a question', (tester) async {
      final bench = await details(
        tester,
        ruleView(
          destinations: [
            dest(macbook, state: SyncDestState.declined),
            dest(ipad),
          ],
        ),
      );
      await tap(tester, key('sync-dest-${macbook.id}'));
      await tap(tester, key('sync-dest-ask'));
      expect(bench.manager.calls, contains('askAgain $ruleA ${macbook.id}'));
      await tap(tester, key('sync-dest-${ipad.id}'));
      expect(key('sync-dest-ask'), findsNothing);
      await tap(tester, key('sync-dest-remove'));
      expect(find.text('Stop copying to iPad?'), findsOneWidget);
      await tap(tester, find.text('Stop copying'));
      expect(
        bench.manager.calls,
        contains('removeDestination $ruleA ${ipad.id}'),
      );
    });

    testWidgets('a device can be added: only those that are not in the '
        'rule are offered', (tester) async {
      final bench = await details(
        tester,
        ruleView(destinations: [dest(macbook)]),
      );
      await tap(tester, key('sync-add-device'));
      expect(key('sync-device-${macbook.id}'), findsNothing);
      await tap(tester, key('sync-device-${ipad.id}'));
      await tap(tester, key('sync-devices-done'));
      expect(bench.manager.calls, contains('addDestination $ruleA ${ipad.id}'));
    });

    testWidgets('Choose folder again takes the same folder, and says so '
        'when another one was chosen', (tester) async {
      final bench = await details(
        tester,
        ruleView(
          state: SyncRuleState.sourceNoAccess,
          destinations: [dest(macbook, state: SyncDestState.sourceLost)],
        ),
      );
      expect(key('sync-pause'), findsNothing);
      bench.app.fakeShell.nextSyncFolder = shots;
      await tap(tester, key('sync-choose-again'));
      expect(bench.manager.calls, contains('folderChosenAgain $ruleA $shots'));
      bench.manager.chosenAgain = SyncFolderIssue.anotherFolder;
      await tap(tester, key('sync-choose-again'));
      expect(
        find.text('That is another folder. Choose Screenshots again.'),
        findsOneWidget,
      );
    });

    testWidgets('a folder that had files and lists none says so, with what '
        'to try, Check now, and a way to say that it is empty', (tester) async {
      final bench = await details(
        tester,
        ruleView(
          state: SyncRuleState.sourceEmpty,
          destinations: [dest(macbook, state: SyncDestState.sourceLost)],
        ),
      );
      expect(find.text('Needs attention'), findsOneWidget);
      expect(find.text('Up to date'), findsNothing);
      expect(find.text('No files found in this folder'), findsOneWidget);
      expect(
        find.text(
          'There were files here before. If they are still there, restart '
          'this phone, then tap Check now.',
        ),
        findsOneWidget,
      );
      expect(key('sync-choose-again'), findsNothing);
      await tap(tester, key('sync-check'));
      expect(bench.manager.calls, contains('checkNow $ruleA'));
      await tap(tester, key('sync-folder-empty'));
      expect(bench.manager.calls, contains('folderIsEmpty $ruleA'));
    });

    testWidgets('Try again for a device that is full checks once more', (
      tester,
    ) async {
      final bench = await details(
        tester,
        ruleView(
          destinations: [
            dest(macbook, state: SyncDestState.receiverFull, pending: 2),
          ],
        ),
      );
      await tap(tester, key('sync-try-again'));
      expect(bench.manager.calls, contains('checkNow $ruleA'));
    });

    testWidgets('a phone that does not run in the background says to '
        'open File Syncer to catch up', (tester) async {
      await details(
        tester,
        ruleView(),
        before: (bench) =>
            bench.app.current = bench.app.current.copyWith(background: false),
      );
      expect(find.text('Open File Syncer to catch up'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await details(tester, ruleView(), system: On.mac);
      expect(find.text('Open File Syncer to catch up'), findsNothing);
    });
  });

  group('every page holds, small and large, light and dark, in three '
      'languages', () {
    const cases = [
      (On.android, smallPhone, 1.0),
      (On.android, phoneSize, 2.0),
      (On.android, smallPhone, 2.0),
      (On.mac, deskSize, 1.0),
      (On.windows, smallDesk, 2.0),
    ];

    Future<void> check(
      WidgetTester tester,
      String what,
      Size size,
      List<String> controls,
    ) async {
      expect(tester.takeException(), isNull, reason: what);
      fit.wordsWhole(tester, what, names: const ['Projects', 'Screenshots']);
      for (final control in controls) {
        await fit.reachable(tester, key(control), size, '$what: $control');
      }
    }

    for (final lang in ['en', 'ru', 'sr']) {
      for (final (system, size, scale) in cases) {
        for (final brightness in Brightness.values) {
          final name =
              '$lang on ${system.name} at ${size.width.round()} '
              '×$scale ${brightness.name}';
          final path = system == On.android
              ? shots
              : system == On.mac
              ? '/Users/me/Pictures/Screenshots'
              : r'C:\Users\me\Pictures\Screenshots';

          Future<SyncBench> open(
            WidgetTester tester,
            Widget Function(SyncBench bench) page, {
            void Function(SyncBench bench)? before,
          }) async {
            final bench = SyncBench(system, lang: lang);
            devices(bench);
            before?.call(bench);
            await bench.pump(
              tester,
              Navigator(
                onGenerateRoute: (_) =>
                    MaterialPageRoute<void>(builder: (_) => page(bench)),
              ),
              size: size,
              textScale: scale,
              brightness: brightness,
              wordFont: true,
            );
            await tester.pumpAndSettle();
            return bench;
          }

          testWidgets('the list, $name', (tester) async {
            await open(
              tester,
              (bench) => SyncListPage(app: bench.app, send: bench.send),
              before: (bench) => bench.manager.shown = [
                ruleView(),
                ruleView(
                  id: ruleB,
                  name: 'Projects',
                  paused: true,
                  destinations: [dest(macbook, state: SyncDestState.paused)],
                ),
              ],
            );
            await check(tester, 'list $name', size, [
              'sync-rule-$ruleA',
              'sync-rule-$ruleB',
              'sync-add',
            ]);
          });

          testWidgets('the editor, its devices and its review, $name', (
            tester,
          ) async {
            await open(
              tester,
              (bench) => SyncEditorPage(
                app: bench.app,
                send: bench.send,
                initialPath: path,
                suggested: [
                  SyncTarget(macbook.id, macbook.name),
                  SyncTarget(laptop.id, laptop.name),
                ],
              ),
            );
            await check(tester, 'editor $name', size, [
              'sync-folder',
              'sync-scope-new',
              'sync-scope-all',
              'sync-devices',
              'sync-review',
            ]);
            await tap(tester, key('sync-devices'));
            await check(tester, 'devices $name', size, [
              'sync-device-${macbook.id}',
              'sync-device-${ipad.id}',
              'sync-device-${laptop.id}',
              'sync-devices-done',
            ]);
            await tap(tester, key('sync-devices-done'));
            await tap(tester, key('sync-scope-all'));
            await tap(tester, key('sync-review'));
            await check(tester, 'review $name', size, [
              'sync-start',
              'sync-cancel',
            ]);
          });

          testWidgets('the details, the earlier files and the stop, $name', (
            tester,
          ) async {
            await open(
              tester,
              (bench) =>
                  SyncRulePage(app: bench.app, send: bench.send, rule: ruleA),
              before: (bench) {
                bench.manager
                  ..shown = [
                    ruleView(
                      destinations: [
                        dest(macbook),
                        dest(
                          ipad,
                          state: SyncDestState.copying,
                          pending: 2,
                          progress: const SyncProgressView(
                            done: 0,
                            count: 2,
                            sent: 500,
                            bytes: 1000,
                          ),
                        ),
                        dest(
                          laptop,
                          state: SyncDestState.declined,
                          earlierDeclined: true,
                        ),
                      ],
                    ),
                  ]
                  ..existing = {
                    macbook.id: const SyncCount(42, 86000000),
                    ipad.id: const SyncCount(40, 80000000),
                  };
              },
            );
            await check(tester, 'details $name', size, [
              'sync-check',
              'sync-include',
              'sync-dest-${macbook.id}',
              'sync-dest-${ipad.id}',
              'sync-add-device',
              'sync-pause',
              'sync-stop',
            ]);
            await tap(tester, key('sync-include'));
            await check(tester, 'include $name', size, [
              'sync-include-confirm',
              'sync-include-cancel',
            ]);
            await tap(tester, key('sync-include-cancel'));
            await tap(tester, key('sync-dest-${laptop.id}'));
            await check(tester, 'device $name', size, [
              'sync-dest-ask',
              'sync-dest-remove',
            ]);
            await tester.pageBack();
            await tester.pumpAndSettle();
            await tap(tester, key('sync-stop'));
            await check(tester, 'stop $name', size, [
              'sync-stop-confirm',
              'sync-stop-cancel',
            ]);
            // White words on the red that stops for good: readable.
            expect(
              wordsOnButton(tester, key('sync-stop-confirm')),
              greaterThanOrEqualTo(4.5),
              reason: 'stop $name',
            );
            await tap(tester, key('sync-stop-confirm'));
            await check(tester, 'stopped $name', size, ['sync-set-up']);
          });

          testWidgets('what needs the user, $name', (tester) async {
            for (final rule in [
              for (final state in [
                SyncRuleState.sourceNoAccess,
                SyncRuleState.sourceEmpty,
              ])
                ruleView(
                  state: state,
                  destinations: [
                    dest(macbook, state: SyncDestState.sourceLost),
                    dest(ipad, state: SyncDestState.sourceLost),
                  ],
                ),
              ruleView(
                scanIncomplete: true,
                destinations: [
                  dest(macbook, state: SyncDestState.receiverFull, pending: 2),
                  dest(
                    ipad,
                    state: SyncDestState.waitingForApproval,
                    needsApproval: true,
                  ),
                ],
              ),
              ruleView(
                paused: true,
                destinations: [
                  dest(macbook, state: SyncDestState.paused, pending: 1),
                  dest(
                    ipad,
                    state: SyncDestState.offline,
                    reachable: false,
                    needsApproval: true,
                  ),
                ],
              ),
              ruleView(
                destinations: [
                  dest(macbook, state: SyncDestState.needsUpdate),
                  dest(ipad, state: SyncDestState.stopped),
                ],
              ),
            ]) {
              final bench = await open(
                tester,
                (bench) =>
                    SyncRulePage(app: bench.app, send: bench.send, rule: ruleA),
                before: (bench) {
                  bench.manager.shown = [rule];
                  bench.app.current = bench.app.current.copyWith(
                    background: false,
                  );
                },
              );
              await check(tester, '${rule.state} $name', size, [
                'sync-stop',
                if (rule.state == SyncRuleState.sourceNoAccess)
                  'sync-choose-again',
                if (rule.state == SyncRuleState.paused) 'sync-resume',
              ]);
              expect(bench.manager.watched, isTrue);
              await tester.pumpWidget(const SizedBox());
            }
          });
        }
      }
    }
  });
}
