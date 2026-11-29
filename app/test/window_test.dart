import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/window.dart';

import 'fakes.dart';

const phone = SavedDevice(id: 'p1', name: 'Xiaomi 11T Pro');
const notificationsOff =
    'Notifications are off. Turn them on in System Settings › Notifications.';

void main() {
  late FakeApp app;
  late FakeSend send;

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(460, 820),
  }) async {
    // Taller than the real window, which opens at 460 × 760: a test draws
    // with a wider font and roomier controls than the Mac does, so the same
    // content takes more height here.
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: DesktopWindow(app: app, send: send, home: '/Users/me'),
      ),
    );
  }

  bool selected(WidgetTester tester, String label) =>
      tester
          .widget<RadioListTile<bool>>(
            find.widgetWithText(RadioListTile<bool>, label),
          )
          .value ==
      app.settings.askFirst;

  bool afterSelected(WidgetTester tester, String label) =>
      tester
          .widget<RadioListTile<bool>>(
            find.widgetWithText(RadioListTile<bool>, label),
          )
          .value ==
      app.settings.showOnReceive;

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
    app = FakeApp();
    send = FakeSend(app);
  });

  testWidgets('shows every label, in the sketch\'s order, and fits the '
      'window', (tester) async {
    app.current = app.current.copyWith(target: phone);
    await pump(tester);
    final labels = [
      'Send to',
      'Send files…',
      "This device's name",
      'Save to',
      'Change…',
      'When files arrive',
      'Save automatically',
      'Ask me first',
      'After files are saved',
      'Just notify me',
      'Show them in Finder',
      'Start at login',
      'Ready.',
    ];
    var above = -1.0;
    for (final label in labels) {
      expect(find.text(label), findsOneWidget, reason: label);
      final top = tester.getTopLeft(find.text(label)).dy;
      expect(top, greaterThan(above), reason: '$label is below the last');
      above = top;
    }
    expect(find.text('Send text…'), findsOneWidget);
    expect(find.text('Show in Finder'), findsOneWidget);
    expect(find.text('Xiaomi 11T Pro'), findsOneWidget);
    expect(find.text('~/Documents/phone-screenshots'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'fits the window');
  });

  testWidgets('a folder outside the home folder is shown in full', (
    tester,
  ) async {
    app.current = app.current.copyWith(folder: '/Volumes/Big Disk/shots');
    await pump(tester);
    expect(find.text('/Volumes/Big Disk/shots'), findsOneWidget);
  });

  testWidgets('Send files… and Send text… are off without a target', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Choose a device…'), findsOneWidget);
    expect(enabled(tester, 'Send files…'), isFalse);
    expect(enabled(tester, 'Send text…'), isFalse);
  });

  testWidgets('…and off while a send runs', (tester) async {
    app.current = app.current.copyWith(target: phone);
    await pump(tester);
    expect(enabled(tester, 'Send files…'), isTrue);
    expect(enabled(tester, 'Send text…'), isTrue);
    send.set(running: true, sending: 'Sending 1 of 2…');
    await tester.pump();
    expect(enabled(tester, 'Send files…'), isFalse);
    expect(enabled(tester, 'Send text…'), isFalse);
    expect(find.text('Sending 1 of 2…'), findsOneWidget);
  });

  testWidgets('Send files… sends what the file chooser returned', (
    tester,
  ) async {
    app.current = app.current.copyWith(target: phone);
    app.fakeShell.nextFiles = [
      PickedFile(File('/Users/me/a.pdf')),
      PickedFile(File('/Users/me/b.pdf')),
    ];
    await pump(tester);
    await tester.tap(find.text('Send files…'));
    await tester.pump();
    expect(app.fakeShell.calls, ['chooseFiles']);
    expect(send.calls, ['sendFiles 2']);
    expect(send.sentFiles.map((f) => f.file.path), [
      '/Users/me/a.pdf',
      '/Users/me/b.pdf',
    ]);
  });

  testWidgets('Send files… cancelled sends nothing', (tester) async {
    app.current = app.current.copyWith(target: phone);
    await pump(tester);
    await tester.tap(find.text('Send files…'));
    await tester.pump();
    expect(app.fakeShell.calls, ['chooseFiles']);
    expect(send.calls, isEmpty);
  });

  testWidgets('Send text… opens with the text that was not sent', (
    tester,
  ) async {
    app.current = app.current.copyWith(target: phone);
    send.unsent = 'Buy milk';
    await pump(tester);
    await tester.tap(find.text('Send text…'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Buy milk'), findsOneWidget);
  });

  testWidgets('Send text… sends the typed text', (tester) async {
    app.current = app.current.copyWith(target: phone);
    await pump(tester);
    await tester.tap(find.text('Send text…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Buy milk');
    await tester.pump();
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    expect(send.calls, ['sendText']);
    expect(send.sentText, 'Buy milk');
  });

  testWidgets('Send text… cancelled sends nothing', (tester) async {
    app.current = app.current.copyWith(target: phone);
    await pump(tester);
    await tester.tap(find.text('Send text…'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(send.calls, isEmpty);
  });

  testWidgets(
    'Save automatically is selected by default; Ask me first sets it',
    (tester) async {
      await pump(tester);
      expect(selected(tester, 'Save automatically'), isTrue);
      expect(selected(tester, 'Ask me first'), isFalse);
      await tester.tap(find.text('Ask me first'));
      await tester.pump();
      expect(app.calls, ['setAskFirst true']);
      expect(selected(tester, 'Ask me first'), isTrue);
      await tester.tap(find.text('Save automatically'));
      await tester.pump();
      expect(app.calls.last, 'setAskFirst false');
    },
  );

  testWidgets(
    'after saving: Just notify me by default; Show them in Finder sets it',
    (tester) async {
      await pump(tester);
      expect(afterSelected(tester, 'Just notify me'), isTrue);
      expect(afterSelected(tester, 'Show them in Finder'), isFalse);
      await tester.tap(find.text('Show them in Finder'));
      await tester.pump();
      expect(app.calls, ['setShowOnReceive true']);
      expect(afterSelected(tester, 'Show them in Finder'), isTrue);
      await tester.tap(find.text('Just notify me'));
      await tester.pump();
      expect(app.calls.last, 'setShowOnReceive false');
    },
  );

  testWidgets('a much larger window lays out without errors', (tester) async {
    await pump(tester, size: const Size(1400, 900));
    app.set(
      lastReceived: (
        '3 files from Xiaomi 11T Pro',
        DateTime(2026, 11, 29, 14, 9),
      ),
      hint: notificationsOff,
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Show them in Finder'), findsOneWidget);
  });

  testWidgets('the Start at login checkbox calls setStartAtLogin', (
    tester,
  ) async {
    await pump(tester);
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isTrue,
    );
    await tester.tap(find.text('Start at login'));
    await tester.pump();
    expect(app.calls, ['setStartAtLogin false']);
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isFalse,
    );
  });

  testWidgets('Change… calls chooseFolder and the new folder appears', (
    tester,
  ) async {
    await pump(tester);
    app.nextFolder = '/Users/me/Pictures/From phone';
    await tester.tap(find.text('Change…'));
    await tester.pump();
    expect(app.calls, ['chooseFolder']);
    expect(find.text('~/Pictures/From phone'), findsOneWidget);
  });

  testWidgets('Show in Finder calls showFolder', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Show in Finder'));
    expect(app.calls, ['showFolder']);
  });

  testWidgets('the last line is the status of both directions', (tester) async {
    await pump(tester);
    app.set(receiving: 'Receiving 2 of 5…');
    await tester.pump();
    expect(find.text('Receiving 2 of 5…'), findsOneWidget);
    expect(find.text('Ready.'), findsNothing);

    app.set(
      lastReceived: (
        '3 files from Xiaomi 11T Pro',
        DateTime(2026, 11, 29, 14, 9),
      ),
    );
    await tester.pump();
    expect(
      find.text(
        'Ready. Last received: 3 files from Xiaomi 11T Pro, today 14:09',
      ),
      findsOneWidget,
    );

    send.set(lastSent: ('Sent 4', DateTime(2026, 11, 29, 14, 30)));
    await tester.pump();
    expect(find.text('Sent 4'), findsOneWidget, reason: 'the newer one');

    app.set(
      problem: 'Port 8765 is in use. Quit the other copy of File Syncer.',
    );
    await tester.pump();
    expect(find.textContaining('Port 8765 is in use'), findsOneWidget);
    expect(find.text('Sent 4'), findsNothing);
  });

  testWidgets('the hint follows the controller', (tester) async {
    await pump(tester);
    app.set(hint: notificationsOff);
    await tester.pump();
    expect(find.text(notificationsOff), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'still fits the window');
  });

  testWidgets('the longest lines still fit the window', (tester) async {
    app.current = app.current.copyWith(
      name: 'W' * 30,
      target: SavedDevice(id: 'p1', name: 'W' * 30),
      folder: '/Users/me/${'long-folder-name/' * 8}',
    );
    await pump(tester);
    app.set(
      problem:
          "Other devices can't find this Mac. Allow File Syncer under "
          'System Settings › Privacy & Security › Local Network.',
      hint: notificationsOff,
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    app.set();
    send.set(
      lastSent: (
        '${'W' * 30} not found. A VPN is on and may be hiding it. Turn it '
            "off, or exclude this app in the VPN's settings.",
        DateTime(2026, 11, 29, 14, 30),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  for (final code in ['en', 'ru', 'sr']) {
    testWidgets('in "$code" the window is in that language and its longest '
        'lines still fit', (tester) async {
      app.current = app.current.copyWith(
        language: code,
        name: 'W' * 30,
        target: SavedDevice(id: 'p1', name: 'W' * 30),
        folder: '/Users/me/${'long-folder-name/' * 8}',
      );
      final s = app.strings;
      expect(s.lang.code, code);
      await pump(tester);
      expect(tester.takeException(), isNull);
      for (final label in [
        s.sendTo,
        s.sendFiles,
        s.sendTextButton,
        s.deviceName,
        s.saveTo,
        s.change,
        s.showInFinder,
        s.whenFilesArrive,
        s.saveAutomatically,
        s.askMeFirst,
        s.afterSaved,
        s.justNotify,
        s.showThemInFinder,
        s.startAtLogin,
        s.language,
        s.yourCode,
        s.changeCode,
        s.codeNote,
        s.ready,
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      app.set(problem: s.macNotFindable, hint: s.notificationsOff);
      await tester.pump();
      expect(tester.takeException(), isNull);
      app.set();
      send.set(
        lastSent: (s.notFoundVpn('W' * 30), DateTime(2026, 11, 29, 14, 30)),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      // The whole of the longest status is on screen, not cut off.
      final status = tester.widget<Text>(find.text(s.notFoundVpn('W' * 30)));
      final shown = tester.renderObject<RenderParagraph>(
        find.text(s.notFoundVpn('W' * 30)),
      );
      expect(shown.didExceedMaxLines, isFalse, reason: '${status.maxLines}');
    });
  }

  testWidgets('the language can be changed in the window', (tester) async {
    await pump(tester);
    await tester.tap(find.text('System default'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Srpski').last);
    await tester.pumpAndSettle();
    expect(app.calls, ['setLanguage sr']);
    expect(find.text('Pošalji na'), findsOneWidget);
  });

  testWidgets('the name field shows the name and saves on submit', (
    tester,
  ) async {
    await pump(tester);
    expect(find.widgetWithText(TextField, "Eugene's MacBook Pro"), findsOne);
    await tester.enterText(find.byType(TextField), 'Work Mac');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(app.calls, ['setName Work Mac']);
  });

  testWidgets('the name field saves on losing focus, and not when '
      'unchanged', (tester) async {
    await pump(tester);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect(app.calls, isEmpty, reason: 'nothing changed');

    await tester.enterText(find.byType(TextField), 'Desk');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect(app.calls, ['setName Desk']);
  });

  testWidgets('the code is in the window, with a way to change it', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Your code'), findsOneWidget);
    expect(find.text('483 920'), findsOneWidget);
    await tester.ensureVisible(find.text('Change code…'));
    await tester.tap(find.text('Change code…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '654321');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(app.calls, ['setCode 654321']);
  });

  testWidgets('a new device asks about the code first: nothing else is in '
      'the window until it is chosen, then a search starts', (tester) async {
    app.current = app.current.copyWith(codeChosen: false);
    await pump(tester);
    expect(find.text('Create a new code'), findsOneWidget);
    expect(find.text('Send files…'), findsNothing);
    expect(find.text('Your code'), findsNothing);
    await tester.tap(find.text('Create a new code'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Create a new code'), findsNothing);
    expect(find.text('Send files…'), findsOneWidget);
    expect(send.calls, contains('search'));
  });

  testWidgets('with a device already chosen, choosing the code starts no '
      'search', (tester) async {
    app.current = app.current.copyWith(codeChosen: false, target: phone);
    await pump(tester);
    await tester.tap(find.text('I have a code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '654321');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(send.calls, isNot(contains('search')));
  });
}
