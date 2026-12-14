import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:test/test.dart';

import 'helpers.dart';

const phone = {'id': 'p1', 'name': 'Phone'};
const tablet = {'id': 'p2', 'name': 'Tablet'};

void main() {
  late Directory tmp;
  late Directory dest;
  late Receiver receiver;
  late FutureOr<bool> Function(Offer offer) answer;
  late List<Offer> asked;
  late List<ReceiverEvent> events;
  late Wire wire;
  late Peer me;
  late String token;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('receiver_who_test');
    dest = Directory('${tmp.path}/in');
    answer = (_) => true;
    asked = [];
    events = [];
    me = const Peer(id: 'mac1', name: 'Mac');
    token = 't0k';
    receiver = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: () => dest,
      token: () => token,
      me: () => me,
      decide: (o) {
        asked.add(o);
        return answer(o);
      },
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: (_) {},
    );
    receiver.events.listen(events.add);
    wire = Wire(receiver.port);
  });

  tearDown(() async {
    await receiver.close();
    tmp.deleteSync(recursive: true);
  });

  Future<String> accepted({
    int count = 10,
    String kind = 'files',
    Object from = phone,
  }) async {
    final (_, json) = await wire.offer(
      count,
      1000 * 1000,
      kind: kind,
      from: from,
    );
    expect(json!['state'], 'accepted');
    return json['id'] as String;
  }

  Future<int> put(String name, String content, String id) async =>
      (await wire.send(
        'PUT',
        '/upload/${Uri.encodeComponent(name)}',
        utf8.encode(content),
        offerId: id,
      )).$1;

  String read(String name) => File('${dest.path}/$name').readAsStringSync();

  List<String> saved() =>
      dest.listSync().map((e) => e.uri.pathSegments.last).toList()..sort();

  test('a request without "from" → 400', () async {
    expect((await wire.offer(1, 10, from: null)).$1, 400);
    expect((await wire.offer(1, 10, from: {'id': 'p1'})).$1, 400);
    expect((await wire.offer(1, 10, from: {'id': 'p1', 'name': ''})).$1, 400);
    expect((await wire.offer(1, 10, from: 'p1')).$1, 400);
    expect(asked, isEmpty);
  });

  test('a request with an unknown or missing kind → 400', () async {
    expect((await wire.offer(1, 10, kind: 'folders')).$1, 400);
    expect((await wire.offer(1, 10, kind: null)).$1, 400);
    expect(asked, isEmpty);
  });

  test('a request of the kind "sync", which a device that was not updated '
      'still sends → 400, nobody is asked, nothing is written', () async {
    final (status, json) = await wire.offer(1, 10, kind: 'sync');
    expect(status, 400);
    expect(json, isNull);
    expect(asked, isEmpty);
    expect(events, isEmpty);
    expect(dest.existsSync(), isFalse);
  });

  test('a "to" that isn\'t text → 400', () async {
    expect((await wire.offer(1, 10, to: 7)).$1, 400);
  });

  test('the request handed to decide says who asks and what kind', () async {
    await wire.offer(3, 4200000, kind: 'text', from: tablet);
    expect(asked.single.from, const Peer(id: 'p2', name: 'Tablet'));
    expect(asked.single.kind, OfferKind.text);
    expect((asked.single.count, asked.single.bytes), (3, 4200000));
  });

  group('the folders of the files a request lists', () {
    test('are handed to decide with the files', () async {
      await wire.offer(
        3,
        60,
        files: [
          {'name': 'a.jpg', 'bytes': 10, 'folder': 'Trip/Day 1'},
          {'name': 'a.jpg', 'bytes': 20, 'folder': 'Trip/Day 2'},
          {'name': 'notes.txt', 'bytes': 30},
        ],
      );
      expect(
        [for (final f in asked.single.files) (f.folder, f.name, f.bytes)],
        [
          ('Trip/Day 1', 'a.jpg', 10),
          ('Trip/Day 2', 'a.jpg', 20),
          (null, 'notes.txt', 30),
        ],
      );
    });

    test('a request from before folders lists plain names', () async {
      await wire.offer(
        2,
        30,
        files: [
          {'name': 'a.jpg', 'bytes': 10},
          {'name': 'b.mp4', 'bytes': 20},
        ],
      );
      expect([for (final f in asked.single.files) f.name], ['a.jpg', 'b.mp4']);
      expect([for (final f in asked.single.files) f.folder], [null, null]);
    });

    test('a folder that could not be a folder here is not shown as one: '
        'the file is listed by its name alone, and the request is '
        'taken', () async {
      final deep = List.filled(kMaxFolderDepth + 1, 'd').join('/');
      final bad = ['../up', '.hidden/x', 'a//b', '/root', r'a\b/c', deep, 7];
      final (status, _) = await wire.offer(
        bad.length + 1,
        (bad.length + 1) * 10,
        files: [
          for (final folder in bad)
            {'name': 'a.jpg', 'bytes': 10, 'folder': folder},
          {
            'name': 'ok.jpg',
            'bytes': 10,
            'folder': List.filled(kMaxFolderDepth, 'd').join('/'),
          },
        ],
      );
      expect(status, 200);
      final files = asked.single.files;
      expect(files, hasLength(bad.length + 1));
      for (final (i, _) in bad.indexed) {
        expect(files[i].folder, isNull, reason: '${bad[i]}');
      }
      expect(files.last.folder, isNotNull);
    });
  });

  test('every answer says who is answering', () async {
    const who = {'id': 'mac1', 'name': 'Mac'};
    final (_, offer) = await wire.offer(1, 10);
    expect(offer!['who'], who);
    final id = offer['id'] as String;
    expect((await wire.check(id)).$2!['who'], who);
    me = const Peer(id: 'mac1', name: 'Desk');
    expect((await wire.check(id)).$2!['who'], {'id': 'mac1', 'name': 'Desk'});
    expect((await wire.done(id)).$2!['who'], {'id': 'mac1', 'name': 'Desk'});
    expect((await wire.check('nope')).$2!['who'], isNotNull);
  });

  test('a request for this device by id is taken', () async {
    final (_, json) = await wire.offer(1, 10, to: 'mac1');
    expect(json!['state'], 'accepted');
  });

  test('a request for another device → other; nothing asked, the open '
      'request stays', () async {
    final pending = Completer<bool>();
    answer = (_) => pending.future;
    final first = (await wire.offer(1, 10)).$2!;
    expect(first['state'], 'asking');

    final (status, json) = await wire.offer(1, 10, to: 'someone-else');
    expect(status, 200);
    expect(json!['state'], 'other');
    expect(json['who'], {'id': 'mac1', 'name': 'Mac'});
    expect(json.containsKey('id'), isFalse);
    expect(asked, hasLength(1));
    expect(events, isEmpty);
    expect((await wire.check(first['id'] as String)).$2!['state'], 'asking');
    pending.complete(false);
  });

  test('a second sender while one is asking → busy; the first is still '
      'asking and can be accepted', () async {
    final pending = Completer<bool>();
    answer = (_) => pending.future;
    final first = (await wire.offer(1, 100, kind: 'files')).$2!;
    final id = first['id'] as String;

    final (status, second) = await wire.offer(1, 10, from: tablet);
    expect(status, 200);
    expect(second!['state'], 'busy');
    expect(second['who'], {'id': 'mac1', 'name': 'Mac'});
    expect(asked, hasLength(1));
    expect(events, isEmpty);

    expect((await wire.check(id)).$2!['state'], 'asking');
    pending.complete(true);
    await eventually(() => events.isEmpty && asked.length == 1);
    expect((await wire.check(id)).$2!['state'], 'accepted');
    expect(await put('a.txt', 'hello', id), 200);
  });

  test('a second sender while files arrive → busy; the first finishes with '
      'all its files', () async {
    final id = await accepted(count: 2);
    expect(await put('one.txt', '1', id), 200);

    expect((await wire.offer(1, 10, from: tablet)).$2!['state'], 'busy');

    expect(await put('two.txt', '2', id), 200);
    await wire.done(id);
    await eventually(() => events.whereType<BatchFinished>().isNotEmpty);
    expect(events.whereType<BatchFinished>().single.names, [
      'one.txt',
      'two.txt',
    ]);
  });

  test('the same sender asking again replaces its own request', () async {
    final pending = Completer<bool>();
    answer = (_) => pending.future;
    final first = (await wire.offer(1, 10)).$2!['id'] as String;
    final second = (await wire.offer(2, 20)).$2!;
    expect(second['state'], 'asking');
    expect(events.whereType<OfferWithdrawn>().single.id, first);
    expect((await wire.check(first)).$2!['state'], 'gone');
    pending.complete(false);
  });

  test('a declined request doesn\'t keep another sender out', () async {
    answer = (_) => false;
    expect((await wire.offer(1, 10)).$2!['state'], 'declined');
    answer = (_) => true;
    expect((await wire.offer(1, 10, from: tablet)).$2!['state'], 'accepted');
  });

  test('a finished request doesn\'t keep another sender out', () async {
    final id = await accepted();
    await wire.done(id);
    expect((await wire.offer(1, 10, from: tablet)).$2!['state'], 'accepted');
  });

  test('sent files never replace: a.png, then a (2).png, then '
      'a (3).png', () async {
    for (final content in ['first', 'second', 'third']) {
      final id = await accepted();
      expect(await put('a.png', content, id), 200);
      await wire.done(id);
    }
    expect(saved(), ['a (2).png', 'a (3).png', 'a.png']);
    expect(read('a.png'), 'first');
    expect(read('a (2).png'), 'second');
    expect(read('a (3).png'), 'third');
    expect(events.whereType<BatchFinished>().map((e) => e.names), [
      ['a.png'],
      ['a (2).png'],
      ['a (3).png'],
    ]);
  });

  test('two files of one name in one request both arrive', () async {
    final id = await accepted(count: 2);
    expect(await put('a.png', 'one', id), 200);
    expect(await put('a.png', 'two', id), 200);
    await wire.done(id);
    expect(saved(), ['a (2).png', 'a.png']);
    expect(read('a.png'), 'one');
    expect(read('a (2).png'), 'two');
    final saves = events.whereType<FileSaved>().map((e) => e.name).toList();
    expect(saves, ['a.png', 'a (2).png']);
  });

  test('no temporary file is left behind by a renamed file', () async {
    final id = await accepted(count: 2);
    await put('a.png', 'one', id);
    await put('a.png', 'two', id);
    expect(saved().where((n) => n.endsWith('.part')), isEmpty);
  });

  test('BatchFinished carries the sender and the kind', () async {
    final id = await accepted(kind: 'files', from: tablet, count: 1);
    await put('note.txt', 'hi', id);
    await wire.done(id);
    await eventually(() => events.whereType<BatchFinished>().isNotEmpty);
    final batch = events.whereType<BatchFinished>().single;
    expect(batch.id, id);
    expect(batch.from, const Peer(id: 'p2', name: 'Tablet'));
    expect(batch.kind, OfferKind.files);
    expect(batch.names, ['note.txt']);
  });

  group('a text', () {
    test('is handed over as an event, with its sender and name, and nothing '
        'is written', () async {
      final id = await accepted(kind: 'text', from: tablet, count: 1);
      expect(
        await put('Text 2026-11-29 12.30.05.txt', 'Привет\nline 2 📱', id),
        200,
      );
      final text = events.whereType<TextReceived>().single;
      expect(text.from, const Peer(id: 'p2', name: 'Tablet'));
      expect(text.name, 'Text 2026-11-29 12.30.05.txt');
      expect(text.text, 'Привет\nline 2 📱');
      expect(dest.existsSync() ? saved() : <String>[], isEmpty);
      expect(events.whereType<FileSaved>(), isEmpty);

      await wire.done(id);
      await eventually(() => events.whereType<BatchFinished>().isNotEmpty);
      expect(events.whereType<BatchFinished>().single.names, isEmpty);
    });

    test('arrives even when the folder can\'t be used', () async {
      File('${tmp.path}/in').writeAsStringSync('a file where the folder goes');
      final (_, json) = await wire.offer(1, 10, kind: 'text');
      expect(json!['state'], 'accepted');
      expect(await put('t.txt', 'hello', json['id'] as String), 200);
      expect(events.whereType<TextReceived>().single.text, 'hello');
      expect(events.whereType<FolderUnusable>(), isEmpty);
    });

    test('of more than 1 MB → 413, nothing handed over', () async {
      final big = 'a' * (1024 * 1024 + 1);
      final (_, json) = await wire.offer(1, big.length, kind: 'text');
      expect(await put('t.txt', big, json!['id'] as String), 413);
      expect(events.whereType<TextReceived>(), isEmpty);
    });

    test('of exactly 1 MB is taken', () async {
      final big = 'a' * (1024 * 1024);
      final (_, json) = await wire.offer(1, big.length, kind: 'text');
      expect(await put('t.txt', big, json!['id'] as String), 200);
      expect(events.whereType<TextReceived>().single.text.length, big.length);
    });

    test('that isn\'t UTF-8 → 400, nothing handed over', () async {
      final (_, json) = await wire.offer(1, 4, kind: 'text');
      final (status, _) = await wire.send('PUT', '/upload/t.txt', [
        0xff,
        0xfe,
        0x00,
        0x80,
      ], offerId: json!['id'] as String);
      expect(status, 400);
      expect(events.whereType<TextReceived>(), isEmpty);
    });

    test('counts against the request like a file', () async {
      final id = await accepted(kind: 'text', count: 1);
      expect(await put('a.txt', 'one', id), 200);
      expect(await put('b.txt', 'two', id), 409);
      expect(events.whereType<TextReceived>(), hasLength(1));
    });

    test('a text that failed does not use up the request\'s count', () async {
      final id = await accepted(kind: 'text', count: 1);
      final (status, _) = await wire.send('PUT', '/upload/t.txt', [
        0xff,
      ], offerId: id);
      expect(status, 400);
      expect(await put('t.txt', 'ok', id), 200);
    });
  });

  test('the token is the one of this moment: once it changes, requests '
      'with the old one are refused and the new one is let in', () async {
    expect((await wire.offer(1, 10)).$1, 200);
    token = 'another';
    expect((await wire.offer(1, 10)).$1, 401);
    expect((await wire.offer(1, 10, token: 'another')).$1, 200);
  });
}
