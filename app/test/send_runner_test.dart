import 'package:screensync/src/l10n.dart';

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync_protocol/protocol.dart';

const me = Peer(id: 'p1', name: 'Phone');
const macPeer = Peer(id: 'mac1', name: 'Mac');
const stranger = Peer(id: 'pc9', name: 'Some PC');

/// Stands in for the Wi-Fi and the other device: answers from scripts and
/// records every call.
class FakeNet {
  FakeNet({
    this.found,
    this.offers = const {},
    this.checks = const [],
    this.outcomes = const [],
  });

  final Uri? found;

  /// The answer to a request, per address; no entry means no usable answer.
  final Map<Uri, OfferReply> offers;

  /// Answers to "where does the request stand", in order; once used up the
  /// receiver keeps saying `asking`.
  final List<OfferState?> checks;
  final List<UploadOutcome> outcomes;

  final finds = <String>[];
  final offerCalls = <(Uri, int, int, Duration)>[];
  final asked = <(OfferKind, Peer, String?)>[];
  final doneCalls = <(Uri, String)>[];
  final uploads = <(Uri, String, String)>[];
  int _checked = 0;
  int _answered = 0;

  Future<Uri?> find(String id) async {
    finds.add(id);
    return found;
  }

  Future<OfferReply?> offer(
    Uri base, {
    required int count,
    required int bytes,
    required OfferKind kind,
    required Peer from,
    String? to,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    asked.add((kind, from, to));
    offerCalls.add((base, count, bytes, timeout));
    return offers[base];
  }

  Future<OfferState?> check(Uri base, String id) async =>
      _checked < checks.length ? checks[_checked++] : OfferState.asking;

  Future<void> done(Uri base, String id) async => doneCalls.add((base, id));

  Future<UploadOutcome> upload(Uri base, File file, String id) async {
    uploads.add((base, fileName(file), id));
    return outcomes[_answered++];
  }
}

void main() {
  const saved = UploadOutcome.saved;
  const failed = UploadOutcome.failed;
  const networkError = UploadOutcome.networkError;
  const yes = OfferReply(OfferState.accepted, 'r1', macPeer);
  const asking = OfferReply(OfferState.asking, 'r1', macPeer);
  final here = Uri.parse('http://192.168.1.23:8765');
  final before = Uri.parse('http://192.168.1.50:8765');
  final target = SavedDevice(id: 'mac1', name: 'Mac', address: before);
  const notFound =
      'Mac wasn’t found. Check that both devices use the same Wi-Fi and '
      'code, and open File Syncer on Mac.';

  late Directory tmp;
  late List<String> statuses;
  late List<Uri> reached;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('send_runner_test');
    statuses = [];
    reached = [];
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  List<File> files(List<String> names) => [
    for (final n in names) File('${tmp.path}/$n')..writeAsBytesSync([1, 2, 3]),
  ];

  SendRunner runnerFor(FakeNet net, {Future<bool> Function()? vpnOn}) =>
      SendRunner(
        me: () => me,
        strings: () => en,
        find: net.find,
        offer: net.offer,
        check: net.check,
        done: net.done,
        upload: net.upload,
        askWait: const Duration(milliseconds: 60),
        pollEvery: const Duration(milliseconds: 10),
        vpnOn: vpnOn,
      );

  Future<SendResult> run(
    FakeNet net,
    List<String> names, {
    OfferKind kind = OfferKind.files,
    SavedDevice? to,
    Future<bool> Function()? vpnOn,
  }) => runnerFor(net, vpnOn: vpnOn).run(
    files(names),
    kind: kind,
    target: to ?? target,
    onStatus: statuses.add,
    onReached: (a) async => reached.add(a),
  );

  test('sends to the found address, naming itself and the device it '
      'wants', () async {
    final net = FakeNet(
      found: here,
      offers: {here: yes},
      outcomes: [saved, saved],
    );
    final result = await run(net, ['a.pdf', 'b.pdf']);
    expect(result.message(en), 'Sent 2 to Mac.');
    expect(net.finds, ['mac1']);
    expect(net.asked.single, (OfferKind.files, me, 'mac1'));
    expect(net.offerCalls.single.$1, here);
    expect((net.offerCalls.single.$2, net.offerCalls.single.$3), (2, 6));
    expect(net.uploads, [(here, 'a.pdf', 'r1'), (here, 'b.pdf', 'r1')]);
    expect(net.doneCalls, [(here, 'r1')]);
    expect(reached, [here]);
    expect(statuses, [
      'Looking for Mac…',
      'Sending 1 of 2…',
      'Sending 2 of 2…',
    ]);
  });

  test('falls back to the last address', () async {
    final net = FakeNet(offers: {before: yes}, outcomes: [saved]);
    final result = await run(net, ['a.pdf']);
    expect(result.message(en), 'Sent 1 to Mac.');
    expect(net.offerCalls.single.$1, before);
    expect(net.offerCalls.single.$4, const Duration(seconds: 5));
    expect(reached, [before]);
  });

  test('two addresses to try → 3 s each', () async {
    final net = FakeNet(found: here, offers: {before: yes}, outcomes: [saved]);
    await run(net, ['a.pdf']);
    expect(net.offerCalls.map((c) => (c.$1, c.$4)), [
      (here, const Duration(seconds: 3)),
      (before, const Duration(seconds: 3)),
    ]);
  });

  test('nothing found and no last address → not found, nothing '
      'asked', () async {
    final net = FakeNet();
    final result = await run(net, [
      'a.pdf',
    ], to: const SavedDevice(id: 'mac1', name: 'Mac'));
    expect(result.end, SendEnd.notFound);
    expect(result.message(en), notFound);
    expect(net.offerCalls, isEmpty);
  });

  test('an answer from a different device counts as not found', () async {
    final net = FakeNet(
      offers: {before: const OfferReply(OfferState.accepted, 'r9', stranger)},
    );
    final result = await run(net, ['a.pdf']);
    expect(result.message(en), notFound);
    expect(net.uploads, isEmpty);
    expect(reached, isEmpty);
  });

  test('the right device at the second address is used and reported with '
      'onReached', () async {
    final net = FakeNet(
      found: here,
      offers: {
        here: const OfferReply(OfferState.accepted, 'r9', stranger),
        before: yes,
      },
      outcomes: [saved],
    );
    final result = await run(net, ['a.pdf']);
    expect(result.message(en), 'Sent 1 to Mac.');
    expect(net.uploads.single.$1, before);
    expect(reached, [before]);
  });

  test('state other → not found', () async {
    final net = FakeNet(
      offers: {before: const OfferReply(OfferState.other, null, macPeer)},
    );
    expect((await run(net, ['a.pdf'])).message(en), notFound);
    expect(net.uploads, isEmpty);
  });

  test('busy → "Mac is busy. Try again in a moment."', () async {
    final net = FakeNet(
      offers: {before: const OfferReply(OfferState.busy, null, macPeer)},
    );
    final result = await run(net, ['a.pdf']);
    expect(result.end, SendEnd.busy);
    expect(result.message(en), 'Mac is busy. Try again in a moment.');
    expect(net.uploads, isEmpty);
  });

  test('declined', () async {
    final net = FakeNet(
      offers: {before: const OfferReply(OfferState.declined, 'r1', macPeer)},
    );
    final result = await run(net, ['a.pdf']);
    expect(result.message(en), 'Declined on Mac.');
    expect(result.ok, isFalse);
  });

  test('asking, then accepted: waits, then sends', () async {
    final net = FakeNet(
      offers: {before: asking},
      checks: [OfferState.asking, null, OfferState.accepted],
      outcomes: [saved],
    );
    final result = await run(net, ['a.pdf']);
    expect(result.message(en), 'Sent 1 to Mac.');
    expect(result.ok, isTrue);
    expect(statuses, [
      'Looking for Mac…',
      'Waiting for an answer on Mac…',
      'Sending 1 of 1…',
    ]);
  });

  test('asking, then declined', () async {
    final net = FakeNet(
      offers: {before: asking},
      checks: [OfferState.declined],
    );
    expect((await run(net, ['a.pdf'])).message(en), 'Declined on Mac.');
  });

  test('no answer after askWait → "No answer from Mac", done is '
      'called', () async {
    final net = FakeNet(offers: {before: asking});
    final result = await run(net, ['a.pdf']);
    expect(result.end, SendEnd.noAnswer);
    expect(result.message(en), 'No answer from Mac.');
    expect(net.doneCalls, [(before, 'r1')]);
    expect(net.uploads, isEmpty);
  });

  test('the request gone while waiting → no answer', () async {
    final net = FakeNet(offers: {before: asking}, checks: [OfferState.gone]);
    expect((await run(net, ['a.pdf'])).message(en), 'No answer from Mac.');
  });

  test('unavailable → "Mac can\'t save files"', () async {
    final net = FakeNet(
      offers: {before: const OfferReply(OfferState.unavailable, null, macPeer)},
    );
    expect((await run(net, ['a.pdf'])).message(en), 'Mac can’t save files.');
  });

  test('not found with a VPN → the VPN message', () async {
    final result = await run(FakeNet(), ['a.pdf'], vpnOn: () async => true);
    expect(
      result.message(en),
      'Mac wasn’t found. A VPN is on and may be hiding it. Turn off the '
      'VPN or exclude File Syncer in its settings.',
    );
  });

  test('a VPN check that fails leaves the plain message', () async {
    final result = await run(FakeNet(), [
      'a.pdf',
    ], vpnOn: () async => throw StateError('no interfaces'));
    expect(result.message(en), notFound);
  });

  test('"Sent 4, failed 1": a file that failed doesn\'t stop the '
      'others', () async {
    final net = FakeNet(
      offers: {before: yes},
      outcomes: [saved, saved, failed, saved, saved],
    );
    final result = await run(net, ['a', 'b', 'c', 'd', 'e']);
    expect(result.message(en), 'Sent 4 files. 1 file could not be sent.');
    expect(result.ok, isFalse);
    expect((result.sent, result.failed), (4, 1));
    expect(net.uploads.map((u) => u.$2), ['a', 'b', 'c', 'd', 'e']);
    expect(net.doneCalls, [(before, 'r1')]);
  });

  test('text: status "Sending text…", result "Text sent"', () async {
    final net = FakeNet(offers: {before: yes}, outcomes: [saved]);
    final result = await run(net, [
      'Text 2026-11-29 12.30.05.txt',
    ], kind: OfferKind.text);
    expect(result.message(en), 'Text sent to Mac.');
    expect(result.ok, isTrue);
    expect(statuses.last, 'Sending text…');
    expect(net.asked.single.$1, OfferKind.text);
  });

  test('a text that failed or lost its connection → "Text not sent"', () async {
    for (final outcome in [failed, networkError]) {
      final net = FakeNet(offers: {before: yes}, outcomes: [outcome]);
      final result = await run(net, ['t.txt'], kind: OfferKind.text);
      expect(
        result.message(en),
        'Text wasn’t sent. Open Send text to try your draft again.',
      );
      expect(result.ok, isFalse);
    }
  });

  test('connection lost mid-run → "Sent 2 of 5, stopped: connection lost", '
      'done is called', () async {
    final net = FakeNet(
      offers: {before: yes},
      outcomes: [saved, saved, networkError],
    );
    final result = await run(net, ['a', 'b', 'c', 'd', 'e']);
    expect(result.end, SendEnd.connectionLost);
    expect(result.message(en), 'Sent 2 of 5. The connection was lost.');
    expect(net.uploads, hasLength(3));
    expect(net.doneCalls, [(before, 'r1')]);
    expect((result.sent, result.failed), (2, 0));
  });

  test('no files → "Nothing to send", nothing is called', () async {
    final net = FakeNet(found: here, offers: {here: yes});
    final result = await run(net, []);
    expect(result.message(en), 'Nothing to send.');
    expect(net.finds, isEmpty);
    expect(net.offerCalls, isEmpty);
    expect(statuses, isEmpty);
  });

  test('a file that vanished counts as 0 bytes in the request', () async {
    final net = FakeNet(offers: {before: yes}, outcomes: [saved, failed]);
    final list = files(['a.pdf', 'gone.pdf']);
    list[1].deleteSync();
    final result = await runnerFor(net)
        .run(list, kind: OfferKind.files, target: target);
    expect(net.offerCalls.single.$3, 3);
    expect(result.message(en), 'Sent 1 file. 1 file could not be sent.');
  });

  test('a search that never ends is cut off', () async {
    final net = FakeNet(offers: {before: yes}, outcomes: [saved]);
    final runner = SendRunner(
      me: () => me,
      strings: () => en,
      find: (_) => Completer<Uri?>().future,
      offer: net.offer,
      check: net.check,
      done: net.done,
      upload: net.upload,
      findTimeout: const Duration(milliseconds: 50),
    );
    final result = await runner
        .run(files(['a.pdf']), kind: OfferKind.files, target: target)
        .timeout(const Duration(seconds: 2));
    expect(result.message(en), 'Sent 1 to Mac.');
  });

  test('a search that fails is the same as finding nothing', () async {
    final net = FakeNet(offers: {before: yes}, outcomes: [saved]);
    final runner = SendRunner(
      me: () => me,
      strings: () => en,
      find: (_) async => throw StateError('no Wi-Fi'),
      offer: net.offer,
      check: net.check,
      done: net.done,
      upload: net.upload,
    );
    final result = await runner.run(
      files(['a.pdf']),
      kind: OfferKind.files,
      target: target,
    );
    expect(result.message(en), 'Sent 1 to Mac.');
  });

  test('status lines and results carry the device\'s name', () async {
    const pc = SavedDevice(id: 'pc2', name: "Eugene's PC");
    final result = await run(FakeNet(), ['a.pdf'], to: pc);
    expect(statuses, ["Looking for Eugene's PC…"]);
    expect(result.message(en), startsWith("Eugene's PC wasn’t found."));
  });
}
