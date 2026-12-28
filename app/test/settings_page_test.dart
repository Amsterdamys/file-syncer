import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/circle_screens.dart';
import 'package:screensync/src/connection_page.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/desk_settings.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/device_art.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/phone_settings.dart';
import 'package:screensync/src/prefs_parts.dart';
import 'package:screensync/src/settings_page.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/tide_page.dart';
import 'package:screensync/src/tutorial_page.dart';
import 'package:screensync/src/updater.dart';
import 'package:screensync/src/version.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'fit.dart' as fit;

/// A device of this one's that the last search found; one that still has
/// version 1 is [outdated].
FoundDevice found(String id, String name, {bool outdated = false}) =>
    FoundDevice(
      peer: Peer(id: id, name: name),
      address: Uri.parse('https://192.168.1.23:8765'),
      outdated: outdated,
    );

/// The systems the settings are drawn for.
enum On { android, iphone, mac, windows }

const phoneSize = Size(396, 840);
const compact = Size(420, 540);
const standard = Size(810, 620);
const wide = Size(1190, 735);

void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakeSend send;
  late FakeJoiner joiner;
  late FakeUpdater updater;
  late int quits;
  final en = stringsOf(Lang.en);

  FakeApp appOf(On system) => switch (system) {
    On.android =>
      FakeApp()
        ..current = FakeApp().current.copyWith(
          name: 'Pixel 8',
          folder: '/storage/emulated/0/Download/File Syncer',
          language: 'en',
        ),
    On.iphone =>
      FakeApp(apple: 'iPhone')
        ..current = FakeApp().current.copyWith(
          name: 'iPhone',
          folder: '/var/mobile/Containers/Data/Application/NOW/Documents',
          background: false,
          language: 'en',
        ),
    On.mac =>
      FakeApp()
        ..current = FakeApp().current.copyWith(
          name: 'MacBook Pro',
          folder: '/Users/me/Documents/File Syncer',
          language: 'en',
        ),
    On.windows =>
      FakeApp(windows: true)
        ..current = FakeApp().current.copyWith(
          name: 'Windows laptop',
          folder: r'C:\Users\me\Downloads\File Syncer',
          language: 'en',
        ),
  };

  setUp(() {
    updater = FakeUpdater();
    quits = 0;
  });
  tearDown(() => updater.dispose());

  /// The settings themselves, as [system] has them.
  Widget settings(On system) => switch (system) {
    On.android => PhoneSettings(
      app: app,
      send: send,
      joiner: joiner,
      updater: updater,
    ),
    On.iphone => PhoneSettings(app: app, send: send, joiner: joiner),
    On.mac || On.windows => Scaffold(
      body: DeskSettings(
        app: app,
        send: send,
        joiner: joiner,
        home: system == On.mac ? '/Users/me' : r'C:\Users\me',
        windows: system == On.windows,
        updater: updater,
        onQuit: system == On.windows ? () => quits++ : null,
      ),
    ),
  };

  Future<void> pump(
    WidgetTester tester,
    On system, {
    Size? size,
    String lang = 'en',
    bool wordFont = false,
    Brightness brightness = Brightness.light,
    bool tools = true,
  }) async {
    final phone = system == On.android || system == On.iphone;
    app = appOf(system);
    app.current = app.current.copyWith(language: lang);
    send = FakeSend(app, connection: tools ? quietTools() : null);
    joiner = FakeJoiner(app);
    tester.view.physicalSize = size ?? (phone ? phoneSize : standard);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final theme = appTheme(brightness, desktop: !phone);
    await tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          theme: wordFont ? fit.inWordFont(theme) : theme,
          home: settings(system),
        ),
      ),
    );
    await tester.pump();
  }

  Finder key(String name) => find.byKey(ValueKey(name));
  Finder tabOf(SettingsTab tab) => key('segment-$tab');

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pump();
  }

  Future<void> go(WidgetTester tester, SettingsTab tab) =>
      tap(tester, tabOf(tab));

  SettingsTab chosen(WidgetTester tester) =>
      tester.widget<Segmented<SettingsTab>>(key('settings-tabs')).value;

  String? pageTitle(WidgetTester tester) =>
      tester.widget<TidePage>(find.byType(TidePage).last).title;

  group('Device type', () {
    for (final system in On.values) {
      final phone = system == On.android || system == On.iphone;
      testWidgets('on ${system.name}: the row under the device\'s line '
          'says the type and opens its page inside Setup; a tile chosen '
          'there is saved and announced at once, and Done goes back', (
        tester,
      ) async {
        await pump(tester, system, wordFont: true);
        app.current = app.current.copyWith(
          deviceType: phone ? DeviceType.phone : DeviceType.pc,
        );
        app.set();
        await tester.pump();
        final name = app.current.name;
        // The line of this device has its own picture.
        expect(
          tester.widget<DeviceArt>(key('setup-device-art')).type,
          phone ? DeviceType.phone : DeviceType.pc,
        );
        final row = key('setup-type');
        expect(
          tester.getTopLeft(row).dy,
          greaterThan(tester.getBottomLeft(key('setup-name')).dy),
        );
        // Connecting comes first on Setup (the owner, 2026-12-15).
        expect(
          tester.getTopLeft(key('setup-name')).dy,
          greaterThan(tester.getBottomLeft(key('setup-join')).dy),
        );
        expect(
          tester.getBottomLeft(row).dy,
          lessThan(tester.getTopLeft(key('setup-recovery')).dy),
        );
        expect(
          find.descendant(of: row, matching: find.text('Device type')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: row,
            matching: find.text(phone ? 'Phone' : 'Computer'),
          ),
          findsOneWidget,
        );

        await tap(tester, row);
        await tester.pumpAndSettle();
        // Inside Setup: the sections are still there, Setup chosen.
        expect(chosen(tester), SettingsTab.setup);
        expect(find.text('Connect your devices'), findsNothing);
        expect(find.text('Device type'), findsOneWidget);
        expect(
          find.text(
            'Choose how $name appears on your other devices over Wi-Fi.',
            findRichText: true,
          ),
          findsOneWidget,
        );
        final tiles = [
          for (final type in ['phone', 'tablet', 'pc']) key('type-$type'),
        ];
        expect(
          {for (final tile in tiles) tester.getTopLeft(tile).dy},
          hasLength(1),
          reason: 'the three stand in one row',
        );
        expect(
          tester.getTopLeft(tiles[0]).dx,
          lessThan(tester.getTopLeft(tiles[1]).dx),
        );
        expect(
          tester.getTopLeft(tiles[1]).dx,
          lessThan(tester.getTopLeft(tiles[2]).dx),
        );
        for (final (i, type) in [
          DeviceType.phone,
          DeviceType.tablet,
          DeviceType.pc,
        ].indexed) {
          expect(
            tester
                .widget<DeviceArt>(
                  find.descendant(
                    of: tiles[i],
                    matching: find.byType(DeviceArt),
                  ),
                )
                .type,
            type,
          );
        }
        expect(find.byKey(const ValueKey('type-tick')), findsOneWidget);
        expect(
          tester.getSemantics(tiles[phone ? 0 : 2]),
          isSemantics(
            label: phone ? 'Phone' : 'Computer',
            isButton: true,
            isSelected: true,
            hasSelectedState: true,
            isInMutuallyExclusiveGroup: true,
            hasTapAction: true,
            isFocusable: true,
            hasFocusAction: true,
          ),
        );
        // What the other devices will show.
        final preview = key('type-preview');
        expect(find.text('On your other devices'), findsOneWidget);
        expect(
          find.descendant(of: preview, matching: find.text(name)),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: preview,
            matching: find.text(phone ? 'Phone' : 'Computer'),
          ),
          findsOneWidget,
        );

        app.calls.clear();
        await tap(tester, tiles[1]);
        await tester.pump();
        expect(app.calls, ['setDeviceType tablet']);
        expect(app.settings.deviceType, DeviceType.tablet);
        expect(
          tester
              .widget<DeviceArt>(
                find.descendant(of: preview, matching: find.byType(DeviceArt)),
              )
              .type,
          DeviceType.tablet,
        );
        expect(
          find.descendant(of: preview, matching: find.text('Tablet')),
          findsOneWidget,
        );
        // The same again asks for nothing.
        await tap(tester, tiles[1]);
        expect(app.calls, ['setDeviceType tablet']);

        await tap(tester, find.text('Done'));
        await tester.pumpAndSettle();
        expect(chosen(tester), SettingsTab.setup);
        expect(find.text('Connect your devices'), findsOneWidget);
        expect(
          find.descendant(of: key('setup-type'), matching: find.text('Tablet')),
          findsOneWidget,
        );
        expect(
          tester.widget<DeviceArt>(key('setup-device-art')).type,
          DeviceType.tablet,
        );
      });
    }

    testWidgets('another section closes the page: back on Setup, the '
        'section itself shows', (tester) async {
      await pump(tester, On.android);
      await tap(tester, key('setup-type'));
      await tester.pumpAndSettle();
      expect(key('type-preview'), findsOneWidget);
      await go(tester, SettingsTab.app);
      await go(tester, SettingsTab.setup);
      expect(key('type-preview'), findsNothing);
      expect(find.text('Connect your devices'), findsOneWidget);
    });

    for (final (system, size) in [
      (On.android, phoneSize),
      (On.android, const Size(320, 568)),
      (On.iphone, phoneSize),
      (On.mac, compact),
      (On.mac, standard),
      (On.mac, wide),
      (On.windows, compact),
    ]) {
      for (final lang in Lang.values) {
        for (final scale in [1.0, 2.0]) {
          for (final brightness in Brightness.values) {
            testWidgets('the row and the page hold on ${system.name} at '
                '${size.width.toInt()} × ${size.height.toInt()} in '
                '${lang.code} at text ×$scale, ${brightness.name}: no word '
                'cut, every tile and Done in reach', (tester) async {
              tester.platformDispatcher.textScaleFactorTestValue = scale;
              addTearDown(
                tester.platformDispatcher.clearTextScaleFactorTestValue,
              );
              await pump(
                tester,
                system,
                size: size,
                lang: lang.code,
                wordFont: true,
                brightness: brightness,
              );
              app.current = app.current.copyWith(name: "Jordan's MacBook Pro");
              app.set();
              await tester.pump();
              final s = app.strings;
              expect(tester.takeException(), isNull);
              fit.wordsWhole(tester, 'setup', names: [app.current.name]);
              await fit.reachable(tester, key('setup-type'), size, 'row');
              await tap(tester, key('setup-type'));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              fit.wordsWhole(tester, 'type page', names: [app.current.name]);
              for (final type in ['phone', 'tablet', 'pc']) {
                await fit.reachable(tester, key('type-$type'), size, type);
              }
              await fit.reachable(tester, find.text(s.done), size, 'done');
              expect(tester.takeException(), isNull);
            });
          }
        }
      }
    }
  });

  group('the three sections', () {
    for (final system in On.values) {
      testWidgets('on ${system.name}: Setup, Receiving and App in one '
          'control under the bar; Setup first', (tester) async {
        await pump(tester, system);
        final tabs = tester.widget<Segmented<SettingsTab>>(
          key('settings-tabs'),
        );
        expect(tabs.options.values.toList(), ['Devices', 'Receiving', 'App']);
        expect(tabs.inCard, isFalse);
        expect(chosen(tester), SettingsTab.setup);
        expect(find.text('Connect your devices'), findsOneWidget);
        await go(tester, SettingsTab.receiving);
        expect(chosen(tester), SettingsTab.receiving);
        expect(find.text('Connect your devices'), findsNothing);
        expect(find.text('When files arrive'), findsOneWidget);
        await go(tester, SettingsTab.app);
        expect(find.text('When files arrive'), findsNothing);
        expect(find.text('Preferences'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    for (final lang in Lang.values) {
      testWidgets('in ${lang.code}, in a phone\'s own letters, the three '
          'stand side by side at the usual text size, on a phone and in '
          'the smallest window', (tester) async {
        for (final (system, size) in [
          (On.android, phoneSize),
          (On.mac, compact),
        ]) {
          await pump(
            tester,
            system,
            size: size,
            lang: lang.code,
            wordFont: true,
          );
          final tops = {
            for (final tab in SettingsTab.values)
              tester.getTopLeft(tabOf(tab)).dy,
          };
          expect(tops, hasLength(1), reason: '${system.name} ${lang.code}');
          fit.wordsWhole(tester, '${system.name} ${lang.code}');
        }
      });
    }

    testWidgets('a phone\'s bar has the way back and "Settings"', (
      tester,
    ) async {
      await pump(tester, On.android);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('File Syncer'), findsNothing);
      expect(find.byTooltip('Back'), findsOneWidget);
    });

    testWidgets('the section stays the chosen one behind a page it opened, '
        'and when that page is left', (tester) async {
      await pump(tester, On.android);
      await go(tester, SettingsTab.app);
      await tap(tester, key('app-language'));
      await tester.pumpAndSettle();
      expect(pageTitle(tester), 'Language');
      await tester.tap(find.byTooltip('Back').last);
      await tester.pumpAndSettle();
      expect(find.byType(TidePage), findsNothing);
      expect(chosen(tester), SettingsTab.app);
      // And over a change of everything the page says.
      await tap(tester, key('app-language'));
      await tester.pumpAndSettle();
      await tap(tester, key('language-ru'));
      await tester.pumpAndSettle();
      expect(chosen(tester), SettingsTab.app);
      expect(find.text(stringsOf(Lang.ru).preferences), findsOneWidget);
    });

    testWidgets('settings that are opened again start on Setup', (
      tester,
    ) async {
      app = appOf(On.android);
      send = FakeSend(app);
      joiner = FakeJoiner(app);
      tester.view.physicalSize = phoneSize;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        Device(
          phone: true,
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showPage<void>(
                    context,
                    builder: (_) =>
                        PhoneSettings(app: app, send: send, joiner: joiner),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await go(tester, SettingsTab.receiving);
      expect(chosen(tester), SettingsTab.receiving);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(chosen(tester), SettingsTab.setup);
    });

    testWidgets('on a computer the column is in the middle, at most 620 '
        'wide; on a tablet too, with the arrow where the column starts', (
      tester,
    ) async {
      await pump(tester, On.mac, size: wide);
      final tabs = tester.getRect(key('settings-tabs'));
      expect(tabs.width, 620);
      expect(tabs.center.dx, closeTo(wide.width / 2, 0.5));
      await pump(tester, On.iphone, size: const Size(1024, 1366));
      final column = tester.getRect(key('settings-tabs'));
      expect(column.width, 620);
      expect(column.center.dx, 512);
      expect(tester.getRect(find.byTooltip('Back')).left, column.left);
      expect(tester.takeException(), isNull);
    });
  });

  group('Setup', () {
    for (final (system, kind, name) in [
      (On.android, 'This phone', 'Pixel 8'),
      (On.iphone, 'This iPhone', 'iPhone'),
      (On.mac, 'This Mac', 'MacBook Pro'),
      (On.windows, 'This PC', 'Windows laptop'),
    ]) {
      testWidgets('on ${system.name} it shows this device: its '
          'picture, "$kind", its name large, and Rename with the pencil at '
          'the end', (tester) async {
        final handle = tester.ensureSemantics();
        await pump(tester, system);
        expect(find.text(kind), findsOneWidget);
        final shown = tester.widget<Text>(key('setup-name'));
        expect(shown.data, name);
        expect(shown.style!.fontSize, 24);
        final rename = tester.widget<PrefsLink>(key('setup-rename'));
        expect(rename.label, 'Rename');
        expect(rename.symbol, Symbol.edit);
        expect(
          tester.getCenter(key('setup-rename')).dx,
          greaterThan(tester.getCenter(key('setup-name')).dx),
        );
        expect(find.bySemanticsLabel('$kind, $name'), findsOneWidget);
        // The picture is of the type this device was given.
        expect(
          tester.widget<DeviceArt>(key('setup-device-art')).type,
          app.settings.deviceType,
        );
        handle.dispose();
      });
    }

    testWidgets('a long name is cut after two lines; all of it is said and '
        'shown when pointed at, and Rename stays in reach', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, On.android);
      const long = 'Xiaomi 11T Pro рабочий телефон 12';
      app.current = app.current.copyWith(name: long);
      app.set();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.widget<Text>(key('setup-name')).maxLines, 2);
      expect(find.bySemanticsLabel('This phone, $long'), findsOneWidget);
      expect(find.byTooltip(long), findsOneWidget);
      await fit.reachable(tester, key('setup-rename'), phoneSize, 'rename');
      handle.dispose();
    });

    testWidgets('Rename opens the page with the name; Save gives the app '
        'the new one, and leaving it gives it none', (tester) async {
      await pump(tester, On.android);
      await tap(tester, key('setup-rename'));
      await tester.pumpAndSettle();
      expect(pageTitle(tester), 'Rename this device');
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Pixel 8',
      );
      await tester.tap(key('name-cancel'));
      await tester.pumpAndSettle();
      expect(app.calls, isEmpty);
      expect(tester.widget<Text>(key('setup-name')).data, 'Pixel 8');
      await tap(tester, key('setup-rename'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Pixel 8 Pro');
      await tester.tap(key('name-save'));
      await tester.pumpAndSettle();
      expect(app.calls, ['setName Pixel 8 Pro']);
      expect(tester.widget<Text>(key('setup-name')).data, 'Pixel 8 Pro');
    });

    testWidgets('under "Connect your devices" stand two cards, each with '
        'its line and the picture of which way the digits go', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, On.android);
      final p = Palette.of(tester.element(key('setup-add')));
      for (final (card, title, hint, join, back) in [
        (
          'setup-add',
          'Add another device',
          en.addDeviceHint,
          false,
          p.fileCard,
        ),
        ('setup-join', 'Join my devices', en.joinMineCard, true, p.textCard),
      ]) {
        final inCard = find.descendant(
          of: key(card),
          matching: find.byType(CodePath),
        );
        expect(tester.widget<CodePath>(inCard).join, join);
        expect(tester.widget<CodePath>(inCard).computer, isFalse);
        expect(
          find.descendant(of: key(card), matching: find.text(title)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: key(card), matching: find.text(hint)),
          findsOneWidget,
        );
        expect(
          tester
              .widget<Material>(
                find
                    .descendant(of: key(card), matching: find.byType(Material))
                    .first,
              )
              .color,
          back,
        );
        expect(find.bySemanticsLabel('$title. $hint'), findsOneWidget);
      }
      expect(en.addDeviceHint, 'Show a code here. Type it on the new device.');
      expect(
        en.joinMineCard,
        'Get a code from your other device. Enter it here.',
      );
      handle.dispose();
    });

    testWidgets('with large system text the title of a card is no smaller '
        'than the line under it (N2)', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final system in [On.android, On.mac]) {
        await pump(tester, system, wordFont: true);
        double drawn(String text) {
          final at = tester.widget<Text>(
            find.descendant(of: key('setup-add'), matching: find.text(text)),
          );
          return (at.textScaler ?? const TextScaler.linear(2)).scale(
            at.style!.fontSize!,
          );
        }

        expect(
          drawn('Add another device'),
          greaterThanOrEqualTo(drawn(en.addDeviceHint)),
          reason: '$system',
        );
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('on a phone and in a narrow window the cards stand one '
        'under the other, the picture at the right; in a wider window side '
        'by side, the picture on top', (tester) async {
      for (final (system, size, beside) in [
        (On.android, phoneSize, false),
        (On.mac, compact, false),
        (On.mac, standard, true),
        (On.mac, wide, true),
      ]) {
        await pump(tester, system, size: size, wordFont: true);
        final add = tester.getRect(key('setup-add'));
        final join = tester.getRect(key('setup-join'));
        final path = tester.getRect(
          find.descendant(
            of: key('setup-add'),
            matching: find.byType(CodePath),
          ),
        );
        final words = tester.getRect(
          find.descendant(
            of: key('setup-add'),
            matching: find.text('Add another device'),
          ),
        );
        if (beside) {
          expect(join.left, greaterThan(add.right), reason: '$size');
          expect(join.top, add.top);
          expect(add.height, join.height);
          expect(path.bottom, lessThanOrEqualTo(words.top), reason: '$size');
          // On a computer this device is the computer of the picture.
          expect(
            tester
                .widget<CodePath>(
                  find.descendant(
                    of: key('setup-add'),
                    matching: find.byType(CodePath),
                  ),
                )
                .computer,
            isTrue,
          );
        } else {
          expect(join.top, greaterThan(add.bottom), reason: '$size');
          expect(join.left, add.left);
          expect(path.left, greaterThan(words.right - 1), reason: '$size');
        }
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('Add another device shows its digits on a page of the '
        'settings; leaving it closes the adding', (tester) async {
      await pump(tester, On.android);
      await tap(tester, key('setup-add'));
      await tester.pumpAndSettle();
      expect(app.calls, ['openAdding']);
      expect(pageTitle(tester), 'Add another device');
      expect(
        tester.widget<TidePage>(find.byType(TidePage)).barTitle,
        'Settings',
      );
      expect(find.text('418 205'), findsOneWidget);
      await tester.tap(find.byTooltip('Back').last);
      await tester.pumpAndSettle();
      expect(app.calls, ['openAdding', 'closeAdding']);
      expect(find.byType(PhoneSettings), findsOneWidget);
      expect(chosen(tester), SettingsTab.setup);
    });

    testWidgets('Join my devices asks for the digits, and warns only while '
        'the last search found devices of this one\'s', (tester) async {
      await pump(tester, On.android);
      send.found = [found('old', 'Pixel 6', outdated: true)];
      await tap(tester, key('setup-join'));
      await tester.pumpAndSettle();
      expect(pageTitle(tester), 'Join my devices');
      expect(find.byType(TextField), findsOneWidget);
      expect(key('join-leaves'), findsNothing);
      await tap(tester, key('join-cancel'));
      await tester.pumpAndSettle();
      // A device of version 1 is not one of its devices: it is not left.
      send.found = [
        found('mac1', 'MacBook Pro'),
        found('tab3', 'iPad'),
        found('old', 'Pixel 6', outdated: true),
      ];
      final had = app.current.key;
      await tap(tester, key('setup-join'));
      await tester.pumpAndSettle();
      expect(key('join-leaves'), findsOneWidget);
      await tap(tester, key('join-cancel'));
      await tester.pumpAndSettle();
      expect(joiner.typed, isEmpty);
      expect(app.calls, isEmpty);
      expect(app.current.key, had);
    });

    testWidgets('"Missing a device?" has Check connection, which opens the '
        'check as a page of the settings', (tester) async {
      await pump(tester, On.android);
      expect(
        find.descendant(
          of: key('setup-missing'),
          matching: find.text('Missing a device?'),
        ),
        findsOneWidget,
      );
      expect(find.text('Check both devices on the same Wi-Fi.'), findsOne);
      await tap(tester, key('setup-check'));
      await tester.pumpAndSettle();
      expect(find.byType(ConnectionPage), findsOneWidget);
      expect(
        tester.widget<ConnectionPage>(find.byType(ConnectionPage)).fromSettings,
        isTrue,
      );
      expect(
        tester.widget<TidePage>(find.byType(TidePage)).barTitle,
        'Settings',
      );
      await tester.tap(find.byTooltip('Back').last);
      await tester.pumpAndSettle();
      expect(find.byType(ConnectionPage), findsNothing);
    });

    testWidgets('where the app has no tools for the check there is no such '
        'card', (tester) async {
      await pump(tester, On.android, tools: false);
      expect(key('setup-missing'), findsNothing);
      expect(key('setup-check'), findsNothing);
      expect(key('setup-recovery'), findsOneWidget);
    });

    testWidgets('last comes a quiet row, Encryption & recovery, with the '
        'shield and a chevron; it opens its page', (tester) async {
      await pump(tester, On.mac);
      final row = tester.widget<PrefsLink>(key('setup-recovery'));
      expect(row.label, 'Encryption & recovery');
      expect(row.symbol, Symbol.shield);
      expect(row.after, Symbol.chevronRight);
      expect(row.quiet, isTrue);
      expect(
        tester.getTopLeft(key('setup-recovery')).dy,
        greaterThan(tester.getBottomLeft(key('setup-missing')).dy),
      );
      await tap(tester, key('setup-recovery'));
      await tester.pumpAndSettle();
      expect(find.byType(RecoveryPage), findsOneWidget);
      expect(app.calls, isEmpty);
    });

    testWidgets('the film\'s row is no longer in the settings', (tester) async {
      for (final system in On.values) {
        await pump(tester, system);
        for (final tab in SettingsTab.values) {
          await go(tester, tab);
          expect(find.textContaining('video'), findsNothing);
          expect(find.byType(TutorialPage), findsNothing);
          expect(
            tester
                .widgetList<SymbolIcon>(find.byType(SymbolIcon))
                .map((icon) => icon.symbol),
            isNot(contains(Symbol.play)),
          );
        }
      }
    });
  });

  group('Receiving', () {
    testWidgets('"When files arrive" is one control with two segments; the '
        'one in force is marked, and a tap on the other is saved', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester, On.android);
      await go(tester, SettingsTab.receiving);
      final control = tester.widget<Segmented<bool>>(key('receiving-ask'));
      expect(control.inCard, isTrue);
      expect(control.options.values.toList(), [
        'Save automatically',
        'Ask me first',
      ]);
      expect(control.value, isFalse);
      await tap(tester, find.text('Ask me first'));
      expect(app.calls, ['setAskFirst true']);
      expect(
        tester.widget<Segmented<bool>>(key('receiving-ask')).value,
        isTrue,
      );
      // One group for a screen reader, named after its heading.
      expect(find.bySemanticsLabel('When files arrive'), findsWidgets);
      handle.dispose();
    });

    testWidgets('on Android the folder is shown the short way, its parts '
        'set apart; the whole path is for a screen reader and for who '
        'points at it', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, On.android);
      await go(tester, SettingsTab.receiving);
      expect(find.text('Save files to'), findsOneWidget);
      expect(
        tester.widget<Text>(key('receiving-folder')).data,
        'Download / File Syncer',
      );
      const whole = '/storage/emulated/0/Download/File Syncer';
      expect(find.byTooltip(whole), findsOneWidget);
      expect(find.bySemanticsLabel(whole), findsOneWidget);
      // A phone has no Finder to show it in.
      expect(key('receiving-show'), findsNothing);
      handle.dispose();
    });

    testWidgets('Change folder lets the user choose another; a choosing '
        'that was cancelled or refused keeps the folder', (tester) async {
      await pump(tester, On.android);
      await go(tester, SettingsTab.receiving);
      expect(
        tester.widget<PrefsLink>(key('receiving-change')).label,
        'Change folder',
      );
      // Nothing chosen.
      await tap(tester, key('receiving-change'));
      await tester.pump();
      expect(app.calls, ['chooseFolder']);
      expect(
        tester.widget<Text>(key('receiving-folder')).data,
        'Download / File Syncer',
      );
      expect(app.current.folder, '/storage/emulated/0/Download/File Syncer');
      // The chosen folder is the receiving folder itself.
      app.nextFolder = '/storage/emulated/0/Documents/Received';
      await tap(tester, key('receiving-change'));
      await tester.pump();
      expect(
        tester.widget<Text>(key('receiving-folder')).data,
        'Documents / Received',
      );
      expect(app.current.folder, '/storage/emulated/0/Documents/Received');
    });

    testWidgets('on Android, "Background" has the switch Receive when '
        'closed, and the note under it says what each position means', (
      tester,
    ) async {
      await pump(tester, On.android);
      await go(tester, SettingsTab.receiving);
      expect(find.text('Background'), findsOneWidget);
      final toggle = key('receiving-background');
      expect(tester.widget<PrefsSwitch>(toggle).label, 'Receive when closed');
      expect(tester.widget<PrefsSwitch>(toggle).value, isTrue);
      expect(find.text(en.phoneNoteBackground), findsOneWidget);
      expect(find.text(en.phoneNote), findsNothing);
      await tap(tester, toggle);
      expect(app.calls, ['setBackground false']);
      expect(tester.widget<PrefsSwitch>(toggle).value, isFalse);
      expect(find.text(en.phoneNote), findsOneWidget);
      expect(find.text(en.phoneNoteBackground), findsNothing);
      // A computer's "After saving" is not for a phone.
      expect(key('receiving-after'), findsNothing);
    });

    testWidgets('on a phone that stops apps, Receiving leads to how File '
        'Syncer is kept running, while it receives when closed', (
      tester,
    ) async {
      await pump(tester, On.android);
      await go(tester, SettingsTab.receiving);
      expect(key('receiving-keep-running'), findsNothing);
      app.stopsApps = true;
      app.set();
      await tester.pump();
      await tap(tester, key('receiving-keep-running'));
      await tester.pumpAndSettle();
      expect(find.text('Open App launch'), findsOneWidget);
      await tap(tester, key('keep-running-done'));
      await tester.pumpAndSettle();
      await tap(tester, key('receiving-background'));
      expect(key('receiving-keep-running'), findsNothing);
    });

    testWidgets('with notifications off, the top of Receiving says what '
        'that costs, on an amber ground', (tester) async {
      await pump(tester, On.android);
      await go(tester, SettingsTab.receiving);
      expect(key('receiving-hint'), findsNothing);
      app.set(hint: en.noticesOff);
      await tester.pump();
      expect(tester.widget<NoticeBox>(key('receiving-hint')).warning, isTrue);
      expect(find.text(en.noticesOff), findsOneWidget);
      expect(
        tester.getBottomLeft(key('receiving-hint')).dy,
        lessThan(tester.getTopLeft(find.text('When files arrive')).dy),
      );
      // Only there.
      await go(tester, SettingsTab.setup);
      expect(find.text(en.noticesOff), findsNothing);
    });

    testWidgets('on an iPhone the one folder is named as the Files app '
        'shows it, with Open in Files; nothing to change or to switch, and '
        'a line on keeping the app open', (tester) async {
      await pump(tester, On.iphone);
      await go(tester, SettingsTab.receiving);
      expect(
        tester.widget<Text>(key('receiving-folder')).data,
        'Files app › File Syncer',
      );
      expect(find.textContaining('Containers'), findsNothing);
      expect(key('receiving-change'), findsNothing);
      expect(key('receiving-background'), findsNothing);
      expect(find.text('Background'), findsNothing);
      expect(
        find.text('This iPhone receives only while File Syncer is on screen.'),
        findsOneWidget,
      );
      final open = tester.widget<PrefsLink>(key('receiving-show'));
      expect(open.label, 'Open in Files');
      expect(open.after, Symbol.arrowRight);
      await tap(tester, key('receiving-show'));
      expect(app.calls, ['showFolder']);
    });

    for (final (system, shown, show) in [
      (On.mac, 'Documents / File Syncer', 'Show in Finder'),
      (On.windows, 'Downloads / File Syncer', 'Show in Explorer'),
    ]) {
      testWidgets('on ${system.name} the folder is "$shown", with Change '
          'folder at the left and "$show" at the right; "After saving" '
          'chooses between Just notify me and "$show"', (tester) async {
        await pump(tester, system);
        await go(tester, SettingsTab.receiving);
        expect(tester.widget<Text>(key('receiving-folder')).data, shown);
        expect(find.byTooltip(app.current.folder), findsOneWidget);
        expect(tester.widget<PrefsLink>(key('receiving-show')).label, show);
        expect(
          tester.getCenter(key('receiving-show')).dx,
          greaterThan(tester.getCenter(key('receiving-change')).dx),
        );
        await tap(tester, key('receiving-show'));
        expect(app.calls, ['showFolder']);
        await tap(tester, key('receiving-change'));
        expect(app.calls, ['showFolder', 'chooseFolder']);
        expect(find.text('After saving'), findsOneWidget);
        final after = tester.widget<Segmented<bool>>(key('receiving-after'));
        expect(after.options.values.toList(), ['Just notify me', show]);
        expect(after.value, isFalse);
        await tap(
          tester,
          find.descendant(
            of: key('receiving-after'),
            matching: find.text(show),
          ),
        );
        expect(app.calls.last, 'setShowOnReceive true');
        // A phone's switch is not for a computer.
        expect(key('receiving-background'), findsNothing);
        expect(key('receiving-hint'), findsNothing);
      });
    }

    testWidgets('a folder outside the home folder is shown whole, its parts '
        'set apart', (tester) async {
      await pump(tester, On.mac);
      app.current = app.current.copyWith(folder: '/Volumes/Disk/Received');
      app.set();
      await go(tester, SettingsTab.receiving);
      expect(
        tester.widget<Text>(key('receiving-folder')).data,
        'Volumes / Disk / Received',
      );
    });
  });

  group('App', () {
    testWidgets('"Preferences" has the language, which opens the page of '
        'the four to choose from, the one in force with a check', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester, On.android);
      await go(tester, SettingsTab.app);
      app.current = app.current.copyWith(language: null);
      app.set();
      await tester.pump();
      expect(find.text('Language'), findsOneWidget);
      expect(
        tester.widget<PrefsLink>(key('app-language')).label,
        'System default',
      );
      await tap(tester, key('app-language'));
      await tester.pumpAndSettle();
      expect(pageTitle(tester), 'Language');
      for (final words in ['System default', 'English', 'Русский', 'Srpski']) {
        expect(find.text(words), findsOneWidget);
      }
      expect(
        tester.getSemantics(find.bySemanticsLabel('System default')),
        isSemantics(label: 'System default', isChecked: true),
      );
      expect(
        find.descendant(
          of: key('language-'),
          matching: find.byType(SymbolIcon),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: key('language-ru'),
          matching: find.byType(SymbolIcon),
        ),
        findsNothing,
      );
      handle.dispose();
    });

    testWidgets('a tap on a language applies it at once and returns to the '
        'settings, now in that language; Back changes nothing', (tester) async {
      await pump(tester, On.android);
      await go(tester, SettingsTab.app);
      await tap(tester, key('app-language'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back').last);
      await tester.pumpAndSettle();
      expect(app.calls, isEmpty);
      await tap(tester, key('app-language'));
      await tester.pumpAndSettle();
      await tap(tester, key('language-sr'));
      await tester.pumpAndSettle();
      expect(app.calls, ['setLanguage sr']);
      expect(find.byType(TidePage), findsNothing);
      expect(find.text(stringsOf(Lang.sr).language), findsOneWidget);
      expect(tester.widget<PrefsLink>(key('app-language')).label, 'Srpski');
    });

    testWidgets('Start at login is a switch on a computer, and not there on '
        'a phone', (tester) async {
      await pump(tester, On.mac);
      await go(tester, SettingsTab.app);
      final login = key('app-login');
      expect(tester.widget<PrefsSwitch>(login).label, 'Start at login');
      expect(tester.widget<PrefsSwitch>(login).value, isTrue);
      await tap(tester, login);
      await tester.pump();
      expect(app.calls, ['setStartAtLogin false']);
      expect(tester.widget<PrefsSwitch>(login).value, isFalse);
      expect(find.text(en.startAtLoginFailed), findsNothing);
      for (final phone in [On.android, On.iphone]) {
        await pump(tester, phone);
        await go(tester, SettingsTab.app);
        expect(login, findsNothing);
        expect(find.text('Start at login'), findsNothing);
      }
    });

    testWidgets('where the system refuses to start the app at login, the '
        'switch goes back and a line says so; once it works the line goes', (
      tester,
    ) async {
      await pump(tester, On.windows);
      app.current = app.current.copyWith(startAtLogin: false);
      app.loginRefused = true;
      app.set();
      await go(tester, SettingsTab.app);
      final login = key('app-login');
      expect(tester.widget<PrefsSwitch>(login).value, isFalse);
      await tap(tester, login);
      await tester.pump();
      expect(app.calls, ['setStartAtLogin true']);
      expect(tester.widget<PrefsSwitch>(login).value, isFalse);
      expect(find.text(en.startAtLoginFailed), findsOneWidget);
      expect(
        tester.widget<Text>(find.text(en.startAtLoginFailed)).style!.color,
        Palette.of(tester.element(login)).danger,
      );
      app.loginRefused = false;
      await tap(tester, login);
      await tester.pump();
      expect(tester.widget<PrefsSwitch>(login).value, isTrue);
      expect(find.text(en.startAtLoginFailed), findsNothing);
    });

    testWidgets('the card "File Syncer" has the version with Check for '
        'updates at the right, and the switch Check automatically', (
      tester,
    ) async {
      await pump(tester, On.mac);
      await go(tester, SettingsTab.app);
      expect(find.text('File Syncer'), findsOneWidget);
      expect(find.text('Version 1.2.0'), findsOneWidget);
      final check = tester.widget<PrefsLink>(key('app-update'));
      expect(check.label, 'Check for updates');
      expect(
        tester.getCenter(key('app-update')).dx,
        greaterThan(tester.getCenter(find.text('Version 1.2.0')).dx),
      );
      expect(
        tester.getCenter(key('app-update')).dy,
        closeTo(tester.getCenter(find.text('Version 1.2.0')).dy, 1),
      );
      expect(
        tester.widget<PrefsSwitch>(key('app-auto')).label,
        'Check automatically',
      );
    });

    testWidgets('an iPhone, which has no updates from inside the app, shows '
        'the version only', (tester) async {
      await pump(tester, On.iphone);
      await go(tester, SettingsTab.app);
      expect(find.text('Version $kAppVersion'), findsOneWidget);
      expect(key('app-update'), findsNothing);
      expect(key('app-auto'), findsNothing);
      expect(find.text('Check for updates'), findsNothing);
      expect(find.text('Check automatically'), findsNothing);
    });

    for (final system in On.values) {
      testWidgets('the card "File Syncer" on $system has Privacy policy '
          'under the version, which opens the policy\'s page in the '
          'browser', (tester) async {
        await pump(tester, system);
        await go(tester, SettingsTab.app);
        expect(find.text('Privacy policy'), findsOneWidget);
        final open = tester.widget<PrefsLink>(key('app-privacy'));
        expect(open.label, 'Open');
        expect(open.after, Symbol.arrowUpRight);
        expect(open.semanticLabel, 'Privacy policy, opens in the browser');
        expect(
          tester.getCenter(key('app-privacy')).dy,
          greaterThan(tester.getCenter(find.textContaining('Version ')).dy),
        );
        await tap(tester, key('app-privacy'));
        expect(app.calls, contains('openPrivacyPolicy'));
        expect(find.text(en.privacyPolicyFailed), findsNothing);
      });
    }

    testWidgets('a device that cannot open the browser says where the '
        'policy is, so that it can be typed', (tester) async {
      await pump(tester, On.android);
      await go(tester, SettingsTab.app);
      app.opensPrivacy = false;
      await tap(tester, key('app-privacy'));
      await tester.pump();
      expect(find.text(en.privacyPolicyFailed), findsOneWidget);
      expect(find.text(kPrivacyAddress), findsOneWidget);
    });

    testWidgets('only Windows has the plain row Quit File Syncer, with the '
        'words on what closing the window does', (tester) async {
      await pump(tester, On.windows);
      await go(tester, SettingsTab.app);
      final quit = tester.widget<PrefsLink>(key('app-quit'));
      expect(quit.label, 'Quit File Syncer');
      expect(quit.quiet, isTrue);
      expect(find.text(en.quitNote), findsOneWidget);
      expect(en.quitNote, contains('next to the clock'));
      await tap(tester, key('app-quit'));
      expect(quits, 1);
      // Not in the other sections.
      await go(tester, SettingsTab.setup);
      expect(key('app-quit'), findsNothing);
      for (final other in [On.mac, On.android, On.iphone]) {
        await pump(tester, other);
        await go(tester, SettingsTab.app);
        expect(key('app-quit'), findsNothing, reason: other.name);
        expect(find.text('Quit File Syncer'), findsNothing);
      }
    });
  });

  // Review focus: Russian and Serbian run long. Nothing cut and everything
  // within reach at each of the design's sizes, at twice the text size.
  group('at every size, in every language, at text ×2', () {
    for (final (system, size) in [
      (On.android, phoneSize),
      (On.iphone, phoneSize),
      (On.mac, compact),
      (On.windows, compact),
      (On.mac, standard),
      (On.windows, wide),
    ]) {
      for (final lang in Lang.values) {
        final what =
            '${system.name} ${size.width.round()} × '
            '${size.height.round()} ${lang.code}';
        testWidgets('$what: no word is cut and everything takes its tap', (
          tester,
        ) async {
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await pump(
            tester,
            system,
            size: size,
            lang: lang.code,
            wordFont: true,
          );
          final phone = system == On.android || system == On.iphone;
          final ios = system == On.iphone;
          app.current = app.current.copyWith(
            name: 'Office laptop with a very long device name',
            startAtLogin: false,
          );
          app.loginRefused = true;
          app.set(hint: phone ? app.strings.noticesOff : null);
          updater.say(UpdateNote.cantCheck);
          await tester.pump();
          final names = [app.current.folder, app.current.name];

          Finder inside(String control, String segment) =>
              find.descendant(of: key(control), matching: key(segment));

          Future<void> holds(SettingsTab tab, List<Finder> all) async {
            await go(tester, tab);
            expect(tester.takeException(), isNull, reason: '$what $tab');
            fit.wordsWhole(tester, '$what $tab', names: names);
            for (final tab in SettingsTab.values) {
              await fit.reachable(tester, tabOf(tab), size, '$what tab $tab');
            }
            for (final finder in all) {
              await fit.reachable(tester, finder, size, '$what $finder');
            }
          }

          await holds(SettingsTab.setup, [
            key('setup-rename'),
            key('setup-add'),
            key('setup-join'),
            key('setup-check'),
            key('setup-recovery'),
          ]);
          await holds(SettingsTab.receiving, [
            inside('receiving-ask', 'segment-false'),
            inside('receiving-ask', 'segment-true'),
            if (!ios) key('receiving-change'),
            if (!phone || ios) key('receiving-show'),
            if (phone && !ios) key('receiving-background'),
            if (!phone) inside('receiving-after', 'segment-false'),
            if (!phone) inside('receiving-after', 'segment-true'),
          ]);
          await holds(SettingsTab.app, [
            key('app-language'),
            if (!phone) key('app-login'),
            if (!ios) key('app-update'),
            if (!ios) key('app-auto'),
            key('app-privacy'),
            if (system == On.windows) key('app-quit'),
          ]);
          if (!phone) {
            await tap(tester, key('app-login'));
            await tester.pump();
            expect(find.text(app.strings.startAtLoginFailed), findsOneWidget);
            expect(tester.takeException(), isNull);
            fit.wordsWhole(tester, '$what login refused', names: names);
          }
          await tap(tester, key('app-language'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          fit.wordsWhole(tester, '$what languages');
          await fit.reachable(tester, key('language-sr'), size, 'a language');
        });
      }
    }

    testWidgets('in the dark too', (tester) async {
      for (final system in On.values) {
        await pump(tester, system, brightness: Brightness.dark);
        for (final tab in SettingsTab.values) {
          await go(tester, tab);
          expect(tester.takeException(), isNull);
        }
      }
    });
  });
}
