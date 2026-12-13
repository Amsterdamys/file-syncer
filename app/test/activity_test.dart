import 'dart:ui' show Tristate;

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'fit.dart' as fit;

void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakeSend send;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
  });
  tearDown(() => send.dispose());

  const files = [
    FileView(name: 'Itinerary.pdf', bytes: 2400000),
    FileView(name: 'Coast.jpg', bytes: 5800000),
  ];

  DeviceView row(
    String name,
    DeviceStage stage, {
    SendStage? step,
    Transfer? progress,
    SendResult? result,
    String Function(Strings s)? line,
  }) => DeviceView(
    name: name,
    stage: stage,
    step: step,
    progress: progress,
    result: result,
    line: line ?? (s) => s.deviceWaits,
  );

  SendResult lost(String name) => SendResult(
    end: SendEnd.connectionLost,
    kind: OfferKind.files,
    target: name,
    total: 3,
    sent: 1,
    failed: 0,
  );

  SendView view(
    List<DeviceView> rows, {
    SendPhase phase = SendPhase.underWay,
    OfferKind kind = OfferKind.files,
    bool ok = false,
    DateTime? ended,
  }) => SendView(
    targets: [for (final r in rows) r.name],
    files: files,
    phase: phase,
    devices: rows,
    kind: kind,
    ok: ok,
    ended: ended,
  );

  const live = Transfer(done: 25, total: 100);

  test('nothing yet: no card', () {
    expect(activityOf(app, send), isNull);
  });

  test('a send under way: heading, to whom, who has it, a bar named after '
      'the device, Stop sending', () {
    send.activeView = view([
      row('MacBook Pro', DeviceStage.sent),
      row(
        'iPad',
        DeviceStage.underWay,
        step: SendStage.sending,
        progress: live,
      ),
    ]);
    final a = activityOf(app, send)!;
    expect(a.title, 'Sending files');
    expect(a.subtitle, 'To iPad · Delivered — MacBook Pro');
    expect(a.tone, ActivityTone.live);
    expect(a.symbol, Symbol.send);
    expect(a.fraction, 0.25);
    expect(a.barLabel, 'iPad');
    expect(a.stopLabel, 'Stop sending');
    a.onStop!();
    expect(send.calls, contains('cancel'));
  });

  test('asked on the device: a waiting tone', () {
    send.activeView = view([
      row('iPad', DeviceStage.underWay, step: SendStage.asking),
    ]);
    final a = activityOf(app, send)!;
    expect(a.title, 'Waiting for approval');
    expect(a.tone, ActivityTone.wait);
    expect(a.symbol, Symbol.clock);
    expect(a.fraction, isNull);
  });

  test('sending comes before receiving, and its Stop stops only the '
      'send', () {
    app.set(receiving: 'Receiving 2 files from Pixel 8');
    send.activeView = view([
      row(
        'iPad',
        DeviceStage.underWay,
        step: SendStage.sending,
        progress: live,
      ),
    ]);
    final a = activityOf(app, send)!;
    expect(a.title, 'Sending files');
    a.onStop!();
    expect(send.calls, contains('cancel'));
    expect(app.calls, isNot(contains('cancelReceiving')));
  });

  test('receiving: from whom, a bar, Stop receiving', () {
    app
      ..arriving = const Transfer(done: 25, total: 100)
      ..set(receiving: 'Receiving 2 files from Pixel 8');
    final a = activityOf(app, send)!;
    expect(a.title, 'Receiving files');
    expect(a.subtitle, 'From Pixel 8');
    expect(a.barLabel, 'Pixel 8');
    expect(a.fraction, 0.25);
    expect(a.symbol, Symbol.download);
    expect(a.tone, ActivityTone.live);
    expect(a.stopLabel, 'Stop receiving');
    a.onStop!();
    expect(app.calls, contains('cancelReceiving'));
    a.onOpen!();
    expect(app.calls, contains('showArrival'));
  });

  test('a send and an arrival together: the card is the send\'s and its '
      'Stop stops only the send; when the send ends, the card is the '
      'arrival\'s and opens its page', () {
    app.set(receiving: 'Receiving 2 files from Pixel 8');
    send.activeView = view([
      row(
        'iPad',
        DeviceStage.underWay,
        step: SendStage.sending,
        progress: live,
      ),
    ]);
    var a = activityOf(app, send)!;
    expect(a.title, 'Sending files');
    a.onStop!();
    expect(send.calls, contains('cancel'));
    expect(app.calls, isNot(contains('cancelReceiving')));

    send.activeView = null;
    a = activityOf(app, send)!;
    expect(a.title, 'Receiving files');
    expect(a.subtitle, 'From Pixel 8');
    expect(a.stopLabel, 'Stop receiving');
    a.onStop!();
    expect(app.calls, contains('cancelReceiving'));
    a.onOpen!();
    expect(app.calls, contains('showArrival'));
  });

  Arrival ended({
    bool ok = true,
    bool stopped = false,
    int saved = 3,
    DateTime? at,
  }) => Arrival(
    from: 'Pixel 8',
    count: 3,
    bytes: 3000,
    over: true,
    ok: ok,
    stopped: stopped,
    saved: saved,
    ended: at ?? DateTime(2026, 11, 29, 14),
    files: files,
  );

  test('the last arrival: Files saved, from whom, opens its page', () {
    app.lastEnded = ended();
    final a = activityOf(app, send)!;
    expect(a.title, 'Files saved');
    expect(a.subtitle, 'From Pixel 8');
    expect(a.tone, ActivityTone.good);
    // The design's summary draws a plain tick for any result that went well.
    expect(a.symbol, Symbol.check);
    expect(a.files!.count, 3);
    expect(a.files!.files, files);
    a.onOpen!();
    expect(app.calls, contains('showLastArrival'));
  });

  test('an arrival that did not all come says how many, in the colour of '
      'a problem, by how it ended', () {
    for (final (arrival, title) in [
      (ended(ok: false, saved: 1), 'Receiving interrupted'),
      (ended(ok: false, stopped: true, saved: 1), 'Receiving stopped'),
    ]) {
      app.lastEnded = arrival;
      final a = activityOf(app, send)!;
      expect(a.title, title);
      expect(a.subtitle, 'From Pixel 8 · 1 of 3 saved');
      expect(a.tone, ActivityTone.bad);
      expect(a.symbol, Symbol.alert);
    }
  });

  test('a cut-off arrival lists no files, one that all came does', () {
    app.lastEnded = ended(ok: false, saved: 1);
    expect(activityOf(app, send)!.files, isNull);
    app.lastEnded = ended();
    expect(activityOf(app, send)!.files, isNotNull);
  });

  test('an arrival that went well and was shown long enough is no card any '
      'more, and no older result comes back in its place; a newer one is '
      'shown', () {
    final at = DateTime(2026, 11, 29, 14);
    app.lastEnded = ended(at: at);
    send.latestView = view(
      [row('iPad', DeviceStage.failed)],
      phase: SendPhase.over,
      ok: false,
      ended: DateTime(2026, 11, 29, 13),
    );
    expect(activityOf(app, send)!.title, 'Files saved');
    app.gone = at;
    expect(activityOf(app, send), isNull);
    // A line without a send behind it, from before, stays away too.
    send.latestView = null;
    send.set(lastSent: ('Text sent to iPad', DateTime(2026, 11, 29, 13, 30)));
    expect(activityOf(app, send), isNull);
    // What ends after it is news again.
    send.set(lastSent: ('Text sent to iPad', DateTime(2026, 11, 29, 14, 1)));
    expect(activityOf(app, send)!.title, 'Text sent to iPad');
    send.latestView = view(
      [row('iPad', DeviceStage.sent)],
      phase: SendPhase.over,
      ok: true,
      ended: DateTime(2026, 11, 29, 14, 2),
    );
    expect(activityOf(app, send)!.title, 'Files sent');
    app.lastEnded = ended(ok: false, saved: 1, at: DateTime(2026, 11, 29, 15));
    expect(activityOf(app, send)!.title, 'Receiving interrupted');
  });

  test('the newest of the last send and the last arrival is shown', () {
    send.latestView = view(
      [row('iPad', DeviceStage.sent)],
      phase: SendPhase.over,
      ok: true,
      ended: DateTime(2026, 11, 29, 13),
    );
    app.lastEnded = ended(at: DateTime(2026, 11, 29, 14));
    expect(activityOf(app, send)!.title, 'Files saved');
    app.lastEnded = ended(at: DateTime(2026, 11, 29, 12, 30));
    expect(activityOf(app, send)!.title, 'Files sent');
  });

  Waiting waits({
    List<String> targets = const ['Windows laptop'],
    List<String> busy = const [],
    List<String> have = const ['MacBook Pro', 'iPad'],
    int count = 2,
    bool vpn = false,
    DateTime? since,
  }) => Waiting(
    targets: targets,
    count: count,
    left: const Duration(minutes: 10),
    busy: busy,
    have: have,
    vpn: vpn,
    since: since,
  );

  test('waiting: the soonest end, who has it, how many sends, Stop all '
      'waiting sends', () {
    send.waits = waits();
    final a = activityOf(app, send)!;
    expect(a.title, 'Waiting for a device');
    expect(
      a.subtitle,
      'Windows laptop · about 10 min left · Delivered — MacBook Pro and iPad',
    );
    expect(a.notes, contains('2 sends waiting'));
    expect(a.tone, ActivityTone.wait);
    expect(a.symbol, Symbol.clock);
    expect(a.stopLabel, 'Stop all waiting sends');
    a.onStop!();
    expect(send.calls, contains('cancelWaiting'));
  });

  test('every device busy: said so', () {
    send.waits = waits(busy: ['Windows laptop'], have: [], count: 1);
    final a = activityOf(app, send)!;
    expect(a.title, 'Waiting for a busy device');
    expect(a.notes, isEmpty);
    expect(a.subtitle, 'Windows laptop · about 10 min left');
  });

  test('one device busy and another not answering: what the user can do '
      'something about comes first', () {
    send.waits = waits(
      targets: ['iPad', 'Windows laptop'],
      busy: ['iPad'],
      have: [],
      count: 1,
    );
    expect(activityOf(app, send)!.title, 'Waiting for a device');
  });

  test('a result that was not found says what to check', () {
    final lostRow = DeviceView(
      name: 'iPad',
      stage: DeviceStage.failed,
      result: const SendResult(
        end: SendEnd.notFound,
        kind: OfferKind.files,
        target: 'iPad',
        total: 3,
        sent: 0,
        failed: 0,
      ),
      line: (s) => s.briefNotFound,
    );
    send.latestView = view(
      [lostRow],
      phase: SendPhase.over,
      ended: DateTime(2026, 11, 29, 14),
    );
    final a = activityOf(app, send)!;
    expect(a.notes, [en.notFound('iPad')]);
    expect(a.subtitle, 'iPad — ${en.briefNotFound}');
  });

  test('a VPN while waiting is said', () {
    send.waits = waits(vpn: true, count: 1);
    expect(activityOf(app, send)!.notes, [en.vpnMayHide]);
  });

  test('a send that failed while others wait is said in red', () {
    final since = DateTime(2026, 11, 29, 14);
    send.waits = waits(since: since);
    app.set();
    send.set(
      lastSent: ('Sent 0 of 2. The connection was lost.', since),
      lastSentOk: false,
    );
    expect(
      activityOf(app, send)!.alert,
      'Sent 0 of 2. The connection was lost.',
    );
    // One that failed before the waiting began was on the screen then.
    send.set(
      lastSent: ('Old', since.subtract(const Duration(minutes: 1))),
      lastSentOk: false,
    );
    expect(activityOf(app, send)!.alert, isNull);
  });

  test('the last result: all went, and partly', () {
    final ended = DateTime(2026, 11, 29, 14);
    send.latestView = view(
      [row('MacBook Pro', DeviceStage.sent), row('iPad', DeviceStage.sent)],
      phase: SendPhase.over,
      ok: true,
      ended: ended,
    );
    send.latestShowable = true;
    var a = activityOf(app, send)!;
    expect(a.title, 'Files sent');
    expect(a.subtitle, 'To MacBook Pro and iPad');
    expect(a.tone, ActivityTone.good);
    expect(a.symbol, Symbol.check);
    expect(a.files!.count, 2);
    a.onOpen!();
    expect(send.calls, contains('showLatest'));

    send.latestView = view(
      [
        row('MacBook Pro', DeviceStage.sent),
        row(
          'iPad',
          DeviceStage.failed,
          result: lost('iPad'),
          line: (s) => s.partThen(1, 3, s.briefLost),
        ),
        row('Windows laptop', DeviceStage.sent),
      ],
      phase: SendPhase.over,
      ended: ended,
    );
    a = activityOf(app, send)!;
    expect(a.title, 'Partially delivered');
    expect(
      a.subtitle,
      'iPad — Connection lost · 1 of 3 sent · '
      'Delivered — MacBook Pro and Windows laptop',
    );
    expect(a.tone, ActivityTone.bad);
    expect(a.symbol, Symbol.alert);
    expect(a.files, isNull);
  });

  test('a result that is not shown cannot be opened', () {
    send.latestView = view(
      [row('iPad', DeviceStage.sent)],
      phase: SendPhase.over,
      ok: true,
      ended: DateTime(2026, 11, 29, 14),
    );
    expect(activityOf(app, send)!.onOpen, isNull);
  });

  test('a newer line without a send replaces an older result', () {
    send.latestView = view(
      [row('iPad', DeviceStage.sent)],
      phase: SendPhase.over,
      ok: true,
      ended: DateTime(2026, 11, 29, 14),
    );
    send.set(
      lastSent: (en.textTooLong, DateTime(2026, 11, 29, 14, 30)),
      lastSentOk: false,
    );
    final a = activityOf(app, send)!;
    expect(a.title, en.textTooLong);
    expect(a.tone, ActivityTone.bad);
    expect(a.symbol, Symbol.alert);
  });

  test('a line of the same moment as the send is the send\'s', () {
    final at = DateTime(2026, 11, 29, 14);
    send.latestView = view(
      [row('iPad', DeviceStage.sent)],
      phase: SendPhase.over,
      ok: true,
      ended: at,
    );
    send.set(lastSent: ('Sent 1 to iPad.', at));
    expect(activityOf(app, send)!.title, 'Files sent');
  });

  String? receipt({bool desktop = false}) => receiptOf(
    app,
    send,
    folderName: (path) => path.split('/').last,
    desktop: desktop,
  );

  final receiptAt = DateTime(2026, 11, 29, 14);

  test('a text receipt is one line: copied, saved to the folder on a phone, '
      'saved to the receiving folder on a computer', () {
    expect(receipt(), isNull);
    app.receipt = TextReceipt(from: 'Pixel 8', at: receiptAt, copied: true);
    expect(receipt(), 'Text copied');
    expect(receipt(desktop: true), 'Text copied');
    app.receipt = TextReceipt(
      from: 'Pixel 8',
      at: receiptAt,
      folder: '/a/Downloads',
    );
    expect(receipt(), 'Text saved to Downloads');
    expect(receipt(desktop: true), 'Text saved to receiving folder');
    // It is no card: the card says nothing of a text.
    expect(activityOf(app, send), isNull);
  });

  test('a live transfer hides the receipt line', () {
    app.receipt = TextReceipt(from: 'Pixel 8', at: receiptAt, copied: true);
    send.activeView = view([
      row('iPad', DeviceStage.underWay, step: SendStage.sending),
    ]);
    expect(receipt(), isNull);
    send.activeView = null;
    app.set(receiving: 'Receiving 2 files from Pixel 8');
    expect(receipt(), isNull);
    app.set();
    send.waits = waits();
    expect(receipt(), isNull);
    send.waits = null;
    expect(receipt(), 'Text copied');
  });

  test('a newer result shows its card and no line; the receipt is the '
      'line only while it is the newest', () {
    app.receipt = TextReceipt(from: 'Pixel 8', at: receiptAt, copied: true);
    send.latestView = view(
      [row('iPad', DeviceStage.sent)],
      phase: SendPhase.over,
      ok: true,
      ended: receiptAt.add(const Duration(minutes: 5)),
    );
    expect(receipt(), isNull);
    expect(activityOf(app, send)!.title, 'Files sent');
    send.latestView = null;
    app.lastEnded = ended(at: receiptAt.add(const Duration(minutes: 5)));
    expect(receipt(), isNull);
    app.lastEnded = ended(at: receiptAt.subtract(const Duration(minutes: 5)));
    expect(receipt(), 'Text copied');
  });

  Widget host(Widget child, {bool phone = true}) => Device(
    phone: phone,
    child: MaterialApp(
      theme: appTheme(Brightness.light),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );

  void screen(WidgetTester tester, Size size, {double text = 1}) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
  }

  testWidgets('the Activity heading is marked as a heading for screen '
      'readers', (tester) async {
    final handle = tester.ensureSemantics();
    screen(tester, const Size(900, 700));
    await tester.pumpWidget(
      host(ActivityPane(app: app, send: send, wide: true), phone: false),
    );
    expect(
      tester.getSemantics(find.text('Activity')),
      matchesSemantics(label: 'Activity', isHeader: true),
    );
    handle.dispose();
  });

  final long = 'A very long device name of thirty chars';

  for (final (name, size, phone) in [
    ('a 320 x 568 phone', const Size(320, 568), true),
    ('a 420 x 540 window', const Size(420, 540), false),
  ]) {
    for (final lang in [en, ru, sr]) {
      testWidgets('the card holds long names at text x2 on $name in '
          '${lang.lang}', (tester) async {
        screen(tester, size, text: 2);
        final a = ActivityView(
          title: lang.waitingForDevice,
          subtitle: [
            long,
            lang.timeLeft(const Duration(minutes: 10)),
            lang.deliveredTo(lang.names([long, 'Jordan\'s MacBook Pro'])),
          ].join(' · '),
          tone: ActivityTone.wait,
          symbol: Symbol.clock,
          fraction: 0.4,
          notes: [lang.sendsWaiting(12), lang.vpnMayHide],
          alert: lang.failedDevice(long, lang.briefLost),
          stopLabel: lang.stopAllWaiting,
          onStop: () {},
          onOpen: () {},
        );
        await tester.pumpWidget(
          host(
            ActivityCard(view: a, s: lang, compact: !phone),
            phone: phone,
          ),
        );
        expect(tester.takeException(), isNull);
        fit.wordsWhole(tester, 'here');
        expect(find.text(a.title), findsOneWidget);
        expect(find.text(a.stopLabel!), findsOneWidget);
      });
    }
  }

  ActivityView waitingView({
    String subtitle = 'Windows laptop · about 10 min left',
    String title = 'Waiting for a device',
    String? alert,
    VoidCallback? onOpen,
  }) => ActivityView(
    title: title,
    subtitle: subtitle,
    tone: ActivityTone.wait,
    symbol: Symbol.clock,
    alert: alert,
    onOpen: onOpen,
  );

  testWidgets('the heading is the card\'s button, with the details as its '
      'hint; who and how is the line after it', (tester) async {
    screen(tester, const Size(390, 800));
    var opened = 0;
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      host(
        ActivityCard(
          view: ActivityView(
            title: 'Files sent',
            subtitle: 'To iPad',
            tone: ActivityTone.good,
            symbol: Symbol.check,
            onOpen: () => opened++,
          ),
          s: en,
        ),
      ),
    );
    expect(
      tester.getSemantics(find.text('Files sent')),
      matchesSemantics(
        label: 'Files sent',
        hint: 'Show details',
        isButton: true,
        hasTapAction: true,
        isLiveRegion: true,
      ),
    );
    expect(tester.getSemantics(find.text('To iPad')).label, 'To iPad');
    // A tap anywhere on the top row opens it; so does a screen reader's.
    await tester.tapAt(tester.getCenter(find.text('To iPad')));
    expect(opened, 1);
    tester.semantics.tap(find.semantics.byLabel('Files sent'));
    expect(opened, 2);
    handle.dispose();
  });

  testWidgets('Android reads the heading first: it is the card\'s button '
      'and its one live part; the line under it is a node of its own, read '
      'after it and never announced by itself', (tester) async {
    screen(tester, const Size(390, 800));
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      host(
        ActivityCard(
          view: waitingView(onOpen: () {}),
          s: en,
        ),
      ),
    );
    final heading = tester.getSemantics(find.text('Waiting for a device'));
    expect(
      heading,
      matchesSemantics(
        label: 'Waiting for a device',
        hint: 'Show details',
        isButton: true,
        hasTapAction: true,
        isLiveRegion: true,
      ),
    );
    // Android's bridge reads a value before the label: the card has none.
    expect(heading.value, isEmpty);
    final line = tester.getSemantics(
      find.text('Windows laptop · about 10 min left'),
    );
    expect(line, isNot(same(heading)));
    expect(line.label, 'Windows laptop · about 10 min left');
    expect(line.flagsCollection.isLiveRegion, isFalse);
    // Nothing around the line takes a tap or the focus: Android would read
    // such a node, the line with it, before the heading.
    for (var around = line.parent; around != null; around = around.parent) {
      final data = around.getSemanticsData();
      expect(data.hasAction(SemanticsAction.tap), isFalse);
      expect(data.hasAction(SemanticsAction.focus), isFalse);
      // Focusable is any state of the focus.
      expect(around.flagsCollection.isFocused, Tristate.none);
    }
    final order = tester.semantics.simulatedAccessibilityTraversal().toList();
    expect(order.indexOf(heading), lessThan(order.indexOf(line)));
    expect(
      [
        for (final node in order)
          if (node.flagsCollection.isLiveRegion) node,
      ],
      [heading],
    );
    handle.dispose();
  });

  testWidgets('three views from activityOf through the card: receiving, an '
      'arrival result, a cut-off one; the live button is the heading, with '
      'the hint Show details, the subtitle the line after it, and with '
      'nothing to open there is no button', (tester) async {
    screen(tester, const Size(390, 800));
    final handle = tester.ensureSemantics();
    Future<ActivityView> show(ActivityView view) async {
      await tester.pumpWidget(host(ActivityCard(view: view, s: en)));
      return view;
    }

    app
      ..arriving = const Transfer(done: 25, total: 100)
      ..set(receiving: 'Receiving 2 files from Pixel 8');
    await show(activityOf(app, send)!);
    expect(
      tester.getSemantics(find.text('Receiving files')),
      matchesSemantics(
        label: 'Receiving files',
        hint: 'Show details',
        isButton: true,
        hasTapAction: true,
        isLiveRegion: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('From Pixel 8')).label,
      'From Pixel 8',
    );
    app.set();
    app.lastEnded = ended();
    await show(activityOf(app, send)!);
    expect(
      tester.getSemantics(find.text('Files saved')),
      matchesSemantics(
        label: 'Files saved',
        hint: 'Show details',
        isButton: true,
        hasTapAction: true,
        isLiveRegion: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('From Pixel 8')).label,
      'From Pixel 8',
    );
    app.lastEnded = ended(ok: false, saved: 1);
    await show(activityOf(app, send)!);
    expect(
      tester.getSemantics(find.text('Receiving interrupted')),
      matchesSemantics(
        label: 'Receiving interrupted',
        hint: 'Show details',
        isButton: true,
        hasTapAction: true,
        isLiveRegion: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('From Pixel 8 · 1 of 3 saved')).label,
      'From Pixel 8 · 1 of 3 saved',
    );
    // Nothing to open (the page is shown already): no button, and the
    // heading alone is the live region.
    final view = activityOf(app, send)!;
    await show(
      ActivityView(
        title: view.title,
        subtitle: view.subtitle,
        tone: view.tone,
        symbol: view.symbol,
      ),
    );
    expect(find.byType(InkWell), findsNothing);
    final live = find.ancestor(
      of: find.text('Receiving interrupted'),
      matching: find.byType(Semantics),
    );
    expect([
      for (final w in tester.widgetList<Semantics>(live))
        if (w.properties.liveRegion == true) w,
    ], hasLength(1));
    expect([
      for (final w in tester.widgetList<Semantics>(live))
        if (w.properties.button == true) w,
    ], isEmpty);
    handle.dispose();
  });

  testWidgets('a phone that cannot receive does not also say it is ready', (
    tester,
  ) async {
    screen(tester, const Size(390, 800));
    app.set(
      problem: 'Port 8765 is in use. Quit the other copy of File Syncer.',
    );
    await app.setTargets([const SavedDevice(id: 'p8', name: 'Pixel 8')]);
    await tester.pumpWidget(
      host(StatusArea(app: app, send: send), phone: true),
    );
    expect(find.textContaining('Port 8765 is in use'), findsOneWidget);
    expect(find.text('Ready to send and receive.'), findsNothing);

    // Once the problem is gone, it is ready again.
    app.set();
    await tester.pumpWidget(
      host(StatusArea(app: app, send: send), phone: true),
    );
    expect(find.text('Ready to send and receive.'), findsOneWidget);
  });

  testWidgets('a phone that cannot receive, with nothing ticked, still says '
      'to choose a recipient: it can still send', (tester) async {
    screen(tester, const Size(390, 800));
    app.set(
      problem: 'Port 8765 is in use. Quit the other copy of File Syncer.',
    );
    await tester.pumpWidget(
      host(StatusArea(app: app, send: send), phone: true),
    );
    expect(find.textContaining('Port 8765 is in use'), findsOneWidget);
    expect(find.text('Choose a recipient to start sending.'), findsOneWidget);
    expect(find.text('Ready to send and receive.'), findsNothing);
  });

  testWidgets('a computer that cannot receive says only that, and no word '
      'of being ready', (tester) async {
    screen(tester, const Size(900, 700));
    app.set(
      problem: 'Port 8765 is in use. Quit the other copy of File Syncer.',
    );
    await app.setTargets([const SavedDevice(id: 'p8', name: 'Pixel 8')]);
    await tester.pumpWidget(
      host(ActivityPane(app: app, send: send, wide: true), phone: false),
    );
    expect(find.textContaining('Port 8765 is in use'), findsOneWidget);
    expect(find.text('Ready to send and receive.'), findsNothing);
  });

  testWidgets('the receipt line: a live region; on a phone it stands above '
      'the card, on a computer it takes the card\'s place', (tester) async {
    screen(tester, const Size(390, 800));
    final handle = tester.ensureSemantics();
    app.receipt = TextReceipt(from: 'Pixel 8', at: receiptAt, copied: true);
    await tester.pumpWidget(
      host(StatusArea(app: app, send: send), phone: true),
    );
    expect(find.text('Text copied'), findsOneWidget);
    expect(find.text('No transfers yet'), findsNothing);
    expect([
      for (final w in tester.widgetList<Semantics>(
        find.ancestor(
          of: find.text('Text copied'),
          matching: find.byType(Semantics),
        ),
      ))
        if (w.properties.liveRegion == true) w,
    ], hasLength(1));
    expect(
      tester
          .widget<SymbolIcon>(
            find.descendant(
              of: find.byType(ReceiptLine),
              matching: find.byType(SymbolIcon),
            ),
          )
          .symbol,
      Symbol.checkCircle,
    );

    // Above an older result's card.
    app.lastEnded = ended(at: receiptAt.subtract(const Duration(hours: 1)));
    await tester.pumpWidget(
      host(StatusArea(app: app, send: send), phone: true),
    );
    expect(
      tester.getTopLeft(find.text('Text copied')).dy,
      lessThan(tester.getTopLeft(find.text('Files saved')).dy),
    );

    app.lastEnded = null;
    screen(tester, const Size(900, 700));
    await tester.pumpWidget(
      host(ActivityPane(app: app, send: send, wide: true), phone: false),
    );
    expect(find.text('Text copied'), findsOneWidget);
    expect(find.byType(ActivityCard), findsNothing);
    app.receipt = TextReceipt(
      from: 'Pixel 8',
      at: receiptAt,
      folder: '/a/Downloads',
    );
    await tester.pumpWidget(
      host(ActivityPane(app: app, send: send, wide: true), phone: false),
    );
    expect(find.text('Text saved to receiving folder'), findsOneWidget);

    // Closed: no line, and the quiet state is back.
    app.receipt = null;
    await tester.pumpWidget(
      host(ActivityPane(app: app, send: send, wide: true), phone: false),
    );
    expect(find.byType(ReceiptLine), findsNothing);
    expect(find.text('No transfers yet'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('what changes while the state lasts is not in the live '
      'label: the minutes left, a percent; a new heading is', (tester) async {
    screen(tester, const Size(390, 800));
    final handle = tester.ensureSemantics();
    // The card's one live node: the heading's.
    Future<SemanticsNode> node(ActivityView view) async {
      await tester.pumpWidget(host(ActivityCard(view: view, s: en)));
      return tester.getSemantics(find.text(view.title));
    }

    SemanticsNode lineOf(String words) => tester.getSemantics(find.text(words));

    final first = await node(waitingView(onOpen: () {}));
    expect(first.flagsCollection.isLiveRegion, isTrue);
    final label = first.label;
    expect(label, 'Waiting for a device');
    expect(first.value, isEmpty);
    final minutes = lineOf('Windows laptop · about 10 min left');
    expect(minutes.flagsCollection.isLiveRegion, isFalse);

    final later = await node(
      waitingView(subtitle: 'Windows laptop · about 9 min left', onOpen: () {}),
    );
    expect(later.label, label);
    expect(
      lineOf('Windows laptop · about 9 min left').flagsCollection.isLiveRegion,
      isFalse,
    );

    final sending = await node(
      ActivityView(
        title: 'Sending files',
        subtitle: 'To iPad',
        tone: ActivityTone.live,
        symbol: Symbol.send,
        fraction: 0.25,
        barLabel: 'iPad',
        onOpen: () {},
      ),
    );
    final moved = await node(
      ActivityView(
        title: 'Sending files',
        subtitle: 'To iPad',
        tone: ActivityTone.live,
        symbol: Symbol.send,
        fraction: 0.5,
        barLabel: 'iPad',
        onOpen: () {},
      ),
    );
    expect(moved.label, sending.label);

    final heading = await node(
      waitingView(title: 'Waiting for a busy device', onOpen: () {}),
    );
    expect(heading.label, isNot(label));
    handle.dispose();
  });

  testWidgets('without a page to open the heading alone is the live '
      'region, and the subtitle is read as itself', (tester) async {
    screen(tester, const Size(390, 800));
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(host(ActivityCard(view: waitingView(), s: en)));
    final title = tester.getSemantics(find.text('Waiting for a device'));
    expect(title.flagsCollection.isLiveRegion, isTrue);
    expect(title.label, 'Waiting for a device');
    final sub = tester.getSemantics(
      find.text('Windows laptop · about 10 min left'),
    );
    expect(sub.flagsCollection.isLiveRegion, isFalse);
    handle.dispose();
  });

  for (final phone in [false, true]) {
    testWidgets('on ${phone ? 'a phone' : 'a computer'} the title '
        '${phone ? 'stays ink' : 'turns accent'} when pointed at', (
      tester,
    ) async {
      screen(tester, const Size(500, 400));
      await tester.pumpWidget(
        host(
          ActivityCard(
            view: waitingView(onOpen: () {}),
            s: en,
          ),
          phone: phone,
        ),
      );
      Color? ink() =>
          tester.widget<Text>(find.text('Waiting for a device')).style!.color;
      final normal = ink();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.text('Waiting for a device')));
      await tester.pump();
      const palette = Palette.mobileLight;
      if (phone) {
        expect(ink(), normal);
      } else {
        expect(ink(), palette.accent);
        await mouse.moveTo(const Offset(490, 390));
        await tester.pump();
        expect(ink(), normal);
      }
    });
  }

  testWidgets('the files of a result: the count is heavier than its size', (
    tester,
  ) async {
    screen(tester, const Size(500, 600));
    await tester.pumpWidget(
      host(
        ActivityCard(
          view: ActivityView(
            title: 'Files sent',
            tone: ActivityTone.good,
            symbol: Symbol.check,
            files: ActivityFiles(count: 2, bytes: 8200000, files: files),
          ),
          s: en,
          showFiles: true,
        ),
        phone: false,
      ),
    );
    final meta = tester.widget<RichText>(
      find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText() == '2 files · 8.2 MB',
      ),
    );
    final parts = <FontWeight?>[];
    meta.text.visitChildren((span) {
      if (span is TextSpan && span.text != null) {
        parts.add(span.style?.fontWeight);
      }
      return true;
    });
    expect(parts.length, 2);
    expect(parts[0]!.value, greaterThan(parts[1]?.value ?? 400));
  });

  testWidgets('a failure is its own live region, in red', (tester) async {
    screen(tester, const Size(390, 800));
    final handle = tester.ensureSemantics();
    const words = 'Sent 0 of 2. The connection was lost.';
    await tester.pumpWidget(
      host(
        ActivityCard(
          view: waitingView(alert: words, onOpen: () {}),
          s: en,
        ),
      ),
    );
    final alert = tester.getSemantics(find.text(words));
    expect(alert.flagsCollection.isLiveRegion, isTrue);
    expect(alert.label, words);
    expect(
      tester.widget<Text>(find.text(words)).style!.color,
      Palette.mobileLight.danger,
    );
    // The button's label does not carry it.
    expect(
      tester.getSemantics(find.text('Waiting for a device')).label,
      'Waiting for a device',
    );
    handle.dispose();
  });
}
