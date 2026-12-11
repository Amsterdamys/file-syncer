import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:basic_utils/basic_utils.dart';
import 'package:screensync_protocol/certificate.dart';
import 'package:screensync_protocol/circle.dart';
import 'package:test/test.dart';

String hex(List<int> b) =>
    b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

Uint8List derOf(String pem) => Uint8List.fromList(
  base64.decode(
    pem
        .split(RegExp(r'\r?\n'))
        .where((l) => l.isNotEmpty && !l.startsWith('-----'))
        .join(),
  ),
);

/// A certificate for the same key pair with another name and one day of validity.
Uint8List otherNamesSameKey(CircleKey key) {
  final id = CircleIdentity.of(key);
  final priv = CryptoUtils.ecPrivateKeyFromPem(id.privateKeyPem);
  final pub = ECPublicKey(
    priv.parameters!.curve.decodePoint(id.publicPoint),
    priv.parameters,
  );
  final csr = X509Utils.generateEccCsrPem({'CN': 'Somebody'}, priv, pub);
  return derOf(X509Utils.generateSelfSignedCertificate(priv, csr, 1));
}

void main() {
  final key = CircleKey(List.generate(32, (i) => i));

  test('the public key of the test key', () {
    expect(
      hex(CircleIdentity.of(key).publicPoint),
      '04cdac2c386cef58bb3fd7234a26cab2165e3eaa1749a221cca345137ea5ca89ed35b018deae840c601219032106441992dfb3d3301327319c03dde61fa2e67d01',
    );
  });

  test(
    "a certificate made from the key holds it; another circle's does not",
    () {
      final mine = CircleIdentity.of(key);
      final theirs = CircleIdentity.of(CircleKey(List.filled(32, 0xff)));
      expect(holdsCircleKey(derOf(mine.certificatePem), mine), isTrue);
      expect(holdsCircleKey(derOf(theirs.certificatePem), mine), isFalse);
    },
  );

  test('the key counts, not the names or the dates', () {
    expect(
      holdsCircleKey(otherNamesSameKey(key), CircleIdentity.of(key)),
      isTrue,
    );
  });

  test('garbage is not a certificate', () {
    final id = CircleIdentity.of(key);
    expect(
      holdsCircleKey(Uint8List.fromList(List.generate(300, (i) => i)), id),
      isFalse,
    );
    expect(holdsCircleKey(Uint8List(0), id), isFalse);
    final der = derOf(id.certificatePem);
    expect(holdsCircleKey(Uint8List.sublistView(der, 0, 100), id), isFalse);
  });

  group('TLS', () {
    Future<String> fetch(
      CircleIdentity server,
      CircleIdentity checkWith,
    ) async {
      final httpServer = await HttpServer.bindSecure(
        '127.0.0.1',
        0,
        server.serverContext(),
      );
      httpServer.listen((r) {
        r.response.write('ok');
        r.response.close();
      });
      final client = HttpClient(
        context: SecurityContext(withTrustedRoots: false)
          ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2,
      )..badCertificateCallback = (c, h, p) => holdsCircleKey(c.der, checkWith);
      try {
        final req = await client.getUrl(
          Uri.parse('https://127.0.0.1:${httpServer.port}/'),
        );
        final res = await req.close();
        return await utf8.decodeStream(res);
      } finally {
        client.close(force: true);
        await httpServer.close(force: true);
      }
    }

    test(
      'a client that checks with holdsCircleKey reaches its circle',
      () async {
        final mine = CircleIdentity.of(key);
        expect(await fetch(mine, mine), 'ok');
      },
    );

    test('and refuses another', () async {
      final mine = CircleIdentity.of(key);
      final theirs = CircleIdentity.of(CircleKey(List.filled(32, 0xff)));
      await expectLater(
        fetch(theirs, mine),
        throwsA(isA<HandshakeException>()),
      );
    });
  });
}
