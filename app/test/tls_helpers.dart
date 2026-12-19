import 'dart:convert';
import 'dart:io';

import 'package:basic_utils/basic_utils.dart'
    show CryptoUtils, ECPrivateKey, ECPublicKey, X509Utils;
import 'package:screensync_protocol/protocol.dart';

/// The key of the test circle, made up for tests.
final testKey = CircleKey(List.generate(32, (i) => i));

/// The circle of the test receivers.
final testIdentity = CircleIdentity.of(testKey);

/// Another circle's key: its devices are somebody else's.
final otherKey = CircleKey(List.generate(32, (i) => 100 + i));

/// Another circle: its devices are somebody else's.
final otherIdentity = CircleIdentity.of(otherKey);

/// A way to [port] that takes every connection at once, and lets nothing
/// through for the first [delay]: a device that is slow to answer.
Future<ServerSocket> slowDoor(int port, Duration delay) async {
  final door = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  door.listen((near) async {
    near.done.ignore();
    await Future<void>.delayed(delay);
    final far = await Socket.connect(InternetAddress.loopbackIPv4, port);
    far.done.ignore();
    for (final (one, other) in [(near, far), (far, near)]) {
      one.listen(
        other.add,
        onError: (Object _) => other.destroy(),
        onDone: other.destroy,
      );
    }
  });
  return door;
}

/// A stranger's certificate made to pass for one of [circle]: the stranger's
/// own P-256 key and its own subject, with the subject of the circle's
/// certificate as its issuer, so that a verifier links the two. It is
/// signed with the stranger's key, which is not the circle's.
({String certificatePem, String privateKeyPem}) strangerLeaf(
  CircleIdentity circle,
) {
  final pair = CryptoUtils.generateEcKeyPair();
  final private = pair.privateKey as ECPrivateKey;
  final public = pair.publicKey as ECPublicKey;
  final csr = X509Utils.generateEccCsrPem({'CN': 'Stranger'}, private, public);
  final subject = X509Utils.x509CertificateFromPem(circle.certificatePem)
      .tbsCertificate!
      .subject;
  final certificate = X509Utils.generateSelfSignedCertificate(
    private,
    csr,
    3650,
    issuer: {for (final MapEntry(:key, :value) in subject.entries) key: value!},
    notBefore: DateTime.utc(2020),
  );
  return (
    certificatePem: certificate,
    privateKeyPem: CryptoUtils.encodeEcPrivateKeyToPem(private),
  );
}

/// A server context for the attack on a device of [circle]: it shows the
/// chain [the stranger's leaf, the circle's real certificate] and holds the
/// stranger's key. The circle's certificate is no secret: every device of
/// the circle shows it to anyone who connects.
SecurityContext strangerContext(CircleIdentity circle) {
  final leaf = strangerLeaf(circle);
  return SecurityContext(withTrustedRoots: false)
    ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2
    ..useCertificateChainBytes(
      utf8.encode('${leaf.certificatePem}\n${circle.certificatePem}'),
    )
    ..usePrivateKeyBytes(utf8.encode(leaf.privateKeyPem));
}
