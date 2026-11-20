import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/bonjour_finder.dart';

void main() {
  test('prefers IPv4', () {
    expect(
      macUri(['fe80::1', '192.168.1.23'], 8765),
      Uri.parse('http://192.168.1.23:8765'),
    );
  });

  test('IPv6 only', () {
    expect(macUri(['fd00::5'], 8765).toString(), 'http://[fd00::5]:8765');
  });

  test('skips garbage', () {
    expect(
      macUri(['', 'nonsense', '10.0.0.7'], 8765),
      Uri.parse('http://10.0.0.7:8765'),
    );
  });

  test('skips link-local IPv6, which needs a zone to connect', () {
    expect(macUri(['fe80::1'], 8765), isNull);
    expect(
      macUri(['fe80::1', 'fd00::5'], 8765).toString(),
      'http://[fd00::5]:8765',
    );
  });

  test('nothing → null', () {
    expect(macUri([], 8765), isNull);
  });
}
