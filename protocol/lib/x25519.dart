/// X25519 (RFC 7748): two sides, each with a secret of its own, hand each
/// other its public half and find the same 32 bytes; whoever saw both
/// halves does not.
///
/// Used for what is shared by link (`link.dart`). Written here because the
/// packages this project has do not know it. It works with Dart's own big
/// numbers, whose speed depends a little on what is in them: right for a
/// secret that lives for an hour, not for one that is kept.
library;

import 'dart:typed_data';

/// The bytes of a secret, of its public half, and of what two sides find.
const kX25519 = 32;

final _prime = (BigInt.one << 255) - BigInt.from(19);
final _low255 = (BigInt.one << 255) - BigInt.one;
final _a24 = BigInt.from(121665);
final _base = Uint8List(kX25519)..[0] = 9;

/// The public half of [secret], which is any 32 random bytes.
Uint8List x25519Half(Uint8List secret) => x25519(secret, _base);

/// What the holder of [secret] has in common with the one whose public
/// half is [half].
///
/// For a few values of [half] that no honest side ever has, it is all
/// zeros, whatever [secret] is: whoever takes a [half] from a stranger
/// refuses that ([x25519IsKnown]).
Uint8List x25519(Uint8List secret, Uint8List half) {
  if (secret.length != kX25519 || half.length != kX25519) {
    throw ArgumentError(
      'A secret and a half have $kX25519 bytes, not ${secret.length} and '
      '${half.length}',
    );
  }
  final k = Uint8List.fromList(secret);
  k[0] &= 0xf8;
  k[31] = (k[31] & 0x7f) | 0x40;
  final x1 = (_number(half) & _low255) % _prime;
  var x2 = BigInt.one, z2 = BigInt.zero;
  var x3 = x1, z3 = BigInt.one;
  var swapped = false;
  // The ladder of section 5, from the highest bit down.
  for (var t = 254; t >= 0; t--) {
    final bit = (k[t >> 3] >> (t & 7)) & 1 == 1;
    if (swapped != bit) {
      (x2, x3) = (x3, x2);
      (z2, z3) = (z3, z2);
      swapped = bit;
    }
    final a = x2 + z2, b = x2 - z2;
    final aa = a * a % _prime, bb = b * b % _prime;
    final e = aa - bb;
    final da = (x3 - z3) * a % _prime, cb = (x3 + z3) * b % _prime;
    final sum = da + cb, difference = da - cb;
    x3 = sum * sum % _prime;
    z3 = x1 * (difference * difference % _prime) % _prime;
    x2 = aa * bb % _prime;
    z2 = e * (aa + _a24 * e) % _prime;
  }
  if (swapped) (x2, z2) = (x3, z3);
  return _bytes(x2 * z2.modPow(_prime - BigInt.two, _prime) % _prime);
}

/// Whether [common], which [x25519] found, is what everybody finds with
/// one of those halves, and so no secret.
bool x25519IsKnown(Uint8List common) =>
    common.fold(0, (all, byte) => all | byte) == 0;

/// The number in [bytes], the low ones first.
BigInt _number(Uint8List bytes) {
  var number = BigInt.zero;
  for (final byte in bytes.reversed) {
    number = (number << 8) | BigInt.from(byte);
  }
  return number;
}

Uint8List _bytes(BigInt number) {
  final bytes = Uint8List(kX25519);
  for (var i = 0, left = number; i < kX25519; i++, left >>= 8) {
    bytes[i] = (left & _byte).toInt();
  }
  return bytes;
}

final _byte = BigInt.from(0xff);
