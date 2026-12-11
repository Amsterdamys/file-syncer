import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';

void main() {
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

  test('receiving: the line, a download sign, Stop', () {
    app.set(receiving: 'Receiving 2 files from Pixel 8');
    final a = activityOf(app, send)!;
    expect(a.title, 'Receiving 2 files from Pixel 8');
    expect(a.symbol, Symbol.download);
    expect(a.tone, ActivityTone.live);
    a.onStop!();
    expect(app.calls, contains('cancelReceiving'));
    a.onOpen!();
    expect(app.calls, contains('showArrival'));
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

  test('what arrived last is said as today, when it is the newest', () {
    send.latestView = view(
      [row('iPad', DeviceStage.sent)],
      phase: SendPhase.over,
      ok: true,
      ended: DateTime(2026, 11, 29, 13),
    );
    app.set(
      lastReceived: ('3 files from Pixel 8', DateTime(2026, 11, 29, 14, 5)),
    );
    final a = activityOf(app, send)!;
    expect(a.title, 'Last received: 3 files from Pixel 8, today at 14:05.');
    expect(a.tone, ActivityTone.good);
    expect(a.symbol, Symbol.download);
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
        expect(find.text(a.title), findsOneWidget);
        expect(find.text(a.stopLabel!), findsOneWidget);
      });
    }
  }

  testWidgets('the card is one button with the details as its hint', (
    tester,
  ) async {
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
      tester.getSemantics(find.byType(InkWell)),
      matchesSemantics(
        label: 'Files sent, To iPad',
        hint: 'Show details',
        isButton: true,
        hasTapAction: true,
        isLiveRegion: true,
      ),
    );
    await tester.tap(find.text('Files sent'));
    expect(opened, 1);
    handle.dispose();
  });
}
