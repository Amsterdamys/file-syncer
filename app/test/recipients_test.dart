import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/art.dart';
import 'package:screensync/src/connection_page.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/recipients.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/symbols.dart';

import 'fakes.dart';
import 'fit.dart' as fit;

DeviceChoice row(
  String id,
  String name, {
  bool found = true,
  bool chosen = false,
  bool outdated = false,
  bool searched = true,
}) => DeviceChoice(
  SavedDevice(id: id, name: name),
  found: found,
  chosen: chosen,
  outdated: outdated,
  searched: searched,
);

void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakeSend send;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
  });

  /// [child] on a screen of [size], as a phone's or a computer's.
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    bool desktop = false,
    Size? size,
    double textScale = 1,
    bool scrolls = true,
    Brightness brightness = Brightness.light,
  }) {
    tester.view.physicalSize =
        size ?? (desktop ? const Size(900, 700) : const Size(390, 844));
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      Device(
        phone: !desktop,
        child: MaterialApp(
          theme: appTheme(brightness, desktop: desktop),
          builder: (context, page) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: page!,
          ),
          home: Scaffold(
            body: scrolls ? SingleChildScrollView(child: child) : child,
          ),
        ),
      ),
    );
  }

  Widget list({bool desktop = false, Strings strings = en}) =>
      RecipientList(send: send, s: strings, desktop: desktop);

  AppButton button(WidgetTester tester, String label) =>
      tester.widget<AppButton>(find.widgetWithText(AppButton, label));

  for (final desktop in [false, true]) {
    testWidgets('the Send to heading is marked as a heading for screen '
        'readers (${desktop ? 'computer' : 'phone'})', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, list(desktop: desktop), desktop: desktop);
      expect(
        tester.getSemantics(find.text('Send to')),
        matchesSemantics(label: 'Send to', isHeader: true),
      );
      handle.dispose();
    });
  }

  group('a row', () {
    testWidgets('is one checkbox control with its name and note', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final inner = find
          .descendant(
            of: find.byType(RecipientRow),
            matching: find.byType(Semantics),
          )
          .first;
      await pump(
        tester,
        RecipientRow(
          choice: row('p1', 'Pixel 8', found: false, chosen: true),
          s: en,
          onTap: () {},
        ),
      );
      expect(
        tester.getSemantics(inner),
        matchesSemantics(
          label: 'Pixel 8, Not found in last search',
          isButton: true,
          hasCheckedState: true,
          isChecked: true,
          hasTapAction: true,
          isFocusable: true,
          hasFocusAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('says which of two of one name it is, in its label', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final inner = find
          .descendant(
            of: find.byType(RecipientRow),
            matching: find.byType(Semantics),
          )
          .first;
      await pump(
        tester,
        RecipientRow(
          choice: row('xxA1b2', 'Pixel 8'),
          s: en,
          onTap: () {},
          sameName: true,
        ),
      );
      expect(tester.getSemantics(inner).label, 'Pixel 8, ID ending A1B2');
      handle.dispose();
    });

    for (final desktop in [false, true]) {
      testWidgets('Space and Enter on a focused row toggle it '
          '(${desktop ? 'computer' : 'phone'})', (tester) async {
        var taps = 0;
        await pump(
          tester,
          RecipientRow(
            choice: row('p1', 'Pixel 8'),
            s: en,
            onTap: () => taps++,
            desktop: desktop,
          ),
          desktop: desktop,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(taps, 1);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(taps, 2);
      });
    }

    BoxDecoration? ringOf(WidgetTester tester) {
      final boxes = tester.widgetList<DecoratedBox>(
        find.descendant(
          of: find.byType(RecipientRow),
          matching: find.byType(DecoratedBox),
        ),
      );
      for (final box in boxes) {
        final decoration = box.decoration;
        if (box.position == DecorationPosition.foreground &&
            decoration is BoxDecoration &&
            decoration.border != null) {
          return decoration;
        }
      }
      return null;
    }

    testWidgets('shows a 2 px accent ring for the keyboard only', (
      tester,
    ) async {
      addTearDown(
        () => FocusManager.instance.highlightStrategy =
            FocusHighlightStrategy.automatic,
      );
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      await pump(
        tester,
        RecipientRow(choice: row('p1', 'Pixel 8'), s: en, onTap: () {}),
      );
      expect(ringOf(tester), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final border = ringOf(tester)!.border! as Border;
      expect(border.top.width, 2);
      expect(border.top.color, Palette.mobileLight.accent);

      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTouch;
      await tester.pump();
      expect(ringOf(tester), isNull);
    });

    testWidgets('has the phone\'s heights: 64, 58 on a narrow screen, 71 on a '
        'tablet', (tester) async {
      Future<double> height(Size size) async {
        await pump(
          tester,
          RecipientRow(choice: row('p1', 'Pixel 8'), s: en, onTap: () {}),
          size: size,
        );
        return tester.getSize(find.byType(RecipientRow)).height;
      }

      expect(await height(const Size(390, 844)), 64);
      expect(await height(const Size(320, 568)), 58);
      expect(await height(const Size(820, 1180)), 71);
    });

    testWidgets('has the computer\'s heights: 57, 62 from 955 of the window, '
        '49 under 680', (tester) async {
      Future<double> height(Size size, {double? column}) async {
        await pump(
          tester,
          column == null
              ? list(desktop: true)
              : SizedBox(width: column, child: list(desktop: true)),
          desktop: true,
          size: size,
        );
        return tester.getSize(find.byType(RecipientRow)).height;
      }

      send.rows = [row('p1', 'Pixel 8')];
      // The design measures the window's whole width.
      expect(await height(const Size(900, 700)), 57);
      expect(await height(const Size(955, 700)), 62);
      expect(await height(const Size(954, 700)), 57);
      expect(await height(const Size(420, 700)), 49);
      expect(await height(const Size(810, 560)), 57);
      expect(await height(const Size(680, 700)), 57);
      expect(await height(const Size(679, 700)), 49);
      // The list stands in a column, not as wide as the content.
      expect(await height(const Size(1100, 700), column: 500), 62);
    });
  });

  group('an outdated device', () {
    for (final desktop in [false, true]) {
      testWidgets('an outdated device\'s row cannot be ticked '
          '(${desktop ? 'computer' : 'phone'}): it says to update File '
          'Syncer there, in place of its state', (tester) async {
        final handle = tester.ensureSemantics();
        send.rows = [row('tab3', 'iPad', outdated: true)];
        await pump(tester, list(desktop: desktop));
        expect(find.text('update File Syncer there'), findsOneWidget);
        final inner = find
            .descendant(
              of: find.byType(RecipientRow),
              matching: find.byType(Semantics),
            )
            .first;
        expect(
          tester.getSemantics(inner),
          matchesSemantics(
            label: 'iPad, update File Syncer there',
            isButton: true,
            hasCheckedState: true,
            hasEnabledState: true,
          ),
        );
        await tester.tap(find.text('iPad'));
        await tester.pump();
        expect(send.calls, isEmpty);
        handle.dispose();
      });
    }

    testWidgets('one ticked from before can be unticked', (tester) async {
      send.rows = [row('tab3', 'iPad', outdated: true, chosen: true)];
      await pump(tester, list());
      expect(find.text('update File Syncer there'), findsOneWidget);
      await tester.tap(find.text('iPad'));
      await tester.pump();
      expect(send.calls, ['toggle tab3']);
    });
  });

  group('the phone list', () {
    testWidgets('tapping a row toggles it once', (tester) async {
      send.rows = [row('p1', 'Pixel 8'), row('mac1', 'MacBook Pro')];
      await pump(tester, list());
      await tester.tap(find.text('Pixel 8'));
      await tester.pump();
      expect(send.calls, ['toggle p1']);
    });

    testWidgets('the count says how many are ticked', (tester) async {
      send.rows = [
        row('p1', 'Pixel 8', chosen: true),
        row('mac1', 'MacBook Pro', chosen: true),
        row('tab3', 'iPad'),
      ];
      await pump(tester, list());
      expect(find.text('Send to'), findsOneWidget);
      expect(find.text('2 selected'), findsOneWidget);
    });

    testWidgets('a row keeps its focus when a search adds another', (
      tester,
    ) async {
      send.rows = [row('p1', 'Pixel 8')];
      await pump(tester, list());
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      String? focused() => FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<RecipientRow>()
          ?.choice
          .device
          .id;
      expect(focused(), 'p1');
      send.rows = [row('p1', 'Pixel 8'), row('mac1', 'MacBook Pro')];
      send.set(devices: const []);
      await tester.pump();
      expect(find.text('MacBook Pro'), findsOneWidget);
      expect(focused(), 'p1');
    });

    testWidgets('Select all: from two rows, off when all are ticked', (
      tester,
    ) async {
      send.rows = [row('p1', 'Pixel 8')];
      await pump(tester, list());
      expect(find.text('Select all'), findsNothing);

      send.rows = [row('p1', 'Pixel 8'), row('mac1', 'MacBook Pro')];
      send.set(devices: const []);
      await tester.pump();
      expect(button(tester, 'Select all').onPressed, isNotNull);
      await tester.tap(find.text('Select all'));
      await tester.pump();
      expect(send.calls, ['selectAll']);

      send.rows = [
        row('p1', 'Pixel 8', chosen: true),
        row('mac1', 'MacBook Pro', chosen: true),
      ];
      send.set(devices: const []);
      await tester.pump();
      expect(button(tester, 'Select all').onPressed, isNull);
    });

    testWidgets('Select all counts only the rows it can tick: not offered '
        'beside a ticked MacBook Pro and an iPad that still has version 1, '
        'on beside an unticked Pixel 8 as well', (tester) async {
      send.rows = [
        row('tab3', 'iPad', outdated: true),
        row('mac1', 'MacBook Pro', chosen: true),
      ];
      await pump(tester, list());
      expect(find.text('Select all'), findsNothing);

      send.rows = [...send.rows, row('p1', 'Pixel 8')];
      send.set(devices: const []);
      await tester.pump();
      expect(button(tester, 'Select all').onPressed, isNotNull);
    });

    for (final desktop in [false, true]) {
      final where = desktop ? 'computer' : 'phone';
      testWidgets('no rows ($where): Check connection is at hand, and opens '
          'its page', (tester) async {
        send = FakeSend(app, connection: quietTools());
        await pump(tester, list(desktop: desktop), desktop: desktop);
        final link = find.widgetWithText(AppButton, en.checkConnection);
        expect(link, findsOneWidget);
        expect(tester.widget<AppButton>(link).kind, AppButtonKind.link);
        await tester.ensureVisible(link);
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(find.byType(ConnectionPage), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(ConnectionPage), findsNothing);
      });

      testWidgets('with devices listed ($where) there is no such link', (
        tester,
      ) async {
        send = FakeSend(app, connection: quietTools())
          ..rows = [row('mac1', 'MacBook Pro')];
        await pump(tester, list(desktop: desktop), desktop: desktop);
        expect(find.text(en.checkConnection), findsNothing);
      });
    }

    for (final lang in Lang.values) {
      testWidgets('the empty card with its link at 320 wide in ${lang.code} '
          'at text ×2: no word is cut, both take their tap', (tester) async {
        send = FakeSend(app, connection: quietTools());
        final s = stringsOf(lang);
        const size = Size(320, 568);
        await pump(tester, list(strings: s), size: size, textScale: 2);
        expect(tester.takeException(), isNull);
        fit.wordsWhole(tester, '${lang.code} ×2');
        await fit.reachable(tester, find.text(s.searchAgain), size, 'search');
        await fit.reachable(
          tester,
          find.text(s.checkConnection),
          size,
          'check',
        );
      });
    }

    testWidgets('no rows: the empty card offers another search', (
      tester,
    ) async {
      await pump(tester, list());
      expect(find.text('No devices found'), findsOneWidget);
      expect(find.text(en.noDevicesHelp), findsOneWidget);
      expect(find.byType(RecipientRow), findsNothing);
      await tester.tap(find.text('Search again'));
      await tester.pump();
      expect(send.calls, ['search']);
    });

    testWidgets('while searching the list says so', (tester) async {
      send.rows = [row('p1', 'Pixel 8', chosen: true)];
      send.set(searching: true);
      await pump(tester, list());
      expect(find.text(en.searching), findsOneWidget);
      expect(find.text('No devices found'), findsNothing);
    });

    testWidgets('a ticked row that was not found says how long it is waited '
        'for, beside another search', (tester) async {
      send.rows = [
        row('p1', 'Pixel 8', found: false, chosen: true),
        row('mac1', 'MacBook Pro'),
      ];
      await pump(tester, list());
      expect(find.text(en.waitsForSelected), findsOneWidget);
      expect(find.text(en.notFoundInLastSearch), findsOneWidget);
      await tester.tap(find.text('Search again'));
      await tester.pump();
      expect(send.calls, ['search']);
    });

    testWidgets('with every device found, Search again still stands under '
        'the list, alone on its line, and searches', (tester) async {
      send.rows = [row('p1', 'Pixel 8', chosen: true), row('m', 'MacBook')];
      await pump(tester, list());
      expect(find.text(en.waitsForSelected), findsNothing);
      expect(button(tester, 'Search again').kind, AppButtonKind.link);
      final card = tester.getRect(
        find.byKey(const ValueKey('recipients-card')),
      );
      final link = tester.getRect(
        find.widgetWithText(AppButton, 'Search again'),
      );
      expect(link.top, greaterThanOrEqualTo(card.bottom));
      expect(link.right, card.right);
      await tester.tap(find.text('Search again'));
      await tester.pump();
      expect(send.calls, ['search']);
    });

    testWidgets('while a search runs, Search again is there and off', (
      tester,
    ) async {
      send.rows = [row('p1', 'Pixel 8', chosen: true)];
      send.set(searching: true);
      await pump(tester, list());
      expect(button(tester, 'Search again').onPressed, isNull);
      send.set(searching: false);
      await tester.pump();
      expect(button(tester, 'Search again').onPressed, isNotNull);
    });

    testWidgets('with no device there is one Search again, the empty '
        'card\'s own; and none while the first search runs', (tester) async {
      await pump(tester, list());
      expect(find.text('Search again'), findsOneWidget);
      expect(button(tester, 'Search again').kind, AppButtonKind.primary);
      send.set(searching: true);
      await tester.pump();
      expect(find.text('Search again'), findsNothing);
    });

    for (final lang in Lang.values) {
      testWidgets('in ${lang.code} at text ×2 on a 320 wide phone, Search '
          'again and the waiting beside it keep their words whole and the '
          'link takes its tap', (tester) async {
        final s = stringsOf(lang);
        const size = Size(320, 568);
        for (final waits in [false, true]) {
          send.rows = [
            row('p1', 'Pixel 8', found: !waits, chosen: true),
            row('m', 'MacBook Pro'),
          ];
          send.set();
          await pump(tester, list(strings: s), size: size, textScale: 2);
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(
            find.text(s.waitsForSelected),
            waits ? findsOneWidget : findsNothing,
          );
          fit.wordsWhole(tester, '${lang.code} ×2, waits: $waits');
          await fit.reachable(
            tester,
            find.widgetWithText(AppButton, s.searchAgain),
            size,
            'Search again',
          );
        }
      });
    }

    testWidgets('before a search with this key has ended, a ticked row '
        'that is not found yet says nothing of it, and "Search again" is '
        'off', (tester) async {
      send.rows = [
        row('p1', 'Pixel 8', found: false, chosen: true, searched: false),
      ];
      send.busySearching = true;
      await pump(tester, list());
      expect(find.text(en.notFoundInLastSearch), findsNothing);
      expect(find.text(en.waitsForSelected), findsNothing);
      expect(button(tester, 'Search again').onPressed, isNull);
    });

    testWidgets('an unticked row that was not found has the search but not '
        'the waiting', (tester) async {
      send.rows = [row('p1', 'Pixel 8', found: false), row('m', 'MacBook')];
      await pump(tester, list());
      expect(find.text(en.waitsForSelected), findsNothing);
      expect(find.text('Search again'), findsOneWidget);
    });

    for (final desktop in [false, true]) {
      testWidgets('a device that was reached before and is not around '
          '(${desktop ? 'computer' : 'phone'}) stands after the ones that '
          'are, says "Not found in last search", and can be ticked', (
        tester,
      ) async {
        send.rows = [
          row('m', 'MacBook Pro'),
          DeviceChoice(
            const SavedDevice(id: 'p1', name: 'Pixel 8'),
            found: false,
            chosen: false,
            lastSeen: DateTime.utc(2026, 12, 14, 10),
          ),
        ];
        expect(send.rows.last.online, isFalse);
        await pump(tester, list(desktop: desktop), desktop: desktop);
        expect(find.text('Not found in last search'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Pixel 8')).dy,
          greaterThan(tester.getTopLeft(find.text('MacBook Pro')).dy),
        );
        await tester.tap(find.text('Pixel 8'));
        await tester.pump();
        expect(send.calls, ['toggle p1']);
      });
    }

    testWidgets('two rows of one name say which is which', (tester) async {
      send.rows = [row('p-A1B2', 'Pixel 8'), row('p-C3D4', 'Pixel 8')];
      await pump(tester, list());
      expect(find.text('ID ending A1B2'), findsOneWidget);
      expect(find.text('ID ending C3D4'), findsOneWidget);
    });

    testWidgets('a row of its own name says nothing of its id', (tester) async {
      send.rows = [row('p-A1B2', 'Pixel 8'), row('m-C3D4', 'MacBook Pro')];
      await pump(tester, list());
      expect(find.textContaining('ID ending'), findsNothing);
    });

    testWidgets('in a bounded height the rows scroll inside the card', (
      tester,
    ) async {
      send.rows = [for (var i = 0; i < 12; i++) row('p$i', 'Device $i')];
      await pump(tester, SizedBox(height: 420, child: list()), scrolls: false);
      expect(tester.takeException(), isNull);
      expect(find.byType(ListView), findsOneWidget);
      expect(find.text('Device 11'), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, -2000));
      await tester.pump();
      expect(find.text('Device 11'), findsOneWidget);
    });

    testWidgets('in a bounded height one device is one row, two are at '
        'least two rows', (tester) async {
      send.rows = [row('p1', 'Pixel 8')];
      await pump(tester, SizedBox(height: 600, child: list()), scrolls: false);
      final card = find.byKey(const ValueKey('recipients-card'));
      expect(tester.getSize(card).height, 64);
      send.rows = [row('p1', 'Pixel 8'), row('p2', 'MacBook Pro')];
      send.set(devices: const []);
      await tester.pump();
      expect(tester.getSize(card).height, greaterThanOrEqualTo(128));
    });

    testWidgets('on a computer a ticked row\'s icon box is tinted, with the '
        'mark in the accent; an unticked one stays soft and muted', (
      tester,
    ) async {
      send.rows = [row('p1', 'Pixel 8', chosen: true), row('p2', 'iPad')];
      await pump(tester, list(desktop: true), desktop: true);
      final p = Palette.desktopLight;
      for (final (id, box, mark) in [
        ('p1', p.tint, p.accent),
        ('p2', p.soft, p.muted),
      ]) {
        final icon = find.descendant(
          of: find.byKey(ValueKey(id)),
          matching: find.byType(BrandMark),
        );
        expect(tester.widget<BrandMark>(icon).color, mark, reason: id);
        final back = tester.widget<Container>(
          find.ancestor(of: icon, matching: find.byType(Container)).first,
        );
        expect((back.decoration! as BoxDecoration).color, box, reason: id);
      }
    });

    testWidgets('a ticked row keeps the soft, muted device icon: only the '
        'box shows the tick', (tester) async {
      send.rows = [row('p1', 'Pixel 8', chosen: true), row('p2', 'iPad')];
      await pump(tester, list());
      final p = Palette.mobileLight;
      for (final id in ['p1', 'p2']) {
        final mark = tester.widget<BrandMark>(
          find.descendant(
            of: find.byKey(ValueKey(id)),
            matching: find.byType(BrandMark),
          ),
        );
        expect(mark.color, p.muted);
        final back = tester.widget<Container>(
          find
              .ancestor(
                of: find.descendant(
                  of: find.byKey(ValueKey(id)),
                  matching: find.byType(BrandMark),
                ),
                matching: find.byType(Container),
              )
              .first,
        );
        expect((back.decoration! as BoxDecoration).color, p.soft);
      }
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('p1')),
          matching: find.byType(SymbolIcon),
        ),
        findsOneWidget,
      );
    });

    for (final (name, strings) in [('Russian', ru), ('Serbian', sr)]) {
      testWidgets('a long $name name in a 320-wide list wraps instead of '
          'overflowing', (tester) async {
        send.rows = [
          row(
            'p1',
            'Очень длинное имя устройства 12345',
            found: false,
            chosen: true,
          ),
          row('p2', 'Veoma dugačko ime uređaja 123456'),
          row('p3', 'Veoma dugačko ime uređaja 123456'),
        ];
        await pump(
          tester,
          list(strings: strings),
          size: const Size(320, 568),
          textScale: 1.3,
        );
        expect(tester.takeException(), isNull);
        await pump(
          tester,
          list(strings: strings, desktop: true),
          desktop: true,
          size: const Size(420, 540),
          textScale: 1.3,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('the computer list', () {
    testWidgets('has the heading, a refresh button and the footer', (
      tester,
    ) async {
      send.rows = [
        row('p1', 'Pixel 8', chosen: true),
        row('mac1', 'MacBook Pro'),
      ];
      await pump(tester, list(desktop: true), desktop: true);
      expect(find.text('Send to'), findsOneWidget);
      expect(find.byTooltip('Search for devices'), findsOneWidget);
      expect(find.text('1 selected'), findsOneWidget);
      await tester.tap(find.text('Select all'));
      await tester.pump();
      await tester.tap(find.byTooltip('Search for devices'));
      await tester.pump();
      expect(send.calls, ['selectAll', 'search']);
    });

    testWidgets('Select all is not offered when all are ticked or with one '
        'row', (tester) async {
      send.rows = [row('p1', 'Pixel 8')];
      await pump(tester, list(desktop: true), desktop: true);
      expect(find.text('Select all'), findsNothing);
      send.rows = [
        row('p1', 'Pixel 8', chosen: true),
        row('m', 'MacBook Pro', chosen: true),
      ];
      send.set(devices: const []);
      await tester.pump();
      expect(find.text('Select all'), findsNothing);
    });

    testWidgets('Select all counts only the rows it can tick: not offered '
        'beside a ticked MacBook Pro and an iPad that still has version 1, '
        'nor counted in the room kept for the list in a small window', (
      tester,
    ) async {
      /// How much more room a small window keeps for the list of [rows]
      /// than the list is drawn at. At text ×2, where Select all, if it
      /// were counted, would leave the footer's words two lines.
      Future<double> keptOver(List<DeviceChoice> rows) async {
        send.rows = rows;
        await pump(
          tester,
          list(desktop: true),
          desktop: true,
          size: const Size(420, 540),
          textScale: 2,
        );
        final drawn = tester.getSize(find.byType(RecipientList));
        return desktopListMinimum(
              tester.element(find.byType(RecipientList)),
              en,
              send.recipients,
              drawn.width,
            ) -
            drawn.height;
      }

      final outdated = await keptOver([
        row('tab3', 'iPad', outdated: true),
        row('mac1', 'MacBook Pro', chosen: true),
      ]);
      expect(find.text('Select all'), findsNothing);
      // Two ticked rows have no Select all either.
      final ticked = await keptOver([
        row('p1', 'Pixel 8', chosen: true),
        row('mac1', 'MacBook Pro', chosen: true),
      ]);
      expect(outdated, closeTo(ticked, 0.5));

      send.rows = [
        row('tab3', 'iPad', outdated: true),
        row('mac1', 'MacBook Pro', chosen: true),
        row('p1', 'Pixel 8'),
      ];
      send.set(devices: const []);
      await tester.pump();
      expect(find.text('Select all'), findsOneWidget);
    });

    // The room a small window keeps for the list is what the list is drawn
    // at, and the line under its last row, which a list of two does not
    // draw. Select all stands in the footer as a low link: as high as its
    // words, and 3 over them.
    for (final scale in [1.0, 2.0]) {
      testWidgets('the room a small window keeps for a list of two is what it '
          'is drawn at, and the line under the last row, with Select all and '
          'without it, at text ×$scale', (tester) async {
        for (final offered in [true, false]) {
          send.rows = [
            row('p1', 'Pixel 8', chosen: !offered),
            row('mac1', 'MacBook Pro', chosen: true),
          ];
          await pump(
            tester,
            list(desktop: true),
            desktop: true,
            size: const Size(420, 540),
            textScale: scale,
          );
          expect(
            find.text('Select all'),
            offered ? findsOneWidget : findsNothing,
          );
          final drawn = tester.getSize(find.byType(RecipientList));
          final kept = desktopListMinimum(
            tester.element(find.byType(RecipientList)),
            en,
            send.recipients,
            drawn.width,
          );
          expect(
            kept,
            closeTo(drawn.height + 1, 0.5),
            reason: offered ? 'with Select all' : 'without Select all',
          );
        }
      });
    }

    testWidgets('while searching the footer says so and the refresh button '
        'is off and turns', (tester) async {
      send.rows = [row('p1', 'Pixel 8', chosen: true)];
      send.set(searching: true);
      await pump(tester, list(desktop: true), desktop: true);
      expect(find.text(en.searching), findsOneWidget);
      expect(find.text('1 selected'), findsNothing);
      final action = tester.widget<IconAction>(find.byType(IconAction));
      expect(action.onPressed, isNull);
      expect(action.symbol, Symbol.refresh);
      expect(action.turning, isTrue);
    });

    testWidgets('no rows: the box says so', (tester) async {
      await pump(tester, list(desktop: true), desktop: true);
      expect(find.text('No devices found'), findsOneWidget);
      expect(find.text(en.noDevicesHelp), findsOneWidget);
    });

    testWidgets('many rows scroll inside a box at most 320 high', (
      tester,
    ) async {
      send.rows = [for (var i = 0; i < 12; i++) row('p$i', 'Device $i')];
      await pump(tester, list(desktop: true), desktop: true);
      expect(
        tester.getSize(find.byKey(const ValueKey('recipients-rows'))).height,
        320,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('the send actions', () {
    testWidgets('are two cards that call back, on a phone', (tester) async {
      var file = 0, text = 0;
      await pump(
        tester,
        SendActions(s: en, onFile: () => file++, onText: () => text++),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('action-file'))).height,
        108,
      );
      await tester.tap(find.text('Send file'));
      await tester.tap(find.text('Send text'));
      expect((file, text), (1, 1));
    });

    testWidgets('are 84 high on a narrow phone', (tester) async {
      await pump(
        tester,
        SendActions(s: en, onFile: () {}, onText: () {}),
        size: const Size(320, 568),
      );
      // The test font is wider than the real one and wraps the label, so
      // the rule is read off the card's own constraint.
      final inside = tester.widget<Container>(
        find
            .descendant(
              of: find.byKey(const ValueKey('action-file')),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(inside.constraints!.minHeight, 84);
    });

    testWidgets('are off without a callback', (tester) async {
      final handle = tester.ensureSemantics();
      var text = 0;
      await pump(tester, SendActions(s: en, onText: () => text++));
      final off = find
          .descendant(
            of: find.byKey(const ValueKey('action-file')),
            matching: find.byType(Semantics),
          )
          .first;
      expect(
        tester.getSemantics(off),
        matchesSemantics(
          label: 'Send file',
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
        ),
      );
      await tester.tap(find.text('Send file'));
      await tester.pump();
      await tester.tap(find.text('Send text'));
      expect(text, 1);
      handle.dispose();
    });

    testWidgets('on a computer are 82 high, 92 from 955 of the window, 66 '
        'under 680', (tester) async {
      Future<double> height(Size size, {double? column}) async {
        final actions = SendActions(
          s: en,
          onFile: () {},
          onText: () {},
          desktop: true,
        );
        await pump(
          tester,
          column == null ? actions : SizedBox(width: column, child: actions),
          desktop: true,
          size: size,
        );
        return tester.getSize(find.byKey(const ValueKey('action-file'))).height;
      }

      expect(await height(const Size(900, 700)), 82);
      expect(await height(const Size(955, 700)), 92);
      expect(await height(const Size(954, 700)), 82);
      expect(await height(const Size(680, 700)), 82);
      expect(await height(const Size(679, 700)), 66);
      expect(await height(const Size(420, 700)), 66);
      expect(await height(const Size(810, 560)), 82);
      expect(await height(const Size(1100, 700), column: 500), 92);
    });

    for (final desktop in [false, true]) {
      for (final brightness in Brightness.values) {
        testWidgets(
          'are the design\'s cards ${desktop ? 'on a computer' : 'on a '
                    'phone'}, ${brightness.name}: each in its own colour, its '
          'picture above its centred words, rounded 24, no arrow',
          (tester) async {
            await pump(
              tester,
              SendActions(
                s: en,
                onFile: () {},
                onText: () {},
                desktop: desktop,
              ),
              desktop: desktop,
              size: desktop ? const Size(810, 700) : const Size(390, 844),
              brightness: brightness,
            );
            final p = brightness == Brightness.dark
                ? Palette.dark
                : Palette.light;
            for (final (key, fill, ink, kind, label) in [
              (
                'action-file',
                p.fileCard,
                p.fileInk,
                SendArtKind.filesAndFolders,
                'Send file',
              ),
              (
                'action-text',
                p.textCard,
                p.textInk,
                SendArtKind.text,
                'Send text',
              ),
            ]) {
              final card = find.byKey(ValueKey(key));
              final material = tester.widget<Material>(
                find
                    .descendant(of: card, matching: find.byType(Material))
                    .first,
              );
              expect(material.color, fill, reason: key);
              final shape = material.shape! as RoundedRectangleBorder;
              expect(
                shape.borderRadius,
                BorderRadius.circular(24),
                reason: key,
              );
              expect(
                shape.side.color,
                ink.withValues(alpha: 0.09),
                reason: key,
              );
              final art = tester.widget<SendArt>(
                find.descendant(of: card, matching: find.byType(SendArt)),
              );
              expect(art.kind, kind);
              expect(art.color, ink);
              final words = find.descendant(
                of: card,
                matching: find.text(label),
              );
              expect(tester.widget<Text>(words).style!.color, ink);
              expect(tester.widget<Text>(words).textAlign, TextAlign.center);
              // The picture is above the words, and both in the middle.
              final picture = tester.getRect(
                find.descendant(of: card, matching: find.byType(SendArt)),
              );
              final box = tester.getRect(card);
              expect(picture.bottom, lessThan(tester.getRect(words).top));
              expect(picture.center.dx, closeTo(box.center.dx, 0.5));
              expect(
                tester.getRect(words).center.dx,
                closeTo(box.center.dx, 0.5),
              );
              expect(
                find.descendant(of: card, matching: find.byType(SymbolIcon)),
                findsNothing,
                reason: 'no arrow, no sign: $key',
              );
            }
          },
        );
      }
    }

    testWidgets('in a computer\'s narrow window they are rounded 19', (
      tester,
    ) async {
      await pump(
        tester,
        SendActions(s: en, onFile: () {}, onText: () {}, desktop: true),
        desktop: true,
        size: const Size(420, 700),
      );
      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byKey(const ValueKey('action-file')),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(
        (material.shape! as RoundedRectangleBorder).borderRadius,
        BorderRadius.circular(19),
      );
    });

    testWidgets('a card that is off is paler and has less colour; one that '
        'is on is drawn as it is', (tester) async {
      await pump(tester, SendActions(s: en, onText: () {}));
      Finder within(String key, Type type) => find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(type),
      );
      expect(
        tester.widget<Opacity>(within('action-file', Opacity)).opacity,
        0.58,
      );
      expect(within('action-file', ColorFiltered), findsOneWidget);
      expect(within('action-text', Opacity), findsNothing);
      expect(within('action-text', ColorFiltered), findsNothing);
    });

    testWidgets('long Russian words in two cards on 320 do not overflow', (
      tester,
    ) async {
      await pump(
        tester,
        SendActions(s: ru, onFile: () {}, onText: () {}),
        size: const Size(320, 568),
        textScale: 1.3,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
