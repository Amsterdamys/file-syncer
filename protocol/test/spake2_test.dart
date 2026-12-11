import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/ecc/api.dart';
import 'package:pointycastle/ecc/ecc_fp.dart' as fp;
import 'package:screensync_protocol/circle.dart';
import 'package:screensync_protocol/spake2.dart';
import 'package:test/test.dart';

String hex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

Uint8List unhex(String s) => Uint8List.fromList([
  for (var i = 0; i < s.length; i += 2)
    int.parse(s.substring(i, i + 2), radix: 16),
]);

BigInt number(String s) => BigInt.parse(s, radix: 16);

Uint8List bytes32(BigInt n) => unhex(n.toRadixString(16).padLeft(64, '0'));

/// One test vector of RFC 9382, Appendix B (P256-SHA256-HKDF-HMAC), in hex,
/// split where the RFC breaks its lines. macA and macB are the RFC's
/// "A conf" and "B conf". K, TT and Hash(TT) are not repeated: Ke ‖ Ka is
/// Hash(TT), so matching keys mean a matching transcript, K included.
typedef Vector = ({
  String idA,
  String idB,
  String w,
  String x,
  String pA,
  String y,
  String pB,
  String ke,
  String ka,
  String kcA,
  String kcB,
  String macA,
  String macB,
});

