import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/settings_parts.dart';
import 'package:screensync/src/sheets.dart';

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

void main() {
  group('a group of rows on a phone', () {
    testWidgets('its heading is a heading, 15 and bold, the first one 14 '
        'under what is above', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        on(
          phone: true,
          width: 340,
          child: const Column(
            children: [
              SectionTitle('First', first: true),
              SectionTitle('Second'),
            ],
          ),
        ),
      );
      final first = tester.widget<Text>(find.text('First'));
      expect(first.style!.fontSize, 15);
      expect(first.style!.fontWeight, FontWeight.w600);
      expect(
        tester.getSemantics(find.text('First')),
        matchesSemantics(label: 'First', isHeader: true),
      );
      expect(
        tester.widget<Padding>(find.byType(Padding).first).padding,
        const EdgeInsets.only(top: 14, bottom: 7),
      );
      handle.dispose();
    });

    testWidgets('its rows stand in one white card with a hairline between '
        'them', (tester) async {
      await tester.pumpWidget(
        on(
          phone: true,
          width: 340,
          child: const SettingsGroup(
            children: [Text('one'), Text('two'), Text('three')],
          ),
        ),
      );
      final p = Palette.of(tester.element(find.byType(SettingsGroup)));
      expect(find.byType(Divider), findsNWidgets(2));
      final card = tester.widget<Material>(
        find.descendant(
          of: find.byType(SettingsGroup),
          matching: find.byType(Material),
        ),
      );
      expect(card.color, p.surface);
      expect(
        card.shape,
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Tide.cardRadius),
          side: BorderSide(color: p.line),
        ),
      );
    });
  });

  group('the six digits of Add another device', () {
    testWidgets('they stand in two groups of three and are read as one', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      for (final phone in [true, false]) {
        await tester.pumpWidget(
          on(phone: phone, width: 300, child: const CodeTicket('018205')),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('018 205'), findsOneWidget);
        expect(find.bySemanticsLabel('018 205'), findsOneWidget);
      }
      handle.dispose();
    });

    // `.ps-ticket` (`prefs.css`).
    testWidgets('they are the accent on the tint, 38 and bold, in figures '
        'of one width, the same on a phone and on a computer', (tester) async {
      for (final phone in [true, false]) {
        await tester.pumpWidget(
          on(phone: phone, width: 400, child: const CodeTicket('418205')),
        );
        final p = Palette.of(tester.element(find.byType(CodeTicket)));
        final digits = tester.widget<Text>(find.text('418 205'));
        expect(digits.style!.fontSize, 38);
        expect(digits.style!.color, p.accent);
        expect(
          digits.style!.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );
        final box = tester.widget<Container>(
          find
              .ancestor(
                of: find.text('418 205'),
                matching: find.byType(Container),
              )
              .first,
        );
        final decoration = box.decoration! as BoxDecoration;
        expect(decoration.color, p.tint);
        expect(decoration.borderRadius, BorderRadius.circular(18));
      }
    });

    testWidgets('where they do not fit they are smaller, never in two lines', (
      tester,
    ) async {
      await tester.pumpWidget(
        on(phone: true, width: 150, child: const CodeTicket('418205')),
      );
      expect(tester.takeException(), isNull);
      final digits = tester.getSize(find.text('418 205'));
      expect(digits.height, lessThan(60));
    });

    testWidgets('how long they still work stands under them, after a clock, '
        'in figures of one width so that the line keeps still', (tester) async {
      await tester.pumpWidget(
        on(
          phone: true,
          width: 340,
          child: const CodeTicket('418205', expires: 'Expires in 4:59'),
        ),
      );
      final line = tester.widget<Text>(find.text('Expires in 4:59'));
      expect(
        line.style!.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
      expect(
        tester.getTopLeft(find.text('Expires in 4:59')).dy,
        greaterThan(tester.getBottomLeft(find.text('418 205')).dy),
      );
    });
  });
}
