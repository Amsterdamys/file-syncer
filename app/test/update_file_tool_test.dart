import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/update_info.dart';

import '../tool/update_file.dart';

void main() {
  late Directory tmp;
  late Directory dist;
  late File keyFile;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('update_file_tool_test');
    dist = Directory('${tmp.path}/dist')..createSync();
    keyFile = File('${tmp.path}/keys/update-signing.key');
    File('${dist.path}/FileSyncer-windows-setup.exe').writeAsStringSync('win');
    File('${dist.path}/FileSyncer-android.apk').writeAsStringSync('android!');
    File('${dist.path}/FileSyncer-macos.dmg').writeAsStringSync('mac');
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  group('the key', () {
    test('is made once, kept for the owner alone, and only its public half '
        'is given back', () async {
      final public = await makeKey(keyFile);
      expect(base64.decode(public), hasLength(32));
      final seed = base64.decode(keyFile.readAsStringSync().trim());
      expect(seed, hasLength(32));
      expect(await publicKeyOf(seed), public);
      expect(keyFile.statSync().modeString(), 'rw-------');
    });

    test('is never made a second time: the apps people have trust the '
        'first', () async {
      await makeKey(keyFile);
      final before = keyFile.readAsStringSync();
      await expectLater(makeKey(keyFile), throwsStateError);
      expect(keyFile.readAsStringSync(), before);
    });

    test('two keys are two keys', () async {
      final other = File('${tmp.path}/other.key');
      expect(await makeKey(keyFile), isNot(await makeKey(other)));
    });
  });

  group('the version', () {
    test('is read from the pubspec', () {
      final pubspec = File('${tmp.path}/pubspec.yaml')
        ..writeAsStringSync('name: x\nversion: 1.3.0+4\nenvironment:\n');
      expect(versionOf(pubspec), ('1.3.0', 4));
    });

    test('that is not there, or has no number, is an error', () {
      final pubspec = File('${tmp.path}/pubspec.yaml')
        ..writeAsStringSync('name: x\nversion: 1.3.0\n');
      expect(() => versionOf(pubspec), throwsFormatException);
      pubspec.writeAsStringSync('name: x\n');
      expect(() => versionOf(pubspec), throwsFormatException);
    });
  });

  group('what the command line asks for', () {
    test('words and options are told apart', () {
      final (words, options) = splitArgs([
        'sign',
        '/some/dist',
        '--key=/keys/try.key',
        '--version=1.3.0+4',
        '--trust=abc=',
      ]);
      expect(words, ['sign', '/some/dist']);
      expect(options, {
        'key': '/keys/try.key',
        'version': '1.3.0+4',
        'trust': 'abc=',
      });
      final (only, none) = splitArgs(['key']);
      expect(only, ['key']);
      expect(none, isEmpty);
    });

    test('an option the tool does not know, or one without a value, is an '
        'error', () {
      expect(() => splitArgs(['sign', '--force=1']), throwsFormatException);
      expect(() => splitArgs(['sign', '--key']), throwsFormatException);
      expect(() => splitArgs(['sign', '--key=']), throwsFormatException);
    });

    test('a version given by hand is read like the pubspec\'s', () {
      expect(versionFrom('1.3.0+4'), ('1.3.0', 4));
      for (final bad in ['1.3.0', '1.3+4', 'v1.3.0+4', '1.3.0+x', '']) {
        expect(() => versionFrom(bad), throwsFormatException, reason: bad);
      }
    });
  });

  group('the file of a release', () {
    test('names the three files with their sizes and sums', () async {
      final info = await describe(dist, version: '1.3.0', build: 4);
      expect(info.version, '1.3.0');
      expect(info.build, 4);
      expect(info.files.keys, ['windows', 'android', 'macos']);
      final apk = info.files['android']!;
      expect(apk.name, 'FileSyncer-android.apk');
      expect(apk.bytes, 8);
      expect(apk.sha256, '${sha256.convert(utf8.encode('android!'))}');
      expect(info.files['windows']!.name, 'FileSyncer-windows-setup.exe');
      expect(info.files['macos']!.name, 'FileSyncer-macos.dmg');
    });

    test('is not made while one of the three is missing', () async {
      File('${dist.path}/FileSyncer-macos.dmg').deleteSync();
      await expectLater(
        describe(dist, version: '1.3.0', build: 4),
        throwsA(isA<FileSystemException>()),
      );
    });

    test('is written with its signature, which fits the key', () async {
      final public = await makeKey(keyFile);
      await publish(dist, keyFile, version: '1.3.0', build: 4, trusted: public);
      final bytes = File('${dist.path}/update.json').readAsBytesSync();
      final signature = File('${dist.path}/update.json.sig').readAsStringSync();
      expect(await signedBy(bytes, signature, public), isTrue);
      final info = UpdateInfo.parse(bytes)!;
      expect(info.version, '1.3.0');
      expect(info.build, 4);
      expect(info.files, hasLength(3));
    });

    test('is not written with a key the apps do not trust', () async {
      await makeKey(keyFile);
      final other = await makeKey(File('${tmp.path}/other.key'));
      await expectLater(
        publish(dist, keyFile, version: '1.3.0', build: 4, trusted: other),
        throwsStateError,
      );
      expect(File('${dist.path}/update.json').existsSync(), isFalse);
      expect(File('${dist.path}/update.json.sig').existsSync(), isFalse);
    });

    test('is not written without the key', () async {
      await expectLater(
        publish(dist, keyFile, version: '1.3.0', build: 4, trusted: 'x'),
        throwsA(isA<FileSystemException>()),
      );
      expect(File('${dist.path}/update.json').existsSync(), isFalse);
    });

    test('is not written for a version that is no version', () async {
      final public = await makeKey(keyFile);
      await expectLater(
        publish(dist, keyFile, version: 'v1', build: 4, trusted: public),
        throwsFormatException,
      );
      expect(File('${dist.path}/update.json').existsSync(), isFalse);
    });
  });
}
