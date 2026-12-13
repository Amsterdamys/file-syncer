/// The key one person's devices share, and what is made from it.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Announcement TXT keys and the version value of protocol 2.
const kVersionKey = 'v';
const kVersion = '2';
const kCircleKey = 'circle';
const kJoinKey = 'join';

/// What a device that has no key yet announces in place of its circle's
/// tag: `setup` with [kNotSetUp] in its announcement, `false` in its answer
/// to "who is there?". It is there so that **Check connection** on another
/// device can say "not set up yet"; such a device accepts nothing. A
/// device that is set up never says it. Devices of 2.0.0 look for their
/// own tag, or for `join`, and so pass such a device by.
const kSetUpKey = 'setup';
const kNotSetUp = '0';

/// The order n of the NIST P-256 curve.
final BigInt p256Order = BigInt.parse(
    'ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551',
    radix: 16);

/// HKDF-SHA256 (RFC 5869).
Uint8List hkdfSha256(
  List<int> ikm, {
  List<int> salt = const [],
  required List<int> info,
  required int length,
}) {
  final prk = Hmac(sha256, salt.isEmpty ? Uint8List(32) : salt)
      .convert(ikm)
      .bytes;
  final out = BytesBuilder();
  var t = <int>[];
  for (var i = 1; out.length < length; i++) {
    t = Hmac(sha256, prk).convert([...t, ...info, i]).bytes;
    out.add(t);
  }
  return Uint8List.fromList(out.toBytes().sublist(0, length));
}

String _hex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

/// The 32-byte secret shared by all of one person's devices.
class CircleKey {
  final Uint8List bytes;

  CircleKey(List<int> bytes) : bytes = Uint8List.fromList(bytes) {
    if (bytes.length != 32) {
      throw ArgumentError('A circle key is 32 bytes, not ${bytes.length}');
    }
  }

  factory CircleKey.random([Random? random]) {
    final r = random ?? Random.secure();
    return CircleKey(List.generate(32, (_) => r.nextInt(256)));
  }

  /// Null for anything that is not base64url of exactly 32 bytes.
  static CircleKey? decode(String text) {
    try {
      final bytes = base64Url.decode(base64Url.normalize(text.trim()));
      return bytes.length == 32 ? CircleKey(bytes) : null;
    } catch (_) {
      return null;
    }
  }

  /// Base64url without padding.
  String encode() => base64Url.encode(bytes).replaceAll('=', '');

  Uint8List _derive(String info, int length) =>
      hkdfSha256(bytes, info: utf8.encode(info), length: length);

  /// Public name of the circle, announced on the network.
  String get tag => _hex(_derive('file syncer tag', 8));

  /// The secret that proves membership in requests.
  String get bearer => _hex(_derive('file syncer bearer', 32));

  /// The private scalar of the circle's certificate key.
  BigInt get certificateScalar {
    final raw = _derive('file syncer certificate', 40);
    final n = raw.fold(BigInt.zero, (a, b) => (a << 8) | BigInt.from(b));
    return n % (p256Order - BigInt.one) + BigInt.one;
  }

  @override
  bool operator ==(Object other) =>
      other is CircleKey && _same(bytes, other.bytes);

  @override
  int get hashCode => Object.hashAll(bytes);

  static bool _same(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
