/// The pictures of setting up: the first start, **Join my devices**,
/// **Add another device**, **Check connection**, the guide, the film's
/// page and the update, on the Android phone and on the Mac.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/census.dart';
import 'package:screensync/src/connection_check.dart';
import 'package:screensync/src/connection_page.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/home_screen.dart';
import 'package:screensync/src/joiner.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/phone_settings.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/tutorial_page.dart';
import 'package:screensync/src/update_info.dart';
import 'package:screensync/src/updater.dart';
import 'package:screensync/src/vpn.dart';
import 'package:screensync/src/widgets.dart';
import 'package:screensync/src/window.dart';
import 'package:screensync_protocol/protocol.dart';

import '../test/fakes.dart';
import '../test/tls_helpers.dart';
import 'stage.dart';

// The sample devices, by the ids they have in every picture: the three
// pictures of Check connection are drawn from the ids, so the phone and
// the Mac show the same three.
const _pixel = 'pixel-0001';
const _mac = 'mac-0002';
const _ipad = 'ipad-0003';
const _laptop = 'laptop-0004';

/// One device's side of a scene: the Android phone or the Mac, with the
/// fakes the real app would be given there.
class _Side {
  _Side(
    this.phone, {
    bool key = true,
    bool dark = false,
    String language = 'en',
    bool devices = true,
    Size window = Stage.usual,
  }) {
    app = FakeApp()
      ..current = look(
        Settings(
          id: phone ? _pixel : _mac,
          name: phone ? 'Pixel 8' : 'MacBook Pro',
          folder: phone
              ? '/storage/emulated/0/Download/File Syncer'
              : '/Users/me/Documents/File Syncer',
          key: key ? testKey.encode() : null,
          deviceType: phone ? DeviceType.phone : DeviceType.pc,
          targets: [
            if (key && devices)
              SavedDevice(id: others.first.$1, name: others.first.$2),
          ],
        ),
        dark: dark,
        language: language,
      );
    // An Android phone has the Media card and no Recent files; a Mac the
    // other way round.
    app.fakeShell
      ..sendsMedia = phone
      ..listsRecent = !phone
      ..systemName = phone ? 'Pixel 8' : 'MacBook Pro';
    // With what Check connection works with: Setup has its row.
    send = FakeSend(app, connection: quietTools());
    if (key && devices) {
      send
        ..found = [
          for (final (id, name, type) in others)
            FoundDevice(
              peer: Peer(id: id, name: name),
              address: Uri.parse('https://192.168.1.20:8765'),
              type: type,
            ),
        ]
        ..rows = [
          for (final (i, (id, name, type)) in others.indexed)
            DeviceChoice(
              SavedDevice(id: id, name: name),
              found: true,
              chosen: i == 0,
              type: type,
            ),
        ];
    }
    joiner = FakeJoiner(app);
    stage = phone ? Stage.phone() : Stage.mac(size: window);
    addTearDown(send.dispose);
  }

  final bool phone;
  late final FakeApp app;
  late final FakeSend send;
  late final FakeJoiner joiner;
  late final Stage stage;
  _Updates? updater;

  Strings get s => app.strings;

  /// The user's other devices, as this one finds them.
  List<(String, String, DeviceType)> get others => [
    if (phone)
      (_mac, 'MacBook Pro', DeviceType.pc)
    else
      (_pixel, 'Pixel 8', DeviceType.phone),
    (_ipad, 'iPad', DeviceType.tablet),
    (_laptop, 'Windows laptop', DeviceType.pc),
  ];

  /// What the app shows when it starts: the phone's one screen, or the
  /// Mac's window.
  Widget get home => phone
      ? HomeScreen(
          app: app,
          send: send,
          joiner: joiner,
          updater: updater,
          // Android 11 and later: nothing to allow.
          hasAccess: () async => true,
          askAccess: () async {},
        )
      : DesktopWindow(
          app: app,
          send: send,
          joiner: joiner,
          updater: updater,
          home: '/Users/me',
        );

  Future<void> open(WidgetTester tester) =>
      stage.open(tester, app: app, home: home);

  /// Opens the settings, on their first section, Setup: the phone's page
  /// of them, or the Mac's window with them open.
  Future<void> openSettings(WidgetTester tester) async {
    if (phone) {
      await stage.open(
        tester,
        app: app,
        home: PhoneSettings(
          app: app,
          send: send,
          joiner: joiner,
          updater: updater,
        ),
      );
    } else {
      await open(tester);
      app.fakeShell.openSettings();
      await stage.settle(tester);
    }
  }

