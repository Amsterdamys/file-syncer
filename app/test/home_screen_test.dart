import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity.dart';
import 'package:screensync/src/compose_page.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/home_screen.dart';
import 'package:screensync/src/joiner.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/phone_settings.dart';
import 'package:screensync/src/phone_shell.dart';
import 'package:screensync/src/arrival_page.dart';
import 'package:screensync/src/recipients.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/settings.dart';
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

  ActivityView card(WidgetTester tester) =>
      tester.widget<ActivityCard>(find.byType(ActivityCard)).view;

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
    send = FakeSend(app);
    joiner = FakeJoiner(app);
    access = true;
    asked = 0;
  });

  testWidgets('home lists the devices with ticks under Send to, then the two '
      'actions, then the status, in that order', (tester) async {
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
    await pump(tester);
    expect(find.byType(RecipientRow), findsNWidgets(3));
    expect(find.text('2 selected'), findsOneWidget);
    final labels = [
      'File Syncer',
      'Send to',
      'MacBook Pro',
      'iPad',
      'Windows laptop',
      'Send file',
      'Send text',
      'Sent 4 to MacBook Pro.',
    ];
    var above = -1.0;
    for (final label in labels) {
      expect(find.text(label), findsOneWidget, reason: label);
      final top = tester.getTopLeft(find.text(label)).dy;
      expect(
        top,
        label == 'Send text' ? greaterThanOrEqualTo(above) : greaterThan(above),
        reason: '$label is below the last',
      );
      above = top;
    }
    expect(card(tester).tone, ActivityTone.good);
    expect(tester.takeException(), isNull);
  });

  testWidgets('both actions are off with no device ticked', (tester) async {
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
  });

  testWidgets('with only a device of version 1 ticked, both actions are off '
      'and the line asks for a recipient; with a device of version 2 ticked '
      'beside it they are on', (tester) async {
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
    expect(find.text('Choose a recipient to start sending.'), findsOneWidget);

    app.current = app.current.copyWith(targets: const [ipad, mac]);
    send.rows = [send.rows.single, row('mac1', 'MacBook Pro', chosen: true)];
    app.set();
    send.set();
    await tester.pumpAndSettle();
    expect(actions(tester).onFile, isNotNull);
    expect(actions(tester).onText, isNotNull);
    expect(find.text('Choose a recipient to start sending.'), findsNothing);
  });

  testWidgets('while a send runs the actions are off and the ticks still '
      'work', (tester) async {
    send.rows = [row('mac1', 'MacBook Pro', chosen: true), row('ipad', 'iPad')];
    await pump(tester);
    expect(actions(tester).onFile, isNotNull);
    expect(actions(tester).onText, isNotNull);
    send.set(running: true);
    send.activeView = going([under('MacBook Pro')]);
    await tester.pump();
    expect(actions(tester).onFile, isNull);
    expect(actions(tester).onText, isNull);
    expect(find.text('Sending files'), findsOneWidget);
    expect(card(tester).tone, ActivityTone.live);
    await tester.tap(find.text('iPad'));
    expect(send.calls, contains('toggle ipad'));
  });

  testWidgets('while sends only wait the actions are on', (tester) async {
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
  });

  testWidgets('on a 320 x 568 phone in Russian with long names nothing '
      'overflows and the actions stay on screen', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    app.current = app.current.copyWith(language: 'ru');
    final s = app.strings;
    send.rows = [
      for (var i = 0; i < 6; i++)
        row('d$i', 'Устройство ${'W' * 17}$i', chosen: i == 0),
    ];
    send.set(
      lastSent: (s.notFoundVpn('W' * 30), DateTime(2026, 11, 29, 14, 30)),
      lastSentOk: false,
    );
    // The test font, near twice as wide as a phone's, puts the two actions
    // one under the other here (see the next test); nothing overflows.
    await pump(tester, size: const Size(320, 568));
    expect(tester.takeException(), isNull);
    // In Roboto, as on a phone, they stand beside each other, on screen.
    await pump(tester, size: const Size(320, 568), wordFont: true);
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.byType(SendActions)).bottom,
      lessThanOrEqualTo(568),
    );
    expect(tester.getRect(find.byType(SendActions)).top, greaterThan(0));
    expect(
      tester.getTopLeft(find.text(s.sendTextButton)).dy,
      tester.getTopLeft(find.text(s.sendFiles)).dy,
    );
    fit.wordsWhole(
      tester,
      'Roboto ×1.3',
      names: [for (final row in send.rows) row.device.name],
    );
  });

  for (final (font, scale) in [('the test font', 1.0), ('Roboto', 2.0)]) {
    testWidgets('where a word of Send file or Send text would not fit in '
        'half the row, in Russian in $font at text ×$scale on a 411 × 914 '
        'phone, the two stand one under the other, each as wide as the '
        'row, and no word is cut', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      app.current = app.current.copyWith(language: 'ru');
      final s = app.strings;
      await pump(
        tester,
        size: const Size(411, 914),
        wordFont: font == 'Roboto',
      );
      expect(tester.takeException(), isNull);
      final file = tester.getRect(find.byKey(const ValueKey('action-file')));
      final text = tester.getRect(find.byKey(const ValueKey('action-text')));
      expect(text.top, greaterThan(file.bottom));
      expect(file.width, tester.getSize(find.byType(SendActions)).width);
      expect(text.width, file.width);
      await tester.ensureVisible(find.text(s.sendTextButton));
      await tester.pumpAndSettle();
      fit.wordsWhole(tester, '$font ×$scale');
    });
  }

  testWidgets('in English the two actions stand beside each other on a '
      '320 × 568 phone, at text ×2 too', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, size: const Size(320, 568), wordFont: true);
    final file = tester.getRect(find.byKey(const ValueKey('action-file')));
    final text = tester.getRect(find.byKey(const ValueKey('action-text')));
    expect(text.top, file.top);
    expect(text.left, greaterThan(file.right));
    fit.wordsWhole(tester, 'English ×2');
  });

  testWidgets('with many devices the rows scroll inside their card and the '
      'actions and the status stay in view', (tester) async {
    send.rows = [
      for (var i = 0; i < 12; i++) row('d$i', 'Device $i', chosen: i == 0),
    ];
    await pump(tester);
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.byType(SendActions)).bottom, lessThan(844));
    expect(
      tester.getRect(find.byType(StatusArea)).bottom,
      lessThanOrEqualTo(844),
    );
    expect(find.text('Device 11'), findsNothing);
  });

  testWidgets('a landscape phone puts the actions beside the list', (
    tester,
  ) async {
    send.rows = [row('mac1', 'MacBook Pro', chosen: true), row('ipad', 'iPad')];
    await pump(tester, size: const Size(800, 380));
    expect(tester.takeException(), isNull);
    final list = tester.getRect(find.byType(RecipientList));
    final actionsBox = tester.getRect(find.byType(SendActions));
    expect(actionsBox.left, greaterThan(list.right));
  });

  testWidgets('the status stands at the bottom of the screen while there '
      'is room', (tester) async {
    await pump(tester);
    expect(find.text('Ready to send and receive.'), findsOneWidget);
    final box = tester.getRect(find.byType(StatusArea));
    expect(box.bottom, greaterThan(780));
    expect(box.bottom, lessThanOrEqualTo(844));
  });

  testWidgets('held sideways with a status in reach, nothing overflows', (
    tester,
  ) async {
    send.last = ('Sent 4 to MacBook Pro.', DateTime(2026, 11, 29, 14, 30));
    await pump(tester, size: const Size(800, 360));
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Sent 4 to MacBook Pro.'));
    await tester.pumpAndSettle();
    expect(find.text('Sent 4 to MacBook Pro.').hitTestable(), findsOneWidget);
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
      send.set(
        lastSent: (s.notFoundVpn('W' * 30), DateTime(2026, 11, 29, 14, 30)),
        lastSentOk: false,
      );
      await pump(tester);
      expect(tester.takeException(), isNull);
      for (final label in [s.sendFiles, s.sendTextButton]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text(s.sendTo), findsOneWidget);
      expect(card(tester).tone, ActivityTone.bad);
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
    testWidgets('with the system\'s text twice as large, in "$code": rows '
        'grow, nothing is cut, on the screen and in its sheets', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      app.current = app.current.copyWith(language: code);
      final s = app.strings;
      send.set(
        lastSent: (s.notFound('MacBook Pro'), DateTime(2026, 11, 29, 14, 30)),
        lastSentOk: false,
      );
      for (final size in const [Size(390, 844), Size(320, 640)]) {
        await pump(tester, size: size);
        expect(tester.takeException(), isNull, reason: '$size');
        fit.wordsWhole(tester, '$size');
        await tester.ensureVisible(find.text(s.sendTextButton));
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
        await tester.tap(find.text(s.deviceName));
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
      testWidgets('the whole foot at text x2 in "$code" on a 320 x 568 '
          '${apple ?? 'Android phone'}, in the test font and in Roboto: a '
          'problem above a waiting card with long names, a VPN, 12 sends and '
          'a failure; no word is cut, and Stop can be reached', (tester) async {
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
        final names = ['A', 'B', 'C'].map((c) => c * 30).toList();
        send.waits = Waiting(
          targets: names,
          count: 12,
          left: const Duration(minutes: 10),
          since: DateTime(2026, 12, 3, 10),
          vpn: true,
          have: ['D' * 30],
        );
        send.set(
          lastSent: (s.notFound('E' * 30), DateTime(2026, 12, 3, 10, 5)),
          lastSentOk: false,
        );
        app.set(problem: s.phoneNotFindable);
        for (final wordFont in [false, true]) {
          final where = wordFont ? 'Roboto' : 'the test font';
          await pump(tester, size: const Size(320, 568), wordFont: wordFont);
          expect(tester.takeException(), isNull, reason: where);
          fit.wordsWhole(tester, where);
          await tester.ensureVisible(find.text(s.stopAllWaiting));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: where);
          fit.wordsWhole(tester, where);
          expect(
            find.text(s.stopAllWaiting).hitTestable(),
            findsOneWidget,
            reason: where,
          );
          send.calls.clear();
          await tester.tap(find.text(s.stopAllWaiting));
          expect(send.calls, contains('cancelWaiting'), reason: where);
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
            of: find.byType(ProblemNote),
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
      '› Privacy & Security stands under its sign, inside the note, and its '
      'words have the room that "Конфиденциальность" needs', (tester) async {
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
      final note = tester.getRect(find.byType(ProblemNote));
      final sign = tester.getRect(
        find.descendant(
          of: find.byType(ProblemNote),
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

  testWidgets('without a target the two actions are off, and the status '
      'says what to do first', (tester) async {
    app.current = Settings(
      id: 'p1',
      name: 'Phone',
      folder: '/f',
      key: testKey.encode(),
    );
    await pump(tester);
    expect(actions(tester).onFile, isNull);
    expect(actions(tester).onText, isNull);
    expect(find.text('Choose a recipient to start sending.'), findsOneWidget);
    expect(find.byType(ActivityCard), findsNothing);
    final mark = find.descendant(
      of: find.byType(StatusArea),
      matching: find.byType(BrandMark),
    );
    expect(mark, findsOneWidget);
    expect(tester.widget<BrandMark>(mark).size, 18);
    // `.ms-idle svg`: green, as the design has it.
    expect(tester.widget<BrandMark>(mark).color, Palette.mobileLight.good);
    expect(
      tester
          .widget<Text>(find.text('Choose a recipient to start sending.'))
          .style!
          .color,
      Palette.mobileLight.muted,
    );
  });

  testWidgets('Send file lists what the picker returned, and sends '
      'nothing by itself', (tester) async {
    app.fakeShell.nextFiles = [PickedFile(File('/sdcard/Download/a.pdf'))];
    await pump(tester);
    await tester.tap(find.text('Send file'));
    await tester.pump();
    expect(send.calls, contains('prepare 1'));
    expect(send.prepared.single.file.path, '/sdcard/Download/a.pdf');
    expect(send.calls.where((call) => call.startsWith('sendFiles')), isEmpty);
  });

  testWidgets('where files and a folder are chosen apart, Send file asks '
      'which: a folder lists its files with where they lie', (tester) async {
    app.fakeShell
      ..folderApart = true
      ..folderPicked = [
        PickedFile(File('/sdcard/Trip/a.jpg'), folder: 'Trip'),
        PickedFile(File('/sdcard/Trip/day 1/b.jpg'), folder: 'Trip/day 1'),
      ];
    await pump(tester);
    await tester.tap(find.text('Send file'));
    await tester.pumpAndSettle();
    expect(find.text('What do you want to send?'), findsOneWidget);
    expect(app.fakeShell.calls, isNot(contains('chooseFiles')));
    await tester.tap(find.text('A folder'));
    await tester.pumpAndSettle();
    expect(find.text('What do you want to send?'), findsNothing);
    expect(app.fakeShell.calls, contains('chooseFolderToSend'));
    expect(send.calls, contains('prepare 2'));
    expect(send.prepared.map((f) => f.folder), ['Trip', 'Trip/day 1']);
  });

  testWidgets('the question answered with Files opens the file chooser; '
      'a folder with nothing to send is said, and nothing is listed', (
    tester,
  ) async {
    app.fakeShell
      ..folderApart = true
      ..nextFiles = [PickedFile(File('/sdcard/Download/a.pdf'))]
      ..folderPicked = [];
    await pump(tester);
    await tester.tap(find.text('Send file'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Files'));
    await tester.pumpAndSettle();
    expect(app.fakeShell.calls, contains('chooseFiles'));
    expect(send.calls, contains('prepare 1'));
    send.calls.clear();
    await tester.tap(find.text('Send file'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A folder'));
    await tester.pumpAndSettle();
    expect(send.calls, ['nothingInFolder']);
  });

  testWidgets('nothing picked: no list', (tester) async {
    app.fakeShell.nextFiles = [];
    await pump(tester);
    await tester.tap(find.text('Send file'));
    await tester.pump();
    expect(send.calls.where((call) => call.startsWith('prepare')), isEmpty);
  });

  testWidgets('a tap on the status opens the popup of the send it is '
      'about: one that travels, or the ones that wait', (tester) async {
    await pump(tester);
    send.set(running: true);
    send.activeView = going([under('MacBook Pro')]);
    await tester.pump();
    await tester.tap(find.text('Sending files'));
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
    await tester.tap(find.text('Waiting for a device'));
    expect(send.calls, ['showCurrent']);
  });

  testWidgets('a tap on the status while files arrive opens the popup of '
      'the arrival', (tester) async {
    await pump(tester);
    app.set(receiving: 'Receiving file 1 of 2…');
    await tester.pump();
    await tester.tap(find.text('Receiving files'));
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
    expect(find.byType(ArrivalPage), findsOneWidget);
    app.show(null);
    await tester.pumpAndSettle();
    expect(find.byType(ArrivalPage), findsNothing);
  });

  testWidgets('files that were saved are said in the card, and once that '
      'was shown long enough the phone says it is ready again', (tester) async {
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
    expect(find.text('Ready to send and receive.'), findsNothing);
    app.gone = at;
    app.set();
    await tester.pump();
    expect(find.byType(ActivityCard), findsNothing);
    expect(find.text('Ready to send and receive.'), findsOneWidget);
  });

  testWidgets('a problem does not hide the arrival: its card still opens the '
      'popup of the files that arrive', (tester) async {
    await pump(tester);
    app.set(
      problem: 'Port 8765 is in use.',
      receiving: 'Receiving file 1 of 2…',
    );
    await tester.pump();
    await tester.tap(find.text('Receiving files'));
    expect(app.calls, contains('showArrival'));
  });

  testWidgets('with a send under way and files arriving, the card is the '
      'send\'s: a tap opens its page and not the arrival\'s', (tester) async {
    await pump(tester);
    app.set(receiving: 'Receiving file 1 of 2…');
    send.set(running: true);
    send.activeView = going([under('MacBook Pro')]);
    await tester.pump();
    await tester.tap(find.text('Sending files'));
    // The send is in front, so the card opens the send's page.
    expect(send.calls, contains('showCurrent'));
    expect(app.calls, isNot(contains('showArrival')));
  });

  testWidgets('a tap on a result opens its page again', (tester) async {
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
    expect(find.text('Files sent'), findsOneWidget);
    await tester.tap(find.text('Files sent'));
    expect(send.calls, contains('showLatest'));
  });

  testWidgets('the card opens the details of a send that waits', (
    tester,
  ) async {
    await pump(tester);
    send.waits = const Waiting(
      targets: ['MacBook Pro'],
      count: 1,
      left: Duration(minutes: 9),
    );
    send.set();
    await tester.pump();
    await tester.tap(find.text('Waiting for a device'));
    expect(send.calls, contains('showCurrent'));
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
    expect(find.text('Review files'), findsOneWidget);
    send.show(null);
    await tester.pumpAndSettle();
    expect(find.byType(SendPage), findsNothing);
  });

  testWidgets('Send file with nothing picked sends nothing', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Send file'));
    await tester.pump();
    expect(send.calls, isEmpty);
  });

  testWidgets('Send text opens with the text that was not sent, and says '
      'where it goes', (tester) async {
    send.unsent = 'Buy milk';
    await pump(tester);
    await tester.tap(find.text('Send text'));
    await tester.pumpAndSettle();
    expect(find.byType(ComposePage), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Buy milk'), findsOneWidget);
    expect(find.widgetWithText(NameChip, 'MacBook Pro'), findsOneWidget);
  });

  testWidgets('Send text names every chosen device', (tester) async {
    app.current = app.current.copyWith(
      targets: const [
        SavedDevice(id: 'mac1', name: 'MacBook Pro'),
        SavedDevice(id: 'pc2', name: 'PC'),
      ],
    );
    await pump(tester);
    await tester.tap(find.text('Send text'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(NameChip, 'MacBook Pro'), findsOneWidget);
    expect(find.widgetWithText(NameChip, 'PC'), findsOneWidget);
  });

  testWidgets('Send text opens the composer and sends what it gives back, with '
      'the draft it showed', (tester) async {
    send.unsent = 'draft';
    await pump(tester);
    await tester.tap(find.text('Send text'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Buy milk');
    await tester.pump();
    await tester.tap(find.widgetWithText(AppButton, 'Send text'));
    await tester.pumpAndSettle();
    expect(send.sentText, 'Buy milk');
    expect(send.sentDraft, 'draft');
  });

  testWidgets('Send text sends the typed text', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Send text'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Buy milk');
    await tester.pump();
    await tester.tap(find.widgetWithText(AppButton, 'Send text'));
    await tester.pumpAndSettle();
    expect(send.sentText, 'Buy milk');
    expect(send.sentDraft, '');
  });

  testWidgets('Send text says what the box showed when it was opened, so '
      'that a text which came back meanwhile is not lost', (tester) async {
    send.unsent = 'Buy milk';
    await pump(tester);
    await tester.tap(find.text('Send text'));
    await tester.pumpAndSettle();
    // Another text came back while the box was open.
    send.unsent = 'came back meanwhile';
    await tester.enterText(find.byType(TextField), 'Buy milk and bread');
    await tester.pump();
    await tester.tap(find.widgetWithText(AppButton, 'Send text'));
    await tester.pumpAndSettle();
    expect(send.sentText, 'Buy milk and bread');
    expect(send.sentDraft, 'Buy milk');
  });

  testWidgets('Escape leaves the composer, and the unsent text stays', (
    tester,
  ) async {
    send.unsent = 'Buy milk';
    await pump(tester);
    await tester.tap(find.text('Send text'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Buy milk and bread');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(ComposePage), findsNothing);
    expect(send.calls, isEmpty);
    expect(send.unsent, 'Buy milk');
  });

  testWidgets('Send text, then out again: nothing is sent', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Send text'));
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

    testWidgets('from the list of devices too, and from the foot', (
      tester,
    ) async {
      send.rows = [row('mac1', 'MacBook Pro', chosen: true)];
      await pump(tester);
      send.calls.clear();
      await pull(tester, find.text('MacBook Pro'));
      await tester.pumpAndSettle();
      expect(send.calls, ['search']);
      await pull(tester, find.text('Ready to send and receive.'));
      await tester.pumpAndSettle();
      expect(send.calls, ['search', 'search']);
    });

    testWidgets('on a page that scrolls as a whole (a small phone with '
        'large text), from its top', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      send.rows = [row('mac1', 'MacBook Pro', chosen: true)];
      await pump(tester, size: const Size(320, 568));
      // The page itself scrolls here, and is longer than the screen.
      expect(
        tester.getSize(find.byType(SingleChildScrollView).first).height,
        lessThan(
          tester
              .getSize(
                find
                    .descendant(
                      of: find.byType(SingleChildScrollView).first,
                      matching: find.byType(Column),
                    )
                    .first,
              )
              .height,
        ),
      );
      send.calls.clear();
      await pull(tester, find.text('Send to'));
      await tester.pumpAndSettle();
      expect(send.calls, ['search']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('with no device found, on the empty card', (tester) async {
      await pump(tester);
      send.calls.clear();
      await pull(tester, find.text('No devices found'));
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
      final foot = top('Ready to send and receive.');

      // Pulled from the list of devices: everything moves, not the list.
      final finger = await tester.startGesture(
        tester.getCenter(find.text('MacBook Pro')),
      );
      await finger.moveBy(const Offset(0, 40));
      await finger.moveBy(const Offset(0, 200));
      await tester.pump();
      final moved = top('Send to') - heading;
      expect(moved, greaterThan(40));
      expect(top('MacBook Pro') - device, moved);
      expect(top('Ready to send and receive.') - foot, moved);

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
    expect(find.text('Send file'), findsOneWidget);
  });

  group('the tutorial', () {
    const help = 'How to use File Syncer';
    const watch = 'Watch how it works · 1 min';

    void keyless({String? language}) => app.current = Settings(
      id: 'p1',
      name: 'Pixel 8',
      folder: '/storage/emulated/0/Download/File Syncer',
      language: language,
    );

    testWidgets('the ? beside the gear opens it, and nothing plays', (
      tester,
    ) async {
      final player = fakeFilm();
      await pump(tester);
      final button = find.byTooltip(help);
      expect(button, findsOneWidget);
      expect(
        tester
            .widget<MastheadButton>(
              find.ancestor(of: button, matching: find.byType(MastheadButton)),
            )
            .symbol,
        Symbol.help,
      );
      // Before the gear, on its line, a little apart.
      final gear = tester.getRect(find.byTooltip('Settings'));
      final mark = tester.getRect(button);
      expect(mark.size, gear.size);
      expect(mark.top, gear.top);
      expect(gear.left - mark.right, 8);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsOneWidget);
      expect(player.calls, ['open']);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TutorialPage), findsNothing);
      expect(find.text('Send file'), findsOneWidget);
    });

    testWidgets('files that arrive while the film plays: their page comes '
        'over it, and the film waits', (tester) async {
      final player = fakeFilm();
      await pump(tester);
      await tester.tap(find.byTooltip(help));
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
      expect(find.byType(ArrivalPage), findsOneWidget);
      expect(find.text('Receiving files').hitTestable(), findsOneWidget);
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
      final first = tester.getRect(find.text('This is my first device'));
      final add = tester.getRect(find.text('Join other devices'));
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
          find.byTooltip(s.tutorialTitle),
          size,
          'help',
        );
        await fit.reachable(tester, find.byTooltip(s.settings), size, 'gear');
        // The app's name is whole beside them.
        fit.whole(tester, find.text('File Syncer'), 'the name');
        expect(
          tester.getRect(find.text('File Syncer')).right,
          lessThanOrEqualTo(
            tester.getRect(find.byTooltip(s.tutorialTitle)).left,
          ),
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
    expect(find.text('Send file'), findsNothing);
    expect(find.byTooltip('Settings'), findsNothing);
    // The heading and the button say the same.
    expect(find.text('Allow file access'), findsNWidgets(2));
    await tester.tap(find.widgetWithText(TxButton, 'Allow file access'));
    await tester.pumpAndSettle();
    expect(asked, 1);
    expect(find.text('Send file'), findsOneWidget);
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

  testWidgets('the phone shows a problem above the card, and no '
      'notifications hint', (tester) async {
    send.waits = const Waiting(
      targets: ['MacBook Pro'],
      count: 1,
      left: Duration(minutes: 9),
    );
    app.set(problem: 'Port 8765 is in use.', hint: 'Notifications are off.');
    await pump(tester);
    expect(find.text('Port 8765 is in use.'), findsOneWidget);
    expect(find.text('Notifications are off.'), findsNothing);
    expect(find.text('Waiting for a device'), findsOneWidget);
    expect(
      tester.getRect(find.text('Port 8765 is in use.')).bottom,
      lessThan(tester.getRect(find.text('Waiting for a device')).top),
    );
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

  testWidgets('the idle line asks for a device while none is ticked, and '
      'says ready after', (tester) async {
    app.current = Settings(
      id: 'p1',
      name: 'Phone',
      folder: '/f',
      key: testKey.encode(),
    );
    await pump(tester);
    expect(find.text('Choose a recipient to start sending.'), findsOneWidget);
    app.current = app.current.copyWith(targets: const [mac]);
    app.set();
    await tester.pump();
    expect(find.text('Ready to send and receive.'), findsOneWidget);
    expect(
      tester
          .widgetList<SymbolIcon>(
            find.descendant(
              of: find.byType(StatusArea),
              matching: find.byType(SymbolIcon),
            ),
          )
          .map((icon) => icon.symbol),
      [Symbol.wifi],
    );
    expect(
      find.descendant(
        of: find.byType(StatusArea),
        matching: find.byType(BrandMark),
      ),
      findsNothing,
    );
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
              of: find.byType(ProblemNote),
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

    testWidgets('the first start has the two ways and nothing else', (
      tester,
    ) async {
      keyless();
      await pump(tester);
      expect(find.text('Connect your devices'), findsOneWidget);
      expect(find.text(en.circleSetupText), findsOneWidget);
      expect(find.byType(TxButton), findsNWidgets(3));
      expect(button('This is my first device'), findsOneWidget);
      expect(button('Join other devices'), findsOneWidget);
      // And, lesser than the two, the film that shows them.
      expect(
        tester.widget<TxButton>(button('Watch how it works · 1 min')).kind,
        AppButtonKind.quiet,
      );
      // Nothing to go back to, no settings, nothing to send with.
      expect(find.byType(IconButton), findsNothing);
      expect(find.byType(AppButton), findsNothing);
      expect(find.text('Send file'), findsNothing);
      expect(find.byType(RecipientList), findsNothing);
      expect(find.byType(StatusArea), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(app.calls, isEmpty);
      expect(send.calls, isEmpty);
    });

    testWidgets('This is my first device makes a key and shows the main '
        'screen', (tester) async {
      keyless();
      await pump(tester);
      await tester.tap(button('This is my first device'));
      await tester.pumpAndSettle();
      expect(app.calls, ['startFirstDevice']);
      expect(app.hasKey, isTrue);
      expect(find.text('Connect your devices'), findsNothing);
      expect(find.text('Send file'), findsOneWidget);
      expect(find.byTooltip('Settings'), findsOneWidget);
      // With nothing chosen yet, a lone device would be chosen at once.
      expect(send.calls, ['search']);
    });

    testWidgets('with a device chosen before, as a phone updated from '
        'version 1 has, This is my first device looks for the devices at '
        'once, with the new key', (tester) async {
      keyless();
      app.current = app.current.copyWith(
        target: const SavedDevice(id: 'mac1', name: 'MacBook Pro'),
      );
      await pump(tester);
      await tester.tap(button('This is my first device'));
      await tester.pumpAndSettle();
      expect(app.calls, ['startFirstDevice']);
      expect(find.text('Send file'), findsOneWidget);
      expect(send.calls, ['search']);
    });

    testWidgets('Add to my devices: wrong digits say so; right ones lead to '
        'the main screen', (tester) async {
      keyless();
      await pump(tester);
      await tester.tap(button('Join other devices'));
      await tester.pumpAndSettle();
      expect(find.text(en.joinText), findsOneWidget);
      expect(find.text('Send file'), findsNothing);
      await tester.enterText(find.byType(TextField), '418205');
      await tester.pump();

      joiner.result = JoinResult.noMatch;
      await tester.tap(button('Join'));
      await tester.pumpAndSettle();
      expect(find.text(en.joinNoMatch), findsOneWidget);
      expect(joiner.typed, ['418 205']);
      expect(app.hasKey, isFalse);
      expect(find.text('Send file'), findsNothing);

      joiner.result = JoinResult.added;
      await tester.tap(button('Join'));
      await tester.pumpAndSettle();
      expect(find.text('Added: Pixel 8'), findsOneWidget);
      expect(app.calls, ['takeKey']);
      await tester.tap(button('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Send file'), findsOneWidget);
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
      expect(find.text('Send file'), findsNothing);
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
              await reachable(s.firstDevice);
              await reachable(s.addToMine);
              await tester.tap(find.widgetWithText(TxButton, s.addToMine));
              await tester.pumpAndSettle();

              holds('the join page');
              whole(s.addToMine);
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

    testWidgets('while a send runs it shows how far it is, and Stop sending '
        'stops the send', (tester) async {
      await pump(tester);
      expect(find.text('Stop sending'), findsNothing);

      send.set(running: true);
      send.activeView = going([under('MacBook Pro', progress: far)]);
      await tester.pump();
      expect(card(tester).fraction, 0.42);
      expect(card(tester).barLabel, 'MacBook Pro');
      await tester.tap(find.text('Stop sending'));
      expect(send.calls, contains('cancel'));
      expect(app.calls, isNot(contains('cancelReceiving')));
      // Stop is its own button: it does not open the page as well.
      expect(send.calls, isNot(contains('showCurrent')));
    });

    testWidgets('a send can be stopped before there is anything to '
        'measure', (tester) async {
      await pump(tester);
      send.set(running: true);
      send.activeView = going([under('MacBook Pro', step: SendStage.looking)]);
      await tester.pump();
      expect(card(tester).fraction, isNull);
      await tester.tap(find.text('Stop sending'));
      expect(send.calls, contains('cancel'));
    });

    testWidgets('while files arrive it shows how far they are, and Stop '
        'stops them', (tester) async {
      await pump(tester);
      app.arriving = const Transfer(done: 1000000000, total: 4000000000);
      app.set(receiving: 'Receiving file 1 of 2…');
      await tester.pump();
      expect(card(tester).fraction, 0.25);
      await tester.tap(find.text('Stop receiving'));
      expect(app.calls, contains('cancelReceiving'));
      expect(send.calls, isNot(contains('cancel')));
    });

    testWidgets('when it is over the bar and Stop are gone', (tester) async {
      await pump(tester);
      send.set(running: true);
      send.activeView = going([under('MacBook Pro', progress: far)]);
      await tester.pump();
      send.activeView = null;
      send.set(
        running: false,
        lastSent: ('Cancelled. Nothing was sent.', DateTime(2026, 12, 2, 10)),
        lastSentOk: false,
      );
      await tester.pump();
      expect(find.text('Cancelled. Nothing was sent.'), findsOneWidget);
      expect(find.text('Stop sending'), findsNothing);
      expect(find.byType(Meter), findsNothing);
    });

    testWidgets('in Russian: the button', (tester) async {
      app.current = app.current.copyWith(language: 'ru');
      await pump(tester);
      app.arriving = const Transfer(done: 1000000000, total: 4000000000);
      app.set(receiving: 'Receiving file 1 of 2…');
      await tester.pump();
      expect(find.text('Остановить получение'), findsOneWidget);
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
        expect(tester.getRect(find.byType(StatusArea)).left, side);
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
    const line = 'Waiting for a device';

    testWidgets('the status says whom they wait for and for how long, and '
        'Stop all waiting sends gives them up', (tester) async {
      await pump(tester);
      send.waits = waiting;
      send.set();
      await tester.pump();
      expect(find.text(line), findsOneWidget);
      expect(find.text('MacBook Pro · about 9 min left'), findsOneWidget);
      expect(find.text('2 sends waiting'), findsOneWidget);
      expect(card(tester).tone, ActivityTone.wait);
      expect(find.byType(Meter), findsNothing);
      await tester.tap(find.text('Stop all waiting sends'));
      expect(send.calls, contains('cancelWaiting'));
      expect(send.calls, isNot(contains('cancel')));
      expect(app.calls, isNot(contains('cancelReceiving')));
    });

    testWidgets('more can be sent meanwhile, also to another device', (
      tester,
    ) async {
      await pump(tester);
      send.waits = waiting;
      send.set();
      await tester.pump();
      expect(actions(tester).onFile, isNotNull);
      expect(actions(tester).onText, isNotNull);
      for (final row in tester.widgetList<RecipientRow>(
        find.byType(RecipientRow),
      )) {
        expect(row.onTap, isNotNull);
      }
    });

    testWidgets('a send in front and files that arrive are said first, each '
        'with its own Cancel; then the waiting is back', (tester) async {
      await pump(tester);
      send.waits = waiting;
      send.set(running: true);
      send.activeView = going([under('MacBook Pro')]);
      await tester.pump();
      expect(find.text('Sending files'), findsOneWidget);
      expect(find.text(line), findsNothing);
      await tester.tap(find.text('Stop sending'));
      expect(send.calls, contains('cancel'));
      expect(send.calls, isNot(contains('cancelWaiting')));

      send.activeView = null;
      send.set(
        running: false,
        lastSent: ('Sent 1 to Pixel 8.', DateTime(2026, 12, 3, 10)),
      );
      app.set(receiving: 'Receiving file 1 of 2…');
      await tester.pump();
      expect(find.text('Receiving files'), findsOneWidget);
      expect(find.text(line), findsNothing);

      // The files stopped coming: the last send's line is back.
      app.set();
      await tester.pump();
      expect(find.text(line), findsOneWidget);
    });

    testWidgets('what did not go meanwhile stands under the waiting, and '
        'the whole fits a small phone in Russian and Serbian', (tester) async {
      for (final (code, s) in [('ru', ru), ('sr', sr)]) {
        app.current = app.current.copyWith(language: code);
        send.waits = Waiting(
          targets: const ['MacBook Pro', 'Pixel 8'],
          count: 12,
          left: const Duration(minutes: 10),
          since: DateTime(2026, 12, 3, 10),
          vpn: true,
        );
        send.set(
          lastSent: (s.notFound('iPad'), DateTime(2026, 12, 3, 10, 5)),
          lastSentOk: false,
        );
        await pump(tester, size: const Size(320, 640));
        expect(find.text(s.vpnMayHide), findsOneWidget, reason: code);
        expect(find.text(s.notFound('iPad')), findsOneWidget, reason: code);
        expect(card(tester).alert, s.notFound('iPad'));
        expect(tester.takeException(), isNull, reason: code);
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
      expect(find.text('Stop all waiting sends'), findsOneWidget);
    });

    testWidgets('in Russian and Serbian on a narrow phone, with two devices '
        'and a VPN: all of it fits', (tester) async {
      for (final (code, s) in [('ru', ru), ('sr', sr)]) {
        app.current = app.current.copyWith(language: code);
        send.waits = const Waiting(
          targets: ['MacBook Pro', 'Pixel 8'],
          count: 12,
          left: Duration(minutes: 10),
          vpn: true,
        );
        await pump(tester, size: const Size(320, 640));
        expect(find.text(s.vpnMayHide), findsOneWidget, reason: code);
        expect(find.text(s.sendsWaiting(12)), findsOneWidget);
        expect(find.text(s.stopAllWaiting), findsOneWidget);
        expect(tester.takeException(), isNull, reason: code);
      }
    });
  });
}
