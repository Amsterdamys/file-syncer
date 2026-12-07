import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/phone_shell.dart';
import 'package:screensync/src/update_install.dart';

// Apart from the other tests of installing: the binding that plays the
// phone's own part also takes the real network away.
void main() {
  late Directory tmp;

  setUp(
    () => tmp = Directory.systemTemp.createTempSync('update_install_android'),
  );
  tearDown(() => tmp.deleteSync(recursive: true));

  group('on Android', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<MethodCall> calls;
    Object? answer;

    setUp(() {
      calls = [];
      answer = true;
      messenger.setMockMethodCallHandler(phoneChannel, (call) async {
        calls.add(call);
        if (answer is Exception) throw answer! as Exception;
        return answer;
      });
    });
    tearDown(() => messenger.setMockMethodCallHandler(phoneChannel, null));

    test('the file is handed to the phone\'s own part', () async {
      final apk = File('${tmp.path}/FileSyncer-android.apk');
      expect(await installOnAndroid(apk), isTrue);
      expect(calls.single.method, 'installUpdate');
      expect(calls.single.arguments, {'path': apk.path});
    });

    test('a phone that can\'t take it: it did not work', () async {
      final apk = File('${tmp.path}/FileSyncer-android.apk');
      answer = false;
      expect(await installOnAndroid(apk), isFalse);
      answer = null;
      expect(await installOnAndroid(apk), isFalse);
      answer = PlatformException(code: 'install', message: 'no');
      expect(await installOnAndroid(apk), isFalse);
      messenger.setMockMethodCallHandler(phoneChannel, null);
      expect(await installOnAndroid(apk), isFalse);
    });
  });
}
