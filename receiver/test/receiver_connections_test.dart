import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_protocol/tls_socket.dart'
    show openTlsSockets, resetOnClose;
import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:test/test.dart';

import 'helpers.dart';

const guestPeer = Peer(id: 'a1b2c3d4e5f60011', name: 'Pixel 8');
const hostPeer = Peer(id: 'c0ffee0000000001', name: 'MacBook Pro');
const digits = '418205';

/// How long a test receiver gives a TLS handshake.
const handshake = Duration(milliseconds: 400);

/// How long a test receiver gives a body.
const idle = Duration(milliseconds: 300);

/// A device that speaks TLS over a socket it holds itself, so that it can
/// break off in the middle of a request in the ways a real one seldom does.
class RawPeer {
  RawPeer._(this._tcp, this._tls);

  static Future<RawPeer> connect(int port) async {
    final tcp = await RawSocket.connect(InternetAddress.loopbackIPv4, port);
    final tls = await RawSecureSocket.secure(
      tcp,
      context: SecurityContext(withTrustedRoots: false),
      onBadCertificate: (_) => true,
    );
    tls.listen((_) {}, onError: (Object _) {});
    return RawPeer._(tcp, tls);
  }

  final RawSocket _tcp;
  final RawSecureSocket _tls;

  void send(List<int> bytes) {
    var at = 0;
    while (at < bytes.length) {
      final written = _tls.write(bytes, at);
      if (written == 0) throw StateError('The connection takes nothing');
      at += written;
    }
  }

  /// Ends the connection the way a device that closes it does.
  void close() => _tls.close();

  /// Ends it at once with a reset, the way it ends for the receiver when
  /// the other device is gone from the network.
  void reset() {
    // Closing sends a reset, not a goodbye.
    _tcp.setRawOption(resetOnClose!);
    _tcp.close();
  }

  /// Sends a record that is no record of this connection's TLS.
  void garble() =>
      _tcp.write([0x17, 0x03, 0x03, 0x00, 0x20, ...List.filled(32, 0)]);
}

