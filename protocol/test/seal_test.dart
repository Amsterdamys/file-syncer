import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/api.dart' show AEADParameters, KeyParameter;
import 'package:pointycastle/macs/poly1305.dart';
import 'package:pointycastle/stream/chacha20poly1305.dart';
import 'package:pointycastle/stream/chacha7539.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_protocol/seal.dart'
    show chachaHash, sealWithShortNonce;
import 'package:test/test.dart';

String hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

Uint8List unhex(String text) => Uint8List.fromList([
  for (var i = 0; i < text.length; i += 2)
    int.parse(text.substring(i, i + 2), radix: 16),
]);

/// `first`, `first + 1`, … [count] of them, as the published samples write
/// their keys and nonces.
Uint8List counting(int first, int count) =>
    Uint8List.fromList([for (var i = 0; i < count; i++) (first + i) & 255]);

const sunscreen =
    "Ladies and Gentlemen of the class of '99: If I could offer you only one "
    'tip for the future, sunscreen would be it.';

void main() {
  final sampleKey = counting(0x80, 32);
  final samplePurpose = unhex('50515253c0c1c2c3c4c5c6c7');

  test('the sample of RFC 8439, 2.8.2', () {
    expect(
      hex(
        sealWithShortNonce(
          sampleKey,
          unhex('070000004041424344454647'),
          utf8.encode(sunscreen),
          purpose: samplePurpose,
        ),
      ),
      'd31a8d34648e60db7b86afbc53ef7ec2a4aded51296e08fea9e2b5a736ee62d6'
      '3dbea45e8ca9671282fafb69da92728b1a71de0a9e060b2905d6a5b67ecd3b36'
      '92ddbd7f2d778b8c9803aee328091b58fab324e4fad675945585808b4831d7bc'
      '3ff4def08e4b7a9de576d26586cec64b6116'
      '1ae10b594f09e26a7e902ecbd0600691',
    );
  });

  test('the samples of the XChaCha draft, 2.2.1 and A.3.1', () {
    expect(
      hex(
        chachaHash(
          counting(0, 32),
          unhex('000000090000004a0000000031415927'),
        ).buffer.asUint8List(),
      ),
      '82413b4227b27bfed30e42508a877d73a0f9e4d58a74a853c12ec41326d3ecdc',
    );
    final sealed = seal(
      sampleKey,
      counting(0x40, 24),
      utf8.encode(sunscreen),
      purpose: samplePurpose,
    );
    expect(
      hex(sealed),
      'bd6d179d3e83d43b9576579493c0e939572a1700252bfaccbed2902c21396cbb'
      '731c7f1b0b4aa6440bf3a82f4eda7e39ae64c6708c54c216cb96b72e1213b452'
      '2f8c9ba40db5d945b11b69b982c1bb9e3f3fac2bc369488f76b2383565d3fff9'
      '21f9664c97637da9768812f615c68b13b52e'
      'c0875924c1c7987947deafd8780acf49',
    );
    expect(
      utf8.decode(
        unseal(sampleKey, counting(0x40, 24), sealed, purpose: samplePurpose)!,
      ),
      sunscreen,
    );
  });

  test('any length, as another implementation seals it', () {
    final random = Random(20261219);
    Uint8List bytes(int count) => Uint8List.fromList([
      for (var i = 0; i < count; i++) random.nextInt(256),
    ]);
    for (var i = 0; i < 200; i++) {
      final key = bytes(32);
      final nonce = bytes(12);
      final plain = bytes(i < 140 ? i : random.nextInt(1000));
      final purpose = bytes(random.nextInt(40));
      final theirs = ChaCha20Poly1305(ChaCha7539Engine(), Poly1305())
        ..init(true, AEADParameters(KeyParameter(key), 128, nonce, purpose));
      // Not its `process`: that gives nothing at all for no bytes.
      final out = Uint8List(plain.length + 16);
      final done = theirs.processBytes(plain, 0, plain.length, out, 0);
      theirs.doFinal(out, done);
      expect(
        hex(sealWithShortNonce(key, nonce, plain, purpose: purpose)),
        hex(out),
        reason: '${plain.length} bytes, a purpose of ${purpose.length}',
      );
    }
  });

  test('what is sealed opens, and only as it was sealed', () {
    final key = counting(3, 32);
    final nonce = counting(9, 24);
    for (final length in [0, 1, 15, 16, 17, 63, 64, 65, 200]) {
      final plain = counting(length, length);
      final sealed = seal(key, nonce, plain, purpose: [1, 2, 3]);
      expect(sealed.length, length + 16);
      expect(unseal(key, nonce, sealed, purpose: [1, 2, 3]), plain);
      expect(unseal(key, nonce, sealed, purpose: [1, 2, 4]), isNull);
      expect(unseal(key, nonce, sealed), isNull);
      expect(
        unseal(counting(4, 32), nonce, sealed, purpose: [1, 2, 3]),
        isNull,
      );
      expect(unseal(key, counting(8, 24), sealed, purpose: [1, 2, 3]), isNull);
      for (var at = 0; at < sealed.length; at++) {
        final changed = Uint8List.fromList(sealed)..[at] ^= 1 << (at % 8);
        expect(unseal(key, nonce, changed, purpose: [1, 2, 3]), isNull);
      }
      expect(
        unseal(
          key,
          nonce,
          Uint8List.sublistView(sealed, 0, sealed.length - 1),
          purpose: [1, 2, 3],
        ),
        isNull,
      );
    }
  });

  test('too little to be sealed at all does not open', () {
    expect(unseal(counting(0, 32), counting(0, 24), Uint8List(0)), isNull);
    expect(unseal(counting(0, 32), counting(0, 24), Uint8List(15)), isNull);
  });

  test('a key and a nonce have their one length', () {
    expect(
      () => seal(counting(0, 31), counting(0, 24), const []),
      throwsArgumentError,
    );
    expect(
      () => seal(counting(0, 32), counting(0, 12), const []),
      throwsArgumentError,
    );
    expect(
      () => PieceSealer(counting(0, 32), counting(0, 15)),
      throwsArgumentError,
    );
  });

  group('the pieces of a file', () {
    final key = counting(0, 32);
    final salt = counting(0xa0, 16);
    final purpose = utf8.encode('file syncer link file 3');
    final plain = Uint8List.fromList([for (var i = 0; i < 70; i++) i * 7]);

    Uint8List piece(int number, List<int> plain, {required bool last}) {
      final buffer = Uint8List(plain.length + 16)..setAll(0, plain);
      PieceSealer(
        key,
        salt,
        purpose: purpose,
      ).seal(number, buffer, plain.length, last: last);
      return buffer;
    }

    Uint8List nonce(int number, {required bool last}) {
      final nonce = Uint8List(24)..setAll(0, salt);
      ByteData.sublistView(nonce).setUint32(16, number, Endian.little);
      nonce[23] = last ? 1 : 0;
      return nonce;
    }

    test('are sealed in place as the page in the browser opens them', () {
      // Made with @noble/ciphers, which is what the page has.
      expect(
        hex(piece(0, plain, last: false)),
        '14cb485fe36a11fb04c014260e832fd8549d6c8a7471ff7fc0fb089d1bc96086'
        '01b974a3f5fea18288d7068396235375c71a94bc96a11c4994b8c716cc35afd5'
        'a5fd90c1d0bd'
        '1e1c2c05afdcf043d6014b98acec28cf',
      );
      expect(
        hex(piece(258, plain.sublist(0, 5), last: true)),
        '4af48b02cafbe14d6d812970652752bcfe4b327fdc',
      );
      expect(
        hex(piece(0, const [], last: true)),
        '22ace482ef81189e2f092fac85d7b5fe',
      );
    });

    test('are what seal makes with their own nonce', () {
      for (final number in [0, 1, 70000, 0xffffffff]) {
        for (final last in [false, true]) {
          expect(
            piece(number, plain, last: last),
            seal(key, nonce(number, last: last), plain, purpose: purpose),
          );
        }
      }
    });

    test('do not open in another place, nor as the last when they are not', () {
      final sealed = piece(1, plain, last: false);
      Uint8List? opened(int number, {required bool last}) =>
          unseal(key, nonce(number, last: last), sealed, purpose: purpose);
      expect(opened(1, last: false), plain);
      expect(opened(0, last: false), isNull);
      expect(opened(2, last: false), isNull);
      expect(opened(1, last: true), isNull);
    });

    test('one sealer does one after another, in a buffer used again', () {
      final sealer = PieceSealer(key, salt, purpose: purpose);
      final buffer = Uint8List(70 + 16);
      for (var number = 0; number < 5; number++) {
        final last = number == 4;
        final length = last ? 33 : 70;
        buffer.setRange(0, length, plain);
        sealer.seal(number, buffer, length, last: last);
        expect(
          unseal(
            key,
            nonce(number, last: last),
            Uint8List.sublistView(buffer, 0, length + 16),
            purpose: purpose,
          ),
          plain.sublist(0, length),
        );
      }
    });

    test('need room for what is added, and an even place in memory', () {
      final sealer = PieceSealer(key, salt);
      expect(
        () => sealer.seal(0, Uint8List(20), 5, last: true),
        throwsArgumentError,
      );
      expect(
        () => sealer.seal(
          0,
          Uint8List.sublistView(Uint8List(60), 1),
          32,
          last: true,
        ),
        throwsArgumentError,
      );
      expect(
        () => sealer.seal(-1, Uint8List(48), 32, last: true),
        throwsArgumentError,
      );
      expect(
        () => sealer.seal(0x100000000, Uint8List(48), 32, last: true),
        throwsArgumentError,
      );
    });
  });
}
