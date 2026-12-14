import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/tide_page.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/transfer_parts.dart';

import 'fakes.dart';
import 'fit.dart' as fit;

/// The review of the chosen files, before anything is sent.
void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakeSend send;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
  });
  tearDown(() => send.dispose());

  Future<void> pump(
    WidgetTester tester, {
    bool phone = true,
    Size? screen,
  }) async {
    tester.view.physicalSize =
        screen ?? (phone ? const Size(396, 840) : const Size(810, 620));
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

  const sampleFiles = [
    FileView(name: 'Itinerary.pdf', bytes: 2400000),
    FileView(name: 'Coast.jpg', bytes: 5800000),
    FileView(name: 'Harbour walk.mp4', bytes: 42000000),
    FileView(name: 'Notes.txt', bytes: 1100000),
  ];

  /// The design's folder: Trip, with Day 1 and Day 2 in it.
  const trip = [
    FileView(name: 'Beach.jpg', bytes: 18000000, folder: 'Trip/Day 1'),
    FileView(name: 'Sunset.mov', bytes: 63000000, folder: 'Trip/Day 1'),
    FileView(name: 'Route.pdf', bytes: 4000000, folder: 'Trip/Day 2'),
    FileView(name: 'Map.pdf', bytes: 3000000, folder: 'Trip'),
  ];

  SendView review({
    List<String> targets = const ['MacBook Pro', 'iPad', 'Windows laptop'],
    List<FileView> files = sampleFiles,
    PickSource source = PickSource.files,
    List<String> mayLoseFolders = const [],
  }) => SendView(
    targets: targets,
    phase: SendPhase.choosing,
    files: files,
    source: source,
    mayLoseFolders: mayLoseFolders,
  );

  Future<void> show(WidgetTester tester, SendView view) async {
    send.show(view);
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.widgetWithText(TxButton, label);

  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';

    testWidgets('on $where the review is a page in the frame: the way back '
        'and the app\'s name, the title, To with every name, the count, '
        'what they come to per device, and each file with its picture and '
        'size', (tester) async {
      await pump(tester, phone: phone);
      await show(tester, review());
      expect(find.byType(SendPage), findsOneWidget);
      expect(find.byType(TidePage), findsOneWidget);
      expect(find.byType(BarButton), findsOneWidget);
      expect(find.text('File Syncer'), findsOneWidget);
      expect(find.text('Review files'), findsOneWidget);
      expect(find.text('To'), findsOneWidget);
      expect(find.text('MacBook Pro, iPad, Windows laptop'), findsOneWidget);
      final bar = tester.widget<Container>(
        find.byKey(const ValueKey('envelope')),
      );
      expect((bar.decoration! as BoxDecoration).color, Palette.light.fileCard);
      expect(find.text('4 files'), findsOneWidget);
      expect(find.text('51.3 MB per device'), findsOneWidget);
      for (final (name, size) in [
        ('Itinerary.pdf', '2.4 MB'),
        ('Coast.jpg', '5.8 MB'),
        ('Harbour walk.mp4', '42.0 MB'),
        ('Notes.txt', '1.1 MB'),
      ]) {
        expect(find.text(name), findsOneWidget, reason: name);
        expect(find.text(size), findsOneWidget, reason: name);
      }
      for (final kind in ['pdf', 'image', 'video', 'other']) {
        expect(find.byKey(ValueKey('thumb-$kind')), findsOneWidget);
      }
      // No folder was chosen: nothing says so.
      expect(find.byType(FolderHead), findsNothing);
      expect(tester.takeException(), isNull);
      expect(find.text('Stop sending'), findsNothing);
    });

    testWidgets('on $where to one device: its name, the size without "per '
        'device", and the button says Send', (tester) async {
      await pump(tester, phone: phone);
      await show(tester, review(targets: const ['MacBook Pro']));
      expect(find.text('MacBook Pro'), findsOneWidget);
      expect(find.text('51.3 MB'), findsOneWidget);
      expect(find.textContaining('per device'), findsNothing);
      expect(button('Send'), findsOneWidget);
    });

    testWidgets('on $where Cancel, the button at the top and Back give the '
        'list up; Send sends it', (tester) async {
      await pump(tester, phone: phone);
      await show(tester, review());
      await tester.tap(button('Cancel'));
      await tester.tap(find.byType(BarButton));
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(send.calls, ['closeShown', 'closeShown', 'closeShown']);
      send.calls.clear();
      await tester.tap(button('Send to 3 devices'));
      await tester.pump();
      expect(send.calls, ['sendPrepared']);
    });
  }

  testWidgets('Escape gives the list up on a computer', (tester) async {
    await pump(tester, phone: false);
    await show(tester, review());
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(send.calls, ['closeShown']);
  });

  test('the button counts the devices, in each language\'s forms', () {
    expect(en.sendToCount(1), 'Send');
    expect(en.sendToCount(2), 'Send to 2 devices');
    expect(ru.sendToCount(1), 'Отправить');
    expect(ru.sendToCount(2), 'Отправить на 2 устройства');
    expect(ru.sendToCount(5), 'Отправить на 5 устройств');
    expect(ru.sendToCount(21), 'Отправить на 21 устройство');
    expect(sr.sendToCount(1), 'Pošalji');
    expect(sr.sendToCount(3), 'Pošalji na 3 uređaja');
    expect(sr.sendToCount(5), 'Pošalji na 5 uređaja');
  });

  testWidgets('a folder that was chosen stands over its files with its '
      'name and "Folder"; each file says where in it it lies, and one right '
      'in it only its size', (tester) async {
    await pump(tester);
    await show(tester, review(files: trip, source: PickSource.folder));
    expect(find.byType(FolderHead), findsOneWidget);
    expect(find.text('Trip'), findsOneWidget);
    expect(find.text('Folder'), findsOneWidget);
    expect(find.text('Day 1 · 18.0 MB'), findsOneWidget);
    expect(find.text('Day 1 · 63.0 MB'), findsOneWidget);
    expect(find.text('Day 2 · 4.0 MB'), findsOneWidget);
    expect(find.text('3.0 MB'), findsOneWidget);
    expect(find.text('4 files'), findsOneWidget);
    expect(find.text('88.0 MB per device'), findsOneWidget);
  });

  testWidgets('a folder for a device that has not said that it keeps '
      'folders: the review says that it may save the files without them; '
      'for devices that said so, nothing', (tester) async {
    await pump(tester);
    await show(tester, review(files: trip, source: PickSource.folder));
    expect(find.byKey(const ValueKey('folders-note')), findsNothing);
    await show(
      tester,
      review(
        files: trip,
        source: PickSource.folder,
        mayLoseFolders: const ['iPad'],
      ),
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('folders-note'))).data,
      'iPad may save these files without their folders. Update File Syncer '
      'there to keep them.',
    );
    await show(
      tester,
      review(
        files: trip,
        source: PickSource.folder,
        mayLoseFolders: const ['iPad', 'Windows laptop'],
      ),
    );
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('folders-note'))).data,
      startsWith('iPad and Windows laptop may save these files'),
    );
    expect(
      ru.mayLoseFolders('iPad'),
      'iPad: файлы могут сохраниться без папок. Обновите там File Syncer, '
      'чтобы папки сохранились.',
    );
    expect(
      sr.mayLoseFolders('iPad'),
      'iPad: fajlovi će možda biti sačuvani bez fascikli. Ažurirajte File '
      'Syncer tamo da bi fascikle ostale.',
    );
  });

  testWidgets('a folder with files from outside it: "Folder and separate '
      'files"; several folders: no head, and every file says its whole '
      'folder', (tester) async {
    await pump(tester);
    await show(
      tester,
      review(
        files: const [
          ...trip,
          FileView(name: 'Loose.txt', bytes: 1000000),
        ],
      ),
    );
    expect(find.text('Trip'), findsOneWidget);
    expect(find.text('Folder and separate files'), findsOneWidget);
    expect(find.text('1.0 MB'), findsOneWidget);
    await show(
      tester,
      review(
        files: const [
          ...trip,
          FileView(name: 'Bill.pdf', bytes: 2000000, folder: 'Papers/2026'),
        ],
      ),
    );
    expect(find.byType(FolderHead), findsNothing);
    expect(find.text('Trip/Day 1 · 18.0 MB'), findsOneWidget);
    expect(find.text('Trip · 3.0 MB'), findsOneWidget);
    expect(find.text('Papers/2026 · 2.0 MB'), findsOneWidget);
  });

  testWidgets('two files of one name in different folders are two rows, '
      'each with its folder, and each is left out by its own cross', (
    tester,
  ) async {
    await pump(tester);
    await show(
      tester,
      review(
        files: const [
          FileView(name: 'IMG_0001.jpg', bytes: 1000000, folder: 'Trip/Day 1'),
          FileView(name: 'IMG_0001.jpg', bytes: 2000000, folder: 'Trip/Day 2'),
        ],
      ),
    );
    expect(find.text('IMG_0001.jpg'), findsNWidgets(2));
    expect(find.text('Day 1 · 1.0 MB'), findsOneWidget);
    expect(find.text('Day 2 · 2.0 MB'), findsOneWidget);
    expect(
      find.byTooltip('Don’t send Trip/Day 1/IMG_0001.jpg'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Don’t send Trip/Day 2/IMG_0001.jpg'));
    await tester.pump();
    expect(send.calls, ['leaveOut 1']);
  });

  testWidgets('the round cross of a file leaves that file out, and is big '
      'enough to tap', (tester) async {
    await pump(tester);
    await show(tester, review());
    final cross = find.byTooltip('Don’t send Coast.jpg');
    expect(tester.getSize(cross).shortestSide, greaterThanOrEqualTo(48));
    await tester.tap(cross);
    await tester.pump();
    expect(send.calls, ['leaveOut 1']);
  });

  for (final (source, call) in [
    (PickSource.files, 'chooseFiles'),
    (PickSource.folder, 'chooseFolderToSend'),
    (PickSource.media, 'chooseMediaToSend'),
  ]) {
    testWidgets('with the last file left out the page stays: "Nothing '
        'selected", Send is off, and "Choose more files" opens the chooser '
        'they came from (${source.name})', (tester) async {
      await pump(tester);
      await show(tester, review(files: const [], source: source));
      expect(find.byType(SendPage), findsOneWidget);
      expect(find.text('Nothing selected'), findsOneWidget);
      expect(find.text('Review files'), findsNothing);
      expect(find.text('MacBook Pro, iPad, Windows laptop'), findsOneWidget);
      expect(find.byType(FileRows), findsNothing);
      expect(
        tester.widget<TxButton>(button('Send to 3 devices')).onPressed,
        isNull,
      );
      await tester.tap(button('Send to 3 devices'), warnIfMissed: false);
      await tester.pump();
      expect(send.calls, isEmpty);
      final shell = app.shell as FakeShell;
      final picked = [PickedFile(File('a.jpg'), folder: 'Trip')];
      shell
        ..nextFiles = picked
        ..nextMedia = picked
        ..folderPicked = picked;
      await tester.tap(find.text('Choose more files'));
      await tester.pumpAndSettle();
      expect(shell.calls, contains(call));
      expect(send.calls, ['prepare 1']);
      expect(send.preparedFrom, source);
      // Cancel still leaves.
      await tester.tap(button('Cancel'));
      expect(send.calls.last, 'closeShown');
    });
  }

  testWidgets('a chooser that is left without choosing changes nothing', (
    tester,
  ) async {
    await pump(tester);
    await show(tester, review(files: const []));
    await tester.tap(find.text('Choose more files'));
    await tester.pumpAndSettle();
    expect(send.calls, isEmpty);
    expect(find.text('Nothing selected'), findsOneWidget);
  });

  testWidgets('while another transfer runs, the review says it will wait', (
    tester,
  ) async {
    await pump(tester);
    send.busySending = true;
    await show(tester, review());
    expect(find.text(en.afterTransfer), findsOneWidget);
  });

  testWidgets('in a wide window the column is 610 at the most, in the '
      'middle, and the buttons stand at the right', (tester) async {
    await pump(tester, phone: false, screen: const Size(1190, 735));
    await show(tester, review());
    final bar = tester.getRect(find.byKey(const ValueKey('envelope')));
    expect(bar.width, kTidePageWidth - 2 * kTidePagePad);
    expect(bar.center.dx, closeTo(595, 0.5));
    final sendRect = tester.getRect(button('Send to 3 devices'));
    expect(sendRect.right, 1190 - kTidePagePad);
    expect(tester.getRect(button('Cancel')).right, lessThan(sendRect.left));
  });

  testWidgets('many files scroll under a foot that stays', (tester) async {
    await pump(tester);
    await show(
      tester,
      review(
        files: [
          for (var i = 0; i < 60; i++)
            FileView(name: 'photo $i.jpg', bytes: 1000000),
        ],
      ),
    );
    expect(button('Cancel').hitTestable(), findsOneWidget);
    expect(button('Send to 3 devices').hitTestable(), findsOneWidget);
    await fit.reachable(
      tester,
      find.byTooltip('Don’t send photo 59.jpg'),
      const Size(396, 840),
      'the last cross',
    );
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
        testWidgets('the review holds in "$code" at x$scale on '
            '${size.width.toInt()} x ${size.height.toInt()}, with files and '
            'with none', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          app.current = app.current.copyWith(language: code);
          const longName = 'Office laptop with a very long device name';
          const longFile =
              'Quarterly-report-final-version-with-a-very-long-name.docx';
          const longFolder = 'Trip/A folder with quite a long name inside';
          await pump(tester, phone: phone, screen: size);
          await show(
            tester,
            review(
              targets: const [longName, 'Pixel 8', 'iPad', 'Windows laptop'],
              mayLoseFolders: const [longName, 'Windows laptop'],
              files: const [
                FileView(name: longFile, bytes: 4100000, folder: longFolder),
                FileView(name: 'a.pdf', bytes: 5, folder: 'Trip'),
              ],
            ),
          );
          expect(tester.takeException(), isNull, reason: 'review $code');
          fit.wordsWhole(
            tester,
            'review $code',
            names: const ['A folder with quite a long name inside', 'Trip'],
          );
          fit.notCutToNothing(
            tester,
            find.textContaining(longName),
            'the names',
          );
          fit.notCutToNothing(tester, find.text(longFile), 'the file');
          fit.whole(
            tester,
            find.byKey(const ValueKey('folders-note')),
            'the note about folders',
          );
          for (final label in [s.cancel, s.sendToCount(4)]) {
            expect(button(label).hitTestable(), findsOneWidget, reason: label);
            expect(
              tester.getRect(button(label)).bottom,
              lessThanOrEqualTo(size.height),
              reason: label,
            );
          }
          await fit.reachable(
            tester,
            find.byKey(const ValueKey('leave-out-1')),
            size,
            'the cross',
          );
          await show(tester, review(files: const []));
          expect(tester.takeException(), isNull, reason: 'empty $code');
          fit.wordsWhole(tester, 'empty $code');
          await fit.reachable(
            tester,
            find.text(s.chooseMoreFiles),
            size,
            'Choose more files',
          );
        });
      }
    }
  }
}
