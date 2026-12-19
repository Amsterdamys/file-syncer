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

/// A peer that finishes TLS, sends [sends] as fast as it is taken, and
/// never reads a byte.
Future<RawSecureSocket> nonReader(
  int port, {
  List<int> sends = const [],
}) async {
  final tcp = await RawSocket.connect(InternetAddress.loopbackIPv4, port);
  final tls = await RawSecureSocket.secure(
    tcp,
    context: clientContext(),
    onBadCertificate: (_) => true,
  );
  tls.readEventsEnabled = false;
  var at = 0;
  void push() {
    while (at < sends.length) {
      final written = tls.write(sends, at);
      if (written == 0) {
        tls.writeEventsEnabled = true;
        return;
      }
      at += written;
    }
  }

  tls.listen((event) {
    if (event == RawSocketEvent.write) push();
  }, onError: (Object _) {});
  push();
  return tls;
}

/// A peer that sends [sends] as fast as it is taken, and keeps its end
/// open without reading until [read]. [ended] then tells how its
/// connection ended. It talks TLS ([keeper]) or not ([stranger]).
class Keeper {
  Keeper._(this.socket, List<int> sends) {
    socket.readEventsEnabled = false;
    var at = 0;
    void push() {
      while (at < sends.length) {
        final written = socket.write(sends, at);
        if (written == 0) {
          socket.writeEventsEnabled = true;
          return;
        }
        at += written;
      }
    }

    socket.listen(
      (event) {
        switch (event) {
          case RawSocketEvent.write:
            push();
          case RawSocketEvent.read:
            socket.read();
          case RawSocketEvent.readClosed:
            _end(null);
          case RawSocketEvent.closed:
        }
      },
      onError: _end,
      onDone: () => _end(null),
    );
    push();
  }

  final RawSocket socket;

  /// The error the connection ended with, or null for a plain end.
  final ended = Completer<Object?>();

  void _end(Object? error) {
    if (!ended.isCompleted) ended.complete(error);
  }

  /// Reads from now on, all that comes. A connection already reset has
  /// told so by itself.
  void read() {
    if (ended.isCompleted) return;
    socket.readEventsEnabled = true;
    try {
      socket.read();
    } on SocketException {
      // Ended meanwhile: its stream tells how.
    }
  }
}

/// A [Keeper] that finishes TLS first.
Future<Keeper> keeper(int port, {List<int> sends = const []}) async {
  final tcp = await RawSocket.connect(InternetAddress.loopbackIPv4, port);
  final tls = await RawSecureSocket.secure(
    tcp,
    context: clientContext(),
    onBadCertificate: (_) => true,
  );
  return Keeper._(tls, sends);
}

/// A [Keeper] that does not talk TLS: what it [sends] can be the start of
/// a handshake that it never finishes.
Future<Keeper> stranger(int port, {List<int> sends = const []}) async =>
    Keeper._(
      await RawSocket.connect(InternetAddress.loopbackIPv4, port),
      sends,
    );

/// The first message of a real TLS client, the one that starts its
/// handshake, as a listener receives it.
Future<List<int>> clientHello() async {
  final capture = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final taken = <Socket>[];
  final hello = <int>[];
  final whole = Completer<void>();
  capture.listen((socket) {
    taken.add(socket);
    socket.done.ignore();
    socket.listen((bytes) {
      hello.addAll(bytes);
      // One record: 5 bytes of header, the last two of them its length.
      if (!whole.isCompleted &&
          hello.length >= 5 &&
          hello.length >= 5 + (hello[3] << 8 | hello[4])) {
        whole.complete();
      }
    }, onError: (Object _) {});
  });
  // It fails once the capture is cut off: that is expected, and handled
  // from the start.
  final client = SecureSocket.connect(
    InternetAddress.loopbackIPv4,
    capture.port,
    context: clientContext(),
    onBadCertificate: (_) => true,
  ).then((socket) => socket.destroy(), onError: (Object _) {});
  await whole.future;
  for (final socket in taken) {
    socket.destroy();
  }
  await capture.close();
  await client;
  return hello;
}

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