  /// Presses what [finder] finds, scrolled to first, and waits for what
  /// it opens.
  Future<void> press(WidgetTester tester, Finder finder) async {
    // A page stays where it is when what is pressed is in view.
    if (finder.hitTestable().evaluate().isEmpty) {
      await tester.ensureVisible(finder);
      await tester.pump();
    }
    await tester.tap(finder);
    await stage.settle(tester);
  }

  Future<void> pressKey(WidgetTester tester, String name) =>
      press(tester, find.byKey(ValueKey(name)));

  Future<void> shot(WidgetTester tester, String name, {bool settled = true}) =>
      stage.shot(tester, name, settled: settled);

  /// Takes [name] at the top of the page that holds [inside], and
  /// `<name>-end` at its foot where the page goes on under the screen;
  /// then the page is at its top again. A page that goes on for a few points only has
  /// nothing more to show: its foot would be a twin.
  Future<void> shots(
    WidgetTester tester,
    String name, {
    required Finder inside,
  }) async {
    final position = tester
        .state<ScrollableState>(
          find.ancestor(of: inside, matching: find.byType(Scrollable)).first,
        )
        .position;
    position.jumpTo(0);
    await shot(tester, name);
    if (position.maxScrollExtent < 40) return;
    await stage.toEnd(tester, inside: inside);
    await shot(tester, '$name-end');
    position.jumpTo(0);
    await stage.settle(tester, frames: 4);
  }
}

/// An [Updater] that shows what a scene sets: version 2.5.0, which is
/// offered 2.7.0. [installs] as on Android, which installs by itself; a
/// Mac opens the page of the download.
class _Updates extends Updater {
  _Updates({required bool installs})
    : super(
        system: installs ? 'android' : 'macos',
        latest: () async => null,
        download: (info, file, {progress, stopped}) async => null,
        install: installs ? (_) async => true : null,
        enabled: () => true,
        checkedAt: () => null,
        saveChecked: (_) async {},
        offered: () => null,
        saveOffered: (_, _) async {},
        version: '2.5.0',
        build: 18,
        log: (_) {},
      );

  UpdateView? view;

  @override
  UpdateView? get shown => view;

  @override
  Future<void> accept() async {}

  @override
  void dismiss() {}

  @override
  Future<void> cameToFront() async {}

  void show(UpdateView? view) {
    this.view = view;
    notifyListeners();
  }
}

/// The phone held sideways without the system's bars, as the film's page
/// turns it: the emulator's 2400 x 1080 pixels. `Stage.phone` stands
/// upright and always has the bars, so the film has a stage of its own,
/// made the same way.
class _Sideways {
  static const _ratio = 2.625;
  static const _fallback = ['PaintEmojiPhone', 'PaintSymbols'];

  final _key = GlobalKey();

  Future<void> open(
    WidgetTester tester, {
    required FakeApp app,
    required Widget home,
  }) async {
    debugDisableShadows = false;
    tester.view.physicalSize = const Size(2400, 1080);
    tester.view.devicePixelRatio = _ratio;
    addTearDown(tester.view.reset);
    ThemeData theme(Brightness brightness) {
      final theme = appTheme(brightness);
      return theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamilyFallback: _fallback),
      );
    }

    await tester.pumpWidget(
      RepaintBoundary(
        key: _key,
        child: Device(
          phone: true,
          child: MaterialApp(
            title: 'File Syncer',
            debugShowCheckedModeBanner: false,
            locale: localeOf(app.strings.lang),
            supportedLocales: [for (final lang in Lang.values) localeOf(lang)],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: theme(Brightness.light),
            darkTheme: theme(Brightness.dark),
            themeMode: themeModeOf(app.settings.appearance),
            home: home,
          ),
        ),
      ),
    );
    await settle(tester);
  }

  /// As `Stage.settle`: the poster is read from a file on a real clock.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 150)),
    );
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await settle(tester);
    // A text whose style names no font is painted as blocks in a test.
    void visit(RenderObject object) {
      if (object is RenderParagraph) {
        final text = object.text;
        if (text.style?.fontFamily == null) {
          object.text = TextSpan(
            style: (text.style ?? const TextStyle()).copyWith(
              fontFamily: 'Roboto',
              fontFamilyFallback: _fallback,
            ),
            children: [text],
          );
        }
      }
      object.visitChildren(visit);
    }

    visit(tester.binding.rootElement!.renderObject!);
    await tester.pump();
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(_key),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: _ratio);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      File('$picturesOut/mobile/android-$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(data!.buffer.asUint8List());
    });
  }
}

