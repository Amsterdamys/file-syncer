import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/recent_files.dart';
import 'package:screensync/src/recent_page.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/transfers_page.dart';
import 'package:screensync/src/widgets.dart' show chooseRecentToSend;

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

      group('recent files that were chosen', () {
        final gone = find.byType(RecentPage, skipOffstage: false);

        Future<void> choose(WidgetTester tester) async {
          app.fakeShell.recent = RecentFound([
            RecentFile(path: '/x/a.jpg', bytes: 1000, at: DateTime.now()),
          ]);
          await pumpHost(tester, app, send, desktop: desktop);
          unawaited(
            chooseRecentToSend(tester.element(find.text('home')), app, send),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('a.jpg'));
          await tester.pumpAndSettle();
          expect(find.text('home'), findsNothing);
          await tester.tap(find.text('Review 1 file'));
        }

        testWidgets('turn into the review with nothing of home in between, '
            'and home is what lies under it', (tester) async {
          send.whenPrepared = () => send.show(list());
          await choose(tester);
          for (var i = 0; i < 60; i++) {
            await tester.pump(const Duration(milliseconds: 16));
            expect(find.text('home'), findsNothing, reason: 'frame $i');
          }
          expect(find.text('Review before sending'), findsOneWidget);
          expect(gone, findsNothing);
          expect(send.calls, ['prepare 1']);
          send.show(null);
          await tester.pumpAndSettle();
          expect(find.text('home'), findsOneWidget);
        });

        testWidgets('and came to nothing leave home', (tester) async {
          await choose(tester);
          await tester.pumpAndSettle();
          expect(gone, findsNothing);
          expect(find.text('home'), findsOneWidget);
        });

        testWidgets('are there again when the review goes before it has come '
            'in, and can be chosen once more', (tester) async {
          send.whenPrepared = () => send.show(list());
          await choose(tester);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
          send.show(null);
          await tester.pumpAndSettle();
          expect(find.text('Review 1 file').hitTestable(), findsOneWidget);
          await tester.tap(find.text('Review 1 file'));
          await tester.pumpAndSettle();
          expect(find.text('Review before sending'), findsOneWidget);
          expect(gone, findsNothing);
        });

        testWidgets('take the place of a list that is reviewed already, and '
            'its page is there again', (tester) async {
          await pumpHost(tester, app, send, desktop: desktop);
          send.show(list());
          await tester.pumpAndSettle();
          app.fakeShell.recent = RecentFound([
            RecentFile(path: '/x/a.jpg', bytes: 1000, at: DateTime.now()),
          ]);
          send.whenPrepared = () =>
              send.show(list(const [FileView(name: 'a.jpg', bytes: 1000)]));
          unawaited(
            chooseRecentToSend(
              tester.element(find.text('Review before sending')),
              app,
              send,
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('a.jpg'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Review 1 file'));
          await tester.pumpAndSettle();
          expect(gone, findsNothing);
          expect(find.text('Review before sending'), findsOneWidget);
          expect(find.text('Beach.jpg'), findsNothing);
        });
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

  testWidgets('a page that the system took away while its controller '
      'still has something for it comes back', (tester) async {
    await pumpHost(tester, app, send);
    send.show(list());
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    // The controller of the tests keeps its list.
    expect(send.calls, ['closeShown']);
    expect(find.byType(SendPage), findsNothing);
    send.show(list());
    await tester.pumpAndSettle();
    expect(find.byType(SendPage), findsOneWidget);
    send.show(null);
    await tester.pumpAndSettle();
    expect(find.byType(SendPage), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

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
