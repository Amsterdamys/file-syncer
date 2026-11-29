import 'package:screensync_protocol/protocol.dart';
import 'package:test/test.dart';

void main() {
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
}
