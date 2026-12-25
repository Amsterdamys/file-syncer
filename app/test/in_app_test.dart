import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/in_app.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/tide_page.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fit.dart' as fit;

const offer = Incoming(
  from: 'Pixel 8',
  count: 3,
  bytes: 4200000,
  folder: r'C:\Users\sample\Downloads\File Syncer',
);

const longSender = 'Office laptop with a very long device name';
const longFile = 'Quarterly-report-final-version-with-a-very-long-name.docx';

/// An offer of [count] files, all listed.
Incoming offerOf(int count) => Incoming(
  from: 'iPad',
  count: count,
  bytes: count * 1000000,
  folder: 'x',
  files: [for (var i = 1; i <= count; i++) OfferFile('photo $i.jpg', 1000000)],
);

/// The question and a received text as pages inside the app, on a phone
/// and in a computer's window.
void main() {
  setUpAll(fit.loadWordFont);

  late GlobalKey<NavigatorState> navigator;
  late InApp inApp;

  /// What the page's Copy and Save as file are told, and how often.
  late bool copyGoes;
  late String? saveGives;
  late int copies;
  late int saves;

  setUp(() {
    navigator = GlobalKey<NavigatorState>();
    inApp = InApp(navigator);
    copyGoes = true;
    saveGives = 'Text 2026-12-14 09.41.00.txt';
    copies = 0;
    saves = 0;
  });

  Future<void> pump(
    WidgetTester tester, {
    bool phone = false,
    Size size = const Size(810, 620),
    bool wordFont = false,
  }) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          theme: wordFont
              ? fit.inWordFont(appTheme(Brightness.light))
              : appTheme(Brightness.light),
          navigatorKey: navigator,
          home: const Scaffold(body: Text('home')),
        ),
      ),
    );
  }

  Future<bool> ask(Strings s) =>
      inApp.ask(offer, s, folder: r'Downloads\File Syncer');

  Future<void> showText(
    Strings s, {
    String from = 'iPad',
    String text = 'Meet at the lake at 10.',
    Future<void>? gone,
  }) => inApp.showText(
    from: from,
    text: text,
    s: s,
    copy: () async {
      copies++;
      return copyGoes;
    },
    save: () async {
      saves++;
      return saveGives;
    },
    gone: gone ?? Completer<void>().future,
  );

  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';
    final size = phone ? const Size(396, 840) : const Size(810, 620);

    testWidgets('on $where the question is a page in the frame: the app\'s '
        'name with no way back, the sender, the count and the size, the '
        'files with their pictures, the folder, Decline and Save', (
      tester,
    ) async {
      await pump(tester, phone: phone, size: size);
      expect(inApp.ready, isTrue);
      final answer = inApp.ask(
        const Incoming(
          from: 'Pixel 8',
          count: 4,
          bytes: 6600000,
          folder: 'x',
          files: [
            OfferFile('photo.jpg', 4100000),
            OfferFile('notes.pdf', 100000),
            OfferFile('film.mov', 2100000),
            OfferFile('list.docx', 300000),
          ],
        ),
        en,
        folder: r'Downloads\File Syncer',
      );
      await tester.pumpAndSettle();
      expect(find.byType(Panel), findsNothing);
      expect(find.byType(OfferPage), findsOneWidget);
      expect(find.byType(TidePage), findsOneWidget);
      expect(find.byType(BarBrand), findsOneWidget);
      expect(find.byType(BarButton), findsNothing);
      expect(find.text('Save incoming files?'), findsOneWidget);
      expect(find.text('From'), findsOneWidget);
      expect(find.text('Pixel 8'), findsOneWidget);
      expect(find.text('4 files'), findsOneWidget);
      expect(find.text('6.6 MB'), findsOneWidget);
      expect(find.text('photo.jpg'), findsOneWidget);
      expect(find.text('4.1 MB'), findsOneWidget);
      expect(find.text('notes.pdf'), findsOneWidget);
      expect(find.text('0.1 MB'), findsOneWidget);
      expect(find.byKey(const ValueKey('thumb-image')), findsOneWidget);
      expect(find.byKey(const ValueKey('thumb-pdf')), findsOneWidget);
      expect(find.byKey(const ValueKey('thumb-video')), findsOneWidget);
      expect(find.byKey(const ValueKey('thumb-other')), findsOneWidget);
      expect(find.text(r'Save to Downloads\File Syncer'), findsOneWidget);
      // Nothing to leave out here.
      expect(find.byKey(const ValueKey('leave-out-0')), findsNothing);
      final save = tester.widget<TxButton>(
        find.widgetWithText(TxButton, 'Save'),
      );
      expect(save.kind, AppButtonKind.primary);
      expect(save.symbol, isNotNull);
      final decline = tester.getRect(find.widgetWithText(TxButton, 'Decline'));
      expect(
        decline.right,
        lessThan(tester.getRect(find.widgetWithText(TxButton, 'Save')).left),
      );
      await tester.pump(kPopupSettle);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(await answer, isTrue);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('on $where a sender that lists nothing: no list', (
      tester,
    ) async {
      await pump(tester, phone: phone, size: size);
      final answer = ask(en);
      await tester.pumpAndSettle();
      expect(find.byType(FileList), findsNothing);
      expect(find.text('3 files'), findsOneWidget);
      expect(find.byKey(const ValueKey('offer-folder')), findsOneWidget);
      expect(find.text('4.2 MB'), findsOneWidget);
      inApp.answer(false);
      await tester.pumpAndSettle();
      expect(await answer, isFalse);
    });

    testWidgets('on $where a long offer lists every file in a card the '
        'rows scroll in by themselves: who sends, the count, where they '
        'would be saved, and Save and Decline stay where they are', (
      tester,
    ) async {
      await pump(tester, phone: phone, size: size);
      final answer = inApp.ask(offerOf(200), en, folder: 'Downloads');
      await tester.pumpAndSettle();
      Map<String, Rect> fixed() => {
        'title': tester.getRect(find.text('Save incoming files?')),
        'from': tester.getRect(find.byKey(const ValueKey('envelope'))),
        'count': tester.getRect(find.text('200 files')),
        'list': tester.getRect(find.byType(FileList)),
        'folder': tester.getRect(find.byKey(const ValueKey('offer-folder'))),
        'save': tester.getRect(find.text('Save')),
        'decline': tester.getRect(find.text('Decline')),
      };
      final before = fixed();
      for (final rect in before.values) {
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
      }
      expect(before['list']!.height, greaterThanOrEqualTo(150));
      expect(
        before['folder']!.top,
        greaterThanOrEqualTo(before['list']!.bottom),
      );
      expect(before['save']!.top, greaterThan(before['folder']!.bottom));
      expect(find.text('photo 1.jpg'), findsOneWidget);
      expect(find.text('photo 200.jpg'), findsNothing);
      expect(
        tester.widgetList(find.byType(FileThumb)).length,
        lessThan(40),
        reason: 'rows are built lazily',
      );
      expect(find.byKey(const ValueKey('file-rows-more')), findsNothing);
      final page = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byKey(const ValueKey('tide-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(page.position.maxScrollExtent, 0);
      final list = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(FileList),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.drag(find.byType(FileList), const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(list.position.pixels, greaterThan(0));
      expect(fixed(), before);
      for (var i = 0; i < 5; i++) {
        list.position.jumpTo(list.position.maxScrollExtent);
        await tester.pumpAndSettle();
      }
      expect(find.text('photo 200.jpg'), findsOneWidget);
      expect(fixed(), before);
      expect(find.text('Save').hitTestable(), findsOneWidget);
      expect(find.text('Decline').hitTestable(), findsOneWidget);
      inApp.answer(false);
      await tester.pumpAndSettle();
      await answer;
    });

    testWidgets('on $where Back answers the question as Decline does, once '
        'the page has settled; Escape answers nothing', (tester) async {
      await pump(tester, phone: phone, size: size);
      var answered = false;
      final answer = ask(en)..then((_) => answered = true);
      await tester.pumpAndSettle();
      // It opened by itself: a Back that was on its way to what stood
      // there is not an answer.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(answered, isFalse);
      await tester.pump(kPopupSettle);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(answered, isFalse);
      expect(find.text('Save incoming files?'), findsOneWidget);
      final route = ModalRoute.of(tester.element(find.byType(OfferPage)))!;
      expect(route.popGestureEnabled, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(answered, isTrue);
      expect(await answer, isFalse);
      expect(find.text('home'), findsOneWidget);
    });
  }

  testWidgets('an offer of a few files shows them all in a card as high as '
      'they are, with no count of more', (tester) async {
    await pump(tester, phone: true, size: const Size(396, 840));
    final answer = inApp.ask(offerOf(6), en, folder: 'Downloads');
    await tester.pumpAndSettle();
    expect(find.byType(FileThumb), findsNWidgets(6));
    expect(find.byKey(const ValueKey('file-rows-more')), findsNothing);
    expect(tester.getSize(find.byType(FileList)).height, lessThan(420));
    final folder = tester.getRect(find.byKey(const ValueKey('offer-folder')));
    expect(
      folder.top - tester.getRect(find.byType(FileList)).bottom,
      lessThan(30),
    );
    inApp.answer(false);
    await tester.pumpAndSettle();
    await answer;
  });

  testWidgets('a sender that lists fewer files than it sends: the rest are '
      'counted', (tester) async {
    await pump(tester, phone: true, size: const Size(396, 840));
    final answer = inApp.ask(
      const Incoming(
        from: 'iPad',
        count: 9,
        bytes: 5,
        folder: 'x',
        files: [OfferFile('a.jpg', 1), OfferFile('b.jpg', 1)],
      ),
      en,
      folder: 'Downloads',
    );
    await tester.pumpAndSettle();
    expect(find.text('and 7 more'), findsOneWidget);
    inApp.answer(false);
    await tester.pumpAndSettle();
    await answer;
  });

  group('a sender that says where each file lies', () {
    const tree = Incoming(
      from: 'iPad',
      count: 5,
      bytes: 112000000,
      folder: 'x',
      files: [
        OfferFile('Beach.jpg', 18000000, folder: 'Trip/Day 1'),
        OfferFile('Sunset.mov', 63000000, folder: 'Trip/Day 1'),
        OfferFile('Route.pdf', 4000000, folder: 'Trip'),
        OfferFile('City.jpg', 24000000, folder: 'Trip/Day 2'),
        OfferFile('Notes.txt', 3000000),
      ],
    );

    /// What the rows of the list say, from the top: a folder as
    /// "[name | count]", a file by its name.
    List<String> rows(WidgetTester tester) {
      final tops = <(double, String)>[];
      for (final element in find.byType(FileTreeFolder).evaluate()) {
        final row = element.widget as FileTreeFolder;
        tops.add((
          tester.getTopLeft(find.byWidget(row)).dy,
          '[${row.name} | ${row.count}]',
        ));
      }
      for (final element
          in find
              .descendant(
                of: find.byType(FileList),
                matching: find.byType(FileThumb),
              )
              .evaluate()) {
        final thumb = element.widget as FileThumb;
        tops.add((tester.getTopLeft(find.byWidget(thumb)).dy, thumb.name));
      }
      tops.sort((a, b) => a.$1.compareTo(b.$1));
      return [for (final (_, said) in tops) said];
    }

    for (final phone in [true, false]) {
      testWidgets('on ${phone ? 'a phone' : 'a computer'}: each folder is '
          'a row with its files under it, in the order they come in', (
        tester,
      ) async {
        await pump(
          tester,
          phone: phone,
          size: phone ? const Size(396, 840) : const Size(810, 760),
        );
        final answer = inApp.ask(tree, en, folder: 'Downloads');
        await tester.pumpAndSettle();
        expect(rows(tester), [
          '[Trip/Day 1 | 2 files]',
          'Beach.jpg',
          'Sunset.mov',
          '[Trip | 1 file]',
          'Route.pdf',
          '[Trip/Day 2 | 1 file]',
          'City.jpg',
          'Notes.txt',
        ]);
        // A file under a folder stands further in than one in none.
        expect(
          tester.getTopLeft(find.text('Beach.jpg')).dx,
          greaterThan(tester.getTopLeft(find.text('Notes.txt')).dx),
        );
        expect(find.text('5 files'), findsOneWidget);
        expect(find.byKey(const ValueKey('file-rows-more')), findsNothing);
        inApp.answer(false);
        await tester.pumpAndSettle();
        await answer;
      });
    }

    testWidgets('a long one lists every file under its folder, and the '
        'rows scroll; a folder says how many files it has in all; only '
        'what the sender did not name is counted at the end', (tester) async {
      await pump(tester, phone: true, size: const Size(396, 840));
      final answer = inApp.ask(
        Incoming(
          from: 'iPad',
          count: 43,
          bytes: 43,
          folder: 'x',
          files: [
            for (var i = 1; i <= 4; i++)
              OfferFile('a$i.jpg', 1, folder: 'Trip/Day 1'),
            for (var i = 1; i <= 36; i++)
              OfferFile('b$i.jpg', 1, folder: 'Trip/Day 2'),
          ],
        ),
        en,
        folder: 'Downloads',
      );
      await tester.pumpAndSettle();
      expect(rows(tester).take(8), [
        '[Trip/Day 1 | 4 files]',
        'a1.jpg',
        'a2.jpg',
        'a3.jpg',
        'a4.jpg',
        '[Trip/Day 2 | 36 files]',
        'b1.jpg',
        'b2.jpg',
      ]);
      expect(find.byKey(const ValueKey('file-rows-more')), findsNothing);
      final list = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(FileList),
          matching: find.byType(Scrollable),
        ),
      );
      for (var i = 0; i < 5; i++) {
        list.position.jumpTo(list.position.maxScrollExtent);
        await tester.pumpAndSettle();
      }
      expect(find.text('b36.jpg'), findsOneWidget);
      expect(find.text('and 3 more'), findsOneWidget);
      expect(find.text('Save').hitTestable(), findsOneWidget);
      inApp.answer(false);
      await tester.pumpAndSettle();
      await answer;
    });

    testWidgets('a sender from before folders: plain names, as ever', (
      tester,
    ) async {
      await pump(tester, phone: true, size: const Size(396, 840));
      final answer = inApp.ask(offerOf(3), en, folder: 'Downloads');
      await tester.pumpAndSettle();
      expect(find.byType(FileList), findsOneWidget);
      expect(find.byType(FileTreeFolder), findsNothing);
      inApp.answer(false);
      await tester.pumpAndSettle();
      await answer;
    });
  });

  for (final (size, scale) in [
    (const Size(320, 420), 2.0),
    (const Size(420, 300), 1.0),
  ]) {
    testWidgets('where what stays leaves the rows of a long offer too '
        'little room (${size.width.toInt()} x ${size.height.toInt()} at '
        'x$scale) the whole page scrolls, and Save and Decline stay', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, phone: size.width < 400, size: size);
      final answer = inApp.ask(offerOf(200), en, folder: 'Downloads');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final page = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byKey(const ValueKey('tide-scroll')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(page.position.maxScrollExtent, greaterThan(0));
      expect(
        tester.getSize(find.byType(FileList, skipOffstage: false)).height,
        greaterThanOrEqualTo(100),
      );
      expect(find.text('Save').hitTestable(), findsOneWidget);
      expect(find.text('Decline').hitTestable(), findsOneWidget);
      page.position.jumpTo(page.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('offer-folder')).hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      inApp.answer(false);
      await tester.pumpAndSettle();
      await answer;
    });
  }

  for (final choice in ['Save', 'Decline']) {
    testWidgets('a tap on $choice in the first moments does nothing, a later '
        'one answers', (tester) async {
      await pump(tester, phone: true, size: const Size(396, 840));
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
    testWidgets('on ${phone ? 'a phone' : 'a computer'} Save leads straight to '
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

  testWidgets('Decline → false', (tester) async {
    await pump(tester);
    final answer = ask(en);
    await tester.pumpAndSettle();
    await tester.pump(kPopupSettle);
    await tester.tap(find.text('Decline'));
    await tester.pumpAndSettle();
    expect(await answer, isFalse);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('in the language it is given', (tester) async {
    await pump(tester);
    final answer = ask(ru);
    await tester.pumpAndSettle();
    expect(find.text(ru.askTitle), findsOneWidget);
    expect(find.text(ru.save), findsOneWidget);
    expect(find.text(ru.files(3)), findsOneWidget);
    inApp.answer(false);
    await tester.pumpAndSettle();
    await answer;
  });

  testWidgets('answer() closes an open question, as when the sender gives '
      'up, and does nothing when none is open', (tester) async {
    await pump(tester);
    inApp.answer(false);
    final answer = ask(en);
    await tester.pumpAndSettle();
    expect(find.byType(OfferPage), findsOneWidget);
    inApp.answer(false);
    await tester.pumpAndSettle();
    expect(await answer, isFalse);
    expect(find.byType(OfferPage), findsNothing);
    expect(find.text('home'), findsOneWidget);
    inApp.answer(true);
  });

  testWidgets('one question at a time: a second one answers the first with '
      'no', (tester) async {
    await pump(tester);
    final first = ask(en);
    await tester.pumpAndSettle();
    final second = ask(en);
    await tester.pumpAndSettle();
    expect(await first, isFalse);
    expect(find.byType(OfferPage), findsOneWidget);
    inApp.answer(true);
    await tester.pumpAndSettle();
    expect(await second, isTrue);
  });

  testWidgets('a newer text lies over an older one; its Close does not act '
      'at once, for a tap that was meant for the older one, and then shows '
      'the older one', (tester) async {
    await pump(tester);
    final first = showText(en, text: 'one');
    await tester.pumpAndSettle();
    final second = showText(en, text: 'two');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('two'), findsOneWidget);
    await tester.tap(find.text('Close').last);
    await tester.pump();
    expect(find.text('two'), findsOneWidget);
    await tester.pump(kPopupSettle);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await second;
    expect(find.text('two'), findsNothing);
    expect(find.text('one'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await first;
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('a text that is taken away goes from under a newer one, and '
      'from the top', (tester) async {
    await pump(tester);
    final (one, two) = (Completer<void>(), Completer<void>());
    final first = showText(en, text: 'one', gone: one.future);
    await tester.pumpAndSettle();
    final second = showText(en, text: 'two', gone: two.future);
    await tester.pumpAndSettle();
    one.complete();
    await tester.pumpAndSettle();
    await first;
    expect(find.text('two'), findsOneWidget);
    expect(find.text('one', skipOffstage: false), findsNothing);
    two.complete();
    await tester.pumpAndSettle();
    await second;
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('a text that was taken away before its page could open does '
      'not stay', (tester) async {
    await pump(tester);
    final shown = showText(en, gone: Future.value());
    await tester.pumpAndSettle();
    await shown;
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('a question that comes while a text is open lies over it, '
      'and the text is still there afterwards', (tester) async {
    await pump(tester);
    final text = showText(en);
    await tester.pumpAndSettle();
    final answer = ask(en);
    await tester.pumpAndSettle();
    expect(find.text('Save incoming files?'), findsOneWidget);
    inApp.answer(false);
    await tester.pumpAndSettle();
    await answer;
    expect(find.text('Received text'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await text;
    expect(find.text('home'), findsOneWidget);
  });

  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';
    final size = phone ? const Size(396, 840) : const Size(810, 620);

    testWidgets('on $where a received text is a page in the frame: the way '
        'back, the title, who it is from in the Text card\'s colours, the '
        'text to select from, Copy, Save as file and Close', (tester) async {
      await pump(tester, phone: phone, size: size);
      final shown = showText(en);
      await tester.pumpAndSettle();
      expect(find.byType(Panel), findsNothing);
      expect(find.byType(ReceivedTextPage), findsOneWidget);
      expect(find.byType(BarButton), findsOneWidget);
      expect(find.text('Received text'), findsOneWidget);
      expect(find.text('From'), findsOneWidget);
      expect(find.text('iPad'), findsOneWidget);
      final bar = tester.widget<Container>(
        find.byKey(const ValueKey('envelope')),
      );
      expect((bar.decoration! as BoxDecoration).color, Palette.light.textCard);
      expect(
        find.widgetWithText(SelectableText, 'Meet at the lake at 10.'),
        findsOneWidget,
      );
      // Copy is what a text is opened for: the main button, in the foot
      // beside Close.
      final foot = find.byKey(const ValueKey('tide-foot'));
      final copyButton = find.descendant(
        of: foot,
        matching: find.widgetWithText(TxButton, 'Copy'),
      );
      expect(copyButton, findsOneWidget);
      expect(tester.widget<TxButton>(copyButton).kind, AppButtonKind.primary);
      final save = tester.widget<TxButton>(
        find.widgetWithText(TxButton, 'Save as file'),
      );
      expect(save.back, Palette.light.textCard);
      final closeButton = find.descendant(
        of: foot,
        matching: find.widgetWithText(TxButton, 'Close'),
      );
      expect(tester.widget<TxButton>(closeButton).kind, AppButtonKind.base);
      expect(
        tester.getRect(closeButton).center.dx,
        lessThan(tester.getRect(copyButton).center.dx),
      );
      // Nothing was copied or saved by showing it.
      expect(copies, 0);
      expect(saves, 0);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await shown;
      expect(find.text('home'), findsOneWidget);
      expect(copies, 0);
      expect(saves, 0);
    });

    testWidgets('on $where Copy copies, says Copied, and the page stays; '
        'Save as file says the file\'s real name, and the page stays', (
      tester,
    ) async {
      await pump(tester, phone: phone, size: size);
      var closed = false;
      final shown = showText(en)..then((_) => closed = true);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(copies, 1);
      expect(find.text('Copied'), findsOneWidget);
      expect(find.byType(ReceivedTextPage), findsOneWidget);
      expect(closed, isFalse);
      await tester.tap(find.text('Save as file'));
      await tester.pumpAndSettle();
      expect(saves, 1);
      expect(find.text('Copied'), findsNothing);
      expect(
        find.text('Saved as Text 2026-12-14 09.41.00.txt'),
        findsOneWidget,
      );
      expect(find.text('Meet at the lake at 10.'), findsOneWidget);
      expect(closed, isFalse);
      // And again, as often as wanted.
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(copies, 2);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await shown;
    });

    testWidgets('on $where the button itself says Copied, with a tick, and '
        'after a moment it is Copy again', (tester) async {
      final handle = tester.ensureSemantics();
      // In real letters, so that the button is as wide as it is for a user.
      await pump(tester, phone: phone, size: size, wordFont: true);
      final shown = showText(en);
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('text-copy'));
      final before = tester.getRect(button);
      await tester.tap(button);
      await tester.pump();
      expect(
        find.descendant(of: button, matching: find.text('Copied')),
        findsOneWidget,
      );
      expect(tester.getRect(button), before);
      // A screen reader is told.
      expect(
        tester
            .getSemantics(find.byKey(const ValueKey('copy-said')))
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );
      await tester.pump(const Duration(seconds: 3));
      expect(
        find.descendant(of: button, matching: find.text('Copy')),
        findsOneWidget,
      );
      expect(find.text('Copied'), findsNothing);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await shown;
      handle.dispose();
    });

    testWidgets('on $where a Copy or a Save that fails says so, and the '
        'text stays for another try', (tester) async {
      await pump(tester, phone: phone, size: size);
      copyGoes = false;
      saveGives = null;
      final shown = showText(en);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(find.text(en.cantCopy), findsOneWidget);
      expect(find.text('Copied'), findsNothing);
      expect(find.text('Meet at the lake at 10.'), findsOneWidget);
      await tester.tap(find.text('Save as file'));
      await tester.pumpAndSettle();
      expect(find.text(en.cantSave), findsOneWidget);
      expect(find.textContaining('Saved as'), findsNothing);
      expect(find.byType(ReceivedTextPage), findsOneWidget);
      copyGoes = true;
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(find.text('Copied'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await shown;
    });

    testWidgets('on $where Back, the button at the top and Escape close it, '
        'and do nothing else', (tester) async {
      await pump(tester, phone: phone, size: size);
      var shown = showText(en);
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await shown;
      expect(find.text('home'), findsOneWidget);
      shown = showText(en);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BarButton));
      await tester.pumpAndSettle();
      await shown;
      expect(find.text('home'), findsOneWidget);
      shown = showText(en);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await shown;
      expect(find.text('home'), findsOneWidget);
      expect(copies, 0);
      expect(saves, 0);
    });

    testWidgets('on $where a very long text scrolls inside its card, and '
        'Copy, Save as file and Close stay in the window', (tester) async {
      await pump(tester, phone: phone, size: size);
      final shown = showText(en, text: 'line of the text\n' * 400);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final card = tester.getRect(find.byKey(const ValueKey('received-text')));
      expect(card.bottom, lessThan(size.height));
      for (final label in ['Copy', 'Save as file', 'Close']) {
        expect(find.text(label).hitTestable(), findsOneWidget, reason: label);
        expect(
          tester.getRect(find.widgetWithText(TxButton, label)).bottom,
          lessThanOrEqualTo(size.height),
          reason: label,
        );
      }
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await shown;
    });

    testWidgets('on $where a long string with no space wraps inside the '
        'card', (tester) async {
      await pump(tester, phone: phone, size: size);
      final shown = showText(en, text: 'x' * 500);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final card = tester.getRect(find.byKey(const ValueKey('received-text')));
      final text = tester.getRect(find.byType(SelectableText));
      expect(text.left, greaterThanOrEqualTo(card.left));
      expect(text.right, lessThanOrEqualTo(card.right));
      expect(text.height, greaterThan(40));
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await shown;
    });
  }

  testWidgets('copyAndClose, as Copy of the notification: the text is '
      'copied and its page closes; when the copy fails it stays', (
    tester,
  ) async {
    await pump(tester, phone: true, size: const Size(396, 840));
    await inApp.copyAndClose();
    expect(copies, 0);
    copyGoes = false;
    var closed = false;
    final shown = showText(en)..then((_) => closed = true);
    await tester.pumpAndSettle();
    await inApp.copyAndClose();
    await tester.pumpAndSettle();
    expect(copies, 1);
    expect(closed, isFalse);
    copyGoes = true;
    await inApp.copyAndClose();
    await tester.pumpAndSettle();
    await shown;
    expect(copies, 2);
    expect(find.text('home'), findsOneWidget);
  });

  for (final (code, s) in [('en', en), ('ru', ru), ('sr', sr)]) {
    for (final scale in [1.0, 2.0]) {
      for (final (phone, size) in [
        (true, const Size(396, 840)),
        (true, const Size(320, 568)),
        (false, const Size(420, 540)),
        (false, const Size(810, 620)),
        (false, const Size(1190, 735)),
      ]) {
        testWidgets('the question and a received text hold in "$code" at '
            'x$scale on ${size.width.toInt()} x ${size.height.toInt()}', (
          tester,
        ) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await pump(tester, phone: phone, size: size);
          var answer = inApp.ask(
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
          // The first row of the list, in sight or under the fold.
          fit.notCutToNothing(
            tester,
            find.text(longFile, skipOffstage: false),
            longFile,
          );
          inApp.answer(false);
          await tester.pumpAndSettle();
          await answer;

          // The same with the folders the files lie in.
          const longFolder = 'Trip/A folder with quite a long name inside';
          answer = inApp.ask(
            const Incoming(
              from: longSender,
              count: 2,
              bytes: 4200000,
              folder: 'x',
              files: [
                OfferFile(longFile, 4100000, folder: longFolder),
                OfferFile('a.pdf', 5, folder: 'Trip'),
              ],
            ),
            s,
            folder: r'Download/File Syncer/Очень длинная папка',
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'tree $code');
          // In the list, as far as its rows are made: the long folder
          // is the first of them.
          expect(
            find.byType(FileTreeFolder, skipOffstage: false),
            findsWidgets,
          );
          fit.notCutToNothing(
            tester,
            find.text(longFolder, skipOffstage: false),
            longFolder,
          );
          fit.wordsWhole(
            tester,
            'question $code',
            names: const [
              'Download/File Syncer/Очень длинная папка',
              'Trip/A folder with quite a long name inside',
            ],
          );
          // All of each, not only its middle, is in the window.
          for (final label in [s.decline, s.save]) {
            final button = find.widgetWithText(TxButton, label);
            expect(button.hitTestable(), findsOneWidget, reason: label);
            expect(
              tester.getRect(button).bottom,
              lessThanOrEqualTo(size.height),
              reason: label,
            );
          }
          fit.notCutToNothing(tester, find.text(longSender), longSender);
          inApp.answer(false);
          await tester.pumpAndSettle();
          await answer;

          final shown = showText(s, from: longSender, text: 'word ' * 300);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'text $code');
          fit.wordsWhole(tester, 'text $code');
          fit.notCutToNothing(tester, find.text(longSender), 'the sender');
          expect(find.byType(BarButton).hitTestable(), findsOneWidget);
          final close = find.widgetWithText(TxButton, s.close);
          expect(close.hitTestable(), findsOneWidget);
          expect(tester.getRect(close).bottom, lessThanOrEqualTo(size.height));
          for (final label in [s.copy, s.saveAsFile]) {
            await fit.reachable(tester, find.text(label), size, label);
          }
          await tester.tap(find.text(s.saveAsFile));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'saved $code');
          fit.wordsWhole(
            tester,
            'saved $code',
            names: const ['Text 2026-12-14 09.41.00.txt'],
          );
          await tester.ensureVisible(find.byKey(const ValueKey('status-note')));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('status-note')).hitTestable(),
            findsOneWidget,
          );
          await tester.tap(close);
          await tester.pumpAndSettle();
          await shown;
        });
      }
    }
  }

  test('before the app has a window nothing can be shown: the question is '
      'answered no, a text returns at once', () async {
    expect(inApp.ready, isFalse);
    expect(await ask(en), isFalse);
    await showText(en);
    expect(copies, 0);
  });

  testWidgets('on a phone a received text can be swiped back from, once it '
      'has settled', (tester) async {
    await pump(tester, phone: true, size: const Size(396, 840));
    final shown = showText(en);
    await tester.pumpAndSettle();
    ModalRoute<Object?> route() =>
        ModalRoute.of(tester.element(find.byType(ReceivedTextPage)))!;
    expect(route().popGestureEnabled, isFalse);
    await tester.pump(kPopupSettle);
    await tester.pump();
    expect(route().popGestureEnabled, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await shown;
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('the page that stays while files are made ready: Back is its '
      'Cancel, and it cannot be swiped away', (tester) async {
    await pump(tester, phone: true, size: const Size(396, 840));
    var cancelled = 0;
    final context = navigator.currentContext!;
    unawaited(
      navigator.currentState!.push(
        preparingRoute(context, en, onCancel: () => cancelled++),
      ),
    );
    // Its sign turns for as long as it is there: it never comes to rest.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final route = ModalRoute.of(tester.element(find.text(en.preparingTitle)))!;
    expect(route.popGestureEnabled, isFalse);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(cancelled, 1);
    expect(find.text(en.preparingTitle), findsOneWidget);
  });
}
