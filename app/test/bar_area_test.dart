import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/bar_area.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/desk_home.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/tide_page.dart';
import 'package:screensync/src/sheets.dart';

void main() {
  late int zooms;
  setUp(() => zooms = 0);

  Future<void> pump(WidgetTester tester, Widget bar, {bool mac = true}) async {
    tester.view.physicalSize = const Size(810, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      WindowBar(
        onDoubleClick: mac ? () => zooms++ : null,
        child: Device(
          phone: false,
          child: MaterialApp(
            theme: appTheme(Brightness.light, desktop: true),
            home: Scaffold(body: Column(children: [bar])),
          ),
        ),
      ),
    );
  }

  /// One click at [at], and [wait] until the next may come.
  Future<void> click(
    WidgetTester tester,
    Offset at, {
    int wait = 120,
    int buttons = kPrimaryButton,
  }) async {
    final mouse = await tester.startGesture(
      at,
      kind: PointerDeviceKind.mouse,
      buttons: buttons,
    );
    await mouse.up();
    await tester.pump(Duration(milliseconds: wait));
  }

  var settings = 0;
  var backs = 0;
  final s = stringsOf(Lang.en);
  final bars = <String, (Widget Function(), Finder)>{
    'Home': (
      () => DeskBar(s: s, windows: false, onSettings: () => settings++),
      find.byKey(const ValueKey('bar-settings')),
    ),
    'Settings': (
      () => DeskBar(
        s: s,
        windows: false,
        title: s.settings,
        onBack: () => backs++,
      ),
      find.byKey(const ValueKey('bar-back')),
    ),
    'a page': (
      () => TideBar(title: 'Activity', onBack: () => backs++),
      find.byType(BarButton),
    ),
  };

  for (final MapEntry(key: name, value: (bar, button)) in bars.entries) {
    testWidgets('a double-click on the bar of $name makes the window large: '
        'on the empty part and on the name, not on a button', (tester) async {
      settings = backs = 0;
      await pump(tester, bar());
      await click(tester, const Offset(420, 26));
      expect(zooms, 0);
      await click(tester, const Offset(420, 26));
      expect(zooms, 1);
      // A third click is not another double-click.
      await click(tester, const Offset(420, 26), wait: 900);
      expect(zooms, 1);

      final words = tester.getCenter(find.byType(Text).first);
      await click(tester, words);
      await click(tester, words, wait: 900);
      expect(zooms, 2);

      final at = tester.getCenter(button);
      await click(tester, at);
      await click(tester, at, wait: 900);
      expect(zooms, 2);
      expect(settings + backs, 2, reason: 'each click pressed the button');
    });
  }

  testWidgets('two slow clicks, two in different places, a click of another '
      'button and a click that began on a button are none', (tester) async {
    await pump(tester, DeskBar(s: s, windows: false, onSettings: () {}));
    await click(tester, const Offset(420, 26), wait: 800);
    await click(tester, const Offset(420, 26), wait: 800);
    await click(tester, const Offset(300, 26));
    await click(tester, const Offset(450, 26), wait: 800);
    await click(tester, const Offset(420, 26), buttons: kSecondaryButton);
    await click(
      tester,
      const Offset(420, 26),
      buttons: kSecondaryButton,
      wait: 800,
    );
    await click(tester, tester.getCenter(find.byType(BarButton).first));
    await click(tester, const Offset(420, 26), wait: 800);
    expect(zooms, 0);
  });

  testWidgets('where the system does it itself (Windows) the bar does '
      'nothing', (tester) async {
    await pump(
      tester,
      DeskBar(s: s, windows: false, onSettings: () {}),
      mac: false,
    );
    await click(tester, const Offset(420, 26));
    await click(tester, const Offset(420, 26));
    expect(zooms, 0);
    expect(tester.takeException(), isNull);
  });
}
