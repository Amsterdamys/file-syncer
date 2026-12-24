import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/census.dart';
import 'package:screensync/src/connection_check.dart';
import 'package:screensync/src/connection_page.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/transfer_parts.dart';
import 'package:screensync/src/vpn.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'tls_helpers.dart';

void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late VpnState vpn;
  late List<LocalAddress> addresses;
  late StreamController<Sighting> air;
  late String? tag;
  late bool listening;

  final mine = testKey.tag;
  final en = stringsOf(Lang.en);

  setUp(() {
    app = FakeApp()..current = FakeApp().current.copyWith(language: 'en');
    vpn = const VpnState(false, how: 'no tunnel');
    addresses = const [LocalAddress('192.168.1.23', 'wlan0', NetKind.wifi)];
    air = StreamController<Sighting>.broadcast();
    tag = mine;
    listening = true;
  });

  ConnectionCheck check() => ConnectionCheck(
    vpn: () async => vpn,
    hear: () => air.stream,
    ownAddresses: () async => addresses,
    me: () => const Peer(id: 'p-0001', name: 'Pixel 8'),
    tag: () => tag,
    listening: () => listening,
    events: app.events,
    now: () => DateTime(2026, 12, 13, 14, 5),
  );

  Sighting sight(
    String id,
    String name, {
    String? version = '2',
    String? tag,
    bool setUp = true,
  }) => Sighting(
    id: id,
    name: name,
    version: version,
    tag: tag,
    setUp: setUp,
    host: '192.168.1.20',
  );

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    bool phone = true,
    bool wordFont = false,
    String system = 'android',
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final theme = appTheme(Brightness.light, desktop: !phone);
    // One check for the page, as the app makes one when it opens it.
    final one = check();
    await tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          theme: wordFont ? fit.inWordFont(theme) : theme,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showPage<void>(
                    context,
                    builder: (_) =>
                        ConnectionPage(app: app, check: one, system: system),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  /// Leaves the page, which ends its check and its timers.
  Future<void> leave(WidgetTester tester) async {
    final back = find.byTooltip('Back');
    await tester.ensureVisible(back);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.byType(ConnectionPage), findsNothing);
  }

  final again = find.byKey(const ValueKey('check-again'));
  final goOn = find.byKey(const ValueKey('check-continue'));
  final match = find.byKey(const ValueKey('check-match'));
  final differ = find.byKey(const ValueKey('check-differ'));
  final copy = find.byKey(const ValueKey('check-copy'));
  final ready = find.byKey(const ValueKey('check-ready'));
  final details = find.byKey(const ValueKey('check-details'));
  final yesCopy = find.byKey(const ValueKey('report-copy'));
  final noCopy = find.byKey(const ValueKey('report-cancel'));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pump();
  }

  testWidgets('a VPN the system is sure of stops the page there: a red '
      'line, Check again, and no way round it', (tester) async {
    vpn = const VpnState(true, certain: true, how: 'interface tun0');
    await pump(tester);
    expect(find.text(en.checkVpnOn), findsOneWidget);
    expect(
      tester.widget<Text>(find.text(en.checkVpnOn)).style!.color,
      Palette.mobileLight.danger,
    );
    expect(goOn, findsNothing);
    // The summary says so, and stands open by itself.
    expect(find.text(en.checkNotReady), findsOneWidget);
    expect(find.text(en.checkHasAddress), findsNothing);
    expect(find.text(en.checkPictures), findsNothing);
    expect(find.text(en.checkOnNetwork), findsNothing);
    vpn = const VpnState(false, certain: true);
    await tap(tester, again);
    await tester.pump();
    expect(find.text(en.checkPictures), findsOneWidget);
    if (details.evaluate().isEmpty) await tap(tester, ready);
    expect(find.text(en.checkVpnOff), findsOneWidget);
    expect(find.text(en.checkHasAddress), findsOneWidget);
    await leave(tester);
  });

  testWidgets('a VPN that is only a guess can be passed: "The VPN is off: '
      'continue"', (tester) async {
    vpn = const VpnState(true, how: 'interface utun4');
    await pump(tester, system: 'ios');
    expect(find.text(en.checkVpnSeemsOn), findsOneWidget);
    expect(find.text(en.checkPictures), findsNothing);
    await tap(tester, goOn);
    await tester.pump();
    expect(goOn, findsNothing);
    expect(find.text(en.checkPictures), findsOneWidget);
    await leave(tester);
  });

  testWidgets('this device is one line, "This device is ready", while all '
      'is right; a tap opens it: a tick for each thing, and a second tap '
      'closes it', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    air.add(sight('mac-0002', 'MacBook Pro', tag: mine));
    // The hearing comes after the frame; the next one draws it.
    await tester.pump();
    await tester.pump();
    expect(find.text(en.checkReady), findsOneWidget);
    expect(details, findsNothing);
    expect(find.text(en.checkVpnOff), findsNothing);
    expect(
      tester.getSemantics(ready),
      isSemantics(label: en.checkReady, isButton: true, isExpanded: false),
    );
    await tap(tester, ready);
    expect(
      tester.getSemantics(ready),
      isSemantics(label: en.checkReady, isButton: true, isExpanded: true),
    );
    expect(find.text(en.checkVpnOff), findsOneWidget);
    expect(find.text(en.checkHasAddress), findsOneWidget);
    expect(find.text(en.checkSetUp), findsOneWidget);
    expect(find.text(en.checkHears), findsOneWidget);
    await tap(tester, ready);
    expect(details, findsNothing);
    handle.dispose();
    await leave(tester);
  });

  testWidgets('this device: where something is wrong the summary says so '
      'and stands open by itself, each thing with a line of advice; it can '
      'be closed', (tester) async {
    addresses = const [];
    tag = null;
    await pump(tester);
    expect(find.text(en.checkNotReady), findsOneWidget);
    expect(find.text(en.checkReady), findsNothing);
    expect(find.text(en.checkNoAddress), findsOneWidget);
    expect(find.text(en.checkNoAddressHelp), findsOneWidget);
    expect(find.text(en.checkNotSetUp), findsOneWidget);
    expect(find.text(en.checkNotSetUpHelp), findsOneWidget);
    // Whether anybody is heard is not said before the listening is over.
    expect(find.text(en.checkHearsNone), findsNothing);
    await tester.pump(kCheckSettles);
    expect(find.text(en.checkHearsNone), findsOneWidget);
    expect(find.text(en.checkHearsNoneHelp), findsOneWidget);
    expect(find.text(en.checkNobody), findsOneWidget);
    await tap(tester, ready);
    expect(details, findsNothing);
    expect(find.text(en.checkNoAddress), findsNothing);
    await leave(tester);
  });

  testWidgets('set up but not listening is said as that', (tester) async {
    listening = false;
    await pump(tester);
    expect(find.text(en.checkNotListening), findsOneWidget);
    expect(find.text(en.checkNotListeningHelp), findsOneWidget);
    await leave(tester);
  });

  for (final (system, more) in [
    ('ios', en.checkHearsNoneApple),
    ('macos', en.checkHearsNoneApple),
    ('windows', en.checkHearsNoneWindows),
  ]) {
    testWidgets('on $system, hearing nobody brings that system\'s own '
        'advice too', (tester) async {
      await pump(tester, system: system);
      await tester.pump(kCheckSettles);
      expect(find.text('${en.checkHearsNoneHelp} $more'), findsOneWidget);
      await leave(tester);
    });
  }

  testWidgets('three pictures, each with its name; "still listening" and '
      'no answer to give until the list has stood still', (tester) async {
    await pump(tester);
    air.add(sight('mac-0002', 'MacBook Pro', tag: mine));
    // The hearing comes after the frame; the next one draws it.
    await tester.pump();
    await tester.pump();
    final fruits = fruitsOf(['p-0001', 'mac-0002']);
    final row = find.byKey(const ValueKey('check-fruits'));
    for (final fruit in fruits.toSet()) {
      final times = fruits.where((f) => f == fruit).length;
      expect(
        find.descendant(of: row, matching: find.text(fruit.picture)),
        findsNWidgets(times),
      );
      expect(
        find.descendant(of: row, matching: find.text(fruitName(en, fruit))),
        findsNWidgets(times),
      );
    }
    expect(find.text(en.checkPictures), findsOneWidget);
    expect(en.checkPictures, 'Do the pictures match?');
    expect(find.text(en.checkPicturesHelp), findsOneWidget);
    expect(find.text(en.checkStillListening), findsWidgets);
    expect(tester.widget<TxButton>(match).onPressed, isNull);
    expect(tester.widget<TxButton>(differ).onPressed, isNull);
    await tester.pump(kCheckSettles);
    expect(find.text(en.checkStillListening), findsNothing);
    expect(tester.widget<TxButton>(match).onPressed, isNotNull);
    await leave(tester);
  });

  testWidgets('They match: a tick, and where to look when a device is '
      'still missing', (tester) async {
    await pump(tester);
    await tester.pump(kCheckSettles);
    await tap(tester, match);
    expect(find.text(en.checkMatched), findsOneWidget);
    expect(find.text(en.checkMatchedMore), findsOneWidget);
    expect(find.text(en.checkDiffered), findsNothing);
    await leave(tester);
  });

  testWidgets('They differ: the four likely causes, in their order', (
    tester,
  ) async {
    await pump(tester);
    await tester.pump(kCheckSettles);
    await tap(tester, differ);
    expect(find.text(en.checkMatched), findsNothing);
    final causes = [
      en.checkDiffered,
      '1. ${en.checkCauseNetworks}',
      '2. ${en.checkCauseIsolation}',
      '3. ${en.checkCauseFirewall}',
      '4. ${en.checkCauseAsleep}',
    ];
    final tops = [
      for (final cause in causes) tester.getTopLeft(find.text(cause)).dy,
    ];
    expect(tops, [...tops]..sort());
    await leave(tester);
  });

  testWidgets('everyone heard is listed by name with what it is, also '
      'after the pictures matched', (tester) async {
    await pump(tester);
    air
      ..add(sight('mac-0002', 'MacBook Pro', tag: mine))
      ..add(sight('ipad-0003', 'iPad', tag: 'ffffffffffffffff'))
      ..add(sight('n-0007', 'Windows laptop', setUp: false))
      ..add(sight('old-0009', 'Old phone', version: null));
    await tester.pump();
    await tester.pump(kCheckSettles);
    await tap(tester, match);
    String kindOfRow(String id) {
      final row = find.byKey(ValueKey('heard-$id'));
      return tester
          .widgetList<Text>(
            find.descendant(of: row, matching: find.byType(Text)),
          )
          .map((t) => t.data)
          .join(' / ');
    }

    expect(kindOfRow('mac-0002'), 'MacBook Pro / ${en.checkYours}');
    expect(kindOfRow('ipad-0003'), 'iPad / ${en.checkNotAdded}');
    expect(kindOfRow('n-0007'), 'Windows laptop / ${en.checkKindNotSetUp}');
    expect(kindOfRow('old-0009'), 'Old phone / ${en.checkVersion1}');
    expect(
      [en.checkYours, en.checkNotAdded, en.checkKindNotSetUp],
      ['Yours', 'Not added', 'Not set up'],
    );
    await leave(tester);
  });

  testWidgets('a device that is heard but not added: the list says what '
      'that means and offers Add another device, which opens its page', (
    tester,
  ) async {
    await pump(tester);
    air.add(sight('mac-0002', 'MacBook Pro', tag: mine));
    await tester.pump();
    await tester.pump(kCheckSettles);
    final add = find.byKey(const ValueKey('check-add'));
    expect(add, findsNothing, reason: 'every device heard is the user\'s');
    expect(find.text(en.checkNotAddedHelp), findsNothing);
    air.add(sight('ipad-0003', 'iPad', tag: 'ffffffffffffffff'));
    await tester.pump();
    await tester.pump(kCheckSettles);
    expect(
      en.checkNotAddedHelp,
      'Not added: File Syncer is on that device, but it is not connected '
      'to yours. If it is yours, add it here.',
    );
    expect(
      ru.checkNotAddedHelp,
      'Не добавлено: File Syncer на этом устройстве есть, но оно не '
      'соединено с вашими. Если оно ваше, добавьте его здесь.',
    );
    expect(
      sr.checkNotAddedHelp,
      'Nije dodat: File Syncer je na tom uređaju, ali on nije povezan sa '
      'vašima. Ako je vaš, dodajte ga ovde.',
    );
    for (final s in [en, ru, sr]) {
      expect(s.checkNotAddedHelp, startsWith(s.checkNotAdded));
    }
    expect(find.text(en.checkNotAddedHelp), findsOneWidget);
    expect(
      find.descendant(of: add, matching: find.text(en.addDevice)),
      findsOneWidget,
    );
    expect(
      tester.getRect(add).top,
      greaterThan(
        tester.getRect(find.byKey(const ValueKey('heard-ipad-0003'))).bottom,
      ),
    );
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text(en.addingText), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await leave(tester);
  });

  testWidgets('Copy report asks first, on a page that says what the report '
      'holds; Cancel, or the way back, leaves the clipboard alone', (
    tester,
  ) async {
    app.current = app.current.copyWith(language: 'ru');
    final ru = stringsOf(Lang.ru);
    await pump(tester);
    await tester.pump(kCheckSettles);
    expect(find.text(ru.reportNote), findsNothing);
    await tap(tester, copy);
    await tester.pumpAndSettle();
    expect(find.text(ru.reportTitle), findsOneWidget);
    expect(find.text(ru.reportNote), findsOneWidget);
    expect(app.fakeShell.copied, isEmpty);
    await tap(tester, noCopy);
    await tester.pumpAndSettle();
    expect(find.text(ru.reportTitle), findsNothing);
    expect(app.fakeShell.copied, isEmpty);
    expect(find.text(ru.reportCopied), findsNothing);
    // The way back is not a yes either.
    await tap(tester, copy);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back').last);
    await tester.pumpAndSettle();
    expect(find.text(ru.reportTitle), findsNothing);
    expect(app.fakeShell.copied, isEmpty);
    expect(find.byType(ConnectionPage), findsOneWidget);
    app.current = app.current.copyWith(language: 'en');
    app.set();
    await tester.pump();
    await leave(tester);
  });

  testWidgets('Copy report on that page copies it, and the page of the '
      'check says that it did; the report is in English and without the '
      'key', (tester) async {
    app.current = app.current.copyWith(language: 'ru');
    final ru = stringsOf(Lang.ru);
    await pump(tester);
    air.add(sight('mac-0002', 'MacBook Pro', tag: mine));
    // The hearing comes after the frame; the next one draws it.
    await tester.pump();
    await tester.pump();
    await tester.pump(kCheckSettles);
    expect(find.text(ru.reportCopied), findsNothing);
    await tap(tester, copy);
    await tester.pumpAndSettle();
    await tap(tester, yesCopy);
    await tester.pumpAndSettle();
    expect(find.text(ru.reportTitle), findsNothing);
    expect(find.text(ru.reportCopied), findsOneWidget);
    final text = app.fakeShell.copied.single;
    expect(text, startsWith('File Syncer '));
    expect(text, contains('· android · phone or tablet · language ru\n'));
    expect(text, contains('\nSUMMARY\nVPN: off (no tunnel)\n'));
    expect(text, contains('- MacBook Pro · id mac-0002 · yours ·'));
    expect(text, isNot(contains(testKey.encode())));
    expect(text, isNot(contains(testKey.bearer)));
    expect(text, isNot(contains(mine)));
    app.current = app.current.copyWith(language: 'en');
    app.set();
    await tester.pump();
    await leave(tester);
  });

  testWidgets('the page changes no setting', (tester) async {
    final before = app.current;
    await pump(tester);
    await tester.pump(kCheckSettles);
    await tap(tester, differ);
    await tap(tester, copy);
    await tester.pumpAndSettle();
    await tap(tester, yesCopy);
    await tester.pumpAndSettle();
    await tap(tester, again);
    await tester.pump();
    expect(app.current, same(before));
    expect(app.calls, isEmpty);
    await leave(tester);
  });

  // Review focus: Russian and Serbian run long. Nothing cut and every
  // button within reach on the smallest phone at twice the text size.
  for (final lang in Lang.values) {
    testWidgets('at 320 × 568 in ${lang.code} at text ×2 no word is cut and '
        'every button takes its tap', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      app.current = app.current.copyWith(language: lang.code);
      const size = Size(320, 568);
      vpn = const VpnState(true, how: 'interface utun4');
      addresses = const [];
      tag = null;
      await pump(tester, size: size, wordFont: true, system: 'ios');
      expect(tester.takeException(), isNull);
      fit.wordsWhole(tester, '${lang.code} ×2, the VPN');
      await fit.reachable(tester, goOn, size, 'continue');
      await fit.reachable(tester, again, size, 'check again');
      await tap(tester, goOn);
      await tester.pump();
      for (final name in fit.sampleNames.take(9)) {
        air.add(sight('id-$name', name, setUp: false));
      }
      await tester.pump();
      await tester.pump(kCheckSettles);
      expect(tester.takeException(), isNull);
      fit.wordsWhole(
        tester,
        '${lang.code} ×2, all wrong',
        names: fit.sampleNames,
      );
      await tap(tester, differ);
      expect(tester.takeException(), isNull);
      fit.wordsWhole(tester, '${lang.code} ×2, differ', names: fit.sampleNames);
      await tap(tester, match);
      await tap(tester, copy);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      fit.wordsWhole(tester, '${lang.code} ×2, the question');
      await fit.reachable(tester, noCopy, size, 'cancel');
      await fit.reachable(tester, yesCopy, size, 'copy report');
      await tap(tester, yesCopy);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      fit.wordsWhole(tester, '${lang.code} ×2, match', names: fit.sampleNames);
      for (final (finder, what) in [
        (match, 'match'),
        (differ, 'differ'),
        (copy, 'copy'),
        (again, 'again'),
        (ready, 'this device'),
      ]) {
        await fit.reachable(tester, finder, size, what);
      }
      await leave(tester);
    });
  }

  testWidgets('on a computer the page holds as well', (tester) async {
    await pump(
      tester,
      size: const Size(900, 640),
      phone: false,
      system: 'macos',
    );
    await tester.pump(kCheckSettles);
    expect(tester.takeException(), isNull);
    expect(find.text(en.checkConnection), findsOneWidget);
    await fit.reachable(tester, copy, const Size(900, 640), 'copy');
    await leave(tester);
  });
}
