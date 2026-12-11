import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync/src/send_page.dart';

import 'fakes.dart';

void main() {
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
  }) async {
    tester.view.physicalSize =
        screen ?? (phone ? const Size(390, 844) : const Size(900, 700));
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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

  const files = [
    FileView(name: 'Itinerary.pdf', bytes: 2400000),
    FileView(name: 'Coast.jpg', bytes: 5800000),
    FileView(name: 'Harbour walk.mp4', bytes: 42000000),
  ];

  SendView review({
    List<String> targets = const ['MacBook Pro', 'iPad', 'Windows laptop'],
    List<FileView> files = files,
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
        expect(find.byType(DeviceRow), findsNothing);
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
        line: (_) => 'Sending 1 of 3…',
        files: files,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.element(find.byType(SendPage)), same(page));
    expect(find.text('Sending 1 of 3…'), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);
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
        testWidgets('the review in "$code" at text ×$scale on $label: nothing '
            'overflows, the buttons are reachable, long names stay', (
          tester,
        ) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          app.current = app.current.copyWith(language: code);
          final s = app.strings;
          await pump(tester, phone: phone, screen: size);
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
          expect(find.text(longName), findsOneWidget);
          expect(find.text(longFile), findsOneWidget);
          expect(
            find.widgetWithText(TextButton, s.cancel).hitTestable(),
            findsOneWidget,
          );
          expect(
            find.widgetWithText(TextButton, s.send).hitTestable(),
            findsOneWidget,
          );
        });
      }
    }
  }
}
