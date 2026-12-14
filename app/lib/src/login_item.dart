import 'dart:convert';
import 'dart:io';

/// The system did not take what [StartAtLogin.set] asked of it.
class LoginItemFailure implements Exception {
  const LoginItemFailure(this.message);

  final String message;

  @override
  String toString() => 'LoginItemFailure: $message';
}

/// Starts the app when the user logs in, or stops doing so.
abstract interface class StartAtLogin {
  /// Throws a [LoginItemFailure] or a [FileSystemException] when the
  /// system refused to turn it on.
  Future<void> set(bool on);
}

/// Starts a program and waits for it to end.
typedef RunProcess = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

/// On a Mac: starts the app at login through a LaunchAgent file; present
/// means on.
class LoginItem implements StartAtLogin {
  LoginItem({required this.launchAgentsDir, required this.appPath});

  static const String label = 'dev.screensync.mac';

  /// `~/Library/LaunchAgents`.
  final Directory launchAgentsDir;

  /// The installed app bundle, e.g. `/Applications/File Syncer.app`.
  final String appPath;

  File get plist => File('${launchAgentsDir.path}/$label.plist');

  /// Opens the app the way Finder would, without bringing it forward, and
  /// tells it to stay in the background.
  String plistXml() {
    final app = const HtmlEscape(HtmlEscapeMode.element).convert(appPath);
    return '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/open</string>
    <string>-gj</string>
    <string>-a</string>
    <string>$app</string>
    <string>--args</string>
    <string>--background</string>
  </array>
  <key>RunAtLoad</key><true/>
</dict>
</plist>
''';
  }

  @override
  Future<void> set(bool on) async {
    if (on) {
      await launchAgentsDir.create(recursive: true);
      await plist.writeAsString(plistXml(), flush: true);
    } else if (await plist.exists()) {
      await plist.delete();
    }
  }
}

/// On Windows: starts the app at login through an entry under the user's
/// own "Run" key in the registry, written with Windows' `reg` command. No
/// administrator rights are needed for that key.
class RunKeyLoginItem implements StartAtLogin {
  RunKeyLoginItem({
    required this.exePath,
    this.run = Process.run,
    this.log = print,
  });

  static const String key =
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';

  /// The entry's name, as the user sees it in Windows' list of startup apps.
  static const String name = 'File Syncer';

  /// The installed program, e.g. `C:\…\File Syncer\screensync.exe`.
  final String exePath;
  final RunProcess run;
  final void Function(String line) log;

  /// What Windows runs at login: the program, in quotes because its path
  /// may have spaces, started with its window minimised.
  String get command => '"$exePath" --minimized';

  @override
  Future<void> set(bool on) async {
    try {
      final result = await run(
        'reg',
        on
            ? ['add', key, '/v', name, '/t', 'REG_SZ', '/d', command, '/f']
            : ['delete', key, '/v', name, '/f'],
      );
      // Removing an entry that isn't there is no trouble.
      if (on && result.exitCode != 0) {
        final said = '${result.stderr}'.trim();
        log('start at login: $said');
        throw LoginItemFailure(said);
      }
    } on ProcessException catch (e) {
      log('start at login: ${e.message}');
      if (on) throw LoginItemFailure(e.message);
    }
  }
}
