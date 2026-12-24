import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/circle_screens.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/joiner.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/prefs_parts.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/settings_parts.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/tide_page.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync/src/widgets.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'fit.dart' as fit;

/// The sizes the design is drawn at: a phone, and a computer's window
/// compact, standard and wide.
const phoneSize = Size(396, 840);
const deskSizes = [Size(420, 540), Size(810, 620), Size(1190, 735)];

void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  final en = stringsOf(Lang.en);

  setUp(() {
    app = FakeApp()..current = FakeApp().current.copyWith(language: 'en');
  });

  /// A screen with one button, **open**, that does [onOpen].
  Future<void> pump(
    WidgetTester tester,
    void Function(BuildContext context) onOpen, {
    bool phone = true,
    Size? size,
    bool wordFont = false,
  }) async {
    tester.view.physicalSize = size ?? (phone ? phoneSize : deskSizes[1]);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final theme = appTheme(Brightness.light, desktop: !phone);
    await tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          theme: wordFont ? fit.inWordFont(theme) : theme,
          home: Scaffold(
            body: Center(
              child: Builder(
                builder: (context) => TextButton(
                  onPressed: () => onOpen(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pump();
  }

  bool on(WidgetTester tester, String name) =>
      tester.widget<TxButton>(key(name)).onPressed != null;

  String? title(WidgetTester tester) =>
      tester.widget<TidePage>(find.byType(TidePage).last).title;

  String? bar(WidgetTester tester) =>
      tester.widget<TidePage>(find.byType(TidePage).last).barTitle;

  for (final phone in [true, false]) {
    final where = phone ? 'phone' : 'computer';

    group('Join my devices ($where)', () {
      late FakeJoiner joiner;
      late Future<bool> result;

      Future<void> open(
        WidgetTester tester, {
        int leaving = 0,
        bool fromSettings = false,
      }) async {
        joiner = FakeJoiner(app);
        await pump(
          tester,
          (context) => result = showJoinDevices(
            context,
            app,
            joiner,
            leaving: leaving,
            fromSettings: fromSettings,
          ),
          phone: phone,
        );
      }

      Future<void> type(WidgetTester tester, [String digits = '418205']) async {
        await tester.enterText(find.byType(TextField), digits);
        await tester.pump();
      }

      testWidgets(
        'the field for the digits has a rim that is seen while '
        'the keyboard is elsewhere: '
        '${phone ? 'the grey of a phone\'s fields' : 'the line of a computer\'s'}',
        (tester) async {
          await open(tester);
          final p = Palette.of(tester.element(find.byType(TextField)));
          final rest =
              tester
                      .widget<TextField>(find.byType(TextField))
                      .decoration!
                      .enabledBorder!
                  as OutlineInputBorder;
          expect(rest.borderSide.color, phone ? p.muted : p.line);
        },
      );

      testWidgets('is a page in the frame: where the digits come from, the '
          'picture with the arrow at this device, the field and Join '
          'devices', (tester) async {
        await open(tester);
        expect(title(tester), 'Join my devices');
        expect(bar(tester), isNull, reason: 'the app\'s name');
        expect(find.text(en.joinText), findsOneWidget);
        expect(
          en.joinText,
          contains('Settings → Devices → Add another device'),
        );
        final path = tester.widget<CodePath>(find.byType(CodePath));
        expect(path.join, isTrue);
        expect(path.computer, !phone);
        expect(find.text('Enter that code here'), findsOneWidget);
        expect(find.widgetWithText(TxButton, 'Join devices'), findsOneWidget);
        expect(key('join-leaves'), findsNothing);
        expect(key('join-error'), findsNothing);
        await tap(tester, key('join-cancel'));
        await tester.pumpAndSettle();
        expect(await result, isFalse);
        expect(joiner.typed, isEmpty);
      });

      testWidgets('opened from the settings its bar says Settings', (
        tester,
      ) async {
        await open(tester, fromSettings: true);
        expect(bar(tester), 'Settings');
      });

      testWidgets('the digits stand in two groups of three, and a code that '
          'starts with zeros is taken as it is', (tester) async {
        await open(tester);
        await type(tester, '0012');
        expect(find.text('001 2'), findsOneWidget);
        await type(tester, '001205');
        expect(find.text('001 205'), findsOneWidget);
        await tap(tester, key('join-go'));
        await tester.pumpAndSettle();
        expect(joiner.typed.map(cleanCode), ['001205']);
        expect(title(tester), 'Connected');
      });

      testWidgets('Join devices is the main button only once six digits '
          'are typed: before that it is a plain one, which still answers', (
        tester,
      ) async {
        AppButtonKind kind() => tester.widget<TxButton>(key('join-go')).kind;
        await open(tester);
        expect(kind(), AppButtonKind.base);
        expect(on(tester, 'join-go'), isTrue);
        await type(tester, '41820');
        expect(kind(), AppButtonKind.base);
        await type(tester, '418205');
        expect(kind(), AppButtonKind.primary);
        await type(tester, '4182');
        expect(kind(), AppButtonKind.base);
      });

      testWidgets('with fewer than six digits Join devices says so under the '
          'field and asks nothing; typing takes the words away', (
        tester,
      ) async {
        await open(tester);
        await type(tester, '4182');
        await tap(tester, key('join-go'));
        expect(find.text('Enter all six digits.'), findsOneWidget);
        expect(
          tester.getTopLeft(key('join-error')).dy,
          greaterThan(tester.getBottomLeft(find.byType(TextField)).dy),
        );
        expect(joiner.typed, isEmpty);
        await type(tester, '41820');
        expect(key('join-error'), findsNothing);
      });

      testWidgets('while it looks it says so, and neither the digits nor '
          'the button answer', (tester) async {
        await open(tester);
        await type(tester);
        joiner.hold = Completer<void>();
        await tap(tester, key('join-go'));
        expect(find.text(en.joinLooking), findsOneWidget);
        expect(on(tester, 'join-go'), isFalse);
        expect(
          tester.widget<TextField>(find.byType(TextField)).enabled,
          isFalse,
        );
        joiner.result = JoinResult.noMatch;
        joiner.hold!.complete();
        await tester.pump();
        await tester.pump();
        expect(find.text(en.joinLooking), findsNothing);
        expect(on(tester, 'join-go'), isTrue);
      });

      testWidgets('leaving it while it looks stops the search at once: a key '
          'that comes while the page goes away is not taken', (tester) async {
        await open(tester);
        final had = app.current.key;
        await type(tester);
        joiner.hold = Completer<void>();
        await tap(tester, key('join-go'));
        // One frame of the way out, while the page is still there.
        await tester.tap(find.byTooltip('Back'));
        await tester.pump();
        // The other device answers now, and hands its key over.
        joiner.result = JoinResult.added;
        joiner.hold!.complete();
        await tester.pumpAndSettle();
        expect(app.calls, isEmpty, reason: 'no key taken');
        expect(app.current.key, had, reason: 'the key it had');
        expect(joiner.cancels, 1);
        expect(await result, isFalse);
      });

      testWidgets('taken down while it looks without being left, it stops '
          'the search all the same', (tester) async {
        await open(tester);
        await type(tester);
        joiner.hold = Completer<void>();
        await tap(tester, key('join-go'));
        // Something else takes the place of every screen.
        final navigator = tester.state<NavigatorState>(
          find.byType(Navigator).first,
        );
        unawaited(
          navigator.pushAndRemoveUntil(
            MaterialPageRoute<void>(builder: (_) => const Text('elsewhere')),
            (_) => false,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNothing);
        expect(joiner.cancels, 1);
        joiner.hold!.complete();
        await tester.pumpAndSettle();
        expect(app.calls, isEmpty);
      });

      testWidgets('each way it can fail has its words under the field, in '
          'the danger colour; the page stays for another try', (tester) async {
        await open(tester);
        for (final (how, words) in [
          (JoinResult.noMatch, en.joinNoMatch),
          (JoinResult.nobodyAdding, en.joinNobody),
          (JoinResult.failed, en.joinFailed),
          (JoinResult.newDigits, en.joinNewDigits),
        ]) {
          joiner.result = how;
          await type(tester);
          await tap(tester, key('join-go'));
          await tester.pump();
          expect(find.text(words), findsOneWidget, reason: '$how');
          expect(
            tester.widget<Text>(key('join-error')).style!.color,
            Palette.of(tester.element(key('join-error'))).danger,
          );
          expect(title(tester), 'Join my devices');
          // New digits take the words away.
          await type(tester, '41820');
          expect(key('join-error'), findsNothing);
        }
        expect(joiner.typed, hasLength(4));
        expect(app.calls, isEmpty);
      });

      testWidgets('three wrong tries: twice the code does not match, then '
          'the page says that a new code is needed', (tester) async {
        await open(tester);
        joiner.result = JoinResult.noMatch;
        for (var i = 0; i < 2; i++) {
          await type(tester, '11111${i + 1}');
          await tap(tester, key('join-go'));
          await tester.pump();
          expect(find.text(en.joinNoMatch), findsOneWidget);
        }
        joiner.result = JoinResult.newDigits;
        await type(tester, '111113');
        await tap(tester, key('join-go'));
        await tester.pump();
        expect(find.text(en.joinNewDigits), findsOneWidget);
        expect(en.joinNewDigits, contains('new code'));
        expect(app.calls, isEmpty);
      });

      testWidgets('a key that could not be kept says that it did not work', (
        tester,
      ) async {
        await open(tester);
        joiner.error = StateError('disk full');
        await type(tester);
        await tap(tester, key('join-go'));
        await tester.pump();
        expect(find.text(en.joinFailed), findsOneWidget);
        await tap(tester, key('join-cancel'));
        await tester.pumpAndSettle();
        expect(await result, isFalse);
      });

      testWidgets('once added it says Connected, with this device\'s name, '
          'and Done leaves it', (tester) async {
        await open(tester);
        await type(tester);
        await tap(tester, key('join-go'));
        await tester.pumpAndSettle();
        expect(app.calls, ['takeKey']);
        expect(title(tester), 'Connected');
        expect(find.text(en.connectedText), findsOneWidget);
        expect(find.text("Added: Jordan's MacBook Pro"), findsOneWidget);
        expect(find.byType(TextField), findsNothing);
        expect(key('join-go'), findsNothing);
        await tap(tester, key('join-done'));
        await tester.pumpAndSettle();
        expect(find.byType(TidePage), findsNothing);
        expect(await result, isTrue);
        expect(joiner.cancels, 0);
      });

      testWidgets('a device with a key whose last search found some of its '
          'devices is warned on the page that joining takes it away from '
          'them; Cancel keeps its key', (tester) async {
        final had = app.current.key;
        await open(tester, leaving: 2);
        expect(key('join-leaves'), findsOneWidget);
        expect(
          find.text(
            'Joining will disconnect this device from your current devices.',
          ),
          findsOneWidget,
        );
        // Before the button that does it.
        expect(
          tester.getTopLeft(key('join-leaves')).dy,
          lessThan(tester.getTopLeft(key('join-go')).dy),
        );
        await tap(tester, key('join-cancel'));
        await tester.pumpAndSettle();
        expect(await result, isFalse);
        expect(app.current.key, had);
        expect(app.calls, isEmpty);
        expect(joiner.typed, isEmpty);
      });

      testWidgets('without devices found, or without a key, there is '
          'nothing to warn of', (tester) async {
        await open(tester);
        expect(key('join-leaves'), findsNothing);
        await tap(tester, key('join-cancel'));
        await tester.pumpAndSettle();
        app.current = Settings(
          id: app.current.id,
          name: app.current.name,
          folder: app.current.folder,
          language: 'en',
        );
        joiner = FakeJoiner(app);
        await pump(
          tester,
          (context) =>
              result = showJoinDevices(context, app, joiner, leaving: 2),
          phone: phone,
        );
        expect(key('join-leaves'), findsNothing);
      });
    });

    group('Add another device ($where)', () {
      Future<void> open(WidgetTester tester, {bool fromSettings = false}) =>
          pump(
            tester,
            (context) =>
                showAddDevice(context, app, fromSettings: fromSettings),
            phone: phone,
          );

      testWidgets('shows what the new device is to do, the picture with the '
          'arrow away from this device, the six digits in two groups and '
          'how long they still work, counting down', (tester) async {
        await open(tester, fromSettings: true);
        expect(app.calls, ['openAdding']);
        expect(title(tester), 'Add another device');
        expect(bar(tester), 'Settings');
        expect(find.text(en.addingText), findsOneWidget);
        expect(en.addingText, contains('Join my devices'));
        final path = tester.widget<CodePath>(find.byType(CodePath));
        expect(path.join, isFalse);
        expect(path.computer, !phone);
        expect(
          tester.widget<CodeTicket>(find.byType(CodeTicket)).code,
          '418205',
        );
        expect(find.text('418 205'), findsOneWidget);
        expect(find.text('Expires in 5:00'), findsOneWidget);
        expect(
          find.text(
            'Keep this screen open and use the same Wi-Fi on both devices.',
          ),
          findsOneWidget,
        );
        expect(find.text('Waiting for the new device…'), findsOneWidget);
        expect(key('adding-cancel'), findsOneWidget);
        expect(key('adding-done'), findsNothing);
        // What to do comes first, the digits under it.
        expect(
          tester.getBottomLeft(find.text(en.addingText)).dy,
          lessThanOrEqualTo(tester.getTopLeft(find.byType(CodeTicket)).dy),
        );
        app.opened!.update(left: const Duration(minutes: 4, seconds: 52));
        await tester.pump();
        expect(find.text('Expires in 4:52'), findsOneWidget);
        app.opened!.update(left: const Duration(seconds: 9));
        await tester.pump();
        expect(find.text('Expires in 0:09'), findsOneWidget);
      });

      testWidgets('a device that was added: Connected, its name, and Done, '
          'which closes the adding', (tester) async {
        await open(tester);
        app.opened!.update(
          state: JoinHostState.added,
          left: Duration.zero,
          addedName: 'Pixel 8',
        );
        await tester.pump();
        expect(title(tester), 'Connected');
        expect(find.text(en.connectedText), findsOneWidget);
        expect(find.text('Added: Pixel 8'), findsOneWidget);
        expect(find.byType(CodeTicket), findsNothing);
        expect(find.text('Waiting for the new device…'), findsNothing);
        expect(key('adding-cancel'), findsNothing);
        await tap(tester, key('adding-done'));
        await tester.pumpAndSettle();
        expect(find.byType(TidePage), findsNothing);
        expect(app.calls, ['openAdding', 'closeAdding']);
      });

      testWidgets('after five minutes: Code expired, and Show a new code '
          'opens the adding again with new digits', (tester) async {
        await open(tester);
        final first = app.opened;
        first!.update(state: JoinHostState.expired, left: Duration.zero);
        await tester.pump();
        expect(title(tester), 'Code expired');
        expect(
          find.text('The five minutes are up. Start again with a fresh code.'),
          findsOneWidget,
        );
        expect(find.byType(CodeTicket), findsNothing);
        expect(find.text('Show a new code'), findsOneWidget);
        await tap(tester, key('adding-new'));
        await tester.pump();
        expect(app.calls, ['openAdding', 'openAdding']);
        expect(app.opened, isNot(same(first)));
        expect(title(tester), 'Add another device');
        expect(find.text('418 205'), findsOneWidget);
        expect(find.text('Expires in 5:00'), findsOneWidget);
        // And leaving it closes the new one.
        await tap(tester, key('adding-cancel'));
        await tester.pumpAndSettle();
        expect(app.calls, ['openAdding', 'openAdding', 'closeAdding']);
        expect(app.opened, isNull);
      });

      testWidgets('after three wrong tries: Too many attempts, whom they may '
          'come from, and Show a new code', (tester) async {
        await open(tester);
        app.opened!.update(
          state: JoinHostState.tooManyTries,
          failures: 3,
          left: Duration.zero,
        );
        await tester.pump();
        expect(title(tester), 'Too many attempts');
        expect(find.text(en.addingTooMany), findsOneWidget);
        expect(find.text(en.addingStrangers), findsOneWidget);
        expect(find.byType(CodeTicket), findsNothing);
        await tap(tester, key('adding-new'));
        await tester.pump();
        expect(app.calls, ['openAdding', 'openAdding']);
        expect(find.text('418 205'), findsOneWidget);
      });

      testWidgets('leaving it closes the adding it opened at once; opened '
          'again while the last one goes away, the new one keeps its digits', (
        tester,
      ) async {
        late BuildContext home;
        await pump(tester, (context) {
          home = context;
          showAddDevice(context, app);
        }, phone: phone);
        final first = app.opened;
        expect(first, isNotNull);
        await tap(tester, key('adding-cancel'));
        // Closed when it was left, not once it has gone: its digits take
        // no new device while it goes.
        expect(app.calls, ['openAdding', 'closeAdding']);
        expect(app.opened, isNull);
        // It goes away as it was: with its digits, not as an empty page.
        expect(find.text('418 205'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 40));
        // Opened again, while the last page is still going away.
        unawaited(showAddDevice(home, app));
        await tester.pumpAndSettle();
        expect(app.calls, ['openAdding', 'closeAdding', 'openAdding']);
        expect(app.opened, isNotNull);
        expect(app.opened, isNot(same(first)));
        expect(find.text('418 205'), findsOneWidget);
        expect(key('adding-cancel'), findsOneWidget);
      });

      testWidgets('taken down without being left, it closes what it opened '
          'all the same', (tester) async {
        await open(tester);
        final navigator = tester.state<NavigatorState>(
          find.byType(Navigator).first,
        );
        unawaited(
          navigator.pushAndRemoveUntil(
            MaterialPageRoute<void>(builder: (_) => const Text('elsewhere')),
            (_) => false,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(CodeTicket), findsNothing);
        expect(app.calls, ['openAdding', 'closeAdding']);
        expect(app.opened, isNull);
      });

      testWidgets('the arrow and the system\'s Back close the adding too', (
        tester,
      ) async {
        await open(tester);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(app.calls, ['openAdding', 'closeAdding']);
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(app.calls, [
          'openAdding',
          'closeAdding',
          'openAdding',
          'closeAdding',
        ]);
        expect(find.byType(CodeTicket), findsNothing);
      });
    });

    group('Rename this device ($where)', () {
      late Future<String?> result;

      Future<void> open(WidgetTester tester, {String name = 'Pixel 8'}) => pump(
        tester,
        (context) => result = showNameBox(context, s: en, name: name),
        phone: phone,
      );

      testWidgets(
        'the field for the name has a rim that is seen while '
        'the keyboard is elsewhere: '
        '${phone ? 'the grey of a phone\'s fields' : 'the line of a computer\'s'}',
        (tester) async {
          await open(tester);
          final p = Palette.of(tester.element(find.byType(TextField)));
          final rest =
              tester
                      .widget<TextField>(find.byType(TextField))
                      .decoration!
                      .enabledBorder!
                  as OutlineInputBorder;
          expect(rest.borderSide.color, phone ? p.muted : p.line);
        },
      );

      testWidgets('opens with the name the device has, says who sees it, '
          'and Save returns what was typed', (tester) async {
        await open(tester);
        expect(title(tester), 'Rename this device');
        expect(bar(tester), 'Settings');
        expect(
          find.text('This is the name your other devices see.'),
          findsOneWidget,
        );
        expect(find.text('Device name'), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Pixel 8',
        );
        await tester.enterText(find.byType(TextField), 'Pixel 8 Pro');
        await tap(tester, key('name-save'));
        await tester.pumpAndSettle();
        expect(await result, 'Pixel 8 Pro');
      });

      testWidgets('a blank name is refused: Save says to enter one and the '
          'page stays; typing takes the words away', (tester) async {
        await open(tester);
        await tester.enterText(find.byType(TextField), '   ');
        await tap(tester, key('name-save'));
        await tester.pumpAndSettle();
        expect(find.text('Enter a name first.'), findsOneWidget);
        expect(title(tester), 'Rename this device');
        await tester.enterText(find.byType(TextField), 'P');
        await tester.pump();
        expect(find.text('Enter a name first.'), findsNothing);
        await tap(tester, key('name-cancel'));
        await tester.pumpAndSettle();
        expect(await result, isNull);
      });

      testWidgets('no name is longer than 30 letters', (tester) async {
        await open(tester);
        expect(kMaxNameLength, 30);
        expect(
          tester.widget<TextField>(find.byType(TextField)).maxLength,
          kMaxNameLength,
        );
        await tester.enterText(find.byType(TextField), 'W' * 40);
        await tap(tester, key('name-save'));
        await tester.pumpAndSettle();
        expect(await result, 'W' * 30);
      });

      testWidgets('Cancel and the arrow keep the name: nothing comes back', (
        tester,
      ) async {
        await open(tester);
        await tester.enterText(find.byType(TextField), 'Another');
        await tap(tester, key('name-cancel'));
        await tester.pumpAndSettle();
        expect(await result, isNull);
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Another');
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(await result, isNull);
      });
    });

    group('Encryption & recovery ($where)', () {
      Future<void> open(WidgetTester tester) =>
          pump(tester, (context) => showRecovery(context, app), phone: phone);

      testWidgets('explains the shared key and what to do about a lost '
          'device, with Reset encryption in a card', (tester) async {
        await open(tester);
        expect(title(tester), 'Encryption & recovery');
        expect(bar(tester), 'Settings');
        expect(find.text(en.recoveryText), findsOneWidget);
        expect(find.text('Lost a device?'), findsOneWidget);
        expect(find.text(en.lostDeviceText), findsOneWidget);
        expect(find.widgetWithText(TxButton, 'Reset encryption'), findsOne);
        expect(app.calls, isEmpty);
      });

      testWidgets('Reset encryption asks on a page of its own, which says '
          'that sends stop and every other device has to be added again; '
          'Cancel, the arrow and the system\'s Back keep the key', (
        tester,
      ) async {
        final had = app.current.key;
        await open(tester);
        for (final leave in <Future<void> Function()>[
          () => tap(tester, key('reset-cancel')),
          () => tester.tap(find.byTooltip('Back')),
          () => tester.binding.handlePopRoute(),
        ]) {
          await tap(tester, key('recovery-reset'));
          expect(title(tester), 'Reset encryption?');
          expect(find.text(en.resetWarning), findsOneWidget);
          expect(en.resetWarning, contains('Active sends will stop'));
          expect(en.resetWarning, contains('add each of your other devices'));
          expect(app.calls, isEmpty, reason: 'only asked');
          await leave();
          await tester.pumpAndSettle();
          // Back on the page before the question, not out of it.
          expect(title(tester), 'Encryption & recovery');
        }
        expect(app.calls, isEmpty);
        expect(app.current.key, had);
      });

      testWidgets('confirmed, it makes a new key and says so: New key '
          'created, with Add another device and Done', (tester) async {
        final had = app.current.key;
        await open(tester);
        await tap(tester, key('recovery-reset'));
        await tap(tester, key('reset-confirm'));
        await tester.pumpAndSettle();
        expect(app.calls, ['startOver']);
        expect(app.current.key, isNot(had));
        expect(title(tester), 'New key created');
        expect(find.text(en.newKeyText), findsOneWidget);
        expect(find.widgetWithText(TxButton, 'Add another device'), findsOne);
        await tap(tester, key('newkey-done'));
        await tester.pumpAndSettle();
        expect(find.byType(TidePage), findsNothing);
        expect(app.calls, ['startOver']);
      });

      testWidgets('Add another device there shows the digits in its place: '
          'the way back from them is where the page was opened', (
        tester,
      ) async {
        await open(tester);
        await tap(tester, key('recovery-reset'));
        await tap(tester, key('reset-confirm'));
        await tester.pumpAndSettle();
        await tap(tester, key('newkey-add'));
        await tester.pumpAndSettle();
        expect(app.calls, ['startOver', 'openAdding']);
        expect(title(tester), 'Add another device');
        expect(find.text('418 205'), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(TidePage), findsNothing);
        expect(find.text('open'), findsOneWidget);
        expect(app.calls, ['startOver', 'openAdding', 'closeAdding']);
      });
    });
  }

  // Review focus: Russian and Serbian run long. Nothing cut and every
  // button within reach at each of the design's sizes, at twice the text
  // size.
  group('at every size, in every language, at text ×2', () {
    for (final (phone, size) in [
      (true, phoneSize),
      for (final size in deskSizes) (false, size),
    ]) {
      for (final lang in Lang.values) {
        final what =
            '${size.width.round()} × ${size.height.round()} '
            '${lang.code}';

        Future<void> start(
          WidgetTester tester,
          void Function(BuildContext context) onOpen,
        ) async {
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          app.current = app.current.copyWith(language: lang.code);
          await pump(tester, onOpen, phone: phone, size: size, wordFont: true);
        }

        Future<void> holds(
          WidgetTester tester,
          String state,
          List<String> buttons,
        ) async {
          expect(tester.takeException(), isNull, reason: '$what $state');
          fit.wordsWhole(tester, '$what $state');
          for (final name in buttons) {
            await fit.reachable(tester, key(name), size, '$what $state $name');
          }
        }

        testWidgets('$what: Join my devices', (tester) async {
          final joiner = FakeJoiner(app)..result = JoinResult.newDigits;
          await start(
            tester,
            (context) => showJoinDevices(context, app, joiner, leaving: 2),
          );
          await holds(tester, 'empty', ['join-go', 'join-cancel']);
          await tester.enterText(find.byType(TextField), '41');
          await tap(tester, key('join-go'));
          await holds(tester, 'incomplete', ['join-go', 'join-cancel']);
          await tester.enterText(find.byType(TextField), '418205');
          await tap(tester, key('join-go'));
          await tester.pump();
          await holds(tester, 'too often', ['join-go', 'join-cancel']);
          joiner.result = JoinResult.added;
          await tester.enterText(find.byType(TextField), '418206');
          await tap(tester, key('join-go'));
          await tester.pumpAndSettle();
          await holds(tester, 'connected', ['join-done']);
        });

        testWidgets('$what: Add another device', (tester) async {
          await start(tester, (context) => showAddDevice(context, app));
          await holds(tester, 'open', ['adding-cancel']);
          expect(
            tester.getSize(key('code-digits')).height,
            lessThan(120),
            reason: 'the digits on one line',
          );
          app.opened!.update(
            state: JoinHostState.tooManyTries,
            left: Duration.zero,
          );
          await tester.pump();
          await holds(tester, 'too many', ['adding-new']);
          await tap(tester, key('adding-new'));
          await tester.pump();
          app.opened!.update(state: JoinHostState.expired, left: Duration.zero);
          await tester.pump();
          await holds(tester, 'expired', ['adding-new']);
          await tap(tester, key('adding-new'));
          await tester.pump();
          app.opened!.update(
            state: JoinHostState.added,
            addedName: 'Office laptop with a very long device name',
          );
          await tester.pump();
          await holds(tester, 'added', ['adding-done']);
        });

        testWidgets('$what: Rename this device', (tester) async {
          await start(
            tester,
            (context) => showNameBox(
              context,
              s: app.strings,
              name: 'A very long device name of thirty chars',
            ),
          );
          await tester.enterText(find.byType(TextField), '');
          await tap(tester, key('name-save'));
          await holds(tester, 'blank', ['name-save', 'name-cancel']);
        });

        testWidgets('$what: Encryption & recovery', (tester) async {
          await start(tester, (context) => showRecovery(context, app));
          await holds(tester, 'about', ['recovery-reset']);
          await tap(tester, key('recovery-reset'));
          await holds(tester, 'asking', ['reset-confirm', 'reset-cancel']);
          await tap(tester, key('reset-confirm'));
          await tester.pumpAndSettle();
          await holds(tester, 'done', ['newkey-add', 'newkey-done']);
        });
      }
    }
  });
}
