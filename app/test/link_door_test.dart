import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/link_door.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'fakes.dart' show eventually;

/// The server of a link in its own isolate, for real: files go out, and
/// what happens comes back.
void main() {
  late Directory folder;
  final secret = LinkSecret.random();
  setUp(() => folder = Directory.systemTemp.createTempSync('link_door'));
  tearDown(() => folder.deleteSync(recursive: true));

  LinkSetup setup({Duration openFor = kLinkOpenFor, int port = 0}) {
    final file = File('${folder.path}/a.bin')
      ..writeAsBytesSync([for (var i = 0; i < 300000; i++) i & 255]);
    final stat = file.statSync();
    return LinkSetup(
      files: [
        LinkFile(
          path: file.path,
          name: 'a.bin',
          bytes: stat.size,
          changed: stat.modified,
        ),
      ],
      secret: secret.bytes,
      code: '418205',
      page: 'the page',
      policy: "default-src 'none'",
      from: 'MacBook Pro',
      port: port,
      openFor: openFor,
    );
  }

  Future<(int, Uint8List)> ask(int port, String path, [Uint8List? body]) async {
    final client = HttpClient();
    try {
      final request = body == null
          ? await client.get('127.0.0.1', port, path)
          : await client.post('127.0.0.1', port, path);
      if (body != null) request.add(body);
      final response = await request.close();
      final all = BytesBuilder();
      await response.forEach(all.add);
      return (response.statusCode, all.toBytes());
    } finally {
      client.close(force: true);
    }
  }

  test('gives its page and its files, and says what happens', () async {
    final events = <LinkEvent>[];
    final door = await openLinkApart(setup(), events.add);
    addTearDown(door.close);
    expect(String.fromCharCodes((await ask(door.port, '/')).$2), 'the page');

    final visit = LinkVisit(secret.link);
    final question = visit.ask(kLinkOpenSegment, {'code': '418 205'});
    final (status, answer) = await ask(door.port, '/open', question);
    expect(status, 200);
    final words = visit.answer(question, answer)!;
    expect(words['files'], [
      {'name': 'a.bin', 'bytes': 300000},
    ]);
    final (given, stream) = await ask(
      door.port,
      '/file',
      visit.ask(kLinkFileSegment, {
        'pass': words['pass'],
        'file': 0,
        'piece': 0,
      }),
    );
    expect(given, 200);
    expect(stream, hasLength(linkStreamLength(300000)));
    await eventually(
      () => events.whereType<LinkGiving>().lastOrNull?.sent == 300000,
    );
    expect('${events.first}', 'LinkOpened(1)');
  });

  test('a file that is read from elsewhere than its path goes out from '
      'there, in the other isolate too', () async {
    final real = File('${folder.path}/real.bin')
      ..writeAsBytesSync([for (var i = 0; i < 70000; i++) (i * 7) & 255]);
    final stat = real.statSync();
    final one = setup();
    final door = await openLinkApart(
      LinkSetup(
        files: [
          LinkFile(
            path: '/content/1/Photo.jpg',
            name: 'Photo.jpg',
            bytes: stat.size,
            changed: stat.modified,
            source: real,
          ),
        ],
        secret: one.secret,
        code: one.code,
        page: one.page,
        policy: one.policy,
        from: one.from,
        port: 0,
      ),
      (_) {},
    );
    addTearDown(door.close);
    final visit = LinkVisit(secret.link);
    final question = visit.ask(kLinkOpenSegment, {'code': '418 205'});
    final (_, answer) = await ask(door.port, '/open', question);
    final words = visit.answer(question, answer)!;
    final (given, stream) = await ask(
      door.port,
      '/file',
      visit.ask(kLinkFileSegment, {
        'pass': words['pass'],
        'file': 0,
        'piece': 0,
      }),
    );
    expect(given, 200);
    expect(stream, hasLength(linkStreamLength(70000)));
  });

  test('closes when it is told to, and says nothing after', () async {
    final events = <LinkEvent>[];
    final door = await openLinkApart(setup(), events.add);
    final port = door.port;
    await door.close();
    await door.close();
    await expectLater(ask(port, '/'), throwsA(isA<SocketException>()));
    // Nobody is left to wake.
    await door.wake();
    expect(events, isEmpty);
  });

  test('wakes and stays where it was', () async {
    final door = await openLinkApart(setup(), (_) {});
    addTearDown(door.close);
    final port = door.port;
    await Future.wait([door.wake(), door.wake()]);
    expect(door.port, port);
    expect((await ask(port, '/')).$1, 200);
  });

  test('says by itself that its time is over', () async {
    final events = <LinkEvent>[];
    final door = await openLinkApart(
      setup(openFor: const Duration(milliseconds: 200)),
      events.add,
    );
    await eventually(() => events.isNotEmpty);
    expect('${events.single}', 'LinkOver(expired)');
    await door.close();
  });
}
