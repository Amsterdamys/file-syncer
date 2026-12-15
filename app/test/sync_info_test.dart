import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/settings_page.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/sync_incoming_pages.dart';
import 'package:screensync/src/sync_pages.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'sync_fakes.dart';

Finder key(String name) => find.byKey(ValueKey(name));

/// What only the explanation for the device that has the folder says,
/// and what only the one for the device that receives says.
const sendingOnly = 'You choose a folder';
const receivingOnly = 'Another of your devices asks once';

/// The small "i" that says how auto-sync works: on the two rows of the
/// settings and in the bar of every page of auto-sync, and the
/// explanation it opens.
void main() {
  setUpAll(fit.loadWordFont);

  Future<SyncBench> settings(
    WidgetTester tester,
    On system, {
    String lang = 'en',
    Size? size,
    double scale = 1,
    Brightness brightness = Brightness.light,
    bool wordFont = false,
  }) async {
    final bench = SyncBench(system, lang: lang);
    await bench.pump(
      tester,
      Scaffold(
        body: SettingsBody(
          app: bench.app,
          send: bench.send,
          joiner: FakeJoiner(bench.app),
          home: homeOf(system),
          windows: system == On.windows,
        ),
      ),
      size: size,
      textScale: scale,
      brightness: brightness,
      wordFont: wordFont,
    );
    return bench;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.first);
    await tester.pump();
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  /// A page of auto-sync, alone on a navigator.
  Future<void> page(
    WidgetTester tester,
    SyncBench bench,
    Widget Function() build, {
    Size? size,
    double scale = 1,
    Brightness brightness = Brightness.light,
    bool wordFont = false,
  }) async {
    await bench.pump(
      tester,
      Navigator(
        onGenerateRoute: (_) =>
            MaterialPageRoute<void>(builder: (_) => build()),
      ),
      size: size,
      textScale: scale,
      brightness: brightness,
      wordFont: wordFont,
    );
    await tester.pumpAndSettle();
  }

  /// The pages of auto-sync by what their "i" explains.
  final pages =
      <String, (bool sending, Widget Function(SyncBench bench) build)>{
        'the list of folders': (
          true,
          (bench) {
            bench.manager.shown = [ruleView()];
            return SyncListPage(app: bench.app, send: bench.send);
          },
        ),
        'the editor': (
          true,
          (bench) => SyncEditorPage(app: bench.app, send: bench.send),
        ),
        'a folder\'s details': (
          true,
          (bench) {
            bench.manager.shown = [ruleView()];
            return SyncRulePage(app: bench.app, send: bench.send, rule: ruleA);
          },
        ),
        'Incoming folders': (
          false,
          (bench) => IncomingFoldersPage(app: bench.app),
        ),
        'an incoming folder\'s details': (
          false,
          (bench) {
            asks(bench.incoming);
            bench.incoming.allow(pixel.id, ruleA);
            return IncomingFolderPage(
              app: bench.app,
              sender: pixel.id,
              rule: ruleA,
            );
          },
        ),
        'Allow auto-sync?': (
          false,
          (bench) {
            asks(bench.incoming);
            return AllowSyncPage(app: bench.app, sender: pixel.id, rule: ruleA);
          },
        ),
      };

  void opened({required bool sending}) {
    expect(key('sync-how'), findsOneWidget);
    expect(
      find.descendant(
        of: key('sync-how'),
        matching: find.text('How auto-sync works'),
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining(sendingOnly),
      sending ? findsOneWidget : findsNothing,
    );
    expect(
      find.textContaining(receivingOnly),
      sending ? findsNothing : findsOneWidget,
    );
  }

  group('the rows of the settings', () {
    testWidgets('Auto-sync folders has the "i": it says how sending works, '
        'and Close closes it', (tester) async {
      await settings(tester, On.android);
      final info = key('setup-sync-info');
      expect(
        find.descendant(of: key('setup-sync'), matching: info),
        findsOneWidget,
      );
      expect(tester.getSize(info).shortestSide, greaterThanOrEqualTo(44));
      expect(find.byTooltip('How auto-sync works'), findsOneWidget);
      expect(find.bySemanticsLabel('How auto-sync works'), findsOneWidget);
      await tap(tester, info);
      opened(sending: true);
      expect(key('sync-review'), findsNothing);
      await tap(tester, key('sync-how-close'));
      expect(key('sync-how'), findsNothing);
      expect(find.text('Auto-sync folders'), findsOneWidget);
    });

    testWidgets('the rest of the row opens what it opened', (tester) async {
      await settings(tester, On.android);
      await tester.tap(find.text('Auto-sync folders'));
      await tester.pumpAndSettle();
      expect(key('sync-how'), findsNothing);
      expect(key('sync-review'), findsOneWidget);
    });

    testWidgets('on an iPhone, which only receives, the "i" of that row '
        'says how receiving works; the row itself opens nothing', (
      tester,
    ) async {
      await settings(tester, On.iphone);
      await tester.tap(find.text('Auto-sync folders'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(key('sync-how'), findsNothing);
      expect(key('sync-review'), findsNothing);
      await tap(tester, key('setup-sync-info'));
      opened(sending: false);
    });

    testWidgets('Incoming folders has the "i": it says how receiving '
        'works; the rest of the row opens the list', (tester) async {
      await settings(tester, On.mac);
      await tap(tester, find.text('Receiving'));
      final info = key('receiving-incoming-info');
      expect(
        find.descendant(of: key('receiving-incoming'), matching: info),
        findsOneWidget,
      );
      expect(tester.getSize(info).shortestSide, greaterThanOrEqualTo(44));
      await tap(tester, info);
      opened(sending: false);
      expect(find.byType(IncomingFoldersPage), findsNothing);
      await tap(tester, key('sync-how-close'));
      await tester.tap(find.text('Incoming folders'));
      await tester.pumpAndSettle();
      expect(find.byType(IncomingFoldersPage), findsOneWidget);
    });
  });

  group('the pages of auto-sync', () {
    for (final MapEntry(key: name, value: (sending, build)) in pages.entries) {
      for (final system in [On.android, On.mac]) {
        testWidgets('$name on ${system.name}: the "i" stands in the bar and '
            'says how ${sending ? 'sending' : 'receiving'} works', (
          tester,
        ) async {
          final bench = SyncBench(system);
          await page(tester, bench, () => build(bench));
          final info = key('sync-info');
          expect(info, findsOneWidget);
          expect(tester.getSize(info).shortestSide, greaterThanOrEqualTo(44));
          expect(find.byTooltip('How auto-sync works'), findsOneWidget);
          // In the bar, at its far end.
          expect(tester.getCenter(info).dy, lessThan(62));
          expect(
            tester.getCenter(info).dx,
            greaterThan(tester.view.physicalSize.width / 2),
          );
          await tap(tester, info);
          opened(sending: sending);
          await tap(tester, key('sync-how-close'));
          expect(key('sync-how'), findsNothing);
          expect(info, findsOneWidget);
        });
      }
    }
  });

  group('what it says is true of the device it is read on', () {
    String said(Strings s, {required bool phone}) =>
        s.syncHowReceiving(phone: phone).join('\n');

    test('only a computer can open the folder by itself', () {
      final mac = said(stringsOf(Lang.en), phone: false);
      final windows = said(stringsOf(Lang.en, windows: true), phone: false);
      final android = said(stringsOf(Lang.en), phone: true);
      final iphone = said(stringsOf(Lang.en, apple: 'iPhone'), phone: true);
      expect(mac, contains('the folder opens'));
      expect(windows, contains('the folder opens'));
      expect(android, isNot(contains('opens')));
      expect(iphone, isNot(contains('opens')));
    });

    test('a system notification is promised only where there is one', () {
      expect(said(stringsOf(Lang.en), phone: false), contains('notification'));
      expect(said(stringsOf(Lang.en), phone: true), contains('notification'));
      for (final s in [
        stringsOf(Lang.en, windows: true),
        stringsOf(Lang.en, apple: 'iPad'),
      ]) {
        final text = said(s, phone: s.apple != null);
        expect(text, isNot(contains('notification')));
        expect(text, contains('message in File Syncer'));
      }
    });

    test('an iPhone or iPad is not told it can choose another place', () {
      for (final apple in ['iPhone', 'iPad']) {
        final text = said(stringsOf(Lang.en, apple: apple), phone: true);
        expect(text, isNot(contains('another place')));
        expect(text, contains('Files'));
      }
      expect(said(stringsOf(Lang.en), phone: true), contains('another place'));
      expect(said(stringsOf(Lang.en), phone: false), contains('another place'));
    });

    test('each language has every point, and names the buttons as the '
        'pages do', () {
      for (final lang in Lang.values) {
        final s = stringsOf(lang);
        expect(s.syncHowSending, hasLength(7), reason: lang.code);
        expect(s.syncHowReceiving(phone: true), hasLength(6));
        expect(s.syncHowReceiving(phone: false), hasLength(6));
        final sending = s.syncHowSending.join('\n');
        for (final label in [
          s.syncAllowTitle,
          s.syncNewOnly,
          s.syncExistingAndNew,
        ]) {
          expect(sending, contains(label), reason: lang.code);
        }
        final receiving = s.syncHowReceiving(phone: false).join('\n');
        for (final label in [s.askMeFirst, s.syncAfterArrive]) {
          expect(receiving, contains(label), reason: lang.code);
        }
      }
    });
  });

  group('the explanation holds, small and large, light and dark, in three '
      'languages', () {
    const cases = [
      (On.android, smallPhone, 2.0),
      (On.iphone, smallPhone, 2.0),
      (On.mac, deskSize, 1.0),
      (On.windows, smallDesk, 2.0),
    ];

    double contrast(Color a, Color b) {
      final x = a.computeLuminance();
      final y = b.computeLuminance();
      return ((x > y ? x : y) + 0.05) / ((x > y ? y : x) + 0.05);
    }

    for (final lang in ['en', 'ru', 'sr']) {
      for (final (system, size, scale) in cases) {
        for (final brightness in Brightness.values) {
          final name =
              '$lang on ${system.name} at ${size.width.round()} '
              '×$scale ${brightness.name}';

          testWidgets('from the rows of the settings, $name', (tester) async {
            final bench = await settings(
              tester,
              system,
              lang: lang,
              size: size,
              scale: scale,
              brightness: brightness,
              wordFont: true,
            );
            final s = bench.app.strings;
            fit.wordsWhole(tester, 'setup $name');
            await fit.reachable(tester, key('setup-sync-info'), size, name);

            // The "i" can be seen on its row.
            final p = Palette.of(tester.element(key('setup-sync-info')));
            final icon = tester.widget<SymbolIcon>(
              find.descendant(
                of: key('setup-sync-info'),
                matching: find.byType(SymbolIcon),
              ),
            );
            expect(icon.symbol, Symbol.info);
            for (final ground in [p.surface, p.paper, p.bar]) {
              expect(
                contrast(icon.color!, ground),
                greaterThan(3),
                reason: name,
              );
            }

            await tap(tester, key('setup-sync-info'));
            expect(tester.takeException(), isNull, reason: name);
            expect(find.text(s.syncHowTitle), findsOneWidget);
            final points = system == On.iphone
                ? s.syncHowReceiving(phone: true)
                : s.syncHowSending;
            for (final point in points) {
              expect(find.text(point), findsOneWidget, reason: point);
            }
            fit.wordsWhole(tester, 'sending $name');
            await fit.reachable(tester, key('sync-how-close'), size, name);
            await tap(tester, key('sync-how-close'));

            await tap(tester, find.text(s.tabReceiving));
            fit.wordsWhole(tester, 'receiving row $name');
            await fit.reachable(
              tester,
              key('receiving-incoming-info'),
              size,
              name,
            );
            await tap(tester, key('receiving-incoming-info'));
            expect(tester.takeException(), isNull, reason: name);
            for (final point in s.syncHowReceiving(phone: bench.phone)) {
              expect(find.text(point), findsOneWidget, reason: point);
            }
            fit.wordsWhole(tester, 'receiving $name');
            await fit.reachable(tester, key('sync-how-close'), size, name);
            await tap(tester, key('sync-how-close'));
            expect(key('sync-how'), findsNothing);
          });

          testWidgets('the "i" in a page\'s bar, $name', (tester) async {
            for (final (sending, build) in pages.values) {
              if (sending && system == On.iphone) continue;
              final bench = SyncBench(system, lang: lang);
              await page(
                tester,
                bench,
                () => build(bench),
                size: size,
                scale: scale,
                brightness: brightness,
                wordFont: true,
              );
              expect(tester.takeException(), isNull, reason: name);
              fit.wordsWhole(tester, name, names: const ['Screenshots']);
              await fit.reachable(tester, key('sync-info'), size, name);
              await tester.pumpWidget(const SizedBox());
            }
          });
        }
      }
    }
  });
}
