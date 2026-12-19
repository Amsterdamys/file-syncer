/// Sealing with XChaCha20-Poly1305 (RFC 8439, and
/// draft-irtf-cfrg-xchacha-03 for the long nonce): what is sealed can be
/// read, and is accepted, only with the key.
///
/// Used for what is shared by link ([LinkKey] in `link.dart`), where the
/// other side is a page in a browser: over plain HTTP a browser offers a
/// page no cipher of its own, and the one the page brings
/// (`@noble/ciphers`) has this one. Written here because a whole file goes
/// through it: `pointycastle` and `cryptography` seal 13 to 24 MB a second
/// on the build Mac, this over 200. The tests hold it against the published
/// samples, against `pointycastle`, and against what the page's own
/// library made.
library;

import 'dart:typed_data';

import 'package:meta/meta.dart' show visibleForTesting;

import 'join.dart' show sameBytes;

/// The bytes of a key, of a nonce, and of the tag at a seal's end.
const kSealKey = 32;
const kSealNonce = 24;
const kSealTag = 16;

/// [plain] sealed with [key] under [nonce], which must never be used twice
/// with one key (24 random bytes never are). [purpose] is not in the seal,
/// and the seal opens only for the same purpose. The result is
/// [kSealTag] longer than [plain].
Uint8List seal(
  Uint8List key,
  Uint8List nonce,
  List<int> plain, {
  List<int> purpose = const [],
}) {
  _check(key, kSealKey, 'key');
  _check(nonce, kSealNonce, 'nonce');
  final cipher = _ChaChaPoly(
    chachaHash(key, Uint8List.sublistView(nonce, 0, 16)),
    purpose,
  )..nonce(0, _word(nonce, 16), _word(nonce, 20));
  final out = Uint8List(plain.length + kSealTag)..setAll(0, plain);
  cipher.seal(out, plain.length);
  return out;
}

/// What [sealed] holds, or `null` when it was not sealed with [key] under
/// [nonce] for [purpose], or was changed since.
Uint8List? unseal(
  Uint8List key,
  Uint8List nonce,
  List<int> sealed, {
  List<int> purpose = const [],
}) {
  _check(key, kSealKey, 'key');
  _check(nonce, kSealNonce, 'nonce');
  if (sealed.length < kSealTag) return null;
  final cipher = _ChaChaPoly(
    chachaHash(key, Uint8List.sublistView(nonce, 0, 16)),
    purpose,
  )..nonce(0, _word(nonce, 16), _word(nonce, 20));
  final bytes = Uint8List.fromList(sealed);
  final length = bytes.length - kSealTag;
  return cipher.unseal(bytes, length)
      ? Uint8List.sublistView(bytes, 0, length)
      : null;
}

/// Seals a long thing piece by piece, with one key and one [salt] for all
/// of it, so that a piece opens only in its own place, and the last one
/// only as the last: pieces cannot be exchanged, left out or cut off
/// unseen.
///
/// Piece n is [seal]ed under the nonce that is the salt, n in 32 bits, the
/// low ones first, three zero bytes, and 1 for the last piece or 0.
class PieceSealer {
  /// [salt] must never be used twice with one [key]: 16 random bytes.
  PieceSealer(Uint8List key, Uint8List salt, {List<int> purpose = const []})
    : _cipher = _ChaChaPoly(_hashOf(key, salt), purpose);

  static Uint32List _hashOf(Uint8List key, Uint8List salt) {
    _check(key, kSealKey, 'key');
    _check(salt, 16, 'salt');
    return chachaHash(key, salt);
  }

  final _ChaChaPoly _cipher;

  /// Seals the first [length] bytes of [buffer] where they are, as piece
  /// number [piece], and writes the tag after them: [buffer] has room for
  /// [kSealTag] more, and begins at a multiple of four in its memory.
  void seal(int piece, Uint8List buffer, int length, {required bool last}) {
    if (piece < 0 || piece > 0xffffffff) {
      throw ArgumentError.value(piece, 'piece');
    }
    if (buffer.length < length + kSealTag || buffer.offsetInBytes % 4 != 0) {
      throw ArgumentError('A buffer of ${buffer.length} bytes for $length');
    }
    _cipher
      ..nonce(0, piece, last ? 0x01000000 : 0)
      ..seal(buffer, length);
  }
}

