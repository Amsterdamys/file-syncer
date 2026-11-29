import 'dart:io';

import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_protocol/token.dart';

import 'announcer.dart';
import 'controller.dart';
import 'login_item.dart';
import 'settings.dart';
import 'shell.dart';
import 'window.dart';

/// The `.app` this program runs from, e.g.
/// `/Applications/File Syncer.app`.
String appBundlePath() {
  final exe = Platform.resolvedExecutable;
  final end = exe.indexOf('.app/Contents/MacOS/');
  return end < 0 ? exe : exe.substring(0, end + '.app'.length);
}

/// Starts the app on a computer.
Future<void> desktopMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  final home = Platform.environment['HOME']!;

  final logFile = File('$home/Library/Logs/screensync.log');
  void log(String line) {
    try {
      logFile.writeAsStringSync(
        '${DateTime.now().toIso8601String()} $line\n',
        mode: FileMode.append,
      );
    } on FileSystemException {
      // Logging must never stop the app.
    }
  }

  // An announcement left behind by a copy that crashed would keep telling
  // the phone about a Mac that isn't listening.
  try {
    await Process.run('/usr/bin/pkill', ['-f', 'dns-sd -R .* $kServiceType']);
  } on ProcessException {
    // Nothing to clean up with.
  }

  final shell = ChannelShell();
  final controller = AppController(
    store: SettingsStore(
      File(
        '$home/Library/Application Support/dev.screensync.mac/settings.json',
      ),
      defaultFolder: '$home/Documents/phone-screenshots',
      defaultName: shell.deviceName,
    ),
    shell: shell,
    announcer: DnsSdAnnouncer(log: log),
    loginItem: LoginItem(
      launchAgentsDir: Directory('$home/Library/LaunchAgents'),
      appPath: appBundlePath(),
    ),
    token: kToken,
    log: log,
  );
  runApp(DesktopApp(controller: controller, home: home));
  await controller.start();
}

class DesktopApp extends StatelessWidget {
  const DesktopApp({super.key, required this.controller, required this.home});

  final AppController controller;
  final String home;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'File Syncer',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: Colors.indigo),
    darkTheme: ThemeData(
      colorSchemeSeed: Colors.indigo,
      brightness: Brightness.dark,
    ),
    home: SettingsWindow(controller: controller, home: home),
  );
}
