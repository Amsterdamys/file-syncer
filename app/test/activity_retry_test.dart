import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity.dart';
import 'package:screensync/src/activity_page.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/duplicate_check.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/review_page.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync_protocol/protocol.dart';

import 'activity_samples.dart';
import 'fakes.dart';

/// Sending again from the history: what a record offers, and that it
/// only ever opens the review.
void main() {
  late FakeApp app;
  late FakeSend send;
  late History history;

  FoundDevice found(ActivityPeer peer) => FoundDevice(
    peer: Peer(id: peer.id, name: peer.name),
    address: Uri.parse('https://10.0.0.9:8765'),
    checks: true,
  );

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
    history = History();
    app.activity = history.activity;
    // Both are devices of the user's, and both are there.
    for (final peer in [mac, pad]) {
      app.sawDevice(Peer(id: peer.id, name: peer.name));
    }
    send.found = [found(mac), found(pad)];
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(396, 1700),
    bool phone = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          theme: appTheme(Brightness.light, desktop: !phone),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => ActivityScreen.open(
                    context,
                    app,
                    send,
                    home: '/Users/me',
                  ),
                  child: const Text('home'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('home'));
    await tester.pumpAndSettle();
  }

  int idOf(String name) => history.activity
      .page(limit: 500)!
      .ops
      .firstWhere(
        (op) => history.activity.files(op.id).any((f) => f.name == name),
      )
      .id;

  Future<void> openCard(WidgetTester tester, String name) async {
    await tester.tap(find.byKey(ValueKey('activity-op-${idOf(name)}')));
    await tester.pumpAndSettle();
  }

  final at = DateTime.utc(2026, 12, 15, 9);
  const docs = '/Users/me/Documents';
  const retry = ValueKey('activity-retry');

  /// The design's Weekend: six files, one delivered and five stopped.
  void weekend({List<ActivityPeer> peers = const [mac]}) {
    const names = ['a.jpg', 'b.jpg', 'c.jpg', 'd.jpg', 'e.jpg', 'f.jpg'];
    history.onDisk.addAll({for (final name in names) '$docs/Weekend/$name'});
    final draft = transfer(
      'weekend',
      at,
      kind: ActivityKind.folder,
      folder: 'Weekend',
      names: names,
      peers: peers,
      dir: '$docs/Weekend',
      outcome: (name, _) =>
          name == 'a.jpg' ? ActivityOutcome.delivered : ActivityOutcome.stopped,
    );
    history.add(
      ActivityDraft(
        key: draft.key,
        at: draft.at,
        direction: draft.direction,
        kind: draft.kind,
        folder: draft.folder,
        outcomes: draft.outcomes,
        files: [
          for (final file in draft.files)
            ActivityDraftFile(
              item: file.item,
              place: file.place,
              name: file.name,
              folder: 'Weekend',
              bytes: file.bytes,
              localName: file.localName,
              localPath: file.localPath,
            ),
        ],
      ),
    );
  }

  void failed(
    ActivityOutcome outcome, {
    ActivityDirection direction = ActivityDirection.sent,
    ActivityKind kind = ActivityKind.files,
  }) {
    history.onDisk.add('$docs/Draft cover.pdf');
    history.add(
      transfer(
        'failed',
        at,
        direction: direction,
        kind: kind,
        names: kind == ActivityKind.text ? const [] : ['Draft cover.pdf'],
        dir: direction == ActivityDirection.sent ? docs : null,
        outcome: (_, _) => outcome,
      ),
    );
  }

  group('a file that reached one of two devices', () {
    testWidgets('Retry for iPad only opens the review for that device and '
        'that file, with the record it tries again; nothing is sent', (
      tester,
    ) async {
      seed(history);
      await pump(tester);
      await openCard(tester, 'Studio notes.docx');
      expect(find.text('Retry for iPad only'), findsOneWidget);
      expect(
        find.text(
          'MacBook Pro received the file. Only iPad needs another attempt.',
        ),
        findsOneWidget,
      );
      // Opening the file is no longer the one thing to do.
      expect(find.text('View original'), findsOneWidget);
      await tester.tap(find.byKey(retry));
      await tester.pumpAndSettle();
      expect(send.preparedTo!.map((d) => d.id), ['pad-1']);
      expect(send.preparedTo!.single.address, isNotNull);
      expect(send.prepared.map((f) => f.file.path), [
        '$docs/Studio notes.docx',
      ]);
      expect(send.preparedRetryOf, idOf('Studio notes.docx'));
      expect(send.calls.where((c) => c.startsWith('send')), isEmpty);
      expect(app.settings.targets, isEmpty);
      // The record is as it was.
      expect(find.text('Retry for iPad only'), findsOneWidget);
    });

    testWidgets('while iPad is away the record says so; when it is back '
        'it says who needs another attempt, and nothing was sent', (
      tester,
    ) async {
      seed(history);
      send.found = [found(mac)];
      await pump(tester);
      await openCard(tester, 'Studio notes.docx');
      expect(
        find.text('iPad is offline. Reconnect it to retry.'),
        findsOneWidget,
      );
      send.set(devices: [found(mac), found(pad)]);
      await tester.pumpAndSettle();
      expect(
        find.text('iPad is offline. Reconnect it to retry.'),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('activity-only')), findsOneWidget);
      expect(send.calls.where((c) => c.startsWith('prepare')), isEmpty);
    });

    testWidgets('a device that was forgotten gets no retry', (tester) async {
      seed(history);
      // Another circle's history would not be shown at all: here the
      // device alone is unknown.
      final other = ActivityPeer('gone-1', 'Old phone');
      history.onDisk.add('$docs/Plan.pdf');
      history.add(
        transfer(
          'forgot',
          at,
          peers: [mac, other],
          names: ['Plan.pdf'],
          dir: docs,
          outcome: (_, peer) =>
              peer == mac ? ActivityOutcome.delivered : ActivityOutcome.notSent,
        ),
      );
      await pump(tester);
      await openCard(tester, 'Plan.pdf');
      expect(find.byKey(retry), findsNothing);
      expect(find.byKey(const ValueKey('activity-forgotten')), findsOneWidget);
      expect(find.textContaining('Old phone is no longer'), findsOneWidget);
    });
  });

  group('not sent, declined, stopped', () {
    for (final outcome in [
      ActivityOutcome.notSent,
      ActivityOutcome.declined,
      ActivityOutcome.stopped,
    ]) {
      testWidgets('${outcome.name}: Send again opens the review for the '
          'same device', (tester) async {
        failed(outcome);
        await pump(tester);
        await openCard(tester, 'Draft cover.pdf');
        expect(find.text('Send again'), findsOneWidget);
        expect(
          find.text(
            'Sending stopped before delivery. You can start a new transfer.',
          ),
          outcome == ActivityOutcome.stopped ? findsOneWidget : findsNothing,
        );
        // Who said no is named; a device that did not answer has not.
        expect(
          find.text(
            'MacBook Pro declined this transfer. Nothing was saved there.',
          ),
          outcome == ActivityOutcome.declined ? findsOneWidget : findsNothing,
        );
        await tester.tap(find.byKey(retry));
        await tester.pumpAndSettle();
        expect(send.preparedTo!.map((d) => d.id), ['mac-1']);
        expect(send.preparedRetryOf, idOf('Draft cover.pdf'));
      });
    }

    testWidgets('what did not arrive here has no retry: only what to ask '
        'the sender', (tester) async {
      failed(ActivityOutcome.notSaved, direction: ActivityDirection.received);
      await pump(tester);
      await openCard(tester, 'Draft cover.pdf');
      expect(find.byKey(retry), findsNothing);
      expect(find.text('Send again'), findsNothing);
      expect(find.textContaining('Ask the sender'), findsOneWidget);
    });

    testWidgets('a request declined here has no retry', (tester) async {
      failed(ActivityOutcome.declined, direction: ActivityDirection.received);
      await pump(tester);
      await openCard(tester, 'Draft cover.pdf');
      expect(find.byKey(retry), findsNothing);
    });

    testWidgets('a text that did not arrive has no retry: nothing of it is '
        'kept', (tester) async {
      history.add(
        transfer(
          'text',
          at,
          kind: ActivityKind.text,
          outcome: (_, _) => ActivityOutcome.notSent,
        ),
      );
      await pump(tester);
      await tester.tap(find.byKey(ValueKey('activity-op-1')));
      await tester.pumpAndSettle();
      expect(find.text('Text details'), findsOneWidget);
      expect(find.byKey(retry), findsNothing);
    });

    testWidgets('a stopped transfer: Retry 5 unfinished files lists the '
        'five, in their folder, and not the one that was delivered', (
      tester,
    ) async {
      weekend();
      await pump(tester);
      await tester.tap(find.text('b.jpg'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('activity-view-all')));
      await tester.pumpAndSettle();
      expect(find.text('Retry 5 unfinished files'), findsOneWidget);
      await tester.tap(find.byKey(retry).last);
      await tester.pumpAndSettle();
      expect(send.prepared.map((f) => f.file.path), [
        for (final name in ['b', 'c', 'd', 'e', 'f']) '$docs/Weekend/$name.jpg',
      ]);
      expect(send.prepared.map((f) => f.folder).toSet(), {'Weekend'});
      expect(send.preparedTo!.map((d) => d.id), ['mac-1']);
    });

    testWidgets('a file that was delivered in a stopped transfer offers no '
        'retry of its own', (tester) async {
      weekend();
      await pump(tester);
      await tester.tap(find.text('a.jpg'));
      await tester.pumpAndSettle();
      expect(find.byKey(retry), findsNothing);
    });

    testWidgets('originals that went are left out of the retry of a '
        'transfer, and it says how many', (tester) async {
      weekend();
      history.onDisk.remove('$docs/Weekend/c.jpg');
      await pump(tester);
      await tester.tap(find.text('b.jpg'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('activity-view-all')));
      await tester.pumpAndSettle();
      expect(find.text('Retry 4 unfinished files'), findsOneWidget);
      expect(find.byKey(const ValueKey('activity-left-out')), findsOneWidget);
    });
  });

  group('an original that is gone', () {
    testWidgets('Choose original again opens the chooser; closing it '
        'changes nothing', (tester) async {
      seed(history);
      history.onDisk.remove('$docs/Studio notes.docx');
      await pump(tester);
      await openCard(tester, 'Studio notes.docx');
      expect(find.text('Original unavailable'), findsOneWidget);
      expect(find.byKey(retry), findsNothing);
      await tester.tap(find.text('Choose original again'));
      await tester.pumpAndSettle();
      expect(app.fakeShell.calls, contains('chooseFiles'));
      expect(send.calls.where((c) => c.startsWith('prepare')), isEmpty);
      expect(find.text('Original unavailable'), findsOneWidget);
    });

    testWidgets('what is chosen goes to the review under its own name, for '
        'the device that misses the file', (tester) async {
      seed(history);
      history.onDisk.remove('$docs/Studio notes.docx');
      app.fakeShell.nextFiles = [
        PickedFile(File('/Users/me/Desktop/New.docx')),
      ];
      await pump(tester);
      await openCard(tester, 'Studio notes.docx');
      await tester.tap(find.text('Choose original again'));
      await tester.pumpAndSettle();
      expect(send.prepared.single.file.path, '/Users/me/Desktop/New.docx');
      expect(send.preparedTo!.map((d) => d.id), ['pad-1']);
      expect(send.preparedRetryOf, idOf('Studio notes.docx'));
    });

    testWidgets('it went after the record was drawn: the tap opens no '
        'review, and the record says the original is unavailable', (
      tester,
    ) async {
      seed(history);
      await pump(tester);
      await openCard(tester, 'Studio notes.docx');
      history.onDisk.remove('$docs/Studio notes.docx');
      await tester.tap(find.byKey(retry));
      await tester.pumpAndSettle();
      expect(send.calls.where((c) => c.startsWith('prepare')), isEmpty);
      expect(find.text('Original unavailable'), findsOneWidget);
      expect(find.text('Choose original again'), findsOneWidget);
    });
  });

  group('the review page of a retry', () {
    Future<void> review(WidgetTester tester, SendView view) async {
      tester.view.physicalSize = const Size(396, 1700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      send.view = view;
      await tester.pumpWidget(
        Device(
          phone: true,
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            home: SendPage(app: app, send: send),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    SendView of(DeviceCheckState state, {List<String> awaited = const []}) =>
        SendView(
          targets: const ['iPad'],
          files: const [FileView(name: 'Studio notes.docx', bytes: 128000)],
          phase: SendPhase.choosing,
          retryOf: idOf('Studio notes.docx'),
          awaited: awaited,
          draft: Object(),
          check: CheckView(
            devices: [
              DeviceCheckView(
                id: 'pad-1',
                name: 'iPad',
                state: state,
                findings: [
                  state == DeviceCheckState.done
                      ? const FileFinding(Finding.fresh)
                      : FileFinding.pending,
                ],
                sizes: const [128000],
                names: const ['Studio notes.docx'],
              ),
            ],
          ),
        );

    testWidgets('it says who gets the file and who has it, and its button '
        'is Send again', (tester) async {
      seed(history);
      await review(tester, of(DeviceCheckState.done));
      expect(
        find.text(
          'Only iPad will receive the file. MacBook Pro already has it.',
        ),
        findsOneWidget,
      );
      expect(find.text('Send again'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('review-send')));
      expect(send.calls, contains('confirmChecked'));
    });

    testWidgets('while iPad is away it says so once, promises no send to a '
        'device that is away, and Send again does nothing', (tester) async {
      seed(history);
      await review(
        tester,
        of(DeviceCheckState.offline, awaited: const ['iPad']),
      );
      expect(
        find.text('iPad is offline. You can send when it is back.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('We’ll check it when it connects'),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('review-send')));
      expect(send.calls.where((c) => c.startsWith('confirm')), isEmpty);
    });
  });

  group('the review of a retry', () {
    final s = FakeApp().strings;
    SendView view({List<String> awaited = const []}) => SendView(
      targets: const ['iPad'],
      files: const [],
      phase: SendPhase.choosing,
      retryOf: 4,
      awaited: awaited,
    );

    test('while its device is away Send again is off', () {
      final foot = ReviewFoot.of(view(awaited: const ['iPad']), s);
      expect(foot.ready, isFalse);
      expect(foot.label, 'Send again');
      expect(
        s.offlineNoSend(const ['iPad']),
        'iPad is offline. You can send when it is back.',
      );
    });
  });
}
