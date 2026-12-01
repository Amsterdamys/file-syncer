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
      cleanName("  Eugene's \n MacBook  ", fallback: 'x'),
      "Eugene's MacBook",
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
    const name = "Eugene's MacBook Pro ü 📱";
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
    test('cleanCode: six digits, with or without spaces around and inside',
        () {
      expect(cleanCode('483920'), '483920');
      expect(cleanCode(' 483 920 '), '483920');
      expect(cleanCode('000001'), '000001');
      for (final not in ['', '48392', '4839201', '48392a', '483-92', 'abcdef']) {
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

    test('codeToken: differs by code and by secret, and from the tag', () {
      final token = codeToken('s3cret', '483920');
      expect(token, codeToken('s3cret', '483920'));
      expect(token, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(token, isNot(codeToken('s3cret', '483921')));
      expect(token, isNot(codeToken('other', '483920')));
      expect(token, isNot(startsWith(codeTag('s3cret', '483920'))));
      expect(token, isNot(contains('s3cret')));
    });

    test('firstCode: one fixed code per secret', () {
      final code = firstCode('s3cret');
      expect(cleanCode(code), code);
      expect(firstCode('s3cret'), code);
      expect(
        {for (var i = 0; i < 50; i++) firstCode('secret $i')}.length,
        greaterThan(45),
      );
    });

    test('spacedCode shows a code in two halves', () {
      expect(spacedCode('483920'), '483 920');
      expect(spacedCode('12'), '12');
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
