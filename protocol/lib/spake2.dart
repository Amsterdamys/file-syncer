/// The password handshake that adds a device: SPAKE2 of RFC 9382, with the
/// P256-SHA256-HKDF-HMAC suite. A is the device that adds, B the new one;
/// both know the six digits, from which the password scalar w is made.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';
import 'package:pointycastle/ecc/api.dart';
import 'package:pointycastle/ecc/ecc_fp.dart' as fp;

import 'circle.dart';

final _p256 = ECDomainParameters('prime256v1');

/// The prime of the field of P-256: every coordinate is below it.
final BigInt _fieldPrime = (_p256.curve as fp.ECCurve).q!;

/// M and N for P-256, as RFC 9382 writes them in section 6 (compressed, as
/// in SEC1). A blinds its share with M, B with N.
@visibleForTesting
final ECPoint spake2M = _p256.curve.decodePoint(
  _unhex('02886e2f97ace46e55ba9dd7242579f2993b64e16ef3dcab95afd497333d8fa12f'),
)!;

@visibleForTesting
final ECPoint spake2N = _p256.curve.decodePoint(
  _unhex('03d8bbd6c639c62937b04d997f38c3770719c629d7014d49a24b4f98baa1292b49'),
)!;

/// The password scalar w of the six [digits]: HKDF-SHA256 of their UTF-8
/// (empty salt, info "file syncer join password", 40 bytes), as a
/// big-endian number, mod n.
BigInt joinPassword(String digits) =>
    _number(
      hkdfSha256(
        utf8.encode(digits),
        info: utf8.encode('file syncer join password'),
        length: 40,
      ),
    ) %
    p256Order;

/// What a finished handshake gives both sides alike (RFC 9382, section 4).
/// [ke] is the shared key. [ka] and the confirmation keys [kcA] and [kcB]
/// only make the proofs: [macA] is A's, [macB] is B's. A proof that arrives
/// must be compared with these in constant time.
class Spake2Keys {
  Spake2Keys._(this.ke, this.ka, this.kcA, this.kcB, this.macA, this.macB);

  final Uint8List ke, ka, kcA, kcB, macA, macB;
}

/// One side of one handshake. Its secret is drawn when it is made and is
/// used for one [finish] only: every handshake needs a new one.
class Spake2 {
  /// The adding device. Its share is w·M + x·G.
  factory Spake2.a({
    required BigInt w,
    required List<int> idA,
    required List<int> idB,
    Random? random,
    @visibleForTesting BigInt? secret,
  }) => Spake2._(true, w, idA, idB, random, secret);

  /// The new device. Its share is w·N + y·G.
  factory Spake2.b({
    required BigInt w,
    required List<int> idA,
    required List<int> idB,
    Random? random,
    @visibleForTesting BigInt? secret,
  }) => Spake2._(false, w, idA, idB, random, secret);

  Spake2._(
    this._isA,
    BigInt w,
    List<int> idA,
    List<int> idB,
    Random? random,
    BigInt? secret,
  ) : _w = _inRange(w, BigInt.zero, 'w'),
      _secret = secret == null
          ? _draw(random ?? Random.secure())
          : _inRange(secret, BigInt.one, 'The secret'),
      _idA = Uint8List.fromList(idA),
      _idB = Uint8List.fromList(idB) {
    final blind = (_isA ? spake2M : spake2N) * _w;
    _share = ((_p256.G * _secret)! + blind)!.getEncoded(false);
  }

  final bool _isA;
  final BigInt _w;
  final BigInt _secret;
  final Uint8List _idA;
  final Uint8List _idB;
  late final Uint8List _share;
  var _finished = false;

  /// What this side sends: its point, uncompressed (65 bytes).
  Uint8List get share => _share.asUnmodifiableView();

  /// The keys made with the other side's [peerShare]. A share that is not a
  /// point of P-256 as 0x04, x and y (the point at infinity has no such
  /// form), or that leaves the shared point K at infinity, is a
  /// [FormatException]. A second call is a [StateError].
  Spake2Keys finish(Uint8List peerShare) {
    if (_finished) throw StateError('A SPAKE2 handshake finishes once');
    _finished = true;
    final theirs = Uint8List.fromList(peerShare);
    final peer = _point(theirs);
    // K = x·(pB − w·N) for A, y·(pA − w·M) for B; the cofactor is 1.
    final unblinded = (peer - ((_isA ? spake2N : spake2M) * _w)!)!;
    final k = unblinded * _secret;
    if (k == null || k.isInfinity) {
      throw const FormatException('The share leaves no shared point');
    }
    final tt = _transcript([
      _idA,
      _idB,
      if (_isA) ...[_share, theirs] else ...[theirs, _share],
      k.getEncoded(false),
      _unhex(_w.toRadixString(16).padLeft(64, '0')),
    ]);
    final hash = Uint8List.fromList(sha256.convert(tt).bytes);
    final ka = hash.sublist(16);
    final kc = hkdfSha256(
      ka,
      info: utf8.encode('ConfirmationKeys'),
      length: 32,
    );
    final kcA = kc.sublist(0, 16);
    final kcB = kc.sublist(16);
    return Spake2Keys._(
      hash.sublist(0, 16),
      ka,
      kcA,
      kcB,
      _mac(kcA, tt),
      _mac(kcB, tt),
    );
  }
}

/// The point that [bytes] hold: 0x04, then x and y in 32 bytes each, both
/// below the field's prime, on the curve. Anything else is a
/// [FormatException].
ECPoint _point(Uint8List bytes) {
  if (bytes.length != 65 || bytes[0] != 0x04) {
    throw const FormatException('A share is a P-256 point as 0x04, x and y');
  }
  final x = _number(bytes.sublist(1, 33));
  final y = _number(bytes.sublist(33));
  final a = _p256.curve.a!.toBigInteger()!;
  final b = _p256.curve.b!.toBigInteger()!;
  if (x >= _fieldPrime ||
      y >= _fieldPrime ||
      (y * y - (x * x * x + a * x + b)) % _fieldPrime != BigInt.zero) {
    throw const FormatException('The share is not a point of P-256');
  }
  return _p256.curve.createPoint(x, y);
}

/// A secret scalar, uniform from 1 to n − 1: 32 random bytes as a
/// big-endian number, drawn again while it is outside (rejection sampling,
/// as RFC 9382, section 7, recommends).
BigInt _draw(Random random) {
  while (true) {
    final k = _number([for (var i = 0; i < 32; i++) random.nextInt(256)]);
    if (k >= BigInt.one && k < p256Order) return k;
  }
}

/// [value] when it is from [low] to n − 1. The error does not show the
/// value: w and the secret are secrets.
BigInt _inRange(BigInt value, BigInt low, String name) {
  if (value < low || value >= p256Order) {
    throw ArgumentError('$name is not from $low to n - 1');
  }
  return value;
}

/// TT of RFC 9382, section 3.3: each part after its length in bytes, as an
/// eight-byte little-endian number.
Uint8List _transcript(List<List<int>> parts) {
  final out = BytesBuilder(copy: false);
  for (final part in parts) {
    var length = part.length;
    for (var i = 0; i < 8; i++, length >>= 8) {
      out.addByte(length & 0xff);
    }
    out.add(part);
  }
  return out.toBytes();
}

Uint8List _mac(List<int> key, List<int> message) =>
    Uint8List.fromList(Hmac(sha256, key).convert(message).bytes);

BigInt _number(List<int> bytes) =>
    bytes.fold(BigInt.zero, (n, byte) => (n << 8) | BigInt.from(byte));

Uint8List _unhex(String hex) => Uint8List.fromList([
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
]);
