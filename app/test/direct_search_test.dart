import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/direct_search.dart';
import 'package:screensync/src/events.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'fakes.dart';
import 'tls_helpers.dart';

const macId = '0123456789abcdef';
const phoneId = 'fedcba9876543210';
const tag = 'a1b2c3d4e5f60718';

InternetAddress ip(String address) => InternetAddress(address);

List<String> texts(Iterable<InternetAddress> addresses) => [
  for (final a in addresses) a.address,
];

FoundDevice device(String id, String name, Uri base) => FoundDevice(
  peer: Peer(id: id, name: name),
  address: base,
);

/// The questions of the checks of announced devices, as the tests of their
/// places see them: what was asked, in that order, how many are under way,
/// and the most there were at a time. A question at an address in
/// [answers] is answered at once; any other is held in [held] until the
/// test ends it.
class Questions {
  Questions(this.answers);

  final Map<Uri, FoundDevice> answers;
  final asked = <Uri>[];
  final held = <Uri, Completer<FoundDevice?>>{};
  var underWay = 0;
  var most = 0;

  Future<FoundDevice?> answer(Uri base) {
    asked.add(base);
    if (++underWay > most) most = underWay;
    final known = answers[base];
    final answer = known != null
        ? Future<FoundDevice?>.value(known)
        : (held[base] = Completer<FoundDevice?>()).future;
    return answer.whenComplete(() => underWay--);
  }
}

