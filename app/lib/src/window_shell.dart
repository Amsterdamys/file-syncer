import 'dart:io';
import 'dart:isolate';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:file_selector_windows/file_selector_windows.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'file_names.dart';
import 'in_app.dart';
import 'l10n.dart';
import 'login_item.dart';
import 'recent_files.dart';
import 'recent_system.dart';
import 'settings.dart';
import 'shell.dart';
import 'windows_picture.dart';

/// What only Windows itself can do with the app's window. The runner
/// (`windows/runner/flutter_window.cpp`) answers it.
abstract interface class WindowControl {
  /// Restores the window if it is minimised and brings it forward. Where
  /// Windows won't take the keyboard from another program, the window's
  /// button on the taskbar flashes instead.
  Future<void> show();

  /// Ends the program.
  Future<void> quit();

  /// Shows [names] of [folder] selected in Explorer: in the window that
  /// already shows the folder when there is one, else in a new one. The
  /// window is put on top of the others; while somebody types in another
  /// program, Windows leaves the keyboard there. `false` when Windows' own
  /// part can't be asked: then nothing was shown.
  Future<bool> reveal(String folder, List<String> names);
}

/// [WindowControl] through the method channel `screensync/window`.
class ChannelWindow implements WindowControl {
  ChannelWindow({this.end = exit});

  static const _channel = MethodChannel('screensync/window');

  /// Ends the program when Windows' own part doesn't answer.
  final void Function(int code) end;

  /// Called when Windows asks the app to quit: another copy of the program
  /// was started with `--quit`, as the install script does before it
  /// replaces the program.
  Future<void> Function()? get onQuitAsked => _onQuitAsked;
  Future<void> Function()? _onQuitAsked;

  set onQuitAsked(Future<void> Function()? handler) {
    _onQuitAsked = handler;
    _channel.setMethodCallHandler(
      handler == null
          ? null
          : (call) async {
              if (call.method == 'quit') await handler();
            },
    );
  }

  @override
  Future<void> show() async {
    try {
      await _channel.invokeMethod<void>('show');
    } on PlatformException {
      // The box is in the window all the same.
    } on MissingPluginException {
      // The same.
    }
  }

