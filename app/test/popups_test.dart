import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/sheets.dart';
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
    devices: [
      DeviceView(
        name: 'iPad',
        stage: switch (phase) {
          SendPhase.underWay => DeviceStage.underWay,
          SendPhase.over => ok ? DeviceStage.sent : DeviceStage.failed,
          _ => DeviceStage.waiting,
        },
        line: (s) => s.deviceWaits,
        step: phase == SendPhase.underWay ? SendStage.sending : null,
        away: phase == SendPhase.waiting,
        left: const Duration(minutes: 10),
      ),
    ],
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

    group('on $where, the popup', () {
      testWidgets('goes when the controller has nothing to show, and '
          'comes back when it has', (tester) async {
        await pump(tester, phone: phone);
        send.show(going());
        await tester.pumpAndSettle();
        expect(find.byType(SendPage), findsOneWidget);

        send.show(null);
        await tester.pumpAndSettle();
        expect(find.byType(SendPage), findsNothing);
        expect(find.text('home'), findsOneWidget);

        send.show(list());
        await tester.pumpAndSettle();
        expect(find.text('Review files'), findsOneWidget);
      });

      testWidgets('is one and the same while what it shows changes', (
        tester,
      ) async {
        await pump(tester, phone: phone);
        send.show(list());
        await tester.pumpAndSettle();
        final first = tester.element(find.byType(SendPage));
        send.show(going());
        // At once: it is not taken away and put up again from below.
        await tester.pump();
        expect(tester.element(find.byType(SendPage)), same(first));
        await tester.pumpAndSettle();
        send.show(going(phase: SendPhase.over, ok: true));
        await tester.pumpAndSettle();
        expect(tester.element(find.byType(SendPage)), same(first));
        expect(find.text('Files sent'), findsOneWidget);
        expect(find.text('Review files'), findsNothing);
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
        expect(find.byType(SendPage), findsOneWidget);

        // And the other way round: the send's popup goes, the arrival's
        // stays.
        app.show(arriving());
        await tester.pumpAndSettle();
        send.show(null);
        await tester.pumpAndSettle();
        expect(find.byType(SendPage), findsNothing);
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
        expect(find.byType(SendPage), findsOneWidget);
      }
      send.show(null);
      await tester.pumpAndSettle();
    }
  });
}
