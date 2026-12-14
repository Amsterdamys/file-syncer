import 'dart:convert';

import 'package:cryptography/dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/update_info.dart';

List<int> _hex(String hex) => [
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
];

const _sum = '9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08';

Map<String, Object?> _json({
  Object? version = '1.3.0',
  Object? build = 4,
  Object? files = const {
    'windows': {
      'name': 'FileSyncer-windows-setup.exe',
      'bytes': 11256778,
      'sha256': _sum,
    },
    'android': {
      'name': 'FileSyncer-android.apk',
      'bytes': 53289473,
      'sha256': _sum,
    },
  },
}) => {'version': version, 'build': build, 'files': files};

UpdateInfo? _parse(Object? json) =>
    UpdateInfo.parse(utf8.encode(jsonEncode(json)));

Map<String, Object?> _file({
  Object? name = 'FileSyncer-android.apk',
  Object? bytes = 5,
  Object? sha256 = _sum,
}) => {'name': name, 'bytes': bytes, 'sha256': sha256};

void main() {
  group('the file that says which version is the newest', () {
    test('is read: the version, its number and the files by system', () {
      final info = _parse(_json())!;
      expect(info.version, '1.3.0');
      expect(info.build, 4);
      expect(info.files.keys, ['windows', 'android']);
      final apk = info.files['android']!;
      expect(apk.name, 'FileSyncer-android.apk');
      expect(apk.bytes, 53289473);
      expect(apk.sha256, _sum);
    });

    test('written out and read again it is the same', () {
      final info = _parse(_json())!;
      final again = UpdateInfo.parse(info.encode())!;
      expect(again.version, info.version);
      expect(again.build, info.build);
      expect(again.files['windows']!.name, 'FileSyncer-windows-setup.exe');
      expect(again.files['windows']!.bytes, 11256778);
      expect(again.files['android']!.sha256, _sum);
      // What is signed is text a person can read, ending in a new line.
      expect(utf8.decode(info.encode()), endsWith('}\n'));
      expect(utf8.decode(info.encode()), contains('\n  "build": 4'));
    });

    test('a file with no files for any system is still a version', () {
      final info = _parse(_json(files: const <String, Object?>{}))!;
      expect(info.files, isEmpty);
    });

    test('what is not such a file is nothing', () {
      expect(UpdateInfo.parse(utf8.encode('not json')), isNull);
      expect(UpdateInfo.parse(const [0xff, 0xfe, 0x00]), isNull);
      expect(UpdateInfo.parse(const []), isNull);
      expect(_parse(const [1, 2]), isNull);
      expect(_parse('1.3.0'), isNull);
      expect(_parse(_json(files: 'none')), isNull);
      expect(_parse(_json(files: null)), isNull);
    });

    test('a version that is not three numbers is nothing: it becomes part '
        'of an address', () {
      for (final bad in [
        '',
        '1.3',
        'v1.3.0',
        '1.3.0-beta',
        '1.3.0/../x',
        '1.3.0 ',
        '1..0',
        '1.3.0.1',
        '1234567.1.1',
        13,
        null,
      ]) {
        expect(_parse(_json(version: bad)), isNull, reason: '$bad');
      }
    });

    test('a number that is not a whole number above nothing is nothing', () {
      for (final bad in [0, -1, 4.5, '4', null, 1 << 40]) {
        expect(_parse(_json(build: bad)), isNull, reason: '$bad');
      }
    });

    test('a file with a name that could lead elsewhere is nothing', () {
      for (final bad in [
        '',
        '../FileSyncer.apk',
        'a/b.apk',
        r'a\b.apk',
        '.hidden',
        'name with space.apk',
        'x?y.apk',
        'a' * 101,
        7,
        null,
      ]) {
        expect(
          _parse(_json(files: {'android': _file(name: bad)})),
          isNull,
          reason: '$bad',
        );
      }
    });

    test('a file without a real size or sum is nothing', () {
      for (final bad in [0, -5, 1.5, '5', null, kUpdateMaxBytes + 1]) {
        expect(
          _parse(_json(files: {'android': _file(bytes: bad)})),
          isNull,
          reason: 'bytes $bad',
        );
      }
      for (final bad in [
        '',
        'abc',
        _sum.substring(1),
        '${_sum}0',
        _sum.toUpperCase(),
        'g${_sum.substring(1)}',
        null,
      ]) {
        expect(
          _parse(_json(files: {'android': _file(sha256: bad)})),
          isNull,
          reason: 'sha256 $bad',
        );
      }
      expect(_parse(_json(files: {'android': 'x'})), isNull);
    });

    test('a file as big as the biggest allowed is taken', () {
      expect(
        _parse(_json(files: {'android': _file(bytes: kUpdateMaxBytes)})),
        isNotNull,
      );
    });
  });

  group('what is new in a version', () {
    Map<String, Object?> withNews(Object? news) => {..._json(), 'news': news};

    test('is read, by language', () {
      final info = _parse(
        withNews({
          'en': ['Copy a text from its notification', 'Faster search'],
          'ru': ['Копирование текста из уведомления'],
        }),
      )!;
      expect(info.news.keys, ['en', 'ru']);
      expect(info.news['en'], [
        'Copy a text from its notification',
        'Faster search',
      ]);
      expect(info.news['ru'], ['Копирование текста из уведомления']);
      // The rest of the file is read as before.
      expect(info.version, '1.3.0');
      expect(info.files.keys, ['windows', 'android']);
    });

    test('a file without it is a version that says nothing of it', () {
      expect(_parse(_json())!.news, isEmpty);
      expect(_parse(_json())!.newsIn('en'), isEmpty);
    });

    test('is told in the language asked for, else in English, else not '
        'at all', () {
      final info = _parse(
        withNews({
          'en': ['One'],
          'ru': ['Один'],
          'sr': <String>[],
        }),
      )!;
      expect(info.newsIn('ru'), ['Один']);
      expect(info.newsIn('en'), ['One']);
      // A language with no lines, and one the file does not have.
      expect(info.newsIn('sr'), ['One']);
      expect(info.newsIn('de'), ['One']);

      final russianOnly = _parse(
        withNews({
          'ru': ['Один'],
        }),
      )!;
      expect(russianOnly.newsIn('ru'), ['Один']);
      expect(russianOnly.newsIn('sr'), isEmpty);
    });

    test('written out and read again it is the same', () {
      final info = _parse(
        withNews({
          'en': ['One', 'Two'],
          'sr': ['Jedan'],
        }),
      )!;
      final again = UpdateInfo.parse(info.encode())!;
      expect(again.news, info.news);
      expect(again.version, info.version);
      expect(again.files.keys, info.files.keys);
    });

    test('a version with nothing to say is written as it always was', () {
      final text = utf8.decode(_parse(_json())!.encode());
      expect(text, isNot(contains('news')));
      final emptied = utf8.decode(
        _parse(withNews({'en': <String>[]}))!.encode(),
      );
      expect(emptied, text);
    });

    test('what is not as it must be never stops the update', () {
      for (final bad in <Object?>[
        'Copy a text',
        ['Copy a text'],
        5,
        true,
        null,
      ]) {
        final info = _parse(withNews(bad));
        expect(info, isNotNull, reason: '$bad');
        expect(info!.news, isEmpty, reason: '$bad');
        expect(info.version, '1.3.0');
      }
      // A language whose lines are no list, and lines that are no text.
      final info = _parse(
        withNews({
          'en': 'Copy a text',
          'ru': [
            5,
            'Один',
            null,
            ['Два'],
            {'x': 'y'},
            'Три',
          ],
        }),
      )!;
      expect(info.news.keys, ['ru']);
      expect(info.news['ru'], ['Один', 'Три']);
    });

    test('an empty line is no line, and a language left with none is '
        'not there', () {
      final info = _parse(
        withNews({
          'en': ['', '   ', 'One', '\n'],
          'ru': ['', ' '],
        }),
      )!;
      expect(info.news, {
        'en': ['One'],
      });
    });

    test('only the first five lines are taken', () {
      expect(kNewsMost, 5);
      final info = _parse(
        withNews({
          'en': ['1', '2', '', '3', '4', '5', '6', '7'],
        }),
      )!;
      expect(info.news['en'], ['1', '2', '3', '4', '5']);
    });

    test('a line that is too long is cut, with a sign that there was '
        'more', () {
      expect(kNewsLineLength, 120);
      final exact = 'a' * kNewsLineLength;
      final info = _parse(
        withNews({
          'en': [exact, '${exact}b', '${'я' * 200} конец'],
        }),
      )!;
      final lines = info.news['en']!;
      expect(lines[0], exact);
      expect(lines[1], '$exact…');
      expect(lines[2], '${'я' * kNewsLineLength}…');
    });

    test('a long line is never cut inside a sign of two halves', () {
      const face = '😀';
      expect(face.length, 2);
      final info = _parse(
        withNews({
          'en': [face * (kNewsLineLength + 5)],
        }),
      )!;
      expect(info.news['en']!.single, '${face * kNewsLineLength}…');
    });

    test('a line stays one line: breaks and tabs become spaces', () {
      final info = _parse(
        withNews({
          'en': ['  One\ntwo\r\n\tthree   four\u0000five\u007f '],
        }),
      )!;
      expect(info.news['en'], ['One two three four five']);
    });

    test('a language is two or three small letters; what is named '
        'otherwise is left out', () {
      final info = _parse(
        withNews({
          'en': ['One'],
          'EN': ['Two'],
          'english': ['Three'],
          'e': ['Four'],
          'sr': ['Jedan'],
          'fil': ['Isa'],
          '': ['Five'],
          'e-n': ['Six'],
        }),
      )!;
      expect(info.news.keys, ['en', 'sr', 'fil']);
    });
  });

  group('the signature', () {
    // The first example of RFC 8032, section 7.1.
    final seed = _hex(
      '9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60',
    );
    final key = base64.encode(
      _hex('d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a'),
    );
    final signature = base64.encode(
      _hex(
        'e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e06522490155'
        '5fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b',
      ),
    );

    test('is Ed25519 as the standard has it', () async {
      expect(await signedBy(const [], signature, key), isTrue);
      expect(await publicKeyOf(seed), key);
      expect(await sign(const [], seed), signature);
    });

    test('made with a key fits what was signed, and nothing else', () async {
      final text = utf8.encode('{"version": "1.3.0"}\n');
      final made = await sign(text, seed);
      expect(await signedBy(text, made, key), isTrue);
      expect(
        await signedBy(utf8.encode('{"version": "1.3.1"}\n'), made, key),
        isFalse,
      );
      expect(await signedBy([...text, 0x20], made, key), isFalse);
    });

    test('made with another key does not fit', () async {
      final other = await DartEd25519().newKeyPair();
      final otherKey = base64.encode((await other.extractPublicKey()).bytes);
      final text = utf8.encode('hello');
      final made = await sign(text, seed);
      expect(await signedBy(text, made, otherKey), isFalse);
    });

    test('with the new line a file ends with, it still fits', () async {
      final text = utf8.encode('hello');
      final made = await sign(text, seed);
      expect(await signedBy(text, '$made\n', key), isTrue);
      expect(await signedBy(text, '  $made\r\n', key), isTrue);
    });

    test(
      'that is no signature, or a key that is no key, fits nothing',
      () async {
        final text = utf8.encode('hello');
        final made = await sign(text, seed);
        for (final bad in [
          '',
          'not base64 !!',
          base64.encode(const [1, 2, 3]),
          base64.encode(List.filled(64, 0)),
          base64.encode(List.filled(65, 7)),
        ]) {
          expect(await signedBy(text, bad, key), isFalse, reason: bad);
        }
        for (final bad in [
          '',
          '***',
          base64.encode(const [1, 2, 3]),
          base64.encode(List.filled(32, 0xff)),
          base64.encode(List.filled(33, 1)),
        ]) {
          expect(await signedBy(text, made, bad), isFalse, reason: bad);
        }
      },
    );

    test('the key built into the app is a key', () {
      expect(base64.decode(kUpdateKey), hasLength(32));
    });
  });

  group('the lines of the versions before the newest', () {
    const sum =
        '9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08';
    List<int> file(Object? earlier) => utf8.encode(
      jsonEncode({
        'version': '2.1.3',
        'build': 12,
        'files': {
          'android': {'name': 'a.apk', 'bytes': 10, 'sha256': sum},
        },
        'news': {
          'en': ['Newest'],
        },
        'earlier': earlier,
      }),
    );

    test('are read, the newest first, and written again', () {
      final info = UpdateInfo.parse(
        file([
          {
            'version': '2.1.2',
            'news': {
              'en': ['Folders'],
            },
          },
          {
            'version': '2.1.1',
            'news': {
              'en': ['One name'],
            },
          },
        ]),
      )!;
      expect(info.earlier.map((e) => e.version), ['2.1.2', '2.1.1']);
      expect(info.earlier.first.news['en'], ['Folders']);
      final again = UpdateInfo.parse(info.encode())!;
      expect(again.earlier.map((e) => e.version), ['2.1.2', '2.1.1']);
    });

    test('what cannot be read is left out, and the file still counts', () {
      final info = UpdateInfo.parse(
        file([
          'words',
          {
            'version': 'two',
            'news': {
              'en': ['x'],
            },
          },
          {'version': '2.1.1', 'news': {}},
          {
            'version': '2.1.0',
            'news': {
              'en': ['Video'],
            },
          },
        ]),
      )!;
      expect(info.earlier.map((e) => e.version), ['2.1.0']);
      expect(UpdateInfo.parse(file('nothing'))!.earlier, isEmpty);
    });

    test('at most ten versions are taken', () {
      final info = UpdateInfo.parse(
        file([
          for (var i = 30; i > 0; i--)
            {
              'version': '2.0.$i',
              'news': {
                'en': ['x'],
              },
            },
        ]),
      )!;
      expect(info.earlier, hasLength(kEarlierMost));
    });

    test('an app is given those later than its own version only', () {
      final info = UpdateInfo.parse(
        file([
          {
            'version': '2.1.3',
            'news': {
              'en': ['same as the newest'],
            },
          },
          {
            'version': '2.1.2',
            'news': {
              'en': ['Folders'],
            },
          },
          {
            'version': '2.1.1',
            'news': {
              'en': ['One name'],
            },
          },
          {
            'version': '2.1.0',
            'news': {
              'en': ['Video'],
            },
          },
        ]),
      )!;
      expect(info.earlierSince('2.1.0').map((e) => e.version), [
        '2.1.2',
        '2.1.1',
      ]);
      expect(info.earlierSince('2.1.2'), isEmpty);
      expect(info.earlierSince('nonsense'), isEmpty);
    });

    test('a later version is told by its numbers, not its letters', () {
      expect(versionAfter('2.10.0', '2.9.9'), isTrue);
      expect(versionAfter('2.1.2', '2.1.2'), isFalse);
      expect(versionAfter('1.9.9', '2.0.0'), isFalse);
    });
  });

  group('where the newest version is', () {
    test('the three addresses come from the one place', () {
      const from = 'https://example.org/releases/';
      expect(
        '${infoAddress(from)}',
        'https://example.org/releases/latest/download/update.json',
      );
      expect(
        '${signatureAddress(from)}',
        'https://example.org/releases/latest/download/update.json.sig',
      );
      expect(
        '${fileAddress(from, '1.3.0', 'FileSyncer-android.apk')}',
        'https://example.org/releases/download/v1.3.0/FileSyncer-android.apk',
      );
      expect('${pageAddress(from)}', 'https://example.org/releases/latest');
    });

    test('the app looks at the repository on GitHub', () {
      expect(
        kUpdateFrom,
        'https://github.com/Amsterdamys/file-syncer/releases/',
      );
    });
  });
}
