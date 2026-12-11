import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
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

/// How many descriptors this process has open: sockets, files, all.
int openDescriptors() {
  for (var tries = 0; ; tries++) {
    try {
      return Directory('/dev/fd').listSync(followLinks: false).length;
    } on FileSystemException {
      // One was closed while the list was read: read it again.
      if (tries == 100) rethrow;
    }
  }
}

/// [length] bytes in which every 64 kB differ from the others.
Uint8List pattern(int length) {
  final bytes = Uint8List(length);
  for (var i = 0; i < length; i++) {
    bytes[i] = (i * 31 + (i >> 16)) & 0xff;
  }
  return bytes;
}

/// A peer that finishes TLS and then never reads a byte.
Future<RawSecureSocket> nonReader(int port) async {
  final tcp = await RawSocket.connect(InternetAddress.loopbackIPv4, port);
  final tls = await RawSecureSocket.secure(
    tcp,
    context: clientContext(),
    onBadCertificate: (_) => true,
  );
  tls.readEventsEnabled = false;
  tls.listen((_) {}, onError: (Object _) {});
  return tls;
}

void main() {
  final identity = CircleIdentity.of(CircleKey(List.generate(32, (i) => i)));
  late TlsListener listener;
  late List<Socket> held;

  /// A listener whose holder of each connection reads what comes and
  /// answers a close with a close, as an HTTP server would, but never
  /// destroys a connection by itself.
  Future<TlsListener> listen({Duration closeLinger = kCloseLinger}) async {
    final bound = await TlsListener.bind(
      InternetAddress.loopbackIPv4,
      0,
      identity.serverContext(),
      closeLinger: closeLinger,
    );
    held = [];
    bound.listen((socket) {
      held.add(socket);
      socket.listen((_) {}, onError: (Object _) {}, onDone: socket.close);
    });
    return bound;
  }

  setUp(() async {
    listener = await listen();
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

  group('a connection that is destroyed with bytes still to send', () {
    test('to a peer that never reads: it keeps its place, and its '
        'descriptor, until the linger ends, and then both are gone, with no '
        'error left over', () async {
      await listener.close();
      const linger = Duration(milliseconds: 600);
      listener = await listen(closeLinger: linger);
      // Run guarded, so that an error the forced close might leave unhandled
      // is caught and seen here; a failed expectation ends the wait as well.
      final errors = <Object>[];
      final finished = Completer<void>();
      runZonedGuarded(
        () async {
          final peer = await nonReader(listener.port);
          addTearDown(peer.close);
          await eventually(() => held.length == 1);
          final open = openDescriptors();
          final socket = held.single;
          // Several MB the peer never takes: they wait in the buffers.
          socket.add(pattern(8 << 20));
          await Future<void>.delayed(const Duration(milliseconds: 200));
          final watch = Stopwatch()..start();
          socket.destroy();
          await Future<void>.delayed(linger ~/ 2);
          expect(
            listener.connections,
            1,
            reason: 'the place was freed while the socket was still open',
          );
          expect(openDescriptors(), open);
          await eventually(() => listener.connections == 0);
          expect(
            watch.elapsed,
            greaterThan(linger - const Duration(milliseconds: 50)),
          );
          await eventually(() => openDescriptors() == open - 1);
          // Time for an error of the forced close to come out, if one would.
          await Future<void>.delayed(const Duration(milliseconds: 200));
          finished.complete();
        },
        (error, stack) {
          errors.add(error);
          if (!finished.isCompleted) finished.completeError(error, stack);
        },
      );
      await finished.future;
      expect(errors, isEmpty);
    });

    test('to a peer that reads: all that was handed over arrives before the '
        'close, and the place is freed then, not at the linger', () async {
      await listener.close();
      listener = await listen(closeLinger: const Duration(seconds: 5));
      final client = await SecureSocket.connect(
        InternetAddress.loopbackIPv4,
        listener.port,
        context: clientContext(),
        onBadCertificate: (_) => true,
      );
      final got = BytesBuilder(copy: false);
      final ended = Completer<void>();
      client.listen(
        got.add,
        onError: (Object error) => ended.completeError(error),
        onDone: ended.complete,
      );
      await eventually(() => held.length == 1);
      final socket = held.single;
      final sent = pattern(8 << 20);
      socket.add(sent);
      await socket.flush();
      socket.destroy();
      await ended.future.timeout(const Duration(seconds: 3));
      expect(sha256.convert(got.takeBytes()), sha256.convert(sent));
      await eventually(
        () => listener.connections == 0,
        timeout: const Duration(seconds: 1),
      );
      client.destroy();
    });

    test('opened by this side, to a device that never reads: its descriptor '
        'is gone when the linger ends, with no error left over', () async {
      final mute = await SecureServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
        identity.serverContext(),
      );
      final taken = <SecureSocket>[];
      addTearDown(() async {
        for (final socket in taken) {
          socket.destroy();
        }
        await mute.close();
      });
      // Takes the connection, and then never reads from it.
      mute.listen((socket) {
        taken.add(socket);
        socket.listen((_) {}, onError: (Object _) {}).pause();
      });
      const linger = Duration(milliseconds: 600);
      final errors = <Object>[];
      final finished = Completer<void>();
      runZonedGuarded(
        () async {
          final task = await startTlsConnect(
            '127.0.0.1',
            mute.port,
            context: clientContext(),
            onBadCertificate: (_) => true,
            closeLinger: linger,
          );
          final socket = await task.socket;
          socket.listen((_) {}, onError: (Object _) {});
          await eventually(() => taken.length == 1);
          final open = openDescriptors();
          socket.add(pattern(8 << 20));
          await Future<void>.delayed(const Duration(milliseconds: 200));
          socket.destroy();
          await Future<void>.delayed(linger ~/ 2);
          expect(openDescriptors(), open, reason: 'closed before the linger');
          await eventually(() => openDescriptors() == open - 1);
          await Future<void>.delayed(const Duration(milliseconds: 200));
          finished.complete();
        },
        (error, stack) {
          errors.add(error);
          if (!finished.isCompleted) finished.completeError(error, stack);
        },
      );
      await finished.future;
      expect(errors, isEmpty);
    });
  });

  test('a holder that pauses reads nothing more: the sender stalls with at '
      'most 16 MB on the way, and after the resume all of it arrives, in '
      'order', () async {
    const size = 64 << 20;
    const bound = 16 << 20;
    await listener.close();
    listener = await TlsListener.bind(
      InternetAddress.loopbackIPv4,
      0,
      identity.serverContext(),
    );
    held = [];
    final got = BytesBuilder(copy: false);
    var received = 0;
    final arrived = Completer<void>();
    late StreamSubscription<Uint8List> reading;
    listener.listen((socket) {
      held.add(socket);
      reading = socket.listen((chunk) {
        got.add(chunk);
        received += chunk.length;
        if (received == size) arrived.complete();
      }, onError: (Object error) => arrived.completeError(error))..pause();
    });
    final sender = await SecureSocket.connect(
      InternetAddress.loopbackIPv4,
      listener.port,
      context: clientContext(),
      onBadCertificate: (_) => true,
    );
    addTearDown(sender.destroy);
    sender.listen((_) {}, onError: (Object _) {});
    final sent = pattern(size);
    // Handed over a piece at a time, each once the socket has taken the
    // one before: [handed] stops growing when nothing more is taken.
    var handed = 0;
    final sending = () async {
      for (var at = 0; at < size; at += 64 << 10) {
        sender.add(Uint8List.sublistView(sent, at, at + (64 << 10)));
        await sender.flush();
        handed += 64 << 10;
      }
    }();
    // Waits until the sender has stalled: nothing more handed over for a
    // while.
    var last = -1;
    while (handed != last) {
      last = handed;
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    expect(handed, lessThan(size), reason: 'the sender never stalled');
    expect(
      handed - received,
      lessThanOrEqualTo(bound),
      reason: '${handed - received} bytes on the way',
    );
    reading.resume();
    await sending;
    await arrived.future.timeout(const Duration(seconds: 10));
    expect(sha256.convert(got.takeBytes()), sha256.convert(sent));
  });
}
