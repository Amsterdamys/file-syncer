import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/prefs_parts.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/sync_parts.dart';

import 'fit.dart' as fit;
import 'review_samples.dart';
import 'sync_fakes.dart';

Finder key(String name) => find.byKey(ValueKey(name));

const shots = '/storage/emulated/0/Pictures/Screenshots';

/// **Auto-sync this folder** on the review of a list that is exactly one
/// whole folder: it opens the editor for that folder and those devices,
/// sends nothing, and Back returns to the list.
void main() {
  setUpAll(fit.loadWordFont);

  Future<SyncBench> review(
    WidgetTester tester,
    On system, {
    String? folder = shots,
    String lang = 'en',
    Size? size,
    double scale = 1,
    Brightness brightness = Brightness.light,
    bool wordFont = false,
  }) async {
    final bench = SyncBench(system, lang: lang);
    bench.send
      ..folderOfDraft = folder
      ..targetsOfDraft = [SavedDevice(id: macbook.id, name: macbook.name)];
    await bench.pump(
      tester,
      PopupHost(
        app: bench.app,
        send: bench.send,
        child: const Scaffold(body: Center(child: Text('home'))),
      ),
      size: size,
      textScale: scale,
      brightness: brightness,
      wordFont: wordFont,
    );
    bench.send.show(checkedReview([macOf()]));
    await tester.pumpAndSettle();
    return bench;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.first);
    await tester.pump();
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  for (final system in [On.android, On.mac, On.windows]) {
    testWidgets('on ${system.name} a list that is one whole folder offers '
        'it; the editor opens with that folder and those devices, nothing '
        'is sent, and Back returns to the list', (tester) async {
      final bench = await review(tester, system);
      expect(find.text('Auto-sync this folder'), findsOneWidget);
      // A quiet link under the lists, not a card of the files' weight;
      // what it is for is said to a pointer that rests on it.
      expect(tester.widget(key('review-auto-sync')), isA<PrefsLink>());
      expect(find.byType(SyncOpenRow), findsNothing);
      expect(
        find.byTooltip('Choose what to copy automatically.'),
        findsOneWidget,
      );
      await tap(tester, key('review-auto-sync'));
      expect(key('sync-review'), findsOneWidget);
      expect(bench.manager.calls, contains('measure $shots'));
      expect(find.text('MacBook Pro'), findsOneWidget);
      expect(bench.send.calls, isEmpty);
      expect(bench.send.sentFiles, isEmpty);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(key('sync-review'), findsNothing);
      expect(find.byType(SendPage), findsOneWidget);
      expect(key('review-send'), findsOneWidget);
      expect(bench.manager.created, isNull);
      expect(bench.send.calls, isEmpty);
    });
  }

  testWidgets('starting auto-sync from there makes the rule and does not '
      'send the list', (tester) async {
    final bench = await review(tester, On.android);
    await tap(tester, key('review-auto-sync'));
    await tap(tester, key('sync-review'));
    await tap(tester, key('sync-start'));
    expect(bench.manager.created!.path, shots);
    expect(bench.manager.created!.destinations.single.id, macbook.id);
    expect(bench.send.calls, isEmpty);
    expect(bench.send.sentFiles, isEmpty);
  });

  testWidgets('a list that is not one whole folder does not offer it', (
    tester,
  ) async {
    await review(tester, On.android, folder: null);
    expect(key('review-auto-sync'), findsNothing);
  });

  testWidgets('an iPhone or iPad, which cannot be a source, does not '
      'offer it', (tester) async {
    await review(tester, On.iphone);
    expect(key('review-auto-sync'), findsNothing);
  });

  for (final lang in ['en', 'ru', 'sr']) {
    for (final (system, size, scale) in [
      (On.android, smallPhone, 2.0),
      (On.mac, deskSize, 1.0),
      (On.windows, smallDesk, 2.0),
    ]) {
      for (final brightness in Brightness.values) {
        testWidgets('the row holds: $lang on ${system.name} at '
            '${size.width.round()} ×$scale ${brightness.name}', (tester) async {
          await review(
            tester,
            system,
            lang: lang,
            size: size,
            scale: scale,
            brightness: brightness,
            wordFont: true,
          );
          final row = find.descendant(
            of: key('review-auto-sync'),
            matching: find.byType(Text),
          );
          expect(row, findsOneWidget);
          for (final text in tester.widgetList<Text>(row)) {
            expect(text.data, isNotEmpty);
          }
          await fit.reachable(
            tester,
            key('review-auto-sync'),
            size,
            '$lang ${system.name}',
          );
        });
      }
    }
  }
}
