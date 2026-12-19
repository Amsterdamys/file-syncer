/// What an update needs from each system, and the updater as the app
/// puts it together.
library;

import 'dart:io';

import 'package:flutter/services.dart';

import 'controller.dart';
import 'login_item.dart';
import 'phone_shell.dart';
import 'send_controller.dart';
import 'update_source.dart';
import 'updater.dart';
import 'version.dart';

/// Starts a program; [mode] says whether it goes on without the app.
typedef StartProcess = Future<Process> Function(
  String executable,
  List<String> arguments, {
  ProcessStartMode mode,
});

/// What the Windows installer is started with: no windows, no questions,
/// no restart of the PC, and the app started again at the end
/// (`tool/windows/installer.iss` answers `/RELAUNCH=1`).
const List<String> kWindowsSetupArguments = [
  '/VERYSILENT',
  '/SUPPRESSMSGBOXES',
  '/NORESTART',
  '/SP-',
  '/RELAUNCH=1',
];

/// Starts the installer [setup] apart from the app: it asks the app to
/// quit, replaces it and starts it again. `false` when it can't be
/// started.
Future<bool> installOnWindows(
  File setup, {
  StartProcess start = Process.start,
  void Function(String line)? log,
}) async {
  try {
    await start(
      setup.path,
      kWindowsSetupArguments,
      mode: ProcessStartMode.detached,
    );
    return true;
  } on ProcessException catch (e) {
    log?.call('update: the installer did not start: ${e.message}');
    return false;
  }
}

/// Hands [apk] to Android, through the phone's own part (`Update.kt`),
/// which then asks the user, or installs at once where Android lets an
/// app update itself. `false` when the phone can't take it.
Future<bool> installOnAndroid(File apk) async {
  try {
    return await phoneChannel.invokeMethod<bool>('installUpdate', {
          'path': apk.path,
        }) ??
        false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

/// Opens [page] in the Mac's browser.
Future<void> openOnMac(Uri page, {RunProcess run = Process.run}) async {
  await run('/usr/bin/open', ['$page']);
}

/// Removes [dir], where an update is downloaded to, with what an earlier
/// run left in it.
Future<void> clearDownloads(Directory dir) async {
  try {
    if (await dir.exists()) await dir.delete(recursive: true);
  } on FileSystemException {
    // The next download writes over it.
  }
}

/// The updater of this device: it asks [source] (GitHub), downloads into
/// [downloads], keeps what it must remember in the settings of [app], and
/// holds back while files are sent, received or waiting to be sent.
///
/// [install] hands the file to the system; without it **Yes** is
/// [openPage]. [tick] is how often a computer looks whether a check is
/// due.
Updater makeUpdater({
  required AppController app,
  required SendController send,
  required String system,
  required Directory downloads,
  Future<bool> Function(File file)? install,
  Future<void> Function()? openPage,
  Future<void> Function()? bringForward,
  Duration? tick,
  UpdateSource? source,
  String version = kAppVersion,
  int build = kAppBuild,
  void Function(String line)? log,
}) {
  final from = source ?? UpdateSource();
  return Updater(
    system: system,
    latest: from.latest,
    download: (info, file, {progress, stopped}) => from.download(
      info,
      file,
      downloads,
      progress: progress,
      stopped: stopped,
    ),
    install: install,
    openPage: openPage,
    enabled: () => app.settings.autoUpdate,
    checkedAt: () => app.settings.updateCheckedAt,
    saveChecked: app.setUpdateChecked,
    offered: () => app.settings.updateOffered,
    saveOffered: app.setUpdateOffered,
    target: () => app.settings.updateTarget,
    saveTarget: app.setUpdateTarget,
    busy: () =>
        send.running ||
        send.waiting != null ||
        app.canCancelReceiving ||
        // An update ends the app, and an open link with it.
        (app.links?.isOpen ?? false),
    bringForward: bringForward,
    clear: () => clearDownloads(downloads),
    version: version,
    build: build,
    tick: tick,
    log: log ?? app.log,
  );
}
