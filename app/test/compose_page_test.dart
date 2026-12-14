import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/compose_page.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/tide_page.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fit.dart' as fit;

void main() {
  setUpAll(fit.loadWordFont);

  late Future<String?> result;

  /// What the clipboard holds (`null`: no text), whether reading it is
  /// refused, and how often it was read.
  String? clipboard;
  var refused = false;
  var reads = 0;

  setUp(() {
    clipboard = null;
    refused = false;
    reads = 0;
  });

  Future<void> open(
    WidgetTester tester, {
    bool phone = true,
    Strings? s,
    List<String> to = const ['Pixel 8', 'iPad'],
    String initial = '',
    Size size = const Size(396, 840),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method != 'Clipboard.getData') return null;
        reads++;
        if (refused) throw PlatformException(code: 'denied');
        final text = clipboard;
        return text == null ? null : {'text': text};
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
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

  Finder sendButton([String label = 'Send to 2 devices']) =>
      find.widgetWithText(TxButton, label);
  TextEditingController field(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!;

  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';

    testWidgets('on $where the page has the way back and the app\'s name, '
        'the title, who it goes to, Message with Paste, the placeholder, '
        'the count, and Send is off while the text is blank', (tester) async {
      await open(tester, phone: phone);
      expect(find.byType(BarButton), findsOneWidget);
      expect(find.text('File Syncer'), findsOneWidget);
      expect(find.text('Send text'), findsOneWidget);
      expect(find.text('To'), findsOneWidget);
      expect(find.text('Pixel 8, iPad'), findsOneWidget);
      expect(find.text('Message'), findsOneWidget);
      expect(find.text('Paste'), findsOneWidget);
      expect(find.text('Type or paste text…'), findsOneWidget);
      expect(find.text('0 characters'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(tester.widget<TxButton>(sendButton()).onPressed, isNull);
      await tester.enterText(find.byType(TextField), '   \n ');
      await tester.pump();
      expect(tester.widget<TxButton>(sendButton()).onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'x');
      await tester.pump();
      expect(tester.widget<TxButton>(sendButton()).onPressed, isNotNull);
    });

    testWidgets('on $where Send gives back the text as typed, lines and '
        'spaces too', (tester) async {
      await open(tester, phone: phone);
      await tester.enterText(find.byType(TextField), ' buy milk\nand bread ');
      await tester.pump();
      await tester.tap(sendButton());
      await tester.pumpAndSettle();
      expect(await result, ' buy milk\nand bread ');
      expect(find.byType(ComposePage), findsNothing);
    });

    testWidgets('on $where Cancel and the button at the top give back '
        'nothing: the draft is given up', (tester) async {
      await open(tester, phone: phone);
      await tester.enterText(find.byType(TextField), 'never mind');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await result, isNull);
      await open(tester, phone: phone);
      expect(find.text('never mind'), findsNothing);
      await tester.tap(find.byType(BarButton));
      await tester.pumpAndSettle();
      expect(await result, isNull);
    });

    testWidgets('on $where it opens with the text that failed to send, and '
        'the keyboard in the field', (tester) async {
      await open(tester, phone: phone, initial: 'as before');
      expect(find.text('as before'), findsOneWidget);
      expect(find.text('9 characters'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).autofocus,
        isTrue,
      );
    });
  }

  testWidgets('to one device the button says Send', (tester) async {
    await open(tester, to: const ['MacBook Pro']);
    expect(sendButton('Send'), findsOneWidget);
    expect(find.text('MacBook Pro'), findsOneWidget);
  });

  testWidgets('Escape leaves it like Cancel, and gives back nothing', (
    tester,
  ) async {
    await open(tester, phone: false, size: const Size(810, 620));
    await tester.enterText(find.byType(TextField), 'x');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(ComposePage), findsNothing);
    expect(await result, isNull);
  });

  testWidgets('a text over the limit says so and cannot be sent', (
    tester,
  ) async {
    await open(tester);
    // Four bytes each: the limit counts bytes, and a field lays out
    // a quarter of the characters that as many letters would be.
    await tester.enterText(
      find.byType(TextField),
      '𝄞' * (kMaxTextBytes ~/ 4 + 1),
    );
    await tester.pump();
    expect(find.text(en.textTooLongHere), findsOneWidget);
    expect(tester.widget<TxButton>(sendButton()).onPressed, isNull);
    await tester.enterText(find.byType(TextField), '𝄞' * (kMaxTextBytes ~/ 4));
    await tester.pump();
    expect(find.text(en.textTooLongHere), findsNothing);
    expect(tester.widget<TxButton>(sendButton()).onPressed, isNotNull);
  });

  testWidgets('the field is named for a screen reader: Message', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    expect(find.bySemanticsLabel('Message'), findsWidgets);
    handle.dispose();
  });

  group('Paste', () {
    testWidgets('the clipboard is never read before Paste is pressed, nor '
        'by typing', (tester) async {
      clipboard = 'secret';
      await open(tester);
      await tester.enterText(find.byType(TextField), 'hello');
      await tester.pumpAndSettle();
      expect(reads, 0);
      expect(find.textContaining('secret'), findsNothing);
      await tester.tap(find.text('Paste'));
      await tester.pumpAndSettle();
      expect(reads, 1);
    });

    testWidgets('it puts the text in at the caret, moves the caret after '
        'it, counts, and the field has the keyboard again', (tester) async {
      clipboard = 'big ';
      await open(tester, initial: 'a dog');
      field(tester).selection = const TextSelection.collapsed(offset: 2);
      await tester.tap(find.text('Paste'));
      await tester.pumpAndSettle();
      expect(field(tester).text, 'a big dog');
      expect(field(tester).selection, const TextSelection.collapsed(offset: 6));
      expect(find.text('9 characters'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );
      // Send stays a press of its own.
      expect(find.byType(ComposePage), findsOneWidget);
    });

    testWidgets('it replaces what is selected', (tester) async {
      clipboard = 'cat';
      await open(tester, initial: 'a dog here');
      field(tester).selection = const TextSelection(
        baseOffset: 2,
        extentOffset: 5,
      );
      await tester.tap(find.text('Paste'));
      await tester.pumpAndSettle();
      expect(field(tester).text, 'a cat here');
      expect(field(tester).selection, const TextSelection.collapsed(offset: 5));
    });

    testWidgets('into an empty field it makes Send ready', (tester) async {
      clipboard = 'line one\nline two';
      await open(tester);
      await tester.tap(find.text('Paste'));
      await tester.pumpAndSettle();
      expect(field(tester).text, 'line one\nline two');
      expect(tester.widget<TxButton>(sendButton()).onPressed, isNotNull);
    });

    for (final (what, set, line) in [
      (
        'with no text on the clipboard',
        () => clipboard = null,
        'Nothing to paste.',
      ),
      ('with an empty text there', () => clipboard = '', 'Nothing to paste.'),
      (
        'when the system refuses',
        () => refused = true,
        'Can’t read the clipboard.',
      ),
    ]) {
      testWidgets('$what a line says so; the draft and what is selected '
          'stay', (tester) async {
        set();
        await open(tester, initial: 'a dog here');
        const chosen = TextSelection(baseOffset: 2, extentOffset: 5);
        field(tester).selection = chosen;
        await tester.tap(find.text('Paste'));
        await tester.pumpAndSettle();
        expect(find.text(line), findsOneWidget);
        expect(field(tester).text, 'a dog here');
        expect(field(tester).selection, chosen);
        // Typing takes the line away again.
        await tester.enterText(find.byType(TextField), 'a dog');
        await tester.pump();
        expect(find.text(line), findsNothing);
      });
    }
  });

  testWidgets('the count is of what a reader sees as characters: an emoji '
      'made of several is one, in all three languages\' forms', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), '👨‍👩‍👧');
    await tester.pump();
    expect(find.text('1 character'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'hi 👍🏽');
    await tester.pump();
    expect(find.text('4 characters'), findsOneWidget);
    expect(ru.characters(1), '1 символ');
    expect(ru.characters(3), '3 символа');
    expect(ru.characters(12), '12 символов');
    expect(sr.characters(1), '1 znak');
    expect(sr.characters(4), '4 znaka');
    expect(sr.characters(5), '5 znakova');
  });

  testWidgets('with the keyboard up the foot stands over it: Cancel and '
      'Send are in reach, and the field is in view', (tester) async {
    await open(tester, s: ru);
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Купить молоко');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final send = sendButton(ru.sendToCount(2));
    expect(send.hitTestable(), findsOneWidget);
    expect(find.text(ru.cancel).hitTestable(), findsOneWidget);
    expect(tester.getRect(send).bottom, lessThanOrEqualTo(840 - 320));
    expect(
      tester.getRect(find.text(ru.cancel)).bottom,
      lessThanOrEqualTo(840 - 320),
    );
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(await result, 'Купить молоко');
  });

  testWidgets('held sideways with the keyboard up nothing overflows and '
      'the buttons are still over the keyboard', (tester) async {
    await open(tester, s: ru, size: const Size(800, 360));
    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Купить молоко');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final send = sendButton(ru.sendToCount(2));
    expect(send.hitTestable(), findsOneWidget);
    expect(tester.getRect(send).bottom, lessThanOrEqualTo(160));
  });

  testWidgets('in a computer\'s window the column is 610 wide at the most, '
      'in the middle, and the buttons stand at the right', (tester) async {
    await open(tester, phone: false, size: const Size(1190, 735));
    final bar = tester.getRect(find.byKey(const ValueKey('envelope')));
    expect(bar.width, kTidePageWidth - 2 * kTidePagePad);
    expect(bar.center.dx, closeTo(595, 0.5));
    final send = tester.getRect(sendButton());
    final cancel = tester.getRect(find.widgetWithText(TxButton, 'Cancel'));
    expect(send.right, 1190 - kTidePagePad);
    expect(cancel.right, lessThan(send.left));
    expect(cancel.left, greaterThan(595));
  });

  testWidgets('on a phone Cancel stands at the left of Send, narrower', (
    tester,
  ) async {
    await open(tester, to: const ['iPad']);
    final send = tester.getRect(sendButton('Send'));
    final cancel = tester.getRect(find.widgetWithText(TxButton, 'Cancel'));
    expect(cancel.right, lessThan(send.left));
    expect(cancel.width, lessThan(send.width));
    expect(cancel.top, send.top);
    expect(cancel.height, send.height);
  });

  testWidgets('the bar and the Send button are in the colours of the Text '
      'card', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField), 'x');
    await tester.pump();
    final p = Palette.light;
    final bar = tester.widget<Container>(
      find.byKey(const ValueKey('envelope')),
    );
    expect((bar.decoration! as BoxDecoration).color, p.textCard);
    expect(tester.widget<TxButton>(sendButton()).back, p.textInk);
  });

  for (final code in ['en', 'ru', 'sr']) {
    for (final scale in [1.0, 2.0]) {
      for (final (label, phone, size) in [
        ('a 396 × 840 phone', true, const Size(396, 840)),
        ('a 320 × 568 phone', true, const Size(320, 568)),
        ('a 420 × 540 window', false, const Size(420, 540)),
        ('a 810 × 620 window', false, const Size(810, 620)),
        ('a 1190 × 735 window', false, const Size(1190, 735)),
      ]) {
        testWidgets('the composer in "$code" at text ×$scale on $label: '
            'nothing overflows, no word is cut, Cancel, Paste and Send are '
            'reachable, long names stay', (tester) async {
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
          await tester.enterText(find.byType(TextField), 'x');
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          fit.wordsWhole(tester, 'here');
          final names = find.textContaining(longName);
          expect(names, findsOneWidget);
          fit.notCutToNothing(tester, names, 'the names');
          final send = find.widgetWithText(TxButton, s.sendToCount(2));
          for (final (button, what) in [
            (find.widgetWithText(TxButton, s.cancel), 'Cancel'),
            (send, 'Send'),
          ]) {
            expect(button.hitTestable(), findsOneWidget, reason: what);
            expect(
              tester.getRect(button).bottom,
              lessThanOrEqualTo(size.height),
              reason: what,
            );
          }
          await fit.reachable(tester, find.text(s.paste), size, 'Paste');
          await tester.ensureVisible(find.byType(TextField));
          await tester.pumpAndSettle();
          expect(find.byType(TextField).hitTestable(), findsOneWidget);
        });
      }
    }
  }
}
