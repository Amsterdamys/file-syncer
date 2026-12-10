import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/transfer.dart';

import 'fakes.dart';

void main() {
  const mb = 1000 * 1000;
  late FakeApp app;
  late FakeSend send;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
  });
  tearDown(() => send.dispose());

  void size(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// The app's home with the host of the popups around it.
  Future<void> pump(
    WidgetTester tester, {
    bool phone = true,
    Size? screen,
  }) async {
    size(
      tester,
      screen ?? (phone ? const Size(390, 844) : const Size(460, 760)),
    );
    await tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          home: PopupHost(
            app: app,
            send: send,
            child: const Scaffold(body: Center(child: Text('home'))),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  SendView list([List<FileView>? files]) => SendView(
    targets: ['iPad'],
    phase: SendPhase.choosing,
    files:
        files ??
        const [
          FileView(name: 'photo-1.jpg', bytes: 4100000),
          FileView(name: 'photo-2.jpg', bytes: 3800000),
          FileView(name: 'holiday.mp4', bytes: 40 * mb),
        ],
  );

  SendView going({
    SendPhase phase = SendPhase.underWay,
    String line = 'Sending 2 of 3…',
    String? detail,
    bool ok = false,
    List<FileView>? files,
  }) => SendView(
    targets: ['iPad'],
    phase: phase,
    line: (_) => line,
    detail: detail == null ? null : (_) => detail,
    ok: ok,
    files:
        files ??
        const [
          FileView(
            name: 'photo-1.jpg',
            bytes: 4100000,
            stage: FileStage.done,
            through: 4100000,
          ),
          FileView(
            name: 'photo-2.jpg',
            bytes: 3800000,
            stage: FileStage.going,
            through: 2100000,
            progress: Transfer(
              done: 2100000,
              total: 3800000,
              speed: 850000,
              left: Duration(seconds: 2),
            ),
          ),
          FileView(name: 'holiday.mp4', bytes: 40 * mb),
        ],
  );

  /// The row of the file named [name].
  Finder row(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(FileRow));
  Finder inRow(String name, Finder what) =>
      find.descendant(of: row(name), matching: what);

  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';

    group('on $where, the list before sending', () {
      testWidgets('names the device, the files with their sizes and what '
          'they come to; nothing else is on it', (tester) async {
        await pump(tester, phone: phone);
        expect(find.byType(SendPopup), findsNothing);

        send.show(list());
        await tester.pumpAndSettle();
        expect(find.byType(SendPopup), findsOneWidget);
        expect(find.text('Send 3 files?'), findsOneWidget);
        expect(find.text(phone ? 'TO IPAD' : 'To iPad'), findsOneWidget);
        expect(find.text('47.9 MB total'), findsOneWidget);
        for (final (name, size) in [
          ('photo-1.jpg', '4.1 MB'),
          ('photo-2.jpg', '3.8 MB'),
          ('holiday.mp4', '40.0 MB'),
        ]) {
          expect(inRow(name, find.text(size)), findsOneWidget, reason: name);
          expect(
            inRow(name, find.byType(TransferBar)),
            findsNothing,
            reason: name,
          );
        }
        expect(find.text('Send'), findsOneWidget);
        expect(find.text('Stop sending'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Send sends the list', (tester) async {
        await pump(tester, phone: phone);
        send.show(list());
        await tester.pumpAndSettle();
        await tester.tap(find.text('Send'));
        await tester.pump();
        expect(send.calls, ['sendPrepared']);
      });

      testWidgets('Cancel gives it up', (tester) async {
        await pump(tester, phone: phone);
        send.show(list());
        await tester.pumpAndSettle();
        // A cross on a phone, a button on a computer.
        await tester.tap(
          phone ? find.byTooltip('Cancel') : find.text('Cancel'),
        );
        await tester.pump();
        expect(send.calls, ['closeShown']);
      });

      testWidgets('the cross beside a file leaves that file out', (
        tester,
      ) async {
        await pump(tester, phone: phone);
        send.show(list());
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Don’t send photo-2.jpg'));
        await tester.pump();
        expect(send.calls, ['leaveOut 1']);
      });

      testWidgets('a tap beside it does not close it', (tester) async {
        await pump(tester, phone: phone);
        send.show(list());
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(find.byType(SendPopup), findsOneWidget);
        expect(send.calls, isEmpty);
      });
    });

    group('on $where, a send', () {
      testWidgets('says its line, and how each file stands', (tester) async {
        final handle = tester.ensureSemantics();
        await pump(tester, phone: phone);
        send.show(going());
        await tester.pumpAndSettle();
        expect(find.text('Sending 2 of 3…'), findsOneWidget);
        expect(find.text('3 files · 47.9 MB'), findsOneWidget);

        // Through: a tick, read out as "Sent".
        expect(
          tester
              .widgetList<SymbolIcon>(
                inRow('photo-1.jpg', find.byType(SymbolIcon)),
              )
              .map((icon) => icon.symbol),
          [Symbol.check],
        );
        expect(
          inRow('photo-1.jpg', find.bySemanticsLabel('Sent')),
          findsOneWidget,
        );
        expect(inRow('photo-1.jpg', find.byType(TransferBar)), findsNothing);

        // Going: a bar, and how far with the time left.
        final bar = tester.widget<TransferBar>(
          inRow('photo-2.jpg', find.byType(TransferBar)),
        );
        expect(bar.fraction, closeTo(2.1 / 3.8, 0.001));
        expect(
          inRow(
            'photo-2.jpg',
            find.text('55% · 2.1 MB of 3.8 MB · less than a minute left'),
          ),
          findsOneWidget,
        );

        // Not started: its size.
        expect(inRow('holiday.mp4', find.text('40.0 MB')), findsOneWidget);
        expect(inRow('holiday.mp4', find.byType(TransferBar)), findsNothing);

        // Nothing can be left out any more.
        expect(find.byTooltip('Don’t send photo-2.jpg'), findsNothing);
        expect(find.text('Send'), findsNothing);
        expect(tester.takeException(), isNull);
        handle.dispose();
      });

      testWidgets('a file that goes, before its time can be told, says '
          'how much is through', (tester) async {
        await pump(tester, phone: phone);
        send.show(
          going(
            files: const [
              FileView(
                name: 'a.bin',
                bytes: 10 * mb,
                stage: FileStage.going,
                through: 0,
                progress: Transfer(done: 0, total: 10 * mb),
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();
        expect(
          inRow('a.bin', find.text('0% · 0.0 MB of 10.0 MB')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<TransferBar>(inRow('a.bin', find.byType(TransferBar)))
              .fraction,
          0,
        );
      });

      testWidgets('Stop sending stops it; Close only hides it', (tester) async {
        await pump(tester, phone: phone);
        send.show(going());
        await tester.pumpAndSettle();
        await tester.pump(kPopupSettle);
        await tester.tap(find.text('Stop sending'));
        await tester.pump();
        await tester.tap(find.text('Close'));
        await tester.pump();
        expect(send.calls, ['stopShown', 'closeShown']);
      });

      testWidgets('one that waits says for whom and for how long, and has '
          'the same two buttons', (tester) async {
        await pump(tester, phone: phone);
        send.show(
          going(
            phase: SendPhase.waiting,
            line: 'Waiting for iPad. Open File Syncer there.',
            detail: 'about 10 min left',
            files: const [FileView(name: 'a.pdf', bytes: 5)],
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Waiting for iPad. Open File Syncer there.'),
          findsOneWidget,
        );
        expect(find.text('about 10 min left'), findsOneWidget);
        expect(find.text('Stop sending'), findsOneWidget);
        expect(find.text('Close'), findsOneWidget);
        expect(inRow('a.pdf', find.text('0.1 MB')), findsOneWidget);
      });

      testWidgets('one that is over and did not go says so in the colour '
          'of a problem, file by file, and has only Close', (tester) async {
        await pump(tester, phone: phone);
        const line = 'Sent 1 file. 1 file could not be sent.';
        send.show(
          going(
            phase: SendPhase.over,
            line: line,
            files: const [
              FileView(name: 'a.pdf', bytes: 5, stage: FileStage.done),
              FileView(name: 'b.pdf', bytes: 5, stage: FileStage.failed),
              FileView(name: 'c.pdf', bytes: 5),
            ],
          ),
        );
        await tester.pumpAndSettle();
        final danger = Palette.of(tester.element(find.text(line))).danger;
        expect(tester.widget<Text>(find.text(line)).style!.color, danger);
        expect(inRow('b.pdf', find.text('Could not be sent')), findsOneWidget);
        expect(
          tester
              .widget<Text>(inRow('b.pdf', find.text('Could not be sent')))
              .style!
              .color,
          danger,
        );
        // Stopped before its turn: it never went.
        expect(inRow('c.pdf', find.text('Not sent')), findsOneWidget);
        expect(find.text('Stop sending'), findsNothing);
        expect(find.text('Close'), findsOneWidget);
      });

      testWidgets('one that went well says so, not as a problem', (
        tester,
      ) async {
        await pump(tester, phone: phone);
        send.show(
          going(
            phase: SendPhase.over,
            line: 'Sent 1 to iPad.',
            ok: true,
            files: const [
              FileView(name: 'a.pdf', bytes: 5, stage: FileStage.done),
            ],
          ),
        );
        await tester.pumpAndSettle();
        final text = tester.widget<Text>(find.text('Sent 1 to iPad.'));
        final p = Palette.of(tester.element(find.text('Sent 1 to iPad.')));
        expect(text.style!.color, isNot(p.danger));
      });
    });

    group('on $where, the popup', () {
      testWidgets('goes when the controller has nothing to show, and '
          'comes back when it has', (tester) async {
        await pump(tester, phone: phone);
        send.show(going());
        await tester.pumpAndSettle();
        expect(find.byType(SendPopup), findsOneWidget);

        send.show(null);
        await tester.pumpAndSettle();
        expect(find.byType(SendPopup), findsNothing);
        expect(find.text('home'), findsOneWidget);

        send.show(list());
        await tester.pumpAndSettle();
        expect(find.text('Send 3 files?'), findsOneWidget);
      });

      testWidgets('is one and the same while what it shows changes', (
        tester,
      ) async {
        await pump(tester, phone: phone);
        send.show(list());
        await tester.pumpAndSettle();
        final first = tester.element(find.byType(SendPopup));
        // Where it rests: on a phone on the bottom edge, on a computer
        // around the middle.
        double rest() => phone
            ? tester.getBottomLeft(find.byType(Panel)).dy
            : tester.getCenter(find.byType(Panel)).dy;
        final before = rest();
        send.show(going());
        // At once: it is not taken away and put up again from below.
        await tester.pump();
        expect(tester.element(find.byType(SendPopup)), same(first));
        expect(rest(), closeTo(before, 2));
        await tester.pumpAndSettle();
        send.show(going(line: 'Sending 3 of 3…'));
        await tester.pumpAndSettle();
        expect(tester.element(find.byType(SendPopup)), same(first));
        expect(find.text('Sending 3 of 3…'), findsOneWidget);
        expect(find.text('Send 3 files?'), findsNothing);
      });

      testWidgets('a second tap where Send was, right after the first, '
          'neither stops the send nor closes its popup', (tester) async {
        await pump(tester, phone: phone);
        send.show(list());
        await tester.pumpAndSettle();
        final where = tester.getCenter(find.text('Send'));
        await tester.tap(find.text('Send'));
        send.show(going());
        await tester.pump(const Duration(milliseconds: 120));
        await tester.tapAt(where);
        await tester.pump(const Duration(milliseconds: 230));
        await tester.tapAt(where);
        // And on each of the new buttons, as early.
        await tester.tap(find.text('Stop sending'));
        await tester.tap(find.text('Close'));
        expect(send.calls, ['sendPrepared']);

        // Once it has stood still for a moment, they work.
        await tester.pump(kPopupSettle);
        await tester.tap(find.text('Stop sending'));
        expect(send.calls, ['sendPrepared', 'stopShown']);
      });

      testWidgets('two hundred files: the list scrolls, the buttons stay '
          'in reach', (tester) async {
        await pump(tester, phone: phone);
        send.show(
          list([
            for (var i = 0; i < 200; i++)
              FileView(name: 'photo-$i.jpg', bytes: 1000 + i),
          ]),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Send 200 files?'), findsOneWidget);
        final view = tester.view.physicalSize;
        final button = tester.getRect(find.text('Send'));
        expect(button.bottom, lessThanOrEqualTo(view.height));
        expect(button.top, greaterThan(0));
        // The last file is reached by scrolling the list, not the page.
        expect(find.text('photo-199.jpg'), findsNothing);
        await tester.scrollUntilVisible(
          find.text('photo-199.jpg'),
          400,
          scrollable: find
              .descendant(
                of: find.byType(FileRows),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.text('photo-199.jpg'), findsOneWidget);
        expect(tester.getRect(find.text('Send')), button);
      });
    });
  }

  Arrival arriving({
    bool over = false,
    bool ok = false,
    int saved = 1,
    List<FileView>? files,
  }) => Arrival(
    from: 'Pixel 8',
    count: 3,
    bytes: 47900000,
    over: over,
    ok: ok,
    saved: saved,
    files:
        files ??
        const [
          FileView(
            name: 'photo-1.jpg',
            bytes: 4100000,
            stage: FileStage.done,
            through: 4100000,
          ),
          FileView(
            name: 'photo-2.jpg',
            bytes: 3800000,
            stage: FileStage.going,
            through: 2100000,
            progress: Transfer(
              done: 2100000,
              total: 3800000,
              speed: 850000,
              left: Duration(seconds: 2),
            ),
          ),
          FileView(name: 'holiday.mp4', bytes: 40 * mb),
        ],
  );

  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';

    group('on $where, the popup of an arrival', () {
      testWidgets('says who sends, how much, which file is arriving, and '
          'how each file stands', (tester) async {
        final handle = tester.ensureSemantics();
        await pump(tester, phone: phone);
        expect(find.byType(ArrivalPopup), findsNothing);

        app
          ..receivingLine = 'Receiving file 2 of 3…'
          ..show(arriving());
        await tester.pumpAndSettle();
        expect(find.byType(ArrivalPopup), findsOneWidget);
        expect(
          find.text(phone ? 'FROM PIXEL 8' : 'From Pixel 8'),
          findsOneWidget,
        );
        expect(find.text('3 files · 47.9 MB'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(ArrivalPopup),
            matching: find.text('Receiving file 2 of 3…'),
          ),
          findsOneWidget,
        );
        // Saved: a tick, read out as "Saved".
        expect(
          inRow('photo-1.jpg', find.bySemanticsLabel('Saved')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<TransferBar>(
                inRow('photo-2.jpg', find.byType(TransferBar)),
              )
              .fraction,
          closeTo(2.1 / 3.8, 0.001),
        );
        expect(
          inRow(
            'photo-2.jpg',
            find.text('55% · 2.1 MB of 3.8 MB · less than a minute left'),
          ),
          findsOneWidget,
        );
        expect(inRow('holiday.mp4', find.text('40.0 MB')), findsOneWidget);
        expect(tester.takeException(), isNull);
        handle.dispose();
      });

      testWidgets('Stop stops the arrival; Close only hides the popup', (
        tester,
      ) async {
        await pump(tester, phone: phone);
        app
          ..receivingLine = 'Receiving file 2 of 3…'
          ..show(arriving());
        await tester.pumpAndSettle();
        await tester.pump(kPopupSettle);
        await tester.tap(find.text('Stop'));
        await tester.pump();
        await tester.tap(find.text('Close'));
        await tester.pump();
        expect(app.calls, ['cancelReceiving', 'closeArrival']);
      });

      testWidgets('over with everything saved: it says so, and has only '
          'Close', (tester) async {
        await pump(tester, phone: phone);
        app.show(
          arriving(
            over: true,
            ok: true,
            saved: 3,
            files: const [
              FileView(name: 'a.pdf', bytes: 5, stage: FileStage.done),
            ],
          ),
        );
        await tester.pumpAndSettle();
        final line = find.text('Saved 3 of 3.');
        expect(line, findsOneWidget);
        expect(
          tester.widget<Text>(line).style!.color,
          isNot(Palette.of(tester.element(line)).danger),
        );
        expect(find.text('Stop'), findsNothing);
        expect(find.text('Close'), findsOneWidget);
      });

      testWidgets('over with files missing: in the colour of a problem, '
          'and each file that did not come says so', (tester) async {
        await pump(tester, phone: phone);
        app.show(
          arriving(
            over: true,
            files: const [
              FileView(name: 'a.pdf', bytes: 5, stage: FileStage.done),
              FileView(name: 'b.pdf', bytes: 5, stage: FileStage.failed),
              FileView(name: 'c.pdf', bytes: 5),
            ],
          ),
        );
        await tester.pumpAndSettle();
        final line = find.text('Saved 1 of 3.');
        final danger = Palette.of(tester.element(line)).danger;
        expect(tester.widget<Text>(line).style!.color, danger);
        expect(inRow('b.pdf', find.text('Not received')), findsOneWidget);
        expect(inRow('c.pdf', find.text('Not received')), findsOneWidget);
        expect(find.text('Stop'), findsNothing);
      });

      testWidgets('goes when the controller has none, and a tap beside it '
          'does not close it', (tester) async {
        await pump(tester, phone: phone);
        app
          ..receivingLine = 'Receiving file 2 of 3…'
          ..show(arriving());
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(find.byType(ArrivalPopup), findsOneWidget);
        expect(app.calls, isEmpty);

        app.show(null);
        await tester.pumpAndSettle();
        expect(find.byType(ArrivalPopup), findsNothing);
      });

      testWidgets('opens over the popup of a send, and leaves it there '
          'when it goes', (tester) async {
        await pump(tester, phone: phone);
        send.show(going());
        await tester.pumpAndSettle();
        app
          ..receivingLine = 'Receiving file 2 of 3…'
          ..show(arriving());
        await tester.pumpAndSettle();
        expect(find.byType(ArrivalPopup), findsOneWidget);
        // The one on top is the arrival's: its Close is the one in reach.
        await tester.pump(kPopupSettle);
        await tester.tap(find.text('Close').last);
        await tester.pump();
        expect(app.calls, ['closeArrival']);
        expect(send.calls, isEmpty);

        app.show(null);
        await tester.pumpAndSettle();
        expect(find.byType(ArrivalPopup), findsNothing);
        expect(find.byType(SendPopup), findsOneWidget);

        // And the other way round: the send's popup goes, the arrival's
        // stays.
        app.show(arriving());
        await tester.pumpAndSettle();
        send.show(null);
        await tester.pumpAndSettle();
        expect(find.byType(SendPopup), findsNothing);
        expect(find.byType(ArrivalPopup), findsOneWidget);
      });
    });
  }

  testWidgets('Android\'s back button closes the popup of an arrival', (
    tester,
  ) async {
    await pump(tester);
    app
      ..receivingLine = 'Receiving file 2 of 3…'
      ..show(arriving());
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(app.calls, ['closeArrival']);
    expect(find.byType(ArrivalPopup), findsOneWidget);
  });

  testWidgets('the popup of an arrival on a small phone, in Russian and '
      'Serbian: nothing runs over', (tester) async {
    for (final (code, s) in [('ru', ru), ('sr', sr)]) {
      app.current = app.current.copyWith(language: code);
      await pump(tester, screen: const Size(320, 640));
      const long =
          'Отчёт о проделанной работе за четвёртый квартал '
          '2026 года (окончательная версия).docx';
      app
        ..receivingLine = s.receiving(11, 12)
        ..show(
          Arrival(
            from: 'Xiaomi 11T Pro (рабочий)',
            count: 12,
            bytes: 987654321,
            files: [
              const FileView(
                name: long,
                bytes: 123456789,
                stage: FileStage.going,
                through: 23456789,
                progress: Transfer(
                  done: 23456789,
                  total: 123456789,
                  speed: 1234567,
                  left: Duration(minutes: 9),
                ),
              ),
              const FileView(name: 'b.pdf', bytes: 5, stage: FileStage.failed),
              for (var i = 0; i < 10; i++) FileView(name: 'c$i.jpg', bytes: 5),
            ],
          ),
        );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: code);
      expect(find.byType(ArrivalPopup), findsOneWidget);
      app.show(null);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('Android\'s back button is Cancel on the list and Close on a '
      'send', (tester) async {
    await pump(tester);
    send.show(list());
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(send.calls, ['closeShown']);
    // The controller did not take it away: it is still there.
    expect(find.byType(SendPopup), findsOneWidget);

    send.calls.clear();
    send.show(going());
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pump();
    // Close, not Stop sending: the send goes on.
    expect(send.calls, ['closeShown']);
    expect(find.byType(SendPopup), findsOneWidget);
  });

  testWidgets('the popup of an arrival that opens over the list: a tap '
      'meant for Send does not stop the arrival', (tester) async {
    await pump(tester);
    send.show(list());
    await tester.pumpAndSettle();
    final where = tester.getCenter(find.text('Send'));
    app
      ..receivingLine = 'Receiving file 2 of 3…'
      ..show(arriving());
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tapAt(where);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tapAt(where);
    await tester.tap(find.text('Stop'));
    expect(app.calls, isEmpty);
    expect(send.calls, isEmpty);

    await tester.pump(kPopupSettle);
    await tester.tap(find.text('Stop'));
    expect(app.calls, ['cancelReceiving']);
  });

  for (final code in ['en', 'ru', 'sr']) {
    testWidgets('with the system\'s text twice as large, in "$code", on a '
        'small phone: the rows of both popups hold', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      app.current = app.current.copyWith(language: code);
      await pump(tester, screen: const Size(320, 640));
      const files = [
        FileView(name: 'holiday-in-the-mountains.mp4', bytes: 40 * mb),
        FileView(
          name: 'photo-2.jpg',
          bytes: 3800000,
          stage: FileStage.going,
          through: 2100000,
          progress: Transfer(
            done: 2100000,
            total: 3800000,
            speed: 850000,
            left: Duration(minutes: 3),
          ),
        ),
        FileView(name: 'photo-3.jpg', bytes: 5, stage: FileStage.failed),
        FileView(name: 'photo-4.jpg', bytes: 5, stage: FileStage.done),
      ];
      for (final view in [
        list(files),
        going(),
        const SendView(targets: ['iPad'], phase: SendPhase.over, files: files),
      ]) {
        send.show(view);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$code ${view.phase}');
        send.show(null);
        await tester.pumpAndSettle();
      }
      for (final over in [false, true]) {
        app
          ..receivingLine = app.strings.receiving(2, 4)
          ..show(
            Arrival(
              from: 'Pixel 8',
              count: 4,
              bytes: 50 * mb,
              files: files,
              over: over,
              saved: 1,
            ),
          );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$code arrival $over');
        app.show(null);
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets('long names and long words on a small phone, in Russian and '
      'Serbian: nothing runs over', (tester) async {
    for (final (code, s) in [('ru', ru), ('sr', sr)]) {
      app.current = app.current.copyWith(language: code);
      await pump(tester, screen: const Size(320, 640));
      const long =
          'Отчёт о проделанной работе за четвёртый квартал '
          '2026 года (окончательная версия).docx';
      for (final view in [
        list([
          const FileView(name: long, bytes: 123456789),
          const FileView(name: 'b.pdf', bytes: 5),
        ]),
        going(
          phase: SendPhase.waiting,
          line: s.waitingVpn(['MacBook Pro']),
          detail: s.waitingDetail(1, const Duration(minutes: 10)),
          files: const [
            FileView(
              name: long,
              bytes: 123456789,
              stage: FileStage.going,
              through: 23456789,
              progress: Transfer(
                done: 23456789,
                total: 123456789,
                speed: 1234567,
                left: Duration(minutes: 9),
              ),
            ),
            FileView(name: 'b.pdf', bytes: 5, stage: FileStage.failed),
          ],
        ),
        going(
          phase: SendPhase.over,
          line: s.notFound('MacBook Pro'),
          files: const [FileView(name: long, bytes: 123456789)],
        ),
      ]) {
        send.show(view);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: code);
        expect(find.byType(SendPopup), findsOneWidget);
      }
      send.show(null);
      await tester.pumpAndSettle();
    }
  });
}
