import 'package:screensync/src/l10n.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/widgets.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';

FoundDevice device(String id, String name) => FoundDevice(
  peer: Peer(id: id, name: name),
  address: Uri.parse('http://192.168.1.23:8765'),
);

const noDevices =
    'No devices found. Make sure both devices are on the same Wi-Fi, and '
    'that File Syncer is open on the other one.';

void main() {
  late FakeApp app;
  late FakeSend send;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
  });

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: Center(child: child)),
    ),
  );

  group('SendToButton', () {
    testWidgets('shows "Choose a device…" without a target', (tester) async {
      await pump(tester, SendToButton(send: send));
      expect(find.text('Choose a device…'), findsOneWidget);
    });

    testWidgets('shows the target\'s name, and follows a change', (
      tester,
    ) async {
      app.current = app.current.copyWith(
        target: const SavedDevice(id: 'p1', name: 'Xiaomi 11T Pro'),
      );
      await pump(tester, SendToButton(send: send));
      expect(find.text('Xiaomi 11T Pro'), findsOneWidget);
      await app.setTarget(const SavedDevice(id: 'pc2', name: 'PC'));
      await tester.pump();
      expect(find.text('PC'), findsOneWidget);
    });

    testWidgets('opening it starts a search and shows the list', (
      tester,
    ) async {
      await pump(tester, SendToButton(send: send));
      await tester.tap(find.byType(SendToButton));
      await tester.pumpAndSettle();
      expect(send.calls, ['search']);
      expect(find.text('Send to'), findsOneWidget);
    });
  });

  group('DeviceList', () {
    Future<void> open(WidgetTester tester) async {
      await pump(tester, SendToButton(send: send));
      await tester.tap(find.byType(SendToButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('shows "Searching…", then the names', (tester) async {
      send.busySearching = true;
      await open(tester);
      expect(find.text('Searching…'), findsOneWidget);
      send.set(
        searching: false,
        devices: [device('p1', 'Xiaomi 11T Pro'), device('pc2', 'PC')],
      );
      await tester.pump();
      expect(find.text('Searching…'), findsNothing);
      expect(find.text('Xiaomi 11T Pro'), findsOneWidget);
      expect(find.text('PC'), findsOneWidget);
    });

    testWidgets('two devices of one name are both listed', (tester) async {
      send.found = [device('p1', 'Phone'), device('p2', 'Phone')];
      await open(tester);
      expect(find.widgetWithText(ListTile, 'Phone'), findsNWidgets(2));
    });

    testWidgets('an empty search shows the "No devices found…" text', (
      tester,
    ) async {
      await open(tester);
      expect(find.text(noDevices), findsOneWidget);
    });

    testWidgets('tapping a device chooses it and closes the list', (
      tester,
    ) async {
      send.found = [device('p1', 'Xiaomi 11T Pro'), device('pc2', 'PC')];
      await open(tester);
      await tester.tap(find.widgetWithText(ListTile, 'PC'));
      await tester.pumpAndSettle();
      expect(send.calls, ['search', 'choose pc2']);
      expect(find.text('Send to'), findsNothing);
      expect(find.text('PC'), findsOneWidget, reason: 'now on the button');
    });

    testWidgets('a second tap while the choice is being saved leaves the '
        'screen underneath alone', (tester) async {
      send.found = [device('p1', 'Xiaomi 11T Pro'), device('pc2', 'PC')];
      send.chooseHold = Completer<void>();
      await open(tester);
      await tester.tap(find.widgetWithText(ListTile, 'PC'));
      await tester.pump();
      await tester.tap(
        find.widgetWithText(ListTile, 'PC'),
        warnIfMissed: false,
      );
      await tester.pump();
      send.chooseHold!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(SendToButton), findsOneWidget);
      expect(send.calls.where((c) => c.startsWith('choose')), ['choose pc2']);
      expect(find.text('Send to'), findsNothing);
    });

    testWidgets('the chosen device is marked', (tester) async {
      app.current = app.current.copyWith(
        target: const SavedDevice(id: 'pc2', name: 'PC'),
      );
      send.found = [device('p1', 'Xiaomi 11T Pro'), device('pc2', 'PC')];
      await open(tester);
      final marked = tester.widget<ListTile>(
        find.widgetWithText(ListTile, 'PC').last,
      );
      expect(marked.selected, isTrue);
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'Xiaomi 11T Pro'))
            .selected,
        isFalse,
      );
    });

    testWidgets('Cancel closes the list and chooses nothing', (tester) async {
      send.found = [device('p1', 'Xiaomi 11T Pro')];
      await open(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(send.calls, ['search']);
      expect(find.text('Send to'), findsNothing);
    });
  });

  group('the text box', () {
    late Future<String?> result;

    String initial = '';

    Future<void> open(WidgetTester tester) async {
      await pump(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                result = showSendText(context, s: en, initial: initial),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    FilledButton share(WidgetTester tester) =>
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Share'));

    testWidgets('Share is off while the text is blank', (tester) async {
      await open(tester);
      expect(find.text('Send text'), findsOneWidget);
      expect(share(tester).onPressed, isNull);
      await tester.enterText(find.byType(TextField), '  \n ');
      await tester.pump();
      expect(share(tester).onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'hi');
      await tester.pump();
      expect(share(tester).onPressed, isNotNull);
    });

    testWidgets('opens with a text that is waiting to be sent again, ready '
        'to share', (tester) async {
      initial = 'Buy milk\nand bread';
      addTearDown(() => initial = '');
      await open(tester);
      expect(find.text('Buy milk\nand bread'), findsOneWidget);
      expect(share(tester).onPressed, isNotNull);
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      expect(await result, 'Buy milk\nand bread');
    });

    testWidgets('held sideways with the keyboard up, the text being typed '
        'and Share are still on screen', (tester) async {
      tester.view.physicalSize = const Size(800, 360);
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      addTearDown(tester.view.reset);
      await open(tester);
      expect(tester.takeException(), isNull);
      final field = tester.getRect(find.byType(TextField));
      expect(field.height, greaterThanOrEqualTo(40));
      expect(field.top, greaterThanOrEqualTo(0));
      expect(field.bottom, lessThanOrEqualTo(160));
      await tester.enterText(find.byType(TextField), 'Buy milk');
      await tester.pump();
      expect(find.text('Buy milk').hitTestable(), findsOneWidget);
      expect(tester.getRect(find.text('Share')).bottom, lessThanOrEqualTo(160));
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      expect(await result, 'Buy milk');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Share returns the text as typed', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'Buy milk\nand bread');
      await tester.pump();
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      expect(await result, 'Buy milk\nand bread');
      expect(find.text('Send text'), findsNothing);
    });

    testWidgets('Cancel returns null', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'hi');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await result, isNull);
    });
  });

  group('LanguagePicker', () {
    testWidgets('shows "System default" at first and offers the three '
        'languages by their own names', (tester) async {
      await pump(tester, LanguagePicker(app: app));
      expect(find.text('System default'), findsOneWidget);
      await tester.tap(find.byType(LanguagePicker));
      await tester.pumpAndSettle();
      for (final name in ['English', 'Русский', 'Srpski']) {
        expect(find.text(name), findsWidgets, reason: name);
      }
    });

    testWidgets('choosing a language sets it; the picker then shows it, and '
        '"System default" is offered in that language', (tester) async {
      await pump(tester, LanguagePicker(app: app));
      await tester.tap(find.byType(LanguagePicker));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Русский').last);
      await tester.pumpAndSettle();
      expect(app.calls, ['setLanguage ru']);
      expect(find.text('Русский'), findsOneWidget);
      await tester.tap(find.byType(LanguagePicker));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Как в системе').last);
      await tester.pumpAndSettle();
      expect(app.calls.last, 'setLanguage null');
      expect(find.text('System default'), findsOneWidget);
    });
  });

  group('LocalizedApp', () {
    String cancelLabel(WidgetTester tester) =>
        MaterialLocalizations.of(tester.element(find.text('home')))
            .cancelButtonLabel;

    testWidgets('Flutter\'s own words follow the language too', (tester) async {
      await tester.pumpWidget(LocalizedApp(app: app, home: const Text('home')));
      await tester.pumpAndSettle();
      expect(cancelLabel(tester), 'Cancel');
      await app.setLanguage('ru');
      await tester.pumpAndSettle();
      expect(cancelLabel(tester), 'Отмена');
      await app.setLanguage('sr');
      await tester.pumpAndSettle();
      expect(cancelLabel(tester), 'Otkaži');
    });
  });
}
