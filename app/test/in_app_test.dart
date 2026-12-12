import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/in_app.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fit.dart' as fit;

const offer = Incoming(
  from: 'Pixel 8',
  count: 3,
  bytes: 4200000,
  folder: r'C:\Users\sample\Downloads\File Syncer',
);

/// The question and a received text as boxes inside a computer's window.
void main() {
  setUpAll(fit.loadWordFont);

  late GlobalKey<NavigatorState> navigator;
  late InApp inApp;

  setUp(() {
    navigator = GlobalKey<NavigatorState>();
    inApp = InApp(navigator);
  });

  Future<void> pump(
    WidgetTester tester, {
    bool phone = false,
    Size size = const Size(800, 600),
  }) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          navigatorKey: navigator,
          home: const Scaffold(body: Text('home')),
        ),
      ),
    );
  }

  Future<bool> ask(Strings s) =>
      inApp.ask(offer, s, folder: r'Downloads\File Syncer');

  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'Windows';

    testWidgets('on $where the question is a page with the sender, the '
        'files, the folder, Decline and Save', (tester) async {
      await pump(tester, phone: phone);
      expect(inApp.ready, isTrue);
      final answer = inApp.ask(
        const Incoming(
          from: 'Pixel 8',
          count: 2,
          bytes: 4200000,
          folder: 'x',
          files: [
            OfferFile('photo.jpg', 4100000),
            OfferFile('notes.pdf', 100000),
          ],
        ),
        en,
        folder: r'Downloads\File Syncer',
      );
      await tester.pumpAndSettle();
      expect(find.byType(Panel), findsNothing);
      expect(find.byType(TransferScaffold), findsOneWidget);
      expect(find.text('Save incoming files?'), findsOneWidget);
      expect(find.text('2 files · 4.2 MB'), findsOneWidget);
      expect(find.text('From'), findsOneWidget);
      expect(find.byType(NameChip), findsOneWidget);
      expect(find.text('Pixel 8'), findsOneWidget);
      expect(find.text('Files'), findsOneWidget);
      expect(find.byType(FileTile), findsNWidgets(2));
      expect(find.text('photo.jpg'), findsOneWidget);
      expect(find.text('4.1 MB'), findsOneWidget);
      expect(find.text('notes.pdf'), findsOneWidget);
      expect(find.text('0.1 MB'), findsOneWidget);
      // Nothing can be taken out of what another device sends.
      expect(find.byTooltip('Don’t send photo.jpg'), findsNothing);
      expect(find.text('Save to'), findsOneWidget);
      expect(find.text(r'Downloads\File Syncer'), findsOneWidget);
      expect(find.text('Decline').hitTestable(), findsOneWidget);
      expect(find.text('Save').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pump(kPopupSettle);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(await answer, isTrue);
      expect(find.text('Save incoming files?'), findsNothing);
    });

    testWidgets('on $where a sender that lists nothing: no list', (
      tester,
    ) async {
      await pump(tester, phone: phone);
      final answer = ask(en);
      await tester.pumpAndSettle();
      expect(find.text('Files'), findsNothing);
      expect(find.byType(FileTile), findsNothing);
      expect(find.text('3 files · 4.2 MB'), findsOneWidget);
      await tester.pump(kPopupSettle);
      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      expect(await answer, isFalse);
    });

    testWidgets('on $where two hundred listed files: the list scrolls, Save '
        'and Decline stay in reach', (tester) async {
      await pump(tester, phone: phone);
      final answer = inApp.ask(
        Incoming(
          from: 'Pixel 8',
          count: 200,
          bytes: 200,
          folder: 'x',
          files: [for (var i = 0; i < 200; i++) OfferFile('photo-$i.jpg', 1)],
        ),
        en,
        folder: 'Downloads',
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Save').hitTestable(), findsOneWidget);
      await tester.pump(kPopupSettle);
      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      expect(await answer, isFalse);
    });

    testWidgets('on $where the question cannot be backed away: Back and '
        'Escape do nothing', (tester) async {
      await pump(tester, phone: phone);
      var answered = false;
      final answer = ask(en)..then((_) => answered = true);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(answered, isFalse);
      expect(find.text('Save incoming files?'), findsOneWidget);
      inApp.answer(false);
      await tester.pumpAndSettle();
      expect(await answer, isFalse);
    });
  }

  for (final choice in ['Save', 'Decline']) {
    testWidgets('a tap on $choice in the first moments does nothing, a later '
        'one answers', (tester) async {
      await pump(tester, phone: true);
      var done = false;
      final answer = ask(en).then((save) {
        done = true;
        return save;
      });
      await tester.pumpAndSettle();
      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();
      expect(done, isFalse);
      expect(find.text(choice), findsOneWidget);
      await tester.pump(kPopupSettle);
      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();
      expect(await answer, choice == 'Save');
    });
  }

  for (final phone in [true, false]) {
    testWidgets('on ${phone ? 'a phone' : 'Windows'} Save leads straight to '
        'the page of the files: home never shows between them, and the '
        'question is gone once that page is there', (tester) async {
      await pump(tester, phone: phone);
      final answer = ask(en).then((save) {
        // As the page of an arrival opens when Save lets the files come.
        if (save) {
          unawaited(
            navigator.currentState!.push(
              pageRoute<void>(
                navigator.currentContext!,
                builder: (_) => const Scaffold(body: Text('Receiving files')),
              ),
            ),
          );
        }
        return save;
      });
      await tester.pumpAndSettle();
      await tester.pump(kPopupSettle);
      expect(find.text('home'), findsNothing);
      await tester.tap(find.text('Save'));
      for (var frame = 0; frame < 50; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(find.text('home'), findsNothing, reason: 'frame $frame');
      }
      await tester.pumpAndSettle();
      expect(await answer, isTrue);
      expect(find.text('home'), findsNothing);
      expect(find.text('Receiving files'), findsOneWidget);
      expect(
        find.text('Save incoming files?', skipOffstage: false),
        findsNothing,
      );
      // Leaving the page of the files leads home.
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });
  }

  testWidgets('Save with nothing coming after it: the question goes and '
      'home is there', (tester) async {
    await pump(tester, phone: true);
    final answer = ask(en);
    await tester.pumpAndSettle();
    await tester.pump(kPopupSettle);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await answer, isTrue);
    expect(
      find.text('Save incoming files?', skipOffstage: false),
      findsNothing,
    );
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('Decline → false', (tester) async {
    await pump(tester);
    final answer = ask(en);
    await tester.pumpAndSettle();
    await tester.pump(kPopupSettle);
    await tester.tap(find.text('Decline'));
    await tester.pumpAndSettle();
    expect(await answer, isFalse);
  });

  testWidgets('in the language it is given', (tester) async {
    await pump(tester);
    final answer = ask(ru);
    await tester.pumpAndSettle();
    expect(find.text(ru.askTitle), findsOneWidget);
    expect(find.text(ru.save), findsOneWidget);
    inApp.answer(false);
    await tester.pumpAndSettle();
    expect(await answer, isFalse);
  });

  testWidgets('answer() closes an open question, and does nothing when none '
      'is open', (tester) async {
    await pump(tester);
    inApp.answer(true);
    final answer = ask(en);
    await tester.pumpAndSettle();
    inApp.answer(true);
    await tester.pumpAndSettle();
    expect(await answer, isTrue);
    expect(find.text('Save incoming files?'), findsNothing);
    inApp.answer(false);
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('one question at a time: a second one answers the first with '
      'no', (tester) async {
    await pump(tester);
    final first = ask(en);
    await tester.pumpAndSettle();
    final second = ask(en);
    await tester.pumpAndSettle();
    expect(await first, isFalse);
    expect(find.text('Save incoming files?'), findsOneWidget);
    await tester.pump(kPopupSettle);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await second, isTrue);
  });

  testWidgets('a question that comes while another box is open lies over '
      'it, and that box is still there afterwards', (tester) async {
    await pump(tester);
    showPanel<void>(
      navigator.currentContext!,
      builder: (_) => const Panel(
        title: 'Change code',
        cancelLabel: 'Cancel',
        child: Text('the other box'),
      ),
    );
    await tester.pumpAndSettle();
    final answer = ask(en);
    await tester.pumpAndSettle();
    expect(find.text('Save incoming files?').hitTestable(), findsOneWidget);
    await tester.pump(kPopupSettle);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await answer, isTrue);
    expect(find.text('the other box').hitTestable(), findsOneWidget);
  });

  testWidgets('a received text is a page on a phone and a box on Windows', (
    tester,
  ) async {
    await pump(tester, phone: true);
    var clicked = inApp.showText(from: 'Pixel 8', text: 'Meet at 10:30', s: en);
    await tester.pumpAndSettle();
    expect(find.byType(Panel), findsNothing);
    // The design's `.aux` page: the arrow and the app's name, then the
    // heading.
    expect(find.byType(AuxPage), findsOneWidget);
    expect(find.byType(TransferScaffold), findsNothing);
    expect(find.text('File Syncer'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.text('Received text'), findsOneWidget);
    expect(find.text('From Pixel 8'), findsOneWidget);
    expect(find.text('Meet at 10:30'), findsOneWidget);
    inApp.answerText(TextAction.close);
    await tester.pumpAndSettle();
    expect(await clicked, TextAction.close);

    await pump(tester, phone: false);
    clicked = inApp.showText(from: 'Pixel 8', text: 'Meet at 10:30', s: en);
    await tester.pumpAndSettle();
    expect(find.byType(Panel), findsOneWidget);
    expect(find.byType(AuxPage), findsNothing);
    expect(find.text('Text from Pixel 8'), findsOneWidget);
    expect(find.text('Meet at 10:30'), findsOneWidget);
    final box = tester.getRect(find.byType(Panel));
    expect(box.center.dx, 400);
    // Close stands at the left, the others at the right, Copy last.
    final close = tester.getCenter(find.text('Close'));
    final save = tester.getCenter(find.text('Save as file'));
    final copy = tester.getCenter(find.text('Copy'));
    expect(close.dx, lessThan(save.dx));
    expect(save.dx, lessThan(copy.dx));
    inApp.answerText(TextAction.close);
    await tester.pumpAndSettle();
    expect(await clicked, TextAction.close);
  });

  for (final phone in [true, false]) {
    testWidgets('on ${phone ? 'a phone' : 'Windows'} Copy, Save as file and '
        'Close answer, and Back means Close', (tester) async {
      await pump(tester, phone: phone);
      for (final (label, action) in [
        ('Copy', TextAction.copy),
        ('Save as file', TextAction.save),
        ('Close', TextAction.close),
      ]) {
        final clicked = inApp.showText(
          from: 'Pixel 8',
          text: 'Meet at 10:30',
          s: en,
        );
        await tester.pumpAndSettle();
        expect(find.text('Meet at 10:30'), findsOneWidget);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(await clicked, action);
        expect(find.text('Meet at 10:30'), findsNothing);
      }
      final clicked = inApp.showText(from: 'Pixel 8', text: 'x', s: en);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(await clicked, TextAction.close);
    });

    testWidgets('on ${phone ? 'a phone' : 'Windows'} a very long text '
        'scrolls, and the buttons stay in the window', (tester) async {
      await pump(tester, phone: phone);
      final clicked = inApp.showText(
        from: 'Pixel 8',
        text: 'word ' * 4000,
        s: en,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // A phone's page scrolls as a whole; a box keeps its buttons in sight.
      if (phone) await tester.ensureVisible(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Close').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(await clicked, TextAction.close);
    });
  }

  for (final width in [390.0, 700.0]) {
    testWidgets('the received text on a ${width == 700 ? 'tablet' : 'phone'}: '
        'the byline says who with the device mark, and Copy, Save as file '
        'and Close stand stacked, each the width of the quote, in that order', (
      tester,
    ) async {
      await pump(tester, phone: true, size: Size(width, 844));
      final clicked = inApp.showText(
        from: 'Pixel 8',
        text: 'Meet at 10:30',
        s: en,
      );
      await tester.pumpAndSettle();
      // The sender is in the byline, not in a line under the heading.
      final byline = find.text('From Pixel 8');
      expect(byline, findsOneWidget);
      expect(
        find.descendant(
          of: find.ancestor(of: byline, matching: find.byType(Row)).first,
          matching: find.byType(BrandMark),
        ),
        findsOneWidget,
      );
      final quote = tester.getRect(find.byType(SelectableText));
      // The card the quote stands in: the buttons are as wide as it is.
      final card = tester.getRect(
        find
            .ancestor(
              of: find.byType(SelectableText),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      final copy = tester.getRect(find.byType(TxButton).at(0));
      final save = tester.getRect(find.byType(TxButton).at(1));
      final close = tester.getRect(find.byType(TxButton).at(2));
      expect(find.text('Copy'), findsOneWidget);
      expect(copy.top, greaterThan(quote.bottom));
      expect(save.top, greaterThanOrEqualTo(copy.bottom + 9));
      expect(close.top, greaterThanOrEqualTo(save.bottom + 9));
      for (final r in [copy, save, close]) {
        expect(r.height, greaterThanOrEqualTo(48));
        expect(r.left, card.left);
        expect(r.width, card.width);
      }
      expect(copy.width, greaterThan(width * 0.6));
      // Close is the quiet one, in the accent, with no frame.
      final p = Palette.of(tester.element(find.text('Close')));
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Close'))
            .style!
            .foregroundColor!
            .resolve({}),
        p.accent,
      );
      inApp.answerText(TextAction.close);
      await tester.pumpAndSettle();
      await clicked;
    });
  }

  testWidgets('the arrow of the received text\'s page means Close', (
    tester,
  ) async {
    await pump(tester, phone: true);
    final clicked = inApp.showText(from: 'Pixel 8', text: 'x', s: en);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(await clicked, TextAction.close);
  });

  testWidgets('a long text at 320 x 568 and text x2: Copy can be scrolled '
      'to and tapped', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, phone: true, size: const Size(320, 568));
    final clicked = inApp.showText(from: 'Pixel 8', text: 'word ' * 600, s: en);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(find.text('Copy').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(await clicked, TextAction.copy);
  });

  testWidgets('the question and the review share one file list, and the '
      'question\'s folder is a FolderLine', (tester) async {
    await pump(tester, phone: true);
    final answer = inApp.ask(
      const Incoming(
        from: 'Pixel 8',
        count: 1,
        bytes: 5,
        folder: 'x',
        files: [OfferFile('a.pdf', 5)],
      ),
      en,
      folder: 'Downloads',
    );
    await tester.pumpAndSettle();
    expect(find.byType(PlainFileList), findsOneWidget);
    expect(find.byType(FolderLine), findsOneWidget);
    // Nothing can be taken out of what another device sends.
    expect(find.byIcon(Icons.remove), findsNothing);
    inApp.answer(false);
    await tester.pumpAndSettle();
    await answer;
  });

  testWidgets('the Windows box holds the text in at most 260 and its '
      'buttons in sight', (tester) async {
    await pump(tester, phone: false);
    final clicked = inApp.showText(
      from: 'Pixel 8',
      text: 'word ' * 4000,
      s: en,
    );
    await tester.pumpAndSettle();
    final quote = find.ancestor(
      of: find.byType(SelectableText),
      matching: find.byType(Container),
    );
    expect(tester.getSize(quote.first).height, 260);
    expect(find.text('Copy').hitTestable(), findsOneWidget);
    inApp.answerText(TextAction.close);
    await tester.pumpAndSettle();
    await clicked;
  });

  const longSender = 'Xiaomi 11T Pro рабочий телефон 12';
  const longFile = 'Отчёт о проделанной работе за четвёртый квартал 2026.docx';
  for (final (code, s) in [('en', en), ('ru', ru), ('sr', sr)]) {
    for (final scale in [1.0, 2.0]) {
      for (final (phone, size) in [
        (true, const Size(320, 568)),
        (false, const Size(420, 540)),
      ]) {
        testWidgets('the question and a received text hold in "$code" at '
            'x$scale on ${size.width.toInt()} x ${size.height.toInt()}', (
          tester,
        ) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await pump(tester, phone: phone, size: size);
          final answer = inApp.ask(
            const Incoming(
              from: longSender,
              count: 2,
              bytes: 4200000,
              folder: 'x',
              files: [OfferFile(longFile, 4100000), OfferFile('a.pdf', 5)],
            ),
            s,
            folder: r'Download/File Syncer/Очень длинная папка',
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'question $code');
          fit.wordsWhole(tester, 'question $code');
          expect(find.text(s.decline).hitTestable(), findsOneWidget);
          expect(find.text(s.save).hitTestable(), findsOneWidget);
          // All of each, not only its middle, is in the window.
          for (final label in [s.decline, s.save]) {
            expect(
              tester.getRect(find.widgetWithText(TextButton, label)).bottom,
              lessThanOrEqualTo(size.height),
              reason: label,
            );
          }
          for (final name in [longSender, longFile]) {
            expect(
              tester.getSize(find.text(name).first).width,
              greaterThan(40),
              reason: name,
            );
          }
          inApp.answer(false);
          await tester.pumpAndSettle();
          await answer;

          final clicked = inApp.showText(
            from: longSender,
            text: 'word ' * 300,
            s: s,
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'text $code');
          // A computer's box still cuts Copy in Russian at text ×2 in a
          // 420 wide window (`docs/open-items.md`); nothing else.
          fit.wordsWhole(
            tester,
            'text $code',
            known: !phone && code == 'ru' ? [s.copy] : const [],
          );
          // The byline is not cut away, and a phone's arrow can be hit.
          if (phone) {
            expect(
              tester.getSize(find.text(s.fromDevice(longSender))).width,
              greaterThan(40),
            );
            expect(
              find
                  .byTooltip(
                    MaterialLocalizations.of(tester.element(find.text(s.close)))
                        .backButtonTooltip,
                  )
                  .hitTestable(),
              findsOneWidget,
            );
          }
          for (final label in [s.copy, s.saveAsFile, s.close]) {
            // A phone's page scrolls as a whole.
            if (phone) await tester.ensureVisible(find.text(label));
            await tester.pumpAndSettle();
            expect(find.text(label).hitTestable(), findsOneWidget);
          }
          inApp.answerText(TextAction.close);
          await tester.pumpAndSettle();
          await clicked;
        });
      }
    }
  }

  test(
    'before the app has a window nothing can be shown: no, and Close',
    () async {
      expect(inApp.ready, isFalse);
      expect(await ask(en), isFalse);
      expect(
        await inApp.showText(from: 'Pixel 8', text: 'x', s: en),
        TextAction.close,
      );
    },
  );
}
