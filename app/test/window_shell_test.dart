import 'dart:io';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart' show ShownText, TextAction;

import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/popups.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/window_shell.dart';

const home = r'C:\Users\sample';
const folder = r'C:\Users\sample\Downloads\File Syncer';

const three = Incoming(
  from: 'Pixel 8',
  count: 3,
  bytes: 4200000,
  folder: folder,
);

/// The system's dialogs, answering what the test tells them to.
class FakePicker extends FileSelectorPlatform {
  String? picksFolder;
  List<String> picksFiles = [];
  bool refusesStart = false;
  final asked = <String>[];

  /// What kinds of files the last dialog of files was limited to.
  List<XTypeGroup>? groups;

  @override
  Future<String?> getDirectoryPathWithOptions(FileDialogOptions options) async {
    final initialDirectory = options.initialDirectory;
    asked.add(
      'folder at $initialDirectory with "${options.confirmButtonText}"',
    );
    if (refusesStart && initialDirectory != null) {
      throw PlatformException(code: 'no such folder');
    }
    return picksFolder;
  }

  @override
  Future<List<XFile>> openFiles({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async {
    asked.add('files with "$confirmButtonText"');
    groups = acceptedTypeGroups;
    return [for (final path in picksFiles) XFile(path)];
  }
}

class FakeWindow implements WindowControl {
  final calls = <String>[];

  @override
  Future<void> show() async => calls.add('show');

  @override
  Future<void> quit() async => calls.add('quit');

  /// Whether Windows' own part answers.
  bool reveals = true;

  @override
  Future<bool> reveal(String folder, List<String> names) async {
    calls.add('reveal $folder: ${names.join(', ')}');
    return reveals;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakePicker picker;
  late FakeWindow window;
  late List<List<String>> started;
  late GlobalKey<NavigatorState> navigator;
  late WindowShell shell;
  late Map<String, String> environment;

  setUp(() {
    picker = FakePicker();
    window = FakeWindow();
    started = [];
    navigator = GlobalKey<NavigatorState>();
    environment = {'COMPUTERNAME': 'SAMPLE-PC'};
    shell = WindowShell(
      navigator,
      home: home,
      picker: picker,
      window: window,
      environment: (name) => environment[name],
      run: (exe, args) async {
        started.add([exe, ...args]);
        // Explorer answers 1 even when all went well.
        return ProcessResult(1, 1, '', '');
      },
    );
  });

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    Device(
      phone: false,
      child: MaterialApp(
        theme: appTheme(Brightness.light),
        navigatorKey: navigator,
        home: const Scaffold(body: Text('home')),
      ),
    ),
  );

  test('the device\'s name is the computer\'s own', () async {
    expect(await shell.deviceName(), 'SAMPLE-PC');
    environment.clear();
    expect(await shell.deviceName(), Platform.localHostname);
    environment['COMPUTERNAME'] = '  ';
    expect(await shell.deviceName(), Platform.localHostname);
  });

  group('choosing a folder', () {
    test('opens Windows\' own dialog at the folder in force, with the '
        'button in the language given', () async {
      picker.picksFolder = r'D:\Films';
      expect(await shell.chooseFolder(folder, ru), r'D:\Films');
      expect(picker.asked, [
        'folder at $folder with "${ru.chooseFolderPrompt}"',
      ]);
    });

    test('left without a choice → nothing', () async {
      expect(await shell.chooseFolder(folder, en), isNull);
    });

    test('a dialog that cannot start at that folder is opened where '
        'Windows likes', () async {
      picker
        ..refusesStart = true
        ..picksFolder = r'D:\Films';
      expect(await shell.chooseFolder(folder, en), r'D:\Films');
      expect(picker.asked.last, 'folder at null with "Choose"');
    });
  });

  group('choosing files to send', () {
    test(
      'what was picked comes back as files to send from where they are',
      () async {
        picker.picksFiles = [r'C:\Users\sample\a.txt', r'D:\Films\b c.mkv'];
        final files = await shell.chooseFiles(en);
        expect(files.map((f) => f.file.path), picker.picksFiles);
        expect(files.every((f) => !f.temporary), isTrue);
        expect(picker.asked, ['files with "${en.chooseFilesPrompt}"']);
      },
    );

    test('Windows lists recent files', () {
      expect(shell.listsRecent, isTrue);
    });

    test('Windows has a card for a folder and none for photos and '
        'videos: its dialog of files shows them as well', () async {
      expect(shell.sendsFolders, isTrue);
      expect(shell.sendsMedia, isFalse);
      picker.picksFiles = [r'C:\Users\sample\a.jpg'];
      expect(await shell.chooseMediaToSend(en), isEmpty);
      expect(picker.asked, isEmpty);
    });

    test('Files is limited to nothing', () async {
      await shell.chooseFiles(en);
      expect(picker.groups, isNull);
    });

    test('nothing picked → nothing', () async {
      expect(await shell.chooseFiles(en), isEmpty);
    });

    test('a dialog that fails → nothing, and the app goes on', () async {
      final failing = WindowShell(
        navigator,
        home: home,
        picker: _Broken(),
        window: window,
      );
      expect(await failing.chooseFiles(en), isEmpty);
      expect(await failing.chooseFolder(folder, en), isNull);
    });
  });

  group('showing files in Explorer', () {
    test('files that arrived: Windows itself is asked to show them, all of '
        'them, so that a window already showing the folder is used and no '
        'new one opens for every file', () async {
      await shell.showInFinder(folder, ['one.txt', 'two.txt']);
      expect(window.calls, ['reveal $folder: one.txt, two.txt']);
      expect(started, isEmpty);
    });

    test('a folder written with the other slash is given as Windows '
        'writes it', () async {
      await shell.showInFinder('C:/Users/sample/in', ['a.txt']);
      expect(window.calls, [r'reveal C:\Users\sample\in: a.txt']);
    });

    test(
      'a file of the history is opened as a double click in Explorer '
      'opens it, and Explorer\'s answer is not taken for a failure',
      () async {
        expect(shell.opensFiles, isTrue);
        expect(shell.revealsFiles, isTrue);
        expect(await shell.openFile('C:/Users/sample/in/a b.txt'), isTrue);
        expect(started, [
          ['explorer.exe', r'C:\Users\sample\in\a b.txt'],
        ]);
      },
    );

    test('a web page is opened in the browser Windows has: the address '
        'is handed to it as a double click on a link is, with no window '
        'of a command line', () async {
      expect(await shell.openAddress('https://example.com/a?b=1'), isTrue);
      expect(started, [
        [
          'rundll32.exe',
          'url.dll,FileProtocolHandler',
          'https://example.com/a?b=1',
        ],
      ]);
    });

    test('a web page that cannot be handed over is said so', () async {
      final failing = WindowShell(
        navigator,
        home: home,
        picker: picker,
        window: window,
        run: (exe, args) async => throw const ProcessException('rundll32', []),
      );
      expect(await failing.openAddress('https://example.com/'), isFalse);
    });

    test('a file that cannot be handed to Explorer is said so', () async {
      final failing = WindowShell(
        navigator,
        home: home,
        picker: picker,
        window: window,
        run: (exe, args) async => throw const ProcessException('explorer', []),
      );
      expect(await failing.openFile(r'C:\in\a.txt'), isFalse);
    });

    test('none: the folder is opened', () async {
      await shell.showInFinder(folder, []);
      expect(started, [
        ['explorer.exe', folder],
      ]);
      expect(window.calls, isEmpty);
    });

    group('where Windows\' own part does not answer, Explorer is started', () {
      setUp(() => window.reveals = false);

      test('one file: Explorer opens with it selected', () async {
        await shell.showInFinder(folder, ['a b.txt']);
        expect(started, [
          ['explorer.exe', '/select,', '$folder\\a b.txt'],
        ]);
      });

      test('several: the first is selected', () async {
        await shell.showInFinder(folder, ['one.txt', 'two.txt']);
        expect(started.single.last, '$folder\\one.txt');
      });

      test('a folder written with the other slash is given as Windows '
          'writes it', () async {
        await shell.showInFinder('C:/Users/sample/in', ['a.txt']);
        expect(started.single.last, r'C:\Users\sample\in\a.txt');
      });

      test(
        'no Explorer to start: nothing happens, nothing is thrown',
        () async {
          final none = WindowShell(
            navigator,
            home: home,
            picker: picker,
            window: window,
            run: (exe, args) async =>
                throw const ProcessException('explorer.exe', []),
          );
          await none.showInFinder(folder, ['a.txt']);
        },
      );
    });
  });

  testWidgets('a question brings the window forward and is asked inside it, '
      'with the folder as the window shows it', (tester) async {
    await pump(tester);
    final answer = shell.ask(three, en);
    await tester.pumpAndSettle();
    expect(window.calls, ['show']);
    expect(find.text('Save incoming files?'), findsOneWidget);
    expect(find.text('Pixel 8'), findsOneWidget);
    expect(find.text(r'Save to Downloads\File Syncer'), findsOneWidget);
    // A page that fills the window, with its buttons at the foot.
    expect(find.text('Decline').hitTestable(), findsOneWidget);
    await tester.pump(kPopupSettle);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await answer, isTrue);
  });

  testWidgets('closeAsk closes the question → false', (tester) async {
    await pump(tester);
    final answer = shell.ask(three, en);
    await tester.pumpAndSettle();
    await shell.closeAsk();
    await tester.pumpAndSettle();
    expect(await answer, isFalse);
    expect(find.text('Save incoming files?'), findsNothing);
    // With none open it does nothing.
    await shell.closeAsk();
  });

  testWidgets('a received text brings the window forward and is shown '
      'inside it', (tester) async {
    await pump(tester);
    final clicked = shell.shownText(from: 'Pixel 8', text: 'hello', s: en);
    await tester.pumpAndSettle();
    expect(window.calls, ['show']);
    expect(find.text('hello'), findsOneWidget);
    await tester.tap(find.text('Save as file'));
    await tester.pumpAndSettle();
    expect(find.text('Saved as Text.txt'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(await clicked, [TextAction.save, TextAction.close]);
  });

  test('copyText puts the text on the clipboard', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    Object? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'];
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await shell.copyText('a text');
    expect(copied, 'a text');
  });

  test('there are no notifications to allow or to show: the status line '
      'says what arrived', () async {
    expect(await shell.allowNotifications(), isTrue);
    expect(
      await shell.notify(title: 't', body: 'b', folder: folder, names: ['a']),
      isTrue,
    );
    await shell.setMenu(en);
    await shell.setBackground(true, en);
    expect(started, isEmpty);
    expect(window.calls, isEmpty);
  });

  group('the window, through its channel', () {
    const channel = MethodChannel('screensync/window');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<String> calls;
    late List<int> exits;
    late ChannelWindow real;

    setUp(() {
      calls = [];
      exits = [];
      real = ChannelWindow(end: exits.add);
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return null;
      });
    });
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('showing files hands Windows the folder and the names, and says '
        'what Windows answered', () async {
      final asked = <Object?>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        asked.add(call.method);
        asked.add(call.arguments);
        return true;
      });
      expect(await real.reveal(r'C:\in', ['a.txt', 'b.txt']), isTrue);
      expect(asked, [
        'reveal',
        {
          'folder': r'C:\in',
          'names': ['a.txt', 'b.txt'],
        },
      ]);
    });

