import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/local_store.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync/src/sync_incoming.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'tls_helpers.dart';

/// The receiving side of auto-sync in the app, against the real
/// receiver on this machine: the questions, the answers, the book in
/// the database, and the one action after a batch.
class Sink implements SyncArrivalSink {
  final arrivals = <SyncArrival>[];

  @override
  void arrived(SyncArrival arrival) => arrivals.add(arrival);
}

const pixel = Peer(id: 'aaaaaaaaaaaaaa01', name: 'Pixel 8');
const ipad = Peer(id: 'aaaaaaaaaaaaaa02', name: 'iPad');
const rule = '00000000000000c1';
const rule2 = '00000000000000c2';

void main() {
  late Directory tmp;
  late Directory dest;
  late Directory src;
  late File dbFile;
  late LocalStore store;
  late SyncIncoming incoming;
  late Receiver receiver;
  late PeerClient client;
  late Sink sink;
  late List<IncomingQuestion> asked;
  late List<String> sources;
  late Uri base;
  var changes = 0;

  Future<void> open() async {
    store = LocalStore.open(dbFile, log: (_) {})!;
    incoming =
        SyncIncoming(
            store: store.sync,
            circle: () => 'tag',
            receivingFolder: () => dest.path,
            now: () => DateTime.utc(2026, 12, 15, 10),
          )
          ..sink = sink
          ..onQuestion = asked.add
          ..sources = (() => sources)
          ..addListener(() => changes++);
    receiver = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: () => dest,
      token: () => 't0k',
      tag: () => 'tag',
      me: () => const Peer(id: 'bbbbbbbbbbbbbb01', name: 'MacBook Pro'),
      decide: (_) => false,
      port: 0,
      address: InternetAddress.loopbackIPv4,
      progressEvery: Duration.zero,
      log: (_) {},
      syncBook: incoming.bookFor('tag'),
    );
    receiver.syncEvents.listen(incoming.onEvent);
    base = Uri.parse('https://127.0.0.1:${receiver.port}');
  }

  Future<void> close() async {
    await receiver.close();
    store.close();
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('sync_incoming_test');
    dest = Directory('${tmp.path}/in')..createSync();
    src = Directory('${tmp.path}/src')..createSync();
    dbFile = File('${tmp.path}/data/local.db');
    sink = Sink();
    asked = [];
    sources = [];
    changes = 0;
    client = PeerClient(access: () => (identity: testIdentity, bearer: 't0k'));
    await open();
  });

  tearDown(() async {
    client.close();
    await close();
    tmp.deleteSync(recursive: true);
  });

  Future<SyncReply<SyncAnswer>> ask({
    Peer from = pixel,
    String id = rule,
    SyncScope scope = SyncScope.fresh,
    int count = 0,
    bool again = false,
    String folder = 'Screenshots',
  }) async {
    final reply = await client.syncAsk(
      base,
      SyncAsk(
        from: from,
        to: 'bbbbbbbbbbbbbb01',
        rule: id,
        folder: folder,
        scope: scope,
        count: count,
        bytes: count * 10,
        again: again,
      ),
    );
    await pumpEventQueue();
    return reply;
  }

  /// Sends [names] as one batch of the rule; what each upload came to.
  Future<List<UploadOutcome>> batch(
    List<String> names, {
    Peer from = pixel,
    String id = rule,
  }) async {
    final reply = await client.offer(
      base,
      count: names.length,
      bytes: names.length,
      kind: OfferKind.files,
      from: from,
      sync: id,
    );
    if (reply?.state != OfferState.accepted) return const [];
    final outcomes = <UploadOutcome>[];
    for (final name in names) {
      final file = File('${src.path}/$name')..writeAsStringSync('x');
      outcomes.add(
        await client.upload(
          base,
          file,
          reply!.id!,
          delivery: 'd-${name.replaceAll('.', '_')}',
        ),
      );
    }
    await client.done(base, reply!.id!);
    await pumpEventQueue();
    return outcomes;
  }

  test('with a database the device says that it can; a question is kept, '
      'shown once and answered "asking"', () async {
    expect((await client.whoSyncs(base))!.sync, isTrue);
    final reply = await ask(count: 3);
    expect(reply.reply!.state, SyncState.asking);
    expect(asked, hasLength(1));
    final question = incoming.questions.single;
    expect(question.sender, pixel);
    expect(question.folder, 'Screenshots');
    expect(question.scope, SyncScope.fresh);
    expect((question.count, question.bytes, question.wider), (3, 30, false));
    expect(question.destination, '${dest.path}/Screenshots');
    expect(incoming.folders, isEmpty);
    // Asked again, and with another count: no new prompt.
    await ask(count: 3);
    await ask(count: 5);
    expect(asked, hasLength(1));
    expect(incoming.questions.single.count, 5);
  });

  test('allow: files of the rule are taken without asking into the '
      'folder, counted, and told once for a batch', () async {
    await ask();
    expect(incoming.allow(pixel.id, rule), isNull);
    expect(incoming.questions, isEmpty);
    expect((await ask()).reply!.state, SyncState.allowed);
    expect(await batch(['a.png', 'b.png', 'c.png']), [
      UploadOutcome.saved,
      UploadOutcome.saved,
      UploadOutcome.saved,
    ]);
    expect(File('${dest.path}/Screenshots/a.png').existsSync(), isTrue);
    final folder = incoming.folders.single;
    expect(folder.state, SyncState.allowed);
    expect(folder.saved, 3);
    expect(folder.destination, '${dest.path}/Screenshots');
    expect(folder.after, AfterArrival.notify);
    expect(sink.arrivals, hasLength(1));
    expect(sink.arrivals.single.names, ['a.png', 'b.png', 'c.png']);
    expect(sink.arrivals.single.action, AfterArrival.notify);
    expect(sink.arrivals.single.folderName, 'Screenshots');
    expect(incoming.receiving, isNull);
    expect(incoming.savedFiles(pixel.id, rule), hasLength(3));
  });

  test('the same deliveries again, after a restart of the app: nothing is '
      'written, nothing is counted, nothing is told', () async {
    await ask();
    incoming.allow(pixel.id, rule);
    await batch(['a.png']);
    File('${dest.path}/Screenshots/a.png').deleteSync();
    await close();
    sink.arrivals.clear();
    await open();
    expect(incoming.folders.single.state, SyncState.allowed);
    expect(await batch(['a.png']), [UploadOutcome.saved]);
    expect(Directory('${dest.path}/Screenshots').listSync(), isEmpty);
    expect(incoming.folders.single.saved, 1);
    expect(sink.arrivals, isEmpty);
  });

  test('the destination and the choice after arrival are the user\'s: '
      'open on a computer, quiet tells nothing', () async {
    await ask();
    final other = '${tmp.path}/Pictures/From phone';
    expect(
      incoming.allow(
        pixel.id,
        rule,
        destination: other,
        after: AfterArrival.open,
      ),
      isNull,
    );
    await batch(['a.png']);
    expect(File('$other/a.png').existsSync(), isTrue);
    expect(sink.arrivals.single.action, AfterArrival.open);
    expect(sink.arrivals.single.directory.path, other);

    incoming.changeAfterArrival(pixel.id, rule, AfterArrival.quiet);
    await batch(['b.png']);
    expect(sink.arrivals, hasLength(1));
    expect(incoming.folders.single.saved, 2);

    // Another folder for what comes from now on; what was saved stays.
    final third = '${tmp.path}/Third';
    expect(incoming.changeDestination(pixel.id, rule, third), isNull);
    await batch(['c.png']);
    expect(File('$third/c.png').existsSync(), isTrue);
    expect(File('$other/a.png').existsSync(), isTrue);
    expect(incoming.folders.single.destination, third);
  });

  test('a later change of the receiving folder does not move an allowed '
      'folder', () async {
    await ask();
    incoming.allow(pixel.id, rule);
    final was = dest;
    dest = Directory('${tmp.path}/elsewhere')..createSync();
    await batch(['a.png']);
    expect(File('${was.path}/Screenshots/a.png').existsSync(), isTrue);
  });

  test('decline: nothing is taken, and the user is not asked again '
      'unless the sender asks by hand', () async {
    await ask();
    expect(incoming.decline(pixel.id, rule), isNull);
    expect((await ask()).reply!.state, SyncState.declined);
    expect(await batch(['a.png']), isEmpty);
    expect(asked, hasLength(1));
    expect(incoming.questions, isEmpty);
    expect(incoming.folders.single.state, SyncState.declined);
    await ask(again: true);
    expect(asked, hasLength(2));
    expect(incoming.questions, hasLength(1));
  });

  test('stop receiving revokes at once and keeps the files', () async {
    await ask();
    incoming.allow(pixel.id, rule);
    await batch(['a.png']);
    expect(incoming.stopReceiving(pixel.id, rule), isNull);
    expect(await batch(['b.png']), isEmpty);
    expect((await ask()).reply!.state, SyncState.stopped);
    expect(File('${dest.path}/Screenshots/a.png').existsSync(), isTrue);
    expect(incoming.folders.single.state, SyncState.stopped);
    expect(incoming.folders.single.saved, 1);
  });

  test('the earlier files are a question of their own: no leaves the new '
      'files allowed', () async {
    await ask();
    incoming.allow(pixel.id, rule);
    final reply = await ask(scope: SyncScope.all, count: 42);
    expect(reply.reply!.scope, SyncScope.fresh);
    expect(reply.reply!.wider, SyncWider.asking);
    final question = incoming.questions.single;
    expect(
      (question.wider, question.scope, question.count),
      (true, SyncScope.all, 42),
    );
    expect(asked, hasLength(2));
    incoming.decline(pixel.id, rule);
    expect(incoming.folders.single.state, SyncState.allowed);
    expect(await batch(['a.png']), [UploadOutcome.saved]);
  });

  test('the sender ends the rule: the question closes, the folder is '
      'marked, and it can be taken out of the list', () async {
    await ask();
    expect(
      await client.syncEnd(base, rule, const SyncEnd(from: pixel)),
      isTrue,
    );
    await pumpEventQueue();
    expect(incoming.questions, isEmpty);
    expect(incoming.folders.single.state, SyncState.ended);
    expect(incoming.dismiss(pixel.id, rule), isNull);
    expect(incoming.folders, isEmpty);
  });

  test('a permission is for one sender and one rule: another device, or '
      'another folder, is asked about by itself', () async {
    await ask();
    incoming.allow(pixel.id, rule);
    expect((await ask(from: ipad)).reply!.state, SyncState.asking);
    expect((await ask(id: rule2)).reply!.state, SyncState.asking);
    expect(await batch(['a.png'], from: ipad), isEmpty);
    expect(await batch(['a.png'], id: rule2), isEmpty);
    expect(incoming.questions, hasLength(2));
  });

  test('at most ten questions are open: a further one is answered '
      '"asking", not kept and not shown, until there is room', () async {
    String id(int n) => '00000000000000${n.toRadixString(16).padLeft(2, '0')}';
    for (var n = 1; n <= 10; n++) {
      await ask(id: id(n));
    }
    expect(incoming.questions, hasLength(10));
    expect(asked, hasLength(10));
    final over = await ask(id: id(11));
    expect(over.reply!.state, SyncState.asking);
    expect(incoming.questions, hasLength(10));
    expect(asked, hasLength(10));
    incoming.decline(pixel.id, id(1));
    await ask(id: id(11));
    expect(incoming.questions, hasLength(10));
    expect(asked, hasLength(11));
    expect(asked.last.rule, id(11));
  });

  test(
    'a folder that this device copies from cannot be a destination',
    () async {
      final source = Directory('${tmp.path}/Pictures')..createSync();
      sources = [source.path];
      await ask();
      expect(
        incoming.allow(pixel.id, rule, destination: '${source.path}/In'),
        IncomingRefusal.overlap,
      );
      expect(incoming.questions, hasLength(1));
      expect(incoming.allow(pixel.id, rule), isNull);
      expect(
        incoming.changeDestination(pixel.id, rule, tmp.path),
        IncomingRefusal.overlap,
      );
      expect(incoming.destinations, ['${dest.path}/Screenshots']);
    },
  );

  test('a phone has no "open folder": it counts as "notify"', () async {
    final phone = SyncIncoming(
      store: store.sync,
      circle: () => 'tag',
      receivingFolder: () => dest.path,
      canOpenFolder: false,
    );
    await ask();
    phone.allow(pixel.id, rule, after: AfterArrival.open);
    expect(phone.folders.single.after, AfterArrival.notify);
  });

  test('without a database the device does not say that it can, and '
      'takes nothing for a rule', () async {
    final none = SyncIncoming(
      store: null,
      circle: () => 'tag',
      receivingFolder: () => dest.path,
    );
    expect(none.available, isFalse);
    expect(none.bookFor('tag'), isNull);
    expect(none.questions, isEmpty);
    expect(none.allow(pixel.id, rule), IncomingRefusal.unavailable);
  });

  test('an old receiver (no book) does not say sync', () async {
    final old = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: () => dest,
      token: () => 't0k',
      tag: () => 'tag',
      me: () => const Peer(id: 'bbbbbbbbbbbbbb09', name: 'MacBook Pro'),
      decide: (_) => false,
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: (_) {},
    );
    addTearDown(old.close);
    final at = Uri.parse('https://127.0.0.1:${old.port}');
    expect((await client.whoSyncs(at))!.sync, isFalse);
    expect(
      (await client.syncAsk(
        at,
        SyncAsk(
          from: pixel,
          to: 'bbbbbbbbbbbbbb09',
          rule: rule,
          folder: 'Screenshots',
          scope: SyncScope.fresh,
          count: 0,
          bytes: 0,
        ),
      )).cannot,
      isTrue,
    );
  });
}
