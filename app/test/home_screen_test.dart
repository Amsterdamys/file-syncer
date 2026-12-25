import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/tide_page.dart';
import 'package:screensync/src/home_panels.dart';
import 'package:screensync/src/compose_page.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/settings_page.dart';
import 'package:screensync/src/activity_page.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/help_page.dart';
import 'package:screensync/src/home_screen.dart';
import 'package:screensync/src/joiner.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/once.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/phone_settings.dart';
import 'package:screensync/src/prefs_parts.dart';
import 'package:screensync/src/phone_shell.dart';
import 'package:screensync/src/arrival_page.dart';
import 'package:screensync/src/recent_files.dart';
import 'package:screensync/src/recent_page.dart';
import 'package:screensync/src/recipients.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/shared_panel.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/settings_parts.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync/src/tutorial_page.dart';
import 'package:screensync/src/widgets.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'tls_helpers.dart';

const mac = SavedDevice(id: 'mac1', name: 'MacBook Pro');

void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakeSend send;
  late FakeJoiner joiner;
  late bool access;
  late int asked;

  /// [wordFont]: the words in Roboto, so that the screen decides what fits
  /// as a phone does (`fit.inWordFont`).
  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
    bool wordFont = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final theme = appTheme(brightness);
    await tester.pumpWidget(
      Device(
        phone: true,
        child: MaterialApp(
          theme: wordFont ? fit.inWordFont(theme) : theme,
          home: HomeScreen(
            app: app,
            send: send,
            joiner: joiner,
            hasAccess: () async => access,
            askAccess: () async {
              asked++;
              access = true;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The user leaves the app and comes back to it, through the states a
  /// phone goes through on the way.
  Future<void> leaveAndReturn(WidgetTester tester) async {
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
  }

  SendActions actions(WidgetTester tester) =>
      tester.widget<SendActions>(find.byType(SendActions));

  DeviceChoice row(String id, String name, {bool chosen = false}) =>
      DeviceChoice(
        SavedDevice(id: id, name: name),
        found: true,
        chosen: chosen,
      );

  /// The panels home shows, the first first.
  List<HomePanelView> panels(WidgetTester tester) => [
    for (final panel in tester.widgetList<HomePanel>(find.byType(HomePanel)))
      panel.view,
  ];

  HomePanelView card(WidgetTester tester) => panels(tester).first;

  /// A send in front of its devices, as the controller would say it.
  SendView going(List<DeviceView> rows) => SendView(
    targets: [for (final r in rows) r.name],
    files: const [FileView(name: 'a.pdf', bytes: 1200000)],
    phase: SendPhase.underWay,
    devices: rows,
    id: 'one',
  );

  DeviceView under(String name, {SendStage? step, Transfer? progress}) =>
      DeviceView(
        name: name,
        stage: DeviceStage.underWay,
        step: step ?? SendStage.sending,
        progress: progress,
      );

  setUp(() {
    app = FakeApp()
      ..current = Settings(
        id: 'p1',
        name: 'Pixel 8',
        folder: '/storage/emulated/0/Download/File Syncer',
        targets: const [mac],
        key: testKey.encode(),
      );
    // An Android phone: it has all four cards.
    app.fakeShell.sendsMedia = true;
    send = FakeSend(app);
    joiner = FakeJoiner(app);
    access = true;
    asked = 0;
  });

  testWidgets('Search again is drawn as the links around it, in the accent '
      'colour, and quietly only while a search runs', (tester) async {
    Color? words(String text) =>
        DefaultTextStyle.of(tester.element(find.text(text))).style.color;
    await pump(tester);
    final p = Palette.of(tester.element(find.text(en.searchAgain)));
    expect(words(en.searchAgain), p.accent);
    send.searchHold = Completer<void>();
    await tester.tap(find.byKey(const ValueKey('search-again')));
    await tester.pump();
    // A button's colour changes over a moment.
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      words(en.searchingShort),
      p.muted,
      reason: 'a search that runs cannot be asked for again',
    );
    send.searchHold!.complete();
    await tester.pumpAndSettle();
    expect(words(en.searchAgain), p.accent);
  });

  testWidgets('home has the devices with their ticks under Send to, then '
      'What to send with its four cards, in that order; a send that went '
      'well leaves nothing on it', (tester) async {
    app.current = app.current.copyWith(
      targets: const [
        SavedDevice(id: 'mac1', name: 'MacBook Pro'),
        SavedDevice(id: 'win', name: 'Windows laptop'),
      ],
    );
    send.rows = [
      row('mac1', 'MacBook Pro', chosen: true),
      row('ipad', 'iPad'),
      row('win', 'Windows laptop', chosen: true),
    ];
    send.last = ('Sent 4 to MacBook Pro.', DateTime(2026, 11, 29, 14, 30));
    await pump(tester, wordFont: true);
    expect(find.byType(RecipientTile), findsNWidgets(3));
    expect(find.text('2 selected'), findsOneWidget);
    final labels = [
      'File Syncer',
      'Send to',
      'MacBook Pro',
      '3 online',
      'What to send',
      'Files',
    ];
    var above = -1.0;
    for (final label in labels) {
      expect(find.text(label), findsOneWidget, reason: label);
      final top = tester.getTopLeft(find.text(label)).dy;
      expect(top, greaterThan(above), reason: '$label is below the last');
      above = top;
    }
    expect(
      tester.getTopLeft(find.text('Text')).dy,
      tester.getTopLeft(find.text('Files')).dy,
    );
    expect(
      tester.getTopLeft(find.text('Folders')).dy,
      tester.getTopLeft(find.text('Media')).dy,
    );
    expect(
      tester.getTopLeft(find.text('Media')).dy,
      greaterThan(tester.getTopLeft(find.text('Files')).dy),
    );
    // The three stand one under the other: a list, one device to a row.
    expect(
      tester.getTopLeft(find.text('iPad')).dx,
      tester.getTopLeft(find.text('MacBook Pro')).dx,
    );
    expect(
      tester.getTopLeft(find.text('iPad')).dy,
      greaterThan(tester.getTopLeft(find.text('MacBook Pro')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Windows laptop')).dy,
      greaterThan(tester.getTopLeft(find.text('iPad')).dy),
    );
    expect(find.text('Sent 4 to MacBook Pro.'), findsNothing);
    expect(find.byType(HomePanel), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the cards are off with no device ticked', (tester) async {
    app.current = Settings(
      id: 'p1',
      name: 'Phone',
      folder: '/f',
      key: testKey.encode(),
    );
    send.rows = [row('mac1', 'MacBook Pro'), row('ipad', 'iPad')];
    await pump(tester);
    expect(actions(tester).onFile, isNull);
    expect(actions(tester).onText, isNull);
    await tester.tap(find.text('Files'), warnIfMissed: false);
    await tester.tap(find.text('Text'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(app.fakeShell.calls, isEmpty);
    expect(find.byType(ComposePage), findsNothing);
    expect(find.text('2 online'), findsOneWidget);
  });

  testWidgets('with only a device of version 1 ticked, the cards are off; '
      'with a device of version 2 ticked beside it they are on', (
    tester,
  ) async {
    const ipad = SavedDevice(id: 'tab3', name: 'iPad');
    app.current = app.current.copyWith(targets: const [ipad]);
    send.found = [
      FoundDevice(
        peer: const Peer(id: 'tab3', name: 'iPad'),
        address: Uri.parse('https://192.168.1.24:8765'),
        outdated: true,
      ),
    ];
    send.rows = [
      const DeviceChoice(ipad, found: true, chosen: true, outdated: true),
    ];
    await pump(tester);
    expect(actions(tester).onFile, isNull);
    expect(actions(tester).onText, isNull);
    expect(find.text('update File Syncer there'), findsOneWidget);

    app.current = app.current.copyWith(targets: const [ipad, mac]);
    send.rows = [send.rows.single, row('mac1', 'MacBook Pro', chosen: true)];
    app.set();
    send.set();
    await tester.pumpAndSettle();
    expect(actions(tester).onFile, isNotNull);
    expect(actions(tester).onText, isNotNull);
  });

  testWidgets('while a send runs the cards are off, the heading reads Next '
      'send, a panel says how far it is, and the ticks still work', (
    tester,
  ) async {
    send.rows = [row('mac1', 'MacBook Pro', chosen: true), row('ipad', 'iPad')];
    await pump(tester);
    expect(actions(tester).onFile, isNotNull);
    expect(actions(tester).onText, isNotNull);
    expect(find.text('Send to'), findsOneWidget);
    send.activeView = going([
      under(
        'MacBook Pro',
        progress: const Transfer(done: 1000000, total: 4000000),
      ),
    ]);
    send.set(running: true);
    await tester.pump();
    expect(actions(tester).onFile, isNull);
    expect(actions(tester).onText, isNull);
    expect(find.text('Next send'), findsOneWidget);
    expect(find.text('Send to'), findsNothing);
    expect(find.text('Sending to MacBook Pro'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
    expect(card(tester).tone, PanelTone.outgoing);
    // The panel stands above the devices.
    expect(
      tester.getBottomLeft(find.byType(HomePanel)).dy,
      lessThan(tester.getTopLeft(find.text('Next send')).dy),
    );
    await tester.tap(find.text('iPad'));
    expect(send.calls, contains('toggle ipad'));
  });

  testWidgets('while sends only wait the cards are on, and the heading '
      'stays Send to', (tester) async {
    send.rows = [row('mac1', 'MacBook Pro', chosen: true)];
    await pump(tester);
    send.waits = const Waiting(
      targets: ['MacBook Pro'],
      count: 1,
      left: Duration(minutes: 9),
    );
    send.set();
    await tester.pump();
    expect(actions(tester).onFile, isNotNull);
    expect(actions(tester).onText, isNotNull);
    expect(find.text('Send to'), findsOneWidget);
    expect(find.text('Waiting for MacBook Pro'), findsOneWidget);
    expect(card(tester).tone, PanelTone.held);
  });

  testWidgets('on a 320 x 568 phone in Russian with long names nothing '
      'overflows, and the cards are reached by scrolling', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    app.current = app.current.copyWith(language: 'ru');
    final s = app.strings;
    send.rows = [
      for (var i = 0; i < 6; i++)
        row('d$i', 'Устройство ${'W' * 17}$i', chosen: i == 0),
    ];
    send.noticeLine = s.textTooLong;
    const size = Size(320, 568);
    await pump(tester, size: size);
    expect(tester.takeException(), isNull);
    await pump(tester, size: size, wordFont: true);
    expect(tester.takeException(), isNull);
    fit.wordsWhole(
      tester,
      'Roboto ×1.3',
      names: [for (final row in send.rows) row.device.name],
    );
    await fit.reachable(tester, find.text(s.sendFiles), size, 'files');
    await fit.reachable(tester, find.text(s.sendTextButton), size, 'text');
  });

  testWidgets('in English the four cards stand two by two on a 320 × 568 '
      'phone, at text ×2 too', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, size: const Size(320, 568), wordFont: true);
    final file = tester.getRect(find.byKey(const ValueKey('action-file')));
    final folder = tester.getRect(find.byKey(const ValueKey('action-folder')));
    final text = tester.getRect(find.byKey(const ValueKey('action-text')));
    expect(text.top, file.top);
    expect(text.left, greaterThan(file.right));
    expect(folder.top, greaterThan(text.bottom));
    expect(folder.left, text.left);
    fit.wordsWhole(tester, 'English ×2');
  });

  for (final count in [0, 1, 2, 3, 9, 12]) {
    for (final lang in Lang.values) {
      testWidgets('with $count devices in ${lang.code} on a 396 × 840 phone '
          'everything is on the screen at once: the devices, the line under '
          'them and the cards, no word cut', (tester) async {
        app.current = app.current.copyWith(language: lang.code);
        final s = app.strings;
        send.rows = [
          for (var i = 0; i < count; i++)
            DeviceChoice(
              SavedDevice(id: 'd$i', name: fit.sampleNames[i % 4]),
              found: i.isEven,
              chosen: i == 0,
              lastSeen: i.isEven
                  ? null
                  : DateTime.now().toUtc().subtract(Duration(minutes: 12 + i)),
            ),
        ];
        const size = Size(396, 840);
        await pump(tester, size: size, wordFont: true);
        expect(tester.takeException(), isNull);
        fit.wordsWhole(tester, '${lang.code}, $count');
        // Nothing has to be scrolled to.
        for (final label in [
          s.searchAgain,
          s.sendFiles,
          s.sendFolder,
          s.sendMedia,
          s.sendTextButton,
        ]) {
          final box = tester.getRect(find.text(label));
          expect(box.top, greaterThan(0), reason: label);
          expect(box.bottom, lessThanOrEqualTo(size.height), reason: label);
          fit.whole(tester, find.text(label), label);
          await fit.reachable(tester, find.text(label), size, label);
        }
        final shown = count > 6 ? 6 : count;
        for (var i = 0; i < shown; i++) {
          await fit.reachable(tester, find.byKey(ValueKey('d$i')), size, 'd$i');
        }
        if (count == 0) {
          await fit.reachable(tester, find.text(s.addDevice), size, 'add');
        }
      });
    }
  }

  /// The page of Home: what pulls down to search, and scrolls as a whole
  /// only where the screen is too small for it.
  /// What the line under the devices says is in view: "1–4 of 12".
  String rangeOf(WidgetTester tester) =>
      tester.widget<HomeLink>(find.byKey(const ValueKey('range'))).label;

  ScrollPosition page(WidgetTester tester) => tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byType(PullToSearch),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position;

  DeviceChoice typedRow(int i, {bool chosen = false}) => DeviceChoice(
    SavedDevice(id: 'd$i', name: 'Device $i'),
    found: i < 8,
    chosen: chosen,
    lastSeen: i < 8
        ? null
        : DateTime.now().toUtc().subtract(Duration(minutes: 12 + i)),
    type: const [DeviceType.pc, DeviceType.tablet, DeviceType.phone][i % 3],
  );

  for (final brightness in Brightness.values) {
    testWidgets('with twelve devices four rows show and the rest scrolls '
        'inside the list; What to send and its cards stand at the '
        'foot and never move (${brightness.name})', (tester) async {
      send.rows = [for (var i = 0; i < 12; i++) typedRow(i, chosen: i == 0)];
      const size = Size(396, 840);
      await pump(tester, size: size, wordFont: true, brightness: brightness);
      expect(tester.takeException(), isNull);
      final cards = tester.getRect(find.byType(SendActions));
      // At the foot, over the room the page keeps under it.
      expect(cards.bottom, size.height - 16);
      expect(page(tester).maxScrollExtent, 0);
      expect(rangeOf(tester), '1–4 of 12');
      expect(find.text('Device 3').hitTestable(), findsOneWidget);
      expect(find.text('Device 4').hitTestable(), findsNothing);
      // The list stands wholly above the cards.
      final grid = tester.getRect(
        find.byKey(const ValueKey('recipients-grid')),
      );
      expect(grid.bottom, lessThan(cards.top));
      // Four rows up: the next four.
      final row = tester.getSize(find.byKey(const ValueKey('d0'))).height;
      await tester.drag(find.text('Device 2'), Offset(0, -4 * row));
      await tester.pumpAndSettle();
      expect(find.text('Device 7').hitTestable(), findsOneWidget);
      expect(rangeOf(tester), '5–8 of 12');
      expect(tester.getRect(find.byType(SendActions)), cards);
      expect(page(tester).pixels, 0);
      for (final label in ['Files', 'Text', 'Media', 'Folders']) {
        await fit.reachable(tester, find.text(label), size, label);
      }
    });
  }

  testWidgets('without the card of recent files (an iPhone) the four cards '
      'have the design\'s height and the room around them', (tester) async {
    app.fakeShell.listsRecent = false;
    send.rows = [for (var i = 0; i < 12; i++) typedRow(i, chosen: i == 0)];
    Size file() => tester.getSize(find.byKey(const ValueKey('action-file')));
    await pump(tester, size: const Size(396, 840), wordFont: true);
    expect(tester.getRect(find.byType(SendActions)).bottom, 840 - 22);
    expect(file().height, 112);
    expect(rangeOf(tester), '1–4 of 12');
    await pump(tester, size: const Size(375, 667), wordFont: true);
    expect(file().height, 103);
    expect(rangeOf(tester), '1–2 of 12');
    expect(page(tester).maxScrollExtent, 0);
  });

  testWidgets('a short list does not push the cards up: with two devices '
      'they stand where they stand with twelve', (tester) async {
    send.rows = [for (var i = 0; i < 12; i++) typedRow(i, chosen: i == 0)];
    await pump(tester, size: const Size(396, 840), wordFont: true);
    final cards = tester.getRect(find.byType(SendActions));
    send.rows = [typedRow(0, chosen: true), typedRow(1)];
    send.set();
    await tester.pump();
    expect(tester.getRect(find.byType(SendActions)), cards);
    // No line parts them from the devices any more.
    expect(
      find.ancestor(
        of: find.byType(SendActions),
        matching: find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.decoration is BoxDecoration &&
              (w.decoration as BoxDecoration).border is Border,
        ),
      ),
      findsNothing,
    );
  });

  testWidgets('with two panels of what runs above, the rows are lower, '
      'the list still shows rows of them, and the cards are at the foot, '
      'not scrolled away', (tester) async {
    send.rows = [for (var i = 0; i < 12; i++) typedRow(i, chosen: i == 0)];
    const size = Size(396, 840);
    await pump(tester, size: size, wordFont: true);
    app.set(receiving: 'Receiving file 1 of 2…');
    send.set(running: true);
    send.activeView = going([under('MacBook Pro')]);
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(panels(tester), hasLength(2));
    expect(tester.getSize(find.byKey(const ValueKey('d0'))).height, 52);
    expect(rangeOf(tester), '1–3 of 12');
    final cards = tester.getRect(find.byType(SendActions));
    expect(cards.bottom, lessThanOrEqualTo(size.height));
    expect(cards.bottom, greaterThan(size.height - 30));
    expect(page(tester).maxScrollExtent, 0);
    expect(
      tester.getRect(find.byKey(const ValueKey('recipients-grid'))).bottom,
      lessThan(cards.top),
    );
  });

  for (final lang in Lang.values) {
    testWidgets('on a small phone (320 × 568) with twelve devices and two '
        'panels in ${lang.code}: the grid gives way first, down to one '
        'row, and the cards stay whole and in reach', (tester) async {
      app.current = app.current.copyWith(language: lang.code);
      final s = app.strings;
      send.rows = [for (var i = 0; i < 12; i++) typedRow(i, chosen: i == 0)];
      const size = Size(320, 568);
      await pump(tester, size: size, wordFont: true);
      app.set(receiving: 'Receiving file 1 of 2…');
      send.set(running: true);
      send.activeView = going([under('MacBook Pro')]);
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      final grid = tester.getRect(
        find.byKey(const ValueKey('recipients-grid')),
      );
      final tile = tester.getSize(find.byKey(const ValueKey('d0')));
      // One row, and all of it.
      expect(grid.height, greaterThanOrEqualTo(tile.height));
      expect(grid.height, lessThan(2 * tile.height));
      fit.wordsWhole(
        tester,
        '${lang.code}, small',
        names: [for (final row in send.rows) row.device.name],
      );
      for (final label in [
        s.sendFiles,
        s.sendTextButton,
        s.sendMedia,
        s.sendFolder,
      ]) {
        fit.whole(tester, find.text(label), label);
        await fit.reachable(tester, find.text(label), size, label);
      }
    });
  }

  testWidgets('on a low phone (375 × 667, with the top bar of an iPhone '
      'SE) the list gives way to fewer rows and the cards are lower: the '
      'devices and all the cards are in view, and the page does not '
      'scroll', (tester) async {
    send.rows = [for (var i = 0; i < 12; i++) typedRow(i, chosen: i == 0)];
    const size = Size(375, 667);
    await pump(tester, size: size, wordFont: true);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(rangeOf(tester), '1–2 of 12');
    final cards = tester.getRect(find.byType(SendActions));
    expect(cards.bottom, lessThanOrEqualTo(size.height));
    expect(page(tester).maxScrollExtent, 0);
    expect(
      tester.getRect(find.byKey(const ValueKey('recipients-grid'))).bottom,
      lessThan(cards.top),
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('action-recent'))).height,
      48,
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('action-file'))).height,
      78,
    );
  });

  for (final lang in Lang.values) {
    testWidgets('on a small Android phone (360 × 740, with the system\'s '
        'three buttons) in ${lang.code} three devices, the line about '
        'swapping them and all five cards are in view', (tester) async {
      app.current = app.current.copyWith(language: lang.code);
      send.rows = [
        row('d0', 'MacBook Pro', chosen: true),
        row('d1', 'Windows laptop'),
        row('d2', 'iPad'),
      ];
      tester.view.padding = const FakeViewPadding(top: 28, bottom: 48);
      tester.view.viewPadding = const FakeViewPadding(top: 28, bottom: 48);
      const size = Size(360, 740);
      await pump(tester, size: size, wordFont: true);
      expect(tester.takeException(), isNull);
      expect(page(tester).maxScrollExtent, 0);
      expect(find.byKey(const ValueKey('reorder-hint')), findsOneWidget);
      fit.wordsWhole(tester, lang.code);
    });
  }

  testWidgets('where even one row of devices has no room over the cards '
      '(what a keyboard would leave), the page scrolls as a whole and '
      'nothing overflows', (tester) async {
    send.rows = [for (var i = 0; i < 12; i++) typedRow(i, chosen: i == 0)];
    const size = Size(396, 420);
    await pump(tester, size: size, wordFont: true);
    await tester.pump();
    expect(tester.takeException(), isNull);
    // One row is the least the list shows.
    expect(rangeOf(tester), '1–1 of 12');
    expect(page(tester).maxScrollExtent, greaterThan(0));
    await fit.reachable(tester, find.text('Folders'), size, 'Folders');
  });

  testWidgets('a landscape phone puts the cards beside the devices', (
    tester,
  ) async {
    send.rows = [row('mac1', 'MacBook Pro', chosen: true), row('ipad', 'iPad')];
    const size = Size(800, 380);
    await pump(tester, size: size);
    expect(tester.takeException(), isNull);
    final list = tester.getRect(find.byType(RecipientList));
    final actionsBox = tester.getRect(find.byType(SendActions));
    expect(actionsBox.left, greaterThan(list.right));
    await fit.reachable(tester, find.text('Files'), size, 'files');
    await fit.reachable(tester, find.text('MacBook Pro'), size, 'device');
  });

  testWidgets('the cards stand at the foot of the screen while there '
      'is room', (tester) async {
    await pump(tester);
    final box = tester.getRect(find.byType(SendActions));
    expect(box.bottom, greaterThan(780));
    expect(box.bottom, lessThanOrEqualTo(844));
  });

  for (final code in ['en', 'ru', 'sr']) {
    testWidgets('in "$code" the screen is in that language and nothing '
        'overflows: upright, narrow, sideways, dark', (tester) async {
      app.current = app.current.copyWith(
        language: code,
        target: SavedDevice(id: 'mac1', name: 'W' * 30),
      );
      send.rows = [row('mac1', 'W' * 30, chosen: true), row('x', 'V' * 30)];
      final s = app.strings;
      send.unsentView = SendView(
        targets: ['W' * 30],
        files: const [FileView(name: 'a.pdf', bytes: 1200000)],
        phase: SendPhase.over,
        devices: [DeviceView(name: 'W' * 30, stage: DeviceStage.failed)],
        id: 'failed',
      );
      await pump(tester);
      expect(tester.takeException(), isNull);
      for (final label in [
        s.sendFiles,
        s.sendFolder,
        s.sendMedia,
        s.sendTextButton,
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text(s.sendTo), findsOneWidget);
      expect(find.text(s.whatToSend), findsOneWidget);
      expect(card(tester).tone, PanelTone.held);
      expect(find.text(s.deliveryIncomplete), findsOneWidget);
      await pump(tester, size: const Size(320, 640));
      expect(tester.takeException(), isNull);
      await pump(
        tester,
        size: const Size(800, 360),
        brightness: Brightness.dark,
      );
      expect(tester.takeException(), isNull);
    });
  }

  for (final code in ['en', 'ru', 'sr']) {
    testWidgets('with the system\'s text twice as large, in "$code": tiles '
        'grow, nothing is cut, on the screen and in its sheets', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      app.current = app.current.copyWith(language: code);
      final s = app.strings;
      send.rows = [
        row('mac1', 'MacBook Pro', chosen: true),
        row('ipad', 'iPad'),
        const DeviceChoice(
          SavedDevice(id: 'win', name: 'Windows laptop'),
          found: false,
          chosen: true,
        ),
      ];
      for (final size in const [Size(390, 844), Size(320, 640)]) {
        await pump(tester, size: size);
        expect(tester.takeException(), isNull, reason: '$size');
        fit.wordsWhole(tester, '$size');
        for (final name in ['MacBook Pro', 'iPad', 'Windows laptop']) {
          fit.whole(tester, find.text(name), name);
          await fit.reachable(tester, find.text(name), size, name);
        }
        await fit.reachable(tester, find.text(s.selectAll), size, 'all');
        await fit.reachable(tester, find.text(s.searchAgain), size, 'search');
        await fit.reachable(tester, find.text(s.sendFiles), size, 'files');
        await tester.ensureVisible(find.text(s.sendTextButton));
        await tester.pumpAndSettle();
        await tester.tap(find.text(s.sendTextButton));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size, send text');
        fit.wordsWhole(tester, '$size, send text');
        await tester.tap(find.text(s.cancel));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byTooltip(s.settings));
        await tester.tap(find.byTooltip(s.settings));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size, settings');
        fit.wordsWhole(tester, '$size, settings');
        // This device stands under Connect your devices.
        await tester.ensureVisible(find.byKey(const ValueKey('setup-rename')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('setup-rename')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size, name');
        fit.wordsWhole(tester, '$size, name');
        // The name has a page of its own: the arrow leaves it.
        await tester.tap(
          find.byTooltip(
            MaterialLocalizations.of(tester.element(find.byType(TextField)))
                .backButtonTooltip,
          ),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(s.addDevice));
        await tester.tap(find.text(s.addDevice));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$size, adding');
        fit.wordsWhole(tester, '$size, adding');
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  // 320 points wide: a small Android phone; the first iPhone SE, which iOS
  // 15 runs on, and a larger iPhone with Display Zoom; an iPad in Slide
  // Over. Each says the problem in its own words: the iPhone's name its
  // Settings › Privacy & Security, whose Russian word is the longest.
  for (final code in ['ru', 'sr']) {
    for (final apple in [null, 'iPhone']) {
      testWidgets('everything above the devices at text x2 in "$code" on a '
          '320 x 568 ${apple ?? 'Android phone'}, in the test font and in '
          'Roboto: a problem above a send with something unsent and a wait '
          'with long names and 12 sends; no word is cut, and each panel '
          'can be reached', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        if (apple != null) {
          final settings = app.current;
          app = FakeApp(apple: apple)..current = settings;
          send = FakeSend(app);
          addTearDown(send.dispose);
          joiner = FakeJoiner(app);
        }
        app.current = app.current.copyWith(language: code);
        final s = app.strings;
        final names = [
          'Windows laptop of the second floor office',
          'Office laptop with a very long device name',
          "Jordan's MacBook Pro",
        ];
        send.waits = Waiting(
          targets: names,
          count: 12,
          left: const Duration(minutes: 10),
          since: DateTime(2026, 12, 3, 10),
          vpn: true,
          have: ['D' * 30],
        );
        send.unsentView = SendView(
          targets: ['E' * 30],
          files: const [FileView(name: 'a.pdf', bytes: 1200000)],
          phase: SendPhase.over,
          devices: [DeviceView(name: 'E' * 30, stage: DeviceStage.failed)],
          id: 'failed',
        );
        send.rows = [row('mac1', 'MacBook Pro', chosen: true)];
        app.set(problem: s.phoneNotFindable);
        const size = Size(320, 568);
        for (final wordFont in [false, true]) {
          final where = wordFont ? 'Roboto' : 'the test font';
          await pump(tester, size: size, wordFont: wordFont);
          expect(tester.takeException(), isNull, reason: where);
          fit.wordsWhole(tester, where);
          expect(find.text(s.phoneNotFindable), findsOneWidget);
          await fit.reachable(
            tester,
            find.byKey(const ValueKey('panel-unsent')),
            size,
            where,
          );
          await fit.reachable(
            tester,
            find.byKey(const ValueKey('panel-waiting')),
            size,
            where,
          );
          await fit.reachable(tester, find.text('MacBook Pro'), size, where);
          await fit.reachable(tester, find.text(s.sendFiles), size, where);
          expect(tester.takeException(), isNull, reason: where);
          send.calls.clear();
          await tester.ensureVisible(
            find.byKey(const ValueKey('panel-waiting')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('panel-waiting')));
          expect(send.calls, contains('showWaiting'), reason: where);
        }
      });
    }
  }

  for (final lang in [Lang.ru, Lang.sr]) {
    testWidgets('on a 375 × 667 iPhone (the second SE, the 8) at text ×2 in '
        '"${lang.code}", the problem that names Settings › Privacy & '
        'Security is whole: beside its sign in Roboto, under it in the '
        'test font, where its longest word does not fit beside it', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      app.current = app.current.copyWith(language: lang.code);
      final words = stringsOf(lang, apple: 'iPhone').phoneNotFindable;
      app.set(problem: words);
      for (final wordFont in [false, true]) {
        await pump(tester, size: const Size(375, 667), wordFont: wordFont);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text(words));
        await tester.pumpAndSettle();
        final sign = tester.getRect(
          find.descendant(
            of: find.byType(ProblemStrip),
            matching: find.byType(SymbolIcon),
          ),
        );
        final text = tester.getRect(find.text(words));
        if (wordFont) {
          expect(sign.right, lessThan(text.left));
        } else {
          expect(sign.bottom, lessThanOrEqualTo(text.top));
        }
        fit.wordsWhole(tester, 'Roboto: $wordFont');
      }
    });
  }

  testWidgets('on a 320 × 568 iPhone (the first SE, or a larger one with '
      'Display Zoom) at text ×2 in Russian, the problem that names Settings '
      '› Privacy & Security stands under its sign, inside the strip, and '
      'its words have the room that "Конфиденциальность" needs', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    app.current = app.current.copyWith(language: 'ru');
    final words = stringsOf(Lang.ru, apple: 'iPhone').phoneNotFindable;
    expect(words, contains('Конфиденциальность'));
    app.set(problem: words);
    for (final wordFont in [false, true]) {
      await pump(tester, size: const Size(320, 568), wordFont: wordFont);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text(words));
      await tester.pumpAndSettle();
      final note = tester.getRect(find.byType(ProblemStrip));
      final sign = tester.getRect(
        find.descendant(
          of: find.byType(ProblemStrip),
          matching: find.byType(SymbolIcon),
        ),
      );
      final text = tester.getRect(find.text(words));
      expect(sign.bottom, lessThanOrEqualTo(text.top));
      expect(text.left, greaterThanOrEqualTo(note.left));
      expect(text.right, lessThanOrEqualTo(note.right));
      fit.wordsWhole(tester, 'Roboto: $wordFont');
    }
  });

  testWidgets('each time the app comes back to the front it looks for the '
      'devices again, without a word: the chosen one may have moved', (
    tester,
  ) async {
    await pump(tester);
    expect(send.calls, isNot(contains('search')));
    final before = find.byType(Text).evaluate().length;
    await leaveAndReturn(tester);
    expect(send.calls.where((c) => c == 'search'), hasLength(1));
    expect(find.byType(Text).evaluate().length, before);
    await leaveAndReturn(tester);
    expect(send.calls.where((c) => c == 'search'), hasLength(2));
  });

  testWidgets('while the app is on the screen the devices are looked for '
      'again every so often; put away, they are not', (tester) async {
    await pump(tester);
    expect(send.visible, isTrue);
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(send.visible, isFalse);
    await leaveAndReturn(tester);
    expect(send.visible, isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(send.visible, isFalse);
  });

  testWidgets('before this phone has its key, coming back starts no search', (
    tester,
  ) async {
    app.current = const Settings(
      id: 'p1',
      name: 'Pixel 8',
      folder: '/storage/emulated/0/Download/File Syncer',
      targets: [mac],
    );
    await pump(tester);
    await leaveAndReturn(tester);
    expect(send.calls, isNot(contains('search')));
  });

  testWidgets('with no devices the card shows two that meet, where the '
      'screen has the room', (tester) async {
    for (final (size, shown) in [
      (const Size(390, 844), true),
      (const Size(320, 568), false),
    ]) {
      await pump(tester, size: size);
      expect(find.text('No devices yet'), findsOneWidget);
      expect(
        find.byType(DevicesMeet),
        shown ? findsOneWidget : findsNothing,
        reason: '$size',
      );
      expect(tester.takeException(), isNull);
    }
    send.rows = [row('mac1', 'MacBook Pro')];
    await pump(tester);
    expect(find.byType(DevicesMeet), findsNothing);
  });

  group('why the cards are off', () {
    const choose = 'Select a device first.';
    const busy = 'You can send more when this send ends.';

    testWidgets('with devices and none ticked, a line under What to send '
        'says to select one; a tick takes it away and moves no card', (
      tester,
    ) async {
      send.rows = [row('mac1', 'MacBook Pro'), row('ipad', 'iPad')];
      app.current = app.current.copyWith(targets: const []);
      await pump(tester, wordFont: true);
      final line = tester.getRect(find.text(choose));
      expect(
        line.top,
        greaterThan(tester.getRect(find.text('What to send')).bottom),
      );
      final files = tester.getRect(find.byKey(const ValueKey('action-file')));
      expect(line.bottom, lessThan(files.top));
      app.current = app.current.copyWith(targets: const [mac]);
      send.rows = [
        row('mac1', 'MacBook Pro', chosen: true),
        row('ipad', 'iPad'),
      ];
      app.set();
      send.set();
      await tester.pumpAndSettle();
      expect(find.text(choose), findsNothing);
      expect(tester.getRect(find.byKey(const ValueKey('action-file'))), files);
    });

    testWidgets('and the devices keep every row they had', (tester) async {
      List<DeviceChoice> rows(bool ticked) => [
        for (var i = 0; i < 12; i++)
          row('d$i', 'Device $i', chosen: ticked && i == 0),
      ];
      app.current = app.current.copyWith(
        targets: const [SavedDevice(id: 'd0', name: 'Device 0')],
      );
      send.rows = rows(true);
      await pump(tester, size: const Size(411, 840), wordFont: true);
      expect(find.text('1–4 of 12'), findsOneWidget);
      app.current = app.current.copyWith(targets: const []);
      send.rows = rows(false);
      app.set();
      send.set();
      await tester.pumpAndSettle();
      expect(find.text(choose), findsOneWidget);
      expect(find.text('1–4 of 12'), findsOneWidget);
    });

    testWidgets('while a send runs it says when more can be sent', (
      tester,
    ) async {
      send.rows = [row('mac1', 'MacBook Pro', chosen: true)];
      send.activeView = going([under('MacBook Pro')]);
      send.set(running: true);
      await pump(tester);
      expect(find.text(busy), findsOneWidget);
      expect(find.text(choose), findsNothing);
    });

    testWidgets('with a device that only needs an update it says nothing: '
        'the row does', (tester) async {
      send.rows = [
        const DeviceChoice(mac, found: true, chosen: false, outdated: true),
      ];
      app.current = app.current.copyWith(targets: const []);
      await pump(tester);
      expect(find.text(choose), findsNothing);
    });
  });

  for (final size in const [Size(800, 1280), Size(820, 1180)]) {
    testWidgets('on a tablet (${size.width.round()} × '
        '${size.height.round()}) the four cards stand in one row, as wide '
        'as the devices', (tester) async {
      send.rows = [
        row('mac1', 'MacBook Pro', chosen: true),
        row('ipad', 'iPad'),
      ];
      await pump(tester, size: size, wordFont: true);
      Rect card(String name) =>
          tester.getRect(find.byKey(ValueKey('action-$name')));
      final list = tester.getRect(find.byType(RecipientList));
      expect(card('file').left, closeTo(list.left, 1));
      expect(card('folder').right, closeTo(card('file').left + 660, 1));
      for (final name in ['text', 'media', 'folder']) {
        expect(card(name).top, card('file').top, reason: name);
      }
    });
  }

  testWidgets('without a target the cards are off, and no line at the '
      'foot says anything', (tester) async {
    app.current = Settings(
      id: 'p1',
      name: 'Phone',
      folder: '/f',
      key: testKey.encode(),
    );
    await pump(tester);
    expect(actions(tester).onFile, isNull);
    expect(actions(tester).onText, isNull);
    expect(find.text('Choose a recipient to start sending.'), findsNothing);
    expect(find.byType(HomePanel), findsNothing);
    expect(find.text('No devices yet'), findsOneWidget);
  });

  testWidgets('with no devices, Add another device on the card opens the '
      'way to add one', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Add another device'));
    await tester.pumpAndSettle();
    expect(app.calls, contains('openAdding'));
    expect(find.byType(CodeTicket), findsOneWidget);
  });

  testWidgets('Files lists what the picker returned, and sends '
      'nothing by itself', (tester) async {
    app.fakeShell.nextFiles = [PickedFile(File('/sdcard/Download/a.pdf'))];
    await pump(tester);
    await tester.tap(find.text('Files'));
    await tester.pump();
    expect(send.calls, contains('prepare 1'));
    expect(send.prepared.single.file.path, '/sdcard/Download/a.pdf');
    expect(send.calls.where((call) => call.startsWith('sendFiles')), isEmpty);
  });

  testWidgets('each of the cards asks the ticked devices whether they '
      'are there, and opens its chooser or its page without waiting', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('action-recent')));
    await tester.pumpAndSettle();
    expect(send.chosenChecks, 1);
    expect(send.shellAtCheck.last, isEmpty);
    expect(find.byType(RecentPage), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    send.chosenChecks = 0;
    for (final (n, (label, opens)) in [
      ('Files', 'chooseFiles'),
      ('Media', 'chooseMediaToSend'),
      ('Folders', 'chooseFolderToSend'),
    ].indexed) {
      app.fakeShell.calls.clear();
      await tester.tap(find.text(label));
      await tester.pump();
      expect(send.chosenChecks, n + 1, reason: label);
      // Asked first, and the chooser was opened in the same moment.
      expect(send.shellAtCheck.last, isEmpty, reason: label);
      expect(app.fakeShell.calls, [opens], reason: label);
    }
    await tester.tap(find.byKey(const ValueKey('action-text')));
    await tester.pumpAndSettle();
    expect(send.chosenChecks, 4);
    expect(find.byType(ComposePage), findsOneWidget);
  });

  testWidgets('an Android phone has four cards, two by two: Files, Text, '
      'Media and Folders; nothing asks which', (tester) async {
    await pump(tester, wordFont: true);
    final boxes = [
      for (final key in [
        'action-file',
        'action-text',
        'action-media',
        'action-folder',
      ])
        tester.getRect(find.byKey(ValueKey(key))),
    ];
    expect(boxes[1].top, boxes[0].top);
    expect(boxes[2].top, greaterThan(boxes[0].bottom));
    expect(boxes[3].top, boxes[2].top);
    expect(boxes[1].left, greaterThan(boxes[0].right));
    expect(boxes[3].left, greaterThan(boxes[2].right));
    for (final label in ['Files', 'Text', 'Media', 'Folders']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await tester.tap(find.text('Files'));
    await tester.pumpAndSettle();
    expect(find.text('What do you want to send?'), findsNothing);
    expect(app.fakeShell.calls, ['chooseFiles']);
  });

  testWidgets('Folders opens the folder chooser and lists its files with '
      'where they lie', (tester) async {
    app.fakeShell.folderPicked = [
      PickedFile(File('/sdcard/Trip/a.jpg'), folder: 'Trip'),
      PickedFile(File('/sdcard/Trip/day 1/b.jpg'), folder: 'Trip/day 1'),
    ];
    await pump(tester);
    await tester.tap(find.text('Folders'));
    await tester.pumpAndSettle();
    expect(app.fakeShell.calls, ['chooseFolderToSend']);
    expect(send.calls, contains('prepare 2'));
    expect(send.prepared.map((f) => f.folder), ['Trip', 'Trip/day 1']);
  });

  testWidgets('a folder with nothing to send is said, and nothing is '
      'listed; no folder chosen does nothing', (tester) async {
    app.fakeShell.folderPicked = [];
    await pump(tester);
    await tester.tap(find.text('Folders'));
    await tester.pumpAndSettle();
    expect(send.calls, ['nothingInFolder']);
    send.calls.clear();
    app.fakeShell.folderPicked = null;
    await tester.tap(find.text('Folders'));
    await tester.pumpAndSettle();
    expect(send.calls, isEmpty);
  });

  testWidgets('Media opens the picker of photos and videos and lists what '
      'it gave; nothing picked lists nothing', (tester) async {
    app.fakeShell.nextMedia = [
      PickedFile(File('/sdcard/DCIM/a.jpg')),
      PickedFile(File('/sdcard/DCIM/b.mp4')),
    ];
    await pump(tester);
    await tester.tap(find.text('Media'));
    await tester.pumpAndSettle();
    expect(app.fakeShell.calls, ['chooseMediaToSend']);
    expect(send.calls, contains('prepare 2'));
    send.calls.clear();
    app.fakeShell.nextMedia = [];
    await tester.tap(find.text('Media'));
    await tester.pumpAndSettle();
    expect(send.calls, isEmpty);
  });

  testWidgets('Recent files opens the app\'s own list of them, over Home; '
      'the ticked ones are listed for sending, from where they are', (
    tester,
  ) async {
    final now = DateTime.now();
    app.fakeShell.recent = RecentFound([
      for (final (i, name) in ['a.jpg', 'b.pdf', 'c.mp4'].indexed)
        RecentFile(
          path: '/sdcard/Download/$name',
          bytes: 1000,
          at: now.subtract(Duration(minutes: i)),
        ),
    ]);
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('action-recent')));
    await tester.pumpAndSettle();
    expect(find.byType(RecentPage), findsOneWidget);
    expect(app.fakeShell.calls, ['recentFiles ${app.settings.folder}']);
    await tester.tap(find.text('a.jpg'));
    await tester.tap(find.text('c.mp4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review 2 files'));
    await tester.pumpAndSettle();
    expect(find.byType(RecentPage), findsNothing);
    expect(send.calls, contains('prepare 2'));
    expect(send.preparedFrom, PickSource.recent);
    expect(send.prepared.map((f) => (f.file.path, f.temporary)), [
      ('/sdcard/Download/a.jpg', false),
      ('/sdcard/Download/c.mp4', false),
    ]);
  });

  testWidgets('Recent files, left again: nothing is listed', (tester) async {
    app.fakeShell.recent = RecentFound([
      RecentFile(path: '/sdcard/a.jpg', bytes: 1, at: DateTime.now()),
    ]);
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('action-recent')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('a.jpg'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(RecentPage), findsNothing);
    expect(send.calls, isEmpty);
  });

  testWidgets('where the system lets no app list files (an iPhone) there is '
      'no such card', (tester) async {
    app.fakeShell.listsRecent = false;
    await pump(tester);
    expect(find.byKey(const ValueKey('action-recent')), findsNothing);
    expect(find.text('Recent files'), findsNothing);
  });

  testWidgets('a large phone (412 × 915, with the system\'s three buttons) '
      'still shows two rows of devices over the five cards', (tester) async {
    send.rows = [for (var i = 0; i < 5; i++) typedRow(i, chosen: i == 0)];
    tester.view.padding = const FakeViewPadding(top: 36, bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(top: 36, bottom: 48);
    const size = Size(412, 915);
    await pump(tester, size: size, wordFont: true);
    expect(tester.takeException(), isNull);
    expect(page(tester).maxScrollExtent, 0);
    for (var i = 0; i < 5; i++) {
      await fit.reachable(tester, find.byKey(ValueKey('d$i')), size, 'd$i');
    }
    final grid = tester.getRect(find.byKey(const ValueKey('recipients-grid')));
    expect(
      tester.getRect(find.byKey(const ValueKey('d4'))).bottom,
      lessThanOrEqualTo(grid.bottom),
    );
    await fit.reachable(tester, find.text('Recent files'), size, 'recent');
    await fit.reachable(tester, find.text('Folders'), size, 'folders');
  });

  testWidgets('an iPhone has the four cards too, two by two; Folders '
      'opens the folder chooser and lists its files', (tester) async {
    final settings = app.current;
    app = FakeApp(apple: 'iPhone')..current = settings;
    send = FakeSend(app);
    addTearDown(send.dispose);
    joiner = FakeJoiner(app);
    app.fakeShell.folderPicked = [
      PickedFile(
        File('/tmp/picked/1/Trip/a.jpg'),
        temporary: true,
        folder: 'Trip',
      ),
    ];
    await pump(tester, wordFont: true);
    final file = tester.getRect(find.byKey(const ValueKey('action-file')));
    final media = tester.getRect(find.byKey(const ValueKey('action-media')));
    final text = tester.getRect(find.byKey(const ValueKey('action-text')));
    final folder = tester.getRect(find.byKey(const ValueKey('action-folder')));
    expect(text.top, file.top);
    expect(text.left, greaterThan(file.right));
    expect(media.top, greaterThan(file.bottom));
    expect(folder.top, media.top);
    await tester.tap(find.text('Media'));
    await tester.pumpAndSettle();
    expect(app.fakeShell.calls, ['chooseMediaToSend']);
    await tester.tap(find.text('Folders'));
    await tester.pumpAndSettle();
    expect(app.fakeShell.calls, ['chooseMediaToSend', 'chooseFolderToSend']);
    expect(send.prepared.single.folder, 'Trip');
  });

  testWidgets('with no device ticked all four cards are off', (tester) async {
    app.current = Settings(
      id: 'p1',
      name: 'Phone',
      folder: '/f',
      key: testKey.encode(),
    );
    send.rows = [row('mac1', 'MacBook Pro')];
    await pump(tester);
    final cards = actions(tester);
    expect(cards.folder, isTrue);
    expect(cards.media, isTrue);
    expect(cards.onFile, isNull);
    expect(cards.onFolder, isNull);
    expect(cards.onMedia, isNull);
    expect(cards.onText, isNull);
    expect(cards.recent, isTrue);
    expect(cards.onRecent, isNull);
    for (final label in ['Recent files', 'Files', 'Text', 'Media', 'Folders']) {
      await tester.tap(find.text(label), warnIfMissed: false);
    }
    await tester.pumpAndSettle();
    expect(app.fakeShell.calls, isEmpty);
    expect(find.byType(ComposePage), findsNothing);
  });

  testWidgets('nothing picked: no list', (tester) async {
    app.fakeShell.nextFiles = [];
    await pump(tester);
    await tester.tap(find.text('Files'));
    await tester.pump();
    expect(send.calls.where((call) => call.startsWith('prepare')), isEmpty);
  });

  testWidgets('a tap on a panel opens the page of what it is about: the '
      'send that travels, or the ones that wait', (tester) async {
    await pump(tester);
    send.set(running: true);
    send.activeView = going([under('MacBook Pro')]);
    await tester.pump();
    await tester.tap(find.text('Sending to MacBook Pro'));
    expect(send.calls, contains('showCurrent'));

    send.calls.clear();
    send.waits = const Waiting(
      targets: ['MacBook Pro'],
      count: 1,
      left: Duration(minutes: 9),
    );
    send.activeView = null;
    send.set(running: false);
    await tester.pump();
    await tester.tap(find.text('Waiting for MacBook Pro'));
    expect(send.calls, ['showWaiting']);
  });

  testWidgets('a tap on the panel of files that arrive opens the page of '
      'the arrival', (tester) async {
    await pump(tester);
    app.set(receiving: 'Receiving file 1 of 2…');
    await tester.pump();
    await tester.tap(find.text('Receiving from Pixel 8'));
    expect(app.calls, contains('showArrival'));
    expect(send.calls.where((call) => call == 'showCurrent'), isEmpty);
  });

  testWidgets('the popup of an arrival comes up over the screen', (
    tester,
  ) async {
    await pump(tester);
    app.show(
      const Arrival(
        from: 'MacBook Pro',
        count: 1,
        bytes: 1200000,
        files: [FileView(name: 'a.pdf', bytes: 1200000)],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ArrivalDetail), findsOneWidget);
    app.show(null);
    await tester.pumpAndSettle();
    expect(find.byType(ArrivalDetail), findsNothing);
  });

  testWidgets('files that were saved are said in a panel, and once that '
      'was shown long enough it is gone', (tester) async {
    final at = DateTime(2026, 11, 29, 14);
    app.lastEnded = Arrival(
      from: 'MacBook Pro',
      count: 1,
      bytes: 1200000,
      over: true,
      ok: true,
      saved: 1,
      ended: at,
      files: const [FileView(name: 'a.pdf', bytes: 1200000)],
    );
    await pump(tester);
    expect(find.text('Files saved'), findsOneWidget);
    expect(card(tester).tone, PanelTone.good);
    app.gone = at;
    app.set();
    await tester.pump();
    expect(find.byType(HomePanel), findsNothing);
  });

  testWidgets('a problem does not hide the arrival: its panel still opens '
      'the page of the files that arrive', (tester) async {
    await pump(tester);
    app.set(
      problem: 'Port 8765 is in use.',
      receiving: 'Receiving file 1 of 2…',
    );
    await tester.pump();
    expect(find.byType(ProblemStrip), findsOneWidget);
    await tester.tap(find.text('Receiving from Pixel 8'));
    expect(app.calls, contains('showArrival'));
  });

  testWidgets('with a send under way and files arriving, each has its own '
      'panel, and each opens its own page', (tester) async {
    await pump(tester);
    app.set(receiving: 'Receiving file 1 of 2…');
    send.set(running: true);
    send.activeView = going([under('MacBook Pro')]);
    await tester.pump();
    expect([for (final p in panels(tester)) p.id], ['sending', 'receiving']);
    await tester.tap(find.text('Sending to MacBook Pro'));
    expect(send.calls, contains('showCurrent'));
    expect(app.calls, isNot(contains('showArrival')));
    await tester.tap(find.text('Receiving from Pixel 8'));
    expect(app.calls, contains('showArrival'));
  });

  testWidgets('a send that went well does not stay on home; one with '
      'something unsent stays until it was looked at, and a tap opens its '
      'page', (tester) async {
    await pump(tester);
    send.latestView = SendView(
      targets: const ['MacBook Pro'],
      files: const [FileView(name: 'a.pdf', bytes: 1200000)],
      phase: SendPhase.over,
      ok: true,
      ended: DateTime(2026, 11, 29, 14),
      devices: const [DeviceView(name: 'MacBook Pro', stage: DeviceStage.sent)],
    );
    send.latestShowable = true;
    send.set();
    await tester.pump();
    expect(find.byType(HomePanel), findsNothing);
    expect(find.text('Files sent'), findsNothing);

    send.unsentView = SendView(
      targets: const ['MacBook Pro'],
      files: const [FileView(name: 'a.pdf', bytes: 1200000)],
      phase: SendPhase.over,
      ended: DateTime(2026, 11, 29, 14),
      devices: const [
        DeviceView(name: 'MacBook Pro', stage: DeviceStage.failed),
      ],
    );
    send.set();
    await tester.pump();
    expect(find.text('Delivery incomplete'), findsOneWidget);
    await tester.pump(const Duration(minutes: 1));
    await tester.tap(find.text('1 unsent · Review'));
    expect(send.calls, contains('showUndelivered'));
    send.unsentView = null;
    send.set();
    await tester.pump();
    expect(find.byType(HomePanel), findsNothing);
  });

  testWidgets('a text that was not sent: its panel opens its page, and the '
      'box for a text still has it', (tester) async {
    send
      ..unsent = 'Buy milk'
      ..unsentView = const SendView(
        targets: ['MacBook Pro'],
        files: [],
        phase: SendPhase.over,
        kind: OfferKind.text,
        devices: [DeviceView(name: 'MacBook Pro', stage: DeviceStage.failed)],
      );
    await pump(tester);
    await tester.tap(find.text('Text not sent · Review'));
    await tester.pumpAndSettle();
    expect(send.calls, contains('showUndelivered'));
    send.calls.clear();
    await tester.tap(find.byKey(const ValueKey('action-text')));
    await tester.pumpAndSettle();
    expect(find.byType(ComposePage), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Buy milk'), findsOneWidget);
  });

  testWidgets('the popup of a send comes up over the screen', (tester) async {
    await pump(tester);
    expect(find.byType(SendPage), findsNothing);
    send.show(
      const SendView(
        targets: ['MacBook Pro'],
        phase: SendPhase.choosing,
        files: [FileView(name: 'a.pdf', bytes: 1200000)],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SendPage), findsOneWidget);
    expect(find.text('Review before sending'), findsOneWidget);
    send.show(null);
    await tester.pumpAndSettle();
    expect(find.byType(SendPage), findsNothing);
  });

  testWidgets('Files with nothing picked sends nothing', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Files'));
    await tester.pump();
    expect(send.calls, isEmpty);
  });

  testWidgets('Text opens with the text that was not sent, and says '
      'where it goes', (tester) async {
    send.unsent = 'Buy milk';
    await pump(tester);
    await tester.tap(find.text('Text'));
    await tester.pumpAndSettle();
    expect(find.byType(ComposePage), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Buy milk'), findsOneWidget);
    expect(find.widgetWithText(Envelope, 'MacBook Pro'), findsOneWidget);
  });

  testWidgets('Text names every chosen device', (tester) async {
    app.current = app.current.copyWith(
      targets: const [
        SavedDevice(id: 'mac1', name: 'MacBook Pro'),
        SavedDevice(id: 'pc2', name: 'PC'),
      ],
    );
    await pump(tester);
    await tester.tap(find.text('Text'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(Envelope, 'MacBook Pro, PC'), findsOneWidget);
    expect(find.widgetWithText(TxButton, 'Send to 2 devices'), findsOneWidget);
  });

  testWidgets('Text opens the composer and sends what it gives back, with '
      'the draft it showed', (tester) async {
    send.unsent = 'draft';
    await pump(tester);
    await tester.tap(find.text('Text'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Buy milk');
    await tester.pump();
    await tester.tap(find.widgetWithText(TxButton, 'Send'));
    await tester.pumpAndSettle();
    expect(send.sentText, 'Buy milk');
    expect(send.sentDraft, 'draft');
  });

  testWidgets('Text sends the typed text', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Text'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Buy milk');
    await tester.pump();
    await tester.tap(find.widgetWithText(TxButton, 'Send'));
    await tester.pumpAndSettle();
    expect(send.sentText, 'Buy milk');
    expect(send.sentDraft, '');
  });

  testWidgets('Text says what the box showed when it was opened, so '
      'that a text which came back meanwhile is not lost', (tester) async {
    send.unsent = 'Buy milk';
    await pump(tester);
    await tester.tap(find.text('Text'));
    await tester.pumpAndSettle();
    // Another text came back while the box was open.
    send.unsent = 'came back meanwhile';
    await tester.enterText(find.byType(TextField), 'Buy milk and bread');
    await tester.pump();
    await tester.tap(find.widgetWithText(TxButton, 'Send'));
    await tester.pumpAndSettle();
    expect(send.sentText, 'Buy milk and bread');
    expect(send.sentDraft, 'Buy milk');
  });

  testWidgets('Escape leaves the composer, and the unsent text stays', (
    tester,
  ) async {
    send.unsent = 'Buy milk';
    await pump(tester);
    await tester.tap(find.text('Text'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Buy milk and bread');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(ComposePage), findsNothing);
    expect(send.calls, isEmpty);
    expect(send.unsent, 'Buy milk');
  });

  testWidgets('Text, then out again: nothing is sent', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Text'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Buy milk');
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(send.calls, isEmpty);
    expect(find.byType(ComposePage), findsNothing);
  });

  group('pulling down searches again', () {
    Future<void> pull(WidgetTester tester, Finder from) async {
      await tester.drag(from, const Offset(0, 300));
      // The indicator comes down, then lets go and turns.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('on a page that fits its screen: the search starts on '
        'release, and the sign stays until it has ended', (tester) async {
      await pump(tester);
      expect(find.byType(PullToSearch), findsOneWidget);
      send.calls.clear();
      send.searchHold = Completer<void>();
      await pull(tester, find.text('Send to'));
      expect(send.calls, ['search']);
      expect(find.byKey(const ValueKey('pull-sign')), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(find.byKey(const ValueKey('pull-sign')), findsOneWidget);
      send.searchHold!.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pull-sign')), findsNothing);
      expect(send.calls, ['search']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('from the foot too, and from the line under the devices', (
      tester,
    ) async {
      send.rows = [row('mac1', 'MacBook Pro', chosen: true)];
      await pump(tester);
      send.calls.clear();
      await pull(tester, find.text('What to send'));
      await tester.pumpAndSettle();
      expect(send.calls, ['search']);
      await pull(tester, find.text('1 online'));
      await tester.pumpAndSettle();
      expect(send.calls, ['search', 'search']);
    });

    testWidgets('not from a device: a pull that starts on a row of the '
        'list moves nothing and searches nothing, and the device keeps '
        'its tap', (tester) async {
      send.rows = [
        row('mac1', 'MacBook Pro', chosen: true),
        row('ipad', 'iPad'),
      ];
      await pump(tester);
      send.calls.clear();
      final heading = tester.getTopLeft(find.text('Send to')).dy;
      final finger = await tester.startGesture(
        tester.getCenter(find.text('iPad')),
      );
      await finger.moveBy(const Offset(0, 40));
      await finger.moveBy(const Offset(0, 200));
      await tester.pump();
      expect(tester.getTopLeft(find.text('Send to')).dy, heading);
      expect(find.byKey(const ValueKey('pull-sign')), findsNothing);
      await finger.up();
      await tester.pumpAndSettle();
      expect(send.calls, isEmpty);
      // The next pull, from an empty place, searches as ever.
      await pull(tester, find.text('What to send'));
      await tester.pumpAndSettle();
      expect(send.calls, ['search']);
      send.calls.clear();
      await tester.tap(find.text('iPad'));
      await tester.pump();
      expect(send.calls, ['toggle ipad']);
    });

    testWidgets('not from a list that scrolls and stands at its top: a '
        'swipe down inside it, which would scroll it back, searches '
        'nothing; scrolled down and swiped back to the top, it stops '
        'there', (tester) async {
      send.rows = [for (var i = 0; i < 12; i++) typedRow(i, chosen: i == 0)];
      await pump(tester, size: const Size(396, 840), wordFont: true);
      send.calls.clear();
      await pull(tester, find.text('Device 1'));
      await tester.pumpAndSettle();
      expect(send.calls, isEmpty);
      expect(rangeOf(tester), '1–4 of 12');
      // Down four rows, and back with one long swipe.
      final row = tester.getSize(find.byKey(const ValueKey('d0'))).height;
      await tester.drag(find.text('Device 2'), Offset(0, -4 * row));
      await tester.pumpAndSettle();
      expect(rangeOf(tester), '5–8 of 12');
      await pull(tester, find.text('Device 5'));
      await tester.pumpAndSettle();
      expect(rangeOf(tester), '1–4 of 12');
      expect(send.calls, isEmpty);
    });

    testWidgets('on a page that scrolls as a whole (a small phone with '
        'large text), from its top', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      send.rows = [row('mac1', 'MacBook Pro', chosen: true)];
      await pump(tester, size: const Size(320, 568));
      // The page itself scrolls here, and is longer than the screen.
      expect(page(tester).maxScrollExtent, greaterThan(0));
      send.calls.clear();
      await pull(tester, find.text('Send to'));
      await tester.pumpAndSettle();
      expect(send.calls, ['search']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('with no device found, on the empty card', (tester) async {
      await pump(tester);
      send.calls.clear();
      await pull(tester, find.text('No devices yet'));
      await tester.pumpAndSettle();
      expect(send.calls, ['search']);
    });

    testWidgets('the whole page comes down with the finger, stays down a '
        'little while the search runs, and goes back when it has ended', (
      tester,
    ) async {
      send.rows = [row('mac1', 'MacBook Pro', chosen: true)];
      await pump(tester);
      send.calls.clear();
      send.searchHold = Completer<void>();
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      final heading = top('Send to');
      final device = top('MacBook Pro');
      final foot = top('What to send');

      // Pulled from the heading: everything moves, the list too.
      final finger = await tester.startGesture(
        tester.getCenter(find.text('Send to')),
      );
      await finger.moveBy(const Offset(0, 40));
      await finger.moveBy(const Offset(0, 200));
      await tester.pump();
      final moved = top('Send to') - heading;
      expect(moved, greaterThan(40));
      expect(top('MacBook Pro') - device, moved);
      expect(top('What to send') - foot, moved);

      await finger.up();
      expect(send.calls, ['search']);
      // It goes from where it was let go to where it waits, and at no
      // moment higher than that: never to the top and down again.
      var last = moved;
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 25));
        final now = top('Send to') - heading;
        expect(now, lessThanOrEqualTo(last + 0.01));
        expect(now, greaterThanOrEqualTo(PullToSearch.held - 0.01));
        last = now;
      }
      expect(last, closeTo(PullToSearch.held, 0.01));
      expect(find.byKey(const ValueKey('pull-sign')), findsOneWidget);
      expect(send.calls, ['search']);

      send.searchHold!.complete();
      await tester.pumpAndSettle();
      expect(top('Send to'), heading);
      expect(top('MacBook Pro'), device);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a small pull that is let go searches nothing', (tester) async {
      await pump(tester);
      send.calls.clear();
      await tester.drag(find.text('Send to'), const Offset(0, 30));
      await tester.pumpAndSettle();
      expect(send.calls, isEmpty);
    });
  });

  testWidgets('the gear opens the settings, and Back returns', (tester) async {
    await pump(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.byType(PhoneSettings), findsOneWidget);
    expect(find.text('This phone'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(PhoneSettings), findsNothing);
    expect(find.text('Files'), findsOneWidget);
  });

  group('the tutorial', () {
    const help = 'How to use File Syncer';
    const watch = 'Watch how it works';

    void keyless({String? language}) => app.current = Settings(
      id: 'p1',
      name: 'Pixel 8',
      folder: '/storage/emulated/0/Download/File Syncer',
      language: language,
    );

    /// The guide is opened from Settings, where the ? is.
    Future<void> openHelp(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(app.strings.tutorialTitle));
      await tester.pumpAndSettle();
    }

    testWidgets('the clock stands between the look and the gear; it opens '
        'Activity over home, and Back comes to the same home with the '
        'focus on the clock', (tester) async {
      await pump(tester);
      expect(find.byTooltip(help), findsNothing);
      final button = find.byTooltip('Activity');
      expect(button, findsOneWidget);
      expect(
        tester
            .widget<MastheadButton>(
              find.ancestor(of: button, matching: find.byType(MastheadButton)),
            )
            .symbol,
        Symbol.history,
      );
      final look = tester.getRect(find.byKey(const ValueKey('bar-appearance')));
      final gear = tester.getRect(find.byTooltip('Settings'));
      final clock = tester.getRect(button);
      expect(clock.size, gear.size);
      expect(clock.size, const Size(44, 44));
      expect(clock.top, gear.top);
      expect(gear.left - clock.right, 8);
      expect(clock.left - look.right, 8);
      final home = tester.state(find.byType(RecipientList));
      // Reached with the keyboard: the focus is on it, and Enter opens.
      FocusNode focus() => Focus.of(
        tester.element(
          find.descendant(of: button, matching: find.byType(SymbolIcon)),
        ),
      );
      focus().requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(ActivityScreen), findsOneWidget);
      expect(find.text('No activity yet'), findsNothing, reason: 'no database');
      await tester.tap(find.byTooltip('Back to home'));
      await tester.pumpAndSettle();
      expect(find.byType(ActivityScreen), findsNothing);
      expect(tester.state(find.byType(RecipientList)), same(home));
      expect(focus().hasPrimaryFocus, isTrue);
    });

    testWidgets('a tap on the clock and Back leave nothing focused: the '
        'clock is not drawn as if the keyboard were on it', (tester) async {
      await pump(tester);
      final button = find.byTooltip('Activity');
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(ActivityScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Back to home'));
      await tester.pumpAndSettle();
      expect(find.byType(ActivityScreen), findsNothing);
      expect(
        Focus.of(
          tester.element(
            find.descendant(of: button, matching: find.byType(SymbolIcon)),
          ),
        ).hasFocus,
        isFalse,
      );
    });

    testWidgets('the ? is at the top right of Settings, on every section, '
        'and coming back from the guide keeps the section', (tester) async {
      await pump(tester);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      for (final tab in SettingsTab.values) {
        final segment = find.byKey(ValueKey('segment-$tab'));
        await tester.ensureVisible(segment);
        await tester.pump();
        await tester.tap(segment);
        await tester.pumpAndSettle();
        final mark = find.byTooltip(help);
        expect(mark, findsOneWidget, reason: '$tab');
        expect(
          tester.getRect(mark).right,
          greaterThan(tester.getRect(find.byType(PhoneSettings)).right - 40),
        );
        await tester.tap(mark);
        await tester.pumpAndSettle();
        expect(find.byType(HelpPage), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byType(HelpPage), findsNothing);
        expect(
          tester
              .widget<Segmented<SettingsTab>>(
                find.byKey(const ValueKey('settings-tabs')),
              )
              .value,
          tab,
        );
      }
    });

    testWidgets('Help → View activity opens the same history', (tester) async {
      await pump(tester);
      await openHelp(tester);
      final button = find.byKey(const ValueKey('help-activity'));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      expect(find.text('View activity'), findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(ActivityScreen), findsOneWidget);
    });

    testWidgets('the ? in Settings opens the short guide, and nothing '
        'plays; Watch how it works there opens the film', (tester) async {
      final player = fakeFilm();
      await pump(tester);
      await openHelp(tester);
      expect(find.byType(HelpPage), findsOneWidget);
      expect(find.byType(TutorialPage), findsNothing);
      expect(player.calls, isEmpty);
      await tester.ensureVisible(find.byKey(const ValueKey('help-watch')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('help-watch')));
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsOneWidget);
      expect(player.calls, ['open']);
      // Back from the film is the guide, back from the guide is
      // Settings, and back from them home.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsNothing);
      expect(find.byType(HelpPage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(HelpPage), findsNothing);
      expect(find.byType(PhoneSettings), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Files'), findsOneWidget);
    });

    testWidgets('files that arrive while the film plays: their page comes '
        'over it, and the film waits', (tester) async {
      final player = fakeFilm();
      await pump(tester);
      await openHelp(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('help-watch')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('help-watch')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tutorial-start')));
      await tester.pump();
      expect(player.playing, isTrue);
      app.show(
        const Arrival(
          from: 'MacBook Pro',
          count: 1,
          bytes: 1200000,
          files: [FileView(name: 'a.pdf', bytes: 1200000)],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ArrivalDetail), findsOneWidget);
      expect(find.text('Receiving').hitTestable(), findsOneWidget);
      expect(player.playing, isFalse);
      expect(player.calls.last, 'pause');
      // The page goes: the film is there again, and still waits.
      app.show(null);
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsOneWidget);
      expect(player.playing, isFalse);
    });

    testWidgets('the first start offers it under the two ways', (tester) async {
      final player = fakeFilm();
      keyless();
      await pump(tester);
      expect(find.byTooltip(help), findsNothing);
      final first = tester.getRect(find.text('Set up my first device'));
      final add = tester.getRect(find.text('Join my devices'));
      final film = tester.getRect(find.text(watch));
      expect(add.top, greaterThan(first.bottom));
      expect(film.top, greaterThan(add.bottom));
      await tester.tap(find.text(watch));
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsOneWidget);
      expect(player.calls, ['open']);
      expect(app.calls, isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Connect your devices'), findsOneWidget);
    });

    for (final lang in Lang.values) {
      testWidgets('at 320 × 568 in ${lang.code} at text ×2 the first '
          'start\'s button keeps its words whole, and the two buttons of '
          'home stay in reach', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        const size = Size(320, 568);
        keyless(language: lang.code);
        final s = app.strings;
        await pump(tester, size: size, wordFont: true);
        expect(tester.takeException(), isNull);
        await fit.reachable(tester, find.text(s.watchTutorial), size, 'watch');
        fit.whole(tester, find.text(s.watchTutorial), 'watch');
        fit.wordsWhole(tester, 'the first start, ${lang.code} ×2');

        app.current = app.current.copyWith(key: testKey.encode());
        app.set();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await fit.reachable(
          tester,
          find.byTooltip(s.activity),
          size,
          'activity',
        );
        await fit.reachable(tester, find.byTooltip(s.settings), size, 'gear');
        // The app's name is whole beside them.
        fit.whole(tester, find.text('File Syncer'), 'the name');
        expect(
          tester.getRect(find.text('File Syncer')).right,
          lessThanOrEqualTo(tester.getRect(find.byTooltip(s.activity)).left),
        );
      });
    }
  });

  testWidgets('without file access the screen says why it is needed and '
      'offers to allow it; the rest shows once it is given', (tester) async {
    access = false;
    app.current = app.current.copyWith(
      folder: '/storage/emulated/0/Download/File Syncer',
    );
    await pump(tester);
    expect(
      find.text(
        'Allow file access so File Syncer can save incoming files to '
        'Download/File Syncer.',
      ),
      findsOneWidget,
    );
    // The design's page: a folder in the tinted square, and the folder
    // again on the one button, across the page.
    expect(
      find.byWidgetPredicate(
        (w) => w is SymbolIcon && w.symbol == Symbol.folder,
      ),
      findsNWidgets(2),
    );
    expect(find.byType(TxButton), findsOneWidget);
    expect(find.text('Files'), findsNothing);
    expect(find.byTooltip('Settings'), findsNothing);
    // The heading says what it is for, the button what it does; nothing
    // puts the question off.
    expect(find.text('Save incoming files'), findsOneWidget);
    expect(find.text('Allow file access'), findsOneWidget);
    expect(find.text('File Syncer'), findsOneWidget, reason: 'the bar');
    await tester.tap(find.widgetWithText(TxButton, 'Allow file access'));
    await tester.pumpAndSettle();
    expect(asked, 1);
    expect(find.text('Files'), findsOneWidget);
  });

  for (final lang in Lang.values) {
    testWidgets('the request for file access fits in "${lang.code}"', (
      tester,
    ) async {
      access = false;
      app.current = app.current.copyWith(language: lang.code);
      for (final size in const [Size(320, 640), Size(800, 360)]) {
        await pump(tester, size: size);
        expect(tester.takeException(), isNull, reason: '$size');
      }
    });
  }

  testWidgets('the phone shows a problem in a strip above everything else, '
      'and no notifications hint', (tester) async {
    send.waits = const Waiting(
      targets: ['MacBook Pro'],
      count: 1,
      left: Duration(minutes: 9),
    );
    app.set(problem: 'Port 8765 is in use.', hint: 'Notifications are off.');
    await pump(tester);
    expect(find.text('Port 8765 is in use.'), findsOneWidget);
    expect(find.text('Notifications are off.'), findsNothing);
    expect(find.text('Waiting for MacBook Pro'), findsOneWidget);
    expect(
      tester.getRect(find.text('Port 8765 is in use.')).bottom,
      lessThan(tester.getRect(find.text('Waiting for MacBook Pro')).top),
    );
    expect(
      tester.getRect(find.byType(ProblemStrip)).bottom,
      lessThan(tester.getRect(find.text('Send to')).top),
    );

    app.set(hint: 'Notifications are off.');
    await tester.pump();
    expect(find.byType(ProblemStrip), findsNothing);
  });

  testWidgets('with the system\'s language chosen, a change of the system\'s '
      'language while the app runs is on home at once', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('en')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final system = FakeApp(
      systemLanguages: () => [
        for (final locale in tester.platformDispatcher.locales)
          locale.languageCode,
      ],
    )..current = app.current.copyWith(language: null);
    final sending = FakeSend(system);
    addTearDown(sending.dispose);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      LocalizedApp(
        app: system,
        phone: true,
        home: HomeScreen(
          app: system,
          send: sending,
          joiner: FakeJoiner(system),
          hasAccess: () async => true,
          askAccess: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(en.sendFiles), findsOneWidget);

    tester.platformDispatcher.localesTestValue = const [Locale('ru')];
    await tester.pumpAndSettle();
    expect(find.text(ru.sendFiles), findsOneWidget);
    expect(find.text(en.sendFiles), findsNothing);
    // The menus and the notification that the system shows follow too.
    expect(system.fakeShell.menus.last, Lang.ru);
  });

  testWidgets('a problem with receiving is shown as a warning', (tester) async {
    await pump(tester);
    app.set(
      problem: "Other devices can't find this phone. Check that Wi-Fi is on.",
    );
    await tester.pump();
    expect(find.textContaining("can't find this phone"), findsOneWidget);
    expect(
      tester
          .widgetList<SymbolIcon>(
            find.descendant(
              of: find.byType(ProblemStrip),
              matching: find.byType(SymbolIcon),
            ),
          )
          .map((icon) => icon.symbol),
      [Symbol.alert],
    );
    expect(tester.takeException(), isNull);
  });

  group('the first start', () {
    /// A phone that has no key yet: new to the user's devices.
    void keyless() => app.current = Settings(
      id: 'p1',
      name: 'Pixel 8',
      folder: app.current.folder,
    );

    Finder button(String label) => find.widgetWithText(TxButton, label);
    final first = find.byKey(const ValueKey('step-first'));
    final join = find.byKey(const ValueKey('step-join'));

    testWidgets('the first start has the app\'s bar, its mark, the two '
        'ways as large rows with their signs and hints, the film\'s link, '
        'and nothing else', (tester) async {
      final handle = tester.ensureSemantics();
      keyless();
      await pump(tester);
      expect(find.text('File Syncer'), findsOneWidget);
      expect(find.byType(BrandMark), findsWidgets);
      expect(find.text('Connect your devices'), findsOneWidget);
      expect(find.text(en.circleSetupText), findsOneWidget);
      for (final (row, sign, title, hint) in [
        (
          first,
          Symbol.plus,
          'Set up my first device',
          'Choose this on one device only: your first.',
        ),
        (
          join,
          Symbol.keypad,
          'Join my devices',
          'File Syncer is already on another device? Enter its code here.',
        ),
      ]) {
        expect(
          tester
              .widget<SymbolIcon>(
                find.descendant(of: row, matching: find.byType(SymbolIcon)),
              )
              .symbol,
          sign,
        );
        expect(
          find.descendant(of: row, matching: find.text(title)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: row, matching: find.text(hint)),
          findsOneWidget,
        );
        expect(find.bySemanticsLabel('$title. $hint'), findsOneWidget);
      }
      expect(
        tester.getTopLeft(join).dy,
        greaterThan(tester.getBottomLeft(first).dy),
      );
      // And, lesser than the two, the film that shows them.
      final film = tester.widget<PrefsLink>(
        find.byKey(const ValueKey('watch-tutorial')),
      );
      expect(film.label, 'Watch how it works');
      expect(film.symbol, Symbol.play);
      // Nothing to go back to, no settings, nothing to send with, and no
      // way to put the choice off.
      expect(find.byType(IconButton), findsNothing);
      expect(find.byType(AppButton), findsNothing);
      expect(find.byType(TxButton), findsNothing);
      expect(find.byTooltip('Settings'), findsNothing);
      expect(find.text('Files'), findsNothing);
      expect(find.byType(RecipientList), findsNothing);
      expect(find.byType(HomePanels), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(app.calls, isEmpty);
      expect(send.calls, isEmpty);
      handle.dispose();
    });

    testWidgets('Set up my first device makes a key and shows the main '
        'screen', (tester) async {
      keyless();
      await pump(tester);
      await tester.tap(first);
      await tester.pumpAndSettle();
      expect(app.calls, ['startFirstDevice']);
      expect(app.hasKey, isTrue);
      expect(find.text('Connect your devices'), findsNothing);
      expect(find.text('Files'), findsOneWidget);
      expect(find.byTooltip('Settings'), findsOneWidget);
      // With nothing chosen yet, a lone device would be chosen at once.
      expect(send.calls, ['search']);
    });

    testWidgets('with a device chosen before, as a phone updated from '
        'version 1 has, Set up my first device looks for the devices at '
        'once, with the new key', (tester) async {
      keyless();
      app.current = app.current.copyWith(
        target: const SavedDevice(id: 'mac1', name: 'MacBook Pro'),
      );
      await pump(tester);
      await tester.tap(first);
      await tester.pumpAndSettle();
      expect(app.calls, ['startFirstDevice']);
      expect(find.text('Files'), findsOneWidget);
      expect(send.calls, ['search']);
    });

    testWidgets('Join my devices: wrong digits say so; right ones lead to '
        'the main screen', (tester) async {
      keyless();
      await pump(tester);
      await tester.tap(join);
      await tester.pumpAndSettle();
      expect(find.text(en.joinText), findsOneWidget);
      expect(find.text('Files'), findsNothing);
      await tester.enterText(find.byType(TextField), '418205');
      await tester.pump();

      joiner.result = JoinResult.noMatch;
      await tester.tap(button('Join devices'));
      await tester.pumpAndSettle();
      expect(find.text(en.joinNoMatch), findsOneWidget);
      expect(joiner.typed, ['418 205']);
      expect(app.hasKey, isFalse);
      expect(find.text('Files'), findsNothing);

      joiner.result = JoinResult.added;
      await tester.tap(button('Join devices'));
      await tester.pumpAndSettle();
      expect(find.text('Connected'), findsOneWidget);
      expect(find.text('Added: Pixel 8'), findsOneWidget);
      expect(app.calls, ['takeKey']);
      await tester.tap(button('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Files'), findsOneWidget);
      expect(find.text(en.joinText), findsNothing);
      expect(send.calls, contains('search'));
    });

    testWidgets('it comes after file access: nothing else is on the screen '
        'until the phone has its key', (tester) async {
      keyless();
      access = false;
      await pump(tester);
      expect(find.text('Connect your devices'), findsNothing);
      await tester.tap(find.widgetWithText(TxButton, 'Allow file access'));
      await tester.pumpAndSettle();
      expect(find.text('Connect your devices'), findsOneWidget);
      expect(find.text('Files'), findsNothing);
    });

    // Review Focus 3: file access, the first start and joining on small
    // phones, in each language, with the system's text as it is and twice
    // as large; in the test font, and in Roboto, where the screens decide
    // what fits as a phone does.
    for (final size in const [Size(320, 568), Size(320, 640)]) {
      for (final lang in Lang.values) {
        for (final scale in [1.0, 2.0]) {
          for (final roboto in const [false, true]) {
            testWidgets('${roboto ? 'in Roboto: ' : ''}'
                'file access, the first start and joining hold at '
                '${size.width.round()} × ${size.height.round()} in '
                '"${lang.code}" at text ×$scale', (tester) async {
              tester.platformDispatcher.textScaleFactorTestValue = scale;
              addTearDown(
                tester.platformDispatcher.clearTextScaleFactorTestValue,
              );
              keyless();
              app.current = app.current.copyWith(language: lang.code);
              access = false;
              final s = app.strings;
              await pump(tester, size: size, wordFont: roboto);
              void holds(String where) {
                expect(tester.takeException(), isNull, reason: where);
                fit.wordsWhole(tester, where);
              }

              Future<void> reachable(String label) => fit.reachable(
                tester,
                find.widgetWithText(TxButton, label),
                size,
                label,
              );
              void whole(String text) =>
                  fit.whole(tester, find.text(text), text);

              holds('file access');
              whole(s.accessTitle);
              whole(s.needsAccess(phoneFolderShown(app.settings.folder)));
              await reachable(s.allowAccess);
              await tester.tap(find.widgetWithText(TxButton, s.allowAccess));
              await tester.pumpAndSettle();

              holds('the first start');
              whole(s.codeSetupTitle);
              whole(s.circleSetupText);
              whole(s.firstDeviceHint);
              whole(s.joinMineHint);
              await fit.reachable(tester, first, size, 'first');
              await fit.reachable(tester, join, size, 'join');
              await fit.reachable(
                tester,
                find.byKey(const ValueKey('watch-tutorial')),
                size,
                'film',
              );
              await tester.ensureVisible(join);
              await tester.pump();
              await tester.tap(join);
              await tester.pumpAndSettle();

              holds('the join page');
              whole(s.joinMine);
              whole(s.sixDigitCode);
              whole(s.joinText);
              await fit.reachable(
                tester,
                find.byType(TextField),
                size,
                'field',
              );
              await tester.enterText(find.byType(TextField), '418205');
              await tester.pump();
              await reachable(s.joinButton);
              joiner.hold = Completer<void>();
              await tester.tap(find.widgetWithText(TxButton, s.joinButton));
              await tester.pump();
              holds('looking');
              whole(s.joinLooking);
              joiner.result = JoinResult.newDigits;
              joiner.hold!.complete();
              joiner.hold = null;
              await tester.pumpAndSettle();
              holds('the answer');
              whole(s.joinNewDigits);
              await reachable(s.joinButton);
              joiner.result = JoinResult.added;
              await tester.tap(find.widgetWithText(TxButton, s.joinButton));
              await tester.pumpAndSettle();
              holds('added');
              whole(s.addedName('Pixel 8'));
              await reachable(s.done);
              await tester.tap(find.widgetWithText(TxButton, s.done));
              await tester.pumpAndSettle();
              expect(find.byType(RecipientList), findsOneWidget);
              holds('home');
            });
          }
        }
      }
    }
  });

  group('a transfer under way', () {
    const far = Transfer(
      done: 4200000000,
      total: 10000000000,
      speed: 31000000,
      left: Duration(minutes: 3, seconds: 10),
    );

    testWidgets('while a send runs its panel shows how far it is; stopping '
        'it is on its page, not on home', (tester) async {
      await pump(tester);
      send.set(running: true);
      send.activeView = going([under('MacBook Pro', progress: far)]);
      await tester.pump();
      expect(card(tester).fraction, 0.42);
      expect(find.text('42%'), findsOneWidget);
      expect(find.text('5.8 GB left · ~4 min'), findsOneWidget);
      expect(find.text('Stop sending'), findsNothing);
    });

    testWidgets('before there is anything to measure the panel has no bar '
        'and no figure', (tester) async {
      await pump(tester);
      send.set(running: true);
      send.activeView = going([under('MacBook Pro', step: SendStage.looking)]);
      await tester.pump();
      expect(card(tester).fraction, isNull);
      expect(find.byKey(const ValueKey('panel-bar')), findsNothing);
      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('while files arrive their panel shows how far they are', (
      tester,
    ) async {
      await pump(tester);
      app.arriving = const Transfer(done: 1000000000, total: 4000000000);
      app.set(receiving: 'Receiving file 1 of 2…');
      await tester.pump();
      expect(card(tester).fraction, 0.25);
      expect(card(tester).tone, PanelTone.incoming);
      expect(find.text('Stop receiving'), findsNothing);
    });

    testWidgets('when it is over the panel is gone', (tester) async {
      await pump(tester);
      send.set(running: true);
      send.activeView = going([under('MacBook Pro', progress: far)]);
      await tester.pump();
      expect(find.byType(HomePanel), findsOneWidget);
      send.activeView = null;
      send.set(
        running: false,
        lastSent: ('Sent 1 to MacBook Pro.', DateTime(2026, 12, 2, 10)),
      );
      await tester.pump();
      expect(find.byType(HomePanel), findsNothing);
      expect(find.text('Send to'), findsOneWidget);
    });

    testWidgets('in Russian: the panel', (tester) async {
      app.current = app.current.copyWith(language: 'ru');
      await pump(tester);
      app.arriving = const Transfer(done: 1000000000, total: 4000000000);
      app.set(receiving: 'Receiving file 1 of 2…');
      await tester.pump();
      expect(find.text('Получение от Pixel 8'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
  group('on an iPad', () {
    for (final size in const [Size(1366, 1024), Size(1024, 1366)]) {
      testWidgets('${size.width.toInt()} wide: the page is 720 wide in the '
          'middle, with its top line and its content in one column', (
        tester,
      ) async {
        app = FakeApp(apple: 'iPad')
          ..current = FakeApp().current.copyWith(name: 'iPad', target: mac);
        send = FakeSend(app)..rows = [row('mac1', 'MacBook Pro', chosen: true)];
        await pump(tester, size: size);
        final side = (size.width - 720) / 2 + 30;
        expect(tester.getRect(find.byType(RecipientList)).left, side);
        expect(tester.getRect(find.byType(RecipientList)).width, 660);
        expect(
          tester.getRect(find.byType(SendActions)).right,
          size.width - side,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('sends that wait for their device', () {
    const waiting = Waiting(
      targets: ['MacBook Pro'],
      count: 2,
      left: Duration(minutes: 9),
    );
    const line = 'Waiting for MacBook Pro';

    testWidgets('the panel says whom they wait for and for how long, as a '
        'clock, and has no bar', (tester) async {
      await pump(tester);
      send.waits = waiting;
      send.set();
      await tester.pump();
      expect(find.text(line), findsOneWidget);
      expect(
        find.text('9:00 left to reconnect · 2 sends waiting'),
        findsOneWidget,
      );
      expect(card(tester).tone, PanelTone.held);
      expect(find.byKey(const ValueKey('panel-bar')), findsNothing);
    });

    testWidgets('more can be sent meanwhile, also to another device', (
      tester,
    ) async {
      send.rows = [
        row('mac1', 'MacBook Pro', chosen: true),
        row('ipad', 'iPad'),
      ];
      await pump(tester);
      send.waits = waiting;
      send.set();
      await tester.pump();
      expect(actions(tester).onFile, isNotNull);
      expect(actions(tester).onText, isNotNull);
      for (final row in tester.widgetList<RecipientTile>(
        find.byType(RecipientTile),
      )) {
        expect(row.onTap, isNotNull);
      }
    });

    testWidgets('a send in front and files that arrive come first; the '
        'waiting is behind View all, and back when they are over', (
      tester,
    ) async {
      await pump(tester);
      send
        ..waits = waiting
        ..apart = waiting;
      send.set(running: true);
      send.activeView = going([under('MacBook Pro')]);
      app.set(receiving: 'Receiving file 1 of 2…');
      await tester.pump();
      expect([for (final p in panels(tester)) p.id], ['sending', 'receiving']);
      expect(find.text(line), findsNothing);
      await tester.tap(find.text('View all 3 transfers'));
      expect(send.calls, contains('showWaiting'));
      // A finger gets 48: the line and a little over it.
      final more = tester.getRect(find.byKey(const ValueKey('panels-more')));
      for (final y in [more.bottom - 47.5, more.bottom - 0.5]) {
        send.calls.clear();
        await tester.tapAt(Offset(more.center.dx, y));
        expect(send.calls, contains('showWaiting'), reason: '$y');
      }

      send.activeView = null;
      send.set(running: false);
      app.set();
      await tester.pump();
      expect(find.text(line), findsOneWidget);
      expect(find.byKey(const ValueKey('panels-more')), findsNothing);
    });

    testWidgets('what did not go meanwhile has its own panel beside the '
        'waiting, and the whole fits a small phone in Russian and Serbian', (
      tester,
    ) async {
      for (final (code, s) in [('ru', ru), ('sr', sr)]) {
        app.current = app.current.copyWith(language: code);
        send.waits = Waiting(
          targets: const ['MacBook Pro', 'Pixel 8'],
          count: 12,
          left: const Duration(minutes: 10),
          since: DateTime(2026, 12, 3, 10),
          vpn: true,
        );
        send.unsentView = const SendView(
          targets: ['iPad'],
          files: [FileView(name: 'a.pdf', bytes: 1200000)],
          phase: SendPhase.over,
          devices: [DeviceView(name: 'iPad', stage: DeviceStage.failed)],
        );
        await pump(tester, size: const Size(320, 640), wordFont: true);
        expect(find.text(s.deliveryIncomplete), findsOneWidget, reason: code);
        expect(
          find.text(s.waitingFor(s.names(['MacBook Pro', 'Pixel 8']))),
          findsOneWidget,
          reason: code,
        );
        expect(tester.takeException(), isNull, reason: code);
        fit.wordsWhole(tester, code);
      }
    });

    testWidgets('a problem stands above and hides nothing', (tester) async {
      await pump(tester);
      send.waits = waiting;
      send.set();
      app.set(problem: 'Port 8765 is in use.');
      await tester.pump();
      expect(find.text('Port 8765 is in use.'), findsOneWidget);
      expect(find.text(line), findsOneWidget);
    });
  });

  group('what another app shared', () {
    late Directory dir;
    final en = stringsOf(Lang.en);
    const longName =
        'Quarterly-report-final-version-with-a-very-long-name.docx';

    setUp(() => dir = Directory.systemTemp.createTempSync('home_shared'));
    tearDown(() => dir.deleteSync(recursive: true));

    PickedFile named(String name, {int bytes = 1200000, bool copy = false}) {
      final file = File('${dir.path}/$name');
      final raf = file.openSync(mode: FileMode.write);
      raf.truncateSync(bytes);
      raf.closeSync();
      return PickedFile(file, temporary: copy);
    }

    List<PickedFile> three() => [
      named('a.jpg'),
      named('b.pdf'),
      named('c.mp4'),
    ];

    void noneTicked() => app.current = app.current.copyWith(targets: const []);

    TxButton button(WidgetTester tester, String label) =>
        tester.widget<TxButton>(find.widgetWithText(TxButton, label));

    testWidgets('with no device ticked the files stand in a panel in place '
        'of the cards: how many, how big, what to do; Review is off', (
      tester,
    ) async {
      noneTicked();
      await send.share(Shared.files(three()));
      await pump(tester);
      expect(find.byType(SharedPanel), findsOneWidget);
      expect(find.byType(SendActions), findsNothing);
      expect(find.text('3 files ready to send'), findsOneWidget);
      expect(find.text('3.6 MB'), findsOneWidget);
      expect(find.text(en.sharedChoose), findsOneWidget);
      expect(button(tester, 'Review').onPressed, isNull);
      expect(button(tester, 'Cancel').onPressed, isNotNull);
      expect(send.calls.where((call) => call.startsWith('prepare')), isEmpty);
    });

    testWidgets('one file stands by its name', (tester) async {
      noneTicked();
      await send.share(Shared.files([named('holiday-in-the-mountains.mp4')]));
      await pump(tester);
      expect(find.text('holiday-in-the-mountains.mp4'), findsOneWidget);
      expect(find.text('Ready to send · 1.2 MB'), findsOneWidget);
    });

    testWidgets('once a device is ticked Review lists the files, and the '
        'cards are back', (tester) async {
      noneTicked();
      await send.share(Shared.files(three()));
      await pump(tester);
      app.current = app.current.copyWith(targets: const [mac]);
      send.set();
      await tester.pump();
      expect(find.text(en.sharedChoose), findsNothing);
      await tester.tap(find.widgetWithText(TxButton, 'Review'));
      await tester.pumpAndSettle();
      expect(send.calls, contains('prepare 3'));
      expect(send.held, isNull);
      expect(find.byType(SharedPanel), findsNothing);
      expect(find.byType(SendActions), findsOneWidget);
    });

    testWidgets('Cancel lets go of the files: the copies are deleted and '
        'the cards are back', (tester) async {
      noneTicked();
      final copy = named('a.jpg', copy: true);
      await send.share(Shared.files([copy, named('b.pdf')]));
      await pump(tester);
      await tester.tap(find.widgetWithText(TxButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(send.held, isNull);
      expect(copy.file.existsSync(), isFalse);
      expect(find.byType(SharedPanel), findsNothing);
      expect(find.byType(SendActions), findsOneWidget);
    });

    testWidgets('while another send is under way the panel says so, and '
        'Review is off', (tester) async {
      send.busySending = true;
      await send.share(Shared.files(three()));
      await pump(tester);
      expect(find.text(en.sharedBusy), findsOneWidget);
      expect(button(tester, 'Review').onPressed, isNull);
    });

    testWidgets('the panel stays through a turn of the phone, a change of '
        'the look and a stay in the background', (tester) async {
      noneTicked();
      await send.share(Shared.files(three()));
      await pump(tester);
      await pump(tester, size: const Size(844, 390));
      expect(tester.takeException(), isNull);
      expect(find.text('3 files ready to send'), findsOneWidget);
      await fit.reachable(
        tester,
        find.widgetWithText(TxButton, 'Cancel'),
        const Size(844, 390),
        'Cancel, sideways',
      );
      await pump(tester, brightness: Brightness.dark);
      expect(find.text('3 files ready to send'), findsOneWidget);
      await leaveAndReturn(tester);
      expect(find.text('3 files ready to send'), findsOneWidget);
      expect(send.held!.files, hasLength(3));
    });

    testWidgets('a text, with a device ticked, opens the box for texts '
        'with the text in it; nothing is sent before Send', (tester) async {
      send.unsent = 'an older draft';
      await pump(tester);
      await send.share(const Shared.text('https://example.com/page'));
      await tester.pumpAndSettle();
      expect(find.byType(ComposePage), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'https://example.com/page',
      );
      expect(send.sentText, isNull);
      await tester.tap(find.widgetWithText(TxButton, 'Send'));
      await tester.pumpAndSettle();
      expect(send.sentText, 'https://example.com/page');
      // The older draft was not in this box: it stays where it is.
      expect(send.sentDraft, 'https://example.com/page');
    });

    testWidgets('a text that started the app opens the box too', (
      tester,
    ) async {
      await send.share(const Shared.text('hello'));
      await pump(tester);
      expect(find.byType(ComposePage), findsOneWidget);
      expect(find.text('hello'), findsOneWidget);
    });

    testWidgets('a text with no device ticked stands in the panel; once one '
        'is ticked Review opens the box with it', (tester) async {
      noneTicked();
      await send.share(const Shared.text('Buy milk\nand bread'));
      await pump(tester);
      expect(find.byType(ComposePage), findsNothing);
      expect(find.text('Text ready to send'), findsOneWidget);
      expect(find.text('Buy milk'), findsOneWidget);
      app.current = app.current.copyWith(targets: const [mac]);
      send.set();
      await tester.pump();
      expect(find.byType(ComposePage), findsNothing);
      await tester.tap(find.widgetWithText(TxButton, 'Review'));
      await tester.pumpAndSettle();
      expect(find.byType(ComposePage), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Buy milk\nand bread',
      );
      expect(send.held, isNull);
    });

    testWidgets('a text shared while the box is open with another one '
        'does not touch it: it is held', (tester) async {
      await pump(tester);
      await tester.tap(find.text('Text'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'my own words');
      await send.share(const Shared.text('shared words'));
      await tester.pumpAndSettle();
      expect(find.byType(ComposePage), findsOneWidget);
      expect(find.text('my own words'), findsOneWidget);
      expect(send.held!.text, 'shared words');
    });

    for (final lang in Lang.values) {
      for (final size in const [Size(396, 840), Size(320, 568)]) {
        for (final scale in [1.0, 2.0]) {
          for (final brightness in Brightness.values) {
            testWidgets('the panel in ${lang.code} on ${size.width.round()} × '
                '${size.height.round()} at text ×$scale, ${brightness.name}: '
                'no word is cut and both buttons take the tap', (tester) async {
              tester.platformDispatcher.textScaleFactorTestValue = scale;
              addTearDown(
                tester.platformDispatcher.clearTextScaleFactorTestValue,
              );
              app.current = app.current.copyWith(language: lang.code);
              final s = app.strings;
              send.rows = [
                row('mac1', 'MacBook Pro', chosen: true),
                row('ipad', 'iPad'),
              ];
              Future<void> check(String what, String title) async {
                await pump(
                  tester,
                  size: size,
                  brightness: brightness,
                  wordFont: true,
                );
                final why = '${lang.code} $size ×$scale $what';
                expect(tester.takeException(), isNull, reason: why);
                fit.wordsWhole(tester, why);
                expect(find.text(title), findsOneWidget, reason: why);
                if (title != longName) {
                  fit.whole(tester, find.text(title), '$why title');
                } else {
                  fit.notCutToNothing(tester, find.text(title), '$why title');
                }
                for (final label in [s.sharedReview, s.cancel]) {
                  final at = find.widgetWithText(TxButton, label);
                  fit.whole(tester, find.text(label), '$why $label');
                  await fit.reachable(tester, at, size, '$why $label');
                }
                await tester.pumpWidget(const SizedBox());
              }

              // No device ticked: the hint is there too.
              noneTicked();
              await send.share(Shared.files(three()));
              await check('files', s.sharedReady(3));
              await send.share(Shared.files([named(longName)]));
              await check('one file', longName);
              await send.share(
                const Shared.text('https://example.com/a/long/address'),
              );
              await check('text', s.sharedTextReady);
              // A device ticked and another send under way.
              app.current = app.current.copyWith(targets: const [mac]);
              send.busySending = true;
              await send.share(Shared.files(three()));
              await check('busy', s.sharedReady(3));
            });
          }
        }
      }
    }
  });

  group('the order of the devices, on Home', () {
    const names = [
      'MacBook Pro',
      'iPad',
      'Studio',
      'Tablet',
      'Pixel 8',
      'Desk',
    ];
    final hint = find.byKey(const ValueKey('reorder-hint'));
    final lifted = find.byKey(const ValueKey('lifted-tile'));
    Finder tile(String id) => find.byKey(ValueKey(id));
    List<String> order() => [for (final row in send.recipients) row.device.id];
    Map<String, Rect> cards(WidgetTester tester) => {
      for (final key in const [
        'action-file',
        'action-text',
        'action-media',
        'action-folder',
      ])
        key: tester.getRect(find.byKey(ValueKey(key))),
    };

    setUp(() {
      send.rows = [
        for (final (i, name) in names.indexed)
          DeviceChoice(
            SavedDevice(id: 'd$i', name: name),
            found: i < 4,
            chosen: i < 2,
          ),
      ];
    });

    testWidgets('the hint stands under the devices and over What to send, '
        'and the four cards are in view', (tester) async {
      const size = Size(390, 844);
      await pump(tester, size: size, wordFont: true);
      expect(find.text('Hold and drag to swap devices'), findsOneWidget);
      final at = tester.getRect(hint);
      expect(
        at.top,
        greaterThanOrEqualTo(tester.getRect(find.text('Search again')).top),
      );
      expect(
        at.bottom,
        lessThan(tester.getRect(find.text('What to send')).top),
      );
      for (final card in cards(tester).values) {
        expect(card.bottom, lessThanOrEqualTo(size.height));
      }
      await fit.reachable(tester, hint, size, 'hint');
    });

    testWidgets('a finger rests on a tile and carries it onto another: '
        'the two exchange their places, the page neither scrolls nor '
        'searches, the cards stay where they are, and what was ticked is '
        'ticked', (tester) async {
      await pump(tester, wordFont: true);
      final before = cards(tester);
      final targets = [...app.settings.targets];
      final finger = await tester.startGesture(tester.getCenter(tile('d1')));
      await tester.pump(const Duration(milliseconds: 700));
      expect(lifted, findsOneWidget);
      // Onto the fourth row, the last of those in view.
      await finger.moveTo(tester.getCenter(tile('d3')));
      await tester.pump();
      expect(find.text('Swap with ${names[3]}'), findsOneWidget);
      expect(cards(tester), before);
      await finger.up();
      await tester.pumpAndSettle();
      expect(order(), ['d0', 'd3', 'd2', 'd1', 'd4', 'd5']);
      expect(find.text('Order saved on Pixel 8.'), findsOneWidget);
      expect(cards(tester), before);
      expect(send.calls, isEmpty);
      expect(app.settings.targets, targets);
      expect(
        [
          for (final row in send.recipients)
            if (row.chosen) row.device.id,
        ],
        ['d0', 'd1'],
      );
      // Undo, from Home.
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(order(), ['d0', 'd1', 'd2', 'd3', 'd4', 'd5']);
      expect(cards(tester), before);
    });

    testWidgets('a finger that pulls down on a row lifts nothing, and '
        'searches nothing', (tester) async {
      await pump(tester, wordFont: true);
      final finger = await tester.startGesture(tester.getCenter(tile('d1')));
      await tester.pump(const Duration(milliseconds: 80));
      await finger.moveBy(const Offset(0, 60));
      await tester.pump(const Duration(milliseconds: 80));
      await finger.moveBy(const Offset(0, 120));
      await tester.pump(const Duration(milliseconds: 700));
      expect(lifted, findsNothing);
      await finger.up();
      await tester.pumpAndSettle();
      expect(app.order, isNull);
      expect(send.calls, isEmpty);
    });

    testWidgets('Help → Reorder devices comes back to Home choosing two '
        'by tapping; two taps exchange them and tick nothing', (tester) async {
      await pump(tester, wordFont: true);
      await tester.tap(find.byTooltip(app.strings.settings));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(app.strings.tutorialTitle));
      await tester.pumpAndSettle();
      final button = find.byKey(const ValueKey('help-reorder'));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(HelpPage), findsNothing);
      expect(find.text('Choose a device to move.'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      await tester.tap(tile('d2'));
      await tester.pump();
      expect(find.text('Swap ${names[2]} with which device?'), findsOneWidget);
      await tester.tap(tile('d0'));
      await tester.pumpAndSettle();
      expect(order(), ['d2', 'd1', 'd0', 'd3', 'd4', 'd5']);
      expect(send.calls, isEmpty);
      expect(find.text('Choose a device to move.'), findsNothing);
    });

    testWidgets('leaving Home for another page gives a lifted tile up', (
      tester,
    ) async {
      await pump(tester, wordFont: true);
      final finger = await tester.startGesture(tester.getCenter(tile('d1')));
      await tester.pump(const Duration(milliseconds: 700));
      expect(lifted, findsOneWidget);
      unawaited(HelpPage.open(tester.element(find.byType(HomeScreen)), app));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(lifted, findsNothing);
      await finger.up();
      await tester.pumpAndSettle();
      expect(app.order, isNull);
    });

    testWidgets('the app goes to the background: the same', (tester) async {
      await pump(tester, wordFont: true);
      final finger = await tester.startGesture(tester.getCenter(tile('d1')));
      await tester.pump(const Duration(milliseconds: 700));
      await finger.moveTo(tester.getCenter(tile('d2')));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(lifted, findsNothing);
      await finger.up();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(app.order, isNull);
    });

    testWidgets('while something is being sent a move changes only the '
        'places: the panel of the send stays as it is', (tester) async {
      send
        ..busySending = true
        ..shownProgress = const Transfer(done: 10, total: 100);
      await pump(tester, wordFont: true);
      final before = [for (final panel in panels(tester)) panel.id];
      expect(find.text('Next send'), findsOneWidget);
      final finger = await tester.startGesture(tester.getCenter(tile('d0')));
      await tester.pump(const Duration(milliseconds: 700));
      await finger.moveTo(tester.getCenter(tile('d2')));
      await finger.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(order().sublist(0, 3), ['d2', 'd1', 'd0']);
      expect([for (final panel in panels(tester)) panel.id], before);
      expect(send.calls, isEmpty);
    });

    for (final lang in Lang.values) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('a small phone in ${lang.code} at text ×$scale: the '
            'hint, the line after a move and the four cards are whole '
            'and take their tap', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          app.current = app.current.copyWith(language: lang.code);
          final s = app.strings;
          const size = Size(320, 568);
          await pump(tester, size: size, wordFont: true);
          expect(tester.takeException(), isNull);
          fit.wordsWhole(tester, '${lang.code} ×$scale hint');
          if (scale < 1.5) {
            await fit.reachable(tester, hint, size, 'hint');
          } else {
            // The devices have its room.
            expect(hint, findsNothing);
          }
          send.swapDevices('d0', 'd1');
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          fit.wordsWhole(tester, '${lang.code} ×$scale saved');
          await fit.reachable(tester, find.text(s.undo), size, 'undo');
          for (final label in [
            s.sendFiles,
            s.sendTextButton,
            s.sendMedia,
            s.sendFolder,
          ]) {
            await fit.reachable(tester, find.text(label), size, label);
          }
          await fit.reachable(tester, tile('d0'), size, 'd0');
        });
      }
    }
  });
}
