import 'package:screensync_protocol/circle.dart';
import 'package:test/test.dart';

String hex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('HKDF gives RFC 5869 case 1', () {
    expect(
      hex(
        hkdfSha256(
          List.filled(22, 0x0b),
          salt: List.generate(13, (i) => i),
          info: List.generate(10, (i) => 0xf0 + i),
          length: 42,
        ),
      ),
      '3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865',
    );
  });
  test('the tag, the bearer and the certificate scalar of a key', () {
    final key = CircleKey(List.generate(32, (i) => i));
    expect(key.tag, '78302caa03f90279');
    expect(
      key.bearer,
      '577accddaec8fe7ad65daf687b06c9f70dad2c75a4270292a9c8857671283dac',
    );
    expect(
      key.certificateScalar,
      BigInt.parse(
        '3e243a2b0ab2a37011a0134e81f23f1c338679ea62833cb83c5729ceb15f67df',
        radix: 16,
      ),
    );
  });
  test('another key, another tag', () {
    expect(CircleKey(List.filled(32, 0xff)).tag, 'e341b17d9ac9b568');
  });
  test('a key survives encode and decode; anything else decodes to null', () {
    final key = CircleKey.random();
    expect(CircleKey.decode(key.encode()), key);
    expect(CircleKey.decode(''), isNull);
    expect(CircleKey.decode('abc'), isNull);
    expect(CircleKey.decode('!!!!'), isNull);
    expect(key.encode().contains('='), isFalse);
  });
  test('only 32 bytes make a key', () {
    expect(() => CircleKey(List.filled(31, 1)), throwsArgumentError);
  });
}