const rfcVectors = <Vector>[
  (
    idA: 'server',
    idB: 'client',
    w: '2ee57912099d31560b3a44b1184b9b4866e904c49d12ac5042c97dca461b1a5f',
    x: '43dd0fd7215bdcb482879fca3220c6a968e66d70b1356cac18bb26c84a78d729',
    pA:
        '04a56fa807caaa53a4d28dbb9853b9815c61a411118a6fe516a8798434751470'
        'f9010153ac33d0d5f2047ffdb1a3e42c9b4e6be662766e1eeb4116988ede5f912c',
    y: 'dcb60106f276b02606d8ef0a328c02e4b629f84f89786af5befb0bc75b6e66be',
    pB:
        '0406557e482bd03097ad0cbaa5df82115460d951e3451962f1eaf4367a420676'
        'd09857ccbc522686c83d1852abfa8ed6e4a1155cf8f1543ceca528afb591a1e0b7',
    ke: '0e0672dc86f8e45565d338b0540abe69',
    ka: '15bdf72e2b35b5c9e5663168e960a91b',
    kcA: '00c12546835755c86d8c0db7851ae86f',
    kcB: 'a9fa3406c3b781b93d804485430ca27a',
    macA:
        '58ad4aa88e0b60d5061eb6b5dd93e80d9c4f00d127c65b3b35b1b5281f'
        'ee38f0',
    macB:
        'd3e2e547f1ae04f2dbdbf0fc4b79f8ecff2dff314b5d32fe9fcef2fb26'
        'dc459b',
  ),
  (
    idA: '',
    idB: 'client',
    w: '0548d8729f730589e579b0475a582c1608138ddf7054b73b5381c7e883e2efae',
    x: '403abbe3b1b4b9ba17e3032849759d723939a27a27b9d921c500edde18ed654b',
    pA:
        '04a897b769e681c62ac1c2357319a3d363f610839c4477720d24cbe32f5fd8'
        '5f44fb92ba966578c1b712be6962498834078262caa5b441ecfa9d4a9485720e918a',
    y: '903023b6598908936ea7c929bd761af6039577a9c3f9581064187c3049d87065',
    pB:
        '04e0f816fd1c35e22065d5556215c097e799390d16661c386e0ecc84593974'
        'a61b881a8c82327687d0501862970c64565560cb5671f696048050ca66ca5f8cc7fc',
    ke: '642f05c473c2cd79909f9a841e2f30a7',
    ka: '0bf89b18180af97353ba198789c2b963',
    kcA: 'c6be376fc7cd1301fd0a13adf3e7bffd',
    kcB: 'b7243f4ae60440a49b3f8cab3c1fba07',
    macA:
        '47d29e6666af1b7dd450d571233085d7a9866e4d49d2645e2df9754895'
        '21232b',
    macB:
        '3313c5cefc361d27fb16847a91c2a73b766ffa90a4839122a9b70a2f6b'
        'd1d6df',
  ),
  (
    idA: 'server',
    idB: '',
    w: '626e0cdc7b14c9db3e52a0b1b3a768c98e37852d5db30febe0497b14eae8c254',
    x: '07adb3db6bc623d3399726bfdbfd3d15a58ea776ab8a308b00392621291f9633',
    pA:
        '04f88fb71c99bfffaea370966b7eb99cd4be0ff1a7d335caac4211c4afd855e2'
        'e15a873b298503ad8ba1d9cbb9a392d2ba309b48bfd7879aefd0f2cea6009763b0',
    y: 'b6a4fc8dbb629d4ba51d6f91ed1532cf87adec98f25dd153a75accafafedec16',
    pB:
        '040c269d6be017dccb15182ac6bfcd9e2a14de019dd587eaf4bdfd353f031101'
        'e7cca177f8eb362a6e83e7d5e729c0732e1b528879c086f39ba0f31a9661bd34db',
    ke: '005184ff460da2ce59062c87733c299c',
    ka: '3521297d736598fc0a1127600efa1afb',
    kcA: 'f3da53604f0aeecea5a33be7bddf6edf',
    kcB: '9e3f86848736f159bd92b6e107ec6799',
    macA:
        'bc9f9bbe99f26d0b2260e6456e05a86196a3307ec6663a18bf6ac8257365'
        '33b2',
    macB:
        'c2370e1bf813b086dff0d834e74425a06e6390f48f5411900276dcccc5a2'
        '97ec',
  ),
  (
    idA: '',
    idB: '',
    w: '7bf46c454b4c1b25799527d896508afd5fc62ef4ec59db1efb49113063d70cca',
    x: '8cef65df64bb2d0f83540c53632de911b5b24b3eab6cc74a97609fd659e95473',
    pA:
        '04a65b367a3f613cf9f0654b1b28a1e3a8a40387956c8ba6063e8658563890f4'
        '6ca1ef6a676598889fc28de2950ab8120b79a5ef1ea4c9f44bc98f585634b46d66',
    y: 'd7a66f64074a84652d8d623a92e20c9675c61cb5b4f6a0063e4648a2fdc02d53',
    pB:
        '04589f13218822710d98d8b2123a079041052d9941b9cf88c6617ddb2fcc0494'
        '662eea8ba6b64692dc318250030c6af045cb738bc81ba35b043c3dcb46adf6f58d',
    ke: 'fc6374762ba5cf11f4b2caa08b2cd1b9',
    ka: '907ae0e26e8d6234318d91583cd74c86',
    kcA: '5dbd2f477166b7fb6d61febbd77a5563',
    kcB: '7689b4654407a5faeffdc8f18359d8a3',
    macA:
        'dfb4db8d48ae5a675963ea5e6c19d98d4ea028d8e898dad96ea19a80ade9'
        '5dca',
    macB:
        'd0f0609d1613138d354f7e95f19fb556bf52d751947241e8c7118df5ef0a'
        'e175',
  ),
];

final p256 = ECDomainParameters('prime256v1');
final BigInt fieldPrime = (p256.curve as fp.ECCurve).q!;

/// Whether [point] solves y² = x³ + ax + b over the field of P-256.
bool onP256(ECPoint point) {
  if (point.isInfinity) return false;
  final x = point.x!.toBigInteger()!;
  final y = point.y!.toBigInteger()!;
  final a = p256.curve.a!.toBigInteger()!;
  final b = p256.curve.b!.toBigInteger()!;
  return x < fieldPrime &&
      y < fieldPrime &&
      (y * y - (x * x * x + a * x + b)) % fieldPrime == BigInt.zero;
}

/// A [Random] that hands out [bytes] in order, one for each `nextInt(256)`.
class Bytes implements Random {
  Bytes(this.bytes);

  final List<int> bytes;
  int used = 0;

