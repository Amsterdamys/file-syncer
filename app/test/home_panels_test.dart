import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/home_panels.dart';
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

const _mb = 1000 * 1000;

/// A send in front of its devices, as the controller would say it.
SendView going(List<DeviceView> rows, {OfferKind kind = OfferKind.files}) =>
    SendView(
      targets: [for (final r in rows) r.name],
      files: const [FileView(name: 'a.pdf', bytes: 1200000)],
      phase: SendPhase.underWay,
      devices: rows,
      kind: kind,
      id: 'one',
    );

DeviceView under(String name, {SendStage? step, Transfer? progress}) =>
    DeviceView(
      name: name,
      stage: DeviceStage.underWay,
      step: step ?? SendStage.sending,
      progress: progress,
    );

DeviceView failed(String name, {required int sent, required int total}) =>
    DeviceView(
      name: name,
      stage: DeviceStage.failed,
      result: SendResult(
        end: SendEnd.connectionLost,
        kind: OfferKind.files,
        target: name,
        total: total,
        sent: sent,
        failed: total - sent,
      ),
    );

/// A send that is over, with [rows] as its devices.
SendView over(List<DeviceView> rows, {OfferKind kind = OfferKind.files}) =>
    SendView(
      targets: [for (final r in rows) r.name],
      files: const [FileView(name: 'a.pdf', bytes: 1200000)],
      phase: SendPhase.over,
      devices: rows,
      kind: kind,
      ended: DateTime(2026, 11, 29, 14),
      id: 'two',
    );

const halfway = Transfer(
  done: 56 * _mb,
  total: 199700000,
  speed: 13 * _mb,
  left: Duration(seconds: 11),
);