/// ChaCha20-Poly1305 with the nonce of 12 bytes that RFC 8439 gives it:
/// what the published samples and the other implementations are held
/// against. Nothing else uses it.
@visibleForTesting
Uint8List sealWithShortNonce(
  Uint8List key,
  Uint8List nonce,
  List<int> plain, {
  List<int> purpose = const [],
}) {
  _check(key, kSealKey, 'key');
  _check(nonce, 12, 'nonce');
  final words = Uint32List(8);
  for (var i = 0; i < 8; i++) {
    words[i] = _word(key, i * 4);
  }
  final out = Uint8List(plain.length + kSealTag)..setAll(0, plain);
  _ChaChaPoly(words, purpose)
    ..nonce(_word(nonce, 0), _word(nonce, 4), _word(nonce, 8))
    ..seal(out, plain.length);
  return out;
}

/// HChaCha20: the key that stands for [key] and the first 16 bytes of a
/// long nonce. For this package and its tests only.
Uint32List chachaHash(Uint8List key, Uint8List nonce) {
  final k = Uint32List(8);
  for (var i = 0; i < 8; i++) {
    k[i] = _word(key, i * 4);
  }
  final out = Uint32List(16);
  _rounds(
    k,
    _word(nonce, 0),
    _word(nonce, 4),
    _word(nonce, 8),
    _word(nonce, 12),
    out,
    16,
    added: false,
  );
  return Uint32List(8)
    ..setRange(0, 4, out)
    ..setRange(4, 8, out, 12);
}

void _check(Uint8List bytes, int length, String what) {
  if (bytes.length != length) {
    throw ArgumentError('A $what has $length bytes, not ${bytes.length}');
  }
}

/// The word of four bytes at [at], the low ones first.
int _word(Uint8List bytes, int at) =>
    bytes[at] |
    (bytes[at + 1] << 8) |
    (bytes[at + 2] << 16) |
    (bytes[at + 3] << 24);

const _m = 0xffffffff;

/// ChaCha20 with Poly1305 over it, for one key, one purpose, and one nonce
/// after another.
///
/// The bytes are worked on as words of 32 bits where they lie, which is
/// right as long as the processor keeps the low byte first: every one that
/// the app runs on does.
class _ChaChaPoly {
  _ChaChaPoly(this._key, List<int> purpose)
    : _purpose = _padded(purpose),
      _purposeLength = purpose.length;

  final Uint32List _key;

  /// The purpose with zeros after it up to a multiple of 16 bytes.
  final Uint32List _purpose;
  final int _purposeLength;
  int _n0 = 0, _n1 = 0, _n2 = 0;

  /// The last part of something whose length is no multiple of 64, and the
  /// keystream's first block, which is Poly1305's key.
  final _tail = Uint32List(16);
  final _once = Uint32List(16);
  final _lengths = Uint32List(4);

  static Uint32List _padded(List<int> bytes) => (Uint8List(
    (bytes.length + 15) & ~15,
  )..setAll(0, bytes)).buffer.asUint32List();

  void nonce(int n0, int n1, int n2) {
    _n0 = n0 & _m;
    _n1 = n1 & _m;
    _n2 = n2 & _m;
  }

  /// Seals [length] bytes of [bytes] in place and writes the tag after
  /// them.
  void seal(Uint8List bytes, int length) {
    _cipher(bytes, length);
    bytes.setRange(length, length + kSealTag, _tag(bytes, length));
  }

  /// Opens [length] bytes of [bytes] in place, when the tag after them is
  /// right; otherwise leaves them as they are and answers `false`.
  bool unseal(Uint8List bytes, int length) {
    final tag = Uint8List.sublistView(bytes, length, length + kSealTag);
    if (!sameBytes(_tag(bytes, length), tag)) return false;
    _cipher(bytes, length);
    return true;
  }

  void _cipher(Uint8List bytes, int length) {
    final whole = length & ~63;
    if (whole > 0) {
      final words = bytes.buffer.asUint32List(bytes.offsetInBytes, whole >> 2);
      _rounds(_key, 1, _n0, _n1, _n2, words, whole >> 2);
    }
    if (whole == length) return;
    final tail = _tail.buffer.asUint8List()
      ..fillRange(0, 64, 0)
      ..setRange(0, length - whole, bytes, whole);
    _rounds(_key, 1 + (whole >> 6), _n0, _n1, _n2, _tail, 16);
    bytes.setRange(whole, length, tail);
  }

