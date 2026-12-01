import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/text.dart';

Widget on({required bool phone, required Widget child, double? width}) =>
    Device(
      phone: phone,
      child: MaterialApp(
        theme: appTheme(Brightness.light),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: SingleChildScrollView(child: child),
            ),
          ),
        ),
      ),
    );

void size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The symbols drawn inside the widgets [finder] finds.
List<Symbol> symbolsIn(WidgetTester tester, Finder finder) => [
  for (final icon in tester.widgetList<SymbolIcon>(
    find.descendant(of: finder, matching: find.byType(SymbolIcon)),
  ))
    icon.symbol,
];

void main() {
  group('TargetPanel', () {
    testWidgets('names where things go, and opens on a tap', (tester) async {
      size(tester, const Size(390, 844));
      var taps = 0;
      await tester.pumpWidget(
        on(
          phone: true,
          child: TargetPanel(
            label: 'Send to',
            name: 'MacBook Pro',
            chosen: true,
            onTap: () => taps++,
          ),
        ),
      );
      expect(find.text('SEND TO'), findsOneWidget);
      expect(find.text('MacBook Pro'), findsOneWidget);
      expect(tester.getSize(find.byType(TargetPanel)).height, 160);
      expect(
        symbolsIn(tester, find.byType(TargetPanel)),
        containsAll([Symbol.laptop, Symbol.chevronDown]),
      );
      await tester.tap(find.byType(TargetPanel));
      expect(taps, 1);
    });

    testWidgets('with nothing chosen it shows a search sign', (tester) async {
      size(tester, const Size(390, 844));
      await tester.pumpWidget(
        on(
          phone: true,
          child: TargetPanel(
            label: 'Send to',
            name: 'Choose a device',
            chosen: false,
            onTap: () {},
          ),
        ),
      );
      expect(
        symbolsIn(tester, find.byType(TargetPanel)),
        contains(Symbol.search),
      );
    });

    testWidgets('is one button to a screen reader, picture left out', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        on(
          phone: true,
          child: TargetPanel(
            label: 'Send to',
            name: 'Pixel 8',
            chosen: true,
            onTap: () {},
          ),
        ),
      );
      expect(
        tester.getSemantics(find.byType(TargetPanel)),
        matchesSemantics(
          label: 'Send to, Pixel 8',
          isButton: true,
          isEnabled: true,
          hasEnabledState: true,
          hasTapAction: true,
          isFocusable: true,
          hasFocusAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('while it cannot be changed a tap does nothing', (
      tester,
    ) async {
      await tester.pumpWidget(
        on(
          phone: true,
          child: const TargetPanel(
            label: 'Send to',
            name: 'Pixel 8',
            chosen: true,
            onTap: null,
          ),
        ),
      );
      await tester.tap(find.byType(TargetPanel));
      expect(tester.takeException(), isNull);
    });

    for (final phone in [true, false]) {
      testWidgets('a long name goes over several lines (phone: $phone)', (
        tester,
      ) async {
        size(tester, phone ? const Size(320, 680) : const Size(460, 720));
        await tester.pumpWidget(
          on(
            phone: phone,
            child: TargetPanel(
              label: 'Куда отправить',
              name: 'WWWWWWWWWWWWWWWWWWWWWWWWWWWWWW',
              chosen: true,
              onTap: () {},
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(TargetPanel)).height,
          greaterThan(phone ? 160 : 109),
        );
      });
    }

    testWidgets('on a computer it is lower', (tester) async {
      size(tester, const Size(460, 760));
      await tester.pumpWidget(
        on(
          phone: false,
          child: TargetPanel(
            label: 'Send to',
            name: 'Pixel 8',
            chosen: true,
            onTap: () {},
          ),
        ),
      );
      expect(tester.getSize(find.byType(TargetPanel)).height, 109);
    });
  });

  group('ActionTile', () {
    testWidgets('a phone shows a row to tap, with its sign', (tester) async {
      size(tester, const Size(390, 844));
      var taps = 0;
      await tester.pumpWidget(
        on(
          phone: true,
          child: ActionTile(
            symbol: Symbol.file,
            label: 'Send file',
            onTap: () => taps++,
          ),
        ),
      );
      expect(tester.getSize(find.byType(ActionTile)).height, 84);
      expect(
        symbolsIn(tester, find.byType(ActionTile)),
        [Symbol.file, Symbol.arrowRight],
      );
      await tester.tap(find.text('Send file'));
      expect(taps, 1);
    });

    testWidgets('a computer shows a lower button without the arrow', (
      tester,
    ) async {
      await tester.pumpWidget(
        on(
          phone: false,
          width: 200,
          child: ActionTile(
            symbol: Symbol.text,
            label: 'Send text',
            onTap: () {},
          ),
        ),
      );
      expect(tester.getSize(find.byType(ActionTile)).height, 45);
      expect(symbolsIn(tester, find.byType(ActionTile)), [Symbol.text]);
    });

    testWidgets('without an action it is off and pale', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        on(
          phone: true,
          child: const ActionTile(
            symbol: Symbol.file,
            label: 'Send file',
            onTap: null,
          ),
        ),
      );
      await tester.tap(find.text('Send file'));
      expect(tester.takeException(), isNull);
      expect(
        tester
            .widget<Opacity>(
              find.descendant(
                of: find.byType(ActionTile),
                matching: find.byType(Opacity),
              ),
            )
            .opacity,
        lessThan(1),
      );
      expect(
        tester.getSemantics(find.byType(ActionTile)),
        matchesSemantics(
          label: 'Send file',
          isButton: true,
          hasEnabledState: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('a long label breaks into lines', (tester) async {
      size(tester, const Size(320, 680));
      await tester.pumpWidget(
        on(
          phone: true,
          width: 200,
          child: ActionTile(
            symbol: Symbol.text,
            label: 'Отправить очень длинный текст',
            onTap: () {},
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(ActionTile)).height, greaterThan(84));
    });
  });

  group('StatusView', () {
    const signs = {
      Tone.ready: (Symbol.check, Symbol.wifi),
      Tone.done: (Symbol.check, Symbol.check),
      Tone.sending: (Symbol.clock, Symbol.upload),
      Tone.receiving: (Symbol.clock, Symbol.download),
      Tone.warn: (Symbol.alert, Symbol.alert),
      Tone.hint: (Symbol.info, Symbol.info),
    };
    for (final MapEntry(key: tone, value: (onPhone, onDesk))
        in signs.entries) {
      testWidgets('${tone.name} has its sign on each device', (tester) async {
        for (final (phone, sign) in [(true, onPhone), (false, onDesk)]) {
          await tester.pumpWidget(
            on(
              phone: phone,
              child: StatusView(
                line: 'How it stands.',
                tone: tone,
                label: 'Transfer status',
              ),
            ),
          );
          expect(find.text('How it stands.'), findsOneWidget);
          expect(symbolsIn(tester, find.byType(StatusView)), [sign]);
        }
      });
    }

    testWidgets('the phone names it in small capitals', (tester) async {
      await tester.pumpWidget(
        on(
          phone: true,
          child: const StatusView(
            line: 'Ready.',
            tone: Tone.ready,
            label: 'Transfer status',
          ),
        ),
      );
      expect(find.text('TRANSFER STATUS'), findsOneWidget);
    });

    testWidgets('a computer shows a warning under it', (tester) async {
      await tester.pumpWidget(
        on(
          phone: false,
          child: const StatusView(
            line: 'Ready.',
            tone: Tone.ready,
            label: 'Transfer status',
            warning: 'Notifications are off.',
          ),
        ),
      );
      expect(find.text('Notifications are off.'), findsOneWidget);
      expect(symbolsIn(tester, find.byType(StatusView)), [
        Symbol.wifi,
        Symbol.bell,
      ]);
      final status = tester.getRect(find.text('Ready.'));
      final warning = tester.getRect(find.text('Notifications are off.'));
      expect(warning.top, greaterThanOrEqualTo(status.bottom));
    });

    testWidgets('a change is read out', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        on(
          phone: true,
          child: const StatusView(
            line: 'Sent 3 to Pixel 8.',
            tone: Tone.done,
            label: 'Transfer status',
          ),
        ),
      );
      final node = tester.getSemantics(find.byType(StatusView));
      expect(node.flagsCollection.isLiveRegion, isTrue);
      expect(node.label, contains('Transfer status'));
      expect(node.label, contains('Sent 3 to Pixel 8.'));
      handle.dispose();
    });

    testWidgets('the longest sentence wraps', (tester) async {
      size(tester, const Size(320, 680));
      await tester.pumpWidget(
        on(
          phone: true,
          child: const StatusView(
            line:
                'MacBook Pro не найден. Включённый VPN может его скрывать. '
                'Отключите VPN или добавьте File Syncer в исключения в '
                'настройках VPN.',
            tone: Tone.warn,
            label: 'Статус передачи',
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Masthead', () {
    testWidgets('shows the app\'s name and what is put at its end', (
      tester,
    ) async {
      size(tester, const Size(390, 844));
      await tester.pumpWidget(
        on(
          phone: true,
          child: const Masthead(trailing: Text('gear')),
        ),
      );
      expect(find.text('File Syncer'), findsOneWidget);
      expect(find.byType(BrandMark), findsOneWidget);
      expect(find.text('gear'), findsOneWidget);
    });

    testWidgets('with a title it is the top of an inner page', (tester) async {
      var back = 0;
      await tester.pumpWidget(
        on(
          phone: true,
          child: Masthead(
            title: 'Settings',
            backLabel: 'Back',
            onBack: () => back++,
          ),
        ),
      );
      expect(find.text('Settings'), findsOneWidget);
      expect(find.byType(BrandMark), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      expect(back, 1);
    });
  });
}
