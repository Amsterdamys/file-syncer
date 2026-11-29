import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_protocol/token.dart';

import 'announcer.dart';
import 'controller.dart';
import 'finder.dart';
import 'login_item.dart';
import 'peer_client.dart';
import 'send_controller.dart';
import 'send_runner.dart';
import 'settings.dart';
import 'shell.dart';
import 'vpn.dart';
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
  final client = PeerClient(token: kToken);
  final send = SendController(
    app: controller,
    browse: browse,
    runner: SendRunner(
      me: () => controller.settings.me,
      find: (id) => addressOf(browse(), id),
      offer: client.offer,
      check: client.check,
      done: client.done,
      upload: client.upload,
      vpnOn: vpnOn,
    ),
    tempDir: Directory.systemTemp,
  );
  runApp(DesktopApp(app: controller, send: send, home: home));
  await controller.start();
  // With nothing chosen yet, a lone device on the Wi-Fi is chosen at once.
  if (send.target == null) unawaited(send.search());
}

class DesktopApp extends StatelessWidget {
  const DesktopApp({
    super.key,
    required this.app,
    required this.send,
    required this.home,
  });

  final AppController app;
  final SendController send;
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
    home: DesktopWindow(app: app, send: send, home: home),
  );
}
