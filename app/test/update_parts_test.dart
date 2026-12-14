import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/home_screen.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/phone_settings.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/settings_parts.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync/src/update_info.dart';
import 'package:screensync/src/update_parts.dart';
import 'package:screensync/src/updater.dart';
import 'package:screensync/src/window.dart';

import 'fakes.dart';
import 'fit.dart' as fit;

void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakeSend send;
  late FakeUpdater updater;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
    updater = FakeUpdater();
  });
  tearDown(() {
    send.dispose();
    updater.dispose();
  });

  void size(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// The app's home with the host of the popups around it.
  Future<void> pump(
    WidgetTester tester, {
    bool phone = true,
    Size? screen,
    Brightness brightness = Brightness.light,
  }) async {
    size(
      tester,
      screen ?? (phone ? const Size(390, 844) : const Size(460, 760)),
    );
    await tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          theme: appTheme(brightness),
          home: PopupHost(
            app: app,
            send: send,
            updater: updater,
            child: const Scaffold(body: Center(child: Text('home'))),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  UpdateView view(
    UpdateStage stage, {
    int received = 0,
    Map<String, List<String>> news = const {},
    List<VersionNews> earlier = const [],
  }) => UpdateView(
    stage: stage,
    version: '1.3.0',
    received: received,
    bytes: 11256778,
    news: news,
    earlier: earlier,
  );

  /// What is new in a version, in two of the app's three languages.
  const news = {
    'en': ['Copy a text from its notification', 'Faster search'],
    'ru': ['Копирование текста из уведомления', 'Быстрый поиск'],
  };

  /// As much as a version may say: five lines of the greatest length.
  Map<String, List<String>> most() => {
    for (final lang in Lang.values)
      lang.code: [
        for (var i = 1; i <= 5; i++)
          '$i ${List.filled(20, lang == Lang.en ? 'words' : 'слово').join(' ')}'
              .substring(0, 120),
      ],
  };

  Finder inPopup(Finder what) =>
      find.descendant(of: find.byType(UpdatePopup), matching: what);

  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';
    // The page of a phone has the design's buttons, a computer's box its own.
    final Type button = phone ? TxButton : AppButton;

    group('on $where, the pop-up of an update', () {
      testWidgets('asks: which version there is, which one this is, and '
          'yes or no', (tester) async {
        await pump(tester, phone: phone);
        expect(find.byType(UpdatePopup), findsNothing);

        updater.show(view(UpdateStage.offered));
        await tester.pumpAndSettle();
        expect(find.byType(UpdatePopup), findsOneWidget);
        expect(find.text('Update File Syncer?'), findsOneWidget);
        expect(
          find.text('Version 1.3.0 is available. You have 1.2.0.'),
          findsOneWidget,
        );
        expect(find.widgetWithText(button, 'Update'), findsOneWidget);
        expect(find.widgetWithText(button, 'Not now'), findsOneWidget);
        expect(find.text(en.updateOpensPage), findsNothing);
        expect(inPopup(find.byType(TransferBar)), findsNothing);
        // The version says nothing of what is new: no heading for it.
        expect(find.text('What is new'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('with versions the user skipped, lists every '
          'version\'s lines under its number, the newest first', (
        tester,
      ) async {
        await pump(tester, phone: phone);
        updater.show(
          view(
            UpdateStage.offered,
            news: news,
            earlier: [
              const VersionNews('1.2.5', {
                'en': ['Send a folder'],
              }),
              // Nothing in the reader's language or English: left out.
              const VersionNews('1.2.4', {
                'ru': ['Только по-русски'],
              }),
              VersionNews('1.2.3', most()),
              VersionNews('1.2.2', most()),
              VersionNews('1.2.1', most()),
            ],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('What is new'), findsOneWidget);
        // A computer's box names the version at its top as well.
        expect(inPopup(find.text('Version 1.3.0')), findsWidgets);
        expect(inPopup(find.text('Version 1.2.5')), findsOneWidget);
        expect(inPopup(find.text('Version 1.2.4')), findsNothing);
        expect(find.text('Faster search'), findsOneWidget);
        expect(find.text('Send a folder'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Version 1.3.0').last).dy,
          lessThan(tester.getTopLeft(find.text('Version 1.2.5')).dy),
        );
        // Much text: it scrolls, nothing is pushed out of its box.
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text('Version 1.2.1'),
          120,
          scrollable: inPopup(find.byType(Scrollable)).last,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('lists what is new in the version, under the two '
          'versions', (tester) async {
        await pump(tester, phone: phone);
        updater.show(view(UpdateStage.offered, news: news));
        await tester.pumpAndSettle();
        expect(inPopup(find.text('What is new')), findsOneWidget);
        expect(
          inPopup(find.text('Copy a text from its notification')),
          findsOneWidget,
        );
        expect(inPopup(find.text('Faster search')), findsOneWidget);
        expect(find.text('Быстрый поиск'), findsNothing);
        // In the order they were written, after the sentence.
        final sentence = tester.getTopLeft(
          find.text('Version 1.3.0 is available. You have 1.2.0.'),
        );
        final heading = tester.getTopLeft(find.text('What is new'));
        final first = tester.getTopLeft(
          find.text('Copy a text from its notification'),
        );
        final second = tester.getTopLeft(find.text('Faster search'));
        expect(heading.dy, greaterThan(sentence.dy));
        expect(first.dy, greaterThan(heading.dy));
        expect(second.dy, greaterThan(first.dy));
        // The question is still asked.
        expect(find.widgetWithText(button, 'Update'), findsOneWidget);
        expect(find.widgetWithText(button, 'Not now'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('lists it in the language of the app', (tester) async {
        app.current = app.current.copyWith(language: 'ru');
        await pump(tester, phone: phone);
        updater.show(view(UpdateStage.offered, news: news));
        await tester.pumpAndSettle();
        expect(inPopup(find.text('Что нового')), findsOneWidget);
        expect(
          inPopup(find.text('Копирование текста из уведомления')),
          findsOneWidget,
        );
        expect(inPopup(find.text('Быстрый поиск')), findsOneWidget);
        expect(find.text('Faster search'), findsNothing);
      });

      testWidgets('in a language the version has no lines in, lists it in '
          'English under the app\'s own heading', (tester) async {
        app.current = app.current.copyWith(language: 'sr');
        await pump(tester, phone: phone);
        updater.show(view(UpdateStage.offered, news: news));
        await tester.pumpAndSettle();
        expect(inPopup(find.text('Šta je novo')), findsOneWidget);
        expect(inPopup(find.text('Faster search')), findsOneWidget);
        expect(find.text('Быстрый поиск'), findsNothing);
      });

      testWidgets('the list is for the question alone: gone once the '
          'update is under way', (tester) async {
        await pump(tester, phone: phone);
        for (final stage in UpdateStage.values) {
          if (stage == UpdateStage.offered) continue;
          updater.show(view(stage, received: 5000000, news: news));
          await tester.pumpAndSettle();
          expect(find.text('What is new'), findsNothing, reason: '$stage');
          expect(find.text('Faster search'), findsNothing, reason: '$stage');
        }
      });

      testWidgets('with as much as a version may say, in every language, '
          'nothing runs over and the answer can still be given', (
        tester,
      ) async {
        for (final lang in Lang.values) {
          app.current = app.current.copyWith(language: lang.code);
          await pump(
            tester,
            phone: phone,
            screen: phone ? const Size(320, 568) : const Size(460, 720),
          );
          final lines = most();
          updater.show(view(UpdateStage.offered, news: lines));
          await tester.pumpAndSettle();
          await tester.pump(kPopupSettle);
          expect(tester.takeException(), isNull, reason: lang.code);
          for (final line in lines[lang.code]!) {
            expect(inPopup(find.text(line)), findsOneWidget, reason: line);
          }
          final no = find.widgetWithText(button, app.strings.notNow);
          await tester.ensureVisible(no);
          await tester.pumpAndSettle();
          await tester.tap(no);
          await tester.pump();
          expect(updater.calls, ['dismiss'], reason: lang.code);
          expect(tester.takeException(), isNull, reason: lang.code);
          updater.calls.clear();
          updater.show(null);
          await tester.pumpAndSettle();
        }
      });

      testWidgets('the update offer is a page on a phone and a box on a '
          'computer', (tester) async {
        await pump(tester, phone: phone);
        updater.show(view(UpdateStage.offered));
        await tester.pumpAndSettle();
        expect(
          inPopup(find.byType(Panel)),
          phone ? findsNothing : findsOneWidget,
        );
        expect(find.byType(AuxPage), phone ? findsOneWidget : findsNothing);
        if (phone) {
          // As the design's `android-update.png`: the way back and the
          // app's name, the title, the two buttons one under the other.
          expect(find.text('File Syncer'), findsOneWidget);
          expect(find.byTooltip('Back'), findsOneWidget);
          final yes = tester.getRect(find.widgetWithText(TxButton, 'Update'));
          final no = tester.getRect(find.widgetWithText(TxButton, 'Not now'));
          expect(no.top, greaterThan(yes.bottom));
          expect(yes.left, no.left);
          expect(
            tester
                .widget<TxButton>(find.widgetWithText(TxButton, 'Not now'))
                .kind,
            AppButtonKind.quiet,
          );
        }
      });

      // The page's arrow is only on a phone.
      if (phone) {
        testWidgets('the arrow of the page is Not now', (tester) async {
          await pump(tester, phone: phone);
          updater.show(view(UpdateStage.offered));
          await tester.pumpAndSettle();
          await tester.pump(kPopupSettle);
          await tester.tap(find.byTooltip('Back'));
          await tester.pump();
          expect(updater.calls, ['dismiss']);
        });

        testWidgets('a tap on the arrow just after the offer opened does '
            'nothing, as one on Not now does', (tester) async {
          await pump(tester, phone: phone);
          updater.show(view(UpdateStage.offered));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Back'));
          await tester.pump();
          expect(updater.calls, isEmpty);
          await tester.pump(kPopupSettle);
          await tester.tap(find.byTooltip('Back'));
          await tester.pump();
          expect(updater.calls, ['dismiss']);
        });

        testWidgets('the sentence is the design\'s `.aux>p`, and the gaps are '
            'the design\'s', (tester) async {
          await pump(tester, phone: phone);
          updater.show(view(UpdateStage.offered, news: news));
          await tester.pumpAndSettle();
          final sentence = find.text(
            'Version 1.3.0 is available. You have 1.2.0.',
          );
          final style = tester.widget<Text>(sentence).style!;
          expect(style.fontSize, 14);
          expect(style.height, 1.5);
          expect(style.color, Palette.mobileLight.muted);
          final title = tester.getRect(find.text('Update File Syncer?'));
          expect(tester.getRect(sentence).top - title.bottom, 24);
          final heading = tester.getRect(find.text('What is new'));
          expect(heading.top - tester.getRect(sentence).bottom, 14);
          final box = tester.getRect(
            find.descendant(
              of: find.byType(AuxPage),
              matching: find.byType(SettingsGroup),
            ),
          );
          final update = tester.getRect(
            find.widgetWithText(TxButton, 'Update'),
          );
          expect(update.top - box.bottom, 21);
        });
      }

      for (final lang in Lang.values) {
        testWidgets('at ${phone ? '320 × 568' : '420 × 540'} in "${lang.code}" '
            'with the text twice as large: every stage fits and its buttons '
            'can be hit', (tester) async {
          app.current = app.current.copyWith(language: lang.code);
          tester.platformDispatcher.textScaleFactorTestValue = 2.0;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await pump(
            tester,
            phone: phone,
            screen: phone ? const Size(320, 568) : const Size(420, 540),
          );
          for (final stage in UpdateStage.values) {
            updater.show(view(stage, received: 5000000, news: most()));
            await tester.pumpAndSettle();
            await tester.pump(kPopupSettle);
            expect(tester.takeException(), isNull, reason: '$lang $stage');
            fit.wordsWhole(tester, '$lang $stage');
            final buttons = find.descendant(
              of: find.byType(UpdatePopup),
              matching: find.byType(button),
            );
            expect(buttons, findsWidgets, reason: '$stage');
            for (final e in buttons.evaluate()) {
              final one = find.byWidget(e.widget);
              await tester.ensureVisible(one);
              await tester.pump();
              expect(one.hitTestable(), findsOneWidget, reason: '$lang $stage');
            }
          }
        });
      }

      testWidgets('Update is yes, Not now is no', (tester) async {
        await pump(tester, phone: phone);
        updater.show(view(UpdateStage.offered));
        await tester.pumpAndSettle();
        await tester.pump(kPopupSettle);
        await tester.tap(find.text('Update'));
        await tester.pump();
        await tester.tap(find.text('Not now'));
        await tester.pump();
        expect(updater.calls, ['accept', 'dismiss']);
      });

      testWidgets('it opens by itself: a tap that was on its way to what '
          'stood there does nothing', (tester) async {
        await pump(tester, phone: phone);
        updater.show(view(UpdateStage.offered));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Update'));
        await tester.tap(find.text('Not now'));
        await tester.pump();
        expect(updater.calls, isEmpty);
      });

      testWidgets('a tap beside it does not close it', (tester) async {
        await pump(tester, phone: phone);
        updater.show(view(UpdateStage.offered));
        await tester.pumpAndSettle();
        await tester.pump(kPopupSettle);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(find.byType(UpdatePopup), findsOneWidget);
        expect(updater.calls, isEmpty);
      });

      testWidgets('where the app can\'t install by itself, yes is Download '
          'and the pop-up says that the page opens', (tester) async {
        updater.dispose();
        updater = FakeUpdater(canInstall: false);
        await pump(tester, phone: phone);
        updater.show(view(UpdateStage.offered));
        await tester.pumpAndSettle();
        await tester.pump(kPopupSettle);
        expect(find.widgetWithText(button, 'Update'), findsNothing);
        expect(find.text(en.updateOpensPage), findsOneWidget);
        await tester.tap(find.widgetWithText(button, 'Download'));
        await tester.pump();
        expect(updater.calls, ['accept']);
      });

      testWidgets('there too it lists what is new, above the word that '
          'the page opens', (tester) async {
        updater.dispose();
        updater = FakeUpdater(canInstall: false);
        await pump(tester, phone: phone);
        updater.show(view(UpdateStage.offered, news: news));
        await tester.pumpAndSettle();
        final last = tester.getTopLeft(find.text('Faster search'));
        final note = tester.getTopLeft(find.text(en.updateOpensPage));
        expect(note.dy, greaterThan(last.dy));
        expect(tester.takeException(), isNull);
      });

      testWidgets('while the file comes, shows how far it is, and Cancel '
          'stops it', (tester) async {
        await pump(tester, phone: phone);
        updater.show(view(UpdateStage.downloading, received: 4502712));
        await tester.pumpAndSettle();
        expect(find.text('Updating File Syncer'), findsOneWidget);
        expect(find.text('Update File Syncer?'), findsNothing);
        expect(
          tester
              .widget<TransferBar>(inPopup(find.byType(TransferBar)))
              .fraction,
          closeTo(0.4, 0.001),
        );
        expect(find.text('40% · 4.5 MB of 11.3 MB'), findsOneWidget);
        expect(find.widgetWithText(button, 'Update'), findsNothing);
        await tester.pump(kPopupSettle);
        await tester.tap(find.widgetWithText(button, 'Cancel'));
        await tester.pump();
        expect(updater.calls, ['dismiss']);
      });

      testWidgets('while it waits for a transfer, says so, and can be '
          'cancelled', (tester) async {
        await pump(tester, phone: phone);
        updater.show(view(UpdateStage.waiting, received: 11256778));
        await tester.pumpAndSettle();
        expect(
          find.text('Waiting for the transfer to finish…'),
          findsOneWidget,
        );
        await tester.pump(kPopupSettle);
        await tester.tap(find.widgetWithText(button, 'Cancel'));
        await tester.pump();
        expect(updater.calls, ['dismiss']);
      });

      testWidgets('once the file is handed over, says what comes next, '
          'and has only Close', (tester) async {
        await pump(tester, phone: phone);
        updater.show(view(UpdateStage.installing, received: 11256778));
        await tester.pumpAndSettle();
        expect(find.text(app.strings.updateInstalling), findsOneWidget);
        expect(find.widgetWithText(button, 'Cancel'), findsNothing);
        expect(inPopup(find.byType(button)), findsOneWidget);
        await tester.pump(kPopupSettle);
        await tester.tap(find.widgetWithText(button, 'Close'));
        await tester.pump();
        expect(updater.calls, ['dismiss']);
      });

      testWidgets('when it did not work, says so in the colour of a '
          'problem, and has only Close', (tester) async {
        await pump(tester, phone: phone);
        updater.show(view(UpdateStage.failed));
        await tester.pumpAndSettle();
        final words = tester.widget<Text>(find.text(en.updateFailed));
        final context = tester.element(find.byType(UpdatePopup));
        expect(words.style!.color, Palette.of(context).danger);
        expect(inPopup(find.byType(button)), findsOneWidget);
        expect(find.widgetWithText(button, 'Close'), findsOneWidget);
      });

      testWidgets('the buttons that take the place of others wait a '
          'moment too: a second tap on Update does not cancel', (tester) async {
        await pump(tester, phone: phone);
        updater.show(view(UpdateStage.offered));
        await tester.pumpAndSettle();
        await tester.pump(kPopupSettle);
        updater.show(view(UpdateStage.downloading));
        await tester.pump();
        await tester.tap(find.widgetWithText(button, 'Cancel'));
        await tester.pump();
        expect(updater.calls, isEmpty);
        await tester.pump(kPopupSettle);
        await tester.tap(find.widgetWithText(button, 'Cancel'));
        await tester.pump();
        expect(updater.calls, ['dismiss']);
      });

      testWidgets('goes when there is nothing more to show', (tester) async {
        await pump(tester, phone: phone);
        updater.show(view(UpdateStage.offered));
        await tester.pumpAndSettle();
        updater.show(null);
        await tester.pumpAndSettle();
        expect(find.byType(UpdatePopup), findsNothing);
        expect(find.text('home'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('in the dark too', (tester) async {
        await pump(tester, phone: phone, brightness: Brightness.dark);
        for (final stage in UpdateStage.values) {
          updater.show(view(stage, received: 5000000));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$stage');
        }
      });
    });
  }

  testWidgets('on a PC, what is said once the file is handed over is that '
      'the app restarts by itself', (tester) async {
    app = FakeApp(windows: true);
    send.dispose();
    send = FakeSend(app);
    await pump(tester, phone: false);
    updater.show(view(UpdateStage.installing));
    await tester.pumpAndSettle();
    expect(
      find.text('Installing… File Syncer will restart by itself.'),
      findsOneWidget,
    );
  });

  testWidgets('Android\'s back button is no, and later Cancel or Close', (
    tester,
  ) async {
    await pump(tester);
    updater.show(view(UpdateStage.offered));
    await tester.pumpAndSettle();
    // Just after the offer opened it does nothing, as the arrow does not.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(updater.calls, isEmpty);
    await tester.pump(kPopupSettle);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(updater.calls, ['dismiss']);
    // The updater did not take it away: it is still there.
    expect(find.byType(UpdatePopup), findsOneWidget);
  });

  testWidgets('the pop-up on a small phone, in every language and at every '
      'stage: nothing runs over', (tester) async {
    for (final lang in Lang.values) {
      app.current = app.current.copyWith(language: lang.code);
      await pump(tester, screen: const Size(320, 568));
      for (final stage in UpdateStage.values) {
        updater.show(view(stage, received: 5000000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '${lang.code} $stage');
        expect(find.byType(UpdatePopup), findsOneWidget);
      }
      updater.show(null);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('without an updater (an iPhone, an iPad) there is no such '
      'pop-up, and the others are as they were', (tester) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(
      Device(
        phone: true,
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
    expect(find.byType(UpdatePopup), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('in a computer\'s window', () {
    Future<void> pumpWindow(
      WidgetTester tester, {
      Size screen = const Size(460, 760),
      bool withUpdater = true,
    }) async {
      size(tester, screen);
      await tester.pumpWidget(
        Device(
          phone: false,
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            home: DesktopWindow(
              app: app,
              send: send,
              joiner: FakeJoiner(app),
              home: '/Users/me',
              updater: withUpdater ? updater : null,
            ),
          ),
        ),
      );
      await tester.pump();
      // The update rows are in General, on the Settings page.
      await tester.tap(find.text(app.strings.settings));
      await tester.pumpAndSettle();
      await tester.tap(find.text(app.strings.general));
      await tester.pumpAndSettle();
    }

    Future<void> click(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pump();
      await tester.tap(finder);
      await tester.pump();
    }

    testWidgets('General names the version, with the button that updates '
        'to the latest and the switch for the daily check', (tester) async {
      await pumpWindow(tester);
      expect(find.text('1.2.0'), findsOneWidget);
      expect(find.text('Version'), findsOneWidget);
      await click(tester, find.widgetWithText(AppButton, 'Check for updates'));
      expect(updater.calls, ['checkNow']);
      final daily = find.widgetWithText(
        DeskSwitch,
        'Check for updates automatically',
      );
      expect(tester.widget<DeskSwitch>(daily).value, isTrue);
      await click(tester, daily);
      expect(app.calls, ['setAutoUpdate false']);
      await tester.pump();
      expect(tester.widget<DeskSwitch>(daily).value, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('while it checks the row says so and the button is off', (
      tester,
    ) async {
      await pumpWindow(tester);
      updater.say(UpdateNote.checking);
      await tester.pump();
      expect(find.text('Checking…'), findsOneWidget);
      final button = find.widgetWithText(AppButton, 'Check for updates');
      expect(tester.widget<AppButton>(button).onPressed, isNull);
    });

    testWidgets('after a check the row says what came of it, and the '
        'button is there to ask again', (tester) async {
      await pumpWindow(tester);
      updater.say(UpdateNote.latest);
      await tester.pump();
      expect(find.text('You have the latest version'), findsOneWidget);
      updater.say(UpdateNote.cantCheck);
      await tester.pump();
      expect(find.text('You have the latest version'), findsNothing);
      expect(find.text('Can’t check right now'), findsOneWidget);
      await click(tester, find.widgetWithText(AppButton, 'Check for updates'));
      expect(updater.calls, ['checkNow']);
      updater.say(UpdateNote.none);
      await tester.pump();
      expect(find.text('Can’t check right now'), findsNothing);
    });

    testWidgets('the version row has "Version" small and muted over the '
        'number, 14 bold, and the button at its end', (tester) async {
      await pumpWindow(tester, screen: const Size(810, 620));
      final p = Palette.of(tester.element(find.byType(Scaffold).first));
      final label = tester.widget<Text>(find.text('Version'));
      final number = tester.widget<Text>(find.text('1.2.0'));
      expect(label.style!.fontSize, 12);
      expect(label.style!.color, p.muted);
      expect(number.style!.fontSize, 14);
      expect(number.style!.fontWeight, FontWeight.w600);
      expect(
        tester.getRect(find.text('1.2.0')).top,
        greaterThanOrEqualTo(tester.getRect(find.text('Version')).bottom),
      );
      expect(
        tester.getRect(find.text('1.2.0')).left,
        tester.getRect(find.text('Version')).left,
      );
      final button = tester.getRect(
        find.widgetWithText(AppButton, 'Check for updates'),
      );
      expect(
        button.left,
        greaterThan(tester.getRect(find.text('1.2.0')).right),
      );
      expect(
        tester
            .widget<AppButton>(
              find.widgetWithText(AppButton, 'Check for updates'),
            )
            .kind,
        AppButtonKind.base,
      );
    });

    testWidgets('the result of a check is a line under the Updates card: '
        'success with a check sign, a failure in danger with the alert '
        'sign', (tester) async {
      await pumpWindow(tester, screen: const Size(810, 620));
      final p = Palette.of(tester.element(find.byType(Scaffold).first));
      final card = tester.getRect(
        find
            .descendant(
              of: find.byType(DeskGroup).last,
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect(find.text('You have the latest version'), findsNothing);
      updater.say(UpdateNote.latest);
      await tester.pump();
      final line = find.text('You have the latest version');
      expect(line, findsOneWidget);
      expect(
        find.descendant(of: find.byType(DeskGroup).last, matching: line),
        findsNothing,
        reason: 'not inside the card',
      );
      expect(tester.getRect(line).top, greaterThanOrEqualTo(card.bottom));
      expect(tester.widget<Text>(line).style!.color, p.good);
      Iterable<(Symbol, Color)> signs() => tester
          .widgetList<SymbolIcon>(
            find.descendant(
              of: find.ancestor(of: line, matching: find.byType(Row)).first,
              matching: find.byType(SymbolIcon),
            ),
          )
          .map((i) => (i.symbol, i.color!));
      expect(signs(), [(Symbol.checkCircle, p.good)]);

      updater.say(UpdateNote.cantCheck);
      await tester.pump();
      final failed = find.text('Can’t check right now');
      expect(tester.getRect(failed).top, greaterThanOrEqualTo(card.bottom));
      expect(tester.widget<Text>(failed).style!.color, p.danger);
      expect(
        tester
            .widgetList<SymbolIcon>(
              find.descendant(
                of: find.ancestor(of: failed, matching: find.byType(Row)).first,
                matching: find.byType(SymbolIcon),
              ),
            )
            .map((i) => (i.symbol, i.color!)),
        [(Symbol.alert, p.danger)],
      );
    });

    testWidgets('coming to the front tells the updater', (tester) async {
      await pumpWindow(tester);
      // The user goes to another program and comes back.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(updater.calls, ['cameToFront']);
    });

    testWidgets('the window shows the pop-up of an update', (tester) async {
      await pumpWindow(tester);
      updater.show(view(UpdateStage.offered));
      await tester.pumpAndSettle();
      expect(find.byType(UpdatePopup), findsOneWidget);
    });

    testWidgets('without an updater the window has no such rows', (
      tester,
    ) async {
      await pumpWindow(tester, withUpdater: false);
      expect(find.text('1.2.0'), findsNothing);
      expect(find.text('Check for updates automatically'), findsNothing);
    });

    for (final lang in Lang.values) {
      testWidgets('in "${lang.code}" the smallest window lays out with the '
          'rows, whatever they say', (tester) async {
        app.current = app.current.copyWith(language: lang.code);
        await pumpWindow(tester, screen: const Size(460, 720));
        for (final note in UpdateNote.values) {
          updater.say(note);
          await tester.pump();
          await tester.ensureVisible(find.text(app.strings.autoUpdate));
          await tester.pump();
          expect(tester.takeException(), isNull, reason: '${lang.code} $note');
        }
      });

      testWidgets('in "${lang.code}" the button that updates ends where the '
          'row ends, whatever the result of the check says', (tester) async {
        app.current = app.current.copyWith(language: lang.code);
        // Wider than the real window. The test's font is so wide that at
        // 460 the button's words fill their share of the row, and then
        // the button ends at the row's end wherever it starts.
        await pumpWindow(tester, screen: const Size(900, 760));
        final button = find.widgetWithText(
          AppButton,
          app.strings.updateToLatest,
        );
        for (final note in UpdateNote.values) {
          updater.say(note);
          await tester.pump();
          await tester.ensureVisible(button);
          await tester.pump();
          expect(
            tester.getTopRight(button).dx,
            closeTo(tester.getTopRight(find.byType(DeskUpdateRow)).dx, 0.01),
            reason: '${lang.code} $note',
          );
        }
      });
    }
  });

  group('in the phone\'s settings', () {
    Future<void> pumpSettings(
      WidgetTester tester, {
      Size screen = const Size(390, 844),
      bool withUpdater = true,
    }) async {
      size(tester, screen);
      await tester.pumpWidget(
        Device(
          phone: true,
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            home: PhoneSettings(
              app: app,
              send: FakeSend(app),
              joiner: FakeJoiner(app),
              updater: withUpdater ? updater : null,
            ),
          ),
        ),
      );
      await tester.pump();
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pump();
      await tester.tap(finder);
      await tester.pump();
    }

    testWidgets('Updates names the version; a tap on the row updates to '
        'the latest', (tester) async {
      await pumpSettings(tester);
      expect(find.text('Updates'), findsOneWidget);
      final row = find.widgetWithText(SettingRow, 'Version 1.2.0');
      expect(tester.widget<SettingRow>(row).value, 'Check for updates');
      await tap(tester, row);
      expect(updater.calls, ['checkNow']);
    });

    testWidgets('the row says what the check is doing and what came of '
        'it; while it checks a tap does nothing', (tester) async {
      await pumpSettings(tester);
      final row = find.widgetWithText(SettingRow, 'Version 1.2.0');
      updater.say(UpdateNote.checking);
      await tester.pump();
      expect(tester.widget<SettingRow>(row).value, 'Checking…');
      expect(tester.widget<SettingRow>(row).onTap, isNull);
      updater.say(UpdateNote.latest);
      await tester.pump();
      expect(
        tester.widget<SettingRow>(row).value,
        'You have the latest version',
      );
      updater.say(UpdateNote.cantCheck);
      await tester.pump();
      expect(tester.widget<SettingRow>(row).value, 'Can’t check right now');
      await tap(tester, row);
      expect(updater.calls, ['checkNow']);
    });

    testWidgets('the switch for the daily check is saved', (tester) async {
      await pumpSettings(tester);
      final daily = find.widgetWithText(
        SwitchRow,
        'Check for updates automatically',
      );
      expect(tester.widget<SwitchRow>(daily).value, isTrue);
      await tap(tester, daily);
      expect(app.calls, ['setAutoUpdate false']);
      await tester.pump();
      expect(tester.widget<SwitchRow>(daily).value, isFalse);
    });

    testWidgets('without an updater (an iPhone, an iPad) the page has no '
        'such rows', (tester) async {
      await pumpSettings(tester, withUpdater: false);
      expect(find.text('Updates'), findsNothing);
      expect(find.text('Version 1.2.0'), findsNothing);
    });

    group('from the phone\'s home screen', () {
      Future<void> pumpHome(WidgetTester tester) async {
        size(tester, const Size(390, 844));
        app.current = app.current.copyWith(
          target: const SavedDevice(id: 'mac1', name: 'MacBook Pro'),
        );
        await tester.pumpWidget(
          Device(
            phone: true,
            child: MaterialApp(
              theme: appTheme(Brightness.light),
              home: HomeScreen(
                app: app,
                send: send,
                joiner: FakeJoiner(app),
                updater: updater,
                hasAccess: () async => true,
                askAccess: () async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      testWidgets('opening the app again tells the updater', (tester) async {
        await pumpHome(tester);
        for (final state in const [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pumpAndSettle();
        expect(updater.calls, ['cameToFront']);
      });

      testWidgets('the home screen shows the pop-up of an update', (
        tester,
      ) async {
        await pumpHome(tester);
        updater.show(view(UpdateStage.offered));
        await tester.pumpAndSettle();
        expect(find.byType(UpdatePopup), findsOneWidget);
      });

      testWidgets('the settings opened from it have the rows', (tester) async {
        await pumpHome(tester);
        await tester.tap(find.byTooltip('Settings'));
        await tester.pumpAndSettle();
        expect(find.byType(PhoneUpdateRows), findsOneWidget);
      });
    });

    for (final lang in Lang.values) {
      testWidgets('on a small phone in "${lang.code}" the page lays out '
          'with the rows, whatever they say', (tester) async {
        app.current = app.current.copyWith(language: lang.code);
        await pumpSettings(tester, screen: const Size(320, 568));
        for (final note in UpdateNote.values) {
          updater.say(note);
          await tester.pump();
          await tester.ensureVisible(find.text(app.strings.autoUpdate));
          await tester.pump();
          expect(tester.takeException(), isNull, reason: '${lang.code} $note');
        }
      });
    }
  });
}
