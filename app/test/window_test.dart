import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/login_item.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/window.dart';

import 'fakes.dart';

/// A controller that only remembers what the window asked of it.
class FakeController extends AppController {
  FakeController()
    : super(
        store: SettingsStore(
          File('/nowhere/settings.json'),
          defaultFolder: '/Users/me/Documents/phone-screenshots',
          defaultName: () async => 'Mac',
        ),
        shell: FakeShell(),
        announcer: FakeAnnouncer(),
        loginItem: LoginItem(
          launchAgentsDir: Directory('/nowhere'),
          appPath: '/nowhere.app',
        ),
        token: 't0k',
      );

  Settings current = const Settings(
    id: 'mac1',
    name: "Eugene's MacBook Pro",
    folder: '/Users/me/Documents/phone-screenshots',
  );
  String line = 'Ready.';
  String? note;
  String? nextFolder;
  final calls = <String>[];

  @override
  Settings get settings => current;

  @override
  String get status => line;

  @override
  String? get hint => note;

  void set({String? status, String? hint}) {
    line = status ?? line;
    note = hint;
    notifyListeners();
  }

  @override
  Future<void> chooseFolder() async {
    calls.add('chooseFolder');
    if (nextFolder != null) current = current.copyWith(folder: nextFolder);
    notifyListeners();
  }

  @override
  Future<void> setAskFirst(bool value) async {
    calls.add('setAskFirst $value');
    current = current.copyWith(askFirst: value);
    notifyListeners();
  }

  @override
  Future<void> setStartAtLogin(bool value) async {
    calls.add('setStartAtLogin $value');
    current = current.copyWith(startAtLogin: value);
    notifyListeners();
  }

  @override
  Future<void> setShowOnReceive(bool value) async {
    calls.add('setShowOnReceive $value');
    current = current.copyWith(showOnReceive: value);
    notifyListeners();
  }

  @override
  Future<void> showFolder() async => calls.add('showFolder');

  @override
  Future<void> setName(String raw) async {
    calls.add('setName $raw');
    current = current.copyWith(name: raw);
    notifyListeners();
  }
}

void main() {
  late FakeController controller;

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(460, 570),
  }) async {
    // By default the real window's smallest content size.
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsWindow(controller: controller, home: '/Users/me'),
      ),
    );
  }

  bool selected(WidgetTester tester, String label) =>
      tester
          .widget<RadioListTile<bool>>(
            find.widgetWithText(RadioListTile<bool>, label),
          )
          .value ==
      controller.settings.askFirst;

  bool afterSelected(WidgetTester tester, String label) =>
      tester
          .widget<RadioListTile<bool>>(
            find.widgetWithText(RadioListTile<bool>, label),
          )
          .value ==
      controller.settings.showOnReceive;

  setUp(() => controller = FakeController());

  testWidgets(
    'shows the folder with ~, both modes, Start at login, the status',
    (tester) async {
      await pump(tester);
      expect(find.text('Save to'), findsOneWidget);
      expect(find.text('~/Documents/phone-screenshots'), findsOneWidget);
      expect(find.text('Change…'), findsOneWidget);
      expect(find.text('Show in Finder'), findsOneWidget);
      expect(find.text('When the phone sends screenshots'), findsOneWidget);
      expect(find.text('Save automatically'), findsOneWidget);
      expect(find.text('Ask me first'), findsOneWidget);
      expect(find.text('Start at login'), findsOneWidget);
      expect(find.text('Ready.'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'fits the window');
    },
  );

  testWidgets('a folder outside the home folder is shown in full', (
    tester,
  ) async {
    controller.current = const Settings(folder: '/Volumes/Big Disk/shots');
    await pump(tester);
    expect(find.text('/Volumes/Big Disk/shots'), findsOneWidget);
  });

  testWidgets(
    'Save automatically is selected by default; Ask me first sets it',
    (tester) async {
      await pump(tester);
      expect(selected(tester, 'Save automatically'), isTrue);
      expect(selected(tester, 'Ask me first'), isFalse);
      await tester.tap(find.text('Ask me first'));
      await tester.pump();
      expect(controller.calls, ['setAskFirst true']);
      expect(selected(tester, 'Ask me first'), isTrue);
      await tester.tap(find.text('Save automatically'));
      await tester.pump();
      expect(controller.calls.last, 'setAskFirst false');
    },
  );

  testWidgets(
    'after saving: Just notify me by default; Show them in Finder sets it',
    (tester) async {
      await pump(tester);
      expect(find.text('After screenshots are saved'), findsOneWidget);
      expect(afterSelected(tester, 'Just notify me'), isTrue);
      expect(afterSelected(tester, 'Show them in Finder'), isFalse);
      await tester.tap(find.text('Show them in Finder'));
      await tester.pump();
      expect(controller.calls, ['setShowOnReceive true']);
      expect(afterSelected(tester, 'Show them in Finder'), isTrue);
      await tester.tap(find.text('Just notify me'));
      await tester.pump();
      expect(controller.calls.last, 'setShowOnReceive false');
    },
  );

  testWidgets('a much larger window lays out without errors', (tester) async {
    await pump(tester, size: const Size(1400, 900));
    controller.set(
      status: 'Ready. Last received: 3 screenshots, today 14:09',
      hint:
          'Notifications are off. Turn them on in System Settings › '
          'Notifications.',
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
    expect(controller.calls, ['setStartAtLogin false']);
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isFalse,
    );
  });

  testWidgets('Change… calls chooseFolder and the new folder appears', (
    tester,
  ) async {
    await pump(tester);
    controller.nextFolder = '/Users/me/Pictures/From phone';
    await tester.tap(find.text('Change…'));
    await tester.pump();
    expect(controller.calls, ['chooseFolder']);
    expect(find.text('~/Pictures/From phone'), findsOneWidget);
  });

  testWidgets('Show in Finder calls showFolder', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Show in Finder'));
    expect(controller.calls, ['showFolder']);
  });

  testWidgets('the status line and the hint follow the controller', (
    tester,
  ) async {
    await pump(tester);
    controller.set(status: 'Receiving 2 of 5…');
    await tester.pump();
    expect(find.text('Receiving 2 of 5…'), findsOneWidget);
    expect(find.text('Ready.'), findsNothing);
    controller.set(
      status: 'Ready. Last received: 3 screenshots, today 14:09',
      hint:
          'Notifications are off. Turn them on in System Settings › '
          'Notifications.',
    );
    await tester.pump();
    expect(find.textContaining('Notifications are off'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'still fits the window');
  });

  testWidgets('the longest status still fits the window', (tester) async {
    await pump(tester);
    controller.set(
      status:
          "The phone can't find this Mac. Allow File Syncer under "
          'System Settings › Privacy & Security › Local Network.',
      hint:
          'Notifications are off. Turn them on in System Settings › '
          'Notifications.',
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the name field shows the name and saves on submit', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text("This device's name"), findsOneWidget);
    expect(find.widgetWithText(TextField, "Eugene's MacBook Pro"), findsOne);
    await tester.enterText(find.byType(TextField), 'Work Mac');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(controller.calls, ['setName Work Mac']);
  });

  testWidgets('the name field saves on losing focus, and not when '
      'unchanged', (tester) async {
    await pump(tester);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect(controller.calls, isEmpty, reason: 'nothing changed');

    await tester.enterText(find.byType(TextField), 'Desk');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    expect(controller.calls, ['setName Desk']);
  });
}
