/// What differs between the computers the app runs on: a Mac and a Windows
/// PC.
library;

import 'dart:io';

import 'controller.dart';
import 'settings.dart';
import 'window_shell.dart';

/// Where the app keeps its things on Windows.
class WindowsPlaces {
  const WindowsPlaces({
    required this.home,
    required this.settings,
    required this.log,
    required this.folder,
  });

  /// The user's own folder, e.g. `C:\Users\name`.
  final String home;

  /// The settings file, with the data that follows the user.
  final String settings;

  /// The log, with the data that stays on this computer.
  final String log;

  /// Where received files go until the user chooses another folder.
  /// `Downloads` and not `Documents`: Windows can move Documents into
  /// OneDrive, and then what arrives would go to a cloud.
  final String folder;
}

/// The app's places on Windows, from what the system says in its
/// environment ([env] gives a variable's value, or `null`).
WindowsPlaces windowsPlaces(String? Function(String name) env) {
  final home =
      env('USERPROFILE') ??
      '${env('HOMEDRIVE') ?? 'C:'}${env('HOMEPATH') ?? r'\'}';
  final roaming = env('APPDATA') ?? '$home\\AppData\\Roaming';
  final local = env('LOCALAPPDATA') ?? '$home\\AppData\\Local';
  return WindowsPlaces(
    home: home,
    settings: '$roaming\\File Syncer\\settings.json',
    log: '$local\\File Syncer\\file-syncer.log',
    folder: '$home\\Downloads\\File Syncer',
  );
}

/// What a Windows PC remembers, kept in [places]; [name] is what Windows
/// calls the computer. A new PC shows what arrives in Explorer: Windows has
/// no notifications from this app, and without that only one line in the
/// window, which may be minimised, says that a file came.
SettingsStore windowsStore(
  WindowsPlaces places, {
  required Future<String> Function() name,
}) => SettingsStore(
  File(places.settings),
  defaultFolder: places.folder,
  defaultName: name,
  defaultShowOnReceive: true,
);

/// Ends the app for good. Announcing is stopped first, so that the other
/// devices stop offering this computer; only then is the program ended.
Future<void> quitApp(AppController app, WindowControl window) async {
  await app.close();
  await window.quit();
}

/// [folder] as the window shows it. Inside the user's own folder [home] it
/// is shortened: on a Mac to `~/…`, on Windows to what follows the home
/// folder, as Explorer's own words for it go ("Downloads").
String shortFolder(String folder, String home, {required bool windows}) {
  if (!windows) {
    return folder == home || folder.startsWith('$home/')
        ? '~${folder.substring(home.length)}'
        : folder;
  }
  // Windows does not tell capitals from small letters in a path.
  final start = '$home\\'.toLowerCase();
  return folder.toLowerCase().startsWith(start)
      ? folder.substring(start.length)
      : folder;
}
