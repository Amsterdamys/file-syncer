import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/file_names.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/transfer_detail.dart';
import 'package:screensync/src/transfers_page.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'transfer_samples.dart';

// The review of the chosen files has its own tests: review_page_test.dart.
// What both directions do together is in transfers_page_test.dart.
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
    // In the font of a phone: how many of the files that move are shown
    // is a matter of what fits.
    wordFont: true,
  );

  /// Shows [view] and lets it come to rest.
  Future<void> show(WidgetTester tester, SendView? view) async {
    send.show(view);
    await rest(tester);
  }

  String stateOf(WidgetTester tester, int index) =>
      tester.widget<Text>(find.byKey(ValueKey('file-state-$index'))).data!;

  double fillOf(WidgetTester tester, int index) => tester
      .widget<FractionallySizedBox>(find.byKey(ValueKey('file-fill-$index')))
      .widthFactor!;

  /// The titles of the groups of files, from the top.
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

  const sampleFiles = [
    FileView(name: 'Itinerary.pdf', bytes: 2400000),
    FileView(name: 'Coast.jpg', bytes: 5800000, index: 1),
    FileView(name: 'Harbour walk.mp4', bytes: 42000000, index: 2),
  ];

  SendView review() => const SendView(
    targets: ['MacBook Pro', 'iPad', 'Windows laptop'],
    phase: SendPhase.choosing,
    files: sampleFiles,
  );

  test('files get their kind', () {
    expect(fileKind('Coast.JPG'), FileKind.image);
    expect(fileKind('scan.heic'), FileKind.image);
    expect(fileKind('Harbour walk.mp4'), FileKind.video);
    expect(fileKind('clip.MOV'), FileKind.video);
    expect(fileKind('notes'), FileKind.other);
    expect(fileKind('Itinerary.pdf'), FileKind.other);
  });

  group('the review', () {
    for (final desktop in [false, true]) {
      final where = desktop ? 'a computer' : 'a phone';
      testWidgets('on $where: Back is Cancel, and a tap beside the page does '
          'nothing', (tester) async {
        await pump(tester, desktop: desktop);
        await show(tester, review());
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(send.calls, isEmpty);
        expect(find.byType(SendPage), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(send.calls, ['closeShown']);
        expect(find.byType(SendPage), findsOneWidget);
      });
    }

    testWidgets('Escape is Cancel on a computer', (tester) async {
      await pump(tester, desktop: true);
      await show(tester, review());
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(send.calls, ['closeShown']);
    });

    testWidgets('while another send runs the review says it starts after it', (
      tester,
    ) async {
      await pump(tester);
      await show(tester, review());
      const line = 'Starts when the transfer under way is over.';
      expect(find.text(line), findsNothing);
      send.busySending = true;
      await show(tester, review());
      expect(find.text(line), findsOneWidget);
    });

    testWidgets('at Send the page that follows the send takes the review\'s '
        'place: home is never seen in between', (tester) async {
      await pump(tester);
      await show(tester, review());
      expect(find.byType(SendPage), findsOneWidget);
      send.show(parallel());
      // At once, before anything settles.
      await tester.pump();
      expect(find.byType(TransfersPage), findsOneWidget);
      expect(find.text('home'), findsNothing);
      await tester.pumpAndSettle();
      expect(find.byType(SendPage), findsNothing);
      expect(find.text('Sending'), findsOneWidget);
      expect(find.text('Hide'), findsOneWidget);
      expect(find.text('Stop sending'), findsOneWidget);
      expect(find.text('Cancel'), findsNothing);
      // And back to a list, when another one is chosen over it.
      await show(tester, review());
      expect(find.byType(SendPage), findsOneWidget);
    });

    testWidgets('the page-level focus is no Tab stop', (tester) async {
      await pump(tester);
      await show(tester, review());
      final focus = tester.widget<Focus>(
        find.descendant(
          of: find.byType(SendPage),
          matching: find.byWidgetPredicate((w) => w is Focus && w.autofocus),
        ),
      );
      expect(focus.skipTraversal, isTrue);
    });
  });

  group('the heading', () {
    String of(SendView view) => sendHeading(view, en);

    test('by what the send does', () {
      expect(of(parallel()), 'Sending');
      expect(of(textScene()), 'Sending');
      expect(of(approvalScene()), 'Waiting for approval');
      expect(of(waitingScene()), 'Waiting for device');
      expect(of(waitingScene(busy: true)), 'Waiting for a busy device');
      expect(of(sendOf([next('iPad')])), 'Waiting its turn');
      // A device that receives wins over one that waits.
      expect(of(deliveredScene()), 'Sending');
    });

    test('by how it ended', () {
      expect(of(doneScene()), 'Delivered');
      expect(of(severalScene()), 'Delivery incomplete');
      expect(of(timeoutScene()), 'Timed out');
      expect(of(stoppedScene()), 'Sending stopped');
      expect(of(textFailedScene()), 'Timed out');
      expect(
        of(
          sendOf([
            delivered('MacBook Pro'),
            ended('iPad', SendEnd.declined, trip()),
          ]),
        ),
        'Delivery incomplete',
      );
      // No answer in the hidden minute is no time-out of a device.
      expect(
        of(sendOf([ended('iPad', SendEnd.noAnswer, trip())])),
        'Delivery incomplete',
      );
    });
  });

  group('while files go out', () {
    testWidgets('the heading says what and to how many; each device has its '
        'tile, and the big panel is the device that moves', (tester) async {
      await pump(tester);
      await show(tester, parallel());
      expect(find.text('Sending'), findsOneWidget);
      expect(find.text('Trip · 5 files · 2 devices'), findsOneWidget);
      expect(find.text('Sending · 28%'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      expect(find.text('To MacBook Pro'), findsOneWidget);
      // On a phone the amount and the speed each have their line.
      expect(find.text(partsWhole('56.3 MB of 200.0 MB')), findsOneWidget);
      expect(find.text(partsWhole('14.0 MB/s')), findsOneWidget);
      expect(find.text('28%'), findsOneWidget);
      expect(find.text('0 of 5 sent'), findsOneWidget);
      expect(find.text('Less than a minute left'), findsOneWidget);
      final bar = tester.widget<TransferBar>(
        find.byKey(const ValueKey('hero-bar')),
      );
      expect(bar.fraction, closeTo(0.2814, 0.001));
    });

    testWidgets('the big panel is quiet, as Home\'s panels are: a soft '
        'ground, dark words, and the percentage and the bar in the accent', (
      tester,
    ) async {
      await pump(tester);
      await show(tester, parallel());
      const p = Palette.light;
      final hero = find.byKey(const ValueKey('hero'));
      expect(
        (tester.widget<Container>(hero).decoration! as BoxDecoration).color,
        p.tint,
      );
      final bar = tester.widget<TransferBar>(
        find.byKey(const ValueKey('hero-bar')),
      );
      expect(bar.color, p.accent);
      expect(bar.track.a, 1.0);
      expect(bar.track, isNot(p.accent));
      final context = tester.element(find.text('To MacBook Pro'));
      expect(DefaultTextStyle.of(context).style.color, p.ink);
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('hero-percent')))
            .style!
            .color,
        p.accent,
      );
      final arrow = tester.widget<SymbolIcon>(
        find.descendant(of: hero, matching: find.byType(SymbolIcon)).first,
      );
      expect(arrow.color, p.accent);
    });

    testWidgets('three files on their way at once each have their own fill '
        'and percentage; the rest is queued', (tester) async {
      await pump(tester);
      await show(tester, parallel());
      expect(groups(tester), ['Sending now · 3', 'Up next · 2']);
      expect(
        [for (var i = 0; i < 5; i++) stateOf(tester, i)],
        ['80%', '52%', '38%', 'Queued', 'Queued'],
      );
      expect(fillOf(tester, 0), closeTo(0.80, 0.001));
      expect(fillOf(tester, 1), closeTo(0.52, 0.001));
      expect(fillOf(tester, 2), closeTo(0.38, 0.001));
      expect(find.byKey(const ValueKey('file-fill-3')), findsNothing);
      expect(find.byKey(const ValueKey('solo-note')), findsNothing);
    });

    testWidgets('no speed and no time before they were measured', (
      tester,
    ) async {
      await pump(tester);
      await show(
        tester,
        sendOf([
          sendingTo(
            'MacBook Pro',
            trip(const [14.4, 32.76, 9.12, 0, 0]),
            measured: false,
          ),
        ]),
      );
      expect(find.text(partsWhole('56.3 MB of 200.0 MB')), findsOneWidget);
      expect(find.textContaining('MB/s'), findsNothing);
      expect(find.textContaining('left'), findsNothing);
      // One device: no tiles, and the heading counts it.
      expect(find.byType(RecipientTile), findsNothing);
      expect(find.text('Trip · 5 files · 1 device'), findsOneWidget);
    });

    testWidgets('a large file goes alone, and the page says so', (
      tester,
    ) async {
      await pump(tester);
      await show(tester, largeScene());
      expect(groups(tester), ['Sending now · 1', 'Up next · 3', 'Sent · 1']);
      expect(find.text('Large files transfer one at a time.'), findsOneWidget);
      expect(stateOf(tester, 1), '50%');
    });

    for (final (bytes, says) in [
      (SendRunner.kAloneOver, false),
      (SendRunner.kAloneOver + 1, true),
    ]) {
      testWidgets('a file of ${says ? 'one byte over' : 'exactly'} the size '
          'from which a file goes alone: the note '
          '${says ? 'stands' : 'does not stand'}', (tester) async {
        await pump(tester);
        final files = [
          FileView(
            name: 'Coast.mov',
            bytes: bytes,
            through: bytes ~/ 2,
            stage: FileStage.going,
          ),
          const FileView(name: 'Beach.jpg', bytes: 18 * mb, index: 1),
        ];
        await show(
          tester,
          sendOf([sendingTo('MacBook Pro', files)], files: files),
        );
        expect(
          find.byKey(const ValueKey('solo-note')),
          says ? findsOneWidget : findsNothing,
        );
      });
    }

    testWidgets('the files that wait are all in the list under the panel: '
        'nothing is folded away', (tester) async {
      await pump(tester);
      await show(tester, approvalScene());
      expect(groups(tester), ['Up next · 5']);
      expect(find.byType(FileLine), findsNWidgets(5));
      expect(find.byKey(const ValueKey('active-files')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('queue-list')),
          matching: find.byType(FileLine),
        ),
        findsNWidgets(5),
      );
    });

    testWidgets('in a small window of a computer the first of the files '
        'that move is shown, with how many more move, and the list under '
        'it has the others', (tester) async {
      await pump(tester, desktop: true, size: compactSize);
      await show(tester, parallel());
      expect(find.text('Sending now · 3'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('active-files')),
          matching: find.byType(FileLine),
        ),
        findsOneWidget,
      );
      expect(find.text('and 2 more'), findsOneWidget);
      expect(find.text('Up next · 2'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('queue-list')),
          matching: find.byType(FileLine),
        ),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('a wide window has the files beside the tiles and the '
        'panel', (tester) async {
      await pump(tester, desktop: true, size: wideSize);
      await show(tester, parallel());
      final hero = tester.getRect(find.byKey(const ValueKey('hero')));
      final first = tester.getRect(find.byKey(const ValueKey('file-0')));
      expect(first.left, greaterThan(hero.right));
      expect(find.byType(FileLine), findsNWidgets(5));
    });
  });

  group('looking at another device', () {
    testWidgets('choosing a tile shows that device\'s files and changes '
        'nothing of the send; Follow current transfer goes back', (
      tester,
    ) async {
      await pump(tester);
      await show(tester, parallel());
      expect(find.byKey(const ValueKey('follow-current')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('tile-iPad')));
      await tester.pumpAndSettle();
      expect(find.text('To iPad'), findsOneWidget);
      expect(find.text('Starts after the current device.'), findsOneWidget);
      expect(groups(tester), ['Up next · 5']);
      expect(find.text('28%'), findsNothing);
      // The heading and the tiles still say what the send does.
      expect(find.text('Sending'), findsOneWidget);
      expect(find.text('Sending · 28%'), findsOneWidget);
      expect(send.calls, isEmpty);

      await tester.tap(find.text('Follow current transfer'));
      await tester.pumpAndSettle();
      expect(find.text('To MacBook Pro'), findsOneWidget);
      expect(find.byKey(const ValueKey('follow-current')), findsNothing);
      expect(send.calls, isEmpty);
    });

    testWidgets('the page does not jump while the user looks: it stays with '
        'the chosen device when the send moves on', (tester) async {
      await pump(tester);
      await show(tester, parallel());
      await tester.tap(find.byKey(const ValueKey('tile-MacBook Pro')));
      await tester.pumpAndSettle();
      // The send moves on to the iPad.
      await show(tester, deliveredScene());
      expect(find.text('Delivered to MacBook Pro'), findsOneWidget);
      expect(find.text('Follow current transfer'), findsOneWidget);
      await tester.tap(find.text('Follow current transfer'));
      await tester.pumpAndSettle();
      expect(find.text('To iPad'), findsOneWidget);
    });

    testWidgets('without a choice the page follows the send by itself', (
      tester,
    ) async {
      await pump(tester);
      await show(tester, parallel());
      expect(find.text('To MacBook Pro'), findsOneWidget);
      await show(tester, deliveredScene());
      expect(find.text('To iPad'), findsOneWidget);
      expect(find.byKey(const ValueKey('follow-current')), findsNothing);
    });

    testWidgets('the tile that is looked at is marked as chosen, whatever '
        'its colour says', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      await show(tester, deliveredScene());
      RecipientTile tile(String name) =>
          tester.widget(find.byKey(ValueKey('tile-$name')));
      expect(tile('iPad').chosen, isTrue);
      expect(tile('MacBook Pro').chosen, isFalse);
      expect(tile('MacBook Pro').view.tone, TileTone.good);
      await tester.tap(find.byKey(const ValueKey('tile-MacBook Pro')));
      await tester.pumpAndSettle();
      expect(tile('MacBook Pro').chosen, isTrue);
      expect(tile('MacBook Pro').view.tone, TileTone.good);
      expect(tile('iPad').chosen, isFalse);
      expect(
        tester.getSemantics(find.byKey(const ValueKey('tile-MacBook Pro'))),
        matchesSemantics(
          label: 'MacBook Pro',
          value: 'Delivered',
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('many devices: the tiles scroll in a box of their own, and '
        'a long name is whole for the pointer', (tester) async {
      await pump(tester);
      const long = 'Office laptop with a very long device name';
      await show(
        tester,
        sendOf([
          sendingTo('MacBook Pro', trip(const [14.4, 32.76, 9.12, 0, 0])),
          for (final name in ['iPad', 'Windows laptop', 'Studio', 'Tablet'])
            next(name),
          next(long),
        ]),
      );
      expect(find.byKey(const ValueKey('tiles-scroll')), findsOneWidget);
      expect(find.byType(RecipientTile), findsNWidgets(6));
      expect(find.byTooltip(long), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('tile-$long')));
      await tester.tap(find.byKey(const ValueKey('tile-$long')));
      await tester.pumpAndSettle();
      expect(find.text('To $long'), findsOneWidget);
    });
  });

  group('Stop sending and Hide', () {
    testWidgets('Stop asks first; Keep sending leaves it running', (
      tester,
    ) async {
      await pump(tester);
      await show(tester, parallel());
      await tester.tap(find.byKey(const ValueKey('send-stop')));
      await tester.pumpAndSettle();
      expect(find.text('Stop sending?'), findsOneWidget);
      expect(
        find.text(
          'This stops the send for every remaining device. Files already '
          'delivered stay on those devices. Partial files are discarded.',
        ),
        findsOneWidget,
      );
      expect(send.calls, isEmpty);
      await tester.tap(find.text('Keep sending'));
      await tester.pumpAndSettle();
      expect(find.text('Stop sending?'), findsNothing);
      expect(send.calls, isEmpty);
      expect(find.text('Sending'), findsOneWidget);
    });

    testWidgets('Stop, confirmed, stops what the page shows', (tester) async {
      await pump(tester);
      await show(tester, parallel());
      await tester.tap(find.byKey(const ValueKey('send-stop')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('stop-confirm')));
      await tester.pumpAndSettle();
      expect(send.calls, ['stopShown']);
    });

    testWidgets('Back, Escape and a tap beside the question keep it '
        'running', (tester) async {
      await pump(tester, desktop: true);
      await show(tester, parallel());
      await tester.tap(find.byKey(const ValueKey('send-stop')));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Stop sending?'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('send-stop')));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.text('Stop sending?'), findsNothing);
      expect(send.calls, isEmpty);
    });

    testWidgets('Hide puts the page away and stops nothing; so do Back and '
        'Escape', (tester) async {
      await pump(tester, desktop: true);
      await show(tester, parallel());
      await tester.tap(find.byKey(const ValueKey('send-hide')));
      await tester.pump();
      expect(send.calls, ['closeShown']);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(send.calls, ['closeShown', 'closeShown']);
      // Back took the page away; the controller of the tests still has
      // its send, and says so again.
      await tester.pumpAndSettle();
      await show(tester, parallel());
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(send.calls, ['closeShown', 'closeShown', 'closeShown']);
    });

    testWidgets('buttons that have just appeared do not act yet: a second '
        'tap on Send must not stop the send', (tester) async {
      await pump(tester);
      send.show(parallel());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('send-stop')));
      await tester.pump();
      expect(find.text('Stop sending?'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('send-hide')));
      await tester.pump();
      expect(send.calls, isEmpty);
    });
  });

  group('a device that is waited for', () {
    testWidgets('one that does not answer: what to do, how long still as a '
        'clock, and the advice about Wi-Fi and VPN', (tester) async {
      await pump(tester);
      await show(tester, waitingScene());
      expect(find.text('Waiting for device'), findsOneWidget);
      expect(find.text('Offline'), findsOneWidget);
      expect(find.text('To Windows laptop'), findsOneWidget);
      expect(find.text('Open File Syncer on Windows laptop.'), findsOneWidget);
      expect(find.text('7:48 left to reconnect'), findsOneWidget);
      expect(
        find.text('Use the same Wi-Fi. A VPN can hide this device.'),
        findsOneWidget,
      );
      expect(groups(tester), ['Up next · 5']);
      expect(find.textContaining('%'), findsNothing);
      expect(find.byKey(const ValueKey('hero-bar')), findsNothing);
      // The device that has everything is green meanwhile.
      expect(
        tester
            .widget<RecipientTile>(
              find.byKey(const ValueKey('tile-MacBook Pro')),
            )
            .view
            .state,
        'Delivered',
      );
    });

    testWidgets('one that is busy: that it is, and how long still', (
      tester,
    ) async {
      await pump(tester);
      await show(tester, waitingScene(busy: true));
      expect(find.text('Waiting for a busy device'), findsOneWidget);
      expect(
        find.text('Windows laptop is busy with another transfer.'),
        findsOneWidget,
      );
      expect(find.text('Busy · 7:48 left'), findsOneWidget);
      expect(find.textContaining('VPN'), findsNothing);
      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('the clock is asked again every second', (tester) async {
      await pump(tester);
      var left = const Duration(minutes: 7, seconds: 48);
      send.show(sendOf([delivered('MacBook Pro'), awaited('Windows laptop')]));
      await tester.pumpAndSettle();
      expect(find.text('7:48 left to reconnect'), findsOneWidget);
      // The controller is asked anew, and says less.
      left -= const Duration(seconds: 1);
      send.view = sendOf([
        delivered('MacBook Pro'),
        awaited('Windows laptop', left: left),
      ]);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('7:47 left to reconnect'), findsOneWidget);
    });

    testWidgets('one whose user must accept: who, with no countdown and no '
        'percentage', (tester) async {
      await pump(tester);
      await show(tester, approvalScene());
      expect(find.text('Waiting for approval'), findsOneWidget);
      expect(find.text('Needs approval'), findsOneWidget);
      expect(
        find.text('MacBook Pro needs to accept the files.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('hero-clock')), findsNothing);
      expect(find.textContaining('%'), findsNothing);
      expect(find.textContaining('left'), findsNothing);
      expect(find.byKey(const ValueKey('hero-bar')), findsNothing);
    });

    testWidgets('one that is looked for has no percentage either', (
      tester,
    ) async {
      await pump(tester);
      await show(
        tester,
        sendOf([asked('MacBook Pro', step: SendStage.looking)]),
      );
      expect(find.text('Looking for it…'), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('one that did not come back in time is named, with its '
        'files under Not sent', (tester) async {
      await pump(tester);
      await show(tester, timeoutScene(vpn: true));
      expect(find.text('Timed out'), findsOneWidget);
      expect(find.text('5 not sent'), findsOneWidget);
      expect(find.text('To Windows laptop'), findsOneWidget);
      expect(find.text('Device did not return in time.'), findsOneWidget);
      expect(find.textContaining('VPN'), findsOneWidget);
      expect(groups(tester), ['Not sent · 5']);
      expect(find.byType(FileLine), findsNWidgets(5));
      expect(find.byKey(const ValueKey('file-action-0')), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
    });

    testWidgets('no answer within the minute: the device is named with '
        'that', (tester) async {
      await pump(tester);
      await show(tester, sendOf([ended('iPad', SendEnd.noAnswer, trip())]));
      expect(find.text('Delivery incomplete'), findsOneWidget);
      expect(find.text(en.noAnswer('iPad')), findsOneWidget);
      expect(find.text('0 of 5 sent · 5 not sent'), findsOneWidget);
    });
  });

  group('how it went', () {
    testWidgets('a device that has everything is green and says Delivered '
        'while the next goes on; the page is told', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      await show(tester, parallel());
      await show(tester, deliveredScene());
      final mac = tester.widget<RecipientTile>(
        find.byKey(const ValueKey('tile-MacBook Pro')),
      );
      expect(mac.view.state, 'Delivered');
      expect(mac.view.tone, TileTone.good);
      expect(find.text('Sending · 28%'), findsOneWidget);
      expect(find.text('Sending'), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(const ValueKey('transfer-announce'))),
        matchesSemantics(label: 'Delivered to MacBook Pro', isLiveRegion: true),
      );
      handle.dispose();
    });

    testWidgets('all delivered: the page says so and stays, with Done', (
      tester,
    ) async {
      await pump(tester);
      await show(tester, deliveredScene());
      await show(tester, doneScene());
      expect(find.text('Delivered'), findsNWidgets(3));
      expect(find.text('Delivered to iPad'), findsOneWidget);
      expect(find.text('5 of 5 sent'), findsOneWidget);
      expect(groups(tester), ['Sent · 5']);
      expect(find.byType(FileLine), findsNWidgets(5));
      expect(find.text('Stop sending'), findsNothing);
      // Long after the two seconds it once took to close by itself.
      await tester.pump(const Duration(seconds: 30));
      expect(find.byType(TransfersPage), findsOneWidget);
      expect(send.calls, isEmpty);
      await tester.tap(find.byKey(const ValueKey('send-done')));
      await tester.pump();
      expect(send.calls, ['closeShown']);
    });

    testWidgets('something missing: amber tiles with how many, the panel '
        'with both counts, and the files in two groups', (tester) async {
      await pump(tester);
      await show(tester, severalScene());
      expect(find.text('Delivery incomplete'), findsOneWidget);
      expect(find.text('1 not sent'), findsOneWidget);
      expect(find.text('2 not sent'), findsOneWidget);
      for (final name in ['MacBook Pro', 'iPad']) {
        expect(
          tester
              .widget<RecipientTile>(find.byKey(ValueKey('tile-$name')))
              .view
              .tone,
          TileTone.missed,
        );
      }
      expect(find.text('To MacBook Pro'), findsOneWidget);
      expect(find.text('4 of 5 sent · 1 not sent'), findsOneWidget);
      expect(find.text('Connection lost'), findsOneWidget);
      expect(groups(tester), ['Not sent · 1', 'Sent · 4']);
      expect(find.byKey(const ValueKey('file-action-4')), findsOneWidget);
      expect(stateOf(tester, 0), 'Sent');
      // The other device's own files.
      await tester.tap(find.byKey(const ValueKey('tile-iPad')));
      await tester.pumpAndSettle();
      expect(find.text('3 of 5 sent · 2 not sent'), findsOneWidget);
      expect(groups(tester), ['Not sent · 2', 'Sent · 3']);
      expect(find.byKey(const ValueKey('file-action-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('file-action-3')), findsOneWidget);
      // Nothing to follow once it is over.
      expect(find.byKey(const ValueKey('follow-current')), findsNothing);
      expect(find.text('Done'), findsOneWidget);
    });

    testWidgets('one failed file is no delivery of that device', (
      tester,
    ) async {
      await pump(tester);
      await show(
        tester,
        sendOf([
          DeviceView(
            id: 'iPad',
            name: 'iPad',
            stage: DeviceStage.failed,
            files: trip(const [18, 63, 0, 4, 91], {2}),
            result: const SendResult(
              end: SendEnd.done,
              kind: OfferKind.files,
              target: 'iPad',
              total: 5,
              sent: 4,
              failed: 1,
            ),
          ),
        ]),
      );
      expect(find.text('Delivery incomplete'), findsOneWidget);
      expect(find.text('Delivered to iPad'), findsNothing);
      expect(find.text('4 of 5 sent · 1 not sent'), findsOneWidget);
      expect(groups(tester), ['Not sent · 1', 'Sent · 4']);
    });

    testWidgets('a file that fails while the send goes on is told, once', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      await show(tester, parallel());
      String said() => tester
          .getSemantics(find.byKey(const ValueKey('transfer-announce')))
          .label;
      expect(said(), '');
      await show(
        tester,
        sendOf([
          sendingTo('MacBook Pro', trip(const [18, 40, 12, 0, 0], {3})),
          next('iPad'),
        ]),
      );
      expect(said(), 'MacBook Pro: Not sent: Route.pdf');
      expect(groups(tester), [
        'Sending now · 2',
        'Up next · 1',
        'Not sent · 1',
        'Sent · 1',
      ]);
      // A step of the bar says nothing new.
      await show(
        tester,
        sendOf([
          sendingTo('MacBook Pro', trip(const [18, 50, 20, 0, 0], {3})),
          next('iPad'),
        ]),
      );
      expect(said(), 'MacBook Pro: Not sent: Route.pdf');
      handle.dispose();
    });

    testWidgets('its end is told', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      await show(tester, parallel());
      await show(tester, stoppedScene());
      expect(
        tester
            .getSemantics(find.byKey(const ValueKey('transfer-announce')))
            .label,
        'Sending stopped',
      );
      handle.dispose();
    });

    testWidgets('stopped: the page says so, each device with what it did '
        'not get', (tester) async {
      await pump(tester);
      await show(tester, stoppedScene());
      expect(find.text('Sending stopped'), findsOneWidget);
      expect(find.text('5 not sent'), findsNWidgets(2));
      expect(find.text('0 of 5 sent · 5 not sent'), findsOneWidget);
      expect(groups(tester), ['Not sent · 5']);
      expect(find.text('Done'), findsOneWidget);
    });

    testWidgets('another send on the page starts afresh: the device that '
        'was looked at and how far its list was read are not kept', (
      tester,
    ) async {
      await pump(tester);
      await show(tester, sendOf([asked('MacBook Pro'), next('iPad', batch())]));
      await tester.tap(find.byKey(const ValueKey('tile-iPad')));
      await tester.pumpAndSettle();
      ScrollableState list() => tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(const ValueKey('queue-list')),
          matching: find.byType(Scrollable),
        ),
      );
      list().position.jumpTo(120);
      await tester.pumpAndSettle();
      send.show(
        sendOf([asked('MacBook Pro'), next('iPad', batch())], id: 'send-2'),
      );
      await rest(tester);
      expect(find.text('To MacBook Pro'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('tile-iPad')));
      await tester.pumpAndSettle();
      expect(list().position.pixels, 0);
    });
  });

  group('sending again', () {
    Finder action(int index) => find.byKey(ValueKey('file-action-$index'));
    const question = ValueKey('resend-question');

    /// The boxes of the question, each as "device: files".
    List<String> asked(WidgetTester tester) {
      final lines = <String>[];
      for (var i = 0; ; i++) {
        final box = find.byKey(ValueKey('resend-part-$i'));
        if (box.evaluate().isEmpty) return lines;
        lines.add(
          tester
              .widgetList<Text>(
                find.descendant(of: box, matching: find.byType(Text)),
              )
              .map((text) => text.data!)
              .join(': '),
        );
      }
    }

    testWidgets('once it is over with files missing: Resend beside each '
        'file that is not there, of the device that is looked at, and '
        'Resend all unsent beside Done', (tester) async {
      await pump(tester);
      await show(tester, severalScene());
      // MacBook Pro misses the fifth file.
      expect(action(4), findsOneWidget);
      expect(find.text('Resend'), findsOneWidget);
      for (final sent in [0, 1, 2, 3]) {
        expect(action(sent), findsNothing);
        expect(stateOf(tester, sent), 'Sent');
      }
      expect(find.byKey(const ValueKey('send-done')), findsOneWidget);
      expect(find.text('Resend all unsent'), findsOneWidget);
      // The iPad misses the second and the fourth.
      await tester.tap(find.byKey(const ValueKey('tile-iPad')));
      await tester.pumpAndSettle();
      expect(action(1), findsOneWidget);
      expect(action(3), findsOneWidget);
      expect(action(4), findsNothing);
      expect(
        find.bySemanticsLabel('Resend Sunset.mov to iPad'),
        findsOneWidget,
      );
    });

    testWidgets('a finger just over or under Resend, or at the edge of the '
        'link that follows the send, still presses it: 48 on a phone', (
      tester,
    ) async {
      await pump(tester);
      await show(tester, severalScene());
      final resend = tester.getRect(action(4));
      for (final y in [resend.center.dy - 23.5, resend.center.dy + 23.5]) {
        await tester.tapAt(Offset(resend.center.dx, y));
        await tester.pumpAndSettle();
        expect(find.byKey(question), findsOneWidget, reason: '$y');
        await tester.tap(find.byKey(const ValueKey('resend-cancel')));
        await tester.pumpAndSettle();
      }
      await show(tester, parallel());
      await tester.tap(find.byKey(const ValueKey('tile-iPad')));
      await tester.pumpAndSettle();
      final follow = find.byKey(const ValueKey('follow-current'));
      final at = tester.getRect(follow);
      await tester.tapAt(Offset(at.center.dx, at.center.dy + 23.5));
      await tester.pumpAndSettle();
      expect(follow, findsNothing);
    });

    testWidgets('Resend beside a file asks first, naming that file and '
        'that device; its Resend sends it', (tester) async {
      await pump(tester);
      await show(tester, severalScene());
      await tester.tap(find.byKey(const ValueKey('tile-iPad')));
      await tester.pumpAndSettle();
      await tester.tap(action(1));
      await tester.pumpAndSettle();
      expect(find.byKey(question), findsOneWidget);
      expect(find.text('Resend this file?'), findsOneWidget);
      expect(
        find.text(
          'Only these files will be sent. Delivered copies stay as they are.',
        ),
        findsOneWidget,
      );
      expect(asked(tester), ['iPad: Sunset.mov']);
      expect(send.calls, isEmpty);
      await tester.tap(find.byKey(const ValueKey('resend-confirm')));
      await tester.pumpAndSettle();
      expect(find.byKey(question), findsNothing);
      expect(send.calls, ['resend iPad 1']);
    });

    testWidgets('Resend all unsent asks first, listing exactly what each '
        'device misses; its Resend sends all of it', (tester) async {
      await pump(tester);
      await show(tester, severalScene());
      await tester.tap(find.byKey(const ValueKey('send-resend-all')));
      await tester.pumpAndSettle();
      expect(find.text('Resend all unsent files?'), findsOneWidget);
      expect(asked(tester), [
        'MacBook Pro: Day two.mov',
        'iPad: Sunset.mov, Route.pdf',
      ]);
      await tester.tap(find.byKey(const ValueKey('resend-confirm')));
      await tester.pumpAndSettle();
      expect(send.calls, ['resend all all']);
    });

    testWidgets('Cancel, Back, Escape and a tap beside the question change '
        'nothing', (tester) async {
      await pump(tester, desktop: true);
      await show(tester, severalScene());
      Future<void> ask() async {
        await tester.tap(find.byKey(const ValueKey('send-resend-all')));
        await tester.pumpAndSettle();
        expect(find.byKey(question), findsOneWidget);
      }

      await ask();
      await tester.tap(find.byKey(const ValueKey('resend-cancel')));
      await tester.pumpAndSettle();
      expect(find.byKey(question), findsNothing);
      await ask();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(question), findsNothing);
      await ask();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(question), findsNothing);
      await ask();
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.byKey(question), findsNothing);
      expect(send.calls, isEmpty);
      // The page is as it was.
      expect(find.text('Delivery incomplete'), findsOneWidget);
    });

    testWidgets('two files of one name are listed with their folders', (
      tester,
    ) async {
      await pump(tester);
      await show(
        tester,
        sendOf(
          [
            ended('iPad', SendEnd.connectionLost, const [
              FileView(name: 'a.jpg', bytes: 5, folder: 'Trip/Day 1'),
              FileView(name: 'a.jpg', bytes: 5, folder: 'Trip/Day 2', index: 1),
            ]),
          ],
          files: const [
            FileView(name: 'a.jpg', bytes: 5, folder: 'Trip/Day 1'),
            FileView(name: 'a.jpg', bytes: 5, folder: 'Trip/Day 2', index: 1),
          ],
        ),
      );
      await tester.tap(find.byKey(const ValueKey('send-resend-all')));
      await tester.pumpAndSettle();
      expect(asked(tester), ['iPad: Trip/Day 1/a.jpg, Trip/Day 2/a.jpg']);
    });

    testWidgets('a file that can no longer be read says "Needs attention", '
        'has no button, and the question names it', (tester) async {
      await pump(tester);
      await show(tester, lostScene());
      await tester.tap(find.byKey(const ValueKey('tile-iPad')));
      await tester.pumpAndSettle();
      expect(stateOf(tester, 1), 'Needs attention');
      expect(action(1), findsNothing);
      expect(action(3), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('send-resend-all')));
      await tester.pumpAndSettle();
      expect(asked(tester), ['MacBook Pro: Day two.mov', 'iPad: Route.pdf']);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('resend-lost'))).data,
        'Can’t be read on this device any more: Trip/Sunset.mov. Choose '
        'again to send.',
      );
    });

    testWidgets('a copy made for sending that is gone is said as that, '
        'apart from a file that cannot be read', (tester) async {
      await pump(tester);
      await show(tester, severalScene());
      send.plan = const ResendPlan(
        lost: [
          FileView(name: 'Film.mkv', bytes: 5, lost: true),
          FileView(name: 'Day two.mov', bytes: 5, index: 1, lost: true),
        ],
        copies: {0},
      );
      await tester.tap(find.byKey(const ValueKey('send-resend-all')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('resend-lost'))).data,
        'Can’t be read on this device any more: Day two.mov. Choose '
        'again to send.\n'
        'The copy made for sending is no longer on this device: Film.mkv. '
        'Choose again to send.',
      );
    });

    testWidgets('with nothing left that can be read the question has '
        'nothing to send', (tester) async {
      await pump(tester);
      await show(tester, severalScene());
      send.plan = const ResendPlan(
        lost: [FileView(name: 'Day two.mov', bytes: 5, lost: true)],
      );
      await tester.tap(find.byKey(const ValueKey('send-resend-all')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('resend-confirm')), findsNothing);
      expect(find.byKey(const ValueKey('resend-lost')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('resend-cancel')));
      await tester.pumpAndSettle();
      expect(send.calls, isEmpty);
    });

    testWidgets('while it goes again: "Resending", the tile with its '
        'percent, the files that go, and Stop and Hide; no Resend', (
      tester,
    ) async {
      await pump(tester);
      await show(tester, resendingScene());
      expect(find.text('Resending'), findsOneWidget);
      expect(find.text('Resending · 0%'), findsOneWidget);
      expect(find.text('Delivered'), findsOneWidget);
      expect(find.text('3 of 5 sent'), findsOneWidget);
      expect(groups(tester), ['Sending now · 1', 'Up next · 1', 'Sent · 3']);
      expect(find.textContaining('Resend '), findsNothing);
      expect(find.byKey(const ValueKey('send-resend-all')), findsNothing);
      expect(find.byKey(const ValueKey('send-stop')), findsOneWidget);
      expect(find.byKey(const ValueKey('send-hide')), findsOneWidget);
    });

    testWidgets('all delivered, a text, and a send that still runs have no '
        'Resend', (tester) async {
      await pump(tester);
      for (final scene in [doneScene, textFailedScene, deliveredScene]) {
        await show(tester, scene());
        expect(find.textContaining('Resend'), findsNothing);
        await show(tester, null);
      }
    });

    for (final (where, desktop, size) in [
      ('a phone', false, phoneSize),
      ('a small window', true, compactSize),
      ('a standard window', true, standardSize),
      ('a wide window', true, wideSize),
    ]) {
      for (final code in ['en', 'ru', 'sr']) {
        testWidgets('on $where in "$code", with the text twice as large: '
            'the buttons beside the files and the question hold', (
          tester,
        ) async {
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
          final view = lostScene();
          await show(tester, view);
          final what = '$where $code';
          final names = [
            ...view.targets,
            for (final device in view.devices)
              for (final file in device.files) ...[file.name, file.path],
          ];
          await tester.tap(find.byKey(const ValueKey('tile-iPad')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: what);
          fit.wordsWhole(tester, what, names: names);
          // The row of the file is in the list, which may have to be
          // read further to reach it.
          final list = tester.state<ScrollableState>(
            find.descendant(
              of: find.byKey(const ValueKey('queue-list'), skipOffstage: false),
              matching: find.byType(Scrollable, skipOffstage: false),
              skipOffstage: false,
            ),
          );
          for (
            var i = 0;
            i < 40 &&
                find
                    .byKey(const ValueKey('file-action-3'), skipOffstage: false)
                    .evaluate()
                    .isEmpty;
            i++
          ) {
            list.position.jumpTo(list.position.pixels + 60);
            await tester.pump();
          }
          await tester.ensureVisible(
            find.byKey(const ValueKey('file-action-3'), skipOffstage: false),
          );
          await tester.pumpAndSettle();
          for (final key in ['send-done', 'send-resend-all', 'file-action-3']) {
            await fit.reachable(
              tester,
              find.byKey(ValueKey(key)),
              size,
              '$what: $key',
            );
          }
          await tester.tap(find.byKey(const ValueKey('send-resend-all')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$what: question');
          fit.wordsWhole(tester, '$what: question', names: names);
          for (final key in ['resend-confirm', 'resend-cancel']) {
            await fit.reachable(
              tester,
              find.byKey(ValueKey(key)),
              size,
              '$what: $key',
            );
          }
        });
      }
    }
  });

  group('a text', () {
    testWidgets('has the same page in its simple form: who, what was '
        'written, and no percentage', (tester) async {
      await pump(tester);
      await show(tester, textScene());
      expect(find.text('Sending'), findsNWidgets(2));
      expect(find.byKey(const ValueKey('detail-sub')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('detail-sub'))).data,
        'Text',
      );
      expect(find.text('To MacBook Pro'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      expect(find.text(sampleText), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
      expect(find.byType(FileLine), findsNothing);
      expect(find.text('Stop sending'), findsOneWidget);
      expect(find.text('Hide'), findsOneWidget);
    });

    testWidgets('its Stop asks too, without a word about files', (
      tester,
    ) async {
      await pump(tester);
      await show(tester, textScene());
      await tester.tap(find.byKey(const ValueKey('send-stop')));
      await tester.pumpAndSettle();
      expect(find.text('Stop sending?'), findsOneWidget);
      expect(find.textContaining('Partial files'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('stop-confirm')));
      await tester.pumpAndSettle();
      expect(send.calls, ['stopShown']);
    });

    testWidgets('one that did not get everywhere says who has it and who '
        'does not, and that the text is kept', (tester) async {
      await pump(tester);
      await show(tester, textFailedScene());
      expect(find.text('Timed out'), findsOneWidget);
      expect(find.text('Not found'), findsOneWidget);
      expect(find.text('Delivered'), findsOneWidget);
      expect(find.text('To iPad'), findsOneWidget);
      expect(find.text('Device did not return in time.'), findsOneWidget);
      expect(find.text(sampleText), findsOneWidget);
      expect(
        find.text('The text is kept. Open Text to send it again.'),
        findsOneWidget,
      );
      expect(find.text('Done'), findsOneWidget);
    });

    testWidgets('one that waits for its device has its page', (tester) async {
      await pump(tester);
      await show(
        tester,
        sendOf(
          [
            const DeviceView(
              id: 'iPad',
              name: 'iPad',
              stage: DeviceStage.waiting,
              away: true,
              left: Duration(minutes: 9, seconds: 5),
            ),
          ],
          kind: OfferKind.text,
          text: sampleText,
        ),
      );
      expect(find.text('Waiting for device'), findsOneWidget);
      expect(find.text('Open File Syncer on iPad.'), findsOneWidget);
      expect(find.text('9:05 left to reconnect'), findsOneWidget);
      expect(find.text(sampleText), findsOneWidget);
    });
  });

  group('motion', () {
    testWidgets('a bar and a fill glide to their new place', (tester) async {
      await pump(tester);
      await show(tester, parallel());
      send.show(
        sendOf([
          sendingTo('MacBook Pro', trip(const [18, 63, 24, 0, 0])),
          next('iPad'),
        ]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final part = tester
          .widget<FractionallySizedBox>(
            find.descendant(
              of: find.byKey(const ValueKey('hero-bar')),
              matching: find.byKey(const ValueKey('bar-fill')),
            ),
          )
          .widthFactor!;
      expect(part, greaterThan(0.2814));
      expect(part, lessThan(0.525));
      await tester.pumpAndSettle();
    });

    testWidgets('where the system asks for less motion they jump there', (
      tester,
    ) async {
      await pump(tester, lessMotion: true);
      await show(tester, parallel());
      send.show(
        sendOf([
          sendingTo('MacBook Pro', trip(const [9, 63, 24, 0, 0])),
          next('iPad'),
        ]),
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
        closeTo(0.48, 0.001),
      );
      expect(fillOf(tester, 0), closeTo(0.5, 0.001));
    });
  });

  group('the keyboard', () {
    testWidgets('Tab reaches the tiles, the links and the buttons, each '
        'with a visible frame; Enter chooses', (tester) async {
      await pump(tester, desktop: true);
      await show(tester, approvalScene());
      final reached = <String>{};
      for (var i = 0; i < 12; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final focus = FocusManager.instance.primaryFocus?.context;
        if (focus == null) continue;
        for (final key in [
          'tile-MacBook Pro',
          'tile-iPad',
          'send-stop',
          'send-hide',
        ]) {
          final at = find.byKey(ValueKey(key));
          if (find
              .descendant(of: at, matching: find.byWidget(focus.widget))
              .evaluate()
              .isNotEmpty) {
            reached.add(key);
            if (key == 'tile-iPad') {
              await tester.sendKeyEvent(LogicalKeyboardKey.enter);
              await tester.pumpAndSettle();
            }
          }
        }
      }
      expect(reached, {
        'tile-MacBook Pro',
        'tile-iPad',
        'send-stop',
        'send-hide',
      });
      expect(find.text('To iPad'), findsOneWidget);
    });
  });

  group('everything holds', () {
    final scenes = <String, SendView Function()>{
      'parallel': parallel,
      'large': largeScene,
      'waiting': waitingScene,
      'busy': () => waitingScene(busy: true),
      'approval': approvalScene,
      'delivered': deliveredScene,
      'done': doneScene,
      'several': severalScene,
      'resending': resendingScene,
      'lost': lostScene,
      'timeout': () => timeoutScene(vpn: true),
      'stopped': stoppedScene,
      'text': textScene,
      'text failed': textFailedScene,
      'long names': () => sendOf([
        sendingTo(
          'Office laptop with a very long device name',
          trip(const [14.4, 32.76, 9.12, 0, 0]),
        ),
        next('Jordan’s MacBook Pro with a long name too'),
        awaited('Windows laptop of the second floor office'),
      ]),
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
          for (final MapEntry(key: name, value: scene) in scenes.entries) {
            final view = scene();
            await show(tester, view);
            final what = '$where $code $name';
            expect(tester.takeException(), isNull, reason: what);
            // A file's and a device's name may break anywhere.
            fit.wordsWhole(
              tester,
              what,
              names: [
                ...view.targets,
                for (final device in view.devices)
                  for (final file in device.files) file.name,
              ],
            );
            fit.whole(
              tester,
              find.byKey(const ValueKey('detail-title')),
              '$what: the heading',
            );
            for (final key
                in view.phase == SendPhase.over
                    ? ['send-done', if (view.canResend) 'send-resend-all']
                    : ['send-stop', 'send-hide']) {
              await fit.reachable(
                tester,
                find.byKey(ValueKey(key)),
                size,
                '$what: $key',
              );
            }
            for (final device in view.devices) {
              if (view.devices.length < 2) break;
              await fit.reachable(
                tester,
                find.byKey(ValueKey('tile-${device.id}')),
                size,
                '$what: the tile of ${device.name}',
              );
            }
            await show(tester, null);
          }
        });
      }
    }

    testWidgets('on a dark screen too', (tester) async {
      await pumpHost(tester, app, send, brightness: Brightness.dark);
      for (final scene in scenes.values) {
        await show(tester, scene());
        expect(tester.takeException(), isNull);
      }
    });
  });
}
