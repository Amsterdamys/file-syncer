import 'dart:math';

import 'package:screensync_protocol/protocol.dart';
import 'package:test/test.dart';

void main() {
  test('a request is about files or about a text, and nothing else; on the '
      'wire a kind is its name', () {
    expect(OfferKind.values.map((kind) => kind.name), ['files', 'text']);
  });

  test('isDeviceId: only what newDeviceId makes', () {
    expect(isDeviceId(newDeviceId()), isTrue);
    expect(isDeviceId('fedcba9876543210'), isTrue);
    for (final not in [
      'screensync',
      '',
      'fedcba987654321',
      'fedcba98765432100',
      'FEDCBA9876543210',
      'fedcba987654321g',
      'fedcba9876543210 (2)',
    ]) {
      expect(isDeviceId(not), isFalse, reason: not);
    }
  });

  test('newDeviceId is 16 hex chars and differs each time', () {
    final a = newDeviceId();
    final b = newDeviceId();
    expect(a, matches(RegExp(r'^[0-9a-f]{16}$')));
    expect(b, matches(RegExp(r'^[0-9a-f]{16}$')));
    expect(a, isNot(b));
  });

  test('cleanName trims, collapses whitespace and newlines, cuts to 30 '
      'characters', () {
    expect(
      cleanName("  Jordan's \n MacBook  ", fallback: 'x'),
      "Jordan's MacBook",
    );
    expect(cleanName('ü' * 40, fallback: 'x'), 'ü' * 30);
    expect(cleanName('📱' * 40, fallback: 'x'), '📱' * 30);
    expect(cleanName('a\tb', fallback: 'x'), 'a b');
  });

  test('cleanName of blank → fallback', () {
    expect(cleanName('', fallback: 'Mac'), 'Mac');
    expect(cleanName(' \n\t ', fallback: 'Mac'), 'Mac');
  });

  test('encodeName/decodeName round-trip, and the encoded form is ASCII', () {
    const name = "Jordan's MacBook Pro ü 📱";
    final encoded = encodeName(name);
    expect(encoded.codeUnits.every((c) => c > 0x20 && c < 0x7f), isTrue);
    expect(decodeName(encoded), name);
  });

  test('a name too long for an announcement is announced cut short', () {
    final encoded = encodeName('📱' * 30);
    expect(encoded.length, lessThanOrEqualTo(200));
    final decoded = decodeName(encoded)!;
    expect(decoded, '📱' * decoded.runes.length);
    expect(decoded.runes.length, greaterThan(10));
  });

  test('decodeName of nothing usable → null', () {
    expect(decodeName(null), isNull);
    expect(decodeName(''), isNull);
    expect(decodeName('%E0%A4%A'), isNull);
    expect(decodeName('%20%20'), isNull);
  });

  test('Peer.fromJson accepts a good map and rejects bad ones', () {
    expect(
      Peer.fromJson({'id': 'ab12', 'name': 'Phone'}),
      const Peer(id: 'ab12', name: 'Phone'),
    );
    expect(Peer.fromJson({'name': 'Phone'}), isNull);
    expect(Peer.fromJson({'id': '', 'name': 'Phone'}), isNull);
    expect(Peer.fromJson({'id': 'ab12', 'name': ''}), isNull);
    expect(Peer.fromJson({'id': 'a' * 65, 'name': 'Phone'}), isNull);
    expect(Peer.fromJson({'id': 'ab12', 'name': 'n' * 201}), isNull);
    expect(Peer.fromJson({'id': 7, 'name': 'Phone'}), isNull);
    expect(Peer.fromJson('ab12'), isNull);
    expect(Peer.fromJson(null), isNull);
  });

  test('Peer.toJson gives id and name', () {
    expect(const Peer(id: 'ab12', name: 'Phone').toJson(), {
      'id': 'ab12',
      'name': 'Phone',
    });
  });

  group('codes', () {
    test('cleanCode: six digits, with or without spaces around and inside', () {
      expect(cleanCode('483920'), '483920');
      expect(cleanCode(' 483 920 '), '483920');
      expect(cleanCode('000001'), '000001');
      for (final not in [
        '',
        '48392',
        '4839201',
        '48392a',
        '483-92',
        'abcdef',
      ]) {
        expect(cleanCode(not), isNull, reason: not);
      }
    });

    test('newCode is six digits, zeros in front included', () {
      final seen = <String>{};
      for (var i = 0; i < 200; i++) {
        final code = newCode();
        expect(cleanCode(code), code);
        seen.add(code);
      }
      expect(seen.length, greaterThan(190));
      expect(newCode(_Fixed(7)), '000007');
    });

    test('codeTag: the same for the same secret and code, another one for '
        'another code or another secret, and neither is readable in it', () {
      final tag = codeTag('s3cret', '483920');
      expect(tag, codeTag('s3cret', '483920'));
      expect(tag, matches(RegExp(r'^[0-9a-f]{16}$')));
      expect(tag, isNot(codeTag('s3cret', '483921')));
      expect(tag, isNot(codeTag('other', '483920')));
      expect(tag, isNot(contains('483920')));
    });

    test('spacedCode shows a code in two halves', () {
      expect(spacedCode('483920'), '483 920');
      expect(spacedCode('12'), '12');
    });
  });

  group('the files of a request', () {
    List<OfferFile> read(Object? json, {int count = 2, int bytes = 30}) =>
        OfferFile.listFrom(json, count: count, bytes: bytes);
    const two = [
      {'name': 'a.jpg', 'bytes': 10},
      {'name': 'b.mp4', 'bytes': 20},
    ];

    test('are written as name and size, and read back in their order', () {
      const files = [OfferFile('a.jpg', 10), OfferFile('b.mp4', 20)];
      final json = [for (final file in files) file.toJson()];
      expect(json, two);
      final back = read(json);
      expect(
        [for (final f in back) (f.name, f.bytes)],
        [('a.jpg', 10), ('b.mp4', 20)],
      );
    });

    test('an empty file is a file', () {
      final back = read(
        const [
          {'name': 'empty.txt', 'bytes': 0},
        ],
        count: 1,
        bytes: 0,
      );
      expect(back.single.name, 'empty.txt');
    });

    test('more than name and size in an entry is no harm', () {
      final back = read(const [
        {'name': 'a.jpg', 'bytes': 10, 'taken': 5},
        {'name': 'b.mp4', 'bytes': 20},
      ]);
      expect(back, hasLength(2));
    });

    test('a file that lies in a folder says so, one that does not says '
        'nothing of it: a device from before folders reads the same two '
        'keys as ever', () {
      const files = [
        OfferFile('a.jpg', 10, folder: 'Trip/Day 1'),
        OfferFile('b.mp4', 20),
      ];
      final json = [for (final file in files) file.toJson()];
      expect(json, [
        {'name': 'a.jpg', 'bytes': 10, 'folder': 'Trip/Day 1'},
        {'name': 'b.mp4', 'bytes': 20},
      ]);
      expect(kOfferFolderKey, 'folder');
      final back = read(json);
      expect([for (final f in back) f.folder], ['Trip/Day 1', null]);
      expect([for (final f in back) f.name], ['a.jpg', 'b.mp4']);
    });

    test('a list from before folders has none', () {
      expect([for (final f in read(two)) f.folder], [null, null]);
    });

    test('a folder that is no usable text is no folder; the file is still '
        'listed', () {
      for (final bad in [
        7,
        '',
        true,
        ['Trip'],
        'x' * 5000,
      ]) {
        final back = read([
          {'name': 'a.jpg', 'bytes': 10, 'folder': bad},
          {'name': 'b.mp4', 'bytes': 20},
        ]);
        expect(back, hasLength(2), reason: '$bad');
        expect(back.first.folder, isNull, reason: '$bad');
      }
    });

    test('a device says that it keeps folders with one more key', () {
      expect(kFoldersKey, 'folders');
      expect(kKeepsFolders, '1');
    });

    test('a list that does not fit the request is no list', () {
      expect(read(null), isEmpty);
      expect(read('a.jpg'), isEmpty);
      expect(read(const <Object>[]), isEmpty);
      // Another number of files than the request says.
      expect(read(two, count: 3), isEmpty);
      // Sizes that do not add up to what the request says.
      expect(read(two, bytes: 31), isEmpty);
      // Something that is not a file.
      expect(read(const ['a.jpg', 'b.mp4']), isEmpty);
      expect(
        read(const [
          {'name': 'a.jpg', 'bytes': 10},
          {'name': '', 'bytes': 20},
        ]),
        isEmpty,
      );
      expect(
        read(const [
          {'name': 'a.jpg', 'bytes': 10},
          {'name': 7, 'bytes': 20},
        ]),
        isEmpty,
      );
      expect(
        read(const [
          {'name': 'a.jpg', 'bytes': 40},
          {'name': 'b.mp4', 'bytes': -10},
        ]),
        isEmpty,
      );
      expect(
        read(const [
          {'name': 'a.jpg', 'bytes': 10.0},
          {'name': 'b.mp4', 'bytes': 20},
        ]),
        isEmpty,
      );
      expect(
        read([
          {'name': 'a' * 1025, 'bytes': 10},
          {'name': 'b.mp4', 'bytes': 20},
        ]),
        isEmpty,
      );
    });

    test('a name may be as long as 1024 characters', () {
      final back = read([
        {'name': 'a' * 1024, 'bytes': 10},
        {'name': 'b.mp4', 'bytes': 20},
      ]);
      expect(back, hasLength(2));
    });

    test('three files at once, and a request of up to 256 kB', () {
      expect(kUploadsAtOnce, 3);
      expect(kMaxOfferBytes, 256 * 1024);
      expect(kFilesKey, 'files');
      expect(kAtOnceKey, 'atOnce');
      expect(kFileHeader, 'x-file');
    });
  });

  group('the type a device says it is', () {
    test('three types travel under their names, by the key "type"', () {
      expect(kTypeKey, 'type');
      expect(DeviceType.phone.wire, 'phone');
      expect(DeviceType.tablet.wire, 'tablet');
      expect(DeviceType.pc.wire, 'pc');
    });

    test('what is not known is never said', () {
      expect(DeviceType.unknown.wire, isNull);
    });

    test('each of the three is read back', () {
      for (final type in [DeviceType.phone, DeviceType.tablet, DeviceType.pc]) {
        expect(DeviceType.read(type.wire), type);
      }
    });

    test('nothing, another word, another case or another kind of value is '
        'not known', () {
      expect(DeviceType.read(null), DeviceType.unknown);
      expect(DeviceType.read(''), DeviceType.unknown);
      expect(DeviceType.read('watch'), DeviceType.unknown);
      expect(DeviceType.read('unknown'), DeviceType.unknown);
      expect(DeviceType.read('Phone'), DeviceType.unknown);
      expect(DeviceType.read(' pc'), DeviceType.unknown);
      expect(DeviceType.read(1), DeviceType.unknown);
      expect(DeviceType.read(true), DeviceType.unknown);
      expect(DeviceType.read(['pc']), DeviceType.unknown);
    });
  });
}

/// A [Random] that always gives the same number.
class _Fixed implements Random {
  _Fixed(this.value);

  final int value;

  @override
  int nextInt(int max) => value;

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;
}
