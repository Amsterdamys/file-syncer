import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/compose_page.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync_protocol/protocol.dart';

void main() {
  late Future<String?> result;

  Future<void> open(
    WidgetTester tester, {
    bool phone = true,
    Strings? s,
    List<String> to = const ['Pixel 8', 'iPad'],
    String initial = '',
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => result = showComposer(
                  context,
                  s: s ?? en,
                  recipients: to,
                  initial: initial,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder sendButton() => find.widgetWithText(AppButton, 'Send text');

  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';

    testWidgets('on $where the composer names its recipients and is off while '
        'blank', (tester) async {
      await open(tester, phone: phone);
      expect(find.byType(ComposePage), findsOneWidget);
      expect(find.text('To'), findsOneWidget);
      expect(find.text('Message'), findsOneWidget);
      expect(find.text('Type or paste text…'), findsOneWidget);
      expect(find.byType(NameChip), findsNWidgets(2));
      expect(find.text('Pixel 8'), findsOneWidget);
      expect(find.text('iPad'), findsOneWidget);
      expect(tester.widget<AppButton>(sendButton()).onPressed, isNull);
      await tester.enterText(find.byType(TextField), '  \n ');
      await tester.pump();
      expect(tester.widget<AppButton>(sendButton()).onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'hi');
      await tester.pump();
      expect(tester.widget<AppButton>(sendButton()).onPressed, isNotNull);
    });

    testWidgets('on $where Send text gives back the text as typed, lines and '
        'all', (tester) async {
      await open(tester, phone: phone);
      await tester.enterText(find.byType(TextField), 'line 1\nline 2');
      await tester.pump();
      await tester.tap(sendButton());
      await tester.pumpAndSettle();
      expect(await result, 'line 1\nline 2');
      expect(find.byType(ComposePage), findsNothing);
    });

    testWidgets('on $where Cancel gives back nothing', (tester) async {
      await open(tester, phone: phone);
      await tester.enterText(find.byType(TextField), 'hi');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await result, isNull);
      expect(find.byType(ComposePage), findsNothing);
    });
  }

  testWidgets('it opens with the text that did not go, ready to send', (
    tester,
  ) async {
    await open(tester, initial: 'Buy milk\nand bread');
    expect(find.text('Buy milk\nand bread'), findsOneWidget);
    await tester.tap(sendButton());
    await tester.pumpAndSettle();
    expect(await result, 'Buy milk\nand bread');
  });

  testWidgets('a text over the limit says so and cannot be sent', (
    tester,
  ) async {
    await open(tester);
    expect(find.text(en.textTooLong), findsNothing);
    await tester.enterText(find.byType(TextField), 'a' * (kMaxTextBytes + 1));
    await tester.pump();
    expect(find.text(en.textTooLong), findsOneWidget);
    expect(tester.widget<AppButton>(sendButton()).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'a' * kMaxTextBytes);
    await tester.pump();
    expect(find.text(en.textTooLong), findsNothing);
    expect(tester.widget<AppButton>(sendButton()).onPressed, isNotNull);
  });

  testWidgets('the field and the page follow the design: 205 at most, a '
      'centred 740 body, the button full width on a phone', (tester) async {
    await open(tester);
    final field = tester.getRect(find.byType(TextField));
    expect(field.height, closeTo(844 * 0.22, 0.5));
    expect(field.left, 22);
    final button = tester.getRect(sendButton());
    expect(button.left, 22);
    expect(button.right, 390 - 22);
    expect(button.height, 48);
  });

  testWidgets('on a computer the field is 205 high at most and the button '
      'stands right, at least 140 wide', (tester) async {
    await open(tester, phone: false, size: const Size(1000, 1000));
    expect(tester.getRect(find.byType(TextField)).height, 205);
    final button = tester.getRect(sendButton());
    expect(button.width, greaterThanOrEqualTo(140));
    // The page is 760 wide in the middle, the foot 740 in that.
    expect(button.right, 130 + 740 - 22);
  });

  testWidgets('in Russian at 320 × 568 with the keyboard up, and held '
      'sideways: the text typed is on screen and Send is reached', (
    tester,
  ) async {
    await open(tester, s: ru, size: const Size(320, 568));
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(800, 360);
    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Купить молоко');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final field = tester.getRect(find.byType(TextField));
    expect(field.height, greaterThanOrEqualTo(40));
    expect(field.top, greaterThanOrEqualTo(0));
    expect(find.text('Купить молоко').hitTestable(), findsOneWidget);
    final send = find.widgetWithText(AppButton, 'Отправить текст');
    await tester.ensureVisible(send);
    await tester.pumpAndSettle();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(await result, 'Купить молоко');
  });
}