  Uint8List _tag(Uint8List bytes, int length) {
    _once.fillRange(0, 16, 0);
    _rounds(_key, 0, _n0, _n1, _n2, _once, 16);
    final whole = length & ~15;
    final poly = _Poly1305(_once)
      ..add(_purpose, _purpose.length)
      ..add(
        bytes.buffer.asUint32List(bytes.offsetInBytes, whole >> 2),
        whole >> 2,
      );
    if (whole < length) {
      _tail.buffer.asUint8List()
        ..fillRange(0, 16, 0)
        ..setRange(0, length - whole, bytes, whole);
      poly.add(_tail, 4);
    }
    _lengths
      ..[0] = _purposeLength & _m
      ..[1] = _purposeLength >> 32
      ..[2] = length & _m
      ..[3] = length >> 32;
    poly.add(_lengths, 4);
    return poly.end();
  }
}

/// ChaCha20: changes [words] words of [io], a multiple of 16, with the
/// keystream of [k] from block [c] on. Without [added] the block's own
/// start is not added to it at its end, as HChaCha20 has it: [io] is then
/// the state itself.
void _rounds(
  Uint32List k,
  int c,
  int n0,
  int n1,
  int n2,
  Uint32List io,
  int words, {
  bool added = true,
}) {
  final k0 = k[0], k1 = k[1], k2 = k[2], k3 = k[3];
  final k4 = k[4], k5 = k[5], k6 = k[6], k7 = k[7];
  for (var at = 0; at < words; at += 16) {
    var a0 = 0x61707865, a1 = 0x3320646e, a2 = 0x79622d32, a3 = 0x6b206574;
    var b0 = k0, b1 = k1, b2 = k2, b3 = k3;
    var c0 = k4, c1 = k5, c2 = k6, c3 = k7;
    var d0 = c, d1 = n0, d2 = n1, d3 = n2;
    for (var i = 0; i < 10; i++) {
      // The four columns.
      a0 = (a0 + b0) & _m;
      d0 ^= a0;
      d0 = ((d0 << 16) | (d0 >> 16)) & _m;
      c0 = (c0 + d0) & _m;
      b0 ^= c0;
      b0 = ((b0 << 12) | (b0 >> 20)) & _m;
      a0 = (a0 + b0) & _m;
      d0 ^= a0;
      d0 = ((d0 << 8) | (d0 >> 24)) & _m;
      c0 = (c0 + d0) & _m;
      b0 ^= c0;
      b0 = ((b0 << 7) | (b0 >> 25)) & _m;

      a1 = (a1 + b1) & _m;
      d1 ^= a1;
      d1 = ((d1 << 16) | (d1 >> 16)) & _m;
      c1 = (c1 + d1) & _m;
      b1 ^= c1;
      b1 = ((b1 << 12) | (b1 >> 20)) & _m;
      a1 = (a1 + b1) & _m;
      d1 ^= a1;
      d1 = ((d1 << 8) | (d1 >> 24)) & _m;
      c1 = (c1 + d1) & _m;
      b1 ^= c1;
      b1 = ((b1 << 7) | (b1 >> 25)) & _m;

      a2 = (a2 + b2) & _m;
      d2 ^= a2;
      d2 = ((d2 << 16) | (d2 >> 16)) & _m;
      c2 = (c2 + d2) & _m;
      b2 ^= c2;
      b2 = ((b2 << 12) | (b2 >> 20)) & _m;
      a2 = (a2 + b2) & _m;
      d2 ^= a2;
      d2 = ((d2 << 8) | (d2 >> 24)) & _m;
      c2 = (c2 + d2) & _m;
      b2 ^= c2;
      b2 = ((b2 << 7) | (b2 >> 25)) & _m;

      a3 = (a3 + b3) & _m;
      d3 ^= a3;
      d3 = ((d3 << 16) | (d3 >> 16)) & _m;
      c3 = (c3 + d3) & _m;
      b3 ^= c3;
      b3 = ((b3 << 12) | (b3 >> 20)) & _m;
      a3 = (a3 + b3) & _m;
      d3 ^= a3;
      d3 = ((d3 << 8) | (d3 >> 24)) & _m;
      c3 = (c3 + d3) & _m;
      b3 ^= c3;
      b3 = ((b3 << 7) | (b3 >> 25)) & _m;

      // The four diagonals.
      a0 = (a0 + b1) & _m;
      d3 ^= a0;
      d3 = ((d3 << 16) | (d3 >> 16)) & _m;
      c2 = (c2 + d3) & _m;
      b1 ^= c2;
      b1 = ((b1 << 12) | (b1 >> 20)) & _m;
      a0 = (a0 + b1) & _m;
      d3 ^= a0;
      d3 = ((d3 << 8) | (d3 >> 24)) & _m;
      c2 = (c2 + d3) & _m;
      b1 ^= c2;
      b1 = ((b1 << 7) | (b1 >> 25)) & _m;

      a1 = (a1 + b2) & _m;
      d0 ^= a1;
      d0 = ((d0 << 16) | (d0 >> 16)) & _m;
      c3 = (c3 + d0) & _m;
      b2 ^= c3;
      b2 = ((b2 << 12) | (b2 >> 20)) & _m;
      a1 = (a1 + b2) & _m;
      d0 ^= a1;
      d0 = ((d0 << 8) | (d0 >> 24)) & _m;
      c3 = (c3 + d0) & _m;
      b2 ^= c3;
      b2 = ((b2 << 7) | (b2 >> 25)) & _m;

      a2 = (a2 + b3) & _m;
      d1 ^= a2;
      d1 = ((d1 << 16) | (d1 >> 16)) & _m;
      c0 = (c0 + d1) & _m;
      b3 ^= c0;
      b3 = ((b3 << 12) | (b3 >> 20)) & _m;
      a2 = (a2 + b3) & _m;
      d1 ^= a2;
      d1 = ((d1 << 8) | (d1 >> 24)) & _m;
      c0 = (c0 + d1) & _m;
      b3 ^= c0;
      b3 = ((b3 << 7) | (b3 >> 25)) & _m;

      a3 = (a3 + b0) & _m;
      d2 ^= a3;
      d2 = ((d2 << 16) | (d2 >> 16)) & _m;
      c1 = (c1 + d2) & _m;
      b0 ^= c1;
      b0 = ((b0 << 12) | (b0 >> 20)) & _m;
      a3 = (a3 + b0) & _m;
      d2 ^= a3;
      d2 = ((d2 << 8) | (d2 >> 24)) & _m;
      c1 = (c1 + d2) & _m;
      b0 ^= c1;
      b0 = ((b0 << 7) | (b0 >> 25)) & _m;
    }
    if (added) {
      a0 += 0x61707865;
      a1 += 0x3320646e;
      a2 += 0x79622d32;
      a3 += 0x6b206574;
      b0 += k0;
      b1 += k1;
      b2 += k2;
      b3 += k3;
      c0 += k4;
      c1 += k5;
      c2 += k6;
      c3 += k7;
      d0 += c;
      d1 += n0;
      d2 += n1;
      d3 += n2;
    }
    // A list of 32-bit words keeps the low 32 bits of what is put into it.
    io[at] ^= a0;
    io[at + 1] ^= a1;
    io[at + 2] ^= a2;
    io[at + 3] ^= a3;
    io[at + 4] ^= b0;
    io[at + 5] ^= b1;
    io[at + 6] ^= b2;
    io[at + 7] ^= b3;
    io[at + 8] ^= c0;
    io[at + 9] ^= c1;
    io[at + 10] ^= c2;
    io[at + 11] ^= c3;
    io[at + 12] ^= d0;
    io[at + 13] ^= d1;
    io[at + 14] ^= d2;
    io[at + 15] ^= d3;
    c = (c + 1) & _m;
  }
}

