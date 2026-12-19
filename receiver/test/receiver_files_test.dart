import 'dart:async';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:test/test.dart';

import 'helpers.dart';

/// The files of a request, one by one: which they are, which of them is
/// arriving and how far, several of them at the same time.
void main() {
  late Directory tmp;
  late Directory dest;
  late Receiver receiver;
  late List<ReceiverEvent> events;
  late List<Offer> asked;
  late Wire wire;

  Future<Receiver> start({Duration progressEvery = Duration.zero}) async {
    final r = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: () => dest,
      token: () => 't0k',
      me: () => const Peer(id: 'mac1', name: 'Mac'),
      decide: (offer) {
        asked.add(offer);
        return true;
      },
      port: 0,
      address: InternetAddress.loopbackIPv4,
      progressEvery: progressEvery,
      log: (_) {},
    );
    r.events.listen(events.add);
    return r;
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('receiver_files_test');
    dest = Directory('${tmp.path}/in');
    events = [];
    asked = [];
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

  List<Map<String, Object>> list(Map<String, int> files) => [
    for (final MapEntry(:key, :value) in files.entries)
      {'name': key, 'bytes': value},
  ];

  /// Starts an upload of [length] bytes and sends only [first] of them;
  /// the socket stays open for the rest. [file] is its place in the list.
  Future<Socket> half(
    String name,
    String id,
    int length,
    List<int> first, {
    String? file,
  }) async {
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
      '${file == null ? '' : 'x-file: $file\r\n'}'
      'content-length: $length\r\n\r\n',
    );
    socket.add(first);
    await socket.flush();
    // Whatever the receiver answers is not this test's business.
    socket.listen((_) {}, onError: (Object _) {});
    return socket;
  }

  Future<void> rest(Socket socket, List<int> bytes) async {
    socket.add(bytes);
    await socket.flush();
  }

  Iterable<FileArriving> arriving([int? row]) => events
      .whereType<FileArriving>()
      .where((e) => row == null || e.row == row);
  Iterable<FileSaved> saved() => events.whereType<FileSaved>();
  Iterable<FileDropped> dropped() => events.whereType<FileDropped>();

  group('a request that lists its files', () {
    test('hands the list to the app, in its order', () async {
      final (status, json) = await wire.offer(
        2,
        30,
        files: list({'a.jpg': 10, 'b.mp4': 20}),
      );
      expect(status, 200);
      expect(json!['state'], 'accepted');
      expect(
        [for (final f in asked.single.files) (f.name, f.bytes)],
        [('a.jpg', 10), ('b.mp4', 20)],
      );
    });

    test('a request without a list has no files, as before', () async {
      await wire.offer(2, 30);
      expect(asked.single.files, isEmpty);
      expect((asked.single.count, asked.single.bytes), (2, 30));
    });

    test('keys the receiver does not know are no harm', () async {
      final (status, json) = await wire.offer(
        1,
        5,
        more: {
          'later': {'a': 1},
          'version': 9,
        },
      );
      expect((status, json!['state']), (200, 'accepted'));
    });

    test('a list that does not fit the request is ignored, and the '
        'request taken', () async {
      for (final wrong in <Object>[
        'a.jpg',
        list({'a.jpg': 30}),
        list({'a.jpg': 10, 'b.mp4': 21}),
        [
          {'name': 'a.jpg', 'bytes': 10},
          'b.mp4',
        ],
      ]) {
        asked.clear();
        final (status, json) = await wire.offer(2, 30, files: wrong);
        expect((status, json!['state']), (200, 'accepted'), reason: '$wrong');
        expect(asked.single.files, isEmpty, reason: '$wrong');
      }
    });

    test('a text has no files, whatever the request says', () async {
      await wire.offer(1, 5, kind: 'text', files: list({'t.txt': 5}));
      expect(asked.single.files, isEmpty);
    });

    test('a long list is read: 2000 files', () async {
      final files = {
        for (var i = 0; i < 2000; i++) 'holiday-photo-number-$i.jpeg': 1,
      };
      final (status, _) = await wire.offer(2000, 2000, files: list(files));
      expect(status, 200);
      expect(asked.single.files, hasLength(2000));
      expect(asked.single.files.last.name, 'holiday-photo-number-1999.jpeg');
    });

    test('a request longer than 256 kB is refused', () async {
      final (status, _) = await wire.offer(
        1,
        5,
        more: {'padding': 'x' * (kMaxOfferBytes + 1)},
      );
      expect(status, 400);
      expect(asked, isEmpty);
    });
  });

  test(
    'the answer to a request says how many files are taken at once',
    () async {
      final (_, json) = await wire.offer(1, 5);
      expect(json![kAtOnceKey], kUploadsAtOnce);
    },
  );

  group('each file as it arrives', () {
    test('is said from its start to its end, on its row', () async {
      final id =
          (await wire.offer(
                2,
                5100,
                files: list({'a.bin': 100, 'b.bin': 5000}),
              )).$2!['id']
              as String;
      expect(
        await wire.send(
          'PUT',
          '/upload/b.bin',
          List.filled(5000, 7),
          offerId: id,
          file: '1',
        ),
        (200, 'saved'),
      );
      final seen = arriving().toList();
      expect(seen.first.received, 0);
      expect(seen.last.received, 5000);
      for (final e in seen) {
        expect((e.id, e.row, e.name, e.bytes), (id, 1, 'b.bin', 5000));
      }
      for (var i = 1; i < seen.length; i++) {
        expect(seen[i].received, greaterThanOrEqualTo(seen[i - 1].received));
      }
      final done = saved().single;
      expect((done.id, done.row, done.name), (id, 1, 'b.bin'));
      expect(events.indexOf(seen.last), lessThan(events.indexOf(done)));
      expect(dropped(), isEmpty);
    });

    test('it is not said more often than asked for: with a long pause, '
        'once when it starts', () async {
      await receiver.close();
      events.clear();
      receiver = await start(progressEvery: const Duration(hours: 1));
      wire = Wire(receiver.port);
      final id = (await wire.offer(2, 10000)).$2!['id'] as String;
      await wire.send(
        'PUT',
        '/upload/a.bin',
        List.filled(5000, 7),
        offerId: id,
      );
      await wire.send(
        'PUT',
        '/upload/b.bin',
        List.filled(5000, 7),
        offerId: id,
      );
      expect(
        [for (final e in arriving()) (e.row, e.received)],
        [(0, 0), (1, 0)],
      );
    });

    test('without a list the rows count up as the files start', () async {
      final id = (await wire.offer(2, 300)).$2!['id'] as String;
      await wire.send('PUT', '/upload/a.bin', List.filled(100, 1), offerId: id);
      await wire.send('PUT', '/upload/b.bin', List.filled(200, 2), offerId: id);
      expect(
        [for (final e in saved()) (e.row, e.name)],
        [(0, 'a.bin'), (1, 'b.bin')],
      );
      expect(arriving(0).first.name, 'a.bin');
      expect(arriving(1).first.name, 'b.bin');
    });

    test('a place that cannot be used (taken, not a number, outside the '
        'list, none at all): the row that lists the name', () async {
      final id =
          (await wire.offer(
                4,
                4,
                files: list({'a.bin': 1, 'b.bin': 1, 'c.bin': 1, 'd.bin': 1}),
              )).$2!['id']
              as String;
      Future<void> put(String name, String? file) =>
          wire.send('PUT', '/upload/$name', [1], offerId: id, file: file);
      await put('a.bin', '0');
      await put('b.bin', '0'); // taken
      await put('c.bin', 'seven'); // not a number
      await put('d.bin', null); // none: a sender that lists but does not say
      expect(
        [for (final e in saved()) (e.row, e.name)],
        [(0, 'a.bin'), (1, 'b.bin'), (2, 'c.bin'), (3, 'd.bin')],
      );
    });

    test('with no usable place and a name the list does not have, or '
        'whose rows are all taken: a row after the list', () async {
      final id =
          (await wire.offer(
                3,
                3,
                files: list({'a.bin': 1, 'b.bin': 1, 'c.bin': 1}),
              )).$2!['id']
              as String;
      Future<void> put(String name, String? file) =>
          wire.send('PUT', '/upload/$name', [1], offerId: id, file: file);
      await put('a.bin', '7'); // outside the list: the row of its name
      await put('x.bin', null); // not in the list
      await put('a.bin', null); // its row is taken
      expect([for (final e in saved()) e.row], [0, 3, 4]);
    });

    test('two files of one name that say no place take the rows of that '
        'name in their order', () async {
      final id =
          (await wire.offer(
                3,
                3,
                files: list({'a.bin': 1, 'b.bin': 1}) + list({'a.bin': 1}),
              )).$2!['id']
              as String;
      Future<void> put(String name) =>
          wire.send('PUT', '/upload/$name', [1], offerId: id);
      await put('a.bin');
      await put('a.bin');
      await put('b.bin');
      expect([for (final e in saved()) e.row], [0, 2, 1]);
    });

    test('an upload that names its place twice is taken as one that names '
        'none, and the request goes on to its end', () async {
      final id =
          (await wire.offer(
                2,
                400,
                files: list({'a.bin': 200, 'b.bin': 200}),
              )).$2!['id']
              as String;
      final twice = await half(
        'b.bin',
        id,
        200,
        List.filled(200, 2),
        file: '0\r\nx-file: 1',
      );
      await eventually(() => saved().length == 1);
      expect((saved().single.row, saved().single.name), (1, 'b.bin'));
      twice.destroy();
      await wire.send('PUT', '/upload/a.bin', List.filled(200, 1), offerId: id);
      await wire.send('POST', '/offer/$id/done', const []);
      await eventually(() => events.whereType<BatchFinished>().isNotEmpty);
      expect(events.whereType<BatchFinished>().single.names, [
        'b.bin',
        'a.bin',
      ]);
      expect(dropped(), isEmpty);
    });

    test('one that breaks off is said as dropped', () async {
      final id =
          (await wire.offer(
                2,
                200,
                files: list({'a.bin': 100, 'b.bin': 100}),
              )).$2!['id']
              as String;
      final socket = await half(
        'b.bin',
        id,
        100,
        List.filled(40, 1),
        file: '1',
      );
      await eventually(() => arriving(1).any((e) => e.received == 40));
      socket.destroy();
      await eventually(() => dropped().isNotEmpty);
      expect((dropped().single.id, dropped().single.row), (id, 1));
      expect(saved(), isEmpty);
      expect(inFolder(), isEmpty);
    });
  });

  group('three files at the same time', () {
    test('each arrives whole on its own row, and two of one name get two '
        'names', () async {
      final id =
          (await wire.offer(
                3,
                900,
                files:
                    list({'a.bin': 300, 'b.bin': 300}) + list({'a.bin': 300}),
              )).$2!['id']
              as String;
      final first = await half(
        'a.bin',
        id,
        300,
        List.filled(100, 1),
        file: '0',
      );
      final second = await half(
        'b.bin',
        id,
        300,
        List.filled(100, 2),
        file: '1',
      );
      final third = await half(
        'a.bin',
        id,
        300,
        List.filled(100, 3),
        file: '2',
      );
      await eventually(
        () => [0, 1, 2].every((r) => arriving(r).any((e) => e.received == 100)),
      );
      // All three are under way, and nothing is saved yet.
      expect(saved(), isEmpty);

      await rest(third, List.filled(200, 3));
      await eventually(() => saved().length == 1);
      await rest(first, List.filled(200, 1));
      await rest(second, List.filled(200, 2));
      await eventually(() => saved().length == 3);

      expect(inFolder(), ['a (2).bin', 'a.bin', 'b.bin']);
      // Which name a file got is told with its row.
      final names = {for (final e in saved()) e.row: e.name};
      expect(names[1], 'b.bin');
      expect({names[0], names[2]}, {'a.bin', 'a (2).bin'});
      for (final (row, byte) in [(0, 1), (1, 2), (2, 3)]) {
        expect(
          File('${dest.path}/${names[row]}').readAsBytesSync(),
          List.filled(300, byte),
          reason: 'row $row',
        );
      }
      // Counted as they are saved: 1, 2, 3 of 3.
      expect(
        [for (final e in saved()) (e.index, e.count)],
        [(1, 3), (2, 3), (3, 3)],
      );
      expect(dropped(), isEmpty);
      for (final socket in [first, second, third]) {
        socket.destroy();
      }
    });

    test('two files whose names differ only in capital letters do not '
        'share a file: each arrives whole, under a name of its own', () async {
      final id =
          (await wire.offer(
                2,
                600,
                files: list({'Photo.bin': 300, 'photo.bin': 300}),
              )).$2!['id']
              as String;
      final first = await half(
        'Photo.bin',
        id,
        300,
        List.filled(100, 1),
        file: '0',
      );
      final second = await half(
        'photo.bin',
        id,
        300,
        List.filled(100, 2),
        file: '1',
      );
      await eventually(
        () => [0, 1].every((r) => arriving(r).any((e) => e.received == 100)),
      );
      await rest(second, List.filled(200, 2));
      await rest(first, List.filled(200, 1));
      await eventually(() => saved().length + dropped().length == 2);
      expect(dropped(), isEmpty);

      final names = {for (final e in saved()) e.row: e.name};
      // The one that asked second gets the "(2)", on every kind of disk.
      expect(names, {0: 'Photo.bin', 1: 'photo (2).bin'});
      expect(inFolder(), ['Photo.bin', 'photo (2).bin']);
      expect(
        File('${dest.path}/Photo.bin').readAsBytesSync(),
        List.filled(300, 1),
      );
      expect(
        File('${dest.path}/photo (2).bin').readAsBytesSync(),
        List.filled(300, 2),
      );
      first.destroy();
      second.destroy();
    });

    test('of two such files one breaks off: the other is whole, and no '
        'half file is left', () async {
      final id = (await wire.offer(2, 600)).$2!['id'] as String;
      final first = await half('Photo.bin', id, 300, List.filled(100, 1));
      final second = await half('photo.bin', id, 300, List.filled(100, 2));
      await eventually(
        () => [0, 1].every((r) => arriving(r).any((e) => e.received == 100)),
      );
      first.destroy();
      await eventually(() => dropped().length == 1);
      await rest(second, List.filled(200, 2));
      await eventually(() => saved().length == 1);
      expect(inFolder(), ['photo (2).bin']);
      expect(
        File('${dest.path}/photo (2).bin').readAsBytesSync(),
        List.filled(300, 2),
      );
      second.destroy();
    });

    test('two names the disk takes for one (the same letters, written as '
        'one sign and as a letter with an accent after it) do not share a '
        'file either', () async {
      const one = '\u00e9.bin'; // é as one sign
      const two = 'e\u0301.bin'; // e, then the accent
      final id = (await wire.offer(2, 600)).$2!['id'] as String;
      final first = await half(
        Uri.encodeComponent(one),
        id,
        300,
        List.filled(100, 1),
      );
      final second = await half(
        Uri.encodeComponent(two),
        id,
        300,
        List.filled(100, 2),
      );
      await eventually(
        () => [0, 1].every((r) => arriving(r).any((e) => e.received == 100)),
      );
      await rest(second, List.filled(200, 2));
      await rest(first, List.filled(200, 1));
      await eventually(() => saved().length + dropped().length == 2);
      expect(dropped(), isEmpty);
      expect(inFolder(), hasLength(2));
      final names = {for (final e in saved()) e.row: e.name};
      expect(
        File('${dest.path}/${names[0]}').readAsBytesSync(),
        List.filled(300, 1),
      );
      expect(
        File('${dest.path}/${names[1]}').readAsBytesSync(),
        List.filled(300, 2),
      );
      first.destroy();
      second.destroy();
    });

    test('a half file an earlier run left behind is written over, as '
        'before', () async {
      dest.createSync(recursive: true);
      File('${dest.path}/a.bin.screensync.part').writeAsBytesSync([9, 9, 9]);
      final id = (await wire.offer(1, 2)).$2!['id'] as String;
      await wire.send('PUT', '/upload/a.bin', [1, 2], offerId: id);
      expect(inFolder(), ['a.bin']);
      expect(File('${dest.path}/a.bin').readAsBytesSync(), [1, 2]);
    });

    test('"file 1 of 3" until one is saved, whichever is arriving', () async {
      final id = (await wire.offer(3, 900)).$2!['id'] as String;
      final first = await half('a.bin', id, 300, List.filled(100, 1));
      final second = await half('b.bin', id, 300, List.filled(100, 2));
      await eventually(
        () => [0, 1].every((r) => arriving(r).any((e) => e.received == 100)),
      );
      final whole = events.whereType<Arriving>().toList();
      expect({for (final e in whole) e.index}, {1});
      expect(whole.last.received, 200);

      await rest(first, List.filled(200, 1));
      await eventually(() => saved().length == 1);
      events.clear();
      await rest(second, List.filled(100, 2));
      await eventually(() => arriving(1).any((e) => e.received == 200));
      expect({for (final e in events.whereType<Arriving>()) e.index}, {2});
      for (final socket in [first, second]) {
        socket.destroy();
      }
    });

    test('stopped here: both that are arriving are dropped, and then the '
        'request is over', () async {
      final id = (await wire.offer(3, 900)).$2!['id'] as String;
      await wire.send('PUT', '/upload/a.bin', List.filled(300, 1), offerId: id);
      final second = await half('b.bin', id, 300, List.filled(100, 2));
      final third = await half('c.bin', id, 300, List.filled(100, 3));
      await eventually(
        () => [1, 2].every((r) => arriving(r).any((e) => e.received == 100)),
      );
      receiver.cancel();
      await eventually(() => events.whereType<BatchFinished>().isNotEmpty);
      expect({for (final e in dropped()) e.row}, {1, 2});
      expect(
        events.lastIndexWhere((e) => e is FileDropped),
        lessThan(events.indexWhere((e) => e is BatchFinished)),
      );
      expect(events.whereType<BatchFinished>().single.names, ['a.bin']);
      expect(inFolder(), ['a.bin']);
      for (final socket in [second, third]) {
        socket.destroy();
      }
    });
  });
  group('a folder that was sent as a folder', () {
    List<String> everything() => dest.existsSync()
        ? (dest
              .listSync(recursive: true)
              .whereType<File>()
              .map((e) => e.path.substring(dest.path.length + 1))
              .toList()
            ..sort())
        : [];

    test('its files are saved in it, as they lay in it, and are named '
        'with their folder when the request is over', () async {
      final id = (await wire.offer(3, 6)).$2!['id'] as String;
      Future<(int, String)> put(String name, String? folder) => wire.send(
        'PUT',
        '/upload/$name',
        [1, 2],
        offerId: id,
        folder: folder,
      );
      expect(await put('a.jpg', 'Trip'), (200, 'saved'));
      expect(await put('b.jpg', Uri.encodeComponent('Trip/day 1')), (
        200,
        'saved',
      ));
      expect(await put('c.jpg', null), (200, 'saved'));
      expect(everything(), ['Trip/a.jpg', 'Trip/day 1/b.jpg', 'c.jpg']);
      await wire.done(id);
      await eventually(() => events.whereType<BatchFinished>().isNotEmpty);
      expect(events.whereType<BatchFinished>().single.names, [
        'Trip/a.jpg',
        'Trip/day 1/b.jpg',
        'c.jpg',
      ]);
    });

    test('a folder of that name is there already: the new one gets a name '
        'of its own, once for the whole request, and nothing is added to '
        'the old one', () async {
      Directory('${dest.path}/Trip').createSync(recursive: true);
      File('${dest.path}/Trip/a.jpg').writeAsBytesSync([9]);
      final id = (await wire.offer(2, 4)).$2!['id'] as String;
      for (final name in ['a.jpg', 'b.jpg']) {
        expect(
          await wire.send(
            'PUT',
            '/upload/$name',
            [1, 2],
            offerId: id,
            folder: 'Trip',
          ),
          (200, 'saved'),
        );
      }
      expect(everything(), ['Trip (2)/a.jpg', 'Trip (2)/b.jpg', 'Trip/a.jpg']);
      expect(File('${dest.path}/Trip/a.jpg').readAsBytesSync(), [9]);
    });

    test('a folder that could leave the receiving folder, or be hidden, is '
        'not taken: the file is saved beside the others', () async {
      final bad = ['..', 'a/../b', '.hidden', 'a//b', '/a', r'a\b', ''];
      final id = (await wire.offer(bad.length, bad.length)).$2!['id'] as String;
      for (var i = 0; i < bad.length; i++) {
        expect(
          await wire.send(
            'PUT',
            '/upload/f$i.txt',
            [1],
            offerId: id,
            folder: Uri.encodeComponent(bad[i]),
          ),
          (200, 'saved'),
          reason: bad[i],
        );
      }
      expect(everything(), [for (var i = 0; i < bad.length; i++) 'f$i.txt']);
      expect(tmp.listSync(), hasLength(1));
    });
  });

  group('a receiver that is closed', () {
    test('at the moment a file has arrived tells that file with the '
        'rest', () async {
      final (_, json) = await wire.offer(
        2,
        20,
        files: list({'a.bin': 10, 'b.bin': 10}),
      );
      final id = json!['id'] as String;
      await wire.send('PUT', '/upload/a.bin', List.filled(10, 1), offerId: id);
      Future<void>? closing;
      receiver.events.listen((event) {
        if (event is FileArriving &&
            event.name == 'b.bin' &&
            event.received == event.bytes) {
          closing ??= receiver.close();
        }
      });
      // Its answer is lost with the connection.
      await wire
          .send('PUT', '/upload/b.bin', List.filled(10, 2), offerId: id)
          .then((_) {}, onError: (Object _) {});
      expect(closing, isNotNull);
      await closing;
      expect(inFolder(), ['a.bin', 'b.bin']);
      expect(events.whereType<BatchFinished>().single.names, [
        'a.bin',
        'b.bin',
      ]);
    });

    test('in the middle of a file tells what is whole, at once, and keeps '
        'no half', () async {
      final (_, json) = await wire.offer(
        2,
        20,
        files: list({'a.bin': 10, 'b.bin': 10}),
      );
      final id = json!['id'] as String;
      await wire.send('PUT', '/upload/a.bin', List.filled(10, 1), offerId: id);
      final socket = await half('b.bin', id, 10, [1, 2, 3], file: '1');
      addTearDown(socket.destroy);
      while (arriving(1).lastOrNull?.received != 3) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final clock = Stopwatch()..start();
      await receiver.close();
      expect(clock.elapsed, lessThan(const Duration(milliseconds: 900)));
      expect(events.whereType<BatchFinished>().single.names, ['a.bin']);
      expect(inFolder(), ['a.bin']);
    });
  });
}
