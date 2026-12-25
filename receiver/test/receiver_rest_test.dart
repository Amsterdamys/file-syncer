import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:test/test.dart';

import 'helpers.dart';

/// A device that did not get everything asks the sender for the rest:
/// `"rest": true` in the request to send, `POST /offer/<id>/rest` back.
void main() {
  late Directory tmp;
  late List<Offer> offers;
  late List<(Peer, String)> asked;
  late RestAnswer answer;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('receiver_rest_test');
    offers = [];
    asked = [];
    answer = RestAnswer.accepted;
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<Wire> start({bool knows = true}) async {
    final receiver = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: () => tmp,
      token: () => 't0k',
      me: () => const Peer(id: 'mac1', name: 'Mac'),
      decide: (offer) {
        offers.add(offer);
        return true;
      },
      onRest: knows
          ? (from, request) {
              asked.add((from, request));
              return answer;
            }
          : null,
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: (_) {},
    );
    addTearDown(receiver.close);
    return Wire(receiver.port);
  }

  const from = {'id': 'p1', 'name': 'Phone'};

  test('a request says whether its sender can be asked for the rest; one '
      'from before says nothing, and a text never does', () async {
    final wire = await start();
    await wire.offer(1, 10, more: {'rest': true});
    await wire.offer(1, 10);
    await wire.offer(1, 10, more: {'rest': 'yes'});
    await wire.offer(1, 10, kind: 'text', more: {'rest': true});
    expect([for (final o in offers) o.rest], [true, false, false, false]);
  });

  test('who is asked hears who asks and about which request, and its '
      'answer goes back', () async {
    final wire = await start();
    for (answer in RestAnswer.values) {
      final (status, json) = await wire.post('/offer/r7/rest', {
        'from': from,
        'to': 'mac1',
      });
      expect(status, 200);
      expect(json!['state'], answer.name);
    }
    expect(asked.first, (const Peer(id: 'p1', name: 'Phone'), 'r7'));
    expect(asked, hasLength(RestAnswer.values.length));
  });

  test('meant for another device, malformed, or without the key: the app '
      'is not asked', () async {
    final wire = await start();
    final (_, other) = await wire.post('/offer/r7/rest', {
      'from': from,
      'to': 'mac2',
    });
    expect(other!['state'], 'other');
    expect((await wire.post('/offer/r7/rest', {'to': 'mac1'})).$1, 400);
    expect((await wire.post('/offer/r7/rest', {'from': from})).$1, 400);
    final body = utf8.encode(jsonEncode({'from': from, 'to': 'mac1'}));
    expect(
      (await wire.send('POST', '/offer/r7/rest', body, token: 'no')).$1,
      401,
    );
    expect(asked, isEmpty);
  });

  test('a device that cannot do it knows no such path', () async {
    final wire = await start(knows: false);
    final (status, _) = await wire.post('/offer/r7/rest', {
      'from': from,
      'to': 'mac1',
    });
    expect(status, 404);
  });
}