void main() {
  windowsSearchTests();
  group('homeNetwork', () {
    test('a phone, tablet or Mac: Wi-Fi and cable, by their names', () {
      for (final name in [
        'wlan0',
        'wlan1',
        'eth0',
        'en0',
        'en5',
        'ap0',
        'swlan0',
        'bridge100',
      ]) {
        expect(homeNetwork(name, windows: false), isTrue, reason: name);
      }
    });

    test('a phone, tablet or Mac: never the mobile network, a tunnel or '
        'anything unknown', () {
      for (final name in [
        'rmnet_data0',
        'rmnet0',
        'ccmni1',
        'pdp_ip0',
        'seth_lte0',
        'clat4',
        'v4-rmnet_data0',
        'tun0',
        'utun3',
        'ppp0',
        'wg0',
        'ipsec0',
        'awdl0',
        'llw0',
        'p2p0',
        'lo0',
        'dummy0',
        'something',
      ]) {
        expect(homeNetwork(name, windows: false), isFalse, reason: name);
      }
    });

    test('Windows names its networks in words, in the user\'s language: '
        'all of them, but for those of virtual machines and tunnels', () {
      for (final name in [
        'Ethernet',
        'Ethernet 2',
        'Wi-Fi',
        'Беспроводная сеть',
      ]) {
        expect(homeNetwork(name, windows: true), isTrue, reason: name);
      }
      for (final name in [
        'vEthernet (WSL)',
        'vEthernet (Default Switch)',
        'VirtualBox Host-Only Network',
        'VMware Network Adapter VMnet8',
        'OpenVPN TAP-Windows6',
        'WireGuard Tunnel',
        'Tailscale',
        'ZeroTier One',
        'Loopback Pseudo-Interface 1',
        'tun0',
      ]) {
        expect(homeNetwork(name, windows: true), isFalse, reason: name);
      }
    });
  });

  group('neighbours', () {
    test('the other 253 addresses of the device\'s own block of 256', () {
      final all = texts(neighbours([ip('192.168.1.23')]));
      expect(all, hasLength(253));
      expect(all.first, '192.168.1.1');
      expect(all.last, '192.168.1.254');
      expect(all, isNot(contains('192.168.1.23')));
      expect(all, isNot(contains('192.168.1.0')));
      expect(all, isNot(contains('192.168.1.255')));
      expect(all.toSet(), hasLength(253));
    });

    test('only home addresses: never the internet, a mobile network\'s '
        'shared range, or what is no network at all', () {
      expect(
        neighbours([
          ip('8.8.8.8'),
          ip('100.64.1.2'),
          ip('169.254.7.7'),
          ip('127.0.0.1'),
          ip('172.15.0.4'),
          ip('172.32.0.4'),
          ip('192.169.0.4'),
          ip('11.0.0.4'),
          ip('fd00::5'),
          ip('fe80::1'),
        ]),
        isEmpty,
      );
    });

    test('each of the three home ranges', () {
      expect(texts(neighbours([ip('10.0.0.7')])).first, '10.0.0.1');
      expect(texts(neighbours([ip('172.16.4.7')])).first, '172.16.4.1');
      expect(texts(neighbours([ip('172.31.4.7')])).first, '172.31.4.1');
      expect(texts(neighbours([ip('192.168.0.7')])).first, '192.168.0.1');
    });

    test('a device on cable and Wi-Fi at once has two addresses in one '
        'block: it is asked once, and neither is its own', () {
      final all = texts(neighbours([ip('192.168.1.23'), ip('192.168.1.40')]));
      expect(all, hasLength(252));
      expect(all, isNot(contains('192.168.1.23')));
      expect(all, isNot(contains('192.168.1.40')));
    });

    test('two blocks take turns, so that neither waits for the other', () {
      final all = texts(neighbours([ip('192.168.1.23'), ip('10.0.0.7')]));
      expect(all, hasLength(506));
      expect(all.take(4), [
        '192.168.1.1',
        '10.0.0.1',
        '192.168.1.2',
        '10.0.0.2',
      ]);
    });

    test('at most four blocks, the first ones', () {
      final all = texts(
        neighbours([
          ip('192.168.1.2'),
          ip('192.168.2.2'),
          ip('192.168.3.2'),
          ip('192.168.4.2'),
          ip('192.168.5.2'),
        ]),
      );
      expect(all, hasLength(4 * 253));
      expect(all.where((a) => a.startsWith('192.168.5.')), isEmpty);
    });

    test('no address, nothing to ask', () {
      expect(neighbours([]), isEmpty);
    });
  });

  group('askWho', () {
    late Directory tmp;
    late HttpClient client;

    setUp(() {
      tmp = Directory.systemTemp.createTempSync('direct_search_test');
      client = circleClient(testIdentity);
    });

    tearDown(() {
      client.close(force: true);
      tmp.deleteSync(recursive: true);
    });

    Future<Uri> receiver({
      String id = macId,
      String itsTag = tag,
      CircleIdentity? circle,
      bool joining = false,
      DeviceType type = DeviceType.unknown,
    }) async {
      final receiver = await Receiver.start(
        type: () => type,
        security: (circle ?? testIdentity).serverContext(),
        joining: () => joining,
        folder: () => Directory('${tmp.path}/in'),
        token: () => 't0k',
        me: () => Peer(id: id, name: 'MacBook Pro'),
        tag: () => itsTag,
        decide: (_) => true,
        port: 0,
        address: InternetAddress.loopbackIPv4,
        log: (_) {},
      );
      addTearDown(receiver.close);
      return Uri.parse('https://127.0.0.1:${receiver.port}');
    }

    /// Something else that listens where a device might, in the circle's
    /// own certificate (so that only what it says is in question).
    Future<Uri> server(void Function(HttpRequest request) answer) async {
      final server = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        testIdentity.serverContext(),
      );
      addTearDown(() => server.close(force: true));
      server.listen(answer);
      return Uri.parse('https://127.0.0.1:${server.port}');
    }

    /// Something that listens in plain HTTP, as a version 1 device does.
    Future<Uri> plainServer(void Function(HttpRequest request) answer) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen(answer);
      return Uri.parse('https://127.0.0.1:${server.port}');
    }

    Future<Uri> saying(Object? json) => server((request) {
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(json));
      request.response.close();
    });

    test('asking finds a device of this circle: who it is, at the address '
        'that answered', () async {
      final base = await receiver();
      final found = await askWho(client, base, tag: tag);
      expect(found!.peer, const Peer(id: macId, name: 'MacBook Pro'));
      expect(found.address, base);
      expect(found.outdated, isFalse);
    });

    test('the answer says what type the device is; one from before says '
        'nothing, and one that says another word is not known', () async {
      expect(
        (await askWho(
          client,
          await receiver(type: DeviceType.tablet),
          tag: tag,
        ))!.type,
        DeviceType.tablet,
      );
      const old = {
        'v': '2',
        'circle': tag,
        'folders': true,
        'who': {'id': macId, 'name': 'MacBook Pro'},
      };
      final before = await askWho(client, await saying(old), tag: tag);
      expect(before!.peer.name, 'MacBook Pro');
      expect(before.type, DeviceType.unknown);
      for (final said in [
        'watch',
        'PC',
        1,
        true,
        null,
        ['pc'],
      ]) {
        final found = await askWho(
          client,
          await saying({...old, 'type': said}),
          tag: tag,
        );
        expect(found!.type, DeviceType.unknown, reason: '$said');
        expect(found.folders, isTrue);
      }
      expect(
        (await askWho(
          client,
          await saying({...old, 'type': 'pc'}),
          tag: tag,
        ))!.type,
        DeviceType.pc,
      );
    });

    test('the answer says whether the device can check for duplicates; '
        'one from before says nothing, and cannot be asked', () async {
      expect(
        (await askWho(client, await receiver(), tag: tag))!.checks,
        isTrue,
      );
      const old = {
        'v': '2',
        'circle': tag,
        'folders': true,
        'who': {'id': macId, 'name': 'MacBook Pro'},
      };
      expect(
        (await askWho(client, await saying(old), tag: tag))!.checks,
        isFalse,
      );
      for (final said in ['1', 1, false]) {
        final found = await askWho(
          client,
          await saying({...old, 'check': said}),
          tag: tag,
        );
        expect(found!.checks, isFalse, reason: '$said');
      }
    });

    test('the answer says whether the device keeps folders; one from '
        'before (2.1.2 and older) says nothing, and is not known to', () async {
      // The receiver of today.
      expect(
        (await askWho(client, await receiver(), tag: tag))!.folders,
        isTrue,
      );
      const old = {
        'v': '2',
        'circle': tag,
        'who': {'id': macId, 'name': 'MacBook Pro'},
      };
      final before = await askWho(client, await saying(old), tag: tag);
      expect(before!.peer.name, 'MacBook Pro');
      expect(before.folders, isFalse);
      for (final said in ['1', 1, false]) {
        final found = await askWho(
          client,
          await saying({...old, 'folders': said}),
          tag: tag,
        );
        expect(found!.folders, isFalse, reason: '$said');
      }
    });

    test(
      'it does not find another circle, nor a plain HTTP listener',
      () async {
        // Another circle's receiver: its certificate does not hold our key.
        final other = await receiver(circle: otherIdentity, itsTag: tag);
        expect(await askWho(client, other, tag: tag), isNull);
        // A listener of the version 1 kind: no TLS at all.
        final plain = await plainServer((request) {
          request.response
            ..write(
              jsonEncode({
                'v': '2',
                'circle': tag,
                'who': {'id': macId, 'name': 'MacBook Pro'},
              }),
            )
            ..close();
        });
        expect(await askWho(client, plain, tag: tag), isNull);
      },
    );

    test(
      'a 1.x answer, with the code\'s tag and no version, is nobody\'s',
      () async {
        final base = await saying({
          'code': tag,
          'who': {'id': macId, 'name': 'MacBook Pro'},
        });
        expect(await askWho(client, base, tag: tag), isNull);
      },
    );

    test(
      'askJoining finds a device that is adding, whatever its circle',
      () async {
        final any = anyCertificateClient();
        addTearDown(() => any.close(force: true));
        final mine = await receiver(joining: true);
        final theirs = await receiver(
          id: phoneId,
          circle: otherIdentity,
          itsTag: 'ffffffffffffffff',
          joining: true,
        );
        expect(
          (await askJoining(any, mine))!.peer,
          const Peer(id: macId, name: 'MacBook Pro'),
        );
        expect(
          (await askJoining(any, theirs))!.peer,
          const Peer(id: phoneId, name: 'MacBook Pro'),
        );
      },
    );

    test(
      'askJoining does not find a device whose Add another device is closed, '
      'nor what is no device',
      () async {
        final any = anyCertificateClient();
        addTearDown(() => any.close(force: true));
        expect(await askJoining(any, await receiver()), isNull);
        for (final json in [
          {
            'v': '2',
            'join': 'yes',
            'who': {'id': macId, 'name': 'MacBook Pro'},
          },
          {
            'join': true,
            'who': {'id': macId, 'name': 'MacBook Pro'},
          },
          {'v': '2', 'join': true},
          'hello',
        ]) {
          expect(
            await askJoining(any, await saying(json)),
            isNull,
            reason: '$json',
          );
        }
      },
    );

    test('askJoining reads at most 4 KB, and a stranger\'s big or broken '
        'answer is nobody, not an exception', () async {
      final any = anyCertificateClient();
      addTearDown(() => any.close(force: true));
      final big = await server((request) {
        request.response.write(
          jsonEncode({
            'v': '2',
            'join': true,
            'who': {'id': macId, 'name': 'MacBook Pro'},
            'more': 'x' * 100000,
          }),
        );
        request.response.close();
      });
      expect(await askJoining(any, big), isNull);
      final broken = await server((request) {
        request.response
          ..add([0xff, 0xfe, 0xfd])
          ..close();
      });
      expect(await askJoining(any, broken), isNull);
    });

    test(
      'a device that says another circle\'s tag is somebody else\'s',
      () async {
        final base = await receiver(itsTag: 'ffffffffffffffff');
        expect(await askWho(client, base, tag: tag), isNull);
      },
    );

    test('askWhoTelling, the direct search\'s question, says so when what '
        'answers does not hold the circle\'s key, or speaks no TLS: someone '
        'else is there; nothing listening there is still no answer', () async {
      final other = await receiver(circle: otherIdentity, itsTag: tag);
      await expectLater(
        askWhoTelling(client, other, tag: tag),
        throwsA(isA<HandshakeException>()),
      );
      final plain = await plainServer((request) => request.response.close());
      await expectLater(
        askWhoTelling(client, plain, tag: tag),
        throwsA(isA<HandshakeException>()),
      );
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final nobody = Uri.parse('https://127.0.0.1:${socket.port}');
      await socket.close();
      expect(await askWhoTelling(client, nobody, tag: tag), isNull);
      // A device of the circle is found as by askWho.
      final mine = await receiver();
      expect((await askWhoTelling(client, mine, tag: tag))!.peer.id, macId);
    });

    test('nothing listens there', () async {
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final base = Uri.parse('https://127.0.0.1:${socket.port}');
      await socket.close();
      expect(await askWho(client, base, tag: tag), isNull);
    });

    test('a device with an older version knows no such question', () async {
      final base = await server((request) {
        request.response
          ..statusCode = 404
          ..write('not found');
        request.response.close();
      });
      expect(await askWho(client, base, tag: tag), isNull);
    });

    test('what is asked is "who", and no token goes along', () async {
      String? path;
      String? authorization;
      final base = await server((request) {
        path = '${request.method} ${request.uri.path}';
        authorization = request.headers.value(HttpHeaders.authorizationHeader);
        request.response.close();
      });
      await askWho(client, base, tag: tag);
      expect(path, 'GET /who');
      expect(authorization, isNull);
    });

    test('an answer that is not a device\'s', () async {
      for (final json in [
        'hello',
        ['a'],
        {'v': '2', 'circle': tag},
        {'who': 'me', 'v': '2', 'circle': tag},
        {
          'who': {'id': macId},
          'v': '2',
          'circle': tag,
        },
        {
          'v': '2',
          'who': {'id': macId, 'name': 'MacBook Pro'},
        },
        {
          'who': {'id': macId, 'name': 'MacBook Pro'},
          'circle': 7,
        },
        // Not an id a device gives itself.
        {
          'who': {'id': 'mac1', 'name': 'MacBook Pro'},
          'v': '2',
          'circle': tag,
        },
      ]) {
        expect(
          await askWho(client, await saying(json), tag: tag),
          isNull,
          reason: '$json',
        );
      }
    });

    test('something that is not JSON', () async {
      final base = await server((request) {
        request.response.write('<html>a printer</html>');
        request.response.close();
      });
      expect(await askWho(client, base, tag: tag), isNull);
    });

    test(
      'an answer far longer than a device\'s is not read to its end',
      () async {
        final base = await server((request) {
          request.response.write(
            jsonEncode({
              'who': {'id': macId, 'name': 'MacBook Pro'},
              'v': '2',
              'circle': tag,
              'more': 'x' * 100000,
            }),
          );
          request.response.close();
        });
        expect(await askWho(client, base, tag: tag), isNull);
      },
    );

    test('something that sends the asker elsewhere is not followed', () async {
      final device = await receiver();
      final base = await server((request) {
        request.response
          ..statusCode = 302
          ..headers.set(HttpHeaders.locationHeader, '$device/who');
        request.response.close();
      });
      expect(await askWho(client, base, tag: tag), isNull);
    });

    test('something that takes the question and never answers', () async {
      final base = await server((_) {});
      final watch = Stopwatch()..start();
      expect(
        await askWho(
          client,
          base,
          tag: tag,
          timeout: const Duration(milliseconds: 150),
        ),
        isNull,
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    });

    group('a stranger that finishes TLS and then keeps the asker waiting '
        'leaves no connection open once the asking is given up', () {
      /// Takes every connection, finishes its TLS in the circle's
      /// certificate [late] after, and reads what comes; with [head], it
      /// answers that and nothing more. [ended] counts the connections that
      /// the asker has closed.
      Future<({Uri base, int Function() taken, int Function() ended})>
      stranger({String? head, Duration late = Duration.zero}) async {
        final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final held = <SecureSocket>[];
        final ended = <SecureSocket>{};
        server.listen((plain) async {
          await Future<void>.delayed(late);
          final SecureSocket socket;
          try {
            socket = await SecureSocket.secureServer(
              plain,
              testIdentity.serverContext(),
            );
          } on Object {
            return;
          }
          held.add(socket);
          socket.listen(
            (_) {
              if (head != null) socket.write(head);
            },
            onError: (Object _) => ended.add(socket),
            onDone: () => ended.add(socket),
          );
        });
        addTearDown(() async {
          for (final socket in held) {
            socket.destroy();
          }
          await server.close();
        });
        return (
          base: Uri.parse('https://127.0.0.1:${server.port}'),
          taken: () => held.length,
          ended: () => ended.length,
        );
      }

      const giveUp = Duration(milliseconds: 300);
      for (final (what, head) in [
        ('never answers', null),
        (
          'answers that it will say more, and never does',
          'HTTP/1.1 200 OK\r\ncontent-type: application/json\r\n'
              'content-length: 100\r\n\r\n{',
        ),
      ]) {
        test('who is there: it $what', () async {
          final it = await stranger(head: head);
          expect(
            await askWho(client, it.base, tag: tag, timeout: giveUp),
            isNull,
          );
          expect(it.taken(), 1);
          await eventually(() => it.ended() == 1);
        });

        test('is a device adding: it $what', () async {
          final any = anyCertificateClient();
          addTearDown(() => any.close(force: true));
          final it = await stranger(head: head);
          expect(await askJoining(any, it.base, timeout: giveUp), isNull);
          expect(it.taken(), 1);
          await eventually(() => it.ended() == 1);
        });
      }

      test('who is there: its TLS is finished only after the asking was '
          'given up', () async {
        final it = await stranger(late: giveUp * 2);
        expect(
          await askWho(client, it.base, tag: tag, timeout: giveUp),
          isNull,
        );
        await eventually(() => it.taken() == 1);
        await eventually(() => it.ended() == 1);
      });
    });
  });

  group('DirectSearch', () {
    Uri at(String address) => Uri.parse('https://$address:8765');

    /// A search over [addresses] in which [answers] says who is where.
    DirectSearch search({
      List<String> addresses = const ['192.168.1.1', '192.168.1.2'],
      Map<String, FoundDevice> answers = const {},
      List<Uri>? asked,
      Duration takes = Duration.zero,
      int atOnce = 64,
      Duration rest = const Duration(seconds: 30),
      Duration sendAfter = Duration.zero,
      DateTime Function() now = DateTime.now,
      String Function()? tagNow,
      void Function(int running)? onRunning,
    }) {
      var running = 0;
      return DirectSearch(
        tag: tagNow ?? () => tag,
        identity: () => testIdentity,
        where: () async => [for (final a in addresses) ip(a)],
        ask: (client, base, {required tag}) async {
          asked?.add(base);
          onRunning?.call(++running);
          try {
            if (takes > Duration.zero) await Future<void>.delayed(takes);
            return answers[base.host];
          } finally {
            running--;
          }
        },
        port: 8765,
        atOnce: atOnce,
        rest: rest,
        sendAfter: sendAfter,
        now: now,
      );
    }

    final mac = device(macId, 'MacBook Pro', at('192.168.1.2'));
    final phone = device(phoneId, 'Pixel 8', at('192.168.1.7'));

    test('asks every address at the port, and brings up the devices that '
        'answer', () async {
      final asked = <Uri>[];
      final found = await search(
        addresses: ['192.168.1.1', '192.168.1.2', '192.168.1.7'],
        answers: {'192.168.1.2': mac, '192.168.1.7': phone},
        asked: asked,
      ).all().toList();
      expect(found, [mac, phone]);
      expect(asked, [at('192.168.1.1'), at('192.168.1.2'), at('192.168.1.7')]);
    });

    test('asks with the tag of the moment', () async {
      var now = 'a1b2c3d4e5f60718';
      final tags = <String>[];
      final direct = DirectSearch(
        tag: () => now,
        identity: () => testIdentity,
        where: () async => [ip('192.168.1.1')],
        ask: (client, base, {required tag}) async {
          tags.add(tag);
          return null;
        },
      );
      await direct.all().toList();
      now = 'ffffffffffffffff';
      await direct.all().toList();
      expect(tags, ['a1b2c3d4e5f60718', 'ffffffffffffffff']);
    });

    test('without a key nothing is asked and the search ends', () async {
      final asked = <Uri>[];
      final direct = DirectSearch(
        tag: () => null,
        identity: () => null,
        where: () async => [ip('192.168.1.1')],
        ask: (client, base, {required tag}) async {
          asked.add(base);
          return mac;
        },
      );
      expect(await direct.all().toList(), isEmpty);
      expect(await direct.forSend().toList(), isEmpty);
      expect(asked, isEmpty);
    });

    test('keeps one checked client for one identity, and a new one, with '
        'the old closed, when the identity is another', () async {
      var circle = testIdentity;
      final clients = <HttpClient>[];
      final direct = DirectSearch(
        tag: () => tag,
        identity: () => circle,
        where: () async => [ip('192.168.1.1')],
        ask: (client, base, {required tag}) async {
          clients.add(client);
          return null;
        },
      );
      await direct.all().toList();
      await direct.all().toList();
      expect(clients[1], same(clients[0]));
      circle = otherIdentity;
      await direct.all().toList();
      expect(clients[2], isNot(same(clients[0])));
      expect(
        () => clients[0].getUrl(Uri.parse('https://127.0.0.1:1/who')),
        throwsA(isA<StateError>()),
        reason: 'the old client is closed',
      );
    });

    test('one checked question, as the check of an announced device asks '
        'it, goes through another client than the asking of hundreds of '
        'addresses, which gives each little time to take the connection; it '
        'is kept for the circle of the moment, and a new one comes once the '
        'key has changed', () async {
      var circle = testIdentity;
      final clients = <HttpClient>[];
      final direct = DirectSearch(
        tag: () => tag,
        identity: () => circle,
        where: () async => [ip('192.168.1.2')],
        ask: (client, base, {required tag}) async {
          clients.add(client);
          return base == mac.address ? mac : null;
        },
        port: 8765,
      );
      expect(await direct.all().toList(), [mac]);
      expect(await direct.askChecked(mac.address, tag: tag), same(mac));
      expect(await direct.askChecked(mac.address, tag: tag), same(mac));
      expect(clients[1], isNot(same(clients[0])));
      expect(clients[2], same(clients[1]));
      circle = otherIdentity;
      expect(await direct.askChecked(mac.address, tag: tag), same(mac));
      expect(clients[3], isNot(same(clients[1])));
      expect(
        () => clients[1].getUrl(Uri.parse('https://127.0.0.1:1/who')),
        throwsA(isA<StateError>()),
        reason: 'the old client is closed',
      );
    });

    test('a stranger that answers with this circle\'s tag, in another '
        'circle\'s certificate, is not found', () async {
      // The tag is public (it is announced, and /who answers anyone): only
      // the certificate keeps this stranger out.
      final stranger = await Receiver.start(
        security: otherIdentity.serverContext(),
        folder: () => Directory.systemTemp,
        token: () => 't0k',
        me: () => const Peer(id: macId, name: 'MacBook Pro'),
        tag: () => tag,
        decide: (_) => true,
        port: 0,
        address: InternetAddress.loopbackIPv4,
        log: (_) {},
      );
      addTearDown(stranger.close);
      final direct = DirectSearch(
        tag: () => tag,
        identity: () => testIdentity,
        where: () async => [InternetAddress.loopbackIPv4],
        port: stranger.port,
        sendAfter: Duration.zero,
      );
      expect(await direct.all().toList(), isEmpty);
      expect(await direct.forSend().toList(), isEmpty);
    });

    test('joining() asks every address with a client that takes any '
        'certificate, and finds who is adding', () async {
      final adding = await Receiver.start(
        security: otherIdentity.serverContext(),
        folder: () => Directory.systemTemp,
        token: () => 't0k',
        me: () => const Peer(id: macId, name: 'MacBook Pro'),
        tag: () => 'ffffffffffffffff',
        joining: () => true,
        decide: (_) => true,
        port: 0,
        address: InternetAddress.loopbackIPv4,
        log: (_) {},
      );
      addTearDown(adding.close);
      final direct = DirectSearch(
        tag: () => null,
        identity: () => testIdentity,
        where: () async => [InternetAddress.loopbackIPv4],
        port: adding.port,
      );
      final found = await direct.joining().toList();
      expect(found.single.peer, const Peer(id: macId, name: 'MacBook Pro'));
      expect(found.single.address.scheme, 'https');
    });

    test('never asks more addresses at the same time than it may: a device '
        'has only so many connections to give', () async {
      var most = 0;
      final asked = <Uri>[];
      await search(
        addresses: [for (var i = 1; i <= 30; i++) '192.168.1.$i'],
        asked: asked,
        takes: const Duration(milliseconds: 5),
        atOnce: 5,
        onRunning: (running) => most = running > most ? running : most,
      ).all().toList();
      expect(asked, hasLength(30));
      expect(most, 5);
    });

    test('a listener that leaves ends the asking', () async {
      final asked = <Uri>[];
      final found = await search(
        addresses: [for (var i = 1; i <= 30; i++) '192.168.1.$i'],
        answers: {'192.168.1.2': mac},
        asked: asked,
        takes: const Duration(milliseconds: 5),
        atOnce: 3,
      ).all().first;
      expect(found, mac);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(asked.length, lessThan(10));
    });

    test(
      'an address that cannot be asked is one that does not answer',
      () async {
        final direct = DirectSearch(
          tag: () => tag,
          identity: () => testIdentity,
          where: () async => [ip('192.168.1.1'), ip('192.168.1.2')],
          ask: (client, base, {required tag}) async {
            if (base.host == '192.168.1.1') throw const SocketException('no');
            return mac;
          },
        );
        expect(await direct.all().toList(), [mac]);
      },
    );

    test(
      'when the device cannot tell its own addresses, nothing is found',
      () async {
        final direct = DirectSearch(
          tag: () => tag,
          identity: () => testIdentity,
          where: () async => throw const SocketException('no'),
          ask: (client, base, {required tag}) async => mac,
        );
        expect(await direct.all().toList(), isEmpty);
      },
    );

    test(
      'with no home network, nothing is asked and the search ends',
      () async {
        final asked = <Uri>[];
        expect(
          await search(addresses: [], asked: asked).all().toList(),
          isEmpty,
        );
        expect(asked, isEmpty);
      },
    );

    group('for a send', () {
      test('asks only after a moment: a device that its announcement '
          'brings up at once costs no asking', () async {
        final asked = <Uri>[];
        final listening = search(
          asked: asked,
          sendAfter: const Duration(milliseconds: 60),
        ).forSend().listen((_) {});
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await listening.cancel();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(asked, isEmpty);
      });

      test('asks once the moment is over', () async {
        final found = await search(
          answers: {'192.168.1.2': mac},
          sendAfter: const Duration(milliseconds: 20),
        ).forSend().toList();
        expect(found, [mac]);
      });

      test('does not ask again while the last asking is recent: a send '
          'that waits tries every few seconds', () async {
        var time = DateTime(2026, 12, 7, 12);
        final asked = <Uri>[];
        final direct = search(
          addresses: ['192.168.1.2'],
          answers: {'192.168.1.2': mac},
          asked: asked,
          rest: const Duration(seconds: 30),
          now: () => time,
        );
        expect(await direct.forSend().toList(), [mac]);
        time = time.add(const Duration(seconds: 29));
        expect(await direct.forSend().toList(), isEmpty);
        expect(asked, hasLength(1));
        time = time.add(const Duration(seconds: 1));
        expect(await direct.forSend().toList(), [mac]);
        expect(asked, hasLength(2));
      });

      test('a send that left before the asking began has not used up the '
          'next one\'s turn', () async {
        final time = DateTime(2026, 12, 7, 12);
        final asked = <Uri>[];
        final direct = search(
          asked: asked,
          sendAfter: const Duration(milliseconds: 40),
          now: () => time,
        );
        final listening = direct.forSend().listen((_) {});
        await listening.cancel();
        await direct.forSend().toList();
        expect(asked, isNotEmpty);
      });
    });

    group('for the list', () {
      test('always asks, however recent the last asking: the user is '
          'looking', () async {
        final time = DateTime(2026, 12, 7, 12);
        final asked = <Uri>[];
        final direct = search(
          addresses: ['192.168.1.2'],
          asked: asked,
          now: () => time,
        );
        await direct.forSend().toList();
        await direct.all().toList();
        await direct.all().toList();
        expect(asked, hasLength(3));
      });

      test('and a send right after it does not ask again', () async {
        final time = DateTime(2026, 12, 7, 12);
        final asked = <Uri>[];
        final direct = search(
          addresses: ['192.168.1.2'],
          asked: asked,
          now: () => time,
        );
        await direct.all().toList();
        await direct.forSend().toList();
        expect(asked, hasLength(1));
      });
    });

    test('for real: a receiver is found by asking where it listens', () async {
      final tmp = Directory.systemTemp.createTempSync('direct_search_real');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final receiver = await Receiver.start(
        security: testIdentity.serverContext(),
        folder: () => Directory('${tmp.path}/in'),
        token: () => 't0k',
        me: () => const Peer(id: macId, name: 'MacBook Pro'),
        tag: () => tag,
        decide: (_) => true,
        port: 0,
        address: InternetAddress.loopbackIPv4,
        log: (_) {},
      );
      addTearDown(receiver.close);
      final found = await DirectSearch(
        tag: () => tag,
        identity: () => testIdentity,
        where: () async => [InternetAddress.loopbackIPv4],
        port: receiver.port,
      ).all().toList();
      expect(found, hasLength(1));
      expect(found.single.peer, const Peer(id: macId, name: 'MacBook Pro'));
      expect(
        found.single.address,
        Uri.parse('https://127.0.0.1:${receiver.port}'),
      );
    });

    test(
      'for real: an address where nobody takes the connection costs half a '
      'second, not the whole time of a question',
      () async {
        final watch = Stopwatch()..start();
        final found = await DirectSearch(
          tag: () => tag,
          identity: () => testIdentity,
          where: () async => [ip('127.0.0.2')],
        ).all().toList();
        expect(found, isEmpty);
        expect(watch.elapsedMilliseconds, inInclusiveRange(450, 1500));
      },
      // Nobody has that address on a Mac: what is sent there gets no answer,
      // and does not leave the computer.
      skip: Platform.isMacOS ? false : 'answered on other systems',
    );

    test('for real: a device that takes the connection at once and is slow '
        'to answer is found too', () async {
      final receiver = await Receiver.start(
        security: testIdentity.serverContext(),
        folder: () => Directory.systemTemp,
        token: () => 't0k',
        me: () => const Peer(id: macId, name: 'MacBook Pro'),
        tag: () => tag,
        decide: (_) => true,
        port: 0,
        address: InternetAddress.loopbackIPv4,
        log: (_) {},
      );
      addTearDown(receiver.close);
      final slow = await slowDoor(
        receiver.port,
        const Duration(milliseconds: 900),
      );
      addTearDown(slow.close);
      final found = await DirectSearch(
        tag: () => tag,
        identity: () => testIdentity,
        where: () async => [InternetAddress.loopbackIPv4],
        port: slow.port,
      ).all().toList();
      expect(found.single.peer, const Peer(id: macId, name: 'MacBook Pro'));
    });

    group('Search: announced and asked as the app uses them', () {
      /// A direct search in which [answers] says who answers at which
      /// address, to its own asking and to the check of an announced device
      /// alike. It asks the addresses in [answers], or those in [where].
      DirectSearch asking(
        Map<String, FoundDevice> answers, {
        List<String>? where,
      }) => DirectSearch(
        tag: () => tag,
        identity: () => testIdentity,
        where: () async => [for (final a in where ?? answers.keys) ip(a)],
        ask: (client, base, {required tag}) async => answers[base.host],
        sendAfter: Duration.zero,
      );

      group('one quick question to one device (isThere)', () {
        Search searching(
          Future<FoundDevice?> Function(Uri base) answer, {
          String? Function()? tagNow,
        }) => Search(
          tag: tagNow ?? () => tag,
          oldTag: () => null,
          identity: () => testIdentity,
          announced: ({required tag, oldTag}) => const Stream.empty(),
          direct: DirectSearch(
            tag: tagNow ?? () => tag,
            identity: () => testIdentity,
            where: () async => const [],
            ask: (client, base, {required tag}) => answer(base),
          ),
        );

        test('the device answers as itself: it is handed back as it '
            'answered, and only its address was asked', () async {
          final asked = <Uri>[];
          final search = searching((base) async {
            asked.add(base);
            return mac;
          });
          expect(await search.isThere(macId, mac.address), same(mac));
          expect(asked, [mac.address]);
        });

        test('nothing answers there: null', () async {
          final search = searching((base) async => null);
          expect(await search.isThere(macId, mac.address), isNull);
        });

        test('another device answers there: null', () async {
          final search = searching((base) async => phone);
          expect(await search.isThere(macId, mac.address), isNull);
        });

        test('something that is no device of the circle answers there: '
            'null', () async {
          final search = searching(
            (base) async => throw const HandshakeException('not ours'),
          );
          expect(await search.isThere(macId, mac.address), isNull);
        });

        test('without a key nothing is asked', () async {
          var asked = 0;
          final search = searching((base) async {
            asked++;
            return mac;
          }, tagNow: () => null);
          expect(await search.isThere(macId, mac.address), isNull);
          expect(asked, 0);
        });
      });

      test(
        'the list holds what is announced and what answers when asked',
        () async {
          final tags = <String>[];
          final search = Search(
            tag: () => tag,
            oldTag: () => null,
            identity: () => testIdentity,
            announced: ({required tag, oldTag}) {
              tags.add(tag);
              return Stream.fromIterable([phone]);
            },
            // The phone answers where it announces itself, which the
            // direct search does not ask.
            direct: asking(
              {'192.168.1.2': mac, '192.168.1.7': phone},
              where: ['192.168.1.2'],
            ),
          );
          final found = await collect(
            search.all(),
            self: 'me',
            timeout: const Duration(milliseconds: 200),
          );
          expect(found.map((d) => d.peer.name), ['MacBook Pro', 'Pixel 8']);
          expect(tags, [tag]);
        },
      );

      test(
        'a send finds a device that only its announcement brings up',
        () async {
          final search = Search(
            tag: () => tag,
            oldTag: () => null,
            identity: () => testIdentity,
            announced: ({required tag, oldTag}) => Stream.fromIterable([phone]),
            direct: asking({'192.168.1.7': phone}, where: []),
          );
          expect(await search.find(phoneId), phone.address);
        },
      );

      test('a send finds a device that only answers when asked', () async {
        final search = Search(
          tag: () => tag,
          oldTag: () => null,
          identity: () => testIdentity,
          announced: ({required tag, oldTag}) => const Stream.empty(),
          direct: asking({'192.168.1.2': mac}),
        );
        expect(await search.find(macId), mac.address);
      });

      test('the old code\'s tag goes to the announced search, and an '
          'outdated device is listed but never found for a send', () async {
        final old = FoundDevice(
          peer: const Peer(id: phoneId, name: 'Pixel 8'),
          address: at('192.168.1.7'),
          outdated: true,
        );
        String? asked;
        final search = Search(
          tag: () => tag,
          oldTag: () => 'cccccccccccccccc',
          identity: () => testIdentity,
          announced: ({required tag, oldTag}) {
            asked = oldTag;
            return Stream.fromIterable([old]);
          },
          direct: asking({}),
          findFor: const Duration(milliseconds: 100),
        );
        final listed = await collect(
          search.all(),
          self: 'me',
          timeout: const Duration(milliseconds: 200),
        );
        expect(listed.single.outdated, isTrue);
        expect(asked, 'cccccccccccccccc');
        expect(await search.find(phoneId), isNull);
      });

      test('without a key the list ends at once and a send finds '
          'nothing', () async {
        var announcing = false;
        final search = Search(
          tag: () => null,
          oldTag: () => 'cccccccccccccccc',
          identity: () => null,
          announced: ({required tag, oldTag}) {
            announcing = true;
            return Stream.fromIterable([phone]);
          },
          direct: asking({'192.168.1.2': mac}),
        );
        expect(await search.all().toList(), isEmpty);
        expect(await search.find(macId), isNull);
        expect(announcing, isFalse);
      });

      test('joining() brings up what announces Add another device and what '
          'answers that it is open', () async {
        final search = Search(
          tag: () => null,
          oldTag: () => null,
          identity: () => null,
          announcedJoining: () => Stream.fromIterable([phone]),
          direct: DirectSearch(
            tag: () => null,
            identity: () => null,
            where: () async => [ip('192.168.1.2')],
            askJoin: (client, base) async => mac,
          ),
        );
        final found = await collect(
          search.joining(),
          self: 'me',
          timeout: const Duration(milliseconds: 200),
        );
        expect(found.map((d) => d.peer.name), ['MacBook Pro', 'Pixel 8']);
      });

      test(
        'a send for a device that neither brings up finds nothing',
        () async {
          final search = Search(
            tag: () => tag,
            oldTag: () => null,
            identity: () => testIdentity,
            announced: ({required tag, oldTag}) => Stream.fromIterable([phone]),
            direct: asking({'192.168.1.2': mac}),
            findFor: const Duration(milliseconds: 100),
          );
          expect(await search.find('0000000000000000'), isNull);
        },
      );
    });

    group('Search: an announced device is listed only once it has proved '
        'that it holds the circle\'s key', () {
      // The tag is public: anyone on the Wi-Fi hears it and can announce it,
      // with any name and any id. So an announced device is asked who it is
      // at the address it announces, through the client that checks the
      // certificate, as the direct search asks, and is passed on only when
      // a device of the circle answers there with the same id.
      const ipadId = '1122334455667788';

      /// A search in which [announcing] gives what is announced, the direct
      /// search asks the addresses [where] gives (none, unless told), and
      /// [answer] says who answers at an address: to the direct search and
      /// to the check of an announced device alike. Each question goes into
      /// [asked], with the client that asked it. The user has [saved] the
      /// devices with those ids.
      Search searchOf(
        Stream<FoundDevice> Function() announcing, {
        required Future<FoundDevice?> Function(Uri base) answer,
        List<String> Function()? where,
        List<(HttpClient, Uri)>? asked,
        CircleIdentity Function()? circle,
        Set<String> saved = const {},
      }) {
        final identity = circle ?? () => testIdentity;
        return Search(
          tag: () => tag,
          oldTag: () => 'cccccccccccccccc',
          identity: identity,
          saved: () => saved,
          announced: ({required tag, oldTag}) => announcing(),
          direct: DirectSearch(
            tag: () => tag,
            identity: identity,
            where: () async => [for (final a in where?.call() ?? []) ip(a)],
            ask: (client, base, {required tag}) {
              asked?.add((client, base));
              return answer(base);
            },
            sendAfter: Duration.zero,
          ),
          findFor: const Duration(milliseconds: 300),
        );
      }

      /// A search in which only [announcing] is announced and nothing
      /// answers around, with the real question and the real check of the
      /// certificate. Each question goes into [asked].
      Search announcedOnly(FoundDevice announcing, List<Uri> asked) => Search(
        tag: () => tag,
        oldTag: () => null,
        identity: () => testIdentity,
        announced: ({required tag, oldTag}) =>
            Stream.fromIterable([announcing]),
        direct: DirectSearch(
          tag: () => tag,
          identity: () => testIdentity,
          where: () async => [],
          ask: (client, base, {required tag}) {
            asked.add(base);
            return askWho(client, base, tag: tag);
          },
        ),
      );

      /// A receiver on this computer that says it is [who], of the circle
      /// that `tag` names, and shows the certificate of [security].
      Future<Uri> listening(SecurityContext security, Peer who) async {
        final receiver = await Receiver.start(
          security: security,
          folder: () => Directory.systemTemp,
          token: () => 't0k',
          me: () => who,
          tag: () => tag,
          decide: (_) => true,
          port: 0,
          address: InternetAddress.loopbackIPv4,
          log: (_) {},
        );
        addTearDown(receiver.close);
        return Uri.parse('https://127.0.0.1:${receiver.port}');
      }

      test('one that announces itself and is slow to answer is listed '
          'all the same: it is one question to a device that says it is '
          'there, not one of hundreds', () async {
        final there = await listening(
          testIdentity.serverContext(),
          const Peer(id: macId, name: 'MacBook Pro'),
        );
        final slow = await slowDoor(
          there.port,
          const Duration(milliseconds: 900),
        );
        addTearDown(slow.close);
        final asked = <Uri>[];
        final address = Uri.parse('https://127.0.0.1:${slow.port}');
        final search = announcedOnly(
          device(macId, 'MacBook Pro', address),
          asked,
        );
        final found = await search.all().toList();
        expect(found.single.address, address);
        expect(asked, [address]);
      });

      test('with a log, a search writes down how many it heard each way '
          'and how each check of an announced device went; what it lists '
          'is the same', () async {
        final log = EventLog();
        final proved = at('192.168.1.2');
        final silent = at('192.168.1.3');
        final search = Search(
          tag: () => tag,
          oldTag: () => null,
          identity: () => testIdentity,
          events: log,
          announced: ({required tag, oldTag}) => Stream.fromIterable([
            device(macId, 'MacBook Pro', proved),
            device(ipadId, 'iPad', silent),
          ]),
          direct: DirectSearch(
            tag: () => tag,
            identity: () => testIdentity,
            where: () async => [ip('192.168.1.2')],
            ask: (client, base, {required tag}) async {
              if (base.host == '192.168.1.3') {
                throw const HandshakeException('not this circle');
              }
              return device(macId, 'MacBook Pro', base);
            },
            sendAfter: Duration.zero,
          ),
        );
        final found = await search.all().toList();
        expect({for (final d in found) d.peer.id}, {macId});
        final lines = [for (final e in log.recent) e.text];
        expect(
          lines,
          contains(
            'Check of $ipadId at 192.168.1.3: certificate refused or '
            'no TLS',
          ),
        );
        expect(lines.last, 'Search heard: 2 announced, 1 answered directly');
      });

      test('a stranger that announces this circle\'s tag, with the id and '
          'the name of one of the user\'s devices, is not listed: it is '
          'asked, and its certificate does not hold the key', () async {
        // It shows the circle's own certificate as well: anyone can have
        // that one, since every device of the circle shows it.
        final there = await listening(
          strangerContext(testIdentity),
          const Peer(id: macId, name: 'MacBook Pro'),
        );
        final asked = <Uri>[];
        final search = announcedOnly(
          device(macId, 'MacBook Pro', there),
          asked,
        );
        expect(await search.all().toList(), isEmpty);
        expect(asked, [there]);
      });

      test('a device of the user\'s that announces itself is listed, with '
          'its name and its id, once it has answered at its address', () async {
        final there = await listening(
          testIdentity.serverContext(),
          const Peer(id: phoneId, name: 'Pixel 8'),
        );
        final asked = <Uri>[];
        final search = announcedOnly(device(phoneId, 'Pixel 8', there), asked);
        final listed = await search.all().toList();
        expect(
          [for (final d in listed) (d.peer.id, d.peer.name, d.address)],
          [(phoneId, 'Pixel 8', there)],
        );
        expect(asked, [there]);
      });

      test('a device announced at two addresses, the first of which fails '
          'its check, is listed at the second', () async {
        final first = at('192.168.1.7');
        final second = at('192.168.1.8');
        final search = searchOf(
          () => Stream.fromIterable([
            device(phoneId, 'Pixel 8', first),
            device(phoneId, 'Pixel 8', second),
          ]),
          // A stranger is at the first: its certificate is refused, and the
          // question brings nothing.
          answer: (base) async =>
              base == second ? device(phoneId, 'Pixel 8', second) : null,
        );
        final listed = await search.all().toList();
        expect([for (final d in listed) d.address], [second]);
      });

      test('a send skips the candidates that fail their check, and goes to '
          'the address where the device proves itself', () async {
        final silent = at('192.168.1.7');
        final someoneElse = at('192.168.1.2');
        final itself = at('192.168.1.8');
        final search = searchOf(
          () => Stream.fromIterable([
            device(phoneId, 'Pixel 8', silent),
            device(phoneId, 'Pixel 8', someoneElse),
            device(phoneId, 'Pixel 8', itself),
          ]),
          answer: (base) async => {
            // A device of the circle answers there, but not this one.
            someoneElse: mac,
            itself: device(phoneId, 'Pixel 8', itself),
          }[base],
        );
        expect(await search.find(phoneId), itself);
      });

      test(
        'a check that never answers keeps only its own device out: the '
        'others are listed as soon as their own checks have answered',
        () async {
          final ipad = device(ipadId, 'iPad', at('192.168.1.9'));
          final search = searchOf(
            () => Stream.fromIterable([mac, phone, ipad]),
            answer: (base) async {
              if (base == mac.address) return Completer<FoundDevice?>().future;
              await Future<void>.delayed(const Duration(milliseconds: 20));
              return base == phone.address ? phone : ipad;
            },
          );
          final listed = await search
              .all()
              .take(2)
              .toList()
              .timeout(const Duration(seconds: 1));
          expect([
            for (final d in listed) d.peer.name,
          ], unorderedEquals(['Pixel 8', 'iPad']));
        },
      );

      test('a device that has proved itself is not asked again while the '
          'circle stays, a send included, and is asked again, through the '
          'new circle\'s client, once the key has changed', () async {
        var circle = testIdentity;
        final asked = <(HttpClient, Uri)>[];
        final search = searchOf(
          () => Stream.fromIterable([phone]),
          answer: (base) async => base == phone.address ? phone : null,
          asked: asked,
          circle: () => circle,
        );
        expect(await search.all().toList(), [phone]);
        expect(await search.all().toList(), [phone]);
        expect(await search.find(phoneId), phone.address);
        expect(asked, hasLength(1));

        circle = otherIdentity;
        expect(await search.all().toList(), [phone]);
        expect(
          [for (final (_, base) in asked) base],
          [phone.address, phone.address],
        );
        expect(asked[1].$1, isNot(same(asked[0].$1)));
      });

      test('a device that still has version 1 is listed as outdated without '
          'a question, and is never found for a send', () async {
        final old = FoundDevice(
          peer: const Peer(id: phoneId, name: 'Pixel 8'),
          address: at('192.168.1.7'),
          outdated: true,
        );
        final asked = <(HttpClient, Uri)>[];
        final search = searchOf(
          () => Stream.fromIterable([old]),
          // It has no TLS: no question could reach it.
          answer: (base) async => null,
          asked: asked,
        );
        expect(await search.all().toList(), [old]);
        expect(await search.find(phoneId), isNull);
        expect(asked, isEmpty);
      });

      test('a device that the direct search found is not asked a second '
          'time: neither for what it announces in that search, there or at '
          'another address, nor for its announcement in the next', () async {
        var addresses = ['192.168.1.2'];
        var searches = 0;
        final later = StreamController<FoundDevice>();
        final asked = <(HttpClient, Uri)>[];
        final search = searchOf(
          () => searches++ == 0 ? later.stream : Stream.fromIterable([mac]),
          answer: (base) async => base == mac.address ? mac : null,
          where: () => addresses,
          asked: asked,
        );
        // Announced in the first search once the direct search has found
        // it: where it was found, and at its address on a cable.
        final first = await search.all().map((found) {
          if (!later.isClosed) {
            later
              ..add(mac)
              ..add(device(macId, 'MacBook Pro', at('192.168.1.3')))
              ..close();
          }
          return found;
        }).toList();
        expect(first, [mac]);
        expect(asked, hasLength(1));

        // The next search asks no address around, and the announcement
        // alone brings the device up.
        addresses = [];
        expect(await search.all().toList(), [mac]);
        expect(asked, hasLength(1));
      });

      test('a device announced under a name that is not its own is listed '
          'under the name it gives itself, at the address announced, in '
          'the next search too', () async {
        // Anyone can announce a real device's id at its real address under
        // another name: the device itself then answers the check.
        final search = searchOf(
          () => Stream.fromIterable([
            device(phoneId, "Jordan's MacBook Pro", phone.address),
          ]),
          answer: (base) async => base == phone.address ? phone : null,
        );
        for (var round = 0; round < 2; round++) {
          final listed = await search.all().toList();
          expect(
            [for (final d in listed) (d.peer.id, d.peer.name, d.address)],
            [(phoneId, 'Pixel 8', phone.address)],
            reason: 'search ${round + 1}',
          );
        }
      });

      test('a device listed under the name it gives itself still keeps '
          'folders when its announcement said so', () async {
        final search = searchOf(
          () => Stream.fromIterable([
            FoundDevice(
              peer: const Peer(id: phoneId, name: "Jordan's MacBook Pro"),
              address: phone.address,
              folders: true,
            ),
          ]),
          answer: (base) async => base == phone.address ? phone : null,
        );
        final listed = await search.all().toList();
        expect(listed.single.peer.name, 'Pixel 8');
        expect(listed.single.folders, isTrue);
      });

      test('and still can check when its announcement said so', () async {
        final search = searchOf(
          () => Stream.fromIterable([
            FoundDevice(
              peer: const Peer(id: phoneId, name: "Jordan's MacBook Pro"),
              address: phone.address,
              checks: true,
            ),
          ]),
          answer: (base) async => base == phone.address ? phone : null,
        );
        final listed = await search.all().toList();
        expect(listed.single.peer.name, 'Pixel 8');
        expect(listed.single.checks, isTrue);
      });

      test('and the type its announcement said', () async {
        final search = searchOf(
          () => Stream.fromIterable([
            FoundDevice(
              peer: const Peer(id: phoneId, name: "Jordan's MacBook Pro"),
              address: phone.address,
              type: DeviceType.tablet,
            ),
          ]),
          answer: (base) async => base == phone.address ? phone : null,
        );
        final listed = await search.all().toList();
        expect(listed.single.peer.name, 'Pixel 8');
        expect(listed.single.type, DeviceType.tablet);
      });

      test('a device that has proved itself and is then announced under '
          'another name, as after a rename, is asked again: the next list '
          'shows the name it gives itself now, and keeps it', () async {
        var name = 'MacBook Pro';
        final asked = <(HttpClient, Uri)>[];
        final search = searchOf(
          () => Stream.fromIterable([device(macId, name, mac.address)]),
          answer: (base) async =>
              base == mac.address ? device(macId, name, mac.address) : null,
          asked: asked,
        );
        Future<List<String>> names() async => [
          for (final found in await search.all().toList()) found.peer.name,
        ];
        expect(await names(), ['MacBook Pro']);
        expect(asked, hasLength(1));

        // Renamed on the Mac, which announces itself again.
        name = "Jordan's MacBook Pro";
        expect(await names(), ["Jordan's MacBook Pro"]);
        expect(asked, hasLength(2));

        // The new name is kept: the next list asks nothing.
        expect(await names(), ["Jordan's MacBook Pro"]);
        expect(asked, hasLength(2));
      });

      test('a device whose name its announcement had to cut is asked once: '
          'the cut name is its own', () async {
        // 30 characters, the most a name has, of 3 bytes each in UTF-8: the
        // announcement holds 22 of them.
        final full = '漢' * 30;
        final announced = decodeName(encodeName(full))!;
        expect(announced, isNot(full));
        final asked = <(HttpClient, Uri)>[];
        final search = searchOf(
          () => Stream.fromIterable([device(macId, announced, mac.address)]),
          answer: (base) async =>
              base == mac.address ? device(macId, full, mac.address) : null,
          asked: asked,
        );
        for (var round = 0; round < 3; round++) {
          final listed = await search.all().toList();
          expect(
            [for (final d in listed) d.peer.name],
            [full],
            reason: 'search ${round + 1}',
          );
        }
        expect(asked, hasLength(1));
      });

      test('a proved device that does not answer now, announced under '
          'another name by anyone, stays listed under its own name: the '
          'false name is never shown, and the proof stands', () async {
        var answering = true;
        var round = 0;
        final asked = <(HttpClient, Uri)>[];
        final search = searchOf(
          () => switch (round) {
            0 => Stream.fromIterable([mac]),
            1 => Stream.fromIterable([
              device(macId, 'Not a Mac', mac.address),
              mac,
            ]),
            _ => Stream.fromIterable([mac]),
          },
          answer: (base) async => answering && base == mac.address ? mac : null,
          asked: asked,
        );
        Future<Set<String>> names() async => {
          for (final found in await search.all().toList()) found.peer.name,
        };
        expect(await names(), {'MacBook Pro'});
        // Asleep now: its own announcement still stands, and someone else
        // announces its id at its address under another name.
        answering = false;
        round = 1;
        expect(await names(), {'MacBook Pro'});
        expect(asked, hasLength(2));
        // The proof stands: its own announcement alone asks nothing.
        round = 2;
        expect(await names(), {'MacBook Pro'});
        expect(asked, hasLength(2));
      });

      for (final (what, someoneElse)
          in <(String, Future<FoundDevice?> Function())>[
            (
              'what does not hold the circle\'s key',
              () => Future.error(
                const HandshakeException(
                  'The server\'s certificate is refused',
                ),
              ),
            ),
            (
              'a device of the circle with another id',
              () async => device(phoneId, 'Pixel 8', mac.address),
            ),
          ]) {
        test('a proved device announced under another name, where $what '
            'answers now, is no longer listed, and its proof is gone: the '
            'next search asks again', () async {
          var round = 0;
          final asked = <(HttpClient, Uri)>[];
          final search = searchOf(
            () => round == 1
                ? Stream.fromIterable([device(macId, 'Not a Mac', mac.address)])
                : Stream.fromIterable([mac]),
            answer: (base) => base != mac.address
                ? Future.value()
                : round == 0
                ? Future.value(mac)
                : someoneElse(),
            asked: asked,
          );
          Future<List<String>> names() async => [
            for (final found in await search.all().toList()) found.peer.name,
          ];
          expect(await names(), ['MacBook Pro']);
          round = 1;
          expect(await names(), isEmpty);
          round = 2;
          expect(await names(), isEmpty);
          expect(asked, hasLength(3));
        });
      }

      test('an announced device at whose address a device of the circle '
          'answers with another id is not listed', () async {
        final search = searchOf(
          () => Stream.fromIterable([device(phoneId, 'Pixel 8', mac.address)]),
          // The Mac is there now: it answers who it is.
          answer: (base) async => base == mac.address ? mac : null,
        );
        expect(await search.all().toList(), isEmpty);
      });

      test('a device that a send could not reach where it had proved itself '
          'is asked again by the next send: whoever answers there now must '
          'prove itself', () async {
        FoundDevice? there = phone;
        final asked = <(HttpClient, Uri)>[];
        final search = searchOf(
          () => Stream.fromIterable([phone]),
          answer: (base) async => base == phone.address ? there : null,
          asked: asked,
        );
        expect(await search.find(phoneId), phone.address);
        // The phone has moved on, and a stranger has taken its address: the
        // checked client refuses the stranger's certificate, and the send's
        // connection fails there.
        there = null;
        search.unreached(phoneId, phone.address);
        expect(await search.find(phoneId), isNull);
        expect(asked, hasLength(2));
      });

      group('at most 16 checks at a time, in all searches together', () {
        // A stranger can announce hundreds of devices with the circle's tag,
        // at addresses that take the connection and then keep TLS waiting.
        // Each check holds a connection until its time limit, and a program
        // may hold only so many.
        final strangers = [
          for (var i = 0; i < 200; i++)
            device(
              (i + 1).toRadixString(16).padLeft(16, '0'),
              'Stranger',
              Uri.parse('https://10.0.0.${i + 1}:8765'),
            ),
        ];

        test('200 strangers that never answer hold 16 places, and a device '
            'the user has saved takes the first place that frees, before '
            'the strangers announced earlier, and is listed', () async {
          final questions = Questions({phone.address: phone});
          final search = searchOf(
            () => Stream.fromIterable([...strangers, phone]),
            answer: questions.answer,
            saved: {phoneId},
          );
          final listed = <FoundDevice>[];
          final listening = search.all().listen(listed.add);
          addTearDown(listening.cancel);
          await pumpEventQueue();
          expect(questions.asked, hasLength(16));
          expect(questions.underWay, 16);
          expect(listed, isEmpty);
          // A stranger's question ends, as each does at its time limit: its
          // place goes to the saved device, not to the 17th stranger.
          questions.held[strangers.first.address]!.complete(null);
          await pumpEventQueue();
          expect(questions.asked[16], phone.address);
          expect([for (final d in listed) d.peer.name], ['Pixel 8']);
          expect(questions.most, 16);
        });

        test('a send\'s check waits for one of the same places as the '
            'list\'s, and takes the first that frees', () async {
          final questions = Questions({phone.address: phone});
          var searches = 0;
          final search = searchOf(
            () => searches++ == 0
                ? Stream.fromIterable(strangers)
                : Stream.fromIterable([phone]),
            answer: questions.answer,
          );
          final listening = search.all().listen((_) {});
          addTearDown(listening.cancel);
          await pumpEventQueue();
          final found = search.find(phoneId);
          await pumpEventQueue();
          expect(questions.asked, hasLength(16));
          questions.held[strangers.first.address]!.complete(null);
          expect(await found, phone.address);
          expect(questions.asked[16], phone.address);
          expect(questions.most, 16);
        });

        test('the strangers that a list still waited to check when it was '
            'closed are not asked: their places stay free', () async {
          final questions = Questions({});
          final search = searchOf(
            () => Stream.fromIterable(strangers),
            answer: questions.answer,
          );
          final listening = search.all().listen((_) {});
          await pumpEventQueue();
          expect(questions.asked, hasLength(16));
          await listening.cancel();
          for (final held in questions.held.values) {
            held.complete(null);
          }
          await pumpEventQueue();
          expect(questions.asked, hasLength(16));
          expect(questions.underWay, 0);
        });

        test('a device that has proved itself and is announced under another '
            'name is asked again in a place of the 16, as any check', () async {
          final renamed = device(macId, "Jordan's MacBook Pro", mac.address);
          final questions = Questions({mac.address: mac});
          var searches = 0;
          final search = searchOf(
            () => searches++ == 0
                ? Stream.fromIterable([mac])
                : Stream.fromIterable([...strangers, renamed]),
            answer: questions.answer,
            saved: {macId},
          );
          expect(await search.all().toList(), [mac]);
          questions.answers[mac.address] = renamed;
          final listed = <FoundDevice>[];
          final listening = search.all().listen(listed.add);
          addTearDown(listening.cancel);
          await pumpEventQueue();
          expect(questions.asked, hasLength(1 + 16));
          expect(listed, isEmpty);
          questions.held[strangers.first.address]!.complete(null);
          await pumpEventQueue();
          // The first place that frees is the Mac's: its answer comes at
          // once, and the next stranger takes the place after it.
          expect(questions.asked[1 + 16], mac.address);
          expect(
            [for (final d in listed) d.peer.name],
            ["Jordan's MacBook Pro"],
          );
          expect(questions.most, 16);
        });

        test('a list that starts in the turn a place frees, and wants a '
            'device whose check only a closed list was waiting for, has '
            'that device asked and lists it', () async {
          final questions = Questions({phone.address: phone});
          final sixteen = strangers.take(16).toList();
          var searches = 0;
          final search = searchOf(
            () => searches++ == 0
                ? Stream.fromIterable([...sixteen, phone])
                : Stream.fromIterable([phone]),
            answer: questions.answer,
          );
          final closed = search.all().listen((_) {});
          await pumpEventQueue();
          expect(questions.asked, hasLength(16));
          await closed.cancel();
          // A place frees, and in the same turn the new list starts: the
          // phone's check, which only the closed list wanted, is dropped
          // as the place frees.
          questions.held[sixteen.first.address]!.complete(null);
          final listed = <FoundDevice>[];
          final listening = search.all().listen(listed.add);
          addTearDown(listening.cancel);
          await pumpEventQueue();
          expect(questions.asked, contains(phone.address));
          expect([for (final d in listed) d.peer.name], ['Pixel 8']);
          for (final held in questions.held.values) {
            if (!held.isCompleted) held.complete(null);
          }
        });

        test('a device that has proved itself, and a device that still has '
            'version 1, take no place: they are listed while strangers hold '
            'all 16', () async {
          final old = FoundDevice(
            peer: const Peer(id: ipadId, name: 'iPad'),
            address: at('192.168.1.9'),
            outdated: true,
          );
          final questions = Questions({mac.address: mac});
          var searches = 0;
          final search = searchOf(
            () => searches++ == 0
                ? Stream.fromIterable([mac])
                : Stream.fromIterable([...strangers, mac, old]),
            answer: questions.answer,
          );
          expect(await search.all().toList(), [mac]);
          final listed = <FoundDevice>[];
          final listening = search.all().listen(listed.add);
          addTearDown(listening.cancel);
          await pumpEventQueue();
          expect(questions.asked, hasLength(1 + 16));
          expect([
            for (final d in listed) d.peer.name,
          ], unorderedEquals(['MacBook Pro', 'iPad']));
          expect(questions.most, 16);
        });
      });
    });

    test('whereToAsk names only home addresses, and none of this '
        'device\'s own', () async {
      final own = texts(await ownAddresses()).toSet();
      final asked = await whereToAsk();
      for (final address in asked) {
        expect(address.type, InternetAddressType.IPv4);
        expect(own, isNot(contains(address.address)));
        expect(neighbours([address]), isNotEmpty, reason: address.address);
      }
    });
  });
}

