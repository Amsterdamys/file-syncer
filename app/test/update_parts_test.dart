import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/home_screen.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/phone_settings.dart';
import 'package:screensync/src/prefs_parts.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync/src/update_info.dart';
import 'package:screensync/src/update_parts.dart';
import 'package:screensync/src/updater.dart';
import 'package:screensync/src/window.dart';

import 'fakes.dart';
import 'fit.dart' as fit;

/// The third section of the settings, and what it holds for updates.
final appTab = find.byKey(const ValueKey('segment-SettingsTab.app'));
final checkNow = find.byKey(const ValueKey('app-update'));
final auto = find.byKey(const ValueKey('app-auto'));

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
    bool wordFont = false,
  }) async {
    size(
      tester,
      screen ?? (phone ? const Size(390, 844) : const Size(460, 760)),
    );
    await tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          theme: wordFont
              ? fit.inWordFont(appTheme(brightness))
              : appTheme(brightness),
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

  const yes = ValueKey('update-yes');
  const later = ValueKey('update-later');
  const cross = ValueKey('update-close');

  /// The lines of news that stand on the page now, from the top.
  List<String> lines(WidgetTester tester, List<String> known) {
    final shown = [
      for (final line in known)
        if (find.text(line).evaluate().isNotEmpty)
          (tester.getTopLeft(find.text(line)).dy, line),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final (_, line) in shown) line];
  }

  /// The versions between this app's and the offered one, newest first.
  List<VersionNews> skippedVersions(int count) => [
    for (var i = count; i >= 1; i--)
      VersionNews('1.2.$i', {
        'en': ['Line A of 1.2.$i', 'Line B of 1.2.$i'],
        'ru': ['Строка А версии 1.2.$i'],
      }),
  ];

  for (final (where, phone, screen) in [
    ('a phone', true, const Size(396, 840)),
    ('a small window', false, const Size(420, 540)),
    ('a standard window', false, const Size(810, 620)),
    ('a wide window', false, const Size(1190, 735)),
  ]) {
    group('on $where, the offer of an update', () {
      testWidgets('is a page in the frame: "Update available", the version '
          'that runs and the one offered, Update now, Later and the cross', (
        tester,
      ) async {
        await pump(tester, phone: phone, screen: screen);
        expect(find.byType(UpdatePopup), findsNothing);
        updater.show(view(UpdateStage.offered));
        await tester.pumpAndSettle();
        expect(find.byType(UpdatePopup), findsOneWidget);
        // A page over home, not a box in front of it.
        expect(find.text('home').hitTestable(), findsNothing);
        expect(inPopup(find.byType(Masthead)), findsOneWidget);
        expect(find.text('Update available'), findsOneWidget);
        expect(find.text('File Syncer 1.2.0 → 1.3.0'), findsOneWidget);
        expect(find.widgetWithText(TxButton, 'Update now'), findsOneWidget);
        expect(find.widgetWithText(TxButton, 'Later'), findsOneWidget);
        expect(find.byTooltip('Dismiss update'), findsOneWidget);
        expect(find.byKey(const ValueKey('update-replace')), findsNothing);
        expect(inPopup(find.byType(TransferBar)), findsNothing);
        // The version says nothing of what is new: no card for it.
        expect(find.byKey(const ValueKey('update-news')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('with no version skipped: a card "What\'s new in 1.3.0" '
          'with its lines, and no row to open', (tester) async {
        await pump(tester, phone: phone, screen: screen);
        updater.show(view(UpdateStage.offered, news: news));
        await tester.pumpAndSettle();
        expect(find.text('What’s new in 1.3.0'), findsOneWidget);
        expect(lines(tester, news['en']!), news['en']);
        expect(find.textContaining('Also included'), findsNothing);
      });

      testWidgets('with one version skipped: its row "Also included in '
          '1.2.1" is closed; a tap opens its lines, another closes them', (
        tester,
      ) async {
        await pump(tester, phone: phone, screen: screen);
        updater.show(
          view(UpdateStage.offered, news: news, earlier: skippedVersions(1)),
        );
        await tester.pumpAndSettle();
        expect(find.text('What’s new in 1.3.0'), findsOneWidget);
        expect(lines(tester, news['en']!), news['en']);
        final row = find.byKey(const ValueKey('update-more-1.2.1'));
        expect(row, findsOneWidget);
        expect(find.text('Also included in 1.2.1'), findsOneWidget);
        expect(find.text('Line A of 1.2.1'), findsNothing);
        await tester.ensureVisible(row);
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(find.text('Line A of 1.2.1'), findsOneWidget);
        expect(find.text('Line B of 1.2.1'), findsOneWidget);
        // The newest version's lines stay above.
        expect(
          tester.getTopLeft(find.text(news['en']!.last)).dy,
          lessThan(tester.getTopLeft(find.text('Line A of 1.2.1')).dy),
        );
        await tester.ensureVisible(row);
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(find.text('Line A of 1.2.1'), findsNothing);
        expect(updater.calls, isEmpty);
      });

      testWidgets('with three versions skipped: three rows, the newest '
          'first, each opening its own lines', (tester) async {
        await pump(tester, phone: phone, screen: screen);
        updater.show(
          view(UpdateStage.offered, news: news, earlier: skippedVersions(3)),
        );
        await tester.pumpAndSettle();
        final tops = [
          for (final number in ['1.2.3', '1.2.2', '1.2.1'])
            tester.getTopLeft(find.text('Also included in $number')).dy,
        ];
        expect(tops, [...tops]..sort());
        expect(find.textContaining('Line A of'), findsNothing);
        final second = find.byKey(const ValueKey('update-more-1.2.2'));
        await tester.ensureVisible(second);
        await tester.tap(second);
        await tester.pumpAndSettle();
        expect(find.text('Line A of 1.2.2'), findsOneWidget);
        expect(find.text('Line A of 1.2.3'), findsNothing);
        expect(find.text('Line A of 1.2.1'), findsNothing);
        final third = find.byKey(const ValueKey('update-more-1.2.1'));
        await tester.ensureVisible(third);
        await tester.tap(third);
        await tester.pumpAndSettle();
        // Both are open now, each under its own row.
        expect(find.text('Line A of 1.2.2'), findsOneWidget);
        expect(find.text('Line A of 1.2.1'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Line A of 1.2.2')).dy,
          lessThan(tester.getTopLeft(find.text('Also included in 1.2.1')).dy),
        );
        // Yes is still in reach, under all of it.
        await fit.reachable(tester, find.byKey(yes), screen, 'Update now');
      });

      testWidgets('a skipped version that says nothing has no row; with '
          'nothing new in the newest, the skipped rows stand alone', (
        tester,
      ) async {
        await pump(tester, phone: phone, screen: screen);
        updater.show(
          view(
            UpdateStage.offered,
            earlier: [...skippedVersions(1), const VersionNews('1.2.0.1', {})],
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('What’s new'), findsNothing);
        expect(find.text('Also included in 1.2.1'), findsOneWidget);
        expect(find.textContaining('1.2.0.1'), findsNothing);
      });

      testWidgets('Update now is yes; Later and the cross are no', (
        tester,
      ) async {
        await pump(tester, phone: phone, screen: screen);
        updater.show(view(UpdateStage.offered, news: news));
        await tester.pumpAndSettle();
        await tester.pump(kPopupSettle);
        await tester.tap(find.byKey(yes));
        expect(updater.calls, ['accept']);
        await tester.ensureVisible(find.byKey(later));
        await tester.tap(find.byKey(later));
        expect(updater.calls, ['accept', 'dismiss']);
        await tester.ensureVisible(find.byKey(cross));
        await tester.tap(find.byKey(cross));
        expect(updater.calls, ['accept', 'dismiss', 'dismiss']);
        // The arrow of the bar too.
        await tester.tap(inPopup(find.byType(BarButton)));
        expect(updater.calls, ['accept', 'dismiss', 'dismiss', 'dismiss']);
      });

      testWidgets('it opens by itself: a tap that was on its way to what '
          'stood there a moment ago does nothing', (tester) async {
        await pump(tester, phone: phone, screen: screen);
        updater.show(view(UpdateStage.offered));
        await tester.pumpAndSettle();
        for (final key in [yes, later, cross]) {
          await tester.tap(find.byKey(key));
        }
        await tester.tap(inPopup(find.byType(BarButton)));
        expect(updater.calls, isEmpty);
        await tester.pump(kPopupSettle);
        await tester.tap(find.byKey(later));
        expect(updater.calls, ['dismiss']);
      });

      testWidgets('lists what is new in the language of the app, and in '
          'English where the version has none in it', (tester) async {
        app.current = app.current.copyWith(language: 'ru');
        await pump(tester, phone: phone, screen: screen);
        updater.show(
          view(UpdateStage.offered, news: news, earlier: skippedVersions(1)),
        );
        await tester.pumpAndSettle();
        expect(find.text('Доступно обновление'), findsOneWidget);
        expect(find.text('Что нового в 1.3.0'), findsOneWidget);
        expect(lines(tester, news['ru']!), news['ru']);
        expect(find.text(news['en']!.first), findsNothing);
        updater.show(null);
        await tester.pumpAndSettle();
        app.current = app.current.copyWith(language: 'sr');
        app.notifyListeners();
        updater.show(view(UpdateStage.offered, news: news));
        await tester.pumpAndSettle();
        expect(find.text('Šta je novo u 1.3.0'), findsOneWidget);
        expect(lines(tester, news['en']!), news['en']);
      });

      testWidgets('where the app can\'t install by itself, yes is Open '
          'download page, and it says what to do there', (tester) async {
        updater.dispose();
        updater = FakeUpdater(canInstall: false);
        await pump(tester, phone: phone, screen: screen);
        updater.show(view(UpdateStage.offered, news: news));
        await tester.pumpAndSettle();
        expect(
          find.widgetWithText(TxButton, 'Open download page'),
          findsOneWidget,
        );
        expect(find.text('Update now'), findsNothing);
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('update-replace')))
              .data,
          'The download page opens in your browser. Replace the app in '
          'Applications, then open File Syncer again.',
        );
        // Under what is new, over the button.
        expect(
          tester.getTopLeft(find.byKey(const ValueKey('update-replace'))).dy,
          greaterThan(tester.getTopLeft(find.text(news['en']!.last)).dy),
        );
        await tester.pump(kPopupSettle);
        await tester.ensureVisible(find.byKey(yes));
        await tester.tap(find.byKey(yes));
        expect(updater.calls, ['accept']);
      });

      testWidgets('while the file comes, shows how far it is, and Cancel '
          'stops it; the list of news is gone', (tester) async {
        await pump(tester, phone: phone, screen: screen);
        updater.show(
          view(UpdateStage.downloading, received: 5628389, news: news),
        );
        await tester.pumpAndSettle();
        expect(find.text('Updating File Syncer'), findsOneWidget);
        expect(find.text('File Syncer 1.2.0 → 1.3.0'), findsOneWidget);
        expect(find.textContaining('What’s new'), findsNothing);
        final bar = tester.widget<TransferBar>(
          inPopup(find.byType(TransferBar)),
        );
        expect(bar.fraction, closeTo(0.5, 0.001));
        expect(find.text('50% · 5.6 MB of 11.3 MB'), findsOneWidget);
        expect(find.byKey(yes), findsNothing);
        await tester.pump(kPopupSettle);
        await tester.tap(find.byKey(const ValueKey('update-cancel')));
        expect(updater.calls, ['dismiss']);
      });

      testWidgets('while it waits for a transfer, says so, and can be '
          'cancelled', (tester) async {
        await pump(tester, phone: phone, screen: screen);
        updater.show(view(UpdateStage.waiting));
        await tester.pumpAndSettle();
        expect(find.text(en.updateWaiting), findsOneWidget);
        await tester.pump(kPopupSettle);
        await tester.tap(find.byKey(const ValueKey('update-cancel')));
        expect(updater.calls, ['dismiss']);
      });

      testWidgets('once the file is handed over: "Ready to install", what '
          'comes next, and Close', (tester) async {
        await pump(tester, phone: phone, screen: screen);
        updater.show(view(UpdateStage.installing));
        await tester.pumpAndSettle();
        expect(find.text('Ready to install'), findsOneWidget);
        expect(find.text(en.updateInstalling), findsOneWidget);
        expect(find.widgetWithText(TxButton, 'Close'), findsOneWidget);
        expect(find.byKey(const ValueKey('update-cancel')), findsNothing);
      });

      testWidgets('when it did not work, says so in the colour of a '
          'failure, with Close', (tester) async {
        await pump(tester, phone: phone, screen: screen);
        updater.show(view(UpdateStage.failed));
        await tester.pumpAndSettle();
        expect(find.text('File Syncer was not updated'), findsOneWidget);
        expect(find.text('Updating File Syncer'), findsNothing);
        final said = tester.widget<Text>(find.text(en.updateFailed));
        final context = tester.element(find.byType(UpdatePopup));
        expect(said.style!.color, Palette.of(context).danger);
        expect(find.widgetWithText(TxButton, 'Close'), findsOneWidget);
      });

      testWidgets('after an update: "You\'re up to date" with the version '
          'that runs, and Done', (tester) async {
        await pump(tester, phone: phone, screen: screen);
        updater.show(
          const UpdateView(stage: UpdateStage.updated, version: '1.3.0'),
        );
        await tester.pumpAndSettle();
        expect(find.text('You’re up to date'), findsOneWidget);
        expect(find.text('File Syncer 1.3.0 is installed.'), findsOneWidget);
        expect(find.textContaining('→'), findsNothing);
        await tester.pump(kPopupSettle);
        await tester.tap(find.widgetWithText(TxButton, 'Done'));
        expect(updater.calls, ['dismiss']);
        expect(ru.upToDateTitle, 'Приложение обновлено');
        expect(
          sr.versionInstalled('1.3.0'),
          'File Syncer 1.3.0 je instaliran.',
        );
      });

      testWidgets('the buttons that take the place of others wait a moment '
          'too', (tester) async {
        await pump(tester, phone: phone, screen: screen);
        updater.show(view(UpdateStage.offered));
        await tester.pumpAndSettle();
        await tester.pump(kPopupSettle);
        updater.show(view(UpdateStage.downloading));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('update-cancel')));
        expect(updater.calls, isEmpty);
        await tester.pump(kPopupSettle);
        await tester.tap(find.byKey(const ValueKey('update-cancel')));
        expect(updater.calls, ['dismiss']);
      });

      testWidgets('goes when there is nothing more to show', (tester) async {
        await pump(tester, phone: phone, screen: screen);
        updater.show(view(UpdateStage.offered));
        await tester.pumpAndSettle();
        updater.show(null);
        await tester.pumpAndSettle();
        expect(find.byType(UpdatePopup), findsNothing);
        expect(find.text('home').hitTestable(), findsOneWidget);
      });

      for (final lang in Lang.values) {
        testWidgets('in "${lang.code}" with the text twice as large: every '
            'stage fits, with as much as versions may say and three skipped '
            'ones open, and its buttons can be hit', (tester) async {
          app.current = app.current.copyWith(language: lang.code);
          tester.platformDispatcher.textScaleFactorTestValue = 2.0;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          for (final canInstall in [true, false]) {
            if (!canInstall) {
              updater.show(null);
              await tester.pumpAndSettle();
              updater.dispose();
              updater = FakeUpdater(canInstall: false);
            }
            await pump(tester, phone: phone, screen: screen, wordFont: true);
            for (final stage in UpdateStage.values) {
              updater.show(
                view(
                  stage,
                  received: 5000000,
                  news: most(),
                  earlier: [
                    for (var i = 3; i >= 1; i--) VersionNews('1.2.$i', most()),
                  ],
                ),
              );
              await tester.pumpAndSettle();
              await tester.pump(kPopupSettle);
              final what = '$where ${lang.code} $stage $canInstall';
              if (stage == UpdateStage.offered) {
                for (final number in ['1.2.3', '1.2.2', '1.2.1']) {
                  final row = find.byKey(ValueKey('update-more-$number'));
                  await tester.ensureVisible(row);
                  await tester.tap(row);
                  await tester.pumpAndSettle();
                }
              }
              expect(tester.takeException(), isNull, reason: what);
              fit.wordsWhole(tester, what);
              fit.whole(
                tester,
                find.byKey(const ValueKey('update-title')),
                '$what: the heading',
              );
              final buttons = inPopup(find.byType(TxButton));
              expect(buttons, findsWidgets, reason: what);
              for (final e in buttons.evaluate()) {
                await fit.reachable(
                  tester,
                  find.byWidget(e.widget),
                  screen,
                  what,
                );
              }
              if (stage == UpdateStage.offered) {
                await fit.reachable(tester, find.byKey(cross), screen, what);
              }
            }
          }
        });
      }

      testWidgets('in the dark too', (tester) async {
        await pump(
          tester,
          phone: phone,
          screen: screen,
          brightness: Brightness.dark,
        );
        for (final stage in UpdateStage.values) {
          updater.show(view(stage, news: news, earlier: skippedVersions(2)));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$stage');
        }
      });
    });
  }

  testWidgets('Escape puts the offer away in a computer\'s window', (
    tester,
  ) async {
    await pump(tester, phone: false);
    updater.show(view(UpdateStage.offered));
    await tester.pumpAndSettle();
    await tester.pump(kPopupSettle);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(updater.calls, ['dismiss']);
  });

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

  testWidgets('the page on a small phone, in every language and at every '
      'stage: nothing runs over', (tester) async {
    for (final lang in Lang.values) {
      app.current = app.current.copyWith(language: lang.code);
      await pump(tester, screen: const Size(320, 568));
      for (final stage in UpdateStage.values) {
        updater.show(view(stage, received: 5000000, news: most()));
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
      // The update rows are in App, on the Settings page.
      await tester.tap(find.byKey(const ValueKey('bar-settings')));
      await tester.pumpAndSettle();
      await tester.tap(appTab);
      await tester.pumpAndSettle();
    }

    Future<void> click(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pump();
      await tester.tap(finder);
      await tester.pump();
    }

    testWidgets('App names the version, with the link that looks for '
        'updates and the switch for the daily check', (tester) async {
      await pumpWindow(tester);
      expect(find.text('Version 1.2.0'), findsOneWidget);
      await click(tester, checkNow);
      expect(updater.calls, ['checkNow']);
      expect(tester.widget<PrefsSwitch>(auto).value, isTrue);
      await click(tester, auto);
      expect(app.calls, contains('setAutoUpdate false'));
      expect(tester.widget<PrefsSwitch>(auto).value, isFalse);
    });

    testWidgets('while it checks a line under the card says so and the link '
        'is off', (tester) async {
      await pumpWindow(tester);
      updater.say(UpdateNote.checking);
      await tester.pump();
      expect(find.text(app.strings.checkingForUpdate), findsOneWidget);
      expect(tester.widget<PrefsLink>(checkNow).onPressed, isNull);
    });

    testWidgets('after a check the line says what came of it, in the '
        'danger colour where the check failed, and the link is on again', (
      tester,
    ) async {
      await pumpWindow(tester);
      final p = Palette.of(tester.element(auto));
      for (final (note, words, color) in [
        (UpdateNote.latest, app.strings.upToDate, p.muted),
        (UpdateNote.cantCheck, app.strings.cantCheckUpdate, p.danger),
      ]) {
        updater.say(note);
        await tester.pump();
        expect(find.text(words), findsOneWidget);
        expect(tester.widget<Text>(find.text(words)).style!.color, color);
        expect(
          tester.getTopLeft(find.text(words)).dy,
          greaterThan(tester.getBottomLeft(auto).dy),
        );
        expect(tester.widget<PrefsLink>(checkNow).onPressed, isNotNull);
      }
      updater.say(UpdateNote.none);
      await tester.pump();
      expect(find.byKey(const ValueKey('status-note')), findsNothing);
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
      expect(find.text('Version 1.2.0'), findsNothing);
      expect(checkNow, findsNothing);
      expect(auto, findsNothing);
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
      await tester.tap(appTab);
      await tester.pump();
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pump();
      await tester.tap(finder);
      await tester.pump();
    }

    testWidgets('App names the version; the link beside it looks for an '
        'update now', (tester) async {
      await pumpSettings(tester);
      expect(find.text('Version 1.2.0'), findsOneWidget);
      await tap(tester, checkNow);
      expect(updater.calls, ['checkNow']);
    });

    testWidgets('a line under the card says what the check is doing and '
        'what came of it', (tester) async {
      await pumpSettings(tester);
      expect(find.byKey(const ValueKey('status-note')), findsNothing);
      updater.say(UpdateNote.checking);
      await tester.pump();
      expect(find.text('Checking…'), findsOneWidget);
      expect(tester.widget<PrefsLink>(checkNow).onPressed, isNull);
      updater.say(UpdateNote.latest);
      await tester.pump();
      expect(find.text('You have the latest version'), findsOneWidget);
      updater.say(UpdateNote.cantCheck);
      await tester.pump();
      expect(find.text('Can’t check right now'), findsOneWidget);
    });

    testWidgets('the switch for the daily check is saved', (tester) async {
      await pumpSettings(tester);
      expect(tester.widget<PrefsSwitch>(auto).value, isTrue);
      await tap(tester, auto);
      expect(app.calls, ['setAutoUpdate false']);
      expect(tester.widget<PrefsSwitch>(auto).value, isFalse);
    });

    testWidgets('without an updater (an iPhone, an iPad) the page has no '
        'such rows', (tester) async {
      await pumpSettings(tester, withUpdater: false);
      expect(find.text('Version 1.2.0'), findsNothing);
      expect(checkNow, findsNothing);
      expect(auto, findsNothing);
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

      testWidgets('the pop-up of an update can be swiped back from, once '
          'it has settled: that is Later', (tester) async {
        await pumpHome(tester);
        updater.show(view(UpdateStage.offered));
        await tester.pumpAndSettle();
        ModalRoute<Object?> route() =>
            ModalRoute.of(tester.element(find.byType(UpdatePopup)))!;
        expect(route().popGestureEnabled, isFalse);
        await tester.pump(kPopupSettle);
        await tester.pump();
        expect(route().popGestureEnabled, isTrue);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(updater.calls, contains('dismiss'));
        expect(find.byType(UpdatePopup), findsNothing);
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
        await tester.tap(appTab);
        await tester.pump();
        expect(checkNow, findsOneWidget);
        expect(auto, findsOneWidget);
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
