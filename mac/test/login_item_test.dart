import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync_mac/src/login_item.dart';

void main() {
  late Directory tmp;
  late LoginItem item;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('login_item_test');
    item = LoginItem(
      launchAgentsDir: Directory('${tmp.path}/LaunchAgents'),
      appPath: '/Applications/Screenshot Sync & <Co>.app',
    );
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test(
    'set(true) writes a plist that starts the app hidden at login',
    () async {
      await item.set(true);
      expect(
        item.plist.path,
        '${tmp.path}/LaunchAgents/dev.screensync.mac.plist',
      );
      final lint = await Process.run('/usr/bin/plutil', [
        '-lint',
        item.plist.path,
      ]);
      expect(lint.exitCode, 0, reason: '${lint.stdout}${lint.stderr}');
      final json = await Process.run('/usr/bin/plutil', [
        '-convert',
        'json',
        '-o',
        '-',
        item.plist.path,
      ]);
      expect(json.stdout, contains('"Label":"dev.screensync.mac"'));
      expect(json.stdout, contains('"RunAtLoad":true'));
      expect(
        json.stdout,
        contains(
          '"ProgramArguments":["\\/usr\\/bin\\/open","-gj","-a",'
          '"\\/Applications\\/Screenshot Sync & <Co>.app","--args","--background"]',
        ),
      );
    },
  );

  test('set(false) deletes it; deleting a missing file is fine', () async {
    await item.set(true);
    await item.set(false);
    expect(item.plist.existsSync(), isFalse);
    await item.set(false);
  });

  test('set(true) twice leaves one valid file', () async {
    await item.set(true);
    await item.set(true);
    expect(item.plist.readAsStringSync(), item.plistXml());
  });
}