    test('the icon next to the clock is given the words of its menu, and '
        'nothing is thrown when Windows does not answer', () async {
      final asked = <Object?>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        asked.add(call.method);
        asked.add(call.arguments);
        return null;
      });
      await real.tray(open: 'Otvori File Syncer', quit: 'Izađi');
      expect(asked, [
        'tray',
        {'open': 'Otvori File Syncer', 'quit': 'Izađi'},
      ]);
      messenger.setMockMethodCallHandler(channel, null);
      await real.tray(open: 'Open File Syncer', quit: 'Quit');
    });

    test('showing files with nothing answering, or an answer that is an '
        'error: not shown, and nothing is thrown', () async {
      // The handler of this group answers nothing.
      expect(await real.reveal(r'C:\in', ['a.txt']), isFalse);
      messenger.setMockMethodCallHandler(channel, null);
      expect(await real.reveal(r'C:\in', ['a.txt']), isFalse);
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => throw PlatformException(code: 'arguments'),
      );
      expect(await real.reveal(r'C:\in', ['a.txt']), isFalse);
    });

    test('show and quit are handed to Windows', () async {
      await real.show();
      await real.quit();
      expect(calls, ['show', 'quit']);
      expect(exits, isEmpty);
    });

    test(
      'asked by Windows to quit (another copy was started with --quit), '
      'it does what the Quit button does; asked anything else, nothing',
      () async {
        var quits = 0;
        real.onQuitAsked = () async => quits++;
        Future<void> fromWindows(String method) =>
            messenger.handlePlatformMessage(
              channel.name,
              channel.codec.encodeMethodCall(MethodCall(method)),
              (_) {},
            );
        await fromWindows('quit');
        expect(quits, 1);
        await fromWindows('something else');
        expect(quits, 1);
        real.onQuitAsked = null;
        await fromWindows('quit');
        expect(quits, 1);
      },
    );

    test('with nothing answering: show does nothing, quit ends the program '
        'by itself', () async {
      messenger.setMockMethodCallHandler(channel, null);
      await real.show();
      await real.quit();
      expect(exits, [0]);
    });
  });
}

class _Broken extends FileSelectorPlatform {
  @override
  Future<String?> getDirectoryPathWithOptions(
    FileDialogOptions options,
  ) async => throw PlatformException(code: 'broken');

  @override
  Future<List<XFile>> openFiles({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async => throw PlatformException(code: 'broken');
}
