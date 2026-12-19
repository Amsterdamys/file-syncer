import 'dart:math';
import 'dart:typed_data';

import 'package:screensync_protocol/x25519.dart';
import 'package:test/test.dart';

Uint8List hex(String text) => Uint8List.fromList([
  for (var i = 0; i < text.length; i += 2)
    int.parse(text.substring(i, i + 2), radix: 16),
]);

void main() {
  test('the samples of RFC 7748, section 5.2', () {
    expect(
      x25519(
        hex('a546e36bf0527c9d3b16154b82465edd62144c0ac1fc5a18506a2244ba449ac4'),
        hex('e6db6867583030db3594c1a424b15f7c726624ec26b3353b10a903a6d0ab1c4c'),
      ),
      hex('c3da55379de9c6908e94ea4df28d084f32eccf03491c71f754b4075577a28552'),
    );
    // The highest bit of what comes is not looked at.
    expect(
      x25519(
        hex('4b66e9d4d1b4673c5ad22691957d6af5c11b6421e0ea01d42ca4169e7918ba0d'),
        hex('e5210f12786811d3f4b7959d0538ae2c31dbe7106fc03c3efc4cd549c715a493'),
      ),
      hex('95cbde9476e8907d7aade45cb4b873f88b595a68799fa152e6f8f7647aac7957'),
    );
  });

  test('its sample of one thousand in a row', () {
    var secret = hex('09${'00' * 31}');
    var half = secret;
    for (var i = 0; i < 1000; i++) {
      (secret, half) = (x25519(secret, half), secret);
      if (i == 0) {
        expect(
          secret,
          hex(
            '422c8e7a6227d7bca1350b3e2bb7279f7897b87bb6854b783c60e80311ae3079',
          ),
        );
      }
    }
    expect(
      secret,
      hex('684cf59ba83309552800ef566f2f4d3c1c3887c49360e3875f2eb94d99532c51'),
    );
  });

  test('its sample of two sides, section 6.1', () {
    final a = hex(
      '77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a',
    );
    final b = hex(
      '5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb',
    );
    final publicA = x25519Half(a);
    final publicB = x25519Half(b);
    expect(
      publicA,
      hex('8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a'),
    );
    expect(
      publicB,
      hex('de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f'),
    );
    final both = hex(
      '4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742',
    );
    expect(x25519(a, publicB), both);
    expect(x25519(b, publicA), both);
  });

  test('the same as OpenSSL finds (made with node)', () {
    for (final (secret, half, common) in [
      (
        '450c714b4774263b03e577ad501d7b5b31b8f7a4729d85b28632c9e7f983c5b4',
        '402bac9a9ae679401b2d99266eda4955cb2f3351234967b71999319ceafcbb46',
        'a74ebb1fb974ea5a66b7c0aa0685506cf55931118123e515be15c16bb343ce0f',
      ),
      (
        '734fe0c33df7c6cf8de1674ce3241cd4327ad0cca7de6e093983bd48ef28874d',
        '586054079a023088b5e5840fd72379aba3101acdac7343a756c287ec4e729269',
        '84de317aac272fc0419c050aea335e734dafd95ccf6e7dd1092697d58632157a',
      ),
      (
        '529c0e55757bc518a53569b977bf5adcabeebb5ea6e79361e8c6565b26675a57',
        '9b709bd9d5de819d597023cbe6f9a33b655597414544eb63d933bedaa9297411',
        '6f74e87e6ed549dbf9b1f0b126f290d73b9f729208c82401d3c5c860cf24a378',
      ),
      (
        '45713561eeffaf273ff74a9f36baabbdaa04300f0def2fbf29a209e602fbe498',
        '9af99bbe356d5980fe53cb63f2c41f595b40307250ed262099363eab95b4323d',
        'e6b09f58db0ba6d503e75e0b3ff5c179e879a9a74b6c21adccd0c67a1a43d958',
      ),
    ]) {
      expect(x25519(hex(secret), hex(half)), hex(common));
    }
  });

  test('with a few halves everybody finds the same, and that is told', () {
    final random = Random(7);
    for (final half in [
      '00' * 32,
      '01${'00' * 31}',
      'e0eb7a7c3b41b8ae1656e3faf19fc46ada098deb9c32b1fd866205165f49b800',
      '5f9c95bca3508c24b1d0b1559c83ef5b04445cc4581c8e86d8224eddd09f1157',
      'ec${'ff' * 30}7f',
      'ed${'ff' * 30}7f',
      'ee${'ff' * 30}7f',
      'ee${'ff' * 31}',
    ]) {
      final secret = Uint8List.fromList([
        for (var i = 0; i < 32; i++) random.nextInt(256),
      ]);
      expect(x25519IsKnown(x25519(secret, hex(half))), isTrue, reason: half);
    }
    final honest = x25519Half(hex('11' * 32));
    expect(x25519IsKnown(x25519(hex('22' * 32), honest)), isFalse);
  });

  test('two sides always find the same', () {
    final random = Random(25519);
    Uint8List some() =>
        Uint8List.fromList([for (var i = 0; i < 32; i++) random.nextInt(256)]);
    for (var i = 0; i < 50; i++) {
      final a = some(), b = some();
      expect(x25519(a, x25519Half(b)), x25519(b, x25519Half(a)));
    }
  });

  test('anything but 32 bytes is refused', () {
    expect(() => x25519(Uint8List(31), Uint8List(32)), throwsArgumentError);
    expect(() => x25519(Uint8List(32), Uint8List(33)), throwsArgumentError);
    expect(() => x25519Half(Uint8List(0)), throwsArgumentError);
  });
}