  @override
  Future<bool> reveal(String folder, List<String> names) async {
    try {
      return await _channel.invokeMethod<bool>('reveal', {
            'folder': folder,
            'names': names,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Gives the icon next to the clock the words of its menu: [open]
  /// brings the window back, [quit] ends the program. Told at the start
  /// and when the language changes.
  Future<void> tray({required String open, required String quit}) async {
    try {
      await _channel.invokeMethod<void>('tray', {'open': open, 'quit': quit});
    } on PlatformException {
      // The icon then opens the window on a click, and has no menu.
    } on MissingPluginException {
      // The same.
    }
  }

  @override
  Future<void> quit() async {
    try {
      await _channel.invokeMethod<void>('quit');
    } on PlatformException {
      end(0);
    } on MissingPluginException {
      end(0);
    }
  }
}

/// [Shell] on Windows. Files and folders are chosen in Windows' own
/// dialogs; the question about incoming files and a received text are
/// boxes inside the app's window, which is brought forward for them; what
/// arrived is said by the window's status line and, unless the user turned
/// that off, by Explorer showing the files; not by a notification.
class WindowShell implements Shell {
  WindowShell(
    this.navigator, {
    required this.home,
    FileSelectorPlatform? picker,
    WindowControl? window,
    this.run = Process.run,
    String? Function(String name)? environment,
  }) : _picker = picker ?? FileSelectorWindows(),
       _window = window ?? ChannelWindow(),
       _environment = environment ?? _fromSystem,
       _inApp = InApp(navigator);

  /// The app's navigator, to put the boxes over whatever is showing.
  final GlobalKey<NavigatorState> navigator;

  /// The user's own folder, e.g. `C:\Users\name`.
  final String home;

  /// Starts Explorer.
  final RunProcess run;

  final FileSelectorPlatform _picker;
  final WindowControl _window;
  final String? Function(String name) _environment;
  final InApp _inApp;

  static String? _fromSystem(String name) => Platform.environment[name];

  @override
  void Function()? onShowFolder;

  /// Files and folders shared from another program ([FileDrops.onShared]).
  @override
  void Function()? get onShared => drops.onShared;

  @override
  set onShared(void Function()? handler) => drops.onShared = handler;

  @override
  Future<Shared?> takeShared(Strings s) async =>
      Shared.fromPaths(await drops.takeShared());

  /// Kept, never called: Windows has no app menu. Its window takes
  /// Ctrl+, itself.
  @override
  void Function()? onOpenSettings;

  @override
  void Function()? onOpenHelp;

  @override
  Future<String> deviceName() async {
    final name = _environment('COMPUTERNAME')?.trim() ?? '';
    return name.isNotEmpty ? name : Platform.localHostname;
  }

  @override
  Future<String?> chooseFolder(String current, Strings s) async {
    try {
      return await _picker.getDirectoryPathWithOptions(
        FileDialogOptions(
          initialDirectory: current,
          confirmButtonText: s.chooseFolderPrompt,
        ),
      );
    } on PlatformException {
      // A folder that is gone can't be where the dialog starts.
    }
    try {
      return await _picker.getDirectoryPathWithOptions(
        FileDialogOptions(confirmButtonText: s.chooseFolderPrompt),
      );
    } on PlatformException {
      return null;
    }
  }

  @override
  final FileDrops drops = FileDrops.onChannel();

  @override
  Future<List<PickedFile>> chooseFiles(Strings s) async {
    try {
      final picked = await _picker.openFiles(
        confirmButtonText: s.chooseFilesPrompt,
      );
      return [for (final file in picked) PickedFile(File(file.path))];
    } on PlatformException {
      return const [];
    }
  }

  @override
  bool get sendsFolders => true;

  @override
  bool get sendsMedia => false;

  /// Windows has no chooser of photos and videos by themselves.
  @override
  Future<List<PickedFile>> chooseMediaToSend(Strings s) async => const [];

  @override
  bool get listsRecent => true;

  @override
  Future<RecentFound> recentFiles(String received) =>
      recentInFolders(windowsRecentFolders(home, received: received));

  @override
  Future<List<PickedFile>?> chooseFolderToSend(Strings s) async {
    try {
      final path = await _picker.getDirectoryPathWithOptions(
        FileDialogOptions(confirmButtonText: s.chooseFilesPrompt),
      );
      return path == null ? null : filesUnder(Directory(path));
    } on PlatformException {
      return null;
    }
  }

  /// Windows' own folder dialog; the folder itself, for auto-sync.
  @override
  Future<String?> chooseFolderToSync(Strings s) async {
    try {
      return await _picker.getDirectoryPathWithOptions(
        FileDialogOptions(confirmButtonText: s.chooseFolderPrompt),
      );
    } on PlatformException {
      return null;
    }
  }

  /// Shows [names] of [folder] selected in Explorer; with no names, just
  /// opens the folder. Windows itself is asked first ([WindowControl.reveal]):
  /// started as a program, Explorer opens one more window every time and
  /// can select only one file, so then the first of [names] is selected.
  @override
  Future<void> showInFinder(String folder, List<String> names) async {
    final where = folder.replaceAll('/', r'\');
    if (names.isNotEmpty && await _window.reveal(where, names)) return;
    try {
      // Explorer's answer says nothing: it is 1 even when all went well.
      await run('explorer.exe', [
        if (names.isEmpty) where else ...['/select,', '$where\\${names.first}'],
      ]);
    } on ProcessException {
      // The files are saved all the same.
    }
  }

  @override
  Future<bool> revealFile(String path) => revealWith(this, path);

  @override
  bool get revealsFiles => true;

  /// In an isolate: Windows reads a piece of the film meanwhile.
  @override
  Future<Uint8List?> smallPicture(String path, int side) =>
      Isolate.run(() => windowsPicture(path, side));

  @override
  bool get opensFiles => true;

  /// As a double click in Explorer does: Explorer, given a file, opens it
  /// with the program Windows has for it. Its answer says nothing.
  @override
  Future<bool> openFile(String path) async {
    try {
      await run('explorer.exe', [path.replaceAll('/', r'\')]);
      return true;
    } on Object {
      return false;
    }
  }

  /// As a double click on a link does: Windows' own handler of addresses
  /// gives it to the browser the person chose. It shows no window of a
  /// command line, and its answer says nothing.
  @override
  Future<bool> openAddress(String address) async {
    try {
      await run('rundll32.exe', ['url.dll,FileProtocolHandler', address]);
      return true;
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> ask(Incoming request, Strings s) async {
    await _window.show();
    return _inApp.ask(
      request,
      s,
      folder: shortFolder(request.folder, home, windows: true),
    );
  }

  @override
  Future<void> closeAsk() async => _inApp.answer(false);

  @override
  Future<void> showText({
    required String from,
    required String text,
    required Strings s,
    required Future<bool> Function() copy,
    required Future<String?> Function() save,
    required Future<void> gone,
  }) async {
    await _window.show();
    return _inApp.showText(
      from: from,
      text: text,
      s: s,
      copy: copy,
      save: save,
      gone: gone,
    );
  }

  @override
  Future<void> copyText(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  /// Nothing to allow: this version shows no notifications.
  @override
  Future<bool> allowNotifications() async => true;

  /// The window's status line says what arrived.
  @override
  Future<bool> notify({
    required String title,
    required String body,
    required String folder,
    required List<String> names,
  }) async => true;

  @override
  Future<void> setMenu(Strings s) async {}

  @override
  Future<void> setAppearance(Appearance appearance) async {}

  @override
  Future<void> setBackground(bool on, Strings s) async {}

  @override
  Future<void> keepAwake(bool on) async {}

  @override
  Future<void> keepSharing(bool on, Strings s) async {}

  @override
  bool get sharesText => false;

  @override
  Future<void> shareText(String text) async {}
}
