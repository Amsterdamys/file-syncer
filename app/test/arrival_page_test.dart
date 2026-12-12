import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/arrival_page.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/transfer_parts.dart';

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

  /// The app's home with the host of the pages around it.
  Future<void> pump(
    WidgetTester tester, {
    bool phone = true,
    Size? screen,
    String home = '',
    bool wordFont = false,
  }) async {
    tester.view.physicalSize =
        screen ?? (phone ? const Size(390, 844) : const Size(900, 700));
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
            home: home,
            child: const Scaffold(body: Center(child: Text('home'))),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  const going = FileView(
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
  );

  Arrival arriving({
    bool over = false,
    bool ok = false,
    bool stopped = false,
    int saved = 1,
    String from = 'Pixel 8',
    String? folder,
    List<FileView>? files,
  }) => Arrival(
    from: from,
    folder: folder,
    count: 3,
    bytes: 47900000,
    over: over,
    ok: ok,
    stopped: stopped,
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
          going,
          FileView(name: 'holiday.mp4', bytes: 40 * mb),
        ],
  );

  /// Shows [arrival] as the controller would while it comes in.
  void comes(Arrival arrival) {
    app
      ..receivingLine = 'Receiving file 2 of 3…'
      ..arriving = const Transfer(
        done: 21200000,
        total: 47900000,
        speed: 4200000,
        left: Duration(seconds: 7),
      )
      ..show(arrival);
  }

  testWidgets('the heading says how the arrival stands', (tester) async {
    await pump(tester);
    comes(arriving());
    await tester.pumpAndSettle();
    expect(find.byType(ArrivalPage), findsOneWidget);
    expect(find.text('Receiving files'), findsOneWidget);
    expect(find.text('3 files · 47.9 MB'), findsOneWidget);

    app
      ..receivingLine = null
      ..show(arriving(over: true, ok: true, saved: 3));
    await tester.pumpAndSettle();
    expect(find.text('Files saved'), findsOneWidget);

    app.show(arriving(over: true, stopped: true));
    await tester.pumpAndSettle();
    expect(find.text('Receiving stopped'), findsOneWidget);

    app.show(arriving(over: true));
    await tester.pumpAndSettle();
    expect(find.text('Receiving interrupted'), findsOneWidget);
    expect(find.text('Files saved'), findsNothing);
  });

  testWidgets('the sender is one row: how far, that it saves, a bar named '
      'after it, and the files under it', (tester) async {
    await pump(tester);
    comes(arriving());
    await tester.pumpAndSettle();
    expect(find.text('From'), findsOneWidget);
    expect(find.text('Pixel 8'), findsOneWidget);
    expect(find.text('Saving'), findsOneWidget);
    expect(find.text('44%'), findsOneWidget);
    final bars = tester.widgetList<Meter>(find.byType(Meter)).toList();
    // The sender's, and the file that is under way.
    expect(bars.map((bar) => bar.label), ['Pixel 8', 'photo-2.jpg']);
    expect(bars.first.fraction, closeTo(21.2 / 47.9, 0.001));
    expect(bars.first.thickness, 5);
    expect(bars.last.thickness, 4);
    // The files stand inside the row on a phone, with no heading.
    expect(find.text('Saved'), findsOneWidget);
    expect(find.text('55%'), findsOneWidget);
    expect(find.text('Queued'), findsOneWidget);
  });

  testWidgets('Stop receiving stops this arrival, Hide keeps it', (
    tester,
  ) async {
    await pump(tester);
    comes(arriving());
    await tester.pumpAndSettle();
    await tester.pump(kPopupSettle);
    await tester.tap(find.text('Stop receiving'));
    await tester.pump();
    expect(app.calls, ['cancelReceiving']);
    await tester.tap(find.text('Hide'));
    await tester.pump();
    expect(app.calls, ['cancelReceiving', 'closeArrival']);
  });

  testWidgets('a tap that was meant for something else does not stop it: '
      'the buttons wait', (tester) async {
    await pump(tester);
    comes(arriving());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Stop receiving'));
    await tester.tap(find.text('Hide'));
    expect(app.calls, isEmpty);
    await tester.pump(kPopupSettle);
    await tester.tap(find.text('Stop receiving'));
    expect(app.calls, ['cancelReceiving']);
  });

  testWidgets('saved files say where they are', (tester) async {
    await pump(tester);
    app.show(arriving(over: true, ok: true, saved: 3));
    await tester.pumpAndSettle();
    // The sender and each of the files that were saved.
    expect(find.text('Saved'), findsNWidgets(2));
    // The sender's word is the colour of what went well, not of a problem.
    final sender = find.text('Saved').first;
    final palette = Palette.of(tester.element(sender));
    expect(tester.widget<Text>(sender).style!.color, palette.good);
    expect(tester.widget<Text>(sender).style!.color, isNot(palette.danger));
    expect(find.text('/Users/me/Documents/phone-screenshots'), findsOneWidget);
    expect(find.text('Stop receiving'), findsNothing);
    expect(find.text('Hide'), findsNothing);
    expect(find.text('Close'), findsOneWidget);
    expect(
      find.text('Completed files stay in your receiving folder.'),
      findsNothing,
    );
  });

  testWidgets('a finished arrival names its own folder, not the current one', (
    tester,
  ) async {
    await pump(tester);
    app.show(
      arriving(
        over: true,
        ok: true,
        saved: 3,
        folder: '/Users/me/Documents/earlier-place',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('/Users/me/Documents/earlier-place'), findsOneWidget);
    expect(find.text('/Users/me/Documents/phone-screenshots'), findsNothing);
  });

  testWidgets('on a computer the folder is written short', (tester) async {
    await pump(tester, phone: false, home: '/Users/me');
    app.show(arriving(over: true, ok: true, saved: 3));
    await tester.pumpAndSettle();
    expect(find.text('~/Documents/phone-screenshots'), findsOneWidget);
  });

  testWidgets('a cut-off arrival counts what was saved, names the files that '
      'did not come and says what stays', (tester) async {
    await pump(tester);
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
    expect(find.text('1 of 3 saved'), findsOneWidget);
    final danger = Palette.of(tester.element(find.text('1 of 3 saved'))).danger;
    expect(tester.widget<Text>(find.text('1 of 3 saved')).style!.color, danger);
    expect(find.text('Not received'), findsNWidgets(2));
    expect(
      find.text('Completed files stay in your receiving folder.'),
      findsOneWidget,
    );
    expect(find.text('Close'), findsOneWidget);
    expect(find.text('Stop receiving'), findsNothing);
    // No folder line for what did not all come.
    expect(find.text('/Users/me/Documents/phone-screenshots'), findsNothing);
  });

  testWidgets('Back hides it while it comes in and closes it when over', (
    tester,
  ) async {
    await pump(tester);
    comes(arriving());
    await tester.pumpAndSettle();
    await tester.pump(kPopupSettle);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(app.calls, ['closeArrival']);
    expect(find.byType(ArrivalPage), findsOneWidget);

    app
      ..receivingLine = null
      ..show(arriving(over: true, ok: true, saved: 3));
    await tester.pumpAndSettle();
    await tester.pump(kPopupSettle);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(app.calls, ['closeArrival', 'closeArrival']);
  });

  testWidgets('Back and Escape wait out the settle, as on the sending page: '
      'right after the page opened by itself they do nothing', (tester) async {
    await pump(tester, phone: false);
    comes(arriving());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.binding.handlePopRoute();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(app.calls, isEmpty);
    await tester.pump(kPopupSettle);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(app.calls, ['closeArrival']);
  });

  testWidgets('Escape does what Back does, on a computer', (tester) async {
    await pump(tester, phone: false);
    comes(arriving());
    await tester.pumpAndSettle();
    await tester.pump(kPopupSettle);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(app.calls, ['closeArrival']);
  });

  testWidgets('the sender row opens and closes its files on a phone; from 600 '
      'wide they stand beside it', (tester) async {
    await pump(tester, screen: const Size(390, 844));
    comes(arriving());
    await tester.pumpAndSettle();
    expect(find.text('photo-1.jpg'), findsOneWidget);
    await tester.tap(find.text('Pixel 8'));
    await tester.pumpAndSettle();
    expect(find.text('photo-1.jpg'), findsNothing);
    await tester.tap(find.text('Pixel 8'));
    await tester.pumpAndSettle();
    expect(find.text('photo-1.jpg'), findsOneWidget);

    await pump(tester, phone: false, screen: const Size(900, 700));
    // Beside the sender, always shown; and a row to open nothing.
    expect(find.text('photo-1.jpg'), findsOneWidget);
    expect(find.byIcon(Icons.expand_more), findsNothing);
  });

  testWidgets('goes when the controller has none, and a tap beside it does '
      'not close it', (tester) async {
    await pump(tester);
    comes(arriving());
    await tester.pumpAndSettle();
    expect(find.byType(ArrivalPage), findsOneWidget);
    await tester.pump(kPopupSettle);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byType(ArrivalPage), findsOneWidget);
    expect(app.calls, isEmpty);
    app.show(null);
    await tester.pumpAndSettle();
    expect(find.byType(ArrivalPage), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  for (final phone in [true, false]) {
    testWidgets('on ${phone ? 'a phone' : 'a computer'} it opens over the '
        'page of a send, and leaves it there when it goes; and when the '
        'send goes, it stays', (tester) async {
      await pump(tester, phone: phone);
      const review = SendView(
        targets: ['iPad'],
        phase: SendPhase.choosing,
        files: [FileView(name: 'photo-1.jpg', bytes: 4100000)],
      );
      send.show(review);
      await tester.pumpAndSettle();
      comes(arriving());
      await tester.pumpAndSettle();
      expect(find.byType(ArrivalPage), findsOneWidget);
      app.show(null);
      await tester.pumpAndSettle();
      expect(find.byType(ArrivalPage), findsNothing);
      expect(find.text('Review files'), findsOneWidget);

      comes(arriving());
      await tester.pumpAndSettle();
      send.show(null);
      await tester.pumpAndSettle();
      expect(find.text('Review files'), findsNothing);
      expect(find.byType(ArrivalPage), findsOneWidget);
    });
  }

  testWidgets('Close on a finished arrival asks the controller to close it', (
    tester,
  ) async {
    await pump(tester);
    app.show(arriving(over: true, ok: true, saved: 3));
    await tester.pumpAndSettle();
    expect(find.text('Files saved'), findsOneWidget);
    await tester.pump(kPopupSettle);
    await tester.tap(find.text('Close'));
    await tester.pump();
    expect(app.calls, ['closeArrival']);
  });

  const longName =
      'Отчёт о проделанной работе за четвёртый квартал 2026 года '
      '(окончательная версия).docx';
  const longSender = 'Xiaomi 11T Pro рабочий телефон 12';

  for (final code in ['en', 'ru', 'sr']) {
    for (final scale in [1.0, 2.0]) {
      for (final (phone, size) in [
        (true, const Size(320, 568)),
        // The phone of the pass on the emulator.
        (true, const Size(411, 914)),
        (false, const Size(420, 540)),
      ]) {
        for (final roboto in scale == 2 ? const [false, true] : const [false]) {
          testWidgets('${roboto ? 'in Roboto: ' : ''}'
              'holds in "$code" at x$scale on '
              '${size.width.toInt()} x ${size.height.toInt()}: nothing '
              'overflows, the buttons can be hit, the names are not cut to '
              'nothing, no word is cut over two lines', (tester) async {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            app.current = app.current.copyWith(language: code);
            await pump(tester, wordFont: roboto, phone: phone, screen: size);
            final s = app.strings;
            expect(longSender.length, 33);
            final cases = <(String, Arrival, List<String>)>[
              (
                'live',
                arriving(
                  from: longSender,
                  files: const [
                    FileView(
                      name: longName,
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
                    FileView(name: 'c.jpg', bytes: 5),
                  ],
                ),
                [s.stopReceiving, s.hide],
              ),
              (
                'saved',
                arriving(
                  over: true,
                  ok: true,
                  saved: 3,
                  from: longSender,
                  files: const [
                    FileView(
                      name: longName,
                      bytes: 123456789,
                      stage: FileStage.done,
                    ),
                  ],
                ),
                [s.close],
              ),
              (
                'cut off',
                arriving(
                  over: true,
                  from: longSender,
                  files: const [
                    FileView(
                      name: longName,
                      bytes: 123456789,
                      stage: FileStage.done,
                    ),
                    FileView(name: 'b.pdf', bytes: 5, stage: FileStage.failed),
                  ],
                ),
                [s.close],
              ),
            ];
            for (final (name, arrival, buttons) in cases) {
              comes(arrival);
              if (arrival.over) app.receivingLine = null;
              app.notifyListeners();
              await tester.pumpAndSettle();
              final reason = '$code x$scale $name';
              expect(tester.takeException(), isNull, reason: reason);
              for (final label in buttons) {
                expect(
                  find.text(label).hitTestable(),
                  findsOneWidget,
                  reason: '$reason: $label',
                );
                // All of it, not only its middle, is in the window.
                expect(
                  tester.getRect(find.widgetWithText(TextButton, label)).bottom,
                  lessThanOrEqualTo(size.height),
                  reason: '$reason: $label',
                );
              }
              fit.wordsWhole(
                tester,
                reason,
                names: const [longSender, longName, 'b.pdf', 'c.jpg'],
              );
              for (final text in [longSender, longName]) {
                final found = find.text(text);
                if (found.evaluate().isEmpty) continue;
                expect(
                  tester.getSize(found.first).width,
                  greaterThan(40),
                  reason: '$reason: $text',
                );
              }
              app.show(null);
              await tester.pumpAndSettle();
            }
          });
        }
      }
    }
  }
}
