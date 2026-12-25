import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/arrival_page.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/tide_page.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/transfer_detail.dart';
import 'package:screensync/src/transfers_page.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'transfer_samples.dart';

// What a send and an arrival do together is in transfers_page_test.dart.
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
    bool desktop = false,
    Size? size,
    bool lessMotion = false,
  }) => pumpHost(
    tester,
    app,
    send,
    desktop: desktop,
    size: size,
    lessMotion: lessMotion,
  );

  /// Shows [arrival], as far as [progress] says, and lets it come to rest.
  Future<void> show(
    WidgetTester tester,
    Arrival? arrival, {
    Transfer? progress,
  }) async {
    app.arriving = progress;
    app.show(arrival);
    await rest(tester);
  }

  String stateOf(WidgetTester tester, int index) =>
      tester.widget<Text>(find.byKey(ValueKey('file-state-$index'))).data!;

  List<String> groups(WidgetTester tester) => [
    for (final id in ['active', 'pending', 'failed', 'done'])
      if (find.byKey(ValueKey('group-$id')).evaluate().isNotEmpty)
        tester
            .widgetList<Text>(
              find.descendant(
                of: find.byKey(ValueKey('group-$id')),
                matching: find.byType(Text),
              ),
            )
            .firstWhere((text) => text.key != const ValueKey('solo-note'))
            .data!,
  ];

  test('the heading, by how it stands', () {
    expect(arrivalHeading(receivingScene(), en), 'Receiving');
    expect(arrivalHeading(savedScene(), en), 'Files saved');
    expect(arrivalHeading(cutScene(), en), 'Receiving stopped');
    expect(
      arrivalHeading(cutScene(stopped: false), en),
      'Receiving interrupted',
    );
  });

  group('while files come in', () {
    testWidgets('who sends, how far it is, and each file in its group with '
        'its own percentage', (tester) async {
      await pump(tester);
      await show(tester, receivingScene(), progress: receivingProgress);
      expect(find.text('Receiving'), findsOneWidget);
      expect(find.text('5 files'), findsOneWidget);
      expect(find.text('From iPad'), findsOneWidget);
      // The numbers, in as many lines as their place asks for.
      expect(
        tester
            .widgetList<Text>(
              find.byWidgetPredicate((widget) {
                final key = widget.key;
                return widget is Text &&
                    key is ValueKey<String> &&
                    key.value.startsWith('hero-info-');
              }),
            )
            .map((line) => line.data!)
            .join(' ')
            .replaceAll('\u00A0', ' ')
            .replaceAll('\u2060', ''),
        '64.4 MB of 112.0 MB 9.0 MB/s',
      );
      expect(find.text('57%'), findsOneWidget);
      expect(find.text('1 of 5 saved'), findsOneWidget);
      expect(find.text('Less than a minute left'), findsOneWidget);
      expect(groups(tester), ['Receiving now · 3', 'Up next · 1', 'Saved · 1']);
      expect(
        [for (var i = 0; i < 5; i++) stateOf(tester, i)],
        ['Saved', '75%', '56%', '32%', 'Queued'],
      );
      expect(
        tester
            .widget<FractionallySizedBox>(
              find.byKey(const ValueKey('file-fill-1')),
            )
            .widthFactor,
        closeTo(0.75, 0.001),
      );
      // One sender: no tiles.
      expect(find.byType(RecipientTile), findsNothing);
      expect(
        tester.widget<TransferHero>(find.byType(TransferHero)).way,
        Way.incoming,
      );
    });

    testWidgets('between Save and the first file: no percentage, no speed, '
        'no time', (tester) async {
      await pump(tester);
      final files = incomingFiles();
      await show(
        tester,
        Arrival(from: 'iPad', count: 5, bytes: 112 * mb, files: files),
      );
      expect(find.text('From iPad'), findsOneWidget);
      expect(find.text('0 of 5 saved'), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
      expect(find.textContaining('MB/s'), findsNothing);
      expect(find.textContaining('left'), findsNothing);
      expect(groups(tester), ['Up next · 5']);
    });

    testWidgets('Stop receiving asks first, and names the sender; Keep '
        'receiving leaves it running', (tester) async {
      await pump(tester);
      await show(tester, receivingScene(), progress: receivingProgress);
      await tester.tap(find.byKey(const ValueKey('arrival-stop')));
      await tester.pumpAndSettle();
      expect(find.text('Stop receiving?'), findsOneWidget);
      expect(
        find.text(
          'This stops all remaining files from iPad. Files already saved '
          'stay here. Partial files are discarded.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Keep receiving'));
      await tester.pumpAndSettle();
      expect(app.calls, isEmpty);
      expect(find.text('Receiving'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('arrival-stop')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('stop-confirm')));
      await tester.pumpAndSettle();
      expect(app.calls, ['cancelReceiving']);
      expect(send.calls, isEmpty, reason: 'a send is none of its business');
    });

    testWidgets('Hide, Back and Escape put the page away and stop nothing', (
      tester,
    ) async {
      await pump(tester, desktop: true);
      await show(tester, receivingScene(), progress: receivingProgress);
      await tester.tap(find.byKey(const ValueKey('arrival-hide')));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(app.calls, ['closeArrival', 'closeArrival']);
      // Back took the page away; the controller of the tests still has
      // its arrival, and says so again.
      await tester.pumpAndSettle();
      await show(tester, receivingScene(), progress: receivingProgress);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(app.calls, ['closeArrival', 'closeArrival', 'closeArrival']);
    });

    testWidgets('where the system asks for less motion the bar and the '
        'fills jump', (tester) async {
      await pump(tester, lessMotion: true);
      await show(tester, receivingScene(), progress: receivingProgress);
      app.arriving = const Transfer(done: 84 * mb, total: 112 * mb);
      app.show(
        Arrival(
          id: 'arrival-1',
          from: 'iPad',
          count: 5,
          bytes: 112 * mb,
          files: incomingFiles(const [5, 22, 51, 6, 0]),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(
        tester
            .widget<FractionallySizedBox>(
              find.descendant(
                of: find.byKey(const ValueKey('hero-bar')),
                matching: find.byKey(const ValueKey('bar-fill')),
              ),
            )
            .widthFactor,
        closeTo(0.75, 0.001),
      );
      expect(
        tester
            .widget<FractionallySizedBox>(
              find.byKey(const ValueKey('file-fill-2')),
            )
            .widthFactor,
        closeTo(0.75, 0.001),
      );
    });
  });

  group('how it went', () {
    testWidgets('everything saved: it says so and where, and stays with '
        'Done', (tester) async {
      await pump(tester);
      await show(tester, receivingScene(), progress: receivingProgress);
      await show(
        tester,
        savedScene(folder: '/storage/emulated/0/Download/File Syncer'),
      );
      expect(find.text('Files saved'), findsOneWidget);
      expect(find.text('From iPad'), findsOneWidget);
      expect(find.text('5 of 5 saved'), findsOneWidget);
      expect(find.text('Saved in Download/File Syncer'), findsOneWidget);
      expect(groups(tester), ['Saved · 5']);
      expect(find.byType(FileLine), findsNWidgets(5));
      expect(find.text('Stop receiving'), findsNothing);
      await tester.pump(const Duration(seconds: 30));
      expect(find.byType(TransfersPage), findsOneWidget);
      expect(app.calls, isEmpty);
      await tester.tap(find.byKey(const ValueKey('arrival-done')));
      await tester.pump();
      expect(app.calls, ['closeArrival']);
    });

    testWidgets('on an Android phone Show in folder opens the folder of what '
        'was saved, and says so where the phone cannot', (tester) async {
      await pump(tester);
      Arrival saved(String? source) => Arrival(
        id: 'arrival-1',
        from: 'iPad',
        count: 1,
        bytes: 3000,
        over: true,
        canShowSaved: true,
        folder: '/storage/emulated/0/Download/File Syncer',
        files: [
          FileView(
            name: 'Lake.jpg',
            bytes: 3000,
            stage: FileStage.done,
            source: source,
          ),
        ],
      );
      const path = '/storage/emulated/0/Download/File Syncer/Lake.jpg';
      await show(tester, saved(path));
      final button = find.byKey(const ValueKey('arrival-show'));
      expect(
        find.descendant(of: button, matching: find.text('Show in folder')),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(button);
      await tester.pumpAndSettle();
      final (folder, names) = app.fakeShell.shown.single;
      expect('$folder/${names.single}', path);
      expect(find.byKey(const ValueKey('arrival-cannot-show')), findsNothing);
      app.fakeShell.reveals = false;
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('arrival-cannot-show')), findsOneWidget);
    });

    testWidgets('with no file to show there is no such button on a phone', (
      tester,
    ) async {
      await pump(tester);
      await show(
        tester,
        savedScene(folder: '/storage/emulated/0/Download/File Syncer'),
      );
      expect(find.byKey(const ValueKey('arrival-show')), findsNothing);
    });

    testWidgets('a file that is saved shows itself small and a tap opens '
        'it; one that is not here yet is only drawn, and a tap does '
        'nothing', (tester) async {
      await pump(tester);
      Arrival scene({required bool saved}) => Arrival(
        id: 'arrival-1',
        from: 'iPad',
        count: 2,
        bytes: 3000,
        files: [
          FileView(
            name: 'Beach.jpg',
            bytes: 1000,
            index: 0,
            stage: FileStage.done,
            through: 1000,
            source: '/storage/Download/File Syncer/Beach.jpg',
          ),
          FileView(
            name: 'Lake.jpg',
            bytes: 2000,
            index: 1,
            stage: saved ? FileStage.done : FileStage.going,
            through: saved ? 2000 : 500,
            source: saved ? '/storage/Download/File Syncer/Lake.jpg' : null,
          ),
        ],
        over: saved,
        ok: saved,
        saved: saved ? 2 : 1,
        canShowSaved: saved,
      );
      await show(tester, scene(saved: false));
      FileThumb thumb(int index) => tester.widget<FileThumb>(
        find.descendant(
          of: find.byKey(ValueKey('file-$index')),
          matching: find.byType(FileThumb),
        ),
      );
      expect(thumb(0).source, '/storage/Download/File Syncer/Beach.jpg');
      expect(thumb(1).source, isNull);
      await tester.tap(find.byKey(const ValueKey('file-1')));
      await tester.pump();
      expect(app.fakeShell.opened, isEmpty);
      await tester.tap(find.byKey(const ValueKey('file-0')));
      await tester.pump();
      expect(app.fakeShell.opened, ['/storage/Download/File Syncer/Beach.jpg']);
      // With the keyboard too: the row takes the focus, and Enter opens.
      Focus.of(tester.element(find.byKey(const ValueKey('file-0'))))
          .requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(app.fakeShell.opened, hasLength(2));
      app.fakeShell.opened.removeLast();

      await show(tester, scene(saved: true));
      expect(thumb(1).source, '/storage/Download/File Syncer/Lake.jpg');
      // What the system cannot open is shown where it was saved.
      app.fakeShell.opens = false;
      app.calls.clear();
      await tester.tap(find.byKey(const ValueKey('file-1')));
      await tester.pump();
      expect(app.fakeShell.opened.last, endsWith('Lake.jpg'));
      expect(app.calls, contains('showSaved'));
    });

    testWidgets('with Show photo thumbnails off the picture is the drawn '
        'one, and the file still opens', (tester) async {
      await pump(tester);
      app.current = app.current.copyWith(activityThumbnails: false);
      await show(
        tester,
        Arrival(
          id: 'arrival-1',
          from: 'iPad',
          count: 1,
          bytes: 1000,
          files: const [
            FileView(
              name: 'Beach.jpg',
              bytes: 1000,
              stage: FileStage.done,
              through: 1000,
              source: '/storage/Beach.jpg',
            ),
          ],
          over: true,
          ok: true,
          saved: 1,
        ),
      );
      final thumb = tester.widget<FileThumb>(
        find.descendant(
          of: find.byKey(const ValueKey('file-0')),
          matching: find.byType(FileThumb),
        ),
      );
      expect(thumb.source, isNull);
      await tester.tap(find.byKey(const ValueKey('file-0')));
      await tester.pump();
      expect(app.fakeShell.opened, ['/storage/Beach.jpg']);
    });

    testWidgets('files that came as a folder are said to be in that folder, '
        'also when it got another name', (tester) async {
      await pump(tester, desktop: true);
      await show(
        tester,
        savedScene(folder: '/Users/me/Documents/File Syncer/Trip (2)'),
      );
      expect(
        find.text('Saved in ~/Documents/File Syncer/Trip (2)'),
        findsOneWidget,
      );
    });

    testWidgets('a computer shows the files in Finder, or in Explorer', (
      tester,
    ) async {
      await pump(tester, desktop: true);
      await show(tester, savedScene());
      await tester.tap(find.text('Show in Finder'));
      await tester.pump();
      expect(app.calls, ['showSaved']);
    });

    testWidgets('an iPhone opens them in Files', (tester) async {
      app = FakeApp(apple: 'iPhone');
      send = FakeSend(app);
      await pump(tester);
      await show(tester, savedScene());
      expect(find.text('Saved in Files app › File Syncer'), findsOneWidget);
      await tester.tap(find.text('Open in Files'));
      await tester.pump();
      expect(app.calls, ['showSaved']);
    });

    for (final stopped in [true, false]) {
      testWidgets('${stopped ? 'stopped here' : 'cut off'}: what was saved '
          'stays listed, the rest is not saved', (tester) async {
        final handle = tester.ensureSemantics();
        await pump(tester);
        await show(tester, receivingScene(), progress: receivingProgress);
        await show(tester, cutScene(stopped: stopped));
        expect(
          find.text(stopped ? 'Receiving stopped' : 'Receiving interrupted'),
          findsOneWidget,
        );
        expect(find.text('1 of 5 saved'), findsOneWidget);
        expect(
          find.text('Completed files stay in your receiving folder.'),
          findsOneWidget,
        );
        // Cut off, it says how to get the rest; who stopped it knows.
        expect(
          find.text('To get the rest, send them again from the other device.'),
          stopped ? findsNothing : findsOneWidget,
        );
        expect(groups(tester), ['Not received · 4', 'Saved · 1']);
        expect(stateOf(tester, 0), 'Saved');
        expect(stateOf(tester, 2), 'Not saved');
        expect(stateOf(tester, 4), 'Not saved');
        expect(find.textContaining('%'), findsNothing);
        expect(find.text('Done'), findsOneWidget);
        // Its end was told.
        expect(
          tester
              .getSemantics(find.byKey(const ValueKey('transfer-announce')))
              .label,
          stopped ? 'Receiving stopped' : 'Receiving interrupted',
        );
        handle.dispose();
      });
    }

    testWidgets('cut off, from a sender that can be asked: Get the rest '
        'asks it, and the page says what comes of it', (tester) async {
      await pump(tester);
      await show(tester, cutScene(stopped: false, request: 'r7'));
      expect(
        find.text('To get the rest, send them again from the other device.'),
        findsNothing,
      );
      final button = find.byKey(const ValueKey('arrival-rest'));
      Future<void> ask(RestAnswer? answer) async {
        app.restAnswer = answer;
        await tester.tap(button);
        await rest(tester);
      }

      await ask(null);
      expect(find.textContaining('iPad doesn’t answer.'), findsOneWidget);
      await ask(RestAnswer.busy);
      expect(find.textContaining('iPad is still busy'), findsOneWidget);
      await ask(RestAnswer.gone);
      expect(find.textContaining('iPad can’t send the rest'), findsOneWidget);
      expect(button, findsNothing);
      expect(app.calls, List.filled(3, 'getRest ipad r7'));
      // Another arrival that broke off starts afresh.
      await show(tester, cutScene(stopped: false, request: 'r8', id: 'b'));
      expect(find.textContaining('iPad can’t send the rest'), findsNothing);
      await ask(RestAnswer.accepted);
      expect(find.text('iPad is sending the rest.'), findsOneWidget);
      expect(button, findsNothing);
    });

    testWidgets('on an Android phone Get the rest has the room of Show in '
        'folder until it was asked, and is as wide as Done', (tester) async {
      await pumpHost(tester, app, send, wordFont: true);
      await show(
        tester,
        Arrival(
          from: 'iPad',
          fromId: 'ipad',
          request: 'r7',
          count: 2,
          bytes: 6000,
          over: true,
          saved: 1,
          folder: '/storage/emulated/0/Download/File Syncer',
          files: const [
            FileView(
              name: 'Lake.jpg',
              bytes: 3000,
              stage: FileStage.done,
              source: '/storage/emulated/0/Download/File Syncer/Lake.jpg',
            ),
            FileView(name: 'Town.jpg', bytes: 3000, index: 1),
          ],
        ),
      );
      Finder key(String name) => find.byKey(ValueKey('arrival-$name'));
      double wide(String name) => tester.getSize(key(name)).width;
      expect(key('show'), findsNothing);
      expect(wide('rest'), moreOrLessEquals(wide('done'), epsilon: 1));
      app.restAnswer = RestAnswer.accepted;
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(key('rest'));
      await rest(tester);
      expect(key('rest'), findsNothing);
      expect(wide('show'), moreOrLessEquals(wide('done'), epsilon: 1));
      // One line.
      expect(tester.getSize(find.text('Show in folder')).height, lessThan(24));
    });

    testWidgets('no Get the rest where the user stopped it, or everything '
        'came', (tester) async {
      await pump(tester);
      await show(tester, cutScene(request: 'r7'));
      expect(find.byKey(const ValueKey('arrival-rest')), findsNothing);
      await show(tester, savedScene());
      expect(find.byKey(const ValueKey('arrival-rest')), findsNothing);
    });

    testWidgets('nothing saved: no word about the folder, and nothing to '
        'show there', (tester) async {
      await pump(tester, desktop: true);
      final files = incomingFiles();
      await show(
        tester,
        Arrival(
          from: 'iPad',
          count: 5,
          bytes: 112 * mb,
          files: files,
          over: true,
          stopped: true,
        ),
      );
      expect(find.text('0 of 5 saved'), findsOneWidget);
      expect(find.textContaining('folder'), findsNothing);
      expect(find.text('Show in Finder'), findsNothing);
      expect(groups(tester), ['Not received · 5']);
    });

    testWidgets('a file that is dropped while the rest comes in is told, '
        'once', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      await show(tester, receivingScene(), progress: receivingProgress);
      final files = incomingFiles(const [5, 16.5, 0, 4.8, 0], {2});
      await show(
        tester,
        Arrival(
          id: 'arrival-1',
          from: 'iPad',
          count: 5,
          bytes: 112 * mb,
          files: files,
        ),
        progress: receivingProgress,
      );
      expect(
        tester
            .getSemantics(find.byKey(const ValueKey('transfer-announce')))
            .label,
        'Not saved: Harbour.mov',
      );
      expect(groups(tester), [
        'Receiving now · 2',
        'Up next · 1',
        'Not received · 1',
        'Saved · 1',
      ]);
      handle.dispose();
    });
  });

  group('everything holds', () {
    const long = 'Jordan’s MacBook Pro with a long name too';
    final scenes = <String, (Arrival, Transfer?)>{
      'receiving': (receivingScene(), receivingProgress),
      'from a long name': (receivingScene(from: long), receivingProgress),
      'saved': (
        savedScene(folder: '/Users/me/Documents/File Syncer/Trip (2)'),
        null,
      ),
      'stopped': (cutScene(), null),
      'cut off': (cutScene(stopped: false), null),
      'cut off, can ask': (cutScene(stopped: false, request: 'r7'), null),
    };
    for (final (where, desktop, size) in [
      ('a phone', false, phoneSize),
      ('a small window', true, compactSize),
      ('a standard window', true, standardSize),
      ('a wide window', true, wideSize),
    ]) {
      for (final code in ['en', 'ru', 'sr']) {
        testWidgets('on $where in "$code", with the text twice as large: '
            'no word is cut, nothing runs over, and the buttons take a '
            'click', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          app.current = app.current.copyWith(language: code);
          await pumpHost(
            tester,
            app,
            send,
            desktop: desktop,
            size: size,
            wordFont: true,
          );
          for (final MapEntry(key: name, value: (arrival, progress))
              in scenes.entries) {
            await show(tester, arrival, progress: progress);
            final what = '$where $code $name';
            expect(tester.takeException(), isNull, reason: what);
            fit.wordsWhole(
              tester,
              what,
              names: [
                arrival.from,
                for (final file in arrival.files) file.name,
                '~/Documents/File Syncer/Trip (2)',
              ],
            );
            fit.whole(
              tester,
              find.byKey(const ValueKey('detail-title')),
              '$what: the heading',
            );
            for (final key
                in arrival.over
                    ? ['arrival-done', if (desktop) 'arrival-show']
                    : ['arrival-stop', 'arrival-hide']) {
              await fit.reachable(
                tester,
                find.byKey(ValueKey(key)),
                size,
                '$what: $key',
              );
            }
            await show(tester, null);
          }
        });
      }
    }

    testWidgets('on a dark screen too', (tester) async {
      await pumpHost(tester, app, send, brightness: Brightness.dark);
      for (final (arrival, progress) in scenes.values) {
        await show(tester, arrival, progress: progress);
        expect(tester.takeException(), isNull);
      }
    });
  });
}