/// Poly1305 over whole blocks of 16 bytes, which is all that the sealing
/// above gives it. Its numbers are kept in five parts of 26 bits, so that
/// no product or sum of them outgrows the 63 bits of a Dart integer.
class _Poly1305 {
  /// [once] is the first block of the keystream: r, then s.
  _Poly1305(Uint32List once)
    : _r0 = once[0] & 0x3ffffff,
      _r1 = ((once[0] >> 26) | (once[1] << 6)) & 0x3ffff03,
      _r2 = ((once[1] >> 20) | (once[2] << 12)) & 0x3ffc0ff,
      _r3 = ((once[2] >> 14) | (once[3] << 18)) & 0x3f03fff,
      _r4 = (once[3] >> 8) & 0x00fffff,
      _s0 = once[4],
      _s1 = once[5],
      _s2 = once[6],
      _s3 = once[7];

  static const _l = 0x3ffffff;
  final int _r0, _r1, _r2, _r3, _r4;
  final int _s0, _s1, _s2, _s3;
  int _h0 = 0, _h1 = 0, _h2 = 0, _h3 = 0, _h4 = 0;

  /// Adds the first [words] words of [data], a multiple of 4.
  void add(Uint32List data, int words) {
    final r0 = _r0, r1 = _r1, r2 = _r2, r3 = _r3, r4 = _r4;
    final s1 = r1 * 5, s2 = r2 * 5, s3 = r3 * 5, s4 = r4 * 5;
    var h0 = _h0, h1 = _h1, h2 = _h2, h3 = _h3, h4 = _h4;
    for (var at = 0; at < words; at += 4) {
      final t0 = data[at], t1 = data[at + 1];
      final t2 = data[at + 2], t3 = data[at + 3];
      h0 += t0 & _l;
      h1 += ((t0 >> 26) | (t1 << 6)) & _l;
      h2 += ((t1 >> 20) | (t2 << 12)) & _l;
      h3 += ((t2 >> 14) | (t3 << 18)) & _l;
      h4 += (t3 >> 8) | 0x1000000;
      final d0 = h0 * r0 + h1 * s4 + h2 * s3 + h3 * s2 + h4 * s1;
      var d1 = h0 * r1 + h1 * r0 + h2 * s4 + h3 * s3 + h4 * s2;
      var d2 = h0 * r2 + h1 * r1 + h2 * r0 + h3 * s4 + h4 * s3;
      var d3 = h0 * r3 + h1 * r2 + h2 * r1 + h3 * r0 + h4 * s4;
      var d4 = h0 * r4 + h1 * r3 + h2 * r2 + h3 * r1 + h4 * r0;
      h0 = d0 & _l;
      d1 += d0 >> 26;
      h1 = d1 & _l;
      d2 += d1 >> 26;
      h2 = d2 & _l;
      d3 += d2 >> 26;
      h3 = d3 & _l;
      d4 += d3 >> 26;
      h4 = d4 & _l;
      h0 += (d4 >> 26) * 5;
      h1 += h0 >> 26;
      h0 &= _l;
    }
    _h0 = h0;
    _h1 = h1;
    _h2 = h2;
    _h3 = h3;
    _h4 = h4;
  }

