import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/home_panels.dart';
import 'package:screensync/src/sync_arrival.dart';
import 'package:screensync/src/sync_incoming_pages.dart';
import 'package:screensync/src/sync_manager.dart';
import 'package:screensync/src/sync_pages.dart';
import 'package:screensync/src/sync_parts.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'fit.dart' as fit;
import 'sync_fakes.dart';

Finder key(String name) => find.byKey(ValueKey(name));

const saved = SyncNotice(
  from: pixel,
  rule: ruleA,
  folderName: 'Screenshots',
  directory: '/in/Screenshots',
  count: 3,
  shown: ['a.png'],
);

const moving = SyncTransferView(
  rule: ruleA,
  folder: 'Screenshots',
  device: 'aaaaaaaaaaaaaa02',
  deviceName: 'MacBook Pro',
  progress: SyncProgressView(done: 1, count: 3, sent: 500, bytes: 1000),
);

/// What auto-sync puts among the panels of home: a question that waits,
/// a batch that is being copied or received, and a batch that was saved.
void main() {
  setUpAll(fit.loadWordFont);

  AutoSyncScope scopeOf(SyncBench bench) => AutoSyncScope(
    manager: bench.manager,
    incoming: bench.incoming,
    news: bench.news,
    child: const SizedBox(),
  );

  void receives(SyncBench bench) {
    asks(bench.incoming);
    bench.incoming.allow(pixel.id, ruleA);
    bench.incoming
      ..onEvent(
        SyncBatchStarted(
          id: 'b',
          rule: ruleA,
          from: pixel,
          count: 5,
          bytes: 5000,
          folder: Directory('/in'),
        ),
      )
      ..onEvent(
        SyncProgress(
          id: 'b',
          rule: ruleA,
          from: pixel,
          done: 2,
          count: 5,
          received: 2000,
          bytes: 5000,
        ),
      );
  }

  group('what the panels say', () {
    List<HomePanelView> panels(SyncBench bench) =>
        homePanelsOf(bench.app, bench.send, sync: SyncHome(scopeOf(bench)));

    test('nothing of auto-sync, no panel; and none without auto-sync', () {
      final bench = SyncBench(On.mac);
      expect(panels(bench), isEmpty);
      bench.news.put(saved);
      expect(homePanelsOf(bench.app, bench.send), isEmpty);
      expect(homePanelCount(bench.app, bench.send), 0);
      expect(homePanelCount(bench.app, bench.send, scopeOf(bench)), 1);
    });

    test('a question that waits: whose folder, and that it wants an '
        'answer', () {
      final bench = SyncBench(On.mac);
      asks(bench.incoming);
      final panel = panels(bench).single;
      expect(panel.id, 'sync-ask');
      expect(panel.title, '1 request waiting');
      expect(panel.meta, 'Screenshots on Pixel 8');
      expect(panel.tone, PanelTone.held);
    });

    test('a batch that is copied: the folder, the device, how far', () {
      final bench = SyncBench(On.android);
      bench.manager.moving = [moving];
      final panel = panels(bench).single;
      expect(panel.id, 'sync-copying');
      expect(panel.title, 'Copying Screenshots to MacBook Pro');
      expect(panel.meta, '1 of 3 files');
      expect(panel.fraction, 0.5);
      expect(panel.tone, PanelTone.outgoing);
    });

    test('a batch that arrives: the folder, the sender, how far', () {
      final bench = SyncBench(On.mac);
      receives(bench);
      final panel = panels(bench).single;
      expect(panel.id, 'sync-receiving');
      expect(panel.title, 'Receiving Screenshots from Pixel 8');
      expect(panel.meta, '2 of 5 files');
      expect(panel.fraction, 0.4);
      expect(panel.tone, PanelTone.incoming);
    });

    test('a batch that was saved: how many, from whom, which folder; no '
        'file is named', () {
      final bench = SyncBench(On.windows);
      bench.news.put(saved);
      final panel = panels(bench).single;
      expect(panel.id, 'sync-saved');
      expect(panel.title, '3 files saved');
      expect(panel.meta, 'From Pixel 8 · Screenshots');
      expect(panel.tone, PanelTone.good);
      expect('${panel.title}${panel.meta}', isNot(contains('a.png')));
    });

    test('the question stands before what only moves', () {
      final bench = SyncBench(On.mac);
      bench.manager.moving = [moving];
      bench.news.put(saved);
      asks(bench.incoming, rule: ruleB);
      expect(
        [for (final p in panels(bench)) p.id],
        ['sync-ask', 'sync-copying', 'sync-saved'],
      );
    });
  });

  group('what a tap opens', () {
    Future<SyncBench> home(
      WidgetTester tester,
      On system, {
      void Function(SyncBench bench)? before,
      String lang = 'en',
      Size? size,
      double scale = 1,
      Brightness brightness = Brightness.light,
      bool wordFont = false,
    }) async {
      final bench = SyncBench(system, lang: lang);
      before?.call(bench);
      await bench.pump(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: HomePanels(app: bench.app, send: bench.send),
            ),
          ),
        ),
        size: size,
        textScale: scale,
        brightness: brightness,
        wordFont: wordFont,
      );
      await tester.pumpAndSettle();
      return bench;
    }

    testWidgets('a batch that is copied opens its folder', (tester) async {
      await home(
        tester,
        On.android,
        before: (bench) => bench.manager
          ..shown = [ruleView()]
          ..moving = [moving],
      );
      await tester.tap(key('panel-sync-copying'));
      await tester.pumpAndSettle();
      expect(find.byType(SyncRulePage), findsOneWidget);
    });

    testWidgets('a question opens the question, which can be answered', (
      tester,
    ) async {
      final bench = await home(
        tester,
        On.mac,
        before: (bench) => asks(bench.incoming),
      );
      await tester.tap(key('panel-sync-ask'));
      await tester.pumpAndSettle();
      expect(find.byType(AllowSyncPage), findsOneWidget);
      await tester.tap(key('allow-no'));
      await tester.pumpAndSettle();
      expect(bench.incoming.questions, isEmpty);
      expect(key('panel-sync-ask'), findsNothing);
    });

    testWidgets('a batch that arrives opens the folder it belongs to', (
      tester,
    ) async {
      await home(tester, On.mac, before: receives);
      await tester.tap(key('panel-sync-receiving'));
      await tester.pumpAndSettle();
      expect(find.byType(IncomingFolderPage), findsOneWidget);
    });

    testWidgets('a batch that was saved shows its folder on a computer, '
        'once, and the panel is gone', (tester) async {
      final bench = await home(
        tester,
        On.windows,
        before: (bench) => bench.news.put(saved),
      );
      await tester.tap(key('panel-sync-saved'));
      await tester.pumpAndSettle();
      expect(bench.app.fakeShell.shown.single.$1, '/in/Screenshots');
      expect(bench.news.latest, isNull);
      expect(key('panel-sync-saved'), findsNothing);
    });

    testWidgets('on an Android phone, which cannot show a folder, it '
        'opens the folder\'s page', (tester) async {
      final bench = await home(
        tester,
        On.android,
        before: (bench) {
          asks(bench.incoming);
          bench.incoming.allow(pixel.id, ruleA);
          bench.news.put(saved);
        },
      );
      await tester.tap(key('panel-sync-saved'));
      await tester.pumpAndSettle();
      expect(bench.app.fakeShell.shown, isEmpty);
      expect(find.byType(IncomingFolderPage), findsOneWidget);
      expect(bench.news.latest, isNull);
    });

    for (final lang in ['en', 'ru', 'sr']) {
      for (final (system, size, scale) in [
        (On.android, smallPhone, 2.0),
        (On.mac, deskSize, 1.0),
        (On.windows, smallDesk, 2.0),
      ]) {
        for (final brightness in Brightness.values) {
          testWidgets('the panels hold: $lang on ${system.name} at '
              '${size.width.round()} ×$scale ${brightness.name}', (
            tester,
          ) async {
            for (final fill in <void Function(SyncBench)>[
              (bench) {
                asks(bench.incoming);
                bench.manager.moving = [moving];
              },
              (bench) {
                receives(bench);
                bench.news.put(saved);
              },
            ]) {
              await home(
                tester,
                system,
                before: fill,
                lang: lang,
                size: size,
                scale: scale,
                brightness: brightness,
                wordFont: true,
              );
              expect(tester.takeException(), isNull);
              fit.wordsWhole(
                tester,
                '$lang ${system.name}',
                names: const ['Screenshots'],
              );
              await tester.pumpWidget(const SizedBox());
            }
          });
        }
      }
    }
  });
}
