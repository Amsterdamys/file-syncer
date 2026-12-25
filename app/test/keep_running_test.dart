import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/home_panels.dart';
import 'package:screensync/src/keep_running.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/settings.dart';

import 'fit.dart' as fit;
import 'sync_fakes.dart';

/// What a HONOR phone's owner is told: the phone ends File Syncer in the
/// background until a switch in its settings is changed (2026-12-23).
void main() {
  setUpAll(fit.loadWordFont);

  SyncBench bench({String lang = 'en'}) {
    final bench = SyncBench(On.android, lang: lang);
    bench.app.stopsApps = true;
    bench.send.rows = const [
      DeviceChoice(
        SavedDevice(id: 'mac1', name: 'MacBook Pro'),
        found: true,
        chosen: true,
      ),
    ];
    return bench;
  }

  testWidgets('the panel on Home opens the steps, and does not come back', (
    tester,
  ) async {
    final b = bench();
    await b.pump(
      tester,
      Scaffold(
        body: HomePanels(app: b.app, send: b.send, hints: false),
      ),
    );
    await tester.tap(find.text('Keep File Syncer running'));
    await tester.pumpAndSettle();
    expect(find.byType(KeepRunningPage), findsOneWidget);
    expect(find.text('Open App launch'), findsOneWidget);
    expect(find.text('Find File Syncer'), findsOneWidget);
    expect(find.text('Leave all three switches on'), findsOneWidget);
    expect(b.app.calls, contains('sawKeepRunning'));
    await tester.tap(find.byKey(const ValueKey('keep-running-done')));
    await tester.pumpAndSettle();
    expect(find.byType(KeepRunningPage), findsNothing);
    expect(find.byKey(const ValueKey('panel-keep-running')), findsNothing);
  });

  for (final lang in ['en', 'ru', 'sr']) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('the page holds: $lang at 320 ×$scale', (tester) async {
        final b = bench(lang: lang);
        await b.pump(
          tester,
          KeepRunningPage(app: b.app),
          size: smallPhone,
          textScale: scale,
          wordFont: true,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        fit.wordsWhole(tester, '$lang ×$scale');
        expect(
          find.byKey(const ValueKey('keep-running-done')).hitTestable(),
          findsOneWidget,
        );
      });
    }
  }
}
