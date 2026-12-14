import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/arrival_page.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/in_app.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/transfer_detail.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'review_samples.dart';
import 'transfer_samples.dart' hide mb;

/// The receiving side of a send that was checked for duplicates: the
/// question under "Ask me first", the arrival and its result; and what
/// the sender sees when the answer is no.
void main() {
  setUpAll(fit.loadWordFont);

  final ru = stringsOf(Lang.ru);
  final sr = stringsOf(Lang.sr);

  /// The example as the Mac is asked: [fresh] new files of the three,
  /// [copies] of the five it has as copies, the rest of those skipped.
  Incoming asked({int fresh = 3, int copies = 5, int? skipped}) {
    final files = [
      for (final (i, file) in tripFiles.indexed)
        if (i < 5 ? i < copies : i - 5 < fresh)
          OfferFile(file.name, file.bytes, folder: file.folder, copy: i < 5),
    ];
    final left = skipped ?? 5 - copies;
    return Incoming(
      from: 'Pixel 8',
      count: files.length,
      bytes: files.fold(0, (all, f) => all + f.bytes),
      folder: 'x',
      files: files,
      checked: true,
      copies: copies,
      copyBytes: files.where((f) => f.copy).fold(0, (all, f) => all + f.bytes),
      skipped: left,
      skippedBytes: left * mb,
    );
  }

  group('the question', () {
    late GlobalKey<NavigatorState> navigator;
    late InApp inApp;

    setUp(() {
      navigator = GlobalKey<NavigatorState>();
      inApp = InApp(navigator);
    });

    Future<void> pump(
      WidgetTester tester, {
      bool phone = true,
      Size size = const Size(396, 840),
      Brightness theme = Brightness.light,
      double scale = 1,
    }) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      return tester.pumpWidget(
        Device(
          phone: phone,
          child: MaterialApp(
            theme: fit.inWordFont(appTheme(theme)),
            navigatorKey: navigator,
            home: const Scaffold(body: Text('home')),
          ),
        ),
      );
    }

    Future<Future<bool>> ask(
      WidgetTester tester,
      Incoming offer, [
      Strings s = en,
    ]) async {
      final answer = inApp.ask(offer, s, folder: 'Documents');
      await rest(tester);
      return answer;
    }

    for (final phone in [true, false]) {
      testWidgets('new files and copies '
          '(${phone ? 'phone' : 'computer'}): the title counts both, three '
          'lines say what comes and what stays out, the originals stay, '
          'Decline and Accept', (tester) async {
        await pump(
          tester,
          phone: phone,
          size: phone ? const Size(396, 840) : const Size(810, 620),
        );
        final answer = await ask(tester, asked(copies: 3));
        expect(find.text('Save 3 new files and 3 copies?'), findsOneWidget);
        expect(find.text('Pixel 8'), findsOneWidget);
        expect(find.text('New files'), findsOneWidget);
        expect(find.text('12.0 MB'), findsOneWidget);
        expect(find.text('Numbered copies'), findsOneWidget);
        expect(find.text('1.2 GB'), findsOneWidget);
        expect(find.text('Already here · skipped 2'), findsOneWidget);
        expect(
          find.text('Your original files will stay unchanged.'),
          findsOneWidget,
        );
        expect(find.text('Save to Documents'), findsOneWidget);
        // Each copy is marked in the list.
        expect(find.text('850.0 MB · Copy'), findsOneWidget);
        expect(find.widgetWithText(TxButton, 'Decline'), findsOneWidget);
        expect(find.widgetWithText(TxButton, 'Save'), findsNothing);
        await tester.tap(find.widgetWithText(TxButton, 'Accept'));
        await tester.pumpAndSettle();
        expect(await answer, isTrue);
      });
    }

    testWidgets('only new files, nothing left out: no line about copies or '
        'about what is here, and nothing about originals', (tester) async {
      await pump(tester);
      final answer = await ask(tester, asked(copies: 0, skipped: 0));
      expect(find.text('Save 3 new files?'), findsOneWidget);
      expect(find.text('New files'), findsOneWidget);
      expect(find.text('Numbered copies'), findsNothing);
      expect(find.textContaining('Already here'), findsNothing);
      expect(find.textContaining('original files'), findsNothing);
      await tester.tap(find.widgetWithText(TxButton, 'Decline'));
      await tester.pumpAndSettle();
      expect(await answer, isFalse);
    });

    testWidgets('only copies: "Save 5 copies?"; new files with five left '
        'out: the line says how many', (tester) async {
      await pump(tester);
      var answer = await ask(tester, asked(fresh: 0));
      expect(find.text('Save 5 copies?'), findsOneWidget);
      expect(find.text('New files'), findsNothing);
      expect(find.text('Numbered copies'), findsOneWidget);
      inApp.answer(false);
      await tester.pumpAndSettle();
      await answer;
      answer = await ask(tester, asked(copies: 0));
      expect(find.text('Save 3 new files?'), findsOneWidget);
      expect(find.text('Already here · skipped 5'), findsOneWidget);
      expect(
        find.text('Your original files will stay unchanged.'),
        findsOneWidget,
      );
      inApp.answer(false);
      await tester.pumpAndSettle();
      await answer;
    });

    testWidgets('a sender that did not check is asked about exactly as '
        'before', (tester) async {
      await pump(tester);
      final answer = await ask(
        tester,
        const Incoming(
          from: 'Pixel 8',
          count: 1,
          bytes: 4100000,
          folder: 'x',
          files: [OfferFile('photo.jpg', 4100000)],
        ),
      );
      expect(find.text('Save incoming files?'), findsOneWidget);
      expect(find.text('1 file'), findsOneWidget);
      expect(find.widgetWithText(TxButton, 'Save'), findsOneWidget);
      expect(find.widgetWithText(TxButton, 'Accept'), findsNothing);
      expect(find.text('New files'), findsNothing);
      expect(find.textContaining('original files'), findsNothing);
      inApp.answer(false);
      await tester.pumpAndSettle();
      await answer;
    });

    test('the title in Russian and Serbian, for 1, 2, 5 and 21', () {
      expect(
        [
          for (final n in [1, 2, 5, 21]) ru.saveChecked(n, n),
        ],
        [
          'Сохранить 1 новый файл и 1 копию?',
          'Сохранить 2 новых файла и 2 копии?',
          'Сохранить 5 новых файлов и 5 копий?',
          'Сохранить 21 новый файл и 21 копию?',
        ],
      );
      expect(
        [
          for (final n in [1, 2, 5, 21]) sr.saveChecked(n, n),
        ],
        [
          'Sačuvati 1 novi fajl i 1 kopiju?',
          'Sačuvati 2 nova fajla i 2 kopije?',
          'Sačuvati 5 novih fajlova i 5 kopija?',
          'Sačuvati 21 novi fajl i 21 kopiju?',
        ],
      );
      expect(ru.saveChecked(0, 5), 'Сохранить 5 копий?');
      expect(sr.saveChecked(3, 0), 'Sačuvati 3 nova fajla?');
      for (final s in [ru, sr]) {
        for (final (word, english) in [
          (s.numberedCopies, en.numberedCopies),
          (s.alreadyHereSkipped(5), en.alreadyHereSkipped(5)),
          (s.originalsUnchanged, en.originalsUnchanged),
          (s.accept, en.accept),
          (s.savedOnly(3), en.savedOnly(3)),
          (s.skippedHere(5), en.skippedHere(5)),
          (s.transferDeclined, en.transferDeclined),
          (s.nothingSentOrCopied, en.nothingSentOrCopied),
          (s.skippedGroup(5, 'X'), en.skippedGroup(5, 'X')),
          (s.fileSkipped, en.fileSkipped),
          (s.checkingDuplicates, en.checkingDuplicates),
        ]) {
          expect(word, isNotEmpty);
          expect(word, isNot(english));
        }
      }
    });

    for (final s in [en, ru, sr]) {
      for (final (phone, size) in [
        (true, const Size(396, 840)),
        (true, const Size(320, 640)),
        (false, const Size(420, 540)),
        (false, const Size(810, 620)),
        (false, const Size(1190, 735)),
      ]) {
        for (final scale in [1.0, 2.0]) {
          testWidgets('fits: ${s.lang.name}, ${size.width.round()} x '
              '${size.height.round()}, text x$scale', (tester) async {
            await pump(tester, phone: phone, size: size, scale: scale);
            final answer = await ask(tester, asked(copies: 3), s);
            final why = '${s.lang.name} $size x$scale';
            expect(tester.takeException(), isNull, reason: why);
            fit.wordsWhole(tester, why);
            for (final label in [s.decline, s.accept]) {
              await fit.reachable(
                tester,
                find.widgetWithText(TxButton, label),
                size,
                '$why: $label',
              );
            }
            inApp.answer(false);
            await tester.pumpAndSettle();
            await answer;
          });
        }
      }
    }
  });

  group('the arrival', () {
    late FakeApp app;
    late FakeSend send;

    setUp(() {
      app = FakeApp();
      send = FakeSend(app);
    });
    tearDown(() => send.dispose());

    /// What arrived of the example: three new files and [copies] copies,
    /// each under the name it was saved with.
    Arrival arrived({
      int copies = 5,
      int skipped = 0,
      bool over = true,
      int fresh = 3,
    }) {
      final files = [
        for (var i = 0; i < copies; i++)
          FileView(
            name: i == 0 ? 'Coast (2).mov' : 'Copy $i (2).jpg',
            bytes: tripFiles[i].bytes,
            index: i,
            copy: true,
            stage: over ? FileStage.done : FileStage.waiting,
          ),
        for (var i = 0; i < fresh; i++)
          FileView(
            name: tripFiles[5 + i].name,
            bytes: tripFiles[5 + i].bytes,
            index: copies + i,
            stage: FileStage.done,
          ),
      ];
      return Arrival(
        id: 'a1',
        from: 'Pixel 8',
        count: files.length,
        bytes: files.fold(0, (all, f) => all + f.bytes),
        files: files,
        over: over,
        ok: over,
        saved: over ? files.length : fresh,
        checked: true,
        copies: copies,
        skipped: skipped,
        canShowSaved: true,
      );
    }

    test('the panel counts new files and copies apart, and says what was '
        'already here', () {
      HeroView hero(Arrival a, [Strings s = en]) =>
          arrivalHero(a, s, where: 'Documents');
      expect(hero(arrived()).info, '3 saved · 5 copies saved');
      expect(hero(arrived()).notes, ['Saved in Documents']);
      final skipped = hero(arrived(copies: 0, skipped: 5));
      expect(skipped.info, '3 saved');
      expect(skipped.notes, ['5 already here — skipped', 'Saved in Documents']);
      expect(hero(arrived(fresh: 0)).info, '5 copies saved');
      expect(hero(arrived(), ru).info, 'Сохранено: 3 · 5 копий сохранено');
      expect(
        hero(arrived(copies: 0, skipped: 5), sr).notes.first,
        'Već ovde: 5 — preskočeno',
      );
      // One that was not checked is as it was.
      expect(
        arrivalHero(savedScene(), en, where: 'Documents').info,
        '5 of 5 saved',
      );
    });

    for (final desktop in [false, true]) {
      testWidgets('its page (${desktop ? 'computer' : 'phone'}): the '
          'copies are marked under the names they were saved with, and the '
          'folder can be shown where the system can', (tester) async {
        await pumpHost(tester, app, send, desktop: desktop, wordFont: true);
        app.show(arrived(skipped: 0, copies: 2));
        await rest(tester);
        expect(find.text('Files saved'), findsOneWidget);
        expect(find.text('3 saved · 2 copies saved'), findsOneWidget);
        expect(find.text('Coast (2).mov'), findsOneWidget);
        expect(find.text('850.0 MB · Copy'), findsOneWidget);
        expect(find.text('4.0 MB'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('arrival-show')),
          desktop ? findsOneWidget : findsNothing,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('the sender, when the answer is no', () {
    DeviceView declined(String name) => DeviceView(
      id: name,
      name: name,
      stage: DeviceStage.failed,
      files: [
        for (final (i, file) in tripFiles.indexed)
          FileView(
            name: file.name,
            bytes: file.bytes,
            index: i,
            stage: i < 5 ? FileStage.skipped : FileStage.waiting,
          ),
      ],
      line: (s) => s.briefDeclined,
      result: SendResult(
        end: SendEnd.declined,
        kind: OfferKind.files,
        target: name,
        total: 8,
        sent: 0,
        failed: 0,
        skipped: 5,
      ),
    );

    test('the heading is "Transfer declined" when every device said no, '
        'and the panel says that nothing was sent or copied', () {
      final view = sendOf([declined('MacBook Pro')], files: tripFiles);
      expect(sendHeading(view, en), 'Transfer declined');
      expect(sendHeading(view, ru), 'Передача отклонена');
      expect(sendHeading(view, sr), 'Prenos odbijen');
      final hero = deviceHero(view.devices.single, en, text: false);
      expect(hero.notes, [
        'Declined on MacBook Pro.',
        'Nothing was sent or copied.',
      ]);
      // Beside a device that has it, the send is incomplete as ever.
      expect(
        sendHeading(sendOf([delivered('iPad'), declined('MacBook Pro')]), en),
        'Delivery incomplete',
      );
    });
  });
}
