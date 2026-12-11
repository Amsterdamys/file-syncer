import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:screensync_protocol/certificate.dart';
import 'package:screensync_protocol/circle.dart';
import 'package:screensync_protocol/tls_socket.dart';
import 'package:test/test.dart';

/// Polls [condition] every 20 ms until it holds; fails after [timeout].
Future<void> eventually(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 2),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('condition not met within $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

SecurityContext clientContext() => SecurityContext(withTrustedRoots: false);

void main() {
  final identity = CircleIdentity.of(CircleKey(List.generate(32, (i) => i)));
  late TlsListener listener;
  late List<Socket> held;

  // Whoever holds a connection here never destroys it: its place must be
  // freed by the connection's own end.
  setUp(() async {
    listener = await TlsListener.bind(
      InternetAddress.loopbackIPv4,
      0,
      identity.serverContext(),
    );
    held = [];
    listener.listen((socket) {
      held.add(socket);
      socket.listen(
        (_) {},
        onError: (Object _) {},
        // A close is answered with a close, as an HTTP server would.
        onDone: socket.close,
      );
    });
  });

  tearDown(() async {
    for (final socket in held) {
      socket.destroy();
    }
    await listener.close();
  });

  test('a connection that both sides have closed frees its place', () async {
    final client = await SecureSocket.connect(
      InternetAddress.loopbackIPv4,
      listener.port,
      context: clientContext(),
      onBadCertificate: (_) => true,
    );
    client.listen((_) {}, onError: (Object _) {});
    await eventually(() => held.length == 1);
    expect(listener.connections, 1);
    await client.close();
    await eventually(() => listener.connections == 0);
  });

  test('a connection that the other side resets frees its place', () async {
    final tcp = await RawSocket.connect(
      InternetAddress.loopbackIPv4,
      listener.port,
    );
    final tls = await RawSecureSocket.secure(
      tcp,
      context: clientContext(),
      onBadCertificate: (_) => true,
    );
    tls.listen((_) {}, onError: (Object _) {});
    await eventually(() => held.length == 1);
    expect(listener.connections, 1);
    final soLinger = Platform.isLinux || Platform.isAndroid ? 13 : 0x80;
    // linger {on: 1, seconds: 0}: closing sends a reset, not a goodbye.
    tcp.setRawOption(
      RawSocketOption(
        RawSocketOption.levelSocket,
        soLinger,
        Uint8List(8)..[0] = 1,
      ),
    );
    tcp.close();
    await eventually(() => listener.connections == 0);
  });
}
