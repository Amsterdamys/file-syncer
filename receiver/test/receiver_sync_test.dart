import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:test/test.dart';

import 'helpers.dart';

/// Auto-sync folders on the receiving side: the question and its
/// answers, requests that are taken without asking only for an allowed
/// rule, saving into the rule's folder, the book of what was delivered,
/// and that everything sent by hand goes on as before.
void main() {
  late Directory tmp;
  late Directory dest;
  late Receiver receiver;
  late List<ReceiverEvent> events;
  late List<SyncEvent> syncEvents;
  late List<Offer> asked;
  late List<String> log;
  late Wire wire;
  late MemorySyncBook book;
  late FutureOr<bool> Function(Offer offer) decide;

  const rule = '00000000000000c1';
  const pixel = {'id': 'p1', 'name': 'Pixel 8'};
  const ipad = {'id': 'i1', 'name': 'iPad'};
  const check = '00000000000000aa';

  Future<Receiver> start({SyncBook? syncBook, bool noBook = false}) async {
    final r = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: () => dest,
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
      checkHold: const Duration(milliseconds: 600),
      syncBook: noBook ? null : syncBook ?? book,
    );
    r.events.listen(events.add);
    r.syncEvents.listen(syncEvents.add);
    return r;
  }

  Future<void> restart(Future<Receiver> Function() make) async {
    await receiver.close();
    receiver = await make();
    wire = Wire(receiver.port);
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('receiver_sync_test');
    dest = Directory('${tmp.path}/in')..createSync();
    events = [];
    syncEvents = [];
    asked = [];
    log = [];
    book = MemorySyncBook();
    decide = (_) => true;
    receiver = await start();
    wire = Wire(receiver.port);
  });

  tearDown(() async {
    await receiver.close();
    tmp.deleteSync(recursive: true);
  });

  /// Every file under [dir], as paths from it, sorted.
  List<String> filesIn(Directory dir) {
    if (!dir.existsSync()) return [];
    return [
      for (final e in dir.listSync(recursive: true, followLinks: false))
        if (e is! Directory) e.path.substring(dir.path.length + 1),
    ]..sort();
  }

  Future<Map<String, dynamic>> ask({
    String scope = 'new',
    bool again = false,
    int count = 3,
    int bytes = 30,
    Object from = pixel,
    String to = 'mac1',
    String folder = 'Screenshots',
    String id = rule,
  }) async {
    final (status, body) = await wire.post('/sync/ask', {
      'from': from,
      'to': to,
      'rule': id,
      'folder': folder,
      'scope': scope,
      'count': count,
      'bytes': bytes,
      if (again) 'again': true,
    });
    expect(status, 200);
    return body!;
  }

  /// Asks, and the user allows.
  Future<void> allowed({String scope = 'new', String? destination}) async {
    await ask(scope: scope);
    book.answer('p1', rule, true, destination: destination);
  }

  Future<Map<String, dynamic>> offer(
    int count,
    int bytes, {
    Object from = pixel,
    String? scope,
    String id = rule,
    Object? files,
  }) async {
    final (status, body) = await wire.offer(
      count,
      bytes,
      from: from,
      files: files,
      more: {'sync': id, 'scope': ?scope},
    );
    expect(status, 200);
    return body!;
  }

  /// Uploads one file of the request [id]; the answer's status, body and
  /// `x-saved-as`.
  Future<(int, String, String?)> put(
    String id,
    String name,
    List<int> bytes, {
    String? delivery,
    String? folder,
  }) async {
    String? savedAs;
    final (status, body) = await wire.send(
      'PUT',
      '/upload/${Uri.encodeComponent(name)}',
      bytes,
      offerId: id,
      folder: folder == null ? null : Uri.encodeComponent(folder),
      headers: {'x-sync-file': ?delivery},
      onHeaders: (headers) {
        final value = headers.value('x-saved-as');
        savedAs = value == null ? null : Uri.decodeComponent(value);
      },
    );
    return (status, body, savedAs);
  }

  /// One whole batch of one file; what the upload answered.
  Future<(int, String, String?)> deliver(
    String name,
    List<int> bytes, {
    required String delivery,
    String? folder,
  }) async {
    final accepted = await offer(1, bytes.length);
    expect(accepted['state'], 'accepted');
    final id = accepted['id'] as String;
    final answer = await put(
      id,
      name,
      bytes,
      delivery: delivery,
      folder: folder,
    );
    await wire.done(id);
    return answer;
  }

  Directory screenshots() => Directory('${dest.path}/Screenshots');

  group('what a device says it can do', () {
    test('a device that keeps rules says so when asked who it is', () async {
      final (_, text) = await wire.send('GET', '/who', const [], token: null);
      final who = jsonDecode(text) as Map<String, dynamic>;
      expect(who['sync'], true);
    });

    test('a device without a book says nothing, and has none of the '
        'routes', () async {
      await restart(() => start(noBook: true));
      final (_, text) = await wire.send('GET', '/who', const []);
      expect((jsonDecode(text) as Map).containsKey('sync'), isFalse);
      for (final path in [
        '/sync/ask',
        '/sync/$rule/end',
        '/sync/$rule/known',
      ]) {
        final (status, _) = await wire.post(path, {'from': pixel});
        expect(status, 404, reason: path);
      }
    });

    test('a device without a book never takes a request of a rule for one '
        'sent by hand', () async {
      await restart(() => start(noBook: true));
      final answer = await offer(1, 3);
      expect(answer['state'], 'unapproved');
      expect(answer['why'], 'never');
      expect(asked, isEmpty);
    });
  });

  group('the question', () {
    test('a first question is put to the user, with the folder, the scope, '
        'how much, and who asks', () async {
      final answer = await ask(scope: 'all', count: 42, bytes: 86000000);
      expect(answer['state'], 'asking');
      expect(answer['who'], {'id': 'mac1', 'name': 'MacBook Pro'});
      await eventually(() => syncEvents.isNotEmpty);
      final event = syncEvents.single as SyncAsked;
      expect(event.fresh, isTrue);
      expect(event.record.sender, const Peer(id: 'p1', name: 'Pixel 8'));
      expect(event.record.rule, rule);
      expect(event.record.folder, 'Screenshots');
      expect(event.record.askedScope, SyncScope.all);
      expect(event.record.count, 42);
      expect(event.record.bytes, 86000000);
      expect(book.rule('p1', rule)!.state, SyncState.asking);
      // The user sent nothing by hand: the question of a send is not it.
      expect(asked, isEmpty);
    });

    test('asking again says how it stands, and asks nobody again', () async {
      await ask();
      expect((await ask())['state'], 'asking');
      expect((await ask())['state'], 'asking');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(syncEvents, hasLength(1));
    });

    test('an open question that says something else now is shown as it is '
        'now, and is no new question', () async {
      await ask(count: 3);
      await ask(count: 5, bytes: 50);
      await eventually(() => syncEvents.length == 2);
      final event = syncEvents.last as SyncAsked;
      expect(event.fresh, isFalse);
      expect(event.record.count, 5);
    });

    test('once allowed, the answer says for what', () async {
      await allowed();
      final answer = await ask();
      expect(answer['state'], 'allowed');
      expect(answer['scope'], 'new');
      expect(answer.containsKey('wider'), isFalse);
    });

    test('after a "no" the user is not asked again', () async {
      await ask();
      book.answer('p1', rule, false);
      expect((await ask())['state'], 'declined');
      expect((await ask())['state'], 'declined');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(syncEvents, hasLength(1));
    });

    test('after a "no" the user is asked again when the sender\'s user '
        'asked once more by hand', () async {
      await ask();
      book.answer('p1', rule, false);
      expect((await ask(again: true))['state'], 'asking');
      await eventually(() => syncEvents.length == 2);
      expect((syncEvents.last as SyncAsked).fresh, isTrue);
      // "again" is one question, not one at every try.
      expect((await ask(again: true))['state'], 'asking');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(syncEvents, hasLength(2));
    });

    test('a rule that was stopped here says so, and is asked about again '
        'only by hand', () async {
      await allowed();
      book.stop('p1', rule);
      expect((await ask())['state'], 'stopped');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(syncEvents, hasLength(1));
      expect((await ask(again: true))['state'], 'asking');
    });

    test('each sender has its own permission', () async {
      await allowed();
      final answer = await ask(from: ipad);
      expect(answer['state'], 'asking');
      expect((await offer(1, 3, from: ipad))['state'], 'unapproved');
    });

    test('a question for another device is not this one\'s', () async {
      final answer = await ask(to: 'another');
      expect(answer['state'], 'other');
      expect(book.rule('p1', rule), isNull);
      expect(syncEvents, isEmpty);
    });

    test(
      'what is no question is refused, and one without the key too',
      () async {
        final (bad, _) = await wire.post('/sync/ask', {'from': pixel});
        expect(bad, 400);
        final (path, _) = await wire.post('/sync/ask', {
          'from': pixel,
          'to': 'mac1',
          'rule': rule,
          'folder': '../Screenshots',
          'scope': 'new',
          'count': 0,
          'bytes': 0,
        });
        expect(path, 400);
        final (noKey, _) = await wire.post('/sync/ask', {}, token: 'wrong');
        expect(noKey, 401);
        expect(syncEvents, isEmpty);
      },
    );
  });

  group('the earlier files, asked for later', () {
    setUp(() => allowed());

    test('open a new question while new files stay allowed', () async {
      final answer = await ask(scope: 'all', count: 42, bytes: 860);
      expect(answer['state'], 'allowed');
      expect(answer['scope'], 'new');
      expect(answer['wider'], 'asking');
      await eventually(() => syncEvents.length == 2);
      final event = syncEvents.last as SyncAsked;
      expect(event.fresh, isTrue);
      expect(event.record.askedScope, SyncScope.all);
      expect(event.record.count, 42);
      expect((await offer(1, 3))['state'], 'accepted');
      expect((await offer(1, 3, scope: 'all'))['why'], 'scope');
    });

    test('a "no" to them leaves new files allowed, and is not asked '
        'again', () async {
      await ask(scope: 'all');
      book.answer('p1', rule, false);
      final answer = await ask(scope: 'all');
      expect(answer['state'], 'allowed');
      expect(answer['scope'], 'new');
      expect(answer['wider'], 'declined');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(syncEvents, hasLength(2));
      expect((await offer(1, 3))['state'], 'accepted');
      expect((await ask(scope: 'all', again: true))['wider'], 'asking');
    });

    test('a "yes" allows them', () async {
      await ask(scope: 'all');
      book.answer('p1', rule, true);
      final answer = await ask(scope: 'all');
      expect(answer['state'], 'allowed');
      expect(answer['scope'], 'all');
      expect(answer.containsKey('wider'), isFalse);
      expect((await offer(1, 3, scope: 'all'))['state'], 'accepted');
      // Who has all has the new ones.
      expect((await ask())['scope'], 'all');
    });
  });

  group('a request of a rule that is not allowed', () {
    Future<void> refused(String why, {String? scope}) async {
      decide = (_) => true;
      final answer = await offer(1, 3, scope: scope);
      expect(answer['state'], 'unapproved');
      expect(answer['why'], why);
      expect(answer.containsKey('id'), isFalse);
      expect(asked, isEmpty, reason: 'the user must not be asked');
      expect(filesIn(dest), isEmpty);
    }

    test('nobody was asked', () => refused('never'));

    test('the user is still being asked', () async {
      await ask();
      await refused('asking');
    });

    test('the user said no', () async {
      await ask();
      book.answer('p1', rule, false);
      await refused('declined');
    });

    test('the user stopped receiving', () async {
      await allowed();
      book.stop('p1', rule);
      await refused('stopped');
    });

    test(
      'only new files are allowed, and it brings the earlier ones',
      () async {
        await allowed();
        await refused('scope', scope: 'all');
      },
    );

    test('an upload for it writes nothing', () async {
      await offer(1, 3);
      final (status, _, _) = await put('0000', 'a.png', [
        1,
        2,
        3,
      ], delivery: 'd1');
      expect(status, 409);
      expect(filesIn(dest), isEmpty);
    });

    test('a request with a rule that is none, or with a text, is no '
        'request', () async {
      await allowed();
      final (bad, _) = await wire.offer(1, 3, from: pixel, more: {'sync': 'x'});
      expect(bad, 400);
      final (text, _) = await wire.offer(
        1,
        3,
        from: pixel,
        kind: 'text',
        more: {'sync': rule},
      );
      expect(text, 400);
      final (scope, _) = await wire.offer(
        1,
        3,
        from: pixel,
        more: {'sync': rule, 'scope': 'everything'},
      );
      expect(scope, 400);
    });
  });

  group('a request of an allowed rule', () {
    test(
      'is taken at once, also when the user wants to be asked first',
      () async {
        await allowed();
        decide = (_) => false;
        final answer = await offer(1, 3);
        expect(answer['state'], 'accepted');
        expect(answer['atOnce'], kUploadsAtOnce);
        expect(asked, isEmpty);
        final (status, body, savedAs) = await put(
          answer['id'] as String,
          'a.png',
          [1, 2, 3],
          delivery: 'd1',
        );
        expect((status, body), (200, 'saved'));
        expect(savedAs, 'a.png');
        expect(filesIn(dest), ['Screenshots/a.png']);
      },
    );

    test('keeps the folders of its files under the folder of the rule, '
        'and adds the source folder\'s name only once', () async {
      await allowed();
      final (_, _, savedAs) = await deliver(
        'b.png',
        [1],
        delivery: 'd1',
        folder: 'Trip/Day 1',
      );
      expect(savedAs, 'Trip/Day 1/b.png');
      expect(filesIn(dest), ['Screenshots/Trip/Day 1/b.png']);
    });

    test(
      'a later batch goes into the same folders: no numbered folder',
      () async {
        await allowed();
        await deliver('a.png', [1], delivery: 'd1', folder: 'Trip');
        await deliver('b.png', [2], delivery: 'd2', folder: 'Trip');
        await deliver('c.png', [3], delivery: 'd3');
        expect(filesIn(dest), [
          'Screenshots/Trip/a.png',
          'Screenshots/Trip/b.png',
          'Screenshots/c.png',
        ]);
      },
    );

    test('is saved into the folder the user chose', () async {
      final chosen = Directory('${tmp.path}/Pictures/From phone');
      await allowed(destination: chosen.path);
      await deliver('a.png', [1], delivery: 'd1', folder: 'Trip');
      expect(filesIn(chosen), ['Trip/a.png']);
      expect(filesIn(dest), isEmpty);
    });

    test('a folder chosen later is for what is saved from then on', () async {
      await allowed();
      await deliver('a.png', [1], delivery: 'd1');
      final later = Directory('${tmp.path}/later');
      book.save(book.rule('p1', rule)!.movedTo(later.path));
      await deliver('b.png', [2], delivery: 'd2');
      expect(filesIn(dest), ['Screenshots/a.png']);
      expect(filesIn(later), ['b.png']);
    });

    test('a file of the same name with other contents is kept beside the '
        'first', () async {
      await allowed();
      await deliver('a.png', [1], delivery: 'd1');
      final (_, _, savedAs) = await deliver('a.png', [2, 2], delivery: 'd2');
      expect(savedAs, 'a (2).png');
      expect(filesIn(dest), ['Screenshots/a (2).png', 'Screenshots/a.png']);
      expect(File('${screenshots().path}/a.png').readAsBytesSync(), [1]);
    });

    test('a folder that cannot be one here is refused, and nothing is '
        'written anywhere', () async {
      await allowed();
      final id = (await offer(3, 3))['id'] as String;
      for (final folder in ['../outside', 'Trip/../..', '.hidden', '/abs']) {
        final (status, _, _) = await put(
          id,
          'a.png',
          [1],
          delivery: 'd1',
          folder: folder,
        );
        expect(status, 400, reason: folder);
      }
      final (name, _, _) = await put(id, '../a.png', [1], delivery: 'd1');
      expect(name, 400);
      expect(filesIn(tmp), isEmpty);
    });

    test('nothing is written through a link or over a file that stands '
        'where a folder would be', () async {
      await allowed();
      final outside = Directory('${tmp.path}/outside')..createSync();
      screenshots().createSync();
      Link('${screenshots().path}/Trip').createSync(outside.path);
      File('${screenshots().path}/Notes').writeAsStringSync('mine');
      final id = (await offer(2, 2))['id'] as String;
      final (link, _, _) = await put(
        id,
        'a.png',
        [1],
        delivery: 'd1',
        folder: 'Trip',
      );
      final (file, _, _) = await put(
        id,
        'a.png',
        [1],
        delivery: 'd2',
        folder: 'Notes/x',
      );
      expect((link, file), (409, 409));
      expect(filesIn(outside), isEmpty);
      expect(File('${screenshots().path}/Notes').readAsStringSync(), 'mine');
    });

    test('an upload that does not name its delivery is refused', () async {
      await allowed();
      final id = (await offer(1, 1))['id'] as String;
      final (none, _, _) = await put(id, 'a.png', [1]);
      final (bad, _, _) = await put(id, 'a.png', [1], delivery: 'a/b');
      expect((none, bad), (400, 400));
      expect(filesIn(dest), isEmpty);
    });

    test('stopped here in the middle of a batch: the next file is not '
        'saved', () async {
      await allowed();
      final id = (await offer(2, 2))['id'] as String;
      await put(id, 'a.png', [1], delivery: 'd1');
      book.stop('p1', rule);
      final (status, _, _) = await put(id, 'b.png', [2], delivery: 'd2');
      expect(status, 409);
      expect(filesIn(dest), ['Screenshots/a.png']);
      final (_, state) = await wire.check(id);
      expect(state!['state'], 'gone');
    });

    test(
      'the app is told when a batch starts and what it left, once',
      () async {
        await allowed();
        final id = (await offer(2, 3))['id'] as String;
        await put(id, 'a.png', [1], delivery: 'd1');
        await put(id, 'b.png', [2, 2], delivery: 'd2', folder: 'Trip');
        await wire.done(id);
        await eventually(
          () => syncEvents.whereType<SyncBatchFinished>().isNotEmpty,
        );
        final started = syncEvents.whereType<SyncBatchStarted>().single;
        expect(started.id, id);
        expect(started.rule, rule);
        expect(started.from.id, 'p1');
        expect((started.count, started.bytes), (2, 3));
        final finished = syncEvents.whereType<SyncBatchFinished>().single;
        expect(finished.id, id);
        expect(finished.rule, rule);
        expect(finished.from.id, 'p1');
        expect(finished.names, ['a.png', 'Trip/b.png']);
        expect(finished.already, 0);
        expect(finished.nothingSaved, isFalse);
        expect(finished.folder.path, screenshots().path);
        final progress = syncEvents.whereType<SyncProgress>().last;
        expect(progress.id, id);
        expect(progress.count, 2);
        // Nothing of it is told as a send by hand.
        expect(events, isEmpty);
        expect(book.savedPaths, [
          '${screenshots().path}/a.png',
          '${screenshots().path}/Trip/b.png',
        ]);
      },
    );

    test(
      'a half file is not left behind when an upload is too short',
      () async {
        await allowed();
        final id = (await offer(1, 5))['id'] as String;
        final socket = await SecureSocket.connect(
          InternetAddress.loopbackIPv4,
          receiver.port,
          onBadCertificate: (_) => true,
        );
        socket.write(
          'PUT /upload/a.png HTTP/1.1\r\nhost: x\r\n'
          'authorization: Bearer t0k\r\nx-offer: $id\r\nx-sync-file: d1\r\n'
          'content-length: 5\r\n\r\nab',
        );
        await socket.flush();
        await eventually(
          () => filesIn(dest).contains('Screenshots/a.png.screensync.part'),
        );
        socket.destroy();
        await eventually(() => filesIn(dest).isEmpty);
        expect(book.delivered('p1', rule, 'd1'), isNull);
      },
    );
  });

  group('the book of what was delivered', () {
    setUp(() => allowed());

    test('a delivery whose answer was lost is answered as saved, and is '
        'not saved twice', () async {
      final first = await deliver('a.png', [1, 2, 3], delivery: 'd1');
      expect(first.$3, 'a.png');
      syncEvents.clear();
      final again = await deliver('a.png', [1, 2, 3], delivery: 'd1');
      expect((again.$1, again.$2, again.$3), (200, 'saved', 'a.png'));
      expect(filesIn(dest), ['Screenshots/a.png']);
      await eventually(
        () => syncEvents.whereType<SyncBatchFinished>().isNotEmpty,
      );
      final finished = syncEvents.whereType<SyncBatchFinished>().single;
      expect(finished.names, isEmpty);
      expect(finished.already, 1);
      expect(finished.nothingSaved, isTrue);
    });

    test('it is answered with the name it really got', () async {
      await deliver('a.png', [1], delivery: 'd1');
      await deliver('a.png', [2, 2], delivery: 'd2');
      final again = await deliver('a.png', [2, 2], delivery: 'd2');
      expect(again.$3, 'a (2).png');
      expect(filesIn(dest), ['Screenshots/a (2).png', 'Screenshots/a.png']);
    });

    test('a delivery the user has deleted since is not made again', () async {
      await deliver('a.png', [1, 2, 3], delivery: 'd1');
      File('${screenshots().path}/a.png').deleteSync();
      final again = await deliver('a.png', [1, 2, 3], delivery: 'd1');
      expect((again.$1, again.$2, again.$3), (200, 'saved', 'a.png'));
      expect(filesIn(dest), isEmpty);
    });

    test('it is known after a new start of the receiver', () async {
      await deliver('a.png', [1], delivery: 'd1');
      await restart(start);
      await deliver('a.png', [1], delivery: 'd1');
      expect(filesIn(dest), ['Screenshots/a.png']);
    });

    test('a file is written down only once it is whole and in place, and '
        'before the sender is answered', () async {
      final id = (await offer(1, 1))['id'] as String;
      expect(book.delivered('p1', rule, 'd1'), isNull);
      await put(id, 'a.png', [1], delivery: 'd1');
      expect(book.delivered('p1', rule, 'd1'), 'a.png');
    });

    test('a book that cannot write: the file is not kept, and the sender '
        'hears that it failed', () async {
      await restart(() => start(syncBook: _FailingBook(book)));
      final id = (await offer(1, 1))['id'] as String;
      final (status, _, _) = await put(id, 'a.png', [1], delivery: 'd1');
      expect(status, 500);
      expect(filesIn(dest), isEmpty);
    });

    test('the sender can ask which deliveries are in the book', () async {
      await deliver('a.png', [1], delivery: 'd1', folder: 'Trip');
      final (status, body) = await wire.post('/sync/$rule/known', {
        'from': pixel,
        'ids': ['d1', 'd9'],
      });
      expect(status, 200);
      expect(body!['state'], 'allowed');
      expect(body['known'], [
        {'id': 'd1', 'as': 'Trip/a.png'},
      ]);
    });

    test('the book says nothing about a rule that is not allowed', () async {
      await deliver('a.png', [1], delivery: 'd1');
      book.stop('p1', rule);
      final (_, stopped) = await wire.post('/sync/$rule/known', {
        'from': pixel,
        'ids': ['d1'],
      });
      expect(stopped!['state'], 'unapproved');
      expect(stopped['why'], 'stopped');
      expect(stopped.containsKey('known'), isFalse);
      final (_, other) = await wire.post('/sync/$rule/known', {
        'from': ipad,
        'ids': ['d1'],
      });
      expect(other!['why'], 'never');
    });
  });

  group('the check for duplicates of a rule', () {
    Map<String, Object?> items({bool sha = false}) => {
      'check': check,
      'items': [
        for (final (i, name) in ['a.png', 'b.png'].indexed)
          {
            'i': i,
            'name': name,
            'bytes': 3,
            if (sha) 'sha256': sha256OfBytes([1, 2, 3]),
          },
      ],
    };
    const mine = {'sync': rule, 'from': pixel};

    setUp(() {
      // a.png is in the folder of the rule, b.png in the receiving folder.
      screenshots().createSync();
      File('${screenshots().path}/a.png').writeAsBytesSync([1, 2, 3]);
      File('${dest.path}/b.png').writeAsBytesSync([1, 2, 3]);
    });

    List<Object?> found(Map<String, dynamic> body) => [
      for (final item in body['items'] as List) (item as Map)['is'],
    ];

    test('looks in the folder of the rule, and nowhere else', () async {
      await allowed();
      final (_, body) = await wire.post('/check', {...items(), ...mine});
      expect(found(body!), ['same', 'absent']);
      final (_, same) = await wire.post('/check/same', {
        ...items(sha: true),
        ...mine,
      });
      expect(found(same!), ['match', 'absent']);
    });

    test('a check without a rule looks in the receiving folder, as '
        'before', () async {
      await allowed();
      final (_, body) = await wire.post('/check', items());
      expect(found(body!), ['absent', 'same']);
    });

    test('says nothing about what is there for a rule that is not '
        'allowed', () async {
      for (final path in ['/check', '/check/same']) {
        final (status, body) = await wire.post(path, {
          ...items(sha: true),
          ...mine,
        });
        expect(status, 200);
        expect(body!['state'], 'unapproved', reason: path);
        expect(body['why'], 'never');
        expect(body.containsKey('items'), isFalse);
      }
      await ask();
      final (_, asking) = await wire.post('/check', {...items(), ...mine});
      expect(asking!['why'], 'asking');
    });

    test('a device without a book never looks in the receiving folder '
        'for a rule', () async {
      await restart(() => start(noBook: true));
      final (_, body) = await wire.post('/check', {...items(), ...mine});
      expect(body!['state'], 'unapproved');
      expect(body.containsKey('items'), isFalse);
    });
  });

  group('requests by hand come first', () {
    setUp(() => allowed());

    test('a request of a rule waits while another device\'s request is '
        'being asked about', () async {
      decide = (_) => Completer<bool>().future;
      final (_, manual) = await wire.offer(1, 3, from: ipad);
      expect(manual!['state'], 'asking');
      expect((await offer(1, 3))['state'], 'busy');
      expect((await wire.check(manual['id'] as String)).$2!['state'], 'asking');
    });

    test('it waits for a request by hand of its own device too', () async {
      final (_, manual) = await wire.offer(2, 6, from: pixel);
      expect(manual!['state'], 'accepted');
      expect((await offer(1, 3))['state'], 'busy');
      expect(
        (await wire.check(manual['id'] as String)).$2!['state'],
        'accepted',
      );
    });

    test('a request by hand takes the place of an open batch of a rule: '
        'what was saved stays, and the app is told', () async {
      final sync = (await offer(2, 2))['id'] as String;
      await put(sync, 'a.png', [1], delivery: 'd1');
      final (_, manual) = await wire.offer(1, 3, from: ipad);
      expect(manual!['state'], 'accepted');
      expect((await wire.check(sync)).$2!['state'], 'gone');
      final (late, _, _) = await put(sync, 'b.png', [2], delivery: 'd2');
      expect(late, 409);
      await eventually(
        () => syncEvents.whereType<SyncBatchFinished>().isNotEmpty,
      );
      expect(syncEvents.whereType<SyncBatchFinished>().single.names, ['a.png']);
      final (status, _) = await wire.send('PUT', '/upload/m.txt', [
        1,
        2,
        3,
      ], offerId: manual['id'] as String);
      expect(status, 200);
      expect(filesIn(dest), ['Screenshots/a.png', 'm.txt']);
    });

    test('a batch of another rule waits for the open one; the same rule '
        'of the same device may begin anew', () async {
      const other = '00000000000000c2';
      await ask(id: other, folder: 'Camera');
      book.answer('p1', other, true);
      final first = (await offer(1, 1))['id'] as String;
      expect((await offer(1, 1, id: other))['state'], 'busy');
      final anew = await offer(1, 1);
      expect(anew['state'], 'accepted');
      expect((await wire.check(first)).$2!['state'], 'gone');
    });
  });

  group('the end of a rule', () {
    test('the sender ends it: the files stay, the app is told, and '
        'nothing more is taken', () async {
      await allowed();
      await deliver('a.png', [1], delivery: 'd1');
      syncEvents.clear();
      final (status, body) = await wire.post('/sync/$rule/end', {
        'from': pixel,
      });
      expect(status, 200);
      expect(body!['state'], 'ended');
      await eventually(() => syncEvents.isNotEmpty);
      final ended = syncEvents.single as SyncEnded;
      expect(ended.record.rule, rule);
      expect(ended.record.sender.id, 'p1');
      expect(book.rule('p1', rule)!.state, SyncState.ended);
      expect(filesIn(dest), ['Screenshots/a.png']);
      final refused = await offer(1, 1);
      expect((refused['state'], refused['why']), ('unapproved', 'ended'));
    });

    test('ending twice, or a rule nobody knows, is the same answer and no '
        'news', () async {
      await allowed();
      await wire.post('/sync/$rule/end', {'from': pixel});
      final (_, again) = await wire.post('/sync/$rule/end', {'from': pixel});
      final (_, unknown) = await wire.post('/sync/00000000000000ff/end', {
        'from': pixel,
      });
      expect((again!['state'], unknown!['state']), ('ended', 'ended'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(syncEvents.whereType<SyncEnded>(), hasLength(1));
    });

    test('an open question is over with it', () async {
      await ask();
      await wire.post('/sync/$rule/end', {'from': pixel});
      expect(book.rule('p1', rule)!.isAsking, isFalse);
    });

    test('it ends an open batch of the rule', () async {
      await allowed();
      final id = (await offer(2, 2))['id'] as String;
      await wire.post('/sync/$rule/end', {'from': pixel});
      expect((await wire.check(id)).$2!['state'], 'gone');
    });

    test('another device cannot end it', () async {
      await allowed();
      await wire.post('/sync/$rule/end', {'from': ipad});
      expect(book.rule('p1', rule)!.state, SyncState.allowed);
    });

    test('a "no" stays a "no" after the sender\'s end', () async {
      await ask();
      book.answer('p1', rule, false);
      await wire.post('/sync/$rule/end', {'from': pixel});
      expect((await ask())['state'], 'declined');
    });

    test('a rule that ended is asked about like a first one, and nothing '
        'of the old permission is left', () async {
      await allowed(scope: 'all');
      await wire.post('/sync/$rule/end', {'from': pixel});
      syncEvents.clear();
      expect((await ask())['state'], 'asking');
      await eventually(() => syncEvents.isNotEmpty);
      expect((syncEvents.single as SyncAsked).fresh, isTrue);
      expect((await offer(1, 1))['why'], 'asking');
    });
  });

  group('what is sent by hand goes on as before', () {
    test('a request without a rule asks as the user set it, and is saved '
        'in the receiving folder', () async {
      await allowed();
      decide = (_) => false;
      final (_, no) = await wire.offer(1, 3, from: pixel);
      expect(no!['state'], 'declined');
      expect(asked, hasLength(1));
      decide = (_) => true;
      final (_, yes) = await wire.offer(1, 3, from: pixel);
      final id = yes!['id'] as String;
      final (status, _) = await wire.send(
        'PUT',
        '/upload/a.png',
        [1, 2, 3],
        offerId: id,
        folder: 'Trip',
      );
      expect(status, 200);
      await wire.done(id);
      expect(filesIn(dest), ['Trip/a.png']);
      await eventually(() => events.whereType<BatchFinished>().isNotEmpty);
      expect(events.whereType<BatchFinished>().single.names, ['Trip/a.png']);
      expect(syncEvents.whereType<SyncBatchFinished>(), isEmpty);
      expect(book.savedPaths, isEmpty);
    });

    test(
      'a file by hand may name a delivery, and nothing is made of it',
      () async {
        final (_, yes) = await wire.offer(2, 6, from: pixel);
        final id = yes!['id'] as String;
        for (var i = 0; i < 2; i++) {
          await wire.send(
            'PUT',
            '/upload/a.png',
            [1, 2, 3],
            offerId: id,
            headers: {'x-sync-file': 'd1'},
          );
        }
        expect(filesIn(dest), ['a (2).png', 'a.png']);
      },
    );
  });

  test(
    'a receiver that closes at the moment a file of a rule has arrived '
    'tells that file too: it is in the book, and never comes again',
    () async {
      await allowed();
      Future<void>? closing;
      receiver.syncEvents.listen((event) {
        if (event is SyncProgress && event.received == event.bytes) {
          closing ??= receiver.close();
        }
      });
      final id = (await offer(1, 10))['id'] as String;
      await put(
        id,
        'a.png',
        List.filled(10, 1),
        delivery: '00000000000000d1',
      ).then((_) {}, onError: (Object _) {});
      expect(closing, isNotNull);
      await closing;
      expect(filesIn(screenshots()), ['a.png']);
      expect(book.delivered('p1', rule, '00000000000000d1'), 'a.png');
      expect(syncEvents.whereType<SyncBatchFinished>().single.names, ['a.png']);
    },
  );
}

/// A book whose disk is full: it reads, and cannot write a delivery.
class _FailingBook implements SyncBook {
  _FailingBook(this._inner);

  final SyncBook _inner;

  @override
  SyncRecord? rule(String sender, String rule) => _inner.rule(sender, rule);

  @override
  void save(SyncRecord record) => _inner.save(record);

  @override
  String? delivered(String sender, String rule, String delivery) =>
      _inner.delivered(sender, rule, delivery);

  @override
  void deliver(
    String sender,
    String rule,
    String delivery,
    String savedAs, {
    required String destination,
  }) => throw const FileSystemException('disk full');
}
