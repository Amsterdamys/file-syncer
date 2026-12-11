import 'dart:async';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:test/test.dart';

import 'helpers.dart';

/// A file on its way in: how far it is, and stopping it from this side.
void main() {
  late Directory tmp;
  late Directory dest;
  late Receiver receiver;
  late List<ReceiverEvent> events;
  late List<String> logged;
  late Wire wire;

  Future<Receiver> start({
    Duration progressEvery = Duration.zero,
    Duration pollTimeout = const Duration(seconds: 5),
  }) async {
    final r = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: () => dest,
      token: () => 't0k',
      me: () => const Peer(id: 'mac1', name: 'Mac'),
      decide: (_) => true,
      port: 0,
      address: InternetAddress.loopbackIPv4,
      progressEvery: progressEvery,
      pollTimeout: pollTimeout,
      log: logged.add,
    );
    r.events.listen(events.add);
    return r;
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('receiver_progress_test');
    dest = Directory('${tmp.path}/in');
    events = [];
    logged = [];
    receiver = await start();
    wire = Wire(receiver.port);
  });

  tearDown(() async {
    await receiver.close();
    tmp.deleteSync(recursive: true);
  });

  List<String> inFolder() => dest.existsSync()
      ? (dest.listSync().map((e) => e.uri.pathSegments.last).toList()..sort())
      : [];

  /// Starts an upload of [length] bytes and sends only [first] of them;
  /// the socket stays open for the rest.
  Future<Socket> half(
    String name,
    String id,
    int length,
    List<int> first,
  ) async {
    final socket = await SecureSocket.connect(
      InternetAddress.loopbackIPv4,
      receiver.port,
      onBadCertificate: (_) => true,
    );
    socket.write(
      'PUT /upload/$name HTTP/1.1\r\n'
      'host: 127.0.0.1\r\n'
      'authorization: Bearer t0k\r\n'
      'x-offer: $id\r\n'
      'content-length: $length\r\n\r\n',
    );
    socket.add(first);
    await socket.flush();
    // Whatever the receiver answers is not this test's business.
    socket.listen((_) {}, onError: (Object _) {});
    return socket;
  }

  Iterable<Arriving> arriving() => events.whereType<Arriving>();

  test('while a file arrives the app hears how far the whole request is: '
      'from nothing to all of it', () async {
    final id = (await wire.offer(1, 5000)).$2!['id'] as String;
    final body = List.filled(5000, 7);
    expect(await wire.send('PUT', '/upload/a.bin', body, offerId: id), (
      200,
      'saved',
    ));
    final seen = arriving().toList();
    expect(seen.first.received, 0);
    expect(seen.last.received, 5000);
    for (final e in seen) {
      expect((e.id, e.index, e.count, e.bytes), (id, 1, 1, 5000));
    }
    // It never goes backwards.
    for (var i = 1; i < seen.length; i++) {
      expect(seen[i].received, greaterThanOrEqualTo(seen[i - 1].received));
    }
    // The file is said to be on its way before it is said to be saved.
    expect(
      events.indexOf(seen.first),
      lessThan(events.indexWhere((e) => e is FileSaved)),
    );
  });

  test('the second file goes on where the first ended', () async {
    final id = (await wire.offer(2, 300)).$2!['id'] as String;
    await wire.send('PUT', '/upload/a.bin', List.filled(100, 1), offerId: id);
    events.clear();
    await wire.send('PUT', '/upload/b.bin', List.filled(200, 2), offerId: id);
    final seen = arriving().toList();
    expect((seen.first.index, seen.first.received), (2, 100));
    expect(
      (seen.last.index, seen.last.received, seen.last.bytes),
      (2, 300, 300),
    );
  });

  test('it is not said more often than asked for: with a long pause, once '
      'when a file starts and no more', () async {
    await receiver.close();
    events.clear();
    receiver = await start(progressEvery: const Duration(hours: 1));
    wire = Wire(receiver.port);
    final id = (await wire.offer(1, 5000)).$2!['id'] as String;
    await wire.send('PUT', '/upload/a.bin', List.filled(5000, 7), offerId: id);
    expect(arriving().map((e) => e.received), [0]);
  });

  test('a text is not a file on its way: nothing is said', () async {
    final id = (await wire.offer(1, 5, kind: 'text')).$2!['id'] as String;
    await wire.send('PUT', '/upload/t.txt', 'hello'.codeUnits, offerId: id);
    expect(arriving(), isEmpty);
  });

  group('stopped on this device', () {
    test('the file that is arriving is dropped at once, and what arrived '
        'whole stays and is told', () async {
      final id = (await wire.offer(3, 3000)).$2!['id'] as String;
      await wire.send(
        'PUT',
        '/upload/a.bin',
        List.filled(1000, 1),
        offerId: id,
      );
      final socket = await half('b.bin', id, 1000, List.filled(400, 2));
      addTearDown(socket.destroy);
      await eventually(() => inFolder().contains('b.bin.screensync.part'));

      receiver.cancel();

      await eventually(() => inFolder().length == 1);
      expect(inFolder(), ['a.bin']);
      final finished = events.whereType<BatchFinished>().single;
      expect(finished.id, id);
      expect(finished.names, ['a.bin']);
    });

    test('the connection of the upload that was cut off is closed at '
        'once, so that the sender does not wait, and it is written down as '
        'stopped here, not as an error', () async {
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
        'PUT /upload/a.bin HTTP/1.1\r\n'
        'host: 127.0.0.1\r\n'
        'authorization: Bearer t0k\r\n'
        'x-offer: $id\r\n'
        'content-length: 1000\r\n\r\n',
      );
      socket.add(List.filled(400, 2));
      await socket.flush();
      await eventually(() => inFolder().isNotEmpty);

      receiver.cancel();

      await closed.future.timeout(const Duration(seconds: 2));
      await eventually(() => logged.any((l) => l.contains('/upload/a.bin')));
      final line = logged.lastWhere((l) => l.contains('/upload/a.bin'));
      expect(line, contains('stopped here'));
      expect(line, isNot(contains('File closed')));
    });

    test('a big file that starts after the stop is not read to its end: '
        'its connection is closed, so the sender does not push a film '
        'nobody takes', () async {
      final id = (await wire.offer(2, 2000000000)).$2!['id'] as String;
      final first = await half('a.bin', id, 1000, List.filled(10, 1));
      addTearDown(first.destroy);
      await eventually(() => inFolder().isNotEmpty);
      receiver.cancel();

      final socket = await SecureSocket.connect(
        InternetAddress.loopbackIPv4,
        receiver.port,
        onBadCertificate: (_) => true,
      );
      addTearDown(socket.destroy);
      final closed = Completer<void>();
      socket.listen((_) {}, onError: (Object _) {}, onDone: closed.complete);
      socket.write(
        'PUT /upload/film.bin HTTP/1.1\r\n'
        'host: 127.0.0.1\r\n'
        'authorization: Bearer t0k\r\n'
        'x-offer: $id\r\n'
        'content-length: 1000000000\r\n\r\n',
      );
      // The first piece of a gigabyte; the rest would follow.
      socket.add(List.filled(100000, 2));
      // Over TLS the receiver may close before the write is through.
      try {
        await socket.flush();
      } on SocketException {
        // Closed already: that is what the test waits for.
      }

      await closed.future.timeout(const Duration(seconds: 2));
      expect(inFolder().where((n) => n.startsWith('film')), isEmpty);
    });

    test('a small file that comes after the stop is still answered '
        '"409 no offer"', () async {
      final id = (await wire.offer(2, 2000)).$2!['id'] as String;
      final first = await half('a.bin', id, 1000, List.filled(10, 1));
      addTearDown(first.destroy);
      await eventually(() => inFolder().isNotEmpty);
      receiver.cancel();
      expect(
        await wire.send(
          'PUT',
          '/upload/c.bin',
          List.filled(500, 1),
          offerId: id,
        ),
        (409, 'no offer'),
      );
    });

    test('a stop that lands just as a file is through: whatever is kept is '
        'told, and nothing is said after the request was told over', () async {
      for (var round = 0; round < 40; round++) {
        await receiver.close();
        events.clear();
        receiver = await start();
        wire = Wire(receiver.port);
        final name = 'f$round.bin';
        final id = (await wire.offer(2, 2000)).$2!['id'] as String;
        // The stop comes a moment after the last byte, earlier or later
        // from round to round, to fall on every side of the file's end.
        final sub = receiver.events.listen((e) {
          if (e is Arriving && e.received == 1000) {
            switch (round % 4) {
              case 0:
                Timer.run(receiver.cancel);
              case 1:
                Timer(const Duration(microseconds: 200), receiver.cancel);
              case 2:
                Timer(const Duration(microseconds: 600), receiver.cancel);
              default:
                Timer(const Duration(milliseconds: 1), receiver.cancel);
            }
          }
        });
        try {
          await wire.send(
            'PUT',
            '/upload/$name',
            List.filled(1000, 1),
            offerId: id,
          );
        } on Object {
          // Cut off in the middle: also a fair end.
        }
        await eventually(() => events.whereType<BatchFinished>().isNotEmpty);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await sub.cancel();

        final reason = 'round $round: ${events.map((e) => e.runtimeType)}';
        final finished = events.whereType<BatchFinished>().single;
        expect(events.last, same(finished), reason: reason);
        expect(
          finished.names,
          inFolder().contains(name) ? [name] : isEmpty,
          reason: reason,
        );
        expect(
          inFolder().where((n) => n.endsWith('.part')),
          isEmpty,
          reason: reason,
        );
      }
    });

    test('the sender that asks is told "declined", gets no more files in, '
        'and the request is forgotten in its time', () async {
      await receiver.close();
      events.clear();
      receiver = await start(pollTimeout: const Duration(milliseconds: 200));
      wire = Wire(receiver.port);
      final id = (await wire.offer(2, 2000)).$2!['id'] as String;
      final socket = await half('a.bin', id, 1000, List.filled(10, 1));
      addTearDown(socket.destroy);
      await eventually(() => inFolder().isNotEmpty);

      receiver.cancel();

      expect((await wire.check(id)).$2!['state'], 'declined');
      expect(
        (await wire.send('PUT', '/upload/c.bin', [1], offerId: id)).$1,
        409,
      );
      await eventually(() => inFolder().isEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect((await wire.check(id)).$2!['state'], 'gone');
      // Told once that it is over, with nothing saved.
      expect(events.whereType<BatchFinished>().single.names, isEmpty);
    });

    test('with nothing arriving it does nothing', () async {
      receiver.cancel();
      expect(events, isEmpty);
      final id = (await wire.offer(1, 10)).$2!['id'] as String;
      expect(await wire.send('PUT', '/upload/a.bin', [1, 2], offerId: id), (
        200,
        'saved',
      ));
    });

    test('a new request after it is taken as usual', () async {
      final id = (await wire.offer(1, 1000)).$2!['id'] as String;
      final socket = await half('a.bin', id, 1000, List.filled(10, 1));
      addTearDown(socket.destroy);
      await eventually(() => inFolder().isNotEmpty);
      receiver.cancel();
      final next = (await wire.offer(1, 3)).$2!;
      expect(next['state'], 'accepted');
      expect(
        await wire.send('PUT', '/upload/z.bin', [
          1,
          2,
          3,
        ], offerId: next['id'] as String),
        (200, 'saved'),
      );
      await eventually(() => inFolder().length == 1);
      expect(inFolder(), ['z.bin']);
    });
  });
}