/// A File Syncer that **Check connection** hears on the network.
Sighting _heard(
  String id,
  String name, {
  String? tag,
  bool setUp = true,
  String? version = '2',
}) => Sighting(
  id: id,
  name: name,
  version: version,
  tag: tag,
  setUp: setUp,
  host: '192.168.1.20',
);

/// **Check connection** as the settings open it, with a check that hears
/// what a scene puts on [air].
class _Check {
  _Check(
    this.side, {
    this.vpn = const VpnState(false, how: 'no tunnel'),
    this.wifi = true,
    this.listening = true,
  });

  final _Side side;
  final VpnState vpn;

  /// Whether the device is on a Wi-Fi, and whether it can receive.
  final bool wifi;
  final bool listening;
  final air = StreamController<Sighting>.broadcast();

  /// The user's other devices, heard.
  void hearMine() {
    for (final (id, name, _) in side.others) {
      air.add(_heard(id, name, tag: side.app.tag));
    }
  }

  /// Everybody else's: a device of another person, one that is not set
  /// up, and one that still has version 1.
  void hearOthers() {
    air
      ..add(_heard('jordan-0005', "Jordan's MacBook Pro", tag: 'f' * 16))
      ..add(_heard('tablet-0006', 'Tablet', setUp: false))
      ..add(_heard('desk-0007', 'Desk', version: null));
  }

  Future<void> open(WidgetTester tester) async {
    final app = side.app;
    await side.openSettings(tester);
    final check = ConnectionCheck(
      vpn: () async => vpn,
      hear: () => air.stream,
      ownAddresses: () async => [
        if (wifi) const LocalAddress('192.168.1.23', 'wlan0', NetKind.wifi),
      ],
      me: () => app.settings.me,
      tag: () => app.tag,
      listening: () => listening,
      now: () => DateTime(2026, 12, 24, 9, 41),
    );
    // What the row **Check connection** of Setup does, with this check.
    unawaited(
      showPage<void>(
        tester.element(find.byKey(const ValueKey('setup-check'))),
        builder: (_) => ConnectionPage(
          app: app,
          check: check,
          system: side.phone ? 'android' : 'macos',
          fromSettings: true,
        ),
      ),
    );
    await side.stage.settle(tester);
  }

  /// The list of devices has stood still for long enough.
  Future<void> stands(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(kCheckSettles);
    await tester.pump();
  }
}

