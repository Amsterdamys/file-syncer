import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:test/test.dart';

import 'helpers.dart';

const guestPeer = Peer(id: 'a1b2c3d4e5f60011', name: 'Pixel 8');
const hostPeer = Peer(id: 'c0ffee0000000001', name: 'MacBook Pro');
const digits = '418205';

/// A device of the circle that speaks to this one is there, at the
/// address it speaks from: the receiver says so to the app.
void main() {
  late Directory tmp;
  late Receiver receiver;
  late List<String> logs;
  late List<(Peer, InternetAddress?)> heard;
  late JoinHost? host;
  late Wire wire;
  final key = CircleKey(List.generate(32, (i) => i));

  Future<Receiver> start({InternetAddress? address, bool tell = true}) async {
    final r = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: () => Directory('${tmp.path}/in'),
      token: () => 't0k',
      tag: () => key.tag,
      me: () => hostPeer,
      decide: (_) => true,
      joining: () => host != null,
      join: () => host,
      port: 0,
      address: address,
      log: logs.add,
      onHeard: tell ? (from, address) => heard.add((from, address)) : null,
    );
    addTearDown(r.close);
    return r;
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('receiver_heard_test');
    logs = [];
    heard = [];
    host = null;
    receiver = await start(address: InternetAddress.loopbackIPv4);
    wire = Wire(receiver.port);
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  const from = {'id': 'a1b2c3d4e5f60011', 'name': 'Pixel 8'};

  void expectHeard(int times) {
    expect(heard, hasLength(times));
    for (final (peer, address) in heard) {
      expect(peer.id, guestPeer.id);
      expect(peer.name, guestPeer.name);
      expect(address, InternetAddress.loopbackIPv4);
    }
  }

  test('a request to send says who asks and from where', () async {
    final (status, _) = await wire.offer(1, 3, from: from);
    expect(status, 200);
    expectHeard(1);
  });

  test('each file that arrives says it again', () async {
    final (_, json) = await wire.offer(2, 6, from: from);
    final id = json!['id'] as String;
    heard.clear();
    expect(
      (await wire.send('PUT', '/upload/a.txt', [1, 2, 3], offerId: id)).$1,
      200,
    );
    expectHeard(1);
    expect(
      (await wire.send('PUT', '/upload/b.txt', [1, 2, 3], offerId: id)).$1,
      200,
    );
    expectHeard(2);
  });

  test('a text that arrives says it', () async {
    final (_, json) = await wire.offer(1, 2, from: from, kind: 'text');
    final id = json!['id'] as String;
    heard.clear();
    expect(
      (await wire.send(
        'PUT',
        '/upload/t.txt',
        utf8.encode('hi'),
        offerId: id,
      )).$1,
      200,
    );
    expectHeard(1);
  });

  test('a device that was added says it, once it has the key', () async {
    host = JoinHost(digits: digits, me: hostPeer, key: key);
    final any = Wire(receiver.port, acceptAny: true);
    final guest = JoinGuest(digits: digits, me: guestPeer, host: hostPeer);
    final (_, b1) = await any.send(
      'POST',
      '/join/start',
      utf8.encode(
        jsonEncode(
          JoinStartRequest(from: guestPeer, share: guest.share).toJson(),
        ),
      ),
      token: null,
    );
    final started = JoinStart.fromJson(jsonDecode(b1))!;
    // Not before it has proved that it knows the digits.
    expect(heard, isEmpty);
    final (s2, _) = await any.send(
      'POST',
      '/join/finish',
      utf8.encode(
        jsonEncode(
          JoinFinishRequest(
            session: started.session,
            confirm: guest.confirmFor(started),
          ).toJson(),
        ),
      ),
      token: null,
    );
    expect(s2, 200);
    expectHeard(1);
  });

  test('a guest with the wrong digits is not heard', () async {
    host = JoinHost(digits: digits, me: hostPeer, key: key);
    final any = Wire(receiver.port, acceptAny: true);
    final guest = JoinGuest(digits: '999999', me: guestPeer, host: hostPeer);
    final (_, b1) = await any.send(
      'POST',
      '/join/start',
      utf8.encode(
        jsonEncode(
          JoinStartRequest(from: guestPeer, share: guest.share).toJson(),
        ),
      ),
      token: null,
    );
    final started = JoinStart.fromJson(jsonDecode(b1))!;
    final (s2, _) = await any.send(
      'POST',
      '/join/finish',
      utf8.encode(
        jsonEncode(
          JoinFinishRequest(
            session: started.session,
            confirm: guest.confirmFor(started),
          ).toJson(),
        ),
      ),
      token: null,
    );
    expect(s2, 403);
    expect(heard, isEmpty);
  });

  test('what does not say who asks is nobody: who, a check, a wrong '
      'token, a request for another device', () async {
    expect((await wire.send('GET', '/who', [], token: null)).$1, 200);
    expect((await wire.offer(1, 3, from: from, token: 'other')).$1, 401);
    expect(
      (await wire.offer(1, 3, from: from, to: 'ffffffffffffffff')).$2!['state'],
      'other',
    );
    await wire.post('/check', {'check': '00000000000000aa', 'items': []});
    expect(heard, isEmpty);
  });

  test('on the listener for both kinds of addresses, a device that comes '
      'over IPv4 is told with its IPv4 address', () async {
    final both = await start();
    final (status, _) = await Wire(both.port).offer(1, 3, from: from);
    expect(status, 200);
    expectHeard(1);
    expect(heard.single.$2!.type, InternetAddressType.IPv4);
  });

  test('an IPv4 address inside an IPv6 one is that IPv4 address', () {
    expect(
      plainAddress(InternetAddress('::ffff:192.0.2.7'))!.address,
      '192.0.2.7',
    );
    expect(plainAddress(InternetAddress('192.0.2.7'))!.address, '192.0.2.7');
    expect(
      plainAddress(InternetAddress('2001:db8::7'))!.address,
      '2001:db8::7',
    );
    expect(plainAddress(null), isNull);
  });

  test('a listener that throws does not harm the request', () async {
    final r = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: () => Directory('${tmp.path}/in'),
      token: () => 't0k',
      me: () => hostPeer,
      decide: (_) => true,
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: logs.add,
      onHeard: (_, _) => throw StateError('no'),
    );
    addTearDown(r.close);
    final (status, json) = await Wire(r.port).offer(1, 3, from: from);
    expect(status, 200);
    expect(json!['state'], 'accepted');
  });

  test('without a listener everything is as it was, and no line of the '
      'log holds the address', () async {
    final quiet = await start(
      address: InternetAddress.loopbackIPv4,
      tell: false,
    );
    final (_, json) = await Wire(quiet.port).offer(1, 3, from: from);
    final id = json!['id'] as String;
    expect(
      (await Wire(
        quiet.port,
      ).send('PUT', '/upload/a.txt', [1, 2, 3], offerId: id)).$1,
      200,
    );
    await wire.offer(1, 3, from: from);
    expect(heard, hasLength(1));
    expect(logs.join('\n'), isNot(contains('127.0.0.1')));
  });
}