  /// The tag of all that was added.
  Uint8List end() {
    var h0 = _h0, h1 = _h1, h2 = _h2, h3 = _h3, h4 = _h4;
    h2 += h1 >> 26;
    h1 &= _l;
    h3 += h2 >> 26;
    h2 &= _l;
    h4 += h3 >> 26;
    h3 &= _l;
    h0 += (h4 >> 26) * 5;
    h4 &= _l;
    h1 += h0 >> 26;
    h0 &= _l;
    // What is left when 2^130 - 5 is taken away, when it can be.
    var g0 = h0 + 5;
    var g1 = h1 + (g0 >> 26);
    g0 &= _l;
    var g2 = h2 + (g1 >> 26);
    g1 &= _l;
    var g3 = h3 + (g2 >> 26);
    g2 &= _l;
    final g4 = h4 + (g3 >> 26) - (1 << 26);
    g3 &= _l;
    // Which of the two it is, without a branch: all ones for the second.
    final take = ~(g4 >> 63);
    h0 = (h0 & ~take) | (g0 & take);
    h1 = (h1 & ~take) | (g1 & take);
    h2 = (h2 & ~take) | (g2 & take);
    h3 = (h3 & ~take) | (g3 & take);
    h4 = (h4 & ~take) | (g4 & take);
    var f = ((h0 | (h1 << 26)) & _m) + _s0;
    final words = Uint32List(4)..[0] = f;
    f = (((h1 >> 6) | (h2 << 20)) & _m) + _s1 + (f >> 32);
    words[1] = f;
    f = (((h2 >> 12) | (h3 << 14)) & _m) + _s2 + (f >> 32);
    words[2] = f;
    f = (((h3 >> 18) | (h4 << 8)) & _m) + _s3 + (f >> 32);
    words[3] = f;
    return words.buffer.asUint8List();
  }
}
