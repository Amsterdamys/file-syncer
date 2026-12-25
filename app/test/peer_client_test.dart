import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:basic_utils/basic_utils.dart' show CryptoUtils, X509Utils;
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'fakes.dart' show eventually;
import 'tls_helpers.dart';

/// What the stub server saw of the last request.
class Seen {
  int requests = 0;
  String? method;
  List<String>? segments;
  final headers = <String, String>{};
  List<int> body = [];
}

const me = Peer(id: 'p1', name: 'Phone');
const mac = {'id': 'mac1', 'name': 'Mac'};

/// A stop signal that counts who waits for it: every listener that is
/// added to [whenCancelled], however it is added.
class CountedSignal extends CancelSignal {
  int waits = 0;

  @override
  Future<void> get whenCancelled =>
      _Counted(super.whenCancelled, () => waits++);
}

/// [_inner], counting each listener added to it with [_added].
class _Counted implements Future<void> {
  _Counted(this._inner, this._added);

  final Future<void> _inner;
  final void Function() _added;

  @override
  Future<R> then<R>(
    FutureOr<R> Function(void value) onValue, {
    Function? onError,
  }) {
    _added();
    return _inner.then(onValue, onError: onError);
  }

  @override
  Future<void> catchError(
    Function onError, {
    bool Function(Object error)? test,
  }) {
    _added();
    return _inner.catchError(onError, test: test);
  }

  @override
  Future<void> whenComplete(FutureOr<void> Function() action) {
    _added();
    return _inner.whenComplete(action);
  }

  @override
  Future<void> timeout(
    Duration timeLimit, {
    FutureOr<void> Function()? onTimeout,
  }) {
    _added();
    return _inner.timeout(timeLimit, onTimeout: onTimeout);
  }

  @override
  Stream<void> asStream() {
    _added();
    return _inner.asStream();
  }
}

