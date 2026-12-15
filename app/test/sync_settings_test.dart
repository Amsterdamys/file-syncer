import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/settings_page.dart';
import 'package:screensync/src/sync_incoming_pages.dart';
import 'package:screensync/src/sync_manager.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'sync_fakes.dart';

Finder key(String name) => find.byKey(ValueKey(name));

/// The two rows of the settings that lead to auto-sync: **Auto-sync
/// folders** on Setup, **Incoming folders** on Receiving.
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
    void Function(SyncBench bench)? before,
  }) async {
    final bench = SyncBench(system, lang: lang);
    before?.call(bench);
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

  group('Setup', () {
    for (final system in On.values) {
      testWidgets('on ${system.name} the order is: Connect your devices '
          'with its two cards and Missing a device?, this device, Device '
          'type, Auto-sync folders, and last Encryption & recovery', (
        tester,
      ) async {
        final bench = await settings(tester, system);
        // The check of the connection, as a device with the tools has it.
        final order = [
          find.text('Connect your devices'),
          key('setup-add'),
          key('setup-join'),
          if (bench.send.connection != null) key('setup-missing'),
          key('setup-name'),
          key('setup-type'),
          key('setup-sync'),
          key('setup-recovery'),
        ];
        for (final part in order) {
          expect(part, findsOneWidget);
        }
        for (var i = 1; i < order.length; i++) {
          // The two cards stand side by side in a wide window.
          if (order[i] == order[2] && !bench.phone) continue;
          expect(
            tester.getTopLeft(order[i]).dy,
            greaterThanOrEqualTo(tester.getBottomLeft(order[i - 1]).dy),
            reason: 'part $i on ${system.name}',
          );
        }
        // Nothing stands over the heading but the tabs.
        expect(
          tester.getTopLeft(order.first).dy,
          lessThan(tester.getTopLeft(key('setup-name')).dy),
        );
      });
    }

    testWidgets('the row stands under Device type; the first time it '
        'opens the editor', (tester) async {
      await settings(tester, On.android);
      expect(find.text('Auto-sync folders'), findsOneWidget);
      expect(
        find.text('Copy new files to your devices automatically.'),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(key('setup-sync')).dy,
        greaterThan(tester.getBottomLeft(key('setup-type')).dy),
      );
      await tap(tester, key('setup-sync'));
      expect(key('sync-review'), findsOneWidget);
    });

    testWidgets('with folders it says how many and how they stand, and '
        'opens the list', (tester) async {
      final bench = await settings(
        tester,
        On.mac,
        before: (bench) => bench.manager.shown = [
          ruleView(),
          ruleView(id: ruleB, name: 'Projects'),
        ],
      );
      expect(find.text('2 folders · Active'), findsOneWidget);
      bench.manager.show([
        ruleView(),
        ruleView(
          id: ruleB,
          name: 'Projects',
          state: SyncRuleState.sourceNoAccess,
          destinations: [dest(macbook, state: SyncDestState.sourceLost)],
        ),
      ]);
      await tester.pump();
      expect(find.text('2 folders · Needs attention'), findsOneWidget);
      await tap(tester, key('setup-sync'));
      expect(key('sync-add'), findsOneWidget);
    });

    testWidgets('an iPhone or iPad says in one line that it receives and '
        'cannot be a source, and opens no editor', (tester) async {
      await settings(tester, On.iphone);
      expect(find.text('Auto-sync folders'), findsOneWidget);
      expect(find.textContaining('cannot be a source'), findsOneWidget);
      await tester.tap(key('setup-sync'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(key('sync-review'), findsNothing);
      expect(key('sync-add'), findsNothing);
    });
  });

  group('Receiving', () {
    testWidgets('Incoming folders stands under Auto-sync and opens the '
        'list', (tester) async {
      await settings(tester, On.iphone);
      await tap(tester, find.text('Receiving'));
      expect(find.text('Auto-sync'), findsOneWidget);
      expect(find.text('Incoming folders'), findsOneWidget);
      expect(
        find.text('Choose what happens after files arrive.'),
        findsOneWidget,
      );
      await tap(tester, key('receiving-incoming'));
      expect(find.byType(IncomingFoldersPage), findsOneWidget);
    });

    testWidgets('a request that waits is said on the row', (tester) async {
      final bench = await settings(tester, On.mac);
      await tap(tester, find.text('Receiving'));
      asks(bench.incoming);
      await tester.pump();
      expect(find.text('1 request waiting'), findsOneWidget);
      await tap(tester, key('receiving-incoming'));
      expect(find.text('Requests'), findsOneWidget);
    });
  });

  group('the rows hold, small and large, in three languages', () {
    for (final lang in ['en', 'ru', 'sr']) {
      for (final (system, size, scale) in [
        (On.android, smallPhone, 2.0),
        (On.iphone, smallPhone, 2.0),
        (On.mac, deskSize, 1.0),
        (On.windows, smallDesk, 2.0),
      ]) {
        for (final brightness in Brightness.values) {
          testWidgets('$lang on ${system.name} at ${size.width.round()} '
              '×$scale ${brightness.name}', (tester) async {
            final bench = await settings(
              tester,
              system,
              lang: lang,
              size: size,
              scale: scale,
              brightness: brightness,
              wordFont: true,
              before: (bench) => bench.manager.shown = [ruleView()],
            );
            final what = '$lang ${system.name}';
            fit.wordsWhole(tester, what, names: const ['Screenshots']);
            if (system != On.iphone) {
              await fit.reachable(tester, key('setup-sync'), size, what);
            }
            await tap(tester, find.text(bench.app.strings.tabReceiving));
            asks(bench.incoming);
            await tester.pump();
            fit.wordsWhole(tester, what, names: const ['Screenshots']);
            await fit.reachable(tester, key('receiving-incoming'), size, what);
          });
        }
      }
    }
  });
}
