import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/transfer.dart';

import 'fakes.dart';
import 'fit.dart' as fit;

void main() {
  setUpAll(fit.loadWordFont);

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
    bool wordFont = false,
  }) async {
    size(
      tester,
      screen ?? (phone ? const Size(390, 844) : const Size(460, 760)),
    );
    await tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          theme: wordFont
              ? fit.inWordFont(appTheme(Brightness.light))
              : appTheme(Brightness.light),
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
    bool ok = false,
    List<FileView>? files,
  }) => SendView(
    targets: ['iPad'],
    phase: phase,
    ok: ok,
    devices: [
      DeviceView(
        name: 'iPad',
        stage: switch (phase) {
          SendPhase.underWay => DeviceStage.underWay,
          SendPhase.over => ok ? DeviceStage.sent : DeviceStage.failed,
          _ => DeviceStage.waiting,
        },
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

  for (final code in ['en', 'ru', 'sr']) {
    for (final roboto in const [false, true]) {
      testWidgets('${roboto ? 'in Roboto: ' : ''}'
          'with the system\'s text twice as large, in "$code", on a '
          'small phone: the rows of the pages hold', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        app.current = app.current.copyWith(language: code);
        await pump(tester, wordFont: roboto, screen: const Size(320, 640));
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
          const SendView(
            targets: ['iPad'],
            phase: SendPhase.over,
            files: files,
          ),
        ]) {
          send.show(view);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$code ${view.phase}');
          fit.wordsWhole(
            tester,
            '$code ${view.phase}',
            names: [...view.targets, for (final file in view.files) file.name],
          );
          send.show(null);
          await tester.pumpAndSettle();
        }
      });
    }
  }

  testWidgets('long names and long words on a small phone, in Russian and '
      'Serbian: nothing runs over', (tester) async {
    for (final code in ['ru', 'sr']) {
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
