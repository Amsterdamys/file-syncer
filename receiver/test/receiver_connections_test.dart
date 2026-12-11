import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:screensync_protocol/protocol.dart';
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
    final soLinger = Platform.isLinux || Platform.isAndroid ? 13 : 0x80;
    // linger {on: 1, seconds: 0}: closing sends a reset, not a goodbye.
    _tcp.setRawOption(
      RawSocketOption(
        RawSocketOption.levelSocket,
        soLinger,
        Uint8List(8)..[0] = 1,
      ),
    );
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
    int maxConnections = 64,
    Duration handshakeTimeout = handshake,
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
      idleTimeout: idle,
      handshakeTimeout: handshakeTimeout,
      maxConnections: maxConnections,
    );
    wire = Wire(receiver.port);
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
      socket.add(hello);
      final after = await closedAfter(socket, const Duration(seconds: 3));
      expect(after, isNotNull, reason: 'still open after 3 s');
      expect(after!, greaterThan(handshake - const Duration(milliseconds: 50)));
      await eventually(() => receiver.connections == 0);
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
      expect(logs, contains('408 timeout: POST /join/start'));
      await eventually(() => receiver.connections == 0);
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
