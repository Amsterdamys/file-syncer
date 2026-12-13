import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:screensync/src/symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/compose_page.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fit.dart' as fit;

void main() {
  setUpAll(fit.loadWordFont);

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

  for (final phone in [true, false]) {
    testWidgets('on ${phone ? 'a phone' : 'a computer'} it opens with the text '
        'that did not go, ready to send', (tester) async {
      await open(tester, phone: phone, initial: 'Buy milk\nand bread');
      expect(find.text('Buy milk\nand bread'), findsOneWidget);
      await tester.tap(sendButton());
      await tester.pumpAndSettle();
      expect(await result, 'Buy milk\nand bread');
    });
  }

  for (final phone in [true, false]) {
    testWidgets('on ${phone ? 'a phone' : 'a computer'} the field has the '
        'focus as soon as the page opens, and Escape still cancels', (
      tester,
    ) async {
      await open(tester, phone: phone);
      final field = tester.state<EditableTextState>(find.byType(EditableText));
      expect(field.widget.focusNode.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(await result, isNull);
    });
  }

  testWidgets('Escape leaves it like Cancel, and gives back nothing', (
    tester,
  ) async {
    await open(tester, phone: false, initial: 'draft');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(await result, isNull);
    expect(find.byType(ComposePage), findsNothing);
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

  testWidgets('the field is named for a screen reader: Message', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    expect(
      tester.getSemantics(find.byType(TextField)).label,
      contains('Message'),
    );
    handle.dispose();
  });

  testWidgets('on a 390 × 844 phone the field is 205 high, at the page\'s '
      'edges, and the button fills the width', (tester) async {
    await open(tester);
    final field = tester.getRect(find.byType(TextField));
    expect(field.height, 205);
    expect(field.left, 22);
    final button = tester.getRect(sendButton());
    expect(button.left, 22);
    expect(button.right, 390 - 22);
    expect(button.height, 48);
  });

  testWidgets('on a phone 800 wide the page is 740 wide in the middle', (
    tester,
  ) async {
    await open(tester, size: const Size(800, 900));
    expect(tester.getRect(find.byType(TextField)).left, 30 + 22);
    expect(tester.getRect(find.byType(TextField)).width, 740 - 44);
  });

  testWidgets('in the default 810 × 620 window the field is 205 high and the '
      'button stands right, at least 140 wide', (tester) async {
    await open(tester, phone: false, size: const Size(810, 620));
    expect(tester.getRect(find.byType(TextField)).height, 205);
    final button = tester.getRect(sendButton());
    expect(button.width, greaterThanOrEqualTo(140));
    expect(button.right, 810 - 35 - 22);
  });

  testWidgets('in a computer window under 640 wide the button fills the '
      'width', (tester) async {
    await open(tester, phone: false, size: const Size(600, 800));
    final button = tester.getRect(sendButton());
    expect(button.left, 22);
    expect(button.right, 600 - 22);
  });

  testWidgets('the title spaces its letters by -0.045em; the chips are ink', (
    tester,
  ) async {
    await open(tester);
    final title = tester.widget<Text>(find.text('Send text').first);
    expect(
      title.style!.letterSpacing,
      closeTo(-0.045 * title.style!.fontSize!, 0.001),
    );
    final p = Palette.of(tester.element(find.byType(ComposePage)));
    final mark = tester.widget<BrandMark>(
      find.descendant(
        of: find.byType(NameChip).first,
        matching: find.byType(BrandMark),
      ),
    );
    expect(mark.color, p.ink);
  });

  testWidgets('held sideways with the keyboard up the field keeps 110, is in '
      'view above the keyboard, and Cancel and Send text are reachable', (
    tester,
  ) async {
    await open(tester, s: ru, size: const Size(320, 568));
    tester.view.physicalSize = const Size(800, 360);
    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Купить молоко');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final field = tester.getRect(find.byType(TextField));
    expect(field.height, greaterThanOrEqualTo(110));
    // The whole page scrolls here: the field is in view after typing, and
    // the link and the button are reached by scrolling.
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    expect(
      tester.getRect(find.byType(TextField)).top + 40,
      lessThanOrEqualTo(160),
    );
    expect(tester.getRect(find.byType(TextField)).bottom, greaterThan(0));
    await tester.ensureVisible(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(find.text('Отмена').hitTestable(), findsOneWidget);
    final send = find.widgetWithText(AppButton, 'Отправить текст');
    await tester.ensureVisible(send);
    await tester.pumpAndSettle();
    expect(send.hitTestable(), findsOneWidget);
    expect(tester.getRect(send).bottom, lessThanOrEqualTo(160));
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(await result, 'Купить молоко');
  });

  for (final code in ['en', 'ru', 'sr']) {
    for (final scale in [1.0, 2.0]) {
      for (final (label, phone, size) in [
        ('a 320 × 568 phone', true, const Size(320, 568)),
        ('a 420 × 540 window', false, const Size(420, 540)),
      ]) {
        testWidgets('the composer in "$code" at text ×$scale on $label: '
            'nothing overflows, Cancel and Send text are reachable, long '
            'names stay', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final s = stringsOf(
            Lang.values.firstWhere((l) => l.code == code),
            apple: 'iPhone',
          );
          const longName = 'Office laptop with a very long device name';
          await open(
            tester,
            phone: phone,
            s: s,
            size: size,
            to: const [longName, 'Pixel 8'],
          );
          expect(tester.takeException(), isNull);
          fit.wordsWhole(tester, 'here');
          expect(find.text(longName), findsOneWidget);
          // It may end in "…", but shows enough of itself to be read.
          expect(tester.getSize(find.text(longName)).width, greaterThan(40));
          expect(find.text(s.cancel).hitTestable(), findsOneWidget);
          expect(
            find.widgetWithText(AppButton, s.sendTextButton).hitTestable(),
            findsOneWidget,
          );
          for (final button in [
            find.text(s.cancel),
            find.widgetWithText(AppButton, s.sendTextButton),
          ]) {
            expect(
              tester.getRect(button).bottom,
              lessThanOrEqualTo(size.height),
              reason: '$button',
            );
          }
          await tester.ensureVisible(find.byType(TextField));
          await tester.pumpAndSettle();
          expect(find.byType(TextField).hitTestable(), findsOneWidget);
        });
      }
    }
  }
}
