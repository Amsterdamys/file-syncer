import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/review_sort.dart';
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
    Brightness theme = Brightness.light,
    bool roboto = false,
  }) async {
    tester.view.physicalSize =
        screen ?? (phone ? const Size(396, 840) : const Size(810, 620));
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          // In the font of a phone where what fits is what is asked: the
          // test font is near twice as wide.
          theme: roboto ? fit.inWordFont(appTheme(theme)) : appTheme(theme),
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
    Object? draft = 'first',
  }) => SendView(
    draft: draft,
    targets: targets,
    phase: SendPhase.choosing,
    // As what sends says them: each with its place in the list.
    files: [
      for (final (i, file) in files.indexed)
        FileView(
          name: file.name,
          bytes: file.bytes,
          folder: file.folder,
          index: i,
          modified: file.modified,
          source: file.source,
        ),
    ],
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
    // The folder on a line of its own, over the size.
    expect(find.text('Day 1'), findsNWidgets(2));
    expect(find.text('Day 2'), findsOneWidget);
    expect(find.text('18.0 MB'), findsOneWidget);
    expect(find.text('63.0 MB'), findsOneWidget);
    expect(find.text('4.0 MB'), findsOneWidget);
    expect(find.text('3.0 MB'), findsOneWidget);
    expect(find.byKey(const ValueKey('file-folder-3')), findsNothing);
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
      'files"; several folders: how many, "Includes subfolders", and every '
      'file says its whole folder; with files from outside them too: '
      '"Folders and separate files"', (tester) async {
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
    expect(find.byType(FolderHead), findsOneWidget);
    expect(find.text('2 folders'), findsOneWidget);
    expect(find.text('Includes subfolders'), findsOneWidget);
    expect(find.text('Trip/Day 1'), findsNWidgets(2));
    expect(find.text('Trip'), findsOneWidget);
    expect(find.text('Papers/2026'), findsOneWidget);
    await show(
      tester,
      review(
        files: const [
          ...trip,
          FileView(name: 'Bill.pdf', bytes: 2000000, folder: 'Papers/2026'),
          FileView(name: 'Loose.txt', bytes: 1000000),
        ],
      ),
    );
    expect(find.text('2 folders'), findsOneWidget);
    expect(find.text('Folders and separate files'), findsOneWidget);
    // One of the two folders is left out with its only file: the other
    // one is named again.
    await show(tester, review(files: const [...trip]));
    expect(find.text('2 folders'), findsNothing);
    expect(find.text('Trip'), findsOneWidget);
    expect(find.text('Folder'), findsOneWidget);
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
    expect(find.text('Day 1'), findsOneWidget);
    expect(find.text('Day 2'), findsOneWidget);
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
      expect(find.byType(FileList), findsNothing);
      expect(find.byKey(const ValueKey('sort-row')), findsNothing);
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

  group('dates and sorting', () {
    DateTime day(int d) => DateTime(2026, 12, d, 10);

    // The design's folder, in the order it was picked.
    final dated = [
      FileView(
        name: 'Beach.jpg',
        bytes: 18000000,
        folder: 'Trip/Day 1',
        index: 0,
        modified: day(12),
      ),
      FileView(
        name: 'Sunset.mov',
        bytes: 63000000,
        folder: 'Trip/Day 1',
        index: 1,
        modified: day(10),
      ),
      FileView(
        name: 'City.jpg',
        bytes: 24000000,
        folder: 'Trip/Day 1',
        index: 2,
        modified: day(14),
      ),
      FileView(
        name: 'Route.pdf',
        bytes: 4000000,
        folder: 'Trip/Day 2',
        index: 3,
        modified: day(13),
      ),
      FileView(
        name: 'Day two.mov',
        bytes: 91000000,
        folder: 'Trip/Day 2',
        index: 4,
        modified: day(9),
      ),
    ];

    /// The names of the rows, from the top.
    List<String> names(WidgetTester tester) {
      final found = <String>[];
      for (var i = 0; i < 2000; i++) {
        final row = find.byKey(ValueKey('file-name-$i'));
        if (row.evaluate().isEmpty) break;
        found.add(tester.widget<Text>(row).data!);
      }
      return found;
    }

    Future<void> tap(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    String said(WidgetTester tester) =>
        tester.getSemantics(find.byKey(const ValueKey('sort-announce'))).label;

    testWidgets('a row says its size and the day its file was changed; a '
        'file without a day says its size alone', (tester) async {
      await pump(tester);
      await show(
        tester,
        review(
          files: [
            dated[4],
            const FileView(name: 'copy.jpg', bytes: 2000000, index: 1),
          ],
        ),
      );
      expect(find.text('91.0 MB · Dec 9, 2026'), findsOneWidget);
      expect(find.text('Day 2'), findsOneWidget);
      expect(find.text('2.0 MB'), findsOneWidget);
      app.current = app.current.copyWith(language: 'ru');
      await show(tester, review(files: [dated[4]]));
      expect(find.textContaining('9 дек. 2026 г.'), findsOneWidget);
      app.current = app.current.copyWith(language: 'sr');
      await show(tester, review(files: [dated[4]], draft: 'sr'));
      expect(find.textContaining('9. dec 2026.'), findsOneWidget);
    });

    testWidgets('"Sort by" stands over the list with Original, Size and '
        'Date, Original chosen; with one file there is no such row; with '
        'no file that has a day there is no Date', (tester) async {
      await pump(tester);
      await show(tester, review(files: dated));
      expect(find.text('Sort by'), findsOneWidget);
      for (final by in ['original', 'size', 'date']) {
        expect(find.byKey(ValueKey('sort-$by')), findsOneWidget);
      }
      expect(
        tester.getSemantics(find.byKey(const ValueKey('sort-original'))),
        isSemantics(label: 'Original', isButton: true, isSelected: true),
      );
      expect(
        tester.getSemantics(find.byKey(const ValueKey('sort-size'))),
        isSemantics(label: 'Size', isButton: true, isSelected: false),
      );
      expect(names(tester).take(3), ['Beach.jpg', 'Sunset.mov', 'City.jpg']);

      await show(tester, review(files: [dated.first], draft: 'one'));
      expect(find.byKey(const ValueKey('sort-row')), findsNothing);

      await show(tester, review(draft: 'undated'));
      expect(find.byKey(const ValueKey('sort-size')), findsOneWidget);
      expect(find.byKey(const ValueKey('sort-date')), findsNothing);
    });

    testWidgets('Size shows the largest first, with an arrow down; again, '
        'the smallest first, with an arrow up; Date starts with the newest '
        'whatever Size was; Original puts them back', (tester) async {
      await pump(tester);
      await show(tester, review(files: dated));
      await tap(tester, 'sort-size');
      expect(names(tester).take(3), ['Day two.mov', 'Sunset.mov', 'City.jpg']);
      expect(find.byKey(const ValueKey('sort-arrow-down')), findsOneWidget);
      expect(said(tester), 'Largest first');
      expect(
        tester.getSemantics(find.byKey(const ValueKey('sort-size'))),
        isSemantics(
          label: 'Size',
          value: 'Largest first',
          isButton: true,
          isSelected: true,
        ),
      );
      await tap(tester, 'sort-size');
      expect(names(tester).take(3), ['Route.pdf', 'Beach.jpg', 'City.jpg']);
      expect(find.byKey(const ValueKey('sort-arrow-up')), findsOneWidget);
      expect(find.byKey(const ValueKey('sort-arrow-down')), findsNothing);
      expect(said(tester), 'Smallest first');
      await tap(tester, 'sort-date');
      expect(names(tester).take(3), ['City.jpg', 'Route.pdf', 'Beach.jpg']);
      expect(find.byKey(const ValueKey('sort-arrow-down')), findsOneWidget);
      expect(said(tester), 'Newest first');
      await tap(tester, 'sort-date');
      expect(names(tester).first, 'Day two.mov');
      expect(said(tester), 'Oldest first');
      await tap(tester, 'sort-original');
      expect(names(tester).take(3), ['Beach.jpg', 'Sunset.mov', 'City.jpg']);
      expect(find.byKey(const ValueKey('sort-arrow-down')), findsNothing);
      expect(find.byKey(const ValueKey('sort-arrow-up')), findsNothing);
      expect(said(tester), 'Original order');
      // Nothing of this was said to what sends.
      expect(send.calls, isEmpty);
    });

    testWidgets('sorting changes what is shown and nothing else: Send sends '
        'the list as it was picked, and the totals stay', (tester) async {
      await pump(tester);
      final view = review(files: dated);
      await show(tester, view);
      await tap(tester, 'sort-size');
      expect(find.text('5 files'), findsOneWidget);
      expect(find.text('200.0 MB per device'), findsOneWidget);
      expect(
        [for (final file in send.shown!.files) file.index],
        [0, 1, 2, 3, 4],
      );
      await tester.tap(button('Send to 3 devices'));
      await tester.pump();
      expect(send.calls, ['sendPrepared']);
    });

    testWidgets('under each order a cross leaves out its own file, also of '
        'two files with one name; the order stays when one is gone, and '
        'the count and the size are those of what is left', (tester) async {
      await pump(tester);
      final twins = [
        FileView(
          name: 'IMG_0001.jpg',
          bytes: 1000000,
          folder: 'Trip/Day 1',
          index: 0,
          modified: day(2),
        ),
        FileView(
          name: 'IMG_0001.jpg',
          bytes: 5000000,
          folder: 'Trip/Day 2',
          index: 1,
          modified: day(1),
        ),
        FileView(
          name: 'Map.pdf',
          bytes: 3000000,
          folder: 'Trip',
          index: 2,
          modified: day(3),
        ),
      ];
      await show(tester, review(files: twins));
      await tap(tester, 'sort-size');
      // Largest first: Day 2's twin is the first row.
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('file-folder-0'))).data,
        'Day 2',
      );
      await tester.tap(find.byKey(const ValueKey('leave-out-0')));
      await tester.pump();
      expect(send.calls, ['leaveOut 1']);
      send.calls.clear();
      await tap(tester, 'sort-date');
      // Newest first: Map.pdf, then Day 1's twin, then Day 2's.
      expect(names(tester), ['Map.pdf', 'IMG_0001.jpg', 'IMG_0001.jpg']);
      await tester.tap(find.byTooltip('Don’t send Trip/Day 1/IMG_0001.jpg'));
      await tester.pump();
      expect(send.calls, ['leaveOut 0']);
      send.calls.clear();
      await tap(tester, 'sort-date');
      await tester.tap(find.byKey(const ValueKey('leave-out-0')));
      await tester.pump();
      // Oldest first: Day 2's twin.
      expect(send.calls, ['leaveOut 1']);

      // What sends took Day 1's twin out: the others move up a place.
      await show(
        tester,
        review(
          files: [
            FileView(
              name: 'IMG_0001.jpg',
              bytes: 5000000,
              folder: 'Trip/Day 2',
              index: 0,
              modified: day(1),
            ),
            FileView(
              name: 'Map.pdf',
              bytes: 3000000,
              folder: 'Trip',
              index: 1,
              modified: day(3),
            ),
          ],
        ),
      );
      expect(names(tester), ['IMG_0001.jpg', 'Map.pdf']);
      expect(find.byKey(const ValueKey('sort-arrow-up')), findsOneWidget);
      expect(find.text('2 files'), findsOneWidget);
      expect(find.text('8.0 MB per device'), findsOneWidget);
      send.calls.clear();
      await tester.tap(find.byKey(const ValueKey('leave-out-1')));
      await tester.pump();
      expect(send.calls, ['leaveOut 1']);
    });

    testWidgets('files that are chosen anew are shown as they were picked '
        'again', (tester) async {
      await pump(tester);
      await show(tester, review(files: dated));
      await tap(tester, 'sort-size');
      await tap(tester, 'sort-size');
      expect(names(tester).first, 'Route.pdf');
      await show(tester, review(files: dated, draft: 'second'));
      expect(names(tester).first, 'Beach.jpg');
      expect(
        tester.getSemantics(find.byKey(const ValueKey('sort-original'))),
        isSemantics(label: 'Original', isButton: true, isSelected: true),
      );
      expect(said(tester), '');
    });

    testWidgets('sorted by date, when the last file with a day is left out '
        'the rest is shown as it was picked', (tester) async {
      await pump(tester);
      await show(
        tester,
        review(
          files: [
            const FileView(name: 'a.jpg', bytes: 1),
            FileView(name: 'b.jpg', bytes: 2, index: 1, modified: day(1)),
            const FileView(name: 'c.jpg', bytes: 3, index: 2),
          ],
        ),
      );
      await tap(tester, 'sort-date');
      expect(names(tester), ['b.jpg', 'a.jpg', 'c.jpg']);
      await show(
        tester,
        review(
          files: const [
            FileView(name: 'a.jpg', bytes: 1),
            FileView(name: 'c.jpg', bytes: 3, index: 1),
          ],
        ),
      );
      expect(find.byKey(const ValueKey('sort-date')), findsNothing);
      expect(names(tester), ['a.jpg', 'c.jpg']);
    });

    testWidgets('a picture that was picked is drawn small from its own '
        'file, decoded no bigger than its place; a film and a file that '
        'is no picture keep the drawn ones', (tester) async {
      await pump(tester);
      await show(
        tester,
        review(
          files: const [
            FileView(
              name: 'Beach.jpg',
              bytes: 1,
              source: '/pictures/Beach.jpg',
            ),
            FileView(
              name: 'Sunset.mov',
              bytes: 2,
              index: 1,
              source: '/pictures/Sunset.mov',
            ),
            FileView(
              name: 'Route.pdf',
              bytes: 3,
              index: 2,
              source: '/pictures/Route.pdf',
            ),
            FileView(name: 'City.jpg', bytes: 4, index: 3),
          ],
        ),
      );
      final pictures = tester.widgetList<Image>(find.byType(Image)).toList();
      expect(pictures, hasLength(1));
      final provider = pictures.single.image;
      expect(provider, isA<ResizeImage>());
      final small = provider as ResizeImage;
      expect(small.width, lessThanOrEqualTo(160));
      expect(small.width, greaterThan(0));
      expect(small.height, isNull);
      expect(
        (small.imageProvider as FileImage).file.path,
        '/pictures/Beach.jpg',
      );
      // Until it is there, and where it cannot be drawn, the drawn one.
      expect(find.byKey(const ValueKey('thumb-image')), findsNWidgets(2));
      expect(find.byKey(const ValueKey('thumb-video')), findsOneWidget);
      expect(find.byKey(const ValueKey('thumb-pdf')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('a long list', () {
    List<FileView> many(int count) => [
      for (var i = 0; i < count; i++)
        FileView(
          name: 'photo $i.jpg',
          bytes: (i + 1) * 1000,
          index: i,
          modified: DateTime(2026, 1, 1).add(Duration(days: i % 300)),
        ),
    ];

    /// Where what does not scroll stands.
    Map<String, Rect> fixed(WidgetTester tester) => {
      'title': tester.getRect(find.text('Review files')),
      'to': tester.getRect(find.byKey(const ValueKey('envelope'))),
      'count': tester.getRect(find.byType(CountLine)),
      'sort': tester.getRect(find.byKey(const ValueKey('sort-row'))),
      'list': tester.getRect(find.byType(FileList)),
      'cancel': tester.getRect(button('Cancel')),
      'send': tester.getRect(button('Send to 3 devices')),
    };

    for (final (phone, size) in [
      (true, const Size(396, 840)),
      (false, const Size(420, 540)),
      (false, const Size(810, 620)),
      (false, const Size(1190, 735)),
    ]) {
      for (final count in [18, 2000]) {
        testWidgets('of $count files on ${size.width.toInt()} x '
            '${size.height.toInt()}: only the rows scroll, in their card; '
            'the title, To, the count, the sorting and the buttons stay '
            'where they are; rows are made as they come into view', (
          tester,
        ) async {
          await pump(tester, phone: phone, screen: size, roboto: true);
          await show(tester, review(files: many(count)));
          expect(tester.takeException(), isNull);
          final before = fixed(tester);
          for (final rect in before.values) {
            expect(rect.top, greaterThanOrEqualTo(0));
            expect(rect.bottom, lessThanOrEqualTo(size.height));
          }
          expect(before['list']!.bottom, lessThan(before['send']!.top));
          expect(before['list']!.height, greaterThanOrEqualTo(150));
          expect(find.text('photo 0.jpg'), findsOneWidget);
          expect(find.text('photo ${count - 1}.jpg'), findsNothing);
          expect(
            tester.widgetList(find.byType(FileThumb)).length,
            lessThan(40),
            reason: 'rows are built lazily',
          );
          // The page itself has nowhere to go.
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
          expect(list.position.maxScrollExtent, greaterThan(0));
          expect(
            find.descendant(
              of: find.byType(FileList),
              matching: find.byType(Scrollbar),
            ),
            findsOneWidget,
          );
          await tester.drag(find.byType(FileList), const Offset(0, -300));
          await tester.pumpAndSettle();
          expect(list.position.pixels, greaterThan(0));
          expect(fixed(tester), before);
          // How long a list is, is only known where it ends.
          for (var i = 0; i < 5; i++) {
            list.position.jumpTo(list.position.maxScrollExtent);
            await tester.pumpAndSettle();
          }
          expect(find.text('photo ${count - 1}.jpg'), findsOneWidget);
          expect(fixed(tester), before);
          await fit.reachable(
            tester,
            find.byTooltip('Don’t send photo ${count - 1}.jpg'),
            size,
            'the last cross',
          );
          // A new order starts at the top of the list.
          await tester.tap(find.byKey(const ValueKey('sort-size')));
          await tester.pumpAndSettle();
          expect(list.position.pixels, 0);
          expect(find.text('photo ${count - 1}.jpg'), findsOneWidget);
          expect(fixed(tester), before);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('a short list is as high as its rows, and nothing scrolls', (
      tester,
    ) async {
      await pump(tester);
      await show(tester, review(files: many(3)));
      final card = tester.getRect(find.byType(FileList));
      expect(card.height, lessThan(260));
      final list = tester.state<ScrollableState>(
        find.descendant(
          of: find.byType(FileList),
          matching: find.byType(Scrollable),
        ),
      );
      expect(list.position.maxScrollExtent, 0);
    });

    for (final (size, scale) in [
      (const Size(320, 420), 2.0),
      (const Size(396, 300), 1.0),
      (const Size(420, 330), 1.3),
    ]) {
      testWidgets('where what stays leaves the rows too little room '
          '(${size.width.toInt()} x ${size.height.toInt()} at x$scale) the '
          'whole page scrolls, the list keeps room for three rows, and '
          'the buttons stay', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pump(tester, phone: size.width < 400, screen: size);
        await show(tester, review(files: many(18)));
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
        // Near three rows, and never more than the page shows at once.
        final list = tester.getSize(find.byType(FileList, skipOffstage: false));
        expect(list.height, greaterThanOrEqualTo(120));
        expect(list.height, lessThanOrEqualTo(page.position.viewportDimension));
        for (final label in ['Cancel', 'Send to 3 devices']) {
          expect(button(label).hitTestable(), findsOneWidget);
          expect(
            tester.getRect(button(label)).bottom,
            lessThanOrEqualTo(size.height),
          );
        }
        await fit.reachable(
          tester,
          find.byKey(const ValueKey('sort-size')),
          size,
          'Size',
        );
        page.position.jumpTo(page.position.maxScrollExtent);
        await tester.pumpAndSettle();
        await fit.reachable(
          tester,
          find.byKey(const ValueKey('leave-out-0')),
          size,
          'the first cross',
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  for (final (code, s) in [('en', en), ('ru', ru), ('sr', sr)]) {
    for (final scale in [1.0, 2.0]) {
      for (final (phone, size, theme) in [
        (true, const Size(396, 840), Brightness.light),
        (true, const Size(396, 840), Brightness.dark),
        (true, const Size(320, 568), Brightness.light),
        (false, const Size(420, 540), Brightness.dark),
        (false, const Size(810, 620), Brightness.light),
        (false, const Size(1190, 735), Brightness.dark),
      ]) {
        testWidgets('the review holds in "$code" at x$scale on '
            '${size.width.toInt()} x ${size.height.toInt()} '
            '(${theme.name}), with files, sorted, and with none', (
          tester,
        ) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          app.current = app.current.copyWith(language: code);
          const longName = 'Office laptop with a very long device name';
          const longFile =
              'Quarterly-report-final-version-with-a-very-long-name.docx';
          const longFolder = 'Trip/A folder with quite a long name inside';
          await pump(tester, phone: phone, screen: size, theme: theme);
          await show(
            tester,
            review(
              targets: const [longName, 'Pixel 8', 'iPad', 'Windows laptop'],
              mayLoseFolders: const [longName, 'Windows laptop'],
              files: [
                FileView(
                  name: longFile,
                  bytes: 4100000,
                  folder: longFolder,
                  modified: DateTime(2026, 9, 23),
                ),
                const FileView(
                  name: 'a.pdf',
                  bytes: 5,
                  folder: 'Trip',
                  index: 1,
                ),
                for (var i = 2; i < 18; i++)
                  FileView(
                    name: 'photo $i.jpg',
                    bytes: i * 1000000,
                    index: i,
                    modified: DateTime(2026, 12, i),
                  ),
              ],
            ),
          );
          expect(tester.takeException(), isNull, reason: 'review $code');
          for (final by in ReviewSort.values) {
            await fit.reachable(
              tester,
              find.byKey(ValueKey('sort-${by.name}')),
              size,
              'sort by ${by.name}',
            );
            fit.whole(
              tester,
              find.descendant(
                of: find.byKey(ValueKey('sort-${by.name}')),
                matching: find.text(s.sortChoice(by)),
              ),
              'the word of ${by.name}',
            );
          }
          // Oldest first: the file with the long name leads.
          await tester.tap(find.byKey(const ValueKey('sort-date')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('sort-date')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'sorted $code');

          expect(
            tester.getSize(find.byType(FileList)).height,
            greaterThanOrEqualTo(120),
            reason: 'the list keeps room',
          );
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
          expect(find.text(s.sortBy), findsOneWidget);
          // Newest first: a row as most are.
          await tester.ensureVisible(find.byKey(const ValueKey('sort-date')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('sort-date')));
          await tester.pumpAndSettle();
          await fit.reachable(
            tester,
            find.byKey(const ValueKey('leave-out-0')),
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
