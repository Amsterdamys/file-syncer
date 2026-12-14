import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:test/test.dart';

import 'helpers.dart';

/// The check for duplicates on the receiving side: which files are
/// there, whether they are the same, saving a checked request into the
/// folders that are there, and the copies of its own files.
void main() {
  late Directory tmp;
  late Directory dest;
  late Receiver receiver;
  late List<ReceiverEvent> events;
  late List<Offer> asked;
  late List<String> log;
  late Wire wire;
  late FutureOr<bool> Function(Offer offer) decide;

  const check = '00000000000000aa';

  Future<Receiver> start({
    FileHasher? hasher,
    int hashesAtOnce = 2,
    int maxCheckJobs = 16,
    Duration checkHold = const Duration(milliseconds: 600),
    Duration checkIdle = const Duration(seconds: 15),
    Directory Function()? folder,
  }) async {
    final r = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: folder ?? () => dest,
      token: () => 't0k',
      tag: () => 'tag',
      me: () => const Peer(id: 'mac1', name: 'MacBook Pro'),
      decide: (offer) {
        asked.add(offer);
        return decide(offer);
      },
      port: 0,
      address: InternetAddress.loopbackIPv4,
      progressEvery: Duration.zero,
      log: log.add,
      hasher: hasher,
      hashesAtOnce: hashesAtOnce,
      maxCheckJobs: maxCheckJobs,
      checkHold: checkHold,
      checkIdle: checkIdle,
    );
    r.events.listen(events.add);
    return r;
  }

  Future<void> restart(Future<Receiver> Function() make) async {
    await receiver.close();
    receiver = await make();
    wire = Wire(receiver.port);
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('receiver_check_test');
    dest = Directory('${tmp.path}/in')..createSync();
    events = [];
    asked = [];
    log = [];
    decide = (_) => true;
    receiver = await start();
    wire = Wire(receiver.port);
  });

  tearDown(() async {
    await receiver.close();
    tmp.deleteSync(recursive: true);
  });

  File put(String path, List<int> bytes) => File('${dest.path}/$path')
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes);

  /// Every file under the receiving folder, as paths from it, sorted.
  List<String> tree() => [
    for (final entity in dest.listSync(recursive: true, followLinks: false))
      if (entity is File) entity.path.substring(dest.path.length + 1),
  ]..sort();

  Map<String, Object> item(int i, String name, int bytes, {String? folder}) => {
    'i': i,
    'name': name,
    'bytes': bytes,
    'folder': ?folder,
  };

  Map<String, Object> same(
    int i,
    String name,
    List<int> bytes, {
    String? folder,
  }) => {
    ...item(i, name, bytes.length, folder: folder),
    'sha256': sha256OfBytes(bytes),
  };

  Future<Map<String, dynamic>> presence(List<Object> items) async {
    final (status, json) = await wire.post('/check', {
      'check': check,
      'items': items,
    });
    expect(status, 200);
    return json!;
  }

  /// The answers of a reply, by the items' places.
  Map<int, Map<String, dynamic>> byPlace(Map<String, dynamic> reply) => {
    for (final entry in reply['items'] as List)
      (entry as Map)['i'] as int: entry.cast<String, dynamic>(),
  };

  /// Compares until nothing is still being read.
  Future<Map<int, Map<String, dynamic>>> compare(List<Object> items) async {
    for (var tries = 0; tries < 50; tries++) {
      final (status, json) = await wire.post('/check/same', {
        'check': check,
        'items': items,
      });
      expect(status, 200);
      final answers = byPlace(json!);
      if (answers.values.every((a) => a['is'] != 'wait')) return answers;
    }
    fail('still being read');
  }

  Future<String> place() async => (await presence(const []))['place'] as String;

  /// Asks to send with a plan, and returns the answer. [copies] are the
  /// names of the files that are sent as copies.
  Future<Map<String, dynamic>> offer(
    Map<String, int> files, {
    Map<String, String> folders = const {},
    Set<String> copies = const {},
    int skipped = 0,
    int skippedBytes = 0,
    String? at,
    bool plan = true,
  }) async {
    final (status, json) = await wire.offer(
      files.length,
      files.values.fold(0, (a, b) => a + b),
      files: [
        for (final MapEntry(:key, :value) in files.entries)
          {
            'name': key,
            'bytes': value,
            'folder': ?folders[key],
            if (copies.contains(key)) 'copy': true,
          },
      ],
      more: {
        if (plan)
          'plan': {
            'place': at ?? await place(),
            'skipped': skipped,
            'skippedBytes': skippedBytes,
            'copies': copies.length,
            'copyBytes': [for (final name in copies) files[name]!]
                .fold(0, (a, b) => a + b),
          },
      },
    );
    expect(status, 200);
    return json!;
  }

  group('what a device says of itself', () {
    test('its answer to "who is there?" says that it can check', () async {
      final (status, text) = await wire.send('GET', '/who', const []);
      expect(status, 200);
      expect((jsonDecode(text) as Map)['check'], isTrue);
    });

    test('the check is only for a device with the key', () async {
      for (final path in ['/check', '/check/same', '/check/$check/done']) {
        final (status, _) = await wire.post(path, const {}, token: 'wrong');
        expect(status, 401, reason: path);
      }
      final (status, _) = await wire.post('/check', const {}, token: null);
      expect(status, 401);
    });
  });

  group('which files are there', () {
    test('a file that is not there is new', () async {
      final reply = await presence([item(0, 'Guide.pdf', 10)]);
      expect(byPlace(reply)[0]!['is'], 'absent');
      expect(reply['who'], {'id': 'mac1', 'name': 'MacBook Pro'});
      expect(reply['place'], isA<String>());
    });

    test(
      'in a receiving folder that is not there yet, everything is new',
      () async {
        dest = Directory('${tmp.path}/later');
        final there = byPlace(
          await presence([
            item(0, 'a.txt', 1),
            item(1, 'a.txt', 1, folder: 'Trip'),
          ]),
        );
        expect(there[0]!['is'], 'absent');
        expect(there[1]!['is'], 'absent');
        expect(dest.existsSync(), isFalse);
      },
    );

    test('the same name with another size is another version, and nothing '
        'is read for it', () async {
      var hashed = 0;
      await restart(
        () => start(
          hasher: (file, {cancelled, onProgress}) {
            hashed++;
            return sha256OfFile(file);
          },
        ),
      );
      put('Route.pdf', [1, 2, 3]);
      final reply = await presence([item(0, 'Route.pdf', 4)]);
      expect(byPlace(reply)[0]!['is'], 'size');
      final answers = await compare([
        same(0, 'Route.pdf', [1, 2, 3, 4]),
      ]);
      expect(answers[0]!['is'], 'differs');
      expect(hashed, 0);
    });

    test(
      'the same name and size with other contents is another version',
      () async {
        put('Route.pdf', [1, 2, 3]);
        expect(
          byPlace(await presence([item(0, 'Route.pdf', 3)]))[0]!['is'],
          'same',
        );
        final answers = await compare([
          same(0, 'Route.pdf', [3, 2, 1]),
        ]);
        expect(answers[0]!['is'], 'differs');
      },
    );

    test('the same path, name, size and contents is a match', () async {
      put('Trip/Coast.mov', [1, 2, 3]);
      final first = byPlace(
        await presence([item(0, 'Coast.mov', 3, folder: 'Trip')]),
      );
      expect(first[0]!['is'], 'same');
      expect(first[0]!['copy'], 'Coast (2).mov');
      final answers = await compare([
        same(0, 'Coast.mov', [1, 2, 3], folder: 'Trip'),
      ]);
      expect(answers[0]!['is'], 'match');
      expect(answers[0]!['copy'], 'Coast (2).mov');
    });

    test(
      'a file of no bytes is a real file, and matches one of no bytes',
      () async {
        put('Empty.txt', const []);
        expect(
          byPlace(await presence([item(0, 'Empty.txt', 0)]))[0]!['is'],
          'same',
        );
        expect(
          (await compare([same(0, 'Empty.txt', const [])]))[0]!['is'],
          'match',
        );
        expect(
          byPlace(await presence([item(0, 'Empty.txt', 1)]))[0]!['is'],
          'size',
        );
      },
    );

    test('the same name in two folders is two files', () async {
      put('Trip/Day 1/Beach.jpg', [1, 1]);
      put('Trip/Day 2/Beach.jpg', [2, 2]);
      final answers = await compare([
        same(0, 'Beach.jpg', [1, 1], folder: 'Trip/Day 1'),
        same(1, 'Beach.jpg', [1, 1], folder: 'Trip/Day 2'),
      ]);
      expect(answers[0]!['is'], 'match');
      expect(answers[1]!['is'], 'differs');
      final there = byPlace(
        await presence([
          item(0, 'Beach.jpg', 2, folder: 'Trip/Day 1'),
          item(1, 'Beach.jpg', 2, folder: 'Trip/Day 3'),
          item(2, 'Beach.jpg', 2),
        ]),
      );
      expect(there[0]!['is'], 'same');
      expect(there[1]!['is'], 'absent');
      expect(there[2]!['is'], 'absent');
    });

    test(
      'capitals count as the disk of the receiving folder counts them',
      () async {
        put('Trip/beach.JPG', [1, 2]);
        // What the disk itself says of a name that differs in capitals.
        final oneFile = File('${dest.path}/TRIP/Beach.jpg').existsSync();
        final there = byPlace(
          await presence([item(0, 'Beach.jpg', 2, folder: 'TRIP')]),
        );
        expect(there[0]!['is'], oneFile ? 'same' : 'absent');
        final answers = await compare([
          same(0, 'Beach.jpg', [1, 2], folder: 'TRIP'),
        ]);
        expect(answers[0]!['is'], oneFile ? 'match' : 'absent');
      },
    );

    test('a link is never followed: a folder or a file behind one cannot '
        'be told', () async {
      final outside = Directory('${tmp.path}/outside')..createSync();
      File('${outside.path}/Coast.mov').writeAsBytesSync([1, 2, 3]);
      Link('${dest.path}/Trip').createSync(outside.path);
      Link('${dest.path}/Lake.jpg').createSync('${outside.path}/Coast.mov');
      final there = byPlace(
        await presence([
          item(0, 'Coast.mov', 3, folder: 'Trip'),
          item(1, 'Lake.jpg', 3),
        ]),
      );
      expect(there[0], {'i': 0, 'is': 'unknown', 'why': 'path'});
      expect(there[1], {'i': 1, 'is': 'unknown', 'why': 'path'});
      final answers = await compare([
        same(0, 'Coast.mov', [1, 2, 3], folder: 'Trip'),
        same(1, 'Lake.jpg', [1, 2, 3]),
      ]);
      expect(answers[0]!['is'], 'unknown');
      expect(answers[1]!['is'], 'unknown');
    }, skip: Platform.isWindows ? 'links need rights on Windows' : null);

    test('a folder where the file would be, and a file where a folder '
        'would be, are conflicts', () async {
      Directory('${dest.path}/Guide.pdf').createSync();
      put('Trip', [1]);
      final there = byPlace(
        await presence([
          item(0, 'Guide.pdf', 3),
          item(1, 'Town.jpg', 3, folder: 'Trip'),
        ]),
      );
      expect(there[0], {'i': 0, 'is': 'unknown', 'why': 'conflict'});
      expect(there[1], {'i': 1, 'is': 'unknown', 'why': 'conflict'});
      expect(tree(), ['Trip']);
    });

    test('a name or a folder that could leave the receiving folder cannot '
        'be told, and nothing is looked at', () async {
      File('${tmp.path}/secret.txt').writeAsBytesSync([1]);
      final there = byPlace(
        await presence([
          item(0, 'secret.txt', 1, folder: '..'),
          item(1, '../secret.txt', 1),
          item(2, 'a.txt', 1, folder: 'Trip/../..'),
          item(3, '.hidden', 1),
          item(4, 'a.txt', 1, folder: List.filled(25, 'd').join('/')),
        ]),
      );
      for (var i = 0; i < 5; i++) {
        expect(there[i], {'i': i, 'is': 'unknown', 'why': 'path'});
      }
    });

    test('a file that is still arriving is not there', () async {
      put('Sunset.mov.screensync.part', [1, 2, 3]);
      final there = byPlace(
        await presence([
          item(0, 'Sunset.mov', 3),
          item(1, 'Sunset.mov.screensync.part', 3),
        ]),
      );
      expect(there[0]!['is'], 'absent');
      expect(there[1], {'i': 1, 'is': 'unknown', 'why': 'path'});
    });

    test('a folder that cannot be read cannot be told', () async {
      put('Trip/Coast.mov', [1, 2, 3]);
      Process.runSync('chmod', ['000', '${dest.path}/Trip']);
      addTearDown(() => Process.runSync('chmod', ['755', '${dest.path}/Trip']));
      final there = byPlace(
        await presence([
          item(0, 'Coast.mov', 3, folder: 'Trip'),
          item(1, 'Other.mov', 3, folder: 'Trip'),
        ]),
      );
      expect(there[0], {'i': 0, 'is': 'unknown', 'why': 'access'});
      expect(there[1], {'i': 1, 'is': 'unknown', 'why': 'access'});
    }, skip: Platform.isWindows ? 'no chmod' : null);

    test('a file that cannot be read cannot be compared', () async {
      put('Coast.mov', [1, 2, 3]);
      Process.runSync('chmod', ['000', '${dest.path}/Coast.mov']);
      final answers = await compare([
        same(0, 'Coast.mov', [1, 2, 3]),
      ]);
      expect(answers[0], {'i': 0, 'is': 'unknown', 'why': 'access'});
    }, skip: Platform.isWindows ? 'no chmod' : null);

    test('a file that changes while it is read cannot be told', () async {
      await restart(
        () => start(
          hasher: (file, {cancelled, onProgress}) => throw const FileChanged(),
        ),
      );
      put('Coast.mov', [1, 2, 3]);
      final answers = await compare([
        same(0, 'Coast.mov', [1, 2, 3]),
      ]);
      expect(answers[0], {'i': 0, 'is': 'unknown', 'why': 'unstable'});
    });

    test('a long list goes in several requests, each with the same place; '
        'one that is too long is refused', () async {
      put('f3', [1]);
      final first = await presence([
        for (var i = 0; i < 500; i++) item(i, 'f$i', 1),
      ]);
      final second = await presence([
        for (var i = 500; i < 700; i++) item(i, 'f$i', 1),
      ]);
      expect((first['items'] as List), hasLength(500));
      expect(byPlace(first)[3]!['is'], 'same');
      expect(byPlace(first)[4]!['is'], 'absent');
      expect(byPlace(second).keys.first, 500);
      expect(second['place'], first['place']);
      final (status, _) = await wire.post('/check', {
        'check': check,
        'items': [for (var i = 0; i < 501; i++) item(i, 'f$i', 1)],
      });
      expect(status, 400);
      final (big, _) = await wire.post('/check', {
        'check': check,
        'items': [item(0, 'x' * 1000, 1)],
        'padding': 'x' * (256 * 1024),
      });
      expect(big, 400);
    });

    test('the place is another once the receiving folder is', () async {
      final before = await place();
      expect(await place(), before);
      dest = Directory('${tmp.path}/elsewhere')..createSync();
      expect(await place(), isNot(before));
    });

    test('the log holds no name, folder or digest of what was asked', () async {
      put('Trip/Coast.mov', [1, 2, 3]);
      await presence([item(0, 'Coast.mov', 3, folder: 'Trip')]);
      await compare([
        same(0, 'Coast.mov', [1, 2, 3], folder: 'Trip'),
      ]);
      final all = log.join('\n');
      expect(all, isNot(contains('Coast')));
      expect(all, isNot(contains('Trip')));
      expect(all, isNot(contains(sha256OfBytes([1, 2, 3]))));
    });
  });

  group('reading the files', () {
    test(
      'a file that was read is not read again while it stays as it is',
      () async {
        var hashed = 0;
        await restart(
          () => start(
            hasher: (file, {cancelled, onProgress}) {
              hashed++;
              return sha256OfFile(file);
            },
          ),
        );
        final file = put('Coast.mov', [1, 2, 3]);
        final items = [
          same(0, 'Coast.mov', [1, 2, 3]),
        ];
        expect((await compare(items))[0]!['is'], 'match');
        expect((await compare(items))[0]!['is'], 'match');
        expect(hashed, 1);
        file
          ..writeAsBytesSync([3, 2, 1])
          ..setLastModifiedSync(DateTime(2030));
        expect((await compare(items))[0]!['is'], 'differs');
        expect(hashed, 2);
      },
    );

    test('a long read answers "wait" meanwhile, and ends when the sender '
        'ends its check', () async {
      final started = Completer<void>();
      var stopped = false;
      await restart(
        () => start(
          checkHold: const Duration(milliseconds: 100),
          hasher: (file, {cancelled, onProgress}) async {
            started.complete();
            while (!(cancelled?.call() ?? false)) {
              await Future<void>.delayed(const Duration(milliseconds: 10));
            }
            stopped = true;
            throw const HashCancelled();
          },
        ),
      );
      put('Coast.mov', [1, 2, 3]);
      final (_, json) = await wire.post('/check/same', {
        'check': check,
        'items': [
          same(0, 'Coast.mov', [1, 2, 3]),
        ],
      });
      await started.future;
      expect(byPlace(json!)[0]!['is'], 'wait');
      expect(stopped, isFalse);
      final (status, _) = await wire.post('/check/$check/done', const {});
      expect(status, 200);
      await eventually(() => stopped);
    });

    test('a read nobody asks about any more ends by itself', () async {
      var stopped = false;
      await restart(
        () => start(
          checkHold: const Duration(milliseconds: 50),
          checkIdle: const Duration(milliseconds: 200),
          hasher: (file, {cancelled, onProgress}) async {
            while (!(cancelled?.call() ?? false)) {
              await Future<void>.delayed(const Duration(milliseconds: 10));
            }
            stopped = true;
            throw const HashCancelled();
          },
        ),
      );
      put('Coast.mov', [1, 2, 3]);
      await wire.post('/check/same', {
        'check': check,
        'items': [
          same(0, 'Coast.mov', [1, 2, 3]),
        ],
      });
      await eventually(() => stopped, timeout: const Duration(seconds: 5));
    });

    test('no more than two files are read at once, and a sender that asks '
        'for more than may wait is told "busy"', () async {
      var reading = 0;
      var most = 0;
      final go = Completer<void>();
      await restart(
        () => start(
          checkHold: const Duration(milliseconds: 100),
          maxCheckJobs: 4,
          hasher: (file, {cancelled, onProgress}) async {
            reading++;
            if (reading > most) most = reading;
            await go.future;
            reading--;
            return sha256OfFile(file);
          },
        ),
      );
      final items = [
        for (var i = 0; i < 6; i++) same(i, 'f$i.bin', [i]),
      ];
      for (var i = 0; i < 6; i++) {
        put('f$i.bin', [i]);
      }
      final (_, json) = await wire.post('/check/same', {
        'check': check,
        'items': items,
      });
      final first = byPlace(json!);
      expect([
        for (var i = 0; i < 4; i++) first[i]!['is'],
      ], everyElement('wait'));
      expect(first[4], {'i': 4, 'is': 'unknown', 'why': 'busy'});
      expect(first[5], {'i': 5, 'is': 'unknown', 'why': 'busy'});
      expect(most, 2);
      go.complete();
      final answers = await compare(items.sublist(0, 4));
      expect(answers.values.map((a) => a['is']), everyElement('match'));
      expect(most, 2);
      // With those read, there is room for the others.
      final rest = await compare(items.sublist(4));
      expect(rest.values.map((a) => a['is']), everyElement('match'));
    });

    test('a comparison that is no comparison is refused', () async {
      for (final body in <Object>[
        {'items': <Object>[]},
        {'check': check, 'items': 'x'},
        {
          'check': check,
          'items': [item(0, 'a', 1)],
        },
        {
          'check': check,
          'items': [
            for (var i = 0; i < 101; i++) same(i, 'a$i', [1]),
          ],
        },
      ]) {
        final (status, _) = await wire.post('/check/same', body);
        expect(status, 400, reason: '$body');
      }
    });
  });

  group('saving a request that was checked', () {
    /// Uploads [bytes] as [name] in [folder] of the request [id].
    String? savedAs;
    Future<int> upload(
      String id,
      String name,
      List<int> bytes, {
      String? folder,
      int? file,
    }) async {
      savedAs = null;
      return (await wire.send(
        'PUT',
        '/upload/${Uri.encodeComponent(name)}',
        bytes,
        offerId: id,
        file: file?.toString(),
        folder: folder == null ? null : Uri.encodeComponent(folder),
        onHeaders: (headers) {
          final said = headers.value('x-saved-as');
          savedAs = said == null ? null : Uri.decodeComponent(said);
        },
      )).$1;
    }

    test(
      'a folder goes into the folder of that name: a new file is added, '
      'another version gets a numbered name inside, nothing is replaced',
      () async {
        put('Trip/Day 1/Beach.jpg', [1, 1]);
        put('Trip/Coast.mov', [7, 7, 7]);
        final reply = await offer(
          {'Beach.jpg': 3, 'Trail.jpg': 2},
          folders: {'Beach.jpg': 'Trip/Day 1', 'Trail.jpg': 'Trip/Day 2'},
          skipped: 1,
        );
        expect(reply['state'], 'accepted');
        final id = reply['id'] as String;
        expect(
          await upload(id, 'Beach.jpg', [9, 9, 9], folder: 'Trip/Day 1'),
          200,
        );
        expect(
          await upload(id, 'Trail.jpg', [4, 4], folder: 'Trip/Day 2'),
          200,
        );
        await wire.done(id);
        expect(tree(), [
          'Trip/Coast.mov',
          'Trip/Day 1/Beach (2).jpg',
          'Trip/Day 1/Beach.jpg',
          'Trip/Day 2/Trail.jpg',
        ]);
        expect(File('${dest.path}/Trip/Day 1/Beach.jpg').readAsBytesSync(), [
          1,
          1,
        ]);
        expect(File('${dest.path}/Trip/Coast.mov').readAsBytesSync(), [
          7,
          7,
          7,
        ]);
        final finished = events.whereType<BatchFinished>().single;
        expect(finished.names, [
          'Trip/Day 1/Beach (2).jpg',
          'Trip/Day 2/Trail.jpg',
        ]);
      },
    );

    test('a file that appeared at a new path since the check is not '
        'replaced: the new one gets a numbered name', () async {
      Directory('${dest.path}/Trip').createSync();
      final reply = await offer(
        {'Guide.pdf': 2},
        folders: {'Guide.pdf': 'Trip'},
      );
      put('Trip/Guide.pdf', [5]);
      expect(
        await upload(reply['id'] as String, 'Guide.pdf', [
          6,
          6,
        ], folder: 'Trip'),
        200,
      );
      expect(tree(), ['Trip/Guide (2).pdf', 'Trip/Guide.pdf']);
      expect(File('${dest.path}/Trip/Guide.pdf').readAsBytesSync(), [5]);
    });

    test('a sender that did not check still gets a new folder beside the '
        'one that is there', () async {
      put('Trip/Coast.mov', [7]);
      final reply = await offer(
        {'Coast.mov': 1},
        folders: {'Coast.mov': 'Trip'},
        plan: false,
      );
      expect(
        await upload(reply['id'] as String, 'Coast.mov', [7], folder: 'Trip'),
        200,
      );
      expect(tree(), ['Trip (2)/Coast.mov', 'Trip/Coast.mov']);
    });

    test('a file where the folder would be: the checked folder gets a name '
        'of its own, and the file stays', () async {
      put('Trip', [1]);
      final reply = await offer(
        {'Coast.mov': 1},
        folders: {'Coast.mov': 'Trip'},
      );
      expect(
        await upload(reply['id'] as String, 'Coast.mov', [7], folder: 'Trip'),
        200,
      );
      expect(tree(), ['Trip', 'Trip (2)/Coast.mov']);
    });

    test('nothing is written through a link inside the folder', () async {
      final outside = Directory('${tmp.path}/outside')..createSync();
      Directory('${dest.path}/Trip').createSync();
      Link('${dest.path}/Trip/Day 1').createSync(outside.path);
      final reply = await offer(
        {'Beach.jpg': 1},
        folders: {'Beach.jpg': 'Trip/Day 1'},
      );
      expect(
        await upload(reply['id'] as String, 'Beach.jpg', [
          7,
        ], folder: 'Trip/Day 1'),
        isNot(200),
      );
      expect(outside.listSync(), isEmpty);
    }, skip: Platform.isWindows ? 'links need rights on Windows' : null);

    test('a plan made for another receiving folder is not taken: "stale", '
        'and nobody is asked', () async {
      final reply = await offer({'a.txt': 1}, at: 'another-place');
      expect(reply['state'], 'stale');
      expect(reply['id'], isNull);
      expect(asked, isEmpty);
    });

    test('the question is handed the plan: what is new, what is a copy '
        'and what is skipped', () async {
      put('Coast.mov', [1, 2, 3]);
      final reply = await offer(
        {'Trail.jpg': 2, 'Coast.mov': 3},
        copies: {'Coast.mov'},
        skipped: 4,
        skippedBytes: 400,
      );
      expect(reply['state'], 'accepted');
      final offered = asked.single;
      expect(offered.plan!.skipped, 4);
      expect(offered.plan!.skippedBytes, 400);
      expect(offered.plan!.copies, 1);
      expect(offered.plan!.copyBytes, 3);
      expect(offered.count, 2);
      expect(offered.files.map((f) => f.copy), [false, true]);
    });

    test('a copy the user asked for is uploaded and saved beside the '
        'original under the next free number, inside the folder that is '
        'there; the answer says the name', () async {
      final original = put('Trip/Coast.mov', [1, 2, 3])
        ..setLastModifiedSync(DateTime(2024, 5, 6));
      put('Beach.jpg', [1]);
      put('Beach (2).jpg', [2]);
      final reply = await offer(
        {'Coast.mov': 3, 'Beach.jpg': 1, 'Trail.jpg': 1},
        folders: {'Coast.mov': 'Trip', 'Trail.jpg': 'Trip'},
        copies: {'Coast.mov', 'Beach.jpg'},
      );
      final id = reply['id'] as String;
      expect(
        await upload(id, 'Coast.mov', [1, 2, 3], folder: 'Trip', file: 0),
        200,
      );
      expect(savedAs, 'Trip/Coast (2).mov');
      expect(await upload(id, 'Beach.jpg', [1], file: 1), 200);
      expect(savedAs, 'Beach (3).jpg');
      expect(await upload(id, 'Trail.jpg', [5], folder: 'Trip', file: 2), 200);
      expect(savedAs, 'Trip/Trail.jpg');
      await wire.done(id);
      expect(tree(), [
        'Beach (2).jpg',
        'Beach (3).jpg',
        'Beach.jpg',
        'Trip/Coast (2).mov',
        'Trip/Coast.mov',
        'Trip/Trail.jpg',
      ]);
      expect(original.readAsBytesSync(), [1, 2, 3]);
      expect(original.lastModifiedSync(), DateTime(2024, 5, 6));
      expect(File('${dest.path}/Beach (2).jpg').readAsBytesSync(), [2]);
      expect(events.whereType<FileSaved>().map((e) => e.name), [
        'Coast (2).mov',
        'Beach (3).jpg',
        'Trail.jpg',
      ]);
    });

    test('two files of one name that arrive at once in a folder that is '
        'there never take one name', () async {
      put('Trip/Coast.mov', [1, 2, 3]);
      final reply = await offer(
        {'Coast.mov': 2, 'coast.mov': 3},
        folders: {'Coast.mov': 'Trip', 'coast.mov': 'Trip'},
      );
      final id = reply['id'] as String;
      final results = await Future.wait([
        wire.send(
          'PUT',
          '/upload/Coast.mov',
          [8, 8],
          offerId: id,
          folder: 'Trip',
          file: '0',
        ),
        wire.send(
          'PUT',
          '/upload/Coast.mov',
          [9, 9, 9],
          offerId: id,
          folder: 'Trip',
          file: '1',
        ),
      ]);
      expect(results.map((r) => r.$1), [200, 200]);
      expect(tree(), [
        'Trip/Coast (2).mov',
        'Trip/Coast (3).mov',
        'Trip/Coast.mov',
      ]);
      expect(File('${dest.path}/Trip/Coast.mov').readAsBytesSync(), [1, 2, 3]);
      expect(
        {
          for (final name in ['Coast (2).mov', 'Coast (3).mov'])
            File('${dest.path}/Trip/$name').readAsBytesSync().length,
        },
        {2, 3},
      );
    });

    test('declined, nothing changes', () async {
      put('Trip/Coast.mov', [1, 2, 3]);
      decide = (_) => false;
      final reply = await offer(
        {'Coast.mov': 3, 'Trail.jpg': 1},
        folders: {'Coast.mov': 'Trip', 'Trail.jpg': 'Trip'},
        copies: {'Coast.mov'},
      );
      expect(reply['state'], 'declined');
      final id = '${reply['id']}';
      expect(await upload(id, 'Coast.mov', [1, 2, 3], folder: 'Trip'), 409);
      expect(await upload(id, 'Trail.jpg', [1], folder: 'Trip'), 409);
      expect(tree(), ['Trip/Coast.mov']);
    });

    test('a request for no file is none, with a plan or without', () async {
      expect((await wire.offer(0, 0)).$1, 400);
      final (status, _) = await wire.offer(
        0,
        0,
        more: {
          'plan': {'place': await place(), 'skipped': 8},
        },
      );
      expect(status, 400);
    });

    test('a plan that is none is passed by: the request is one from '
        'before', () async {
      put('Trip/Coast.mov', [7]);
      final (_, json) = await wire.offer(
        1,
        1,
        files: [
          {'name': 'Coast.mov', 'bytes': 1, 'folder': 'Trip'},
        ],
        more: {'plan': 'yes'},
      );
      expect(json!['state'], 'accepted');
      expect(asked.single.plan, isNull);
      expect(
        await upload(json['id'] as String, 'Coast.mov', [7], folder: 'Trip'),
        200,
      );
      expect(tree(), ['Trip (2)/Coast.mov', 'Trip/Coast.mov']);
    });

    test('a sender from before, end to end: no plan, no check, the folder '
        'under a name nothing has', () async {
      put('Trip/Coast.mov', [1]);
      final (_, json) = await wire.offer(
        2,
        3,
        files: [
          {'name': 'Coast.mov', 'bytes': 1},
          {'name': 'Lake.jpg', 'bytes': 2},
        ],
      );
      final id = json!['id'] as String;
      expect(asked.single.plan, isNull);
      expect(await upload(id, 'Coast.mov', [1], folder: 'Trip', file: 0), 200);
      expect(await upload(id, 'Lake.jpg', [2, 2], file: 1), 200);
      await wire.done(id);
      expect(tree(), ['Lake.jpg', 'Trip (2)/Coast.mov', 'Trip/Coast.mov']);
      expect(events.whereType<BatchFinished>().single.names, [
        'Trip (2)/Coast.mov',
        'Lake.jpg',
      ]);
    });
  });
}