void main() {
  late Directory tmp;
  late HttpServer stub;
  late Seen seen;
  late int replyStatus;
  late List<int> replyBody;
  late PeerClient client;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('mac_client_test');
    seen = Seen();
    replyStatus = 200;
    replyBody = utf8.encode('saved');
    stub = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      testIdentity.serverContext(),
    );
    stub.listen((req) async {
      seen
        ..requests += 1
        ..method = req.method
        ..segments = req.uri.pathSegments;
      req.headers.forEach(
        (name, values) => seen.headers[name] = values.join(','),
      );
      seen.body = await req.fold<List<int>>(
        [],
        (all, chunk) => all..addAll(chunk),
      );
      req.response
        ..statusCode = replyStatus
        ..add(replyBody);
      await req.response.close();
    });
    client = PeerClient(access: () => (identity: testIdentity, bearer: 't0k'));
  });

  tearDown(() async {
    client.close();
    await stub.close(force: true);
    tmp.deleteSync(recursive: true);
  });

  Uri stubBase() => Uri.parse('http://127.0.0.1:${stub.port}');

  /// What the stub answers next. A JSON object also says who answers, as
  /// the receiver does, unless [who] is false.
  void reply(Object json, {int status = 200, bool who = true}) {
    replyStatus = status;
    final body = json is Map && who ? {...json, 'who': mac} : json;
    replyBody = utf8.encode(body is String ? body : jsonEncode(body));
  }

  File makeFile(String name, List<int> bytes, {int? modifiedMs}) {
    final f = File('${tmp.path}/$name')..writeAsBytesSync(bytes);
    if (modifiedMs != null) {
      f.setLastModifiedSync(DateTime.fromMillisecondsSinceEpoch(modifiedMs));
    }
    return f;
  }

  /// An address where nothing listens.
  Future<Uri> closedBase() async {
    final closed = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final port = closed.port;
    await closed.close(force: true);
    return Uri.parse('http://127.0.0.1:$port');
  }

  /// Something that accepts connections and never answers.
  Future<Uri> silentBase() async {
    final mute = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final held = <Socket>[];
    mute.listen((s) {
      held.add(s);
      s.listen((_) {}, onError: (_) {});
    });
    addTearDown(() async {
      for (final s in held) {
        s.destroy();
      }
      await mute.close();
    });
    return Uri.parse('http://127.0.0.1:${mute.port}');
  }

  /// A server on [port] (any when 0) that shows [context]'s certificate,
  /// says yes to every request to send, and counts the requests that reach
  /// it: a request it never sees carried no `Authorization` to it.
  Future<({HttpServer server, Uri base, int Function() requests})> yesServer(
    SecurityContext context, {
    int port = 0,
  }) async {
    final server = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      port,
      context,
    );
    addTearDown(() => server.close(force: true));
    var requests = 0;
    server.listen((req) async {
      requests++;
      await req.drain<void>();
      req.response.write(
        jsonEncode({'id': 'abc123', 'state': 'accepted', 'who': mac}),
      );
      await req.response.close();
    });
    return (
      server: server,
      base: Uri.parse('http://127.0.0.1:${server.port}'),
      requests: () => requests,
    );
  }

  /// A TLS listener with the test circle's certificate: what it does with
  /// a connection once TLS is up is the test's.
  Future<SecureServerSocket> tlsListener() => SecureServerSocket.bind(
    InternetAddress.loopbackIPv4,
    0,
    testIdentity.serverContext(),
  );

  group('offer', () {
    test(
      'posts count and bytes with the token; accepted → accepted with the id',
      () async {
        reply({'id': 'abc123', 'state': 'accepted'});
        final r = await client.offer(
          stubBase(),
          count: 3,
          bytes: 4200000,
          kind: OfferKind.files,
          from: me,
        );
        expect(r!.state, OfferState.accepted);
        expect(r.id, 'abc123');
        expect(seen.method, 'POST');
        expect(seen.segments, ['offer']);
        expect(seen.headers['authorization'], 'Bearer t0k');
        expect(jsonDecode(utf8.decode(seen.body)), {
          'count': 3,
          'bytes': 4200000,
          'kind': 'files',
          'rest': true,
          'from': {'id': 'p1', 'name': 'Phone'},
        });
        expect(r.who, const Peer(id: 'mac1', name: 'Mac'));
      },
    );

    test('offer sends the kind and the device it is meant for', () async {
      reply({'id': 'abc123', 'state': 'accepted'});
      await client.offer(
        stubBase(),
        count: 1,
        bytes: 5,
        kind: OfferKind.text,
        from: me,
        to: 'mac1',
      );
      final sent = jsonDecode(utf8.decode(seen.body)) as Map;
      expect(sent['kind'], 'text');
      expect(sent['to'], 'mac1');
    });

    test('a reply without who, or with a broken one → null', () async {
      reply({'id': 'abc123', 'state': 'accepted'}, who: false);
      expect(
        await client.offer(
          stubBase(),
          count: 1,
          bytes: 1,
          kind: OfferKind.files,
          from: me,
        ),
        isNull,
      );
      reply({
        'id': 'abc123',
        'state': 'accepted',
        'who': {'id': ''},
      }, who: false);
      expect(
        await client.offer(
          stubBase(),
          count: 1,
          bytes: 1,
          kind: OfferKind.files,
          from: me,
        ),
        isNull,
      );
    });

    test('busy and other are understood, and say who answered', () async {
      reply({'state': 'busy'});
      final busy = await client.offer(
        stubBase(),
        count: 1,
        bytes: 1,
        kind: OfferKind.files,
        from: me,
      );
      expect(
        (busy!.state, busy.id, busy.who!.id),
        (OfferState.busy, null, 'mac1'),
      );
      reply({'state': 'other'});
      final other = await client.offer(
        stubBase(),
        count: 1,
        bytes: 1,
        kind: OfferKind.files,
        from: me,
      );
      expect((other!.state, other.who!.name), (OfferState.other, 'Mac'));
    });

    test('asking, declined, unavailable replies are parsed', () async {
      reply({'id': 'x1', 'state': 'asking'});
      final asking = await client.offer(
        stubBase(),
        count: 1,
        bytes: 1,
        kind: OfferKind.files,
        from: me,
      );
      expect((asking!.state, asking.id), (OfferState.asking, 'x1'));

      reply({'id': 'x2', 'state': 'declined'});
      expect(
        (await client.offer(
          stubBase(),
          count: 1,
          bytes: 1,
          kind: OfferKind.files,
          from: me,
        ))!.state,
        OfferState.declined,
      );

      reply({'state': 'unavailable'});
      final unavailable = await client.offer(
        stubBase(),
        count: 1,
        bytes: 1,
        kind: OfferKind.files,
        from: me,
      );
      expect(
        (unavailable!.state, unavailable.id),
        (OfferState.unavailable, null),
      );
    });

    test('a 200 that isn\'t the expected JSON → null', () async {
      for (final body in <Object>[
        'hello from some other server',
        '<html>router login</html>',
        '[]',
        {'state': 'whatever', 'id': 'x'},
        {'state': 'accepted'}, // accepted without an id is unusable
        {'state': 'asking', 'id': ''},
        {'id': 'x'},
      ]) {
        reply(body);
        expect(
          await client.offer(
            stubBase(),
            count: 1,
            bytes: 1,
            kind: OfferKind.files,
            from: me,
          ),
          isNull,
          reason: '$body',
        );
      }
    });

    test('a reply that is not text → null', () async {
      replyBody = [0xff, 0xfe, 0x00, 0x80];
      expect(
        await client.offer(
          stubBase(),
          count: 1,
          bytes: 1,
          kind: OfferKind.files,
          from: me,
        ),
        isNull,
      );
    });

    test('an oversized reply → null', () async {
      replyBody = utf8.encode(
        '{"id":"x","state":"accepted","pad":"${'x' * 5000}"}',
      );
      expect(
        await client.offer(
          stubBase(),
          count: 1,
          bytes: 1,
          kind: OfferKind.files,
          from: me,
        ),
        isNull,
      );
    });

    test('401 → null', () async {
      reply('unauthorized', status: 401);
      expect(
        await client.offer(
          stubBase(),
          count: 1,
          bytes: 1,
          kind: OfferKind.files,
          from: me,
        ),
        isNull,
      );
    });

    test('nothing listening → null', () async {
      expect(
        await client.offer(
          await closedBase(),
          count: 1,
          bytes: 1,
          kind: OfferKind.files,
          from: me,
        ),
        isNull,
      );
    });

    test('a silent server → no reply within the timeout', () async {
      final base = await silentBase();
      final sw = Stopwatch()..start();
      final r = await client.offer(
        base,
        count: 1,
        bytes: 1,
        kind: OfferKind.files,
        from: me,
        timeout: const Duration(milliseconds: 300),
      );
      expect(r, isNull);
      expect(sw.elapsed, lessThan(const Duration(seconds: 1)));
    });
  });

  group('the files of a request', () {
    const files = [OfferFile('a.jpg', 10), OfferFile('b.mp4', 20)];

    Future<OfferReply?> ask(
      Uri base, {
      List<OfferFile> list = files,
      int count = 2,
      int bytes = 30,
    }) => client.offer(
      base,
      count: count,
      bytes: bytes,
      kind: OfferKind.files,
      from: me,
      files: list,
    );

    /// A server that answers request number n (from 0) with `answers[n]`
    /// and keeps what each request said.
    Future<(Uri, List<Map<String, dynamic>>)> serve(
      List<(int, Object)> answers,
    ) async {
      final server = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        testIdentity.serverContext(),
      );
      addTearDown(() => server.close(force: true));
      final asked = <Map<String, dynamic>>[];
      server.listen((req) async {
        final body = await utf8.decoder.bind(req).join();
        final (status, json) = answers[asked.length];
        asked.add(jsonDecode(body) as Map<String, dynamic>);
        req.response
          ..statusCode = status
          ..write(json is String ? json : jsonEncode(json));
        await req.response.close();
      });
      return (Uri.parse('http://127.0.0.1:${server.port}'), asked);
    }

    const accepted = {'id': 'abc123', 'state': 'accepted', 'who': mac};

    test('go along, in their order', () async {
      reply({'id': 'abc123', 'state': 'accepted', 'atOnce': 3});
      final r = await ask(stubBase());
      expect(r!.state, OfferState.accepted);
      expect(jsonDecode(utf8.decode(seen.body)), {
        'count': 2,
        'bytes': 30,
        'kind': 'files',
        'rest': true,
        'from': {'id': 'p1', 'name': 'Phone'},
        'files': [
          {'name': 'a.jpg', 'bytes': 10},
          {'name': 'b.mp4', 'bytes': 20},
        ],
      });
      expect(seen.requests, 1);
    });

    test('with the folder of each file that lies in one', () async {
      reply({'id': 'abc123', 'state': 'accepted'});
      await ask(
        stubBase(),
        list: const [
          OfferFile('a.jpg', 10, folder: 'Trip/Day 1'),
          OfferFile('b.mp4', 20),
        ],
      );
      expect((jsonDecode(utf8.decode(seen.body)) as Map)['files'], [
        {'name': 'a.jpg', 'bytes': 10, 'folder': 'Trip/Day 1'},
        {'name': 'b.mp4', 'bytes': 20},
      ]);
    });

    test('a list whose folders would make the request longer than 256 kB '
        'goes without the folders, in one request', () async {
      reply({'id': 'abc123', 'state': 'accepted'});
      final many = [
        for (var i = 0; i < 2000; i++)
          OfferFile('photo-$i.jpeg', 1, folder: 'Trip/${'d' * 150}'),
      ];
      await ask(stubBase(), list: many, count: 2000, bytes: 2000);
      expect(seen.requests, 1);
      expect(seen.body.length, lessThanOrEqualTo(kMaxOfferBytes));
      final listed = (jsonDecode(utf8.decode(seen.body)) as Map)['files'];
      expect(listed, hasLength(2000));
      expect((listed as List).first, {'name': 'photo-0.jpeg', 'bytes': 1});
    });

    test('a receiver of today, asked by a sender from before folders, '
        'takes the request and lists plain names; asked by one of today, '
        'it lists the folders', () async {
      final offers = <Offer>[];
      final receiver = await Receiver.start(
        security: testIdentity.serverContext(),
        folder: () => Directory('${tmp.path}/in'),
        token: () => 't0k',
        me: () => const Peer(id: 'mac1', name: 'Mac'),
        decide: (offer) {
          offers.add(offer);
          return false;
        },
        port: 0,
        address: InternetAddress.loopbackIPv4,
        log: (_) {},
      );
      addTearDown(receiver.close);
      final base = Uri.parse('https://127.0.0.1:${receiver.port}');
      final tls = client;
      await tls.offer(
        base,
        count: 2,
        bytes: 30,
        kind: OfferKind.files,
        from: me,
        files: files,
      );
      await tls.offer(
        base,
        count: 2,
        bytes: 30,
        kind: OfferKind.files,
        from: me,
        files: const [
          OfferFile('a.jpg', 10, folder: 'Trip/Day 1'),
          OfferFile('b.mp4', 20, folder: 'Trip'),
        ],
      );
      expect([for (final f in offers[0].files) f.folder], [null, null]);
      expect(
        [for (final f in offers[1].files) f.folder],
        ['Trip/Day 1', 'Trip'],
      );
    });

    test('without a list the request is as it always was', () async {
      reply({'id': 'abc123', 'state': 'accepted'});
      await ask(stubBase(), list: const []);
      expect(
        (jsonDecode(utf8.decode(seen.body)) as Map).containsKey('files'),
        isFalse,
      );
    });

    test('a device from before lists (it answers a long request with '
        '"400") is asked once more without the list', () async {
      final (base, asked) = await serve([
        (400, 'bad request'),
        (200, accepted),
      ]);
      final r = await ask(base);
      expect((r!.state, r.id), (OfferState.accepted, 'abc123'));
      expect(asked, hasLength(2));
      expect(asked[0].containsKey('files'), isTrue);
      expect(asked[1], {
        'count': 2,
        'bytes': 30,
        'kind': 'files',
        'rest': true,
        'from': {'id': 'p1', 'name': 'Phone'},
      });
    });

    test('a "400" to a request without a list is no answer, and is not '
        'asked again', () async {
      final (base, asked) = await serve([
        (400, 'bad request'),
        (200, accepted),
      ]);
      expect(await ask(base, list: const []), isNull);
      expect(asked, hasLength(1));
    });

    test('anything else that is not an answer is not asked again', () async {
      for (final status in [401, 404, 500]) {
        final (base, asked) = await serve([(status, 'no'), (200, accepted)]);
        expect(await ask(base), isNull, reason: '$status');
        expect(asked, hasLength(1), reason: '$status');
      }
    });

    test('a list that would make the request longer than 256 kB stays '
        'at home', () async {
      reply({'id': 'abc123', 'state': 'accepted'});
      final many = [
        for (var i = 0; i < 3000; i++) OfferFile('${'n' * 100}-$i.jpg', 1),
      ];
      final r = await ask(stubBase(), list: many, count: 3000, bytes: 3000);
      expect(r!.state, OfferState.accepted);
      expect(seen.requests, 1);
      expect(seen.body.length, lessThan(1000));
      expect(
        (jsonDecode(utf8.decode(seen.body)) as Map).containsKey('files'),
        isFalse,
      );
    });

    test('a list of 2000 files goes along', () async {
      reply({'id': 'abc123', 'state': 'accepted'});
      final many = [
        for (var i = 0; i < 2000; i++) OfferFile('holiday-photo-$i.jpeg', 1),
      ];
      await ask(stubBase(), list: many, count: 2000, bytes: 2000);
      final body = jsonDecode(utf8.decode(seen.body)) as Map;
      expect(body['files'], hasLength(2000));
      expect(seen.body.length, lessThanOrEqualTo(kMaxOfferBytes));
    });

    test('the answer says how many files the device takes at once: a '
        'whole number from 1, and never more than three', () async {
      for (final (said, means) in <(Object?, int)>[
        (null, 1),
        (1, 1),
        (2, 2),
        (3, 3),
        (50, 3),
        (0, 1),
        (-3, 1),
        ('3', 1),
        (2.5, 1),
      ]) {
        reply({'id': 'abc123', 'state': 'accepted', 'atOnce': ?said});
        final r = await ask(stubBase());
        expect(r!.atOnce, means, reason: '$said');
      }
    });
  });

  group('the check for duplicates', () {
    const check = '00000000000000aa';

    Future<(Receiver, Uri, Directory)> device() async {
      final folder = Directory('${tmp.path}/in')..createSync();
      final receiver = await Receiver.start(
        security: testIdentity.serverContext(),
        folder: () => folder,
        token: () => 't0k',
        me: () => const Peer(id: 'mac1', name: 'Mac'),
        decide: (_) => true,
        port: 0,
        address: InternetAddress.loopbackIPv4,
        log: (_) {},
      );
      addTearDown(receiver.close);
      return (
        receiver,
        Uri.parse('https://127.0.0.1:${receiver.port}'),
        folder,
      );
    }

    test(
      'asks which files are there, and hears it with who answered',
      () async {
        final (_, base, folder) = await device();
        File('${folder.path}/Coast.mov').writeAsBytesSync([1, 2, 3]);
        final asked = await client.presence(base, check, const [
          CheckItem(0, 'Coast.mov', 3),
          CheckItem(1, 'Trail.jpg', 2, folder: 'Trip'),
        ]);
        expect(asked.how, AskedHow.answered);
        expect(asked.who, const Peer(id: 'mac1', name: 'Mac'));
        expect(asked.reply!.place, isNotEmpty);
        expect(asked.reply!.items.map((a) => a.presence), [
          Presence.same,
          Presence.absent,
        ]);
        expect(asked.reply!.items.first.copyName, 'Coast (2).mov');
      },
    );

    test('an answer for 500 files is read whole', () async {
      final (_, base, _) = await device();
      final asked = await client.presence(base, check, [
        for (var i = 0; i < 500; i++) CheckItem(i, 'file-number-$i.jpg', i),
      ]);
      expect(asked.reply!.items, hasLength(500));
    });

    test('compares contents, and hears match or not', () async {
      final (_, base, folder) = await device();
      File('${folder.path}/Coast.mov').writeAsBytesSync([1, 2, 3]);
      final asked = await client.same(base, check, [
        SameItem(0, 'Coast.mov', 3, sha256OfBytes([1, 2, 3])),
        SameItem(1, 'Coast.mov', 3, sha256OfBytes([3, 2, 1])),
      ]);
      expect(asked.how, AskedHow.answered);
      expect(asked.reply!.items.map((a) => a.sameness), [
        Sameness.match,
        Sameness.differs,
      ]);
      await client.endCheck(base, check);
    });

    test(
      'the requests carry the bearer and go to the paths of the check',
      () async {
        reply({'place': 'p', 'items': <Object>[]});
        await client.presence(stubBase(), check, const [CheckItem(0, 'a', 1)]);
        expect(seen.method, 'POST');
        expect(seen.segments, ['check']);
        expect(seen.headers['authorization'], 'Bearer t0k');
        expect(jsonDecode(utf8.decode(seen.body)), {
          'check': check,
          'items': [
            {'i': 0, 'name': 'a', 'bytes': 1},
          ],
        });
        await client.same(stubBase(), check, [SameItem(0, 'a', 1, 'a' * 64)]);
        expect(seen.segments, ['check', 'same']);
        await client.endCheck(stubBase(), check);
        expect(seen.segments, ['check', check, 'done']);
      },
    );

    test('a device from before knows no such path ("404"): it cannot '
        'check, which is not the same as no answer', () async {
      reply('not found', status: 404);
      expect(
        (await client.presence(stubBase(), check, const [])).how,
        AskedHow.cannot,
      );
      expect(
        (await client.same(stubBase(), check, const [])).how,
        AskedHow.cannot,
      );
      expect(
        (await client.presence(await closedBase(), check, const [])).how,
        AskedHow.unreachable,
      );
      reply({'place': 'p'});
      expect(
        (await client.presence(stubBase(), check, const [])).how,
        AskedHow.unreachable,
      );
      reply({'place': 'p', 'items': <Object>[]}, who: false);
      expect(
        (await client.presence(stubBase(), check, const [])).how,
        AskedHow.unreachable,
      );
      reply('no', status: 401);
      expect(
        (await client.same(stubBase(), check, const [])).how,
        AskedHow.unreachable,
      );
    });

    test('a request to send carries the plan; "stale" is understood', () async {
      reply({'id': 'abc123', 'state': 'accepted'});
      await client.offer(
        stubBase(),
        count: 1,
        bytes: 3,
        kind: OfferKind.files,
        from: me,
        files: const [OfferFile('Coast.mov', 3, copy: true)],
        plan: const OfferPlan(place: 'p1', skipped: 2, copies: 1, copyBytes: 3),
      );
      final sent = jsonDecode(utf8.decode(seen.body)) as Map;
      expect(sent['plan'], {
        'place': 'p1',
        'skipped': 2,
        'copies': 1,
        'copyBytes': 3,
      });
      expect(sent['files'], [
        {'name': 'Coast.mov', 'bytes': 3, 'copy': true},
      ]);
      reply({'state': 'stale'});
      final r = await client.offer(
        stubBase(),
        count: 1,
        bytes: 3,
        kind: OfferKind.files,
        from: me,
        plan: const OfferPlan(place: 'p1'),
      );
      expect(r!.state, OfferState.stale);
      expect(r.who, const Peer(id: 'mac1', name: 'Mac'));
    });

    test('a request without a plan says nothing of one', () async {
      reply({'id': 'abc123', 'state': 'accepted'});
      await client.offer(
        stubBase(),
        count: 1,
        bytes: 3,
        kind: OfferKind.files,
        from: me,
      );
      expect(
        (jsonDecode(utf8.decode(seen.body)) as Map).containsKey('plan'),
        isFalse,
      );
    });

    test('an upload hears the name its file was saved under', () async {
      final (_, base, folder) = await device();
      Directory('${folder.path}/Trip').createSync();
      File('${folder.path}/Trip/Coast.mov').writeAsBytesSync([1, 2, 3]);
      final place = (await client.presence(base, check, const [])).reply!.place;
      final offer = await client.offer(
        base,
        count: 1,
        bytes: 3,
        kind: OfferKind.files,
        from: me,
        files: const [OfferFile('Coast.mov', 3, folder: 'Trip', copy: true)],
        plan: OfferPlan(place: place, copies: 1, copyBytes: 3),
      );
      String? savedAs;
      final outcome = await client.upload(
        base,
        makeFile('Coast.mov', [1, 2, 3]),
        offer!.id!,
        index: 0,
        folder: 'Trip',
        onSaved: (name) => savedAs = name,
      );
      expect(outcome, UploadOutcome.saved);
      expect(savedAs, 'Trip/Coast (2).mov');
    });

    test('a device from before says no name: none is heard', () async {
      reply('saved');
      var heard = false;
      final outcome = await client.upload(
        stubBase(),
        makeFile('a.txt', [1]),
        'abc',
        onSaved: (_) => heard = true,
      );
      expect(outcome, UploadOutcome.saved);
      expect(heard, isFalse);
    });
  });

  group('check', () {
    test('returns the state', () async {
      for (final (text, state) in [
        ('asking', OfferState.asking),
        ('accepted', OfferState.accepted),
        ('declined', OfferState.declined),
        ('gone', OfferState.gone),
      ]) {
        reply({'state': text});
        expect(await client.check(stubBase(), 'abc123'), state);
      }
      expect(seen.method, 'GET');
      expect(seen.segments, ['offer', 'abc123']);
      expect(seen.headers['authorization'], 'Bearer t0k');
    });

    test('not the expected JSON, 401, nothing listening → null', () async {
      reply('nope');
      expect(await client.check(stubBase(), 'abc123'), isNull);
      reply({'state': 'gone'}, status: 401);
      expect(await client.check(stubBase(), 'abc123'), isNull);
      expect(await client.check(await closedBase(), 'abc123'), isNull);
    });

    test('a silent server → null within the timeout', () async {
      final base = await silentBase();
      final sw = Stopwatch()..start();
      expect(
        await client.check(
          base,
          'abc123',
          timeout: const Duration(milliseconds: 300),
        ),
        isNull,
      );
      expect(sw.elapsed, lessThan(const Duration(seconds: 1)));
    });
  });

  group('done', () {
    test('posts to the request\'s done address', () async {
      reply({'state': 'gone'});
      await client.done(stubBase(), 'abc123');
      expect(seen.method, 'POST');
      expect(seen.segments, ['offer', 'abc123', 'done']);
      expect(seen.headers['authorization'], 'Bearer t0k');
    });

    test('never throws', () async {
      await client.done(await closedBase(), 'abc123');
      reply('boom', status: 500);
      await client.done(stubBase(), 'abc123');
    });
  });

  group('upload', () {
    test(
      'sends name, token, size, date and the request id; 200 saved → saved',
      () async {
        final bytes = List<int>.generate(500, (i) => i % 256);
        final file = makeFile(
          'Shot 1 #ä%.png',
          bytes,
          modifiedMs: 1700000000000,
        );

        expect(
          await client.upload(stubBase(), file, 'abc123'),
          UploadOutcome.saved,
        );
        expect(seen.method, 'PUT');
        expect(seen.segments, ['upload', 'Shot 1 #ä%.png']);
        expect(seen.headers['authorization'], 'Bearer t0k');
        expect(seen.headers['content-length'], '500');
        expect(seen.headers['x-taken-at'], '1700000000000');
        expect(seen.headers['x-offer'], 'abc123');
        expect(seen.body, bytes);
      },
    );

    test('it says which file of the list it is, when it is told', () async {
      final file = makeFile('a.png', [1, 2, 3]);
      await client.upload(stubBase(), file, 'abc123', index: 4);
      expect(seen.headers['x-file'], '4');
      await client.upload(stubBase(), file, 'abc123', index: 0);
      expect(seen.headers['x-file'], '0');
    });

    test('and nothing about it when it is not', () async {
      final file = makeFile('a.png', [1, 2, 3]);
      await client.upload(stubBase(), file, 'abc123');
      expect(seen.headers.containsKey('x-file'), isFalse);
    });

    test('401 → failed', () async {
      reply('unauthorized', status: 401);
      final file = makeFile('a.jpg', [1, 2, 3]);
      expect(
        await client.upload(stubBase(), file, 'abc123'),
        UploadOutcome.failed,
      );
    });

    test('409 no offer → failed', () async {
      reply('no offer', status: 409);
      final file = makeFile('a.jpg', [1, 2, 3]);
      expect(
        await client.upload(stubBase(), file, 'abc123'),
        UploadOutcome.failed,
      );
    });

    test('200 without "saved" → failed', () async {
      reply('hello from some other server');
      final file = makeFile('a.jpg', [1, 2, 3]);
      expect(
        await client.upload(stubBase(), file, 'abc123'),
        UploadOutcome.failed,
      );
    });

    test('a reply that is not text → failed', () async {
      replyBody = [0xff, 0xfe, 0x00, 0x80];
      final file = makeFile('a.jpg', [1, 2, 3]);
      expect(
        await client.upload(stubBase(), file, 'abc123'),
        UploadOutcome.failed,
      );
    });

    test('nothing listening → networkError', () async {
      final file = makeFile('a.jpg', [1, 2, 3]);
      expect(
        await client.upload(await closedBase(), file, 'abc123'),
        UploadOutcome.networkError,
      );
    });

    test('connection dropped mid-body → networkError', () async {
      final dropper = await tlsListener();
      addTearDown(dropper.close);
      dropper.listen((socket) {
        socket.listen((_) => socket.destroy(), onError: (_) {});
      });
      final file = makeFile('big.jpg', List<int>.filled(2 * 1024 * 1024, 7));
      expect(
        await client.upload(
          Uri.parse('http://127.0.0.1:${dropper.port}'),
          file,
          'abc123',
        ),
        UploadOutcome.networkError,
      );
    });

    test('missing local file → failed', () async {
      final gone = File('${tmp.path}/gone.jpg');
      expect(
        await client.upload(stubBase(), gone, 'abc123'),
        UploadOutcome.failed,
      );
      expect(seen.requests, 0);
    });

    test(
      'a silent server → networkError after the per-file deadline',
      () async {
        final quick = PeerClient(
          access: () => (identity: testIdentity, bearer: 't0k'),
          stallTimeout: const Duration(milliseconds: 300),
        );
        addTearDown(quick.close);
        final base = await silentBase();
        final file = makeFile('a.jpg', List<int>.filled(1000, 1));
        final sw = Stopwatch()..start();
        expect(
          await quick.upload(base, file, 'abc123'),
          UploadOutcome.networkError,
        );
        expect(sw.elapsed, lessThan(const Duration(seconds: 1)));
      },
    );

    test('with three files sharing the Wi-Fi, what is still in the '
        'buffers of one takes three times as long', () {
      const stall = Duration(seconds: 10);
      expect(PeerClient.answerDeadline(0, stall, 3), stall);
      expect(
        PeerClient.answerDeadline(50 * 1000, stall, 3),
        const Duration(seconds: 13),
      );
      expect(
        PeerClient.answerDeadline(4 * 1000 * 1000, stall, 3),
        const Duration(seconds: 250),
      );
      expect(
        PeerClient.answerDeadline(4 * 1000 * 1000, stall, 1),
        PeerClient.answerDeadline(4 * 1000 * 1000, stall),
      );
    });

    test('the wait for the answer grows with the file, up to 4 MB', () {
      expect(PeerClient.answerDeadline(0), const Duration(seconds: 10));
      expect(PeerClient.answerDeadline(49999), const Duration(seconds: 10));
      expect(PeerClient.answerDeadline(50 * 1000), const Duration(seconds: 11));
      expect(
        PeerClient.answerDeadline(2 * 1000 * 1000),
        const Duration(seconds: 50),
      );
      expect(
        PeerClient.answerDeadline(4 * 1000 * 1000),
        const Duration(seconds: 90),
      );
      expect(
        PeerClient.answerDeadline(4 * 1000 * 1000 * 1000),
        const Duration(seconds: 90),
      );
      expect(
        PeerClient.answerDeadline(
          100 * 1000,
          const Duration(milliseconds: 300),
        ),
        const Duration(milliseconds: 2300),
      );
    });

    test('a peer that stops reading → networkError long before the '
        'size-based limit', () async {
      // Accepts the connection and never reads: the network stops taking
      // data once the buffers are full.
      final deaf = await tlsListener();
      final held = <Socket>[];
      final listening = deaf.listen(held.add);
      addTearDown(() async {
        for (final s in held) {
          s.destroy();
        }
        await listening.cancel();
        await deaf.close();
      });
      final quick = PeerClient(
        access: () => (identity: testIdentity, bearer: 't0k'),
        stallTimeout: const Duration(milliseconds: 300),
      );
      addTearDown(quick.close);
      final big = File('${tmp.path}/video.mp4');
      final raf = big.openSync(mode: FileMode.write);
      raf.truncateSync(64 * 1024 * 1024);
      raf.closeSync();

      final sw = Stopwatch()..start();
      expect(
        await quick.upload(
          Uri.parse('http://127.0.0.1:${deaf.port}'),
          big,
          'abc123',
        ),
        UploadOutcome.networkError,
      );
      expect(sw.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test('a large file to a working receiver arrives whole', () async {
      var received = 0;
      var last = <int>[];
      final sink = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        testIdentity.serverContext(),
      );
      addTearDown(() => sink.close(force: true));
      sink.listen((req) async {
        await for (final chunk in req) {
          received += chunk.length;
          last = chunk;
        }
        req.response.write('saved');
        await req.response.close();
      });
      final big = File('${tmp.path}/big.bin');
      final raf = big.openSync(mode: FileMode.write);
      raf.truncateSync(16 * 1024 * 1024 - 3);
      raf.setPositionSync(16 * 1024 * 1024 - 3);
      raf.writeFromSync([7, 8, 9]);
      raf.closeSync();

      expect(
        await client.upload(
          Uri.parse('http://127.0.0.1:${sink.port}'),
          big,
          'abc123',
        ),
        UploadOutcome.saved,
      );
      expect(received, 16 * 1024 * 1024);
      expect(last.sublist(last.length - 3), [7, 8, 9]);
    });
  });

  group('how far an upload is, and stopping it', () {
    File big(int bytes) {
      final file = File('${tmp.path}/big.bin');
      final raf = file.openSync(mode: FileMode.write);
      raf.truncateSync(bytes);
      raf.closeSync();
      return file;
    }

    /// A receiver that takes everything and counts it.
    Future<(Uri, int Function())> taker() async {
      var received = 0;
      final sink = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        testIdentity.serverContext(),
      );
      addTearDown(() => sink.close(force: true));
      sink.listen((req) async {
        try {
          await for (final chunk in req) {
            received += chunk.length;
          }
          req.response.write('saved');
          await req.response.close();
        } catch (_) {
          // The sender went away in the middle.
        }
      });
      return (Uri.parse('http://127.0.0.1:${sink.port}'), () => received);
    }

    test('it says how much the network has taken: more each time, and at '
        'the end all of it', () async {
      final (base, _) = await taker();
      final sent = <int>[];
      const size = 8 * 1024 * 1024;
      expect(
        await client.upload(base, big(size), 'abc123', onProgress: sent.add),
        UploadOutcome.saved,
      );
      expect(sent.length, greaterThan(1));
      expect(sent.last, size);
      for (var i = 1; i < sent.length; i++) {
        expect(sent[i], greaterThan(sent[i - 1]));
      }
    });

    test('a long send waits for the stop once, not once for every piece: '
        'what waits stays until the whole send is over', () async {
      final (base, _) = await taker();
      final stop = CountedSignal();
      final pieces = <int>[];
      expect(
        await client.upload(
          base,
          big(8 * 1024 * 1024),
          'abc123',
          cancel: stop,
          onProgress: pieces.add,
        ),
        UploadOutcome.saved,
      );
      expect(pieces.length, greaterThan(100));
      expect(stop.waits, 1);
    });

    test('stopped in the middle → cancelled, and the receiver does not get '
        'the rest', () async {
      final (base, received) = await taker();
      final cancel = CancelSignal();
      const size = 32 * 1024 * 1024;
      expect(
        await client.upload(
          base,
          big(size),
          'abc123',
          cancel: cancel,
          onProgress: (sent) {
            if (sent >= 1024 * 1024) cancel.cancel();
          },
        ),
        UploadOutcome.cancelled,
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(received(), lessThan(size));
    });

    test('stopped while the network takes nothing → cancelled at once, not '
        'after the wait for a stalled network', () async {
      final deaf = await tlsListener();
      final held = <Socket>[];
      final listening = deaf.listen(held.add);
      addTearDown(() async {
        for (final s in held) {
          s.destroy();
        }
        await listening.cancel();
        await deaf.close();
      });
      final cancel = CancelSignal();
      Timer(const Duration(milliseconds: 300), cancel.cancel);
      final sw = Stopwatch()..start();
      expect(
        await client.upload(
          Uri.parse('http://127.0.0.1:${deaf.port}'),
          big(64 * 1024 * 1024),
          'abc123',
          cancel: cancel,
        ),
        UploadOutcome.cancelled,
      );
      // The client's own patience with a stalled network is 10 seconds.
      expect(sw.elapsed, lessThan(const Duration(seconds: 3)));
    });

    test(
      'stopped before it starts → cancelled, and nothing goes out',
      () async {
        final file = File('${tmp.path}/a.txt')..writeAsStringSync('hello');
        final cancel = CancelSignal()..cancel();
        expect(
          await client.upload(stubBase(), file, 'abc123', cancel: cancel),
          UploadOutcome.cancelled,
        );
        expect(seen.method, isNull);
      },
    );

    test('stopped while the upload is being set up → cancelled, and the '
        'connection made for it is closed, not left open', () async {
      final server = await tlsListener();
      final closed = Completer<void>();
      void ended() {
        if (!closed.isCompleted) closed.complete();
      }

      final listening = server.listen((socket) {
        socket.listen(
          (_) {},
          // A TLS connection that ends without its closing words is an
          // error here, and an end as much as a plain close.
          onError: (Object _) => ended(),
          onDone: () {
            ended();
            socket.destroy();
          },
        );
      });
      addTearDown(() async {
        await listening.cancel();
        await server.close();
      });
      final file = File('${tmp.path}/a.txt')..writeAsStringSync('hello');
      final cancel = CancelSignal();
      final uploading = client.upload(
        Uri.parse('http://127.0.0.1:${server.port}'),
        file,
        'abc123',
        cancel: cancel,
      );
      // Not stopped when it began, stopped before its request is open.
      cancel.cancel();
      expect(await uploading, UploadOutcome.cancelled);
      await closed.future.timeout(const Duration(seconds: 2));
    });

    test(
      'the signal: off, then on for good, and whoever waits is told',
      () async {
        final cancel = CancelSignal();
        expect(cancel.cancelled, isFalse);
        var told = 0;
        cancel.whenCancelled.then((_) => told++);
        cancel
          ..cancel()
          ..cancel();
        await pumpEventQueue();
        expect(cancel.cancelled, isTrue);
        expect(told, 1);
      },
    );

    test(
      'an upload that ran to its end is not disturbed by a later stop',
      () async {
        final (base, _) = await taker();
        final cancel = CancelSignal();
        expect(
          await client.upload(base, big(1024), 'abc123', cancel: cancel),
          UploadOutcome.saved,
        );
        cancel.cancel();
        await pumpEventQueue();
      },
    );
  });

  group('over TLS, only to a device of the circle', () {
    Future<OfferReply?> ask(PeerClient by, Uri base) =>
        by.offer(base, count: 1, bytes: 1, kind: OfferKind.files, from: me);

    test('a send goes over TLS to a receiver of the same circle', () async {
      final receiver = await Receiver.start(
        security: testIdentity.serverContext(),
        folder: () => Directory('${tmp.path}/in'),
        token: () => 't0k',
        me: () => const Peer(id: 'mac1', name: 'Mac'),
        decide: (_) => true,
        port: 0,
        address: InternetAddress.loopbackIPv4,
        log: (_) {},
      );
      addTearDown(receiver.close);
      final base = Uri.parse('https://127.0.0.1:${receiver.port}');
      final reply = await client.offer(
        base,
        count: 1,
        bytes: 5,
        kind: OfferKind.files,
        from: me,
      );
      expect(reply!.state, OfferState.accepted);
      final file = makeFile('a.txt', utf8.encode('hello'));
      expect(await client.upload(base, file, reply.id!), UploadOutcome.saved);
      await client.done(base, reply.id!);
      expect(File('${tmp.path}/in/a.txt').readAsStringSync(), 'hello');
    });

    test(
      'a receiver of another circle is not reached: the offer answers null',
      () async {
        final other = await yesServer(otherIdentity.serverContext());
        expect(await ask(client, other.base), isNull);
        expect(await client.check(other.base, 'abc123'), isNull);
        expect(
          await client.upload(other.base, makeFile('a.txt', [1]), 'abc123'),
          UploadOutcome.networkError,
        );
        await client.done(other.base, 'abc123');
        expect(other.requests(), 0);
      },
    );

    test('an http address from the settings is reached over https', () async {
      reply({'id': 'abc123', 'state': 'accepted'});
      for (final scheme in ['http', 'https']) {
        final saved = Uri.parse('$scheme://127.0.0.1:${stub.port}');
        expect((await ask(client, saved))!.state, OfferState.accepted);
      }
      expect(seen.requests, 2);
      expect(seen.segments, ['offer']);
    });

    test('with no key, nothing is answered', () async {
      final keyless = PeerClient(access: () => null);
      addTearDown(keyless.close);
      final ours = await yesServer(testIdentity.serverContext());
      expect(await ask(keyless, ours.base), isNull);
      expect(await keyless.check(ours.base, 'abc123'), isNull);
      expect(
        await keyless.upload(ours.base, makeFile('a.txt', [1]), 'abc123'),
        UploadOutcome.networkError,
      );
      expect(ours.requests(), 0);
    });

    test('the stranger\'s certificate names the circle\'s as its issuer, '
        'and holds another key', () {
      final leaf = strangerLeaf(testIdentity).certificatePem;
      final circle = X509Utils.x509CertificateFromPem(
        testIdentity.certificatePem,
      ).tbsCertificate!;
      final stranger = X509Utils.x509CertificateFromPem(leaf).tbsCertificate!;
      expect(stranger.issuer, circle.subject);
      expect(stranger.subject, isNot(circle.subject));
      expect(
        holdsCircleKey(CryptoUtils.getBytesFromPEMString(leaf), testIdentity),
        isFalse,
      );
    });

    test('a chain with the circle\'s certificate behind another key is '
        'refused', () async {
      final stranger = await yesServer(strangerContext(testIdentity));
      expect(await ask(client, stranger.base), isNull);
      expect(
        await client.upload(stranger.base, makeFile('a.txt', [1]), 'abc123'),
        UploadOutcome.networkError,
      );
      // The client that every request to the circle goes through.
      final http = circleClient(testIdentity);
      addTearDown(() => http.close(force: true));
      await expectLater(
        http.getUrl(stranger.base.replace(scheme: 'https', path: '/who')),
        throwsA(isA<HandshakeException>()),
      );
      expect(stranger.requests(), 0);
    });

    test('the server\'s own certificate is checked again once TLS is up, '
        'whatever the handshake let through', () async {
      // A check that says yes only to the first certificate it is shown:
      // the yes of the handshake alone must not let a request go out, on
      // any system, whichever certificate that system shows it.
      final ours = await yesServer(testIdentity.serverContext());
      var asked = 0;
      final http = checkedClient((_) => asked++ == 0);
      addTearDown(() => http.close(force: true));
      await expectLater(
        http
            .getUrl(ours.base.replace(scheme: 'https', path: '/who'))
            .then((request) => request.close()),
        throwsA(isA<HandshakeException>()),
      );
      expect(asked, 2);
      expect(ours.requests(), 0);
    });

    /// A device that kept the old key (a lost phone, say), with the test
    /// circle's certificate: it takes each connection, tells [taken], holds
    /// its TLS handshake back for [stall], and then says yes to whatever it
    /// is asked. [heard] says which bearer each request that reached it
    /// carried: 'old', 'new', 'other' or 'none'; never the bearer itself.
    Future<({Uri base, List<String> heard})> oldDevice(
      Duration stall, {
      void Function()? taken,
    }) async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final heard = <String>[];
      final held = <Socket>[];
      server.listen((tcp) async {
        held.add(tcp);
        taken?.call();
        await Future<void>.delayed(stall);
        final SecureSocket tls;
        try {
          tls = await SecureSocket.secureServer(
            tcp,
            testIdentity.serverContext(),
          );
        } on Exception {
          return;
        }
        held.add(tls);
        final head = <int>[];
        var answered = false;
        tls.listen((chunk) {
          if (answered) return;
          head.addAll(chunk);
          final text = latin1.decode(head);
          final end = text.indexOf('\r\n\r\n');
          if (end < 0) return;
          answered = true;
          final lines = text.substring(0, end).split('\r\n');
          final auth = lines
              .where((l) => l.toLowerCase().startsWith('authorization:'))
              .map((l) => l.substring('authorization:'.length).trim())
              .firstOrNull;
          heard.add(switch (auth) {
            null => 'none',
            'Bearer old-bearer' => 'old',
            'Bearer new-bearer' => 'new',
            _ => 'other',
          });
          final body = lines.first.startsWith('PUT')
              ? 'saved'
              : jsonEncode({'id': 'abc123', 'state': 'accepted', 'who': mac});
          tls.write(
            'HTTP/1.1 200 OK\r\ncontent-length: ${utf8.encode(body).length}'
            '\r\nconnection: close\r\n\r\n$body',
          );
          unawaited(tls.flush().then((_) => tls.close(), onError: (_) {}));
        }, onError: (Object _) {});
      });
      addTearDown(() async {
        for (final socket in held) {
          socket.destroy();
        }
        await server.close();
      });
      return (
        base: Uri.parse('https://127.0.0.1:${server.port}'),
        heard: heard,
      );
    }

    test('the key changes while a request to a device of the old key is '
        'being connected: that device never hears the new bearer, nor any '
        'request at all', () async {
      // What the controller gives: both change together, with the key.
      var identity = testIdentity;
      var bearer = 'old-bearer';
      // Reset encryption, while the connection to the old device is being made:
      // it has taken the connection and holds its handshake back.
      final old = await oldDevice(
        const Duration(milliseconds: 800),
        taken: () {
          identity = otherIdentity;
          bearer = 'new-bearer';
        },
      );
      final sender = PeerClient(
        access: () => (identity: identity, bearer: bearer),
      );
      addTearDown(sender.close);

      final reply = await ask(sender, old.base);
      expect(old.heard, isNot(contains('new')));
      expect(old.heard, isEmpty);
      expect(reply, isNull);
    });

    test(
      '…and an upload that is being connected then sends nothing either',
      () async {
        var identity = testIdentity;
        var bearer = 'old-bearer';
        final old = await oldDevice(
          const Duration(milliseconds: 800),
          taken: () {
            identity = otherIdentity;
            bearer = 'new-bearer';
          },
        );
        final sender = PeerClient(
          access: () => (identity: identity, bearer: bearer),
        );
        addTearDown(sender.close);

        final outcome = await sender.upload(
          old.base,
          makeFile('a.txt', utf8.encode('hello')),
          'abc123',
        );
        expect(old.heard, isNot(contains('new')));
        expect(old.heard, isEmpty);
        expect(outcome, UploadOutcome.networkError);
      },
    );

    test('a new key, a new connection', () async {
      var key = testIdentity;
      final sender = PeerClient(access: () => (identity: key, bearer: 't0k'));
      addTearDown(sender.close);
      final before = await yesServer(testIdentity.serverContext());
      expect(await ask(sender, before.base), isNotNull);

      // The other device starts over with a new key and comes back on the
      // same port, and this device gets that key too.
      final port = before.server.port;
      await before.server.close(force: true);
      final after = await yesServer(otherIdentity.serverContext(), port: port);
      key = otherIdentity;
      expect((await ask(sender, after.base))!.state, OfferState.accepted);
      expect(after.requests(), 1);
      // Its connection stays open for the next request.
      await eventually(() => after.server.connectionsInfo().idle == 1);

      // Back to the old key: that open connection was checked against the
      // other one, so it is closed and not used again.
      key = testIdentity;
      expect(await ask(sender, after.base), isNull);
      expect(after.requests(), 1);
      await eventually(() => after.server.connectionsInfo().total == 0);
    });
  });

  group('a device that takes the connection and never answers its TLS', () {
    /// A listener that takes every connection and says nothing. [ended]
    /// counts the connections that the other side has closed.
    Future<({int port, int Function() taken, int Function() ended})>
    mute() async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final held = <Socket>[];
      final ended = <Socket>{};
      server.listen((socket) {
        held.add(socket);
        socket.listen(
          (_) {},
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
        port: server.port,
        taken: () => held.length,
        ended: () => ended.length,
      );
    }

    test('is given up within the limit, which counts the handshake, and the '
        'connection is closed, not left open', () async {
      final device = await mute();
      final http = circleClient(
        testIdentity,
        connectTimeout: const Duration(milliseconds: 300),
      );
      addTearDown(() => http.close(force: true));
      final watch = Stopwatch()..start();
      await expectLater(
        http.getUrl(Uri.parse('https://127.0.0.1:${device.port}/who')),
        throwsA(isA<SocketException>()),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      expect(device.taken(), 1);
      await eventually(() => device.ended() == 1);
    });

    test('has the whole of that limit, though an address where nobody takes '
        'the connection has less', () async {
      final device = await mute();
      final http = circleClient(
        testIdentity,
        connectTimeout: const Duration(milliseconds: 900),
        reachTimeout: const Duration(milliseconds: 200),
      );
      addTearDown(() => http.close(force: true));
      final watch = Stopwatch()..start();
      await expectLater(
        http.getUrl(Uri.parse('https://127.0.0.1:${device.port}/who')),
        throwsA(isA<SocketException>()),
      );
      expect(watch.elapsedMilliseconds, inInclusiveRange(800, 2500));
      if (!Platform.isMacOS) return;
      // Nobody has this address on a Mac, and nothing sent there leaves it.
      watch.reset();
      await expectLater(
        http.getUrl(Uri.parse('https://127.0.0.2:${device.port}/who')),
        throwsA(isA<SocketException>()),
      );
      expect(watch.elapsedMilliseconds, inInclusiveRange(150, 800));
    });

    test('a client closed while it waits closes the connection too', () async {
      final device = await mute();
      final http = circleClient(
        testIdentity,
        connectTimeout: const Duration(seconds: 20),
      );
      final asking = http.getUrl(
        Uri.parse('https://127.0.0.1:${device.port}/who'),
      );
      await eventually(() => device.taken() == 1);
      http.close(force: true);
      await expectLater(asking, throwsA(anything));
      await eventually(() => device.ended() == 1);
    });

    test('the key changes while an upload waits for such a device: its '
        'connection is closed at once, and the upload, stopped with the '
        'send, ends at once, not at the connect limit', () async {
      final device = await mute();
      var identity = testIdentity;
      var bearer = 'old-bearer';
      // Stands for the app, which tells of each change of its settings.
      final app = ValueNotifier(0);
      addTearDown(app.dispose);
      final sender = PeerClient(
        access: () => (identity: identity, bearer: bearer),
        keyChanges: app,
        connectTimeout: const Duration(seconds: 2),
      );
      addTearDown(sender.close);
      final stop = CancelSignal();
      // As the send controller does: a new key stops the send under way.
      app.addListener(() {
        if (!identical(identity, testIdentity)) stop.cancel();
      });
      final uploading = sender.upload(
        Uri.parse('https://127.0.0.1:${device.port}'),
        makeFile('a.txt', utf8.encode('hello')),
        'abc123',
        cancel: stop,
      );
      await eventually(() => device.taken() == 1);
      // A change of another setting leaves the connection alone.
      app.value++;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(device.ended(), 0);

      final watch = Stopwatch()..start();
      identity = otherIdentity;
      bearer = 'new-bearer';
      app.value++;

      expect(await uploading, UploadOutcome.cancelled);
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 300)));
      await eventually(() => device.ended() == 1);
    });
  });

  group('adding a device', () {
    const guest = Peer(id: 'a1b2c3d4e5f60011', name: 'Pixel 8');
    const hostPeer = Peer(id: 'c0ffee0000000001', name: 'MacBook Pro');
    const digits = '418205';
    // The key of the test circle: the adding device shows its certificate.
    final key = CircleKey(List.generate(32, (i) => i));
    final share = Uint8List(65);
    late JoinHost? host;
    late Receiver adding;
    late PeerClient keyless;

    setUp(() async {
      host = null;
      adding = await Receiver.start(
        security: testIdentity.serverContext(),
        folder: () => Directory('${tmp.path}/in'),
        token: () => key.bearer,
        tag: () => key.tag,
        me: () => hostPeer,
        decide: (_) => true,
        joining: () => host != null,
        join: () => host,
        port: 0,
        address: InternetAddress.loopbackIPv4,
        log: (_) {},
      );
      keyless = PeerClient(access: () => null);
    });

    tearDown(() async {
      keyless.close();
      await adding.close();
    });

    Uri hostBase() => Uri.parse('http://127.0.0.1:${adding.port}');
    JoinGuest guestWith(String digits) =>
        JoinGuest(digits: digits, me: guest, host: hostPeer);

    test('joinStart and joinFinish reach the host without a key, and map '
        '403/404/409/410', () async {
      // 404: nothing is being added there.
      await expectLater(
        keyless.joinStart(hostBase(), guest, guestWith(digits).share),
        throwsA(isA<JoinClosed>()),
      );
      await expectLater(
        keyless.joinFinish(hostBase(), 'abc123', Uint8List(32)),
        throwsA(isA<JoinClosed>()),
      );

      // 403: other digits.
      host = JoinHost(digits: digits, me: hostPeer, key: key);
      final wrong = guestWith('999999');
      final tried = await keyless.joinStart(hostBase(), guest, wrong.share);
      await expectLater(
        keyless.joinFinish(hostBase(), tried.session, wrong.confirmFor(tried)),
        throwsA(isA<JoinNoMatch>()),
      );

      // 409: a handshake is running.
      final right = guestWith(digits);
      final start = await keyless.joinStart(hostBase(), guest, right.share);
      await expectLater(
        keyless.joinStart(hostBase(), guest, guestWith(digits).share),
        throwsA(isA<JoinBusy>()),
      );

      // The right digits: the key comes over.
      final finish = await keyless.joinFinish(
        hostBase(),
        start.session,
        right.confirmFor(start),
      );
      expect(right.open(finish), key);
      expect(host!.state, JoinHostState.added);

      // 410: closed, now that the key was handed over.
      await expectLater(
        keyless.joinStart(hostBase(), guest, guestWith(digits).share),
        throwsA(isA<JoinClosed>()),
      );
    });

    test('no bearer goes along, and each body is the request of its '
        'step', () async {
      reply(JoinStart(session: 's1', share: share).toJson(), who: false);
      final start = await client.joinStart(stubBase(), guest, share);
      expect(start.session, 's1');
      expect(seen.method, 'POST');
      expect(seen.segments, ['join', 'start']);
      expect(seen.headers.containsKey('authorization'), isFalse);
      expect(
        jsonDecode(utf8.decode(seen.body)),
        JoinStartRequest(from: guest, share: share).toJson(),
      );

      final confirm = Uint8List(32);
      reply(
        JoinFinish(
          confirm: confirm,
          nonce: Uint8List(12),
          sealed: Uint8List(48),
        ).toJson(),
        who: false,
      );
      await client.joinFinish(stubBase(), 's1', confirm);
      expect(seen.segments, ['join', 'finish']);
      expect(seen.headers.containsKey('authorization'), isFalse);
      expect(
        jsonDecode(utf8.decode(seen.body)),
        JoinFinishRequest(session: 's1', confirm: confirm).toJson(),
      );
    });

    test('any other answer is an HttpException that names only its '
        'status', () async {
      for (final status in [400, 408, 500, 503, 201, 303]) {
        reply('${'s' * 32} what the host said', status: status);
        await expectLater(
          client.joinStart(stubBase(), guest, share),
          throwsA(
            isA<HttpException>()
                .having((e) => e.message, 'message', 'status $status')
                .having((e) => e.uri, 'uri', isNull),
          ),
          reason: '$status',
        );
      }
    });

    test('a 200 that is not an answer, or is longer than 4 kB, is a '
        'FormatException that quotes none of it', () async {
      const session = '00112233445566778899aabbccddeeff';
      final whole = jsonEncode(JoinStart(session: session, share: share));
      for (final body in [
        'not json',
        '[]',
        '{"session":"$session","share":"AAAA"}',
        // Cut short where the session ends, which the error would show.
        '{"share":"${base64.encode(share)}","session":"$session',
        '{"pad":"${'x' * 5000}",${whole.substring(1)}',
      ]) {
        replyStatus = 200;
        replyBody = utf8.encode(body);
        await expectLater(
          client.joinStart(stubBase(), guest, share),
          throwsA(
            isA<FormatException>().having(
              (e) => '$e',
              'text',
              allOf(isNot(contains(session)), isNot(contains('not json'))),
            ),
          ),
          reason: body.length > 100 ? 'the long one' : body,
        );
      }
      replyStatus = 200;
      replyBody = [0xff, 0xfe, 0x00, 0x80];
      await expectLater(
        client.joinFinish(stubBase(), session, Uint8List(32)),
        throwsA(isA<FormatException>()),
      );
      reply({kConfirmKey: base64.encode(Uint8List(32))}, who: false);
      await expectLater(
        client.joinFinish(stubBase(), session, Uint8List(32)),
        throwsA(isA<FormatException>()),
      );
    });

    test('a host that does not answer within the time of a step is a '
        'TimeoutException', () async {
      expect(keyless.joinTimeout, kJoinStepTimeout);
      final mute = await tlsListener();
      final held = <Socket>[];
      mute.listen((socket) {
        held.add(socket);
        socket.listen((_) {}, onError: (Object _) {});
      });
      addTearDown(() async {
        for (final socket in held) {
          socket.destroy();
        }
        await mute.close();
      });
      final quick = PeerClient(
        access: () => null,
        joinTimeout: const Duration(milliseconds: 300),
      );
      addTearDown(quick.close);
      final watch = Stopwatch()..start();
      await expectLater(
        quick.joinStart(
          Uri.parse('http://127.0.0.1:${mute.port}'),
          guest,
          share,
        ),
        throwsA(isA<TimeoutException>()),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('nothing listening is a SocketException', () async {
      await expectLater(
        keyless.joinStart(await closedBase(), guest, share),
        throwsA(isA<SocketException>()),
      );
    });
  });

  group('a signal to stop', () {
    test('is on once it is turned on, and stays on', () async {
      final signal = CancelSignal();
      var heard = false;
      unawaited(signal.whenCancelled.then((_) => heard = true));
      expect(signal.cancelled, isFalse);
      signal.cancel();
      signal.cancel();
      expect(signal.cancelled, isTrue);
      await pumpEventQueue();
      expect(heard, isTrue);
    });

    test('one made under another is on at once when that one is, and '
        'whoever waits for it hears', () async {
      final above = CancelSignal();
      final part = CancelSignal(above);
      var heard = false;
      unawaited(part.whenCancelled.then((_) => heard = true));
      expect(part.cancelled, isFalse);
      above.cancel();
      expect(part.cancelled, isTrue);
      await pumpEventQueue();
      expect(heard, isTrue);
    });

    test('turned on by itself, it leaves the one above alone', () async {
      final above = CancelSignal();
      final part = CancelSignal(above);
      part.cancel();
      await pumpEventQueue();
      expect(part.cancelled, isTrue);
      expect(above.cancelled, isFalse);
    });
  });

  group('fileName', () {
    test('the last part of the path', () {
      expect(fileName(File('/x/y/Shot 1.png')), 'Shot 1.png');
      expect(fileName(File('Shot 1.png')), 'Shot 1.png');
    });

    test('a Windows path: a backslash ends a folder\'s name too', () {
      expect(fileName(File(r'C:\a\b.png')), 'b.png');
      expect(fileName(File(r'C:\a\Shot 1 (2).tar.gz')), 'Shot 1 (2).tar.gz');
      // What a text is sent as: a folder the system named, then `/name`.
      expect(
        fileName(File(r'C:\Temp\text1/Text 2026-11-29 12.30.05.txt')),
        'Text 2026-11-29 12.30.05.txt',
      );
      expect(fileName(File(r'C:/a\b.png')), 'b.png');
    });
  });
}
