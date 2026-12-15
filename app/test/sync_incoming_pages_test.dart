import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/sync_arrival.dart';
import 'package:screensync/src/sync_incoming.dart';
import 'package:screensync/src/sync_incoming_pages.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'fit.dart' as fit;
import 'sync_fakes.dart';

Finder key(String name) => find.byKey(ValueKey(name));

/// The pages of what this device receives by itself: **Allow
/// auto-sync?**, **Incoming folders** and one folder's details, against
/// the real receiving side.
void main() {
  setUpAll(fit.loadWordFont);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.first);
    await tester.pump();
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  group('Allow auto-sync?', () {
    testWidgets('says who asks, for which folder, how much comes first, '
        'that subfolders come too, where it goes and what happens after', (
      tester,
    ) async {
      final bench = SyncBench(On.mac);
      asks(bench.incoming);
      await bench.pump(
        tester,
        AllowSyncPage(app: bench.app, sender: pixel.id, rule: ruleA),
      );
      expect(find.text('Allow auto-sync?'), findsOneWidget);
      expect(
        find.text('Pixel 8 wants to copy files to this device automatically.'),
        findsOneWidget,
      );
      expect(find.text('Screenshots on Pixel 8'), findsOneWidget);
      expect(
        find.text('42 files · 86.0 MB plus new files · Includes subfolders'),
        findsOneWidget,
      );
      expect(find.text('Save to'), findsOneWidget);
      expect(
        find.text('Documents / File Syncer / Screenshots'),
        findsOneWidget,
      );
      expect(find.text('After files arrive'), findsOneWidget);
      expect(find.textContaining('without asking each time'), findsOneWidget);
    });

    testWidgets('each system offers what it can do after files arrive', (
      tester,
    ) async {
      const offered = {
        On.mac: ['Notify me', 'Open folder', 'Save quietly'],
        On.windows: ['Show in app', 'Open folder', 'Save quietly'],
        On.android: ['Notify me', 'Save quietly'],
        On.iphone: ['Show in app', 'Save quietly'],
      };
      for (final MapEntry(key: system, value: labels) in offered.entries) {
        final bench = SyncBench(system);
        asks(bench.incoming);
        await bench.pump(
          tester,
          AllowSyncPage(app: bench.app, sender: pixel.id, rule: ruleA),
        );
        for (final label in [
          'Notify me',
          'Show in app',
          'Open folder',
          'Save quietly',
        ]) {
          expect(
            find.text(label),
            labels.contains(label) ? findsOneWidget : findsNothing,
            reason: '$label on $system',
          );
        }
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('Allow allows that folder, with the chosen response; the '
        'page goes', (tester) async {
      final bench = SyncBench(On.mac);
      asks(bench.incoming);
      await bench.pump(
        tester,
        Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) =>
                AllowSyncPage(app: bench.app, sender: pixel.id, rule: ruleA),
          ),
        ),
      );
      await tap(tester, key('after-open'));
      expect(
        find.text('Open the containing folder once after each batch.'),
        findsOneWidget,
      );
      await tap(tester, key('allow-yes'));
      final folder = bench.incoming.folders.single;
      expect(folder.state, SyncState.allowed);
      expect(folder.scope, SyncScope.all);
      expect(folder.after, AfterArrival.open);
      expect(folder.destination, '/Users/me/Documents/File Syncer/Screenshots');
      expect(bench.incoming.questions, isEmpty);
    });

    testWidgets('Decline declines it', (tester) async {
      final bench = SyncBench(On.android);
      asks(bench.incoming, from: macbook);
      await bench.pump(
        tester,
        AllowSyncPage(app: bench.app, sender: macbook.id, rule: ruleA),
      );
      expect(find.text('Saved in'), findsOneWidget);
      expect(find.text('Download / File Syncer / Screenshots'), findsOneWidget);
      await tap(tester, key('allow-no'));
      expect(bench.incoming.folders.single.state, SyncState.declined);
      expect(bench.incoming.questions, isEmpty);
    });

    testWidgets('leaving it answers nothing: the question waits in '
        'Incoming folders and is answered from there', (tester) async {
      final bench = SyncBench(On.android);
      asks(bench.incoming, from: macbook);
      await bench.pump(tester, IncomingFoldersPage(app: bench.app));
      expect(find.text('Requests'), findsOneWidget);
      await tap(tester, key('incoming-ask-$ruleA'));
      expect(find.text('Allow auto-sync?'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(bench.incoming.questions, hasLength(1));
      expect(bench.incoming.folders, isEmpty);
      await tap(tester, key('incoming-ask-$ruleA'));
      await tap(tester, key('allow-yes'));
      expect(bench.incoming.folders.single.state, SyncState.allowed);
      expect(bench.incoming.folders.single.after, AfterArrival.notify);
      // Back in the list, the folder is there by its sender.
      expect(find.text('From MacBook Pro'), findsOneWidget);
      expect(find.text('Requests'), findsNothing);
    });

    testWidgets('another folder can be chosen where the system has a '
        'chooser, not on an iPhone or iPad', (tester) async {
      final bench = SyncBench(On.mac);
      asks(bench.incoming);
      bench.app.fakeShell.nextFolder = '/Users/me/Pictures/From phone';
      await bench.pump(
        tester,
        AllowSyncPage(app: bench.app, sender: pixel.id, rule: ruleA),
      );
      await tap(tester, key('allow-change'));
      expect(find.text('Pictures / From phone'), findsOneWidget);
      await tap(tester, key('allow-yes'));
      expect(
        bench.incoming.folders.single.destination,
        '/Users/me/Pictures/From phone',
      );

      await tester.pumpWidget(const SizedBox());
      final pad = SyncBench(On.iphone);
      asks(pad.incoming);
      await pad.pump(
        tester,
        AllowSyncPage(app: pad.app, sender: pixel.id, rule: ruleA),
      );
      expect(key('allow-change'), findsNothing);
      expect(
        find.text('Files app › File Syncer › Screenshots'),
        findsOneWidget,
      );
    });

    testWidgets('a folder this device copies from is refused, and said', (
      tester,
    ) async {
      final bench = SyncBench(On.mac);
      bench.incoming.sources = () => ['/Users/me/Documents/File Syncer'];
      asks(bench.incoming);
      await bench.pump(
        tester,
        AllowSyncPage(app: bench.app, sender: pixel.id, rule: ruleA),
      );
      await tap(tester, key('allow-yes'));
      expect(bench.incoming.questions, hasLength(1));
      expect(find.textContaining('Choose another folder'), findsOneWidget);
    });

    testWidgets('the earlier files are a question of their own: a no '
        'leaves the new files allowed', (tester) async {
      final bench = SyncBench(On.android);
      asks(bench.incoming, from: macbook, scope: SyncScope.fresh, count: 0);
      bench.incoming.allow(macbook.id, ruleA);
      asks(bench.incoming, from: macbook);
      await bench.pump(
        tester,
        AllowSyncPage(app: bench.app, sender: macbook.id, rule: ruleA),
      );
      expect(find.text('Include earlier files?'), findsOneWidget);
      expect(
        find.text('MacBook Pro wants to copy earlier files once.'),
        findsOneWidget,
      );
      expect(find.text('New files keep syncing'), findsOneWidget);
      expect(find.text('After files arrive'), findsNothing);
      expect(find.text('Allow once'), findsOneWidget);
      await tap(tester, key('allow-no'));
      final folder = bench.incoming.folders.single;
      expect(folder.state, SyncState.allowed);
      expect(folder.scope, SyncScope.fresh);
    });
  });

  group('the question comes up by itself', () {
    Future<(SyncBench, GlobalKey<NavigatorState>)> host(
      WidgetTester tester,
      On system,
    ) async {
      final bench = SyncBench(system);
      final navigator = GlobalKey<NavigatorState>();
      await bench.pump(
        tester,
        SyncHost(
          app: bench.app,
          child: const Scaffold(body: Text('home')),
        ),
        navigator: navigator,
      );
      return (bench, navigator);
    }

    testWidgets('a new question opens its page, on a phone and in a '
        'computer\'s window; its buttons wait a moment', (tester) async {
      for (final system in [On.android, On.mac]) {
        final (bench, _) = await host(tester, system);
        asks(bench.incoming, from: macbook);
        await tester.pumpAndSettle();
        expect(find.text('Allow auto-sync?'), findsOneWidget);
        // A tap that was on its way to what stood there does nothing.
        await tester.tap(key('allow-yes'));
        await tester.pump();
        expect(bench.incoming.questions, hasLength(1));
        await tester.pump(const Duration(milliseconds: 700));
        await tap(tester, key('allow-yes'));
        expect(bench.incoming.folders.single.state, SyncState.allowed);
        expect(find.text('home'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('it never comes over a question about files sent by '
        'hand; it comes when that one is answered', (tester) async {
      final (bench, _) = await host(tester, On.mac);
      bench.app.askingNow = true;
      asks(bench.incoming);
      await tester.pumpAndSettle();
      expect(find.text('Allow auto-sync?'), findsNothing);
      expect(bench.incoming.questions, hasLength(1));
      bench.app
        ..askingNow = false
        ..notifyListeners();
      await tester.pumpAndSettle();
      expect(find.text('Allow auto-sync?'), findsOneWidget);
    });

    testWidgets('a second question waits for the first: one page at a '
        'time', (tester) async {
      final (bench, navigator) = await host(tester, On.mac);
      asks(bench.incoming);
      await tester.pumpAndSettle();
      asks(bench.incoming, from: ipad, rule: ruleB, folder: 'Notes');
      await tester.pumpAndSettle();
      expect(find.text('Screenshots on Pixel 8'), findsOneWidget);
      expect(find.text('Notes on iPad'), findsNothing);
      await tester.pump(const Duration(milliseconds: 700));
      await tap(tester, key('allow-no'));
      expect(find.text('Notes on iPad'), findsOneWidget);
      // Left without an answer, it does not come back by itself.
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      expect(find.text('Allow auto-sync?'), findsNothing);
      expect(bench.incoming.questions, hasLength(1));
    });

    testWidgets('a question its sender took back closes its page', (
      tester,
    ) async {
      final (bench, _) = await host(tester, On.android);
      asks(bench.incoming, from: macbook);
      await tester.pumpAndSettle();
      final book = bench.incoming.bookFor('tag')!;
      final ended = book.rule(macbook.id, ruleA)!.endedBySender();
      book.save(ended);
      bench.incoming.onEvent(SyncEnded(ended));
      await tester.pumpAndSettle();
      expect(find.text('Allow auto-sync?'), findsNothing);
      expect(find.text('home'), findsOneWidget);
    });
  });

  group('Incoming folders', () {
    testWidgets('with nothing asked yet, says where to set it up', (
      tester,
    ) async {
      final bench = SyncBench(On.iphone);
      await bench.pump(tester, IncomingFoldersPage(app: bench.app));
      expect(find.text('Incoming folders'), findsOneWidget);
      expect(find.textContaining('No device has asked'), findsOneWidget);
    });

    testWidgets('lists the folders by their sender, each with how it '
        'stands', (tester) async {
      final bench = SyncBench(On.mac);
      asks(bench.incoming);
      bench.incoming.allow(pixel.id, ruleA);
      asks(bench.incoming, rule: ruleB, folder: 'Camera');
      bench.incoming.decline(pixel.id, ruleB);
      asks(bench.incoming, from: ipad, folder: 'Notes');
      await bench.pump(tester, IncomingFoldersPage(app: bench.app));
      expect(find.text('From Pixel 8'), findsOneWidget);
      expect(find.text('Screenshots'), findsOneWidget);
      expect(find.text('Camera'), findsOneWidget);
      expect(find.text('Declined'), findsOneWidget);
      expect(find.text('Requests'), findsOneWidget);
      expect(find.text('Notes on iPad'), findsOneWidget);
    });
  });

  group('a folder\'s details', () {
    Future<SyncBench> open(
      WidgetTester tester,
      On system, {
      void Function(SyncBench bench)? then,
    }) async {
      final bench = SyncBench(system);
      asks(bench.incoming, from: system == On.mac ? pixel : macbook);
      final sender = system == On.mac ? pixel : macbook;
      bench.incoming.allow(sender.id, ruleA);
      then?.call(bench);
      await bench.pump(
        tester,
        Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => IncomingFolderPage(
              app: bench.app,
              sender: sender.id,
              rule: ruleA,
            ),
          ),
        ),
      );
      return bench;
    }

    void saved(SyncBench bench, Peer from, List<String> names) =>
        bench.incoming.onEvent(
          SyncBatchFinished(
            id: 'b',
            rule: ruleA,
            from: from,
            folder: Directory('/in'),
            names: names,
            already: 0,
          ),
        );

    testWidgets('shows the count, where files go and the response; a '
        'change of the response is for this folder alone', (tester) async {
      final bench = await open(
        tester,
        On.mac,
        then: (bench) => saved(bench, pixel, ['a.png', 'b.png']),
      );
      expect(find.text('From Pixel 8'), findsOneWidget);
      expect(find.text('2 files saved'), findsOneWidget);
      expect(
        find.text('Documents / File Syncer / Screenshots'),
        findsOneWidget,
      );
      expect(find.text('Only for this folder'), findsOneWidget);
      final showOnReceive = bench.app.settings.showOnReceive;
      final askFirst = bench.app.settings.askFirst;
      await tap(tester, key('after-quiet'));
      expect(bench.incoming.folders.single.after, AfterArrival.quiet);
      expect(bench.app.settings.showOnReceive, showOnReceive);
      expect(bench.app.settings.askFirst, askFirst);
      expect(bench.app.calls, isEmpty);
    });

    testWidgets('Show files shows the folder on a computer; an Android '
        'phone has no such thing to offer', (tester) async {
      final bench = await open(tester, On.mac);
      await tap(tester, key('incoming-show'));
      expect(
        bench.app.fakeShell.shown.single.$1,
        '/Users/me/Documents/File Syncer/Screenshots',
      );
      await tester.pumpWidget(const SizedBox());
      await open(tester, On.android);
      expect(key('incoming-show'), findsNothing);
    });

    testWidgets('the save location changes for future files', (tester) async {
      final bench = await open(tester, On.mac);
      bench.app.fakeShell.nextFolder = '/Users/me/Pictures/From phone';
      await tap(tester, key('incoming-change'));
      expect(
        bench.incoming.folders.single.destination,
        '/Users/me/Pictures/From phone',
      );
      expect(find.text('Pictures / From phone'), findsOneWidget);
    });

    testWidgets('Stop receiving asks first; Cancel leaves it, Stop '
        'receiving revokes it at once and keeps the files', (tester) async {
      final bench = await open(tester, On.android);
      await tap(tester, key('incoming-stop'));
      expect(find.text('Stop receiving?'), findsOneWidget);
      expect(find.text('Stop future copies from this folder'), findsOneWidget);
      await tap(tester, key('incoming-stop-cancel'));
      expect(bench.incoming.folders.single.state, SyncState.allowed);
      await tap(tester, key('incoming-stop'));
      await tap(tester, key('incoming-stop-confirm'));
      expect(bench.incoming.folders.single.state, SyncState.stopped);
      expect(find.text('Receiving stopped'), findsOneWidget);
      expect(key('incoming-stop'), findsNothing);
    });

    testWidgets('a declined request says so; one its sender ended can be '
        'taken off the list', (tester) async {
      final bench = SyncBench(On.android);
      asks(bench.incoming, from: macbook);
      bench.incoming.decline(macbook.id, ruleA);
      await bench.pump(
        tester,
        IncomingFolderPage(app: bench.app, sender: macbook.id, rule: ruleA),
      );
      expect(find.text('Request declined'), findsOneWidget);
      expect(
        find.text('No files from this folder will be copied.'),
        findsOneWidget,
      );
      expect(find.text('After files arrive'), findsNothing);

      final other = SyncBench(On.mac);
      asks(other.incoming);
      other.incoming.allow(pixel.id, ruleA);
      final book = other.incoming.bookFor('tag')!;
      final ended = book.rule(pixel.id, ruleA)!.endedBySender();
      book.save(ended);
      other.incoming.onEvent(SyncEnded(ended));
      await other.pump(
        tester,
        Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => IncomingFolderPage(
              app: other.app,
              sender: pixel.id,
              rule: ruleA,
            ),
          ),
        ),
      );
      expect(find.text('Pixel 8 stopped this auto-sync'), findsOneWidget);
      await tap(tester, key('incoming-dismiss'));
      expect(other.incoming.folders, isEmpty);
    });

    testWidgets('a folder that could not be written to says so, and a '
        'batch that arrives shows how far it is', (tester) async {
      final bench = await open(tester, On.mac);
      bench.incoming.onEvent(
        SyncFolderUnusable(ruleA, pixel, Directory('/in')),
      );
      await tester.pump();
      expect(find.text('Files could not be saved here'), findsOneWidget);
      bench.incoming.onEvent(
        SyncBatchStarted(
          id: 'b',
          rule: ruleA,
          from: pixel,
          count: 5,
          bytes: 5000,
          folder: Directory('/in'),
        ),
      );
      bench.incoming.onEvent(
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
      await tester.pump();
      expect(find.text('Receiving 2 of 5…'), findsOneWidget);
    });

    testWidgets('the line of a batch that was saved: Show shows the '
        'folder and the cross closes it', (tester) async {
      final bench = await open(tester, On.windows);
      bench.news.put(
        const SyncNotice(
          from: macbook,
          rule: ruleA,
          folderName: 'Screenshots',
          directory: r'C:\Users\me\Downloads\File Syncer\Screenshots',
          count: 3,
          shown: ['a.png'],
        ),
      );
      await tester.pump();
      expect(find.text('3 files saved'), findsOneWidget);
      expect(find.text('From MacBook Pro · Screenshots'), findsOneWidget);
      await tap(tester, key('sync-news-show'));
      expect(bench.app.fakeShell.shown.single.$2, ['a.png']);
      expect(bench.news.latest, isNull);
      bench.news.put(
        const SyncNotice(
          from: macbook,
          rule: ruleA,
          folderName: 'Screenshots',
          directory: '/x',
          count: 1,
          shown: [],
        ),
      );
      await tester.pump();
      await tap(tester, key('sync-news-close'));
      expect(bench.news.latest, isNull);
      expect(key('sync-news'), findsNothing);
    });
  });

  group('every page holds, small and large, light and dark, in three '
      'languages', () {
    const cases = [
      (On.android, smallPhone, 1.0),
      (On.android, phoneSize, 2.0),
      (On.iphone, smallPhone, 2.0),
      (On.mac, deskSize, 1.0),
      (On.windows, smallDesk, 2.0),
    ];

    Future<void> check(
      WidgetTester tester,
      String what,
      Size size,
      List<String> controls,
    ) async {
      expect(tester.takeException(), isNull, reason: what);
      fit.wordsWhole(tester, what);
      for (final control in controls) {
        await fit.reachable(tester, key(control), size, '$what: $control');
      }
    }

    for (final lang in ['en', 'ru', 'sr']) {
      for (final (system, size, scale) in cases) {
        for (final brightness in Brightness.values) {
          final name =
              '$lang on ${system.name} at ${size.width.round()} '
              '×$scale ${brightness.name}';
          testWidgets('the question, $name', (tester) async {
            final bench = SyncBench(system, lang: lang);
            asks(bench.incoming, from: macbook);
            await bench.pump(
              tester,
              AllowSyncPage(app: bench.app, sender: macbook.id, rule: ruleA),
              size: size,
              textScale: scale,
              brightness: brightness,
              wordFont: true,
            );
            await check(tester, 'allow $name', size, [
              'allow-yes',
              'allow-no',
              'after-notify',
              'after-quiet',
              if (!bench.phone) 'after-open',
              if (system != On.iphone) 'allow-change',
            ]);
          });

          testWidgets('the earlier files, $name', (tester) async {
            final bench = SyncBench(system, lang: lang);
            asks(bench.incoming, from: macbook, scope: SyncScope.fresh);
            bench.incoming.allow(macbook.id, ruleA);
            asks(bench.incoming, from: macbook);
            await bench.pump(
              tester,
              AllowSyncPage(app: bench.app, sender: macbook.id, rule: ruleA),
              size: size,
              textScale: scale,
              brightness: brightness,
              wordFont: true,
            );
            await check(tester, 'earlier $name', size, [
              'allow-yes',
              'allow-no',
            ]);
          });

          testWidgets('the list, $name', (tester) async {
            final bench = SyncBench(system, lang: lang);
            asks(bench.incoming, from: macbook);
            bench.incoming.allow(macbook.id, ruleA);
            asks(bench.incoming, from: macbook, rule: ruleB, folder: 'Camera');
            bench.incoming.decline(macbook.id, ruleB);
            asks(bench.incoming, from: ipad, folder: 'Notes');
            await bench.pump(
              tester,
              IncomingFoldersPage(app: bench.app),
              size: size,
              textScale: scale,
              brightness: brightness,
              wordFont: true,
            );
            await check(tester, 'list $name', size, [
              'incoming-ask-$ruleA',
              'incoming-$ruleA',
              'incoming-$ruleB',
            ]);
          });

          testWidgets('the details and the stop, $name', (tester) async {
            final bench = SyncBench(system, lang: lang);
            asks(bench.incoming, from: macbook);
            bench.incoming.allow(macbook.id, ruleA);
            bench.news.put(
              const SyncNotice(
                from: macbook,
                rule: ruleA,
                folderName: 'Screenshots',
                directory: '/x',
                count: 3,
                shown: [],
              ),
            );
            await bench.pump(
              tester,
              IncomingFolderPage(
                app: bench.app,
                sender: macbook.id,
                rule: ruleA,
              ),
              size: size,
              textScale: scale,
              brightness: brightness,
              wordFont: true,
            );
            await check(tester, 'details $name', size, [
              'after-notify',
              'after-quiet',
              'incoming-stop',
              'sync-news-close',
              if (system != On.android) 'incoming-show',
              if (system != On.android) 'sync-news-show',
              if (system != On.iphone) 'incoming-change',
            ]);
            await tap(tester, key('incoming-stop'));
            await check(tester, 'stop $name', size, [
              'incoming-stop-confirm',
              'incoming-stop-cancel',
            ]);
            // White words on the red that stops for good: readable.
            expect(
              wordsOnButton(tester, key('incoming-stop-confirm')),
              greaterThanOrEqualTo(4.5),
              reason: 'stop $name',
            );
          });
        }
      }
    }
  });

  test('the words of a system that refused notifications say where '
      'messages will be', () {
    expect(en.syncNoticesOffHint, contains('appear in File Syncer'));
  });
}
