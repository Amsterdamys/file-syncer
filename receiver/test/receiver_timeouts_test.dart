import 'dart:async';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  const idle = Duration(milliseconds: 300);
  const poll = Duration(milliseconds: 250);

  late Directory tmp;
  late Directory dest;
  late Receiver receiver;
  late FutureOr<bool> Function(Offer offer) answer;
  late List<ReceiverEvent> events;
  late List<String> logged;
  late Wire wire;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('receiver_timeouts_test');
    dest = Directory('${tmp.path}/phone-screenshots');
    answer = (_) => true;
    events = [];
    logged = [];
    receiver = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: () => dest,
      token: () => 't0k',
      me: () => const Peer(id: 'mac1', name: 'Mac'),
      decide: (o) => answer(o),
      port: 0,
      address: InternetAddress.loopbackIPv4,
      idleTimeout: idle,
      pollTimeout: poll,
      log: logged.add,
    );
    receiver.events.listen(events.add);
    wire = Wire(receiver.port);
  });

  tearDown(() async {
    await receiver.close();
    tmp.deleteSync(recursive: true);
  });

  Future<String> state(String id) async =>
      (await wire.check(id)).$2!['state'] as String;

  test('an asking request nobody checks is withdrawn', () async {
    answer = (_) => Completer<bool>().future;
    final id = (await wire.offer(1, 10)).$2!['id'] as String;
    await eventually(() => events.whereType<OfferWithdrawn>().isNotEmpty);
    expect(events.whereType<OfferWithdrawn>().single.id, id);
    expect(await state(id), 'gone');
  });

  test('checking keeps an asking request alive', () async {
    answer = (_) => Completer<bool>().future;
    final id = (await wire.offer(1, 10)).$2!['id'] as String;
    final until = DateTime.now().add(poll * 3);
    while (DateTime.now().isBefore(until)) {
      expect(await state(id), 'asking');
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(events.whereType<OfferWithdrawn>(), isEmpty);
  });

  test(
    'an answer that comes after the request was withdrawn changes nothing',
    () async {
      final user = Completer<bool>();
      answer = (_) => user.future;
      final id = (await wire.offer(1, 10)).$2!['id'] as String;
      await eventually(() => events.whereType<OfferWithdrawn>().isNotEmpty);
      user.complete(true);
      await pumpEventQueue();
      expect(await state(id), 'gone');
      expect(
        (await wire.send('PUT', '/upload/a.jpg', [1], offerId: id)).$1,
        409,
      );
    },
  );

  test('an accepted request with no traffic is closed', () async {
    final id = (await wire.offer(3, 100)).$2!['id'] as String;
    expect((await wire.send('PUT', '/upload/a.jpg', [1], offerId: id)).$1, 200);
    await eventually(() => events.whereType<BatchFinished>().isNotEmpty);
    expect(events.whereType<BatchFinished>().single.names, ['a.jpg']);
    expect(await state(id), 'gone');
  });

  test('traffic keeps an accepted request open', () async {
    final id = (await wire.offer(20, 100)).$2!['id'] as String;
    final until = DateTime.now().add(idle * 3);
    var n = 0;
    while (DateTime.now().isBefore(until)) {
      expect(
        (await wire.send('PUT', '/upload/${n++}.jpg', [1], offerId: id)).$1,
        200,
      );
      await Future<void>.delayed(const Duration(milliseconds: 80));
    }
    expect(events.whereType<BatchFinished>(), isEmpty);
    expect(await state(id), 'accepted');
  });

  test('a transfer with no bytes for idleTimeout is dropped', () async {
    final id = (await wire.offer(2, 2000)).$2!['id'] as String;
    final socket = await SecureSocket.connect(
      InternetAddress.loopbackIPv4,
      receiver.port,
      onBadCertificate: (_) => true,
    );
    addTearDown(socket.destroy);
    socket.write(
      'PUT /upload/stuck.jpg HTTP/1.1\r\n'
      'Host: 127.0.0.1\r\n'
      'Authorization: Bearer t0k\r\n'
      'x-offer: $id\r\n'
      'Content-Length: 1000\r\n'
      '\r\n',
    );
    socket.add(List.filled(500, 7));
    await socket.flush();
    final part = File('${dest.path}/stuck.jpg.screensync.part');
    await eventually(part.existsSync);
    // ...and then nothing more arrives.
    await eventually(() => !part.existsSync());
    expect(File('${dest.path}/stuck.jpg').existsSync(), isFalse);
    // The receiver is free again: a new request works end to end.
    final next = (await wire.offer(1, 10)).$2!['id'] as String;
    expect(await wire.send('PUT', '/upload/ok.jpg', [1], offerId: next), (
      200,
      'saved',
    ));
  });

  test('after a file that broke off the request stays open longer, and '
      'the same file sent again takes its row and is saved', () async {
    await receiver.close();
    receiver = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: () => dest,
      token: () => 't0k',
      me: () => const Peer(id: 'mac1', name: 'Mac'),
      decide: (o) => answer(o),
      port: 0,
      address: InternetAddress.loopbackIPv4,
      idleTimeout: idle,
      pollTimeout: poll,
      brokenWait: idle * 6,
      log: logged.add,
    );
    receiver.events.listen(events.add);
    wire = Wire(receiver.port);
    final id =
        (await wire.offer(
              1,
              1000,
              files: [
                {'name': 'film.mp4', 'bytes': 1000},
              ],
            )).$2!['id']
            as String;
    final socket = await SecureSocket.connect(
      InternetAddress.loopbackIPv4,
      receiver.port,
      onBadCertificate: (_) => true,
    );
    addTearDown(socket.destroy);
    socket.listen((_) {}, onError: (Object _) {});
    socket.write(
      'PUT /upload/film.mp4 HTTP/1.1\r\n'
      'Host: 127.0.0.1\r\n'
      'Authorization: Bearer t0k\r\n'
      'x-offer: $id\r\n'
      'x-file: 0\r\n'
      'Content-Length: 1000\r\n'
      '\r\n',
    );
    socket.add(List.filled(500, 7));
    await socket.flush();
    await eventually(() => events.whereType<FileDropped>().isNotEmpty);
    expect(events.whereType<FileDropped>().single.row, 0);
    // Longer than an accepted request lives without traffic.
    await Future<void>.delayed(idle * 2);
    expect(await state(id), 'accepted');
    final again = await wire.send(
      'PUT',
      '/upload/film.mp4',
      List.filled(1000, 7),
      offerId: id,
      file: '0',
    );
    expect(again, (200, 'saved'));
    expect(events.whereType<FileArriving>().last.row, 0);
    expect(File('${dest.path}/film.mp4').lengthSync(), 1000);
  });

  test('a transfer that stalled has its connection closed, and it is '
      'written down as stalled, not as an error of the disk', () async {
    final id = (await wire.offer(1, 1000)).$2!['id'] as String;
    final socket = await SecureSocket.connect(
      InternetAddress.loopbackIPv4,
      receiver.port,
      onBadCertificate: (_) => true,
    );
    addTearDown(socket.destroy);
    final closed = Completer<void>();
    socket.listen((_) {}, onError: (Object _) {}, onDone: closed.complete);
    socket.write(
      'PUT /upload/stuck.jpg HTTP/1.1\r\n'
      'Host: 127.0.0.1\r\n'
      'Authorization: Bearer t0k\r\n'
      'x-offer: $id\r\n'
      'Content-Length: 1000\r\n'
      '\r\n',
    );
    socket.add(List.filled(500, 7));
    await socket.flush();
    await closed.future.timeout(const Duration(seconds: 2));
    await eventually(() => logged.any((l) => l.contains('/upload/stuck.jpg')));
    final line = logged.lastWhere((l) => l.contains('/upload/stuck.jpg'));
    expect(line, contains('stalled'));
    expect(line, isNot(contains('File closed')));
  });

  test('a slow but moving transfer is not dropped', () async {
    final id = (await wire.offer(1, 1000)).$2!['id'] as String;
    final socket = await SecureSocket.connect(
      InternetAddress.loopbackIPv4,
      receiver.port,
      onBadCertificate: (_) => true,
    );
    addTearDown(socket.destroy);
    final reply = StringBuffer();
    socket.listen((chunk) => reply.write(String.fromCharCodes(chunk)));
    socket.write(
      'PUT /upload/slow.jpg HTTP/1.1\r\n'
      'Host: 127.0.0.1\r\n'
      'Authorization: Bearer t0k\r\n'
      'x-offer: $id\r\n'
      'Content-Length: 1000\r\n'
      '\r\n',
    );
    // 10 pieces, 100 ms apart: one second in all, over three idle timeouts.
    for (var i = 0; i < 10; i++) {
      socket.add(List.filled(100, i));
      await socket.flush();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await eventually(() => reply.toString().contains('saved'));
    expect(reply.toString(), startsWith('HTTP/1.1 200'));
    expect(File('${dest.path}/slow.jpg').lengthSync(), 1000);
  });

  test('a declined request is forgotten after pollTimeout', () async {
    answer = (_) => false;
    final id = (await wire.offer(1, 10)).$2!['id'] as String;
    expect(await state(id), 'declined');
    await Future<void>.delayed(poll * 2);
    expect(await state(id), 'gone');
    expect(events, isEmpty);
  });
}
