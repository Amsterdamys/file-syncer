import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/home_panels.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/transfer_detail.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'review_samples.dart';
import 'transfer_samples.dart' hide mb;

/// The pages of a send that was checked for duplicates: what was skipped
/// is shown as skipped, what goes as a copy is marked, and the counts
/// are of what travels.
void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakeSend send;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
  });
  tearDown(() => send.dispose());

  /// The eight files of Trip as they stand for a device.
  List<FileView> files({
    Set<int> skipped = const {},
    Set<int> copies = const {},
    Set<int> done = const {},
    Set<int> going = const {},
    Set<int> failed = const {},
    Map<int, String> savedAs = const {},
  }) => [
    for (final (i, file) in tripFiles.indexed)
      FileView(
        name: file.name,
        bytes: file.bytes,
        folder: file.folder,
        index: i,
        copy: copies.contains(i),
        savedAs: savedAs[i],
        through: going.contains(i) ? file.bytes ~/ 2 : 0,
        stage: skipped.contains(i)
            ? FileStage.skipped
            : done.contains(i)
            ? FileStage.done
            : going.contains(i)
            ? FileStage.going
            : failed.contains(i)
            ? FileStage.failed
            : FileStage.waiting,
      ),
  ];

  const five = {0, 1, 2, 3, 4};
  const three = {5, 6, 7};
  const eight = {0, 1, 2, 3, 4, 5, 6, 7};

  DeviceView got(String name, List<FileView> files, {bool nothing = false}) =>
      DeviceView(
        id: name,
        name: name,
        stage: DeviceStage.sent,
        files: files,
        line: (s) => s.deviceSent,
        nothingToSend: nothing,
      );

  Future<void> show(
    WidgetTester tester,
    SendView view, {
    bool desktop = false,
    Size? size,
  }) async {
    await pumpHost(
      tester,
      app,
      send,
      desktop: desktop,
      size: size,
      wordFont: true,
    );
    send.show(view);
    await rest(tester);
  }

  String titleOf(WidgetTester tester, String id) => tester
      .widgetList<Text>(
        find.descendant(
          of: find.byKey(ValueKey('group-$id')),
          matching: find.byType(Text),
        ),
      )
      .first
      .data!;
  String stateOf(WidgetTester tester, int index) =>
      tester.widget<Text>(find.byKey(ValueKey('file-state-$index'))).data!;

  group('the numbers of a device', () {
    test('what is skipped is no part of what travels', () {
      final row = sendingTo('MacBook Pro', files(skipped: five, going: {5}));
      expect(row.bytes, 12 * mb);
      expect(row.plannedCount, 3);
      final hero = deviceHero(row, en, text: false);
      expect(hero.count, '0 of 3 sent');
    });

    test('how it ended, in the three languages', () {
      final skipped = got('MacBook Pro', files(skipped: five, done: three));
      final copied = got('MacBook Pro', files(copies: five, done: eight));
      final copiesOnly = got('iPad', files(copies: eight, done: eight));
      final plain = got('iPad', files(done: eight));
      String info(DeviceView row, Strings s) =>
          deviceHero(row, s, text: false).info!;
      expect(info(skipped, en), '3 sent · 5 skipped');
      expect(info(copied, en), '3 sent · 5 copies saved');
      expect(info(copiesOnly, en), '8 copies saved');
      expect(info(plain, en), '8 of 8 sent');
      final ru = stringsOf(Lang.ru);
      final sr = stringsOf(Lang.sr);
      expect(info(skipped, ru), 'Отправлено: 3 · Пропущено: 5');
      expect(info(copied, ru), 'Отправлено: 3 · 5 копий сохранено');
      expect(info(skipped, sr), 'Poslato: 3 · Preskočeno: 5');
      expect(info(copied, sr), 'Poslato: 3 · 5 kopija sačuvano');
      expect(
        [
          for (final n in [1, 2, 5, 21]) ru.copiesSaved(n),
        ],
        [
          '1 копия сохранена',
          '2 копии сохранены',
          '5 копий сохранено',
          '21 копия сохранена',
        ],
      );
      expect(
        [
          for (final n in [1, 2, 5, 21]) sr.copiesSaved(n),
        ],
        [
          '1 kopija sačuvana',
          '2 kopije sačuvane',
          '5 kopija sačuvano',
          '21 kopija sačuvana',
        ],
      );
      expect(en.copiesSaved(1), '1 copy saved');
    });

    test('a device that had everything: "Nothing to send", in green', () {
      final row = got('iPad', files(skipped: eight), nothing: true);
      final tile = deviceTile(row, en, text: false);
      expect(tile.state, 'Nothing to send');
      expect(tile.tone, TileTone.good);
      final hero = deviceHero(row, en, text: false);
      expect(hero.tone, HeroTone.good);
      expect(hero.info, 'All 8 files are already on iPad.');
      expect(
        deviceTile(row, stringsOf(Lang.ru), text: false).state,
        'Нечего отправлять',
      );
      expect(
        deviceTile(row, stringsOf(Lang.sr), text: false).state,
        'Nema šta da se šalje',
      );
    });

    test('the receiving folder changed: the tile and the panel say so', () {
      final row = DeviceView(
        id: 'm',
        name: 'MacBook Pro',
        stage: DeviceStage.failed,
        files: files(skipped: five),
        line: (s) => s.briefStale,
        result: const SendResult(
          end: SendEnd.stale,
          kind: OfferKind.files,
          target: 'MacBook Pro',
          total: 8,
          sent: 0,
          failed: 0,
          skipped: 5,
        ),
      );
      expect(deviceTile(row, en, text: false).state, '3 not sent');
      final hero = deviceHero(row, en, text: false);
      expect(hero.info, '0 of 3 sent · 3 not sent');
      expect(hero.notes, [
        'The receiving folder on MacBook Pro changed. Check the files again.',
      ]);
    });

    test('a device that is checked at the start of its send says so', () {
      final row = DeviceView(
        id: 'm',
        name: 'MacBook Pro',
        stage: DeviceStage.underWay,
        step: SendStage.looking,
        files: files(),
        checking: true,
      );
      expect(deviceTile(row, en, text: false).state, 'Checking…');
      expect(deviceHero(row, en, text: false).info, 'Checking for duplicates…');
    });
  });

  test('Home counts as unsent only what is on no device: not what was '
      'skipped', () {
    final row = DeviceView(
      id: 'm',
      name: 'MacBook Pro',
      stage: DeviceStage.failed,
      files: files(skipped: five, done: {5, 6}, failed: {7}),
      result: const SendResult(
        end: SendEnd.done,
        kind: OfferKind.files,
        target: 'MacBook Pro',
        total: 8,
        sent: 2,
        failed: 1,
        skipped: 5,
      ),
    );
    expect(unsentCount(sendOf([row], files: tripFiles)), 1);
  });

  group('while it goes', () {
    testWidgets('what is skipped is not "Up next": it has its own group, '
        'under the others, that names the device', (tester) async {
      await show(
        tester,
        sendOf([
          sendingTo('MacBook Pro', files(skipped: five, going: {5})),
        ], files: tripFiles),
      );
      expect(titleOf(tester, 'active'), 'Sending now · 1');
      expect(titleOf(tester, 'pending'), 'Up next · 2');
      expect(
        titleOf(tester, 'skipped'),
        'Skipped · 5 — already on MacBook Pro',
      );
      expect(find.byKey(const ValueKey('group-failed')), findsNothing);
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('group-skipped'))).dy,
        greaterThanOrEqualTo(
          tester.getTopLeft(find.byKey(const ValueKey('group-pending'))).dy,
        ),
      );
      expect(find.text('0 of 3 sent'), findsOneWidget);
    });

    testWidgets('a copy is marked, and once it is there it says the name '
        'it was saved under', (tester) async {
      await show(
        tester,
        sendOf([
          sendingTo(
            'MacBook Pro',
            files(
              copies: five,
              done: {0},
              going: {1},
              savedAs: {0: 'Trip/Day 1/Coast (2).mov'},
            ),
          ),
        ], files: tripFiles),
      );
      expect(find.text('850.0 MB · Saved as Coast (2).mov'), findsOneWidget);
      expect(find.text('330.0 MB · Copy'), findsOneWidget);
      expect(find.text('10.0 MB · Copy'), findsOneWidget);
      // A new file has no mark.
      expect(find.text('4.0 MB'), findsOneWidget);
    });
  });

  group('how it ended', () {
    for (final desktop in [false, true]) {
      testWidgets('three sent, five skipped '
          '(${desktop ? 'computer' : 'phone'}): the panel, the groups, and '
          'nothing to send again', (tester) async {
        await show(
          tester,
          sendOf([
            got('MacBook Pro', files(skipped: five, done: three)),
          ], files: tripFiles),
          desktop: desktop,
        );
        expect(find.text('Delivered'), findsOneWidget);
        expect(find.text('3 sent · 5 skipped'), findsOneWidget);
        expect(titleOf(tester, 'done'), 'Sent · 3');
        expect(
          titleOf(tester, 'skipped'),
          'Skipped · 5 — already on MacBook Pro',
        );
        expect(find.byKey(const ValueKey('group-failed')), findsNothing);
        expect(find.byKey(const ValueKey('send-resend-all')), findsNothing);
        expect(find.widgetWithText(TxButton, 'Done'), findsOneWidget);
      });
    }

    testWidgets('copies saved: their rows say the names they have there', (
      tester,
    ) async {
      await show(
        tester,
        sendOf([
          got(
            'MacBook Pro',
            files(
              copies: eight,
              done: eight,
              savedAs: {
                0: 'Trip/Day 1/Coast (2).mov',
                1: 'Trip/Day 2/Sunset (3).mov',
              },
            ),
          ),
        ], files: tripFiles),
      );
      expect(find.text('8 copies saved'), findsOneWidget);
      expect(find.text('850.0 MB · Saved as Coast (2).mov'), findsOneWidget);
      expect(find.text('330.0 MB · Saved as Sunset (3).mov'), findsOneWidget);
    });

    testWidgets('a new file that was saved under another name says it '
        'too; one saved under its own name does not', (tester) async {
      await show(
        tester,
        sendOf([
          got(
            'MacBook Pro',
            files(
              done: eight,
              savedAs: {
                2: 'Trip/Day 1/Beach (2).jpg',
                3: 'Trip/Day 2/Lake.jpg',
              },
            ),
          ),
        ], files: tripFiles),
      );
      expect(find.text('10.0 MB · Saved as Beach (2).jpg'), findsOneWidget);
      expect(find.text('8.0 MB'), findsOneWidget);
    });

    testWidgets('by device: one got three, the other had everything', (
      tester,
    ) async {
      await show(
        tester,
        sendOf([
          got('MacBook Pro', files(skipped: five, done: three)),
          got('iPad', files(skipped: eight), nothing: true),
        ], files: tripFiles),
      );
      expect(find.text('Nothing to send'), findsOneWidget);
      await tester.tap(find.text('Nothing to send'));
      await rest(tester);
      expect(find.text('All 8 files are already on iPad.'), findsOneWidget);
      expect(titleOf(tester, 'skipped'), 'Skipped · 8 — already on iPad');
      expect(find.byKey(const ValueKey('group-done')), findsNothing);
    });

    testWidgets('one failed beside what was skipped: only it can be sent '
        'again, and the counts are of what was to travel', (tester) async {
      final row = DeviceView(
        id: 'MacBook Pro',
        name: 'MacBook Pro',
        stage: DeviceStage.failed,
        files: files(skipped: five, done: {5, 6}, failed: {7}),
        line: (s) => s.briefLost,
        result: const SendResult(
          end: SendEnd.done,
          kind: OfferKind.files,
          target: 'MacBook Pro',
          total: 8,
          sent: 2,
          failed: 1,
          skipped: 5,
        ),
      );
      await show(tester, sendOf([row], files: tripFiles));
      expect(find.text('2 of 3 sent · 1 not sent'), findsOneWidget);
      expect(titleOf(tester, 'failed'), 'Not sent · 1');
      expect(titleOf(tester, 'skipped'), contains('Skipped · 5'));
      expect(stateOf(tester, 0), 'Skipped');
      expect(find.byKey(const ValueKey('file-action-7')), findsOneWidget);
      expect(find.byKey(const ValueKey('file-action-0')), findsNothing);
    });
  });

  group('everything fits', () {
    const long = 'Jordan’s MacBook Pro with a long name too';
    for (final code in ['en', 'ru', 'sr']) {
      for (final (desktop, size) in [
        (false, const Size(396, 840)),
        (false, const Size(320, 640)),
        (true, const Size(420, 540)),
        (true, const Size(810, 620)),
        (true, const Size(1190, 735)),
      ]) {
        testWidgets('$code, ${size.width.round()} x ${size.height.round()}', (
          tester,
        ) async {
          app.current = app.current.copyWith(language: code);
          for (final view in [
            sendOf([
              sendingTo(
                long,
                files(skipped: {0, 1}, copies: {2, 3}, going: {4}),
              ),
              got('iPad', files(skipped: eight), nothing: true),
            ], files: tripFiles),
            sendOf([
              got(
                long,
                files(
                  skipped: {0},
                  copies: {1},
                  done: {1, 2, 3, 4, 5, 6, 7},
                  savedAs: {1: 'Trip/Day 2/Sunset (2).mov'},
                ),
              ),
            ], files: tripFiles),
          ]) {
            await show(tester, view, desktop: desktop, size: size);
            expect(tester.takeException(), isNull, reason: '$code $size');
            fit.wordsWhole(tester, '$code $size', names: [long]);
            send.show(null);
            await tester.pumpAndSettle();
          }
        });
      }
    }
  });
}