/// How a connection ended, as [Keeper.ended] tells it, or 'nothing'.
String howItEnded(Object? end) => switch (end) {
  null => 'a plain end',
  final String nothing => nothing,
  SocketException(osError: OSError(errorCode: 54 || 104 || 10054)) => 'reset',
  SocketException(:final osError) => 'socket error ${osError?.errorCode}',
  _ => 'error ${end.runtimeType}',
};

/// How many sockets of this computer wait in FIN_WAIT_1, holding what they
/// could not send, on a connection with the [local] or the [remote] port.
/// Looked at on macOS only; null elsewhere. Counts only: no address is
/// printed.
Future<int?> finWait1({int? local, int? remote}) async {
  if (!Platform.isMacOS) return null;
  final netstat = await Process.run('netstat', ['-an', '-p', 'tcp']);
  var count = 0;
  for (final line in (netstat.stdout as String).split('\n')) {
    final field = line.trim().split(RegExp(r'\s+'));
    if (field.length < 6 || field[5] != 'FIN_WAIT_1') continue;
    if ((local != null && field[3].endsWith('.$local')) ||
        (remote != null && field[4].endsWith('.$remote'))) {
      count++;
    }
  }
  return count;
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
    // Closing sends a reset, not a goodbye.
    tcp.setRawOption(resetOnClose!);
    tcp.close();
    await eventually(() => listener.connections == 0);
  });

  test('connections that are reset between their handshake and the HTTP '
      'server that takes them free their places, and the server answers the '
      'next one', () async {
    final bound = await TlsListener.bind(
      InternetAddress.loopbackIPv4,
      0,
      identity.serverContext(),
    );
    addTearDown(bound.close);
    final before = openTlsSockets;
    // Nothing takes them yet: they wait, as they do for a moment always.
    final strangers = <RawSocket>[];
    for (var i = 0; i < 3; i++) {
      final tcp = await RawSocket.connect(
        InternetAddress.loopbackIPv4,
        bound.port,
      );
      strangers.add(tcp);
      final tls = await RawSecureSocket.secure(
        tcp,
        context: clientContext(),
        onBadCertificate: (_) => true,
      );
      tls.listen((_) {}, onError: (Object _) {});
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(bound.connections, 3);
    for (final tcp in strangers) {
      tcp.setRawOption(resetOnClose!);
      await tcp.close();
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));

    final server = HttpServer.listenOn(bound);
    server.listen((request) => request.response.close());
    await eventually(() => bound.connections == 0);
    await eventually(() => openTlsSockets == before);

    final client = HttpClient()..badCertificateCallback = (_, _, _) => true;
    addTearDown(() => client.close(force: true));
    final asked = await client.getUrl(
      Uri.parse('https://127.0.0.1:${bound.port}/'),
    );
    final answer = await asked.close();
    expect(answer.statusCode, HttpStatus.ok);
    await answer.drain<void>();
  });

  group('what comes before a request and between two', () {
    late TlsListener bound;
    late HttpServer server;
    final bodies = <int>[];

    setUp(() async {
      bodies.clear();
      bound = await TlsListener.bind(
        InternetAddress.loopbackIPv4,
        0,
        identity.serverContext(),
        headLimit: kHeadLimit,
      );
      server = HttpServer.listenOn(bound);
      server.listen(
        (request) => bound.answering(request, () async {
          final bytes = await request.fold(
            0,
            (all, chunk) => all + chunk.length,
          );
          bodies.add(bytes);
          await request.response.close();
        }),
      );
    });
    tearDown(() async {
      await server.close(force: true);
      await bound.close();
    });

    Future<SecureSocket> visit() => SecureSocket.connect(
      InternetAddress.loopbackIPv4,
      bound.port,
      context: clientContext(),
      onBadCertificate: (_) => true,
    );

    /// Sends headers until [socket] is cut; how many bytes that took, or
    /// `null` when all [most] went.
    Future<int?> endless(SecureSocket socket, {int most = 1000000}) async {
      final cut = Completer<void>();
      socket.listen(
        (_) {},
        onError: (Object _) => cut.isCompleted ? null : cut.complete(),
        onDone: () => cut.isCompleted ? null : cut.complete(),
      );
      socket.done.ignore();
      var sent = 0;
      while (!cut.isCompleted && sent < most) {
        final lines = [
          for (var i = 0; i < 200; i++) '${(sent + i).toRadixString(36)}:\r\n',
        ].join();
        socket.write(lines);
        sent += lines.length;
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      return cut.isCompleted ? sent : null;
    }

    test('headers without an end are cut, and the place is free '
        'again', () async {
      final stranger = await visit();
      stranger.write('GET / HTTP/1.1\r\nHost: x\r\n');
      expect(await endless(stranger), isNotNull);
      stranger.destroy();
      await eventually(() => bound.connections == 0);
      expect(bodies, isEmpty);
    });

    test('also after a request that was answered', () async {
      final stranger = await visit();
      stranger.write('GET / HTTP/1.1\r\nHost: x\r\n\r\n');
      await eventually(() => bodies.length == 1);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      stranger.write('GET / HTTP/1.1\r\nHost: x\r\n');
      expect(await endless(stranger), isNotNull);
      stranger.destroy();
      await eventually(() => bound.connections == 0);
      expect(bodies, hasLength(1));
    });

    test('a body is not counted either when it comes in one go with headers '
        'of almost the limit, while the device was busy', () async {
      final socket = await visit();
      socket.done.ignore();
      final answers = BytesBuilder();
      socket.listen(answers.add, onError: (Object _) {});
      for (var i = 1; i <= 3; i++) {
        final head =
            'PUT /a HTTP/1.1\r\nHost: x\r\nx-folder: ${'a' * 60000}\r\n'
            'Content-Length: 900000\r\n\r\n';
        socket.add([...head.codeUnits, ...pattern(900000)]);
        // Nothing is read meanwhile: all that the system holds is there
        // at once then.
        await Future<void>.delayed(Duration.zero);
        sleep(const Duration(milliseconds: 100));
        await eventually(() => bodies.length == i);
        await eventually(
          () =>
              'HTTP/1.1 200'
                  .allMatches(String.fromCharCodes(answers.toBytes()))
                  .length ==
              i,
        );
      }
      expect(bodies, [900000, 900000, 900000]);
      expect(bound.connections, 1);
      socket.destroy();
    });

    test('a body may be as long as it likes, again and again over one '
        'connection, and with long headers of its own', () async {
      final client = HttpClient()..badCertificateCallback = (_, _, _) => true;
      addTearDown(() => client.close(force: true));
      final body = pattern(3 * 1024 * 1024);
      for (var i = 0; i < 5; i++) {
        final request = await client.openUrl(
          'PUT',
          Uri.parse('https://127.0.0.1:${bound.port}/a'),
        );
        request.headers.set('x-folder', 'a' * 20000);
        request.contentLength = body.length;
        request.add(body);
        final answer = await request.close();
        expect(answer.statusCode, 200);
        await answer.drain<void>();
      }
      expect(bodies, List.filled(5, body.length));
      expect(bound.connections, 1, reason: 'one connection for all of them');
    });
  });

  test('a connection this device opened that was reset takes no option, '
      'says so, and is over', () async {
    final resetting = await RawServerSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(resetting.close);
    resetting.listen((plain) async {
      final tls = await RawSecureSocket.secureServer(
        plain,
        identity.serverContext(),
      );
      tls.listen((_) {}, onError: (Object _) {});
      plain
        ..setRawOption(resetOnClose!)
        ..close();
    });
    final connecting = await startTlsConnect(
      '127.0.0.1',
      resetting.port,
      context: clientContext(),
      onBadCertificate: (_) => true,
    );
    final client = await connecting.socket;
    addTearDown(client.destroy);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    // What Dart's HTTP client does with every connection it opens.
    expect(client.setOption(SocketOption.tcpNoDelay, true), isFalse);
    await eventually(() => tlsEnded(client));
  });

  test(
    'written to after the other side reset it, a connection fails as a '
    'closed socket does: with a SocketException, never a StateError',
    () async {
      // As a receiver whose user stops a transfer: it resets the connection
      // while this side writes nothing, between two pieces of a file, and
      // the next piece goes out once Dart's TLS has ended. Dart's TLS then
      // fails at telling so on its stream, which it has closed, and throws a
      // StateError, which a sender does not take for a network error.
      final resetting = await RawServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(resetting.close);
      resetting.listen((plain) async {
        final tls = await RawSecureSocket.secureServer(
          plain,
          identity.serverContext(),
        );
        tls.listen((_) {}, onError: (Object _) {});
        plain
          ..setRawOption(resetOnClose!)
          ..close();
      });
      final connecting = await startTlsConnect(
        '127.0.0.1',
        resetting.port,
        context: clientContext(),
        onBadCertificate: (_) => true,
      );
      final client = await connecting.socket;
      addTearDown(client.destroy);
      client.listen((_) {}, onError: (Object _) {});
      await eventually(() => tlsEnded(client));

      client.add([1, 2, 3]);
      await expectLater(client.flush(), throwsA(isA<SocketException>()));
    },
  );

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
          // The reset may already have closed the peer's own end, in this
          // same process; closed here, it is out of the count either way.
          await peer.close();
          await eventually(() => openDescriptors() == open - 2);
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
      // Its TLS socket reached its own end too, by itself: it is told when
      // the plain socket under it is closed, a moment after the place.
      await eventually(
        () => tlsEnded(socket),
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
          // The reset at the linger's end may close the device's own end as
          // well, in this same process; closed here, after the linger, it
          // is out of the count either way.
          await Future<void>.delayed(linger);
          taken.single.destroy();
          await eventually(() => openDescriptors() == open - 2);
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

  group('the TLS socket under a connection reaches its own end, which frees '
      'its TLS, whatever it still holds', () {
    const linger = Duration(milliseconds: 600);

    /// Runs [body] guarded, so that an error the close may leave unhandled
    /// fails the test.
    Future<void> guarded(Future<void> Function() body) async {
      final errors = <Object>[];
      final finished = Completer<void>();
      runZonedGuarded(
        () => body().then(finished.complete, onError: finished.completeError),
        (error, stack) {
          errors.add(error);
          if (!finished.isCompleted) finished.completeError(error, stack);
        },
      );
      await finished.future;
      // Time for an error of the close to come out, if one would.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(errors, isEmpty);
    }

    /// Reads the first piece of what [socket] gets, and then no more, as
    /// an HTTP server does while it answers a request: what follows stays
    /// unread.
    void readOnePiece(Stream<Uint8List> socket) {
      late final StreamSubscription<Uint8List> reading;
      reading = socket.listen((_) => reading.pause(), onError: (Object _) {});
    }

    test('closed on a peer that never reads, with what that peer sent '
        'unread: within 1 s of the linger\'s end, on a connection this '
        'device took', () async {
      await listener.close();
      listener = await TlsListener.bind(
        InternetAddress.loopbackIPv4,
        0,
        identity.serverContext(),
        closeLinger: linger,
      );
      held = [];
      listener.listen((socket) {
        held.add(socket);
        readOnePiece(socket);
      });
      await guarded(() async {
        // What it sends in one go, as requests one after the other.
        final peer = await nonReader(listener.port, sends: pattern(1 << 20));
        addTearDown(peer.close);
        await eventually(() => held.length == 1);
        final socket = held.single;
        socket.add(pattern(8 << 20));
        await Future<void>.delayed(const Duration(milliseconds: 200));
        socket.destroy();
        await Future<void>.delayed(linger ~/ 2);
        expect(tlsEnded(socket), isFalse, reason: 'ended before the linger');
        await eventually(
          () => tlsEnded(socket),
          timeout: linger + const Duration(seconds: 1),
        );
      });
    });

    test('closed on a peer that never reads, with what that peer sent '
        'unread: within 1 s of the linger\'s end, on a connection this '
        'device opened', () async {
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
      // Sends a lot in one go, and then never reads. The close of the other
      // end, with what this one sent unread, resets this one.
      mute.listen((socket) {
        taken.add(socket);
        socket.listen((_) {}, onError: (Object _) {}).pause();
        socket.done.ignore();
        socket.add(pattern(1 << 20));
      });
      await guarded(() async {
        final task = await startTlsConnect(
          '127.0.0.1',
          mute.port,
          context: clientContext(),
          onBadCertificate: (_) => true,
          closeLinger: linger,
        );
        final socket = await task.socket;
        readOnePiece(socket);
        await eventually(() => taken.length == 1);
        socket.add(pattern(8 << 20));
        await Future<void>.delayed(const Duration(milliseconds: 200));
        socket.destroy();
        await Future<void>.delayed(linger ~/ 2);
        expect(tlsEnded(socket), isFalse, reason: 'ended before the linger');
        await eventually(
          () => tlsEnded(socket),
          timeout: linger + const Duration(seconds: 1),
        );
      });
    });

    test('a handshake given up at its deadline, the handshake of a stranger '
        'who sent the start of one: within 1 s of the deadline', () async {
      await listener.close();
      const deadline = Duration(milliseconds: 600);
      listener = await TlsListener.bind(
        InternetAddress.loopbackIPv4,
        0,
        identity.serverContext(),
        handshakeTimeout: deadline,
      );
      listener.listen((_) => fail('no handshake finishes'));
      await guarded(() async {
        final tls = openTlsSockets;
        final stranger = await RawSocket.connect(
          InternetAddress.loopbackIPv4,
          listener.port,
        );
        addTearDown(stranger.close);
        stranger.listen((_) {}, onError: (Object _) {});
        // A record of a first handshake message, cut short.
        stranger.write([0x16, 0x03, 0x01, 0x02, 0x00, 0x01, 0x00]);
        await eventually(() => listener.connections == 1);
        expect(openTlsSockets, tls + 1);
        await eventually(
          () => listener.connections == 0,
          timeout: deadline + const Duration(seconds: 1),
        );
        await eventually(
          () => openTlsSockets <= tls,
          timeout: const Duration(seconds: 1),
        );
      });
    });
  });

  group('a connection given up on a peer that keeps its end open and reads '
      'nothing is reset: this computer keeps nothing of what it could not '
      'send', () {
    const linger = Duration(milliseconds: 600);

    test('at the end of its linger, a connection this device took', () async {
      await listener.close();
      listener = await listen(closeLinger: linger);
      final peer = await keeper(listener.port, sends: pattern(1 << 20));
      addTearDown(() => peer.socket.close().ignore());
      await eventually(() => held.length == 1);
      held.single.add(pattern(8 << 20));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      held.single.destroy();
      await Future<void>.delayed(linger + const Duration(milliseconds: 400));
      final waiting = await finWait1(local: listener.port);
      peer.read();
      final end = await peer.ended.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () => 'nothing',
      );
      expect(
        {'FIN_WAIT_1': waiting, 'the peer sees': howItEnded(end)},
        {'FIN_WAIT_1': Platform.isMacOS ? 0 : null, 'the peer sees': 'reset'},
      );
    });

    test('at the end of its linger, a connection this device opened', () async {
      final mute = await SecureServerSocket.bind(
        InternetAddress.loopbackIPv4,
        0,
        identity.serverContext(),
      );
      final taken = <SecureSocket>[];
      final ended = Completer<Object?>();
      void end(Object? error) {
        if (!ended.isCompleted) ended.complete(error);
      }

      StreamSubscription<Uint8List>? reading;
      addTearDown(() async {
        for (final socket in taken) {
          socket.destroy();
        }
        await mute.close();
      });
      // Keeps its end open and reads nothing until told.
      mute.listen((socket) {
        taken.add(socket);
        socket.done.ignore();
        reading = socket.listen((_) {}, onError: end, onDone: () => end(null))
          ..pause();
      });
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
      socket.add(pattern(8 << 20));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      socket.destroy();
      await Future<void>.delayed(linger + const Duration(milliseconds: 400));
      final waiting = await finWait1(remote: mute.port);
      reading!.resume();
      final seen = await ended.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () => 'nothing',
      );
      expect(
        {'FIN_WAIT_1': waiting, 'the peer sees': howItEnded(seen)},
        {'FIN_WAIT_1': Platform.isMacOS ? 0 : null, 'the peer sees': 'reset'},
      );
    });

    test('during its handshake, a connection this device took, at the '
        "handshake's deadline", () async {
      await listener.close();
      const deadline = Duration(milliseconds: 600);
      listener = await TlsListener.bind(
        InternetAddress.loopbackIPv4,
        0,
        identity.serverContext(),
        handshakeTimeout: deadline,
      );
      listener.listen((_) => fail('no handshake finishes'));
      // The start of a real handshake: this device answers it, and the
      // stranger takes none of the answer.
      final peer = await stranger(listener.port, sends: await clientHello());
      addTearDown(() => peer.socket.close().ignore());
      await eventually(() => listener.connections == 1);
      await eventually(
        () => listener.connections == 0,
        timeout: deadline + const Duration(seconds: 1),
      );
      await Future<void>.delayed(const Duration(milliseconds: 400));
      final waiting = await finWait1(local: listener.port);
      peer.read();
      final end = await peer.ended.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () => 'nothing',
      );
      expect(
        {'FIN_WAIT_1': waiting, 'the peer sees': howItEnded(end)},
        {'FIN_WAIT_1': Platform.isMacOS ? 0 : null, 'the peer sees': 'reset'},
      );
    });

    test('during its handshake, a connection this device opened, given up '
        'by its caller', () async {
      // A device that takes the connection, and neither answers nor reads.
      final mute = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final taken = <Socket>[];
      final ended = Completer<Object?>();
      void end(Object? error) {
        if (!ended.isCompleted) ended.complete(error);
      }

      StreamSubscription<Uint8List>? reading;
      addTearDown(() async {
        for (final socket in taken) {
          socket.destroy();
        }
        await mute.close();
      });
      mute.listen((socket) {
        taken.add(socket);
        socket.done.ignore();
        reading = socket.listen((_) {}, onError: end, onDone: () => end(null))
          ..pause();
      });
      final task = await startTlsConnect(
        '127.0.0.1',
        mute.port,
        context: clientContext(),
        onBadCertificate: (_) => true,
      );
      task.socket.ignore();
      await eventually(() => taken.length == 1);
      // Its first message has gone; then it is given up, as its caller
      // does at the end of the time it gives a connection.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      task.cancel();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      final waiting = await finWait1(remote: mute.port);
      reading!.resume();
      final seen = await ended.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () => 'nothing',
      );
      expect(
        {'FIN_WAIT_1': waiting, 'the device sees': howItEnded(seen)},
        {'FIN_WAIT_1': Platform.isMacOS ? 0 : null, 'the device sees': 'reset'},
      );
    });
  });

  group('the time to take a connection, which its handshake does not have '
      'to share', () {
    Future<ConnectionTask<SecureSocket>> connect(
      String host,
      int port,
      Duration within,
    ) => startTlsConnect(
      host,
      port,
      context: clientContext(),
      onBadCertificate: (_) => true,
      reachTimeout: within,
    );

    test(
      'an address where nobody takes it is given up in that time',
      () async {
        final watch = Stopwatch()..start();
        final task = await connect(
          '127.0.0.2',
          listener.port,
          const Duration(milliseconds: 300),
        );
        await expectLater(
          task.socket.timeout(const Duration(seconds: 3)),
          throwsA(isA<SocketException>()),
        );
        expect(watch.elapsedMilliseconds, inInclusiveRange(250, 1500));
      },
      // Nobody has that address on a Mac: what is sent there gets no answer,
      // and does not leave the computer.
      skip: Platform.isMacOS ? false : 'answered on other systems',
    );

    test('one that takes it at once may be slow with the handshake', () async {
      final slow = await slowDoor(
        listener.port,
        const Duration(milliseconds: 500),
      );
      addTearDown(slow.close);
      final task = await connect(
        '127.0.0.1',
        slow.port,
        const Duration(milliseconds: 200),
      );
      final socket = await task.socket.timeout(const Duration(seconds: 3));
      expect(socket.peerCertificate, isNotNull);
      socket.destroy();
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
