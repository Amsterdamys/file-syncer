import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/phone_settings.dart';

import 'fakes.dart';

void main() {
  late FakeApp app;

  setUp(() => app = FakeApp());

  Future<void> pump(WidgetTester tester, {Size size = const Size(360, 780)}) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(MaterialApp(home: PhoneSettings(app: app)));
  }

  testWidgets('receiving in the background is a switch, on at first, with '
      'a note that says what it means', (tester) async {
    await pump(tester);
    expect(find.text(en.backgroundTitle), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(find.text(en.phoneNoteBackground), findsOneWidget);
    expect(find.text(en.phoneNote), findsNothing);
  });

  testWidgets('turning it off tells the app, and the note says the phone '
      'receives only while the app is open', (tester) async {
    await pump(tester);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(app.calls, ['setBackground false']);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(find.text(en.phoneNote), findsOneWidget);
    expect(find.text(en.phoneNoteBackground), findsNothing);
  });

  testWidgets('with notifications off, the page says what that costs', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text(en.noticesOff), findsNothing);
    app.set(hint: en.noticesOff);
    await tester.pump();
    expect(find.text(en.noticesOff), findsOneWidget);
  });

  for (final lang in Lang.values) {
    testWidgets('everything fits in "${lang.code}", upright and sideways', (
      tester,
    ) async {
      app.current = app.current.copyWith(language: lang.code);
      app.set(hint: stringsOf(lang).noticesOff);
      await pump(tester, size: const Size(320, 640));
      expect(tester.takeException(), isNull);
      await pump(tester, size: const Size(800, 360));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the code is on the page, with what it is for and a way to '
      'change it', (tester) async {
    await pump(tester);
    expect(find.text(en.yourCode), findsOneWidget);
    expect(find.text('483 920'), findsOneWidget);
    expect(find.text(en.codeNote), findsOneWidget);
    await tester.tap(find.text(en.changeCode));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '654321');
    await tester.pump();
    await tester.tap(find.text(en.save));
    await tester.pumpAndSettle();
    expect(app.calls, ['setCode 654321']);
    expect(find.text('654 321'), findsOneWidget);
  });
}