  @override
  int nextInt(int max) {
    expect(max, 256);
    return bytes[used++];
  }

  @override
  bool nextBool() => throw UnimplementedError();

  @override
  double nextDouble() => throw UnimplementedError();
}

void main() {
  final idA = utf8.encode('a1');
  final idB = utf8.encode('b2');
  Spake2 hostOf(String digits) =>
      Spake2.a(w: joinPassword(digits), idA: idA, idB: idB);
  Spake2 guestOf(String digits) =>
      Spake2.b(w: joinPassword(digits), idA: idA, idB: idB);

  for (final v in rfcVectors) {
    test("RFC 9382, Appendix B: A='${v.idA}', B='${v.idB}'", () {
      final w = number(v.w);
      final a = Spake2.a(
        w: w,
        idA: utf8.encode(v.idA),
        idB: utf8.encode(v.idB),
        secret: number(v.x),
      );
      final b = Spake2.b(
        w: w,
        idA: utf8.encode(v.idA),
        idB: utf8.encode(v.idB),
        secret: number(v.y),
      );
      expect(hex(a.share), v.pA);
      expect(hex(b.share), v.pB);
      for (final keys in [a.finish(unhex(v.pB)), b.finish(unhex(v.pA))]) {
        expect(hex(keys.ke), v.ke);
        expect(hex(keys.ka), v.ka);
        expect(hex(keys.kcA), v.kcA);
        expect(hex(keys.kcB), v.kcB);
        expect(hex(keys.macA), v.macA);
        expect(hex(keys.macB), v.macB);
      }
    });
  }

  test('M and N are the points of RFC 9382, section 6, and lie on P-256', () {
    // "For P-256", compressed as in SEC1.
    expect(
      hex(spake2M.getEncoded(true)),
      '02886e2f97ace46e55ba9dd7242579f2993b64e16ef3dcab95afd497333d8fa12f',
    );
    expect(
      hex(spake2N.getEncoded(true)),
      '03d8bbd6c639c62937b04d997f38c3770719c629d7014d49a24b4f98baa1292b49',
    );
    expect(onP256(spake2M), isTrue);
    expect(onP256(spake2N), isTrue);
  });

  test('the password of the digits', () {
    expect(
      joinPassword('418205'),
      BigInt.parse(
        '8e6c721d0e115aff267aeb83a157fc539b801b63b4448e84539e296f45690107',
        radix: 16,
      ),
    );
  });

  test('the same digits give both sides the same keys', () {
    final a = hostOf('418205');
    final b = guestOf('418205');
    final ofA = a.finish(b.share);
    final ofB = b.finish(a.share);
    expect(ofA.ke, hasLength(16));
    expect(ofA.ke, ofB.ke);
    expect(ofA.ka, ofB.ka);
    expect(ofA.kcA, ofB.kcA);
    expect(ofA.kcB, ofB.kcB);
    expect(ofA.macA, hasLength(32));
    expect(ofA.macA, ofB.macA);
    expect(ofA.macB, ofB.macB);
  });

  test('other digits, other proofs', () {
    final a = Spake2.a(
      w: joinPassword('418205'),
      idA: utf8.encode('a1'),
      idB: utf8.encode('b2'),
    );
    final b = Spake2.b(
      w: joinPassword('418206'),
      idA: utf8.encode('a1'),
      idB: utf8.encode('b2'),
    );
    expect(a.finish(b.share).macA, isNot(b.finish(a.share).macA));
  });

  test('other ids, other proofs', () {
    final a = hostOf('418205');
    final b = Spake2.b(
      w: joinPassword('418205'),
      idA: idA,
      idB: utf8.encode('b3'),
    );
    expect(a.finish(b.share).macA, isNot(b.finish(a.share).macA));
  });

  test('every handshake draws a new secret', () {
    expect(hostOf('418205').share, isNot(hostOf('418205').share));
  });

  test('a secret is drawn from 1 to n - 1', () {
    // As numbers: n and 0 are out of range and drawn again; n - 1 is taken.
    final random = Bytes([
      ...bytes32(p256Order),
      ...List.filled(32, 0),
      ...bytes32(p256Order - BigInt.one),
    ]);
    final drawn = Spake2.a(
      w: joinPassword('418205'),
      idA: idA,
      idB: idB,
      random: random,
    );
    final given = Spake2.a(
      w: joinPassword('418205'),
      idA: idA,
      idB: idB,
      secret: p256Order - BigInt.one,
    );
    expect(random.used, 96);
    expect(drawn.share, given.share);
  });

  test('a point not on the curve and the point at infinity are refused', () {
    // 65 bytes 0x04 + 64 zero bytes; and a single 0x00 byte.
    expect(
      () => hostOf('418205').finish(Uint8List(65)..[0] = 0x04),
      throwsFormatException,
    );
    expect(() => hostOf('418205').finish(Uint8List(1)), throwsFormatException);
    // A real share with one bit of y changed.
    final changed = Uint8List.fromList(guestOf('418205').share)..[64] ^= 1;
    expect(() => hostOf('418205').finish(changed), throwsFormatException);
  });

  test('a share in any other form than 0x04, x and y is refused', () {
    final share = guestOf('418205').share;
    final point = p256.curve.decodePoint(share)!;
    for (final other in [
      Uint8List(0),
      share.sublist(0, 64),
      Uint8List.fromList([...share, 0]),
      point.getEncoded(true),
      Uint8List.fromList(share)..[0] = 0x06 | (share[64] & 1),
      Uint8List.fromList(share)..[0] = 0x05,
    ]) {
      expect(
        () => hostOf('418205').finish(other),
        throwsFormatException,
        reason: hex(other),
      );
    }
  });

  test('a coordinate not below the prime of the field is refused', () {
    // (0, y) is a point of P-256. Written with x = q it would reduce to it.
    final atZero = p256.curve.decompressPoint(0, BigInt.zero).getEncoded(false);
    expect(hostOf('418205').finish(atZero).ke, hasLength(16));
    final beyond = Uint8List.fromList(atZero)
      ..setRange(1, 33, bytes32(fieldPrime));
    expect(() => hostOf('418205').finish(beyond), throwsFormatException);
  });

  test(
    'a share that takes the password out is refused: K would be infinity',
    () {
      // With w = 1, a share of N (to A) or M (to B) is all password, and
      // subtracting w·N or w·M leaves the point at infinity.
      expect(
        () => Spake2.a(
          w: BigInt.one,
          idA: idA,
          idB: idB,
        ).finish(spake2N.getEncoded(false)),
        throwsFormatException,
      );
      expect(
        () => Spake2.b(
          w: BigInt.one,
          idA: idA,
          idB: idB,
        ).finish(spake2M.getEncoded(false)),
        throwsFormatException,
      );
    },
  );

  test('a handshake finishes once: its secret is never used twice', () {
    final a = hostOf('418205');
    a.finish(guestOf('418205').share);
    expect(() => a.finish(guestOf('418205').share), throwsStateError);
  });

  test('w from 0 to n - 1 and a secret from 1 to n - 1, nothing else', () {
    final last = p256Order - BigInt.one;
    for (final w in [BigInt.zero, last]) {
      final a = Spake2.a(w: w, idA: idA, idB: idB, secret: BigInt.one);
      final b = Spake2.b(w: w, idA: idA, idB: idB);
      expect(a.finish(b.share).macA, b.finish(a.share).macA);
    }
    expect(
      () => Spake2.a(w: p256Order, idA: idA, idB: idB),
      throwsArgumentError,
    );
    expect(
      () => Spake2.b(w: BigInt.from(-1), idA: idA, idB: idB),
      throwsArgumentError,
    );
    expect(
      () => Spake2.a(w: BigInt.one, idA: idA, idB: idB, secret: BigInt.zero),
      throwsArgumentError,
    );
    expect(
      () => Spake2.b(w: BigInt.one, idA: idA, idB: idB, secret: p256Order),
      throwsArgumentError,
    );
  });
}