/// The search of a Windows computer: see `Search.onSystem`.
void windowsSearchTests() {
  group('The search on Windows', () {
    Search on({required bool windows}) => Search.onSystem(
      windows: windows,
      tag: () => tag,
      oldTag: () => null,
      identity: () => null,
    );

    test('listens to no announcements: it only asks', () async {
      final search = on(windows: true);
      expect(await search.announced(tag: tag).toList(), isEmpty);
      expect(await search.announced(tag: tag, oldTag: 'old').toList(), isEmpty);
      expect(await search.announcedJoining().toList(), isEmpty);
    });

    test('on the other systems it listens, as ever', () {
      final search = on(windows: false);
      expect(search.announced, same(browse));
      expect(search.announcedJoining, same(browseJoining));
    });

    test('a send still finds its device by asking', () async {
      final at = Uri.parse('https://192.168.1.7:8765');
      final search = Search.onSystem(
        windows: true,
        tag: () => tag,
        oldTag: () => null,
        identity: () => null,
        direct: DirectSearch(
          tag: () => tag,
          identity: () => null,
          where: () async => [ip('192.168.1.7')],
          ask: (client, base, {required tag}) async =>
              device(phoneId, 'Pixel 8', at),
          sendAfter: Duration.zero,
        ),
      );
      expect(await search.find(phoneId), at);
    });
  });
}
