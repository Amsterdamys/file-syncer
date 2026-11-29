import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/home_screen.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/shell.dart';

import 'fakes.dart';

const mac = SavedDevice(id: 'mac1', name: "Eugene's MacBook Pro");

void main() {
  late FakeApp app;
  late FakeSend send;
  late bool access;
  late int asked;

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(400, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          app: app,
          send: send,
          hasAccess: () async => access,
          askAccess: () async {
            asked++;
            access = true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  bool enabled(WidgetTester tester, String label) =>
      tester
          .widget<ButtonStyleButton>(
            find.ancestor(
              of: find.text(label),
              matching: find.bySubtype<ButtonStyleButton>(),
            ),
          )
          .onPressed !=
      null;

  setUp(() {
    app = FakeApp()
      ..current = const Settings(
        id: 'p1',
        name: 'Xiaomi 11T Pro',
        folder: '/storage/emulated/0/Download/File Syncer',
        target: mac,
      );
    send = FakeSend(app)..count = 4;
    access = true;
    asked = 0;
  });

  testWidgets('shows the parts of the sketch, in order, and fits the '
      'screen', (tester) async {
    send.last = ('Sent 4', DateTime(2026, 11, 29, 14, 30));
    await pump(tester);
    final labels = [
      'File Syncer',
      'Send to',
      "Eugene's MacBook Pro",
      'Send files…',
      'Screenshots folder',
      '4 not synced',
      'Sent 4',
    ];
    var above = -1.0;
    for (final label in labels) {
      expect(find.text(label), findsOneWidget, reason: label);
      final top = tester.getTopLeft(find.text(label)).dy;
      expect(top, greaterThan(above), reason: '$label is below the last');
      above = top;
    }
    expect(find.text('Send text…'), findsOneWidget);
    expect(find.text('Sync'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('held sideways, nothing overflows and the status line can be '
      'scrolled to', (tester) async {
    send.last = ('Sent 4', DateTime(2026, 11, 29, 14, 30));
    await pump(tester, size: const Size(800, 360));
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Sent 4'));
    await tester.pumpAndSettle();
    expect(find.text('Sent 4').hitTestable(), findsOneWidget);
  });

  for (final code in ['ru', 'sr']) {
    testWidgets('in "$code" the screen is in that language and nothing '
        'overflows, upright or sideways', (tester) async {
      app.current = app.current.copyWith(language: code);
      final s = app.strings;
      send.count = 325;
      send.last = (s.notFoundVpn('W' * 30), DateTime(2026, 11, 29, 14, 30));
      await pump(tester);
      expect(tester.takeException(), isNull);
      for (final label in [
        s.sendTo,
        s.sendFiles,
        s.sendTextButton,
        s.screenshotsFolder,
        s.notSynced(325),
        s.sync,
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // Each of the two send buttons keeps its label on one line.
      for (final label in [s.sendFiles, s.sendTextButton]) {
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text(label),
        );
        expect(
          paragraph
              .getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: label.length),
              )
              .map((box) => box.top)
              .toSet(),
          hasLength(1),
          reason: label,
        );
      }
      await pump(tester, size: const Size(800, 360));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the settings page offers the language', (tester) async {
    await pump(tester);
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();
    expect(find.text('Language'), findsOneWidget);
    await tester.tap(find.text('System default'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Русский').last);
    await tester.pumpAndSettle();
    expect(app.calls, ['setLanguage ru']);
    expect(find.text('Настройки'), findsOneWidget);
    expect(find.text('Язык'), findsOneWidget);
    expect(find.text('Сначала спрашивать'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('"Counting…" until counted; "1 not synced"', (tester) async {
    send.count = null;
    await pump(tester);
    expect(find.text('Counting…'), findsOneWidget);
    send.set(notSynced: 1);
    await tester.pump();
    expect(find.text('1 not synced'), findsOneWidget);
  });

  testWidgets('the three actions are off without a target', (tester) async {
    app.current = const Settings(id: 'p1', name: 'Phone', folder: '/f');
    await pump(tester);
    expect(find.text('Choose a device…'), findsOneWidget);
    for (final label in ['Send files…', 'Send text…', 'Sync']) {
      expect(enabled(tester, label), isFalse, reason: label);
    }
  });

  testWidgets('…and off while a send runs, with its line shown', (
    tester,
  ) async {
    await pump(tester);
    for (final label in ['Send files…', 'Send text…', 'Sync']) {
      expect(enabled(tester, label), isTrue, reason: label);
    }
    send.set(running: true, sending: 'Sending 2 of 5…');
    await tester.pump();
    for (final label in ['Send files…', 'Send text…', 'Sync']) {
      expect(enabled(tester, label), isFalse, reason: label);
    }
    expect(find.text('Sending 2 of 5…'), findsOneWidget);
  });

  testWidgets('Sync calls sync', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Sync'));
    await tester.pump();
    expect(send.calls, contains('sync'));
  });

  testWidgets('Send files… sends what the picker returned', (tester) async {
    app.fakeShell.nextFiles = [PickedFile(File('/sdcard/Download/a.pdf'))];
    await pump(tester);
    await tester.tap(find.text('Send files…'));
    await tester.pump();
    expect(send.calls, contains('sendFiles 1'));
  });

  testWidgets('Send text… opens with the text that was not sent', (
    tester,
  ) async {
    send.unsent = 'Buy milk';
    await pump(tester);
    await tester.tap(find.text('Send text…'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Buy milk'), findsOneWidget);
  });

  testWidgets('Send text… sends the typed text', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Send text…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Buy milk');
    await tester.pump();
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    expect(send.sentText, 'Buy milk');
  });

  testWidgets('the gear opens the settings: this device\'s name and "When '
      'files arrive"', (tester) async {
    await pump(tester);
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();
    expect(find.text("This device's name"), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Xiaomi 11T Pro'), findsOneWidget);
    expect(find.text('When files arrive'), findsOneWidget);
    expect(find.text('Save automatically'), findsOneWidget);
    await tester.tap(find.text('Ask me first'));
    await tester.pump();
    expect(app.calls, ['setAskFirst true']);
    await tester.enterText(find.byType(TextField), 'My phone');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(app.calls.last, 'setName My phone');
    expect(find.textContaining('Download/File Syncer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('without file access the screen offers "Allow file access", '
      'and shows the rest once it is given', (tester) async {
    access = false;
    await pump(tester);
    expect(find.text('Needs access to all files'), findsOneWidget);
    expect(find.text('Sync'), findsNothing);
    await tester.tap(find.text('Allow file access'));
    await tester.pumpAndSettle();
    expect(asked, 1);
    expect(find.text('Sync'), findsOneWidget);
    expect(send.calls, contains('recount'));
  });

  testWidgets('a problem with receiving is shown in the status line', (
    tester,
  ) async {
    await pump(tester);
    app.set(
      problem: "Other devices can't find this phone. Check that Wi-Fi is on.",
    );
    await tester.pump();
    expect(find.textContaining("can't find this phone"), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a new phone asks about the code once it has file access: '
      'nothing else is on the screen until it is chosen', (tester) async {
    app.current = Settings(
      id: 'p1',
      name: 'Xiaomi 11T Pro',
      folder: app.current.folder,
      code: '483920',
      codeChosen: false,
    );
    access = false;
    await pump(tester);
    expect(find.text('Create a new code'), findsNothing);
    await tester.tap(find.text('Allow file access'));
    await tester.pumpAndSettle();
    expect(find.text('Create a new code'), findsOneWidget);
    expect(find.text('Sync'), findsNothing);
    await tester.tap(find.text('Create a new code'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Sync'), findsOneWidget);
    expect(send.calls, contains('search'));
  });
}
