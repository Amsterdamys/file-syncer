import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/in_app.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync_protocol/protocol.dart';

const offer = Incoming(
  from: 'Pixel 8',
  count: 3,
  bytes: 4200000,
  folder: r'C:\Users\sample\Downloads\File Syncer',
);

/// The question and a received text as boxes inside a computer's window.
void main() {
  late GlobalKey<NavigatorState> navigator;
  late InApp inApp;

  setUp(() {
    navigator = GlobalKey<NavigatorState>();
    inApp = InApp(navigator);
  });

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    Device(
      phone: false,
      child: MaterialApp(
        theme: appTheme(Brightness.light),
        navigatorKey: navigator,
        home: const Scaffold(body: Text('home')),
      ),
    ),
  );

  Future<bool> ask(Strings s) =>
      inApp.ask(offer, s, folder: r'Downloads\File Syncer');

  testWidgets('the question is a box in the middle of the window: who, how '
      'much, where to; Save → true', (tester) async {
    await pump(tester);
    expect(inApp.ready, isTrue);
    final answer = ask(en);
    await tester.pumpAndSettle();
    expect(find.text('Save incoming files?'), findsOneWidget);
    expect(find.text('From Pixel 8'), findsOneWidget);
    expect(find.text('3 files'), findsOneWidget);
    expect(find.text('4.2 MB total'), findsOneWidget);
    expect(find.text(r'Downloads\File Syncer'), findsOneWidget);
    final box = tester.getRect(find.byType(Panel));
    expect(box.top, greaterThan(0));
    expect(box.bottom, lessThan(600));
    expect(box.center.dx, 400);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await answer, isTrue);
    expect(find.text('Save incoming files?'), findsNothing);
  });

  testWidgets('with the files the sender listed, the question names each '
      'with its size, under how many and how big', (tester) async {
    await pump(tester);
    final answer = inApp.ask(
      const Incoming(
        from: 'Pixel 8',
        count: 2,
        bytes: 4200000,
        folder: r'C:\Users\sample\Downloads\File Syncer',
        files: [
          OfferFile('photo.jpg', 4100000),
          OfferFile('notes.pdf', 100000),
        ],
      ),
      en,
      folder: r'Downloads\File Syncer',
    );
    await tester.pumpAndSettle();
    expect(find.text('2 files'), findsOneWidget);
    expect(find.text('4.2 MB total'), findsOneWidget);
    expect(find.byType(FileRows), findsOneWidget);
    expect(find.text('photo.jpg'), findsOneWidget);
    expect(find.text('4.1 MB'), findsOneWidget);
    expect(find.text('notes.pdf'), findsOneWidget);
    expect(find.text('0.1 MB'), findsOneWidget);
    // Nothing can be taken out of what another device sends.
    expect(find.byTooltip('Don’t send photo.jpg'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await answer, isTrue);
  });

  testWidgets('a sender that lists nothing: no list', (tester) async {
    await pump(tester);
    final answer = ask(en);
    await tester.pumpAndSettle();
    expect(find.byType(FileRows), findsNothing);
    await tester.tap(find.text('Decline'));
    await tester.pumpAndSettle();
    expect(await answer, isFalse);
  });

  testWidgets('two hundred listed files: the list scrolls, Save and '
      'Decline stay in reach', (tester) async {
    await pump(tester);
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
    final save = tester.getRect(find.text('Save'));
    expect(save.bottom, lessThan(600));
    expect(find.text('photo-199.jpg'), findsNothing);
    await tester.tap(find.text('Decline'));
    await tester.pumpAndSettle();
    expect(await answer, isFalse);
  });

  testWidgets('Decline → false', (tester) async {
    await pump(tester);
    final answer = ask(en);
    await tester.pumpAndSettle();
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
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await second, isTrue);
  });

  testWidgets('the question stays until it is answered: a click beside it '
      'and Escape do nothing', (tester) async {
    await pump(tester);
    var answered = false;
    final answer = ask(en)..then((_) => answered = true);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(answered, isFalse);
    expect(find.text('Save incoming files?'), findsOneWidget);
    inApp.answer(false);
    await tester.pumpAndSettle();
    expect(await answer, isFalse);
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
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await answer, isTrue);
    expect(find.text('the other box').hitTestable(), findsOneWidget);
  });

  testWidgets('a received text is shown with its sender; each button closes '
      'the box and says which it was', (tester) async {
    await pump(tester);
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
      expect(find.text('From Pixel 8'), findsOneWidget);
      expect(tester.getRect(find.byType(Panel)).bottom, lessThan(600));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(await clicked, action);
      expect(find.text('Meet at 10:30'), findsNothing);
    }
  });

  testWidgets('a very long text scrolls inside its box, and the buttons '
      'stay in the window', (tester) async {
    await pump(tester);
    final clicked = inApp.showText(
      from: 'Pixel 8',
      text: 'word ' * 4000,
      s: en,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.text('Close')).bottom, lessThan(600));
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(await clicked, TextAction.close);
  });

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