/// What is new in [version], as `tool/whats_new.json` has it for the
/// apps of the version before.
Map<String, List<String>> _news(String version) {
  final all = jsonDecode(
    File('../tool/whats_new.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  return {
    for (final MapEntry(:key, :value)
        in (all[version] as Map<String, dynamic>).entries)
      key: [...(value as List).cast<String>()],
  };
}

void main() {
  setUpAll(loadPaintFonts);

  for (final phone in [true, false]) {
    final where = phone ? 'phone' : 'Mac';

    // ------------------------------------------------------- setting up

    for (final (ending, dark, language) in [
      ('', false, 'en'),
      ('-dark', true, 'en'),
      ('-russian', false, 'ru'),
      ('-serbian', false, 'sr'),
    ]) {
      scene('the first start$ending, $where', (tester) async {
        final side = _Side(phone, key: false, dark: dark, language: language);
        await side.open(tester);
        await side.shot(tester, 'first-start$ending');
      });
    }

    scene('Join my devices from the first start, $where', (tester) async {
      final side = _Side(phone, key: false);
      final joiner = side.joiner;
      await side.open(tester);
      await side.pressKey(tester, 'step-join');
      await side.shot(tester, 'join');

      final field = find.byType(TextField);
      await tester.enterText(field, '4182');
      await side.pressKey(tester, 'join-go');
      await side.shot(tester, 'join-incomplete');

      await tester.enterText(field, '418205');
      await tester.pump();
      await side.shot(tester, 'join-typed');

      // The other device is looked for.
      joiner
        ..hold = Completer<void>()
        ..result = JoinResult.nobodyAdding;
      await side.pressKey(tester, 'join-go');
      await side.shot(tester, 'join-looking', settled: false);
      joiner.hold!.complete();
      joiner.hold = null;
      await side.stage.settle(tester);
      await side.shot(tester, 'join-none');

      for (final (how, name) in [
        (JoinResult.noMatch, 'join-no-match'),
        (JoinResult.newDigits, 'join-new-code'),
        (JoinResult.failed, 'join-failed'),
        (JoinResult.added, 'join-connected'),
      ]) {
        joiner.result = how;
        await side.pressKey(tester, 'join-go');
        await side.shot(tester, name);
      }
    });

    scene('Join my devices in dark, $where', (tester) async {
      final side = _Side(phone, key: false, dark: true);
      await side.open(tester);
      await side.pressKey(tester, 'step-join');
      await tester.enterText(find.byType(TextField), '418205');
      await tester.pump();
      await side.shot(tester, 'join-dark');
    });

    scene('Join my devices from the settings, $where', (tester) async {
      final side = _Side(phone);
      await side.openSettings(tester);
      await side.pressKey(tester, 'setup-join');
      await side.shot(tester, 'join-leaves');
    });

    scene('Add another device, $where', (tester) async {
      final side = _Side(phone);
      final app = side.app;
      await side.openSettings(tester);
      await side.pressKey(tester, 'setup-add');
      app.opened!.update(left: const Duration(minutes: 4, seconds: 52));
      await side.shot(tester, 'add-device');

      app.opened!.update(state: JoinHostState.expired, left: Duration.zero);
      await side.shot(tester, 'add-device-expired');

      await side.pressKey(tester, 'adding-new');
      app.opened!.update(
        state: JoinHostState.tooManyTries,
        failures: 3,
        left: Duration.zero,
      );
      await side.shot(tester, 'add-device-too-many');

      await side.pressKey(tester, 'adding-new');
      app.opened!.update(
        state: JoinHostState.added,
        left: Duration.zero,
        addedName: 'Tablet',
      );
      await side.shot(tester, 'add-device-connected');
    });

    for (final (ending, dark, language) in [
      ('-dark', true, 'en'),
      ('-russian', false, 'ru'),
      ('-serbian', false, 'sr'),
    ]) {
      scene('Add another device$ending, $where', (tester) async {
        final side = _Side(phone, dark: dark, language: language);
        await side.openSettings(tester);
        await side.pressKey(tester, 'setup-add');
        side.app.opened!.update(left: const Duration(minutes: 4, seconds: 52));
        await side.shot(tester, 'add-device$ending');
      });
    }

    // -------------------------------------------------- check connection

    for (final dark in [false, true]) {
      scene('Check connection${dark ? ' in dark' : ''}, $where', (
        tester,
      ) async {
        final side = _Side(phone, dark: dark);
        final check = _Check(side);
        final page = find.byKey(const ValueKey('check-again'));
        await check.open(tester);
        check.hearMine();
        await tester.pump();
        await tester.pump();
        if (dark) {
          check.hearOthers();
          await check.stands(tester);
          await side.shot(tester, 'check-connection-dark');
          return;
        }
        await side.shot(tester, 'check-connection-listening', settled: false);

        check.hearOthers();
        await check.stands(tester);
        await side.shots(tester, 'check-connection', inside: page);

        await side.pressKey(tester, 'check-ready');
        await side.shot(tester, 'check-connection-details');
        await side.pressKey(tester, 'check-ready');

        await side.pressKey(tester, 'check-match');
        await side.shots(tester, 'check-connection-match', inside: page);

        await side.pressKey(tester, 'check-differ');
        await side.shots(tester, 'check-connection-causes', inside: page);

        await side.pressKey(tester, 'check-match');
        await side.pressKey(tester, 'check-copy');
        await side.shot(tester, 'check-connection-report');
        await side.pressKey(tester, 'report-copy');
        await side.stage.toEnd(tester, inside: page);
        await side.shot(tester, 'check-connection-copied');
      });
    }

    scene('Check connection with a VPN on, $where', (tester) async {
      final side = _Side(phone);
      // Android knows that a VPN is on; a Mac can only guess, and lets
      // the user say that it is off.
      final check = _Check(
        side,
        vpn: phone
            ? const VpnState(true, certain: true, how: 'interface tun0')
            : const VpnState(true, how: 'interface utun4'),
      );
      await check.open(tester);
      await side.shot(tester, 'check-connection-vpn');
    });

    scene('Check connection with this device not ready, $where', (
      tester,
    ) async {
      final side = _Side(phone);
      final check = _Check(side, wifi: false, listening: false);
      await check.open(tester);
      await check.stands(tester);
      await side.shots(
        tester,
        'check-connection-not-ready',
        inside: find.byKey(const ValueKey('check-again')),
      );
    });

    // --------------------------------------- help, the film, the update

    scene('the guide, $where', (tester) async {
      final side = _Side(phone);
      await side.openSettings(tester);
      await side.press(
        tester,
        phone
            ? find.byKey(const ValueKey('settings-help'))
            : find.byWidgetPredicate(
                (widget) => widget is BarButton && widget.symbol == Symbol.help,
              ),
      );
      await side.shots(
        tester,
        'help',
        inside: find.byKey(const ValueKey('help-watch')),
      );
    });

    scene('the film, $where', (tester) async {
      final side = _Side(phone);
      final player = fakeFilm();
      final page = TutorialPage(app: side.app, player: player);
      final steps = find.byTooltip(side.s.tutorialSteps);
      if (phone) {
        final stage = _Sideways();
        await stage.open(tester, app: side.app, home: page);
        await stage.shot(tester, 'tutorial');
        await tester.tap(steps);
        await stage.shot(tester, 'tutorial-steps');
      } else {
        await side.stage.open(tester, app: side.app, home: page);
        await side.shot(tester, 'tutorial');
        await side.press(tester, steps);
        await side.shot(tester, 'tutorial-steps');
      }
    });

    scene('a film that cannot be played, $where', (tester) async {
      final side = _Side(phone);
      final player = fakeFilm()..failing = true;
      final page = TutorialPage(app: side.app, player: player);
      if (phone) {
        final stage = _Sideways();
        await stage.open(tester, app: side.app, home: page);
        await stage.shot(tester, 'tutorial-failed');
      } else {
        await side.stage.open(tester, app: side.app, home: page);
        await side.shot(tester, 'tutorial-failed');
      }
    });

    scene('the update, $where', (tester) async {
      final updater = _Updates(installs: phone);
      addTearDown(updater.dispose);
      final side = _Side(phone)..updater = updater;
      const bytes = 30198988;
      UpdateView view(UpdateStage stage, {int received = 0}) => UpdateView(
        stage: stage,
        version: '2.7.0',
        received: received,
        bytes: bytes,
        news: _news('2.7.0'),
        earlier: [VersionNews('2.6.0', _news('2.6.0'))],
      );
      final page = find.byKey(const ValueKey('update-later'));
      await side.open(tester);
      updater.show(view(UpdateStage.offered));
      await side.stage.settle(tester);
      await side.shots(tester, 'update', inside: page);

      await side.pressKey(tester, 'update-more-2.6.0');
      await side.shots(tester, 'update-earlier', inside: page);

      // A Mac opens the page of the download and updates nothing itself.
      if (phone) {
        for (final (stage, received, name) in [
          (UpdateStage.downloading, 13002342, 'update-downloading'),
          (UpdateStage.waiting, bytes, 'update-waiting'),
          (UpdateStage.installing, bytes, 'update-installing'),
          (UpdateStage.failed, 0, 'update-failed'),
        ]) {
          updater.show(view(stage, received: received));
          await side.stage.settle(tester);
          await side.shot(tester, name);
        }
      }

      // The first start as the new version.
      updater.show(
        const UpdateView(stage: UpdateStage.updated, version: '2.7.0'),
      );
      await side.stage.settle(tester);
      await side.shot(tester, 'update-up-to-date');
    });
  }

  // The Mac's smallest window, where a page is laid out another way.

  scene('the first start in the smallest window', (tester) async {
    final side = _Side(false, key: false, window: Stage.compact);
    await side.open(tester);
    await side.shot(tester, 'first-start-compact');
  });

  scene('Check connection in the smallest window', (tester) async {
    final side = _Side(false, window: Stage.compact);
    final check = _Check(side);
    await check.open(tester);
    check
      ..hearMine()
      ..hearOthers();
    await check.stands(tester);
    await side.shots(
      tester,
      'check-connection-compact',
      inside: find.byKey(const ValueKey('check-again')),
    );
  });
}
