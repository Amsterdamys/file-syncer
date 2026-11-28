import 'dart:convert';
import 'dart:io';

/// Starts the app at login through a LaunchAgent file: present means on.
class LoginItem {
  LoginItem({required this.launchAgentsDir, required this.appPath});

  static const String label = 'dev.screensync.mac';

  /// `~/Library/LaunchAgents`.
  final Directory launchAgentsDir;

  /// The installed app bundle, e.g. `/Applications/Screenshot Sync.app`.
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

  Future<void> set(bool on) async {
    if (on) {
      await launchAgentsDir.create(recursive: true);
      await plist.writeAsString(plistXml(), flush: true);
    } else if (await plist.exists()) {
      await plist.delete();
    }
  }
}
