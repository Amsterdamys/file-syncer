import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/settings.dart' show SavedDevice;
import 'package:screensync/src/design.dart';
import 'package:screensync/src/duplicate_check.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/recent_page.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/tide_page.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/transfer_parts.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'review_samples.dart';

/// "Review before sending": what the check for duplicates found, before
/// anything is sent.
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
    double scale = 1,
  }) async {
    tester.view.physicalSize =
        screen ?? (phone ? const Size(396, 840) : const Size(810, 620));
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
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

  Future<void> show(WidgetTester tester, SendView view) async {
    send.show(view);
    await tester.pumpAndSettle();
  }

  Finder button(String label) => find.widgetWithText(TxButton, label);
  bool on(WidgetTester tester, String label) =>
      tester.widget<TxButton>(button(label)).onPressed != null;
  String tally(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const ValueKey('review-tally'))).data!;

  final mixed = checkedReview([macOf()]);

  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';

    testWidgets('on $where the example: the title, who it is for, the '
        'folder with its count and size, Edit files, three new files, five '
        'that are there, the checkbox, the sum and Send 3 new files', (
      tester,
    ) async {
      await pump(tester, phone: phone);
      await show(tester, mixed);
      expect(find.byType(SendPage), findsOneWidget);
      expect(find.byType(TidePage), findsOneWidget);
      expect(find.byType(BarButton), findsOneWidget);
      expect(find.text('Review before sending'), findsOneWidget);
      expect(find.text('To MacBook Pro'), findsOneWidget);
      expect(find.text('Trip · 8 files · 1.2 GB'), findsOneWidget);
      expect(button('Edit files'), findsOneWidget);
      expect(find.text('3 new files'), findsOneWidget);
      expect(find.text('12.0 MB'), findsOneWidget);
      expect(find.text('Trail.jpg, Town.jpg, Guide.pdf'), findsOneWidget);
      expect(find.text('5 files are already on MacBook Pro'), findsOneWidget);
      expect(
        find.text('The contents match exactly. We’ll skip them.'),
        findsOneWidget,
      );
      expect(find.text('Save all 5 as copies anyway'), findsOneWidget);
      expect(find.textContaining('→'), findsNothing);
      expect(tally(tester), '12.0 MB to send · 1.2 GB to skip');
      expect(button('Cancel'), findsOneWidget);
      expect(on(tester, 'Send 3 new files'), isTrue);
      await tester.tap(button('Send 3 new files'));
      expect(send.calls, ['confirmChecked']);
    });

    testWidgets('on $where Cancel, the button at the top and Back give the '
        'list up', (tester) async {
      await pump(tester, phone: phone);
      await show(tester, mixed);
      await tester.tap(button('Cancel'));
      await tester.tap(find.byType(BarButton));
      await tester.binding.handlePopRoute();
      // After Back the controller hears a frame later: the page is held
      // as it was while it goes.
      await tester.pump();
      expect(send.calls, ['closeShown', 'closeShown', 'closeShown']);
    });
  }

  testWidgets('Escape gives the list up on a computer', (tester) async {
    await pump(tester, phone: false);
    await show(tester, mixed);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(send.calls, ['closeShown']);
  });

  group('the example\'s four variants', () {
    testWidgets('the checkbox on: the originals stay, the example of a '
        'name, everything counts as sent, Send 3 files + 5 copies', (
      tester,
    ) async {
      await pump(tester);
      await show(tester, checkedReview([macOf(copies: true)]));
      expect(find.text('The originals will stay unchanged.'), findsOneWidget);
      expect(find.text('Coast.mov → Coast (2).mov'), findsOneWidget);
      expect(tally(tester), '1.2 GB to send · 5 as copies');
      expect(on(tester, 'Send 3 files + 5 copies'), isTrue);
    });

    testWidgets('all eight are there: Done, no Cancel, no sum, and Done '
        'confirms', (tester) async {
      await pump(tester);
      await show(
        tester,
        checkedReview([
          macOf(matches: {0, 1, 2, 3, 4, 5, 6, 7}),
        ]),
      );
      expect(
        find.text('All 8 files are already on MacBook Pro'),
        findsOneWidget,
      );
      expect(
        find.text('The contents match exactly. Nothing needs to be sent.'),
        findsOneWidget,
      );
      expect(find.textContaining('new file'), findsNothing);
      expect(find.text('Save all 8 as copies anyway'), findsOneWidget);
      expect(button('Cancel'), findsNothing);
      expect(tally(tester), '');
      await tester.tap(button('Done'));
      expect(send.calls, ['confirmChecked']);
    });

    testWidgets('all eight are there, the checkbox on: Send 8 copies', (
      tester,
    ) async {
      await pump(tester);
      await show(
        tester,
        checkedReview([
          macOf(copies: true, matches: {0, 1, 2, 3, 4, 5, 6, 7}),
        ]),
      );
      expect(tally(tester), '1.2 GB to send · 8 as copies');
      expect(on(tester, 'Send 8 copies'), isTrue);
      expect(button('Cancel'), findsOneWidget);
    });
  });

  group('how many are there', () {
    testWidgets('none: no card about files that are there, and no '
        'checkbox', (tester) async {
      await pump(tester);
      await show(
        tester,
        checkedReview([
          checkedDevice('mac1', 'MacBook Pro', files: tripFiles.sublist(5)),
        ], files: tripFiles.sublist(5)),
      );
      expect(find.text('3 new files'), findsOneWidget);
      expect(find.textContaining('already on'), findsNothing);
      expect(find.byType(PlanCheckbox), findsNothing);
      expect(tally(tester), '12.0 MB to send');
      expect(on(tester, 'Send 3 new files'), isTrue);
    });

    testWidgets('one file, and it is there: its name in the head, the '
        'singular, Save a copy anyway', (tester) async {
      await pump(tester);
      final one = tripFiles.sublist(0, 1);
      await show(
        tester,
        checkedReview(
          [
            checkedDevice('mac1', 'MacBook Pro', files: one, matches: {0}),
          ],
          files: one,
          source: PickSource.files,
        ),
      );
      expect(find.text('1 file is already on MacBook Pro'), findsOneWidget);
      expect(find.text('Save a copy anyway'), findsOneWidget);
      expect(button('Done'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('copies-mac1')));
      await tester.pumpAndSettle();
      expect(find.text('The original will stay unchanged.'), findsOneWidget);
      expect(on(tester, 'Send 1 copy'), isTrue);
    });

    testWidgets('one of eight: "We’ll skip it."; two: "Save both as '
        'copies anyway"', (tester) async {
      await pump(tester);
      await show(
        tester,
        checkedReview([
          macOf(matches: {0}),
        ]),
      );
      expect(find.text('1 file is already on MacBook Pro'), findsOneWidget);
      expect(
        find.text('The contents match exactly. We’ll skip it.'),
        findsOneWidget,
      );
      expect(on(tester, 'Send 7 new files'), isTrue);
      await show(
        tester,
        checkedReview([
          macOf(matches: {0, 1}),
        ]),
      );
      expect(find.text('2 files are already on MacBook Pro'), findsOneWidget);
      expect(find.text('Save both as copies anyway'), findsOneWidget);
    });

    for (final (lang, title, box, action, sum) in [
      (
        Lang.ru,
        '5 файлов уже есть на MacBook Pro',
        'Всё равно сохранить все 5 как копии',
        'Отправить 3 новых файла',
        '12,0 МБ отправим · 1,2 ГБ пропустим',
      ),
      (
        Lang.sr,
        '5 fajlova je već na MacBook Pro',
        'Ipak sačuvaj svih 5 kao kopije',
        'Pošalji 3 nova fajla',
        '12,0 MB šaljemo · 1,2 GB preskačemo',
      ),
    ]) {
      testWidgets('the example in ${lang.name}', (tester) async {
        app.current = app.current.copyWith(language: lang.name);
        await pump(tester);
        await show(tester, mixed);
        expect(find.text(title), findsOneWidget);
        expect(find.text(box), findsOneWidget);
        expect(button(action), findsOneWidget);
        expect(tally(tester), sum);
      });
    }
  });

  testWidgets('the checkbox: the whole row turns it, the words, the sum, '
      'the example and the button change at once, and a screen reader '
      'hears the device', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    await show(tester, mixed);
    expect(
      find.bySemanticsLabel('Save all 5 as copies anyway on MacBook Pro'),
      findsOneWidget,
    );
    await tester.tap(find.text('Save all 5 as copies anyway'));
    await tester.pumpAndSettle();
    expect(send.calls, ['setCopies mac1 true']);
    expect(find.text('Coast.mov → Coast (2).mov'), findsOneWidget);
    expect(tally(tester), '1.2 GB to send · 5 as copies');
    expect(button('Send 3 files + 5 copies'), findsOneWidget);
    // What changed is said once, with the button's new words.
    expect(
      find.bySemanticsLabel(
        '1.2 GB to send · 5 as copies. Send 3 files + 5 copies',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('copies-mac1')));
    await tester.pumpAndSettle();
    expect(send.calls.last, 'setCopies mac1 false');
    expect(button('Send 3 new files'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a list that was edited comes back with the checkbox off', (
    tester,
  ) async {
    await pump(tester);
    await show(tester, checkedReview([macOf(copies: true)]));
    expect(tester.widget<PlanCheckbox>(find.byType(PlanCheckbox)).on, isTrue);
    // What the controller shows after Edit selection: a fresh check.
    await show(tester, checkedReview([macOf()], files: tripFiles));
    expect(tester.widget<PlanCheckbox>(find.byType(PlanCheckbox)).on, isFalse);
  });

  group('several devices', () {
    final two = checkedReview([macOf(), padOf()]);

    testWidgets('each has its panel with its own sum, cards and checkbox; '
        'the button counts the devices', (tester) async {
      await pump(tester);
      await show(tester, two);
      expect(find.text('To 2 devices'), findsOneWidget);
      expect(find.text('Send 3 · Skip 5'), findsOneWidget);
      expect(find.text('Send 6 · Skip 2'), findsOneWidget);
      expect(find.text('3 new files'), findsOneWidget);
      expect(find.text('6 new files'), findsOneWidget);
      expect(find.text('877.0 MB'), findsOneWidget);
      expect(find.text('Ready to send'), findsNWidgets(2));
      expect(find.text('2 files are already on iPad'), findsOneWidget);
      expect(find.text('Save all 5 as copies anyway'), findsOneWidget);
      expect(find.text('Save both as copies anyway'), findsOneWidget);
      expect(tally(tester), '889.0 MB to send · 1.5 GB to skip');
      expect(on(tester, 'Send to 2 devices'), isTrue);
    });

    testWidgets('opposite choices: copies on the iPad only', (tester) async {
      await pump(tester);
      await show(tester, two);
      await tester.ensureVisible(find.byKey(const ValueKey('copies-pad1')));
      await tester.tap(find.byKey(const ValueKey('copies-pad1')));
      await tester.pumpAndSettle();
      expect(send.calls, ['setCopies pad1 true']);
      expect(find.text('Send 3 · Skip 5'), findsOneWidget);
      expect(find.text('Send 6 · 2 copies'), findsOneWidget);
      expect(find.text('Sunset.mov → Sunset (2).mov'), findsOneWidget);
      expect(tally(tester), '1.2 GB to send · 2 as copies · 1.2 GB to skip');
      expect(button('Send to 2 devices'), findsOneWidget);
    });

    for (final (mac, pad, label, quiet) in [
      (macOf(matches: {0, 1, 2, 3, 4, 5, 6, 7}), padOf(), 'Send to iPad', 1),
      (
        macOf(),
        padOf(matches: {0, 1, 2, 3, 4, 5, 6, 7}),
        'Send to MacBook Pro',
        1,
      ),
      (
        macOf(matches: {0, 1, 2, 3, 4, 5, 6, 7}),
        padOf(matches: {0, 1, 2, 3, 4, 5, 6, 7}),
        'Done',
        2,
      ),
      (
        macOf(matches: {0, 1, 2, 3, 4, 5, 6, 7}, copies: true),
        padOf(matches: {0, 1, 2, 3, 4, 5, 6, 7}),
        'Send to MacBook Pro',
        1,
      ),
      (
        macOf(matches: {0, 1, 2, 3, 4, 5, 6, 7}, copies: true),
        padOf(copies: true),
        'Send to 2 devices',
        0,
      ),
    ]) {
      testWidgets('the button says "$label" and $quiet device(s) say they '
          'have everything', (tester) async {
        await pump(tester);
        await show(tester, checkedReview([mac, pad]));
        expect(on(tester, label), isTrue);
        expect(find.text('Up to date'), findsNWidgets(quiet));
      });
    }

    testWidgets('side by side in a standard and in a wide window, one '
        'under the other on a phone and in a small window', (tester) async {
      for (final (phone, screen, beside) in [
        (false, const Size(1190, 735), true),
        (false, const Size(810, 620), true),
        (false, const Size(420, 540), false),
        (true, const Size(396, 840), false),
      ]) {
        await pump(tester, phone: phone, screen: screen);
        await show(tester, two);
        final a = tester.getRect(find.byKey(const ValueKey('panel-mac1')));
        final b = tester.getRect(find.byKey(const ValueKey('panel-pad1')));
        if (beside) {
          expect(b.left, greaterThan(a.right), reason: '$screen');
          expect(b.top, a.top, reason: '$screen');
        } else {
          expect(b.top, greaterThanOrEqualTo(a.bottom), reason: '$screen');
          expect(b.left, a.left, reason: '$screen');
        }
        expect(tester.takeException(), isNull, reason: '$screen');
        send.show(null);
        await tester.pumpAndSettle();
      }
    });
  });

  group('while it checks', () {
    testWidgets('each device says the file and how far, with a bar; Send '
        'is off and reads Checking…; Edit files and Cancel are there', (
      tester,
    ) async {
      await pump(tester);
      await show(
        tester,
        checkedReview([
          checkedDevice(
            'mac1',
            'MacBook Pro',
            state: DeviceCheckState.checking,
            checked: 3,
            current: 0,
          ),
        ]),
      );
      expect(find.text('Checking Coast.mov · 3 of 8'), findsOneWidget);
      expect(find.byType(TransferBar), findsOneWidget);
      expect(
        find.text(
          'Comparing file details and contents. No files have been sent.',
        ),
        findsOneWidget,
      );
      expect(on(tester, 'Checking…'), isFalse);
      expect(on(tester, 'Edit files'), isTrue);
      expect(on(tester, 'Cancel'), isTrue);
      expect(find.byType(PlanCheckbox), findsNothing);
    });

    testWidgets('before a file is named: "Checking files on …"; a hundred '
        'ticks say nothing new to a screen reader', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      DeviceCheckView at(int n) => checkedDevice(
        'mac1',
        'MacBook Pro',
        state: DeviceCheckState.checking,
        checked: n,
        current: n == 0 ? null : n,
      );
      await show(tester, checkedReview([at(0)]));
      expect(find.text('Checking files on MacBook Pro…'), findsOneWidget);
      final said = find.byKey(const ValueKey('review-said'));
      final before = tester.getSemantics(said).label;
      for (var n = 1; n < 8; n++) {
        await show(tester, checkedReview([at(n)]));
        expect(tester.getSemantics(said).label, before);
      }
      handle.dispose();
    });
  });

  group('a file that could not be checked', () {
    final unknown = checkedReview([
      checkedDevice(
        'mac1',
        'MacBook Pro',
        matches: {0, 1, 2, 3},
        unverified: {4},
      ),
    ]);

    for (final theme in Brightness.values) {
      testWidgets('is named on an amber card with Check again; Send is off '
          'and reads Check required; nothing was sent (${theme.name})', (
        tester,
      ) async {
        await pump(tester, theme: theme);
        await show(tester, unknown);
        final p = theme == Brightness.dark ? Palette.dark : Palette.light;
        expect(find.text('Couldn’t check Route.pdf'), findsOneWidget);
        expect(
          find.text(
            'Try again or remove it from your selection. Nothing has been '
            'sent.',
          ),
          findsOneWidget,
        );
        final card = tester.widget<Container>(
          find.byKey(const ValueKey('unverified-mac1')),
        );
        expect((card.decoration! as BoxDecoration).color, p.warningSoft);
        expect(on(tester, 'Check required'), isFalse);
        expect(tally(tester), 'Nothing sent yet');
        await tester.tap(button('Check required'), warnIfMissed: false);
        await tester.tap(button('Check again'));
        expect(send.calls, ['retryCheck mac1']);
      });
    }

    testWidgets('several: "Couldn’t check 3 files", and a tap lists them', (
      tester,
    ) async {
      await pump(tester);
      await show(
        tester,
        checkedReview([
          checkedDevice('mac1', 'MacBook Pro', unverified: {0, 4, 7}),
        ]),
      );
      expect(find.text('Couldn’t check 3 files'), findsOneWidget);
      expect(
        find.textContaining('remove them from your selection'),
        findsOneWidget,
      );
      await tester.tap(find.text('Couldn’t check 3 files'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('file-row-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('file-row-3')), findsNothing);
      expect(find.text('Guide.pdf'), findsOneWidget);
      await tester.tap(button('Back to review'));
      await tester.pumpAndSettle();
      expect(find.text('Review before sending'), findsOneWidget);
    });
  });

  group('a device that is not asked', () {
    testWidgets('one that is offline: a note, no checkbox, and Send stays '
        'possible', (tester) async {
      await pump(tester);
      await show(
        tester,
        checkedReview([
          checkedDevice('mac1', 'MacBook Pro', state: DeviceCheckState.offline),
        ]),
      );
      expect(
        find.text(
          'MacBook Pro is offline. We’ll check it when it connects and '
          'skip files it already has.',
        ),
        findsOneWidget,
      );
      expect(find.text('8 files'), findsOneWidget);
      expect(find.textContaining('new file'), findsNothing);
      expect(find.byType(PlanCheckbox), findsNothing);
      await tester.tap(button('Send'));
      expect(send.calls, ['confirmChecked']);
    });

    testWidgets('one from before the check: one note that also says the '
        'folders may be lost, never two', (tester) async {
      await pump(tester);
      await show(
        tester,
        checkedReview(
          [
            checkedDevice(
              'mac1',
              'MacBook Pro',
              state: DeviceCheckState.cannotCheck,
            ),
          ],
          mayLoseFolders: ['MacBook Pro'],
        ),
      );
      expect(
        find.text(
          'MacBook Pro can’t check for duplicates yet and may save these '
          'files without their folders. Update File Syncer there. Files it '
          'already has will be saved as numbered copies.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('to keep them'), findsNothing);
      expect(find.byType(PlanCheckbox), findsNothing);
      expect(on(tester, 'Send'), isTrue);
    });

    testWidgets('beside one that was asked: each panel says its own, and '
        'the button counts both', (tester) async {
      await pump(tester);
      await show(
        tester,
        checkedReview([
          macOf(),
          checkedDevice('pad1', 'iPad', state: DeviceCheckState.cannotCheck),
        ]),
      );
      expect(find.text('Send 3 · Skip 5'), findsOneWidget);
      expect(find.text('Send 8'), findsOneWidget);
      expect(
        find.textContaining('iPad can’t check for duplicates yet.'),
        findsOneWidget,
      );
      expect(on(tester, 'Send to 2 devices'), isTrue);
    });
  });

  testWidgets('files with another version there: a note says they are '
      'saved with a number', (tester) async {
    await pump(tester);
    await show(
      tester,
      checkedReview([
        checkedDevice(
          'mac1',
          'MacBook Pro',
          matches: {0, 1},
          different: {2, 3},
        ),
      ]),
    );
    expect(find.text('6 new files'), findsOneWidget);
    expect(
      find.text(
        '2 of them have the same name as files on MacBook Pro but '
        'different contents. They’ll be saved with a number, like '
        'Beach (2).jpg.',
      ),
      findsOneWidget,
    );
  });

  group('Send', () {
    testWidgets('a double tap sends once', (tester) async {
      await pump(tester);
      await show(tester, mixed);
      await tester.tap(button('Send 3 new files'));
      await tester.tap(button('Send 3 new files'), warnIfMissed: false);
      await tester.pump();
      await tester.tap(button('Send 3 new files'), warnIfMissed: false);
      expect(send.calls, ['confirmChecked']);
    });

    testWidgets('a file changed since the check: nothing is sent, a note '
        'says it was checked again, and Send can be pressed again', (
      tester,
    ) async {
      send.confirms = Confirmed.changed;
      await pump(tester);
      await show(tester, mixed);
      expect(find.byKey(const ValueKey('changed-note')), findsNothing);
      await tester.tap(button('Send 3 new files'));
      await show(tester, checkedReview([macOf()], changed: true));
      expect(
        find.text('A file changed. We checked again — review and send.'),
        findsOneWidget,
      );
      send.confirms = Confirmed.sent;
      await tester.tap(button('Send 3 new files'));
      expect(send.calls, ['confirmChecked', 'confirmChecked']);
    });
  });

  group('the lists behind the cards', () {
    testWidgets('new files: the rows with folder and size, the sorting, '
        'and Back to review; nothing can be taken out there', (tester) async {
      await pump(tester);
      await show(tester, mixed);
      await tester.tap(find.text('3 new files'));
      await tester.pumpAndSettle();
      expect(find.text('New files'), findsOneWidget);
      expect(find.text('3 files · 12.0 MB · Trip'), findsOneWidget);
      expect(find.byKey(const ValueKey('sort-row')), findsOneWidget);
      expect(find.byKey(const ValueKey('file-row-2')), findsOneWidget);
      expect(find.byKey(const ValueKey('file-row-3')), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('file-name-0'))).data,
        'Trail.jpg',
      );
      expect(find.text('Day 3'), findsNWidgets(2));
      expect(find.byKey(const ValueKey('leave-out-0')), findsNothing);
      // Size: the largest first. Nothing is sent in another order.
      await tester.tap(find.text('Size'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('file-name-0'))).data,
        'Town.jpg',
      );
      await tester.tap(button('Back to review'));
      await tester.pumpAndSettle();
      expect(find.text('Review before sending'), findsOneWidget);
      expect(send.calls, isEmpty);
    });

    for (final phone in [true, false]) {
      testWidgets('files that are there (${phone ? 'phone' : 'computer'}): '
          'each with a green "Already on"; read only; Back and Escape lead '
          'to the review, not out', (tester) async {
        await pump(tester, phone: phone);
        await show(tester, mixed);
        await tester.tap(find.text('5 files are already on MacBook Pro'));
        await tester.pumpAndSettle();
        expect(find.text('5 files · 1.2 GB · Trip'), findsOneWidget);
        expect(
          find.text(
            'You may have sent these files before. The contents match '
            'exactly.',
          ),
          findsOneWidget,
        );
        // The title and the five rows.
        expect(find.text('Already on MacBook Pro'), findsAtLeastNWidgets(4));
        expect(find.byKey(const ValueKey('file-good-0')), findsOneWidget);
        expect(find.byType(PlanCheckbox), findsNothing);
        expect(find.byKey(const ValueKey('sort-row')), findsNothing);
        expect(find.textContaining('Copy as'), findsNothing);
        if (phone) {
          await tester.binding.handlePopRoute();
        } else {
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        }
        await tester.pumpAndSettle();
        expect(send.calls, isEmpty);
        expect(find.text('Review before sending'), findsOneWidget);
      });
    }

    testWidgets('with the checkbox on, each row says the name its copy '
        'would get', (tester) async {
      await pump(tester);
      await show(tester, checkedReview([macOf(copies: true)]));
      await tester.tap(find.text('5 files are already on MacBook Pro'));
      await tester.pumpAndSettle();
      expect(find.text('Copy as Day 1/Coast (2).mov'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Copy as Route (2).pdf'),
        80,
        scrollable: find.descendant(
          of: find.byKey(const ValueKey('file-list')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.text('Copy as Route (2).pdf'), findsOneWidget);
    });

    testWidgets('a list of 2,000 files makes only the rows in sight', (
      tester,
    ) async {
      final many = [
        for (var i = 0; i < 2000; i++)
          FileView(name: 'Photo $i.jpg', bytes: mb, folder: 'Trip'),
      ];
      await pump(tester);
      await show(
        tester,
        checkedReview([
          checkedDevice('mac1', 'MacBook Pro', files: many),
        ], files: many),
      );
      expect(find.text('2000 new files'), findsOneWidget);
      expect(
        find.text('Photo 0.jpg, Photo 1.jpg, Photo 2.jpg +1997'),
        findsOneWidget,
      );
      await tester.tap(find.text('2000 new files'));
      await tester.pumpAndSettle();
      expect(find.byType(FileRow).evaluate().length, lessThan(40));
      await tester.tap(button('Back to review'));
      await tester.pumpAndSettle();
      await tester.tap(button('Edit files'));
      await tester.pumpAndSettle();
      expect(find.byType(FileRow).evaluate().length, lessThan(40));
      expect(tester.takeException(), isNull);
    });
  });

  group('Edit selection', () {
    Future<void> open(WidgetTester tester, SendView view) async {
      await pump(tester);
      await show(tester, view);
      await tester.tap(button('Edit files'));
      await tester.pumpAndSettle();
    }

    testWidgets('every file with a checkbox, what is there is marked, the '
        'count, the sorting and what will happen', (tester) async {
      await open(tester, mixed);
      expect(find.text('Edit selection'), findsOneWidget);
      expect(find.text('Trip · 8 files'), findsOneWidget);
      expect(find.text('8 selected · 1.2 GB'), findsOneWidget);
      expect(button('Clear selection'), findsOneWidget);
      expect(find.byKey(const ValueKey('sort-row')), findsOneWidget);
      expect(find.byType(PlanCheckbox), findsWidgets);
      expect(find.byKey(const ValueKey('file-good-0')), findsOneWidget);
      expect(find.text('Already on MacBook Pro'), findsWidgets);
      expect(
        find.text(
          'File Syncer will check the selected files on MacBook Pro before '
          'you send.',
        ),
        findsOneWidget,
      );
      expect(on(tester, 'Review 8 files'), isTrue);
    });

    testWidgets('Clear selection: nothing is selected, Review is off, and '
        'the link selects all again', (tester) async {
      await open(tester, mixed);
      await tester.tap(button('Clear selection'));
      await tester.pumpAndSettle();
      expect(find.text('0 selected · 0.0 MB'), findsOneWidget);
      expect(on(tester, 'Review 0 files'), isFalse);
      await tester.tap(button('Select all'));
      await tester.pumpAndSettle();
      expect(on(tester, 'Review 8 files'), isTrue);
      expect(send.calls, isEmpty);
    });

    testWidgets('Cancel gives the review back as it was', (tester) async {
      await open(tester, checkedReview([macOf(copies: true)]));
      await tester.tap(find.byKey(const ValueKey('pick-0')));
      await tester.pumpAndSettle();
      expect(find.text('7 selected · 362.0 MB'), findsOneWidget);
      await tester.tap(button('Cancel'));
      await tester.pumpAndSettle();
      expect(send.calls, isEmpty);
      expect(find.text('Review before sending'), findsOneWidget);
      expect(button('Send 3 files + 5 copies'), findsOneWidget);
    });

    testWidgets('Review keeps what is selected, by the files\' own places '
        'whatever the order, and goes back to the review', (tester) async {
      await open(tester, mixed);
      await tester.tap(find.text('Size'));
      await tester.pumpAndSettle();
      // The largest is first now: Coast.mov, the first that was picked.
      await tester.tap(find.byKey(const ValueKey('pick-0')));
      await tester.tap(find.byKey(const ValueKey('pick-1')));
      await tester.pumpAndSettle();
      await tester.tap(button('Review 6 files'));
      await tester.pumpAndSettle();
      expect(send.calls, ['keepOnly 2,3,4,5,6,7']);
      expect(find.text('Review before sending'), findsOneWidget);
    });

    testWidgets('with several devices a file says where it already is, and '
        'the check is promised on both', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, checkedReview([macOf(), padOf()]));
      expect(find.text('Already on MacBook Pro, iPad'), findsOneWidget);
      expect(find.text('Already on MacBook Pro'), findsWidgets);
      expect(find.textContaining('on both devices'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Include Trip/Day 1/Coast.mov'),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('while it still checks nothing is marked as there', (
      tester,
    ) async {
      await open(
        tester,
        checkedReview([
          checkedDevice(
            'mac1',
            'MacBook Pro',
            state: DeviceCheckState.checking,
          ),
        ]),
      );
      expect(find.textContaining('Already on'), findsNothing);
    });
  });

  group('what stays', () {
    const plain = SendView(
      draft: 'd',
      targets: ['MacBook Pro', 'iPad', 'Windows laptop'],
      phase: SendPhase.choosing,
      files: [
        FileView(name: 'Itinerary.pdf', bytes: 2400000),
        FileView(name: 'Coast.jpg', bytes: 5800000, index: 1),
      ],
    );

    testWidgets('a list that nothing checks: the files, and Send to all', (
      tester,
    ) async {
      await pump(tester);
      await show(tester, plain);
      expect(find.text('Review before sending'), findsOneWidget);
      expect(find.text('To 3 devices'), findsOneWidget);
      expect(find.text('2 files · 8.2 MB'), findsOneWidget);
      expect(find.text('Itinerary.pdf, Coast.jpg'), findsOneWidget);
      await tester.tap(button('Send to 3 devices'));
      expect(send.calls, ['confirmChecked']);
    });

    testWidgets('while another transfer runs, the review says it will '
        'wait', (tester) async {
      send.busySending = true;
      await pump(tester);
      await show(tester, mixed);
      expect(
        find.text('Starts when the transfer under way is over.'),
        findsOneWidget,
      );
    });

    testWidgets('a list with nothing in it says so and offers to choose '
        'again', (tester) async {
      await pump(tester);
      await show(
        tester,
        const SendView(
          draft: 'd',
          targets: ['MacBook Pro'],
          phase: SendPhase.choosing,
          files: [],
        ),
      );
      expect(find.text('Nothing selected'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('choose-more')));
      await tester.pumpAndSettle();
      expect(app.fakeShell.calls, contains('chooseFiles'));
    });

    testWidgets('with the same chooser: the app\'s own list of recent '
        'files, where they came from it', (tester) async {
      await pump(tester);
      await show(
        tester,
        const SendView(
          draft: 'd',
          targets: ['MacBook Pro'],
          phase: SendPhase.choosing,
          files: [],
          source: PickSource.recent,
        ),
      );
      await tester.tap(find.byKey(const ValueKey('choose-more')));
      await tester.pumpAndSettle();
      expect(find.byType(RecentPage), findsOneWidget);
    });

    testWidgets('the picture of the device stands by its name: a phone\'s '
        'for a phone', (tester) async {
      await pump(tester, phone: false);
      await show(tester, mixed);
      expect(find.byKey(const ValueKey('to-chip')), findsOneWidget);
    });
  });

  group('what another app shared', () {
    final shared = checkedReview([macOf()], source: PickSource.shared);

    for (final phone in [true, false]) {
      testWidgets('Change devices stands by who the files are for, on '
          '${phone ? 'a phone' : 'a computer'}, and opens the devices '
          'there', (tester) async {
        await pump(tester, phone: phone);
        await show(tester, shared);
        final change = find.byKey(const ValueKey('change-devices'));
        expect(change, findsOneWidget);
        expect(button('Change devices'), findsOneWidget);
        final chip = tester.getRect(find.byKey(const ValueKey('to-chip')));
        final edit = tester.getRect(find.byKey(const ValueKey('edit-files')));
        final box = tester.getRect(change);
        expect(box.bottom, lessThanOrEqualTo(edit.top));
        expect(box.left, greaterThanOrEqualTo(chip.left));
        // It opens the devices, inside the review.
        await tester.tap(change);
        await tester.pumpAndSettle();
        expect(send.calls, isNot(contains('closeShown')));
        expect(
          find.byKey(const ValueKey('review-devices-done')),
          findsOneWidget,
        );
      });
    }

    testWidgets('files chosen in the app have Change devices too', (
      tester,
    ) async {
      await pump(tester);
      await show(tester, mixed);
      expect(find.byKey(const ValueKey('change-devices')), findsOneWidget);
    });

    testWidgets('Change devices lists every device with a tick on those '
        'the list is for; Done hands over the ticked ones and is off with '
        'none; Cancel leaves the list as it was', (tester) async {
      const mac = SavedDevice(id: 'dev-a', name: 'MacBook Pro');
      const pixel = SavedDevice(id: 'dev-b', name: 'Pixel 8');
      await pump(tester);
      send
        ..rows = const [
          DeviceChoice(mac, found: true, chosen: true),
          DeviceChoice(pixel, found: false, chosen: false),
        ]
        ..targetsOfDraft = const [mac];
      await show(tester, shared);
      Finder line(String id) => find.byKey(ValueKey('review-device-$id'));
      await tester.tap(find.byKey(const ValueKey('change-devices')));
      await tester.pumpAndSettle();
      expect(line('dev-a'), findsOneWidget);
      expect(line('dev-b'), findsOneWidget);
      expect(find.text('Done · 1 selected'), findsOneWidget);

      // None: nothing to go to.
      await tester.tap(line('dev-a'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('review-devices-none')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('review-devices-done')));
      await tester.pumpAndSettle();
      expect(send.retargeted, isNull);

      // The other one, though it is away.
      await tester.tap(line('dev-b'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('review-devices-done')));
      await tester.pumpAndSettle();
      expect([for (final d in send.retargeted!) d.id], ['dev-b']);

      // Cancel: as it was.
      send.retargeted = null;
      await tester.tap(find.byKey(const ValueKey('change-devices')));
      await tester.pumpAndSettle();
      await tester.tap(line('dev-b'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(send.retargeted, isNull);
      expect(find.byKey(const ValueKey('change-devices')), findsOneWidget);
    });

    testWidgets('the three languages say it', (tester) async {
      expect(stringsOf(Lang.en).changeDevices, 'Change devices');
      expect(stringsOf(Lang.ru).changeDevices, 'Изменить устройства');
      expect(stringsOf(Lang.sr).changeDevices, 'Promeni uređaje');
    });
  });

  group('everything fits', () {
    const sizes = [
      (true, Size(396, 840)),
      (true, Size(320, 640)),
      (false, Size(420, 540)),
      (false, Size(810, 620)),
      (false, Size(1190, 735)),
    ];
    const long = 'Jordan’s MacBook Pro with a long name too';
    final states = <String, SendView>{
      'mixed': checkedReview([
        checkedDevice(
          'mac1',
          long,
          matches: {0, 1, 2},
          different: {3},
          copies: true,
        ),
      ]),
      'two': checkedReview([
        checkedDevice('mac1', long, matches: {0, 1, 2, 3, 4}),
        checkedDevice('pad1', 'iPad', matches: {1, 6}, copies: true),
      ]),
      'unknown and notes': checkedReview(
        [
          checkedDevice('mac1', long, unverified: {4}, matches: {0}),
          checkedDevice('pad1', 'iPad', state: DeviceCheckState.cannotCheck),
          checkedDevice('pix1', 'Pixel 8', state: DeviceCheckState.offline),
        ],
        mayLoseFolders: ['iPad', 'Pixel 8'],
        changed: true,
      ),
      'shared': checkedReview([
        checkedDevice('mac1', long, matches: {0, 1}),
      ], source: PickSource.shared),
      'shared, two': checkedReview([
        checkedDevice('mac1', long, matches: {0, 1}),
        checkedDevice('pad1', 'iPad'),
      ], source: PickSource.shared),
      'checking': checkedReview([
        checkedDevice(
          'mac1',
          long,
          state: DeviceCheckState.checking,
          checked: 3,
          current: 0,
        ),
      ]),
    };
    for (final lang in Lang.values) {
      for (final (phone, size) in sizes) {
        for (final scale in [1.0, 2.0]) {
          testWidgets('${lang.name}, ${size.width.round()} x '
              '${size.height.round()}, text x$scale', (tester) async {
            app.current = app.current.copyWith(language: lang.name);
            final s = stringsOf(lang);
            await pump(
              tester,
              phone: phone,
              screen: size,
              scale: scale,
              roboto: true,
            );
            for (final MapEntry(key: name, value: view) in states.entries) {
              final why = '$name ${lang.name} $size x$scale';
              await show(tester, view);
              expect(tester.takeException(), isNull, reason: why);
              fit.wordsWhole(tester, why, names: [long]);
              fit.whole(tester, find.text(s.reviewBefore), why);
              await fit.reachable(
                tester,
                find.widgetWithText(TxButton, s.editFiles),
                size,
                '$why: Edit files',
              );
              await fit.reachable(
                tester,
                find.widgetWithText(TxButton, s.cancel),
                size,
                '$why: Cancel',
              );
              if (view.source == PickSource.shared) {
                await fit.reachable(
                  tester,
                  find.widgetWithText(TxButton, s.changeDevices),
                  size,
                  '$why: Change devices',
                );
              }
              for (final box in find.byType(PlanCheckbox).evaluate()) {
                await fit.reachable(
                  tester,
                  find.byWidget(box.widget),
                  size,
                  '$why: a checkbox',
                );
              }
              // The lists behind it.
              await tester.ensureVisible(
                find.widgetWithText(TxButton, s.editFiles),
              );
              await tester.pumpAndSettle();
              await tester.tap(find.widgetWithText(TxButton, s.editFiles));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull, reason: '$why: edit');
              fit.wordsWhole(tester, '$why: edit', names: [long]);
              // Where the head is higher than the page, the rows are
              // under it.
              if (find.byKey(const ValueKey('pick-0')).evaluate().isEmpty) {
                await tester.drag(
                  find.byKey(const ValueKey('tide-scroll')),
                  const Offset(0, -500),
                );
                await tester.pumpAndSettle();
              }
              // A row can be higher than the list shows of it at
              // twice the text size: its top takes the tap.
              final row = find.byKey(const ValueKey('pick-0'));
              await tester.ensureVisible(row);
              await tester.pumpAndSettle();
              final seen = tester
                  .getRect(row)
                  .intersect(
                    tester.getRect(find.byKey(const ValueKey('file-list'))),
                  )
                  .intersect(
                    tester.getRect(find.byKey(const ValueKey('tide-scroll'))),
                  );
              expect(seen.height, greaterThan(24), reason: '$why: a row');
              await tester.tapAt(seen.center);
              await tester.pumpAndSettle();
              expect(
                tester
                    .widget<PlanCheckbox>(
                      find.descendant(
                        of: row,
                        matching: find.byType(PlanCheckbox),
                      ),
                    )
                    .on,
                isFalse,
                reason: '$why: a row of Edit selection takes the tap',
              );
              await tester.tap(find.widgetWithText(TxButton, s.cancel));
              await tester.pumpAndSettle();
              send.show(null);
              await tester.pumpAndSettle();
            }
          });
        }
      }
    }

    testWidgets('the foot keeps the sum and the buttons in sight while '
        'the cards scroll', (tester) async {
      await pump(tester, screen: const Size(320, 480));
      await show(tester, checkedReview([macOf(), padOf()]));
      final foot = tester.getRect(find.byKey(const ValueKey('tide-foot')));
      expect(foot.bottom, lessThanOrEqualTo(480));
      expect(
        tester.getRect(find.byKey(const ValueKey('review-tally'))).top,
        greaterThanOrEqualTo(foot.top),
      );
    });
  });

  testWidgets('on a phone the review can be swiped back from; a step inside '
      'it cannot, and Back there leads to the review', (tester) async {
    await pump(tester);
    await show(tester, mixed);
    ModalRoute<Object?> route() =>
        ModalRoute.of(tester.element(find.byType(SendPage)))!;
    expect(route().popGestureEnabled, isTrue);
    await tester.tap(find.text('5 files are already on MacBook Pro'));
    await tester.pumpAndSettle();
    expect(route().popGestureEnabled, isFalse);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(send.calls, isEmpty);
    expect(route().popGestureEnabled, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(send.calls, ['closeShown']);
    expect(find.byType(SendPage), findsNothing);
  });

  for (final phone in [true, false]) {
    testWidgets(
      'the buttons that sort a list on '
      '${phone ? 'a phone: 42 high in their frame, and a finger in the '
                'frame over or under one presses it, 48 in all' : 'a computer: 36 high, as drawn'}',
      (tester) async {
        await pump(tester, phone: phone);
        await show(tester, mixed);
        await tester.tap(find.text('3 new files'));
        await tester.pumpAndSettle();
        String said() => tester
            .widget<Semantics>(find.byKey(const ValueKey('sort-announce')))
            .properties
            .label!;
        final size = tester.getRect(find.byKey(const ValueKey('sort-size')));
        expect(size.height, phone ? 42 : 36);
        final before = said();
        await tester.tapAt(Offset(size.center.dx, size.bottom + 2.5));
        await tester.pumpAndSettle();
        expect(said() != before, phone);
      },
    );
  }

  for (final phone in [true, false]) {
    testWidgets(
      'the sign that opens a file in full size is drawn 44 '
      'square; on ${phone ? 'a phone a finger 2 beside it still presses it' : 'a computer it answers where it is drawn'}',
      (tester) async {
        var pressed = 0;
        await tester.pumpWidget(
          Device(
            phone: phone,
            child: MaterialApp(
              theme: appTheme(Brightness.light),
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 100,
                    height: 100,
                    child: Center(
                      child: ViewSign(
                        label: 'View',
                        onPressed: () => pressed++,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final box = tester.getRect(find.byType(IconButton));
        expect(box.size, const Size.square(44));
        await tester.tapAt(Offset(box.right + 1.5, box.center.dy));
        await tester.tapAt(Offset(box.left - 1.5, box.center.dy));
        await tester.tapAt(Offset(box.center.dx, box.top - 1.5));
        await tester.tapAt(Offset(box.center.dx, box.bottom + 1.5));
        expect(pressed, phone ? 4 : 0);
        await tester.tapAt(Offset(box.right + 4, box.center.dy));
        expect(pressed, phone ? 4 : 0);
      },
    );
  }
}