void main() {
  final key = CircleKey(List.generate(32, (i) => i));
  late Directory tmp;
  late Receiver receiver;
  late List<String> logs;
  late JoinHost? host;
  late Wire wire;

  Future<void> start({
    Duration idleTimeout = idle,
    int maxConnections = 64,
    Duration handshakeTimeout = handshake,
    Duration closeLinger = const Duration(seconds: 5),
    Duration connectionIdleTimeout = const Duration(seconds: 20),
    Duration tallyEvery = const Duration(minutes: 1),
  }) async {
    receiver = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: () => Directory('${tmp.path}/in'),
      token: () => key.bearer,
      tag: () => key.tag,
      me: () => hostPeer,
      decide: (_) => true,
      join: () => host,
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: logs.add,
      idleTimeout: idleTimeout,
      handshakeTimeout: handshakeTimeout,
      maxConnections: maxConnections,
      closeLinger: closeLinger,
      connectionIdleTimeout: connectionIdleTimeout,
      tallyEvery: tallyEvery,
    );
    wire = Wire(receiver.port);
  }

  /// A stranger, who needs no key for this: it finishes TLS, asks "who is
  /// there?" [times] times in one go, and never reads an answer. Null when
  /// the receiver did not take the connection; then nothing is left open.
  Future<RawSocket?> askerWhoNeverReads(int times) async {
    final tcp = await RawSocket.connect(
      InternetAddress.loopbackIPv4,
      receiver.port,
    );
    final RawSecureSocket tls;
    try {
      tls = await RawSecureSocket.secure(
        tcp,
        context: SecurityContext(withTrustedRoots: false),
        onBadCertificate: (_) => true,
      ).timeout(const Duration(seconds: 2));
    } on Object {
      tcp.close();
      return null;
    }
    tls.readEventsEnabled = false;
    final asks = utf8.encode('GET /who HTTP/1.1\r\nhost: x\r\n\r\n' * times);
    var at = 0;
    void push() {
      while (at < asks.length) {
        final written = tls.write(asks, at);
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
    return tcp;
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('receiver_connections_test');
    logs = [];
    host = null;
    await start();
  });

  tearDown(() async {
    await receiver.close();
    tmp.deleteSync(recursive: true);
  });

  JoinHost openHost() => JoinHost(digits: digits, me: hostPeer, key: key);

  Future<Socket> plain() =>
      Socket.connect(InternetAddress.loopbackIPv4, receiver.port);

  /// A new device starts adding over TLS: what the receiver answers.
  Future<int> joinStart() async {
    final guest = JoinGuest(digits: digits, me: guestPeer, host: hostPeer);
    final (status, _) = await Wire(receiver.port, acceptAny: true).send(
      'POST',
      '/join/start',
      utf8.encode(
        jsonEncode(
          JoinStartRequest(from: guestPeer, share: guest.share).toJson(),
        ),
      ),
      token: null,
    );
    return status;
  }

  /// After how long the receiver closes the connection of a sender of
  /// [head] who adds one byte to the body every 100 ms for as long as it is
  /// open. Null: still open after 3 s.
  Future<Duration?> trickled(String head) async {
    final socket = await SecureSocket.connect(
      InternetAddress.loopbackIPv4,
      receiver.port,
      context: SecurityContext(withTrustedRoots: false),
      onBadCertificate: (_) => true,
    );
    unawaited(socket.done.then((_) {}, onError: (Object _) {}));
    final closing = closedAfter(socket, const Duration(seconds: 3));
    var closed = false;
    unawaited(closing.then((_) => closed = true));
    socket.write(head);
    final drip = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!closed) socket.add(const [0x20]);
    });
    try {
      return await closing;
    } finally {
      drip.cancel();
      socket.destroy();
    }
  }

  group('a connection that does not finish its TLS handshake is closed at '
      'the deadline', () {
    test('one that says nothing', () async {
      final socket = await plain();
      addTearDown(socket.destroy);
      final after = await closedAfter(socket, const Duration(seconds: 3));
      expect(after, isNotNull, reason: 'still open after 3 s');
      expect(after!, greaterThan(handshake - const Duration(milliseconds: 50)));
      await eventually(() => receiver.connections == 0);
    });

    test('one that stops after its ClientHello', () async {
      final hello = await recordedClientHello();
      final socket = await plain();
      addTearDown(socket.destroy);
      // Given up, its connection is reset: what was written ends in error.
      unawaited(socket.done.then((_) {}, onError: (Object _) {}));
      socket.add(hello);
      final after = await closedAfter(socket, const Duration(seconds: 3));
      expect(after, isNotNull, reason: 'still open after 3 s');
      expect(after!, greaterThan(handshake - const Duration(milliseconds: 50)));
      await eventually(() => receiver.connections == 0);
    });

    test('one that its stranger resets before the receiver takes it, so that '
        'Dart cannot begin its TLS socket: the socket is closed and its place '
        'freed, nothing is written but the count of handshakes given up, and '
        'no TLS socket stays counted', () async {
      await receiver.close();
      await start(tallyEvery: const Duration(milliseconds: 200));
      final descriptors = openDescriptors();
      final tls = openTlsSockets;
      await resetBeforeTaken(receiver.port);
      await eventually(
        () => logs.isNotEmpty,
        timeout: const Duration(seconds: 2),
      );
      expect(logs.single, contains('1 handshakes given up'));
      expect(openTlsSockets, lessThanOrEqualTo(tls), reason: 'TLS counted');
      expect(receiver.connections, 0);
      await eventually(() => openDescriptors() == descriptors);
      await receiver.close();
      expect(logs, hasLength(1));
    });

    test('and at once when the receiver is closed: it is started again with '
        'every new key', () async {
      await receiver.close();
      await start(handshakeTimeout: const Duration(seconds: 20));
      final socket = await plain();
      addTearDown(socket.destroy);
      final closing = closedAfter(socket, const Duration(seconds: 3));
      await eventually(() => receiver.connections == 1);
      await receiver.close();
      expect(await closing, isNotNull, reason: 'still open after 3 s');
      expect(receiver.connections, 0);
    });
  });

  test('devices that finish the handshake and reset at that moment, more of '
      'them than there are places, take none of them', () async {
    // What a device does that gives up its question just then; Dart's HTTP
    // server fails at such a connection, and would keep its place.
    for (var round = 0; round < 8; round++) {
      await Future.wait([
        for (var i = 0; i < 50; i++)
          () async {
            try {
              (await RawPeer.connect(receiver.port)).reset();
            } on Object {
              // Gone before its own side was done.
            }
          }(),
      ]);
    }
    await eventually(
      () => receiver.connections == 0,
      timeout: const Duration(seconds: 8),
    );
    final (status, _) = await wire.send('GET', '/who', const [], token: null);
    expect(status, 200);
  });

  test('a stranger who sends headers without an end is cut long before '
      'they fill the memory; the next one gets an answer', () async {
    final stranger = await RawPeer.connect(receiver.port);
    stranger.send(utf8.encode('GET /who HTTP/1.1\r\nhost: x\r\n'));
    await eventually(() => receiver.connections == 1);
    var sent = 0;
    while (receiver.connections == 1 && sent < 600000) {
      final lines = [
        for (var i = 0; i < 200; i++) '${(sent + i).toRadixString(36)}:\r\n',
      ].join();
      try {
        stranger.send(utf8.encode(lines));
      } on Object {
        // The connection takes no more for now, or is gone.
      }
      sent += lines.length;
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    expect(receiver.connections, 0);
    expect(sent, lessThan(600000));
    final (status, _) = await wire.send('GET', '/who', const [], token: null);
    expect(status, 200);
  });

  test('past the cap a connection is closed as it comes; once the ones that '
      'held the places are gone, a device of the circle is served', () async {
    await receiver.close();
    // A long deadline: the four must still hold their places when the
    // fifth comes, however slow this machine is.
    await start(
      maxConnections: 4,
      handshakeTimeout: const Duration(seconds: 20),
    );
    final silent = [for (var i = 0; i < 4; i++) await plain()];
    addTearDown(() {
      for (final socket in silent) {
        socket.destroy();
      }
    });
    // Time for the receiver to take the four.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final fifth = await plain();
    addTearDown(fifth.destroy);
    final after = await closedAfter(fifth, const Duration(seconds: 3));
    expect(after, isNotNull, reason: 'the fifth connection was kept');
    expect(after!, lessThan(const Duration(seconds: 1)));
    expect(receiver.connections, 4);

    for (final socket in silent) {
      socket.destroy();
    }
    await eventually(() => receiver.connections == 0);
    expect((await wire.send('GET', '/who', [], token: null)).$1, 200);
  });

  test('a connection that finishes TLS and then asks nothing is closed '
      'within twice the time a connection may stay idle', () async {
    const quiet = Duration(milliseconds: 300);
    await receiver.close();
    await start(connectionIdleTimeout: quiet);
    final socket = await SecureSocket.connect(
      InternetAddress.loopbackIPv4,
      receiver.port,
      context: SecurityContext(withTrustedRoots: false),
      onBadCertificate: (_) => true,
    );
    unawaited(socket.done.then((_) {}, onError: (Object _) {}));
    addTearDown(socket.destroy);
    final after = await closedAfter(socket, const Duration(seconds: 3));
    expect(after, isNotNull, reason: 'still open after 3 s');
    expect(after!, lessThan(quiet * 2 + const Duration(milliseconds: 250)));
    await eventually(() => receiver.connections == 0);
  });

  group('what is turned away is written down only as counts, in one line '
      'at most once in a while', () {
    const every = Duration(seconds: 2);
    List<String> counts() =>
        logs.where((line) => line.startsWith('turned away')).toList();

    /// Sends [requests] in one go over one TLS connection and reads the
    /// answers until [answers] of them have come.
    Future<void> pipelined(String requests, int answers) async {
      final socket = await SecureSocket.connect(
        InternetAddress.loopbackIPv4,
        receiver.port,
        context: SecurityContext(withTrustedRoots: false),
        onBadCertificate: (_) => true,
      );
      unawaited(socket.done.then((_) {}, onError: (Object _) {}));
      try {
        final heard = StringBuffer();
        final all = Completer<void>();
        socket.listen((bytes) {
          heard.write(latin1.decode(bytes));
          final seen = 'HTTP/1.1 '.allMatches(heard.toString()).length;
          if (seen >= answers && !all.isCompleted) all.complete();
        }, onError: (Object _) {});
        socket.write(requests);
        await all.future.timeout(const Duration(seconds: 20));
      } finally {
        socket.destroy();
      }
    }

    test('a burst of 1,000 refused requests: one line, with how many, and '
        'nothing of what they said', () async {
      await receiver.close();
      await start(tallyEvery: every);
      await Future.wait([
        pipelined(
          'GET /a-strangers-own-path HTTP/1.1\r\nhost: x\r\n\r\n' * 500,
          500,
        ),
        pipelined(
          'POST /offer HTTP/1.1\r\nhost: x\r\n'
                  'authorization: Bearer not-the-key\r\n'
                  'content-length: 0\r\n\r\n' *
              500,
          500,
        ),
      ]);
      await eventually(
        () => counts().isNotEmpty,
        timeout: every + const Duration(seconds: 2),
      );
      final line = counts().single;
      expect(line, contains('500 without the key (401)'));
      expect(line, contains('500 for no such place (404)'));
      final everything = logs.join('\n');
      expect(everything, isNot(contains('a-strangers-own-path')));
      expect(everything, isNot(contains('not-the-key')));
      expect(everything, isNot(contains('/offer')));
      // The time after it is quiet: nothing more is written.
      await Future<void>.delayed(every + const Duration(milliseconds: 500));
      expect(counts(), hasLength(1));
    });

    test('connections turned away at the cap, handshakes given up and '
        'answers cut off at their deadline are counted in it', () async {
      await receiver.close();
      await start(
        maxConnections: 2,
        handshakeTimeout: const Duration(milliseconds: 300),
        closeLinger: const Duration(milliseconds: 300),
        tallyEvery: every,
      );
      // Two that never begin their TLS take both places, and three more
      // come while they hold them.
      final silent = [await plain(), await plain()];
      addTearDown(() {
        for (final socket in silent) {
          socket.destroy();
        }
      });
      await eventually(() => receiver.connections == 2);
      for (var i = 0; i < 3; i++) {
        final turned = await plain();
        unawaited(closedAfter(turned, const Duration(seconds: 3)));
        addTearDown(turned.destroy);
      }
      await eventually(() => receiver.connections == 0);
      // One that asks and never reads: an answer is cut off.
      final asker = await askerWhoNeverReads(10000);
      addTearDown(() => asker?.close());
      await eventually(
        () => counts().isNotEmpty,
        timeout: every + const Duration(seconds: 2),
      );
      final line = counts().single;
      expect(line, contains('3 at the cap'));
      expect(line, contains('2 handshakes given up'));
      expect(line, contains('1 answers cut off'));
    });

    test('refused requests to add a device, while adding is open: counted in '
        'it, and none written down one by one', () async {
      await receiver.close();
      host = openHost();
      await start(tallyEvery: every);
      await Future.wait([
        // Not a start: a 400 each.
        pipelined(
          'POST /join/start HTTP/1.1\r\nhost: x\r\n'
                  'content-length: 2\r\n\r\n{}' *
              200,
          200,
        ),
        // Not JSON: a 400 each.
        pipelined(
          'POST /join/finish HTTP/1.1\r\nhost: x\r\n'
                  'content-length: 8\r\n\r\nnot json' *
              200,
          200,
        ),
      ]);
      expect(
        logs.where((line) => !line.startsWith('turned away')).length,
        0,
        reason: 'lines written one by one',
      );
      await eventually(
        () => counts().isNotEmpty,
        timeout: every + const Duration(seconds: 2),
      );
      expect(counts().single, contains('400 refused while adding a device'));
      expect(logs.where((line) => !line.startsWith('turned away')), isEmpty);
    });

    test('after the close nothing more is written, not even for an answer '
        'that was on its way then and is cut off after it', () async {
      await receiver.close();
      await start(
        idleTimeout: const Duration(seconds: 3),
        closeLinger: const Duration(seconds: 6),
        tallyEvery: const Duration(milliseconds: 200),
      );
      // One that asks and never reads: the answers back up within a fraction
      // of a second here, and then one waits. Its deadline comes after the
      // close, while the close still lingers.
      final asker = await askerWhoNeverReads(10000);
      addTearDown(() => asker?.close());
      await eventually(() => receiver.connections == 1);
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      await receiver.close();
      final atTheClose = logs.length;
      await Future<void>.delayed(const Duration(milliseconds: 3500));
      expect(logs.skip(atTheClose), isEmpty);
    });

    test('a quiet time writes nothing', () async {
      await receiver.close();
      await start(tallyEvery: const Duration(milliseconds: 300));
      expect((await wire.send('GET', '/who', [], token: null)).$1, 200);
      expect((await wire.offer(1, 5, token: key.bearer)).$1, 200);
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(counts(), isEmpty);
    });
  });

  group('the cap bounds the descriptors, not only the count', () {
    test('waves of strangers who ask who is there and never read the '
        'answers: the receiver holds no more sockets than the cap allows, '
        'and none once they are gone, nor any TLS, nor what the strangers '
        'never took', () async {
      await receiver.close();
      await start(
        maxConnections: 8,
        closeLinger: const Duration(milliseconds: 300),
      );
      final tls = openTlsSockets;
      final before = openDescriptors();
      final strangers = <RawSocket>[];
      addTearDown(() {
        for (final tcp in strangers) {
          tcp.close();
        }
      });
      var most = 0;
      for (var wave = 0; wave < 5; wave++) {
        for (var i = 0; i < 8; i++) {
          final tcp = await askerWhoNeverReads(10000);
          if (tcp != null) strangers.add(tcp);
        }
        // What the receiver holds: all that is open here, but for the
        // strangers' own ends.
        for (var look = 0; look < 8; look++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          final receivers = openDescriptors() - before - strangers.length;
          if (receivers > most) most = receivers;
        }
      }
      expect(most, lessThanOrEqualTo(8 + 2));
      expect(receiver.connections, lessThanOrEqualTo(8));
      // Each TLS socket it closed reached its own end, which frees its TLS,
      // though the strangers still hold their ends.
      await eventually(
        () => openTlsSockets <= tls,
        timeout: const Duration(seconds: 2),
      );
      // Nor does this computer keep the answers they never took: a closed
      // connection that still holds some waits in FIN_WAIT_1 for as long as
      // its stranger holds the other end.
      expect(
        await finWait1(local: receiver.port),
        Platform.isMacOS ? 0 : null,
        reason: 'closed connections that still hold answers',
      );
      for (final tcp in strangers) {
        tcp.close();
      }
      strangers.clear();
      await eventually(
        () => openDescriptors() <= before,
        timeout: const Duration(seconds: 5),
      );
    });

    test('a sender whose body stops hears its 408 before the close, and its '
        'place is freed then, not at the linger', () async {
      host = openHost();
      final socket = await SecureSocket.connect(
        InternetAddress.loopbackIPv4,
        receiver.port,
        context: SecurityContext(withTrustedRoots: false),
        onBadCertificate: (_) => true,
      );
      addTearDown(socket.destroy);
      final heard = StringBuffer();
      final ended = Completer<void>();
      void end() {
        if (!ended.isCompleted) ended.complete();
      }

      socket.listen(
        (bytes) => heard.write(latin1.decode(bytes)),
        onError: (Object _) => end(),
        onDone: end,
      );
      socket.write(
        'POST /join/start HTTP/1.1\r\nhost: x\r\n'
        'content-length: 100\r\n\r\n{',
      );
      await ended.future.timeout(const Duration(seconds: 3));
      expect(heard.toString(), startsWith('HTTP/1.1 408'));
      // The linger is 5 s here: a place freed sooner was freed by the end
      // of the connection itself.
      await eventually(
        () => receiver.connections == 0,
        timeout: const Duration(seconds: 1),
      );
    });
  });

  group('a body that does not come keeps no connection', () {
    test('to a route that reads it: 408, and then the connection is '
        'closed', () async {
      // Whether this sender hears the 408 is left open: it keeps sending,
      // and a connection closed with bytes still unread is reset, which may
      // throw away an answer already on its way. A sender that stops hears
      // it (receiver_tls_test).
      host = openHost();
      final after = await trickled(
        'POST /join/start HTTP/1.1\r\nhost: x\r\n'
        'content-length: 100\r\n\r\n{',
      );
      expect(after, isNotNull, reason: 'still open after 3 s');
      expect(after!, lessThan(idle + const Duration(seconds: 1)));
      await eventually(() => receiver.connections == 0);
      // Its 408 is counted, as every refusal while adding is, and written
      // down at the close at the latest; no line of its own.
      await receiver.close();
      expect(logs, hasLength(1));
      expect(logs.single, contains('1 refused while adding a device'));
    });

    test('to a route that answers without reading it: the connection is '
        'closed within the time for a body', () async {
      for (final head in [
        // No bearer: 401.
        'POST /offer HTTP/1.1\r\nhost: x\r\ncontent-length: 100\r\n\r\n{',
        // Nothing is being added: 404.
        'POST /join/start HTTP/1.1\r\nhost: x\r\ncontent-length: 100\r\n\r\n{',
        // No such route: 404.
        'POST /elsewhere HTTP/1.1\r\nhost: x\r\ncontent-length: 100\r\n\r\n{',
        // The question that is answered to anyone, with a body.
        'GET /who HTTP/1.1\r\nhost: x\r\ncontent-length: 100\r\n\r\n{',
      ]) {
        final what = head.substring(0, head.indexOf(' HTTP'));
        final after = await trickled(head);
        expect(after, isNotNull, reason: '$what: still open after 3 s');
        expect(
          after!,
          lessThan(idle + const Duration(seconds: 1)),
          reason: what,
        );
      }
      await eventually(() => receiver.connections == 0);
      expect((await wire.send('GET', '/who', [], token: null)).$1, 200);
    });

    test('an upload of the own device that is refused and then stops: the '
        'connection is closed once it has been still for as long as an '
        'upload may be, and the request is kept for the next file', () async {
      final (_, offer) = await wire.offer(2, 2000, token: key.bearer);
      final id = offer!['id'] as String;
      final socket = await SecureSocket.connect(
        InternetAddress.loopbackIPv4,
        receiver.port,
        context: SecurityContext(withTrustedRoots: false),
        onBadCertificate: (_) => true,
      );
      unawaited(socket.done.then((_) {}, onError: (Object _) {}));
      addTearDown(socket.destroy);
      final closing = closedAfter(socket, const Duration(seconds: 3));
      // More than was offered: refused, once the body has come.
      socket
        ..write(
          'PUT /upload/big.jpg HTTP/1.1\r\nhost: x\r\n'
          'authorization: Bearer ${key.bearer}\r\n'
          'x-offer: $id\r\ncontent-length: 5000\r\n\r\n',
        )
        ..add(List.filled(100, 7));
      final after = await closing;
      expect(after, isNotNull, reason: 'still open after 3 s');
      expect(after!, greaterThan(idle - const Duration(milliseconds: 50)));
      expect(after, lessThan(idle + const Duration(seconds: 1)));
      expect(
        await wire.send(
          'PUT',
          '/upload/whole.jpg',
          [1, 2, 3],
          token: key.bearer,
          offerId: id,
        ),
        (200, 'saved'),
      );
    });
  });

  group('a peer that breaks off in the middle of a body', () {
    for (final (how, breakOff) in <(String, void Function(RawPeer))>[
      ('closes the connection', (peer) => peer.close()),
      ('resets it', (peer) => peer.reset()),
      ('sends what is not TLS', (peer) => peer.garble()),
    ]) {
      test('$how: that request ends without being written down as an '
          'error, its place is freed, and the next device is served', () async {
        host = openHost();
        final peer = await RawPeer.connect(receiver.port);
        peer.send(
          utf8.encode(
            'POST /join/start HTTP/1.1\r\nhost: x\r\n'
            'content-length: 100\r\n\r\n{"from":',
          ),
        );
        // Time for the request to reach its route.
        await Future<void>.delayed(const Duration(milliseconds: 200));
        breakOff(peer);
        await eventually(() => receiver.connections == 0);
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(logs.where((line) => line.startsWith('500')), isEmpty);
        expect(await joinStart(), 200);
      });
    }

    test('an upload that is reset in the middle leaves no half file, frees '
        'its place, and the next file arrives', () async {
      final (_, offer) = await wire.offer(2, 2000, token: key.bearer);
      final id = offer!['id'] as String;
      final peer = await RawPeer.connect(receiver.port);
      peer.send([
        ...utf8.encode(
          'PUT /upload/cut.jpg HTTP/1.1\r\nhost: x\r\n'
          'authorization: Bearer ${key.bearer}\r\n'
          'x-offer: $id\r\ncontent-length: 1000\r\n\r\n',
        ),
        ...List.filled(10, 7),
      ]);
      final part = File('${tmp.path}/in/cut.jpg.screensync.part');
      await eventually(part.existsSync);
      peer.reset();
      await eventually(() => !part.existsSync());
      await eventually(() => receiver.connections == 0);
      expect(
        await wire.send(
          'PUT',
          '/upload/whole.jpg',
          [1, 2, 3],
          token: key.bearer,
          offerId: id,
        ),
        (200, 'saved'),
      );
    });
  });
}
