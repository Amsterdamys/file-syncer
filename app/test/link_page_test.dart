import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/desk_home.dart';
import 'package:screensync/src/home_panels.dart';
import 'package:screensync/src/home_screen.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/link_page.dart';
import 'package:screensync/src/link_share.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/recent_files.dart';
import 'package:screensync/src/recent_page.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/shared_panel.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/tide_page.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/vpn.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'link_fakes.dart';
import 'transfer_samples.dart' show pumpHost;

const mac = SavedDevice(id: 'mac1', name: 'MacBook Pro');
const _home = LocalAddress('192.168.1.20', 'en0', NetKind.wifi);

/// Sharing by link as the user sees it: its page, the ways to it from Home
/// and the review, and what Home says of it.
void main() {
  setUpAll(fit.loadWordFont);

  late Directory folder;
  late FakeApp app;
  late FakeSend send;
  late FakeDoors doors;
  late LinkShare links;
  late List<LocalAddress> addresses;
  final en = stringsOf(Lang.en);

  setUp(() {
    folder = Directory.systemTemp.createTempSync('link_page');
    app = FakeApp();
    app.current = app.current.copyWith(
      name: 'Pixel 8',
      targets: const [mac],
      language: 'en',
    );
    send = FakeSend(app);
    doors = FakeDoors();
    addresses = [_home];
    links = app.links = LinkShare(
      app: app,
      page: () async => (page: '', policy: ''),
      open: doors.open,
      addresses: () async => addresses,
      now: () => DateTime(2026, 12, 19, 12, 5),
      lookEvery: const Duration(days: 1),
    );
  });

  tearDown(() {
    send.dispose();
    app.dispose();
    folder.deleteSync(recursive: true);
  });

  PickedFile put(String name, {int bytes = 1200000, String? inside}) {
    final file = File('${folder.path}/$name');
    final raf = file.openSync(mode: FileMode.write);
    raf.truncateSync(bytes);
    raf.closeSync();
    return PickedFile(file, folder: inside);
  }

  /// Files are looked at for real, which takes real time.
  Future<void> share(WidgetTester tester, List<PickedFile> files) async {
    await tester.runAsync(() => links.share(files));
    await tester.pumpAndSettle();
  }

  Future<void> tell(WidgetTester tester, LinkEvent event) async {
    doors.last.tell(event);
    await tester.pumpAndSettle();
  }

  Finder key(String name) => find.byKey(ValueKey(name));

  /// Lets files be looked at, until a link stands.
  Future<void> made(WidgetTester tester) async {
    bool done() => links.link != null && links.link!.stage != LinkStage.opening;
    for (var i = 0; i < 100 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    expect(done(), isTrue, reason: 'a link was made');
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// The timer that looks at the address was made inside the test, and has
  /// to be gone before it ends.
  Future<void> end(WidgetTester tester) async {
    links.stop();
    await tester.pumpAndSettle();
  }

  String stateShown(WidgetTester tester) =>
      tester.widget<CountLine>(find.byType(CountLine)).count;

  for (final desktop in [false, true]) {
    group(desktop ? 'on a computer' : 'on a phone', () {
      setUp(() => app.fakeShell.sharesText = !desktop);

      Future<void> host(WidgetTester tester) => pumpHost(
        tester,
        app,
        send,
        desktop: desktop,
        // High enough for the files under the link in any font.
        size: desktop ? const Size(810, 1000) : const Size(390, 1100),
      );

      testWidgets('the card of an open link leads with the code; the '
          'address stands under it, small and quiet, with its button to '
          'copy it', (tester) async {
        await host(tester);
        await share(tester, [put('Beach.jpg', bytes: 4200000)]);
        final code = tester.getRect(find.text(spaced(links.link!.code)));
        final until = tester.getRect(find.text('Works until 13:05'));
        final address = tester.getRect(key('link-address'));
        expect(address.top, greaterThan(code.bottom));
        expect(address.top, greaterThan(until.bottom));
        final style = tester.widget<Text>(key('link-address')).style!;
        final p = Palette.of(tester.element(key('link-address')));
        expect(style.fontSize, 13);
        expect(style.color, p.muted);
        expect(
          tester.getRect(key('link-copy')).center.dy,
          moreOrLessEquals(address.center.dy, epsilon: 2),
        );
      });

      testWidgets('an open link: the link and its code, until when, the '
          'files, and nobody yet', (tester) async {
        await host(tester);
        await share(tester, [
          put('Beach.jpg', bytes: 4200000),
          put('b.jpg', inside: 'Trip/day 1'),
        ]);
        expect(find.byType(LinkPage), findsOneWidget);
        expect(find.text('Share by link'), findsOneWidget);
        expect(
          tester.widget<Text>(key('link-address')).data,
          links.link!.address,
        );
        expect(find.text(spaced(links.link!.code)), findsOneWidget);
        expect(find.text('Works until 13:05'), findsOneWidget);
        expect(find.text('Beach.jpg'), findsOneWidget);
        expect(find.text('b.jpg'), findsOneWidget);
        expect(find.text('Trip/day 1'), findsOneWidget);
        expect(stateShown(tester), 'Nobody has opened it yet');
        expect(find.text('2 files · 5.4 MB'), findsOneWidget);
        expect(find.text(en.linkSameWifi), findsOneWidget);
      });

      testWidgets('the main button hands over the link with its code and '
          'what to do with them', (tester) async {
        await host(tester);
        await share(tester, [put('a.txt')]);
        await tester.tap(key('link-hand-over'));
        await tester.pumpAndSettle();
        final link = links.link!;
        final message =
            'Open this link on the same Wi-Fi before 13:05:\n'
            '${link.address}\n'
            'Code: ${spaced(link.code)}';
        if (desktop) {
          expect(app.fakeShell.copied, [message]);
          expect(key('link-copied'), findsOneWidget);
          expect(key('link-copy-both'), findsNothing);
        } else {
          expect(app.fakeShell.handedOver, [message]);
          expect(app.fakeShell.copied, isEmpty);
          // A phone can copy them as well.
          await tester.ensureVisible(key('link-copy-both'));
          await tester.tap(key('link-copy-both'));
          await tester.pumpAndSettle();
          expect(app.fakeShell.copied, [message]);
        }
      });

      testWidgets('the link alone can be copied', (tester) async {
        await host(tester);
        await share(tester, [put('a.txt')]);
        await tester.tap(key('link-copy'));
        await tester.pumpAndSettle();
        expect(app.fakeShell.copied, [links.link!.address]);
        expect(find.text(en.linkCopied), findsOneWidget);
      });

      testWidgets('it says what becomes of it', (tester) async {
        await host(tester);
        await share(tester, [
          put('Beach.jpg', bytes: 1000000),
          put('Sunset.mov', bytes: 3000000),
        ]);
        await tell(tester, const LinkWrongCode(4));
        expect(find.text(en.linkTriesLeft(4)), findsOneWidget);
        await tell(tester, const LinkOpened(1));
        expect(stateShown(tester), 'Opened, nothing downloaded yet');
        expect(find.text(en.linkSameWifi), findsNothing);
        await tell(tester, const LinkGiving(1, 1, 1290000));
        expect(stateShown(tester), 'Downloading · 43%');
        expect(
          tester.widget<TransferBar>(find.byType(TransferBar)).fraction,
          0.43,
        );
        expect(find.text('3.0 MB · Downloading'), findsOneWidget);
        await tell(tester, const LinkGiven(1, 1));
        expect(stateShown(tester), '1 of 2 downloaded');
        expect(key('file-good-1'), findsOneWidget);
        expect(key('file-good-0'), findsNothing);
        await tell(tester, const LinkGiving(1, 0, 10));
        await tell(tester, const LinkBroken(1, 0));
        expect(find.text('1.0 MB · ${en.linkFileBroken}'), findsOneWidget);
        await tell(tester, const LinkGiven(1, 0));
        expect(stateShown(tester), 'Downloaded');
        await tell(tester, const LinkFileGone(0));
        expect(find.text('1.0 MB · ${en.linkFileGone}'), findsOneWidget);
      });

      testWidgets('going back leaves it open; Stop sharing ends it', (
        tester,
      ) async {
        await host(tester);
        await share(tester, [put('a.txt')]);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(LinkPage), findsNothing);
        expect(find.text('home'), findsOneWidget);
        expect(links.link!.stage, LinkStage.open);
        links.show();
        await tester.pumpAndSettle();
        expect(find.byType(LinkPage), findsOneWidget);
        await tester.tap(key('link-stop'));
        await tester.pumpAndSettle();
        expect(find.byType(LinkPage), findsNothing);
        expect(links.link, isNull);
        expect(doors.last.closed, isTrue);
      });

      testWidgets('at its end it says why, and makes a new one', (
        tester,
      ) async {
        await host(tester);
        await share(tester, [put('a.txt')]);
        await tell(tester, const LinkWrongCode(0));
        await tell(tester, const LinkOver(LinkEnd.tooManyTries));
        expect(find.text('The link is closed'), findsOneWidget);
        expect(find.text(en.linkTooMany), findsOneWidget);
        expect(key('link-address'), findsNothing);
        final first = links.link;
        await tap(tester, key('link-again'));
        await made(tester);
        expect(links.link, isNot(same(first)));
        expect(key('link-address'), findsOneWidget);

        await tell(tester, const LinkGiving(1, 0, 600000));
        await tell(tester, const LinkOver(LinkEnd.expired));
        expect(find.text(en.linkHourOverGoing), findsOneWidget);
        expect(stateShown(tester), 'Downloading · 50%');
        expect(key('link-stop'), findsOneWidget);
        expect(key('link-again'), findsNothing);
        await tell(tester, const LinkGiven(1, 0));
        expect(find.text(en.linkHourOver), findsOneWidget);
        expect(stateShown(tester), 'Downloaded');
        await tester.tap(key('link-done'));
        await tester.pumpAndSettle();
        expect(find.byType(LinkPage), findsNothing);
        expect(links.link, isNull);
      });

      testWidgets('with no network it says so and tries again', (tester) async {
        addresses = [];
        await host(tester);
        await share(tester, [put('a.txt')]);
        expect(find.text(en.linkFailed), findsOneWidget);
        expect(find.text(en.linkNoNetwork), findsOneWidget);
        addresses = [_home];
        await tap(tester, key('link-again'));
        await made(tester);
        expect(key('link-address'), findsOneWidget);
        await end(tester);
      });

      testWidgets('another address, or no network, is said', (tester) async {
        await host(tester);
        await share(tester, [put('a.txt')]);
        await tester.tap(key('link-copy'));
        await tester.pumpAndSettle();
        expect(key('link-copied'), findsOneWidget);
        addresses = [const LocalAddress('192.168.1.77', 'en0', NetKind.wifi)];
        await links.backOnScreen();
        await tester.pumpAndSettle();
        expect(key('link-moved'), findsOneWidget);
        // What was copied is the link of before.
        expect(key('link-copied'), findsNothing);
        await tester.tap(key('link-copy'));
        await tester.pumpAndSettle();
        expect(key('link-moved'), findsNothing);
        addresses = [];
        await links.backOnScreen();
        await tester.pumpAndSettle();
        expect(key('link-offline'), findsOneWidget);
      });

      testWidgets('the review hands its files over: the link\'s page takes '
          'its place, with Home not seen in between', (tester) async {
        await host(tester);
        send.show(
          const SendView(
            targets: ['MacBook Pro'],
            phase: SendPhase.choosing,
            files: [FileView(name: 'a.txt', bytes: 10)],
          ),
        );
        await tester.pumpAndSettle();
        send.drafted = [put('a.txt')];
        await tester.ensureVisible(key('review-by-link'));
        await tester.pumpAndSettle();
        await tester.tap(key('review-by-link'));
        await tester.pump();
        expect(find.text('home'), findsNothing);
        expect(find.byType(LinkPage), findsOneWidget);
        await made(tester);
        expect(find.byType(SendPage), findsNothing);
        expect(links.link!.files.single.name, 'a.txt');
        expect(key('link-address'), findsOneWidget);
        expect(send.calls, contains('takeDraft'));
        await end(tester);
      });

      testWidgets('with a link open the review asks before it is closed', (
        tester,
      ) async {
        await host(tester);
        await share(tester, [put('first.txt')]);
        links.hide();
        send.show(
          const SendView(
            targets: ['MacBook Pro'],
            phase: SendPhase.choosing,
            files: [FileView(name: 'a.txt', bytes: 10)],
          ),
        );
        await tester.pumpAndSettle();
        send.drafted = [put('a.txt')];
        await tester.ensureVisible(key('review-by-link'));
        await tester.pumpAndSettle();
        await tester.tap(key('review-by-link'));
        await tester.pumpAndSettle();
        expect(find.text(en.linkReplaceTitle), findsOneWidget);
        await tester.tap(find.text('Cancel').last);
        await tester.pumpAndSettle();
        expect(links.link!.files.single.name, 'first.txt');
        expect(doors.last.closed, isFalse);
        expect(send.calls, isNot(contains('takeDraft')));

        await tester.ensureVisible(key('review-by-link'));
        await tester.pumpAndSettle();
        await tester.tap(key('review-by-link'));
        await tester.pumpAndSettle();
        await tap(tester, find.text(en.linkReplace));
        await made(tester);
        expect(links.link!.files.single.name, 'a.txt');
        expect(doors.all.first.closed, isTrue);
        expect(key('link-address'), findsOneWidget);
        await end(tester);
      });
    });
  }

  testWidgets('Escape on a computer leaves the page, and the link open', (
    tester,
  ) async {
    await pumpHost(tester, app, send, desktop: true);
    await share(tester, [put('a.txt')]);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(LinkPage), findsNothing);
    expect(links.isOpen, isTrue);
  });

  testWidgets('on a phone the page can be swiped back from: it goes, and '
      'the link stays open', (tester) async {
    await pumpHost(tester, app, send);
    await share(tester, [put('a.txt')]);
    final route = ModalRoute.of(tester.element(find.byType(LinkPage)))!;
    expect(route.popGestureEnabled, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(LinkPage), findsNothing);
    expect(links.isOpen, isTrue);
    expect(links.shown, isFalse);
  });

  for (final desktop in [false, true]) {
    testWidgets('the "i" in the bar explains it, on a '
        '${desktop ? 'computer' : 'phone'}: while the files are chosen and '
        'while the link is open', (tester) async {
      tester.view.physicalSize = desktop
          ? const Size(1012, 775)
          : const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpHost(tester, app, send, desktop: desktop);
      links.show();
      await tester.pumpAndSettle();
      Future<void> explained() async {
        final info = key('link-info');
        expect(tester.getCenter(info).dy, lessThan(62));
        await tester.tap(info);
        await tester.pumpAndSettle();
        for (final point in en.linkHow) {
          expect(find.text(point), findsOneWidget, reason: point);
        }
        // The letters of the tests are wide: the sheet scrolls here.
        await tester.ensureVisible(key('link-how-close'));
        await tester.pumpAndSettle();
        await tester.tap(key('link-how-close'));
        await tester.pumpAndSettle();
        expect(key('link-how'), findsNothing);
        expect(find.byType(LinkPage), findsOneWidget);
      }

      await explained();
      await share(tester, [put('a.txt')]);
      expect(key('link-address'), findsOneWidget);
      await explained();
      expect(links.isOpen, isTrue);
    });
  }

  testWidgets('an iPhone is told to keep the app on the screen', (
    tester,
  ) async {
    final apple = FakeApp(apple: 'iPhone');
    apple.current = apple.current.copyWith(language: 'en');
    addTearDown(apple.dispose);
    final sends = FakeSend(apple);
    addTearDown(sends.dispose);
    final own = apple.links = LinkShare(
      app: apple,
      page: () async => (page: '', policy: ''),
      open: doors.open,
      addresses: () async => [_home],
      lookEvery: const Duration(days: 1),
    );
    await pumpHost(tester, apple, sends);
    await tester.runAsync(() => own.share([put('a.txt')]));
    await tester.pumpAndSettle();
    expect(find.text(en.linkKeepOpen), findsOneWidget);
    // Its explanation says the same; another device only has to stay on.
    await tester.tap(key('link-info'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('keep File Syncer on the screen'),
      findsOneWidget,
    );
    expect(en.linkHow.join(' '), isNot(contains('on the screen')));
  });

  group('a phone\'s Home', () {
    late FakeJoiner joiner;

    Future<void> pump(
      WidgetTester tester, {
      Size size = const Size(390, 844),
      bool wordFont = false,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final theme = appTheme(Brightness.light);
      await tester.pumpWidget(
        Device(
          phone: true,
          child: MaterialApp(
            theme: wordFont ? fit.inWordFont(theme) : theme,
            home: HomeScreen(
              app: app,
              send: send,
              joiner: joiner,
              hasAccess: () async => true,
              askAccess: () async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    setUp(() {
      joiner = FakeJoiner(app);
      app.fakeShell.sharesText = true;
    });

    testWidgets('has By link beside What to send, also with no device '
        'ticked; the page asks for photos or files', (tester) async {
      app.current = app.current.copyWith(targets: const []);
      await pump(tester, wordFont: true);
      final button = key('action-link');
      expect(button, findsOneWidget);
      expect(
        tester.getCenter(button).dy,
        closeTo(tester.getCenter(find.text('What to send')).dy, 1),
      );
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(LinkPage), findsOneWidget);
      expect(find.text(en.linkLead), findsOneWidget);
      Finder inPage(String name) =>
          find.descendant(of: find.byType(LinkPage), matching: key(name));
      expect(inPage('action-text'), findsNothing);
      expect(inPage('action-folder'), findsNothing);

      app.fakeShell.nextMedia = [put('Beach.jpg')];
      await tap(tester, inPage('action-media'));
      await made(tester);
      expect(links.link!.files.single.name, 'Beach.jpg');
      expect(key('link-address'), findsOneWidget);
      await end(tester);
    });

    testWidgets('has an "i" beside By link that says how it works, on the '
        'same page; Close closes it, and so does a tap beside it', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, wordFont: true);
      final info = key('link-info');
      final link = tester.getRect(key('action-link'));
      expect(tester.getRect(info).center.dy, closeTo(link.center.dy, 1));
      expect(tester.getRect(info).left, greaterThanOrEqualTo(link.right - 1));
      expect(tester.getSize(info).shortestSide, greaterThanOrEqualTo(44));
      expect(find.bySemanticsLabel(en.linkHowTitle), findsOneWidget);
      await tester.tap(info);
      await tester.pumpAndSettle();
      expect(find.byType(LinkPage), findsNothing);
      expect(
        find.descendant(
          of: key('link-how'),
          matching: find.text(en.linkHowTitle),
        ),
        findsOneWidget,
      );
      for (final point in en.linkHow) {
        expect(find.text(point), findsOneWidget, reason: point);
      }
      await tester.tap(key('link-how-close'));
      await tester.pumpAndSettle();
      expect(key('link-how'), findsNothing);
      await tester.tap(info);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(195, 20));
      await tester.pumpAndSettle();
      expect(key('link-how'), findsNothing);
      expect(find.byType(LinkPage), findsNothing);
      semantics.dispose();
    });

    for (final lang in Lang.values) {
      for (final width in const [360.0, 390.0, 412.0]) {
        testWidgets('in ${lang.code}, $width wide: By link and its "i" keep '
            'their place beside What to send', (tester) async {
          app.current = app.current.copyWith(language: lang.code);
          await pump(tester, size: Size(width, 844), wordFont: true);
          final s = stringsOf(lang);
          final heading = tester.getRect(find.text(s.whatToSend));
          for (final name in ['action-link', 'link-info']) {
            expect(
              tester.getCenter(key(name)).dy,
              closeTo(heading.center.dy, 1),
              reason: name,
            );
          }
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('asks for recent files too, first: the ticked ones go into '
        'the link', (tester) async {
      final beach = put('Beach.jpg');
      app.fakeShell.recent = RecentFound([
        RecentFile(path: beach.file.path, bytes: 5, at: DateTime.now()),
      ]);
      await pump(tester, wordFont: true);
      await tester.tap(key('action-link'));
      await tester.pumpAndSettle();
      Finder inPage(String name) =>
          find.descendant(of: find.byType(LinkPage), matching: key(name));
      expect(
        tester.getBottomLeft(inPage('action-recent')).dy,
        lessThan(tester.getTopLeft(inPage('action-file')).dy),
      );
      await tester.tap(inPage('action-recent'));
      await tester.pumpAndSettle();
      expect(find.byType(RecentPage), findsOneWidget);
      // Left without anything: the question is still there.
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text(en.linkLead), findsOneWidget);
      expect(links.link, isNull);

      await tester.tap(inPage('action-recent'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Beach.jpg'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share 1 file'));
      await tester.pump();
      await made(tester);
      expect(find.byType(RecentPage), findsNothing);
      expect(links.link!.files.single.name, 'Beach.jpg');
      expect(key('link-address'), findsOneWidget);
      await end(tester);
    });

    testWidgets('a chooser that was cancelled leaves the question', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(key('action-link'));
      await tester.pumpAndSettle();
      app.fakeShell.nextFiles = const [];
      await tap(
        tester,
        find.descendant(
          of: find.byType(LinkPage),
          matching: key('action-file'),
        ),
      );
      expect(find.text(en.linkLead), findsOneWidget);
      expect(links.link, isNull);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(LinkPage), findsNothing);
    });

    testWidgets('says how an open link stands while its page is away, and '
        'opens it', (tester) async {
      await pump(tester);
      await share(tester, [put('a.txt')]);
      links.hide();
      await tester.pumpAndSettle();
      HomePanelView panel() =>
          tester.widget<HomePanel>(find.byType(HomePanel)).view;
      expect(panel().id, 'link');
      expect(panel().title, 'Files are shared by link');
      expect(panel().meta, 'Nobody has opened it yet · Works until 13:05');
      await tell(tester, const LinkGiving(1, 0, 300000));
      expect(panel().meta, 'Downloading · Works until 13:05');
      expect((panel().fraction, panel().percent), (0.25, '25%'));
      await tester.tap(find.byType(HomePanel));
      await tester.pumpAndSettle();
      expect(find.byType(LinkPage), findsOneWidget);
      links.hide();
      await tell(tester, const LinkBroken(1, 0));
      await tell(tester, const LinkOver(LinkEnd.expired));
      expect(panel().title, 'The link is closed');
      expect(panel().meta, en.linkHourOver);
      expect(panel().tone, PanelTone.held);
      // Opened and left: it was looked at.
      await tester.tap(find.byType(HomePanel));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(HomePanel), findsNothing);
      expect(links.link, isNull);
    });

    testWidgets('what another app handed over can go into a link', (
      tester,
    ) async {
      app.current = app.current.copyWith(targets: const []);
      await send.share(Shared.files([put('a.txt')]));
      await pump(tester);
      expect(find.byType(SharedPanel), findsOneWidget);
      await tap(tester, key('shared-link'));
      await made(tester);
      expect(links.link!.files.single.name, 'a.txt');
      expect(send.held, isNull);
      expect(key('link-address'), findsOneWidget);
      await end(tester);
    });

    testWidgets('a text that was handed over cannot', (tester) async {
      app.current = app.current.copyWith(targets: const []);
      await send.share(const Shared.text('hello'));
      await pump(tester);
      expect(find.byType(SharedPanel), findsOneWidget);
      expect(key('shared-link'), findsNothing);
    });

    for (final lang in Lang.values) {
      for (final (size, scale) in const [
        (Size(360, 800), 1.0),
        (Size(320, 640), 1.0),
        (Size(320, 640), 2.0),
        (Size(390, 844), 1.3),
      ]) {
        testWidgets('in ${lang.code}, ${size.width} wide, text x$scale: the '
            'button is there and whole', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          app.current = app.current.copyWith(language: lang.code);
          await pump(tester, size: size, wordFont: true);
          await fit.reachable(tester, key('action-link'), size, 'By link');
          fit.whole(
            tester,
            find.text(stringsOf(lang).linkButton),
            'the words of the button',
          );
          await fit.reachable(tester, key('link-info'), size, 'the "i"');
          await tester.tap(key('link-info'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          fit.wordsWhole(tester, 'how it works');
          await fit.reachable(tester, key('link-how-close'), size, 'Close');
        });
      }
    }
  });

  group('a computer\'s Home', () {
    Future<void> pump(WidgetTester tester, Size size, {Lang? lang}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      app.current = app.current.copyWith(language: (lang ?? Lang.en).code);
      await tester.pumpWidget(
        Device(
          phone: false,
          child: MaterialApp(
            theme: fit.inWordFont(appTheme(Brightness.light, desktop: true)),
            home: Scaffold(
              body: DeskHome(
                app: app,
                send: send,
                onSendFiles: () {},
                onSendText: () {},
                onSendFolder: () {},
                onShareLink: () => unawaited(shareByLink(app)),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final size in const [
      Size(1100, 700),
      Size(810, 620),
      Size(420, 540),
    ]) {
      for (final lang in Lang.values) {
        testWidgets('${size.width} wide, in ${lang.code}: has the button', (
          tester,
        ) async {
          app.fakeShell.sendsMedia = false;
          await pump(tester, size, lang: lang);
          await fit.reachable(tester, key('action-link'), size, 'By link');
          // Over the cards, not among them.
          expect(
            tester.getBottomLeft(key('action-link')).dy,
            lessThanOrEqualTo(tester.getTopLeft(key('action-file')).dy),
          );
        });
      }
    }

    testWidgets('its one chooser opens at once, and what is chosen is '
        'shared; nothing chosen, nothing shared', (tester) async {
      app.fakeShell.sendsMedia = false;
      await pump(tester, const Size(810, 620));
      app.fakeShell.nextFiles = const [];
      await tap(tester, key('action-link'));
      expect(links.shown, isFalse);
      app.fakeShell.nextFiles = [put('a.pdf')];
      await tap(tester, key('action-link'));
      await made(tester);
      expect(links.shown, isTrue);
      expect(links.link!.files.single.name, 'a.pdf');
      // With a link there it is that link's page, and no chooser.
      links.hide();
      final before = app.fakeShell.calls.length;
      await tap(tester, key('action-link'));
      expect(links.shown, isTrue);
      expect(app.fakeShell.calls, hasLength(before));
      await end(tester);
    });
  });

  for (final lang in Lang.values) {
    for (final (size, scale, desktop) in const [
      (Size(320, 640), 1.0, false),
      (Size(320, 640), 2.0, false),
      (Size(390, 844), 1.0, false),
      (Size(420, 540), 1.0, true),
      (Size(810, 620), 1.3, true),
    ]) {
      testWidgets('the page in ${lang.code}, ${size.width} by '
          '${size.height}, text x$scale: every state holds and its '
          'buttons are in reach', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        app.current = app.current.copyWith(language: lang.code);
        app.fakeShell.sharesText = !desktop;
        await pumpHost(
          tester,
          app,
          send,
          size: size,
          desktop: desktop,
          wordFont: true,
        );
        Future<void> holds(String state, List<String> buttons) async {
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: state);
          fit.wordsWhole(
            tester,
            state,
            names: [
              for (final file in [...?links.link?.files]) file.name,
            ],
          );
          for (final button in buttons) {
            await fit.reachable(tester, key(button), size, '$state: $button');
          }
        }

        links.show();
        await holds('choosing', ['action-file']);
        await share(tester, [
          put('A name of a file that goes on and on and on.jpg'),
          for (var i = 0; i < 12; i++) put('$i.pdf', inside: 'Trip/day $i'),
        ]);
        const both = ['link-copy', 'link-stop', 'link-hand-over'];
        await holds('open', both);
        doors.last.tell(const LinkWrongCode(3));
        links.link!;
        await tester.tap(key('link-copy'));
        await holds('a wrong code', both);
        doors.last.tell(const LinkGiving(1, 2, 500000));
        doors.last.tell(const LinkGiven(1, 0));
        doors.last.tell(const LinkGiving(1, 1, 5));
        doors.last.tell(const LinkBroken(1, 1));
        doors.last.tell(const LinkFileGone(3));
        await holds('downloading', both);
        doors.last.tell(const LinkOver(LinkEnd.expired));
        await holds('over and going', ['link-stop']);
        doors.last.tell(const LinkBroken(1, 2));
        await holds('over', ['link-done', 'link-again']);
        addresses = [];
        await tester.runAsync(links.again);
        await holds('failed', ['link-again']);
      });
    }
  }
}

String spaced(String code) => '${code.substring(0, 3)} ${code.substring(3)}';
