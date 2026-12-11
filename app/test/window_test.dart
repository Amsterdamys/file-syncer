import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/settings_parts.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/text.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/widgets.dart';
import 'package:screensync/src/window.dart';

import 'fakes.dart';

const phone = SavedDevice(id: 'p1', name: 'Pixel 8');
const notificationsOff =
    'Notifications are off. Turn them on in System Settings › Notifications.';
const notFindable =
    "Other devices can't find this Mac. Allow File Syncer under "
    'System Settings › Privacy & Security › Local Network.';

/// The window's usual size and its smallest one.
const usual = Size(460, 760);
const smallest = Size(460, 720);

void main() {
  late FakeApp app;
  late FakeSend send;

  DesktopWindow window() =>
      DesktopWindow(app: app, send: send, home: '/Users/me');

  void sized(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// The window as the app shows it: it is the whole page, drawn for a
  /// computer.
  Future<void> pump(
    WidgetTester tester, {
    Size size = usual,
    Brightness brightness = Brightness.light,
  }) async {
    sized(tester, size);
    await tester.pumpWidget(
      Device(
        phone: false,
        child: MaterialApp(theme: appTheme(brightness), home: window()),
      ),
    );
  }

  /// The window in the app's own frame, which follows the language.
  Future<void> pumpLocalized(WidgetTester tester, {Size size = usual}) async {
    sized(tester, size);
    await tester.pumpWidget(
      LocalizedApp(app: app, phone: false, home: window()),
    );
  }

  /// Scrolls to what [finder] finds, then clicks it.
  Future<void> click(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
  }

  /// Clicks what the select named [label] shows, then picks [option] from
  /// what it offers.
  Future<void> choose<T>(
    WidgetTester tester,
    String label,
    String option,
  ) async {
    final select = find.widgetWithText(DeskSelect<T>, label);
    final shown = tester.widget<DeskSelect<T>>(select);
    await click(
      tester,
      find.descendant(
        of: select,
        matching: find.text(shown.options[shown.value]!),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  /// [text] inside the group of settings headed [title].
  Finder inGroup(String title, String text) => find.descendant(
    of: find.widgetWithText(DeskGroup, title.toUpperCase()),
    matching: find.text(text),
  );

  ActionTile action(WidgetTester tester, String label) =>
      tester.widget<ActionTile>(find.widgetWithText(ActionTile, label));

  StatusView status(WidgetTester tester) =>
      tester.widget<StatusView>(find.byType(StatusView));

  setUp(() {
    app = FakeApp();
    app.current = app.current.copyWith(name: 'MacBook Pro');
    send = FakeSend(app);
  });

  group('what the window holds', () {
    testWidgets('from top to bottom: where to send, the two actions, the '
        'three groups with their rows, the status', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      final labels = [
        'SEND TO',
        'Send file',
        'THIS MAC',
        'Device name',
        'Your code',
        'RECEIVING',
        'Save files to',
        '~/Documents/phone-screenshots',
        'Show in Finder',
        'When files arrive',
        'After saving',
        'GENERAL',
        'Start at login',
        'Language',
        'Ready to send and receive.',
      ];
      var above = -1.0;
      for (final label in labels) {
        expect(find.text(label), findsOneWidget, reason: label);
        final top = tester.getTopLeft(find.text(label)).dy;
        expect(top, greaterThan(above), reason: '$label is below the last');
        above = top;
      }
      for (final value in [
        'Pixel 8',
        'Send text',
        'MacBook Pro',
        '483 920',
        'Save automatically',
        'Just notify me',
        'System default',
      ]) {
        expect(find.text(value), findsOneWidget, reason: value);
      }
      expect(tester.takeException(), isNull, reason: 'fits the window');
    });

    testWidgets('each row stands in its group', (tester) async {
      await pump(tester);
      expect(find.byType(DeskGroup), findsNWidgets(3));
      for (final (title, rows) in [
        ('This Mac', ['Device name', 'MacBook Pro', 'Your code', '483 920']),
        (
          'Receiving',
          [
            'Save files to',
            '~/Documents/phone-screenshots',
            'Show in Finder',
            'When files arrive',
            'After saving',
          ],
        ),
        ('General', ['Start at login', 'Language']),
      ]) {
        for (final row in rows) {
          expect(inGroup(title, row), findsOneWidget, reason: '$title: $row');
        }
      }
    });

    testWidgets('is laid out as drawn: 23 at the sides, the two actions side '
        'by side and alike, 19 above each group, the status at the foot', (
      tester,
    ) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      final panel = tester.getRect(find.byType(SendToButton));
      expect(panel.topLeft, const Offset(23, 22));
      expect(panel.right, 460 - 23);

      final file = tester.getRect(find.widgetWithText(ActionTile, 'Send file'));
      final text = tester.getRect(find.widgetWithText(ActionTile, 'Send text'));
      expect(file.top, panel.bottom + 9);
      expect(file.left, 23);
      expect(text.left, file.right + 8);
      expect(text.right, 460 - 23);
      expect(text.top, file.top);
      expect(text.size, file.size);

      var above = file.bottom;
      for (var i = 0; i < 3; i++) {
        final group = tester.getRect(find.byType(DeskGroup).at(i));
        expect(group.top, closeTo(above + 19, 0.01), reason: 'group $i');
        expect(group.left, 23);
        expect(group.right, 460 - 23);
        above = group.bottom;
      }

      final foot = tester.getRect(find.byType(StatusView));
      expect(foot.left, 0);
      expect(foot.right, 460);
      expect(foot.bottom, 760);
      expect(foot.top, greaterThanOrEqualTo(above));
    });

    for (final brightness in Brightness.values) {
      testWidgets('in the ${brightness.name} look it lays out without errors, '
          'on that look\'s paper', (tester) async {
        app.current = app.current.copyWith(target: phone);
        await pump(tester, size: smallest, brightness: brightness);
        app.set(problem: notFindable, hint: notificationsOff);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.byType(DeskGroup), findsNWidgets(3));
        expect(find.text(notFindable), findsOneWidget);
        expect(find.text(notificationsOff), findsOneWidget);
        final page = tester.widget<Material>(
          find
              .descendant(
                of: find.byType(DesktopWindow),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(
          page.color,
          brightness == Brightness.dark
              ? Palette.dark.paper
              : Palette.light.paper,
        );
      });
    }

    testWidgets('a much larger window lays out without errors', (tester) async {
      await pump(tester, size: const Size(1400, 900));
      app.set(
        lastReceived: ('3 files from Pixel 8', DateTime(2026, 11, 29, 14, 9)),
        hint: notificationsOff,
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('After saving'), findsOneWidget);
      expect(tester.getRect(find.byType(StatusView)).bottom, 900);
    });
  });

  group('coming back to the window', () {
    /// The user goes to another program and comes back.
    Future<void> leaveAndReturn(WidgetTester tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
    }

    testWidgets('each time, it looks for the devices again, without a '
        'word: the chosen one may have moved', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      expect(send.calls, isNot(contains('search')));
      final before = find.byType(Text).evaluate().length;
      await leaveAndReturn(tester);
      expect(send.calls.where((c) => c == 'search'), hasLength(1));
      expect(find.byType(Text).evaluate().length, before);
      await leaveAndReturn(tester);
      expect(send.calls.where((c) => c == 'search'), hasLength(2));
    });

    testWidgets('a window that was hidden and is shown again does too', (
      tester,
    ) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      final binding = tester.binding;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      expect(send.calls, isNot(contains('search')));
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(send.calls.where((c) => c == 'search'), hasLength(1));
    });

    testWidgets('before this Mac has its key, it starts no search', (
      tester,
    ) async {
      app.current = Settings(
        id: app.current.id,
        name: app.current.name,
        folder: app.current.folder,
      );
      await pump(tester);
      await leaveAndReturn(tester);
      expect(send.calls, isNot(contains('search')));
    });
  });

  group('sending', () {
    testWidgets('Send file and Send text are off without a target', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Choose a device'), findsOneWidget);
      expect(action(tester, 'Send file').onTap, isNull);
      expect(action(tester, 'Send text').onTap, isNull);
      await tester.tap(find.text('Send file'));
      await tester.tap(find.text('Send text'));
      await tester.pumpAndSettle();
      expect(app.fakeShell.calls, isEmpty);
      expect(send.calls, isEmpty);
      expect(find.byType(TextField), findsOneWidget, reason: 'no text box');
    });

    testWidgets('…and off while a send runs', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      expect(action(tester, 'Send file').onTap, isNotNull);
      expect(action(tester, 'Send text').onTap, isNotNull);
      send.set(running: true, sending: 'Sending 1 of 2…');
      await tester.pump();
      expect(action(tester, 'Send file').onTap, isNull);
      expect(action(tester, 'Send text').onTap, isNull);
      expect(find.text('Sending 1 of 2…'), findsOneWidget);
    });

    testWidgets('the two actions carry the design\'s signs', (tester) async {
      await pump(tester);
      expect(action(tester, 'Send file').symbol, Symbol.file);
      expect(action(tester, 'Send text').symbol, Symbol.text);
    });

    testWidgets('Send file lists what the file chooser returned', (
      tester,
    ) async {
      app.current = app.current.copyWith(target: phone);
      app.fakeShell.nextFiles = [
        PickedFile(File('/Users/me/a.pdf')),
        PickedFile(File('/Users/me/b.pdf')),
      ];
      await pump(tester);
      await tester.tap(find.text('Send file'));
      await tester.pump();
      expect(app.fakeShell.calls, ['chooseFiles']);
      // They are listed for the user to look at, not sent.
      expect(send.calls, ['prepare 2']);
      expect(send.prepared.map((f) => f.file.path), [
        '/Users/me/a.pdf',
        '/Users/me/b.pdf',
      ]);
    });

    testWidgets('the popup of a send comes up in the window', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      expect(find.byType(SendPopup), findsNothing);
      send.show(
        const SendView(
          targets: ['Pixel 8'],
          phase: SendPhase.choosing,
          files: [FileView(name: 'a.pdf', bytes: 1200000)],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SendPopup), findsOneWidget);
      expect(find.text('Send 1 file?'), findsOneWidget);
      expect(find.text('To Pixel 8'), findsWidgets);
      send.show(null);
      await tester.pumpAndSettle();
      expect(find.byType(SendPopup), findsNothing);
    });

    testWidgets('a tap on the status opens the popup of the send it is '
        'about', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      send.set(running: true, sending: 'Sending 1 of 3…');
      await tester.pump();
      await tester.tap(find.text('Sending 1 of 3…'));
      expect(send.calls, ['showCurrent']);
    });

    testWidgets('Send file cancelled sends nothing', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      await tester.tap(find.text('Send file'));
      await tester.pump();
      expect(app.fakeShell.calls, ['chooseFiles']);
      expect(send.calls, isEmpty);
    });

    testWidgets('Send text says where the text goes, and opens with the text '
        'that was not sent', (tester) async {
      app.current = app.current.copyWith(target: phone);
      send.unsent = 'Buy milk';
      await pump(tester);
      await tester.tap(find.text('Send text'));
      await tester.pumpAndSettle();
      expect(find.text('To Pixel 8'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Buy milk'), findsOneWidget);
    });

    testWidgets('Send text names every chosen device', (tester) async {
      app.current = app.current.copyWith(
        targets: [
          phone,
          const SavedDevice(id: 'pc2', name: 'PC'),
        ],
      );
      await pump(tester);
      await tester.tap(find.text('Send text'));
      await tester.pumpAndSettle();
      expect(find.text('To Pixel 8 and PC'), findsOneWidget);
    });

    testWidgets('Send text sends the typed text', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      await tester.tap(find.text('Send text'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Buy milk');
      await tester.pump();
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(send.calls, ['sendText']);
      expect(send.sentText, 'Buy milk');
      expect(send.sentDraft, '');
    });

    testWidgets('Send text says what the box showed when it was opened', (
      tester,
    ) async {
      app.current = app.current.copyWith(target: phone);
      send.unsent = 'Buy milk';
      await pump(tester);
      await tester.tap(find.text('Send text'));
      await tester.pumpAndSettle();
      send.unsent = 'came back meanwhile';
      await tester.enterText(find.byType(TextField).last, 'Buy milk and bread');
      await tester.pump();
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(send.sentText, 'Buy milk and bread');
      expect(send.sentDraft, 'Buy milk');
    });

    testWidgets('Send text cancelled sends nothing', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      await tester.tap(find.text('Send text'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(send.calls, isEmpty);
    });
  });

  group('this Mac', () {
    testWidgets('the name field shows the name and saves on submit', (
      tester,
    ) async {
      await pump(tester);
      expect(find.widgetWithText(TextField, 'MacBook Pro'), findsOne);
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

    testWidgets('the code is in the window, in two halves, with a way to '
        'change it', (tester) async {
      await pump(tester);
      expect(inGroup('This Mac', 'Your code'), findsOneWidget);
      expect(inGroup('This Mac', '483 920'), findsOneWidget);
      await click(tester, inGroup('This Mac', 'Change'));
      await tester.pumpAndSettle();
      expect(find.text('Change device code'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '654321');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(app.calls, ['setCode 654321']);
      expect(inGroup('This Mac', '654 321'), findsOneWidget);
    });

    testWidgets('leaving the code box changes nothing', (tester) async {
      await pump(tester);
      await click(tester, inGroup('This Mac', 'Change'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(app.calls, isEmpty);
      expect(find.text('483 920'), findsOneWidget);
    });
  });

  group('receiving', () {
    testWidgets('a folder outside the home folder is shown in full', (
      tester,
    ) async {
      app.current = app.current.copyWith(folder: '/Volumes/Big Disk/shots');
      await pump(tester);
      expect(find.text('/Volumes/Big Disk/shots'), findsOneWidget);
    });

    testWidgets('the home folder itself is "~", and a folder that only '
        'starts like it is shown in full', (tester) async {
      app.current = app.current.copyWith(folder: '/Users/me');
      await pump(tester);
      expect(inGroup('Receiving', '~'), findsOneWidget);
      app.current = app.current.copyWith(folder: '/Users/media/shots');
      app.set();
      await tester.pump();
      expect(find.text('/Users/media/shots'), findsOneWidget);
    });

    testWidgets('a long folder goes on in the next line instead of being '
        'cut', (tester) async {
      app.current = app.current.copyWith(
        folder: '/Users/me/${'long-folder-name/' * 8}',
      );
      await pump(tester);
      final path = find.text('~/${'long-folder-name/' * 8}');
      expect(path, findsOneWidget);
      final shown = tester.renderObject<RenderParagraph>(path);
      expect(shown.didExceedMaxLines, isFalse);
      expect(shown.size.height, greaterThan(12 * 1.45 * 2 - 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the folder: what it is for with Change at the end of the '
        'line, the path under it, Show in Finder under the path', (
      tester,
    ) async {
      await pump(tester);
      final group = tester.getRect(find.widgetWithText(DeskGroup, 'RECEIVING'));
      final title = tester.getRect(find.text('Save files to'));
      final change = tester.getRect(inGroup('Receiving', 'Change'));
      final path = tester.getRect(find.text('~/Documents/phone-screenshots'));
      final show = tester.getRect(find.text('Show in Finder'));
      // The frame's line and the room inside it.
      const inset = 1 + 13;
      expect(title.left, group.left + inset);
      expect(change.right, group.right - inset);
      expect(change.center.dy, closeTo(title.center.dy, 1));
      expect(path.top, greaterThan(title.bottom));
      expect(path.left, greaterThan(title.left), reason: 'after its icon');
      expect(show.top, greaterThan(path.bottom));
      expect(show.left, title.left);
      expect(
        tester.getRect(find.text('When files arrive')).top,
        greaterThan(show.bottom),
      );
    });

    testWidgets('Change calls chooseFolder and the new folder appears', (
      tester,
    ) async {
      await pump(tester);
      app.nextFolder = '/Users/me/Pictures/From phone';
      await click(tester, inGroup('Receiving', 'Change'));
      await tester.pump();
      expect(app.calls, ['chooseFolder']);
      expect(find.text('~/Pictures/From phone'), findsOneWidget);
    });

    testWidgets('Show in Finder calls showFolder', (tester) async {
      await pump(tester);
      await click(tester, find.text('Show in Finder'));
      expect(app.calls, ['showFolder']);
    });

    testWidgets(
      'Save automatically is chosen by default; Ask me first sets it',
      (tester) async {
        await pump(tester);
        expect(find.text('Save automatically'), findsOneWidget);
        expect(find.text('Ask me first'), findsNothing);
        await choose<bool>(tester, 'When files arrive', 'Ask me first');
        expect(app.calls, ['setAskFirst true']);
        expect(find.text('Ask me first'), findsOneWidget);
        expect(find.text('Save automatically'), findsNothing);
        await choose<bool>(tester, 'When files arrive', 'Save automatically');
        expect(app.calls.last, 'setAskFirst false');
      },
    );

    testWidgets(
      'after saving: Just notify me by default; Show in Finder sets it',
      (tester) async {
        await pump(tester);
        final select = find.widgetWithText(DeskSelect<bool>, 'After saving');
        Finder shows(String words) =>
            find.descendant(of: select, matching: find.text(words));
        expect(shows('Just notify me'), findsOneWidget);
        expect(shows('Show in Finder'), findsNothing);
        await choose<bool>(tester, 'After saving', 'Show in Finder');
        expect(app.calls, ['setShowOnReceive true']);
        expect(shows('Show in Finder'), findsOneWidget);
        await choose<bool>(tester, 'After saving', 'Just notify me');
        expect(app.calls.last, 'setShowOnReceive false');
        expect(shows('Just notify me'), findsOneWidget);
      },
    );
  });

  group('general', () {
    testWidgets('the Start at login switch calls setStartAtLogin', (
      tester,
    ) async {
      await pump(tester);
      DeskSwitch toggle() => tester.widget<DeskSwitch>(find.byType(DeskSwitch));
      expect(toggle().value, isTrue);
      await click(tester, find.text('Start at login'));
      await tester.pump();
      expect(app.calls, ['setStartAtLogin false']);
      expect(toggle().value, isFalse);
    });

    testWidgets('the language can be changed in the window', (tester) async {
      await pumpLocalized(tester);
      await choose<String>(tester, 'Language', 'Srpski');
      expect(app.calls, ['setLanguage sr']);
      expect(find.text('POŠALJI NA'), findsOneWidget);
      expect(inGroup('Opšte', 'Srpski'), findsOneWidget);
      await choose<String>(tester, 'Jezik', 'Kao u sistemu');
      expect(app.calls.last, 'setLanguage null');
      expect(find.text('SEND TO'), findsOneWidget);
    });
  });

  group('the status', () {
    const far = Transfer(
      done: 4200000000,
      total: 10000000000,
      speed: 31000000,
      left: Duration(minutes: 3, seconds: 10),
    );

    testWidgets('while a send runs it shows how far it is, and Cancel stops '
        'the send', (tester) async {
      await pump(tester);
      expect(find.text('Cancel'), findsNothing);
      expect(status(tester).fraction, isNull);

      send.shownProgress = far;
      send.set(running: true, sending: 'Sending 1 of 1…');
      await tester.pump();
      expect(status(tester).fraction, 0.42);
      expect(
        find.text('42% · 4.2 GB of 10.0 GB · 31.0 MB/s · about 4 min left'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      expect(send.calls, contains('cancel'));
      expect(app.calls, isNot(contains('cancelReceiving')));
    });

    testWidgets('a send can be stopped before there is anything to '
        'measure', (tester) async {
      await pump(tester);
      send.set(running: true, sending: 'Looking for Pixel 8…');
      await tester.pump();
      expect(status(tester).fraction, isNull);
      expect(status(tester).detail, isNull);
      await tester.tap(find.text('Cancel'));
      expect(send.calls, contains('cancel'));
    });

    testWidgets('while files arrive it shows how far they are, and Cancel '
        'stops them', (tester) async {
      await pump(tester);
      app.arriving = const Transfer(done: 1000000000, total: 4000000000);
      app.set(receiving: 'Receiving file 1 of 2…');
      await tester.pump();
      expect(status(tester).fraction, 0.25);
      expect(find.text('25% · 1.0 GB of 4.0 GB'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      expect(app.calls, contains('cancelReceiving'));
      expect(send.calls, isNot(contains('cancel')));
    });

    testWidgets('when it is over the bar and Cancel are gone', (tester) async {
      await pump(tester);
      send.shownProgress = far;
      send.set(running: true, sending: 'Sending 1 of 1…');
      await tester.pump();
      send.shownProgress = null;
      send.set(
        running: false,
        lastSent: ('Cancelled. Nothing was sent.', DateTime(2026, 12, 2, 10)),
        lastSentOk: false,
      );
      await tester.pump();
      expect(find.text('Cancelled. Nothing was sent.'), findsOneWidget);
      expect(find.text('Cancel'), findsNothing);
      expect(find.byType(TransferBar), findsNothing);
    });

    testWidgets('in Russian: the numbers and the button', (tester) async {
      app.current = app.current.copyWith(language: 'ru');
      await pump(tester);
      app.arriving = const Transfer(done: 1000000000, total: 4000000000);
      app.set(receiving: app.strings.receiving(1, 2));
      await tester.pump();
      expect(find.text('25% · 1,0 ГБ из 4,0 ГБ'), findsOneWidget);
      expect(find.text('Отмена'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('is the one line for both directions, and its sign follows '
        'the kind of news', (tester) async {
      await pump(tester);
      expect(status(tester).label, 'Transfer status');
      expect(find.text('Choose a device to start sending.'), findsOneWidget);
      expect(status(tester).tone, Tone.hint);

      app.current = app.current.copyWith(target: phone);
      app.set();
      await tester.pump();
      expect(find.text('Ready to send and receive.'), findsOneWidget);
      expect(status(tester).tone, Tone.ready);

      app.set(receiving: 'Receiving file 2 of 5…');
      await tester.pump();
      expect(find.text('Receiving file 2 of 5…'), findsOneWidget);
      expect(find.text('Ready to send and receive.'), findsNothing);
      expect(status(tester).tone, Tone.receiving);

      app.set(
        lastReceived: ('3 files from Pixel 8', DateTime(2026, 11, 29, 14, 9)),
      );
      await tester.pump();
      expect(
        find.text('Last received: 3 files from Pixel 8, today at 14:09.'),
        findsOneWidget,
      );
      expect(status(tester).tone, Tone.done);

      send.set(running: true, sending: 'Sending 1 of 4…');
      await tester.pump();
      expect(find.text('Sending 1 of 4…'), findsOneWidget);
      expect(status(tester).tone, Tone.sending);

      send.set(
        running: false,
        lastSent: ('Sent 4 to Pixel 8.', DateTime(2026, 11, 29, 14, 30)),
      );
      await tester.pump();
      expect(find.text('Sent 4 to Pixel 8.'), findsOneWidget, reason: 'newer');
      expect(status(tester).tone, Tone.done);

      send.set(
        lastSent: ('No answer from Pixel 8.', DateTime(2026, 11, 29, 14, 40)),
        lastSentOk: false,
      );
      await tester.pump();
      expect(find.text('No answer from Pixel 8.'), findsOneWidget);
      expect(status(tester).tone, Tone.warn);

      app.set(
        problem: 'Port 8765 is in use. Quit the other copy of File Syncer.',
      );
      await tester.pump();
      expect(find.textContaining('Port 8765 is in use'), findsOneWidget);
      expect(find.text('No answer from Pixel 8.'), findsNothing);
      expect(status(tester).tone, Tone.warn);
    });

    testWidgets('the hint follows the controller, and stands under the '
        'status', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester);
      expect(status(tester).warning, isNull);
      app.set(hint: notificationsOff);
      await tester.pump();
      expect(status(tester).warning, notificationsOff);
      expect(
        tester.getRect(find.text(notificationsOff)).top,
        greaterThanOrEqualTo(
          tester.getRect(find.text('Ready to send and receive.')).bottom,
        ),
      );
      expect(tester.takeException(), isNull, reason: 'still fits the window');
      app.set();
      await tester.pump();
      expect(find.text(notificationsOff), findsNothing);
    });

    testWidgets('stays at the foot while the settings scroll', (tester) async {
      app.current = app.current.copyWith(target: phone);
      await pump(tester, size: const Size(460, 420));
      final before = tester.getRect(find.byType(StatusView));
      expect(before.bottom, 420);
      await tester.ensureVisible(find.text('Language'));
      await tester.pump();
      expect(tester.getRect(find.byType(StatusView)), before);
      expect(
        tester.getRect(find.text('Language')).bottom,
        lessThanOrEqualTo(before.top),
      );
      expect(tester.takeException(), isNull);
    });
  });

  for (final code in ['en', 'ru', 'sr']) {
    testWidgets('in "$code" the window is in that language, and at its '
        'smallest its longest lines fit with the status in sight', (
      tester,
    ) async {
      app.current = app.current.copyWith(
        language: code,
        name: 'W' * 30,
        target: SavedDevice(id: 'p1', name: 'W' * 30),
        folder: '/Users/me/${'long-folder-name/' * 8}',
      );
      final s = app.strings;
      expect(s.lang.code, code);
      await pumpLocalized(tester, size: smallest);
      expect(tester.takeException(), isNull);
      for (final label in [
        s.sendTo.toUpperCase(),
        s.sendFiles,
        s.sendTextButton,
        s.thisComputer.toUpperCase(),
        s.deviceName,
        s.yourCode,
        s.receivingGroup.toUpperCase(),
        s.saveTo,
        s.showInFinder,
        s.whenFilesArrive,
        s.saveAutomatically,
        s.afterSaved,
        s.justNotify,
        s.general.toUpperCase(),
        s.startAtLogin,
        s.language,
        s.languageName,
        s.ready,
      ]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text(s.change), findsNWidgets(2), reason: 'code and folder');
      expect(status(tester).label, s.transferStatus);

      // The two actions stay alike however their words fall.
      expect(
        tester.getSize(find.widgetWithText(ActionTile, s.sendTextButton)),
        tester.getSize(find.widgetWithText(ActionTile, s.sendFiles)),
      );
      // The code is never broken in two.
      expect(
        tester.getSize(find.text('483 920')).height,
        lessThan(13 * 1.4 * 2 - 1),
      );

      /// Both lines of the foot are whole and on the screen.
      void inSight(String line, String warning) {
        final foot = tester.getRect(find.byType(StatusView));
        expect(foot.bottom, smallest.height);
        expect(foot.top, greaterThan(0));
        for (final words in [line, warning]) {
          final shown = tester.renderObject<RenderParagraph>(find.text(words));
          expect(shown.didExceedMaxLines, isFalse, reason: words);
          final at = tester.getRect(find.text(words));
          expect(at.top, greaterThanOrEqualTo(foot.top), reason: words);
          expect(at.bottom, lessThanOrEqualTo(foot.bottom), reason: words);
        }
      }

      app.set(problem: s.computerNotFindable, hint: s.notificationsOff);
      await tester.pump();
      expect(tester.takeException(), isNull);
      inSight(s.computerNotFindable, s.notificationsOff);

      final longest = s.notFoundVpn('W' * 30);
      app.set(hint: s.notificationsOff);
      send.set(
        lastSent: (longest, DateTime(2026, 11, 29, 14, 30)),
        lastSentOk: false,
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      inSight(longest, s.notificationsOff);
      expect(status(tester).tone, Tone.warn);

      // The settings above scroll to make the room.
      await tester.ensureVisible(find.text(s.language));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.text(s.language)).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(StatusView)).top),
      );
      inSight(longest, s.notificationsOff);
    });
  }

  group('a new device', () {
    testWidgets('asks about the code first: nothing else is in the window '
        'until it is chosen, then a search starts', (tester) async {
      app.current = app.current.copyWith(codeChosen: false);
      await pump(tester);
      expect(find.text('Create a new code'), findsOneWidget);
      expect(find.text('Send file'), findsNothing);
      expect(find.text('Your code'), findsNothing);
      expect(find.byType(StatusView), findsNothing);
      expect(
        tester.getSize(find.byType(CodeSetup)),
        usual,
        reason: 'the whole window is its',
      );
      await tester.tap(find.text('Create a new code'));
      await tester.pumpAndSettle();
      expect(find.text('483 920'), findsOneWidget);
      expect(send.calls, isEmpty, reason: 'not chosen yet');
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Create a new code'), findsNothing);
      expect(find.text('Send file'), findsOneWidget);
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
      expect(app.calls, ['setCode 654321']);
      expect(find.text('Send file'), findsOneWidget);
      expect(send.calls, isNot(contains('search')));
    });

    for (final brightness in Brightness.values) {
      testWidgets('its first screen fits the smallest window in the '
          '${brightness.name} look', (tester) async {
        app.current = app.current.copyWith(codeChosen: false);
        await pump(tester, size: smallest, brightness: brightness);
        expect(tester.takeException(), isNull);
        expect(find.text('Connect your devices'), findsOneWidget);
      });
    }
  });

  group('on Windows', () {
    late int quits;
    const home = r'C:\Users\me';

    DesktopWindow pc() => DesktopWindow(
      app: app,
      send: send,
      home: home,
      windows: true,
      onQuit: () => quits++,
    );

    Future<void> pumpPc(WidgetTester tester, {Size size = usual}) async {
      sized(tester, size);
      await tester.pumpWidget(LocalizedApp(app: app, phone: false, home: pc()));
    }

    setUp(() {
      quits = 0;
      app = FakeApp(windows: true);
      app.current = app.current.copyWith(
        name: 'SAMPLE-PC',
        folder: '$home\\Downloads\\File Syncer',
      );
      send = FakeSend(app);
    });

    testWidgets('the window names the PC and Explorer, and shows the folder '
        'as Explorer would call it', (tester) async {
      await pumpPc(tester);
      expect(find.text('THIS PC'), findsOneWidget);
      expect(find.text('Show in Explorer'), findsOneWidget);
      expect(find.text(r'Downloads\File Syncer'), findsOneWidget);
      expect(inGroup('Receiving', 'Do nothing'), findsOneWidget);
      expect(find.textContaining('Mac'), findsNothing);
      expect(find.textContaining('Finder'), findsNothing);
    });

    testWidgets('a folder outside the user\'s own is shown whole', (
      tester,
    ) async {
      app.current = app.current.copyWith(folder: r'D:\Films');
      await pumpPc(tester);
      expect(find.text(r'D:\Films'), findsOneWidget);
    });

    testWidgets('the last row of General says that closing keeps the app '
        'running, with Quit beside it; Quit quits', (tester) async {
      await pumpPc(tester);
      expect(
        inGroup('General', 'Closing the window keeps the app running'),
        findsOneWidget,
      );
      final quit = inGroup('General', 'Quit');
      expect(
        tester.getTopLeft(quit).dy,
        greaterThan(tester.getTopLeft(find.text('Language')).dy),
      );
      await click(tester, quit);
      await tester.pump();
      expect(quits, 1);
    });

    testWidgets('the sentence beside Quit takes all the room Quit leaves, '
        'not just half the row', (tester) async {
      await pumpPc(tester);
      final words = tester.getRect(
        find.text('Closing the window keeps the app running'),
      );
      final button = tester.getRect(inGroup('General', 'Quit'));
      final row = tester.getRect(
        find.ancestor(of: find.text('Quit'), matching: find.byType(DeskRow)),
      );
      expect(words.width, greaterThan(row.width * 0.7));
      expect(button.left - words.right, greaterThanOrEqualTo(12));
    });

    for (final code in ['en', 'ru', 'sr']) {
      testWidgets('in "$code" the smallest window still lays out, with the '
          'row of Quit whole', (tester) async {
        app.current = app.current.copyWith(language: code);
        final s = app.strings;
        await pumpPc(tester, size: smallest);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text(s.quit));
        await tester.pump();
        expect(tester.takeException(), isNull);
        final row = tester.getRect(
          find.ancestor(
            of: find.text(s.keepsRunning),
            matching: find.byType(DeskRow),
          ),
        );
        final words = tester.getRect(find.text(s.keepsRunning));
        final button = tester.getRect(find.text(s.quit));
        expect(words.right, lessThanOrEqualTo(button.left));
        expect(button.right, lessThanOrEqualTo(row.right));
        expect(
          tester
              .renderObject<RenderParagraph>(find.text(s.keepsRunning))
              .didExceedMaxLines,
          isFalse,
        );
      });
    }

    testWidgets('the code is in a type Windows has', (tester) async {
      await pumpPc(tester);
      final code = tester.widget<Text>(find.text('483 920'));
      expect(code.style!.fontFamilyFallback, contains('Consolas'));
    });
  });

  testWidgets('on a Mac the window has no Quit: the menu bar has it', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Quit'), findsNothing);
    expect(find.text('Closing the window keeps the app running'), findsNothing);
  });

  group('sends that wait for their device', () {
    const waiting = Waiting(
      targets: ['Pixel 8'],
      count: 2,
      left: Duration(minutes: 9),
    );
    const line = 'Waiting for Pixel 8. Open File Syncer there.';

    setUp(() => app.current = app.current.copyWith(target: phone));

    testWidgets('the status says whom they wait for and for how long, and '
        'Cancel gives them up', (tester) async {
      await pump(tester);
      send.waits = waiting;
      send.set();
      await tester.pump();
      expect(find.text(line), findsOneWidget);
      expect(find.text('2 sends · about 9 min left'), findsOneWidget);
      expect(status(tester).tone, Tone.waiting);
      expect(find.byType(TransferBar), findsNothing);
      await tester.tap(find.text('Cancel'));
      expect(send.calls, contains('cancelWaiting'));
      expect(send.calls, isNot(contains('cancel')));
    });

    testWidgets('more can be sent meanwhile, also to another device', (
      tester,
    ) async {
      await pump(tester);
      send.waits = waiting;
      send.set();
      await tester.pump();
      expect(action(tester, 'Send file').onTap, isNotNull);
      expect(action(tester, 'Send text').onTap, isNotNull);
      expect(
        tester.widget<TargetPanel>(find.byType(TargetPanel)).onTap,
        isNotNull,
      );
    });

    testWidgets('what did not go meanwhile stands under the waiting', (
      tester,
    ) async {
      await pump(tester);
      send.waits = Waiting(
        targets: const ['Pixel 8'],
        count: 1,
        left: const Duration(minutes: 6),
        since: DateTime(2026, 12, 3, 10),
      );
      send.set(
        lastSent: (
          'Sent 0 of 2. The connection was lost.',
          DateTime(2026, 12, 3, 10, 4),
        ),
        lastSentOk: false,
      );
      await tester.pump();
      expect(find.text(line), findsOneWidget);
      expect(
        find.text('Sent 0 of 2. The connection was lost.'),
        findsOneWidget,
      );
      expect(status(tester).also, 'Sent 0 of 2. The connection was lost.');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a send in front is said first, with its own Cancel', (
      tester,
    ) async {
      await pump(tester);
      send.waits = waiting;
      send.set(running: true, sending: 'Sending 1 of 1…');
      await tester.pump();
      expect(find.text('Sending 1 of 1…'), findsOneWidget);
      expect(find.text(line), findsNothing);
      await tester.tap(find.text('Cancel'));
      expect(send.calls, contains('cancel'));
      expect(send.calls, isNot(contains('cancelWaiting')));
    });
  });
}