void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakeSend send;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
  });

  List<String> ids() => [for (final p in homePanelsOf(app, send)) p.id];
  HomePanelView only() => homePanelsOf(app, send).single;

  group('a phone that stops apps in the background (HONOR)', () {
    setUp(() {
      app.stopsApps = true;
      send.rows = [
        const DeviceChoice(
          SavedDevice(id: 'mac1', name: 'MacBook Pro'),
          found: true,
          chosen: false,
        ),
      ];
    });

    test('Home says once how to keep File Syncer running', () async {
      expect(ids(), ['keep-running']);
      expect(only().title, 'Keep File Syncer running');
      expect(only().meta, 'HONOR phones stop apps in the background.');
      await app.sawKeepRunning();
      expect(ids(), isEmpty);
    });

    test('not on another phone, not before a device is added, not where '
        'it receives only while it is open, and not beside news', () {
      app.stopsApps = false;
      expect(ids(), isEmpty);
      app.stopsApps = true;
      final rows = send.rows;
      send.rows = [];
      expect(ids(), isEmpty);
      send.rows = rows;
      app.current = app.current.copyWith(background: false);
      expect(ids(), isEmpty);
      app.current = app.current.copyWith(background: true);
      send.activeView = going([under('MacBook Pro')]);
      expect(ids(), isNot(contains('keep-running')));
    });
  });

  group('what the panels say', () {
    test('nothing runs: no panel', () {
      expect(homePanelsOf(app, send), isEmpty);
      expect(homePanelCount(app, send), 0);
    });

    test('files going out: who to, how far, how much is left, how long, and '
        'how many devices come after', () {
      send.activeView = going([
        under('MacBook Pro', progress: halfway),
        const DeviceView(name: 'iPad', stage: DeviceStage.waiting),
      ]);
      send.busySending = true;
      final panel = only();
      expect(panel.id, 'sending');
      expect(panel.title, 'Sending to MacBook Pro');
      expect(panel.percent, '28%');
      expect(panel.fraction, closeTo(0.28, 0.01));
      expect(panel.meta, '143.7 MB left · ~11 sec · 1 more device');
      expect(panel.tone, PanelTone.outgoing);
      expect(panel.symbol, Symbol.arrowUp);
      panel.onOpen!();
      expect(send.calls, ['showCurrent']);
    });

    test('missing files that go again: the panel says "Resending"', () {
      send.activeView = going([
        const DeviceView(
          name: 'iPad',
          stage: DeviceStage.underWay,
          step: SendStage.sending,
          resending: true,
          progress: halfway,
        ),
      ]);
      send.busySending = true;
      final panel = only();
      expect(panel.id, 'sending');
      expect(panel.title, 'Resending to iPad');
      expect(panel.percent, '28%');
      expect(ru.resendingTo('iPad'), 'Повторная отправка на iPad');
      expect(sr.resendingTo('iPad'), 'Ponovno slanje na iPad');
    });

    test('no figure is made up: before the first bytes there is no bar, and '
        'before the speed is known no time', () {
      send.activeView = going([under('iPad', step: SendStage.looking)]);
      send.busySending = true;
      var panel = only();
      expect(panel.title, 'Sending to iPad');
      expect(panel.fraction, isNull);
      expect(panel.percent, isNull);
      expect(panel.meta, '');

      send.activeView = going([
        under(
          'iPad',
          progress: const Transfer(done: _mb, total: 4 * _mb),
        ),
      ]);
      panel = only();
      expect(panel.percent, '25%');
      expect(panel.meta, '3.0 MB left');
    });

    test('a text going out has no bar, and opens its page', () {
      send.activeView = going([under('iPad')], kind: OfferKind.text);
      send.busySending = true;
      final panel = only();
      expect(panel.title, 'Sending text to iPad');
      expect(panel.meta, 'Text message');
      expect(panel.fraction, isNull);
      panel.onOpen!();
      expect(send.calls, ['showCurrent']);
    });

    test('a send that needs the other device\'s yes waits, with no time and '
        'no bar', () {
      send.activeView = going([
        under('iPad', step: SendStage.asking),
        const DeviceView(name: 'Pixel 8', stage: DeviceStage.waiting),
        const DeviceView(name: 'Desk', stage: DeviceStage.waiting),
      ]);
      send.busySending = true;
      final panel = only();
      expect(panel.id, 'approval');
      expect(panel.title, 'iPad needs to accept');
      expect(panel.meta, 'Waiting for approval · 2 more devices');
      expect(panel.tone, PanelTone.held);
      expect(panel.symbol, Symbol.clock);
      expect(panel.fraction, isNull);
      expect(panel.counts, isFalse);
    });

    test('files coming in: who from, how far, what is left', () {
      app.receivingLine = 'x';
      app.arriving = const Transfer(
        done: 63 * _mb,
        total: 110600000,
        speed: 8 * _mb,
        left: Duration(seconds: 6),
      );
      final panel = only();
      expect(panel.id, 'receiving');
      expect(panel.title, 'Receiving from Pixel 8');
      expect(panel.percent, '56%');
      expect(panel.meta, '47.6 MB left · ~6 sec');
      expect(panel.tone, PanelTone.incoming);
      expect(panel.symbol, Symbol.arrowDown);
      panel.onOpen!();
      expect(app.calls, ['showArrival']);
    });

    test('a device that is waited for: its name and the time left, as a '
        'clock; a busy one says so', () {
      send.waits = const Waiting(
        targets: ['Windows laptop'],
        count: 1,
        left: Duration(minutes: 7, seconds: 48),
      );
      var panel = only();
      expect(panel.id, 'waiting');
      expect(panel.title, 'Waiting for Windows laptop');
      expect(panel.meta, '7:48 left to reconnect');
      expect(panel.tone, PanelTone.held);
      expect(panel.counts, isTrue);
      panel.onOpen!();
      expect(send.calls, ['showWaiting']);

      send.waits = const Waiting(
        targets: ['Windows laptop', 'iPad'],
        count: 2,
        left: Duration(seconds: 9),
        busy: ['Windows laptop', 'iPad'],
      );
      panel = only();
      expect(panel.title, 'Waiting for Windows laptop and iPad');
      expect(panel.meta, 'Busy · 0:09 left · 2 sends waiting');
    });

    test('the devices of the send in front that still wait are said with '
        'that send, not apart from it', () {
      send
        ..activeView = going([
          under('MacBook Pro', progress: halfway),
          const DeviceView(name: 'iPad', stage: DeviceStage.waiting),
        ])
        ..busySending = true
        ..waits = const Waiting(
          targets: ['iPad'],
          count: 1,
          left: Duration(minutes: 9),
        );
      expect(ids(), ['sending']);
      send.apart = const Waiting(
        targets: ['Desk'],
        count: 1,
        left: Duration(minutes: 9),
      );
      expect(ids(), ['sending', 'waiting']);
    });

    test('a send that ended with something unsent stays, says how many, and '
        'opens its page', () {
      send.unsentView = over([
        failed('iPad', sent: 1, total: 3),
        failed('Desk', sent: 0, total: 3),
        const DeviceView(name: 'Pixel 8', stage: DeviceStage.sent),
      ]);
      final panel = only();
      expect(panel.id, 'unsent');
      expect(panel.title, 'Delivery incomplete');
      expect(panel.meta, '5 unsent · Review');
      expect(panel.tone, PanelTone.held);
      panel.onOpen!();
      expect(send.calls, ['showUndelivered']);
    });

    test('a text that was not sent opens its page, as files do', () {
      send.unsentView = over([
        failed('iPad', sent: 0, total: 1),
      ], kind: OfferKind.text);
      final panel = homePanelsOf(app, send).single;
      expect(panel.meta, 'Text not sent · Review');
      panel.onOpen!();
      expect(send.calls, ['showUndelivered']);
    });

    test('a send that went well leaves nothing on home', () {
      send
        ..latestView = over([
          const DeviceView(name: 'iPad', stage: DeviceStage.sent),
        ])
        ..latestShowable = true
        ..last = ('Sent 1 to iPad.', DateTime(2026, 11, 29, 14));
      expect(homePanelsOf(app, send), isEmpty);
    });

    test('an arrival that went well is said for as long as the app keeps '
        'it, and then goes without an older one coming back', () {
      final ended = DateTime(2026, 11, 29, 14, 30);
      app.lastEnded = Arrival(
        from: 'Pixel 8',
        count: 2,
        bytes: 3 * _mb,
        files: const [],
        over: true,
        saved: 2,
        ok: true,
        ended: ended,
      );
      final panel = only();
      expect(panel.id, 'arrival');
      expect(panel.title, 'Files saved');
      expect(panel.meta, 'From Pixel 8');
      expect(panel.tone, PanelTone.good);
      panel.onOpen!();
      expect(app.calls, ['showLastArrival']);

      app.gone = ended;
      expect(homePanelsOf(app, send), isEmpty);
    });

    test('an arrival that did not all come stays until it was looked at', () {
      final ended = DateTime(2026, 11, 29, 14, 30);
      app.lastEnded = Arrival(
        from: 'Pixel 8',
        count: 3,
        bytes: 3 * _mb,
        files: const [],
        over: true,
        saved: 1,
        ended: ended,
      );
      final panel = only();
      expect(panel.title, 'Receiving interrupted');
      expect(panel.meta, 'From Pixel 8 · 1 of 3 saved');
      expect(panel.tone, PanelTone.held);
      app.gone = ended;
      expect(homePanelsOf(app, send), isEmpty);
    });

    test('what was said with no send behind it is a panel that a tap takes '
        'away', () {
      send.noticeLine = en.textTooLong;
      final panel = only();
      expect(panel.id, 'notice');
      expect(panel.title, en.textTooLong);
      panel.onOpen!();
      expect(send.calls, ['dismissNotice']);
      expect(homePanelsOf(app, send), isEmpty);
    });

    test('what runs comes before what waits', () {
      send
        ..activeView = going([under('MacBook Pro', progress: halfway)])
        ..busySending = true
        ..apart = const Waiting(
          targets: ['Desk'],
          count: 1,
          left: Duration(minutes: 9),
        )
        ..unsentView = over([failed('iPad', sent: 1, total: 3)]);
      app.receivingLine = 'x';
      expect(ids(), ['sending', 'receiving', 'unsent', 'waiting']);
      expect(homePanelCount(app, send), 2);
    });
  });

  group('the words', () {
    test('how many devices come after, in three languages', () {
      expect(en.moreDevices(1), '1 more device');
      expect(en.moreDevices(2), '2 more devices');
      expect(ru.moreDevices(1), 'ещё 1 устройство');
      expect(ru.moreDevices(3), 'ещё 3 устройства');
      expect(ru.moreDevices(5), 'ещё 5 устройств');
      expect(ru.moreDevices(21), 'ещё 21 устройство');
      expect(sr.moreDevices(1), 'još 1 uređaj');
      expect(sr.moreDevices(3), 'još 3 uređaja');
      expect(sr.moreDevices(5), 'još 5 uređaja');
    });

    test('how long the rest takes, short', () {
      expect(en.etaShort(const Duration(milliseconds: 200)), '~1 sec');
      expect(en.etaShort(const Duration(seconds: 11)), '~11 sec');
      expect(en.etaShort(const Duration(seconds: 61)), '~2 min');
      expect(en.etaShort(const Duration(minutes: 60)), '~1 h');
      expect(en.etaShort(const Duration(minutes: 65)), '~1 h 5 min');
      expect(ru.etaShort(const Duration(seconds: 11)), '~11 с');
      expect(ru.etaShort(const Duration(minutes: 4)), '~4 мин');
      expect(sr.etaShort(const Duration(seconds: 11)), '~11 s');
      expect(sr.etaShort(const Duration(minutes: 65)), '~1 h 5 min');
    });

    test('the titles and lines of the panels', () {
      expect(en.sendingTo('iPad'), 'Sending to iPad');
      expect(ru.sendingTo('iPad'), 'Отправка на iPad');
      expect(sr.sendingTo('iPad'), 'Slanje na iPad');
      expect(en.receivingFrom('iPad'), 'Receiving from iPad');
      expect(ru.receivingFrom('iPad'), 'Получение от iPad');
      expect(sr.receivingFrom('iPad'), 'Prijem od iPad');
      expect(en.bytesLeft(143700000), '143.7 MB left');
      expect(ru.bytesLeft(143700000), 'осталось 143,7 МБ');
      expect(sr.bytesLeft(143700000), 'još 143,7 MB');
      expect(en.waitingFor('iPad'), 'Waiting for iPad');
      expect(en.needsToAccept('iPad'), 'iPad needs to accept');
      expect(en.leftToReconnect('7:48'), '7:48 left to reconnect');
      expect(en.unsentReview(3), '3 unsent · Review');
      expect(ru.unsentReview(3), 'Не отправлено: 3 · Проверить');
      expect(sr.unsentReview(3), 'Neposlato: 3 · Pregledaj');
      expect(en.viewAllTransfers(3), 'View all 3 transfers');
      expect(en.clock(const Duration(minutes: 7, seconds: 8)), '7:08');
    });
  });

  group('on the screen', () {
    Future<void> pump(
      WidgetTester tester, {
      bool desktop = false,
      Size size = const Size(396, 840),
      double textScale = 1,
      Brightness brightness = Brightness.light,
      bool sideBySide = false,
    }) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      return tester.pumpWidget(
        Device(
          phone: !desktop,
          child: MaterialApp(
            theme: fit.inWordFont(appTheme(brightness, desktop: desktop)),
            builder: (context, page) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: page!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: HomePanels(
                  app: app,
                  send: send,
                  sideBySide: sideBySide,
                  compact: desktop && !sideBySide,
                ),
              ),
            ),
          ),
        ),
      );
    }

    void both() {
      send
        ..activeView = going([
          under('MacBook Pro', progress: halfway),
          const DeviceView(name: 'iPad', stage: DeviceStage.waiting),
        ])
        ..busySending = true;
      app
        ..receivingLine = 'x'
        ..arriving = const Transfer(
          done: 63 * _mb,
          total: 110600000,
          speed: 8 * _mb,
          left: Duration(seconds: 6),
        );
    }

    testWidgets('with nothing to say it takes no room', (tester) async {
      await pump(tester);
      expect(find.byType(HomePanel), findsNothing);
      expect(tester.getSize(find.byType(HomePanels)).height, 0);
    });

    testWidgets('sending and receiving are quiet panels, a soft ground with '
        'dark words and a bar in the accent, told apart by the arrow up or '
        'down; each has its bar, its percentage and its line, and a tap '
        'opens its own page', (tester) async {
      both();
      await pump(tester);
      final sending = find.byKey(const ValueKey('panel-sending'));
      final receiving = find.byKey(const ValueKey('panel-receiving'));
      expect(
        tester.getTopLeft(receiving).dy,
        greaterThan(tester.getBottomLeft(sending).dy),
      );
      Color fill(Finder panel) => tester
          .widget<Material>(
            find.descendant(of: panel, matching: find.byType(Material)),
          )
          .color!;
      const p = Palette.light;
      // Not a solid block of the accent: the owner found those too heavy.
      expect(fill(sending), p.tint);
      expect(fill(receiving), p.tint);
      SymbolIcon sign(Finder panel) => tester.widget<SymbolIcon>(
        find.descendant(of: panel, matching: find.byType(SymbolIcon)).first,
      );
      expect(sign(sending).symbol, Symbol.arrowUp);
      expect(sign(receiving).symbol, Symbol.arrowDown);
      expect(sign(sending).color, p.accent);
      expect(
        tester.widget<Text>(find.text('Sending to MacBook Pro')).style!.color,
        p.ink,
      );
      expect(tester.widget<Text>(find.text('28%')).style!.color, p.accent);
      expect(
        tester
            .widget<Text>(find.text('143.7 MB left · ~11 sec · 1 more device'))
            .style!
            .color,
        p.muted,
      );
      // The bar: the accent on a pale track of it.
      final bar = find.descendant(
        of: sending,
        matching: find.byKey(const ValueKey('panel-bar')),
      );
      final track = tester.widget<Container>(bar).color!;
      expect(track.a, 1.0);
      expect(track, isNot(p.accent));
      expect(
        (tester
                    .widget<DecoratedBox>(
                      find.descendant(
                        of: bar,
                        matching: find.byType(DecoratedBox),
                      ),
                    )
                    .decoration
                as BoxDecoration)
            .color,
        p.accent,
      );
      expect(find.text('Sending to MacBook Pro'), findsOneWidget);
      expect(find.text('28%'), findsOneWidget);
      expect(
        find.text('143.7 MB left · ~11 sec · 1 more device'),
        findsOneWidget,
      );
      expect(find.text('Receiving from Pixel 8'), findsOneWidget);
      expect(find.text('56%'), findsOneWidget);
      expect(find.byKey(const ValueKey('panel-bar')), findsNWidgets(2));

      await tester.tap(sending);
      expect(send.calls, ['showCurrent']);
      await tester.tap(receiving);
      expect(app.calls, ['showArrival']);
    });

    testWidgets('in a roomy window two panels stand beside each other, as '
        'high as each other', (tester) async {
      both();
      await pump(
        tester,
        desktop: true,
        size: const Size(1190, 735),
        sideBySide: true,
      );
      final sending = find.byKey(const ValueKey('panel-sending'));
      final receiving = find.byKey(const ValueKey('panel-receiving'));
      expect(tester.getTopLeft(receiving).dy, tester.getTopLeft(sending).dy);
      expect(
        tester.getTopLeft(receiving).dx,
        greaterThan(tester.getTopRight(sending).dx),
      );
      expect(tester.getSize(receiving).height, tester.getSize(sending).height);
    });

    testWidgets('a panel is one button for a screen reader: its title, how '
        'far it is and its line, and what a tap does', (tester) async {
      final handle = tester.ensureSemantics();
      both();
      await pump(tester);
      expect(
        tester.getSemantics(find.byKey(const ValueKey('panel-sending'))),
        matchesSemantics(
          label: 'Sending to MacBook Pro',
          value: '28% · 143.7 MB left · ~11 sec · 1 more device',
          hint: 'Show details',
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('a wait is soft amber with an amber sign, has no bar, and '
        'its clock goes on by itself', (tester) async {
      send.waits = const Waiting(
        targets: ['Windows laptop'],
        count: 1,
        left: Duration(minutes: 7, seconds: 48),
      );
      await pump(tester);
      final panel = find.byKey(const ValueKey('panel-waiting'));
      expect(
        tester
            .widget<Material>(
              find.descendant(of: panel, matching: find.byType(Material)),
            )
            .color,
        Palette.light.warningSoft,
      );
      expect(
        tester
            .widget<SymbolIcon>(
              find
                  .descendant(of: panel, matching: find.byType(SymbolIcon))
                  .first,
            )
            .color,
        Palette.light.warning,
      );
      expect(find.byKey(const ValueKey('panel-bar')), findsNothing);
      expect(find.text('Waiting for Windows laptop'), findsOneWidget);
      expect(find.text('7:48 left to reconnect'), findsOneWidget);

      // The controller tells nobody that a second has gone by.
      send.waits = const Waiting(
        targets: ['Windows laptop'],
        count: 1,
        left: Duration(minutes: 7, seconds: 47),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('7:47 left to reconnect'), findsOneWidget);
      await tester.tap(panel);
      expect(send.calls, ['showWaiting']);
    });

    testWidgets('a text that waits has no page: a tap asks whether to stop '
        'waiting, and Stop gives it up', (tester) async {
      send
        ..waits = const Waiting(
          targets: ['Windows laptop'],
          count: 1,
          left: Duration(minutes: 7),
        )
        ..waitingShowable = false;
      await pump(tester);
      await tester.tap(find.byKey(const ValueKey('panel-waiting')));
      await tester.pumpAndSettle();
      expect(find.text('Stop waiting?'), findsOneWidget);
      expect(
        find.text('What waits for Windows laptop will not be sent.'),
        findsOneWidget,
      );
      expect(send.calls, isEmpty);
      await tester.tap(find.text('Stop all waiting sends'));
      await tester.pumpAndSettle();
      expect(send.calls, ['cancelWaiting']);
    });

    testWidgets('a send with something unsent stays as a panel until it was '
        'looked at; a tap opens its page', (tester) async {
      send.unsentView = over([failed('iPad', sent: 1, total: 3)]);
      await pump(tester);
      expect(find.text('Delivery incomplete'), findsOneWidget);
      expect(find.text('2 unsent · Review'), findsOneWidget);
      // Nothing takes it away by itself.
      await tester.pump(const Duration(minutes: 5));
      expect(find.byKey(const ValueKey('panel-unsent')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('panel-unsent')));
      expect(send.calls, ['showUndelivered']);

      // Its page was opened and closed.
      send.unsentView = null;
      send.set();
      await tester.pump();
      expect(find.byType(HomePanel), findsNothing);
    });

    testWidgets('a text that was not sent opens its page', (tester) async {
      send.unsentView = over([
        failed('iPad', sent: 0, total: 1),
      ], kind: OfferKind.text);
      await pump(tester);
      await tester.tap(find.text('Text not sent · Review'));
      await tester.pump();
      expect(send.calls, ['showUndelivered']);
    });

    testWidgets('more than two: two panels and a line that opens the '
        'third', (tester) async {
      both();
      send.unsentView = over([failed('iPad', sent: 1, total: 3)]);
      await pump(tester);
      expect(find.byType(HomePanel), findsNWidgets(2));
      expect(find.byKey(const ValueKey('panel-unsent')), findsNothing);
      await tester.tap(find.text('View all 3 transfers'));
      expect(send.calls, ['showUndelivered']);
    });

    testWidgets('a problem of this device is an amber strip above '
        'everything, one at a time: the problem before the hint', (
      tester,
    ) async {
      both();
      app
        ..problemLine = en.cantSave
        ..note = en.notificationsOff;
      await pump(tester);
      final strip = find.byKey(const ValueKey('problem-strip'));
      expect(strip, findsOneWidget);
      expect(find.text(en.cantSave), findsOneWidget);
      expect(find.text(en.notificationsOff), findsNothing);
      expect(
        tester.getBottomLeft(strip).dy,
        lessThanOrEqualTo(
          tester.getTopLeft(find.byKey(const ValueKey('panel-sending'))).dy,
        ),
      );
      expect(
        tester.widget<DecoratedBox>(strip).decoration,
        isA<BoxDecoration>().having(
          (d) => d.color,
          'color',
          Palette.light.warningTile,
        ),
      );

      app.set(hint: en.notificationsOff, receiving: 'x');
      await tester.pump();
      expect(find.text(en.notificationsOff), findsOneWidget);

      app.set(receiving: 'x');
      await tester.pump();
      expect(strip, findsNothing);
    });

    testWidgets('the strip stands alone when nothing runs', (tester) async {
      app.problemLine = en.portBusy(8765);
      await pump(tester);
      expect(find.byKey(const ValueKey('problem-strip')), findsOneWidget);
      expect(find.byType(HomePanel), findsNothing);
    });

    for (final lang in Lang.values) {
      for (final desktop in [false, true]) {
        testWidgets('at text ×2 in ${lang.code} '
            '(${desktop ? 'a small window' : 'a small phone'}): no word of '
            'a panel or of the strip is cut, and each still takes its tap', (
          tester,
        ) async {
          app.current = app.current.copyWith(language: lang.code);
          final s = app.strings;
          both();
          app.problemLine = s.cantSave;
          final size = desktop ? const Size(420, 540) : const Size(320, 568);
          await pump(tester, desktop: desktop, size: size, textScale: 2);
          expect(tester.takeException(), isNull);
          fit.wordsWhole(tester, '${lang.code} ×2');
          fit.whole(tester, find.text(s.sendingTo('MacBook Pro')), 'title');
          fit.whole(tester, find.text(s.cantSave), 'strip');
          await fit.reachable(
            tester,
            find.byKey(const ValueKey('panel-sending')),
            size,
            'sending',
          );
          await fit.reachable(
            tester,
            find.byKey(const ValueKey('panel-receiving')),
            size,
            'receiving',
          );
        });
      }
    }

    testWidgets('dark: every kind of panel paints', (tester) async {
      both();
      send
        ..apart = const Waiting(
          targets: ['Desk'],
          count: 1,
          left: Duration(minutes: 9),
        )
        ..unsentView = over([failed('iPad', sent: 1, total: 3)])
        ..noticeLine = en.textTooLong;
      app.problemLine = en.cantSave;
      await pump(tester, brightness: Brightness.dark);
      expect(tester.takeException(), isNull);
      send
        ..activeView = null
        ..busySending = false
        ..noticeLine = null;
      app
        ..receivingLine = null
        ..lastEnded = Arrival(
          from: 'Pixel 8',
          count: 2,
          bytes: 3 * _mb,
          files: const [],
          over: true,
          saved: 2,
          ok: true,
          ended: DateTime(2026, 11, 29, 14, 30),
        );
      send.set();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(HomePanel), findsNWidgets(2));
    });
  });
}
