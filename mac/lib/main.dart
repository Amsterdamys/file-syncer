import 'dart:io';

import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_protocol/token.dart';

import 'src/controller.dart';
import 'src/login_item.dart';
import 'src/settings.dart';
import 'src/shell.dart';
import 'src/window.dart';

/// The `.app` this program runs from, e.g.
/// `/Applications/Screenshot Sync.app`.
String appBundlePath() {
  final exe = Platform.resolvedExecutable;
  final end = exe.indexOf('.app/Contents/MacOS/');
  return end < 0 ? exe : exe.substring(0, end + '.app'.length);
}

Future<void> main() async {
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
    await Process.run('/usr/bin/pkill', [
      '-f',
      'dns-sd -R $kServiceName $kServiceType',
    ]);
  } on ProcessException {
    // Nothing to clean up with.
  }

  final controller = AppController(
    store: SettingsStore(
      File(
        '$home/Library/Application Support/dev.screensync.mac/settings.json',
      ),
      defaultFolder: '$home/Documents/phone-screenshots',
    ),
    shell: ChannelShell(),
    loginItem: LoginItem(
      launchAgentsDir: Directory('$home/Library/LaunchAgents'),
      appPath: appBundlePath(),
    ),
    token: kToken,
    log: log,
  );
  runApp(ScreenshotSyncApp(controller: controller, home: home));
  await controller.start();
}

class ScreenshotSyncApp extends StatelessWidget {
  const ScreenshotSyncApp({
    super.key,
    required this.controller,
    required this.home,
  });

  final AppController controller;
  final String home;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Screenshot Sync',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: Colors.indigo),
    darkTheme: ThemeData(
      colorSchemeSeed: Colors.indigo,
      brightness: Brightness.dark,
    ),
    home: SettingsWindow(controller: controller, home: home),
  );
}
