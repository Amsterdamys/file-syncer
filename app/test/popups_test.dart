import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/transfers_page.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'transfer_samples.dart';

// What the host puts on the screen, and when: the review of a list, and
// the page that follows what travels.
void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakeSend send;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
  });
  tearDown(() => send.dispose());

  SendView list([List<FileView>? files]) => SendView(
    targets: const ['iPad'],
    phase: SendPhase.choosing,
    files:
        files ??
        const [
          FileView(name: 'Beach.jpg', bytes: 18 * mb),
          FileView(name: 'Sunset.mov', bytes: 63 * mb, index: 1),
        ],
  );

  for (final desktop in [false, true]) {
    final where = desktop ? 'a computer' : 'a phone';

    group('on $where', () {
      testWidgets('the page of a send goes when the controller has nothing '
          'to show, and comes back when it has', (tester) async {
        await pumpHost(tester, app, send, desktop: desktop);
        send.show(parallel());
        await tester.pumpAndSettle();
        expect(find.byType(TransfersPage), findsOneWidget);

        send.show(null);
        await tester.pumpAndSettle();
        expect(find.byType(TransfersPage), findsNothing);
        expect(find.text('home'), findsOneWidget);

        send.show(list());
        await tester.pumpAndSettle();
        expect(find.text('Review before sending'), findsOneWidget);
        expect(find.byType(TransfersPage), findsNothing);
      });

      testWidgets('the page that follows a send is one and the same while '
          'what it shows changes', (tester) async {
        await pumpHost(tester, app, send, desktop: desktop);
        send.show(list());
        await tester.pumpAndSettle();
        send.show(parallel());
        // At once: the review is not taken away to show home first.
        await tester.pump();
        expect(find.text('home'), findsNothing);
        final first = tester.element(find.byType(TransfersPage));
        await tester.pumpAndSettle();
        expect(find.byType(SendPage), findsNothing);
        send.show(deliveredScene());
        await tester.pumpAndSettle();
        send.show(doneScene());
        await tester.pumpAndSettle();
        expect(tester.element(find.byType(TransfersPage)), same(first));
        expect(find.text('Delivered to iPad'), findsOneWidget);
        expect(find.text('Review before sending'), findsNothing);
      });

      testWidgets('the page of an arrival comes and goes with it, and is '
          'the same page a send then joins', (tester) async {
        await pumpHost(tester, app, send, desktop: desktop);
        app.arriving = receivingProgress;
        app.show(receivingScene());
        await tester.pumpAndSettle();
        final page = tester.element(find.byType(TransfersPage));
        expect(find.text('From iPad'), findsOneWidget);
        send.show(parallel(first: 'Pixel 8'));
        await tester.pumpAndSettle();
        expect(find.byType(TransfersPage), findsOneWidget);
        expect(tester.element(find.byType(TransfersPage)), same(page));
        app.show(null);
        await tester.pumpAndSettle();
        expect(tester.element(find.byType(TransfersPage)), same(page));
        expect(find.text('To Pixel 8'), findsOneWidget);
        send.show(null);
        await tester.pumpAndSettle();
        expect(find.byType(TransfersPage), findsNothing);
        expect(find.text('home'), findsOneWidget);
      });
    });
  }

  for (final code in ['en', 'ru', 'sr']) {
    for (final roboto in const [false, true]) {
      testWidgets('${roboto ? 'in Roboto: ' : ''}'
          'with the system\'s text twice as large, in "$code", on a '
          'small phone: the pages hold', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        app.current = app.current.copyWith(language: code);
        await pumpHost(
          tester,
          app,
          send,
          wordFont: roboto,
          size: const Size(320, 640),
        );
        for (final view in [
          list(),
          parallel(),
          waitingScene(),
          approvalScene(),
          severalScene(),
          timeoutScene(),
          textFailedScene(),
        ]) {
          send.show(view);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$code ${view.phase}');
          fit.wordsWhole(
            tester,
            '$code ${view.phase}',
            names: [
              ...view.targets,
              for (final file in view.files) file.name,
              for (final device in view.devices)
                for (final file in device.files) file.name,
            ],
          );
          send.show(null);
          await tester.pumpAndSettle();
        }
        app.arriving = receivingProgress;
        for (final arrival in [receivingScene(), savedScene(), cutScene()]) {
          app.show(arrival);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: code);
          fit.wordsWhole(
            tester,
            '$code arrival',
            names: [for (final file in arrival.files) file.name],
          );
          app.show(null);
          await tester.pumpAndSettle();
        }
      });
    }
  }

  testWidgets('long names and long words on a small phone, in Russian and '
      'Serbian: nothing runs over', (tester) async {
    for (final code in ['ru', 'sr']) {
      app.current = app.current.copyWith(language: code);
      await pumpHost(tester, app, send, size: const Size(320, 640));
      const long =
          'Отчёт о проделанной работе за четвёртый квартал '
          '2026 года (окончательная версия).docx';
      const files = [
        FileView(
          name: long,
          bytes: 123456789,
          stage: FileStage.going,
          through: 23456789,
        ),
        FileView(name: 'b.pdf', bytes: 5, stage: FileStage.failed, index: 1),
      ];
      for (final view in [
        list(files),
        sendOf([sendingTo('iPad', files)], files: files),
        sendOf([awaited('iPad', files: files)], files: files),
      ]) {
        send.show(view);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: code);
      }
      send.show(null);
      await tester.pumpAndSettle();
    }
  });
}
