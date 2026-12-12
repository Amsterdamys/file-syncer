import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/symbols.dart';

/// An app with one button that opens [panel]; what the panel was closed
/// with ends up in [results].
Widget host({
  required bool phone,
  required WidgetBuilder panel,
  bool dismissible = true,
  List<Object?>? results,
}) => Device(
  phone: phone,
  child: MaterialApp(
    theme: appTheme(Brightness.light),
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () async {
              final result = await showPanel<Object>(
                context,
                dismissible: dismissible,
                builder: panel,
              );
              results?.add(result);
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ),
);

Widget sample(BuildContext context) => Panel(
  title: 'Send text',
  kicker: 'To MacBook Pro',
  description: 'A note under it.',
  symbol: Symbol.text,
  cancelLabel: 'Cancel',
  actions: [
    AppButton(
      label: 'Send',
      kind: AppButtonKind.primary,
      onPressed: () => Navigator.of(context).pop('sent'),
    ),
    AppButton(label: 'Other', onPressed: () {}),
  ],
  child: const Text('the body'),
);

void phoneSize(WidgetTester tester, [Size size = const Size(390, 844)]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('on a phone a panel is a sheet at the bottom', (tester) async {
    phoneSize(tester);
    await tester.pumpWidget(host(phone: true, panel: sample));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Send text'), findsOneWidget);
    expect(find.text('TO MACBOOK PRO'), findsOneWidget);
    expect(find.text('the body'), findsOneWidget);
    expect(find.text('A note under it.'), findsOneWidget);
    // It sits on the bottom edge and is as wide as the screen.
    final sheet = tester.getRect(find.byType(Panel));
    expect(sheet.bottom, 844);
    expect(sheet.width, 390);
    expect(sheet.top, greaterThan(300));
    // No Cancel button: the cross closes it.
    expect(find.text('Cancel'), findsNothing);
    expect(find.byTooltip('Cancel'), findsOneWidget);
  });

  testWidgets('on a phone the cross closes the sheet with nothing', (
    tester,
  ) async {
    phoneSize(tester);
    final results = <Object?>[];
    await tester.pumpWidget(host(phone: true, panel: sample, results: results));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('the body'), findsNothing);
    expect(results, [null]);
  });

  testWidgets('on a phone the buttons are stacked, the main one on top', (
    tester,
  ) async {
    phoneSize(tester);
    await tester.pumpWidget(host(phone: true, panel: sample));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final send = tester.getRect(find.widgetWithText(AppButton, 'Send'));
    final other = tester.getRect(find.widgetWithText(AppButton, 'Other'));
    expect(send.bottom, lessThanOrEqualTo(other.top));
    expect(send.width, other.width);
    expect(send.width, greaterThan(300));
    expect(send.height, greaterThanOrEqualTo(48));
  });

  testWidgets('on a computer a panel is a box 458 wide, centred, in a window '
      'wider than that', (tester) async {
    phoneSize(tester, const Size(700, 760));
    final results = <Object?>[];
    await tester.pumpWidget(
      host(phone: false, panel: sample, results: results),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final box = tester.getRect(find.byType(Panel));
    expect(box.width, 458);
    expect(box.center.dx, closeTo(350, 1));
    expect(box.top, greaterThan(100));
    expect(box.bottom, lessThan(660));
    // One line under the heading: the description wins over the kicker.
    expect(find.text('A note under it.'), findsOneWidget);
    expect(find.text('TO MACBOOK PRO'), findsNothing);
    // Cancel is a button here, and the main button is the rightmost.
    final cancel = tester.getRect(find.widgetWithText(AppButton, 'Cancel'));
    final other = tester.getRect(find.widgetWithText(AppButton, 'Other'));
    final send = tester.getRect(find.widgetWithText(AppButton, 'Send'));
    expect(cancel.right, lessThanOrEqualTo(other.left));
    expect(other.right, lessThanOrEqualTo(send.left));
    expect(send.height, greaterThanOrEqualTo(32));
    expect(send.height, lessThan(48));

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(results, [null]);
  });

  testWidgets('a button of the panel closes it with its answer', (
    tester,
  ) async {
    phoneSize(tester, const Size(460, 760));
    final results = <Object?>[];
    await tester.pumpWidget(
      host(phone: false, panel: sample, results: results),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(results, ['sent']);
  });

  for (final phone in [true, false]) {
    testWidgets(
      'a panel that must be answered has no way out (phone: $phone)',
      (tester) async {
        phoneSize(tester);
        final results = <Object?>[];
        await tester.pumpWidget(
          host(
            phone: phone,
            dismissible: false,
            results: results,
            panel: (context) => Panel(
              title: 'Save incoming files?',
              actions: [
                AppButton(
                  label: 'Save',
                  kind: AppButtonKind.primary,
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ],
              child: const Text('3 files'),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.byType(IconAction), findsNothing);
        // A tap beside it, and a drag down, leave it where it is.
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        await tester.drag(find.text('3 files'), const Offset(0, 500));
        await tester.pumpAndSettle();
        expect(find.text('3 files'), findsOneWidget);
        expect(results, isEmpty);
      },
    );
  }

  testWidgets('a sheet stays above the keyboard', (tester) async {
    phoneSize(tester);
    await tester.pumpWidget(host(phone: true, panel: sample));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    final other = tester.getRect(find.widgetWithText(AppButton, 'Other'));
    expect(other.bottom, lessThanOrEqualTo(844 - 300));
  });

  testWidgets('a tall panel scrolls instead of leaving the screen', (
    tester,
  ) async {
    phoneSize(tester, const Size(760, 360));
    await tester.pumpWidget(
      host(
        phone: true,
        panel: (context) => Panel(
          title: 'Received text',
          kicker: 'From MacBook Pro',
          actions: [
            AppButton(
              label: 'Copy',
              kind: AppButtonKind.primary,
              onPressed: () {},
            ),
            AppButton(label: 'Save as file', onPressed: () {}),
            AppButton(
              label: 'Close',
              kind: AppButtonKind.quiet,
              onPressed: () {},
            ),
          ],
          child: Text('line\n' * 60),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final sheet = tester.getRect(find.byType(Panel));
    expect(sheet.top, greaterThanOrEqualTo(0));
    expect(sheet.bottom, 360);
    // Held sideways a sheet is not wider than it needs to be.
    expect(sheet.width, lessThanOrEqualTo(565));
    // The buttons are reached by scrolling.
    await tester.scrollUntilVisible(find.text('Close'), 200);
    expect(find.text('Close'), findsOneWidget);
  });

  for (final phone in [true, false]) {
    testWidgets('a primary button is the accent colour on '
        '${phone ? 'a phone' : 'a computer'}', (tester) async {
      await tester.pumpWidget(
        Device(
          phone: phone,
          child: MaterialApp(
            theme: appTheme(Brightness.light, desktop: !phone),
            home: Scaffold(
              body: Center(
                child: AppButton(
                  label: 'Send',
                  kind: AppButtonKind.primary,
                  onPressed: () {},
                ),
              ),
            ),
          ),
        ),
      );
      final p = Palette.of(tester.element(find.byType(AppButton)));
      final style = tester.widget<TextButton>(find.byType(TextButton)).style!;
      expect(style.backgroundColor!.resolve({}), p.accent);
      expect(style.foregroundColor!.resolve({}), p.onAccent);
    });
  }

  testWidgets('a stop button has danger words on a soft danger ground', (
    tester,
  ) async {
    await tester.pumpWidget(
      Device(
        phone: true,
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          home: Scaffold(
            body: Column(
              children: [
                AppButton(
                  label: 'Stop',
                  kind: AppButtonKind.stop,
                  onPressed: () {},
                ),
                AppButton(
                  label: 'Stop sending',
                  kind: AppButtonKind.stopLink,
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final p = Palette.of(tester.element(find.byType(Scaffold)));
    final stop = tester
        .widget<TextButton>(find.byType(TextButton).at(0))
        .style!;
    expect(stop.foregroundColor!.resolve({}), p.danger);
    expect(stop.backgroundColor!.resolve({}), p.dangerSoft);
    expect(
      stop.side!.resolve({}),
      BorderSide(
        color: Color.alphaBlend(p.danger.withValues(alpha: 0.45), p.surface),
      ),
    );
    final link = tester
        .widget<TextButton>(find.byType(TextButton).at(1))
        .style!;
    expect(link.foregroundColor!.resolve({}), p.danger);
    expect(link.backgroundColor!.resolve({}), Colors.transparent);
  });

  testWidgets('a danger button is the surface with a reddish line and danger '
      'words (`.dp-danger`); the stop button keeps its soft ground', (
    tester,
  ) async {
    await tester.pumpWidget(
      Device(
        phone: false,
        child: MaterialApp(
          theme: appTheme(Brightness.light, desktop: true),
          home: Scaffold(
            body: Column(
              children: [
                AppButton(
                  label: 'Quit',
                  kind: AppButtonKind.danger,
                  onPressed: () {},
                ),
                AppButton(
                  label: 'Stop',
                  kind: AppButtonKind.stop,
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final p = Palette.of(tester.element(find.byType(Scaffold)));
    final danger = tester
        .widget<TextButton>(find.byType(TextButton).at(0))
        .style!;
    expect(danger.foregroundColor!.resolve({}), p.danger);
    expect(danger.backgroundColor!.resolve({}), p.surface);
    expect(
      danger.side!.resolve({}),
      BorderSide(
        color: Color.alphaBlend(p.danger.withValues(alpha: 0.3), p.line),
      ),
    );
    final stop = tester
        .widget<TextButton>(find.byType(TextButton).at(1))
        .style!;
    expect(stop.backgroundColor!.resolve({}), p.dangerSoft);
  });

  testWidgets('a button can be read under a name of its own', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      Device(
        phone: false,
        child: MaterialApp(
          theme: appTheme(Brightness.light, desktop: true),
          home: Scaffold(
            body: AppButton(
              label: 'Change',
              semanticLabel: 'Change · Device name',
              onPressed: () {},
            ),
          ),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.byType(TextButton)),
      matchesSemantics(
        label: 'Change · Device name',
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

  for (final (phone, high) in [(true, 48.0), (false, 32.0)]) {
    testWidgets('the stop link is 13 high words at least $high high with '
        '2 by 4 padding, on ${phone ? 'a phone' : 'a computer'}', (
      tester,
    ) async {
      await tester.pumpWidget(
        Device(
          phone: phone,
          child: MaterialApp(
            theme: appTheme(Brightness.light, desktop: !phone),
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: AppButton(
                  label: 'Stop sending',
                  kind: AppButtonKind.stopLink,
                  onPressed: () {},
                ),
              ),
            ),
          ),
        ),
      );
      final style = tester.widget<TextButton>(find.byType(TextButton)).style!;
      expect(style.minimumSize!.resolve({}), Size(0, high));
      expect(
        style.padding!.resolve({}),
        const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      );
      expect(style.textStyle!.resolve({})!.fontSize, 13);
      expect(style.textStyle!.resolve({})!.fontWeight, FontWeight.w600);
      expect(tester.getSize(find.byType(TextButton)).height, high);
    });
  }

  testWidgets('a button without an action is off', (tester) async {
    await tester.pumpWidget(
      Device(
        phone: true,
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          home: const Scaffold(
            body: Center(
              child: AppButton(
                label: 'Save',
                kind: AppButtonKind.primary,
                onPressed: null,
              ),
            ),
          ),
        ),
      ),
    );
    final button = tester.widget<TextButton>(find.byType(TextButton));
    expect(button.enabled, isFalse);
  });

  testWidgets('a long label breaks into lines instead of overflowing', (
    tester,
  ) async {
    phoneSize(tester, const Size(320, 680));
    await tester.pumpWidget(
      Device(
        phone: true,
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 180,
                child: AppButton(
                  label: 'Разрешить доступ ко всем файлам телефона',
                  symbol: Symbol.folder,
                  onPressed: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(AppButton)).height, greaterThan(60));
  });

  testWidgets('on a computer a compact link is as low as its words, with a '
      'small sign close after them', (tester) async {
    var clicks = 0;
    await tester.pumpWidget(
      Device(
        phone: false,
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          home: Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppButton(
                    label: 'Change',
                    kind: AppButtonKind.link,
                    onPressed: () {},
                  ),
                  AppButton(
                    label: 'Show in Finder',
                    kind: AppButtonKind.link,
                    compact: true,
                    symbol: Symbol.arrowRight,
                    symbolAfter: true,
                    onPressed: () => clicks++,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(
      tester.getSize(find.widgetWithText(TextButton, 'Change')).height,
      26,
    );
    final link = find.widgetWithText(TextButton, 'Show in Finder');
    expect(tester.getSize(link).height, lessThan(20));
    final words = tester.getRect(find.text('Show in Finder'));
    final sign = tester.getRect(
      find.descendant(of: link, matching: find.byType(SymbolIcon)),
    );
    expect(sign.width, 12);
    expect(sign.left - words.right, 3);
    await tester.tap(link);
    expect(clicks, 1);
  });

  testWidgets('an icon button is big enough to hit and has a name', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      Device(
        phone: true,
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          home: Scaffold(
            body: Center(
              child: IconAction(
                symbol: Symbol.settings,
                label: 'Settings',
                onPressed: () => taps++,
              ),
            ),
          ),
        ),
      ),
    );
    final size = tester.getSize(find.byType(IconAction));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
    await tester.tap(find.byTooltip('Settings'));
    expect(taps, 1);
  });

  group('the focus ring of a button', () {
    tearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );

    BorderSide edge(WidgetTester tester) {
      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(TextButton),
              matching: find.byType(Material),
            )
            .first,
      );
      return (material.shape! as RoundedRectangleBorder).side;
    }

    Future<void> pumpButton(WidgetTester tester) => tester.pumpWidget(
      Device(
        phone: true,
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          home: Scaffold(
            body: Center(
              child: AppButton(
                label: 'Other',
                kind: AppButtonKind.primary,
                onPressed: () {},
              ),
            ),
          ),
        ),
      ),
    );

    testWidgets('is 2 px in the accent when the keyboard moved the focus', (
      tester,
    ) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      await pumpButton(tester);
      expect(edge(tester).width, isNot(2));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(edge(tester).width, 2);
      expect(edge(tester).color, Palette.mobileLight.accent);
    });

    testWidgets('is not there when the focus came by touch', (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTouch;
      await pumpButton(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(edge(tester).width, isNot(2));
    });
  });

  testWidgets('without a Device above, the platform decides', (tester) async {
    late bool phone;
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          phone = Device.phoneOf(context);
          return const SizedBox();
        },
      ),
    );
    // Tests run as Android unless told otherwise.
    expect(phone, isTrue);
  });

  testWidgets('on a computer a box taller than the window keeps its buttons '
      'in sight and tappable, and a short box does not change', (tester) async {
    phoneSize(tester, const Size(420, 540));
    final results = <Object?>[];
    Widget tall(int lines) => host(
      phone: false,
      results: results,
      panel: (context) => Panel(
        title: 'Text from Pixel 8',
        actions: [
          AppButton(
            label: 'Copy',
            kind: AppButtonKind.primary,
            onPressed: () => Navigator.of(context).pop('copy'),
          ),
        ],
        child: Text('line\n' * lines),
      ),
    );
    await tester.pumpWidget(tall(3));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final shortBox = tester.getRect(find.byType(Panel));
    final shortButton = tester.getRect(find.byType(AppButton));
    expect(shortBox.height, lessThan(300));
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(tall(200));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Copy').hitTestable(), findsOneWidget);
    expect(tester.getRect(find.byType(Panel)).bottom, lessThanOrEqualTo(540));
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(results, ['copy', 'copy']);

    // A short box is as it was: the buttons end a padding above its edge
    // (17 in a window this narrow).
    expect(shortButton.bottom, closeTo(shortBox.bottom - 17, 0.5));
  });

  // The design's dialog (`preferences.css:7` and `:50`): the heading is
  // 4.8 % of the window's width between 25 and 35, the padding 4 % of it
  // between 17 and 29.
  for (final (size, title, padding) in [
    (const Size(810, 620), 35.0, 29.0),
    (const Size(420, 540), 25.0, 17.0),
    (const Size(600, 620), 28.8, 24.0),
  ]) {
    testWidgets('on a computer a box in a ${size.width.round()} wide window '
        'has a $title heading and $padding of padding', (tester) async {
      phoneSize(tester, size);
      await tester.pumpWidget(
        host(
          phone: false,
          panel: (context) => Panel(
            title: 'Device name',
            actions: [AppButton(label: 'Save', onPressed: () {})],
            child: const Text('the body'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final box = tester.getRect(find.byType(Panel));
      final heading = tester.widget<Text>(find.text('Device name'));
      expect(heading.style!.fontSize, closeTo(title, 0.001));
      expect(heading.style!.fontWeight, FontWeight.w700);
      expect(
        tester.getTopLeft(find.text('Device name')).dx - box.left,
        closeTo(padding, 0.01),
      );
      expect(
        tester.getTopLeft(find.text('Device name')).dy - box.top,
        closeTo(padding, 2),
      );
      expect(
        tester.getRect(find.widgetWithText(AppButton, 'Save')).bottom,
        closeTo(box.bottom - padding, 0.5),
      );
    });
  }
}
