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
  group('what is new in a release', () {
    const three = {
      'en': ['Copy a text from its notification', 'Faster search'],
      'ru': ['Копирование текста из уведомления', 'Быстрый поиск'],
      'sr': ['Kopiranje teksta iz obaveštenja', 'Brža pretraga'],
    };

    File list(Object? content) => File('${tmp.path}/whats_new.json')
      ..writeAsStringSync(content is String ? content : jsonEncode(content));

    /// The message of the refusal, which must say what is wrong.
    String refusal(Object? content, {String version = '1.5.0'}) {
      try {
        newsOf(list(content), version);
      } on FormatException catch (e) {
        return e.message;
      }
      fail('was taken: $content');
    }

    test('is taken from the list, by version', () {
      final file = list({
        '1.4.0': {
          'en': ['Old'],
          'ru': ['Старое'],
          'sr': ['Staro'],
        },
        '1.5.0': three,
      });
      expect(newsOf(file, '1.5.0'), three);
      expect(newsOf(file, '1.4.0')['ru'], ['Старое']);
    });

    test('must be written for the version: without lines nothing is '
        'signed', () {
      expect(refusal({'1.4.0': three}), contains('1.5.0'));
      expect(refusal(<String, Object?>{}), contains('1.5.0'));
    });

    test('must be there in every language of the app', () {
      expect(kNewsLanguages, ['en', 'ru', 'sr']);
      for (final missing in kNewsLanguages) {
        final entry = {...three}..remove(missing);
        expect(refusal({'1.5.0': entry}), contains('"$missing"'));
        expect(
          refusal({
            '1.5.0': {...three, missing: <String>[]},
          }),
          contains('"$missing"'),
        );
      }
    });

    test('is refused in a language the app does not have', () {
      expect(
        refusal({
          '1.5.0': {
            ...three,
            'rs': ['Jedan'],
          },
        }),
        contains('"rs"'),
      );
    });

    test('is at most five lines', () {
      final five = [for (var i = 1; i <= kNewsMost; i++) 'Line $i'];
      expect(
        newsOf(
          list({
            '1.5.0': {...three, 'ru': five},
          }),
          '1.5.0',
        )['ru'],
        five,
      );
      final message = refusal({
        '1.5.0': {
          ...three,
          'ru': [...five, 'One too many'],
        },
      });
      expect(message, contains('"ru"'));
      expect(message, contains('$kNewsMost'));
    });

    test('a line is at most 120 signs', () {
      final longest = 'я' * kNewsLineLength;
      expect(
        newsOf(
          list({
            '1.5.0': {
              ...three,
              'ru': [longest],
            },
          }),
          '1.5.0',
        )['ru'],
        [longest],
      );
      final message = refusal({
        '1.5.0': {
          ...three,
          'ru': ['Короткая', '$longestя'],
        },
      });
      expect(message, contains('"ru"'));
      expect(message, contains('line 2'));
      expect(message, contains('$kNewsLineLength'));
    });

    test('a line is text, says something, stands on one line and has no '
        'empty room around it', () {
      for (final bad in <Object?>[
        '',
        '   ',
        'Two\nlines',
        'A\ttab',
        ' Room before',
        'Room after ',
        'Two  spaces',
        5,
        null,
        ['A list'],
      ]) {
        final message = refusal({
          '1.5.0': {
            ...three,
            'sr': ['Dobro', bad],
          },
        });
        expect(message, contains('"sr"'), reason: '$bad');
        expect(message, contains('line 2'), reason: '$bad');
      }
    });

    test('is refused when the file is no such list', () {
      expect(refusal('not json'), contains('whats_new.json'));
      expect(refusal(['1.5.0']), contains('whats_new.json'));
      expect(refusal({'1.5.0': 'Copy a text'}), contains('1.5.0'));
      expect(
        refusal({
          '1.5.0': {...three, 'en': 'Copy a text'},
        }),
        contains('"en"'),
      );
      expect(
        () => newsOf(File('${tmp.path}/nothing.json'), '1.5.0'),
        throwsA(isA<FileSystemException>()),
      );
    });

    test('of the versions before it comes along, the newest first, for '
        'apps that skipped them', () async {
      Map<String, List<String>> one(String word) => {
        'en': [word],
        'ru': [word],
        'sr': [word],
      };
      final file = list({
        '1.4.0': one('four'),
        '1.10.0': one('ten'),
        '1.5.0': three,
        '1.9.0': one('nine'),
        '2.0.0': one('later than the one signed'),
      });
      final earlier = earlierOf(file, '1.10.0');
      expect(earlier.map((e) => e.version), ['1.9.0', '1.5.0', '1.4.0']);
      expect(earlier.first.news['en'], ['nine']);
      expect(earlierOf(file, '1.4.0'), isEmpty);

      final public = await makeKey(keyFile);
      await publish(
        dist,
        keyFile,
        version: '1.10.0',
        build: 9,
        trusted: public,
        news: one('ten'),
        earlier: earlier,
      );
      final info = UpdateInfo.parse(
        File('${dist.path}/update.json').readAsBytesSync(),
      )!;
      expect(info.earlierSince('1.5.0').map((e) => e.version), ['1.9.0']);
    });

    test('at most ten versions before it come along', () {
      final file = list({
        for (var i = 1; i <= 30; i++)
          '1.$i.0': {
            'en': ['x'],
            'ru': ['x'],
            'sr': ['x'],
          },
      });
      final earlier = earlierOf(file, '1.30.0');
      expect(earlier, hasLength(kEarlierMost));
      expect(earlier.first.version, '1.29.0');
    });

    test('goes into the file of the release', () async {
      final info = await describe(
        dist,
        version: '1.5.0',
        build: 6,
        news: three,
      );
      expect(info.news, three);
      expect((await describe(dist, version: '1.5.0', build: 6)).news, isEmpty);
    });

    test('is signed with the rest, and read back by the app as it was '
        'written', () async {
      final public = await makeKey(keyFile);
      await publish(
        dist,
        keyFile,
        version: '1.5.0',
        build: 6,
        trusted: public,
        news: three,
      );
      final bytes = File('${dist.path}/update.json').readAsBytesSync();
      final signature = File('${dist.path}/update.json.sig').readAsStringSync();
      expect(await signedBy(bytes, signature, public), isTrue);
      final info = UpdateInfo.parse(bytes)!;
      expect(info.news, three);
      expect(info.newsIn('sr'), three['sr']);
      expect(info.files, hasLength(3));
    });

    test('a release signed without it has a file as before', () async {
      final public = await makeKey(keyFile);
      await publish(dist, keyFile, version: '1.5.0', build: 6, trusted: public);
      final text = File('${dist.path}/update.json').readAsStringSync();
      expect(text, isNot(contains('news')));
    });

    test('lines the app would read otherwise than they are written are '
        'not signed', () async {
      final public = await makeKey(keyFile);
      await expectLater(
        publish(
          dist,
          keyFile,
          version: '1.5.0',
          build: 6,
          trusted: public,
          news: {
            'en': ['a' * (kNewsLineLength + 1)],
          },
        ),
        throwsFormatException,
      );
      expect(File('${dist.path}/update.json').existsSync(), isFalse);
      expect(File('${dist.path}/update.json.sig').existsSync(), isFalse);
    });

    test('the command line can name another list, or none', () {
      final (_, options) = splitArgs(['sign', '--news=/tmp/try.json']);
      expect(options, {'news': '/tmp/try.json'});
      expect(newsFile(null)!.path, '../tool/whats_new.json');
      expect(newsFile('/tmp/try.json')!.path, '/tmp/try.json');
      expect(newsFile('none'), isNull);
    });

    test('the list in the repository has lines for the version in the '
        'pubspec, and every version in it is as it must be', () {
      final file = File('../tool/whats_new.json');
      final (version, _) = versionOf(File('pubspec.yaml'));
      expect(newsOf(file, version).keys, kNewsLanguages);
      final all = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      for (final each in all.keys) {
        expect(() => versionFrom('$each+1'), returnsNormally, reason: each);
        expect(newsOf(file, each).keys, kNewsLanguages, reason: each);
      }
    });
  });
}
