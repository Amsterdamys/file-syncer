import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/settings_parts.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/symbols.dart';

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
  group('on the phone', () {
    // The design's `settings.css`: `.aux-section h2`, `.aux-box`,
    // `.aux-row`, `.aux-radio`, `.aux-switch`, `.aux-section>p`.
    testWidgets('the look is the design\'s: sizes, symbols, colours', (
      tester,
    ) async {
      final p = Palette.mobileLight;
      await tester.pumpWidget(
        on(
          phone: true,
          child: Column(
            children: [
              const SectionTitle('Receiving'),
              SettingsGroup(
                children: [
                  SettingRow(
                    label: 'Device name',
                    value: 'Pixel 8',
                    symbol: Symbol.edit,
                    onTap: () {},
                  ),
                  ChoiceRow(
                    label: 'Ask me first',
                    selected: true,
                    onTap: () {},
                  ),
                  ChoiceRow(label: 'Save', selected: false, onTap: () {}),
                  SwitchRow(label: 'Switch', value: true, onChanged: (_) {}),
                ],
              ),
              const Note('A note'),
            ],
          ),
        ),
      );
      final title = tester.widget<Text>(find.text('Receiving')).style!;
      expect(title.fontSize, 15);
      expect(title.fontWeight, FontWeight.w600);
      expect(tester.widget<Text>(find.text('Device name')).style!.fontSize, 12);
      expect(
        tester.widget<Text>(find.text('Device name')).style!.color,
        p.muted,
      );
      final value = tester.widget<Text>(find.text('Pixel 8')).style!;
      expect(value.fontSize, 15);
      expect(value.fontWeight, FontWeight.w600);
      expect(
        tester.widget<Text>(find.text('Ask me first')).style!.fontSize,
        15,
      );
      expect(tester.widget<Text>(find.text('A note')).style!.fontSize, 14);
      // The sign at the row's end: 16, in the accent.
      final sign = tester.widget<SymbolIcon>(
        find.descendant(
          of: find.byType(SettingRow),
          matching: find.byType(SymbolIcon),
        ),
      );
      expect(sign.size, 16);
      expect(sign.color, p.accent);
      // The chosen radio is an accent disc of 18 with a check on it.
      final radio = find.descendant(
        of: find.widgetWithText(ChoiceRow, 'Ask me first'),
        matching: find.byWidgetPredicate(
          (w) => w is Container && w.constraints?.maxWidth == 18,
        ),
      );
      expect(radio, findsOneWidget);
      expect(tester.getSize(radio), const Size(18, 18));
      final check = tester.widget<SymbolIcon>(
        find.descendant(
          of: find.widgetWithText(ChoiceRow, 'Ask me first'),
          matching: find.byType(SymbolIcon),
        ),
      );
      expect(check.symbol, Symbol.check);
      expect(check.size, 13);
      expect(check.color, p.onAccent);
      expect(
        find.descendant(
          of: find.widgetWithText(ChoiceRow, 'Save'),
          matching: find.byType(SymbolIcon),
        ),
        findsNothing,
      );
      // The switch: 38 × 22.
      final toggle = find.descendant(
        of: find.byType(SwitchRow),
        matching: find.byWidgetPredicate(
          (w) => w is AnimatedContainer && w.constraints?.maxWidth == 38,
        ),
      );
      expect(tester.getSize(toggle), const Size(38, 22));
    });

    testWidgets('a row shows what it is and what it holds, and opens', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        on(
          phone: true,
          child: SettingsGroup(
            children: [
              SettingRow(
                label: 'Device name',
                value: 'Pixel 8',
                symbol: Symbol.edit,
                onTap: () => taps++,
              ),
              SettingRow(
                label: 'Add a device',
                symbol: Symbol.plus,
                onTap: () {},
              ),
            ],
          ),
        ),
      );
      expect(find.text('Device name'), findsOneWidget);
      expect(find.text('Pixel 8'), findsOneWidget);
      // A row that holds nothing has its name alone, as the design's
      // `.aux-row` without a `b` (`settings.css:9-11`): 15, in the ink.
      final alone = tester.widget<Text>(find.text('Add a device'));
      expect(alone.style!.fontSize, 15);
      expect(alone.style!.color, Palette.mobileLight.ink);
      expect(
        tester.getSemantics(find.byType(SettingRow).last).label,
        'Add a device',
      );
      final first = find.byType(SettingRow).first;
      expect(tester.getSize(first).height, greaterThanOrEqualTo(51));
      expect(
        tester.getSemantics(first),
        matchesSemantics(
          label: 'Device name, Pixel 8',
          isButton: true,
          hasTapAction: true,
          isFocusable: true,
          hasFocusAction: true,
        ),
      );
      await tester.tap(find.text('Pixel 8'));
      expect(taps, 1);
      // One below the other, with a line between.
      final a = tester.getRect(first);
      final b = tester.getRect(find.byType(SettingRow).last);
      expect(b.top, greaterThan(a.bottom));
      handle.dispose();
    });

    testWidgets('a choice says whether it is the chosen one', (tester) async {
      final handle = tester.ensureSemantics();
      final chosen = <String>[];
      await tester.pumpWidget(
        on(
          phone: true,
          child: SettingsGroup(
            children: [
              ChoiceRow(
                label: 'Save automatically',
                selected: true,
                onTap: () => chosen.add('auto'),
              ),
              ChoiceRow(
                label: 'Ask me first',
                selected: false,
                onTap: () => chosen.add('ask'),
              ),
            ],
          ),
        ),
      );
      final rows = find.byType(ChoiceRow);
      expect(tester.getSize(rows.first).height, greaterThanOrEqualTo(51));
      expect(
        tester.getSemantics(rows.first),
        matchesSemantics(
          label: 'Save automatically',
          isInMutuallyExclusiveGroup: true,
          hasCheckedState: true,
          isChecked: true,
          hasTapAction: true,
          isFocusable: true,
          hasFocusAction: true,
        ),
      );
      expect(
        tester.getSemantics(rows.last),
        matchesSemantics(
          label: 'Ask me first',
          isInMutuallyExclusiveGroup: true,
          hasCheckedState: true,
          hasTapAction: true,
          isFocusable: true,
          hasFocusAction: true,
        ),
      );
      await tester.tap(find.text('Ask me first'));
      expect(chosen, ['ask']);
      handle.dispose();
    });

    testWidgets('a switch says its position and flips on a tap', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final values = <bool>[];
      await tester.pumpWidget(
        on(
          phone: true,
          child: SettingsGroup(
            children: [
              SwitchRow(
                label: 'Receive when closed',
                value: true,
                onChanged: values.add,
              ),
            ],
          ),
        ),
      );
      expect(
        tester.getSemantics(find.byType(SwitchRow)),
        matchesSemantics(
          label: 'Receive when closed',
          hasToggledState: true,
          isToggled: true,
          hasTapAction: true,
          isFocusable: true,
          hasFocusAction: true,
        ),
      );
      expect(
        tester.getSize(find.byType(SwitchRow)).height,
        greaterThanOrEqualTo(51),
      );
      await tester.tap(find.text('Receive when closed'));
      expect(values, [false]);
      handle.dispose();
    });

    testWidgets('long words in a narrow phone break into lines', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        on(
          phone: true,
          child: Column(
            children: [
              const SectionTitle('Когда приходят файлы'),
              SettingsGroup(
                children: [
                  SettingRow(
                    label: 'Имя устройства',
                    value: 'WWWWWWWWWWWWWWWWWWWWWWWWWWWWWW',
                    symbol: Symbol.edit,
                    onTap: () {},
                  ),
                  ChoiceRow(
                    label: 'Сохранять автоматически и никогда не спрашивать',
                    selected: true,
                    onTap: () {},
                  ),
                ],
              ),
              SettingsGroup(
                children: [
                  SwitchRow(
                    label: 'Принимать, когда приложение закрыто',
                    value: false,
                    onChanged: (_) {},
                  ),
                ],
              ),
              const Note(
                'Телефон принимает файлы, только пока File Syncer открыт.',
              ),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('on a computer', () {
    void windowOf(WidgetTester tester, double width) {
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets('a group\'s title stands above its card, not in capitals; '
        'the rows are 57 high with a line between them', (tester) async {
      windowOf(tester, 600);
      await tester.pumpWidget(
        on(
          phone: false,
          width: 414,
          child: const DeskGroup(
            title: 'Updates',
            children: [
              DeskRow(label: 'Device name', child: Text('MacBook Pro')),
              DeskRow(label: 'Your code', child: Text('483 920')),
            ],
          ),
        ),
      );
      expect(find.text('Updates'), findsOneWidget);
      expect(find.text('UPDATES'), findsNothing);
      final title = tester.widget<Text>(find.text('Updates'));
      // `.dp-page h3`: 15, 640 (the nearest weight is 600), 10 above the card.
      expect(title.style!.fontSize, 15);
      expect(title.style!.fontWeight, FontWeight.w600);
      final card = tester.getRect(
        find
            .descendant(
              of: find.byType(DeskGroup),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      expect(
        tester.getRect(find.text('Updates')).bottom,
        lessThanOrEqualTo(card.top - 10),
      );
      final label = tester.getRect(find.text('Device name'));
      final value = tester.getRect(find.text('MacBook Pro'));
      expect(value.left, greaterThan(label.right));
      expect(tester.getSize(find.byType(DeskRow).first).height, 57);
      // Every row ends at the same place: the card's inner right edge.
      final inner = tester.getRect(find.byType(DeskRow).first).right;
      expect(value.right, inner);
      expect(tester.getRect(find.text('483 920')).right, inner);
      final dividers = tester.widgetList<Divider>(find.byType(Divider));
      expect(dividers, hasLength(1));
      expect(dividers.single.color, Palette.desktopLight.line);
    });

    testWidgets('a group without a title has no heading above its card', (
      tester,
    ) async {
      windowOf(tester, 600);
      await tester.pumpWidget(
        on(
          phone: false,
          width: 414,
          child: const DeskGroup(
            children: [DeskRow(label: 'Device name', child: Text('Mac'))],
          ),
        ),
      );
      final group = tester.getRect(find.byType(DeskGroup));
      final card = tester.getRect(find.byType(DecoratedBox).first);
      expect(card.top, group.top);
    });

    testWidgets(
      'the card is the surface with the card\'s radius, its shadow and a 1 px line, '
      'and 16 of room on its sides, 19 from 760 of the window',
      (tester) async {
        final p = Palette.desktopLight;
        for (final (width, inset) in [(600.0, 16.0), (760.0, 19.0)]) {
          windowOf(tester, width);
          await tester.pumpWidget(
            on(
              phone: false,
              width: 400,
              child: const DeskGroup(
                children: [DeskRow(label: 'Device name', child: Text('Mac'))],
              ),
            ),
          );
          final box = tester.widget<DecoratedBox>(
            find
                .descendant(
                  of: find.byType(DeskGroup),
                  matching: find.byType(DecoratedBox),
                )
                .first,
          );
          final decoration = box.decoration as BoxDecoration;
          expect(decoration.color, p.surface, reason: '$width');
          expect(
            decoration.borderRadius,
            BorderRadius.circular(Tide.cardRadius),
          );
          expect(decoration.boxShadow, Tide.cardShadow);
          expect(decoration.border, Border.all(color: p.line));
          expect(
            tester.getRect(find.text('Device name')).left -
                tester.getRect(find.byType(DeskGroup)).left,
            inset + 1,
            reason: '$width',
          );
        }
      },
    );

    testWidgets('a row names what it holds in 14 words, weight 600', (
      tester,
    ) async {
      windowOf(tester, 600);
      await tester.pumpWidget(
        on(
          phone: false,
          width: 414,
          child: const DeskGroup(
            children: [DeskRow(label: 'Device name', child: Text('Mac'))],
          ),
        ),
      );
      final label = tester.widget<Text>(find.text('Device name'));
      expect(label.style!.fontSize, 14);
      expect(label.style!.fontWeight, FontWeight.w600);
    });

    testWidgets('an info row has its name small and its value 14 under it, '
        'the button at the end, 73 high', (tester) async {
      windowOf(tester, 600);
      await tester.pumpWidget(
        on(
          phone: false,
          width: 414,
          child: DeskGroup(
            children: [
              DeskInfoRow(
                label: 'Device name',
                value: 'MacBook Pro',
                action: AppButton(label: 'Change', onPressed: () {}),
              ),
            ],
          ),
        ),
      );
      final label = tester.getRect(find.text('Device name'));
      final value = tester.getRect(find.text('MacBook Pro'));
      final button = tester.getRect(find.widgetWithText(AppButton, 'Change'));
      expect(tester.widget<Text>(find.text('Device name')).style!.fontSize, 12);
      expect(tester.widget<Text>(find.text('MacBook Pro')).style!.fontSize, 14);
      expect(value.top, greaterThanOrEqualTo(label.bottom));
      expect(value.left, label.left);
      expect(button.left, greaterThan(value.right));
      expect(button.right, tester.getRect(find.byType(DeskInfoRow)).right);
      expect(tester.getSize(find.byType(DeskInfoRow)).height, 73);
    });

    testWidgets('a long name in an info row wraps and keeps its button', (
      tester,
    ) async {
      windowOf(tester, 420);
      await tester.pumpWidget(
        on(
          phone: false,
          width: 360,
          child: DeskGroup(
            children: [
              DeskInfoRow(
                label: 'Имя устройства',
                value: 'W' * 30,
                action: AppButton(label: 'Изменить', onPressed: () {}),
              ),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final row = tester.getRect(find.byType(DeskInfoRow));
      expect(tester.getRect(find.text('W' * 30)).right, lessThan(row.right));
      expect(
        tester.getRect(find.widgetWithText(AppButton, 'Изменить')).right,
        row.right,
      );
    });

    testWidgets('a select is at most 58 % of its row, at the row\'s end', (
      tester,
    ) async {
      windowOf(tester, 600);
      await tester.pumpWidget(
        on(
          phone: false,
          width: 500,
          child: DeskGroup(
            children: [
              DeskSelect<bool>(
                label: 'When files arrive',
                value: false,
                options: {false: 'Save automatically ' * 6, true: 'Ask'},
                onChanged: (_) {},
              ),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final row = tester.getRect(find.byType(DeskRow));
      final select = tester.getRect(find.byType(PopupMenuButton<bool>));
      expect(select.width, lessThanOrEqualTo(row.width * 0.58 + 0.01));
      expect(select.width, greaterThan(row.width * 0.5));
      expect(select.right, row.right);
      // The select is a framed box of its own, 32 high at least.
      expect(select.height, greaterThanOrEqualTo(32));
    });

    testWidgets('a switch is 34 by 21 and its row is 57 high', (tester) async {
      windowOf(tester, 600);
      await tester.pumpWidget(
        on(
          phone: false,
          width: 414,
          child: DeskGroup(
            children: [
              DeskSwitch(
                label: 'Start at login',
                value: true,
                onChanged: (_) {},
              ),
            ],
          ),
        ),
      );
      expect(tester.getSize(find.byType(DeskSwitch)).height, 57);
      final toggle = tester.getSize(find.byType(HotFrame));
      expect(toggle, const Size(34, 21));
    });

    testWidgets('a select and a switch end at the same right edge as a '
        'plain row', (tester) async {
      await tester.pumpWidget(
        on(
          phone: false,
          width: 414,
          child: DeskGroup(
            title: 'General',
            children: [
              const DeskRow(label: 'Device name', child: Text('MacBook Pro')),
              DeskSelect<bool>(
                label: 'When files arrive',
                value: false,
                options: const {false: 'Save automatically', true: 'Ask'},
                onChanged: (_) {},
              ),
              DeskSwitch(
                label: 'Start at login',
                value: true,
                onChanged: (_) {},
              ),
            ],
          ),
        ),
      );
      final inner = tester.getRect(find.byType(DeskRow).first).right;
      expect(tester.getRect(find.text('MacBook Pro')).right, inner);
      // The select keeps 2 of air after its arrow.
      expect(tester.getRect(find.byType(PopupMenuButton<bool>)).right, inner);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a select shows the choice and offers the others', (
      tester,
    ) async {
      final picked = <bool>[];
      await tester.pumpWidget(
        on(
          phone: false,
          width: 414,
          child: DeskGroup(
            title: 'Receiving',
            children: [
              DeskSelect<bool>(
                label: 'When files arrive',
                value: false,
                options: const {
                  false: 'Save automatically',
                  true: 'Ask me first',
                },
                onChanged: picked.add,
              ),
            ],
          ),
        ),
      );
      expect(find.text('Save automatically'), findsOneWidget);
      expect(find.text('Ask me first'), findsNothing);
      await tester.tap(find.text('Save automatically'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ask me first').last);
      await tester.pumpAndSettle();
      expect(picked, [true]);
    });

    testWidgets('a switch flips on a click', (tester) async {
      final handle = tester.ensureSemantics();
      final values = <bool>[];
      await tester.pumpWidget(
        on(
          phone: false,
          width: 414,
          child: DeskGroup(
            title: 'General',
            children: [
              DeskSwitch(
                label: 'Start at login',
                value: false,
                onChanged: values.add,
              ),
            ],
          ),
        ),
      );
      expect(
        tester.getSemantics(find.byType(DeskSwitch)),
        matchesSemantics(
          label: 'Start at login',
          hasToggledState: true,
          hasTapAction: true,
          isFocusable: true,
          hasFocusAction: true,
        ),
      );
      await tester.tap(find.text('Start at login'));
      expect(values, [true]);
      handle.dispose();
    });

    testWidgets('a select shows no hint of its own, gets a frame under the '
        'pointer, and is read with what it is for', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        on(
          phone: false,
          width: 414,
          child: DeskGroup(
            title: 'Receiving',
            children: [
              DeskSelect<bool>(
                label: 'When files arrive',
                value: false,
                options: const {false: 'Save automatically', true: 'Ask'},
                onChanged: (_) {},
              ),
            ],
          ),
        ),
      );
      expect(find.byTooltip('When files arrive'), findsNothing);
      expect(
        tester.getSemantics(find.byType(DeskSelect<bool>)).label,
        allOf(contains('When files arrive'), contains('Save automatically')),
      );
      HotFrame frame() => tester.widget<HotFrame>(find.byType(HotFrame));
      Color edge() =>
          ((tester
                      .widget<Container>(
                        find
                            .descendant(
                              of: find.byType(PopupMenuButton<bool>),
                              matching: find.byType(Container),
                            )
                            .first,
                      )
                      .decoration!
                  as BoxDecoration)
              .border!
              .top
              .color);
      final p = Palette.desktopLight;
      // The box fits its frame: the ring stands 2 off a radius of 6.
      expect(frame().radius, 6);
      expect(edge(), p.line);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.text('Save automatically')));
      await tester.pump();
      // Under the pointer the box's own line darkens: a change to see.
      expect(edge(), p.muted);
      // However long the pointer rests there, the row's name is not shown
      // a second time.
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('When files arrive'), findsOneWidget);
      await mouse.moveTo(tester.getCenter(find.text('When files arrive')));
      await tester.pump();
      expect(edge(), p.line);
      handle.dispose();
    });

    testWidgets('the keyboard\'s place is marked: on a select, then on the '
        'switch; a click marks nothing', (tester) async {
      var on_ = false;
      await tester.pumpWidget(
        on(
          phone: false,
          width: 414,
          child: StatefulBuilder(
            builder: (context, setState) => DeskGroup(
              title: 'General',
              children: [
                DeskSelect<bool>(
                  label: 'When files arrive',
                  value: false,
                  options: const {false: 'Save automatically', true: 'Ask'},
                  onChanged: (_) {},
                ),
                DeskSwitch(
                  label: 'Start at login',
                  value: on_,
                  onChanged: (v) => setState(() => on_ = v),
                ),
              ],
            ),
          ),
        ),
      );
      List<bool> marks() => [
        for (final f in tester.widgetList<HotFrame>(find.byType(HotFrame)))
          f.focused,
      ];
      expect(marks(), [false, false]);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(marks(), [true, false]);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(marks(), [false, true]);
      // Space flips the switch from the keyboard.
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(on_, isTrue);
      await tester.tap(find.text('Start at login'));
      await tester.pump();
      expect(on_, isFalse);
      expect(marks(), [false, false]);
    });

    testWidgets('long words do not push anything out of the window', (
      tester,
    ) async {
      await tester.pumpWidget(
        on(
          phone: false,
          width: 414,
          child: DeskGroup(
            title: 'Приём файлов',
            children: [
              DeskSelect<bool>(
                label: 'При получении файлов',
                value: false,
                options: const {
                  false: 'Сохранять автоматически',
                  true: 'Сначала спрашивать',
                },
                onChanged: (_) {},
              ),
              DeskSwitch(
                label: 'Запускать при входе в систему каждый раз',
                value: true,
                onChanged: (_) {},
              ),
              const DeskRow(
                label: 'Имя устройства',
                child: Text('WWWWWWWWWWWWWWWWWWWWWWWWWWWWWW'),
              ),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      // The long name wraps inside its row and still ends at the edge.
      final row = tester.getRect(find.byType(DeskRow).last);
      final name = tester.getRect(find.text('W' * 30));
      expect(name.right, lessThanOrEqualTo(row.right));
      expect(name.left, greaterThan(row.left));
    });
  });

  group('the six digits of Add a device', () {
    testWidgets('they stand in two groups of three and are read as one', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      for (final phone in [true, false]) {
        await tester.pumpWidget(
          on(phone: phone, width: 300, child: const CodeTicket('418205')),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('418 205'), findsOneWidget);
        expect(tester.getSemantics(find.byType(CodeTicket)).label, '418 205');
      }
      handle.dispose();
    });

    // `.aux-code` (`settings.css:20-21`) and `.dp-pair-code`
    // (`preferences.css:60`).
    testWidgets('they are the accent on the tint, in figures of one width: '
        '32 on a phone; on a computer 6 % of the window, from 26 to 39', (
      tester,
    ) async {
      for (final (phone, window, size) in [
        (true, 390.0, 32.0),
        (false, 300.0, 26.0),
        (false, 500.0, 30.0),
        (false, 900.0, 39.0),
      ]) {
        tester.view.physicalSize = Size(window, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          on(phone: phone, child: const CodeTicket('418205')),
        );
        // The palette in force: the phone's or the computer's.
        final p = Palette.of(tester.element(find.byType(CodeTicket)));
        final digits = tester.widget<Text>(find.text('418 205'));
        expect(digits.style!.fontSize, size, reason: '$phone $window');
        expect(digits.style!.color, p.accent);
        expect(digits.style!.letterSpacing, closeTo(size * 0.12, 0.001));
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
        expect(
          decoration.borderRadius,
          BorderRadius.circular(Tide.buttonRadius),
        );
      }
    });
  });
}
