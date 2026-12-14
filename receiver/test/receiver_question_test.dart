import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:test/test.dart';

import 'helpers.dart';

/// The question "who is there?" (`GET /who`): how a device is found on a
/// network that does not carry its announcement.
void main() {
  late Directory tmp;
  late Receiver receiver;
  late List<Offer> asked;
  late List<ReceiverEvent> events;
  late Wire wire;
  late Peer me;
  late String tag;
  DeviceType? type;

  Future<Receiver> start({String Function()? tag}) => Receiver.start(
    type: () => type ?? DeviceType.unknown,
    security: testIdentity.serverContext(),
    folder: () => Directory('${tmp.path}/in'),
    token: () => 't0k',
    me: () => me,
    tag: tag,
    decide: (o) {
      asked.add(o);
      return true;
    },
    port: 0,
    address: InternetAddress.loopbackIPv4,
    log: (_) {},
  );

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('receiver_question_test');
    type = null;
    asked = [];
    events = [];
    me = const Peer(id: '0123456789abcdef', name: 'MacBook Pro');
    tag = 'a1b2c3d4e5f60718';
    receiver = await start(tag: () => tag);
    receiver.events.listen(events.add);
    wire = Wire(receiver.port);
  });

  tearDown(() async {
    await receiver.close();
    tmp.deleteSync(recursive: true);
  });

  Future<(int, Object?)> who({String? token}) async {
    final (status, body) = await wire.send('GET', '/who', [], token: token);
    return (status, status == 200 ? jsonDecode(body) : body);
  }

  test('the answer is what the device announces: itself and the tag of '
      'its code', () async {
    final (status, json) = await who();
    expect(status, 200);
    expect(json, {
      'who': {'id': '0123456789abcdef', 'name': 'MacBook Pro'},
      'v': '2',
      'circle': 'a1b2c3d4e5f60718',
      'folders': true,
      'check': true,
    });
  });

  test('it says what type of device it is, as that is at the moment', () async {
    type = DeviceType.tablet;
    expect(((await who()).$2 as Map)['type'], 'tablet');
    type = DeviceType.pc;
    expect(((await who()).$2 as Map)['type'], 'pc');
    type = DeviceType.phone;
    expect(((await who()).$2 as Map)['type'], 'phone');
  });

  test('a type that is not known is not said at all', () async {
    type = DeviceType.unknown;
    expect(((await who()).$2 as Map).containsKey('type'), isFalse);
  });

  test('a device without a key says nothing of its type', () async {
    await receiver.close();
    type = DeviceType.pc;
    receiver = await Receiver.start(
      setUp: false,
      security: testIdentity.serverContext(),
      folder: () => Directory('${tmp.path}/in'),
      token: () => '',
      me: () => me,
      type: () => type!,
      decide: (_) => false,
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: (_) {},
    );
    wire = Wire(receiver.port);
    expect((await who()).$2, {'v': '2', 'setup': false, 'who': me.toJson()});
  });

  test('it needs no token: a device that asks does not know yet whether '
      'the other has its code', () async {
    expect((await who()).$1, 200);
    expect((await who(token: 'another')).$1, 200);
  });

  test('the name and the tag are those of the moment', () async {
    me = const Peer(id: '0123456789abcdef', name: 'Büro Mac');
    tag = 'ffffffffffffffff';
    final (_, json) = await who();
    expect(json, {
      'who': {'id': '0123456789abcdef', 'name': 'Büro Mac'},
      'v': '2',
      'circle': 'ffffffffffffffff',
      'folders': true,
      'check': true,
    });
  });

  test('nobody is asked and nothing is told to the app', () async {
    await who();
    expect(asked, isEmpty);
    expect(events, isEmpty);
  });

  test('only a GET is the question', () async {
    expect((await wire.send('POST', '/who', [], token: null)).$1, 404);
    expect((await wire.send('PUT', '/who', [], token: null)).$1, 404);
    expect((await wire.send('GET', '/who/else', [], token: null)).$1, 404);
  });

  test('everything else still needs the token', () async {
    expect((await wire.send('GET', '/offer/x', [], token: null)).$1, 401);
  });

  group('a device that is not set up', () {
    late Receiver bare;
    late Wire to;

    setUp(() async {
      bare = await Receiver.start(
        setUp: false,
        security: testIdentity.serverContext(),
        folder: () => Directory('${tmp.path}/never'),
        token: () => 't0k',
        me: () => me,
        tag: () => tag,
        joining: () => true,
        decide: (o) {
          asked.add(o);
          return true;
        },
        port: 0,
        address: InternetAddress.loopbackIPv4,
        log: (_) {},
      );
      bare.events.listen(events.add);
      to = Wire(bare.port);
    });
    tearDown(() => bare.close());

    test('says who it is and that it is not set up, and names no circle '
        'and no adding', () async {
      final (status, body) = await to.send('GET', '/who', [], token: null);
      expect(status, 200);
      expect(jsonDecode(body), {
        'who': {'id': '0123456789abcdef', 'name': 'MacBook Pro'},
        'v': '2',
        'setup': false,
      });
    });

    test('takes nothing: no request, no file, no adding, even with the '
        'token, and its folder is never made', () async {
      final offer = utf8.encode(
        jsonEncode({
          'count': 1,
          'bytes': 3,
          'kind': 'files',
          'from': {'id': 'fedcba9876543210', 'name': 'Pixel 8'},
        }),
      );
      for (final (method, path, body) in [
        ('POST', '/offer', offer),
        ('GET', '/offer/x', <int>[]),
        ('PUT', '/upload/a.txt', [1, 2, 3]),
        ('POST', '/offer/x/done', <int>[]),
        ('POST', '/join/start', utf8.encode('{}')),
        ('POST', '/join/finish', utf8.encode('{}')),
      ]) {
        for (final token in ['t0k', null]) {
          expect(
            (await to.send(method, path, body, token: token)).$1,
            404,
            reason: '$method $path with ${token ?? 'no token'}',
          );
        }
      }
      expect(asked, isEmpty);
      expect(events, isEmpty);
      expect(Directory('${tmp.path}/never').existsSync(), isFalse);
    });
  });

  test(
    'a receiver that was given no tag does not answer the question',
    () async {
      final silent = await start();
      addTearDown(silent.close);
      final (status, _) = await Wire(silent.port)
          .send('GET', '/who', [], token: null);
      expect(status, 404);
    },
  );
}
