import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/prefs_parts.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/symbols.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final light = la > lb ? la : lb;
  final dark = la > lb ? lb : la;
  return (light + 0.05) / (dark + 0.05);
}

Widget on({
  required Widget child,
  bool phone = true,
  double width = 354,
  double scale = 1,
  Brightness look = Brightness.light,
}) => Device(
  phone: phone,
  child: MaterialApp(
    theme: appTheme(look),
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(scale)),
      child: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: SingleChildScrollView(child: child),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  group('the control with segments', () {
    Widget tabs(String value, ValueChanged<String> onChanged) =>
        Segmented<String>(
          label: 'Settings sections',
          value: value,
          options: const {'a': 'Setup', 'b': 'Receiving', 'c': 'App'},
          onChanged: onChanged,
        );

    testWidgets('its segments are equally wide, side by side; the chosen one '
        'is white with the accent\'s words, the others muted', (tester) async {
      // The test's letters are near twice as wide as a phone's.
      await tester.pumpWidget(on(width: 520, child: tabs('b', (_) {})));
      final p = Palette.of(tester.element(find.byType(Segmented<String>)));
      final widths = [
        for (final words in ['Setup', 'Receiving', 'App'])
          tester
              .getSize(
                find.ancestor(
                  of: find.text(words),
                  matching: find.byType(InkWell),
                ),
              )
              .width,
      ];
      expect(widths[0], closeTo(widths[1], 0.01));
      expect(widths[1], closeTo(widths[2], 0.01));
      expect(
        tester.getTopLeft(find.text('Setup')).dy,
        tester.getTopLeft(find.text('App')).dy,
      );
      expect(
        tester.widget<Text>(find.text('Receiving')).style!.color,
        p.accent,
      );
      expect(tester.widget<Text>(find.text('Setup')).style!.color, p.muted);
    });

    for (final inCard in [false, true]) {
      testWidgets(
        'in the dark look the chosen segment ${inCard ? 'in a card ' : ''}'
        'has an edge that is seen against the others',
        (tester) async {
          await tester.pumpWidget(
            on(
              width: 520,
              look: Brightness.dark,
              child: Segmented<String>(
                label: 'Show',
                value: 'b',
                options: const {'a': 'All', 'b': 'Sent'},
                onChanged: (_) {},
                inCard: inCard,
              ),
            ),
          );
          const p = Palette.dark;
          Material of(String words) => tester.widget<Material>(
            find
                .ancestor(of: find.text(words), matching: find.byType(Material))
                .first,
          );
          final chosen = of('Sent').shape! as RoundedRectangleBorder;
          expect(contrast(chosen.side.color, p.surface), greaterThan(3));
          expect(chosen.side.width, greaterThanOrEqualTo(1));
          expect(of('Sent').color, p.tint);
          expect(of('All').color, Colors.transparent);
          final words = tester.widget<Text>(find.text('Sent')).style!.color!;
          expect(contrast(words, p.tint), greaterThanOrEqualTo(4.5));
        },
      );
    }

    testWidgets('a tap on a segment says which; a screen reader hears what '
        'the choice is about and which one is chosen', (tester) async {
      final handle = tester.ensureSemantics();
      final chosen = <String>[];
      await tester.pumpWidget(on(child: tabs('a', chosen.add)));
      await tester.tap(find.text('App'));
      expect(chosen, ['c']);
      expect(find.bySemanticsLabel('Settings sections'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Setup')),
        matchesSemantics(
          label: 'Setup',
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
          isFocusable: true,
          hasFocusAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('where a word would be cut, as in very large letters, the '
        'segments stand one under the other', (tester) async {
      await tester.pumpWidget(
        on(
          scale: 2,
          child: Segmented<bool>(
            label: 'When files arrive',
            inCard: true,
            value: false,
            options: const {
              false: 'Сохранять автоматически',
              true: 'Сначала спрашивать',
            },
            onChanged: (_) {},
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getTopLeft(find.text('Сначала спрашивать')).dy,
        greaterThan(
          tester.getBottomLeft(find.text('Сохранять автоматически')).dy,
        ),
      );
    });

    testWidgets('inside a card the chosen segment is on the tint', (
      tester,
    ) async {
      await tester.pumpWidget(
        on(
          child: Segmented<bool>(
            label: 'When files arrive',
            inCard: true,
            value: true,
            options: const {false: 'Save automatically', true: 'Ask me first'},
            onChanged: (_) {},
          ),
        ),
      );
      final p = Palette.of(tester.element(find.byType(Segmented<bool>)));
      Color ground(String words) => tester
          .widget<Material>(
            find
                .ancestor(of: find.text(words), matching: find.byType(Material))
                .first,
          )
          .color!;
      expect(ground('Ask me first'), p.tint);
      expect(ground('Save automatically'), Colors.transparent);
    });
  });

  group('a card of the settings', () {
    testWidgets('a line has its name at the left and what it holds at the '
        'right; what does not fit beside the name goes under it', (
      tester,
    ) async {
      Widget line(double width) => on(
        width: width,
        child: const PrefsCard(
          children: [
            PrefsLine(
              label: 'Language',
              end: Text('English', key: ValueKey('end')),
            ),
          ],
        ),
      );
      await tester.pumpWidget(line(354));
      final end = find.byKey(const ValueKey('end'));
      expect(
        tester.getCenter(end).dy,
        closeTo(tester.getCenter(find.text('Language')).dy, 1),
      );
      expect(
        tester.getTopRight(end).dx,
        closeTo(tester.getTopRight(find.byType(PrefsCard)).dx - 15, 1),
      );
      await tester.pumpWidget(line(180));
      expect(tester.takeException(), isNull);
      expect(
        tester.getTopLeft(end).dy,
        greaterThan(tester.getBottomLeft(find.text('Language')).dy - 1),
      );
    });

    for (final phone in [true, false]) {
      testWidgets(
        phone
            ? 'on a phone a finger up to 2 over or under a segment still '
                  'chooses it: 44 as drawn, 48 for the finger'
            : 'on a computer a segment answers where it is drawn',
        (tester) async {
          final chosen = <String>[];
          await tester.pumpWidget(
            on(
              phone: phone,
              width: 520,
              child: Segmented<String>(
                label: 'Settings sections',
                value: 'b',
                options: const {'a': 'Setup', 'b': 'Receiving', 'c': 'App'},
                onChanged: chosen.add,
              ),
            ),
          );
          final box = tester.getRect(
            find.ancestor(
              of: find.text('Setup'),
              matching: find.byType(InkWell),
            ),
          );
          expect(box.height, 44);
          await tester.tapAt(Offset(box.center.dx, box.top - 1.5));
          await tester.tapAt(Offset(box.center.dx, box.bottom + 1.5));
          expect(chosen, phone ? ['a', 'a'] : isEmpty);
        },
      );
    }

    for (final look in Brightness.values) {
      testWidgets('in the ${look.name} look a switch that is on and one '
          'that is off are told apart, and the knob stands out on both', (
        tester,
      ) async {
        await tester.pumpWidget(
          on(
            look: look,
            child: PrefsCard(
              children: [
                PrefsSwitch(label: 'On', value: true, onChanged: (_) {}),
                PrefsSwitch(label: 'Off', value: false, onChanged: (_) {}),
              ],
            ),
          ),
        );
        final p = Palette.of(tester.element(find.byType(PrefsCard)));
        Finder part(String label, String key) => find.descendant(
          of: find.widgetWithText(PrefsSwitch, label),
          matching: find.byKey(ValueKey(key)),
        );
        BoxDecoration trackOf(String label) =>
            tester
                    .widget<AnimatedContainer>(part(label, 'switch-track'))
                    .decoration!
                as BoxDecoration;
        Color knobOf(String label) =>
            (tester.widget<Container>(part(label, 'switch-knob')).decoration!
                    as BoxDecoration)
                .color!;
        // What sets the track off from the card: its rim, or itself.
        Color edgeOf(String label) =>
            trackOf(label).border?.top.color ?? trackOf(label).color!;
        for (final label in ['On', 'Off']) {
          // As large as the design draws them, rim or no rim.
          expect(
            tester.getSize(part(label, 'switch-track')),
            const Size(44, 26),
          );
          expect(
            tester.getSize(part(label, 'switch-knob')),
            const Size.square(20),
          );
          expect(
            contrast(knobOf(label), trackOf(label).color!),
            greaterThanOrEqualTo(3),
            reason: '$label: the knob on its track',
          );
          expect(
            contrast(edgeOf(label), p.surface),
            greaterThanOrEqualTo(3),
            reason: '$label: the track on the card',
          );
        }
        if (look == Brightness.dark) {
          // Not by hue alone, which the dark look has little of.
          expect(
            contrast(trackOf('On').color!, trackOf('Off').color!),
            greaterThanOrEqualTo(3),
          );
        }
      });
    }

    testWidgets('a switch says its name and how it stands, and all of its '
        'line flips it', (tester) async {
      final handle = tester.ensureSemantics();
      final flips = <bool>[];
      await tester.pumpWidget(
        on(
          child: PrefsCard(
            children: [
              PrefsSwitch(
                label: 'Check automatically',
                value: true,
                onChanged: flips.add,
              ),
            ],
          ),
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Check automatically')),
        matchesSemantics(
          label: 'Check automatically',
          hasToggledState: true,
          isToggled: true,
          hasTapAction: true,
          isFocusable: true,
          hasFocusAction: true,
        ),
      );
      await tester.tap(find.text('Check automatically'));
      expect(flips, [false]);
      handle.dispose();
    });

    for (final (phone, high) in [(true, 48.0), (false, 44.0)]) {
      testWidgets(
        'a link is at least $high high ${phone ? 'on a phone, '
                  'for a finger' : 'in a computer\'s window'}',
        (tester) async {
          await tester.pumpWidget(
            on(
              phone: phone,
              child: PrefsLink(label: 'Rename', onPressed: () {}),
            ),
          );
          expect(
            tester.getSize(find.widgetWithText(TextButton, 'Rename')).height,
            high,
          );
        },
      );
    }

    testWidgets('a link is the accent\'s words, 44 high for a finger; a quiet '
        'one is muted; one without an action is off', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        on(
          child: Column(
            children: [
              PrefsLink(
                label: 'Rename',
                symbol: Symbol.edit,
                onPressed: () => taps++,
              ),
              PrefsLink(label: 'Quit', quiet: true, onPressed: () {}),
              const PrefsLink(label: 'Off', onPressed: null),
            ],
          ),
        ),
      );
      final p = Palette.of(tester.element(find.text('Rename')));
      await tester.tap(find.text('Rename'));
      expect(taps, 1);
      expect(
        tester.getSize(find.widgetWithText(TextButton, 'Rename')).height,
        greaterThanOrEqualTo(44),
      );
      Color? colour(String words) => tester
          .widget<TextButton>(find.widgetWithText(TextButton, words))
          .style!
          .foregroundColor!
          .resolve({});
      expect(colour('Rename'), p.accent);
      expect(colour('Quit'), p.muted);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Off'))
            .onPressed,
        isNull,
      );
    });
  });

  testWidgets('a heading over a card grows with the system\'s text as the '
      'rows under it do, and no word of it is cut', (tester) async {
    double drawn(String words) {
      final text = tester.widget<Text>(find.text(words));
      return text.textScaler!.scale(text.style!.fontSize!);
    }

    await tester.pumpWidget(on(scale: 2, child: const PrefsHeading('Copy')));
    expect(drawn('Copy'), 36);
    // A long word on a narrow phone is drawn as large as it fits.
    await tester.pumpWidget(
      on(scale: 2, width: 200, child: const PrefsHeading('Connections')),
    );
    expect(drawn('Connections'), lessThan(36));
    expect(tester.getSize(find.text('Connections')).height, lessThan(47));
  });

  testWidgets('a notice is green for what is well and amber for what to '
      'mind', (tester) async {
    await tester.pumpWidget(
      on(
        child: const Column(
          children: [
            NoticeBox('well', key: ValueKey('good')),
            NoticeBox('mind', key: ValueKey('warn'), warning: true),
          ],
        ),
      ),
    );
    final p = Palette.of(tester.element(find.text('well')));
    Color? ground(String key) =>
        (tester
                    .widget<Container>(
                      find.descendant(
                        of: find.byKey(ValueKey(key)),
                        matching: find.byType(Container),
                      ),
                    )
                    .decoration!
                as BoxDecoration)
            .color;
    expect(ground('good'), p.goodSoft);
    expect(ground('warn'), p.warningSoft);
  });

  group('the picture of which way the digits go', () {
    Widget path({
      required bool join,
      required bool computer,
      double scale = 1,
    }) => on(
      child: Center(
        child: CodePath(
          join: join,
          computer: computer,
          here: 'Here',
          other: 'Other',
          color: const Color(0xFF1454B6),
          scale: scale,
        ),
      ),
    );

    testWidgets('this device is at the left, the other at the right; the '
        'arrow points away from this one while a device is added, and at it '
        'to join', (tester) async {
      for (final join in [false, true]) {
        await tester.pumpWidget(path(join: join, computer: false));
        expect(
          tester.getCenter(find.text('Here')).dx,
          lessThan(tester.getCenter(find.text('Other')).dx),
        );
        final arrow = tester.widget<SymbolIcon>(
          find.descendant(
            of: find.byType(CodePath),
            matching: find.byType(SymbolIcon),
          ),
        );
        expect(arrow.symbol, join ? Symbol.arrowLeft : Symbol.arrowRight);
        expect(
          tester.getCenter(find.byType(SymbolIcon)).dx,
          inInclusiveRange(
            tester.getCenter(find.text('Here')).dx,
            tester.getCenter(find.text('Other')).dx,
          ),
        );
      }
    });

    testWidgets('it is drawn at two sizes, and is for the eye alone', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(path(join: false, computer: true));
      final small = tester.getSize(find.byType(CodePath));
      expect(find.bySemanticsLabel('Here'), findsNothing);
      await tester.pumpWidget(path(join: false, computer: true, scale: 1.25));
      final large = tester.getSize(find.byType(CodePath));
      expect(large.width, closeTo(small.width * 1.25, 1));
      expect(tester.takeException(), isNull);
      handle.dispose();
    });

    testWidgets('its words keep their size whatever the system\'s letters, '
        'and a long one is made smaller, not cut', (tester) async {
      await tester.pumpWidget(
        on(
          scale: 2,
          child: const Center(
            child: CodePath(
              join: true,
              computer: false,
              here: 'Здесь',
              other: 'Другое устройство',
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(CodePath)).width,
        lessThanOrEqualTo(52 + 20 + 52),
      );
    });
  });
}
