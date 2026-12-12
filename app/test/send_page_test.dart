import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/file_names.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync/src/send_page.dart';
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

  /// The app's home with the host of the pages around it.
  Future<void> pump(
    WidgetTester tester, {
    bool phone = true,
    Size? screen,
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
            child: const Scaffold(body: Center(child: Text('home'))),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  const sampleFiles = [
    FileView(name: 'Itinerary.pdf', bytes: 2400000),
    FileView(name: 'Coast.jpg', bytes: 5800000),
    FileView(name: 'Harbour walk.mp4', bytes: 42000000),
  ];

  SendView review({
    List<String> targets = const ['MacBook Pro', 'iPad', 'Windows laptop'],
    List<FileView> files = sampleFiles,
  }) => SendView(targets: targets, phase: SendPhase.choosing, files: files);

  Finder chip(String name) =>
      find.descendant(of: find.byType(NameChip), matching: find.text(name));

  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';
    testWidgets(
      'on $where: the review names every recipient and lists every file with its '
      'size',
      (tester) async {
        await pump(tester, phone: phone);
        send.show(review());
        await tester.pumpAndSettle();
        expect(find.byType(SendPage), findsOneWidget);
        expect(find.text('Review files'), findsOneWidget);
        expect(find.text('3 files · 50.2 MB per device'), findsOneWidget);
        expect(find.text('Recipients'), findsOneWidget);
        expect(find.byType(NameChip), findsNWidgets(3));
        for (final name in ['MacBook Pro', 'iPad', 'Windows laptop']) {
          expect(chip(name), findsOneWidget, reason: name);
        }
        expect(find.text('Files'), findsOneWidget);
        expect(find.text('3 files'), findsOneWidget);
        for (final (name, size) in [
          ('Itinerary.pdf', '2.4 MB'),
          ('Coast.jpg', '5.8 MB'),
          ('Harbour walk.mp4', '42.0 MB'),
        ]) {
          expect(find.text(name), findsOneWidget, reason: name);
          expect(find.text(size), findsOneWidget, reason: name);
        }
        expect(tester.takeException(), isNull);
        expect(find.text('Stop sending'), findsNothing);
      },
    );
  }
  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';
    testWidgets('on $where: one recipient: Recipient, and no per device', (
      tester,
    ) async {
      await pump(tester, phone: phone);
      send.show(
        review(
          targets: const ['Pixel 8'],
          files: const [FileView(name: 'Itinerary.pdf', bytes: 2400000)],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Recipient'), findsOneWidget);
      expect(find.text('Recipients'), findsNothing);
      expect(find.text('1 file · 2.4 MB'), findsOneWidget);
      expect(find.byType(NameChip), findsOneWidget);
    });
  }
  testWidgets('the file rows show their kind: a picture, a film, a file', (
    tester,
  ) async {
    await pump(tester);
    send.show(review());
    await tester.pumpAndSettle();
    final tiles = tester.widgetList<FileTile>(find.byType(FileTile)).toList();
    expect(
      [
        for (final tile in tiles)
          tester
              .widget<SymbolIcon>(
                find.descendant(
                  of: find.byWidget(tile),
                  matching: find.byType(SymbolIcon),
                ),
              )
              .symbol,
      ],
      [Symbol.file, Symbol.image, Symbol.film],
    );
  });

  test('files get their kind', () {
    expect(fileKind('Coast.JPG'), FileKind.image);
    expect(fileKind('scan.heic'), FileKind.image);
    expect(fileKind('Harbour walk.mp4'), FileKind.video);
    expect(fileKind('clip.MOV'), FileKind.video);
    expect(fileKind('notes'), FileKind.other);
    expect(fileKind('Itinerary.pdf'), FileKind.other);
  });

  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';
    testWidgets('on $where: the minus takes that file out', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, phone: phone);
      send.show(review());
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.byTooltip('Don’t send Coast.jpg')),
        matchesSemantics(
          tooltip: 'Don’t send Coast.jpg',
          isButton: true,
          isEnabled: true,
          isFocusable: true,
          hasEnabledState: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      await tester.tap(find.byTooltip('Don’t send Coast.jpg'));
      await tester.pump();
      expect(send.calls, ['leaveOut 1']);
      handle.dispose();
    });
  }
  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';
    testWidgets('on $where: Cancel gives the list up, Send sends it', (
      tester,
    ) async {
      await pump(tester, phone: phone);
      send.show(review());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pump();
      expect(send.calls, ['closeShown']);
      await tester.tap(find.text('Send'));
      await tester.pump();
      expect(send.calls, ['closeShown', 'sendPrepared']);
      // The controller did not take it away: it is still there.
      expect(find.byType(SendPage), findsOneWidget);
    });
  }
  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';
    testWidgets(
      'on $where: Back is Cancel, and a tap beside the page does nothing',
      (tester) async {
        await pump(tester, phone: phone);
        send.show(review());
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(send.calls, isEmpty);
        expect(find.byType(SendPage), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(send.calls, ['closeShown']);
        expect(find.byType(SendPage), findsOneWidget);
      },
    );
  }
  testWidgets('Escape is Cancel on a computer', (tester) async {
    await pump(tester, phone: false);
    send.show(review());
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(send.calls, ['closeShown']);
  });

  testWidgets('while another send runs the review says it starts after it', (
    tester,
  ) async {
    await pump(tester);
    send.show(review());
    await tester.pumpAndSettle();
    expect(
      find.text('Starts when the transfer under way is over.'),
      findsNothing,
    );
    send.busySending = true;
    send.show(review());
    await tester.pumpAndSettle();
    expect(
      find.text('Starts when the transfer under way is over.'),
      findsOneWidget,
    );
  });

  testWidgets('the page takes its sizes from the design: the title follows '
      'the width, the body and the foot are centred and padded', (
    tester,
  ) async {
    await pump(tester, screen: const Size(390, 844));
    send.show(review());
    await tester.pumpAndSettle();
    final title = tester.widget<Text>(find.text('Review files'));
    expect(title.style!.fontSize, closeTo(390 * 0.078, 0.01));
    expect(tester.getTopLeft(find.text('Review files')).dx, 20);
    send.show(null);
    await tester.pumpAndSettle();

    // A phone at 800: the body is 740 wide, centred, with 36 inside.
    await pump(tester, screen: const Size(800, 600));
    send.show(review());
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Review files')).dx, 30 + 36);
    expect(tester.widget<Text>(find.text('Review files')).style!.fontSize, 35);
    send.show(null);
    await tester.pumpAndSettle();

    // A computer at 1300: the screen is 1100 wide in the middle, the body
    // 880 in that; the foot's buttons stop 146 before the screen's end.
    await pump(tester, phone: false, screen: const Size(1300, 700));
    send.show(review());
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Review files')).dx, 100 + 110 + 36);
    expect(
      tester.getTopRight(find.widgetWithText(TextButton, 'Send')).dx,
      100 + 1100 - 146,
    );
  });

  testWidgets('at 600 wide the buttons stand right, at least 130 wide; below '
      'that they share the width', (tester) async {
    await pump(tester, screen: const Size(599, 800));
    send.show(review());
    await tester.pumpAndSettle();
    final cancel = tester.getRect(find.widgetWithText(TextButton, 'Cancel'));
    final sendRect = tester.getRect(find.widgetWithText(TextButton, 'Send'));
    expect(cancel.left, 20);
    expect(sendRect.right, 599 - 20);
    expect(cancel.height, 48);
    expect(sendRect.left - cancel.right, 9);
    send.show(null);
    await tester.pumpAndSettle();

    await pump(tester, screen: const Size(700, 800));
    send.show(review());
    await tester.pumpAndSettle();
    final c = tester.getRect(find.widgetWithText(TextButton, 'Cancel'));
    final s = tester.getRect(find.widgetWithText(TextButton, 'Send'));
    expect(s.right, 700 - 36);
    expect(c.width, greaterThanOrEqualTo(130));
    expect(s.width, greaterThanOrEqualTo(130));
    expect(c.left, greaterThan(100));
  });

  testWidgets(
    'at 320 × 568 in Russian with long names, nothing overflows and Send '
    'is reached',
    (tester) async {
      app.current = app.current.copyWith(language: 'ru');
      await pump(tester, screen: const Size(320, 568));
      send.show(
        review(
          targets: const [
            'Рабочий ноутбук с очень длинным названием устройства',
            'Windows laptop',
          ],
          files: const [
            FileView(
              name:
                  'Отчёт о проделанной работе за четвёртый квартал 2026 года '
                  '(окончательная версия).docx',
              bytes: 123456789,
            ),
            FileView(name: 'b.pdf', bytes: 5),
            FileView(name: 'c.jpg', bytes: 5),
            FileView(name: 'd.mp4', bytes: 5),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Отправить'), findsOneWidget);
      expect(find.text('Отмена'), findsOneWidget);
      // The list scrolls under the foot; the foot is on the screen.
      expect(
        tester.getRect(find.widgetWithText(TextButton, 'Отправить')).bottom,
        lessThanOrEqualTo(568),
      );
      // At 350 or less the body is padded 13.
      expect(tester.getTopLeft(find.text('Проверьте файлы')).dx, 13);
    },
  );

  testWidgets('after Send the same page shows the send, with its two buttons', (
    tester,
  ) async {
    await pump(tester);
    send.show(review());
    await tester.pumpAndSettle();
    final page = tester.element(find.byType(SendPage));
    send.show(
      SendView(
        targets: const ['iPad'],
        phase: SendPhase.underWay,
        files: sampleFiles,
        devices: [
          DeviceView(
            name: 'iPad',
            stage: DeviceStage.underWay,
            step: SendStage.sending,
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.element(find.byType(SendPage)), same(page));
    expect(find.text('Sending files'), findsOneWidget);
    expect(find.text('Hide'), findsOneWidget);
    expect(find.text('Stop sending'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
  });

  testWidgets('two hundred files: the page scrolls, the buttons stay in '
      'reach', (tester) async {
    await pump(tester);
    send.show(
      review(
        files: [
          for (var i = 0; i < 200; i++)
            FileView(name: 'photo-$i.jpg', bytes: 1000 + i),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final button = tester.getRect(find.widgetWithText(TextButton, 'Send'));
    expect(button.bottom, lessThanOrEqualTo(844));
    expect(button.top, greaterThan(0));
    await tester.scrollUntilVisible(
      find.text('photo-199.jpg'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('photo-199.jpg'), findsOneWidget);
    expect(tester.getRect(find.widgetWithText(TextButton, 'Send')), button);
  });

  testWidgets('the page-level focus is no Tab stop', (tester) async {
    await pump(tester);
    send.show(review());
    await tester.pumpAndSettle();
    final focus = tester.widget<Focus>(
      find.descendant(
        of: find.byType(SendPage),
        matching: find.byWidgetPredicate((w) => w is Focus && w.autofocus),
      ),
    );
    expect(focus.skipTraversal, isTrue);
  });

  for (final code in ['en', 'ru', 'sr']) {
    for (final scale in [1.0, 2.0]) {
      for (final (label, phone, size) in [
        ('a 320 × 568 phone', true, const Size(320, 568)),
        ('a 420 × 540 window', false, const Size(420, 540)),
      ]) {
        for (final roboto in scale == 2 ? const [false, true] : const [false]) {
          testWidgets('${roboto ? 'in Roboto: ' : ''}'
              'the review in "$code" at text ×$scale on $label: nothing '
              'overflows, the buttons are reachable, long names stay', (
            tester,
          ) async {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            app.current = app.current.copyWith(language: code);
            final s = app.strings;
            await pump(tester, wordFont: roboto, phone: phone, screen: size);
            const longName = 'Office laptop with a very long device name';
            const longFile =
                'Quarterly-report-final-version-with-a-very-long-name.docx';
            send.show(
              review(
                targets: const [longName, 'Windows laptop'],
                files: const [
                  FileView(name: longFile, bytes: 123456789),
                  FileView(name: 'b.pdf', bytes: 5),
                ],
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            fit.wordsWhole(tester, 'here');
            expect(find.text(longName), findsOneWidget);
            expect(find.text(longFile), findsOneWidget);
            for (final label in [s.cancel, s.send]) {
              final button = find.widgetWithText(TextButton, label);
              expect(button.hitTestable(), findsOneWidget, reason: label);
              expect(
                tester.getRect(button).bottom,
                lessThanOrEqualTo(size.height),
                reason: label,
              );
            }
            // Each may end in "…", but shows enough of itself to be read.
            for (final name in [longName, longFile]) {
              await tester.ensureVisible(find.text(name));
              await tester.pumpAndSettle();
              expect(
                tester.getSize(find.text(name)).width,
                greaterThan(40),
                reason: name,
              );
            }
          });
        }
      }
    }
  }

  // ---- the page of a send that has been sent ----

  DeviceView device(
    String name,
    DeviceStage stage, {
    SendStage? step,
    bool away = false,
    bool busy = false,
    Duration? left,
    SendResult? result,
    Transfer? progress,
    String Function(Strings s)? line,
  }) => DeviceView(
    name: name,
    stage: stage,
    line: line ?? (s) => s.deviceWaits,
    progress: progress,
    step: step,
    away: away,
    busy: busy,
    left: left,
    result: result,
  );

  SendResult result(
    SendEnd end, {
    String target = 'iPad',
    int total = 3,
    int sent = 0,
    bool vpn = false,
    OfferKind kind = OfferKind.files,
  }) => SendResult(
    end: end,
    kind: kind,
    target: target,
    total: total,
    sent: sent,
    failed: 0,
    vpn: vpn,
  );

  SendView going(
    List<DeviceView> devices, {
    SendPhase phase = SendPhase.underWay,
    List<FileView>? files,
    OfferKind kind = OfferKind.files,
  }) => SendView(
    targets: [for (final d in devices) d.name],
    phase: phase,
    files: files ?? sampleFiles,
    devices: devices,
    kind: kind,
  );

  const live = Transfer(
    done: 21200000,
    total: 50200000,
    speed: 4200000,
    left: Duration(minutes: 1),
  );

  DeviceView sending(String name) => device(
    name,
    DeviceStage.underWay,
    step: SendStage.sending,
    progress: live,
  );
  DeviceView sent(String name) => device(name, DeviceStage.sent);
  DeviceView waiting(String name) => device(name, DeviceStage.waiting);
  DeviceView lost(String name) => device(
    name,
    DeviceStage.failed,
    result: result(SendEnd.connectionLost, target: name, sent: 1),
    line: (s) => s.partThen(1, 3, s.briefLost),
  );

  test('the heading says what the send does', () {
    String heading(SendView view) => sendHeading(view, en);
    // 1
    expect(heading(review()), 'Review files');
    // 2
    expect(heading(going([sending('iPad')])), 'Sending files');
    expect(
      heading(going([sending('iPad')], kind: OfferKind.text)),
      'Sending text',
    );
    expect(
      heading(
        going([device('iPad', DeviceStage.underWay, step: SendStage.looking)]),
      ),
      'Sending files',
    );
    // 3
    expect(
      heading(
        going([
          sent('Pixel 8'),
          device('iPad', DeviceStage.underWay, step: SendStage.asking),
        ]),
      ),
      'Waiting for approval',
    );
    // 4: a device that does not answer comes before one that is busy.
    expect(
      heading(
        going([
          sent('Pixel 8'),
          device('iPad', DeviceStage.waiting, away: true, busy: true),
          device('Windows laptop', DeviceStage.waiting, away: true),
        ], phase: SendPhase.waiting),
      ),
      'Waiting for a device',
    );
    expect(
      heading(
        going([
          device('iPad', DeviceStage.waiting, away: true, busy: true),
          waiting('Windows laptop'),
        ], phase: SendPhase.waiting),
      ),
      'Waiting for a busy device',
    );
    expect(
      heading(
        going([sent('Pixel 8'), waiting('iPad')], phase: SendPhase.waiting),
      ),
      'Waiting its turn',
    );
    // 5
    expect(
      heading(going([sent('Pixel 8'), sent('iPad')], phase: SendPhase.over)),
      'Files sent',
    );
    expect(
      heading(
        going([sent('iPad')], phase: SendPhase.over, kind: OfferKind.text),
      ),
      'Text sent',
    );
    // 6
    SendView ended(List<SendEnd> ends, {List<int> sentOf = const []}) => going([
      for (final (i, end) in ends.indexed)
        end == SendEnd.done
            ? sent('Device $i')
            : device(
                'Device $i',
                DeviceStage.failed,
                result: result(
                  end,
                  target: 'Device $i',
                  sent: i < sentOf.length ? sentOf[i] : 0,
                ),
              ),
    ], phase: SendPhase.over);
    expect(
      heading(ended([SendEnd.done, SendEnd.cancelled])),
      'Sending stopped',
    );
    // 7
    expect(heading(ended([SendEnd.notFound])), 'Wait expired');
    expect(
      heading(ended([SendEnd.connectionLost, SendEnd.busy])),
      'Wait expired',
    );
    expect(heading(ended([SendEnd.declined])), 'Transfer incomplete');
    expect(
      heading(ended([SendEnd.connectionLost, SendEnd.declined])),
      'Transfer incomplete',
    );
    // 8
    expect(
      heading(ended([SendEnd.done, SendEnd.notFound])),
      'Partially delivered',
    );
    expect(
      heading(ended([SendEnd.connectionLost], sentOf: [1])),
      'Partially delivered',
    );
  });

  Finder meterOf(String label) => find.byWidgetPredicate(
    (w) => w is Meter && w.label == label,
    description: 'meter of $label',
  );

  testWidgets(
    'a live row shows its percent, Sending, and a meter named after the '
    'device',
    (tester) async {
      await pump(tester);
      send.show(going([sending('iPad')]));
      await tester.pumpAndSettle();
      expect(find.text('Sending files'), findsOneWidget);
      expect(find.text('3 files · 50.2 MB'), findsOneWidget);
      expect(find.text('Recipient'), findsOneWidget);
      expect(find.text('42%'), findsOneWidget);
      expect(find.text('Sending'), findsOneWidget);
      expect(
        find.text('21.2 MB of 50.2 MB · 4.2 MB/s · about 1 min left'),
        findsOneWidget,
      );
      final meter = tester.widget<Meter>(meterOf('iPad'));
      expect(meter.fraction, closeTo(21.2 / 50.2, 0.001));
      expect(find.text('Stop sending'), findsOneWidget);
      expect(find.text('Hide'), findsOneWidget);
      expect(find.text('Close'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a live row without a count says 0%', (tester) async {
    await pump(tester);
    send.show(
      going([device('iPad', DeviceStage.underWay, step: SendStage.sending)]),
    );
    await tester.pumpAndSettle();
    expect(find.text('0%'), findsOneWidget);
  });

  testWidgets('a row that is looked for or asked says so', (tester) async {
    await pump(tester);
    send.show(
      going([
        device('iPad', DeviceStage.underWay, step: SendStage.looking),
        waiting('Pixel 8'),
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.text('Looking for it…'), findsOneWidget);
    expect(find.text('Up next'), findsOneWidget);
    send.show(
      going([
        device('iPad', DeviceStage.underWay, step: SendStage.asking),
        waiting('Pixel 8'),
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.text('Waiting for approval'), findsNWidgets(2));
    expect(
      find.text('The recipient can save or decline this batch.'),
      findsOneWidget,
    );
  });

  const going3 = [
    FileView(
      name: 'Itinerary.pdf',
      bytes: 2400000,
      stage: FileStage.done,
      through: 2400000,
    ),
    FileView(
      name: 'Coast.jpg',
      bytes: 5800000,
      stage: FileStage.going,
      through: 2900000,
      progress: Transfer(done: 2900000, total: 5800000),
    ),
    FileView(name: 'Harbour walk.mp4', bytes: 42000000),
  ];

  testWidgets(
    'on a phone the live device opens with its files inside its row',
    (tester) async {
      await pump(tester, screen: const Size(400, 900));
      send.show(
        going([sending('iPad'), waiting('MacBook Pro')], files: going3),
      );
      await tester.pumpAndSettle();
      final first = tester.getTopLeft(find.text('iPad')).dy;
      final second = tester.getTopLeft(find.text('MacBook Pro')).dy;
      for (final name in ['Itinerary.pdf', 'Coast.jpg', 'Harbour walk.mp4']) {
        final y = tester.getTopLeft(find.text(name)).dy;
        expect(y, greaterThan(first), reason: name);
        expect(y, lessThan(second), reason: name);
      }
      // done, going (50% with a meter of its own), queued
      expect(find.text('Sent'), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('Queued'), findsOneWidget);
      expect(meterOf('Coast.jpg'), findsOneWidget);
      expect(tester.widget<Meter>(meterOf('Coast.jpg')).thickness, 4);
      expect(tester.widget<Meter>(meterOf('iPad')).thickness, 5);
    },
  );

  testWidgets('a tap on a row opens and closes its files; on another row it '
      'selects and opens that one', (tester) async {
    await pump(tester, screen: const Size(400, 900));
    send.show(going([sending('iPad'), waiting('MacBook Pro')], files: going3));
    await tester.pumpAndSettle();
    expect(find.text('Coast.jpg'), findsOneWidget);
    await tester.tap(find.text('iPad'));
    await tester.pumpAndSettle();
    expect(find.text('Coast.jpg'), findsNothing);
    await tester.tap(find.text('iPad'));
    await tester.pumpAndSettle();
    expect(find.text('Coast.jpg'), findsOneWidget);
    await tester.tap(find.text('MacBook Pro'));
    await tester.pumpAndSettle();
    // Its files, all of them queued.
    expect(find.text('Queued'), findsNWidgets(3));
    expect(find.text('Coast.jpg'), findsOneWidget);
    // The send turns to asking: the details close.
    send.show(
      going([
        sent('iPad'),
        device('MacBook Pro', DeviceStage.underWay, step: SendStage.asking),
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.text('Coast.jpg'), findsNothing);
  });

  testWidgets('from 600 wide the files stand beside the devices, for the '
      'selected one', (tester) async {
    await pump(tester, screen: const Size(700, 900));
    send.show(going([sending('iPad'), waiting('MacBook Pro')], files: going3));
    await tester.pumpAndSettle();
    expect(find.text('Files for iPad'), findsOneWidget);
    expect(find.text('3 files'), findsOneWidget);
    // Side by side: the files lie right of the devices.
    expect(
      tester.getTopLeft(find.text('Coast.jpg')).dx,
      greaterThan(tester.getTopRight(find.text('iPad')).dx),
    );
    expect(find.text('Coast.jpg'), findsOneWidget);
    await tester.tap(find.text('MacBook Pro'));
    await tester.pumpAndSettle();
    expect(find.text('Files for MacBook Pro'), findsOneWidget);
    expect(find.text('Files for iPad'), findsNothing);
    // Always shown, even when the row is closed again.
    await tester.tap(find.text('MacBook Pro'));
    await tester.pumpAndSettle();
    expect(find.text('Files for MacBook Pro'), findsOneWidget);
    expect(find.text('Coast.jpg'), findsOneWidget);
  });

  testWidgets('one device: its files are under Files', (tester) async {
    await pump(tester, screen: const Size(700, 900));
    send.show(going([sending('iPad')], files: going3));
    await tester.pumpAndSettle();
    expect(find.text('Files'), findsOneWidget);
    expect(find.textContaining('Files for'), findsNothing);
  });

  testWidgets('a waiting row says what to do and for how long', (tester) async {
    await pump(tester);
    send.show(
      going([
        sent('Pixel 8'),
        device(
          'Windows laptop',
          DeviceStage.waiting,
          away: true,
          left: const Duration(minutes: 10),
        ),
      ], phase: SendPhase.waiting),
    );
    await tester.pumpAndSettle();
    expect(find.text('Waiting for a device'), findsOneWidget);
    expect(find.text('Device unavailable'), findsOneWidget);
    expect(
      find.text(
        'Open File Syncer on Windows laptop. Sending resumes when it answers. '
        'About 10 min left.',
      ),
      findsOneWidget,
    );
    expect(find.text('1/2 delivered'), findsOneWidget);
    send.show(
      going([
        sent('Pixel 8'),
        device(
          'Windows laptop',
          DeviceStage.waiting,
          away: true,
          busy: true,
          left: const Duration(minutes: 10),
        ),
      ], phase: SendPhase.waiting),
    );
    await tester.pumpAndSettle();
    expect(find.text('Device busy'), findsOneWidget);
    expect(
      find.text(
        'Sending resumes when Windows laptop finishes its current transfer. '
        'About 10 min left.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Open File Syncer on'), findsNothing);
  });

  testWidgets('a device that was not found says what to check', (tester) async {
    await pump(tester);
    SendView missed({bool vpn = false}) => going([
      device(
        'iPad',
        DeviceStage.failed,
        result: result(SendEnd.notFound, vpn: vpn, total: 3),
        line: (s) => s.briefNotFound,
      ),
    ], phase: SendPhase.over);
    send.show(missed());
    await tester.pumpAndSettle();
    expect(find.text(en.notFound('iPad')), findsOneWidget);
    send.show(missed(vpn: true));
    await tester.pumpAndSettle();
    expect(find.text(en.notFoundVpn('iPad')), findsOneWidget);
    expect(find.text('Wait expired'), findsOneWidget);
    expect(
      notFoundAdvice(
        going([
          sent('Pixel 8'),
          device('iPad', DeviceStage.failed, result: result(SendEnd.notFound)),
          device(
            'PC',
            DeviceStage.failed,
            result: result(SendEnd.notFound, target: 'PC', vpn: true),
          ),
        ], phase: SendPhase.over),
        en,
      ),
      '${en.werentFound(['iPad', 'PC'])} ${en.vpnMayHide}',
    );
    expect(
      notFoundAdvice(going([sent('iPad')], phase: SendPhase.over), en),
      isNull,
    );
  });

  testWidgets('a failed device of several shows its confirmed files', (
    tester,
  ) async {
    await pump(tester, screen: const Size(400, 900));
    send.show(going([sent('Pixel 8'), lost('iPad')], phase: SendPhase.over));
    await tester.pumpAndSettle();
    // The first failed row is the selected one, and open once tapped.
    await tester.tap(find.text('iPad'));
    await tester.pumpAndSettle();
    expect(find.text('Confirmed files'), findsOneWidget);
    expect(find.text('1 of 3'), findsOneWidget);
    expect(find.text('Connection lost · 1 of 3 sent'), findsOneWidget);
    expect(find.text('Partially delivered'), findsOneWidget);
  });

  testWidgets('a failed device of one shows its files with their stages', (
    tester,
  ) async {
    await pump(tester, screen: const Size(700, 900));
    send.show(
      going(
        [lost('iPad')],
        phase: SendPhase.over,
        files: const [
          FileView(name: 'a.pdf', bytes: 5, stage: FileStage.done),
          FileView(name: 'b.pdf', bytes: 5, stage: FileStage.failed),
          FileView(name: 'c.pdf', bytes: 5),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sent'), findsOneWidget);
    expect(find.text('Not sent'), findsNWidgets(2));
  });

  testWidgets('Stop sending stops this send, Hide only hides it', (
    tester,
  ) async {
    await pump(tester);
    send.show(going([sending('iPad')]));
    await tester.pumpAndSettle();
    await tester.pump(kPopupSettle);
    await tester.tap(find.text('Stop sending'));
    await tester.pump();
    expect(send.calls, ['stopShown']);
    send.calls.clear();
    await tester.tap(find.text('Hide'));
    await tester.pump();
    expect(send.calls, ['closeShown']);
  });

  testWidgets('a tap in the first 600 ms after Send does nothing', (
    tester,
  ) async {
    await pump(tester);
    send.show(review());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    await tester.pump();
    expect(send.calls, ['sendPrepared']);
    send.show(going([sending('iPad')]));
    // The page is built at the next frame: from then on it settles.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // Where Stop sending stands now, at 300 ms.
    await tester.tap(find.text('Stop sending'));
    await tester.tap(find.text('Hide'));
    await tester.pump(const Duration(milliseconds: 10));
    expect(send.calls, ['sendPrepared']);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Stop sending'));
    expect(send.calls, ['sendPrepared', 'stopShown']);
  });

  testWidgets('Back hides a send under way and closes one that is over', (
    tester,
  ) async {
    await pump(tester);
    send.show(going([sending('iPad')]));
    await tester.pumpAndSettle();
    // While the page settles Back does nothing.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(send.calls, isEmpty);
    await tester.pump(kPopupSettle);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(send.calls, ['closeShown']);
    expect(find.byType(SendPage), findsOneWidget);

    send.calls.clear();
    send.show(going([sent('iPad')], phase: SendPhase.over));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(send.calls, ['closeShown']);
  });

  testWidgets('Escape hides a send under way, on a computer', (tester) async {
    await pump(tester, phone: false);
    send.show(going([sending('iPad')]));
    await tester.pumpAndSettle();
    await tester.pump(kPopupSettle);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(send.calls, ['closeShown']);
    // Hiding the page is not stopping the send.
    expect(send.calls, isNot(contains('stopShown')));
  });

  testWidgets('several devices: the note says Stop sending stops all of '
      'them', (tester) async {
    await pump(tester);
    send.show(going([sending('iPad'), waiting('Pixel 8')]));
    await tester.pumpAndSettle();
    expect(
      find.text('Stops this send for all remaining recipients.'),
      findsOneWidget,
    );
    send.show(going([sending('iPad')]));
    await tester.pumpAndSettle();
    expect(
      find.text('Stops this send for all remaining recipients.'),
      findsNothing,
    );
  });

  testWidgets('over: one Close; stopped: completed files stay', (tester) async {
    await pump(tester);
    send.show(going([sent('iPad')], phase: SendPhase.over));
    await tester.pumpAndSettle();
    expect(find.text('Close'), findsOneWidget);
    expect(find.text('Stop sending'), findsNothing);
    expect(find.text('Hide'), findsNothing);
    expect(find.text('Completed files stay on each device.'), findsNothing);
    await tester.pump(kPopupSettle);
    await tester.tap(find.text('Close'));
    expect(send.calls, ['closeShown']);

    send.show(
      going([
        sent('Pixel 8'),
        device(
          'iPad',
          DeviceStage.failed,
          result: result(SendEnd.cancelled),
          line: (s) => s.briefStopped,
        ),
      ], phase: SendPhase.over),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sending stopped'), findsOneWidget);
    expect(find.text('Completed files stay on each device.'), findsOneWidget);
  });

  testWidgets('a send stopped by this device\'s new key is said as stopped: '
      'Sending stopped, and completed files stay', (tester) async {
    DeviceView newKey(String name) => device(
      name,
      DeviceStage.failed,
      result: result(SendEnd.keyChanged, target: name),
      line: (s) => s.briefStopped,
    );
    // Nothing went anywhere: stopped, not "Transfer incomplete".
    expect(
      sendHeading(going([newKey('iPad')], phase: SendPhase.over), en),
      'Sending stopped',
    );

    await pump(tester);
    send.show(going([sent('Pixel 8'), newKey('iPad')], phase: SendPhase.over));
    await tester.pumpAndSettle();
    expect(find.text('Sending stopped'), findsOneWidget);
    expect(find.text('Completed files stay on each device.'), findsOneWidget);
  });

  testWidgets('a text has no chevron and its rows never open', (tester) async {
    await pump(tester);
    send.show(going([sending('iPad')], kind: OfferKind.text));
    await tester.pumpAndSettle();
    expect(find.text('Sending text'), findsOneWidget);
    expect(find.text('Text'), findsOneWidget);
    expect(find.text('Files'), findsNothing);
    expect(find.text('Itinerary.pdf'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is SymbolIcon && w.symbol == Symbol.chevronDown,
      ),
      findsNothing,
    );
    await tester.tap(find.text('iPad'));
    await tester.pumpAndSettle();
    expect(find.text('Itinerary.pdf'), findsNothing);
  });

  for (final code in ['en', 'ru', 'sr']) {
    for (final scale in [1.0, 2.0]) {
      for (final (label, phone, size) in [
        ('a 320 × 568 phone', true, const Size(320, 568)),
        // The phone of the pass on the emulator.
        ('a 411 × 914 phone', true, const Size(411, 914)),
        ('a 420 × 540 window', false, const Size(420, 540)),
      ]) {
        for (final roboto in scale == 2 ? const [false, true] : const [false]) {
          testWidgets('${roboto ? 'in Roboto: ' : ''}'
              'the sending page in "$code" at text ×$scale on $label: '
              'nothing overflows, the buttons are reachable, and no word is cut '
              'over two lines', (tester) async {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            app.current = app.current.copyWith(language: code);
            final s = app.strings;
            await pump(tester, wordFont: roboto, phone: phone, screen: size);
            const names = [
              'Office laptop with a very long device name',
              'Jordan’s MacBook Pro with a long name too',
              'Windows laptop of the second floor office',
            ];
            const longFile =
                'Quarterly-report-final-version-with-a-very-long-name.docx';
            final files = [
              const FileView(name: longFile, bytes: 123456789),
              const FileView(
                name: 'Another-quite-long-file-name-for-the-second.pdf',
                bytes: 5,
              ),
              const FileView(
                name: 'A-third-file-with-a-name-that-is-long.mp4',
                bytes: 7,
              ),
            ];
            final views = [
              going([
                sending(names[0]),
                device(
                  names[1],
                  DeviceStage.waiting,
                  away: true,
                  left: const Duration(minutes: 9),
                ),
                waiting(names[2]),
              ], files: files),
              going(
                [
                  sent(names[0]),
                  lost(names[1]),
                  device(
                    names[2],
                    DeviceStage.failed,
                    result: result(
                      SendEnd.notFound,
                      target: names[2],
                      vpn: true,
                    ),
                    line: (s) => s.briefNotFound,
                  ),
                ],
                phase: SendPhase.over,
                files: files,
              ),
              // Everything sent to one device: each file says so.
              going(
                [sent(names[0])],
                phase: SendPhase.over,
                files: [
                  for (final file in files)
                    FileView(
                      name: file.name,
                      bytes: file.bytes,
                      stage: FileStage.done,
                      through: file.bytes,
                    ),
                ],
              ),
            ];
            for (final view in views) {
              send.show(view);
              await tester.pumpAndSettle();
              await tester.pump(kPopupSettle);
              expect(
                tester.takeException(),
                isNull,
                reason: '$code ${view.phase}',
              );
              final foot = view.phase == SendPhase.over
                  ? [s.close]
                  : [s.stopSending, s.hide];
              for (final label in foot) {
                final button = find.widgetWithText(TextButton, label);
                expect(
                  button.hitTestable(),
                  findsOneWidget,
                  reason: '$code ${view.phase} $label',
                );
                expect(
                  tester.getRect(button).bottom,
                  lessThanOrEqualTo(size.height),
                  reason: '$code ${view.phase} $label',
                );
              }
              fit.wordsWhole(
                tester,
                '$code ×$scale $label ${view.phase}',
                names: [...names, for (final file in files) file.name],
              );
              // Each device's name may end in "…", but shows enough of
              // itself to be read.
              for (final name in view.targets) {
                await tester.ensureVisible(find.text(name).first);
                await tester.pumpAndSettle();
                expect(
                  tester.getSize(find.text(name).first).width,
                  greaterThan(40),
                  reason: '$code ${view.phase} $name',
                );
              }
            }
          });
        }
      }
    }
  }

  // ---- fix round 1 ----

  testWidgets('the open list stays open when a one-device send ends in a '
      'lost connection', (tester) async {
    await pump(tester, screen: const Size(400, 900));
    send.show(going([sending('iPad')], files: going3));
    await tester.pumpAndSettle();
    expect(find.text('Coast.jpg'), findsOneWidget);
    send.show(
      going(
        [lost('iPad')],
        phase: SendPhase.over,
        files: const [
          FileView(name: 'Itinerary.pdf', bytes: 5, stage: FileStage.done),
          FileView(name: 'Coast.jpg', bytes: 5, stage: FileStage.failed),
          FileView(name: 'Harbour walk.mp4', bytes: 5),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Coast.jpg'), findsOneWidget);
    expect(find.text('Not sent'), findsNWidgets(2));
  });

  testWidgets('the looking step between two devices does not collapse the '
      'list; a device that turns to waiting does close it', (tester) async {
    await pump(tester, screen: const Size(400, 900));
    send.show(going([sending('iPad'), waiting('Pixel 8')], files: going3));
    await tester.pumpAndSettle();
    expect(find.text('Coast.jpg'), findsOneWidget);
    send.show(
      going([
        sent('iPad'),
        device('Pixel 8', DeviceStage.underWay, step: SendStage.looking),
      ], files: going3),
    );
    await tester.pumpAndSettle();
    expect(find.text('Coast.jpg'), findsOneWidget);
    send.show(
      going(
        [
          sent('iPad'),
          device(
            'Pixel 8',
            DeviceStage.waiting,
            away: true,
            left: const Duration(minutes: 9),
          ),
        ],
        phase: SendPhase.waiting,
        files: going3,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Coast.jpg'), findsNothing);
  });

  Future<void> pumpSection(
    WidgetTester tester,
    String title,
    String? trailing,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 320,
            child: SectionHead(title, trailing: trailing),
          ),
        ),
      ),
    );
  }

  // The tests draw with a font whose letters are all as wide as their size,
  // so these titles are as long in pixels as a 25-character one is in
  // the app's own font.
  testWidgets('a long "Files for …" title stays on one line beside "3 files" '
      'in a 320-wide pane', (tester) async {
    await pumpSection(tester, 'Files for Pad', '3 files');
    expect(tester.getSize(find.text('Files for Pad')).height, lessThan(26));
    expect(find.text('3 files'), findsOneWidget);
  });

  testWidgets('a section without a trailing gives its title the full '
      'width', (tester) async {
    await pumpSection(tester, 'Files for Windows a', null);
    expect(
      tester.getSize(find.text('Files for Windows a')).height,
      lessThan(26),
    );
  });

  test('a device that runs version 1 says to update File Syncer there, in '
      'place of its state', () {
    for (final view in [
      const DeviceView(
        name: 'iPad',
        stage: DeviceStage.waiting,
        away: true,
        outdated: true,
      ),
      const DeviceView(
        name: 'iPad',
        stage: DeviceStage.underWay,
        step: SendStage.looking,
        outdated: true,
      ),
    ]) {
      expect(rowState(view, en), (
        label: 'update File Syncer there',
        tone: RowTone.wait,
      ));
    }
  });

  test('every row state has its tone', () {
    final cases = <(DeviceView, RowTone)>[
      (sending('a'), RowTone.live),
      (
        device('a', DeviceStage.underWay, step: SendStage.looking),
        RowTone.quiet,
      ),
      (device('a', DeviceStage.underWay, step: SendStage.asking), RowTone.wait),
      (device('a', DeviceStage.waiting, away: true, busy: true), RowTone.wait),
      (device('a', DeviceStage.waiting, away: true), RowTone.wait),
      (waiting('a'), RowTone.quiet),
      (sent('a'), RowTone.good),
      (lost('a'), RowTone.bad),
    ];
    for (final (row, tone) in cases) {
      expect(rowState(row, en).tone, tone, reason: '${row.stage} ${row.step}');
    }
  });

  testWidgets('a failed row is in the danger colour and a delivered one in '
      'green', (tester) async {
    await pump(tester);
    send.show(going([sent('Pixel 8'), lost('iPad')], phase: SendPhase.over));
    await tester.pumpAndSettle();
    final p = Palette.of(tester.element(find.byType(SendPage)));
    expect(tester.widget<Text>(find.text('Delivered')).style!.color, p.good);
    expect(
      tester
          .widget<Text>(find.text('Connection lost · 1 of 3 sent'))
          .style!
          .color,
      p.danger,
    );
  });

  for (final code in ['en', 'ru', 'sr']) {
    for (final roboto in const [false, true]) {
      testWidgets('${roboto ? 'in Roboto: ' : ''}'
          'at text ×2 on a small phone, in "$code", how a device '
          'stands is shown whole', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        app.current = app.current.copyWith(language: code);
        final s = app.strings;
        final state = s.partThen(2, 3, s.briefCantSave);
        await pump(tester, wordFont: roboto, screen: const Size(320, 640));
        send.show(
          going([
            device(
              'Jordan’s MacBook Pro',
              DeviceStage.failed,
              result: result(SendEnd.cantSave, sent: 2),
              line: (_) => state,
            ),
          ], phase: SendPhase.over),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        fit.wordsWhole(tester, 'here');
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(state),
        );
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(paragraph.size.height, greaterThan(0));
      });
    }
  }

  testWidgets('Stop sending and Hide are offered while a send waits', (
    tester,
  ) async {
    await pump(tester);
    send.show(
      going([
        device(
          'iPad',
          DeviceStage.waiting,
          away: true,
          left: const Duration(minutes: 5),
        ),
      ], phase: SendPhase.waiting),
    );
    await tester.pumpAndSettle();
    expect(find.text('Stop sending'), findsOneWidget);
    expect(find.text('Hide'), findsOneWidget);
    expect(find.text('Close'), findsNothing);
  });

  testWidgets('nothing on the sending page can be removed', (tester) async {
    await pump(tester, screen: const Size(400, 900));
    send.show(going([sending('iPad')], files: going3));
    await tester.pumpAndSettle();
    expect(find.byType(IconButton), findsNothing);
    expect(find.byTooltip('Don’t send Coast.jpg'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is SymbolIcon && w.symbol == Symbol.minus,
      ),
      findsNothing,
    );
  });

  testWidgets('the meter is named after its device for a screen reader', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    send.show(going([sending('iPad')]));
    await tester.pumpAndSettle();
    final node = tester.getSemantics(
      find
          .descendant(of: meterOf('iPad'), matching: find.byType(Semantics))
          .first,
    );
    expect(node, matchesSemantics(label: 'iPad', value: '42%'));
    handle.dispose();
  });

  testWidgets('Escape during the 600 ms settle is ignored', (tester) async {
    await pump(tester, phone: false);
    send.show(going([sending('iPad')]));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(send.calls, isEmpty);
  });

  testWidgets('on a computer the files stand beside the devices from 600 '
      'wide', (tester) async {
    await pump(tester, phone: false, screen: const Size(700, 900));
    send.show(going([sending('iPad'), waiting('MacBook Pro')], files: going3));
    await tester.pumpAndSettle();
    expect(find.text('Files for iPad'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Coast.jpg')).dx,
      greaterThan(tester.getTopRight(find.text('iPad')).dx),
    );
    await tester.tap(find.text('MacBook Pro'));
    await tester.pumpAndSettle();
    expect(find.text('Files for MacBook Pro'), findsOneWidget);
  });

  testWidgets('the fill of a meter has rounded ends like its track', (
    tester,
  ) async {
    await pump(tester);
    send.show(going([sending('iPad')]));
    await tester.pumpAndSettle();
    final p = Palette.of(tester.element(find.byType(SendPage)));
    final fills = tester
        .widgetList<DecoratedBox>(
          find.descendant(
            of: meterOf('iPad'),
            matching: find.byType(DecoratedBox),
          ),
        )
        .where((box) {
          final d = box.decoration;
          return d is BoxDecoration &&
              d.color == p.accent &&
              d.borderRadius != null;
        });
    expect(fills, hasLength(1));
  });

  testWidgets('confirmed files: a bold label and a muted count at the end', (
    tester,
  ) async {
    await pump(tester, screen: const Size(400, 900));
    send.show(going([sent('Pixel 8'), lost('iPad')], phase: SendPhase.over));
    await tester.pumpAndSettle();
    await tester.tap(find.text('iPad'));
    await tester.pumpAndSettle();
    final p = Palette.of(tester.element(find.byType(SendPage)));
    final label = tester.widget<Text>(find.text('Confirmed files'));
    expect(label.style!.fontWeight, FontWeight.w700);
    final count = tester.widget<Text>(find.text('1 of 3'));
    expect(count.style!.color, p.muted);
    expect(count.style!.fontFeatures, isNotEmpty);
    expect(
      tester.getTopRight(find.text('1 of 3')).dx,
      greaterThan(tester.getTopRight(find.text('Confirmed files')).dx + 40),
    );
  });

  testWidgets('a device whose wait ran out says what to do', (tester) async {
    await pump(tester);
    for (final end in [SendEnd.notFound, SendEnd.busy]) {
      send.show(
        going([
          device(
            'iPad',
            DeviceStage.failed,
            result: result(end),
            line: (s) => s.briefNotFound,
          ),
        ], phase: SendPhase.over),
      );
      await tester.pumpAndSettle();
      expect(find.text('Wait expired'), findsOneWidget, reason: '$end');
      expect(
        find.text('Open File Syncer on the device and start a new send.'),
        findsOneWidget,
        reason: '$end',
      );
    }
    // A device that declined has no such advice.
    send.show(
      going([
        device('iPad', DeviceStage.failed, result: result(SendEnd.declined)),
      ], phase: SendPhase.over),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('start a new send'), findsNothing);
  });

  testWidgets('two sends in a row to the same device each start with the '
      'first selection', (tester) async {
    await pump(tester, screen: const Size(700, 900));
    SendView view(Object id, List<DeviceView> rows) => SendView(
      targets: [for (final r in rows) r.name],
      phase: SendPhase.underWay,
      files: going3,
      devices: rows,
      id: id,
    );
    send.show(view(Object(), [sent('iPad'), sending('Pixel 8')]));
    await tester.pumpAndSettle();
    expect(find.text('Files for Pixel 8'), findsOneWidget);
    // The next send, to the same devices, is shown on the same page: at
    // first the device that is under way is selected.
    send.show(
      view(Object(), [
        device('iPad', DeviceStage.underWay, step: SendStage.looking),
        waiting('Pixel 8'),
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.text('Files for iPad'), findsOneWidget);
  });
}
