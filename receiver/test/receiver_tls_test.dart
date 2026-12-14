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

void main() {
  late Directory tmp;
  late Receiver receiver;
  late List<String> logs;
  late bool joining;
  late JoinHost? host;
  late Wire wire;
  final key = CircleKey(List.generate(32, (i) => i));

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('receiver_tls_test');
    logs = [];
    joining = false;
    host = null;
    receiver = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: () => Directory('${tmp.path}/in'),
      token: () => key.bearer,
      tag: () => key.tag,
      me: () => hostPeer,
      decide: (_) => true,
      joining: () => joining,
      join: () => host,
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: logs.add,
      idleTimeout: const Duration(milliseconds: 300),
    );
    wire = Wire(receiver.port);
  });

  tearDown(() async {
    await receiver.close();
    tmp.deleteSync(recursive: true);
  });

  JoinHost openHost() => JoinHost(digits: digits, me: hostPeer, key: key);

  Future<(int, String)> post(String path, Object? body, {Wire? on}) =>
      (on ?? Wire(receiver.port, acceptAny: true)).send(
        'POST',
        path,
        body is List<int> ? body : utf8.encode(jsonEncode(body)),
        token: null,
      );

  test('a device of the circle sends a file over TLS', () async {
    final (status, offer) = await wire.offer(1, 5, token: key.bearer);
    expect(status, 200);
    expect(offer!['state'], 'accepted');
    final id = offer['id'] as String;
    final (up, _) = await wire.send(
      'PUT',
      '/upload/a.txt',
      utf8.encode('hello'),
      token: key.bearer,
      offerId: id,
    );
    expect(up, 200);
    expect(File('${tmp.path}/in/a.txt').readAsStringSync(), 'hello');
    final (end, _) = await wire.done(id, token: key.bearer);
    expect(end, 200);
  });

  test('without the bearer it is 401 over TLS too', () async {
    expect((await wire.offer(1, 5, token: null)).$1, 401);
    expect((await wire.offer(1, 5, token: 'wrong')).$1, 401);
    expect((await wire.offer(1, 5, token: '${key.bearer}0')).$1, 401);
  });

  test('a client of another circle refuses the certificate', () async {
    final other = CircleIdentity.of(
      CircleKey(List.generate(32, (i) => 100 + i)),
    );
    await expectLater(
      Wire(receiver.port, identity: other).send('GET', '/who', []),
      throwsA(isA<HandshakeException>()),
    );
    expect(logs, isEmpty);
    expect((await wire.send('GET', '/who', [], token: null)).$1, 200);
  });

  test('plain HTTP to the TLS port gets no answer, and TLS still works '
      'afterwards', () async {
    final socket = await Socket.connect(
      InternetAddress.loopbackIPv4,
      receiver.port,
    );
    socket.write(
      'GET /secret-path HTTP/1.1\r\nHost: x\r\n'
      'Authorization: Bearer secret-header\r\n\r\n',
    );
    await socket.flush();
    final got = <int>[];
    await socket
        .listen(got.addAll, onError: (_) {})
        .asFuture<void>()
        .timeout(const Duration(seconds: 3), onTimeout: () {});
    socket.destroy();
    expect(
      utf8.decode(got, allowMalformed: true),
      isNot(contains('HTTP/1.1 2')),
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final everything = logs.join('\n');
    expect(everything, isNot(contains('secret-path')));
    expect(everything, isNot(contains('secret-header')));
    expect(everything, isNot(contains('Authorization')));
    expect(logs.length, lessThanOrEqualTo(1));
    final (status, _) = await wire.send('GET', '/who', [], token: null);
    expect(status, 200);
  });

  test('who over TLS says v 2, the circle, and join while adding', () async {
    var (status, body) = await wire.send('GET', '/who', [], token: null);
    expect(status, 200);
    expect(jsonDecode(body), {
      'v': '2',
      'circle': key.tag,
      'folders': true,
      'check': true,
      'who': hostPeer.toJson(),
    });
    joining = true;
    (status, body) = await wire.send('GET', '/who', [], token: null);
    expect(jsonDecode(body), {
      'v': '2',
      'circle': key.tag,
      'join': true,
      'folders': true,
      'check': true,
      'who': hostPeer.toJson(),
    });
  });

  test(
    'adding over TLS hands the key to a guest with the right digits',
    () async {
      host = openHost();
      final guest = JoinGuest(digits: digits, me: guestPeer, host: hostPeer);
      final (s1, b1) = await post(
        '/join/start',
        JoinStartRequest(from: guestPeer, share: guest.share).toJson(),
      );
      expect(s1, 200);
      final start = JoinStart.fromJson(jsonDecode(b1))!;
      final confirm = guest.confirmFor(start);
      final (s2, b2) = await post(
        '/join/finish',
        JoinFinishRequest(session: start.session, confirm: confirm).toJson(),
      );
      expect(s2, 200);
      final opened = guest.open(JoinFinish.fromJson(jsonDecode(b2))!);
      expect(opened, key);
      expect(host!.state, JoinHostState.added);
      expect(logs.join(), isNot(contains(digits)));
    },
  );

  test('an error of the server stream is told by its type only', () {
    // No loopback client could make the server stream fail (it drops every
    // failed handshake by itself), so the line is tested where it is made.
    expect(
      connectionFailedLine(const SocketException('GET /secret-path')),
      'connection failed: SocketException',
    );
    expect(
      connectionFailedLine(const HandshakeException('Authorization: x')),
      isNot(contains('Authorization')),
    );
  });

  test('both routes that read a body answer 408 when it stalls', () async {
    host = openHost();
    for (final path in ['/offer', '/join/start']) {
      final socket = await SecureSocket.connect(
        InternetAddress.loopbackIPv4,
        receiver.port,
        onBadCertificate: (_) => true,
      );
      addTearDown(socket.destroy);
      socket.write(
        'POST $path HTTP/1.1\r\nhost: x\r\n'
        'authorization: Bearer ${key.bearer}\r\n'
        'content-length: 100\r\n\r\n{',
      );
      final head = StringBuffer();
      await for (final chunk in socket.timeout(const Duration(seconds: 3))) {
        head.write(latin1.decode(chunk));
        if (head.toString().contains('\r\n')) break;
      }
      expect(head.toString(), startsWith('HTTP/1.1 408'));
      socket.destroy();
    }
  });

  group('the join routes', () {
    Future<JoinStart> started(JoinGuest guest) async {
      final (status, body) = await post(
        '/join/start',
        JoinStartRequest(from: guestPeer, share: guest.share).toJson(),
      );
      expect(status, 200);
      return JoinStart.fromJson(jsonDecode(body))!;
    }

    test('answer 404 when nothing is being added', () async {
      final guest = JoinGuest(digits: digits, me: guestPeer, host: hostPeer);
      final start = JoinStartRequest(from: guestPeer, share: guest.share);
      expect((await post('/join/start', start.toJson())).$1, 404);
      expect(
        (await post(
          '/join/finish',
          JoinFinishRequest(session: 's', confirm: Uint8List(32)).toJson(),
        )).$1,
        404,
      );
    });

    test('answer 410 after it closed', () async {
      host = openHost()..cancel();
      final guest = JoinGuest(digits: digits, me: guestPeer, host: hostPeer);
      final (status, body) = await post(
        '/join/start',
        JoinStartRequest(from: guestPeer, share: guest.share).toJson(),
      );
      expect((status, body), (410, 'closed'));
    });

    test('answer 403 for wrong digits', () async {
      host = openHost();
      final guest = JoinGuest(digits: '999999', me: guestPeer, host: hostPeer);
      final start = await started(guest);
      final (status, body) = await post(
        '/join/finish',
        JoinFinishRequest(
          session: start.session,
          confirm: guest.confirmFor(start),
        ).toJson(),
      );
      expect((status, body), (403, 'no match'));
    });

    test('answer 409 while a handshake runs', () async {
      host = openHost();
      await started(JoinGuest(digits: digits, me: guestPeer, host: hostPeer));
      final second = JoinGuest(digits: digits, me: guestPeer, host: hostPeer);
      final (status, body) = await post(
        '/join/start',
        JoinStartRequest(from: guestPeer, share: second.share).toJson(),
      );
      expect((status, body), (409, 'busy'));
    });

    test(
      'answer 400 to a body that is too long, not JSON or not a request',
      () async {
        host = openHost();
        final guest = JoinGuest(digits: digits, me: guestPeer, host: hostPeer);
        for (final path in ['/join/start', '/join/finish']) {
          expect((await post(path, utf8.encode('{"a":'))).$1, 400);
          expect((await post(path, <String, Object?>{})).$1, 400);
          expect((await post(path, utf8.encode('x' * 5000))).$1, 400);
        }
        // An empty device id never reaches the host.
        final empty = JoinStartRequest(
          from: guestPeer,
          share: guest.share,
        ).toJson()..['from'] = {'id': '', 'name': 'Pixel 8'};
        expect((await post('/join/start', empty)).$1, 400);
        expect(host!.failures, 0);
        expect(host!.state, JoinHostState.open);
      },
    );

    test('need no bearer, and only POST', () async {
      host = openHost();
      expect((await wire.send('GET', '/join/start', [], token: null)).$1, 404);
    });
  });
}
