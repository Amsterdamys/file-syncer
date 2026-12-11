/// The certificate every device of a circle makes from the circle's key, and
/// the check that a certificate a server shows is the circle's.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:basic_utils/basic_utils.dart';
import 'package:pointycastle/asn1.dart';

import 'circle.dart';

const _idEcPublicKey = '1.2.840.10045.2.1';
const _prime256v1 = '1.2.840.10045.3.1.7';

// basic_utils writes both dates as UTCTime, which X.509 allows only up to 2049
// (36500 days from now wrapped to 2026 and gave an expired certificate). So the
// certificate is valid from 2020-01-01 to 2049-12-31, the longest correct span.
// Nobody checks the dates; they only have to be well formed.
final _notBefore = DateTime.utc(2020);
final _validDays = DateTime.utc(2049, 12, 31).difference(_notBefore).inDays;

/// The circle's identity on the network: a P-256 key pair derived from the
/// circle key, and a self-signed certificate for it. Every device of the
/// circle makes the same key pair, so each can tell a server of its own
/// circle by the public key alone.
class CircleIdentity {
  /// The public key as an uncompressed point (65 bytes).
  final Uint8List publicPoint;
  final String certificatePem;
  final String privateKeyPem;

  CircleIdentity._(this.publicPoint, this.certificatePem, this.privateKeyPem);

  static CircleIdentity of(CircleKey key) {
    final params = ECDomainParameters('prime256v1');
    final priv = ECPrivateKey(key.certificateScalar, params);
    final pub = ECPublicKey(params.G * key.certificateScalar, params);
    final csr = X509Utils.generateEccCsrPem({'CN': 'File Syncer'}, priv, pub);
    final certificate = X509Utils.generateSelfSignedCertificate(
      priv,
      csr,
      _validDays,
      notBefore: _notBefore,
    );
    return CircleIdentity._(
      pub.Q!.getEncoded(false),
      certificate,
      CryptoUtils.encodeEcPrivateKeyToPem(priv),
    );
  }

  /// A TLS server context with the circle's certificate. No roots are trusted:
  /// clients check the certificate with [holdsCircleKey].
  SecurityContext serverContext() => SecurityContext(withTrustedRoots: false)
    ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2
    ..useCertificateChainBytes(utf8.encode(certificatePem))
    ..usePrivateKeyBytes(utf8.encode(privateKeyPem));
}

/// True only when [certificateDer] carries, as its public key, exactly the
/// circle's: id-ecPublicKey on prime256v1 with [CircleIdentity.publicPoint].
/// Names, dates and the signer play no part. False for anything else,
/// including bytes that are not a certificate.
bool holdsCircleKey(Uint8List certificateDer, CircleIdentity identity) {
  try {
    final certificate = ASN1Parser(certificateDer).nextObject();
    if (certificate is! ASN1Sequence) return false;
    // The parser accepts truncated input: the declared length must fit exactly.
    if (certificate.valueStartPosition + certificate.valueByteLength! !=
        certificateDer.length) {
      return false;
    }
    final tbs = certificate.elements?.first;
    if (tbs is! ASN1Sequence) return false;
    final fields = tbs.elements!;
    // [0] version is present in v3 (and v2) certificates: then the key is 7th.
    final hasVersion = fields.first.tag == 0xA0;
    final index = hasVersion ? 6 : 5;
    if (fields.length <= index) return false;
    final spki = fields[index];
    if (spki is! ASN1Sequence || spki.elements!.length != 2) return false;
    final algorithm = spki.elements![0];
    final bits = spki.elements![1];
    if (algorithm is! ASN1Sequence || bits is! ASN1BitString) return false;
    final oids = algorithm.elements!;
    if (oids.length != 2) return false;
    final kind = oids[0];
    final curve = oids[1];
    if (kind is! ASN1ObjectIdentifier ||
        curve is! ASN1ObjectIdentifier ||
        kind.objectIdentifierAsString != _idEcPublicKey ||
        curve.objectIdentifierAsString != _prime256v1) {
      return false;
    }
    final value = bits.valueBytes;
    if (value == null || value.isEmpty || value.first != 0) return false;
    final point = value.sublist(1);
    if (point.length != identity.publicPoint.length) return false;
    var difference = 0;
    for (var i = 0; i < point.length; i++) {
      difference |= point[i] ^ identity.publicPoint[i];
    }
    return difference == 0;
  } catch (_) {
    return false;
  }
}
