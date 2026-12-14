import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/login_item.dart';

void main() {
  group('on Windows', windowsTests);

  late Directory tmp;
  late LoginItem item;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('login_item_test');
    item = LoginItem(
      launchAgentsDir: Directory('${tmp.path}/LaunchAgents'),
      appPath: '/Applications/File Syncer & <Co>.app',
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
          '"\\/Applications\\/File Syncer & <Co>.app","--args","--background"]',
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

/// What `reg` was started with, and what it answered.
class _Reg {
  final calls = <(String, List<String>)>[];
  int exitCode = 0;
  bool missing = false;

  Future<ProcessResult> run(String exe, List<String> args) async {
    calls.add((exe, args));
    if (missing) throw const ProcessException('reg', [], 'not found');
    return ProcessResult(1, exitCode, '', exitCode == 0 ? '' : 'ERROR: denied');
  }
}

void windowsTests() {
  const key = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  const exe =
      r'C:\Users\sample\AppData\Local\Programs\File Syncer\screensync.exe';
  late _Reg reg;
  late List<String> logged;
  late RunKeyLoginItem item;

  setUp(() {
    reg = _Reg();
    logged = [];
    item = RunKeyLoginItem(exePath: exe, run: reg.run, log: logged.add);
  });

  test('on: the program is entered under the user\'s Run key, in quotes '
      'because its path has a space, and asked to start minimised', () async {
    await item.set(true);
    // A list in a record is compared by what it is, not by what it holds.
    expect(reg.calls.single.$1, 'reg');
    expect(reg.calls.single.$2, [
      'add',
      key,
      '/v',
      'File Syncer',
      '/t',
      'REG_SZ',
      '/d',
      '"$exe" --minimized',
      '/f',
    ]);
    expect(logged, isEmpty);
  });

  test('off: the entry is removed', () async {
    await item.set(false);
    expect(reg.calls.single.$1, 'reg');
    expect(reg.calls.single.$2, ['delete', key, '/v', 'File Syncer', '/f']);
  });

  test('off with no entry there: reg says no, and that is fine', () async {
    reg.exitCode = 1;
    await item.set(false);
    expect(logged, isEmpty);
  });

  test('on, and reg refuses: logged, and said to who asked', () async {
    reg.exitCode = 1;
    await expectLater(
      item.set(true),
      throwsA(
        isA<LoginItemFailure>().having(
          (failure) => failure.message,
          'message',
          contains('ERROR: denied'),
        ),
      ),
    );
    expect(logged.single, contains('ERROR: denied'));
  });

  test('no reg at all: logged; turning it on fails, turning it off is no '
      'trouble', () async {
    reg.missing = true;
    await expectLater(item.set(true), throwsA(isA<LoginItemFailure>()));
    await item.set(false);
    expect(logged, hasLength(2));
  });

  test('both kinds are a StartAtLogin', () {
    expect(item, isA<StartAtLogin>());
    expect(
      LoginItem(launchAgentsDir: Directory('x'), appPath: 'y'),
      isA<StartAtLogin>(),
    );
  });
}
