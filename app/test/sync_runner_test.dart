import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/last_address.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync/src/scanner.dart';
import 'package:screensync/src/sent_list.dart';
import 'package:screensync/src/sync_runner.dart';
import 'package:screensync_protocol/protocol.dart';

/// Stands in for Bonjour and the Mac: answers from scripts and records every
/// call.
class FakeNet {
  FakeNet({
    this.found,
    this.offers = const {},
    this.checks = const [],
    this.outcomes = const [],
  });

  final Uri? found;

  /// The Mac's answer to a request, per address; no entry means no usable
  /// answer.
  final Map<Uri, OfferReply> offers;

  /// Answers to "where does the request stand", in order; once used up the
  /// Mac keeps saying `asking`. A `null` is a check that got no answer.
  final List<OfferState?> checks;
  final List<UploadOutcome> outcomes;

  int discoverCalls = 0;
  final offerCalls = <(Uri, int, int, Duration)>[];
  final checkCalls = <(Uri, String)>[];
  final doneCalls = <(Uri, String)>[];
  final uploads = <(Uri, String, String)>[];
  int _checked = 0;
  int _answered = 0;

  Future<Uri?> discover() async {
    discoverCalls++;
    return found;
  }

  /// The kind, sender and intended device of each request.
  final asked = <(OfferKind, Peer, String?)>[];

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

  Future<OfferState?> check(Uri base, String id) async {
    checkCalls.add((base, id));
    return _checked < checks.length ? checks[_checked++] : OfferState.asking;
  }

  Future<void> done(Uri base, String id) async => doneCalls.add((base, id));

  Future<UploadOutcome> upload(Uri base, File file, String id) async {
    uploads.add((base, fileName(file), id));
    return outcomes[_answered++];
  }
}

void main() {
  const notFound =
      'Mac not found. Make sure the phone and the Mac are on the same Wi-Fi, '
      'and that File Syncer is running on the Mac.';
  const saved = UploadOutcome.saved;
  const failed = UploadOutcome.failed;
  const networkError = UploadOutcome.networkError;
  const yes = OfferReply(OfferState.accepted, 'r1');
  const asking = OfferReply(OfferState.asking, 'r1');
  final mac = Uri.parse('http://192.168.1.23:8765');
  final oldMac = Uri.parse('http://192.168.1.50:8765');

  late Directory tmp;
  late File sentFile;
  late SentList sentList;
  late LastAddress lastAddress;
  late List<String> statuses;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('sync_runner_test');
    sentFile = File('${tmp.path}/sent.txt');
    sentList = await SentList.load(sentFile);
    lastAddress = LastAddress(File('${tmp.path}/last_mac.txt'));
    statuses = [];
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  /// Screenshots of 10 bytes each.
  List<File> files(List<String> names) => [
    for (final n in names)
      File('${tmp.path}/$n')..writeAsBytesSync(List.filled(10, 1)),
  ];

  SyncRunner runnerFor(FakeNet net) => SyncRunner(
    me: const Peer(id: 'p1', name: 'Phone'),
    discover: net.discover,
    offer: net.offer,
    check: net.check,
    done: net.done,
    upload: net.upload,
    sentList: sentList,
    lastAddress: lastAddress,
    askWait: const Duration(milliseconds: 60),
    pollEvery: const Duration(milliseconds: 10),
  );

  Future<SyncResult> run(FakeNet net, List<String> names) =>
      runnerFor(net).run(files(names), onStatus: statuses.add);

  test('no files → Nothing to sync; nothing is called', () async {
    final net = FakeNet(found: mac, offers: {mac: yes});
    final result = await run(net, []);
    expect(result.message, 'Nothing to sync');
    expect(net.discoverCalls, 0);
    expect(net.offerCalls, isEmpty);
    expect(statuses, isEmpty);
  });

  test('the request is a sync request from this device', () async {
    final net = FakeNet(found: mac, offers: {mac: yes}, outcomes: [saved]);
    await run(net, ['a.jpg']);
    expect(net.asked, [
      (OfferKind.sync, const Peer(id: 'p1', name: 'Phone'), null),
    ]);
  });

  test('status order on a normal run; marked, remembered, done once', () async {
    final net = FakeNet(
      found: mac,
      offers: {mac: yes},
      outcomes: [saved, saved],
    );
    final result = await run(net, ['a.jpg', 'b.jpg']);
    expect(result.message, 'Sent 2');
    expect(statuses, [
      'Looking for the Mac…',
      'Sending 1 of 2…',
      'Sending 2 of 2…',
    ]);
    expect(net.uploads, [(mac, 'a.jpg', 'r1'), (mac, 'b.jpg', 'r1')]);
    expect(net.doneCalls, [(mac, 'r1')]);
    final reloaded = await SentList.load(sentFile);
    expect(reloaded.length, 2);
    expect(reloaded.contains('b.jpg'), isTrue);
    expect(await lastAddress.read(), mac);
  });

  test(
    'the request carries the count and the total bytes of the files',
    () async {
      final net = FakeNet(
        found: mac,
        offers: {mac: yes},
        outcomes: [saved, saved, saved],
      );
      await run(net, ['a.jpg', 'b.jpg', 'c.jpg']);
      final (base, count, bytes, _) = net.offerCalls.single;
      expect((base, count, bytes), (mac, 3, 30));
    },
  );

  test('a file that vanished counts as 0 bytes in the request', () async {
    final net = FakeNet(
      found: mac,
      offers: {mac: yes},
      outcomes: [saved, failed],
    );
    final list = files(['a.jpg', 'b.jpg']);
    list[1].deleteSync();
    final result = await runnerFor(net).run(list);
    expect(net.offerCalls.single.$3, 10);
    expect(result.message, 'Sent 1, failed 1');
  });

  test('no usable answer from any address → Mac not found', () async {
    await lastAddress.write(oldMac);
    final net = FakeNet(found: mac);
    final result = await run(net, ['a.jpg']);
    expect(result.message, notFound);
    expect(
      [for (final c in net.offerCalls) (c.$1, c.$4)],
      [(mac, const Duration(seconds: 3)), (oldMac, const Duration(seconds: 3))],
    );
    expect(net.uploads, isEmpty);
    expect(net.doneCalls, isEmpty);
    expect(sentList.contains('a.jpg'), isFalse);
    expect(statuses, ['Looking for the Mac…']);
  });

  test('Mac not found while a VPN is on → the status says so', () async {
    await lastAddress.write(oldMac);
    final net = FakeNet(found: mac);
    var asked = 0;
    final runner = SyncRunner(
      me: const Peer(id: 'p1', name: 'Phone'),
      discover: net.discover,
      offer: net.offer,
      check: net.check,
      done: net.done,
      upload: net.upload,
      sentList: sentList,
      lastAddress: lastAddress,
      vpnOn: () async {
        asked++;
        return true;
      },
    );
    final result = await runner.run(files(['a.jpg']));
    expect(
      result.message,
      'Mac not found. A VPN is on and may be hiding the Mac. Turn it off, '
      "or exclude this app in the VPN's settings.",
    );
    expect(asked, 1);
  });

  test('the VPN is not looked at when the Mac answers', () async {
    final net = FakeNet(found: mac, offers: {mac: yes}, outcomes: [saved]);
    var asked = 0;
    final runner = SyncRunner(
      me: const Peer(id: 'p1', name: 'Phone'),
      discover: net.discover,
      offer: net.offer,
      check: net.check,
      done: net.done,
      upload: net.upload,
      sentList: sentList,
      lastAddress: lastAddress,
      vpnOn: () async {
        asked++;
        return true;
      },
    );
    expect((await runner.run(files(['a.jpg']))).message, 'Sent 1');
    expect(asked, 0);
  });

  test('a VPN check that fails leaves the plain Mac not found', () async {
    final net = FakeNet(found: null);
    final runner = SyncRunner(
      me: const Peer(id: 'p1', name: 'Phone'),
      discover: net.discover,
      offer: net.offer,
      check: net.check,
      done: net.done,
      upload: net.upload,
      sentList: sentList,
      lastAddress: lastAddress,
      vpnOn: () async => throw StateError('no such channel'),
    );
    expect((await runner.run(files(['a.jpg']))).message, notFound);
  });

  test('one address → asked with a 5 s timeout', () async {
    final net = FakeNet(found: mac, offers: {mac: yes}, outcomes: [saved]);
    await run(net, ['a.jpg']);
    expect(net.offerCalls.single.$4, const Duration(seconds: 5));
  });

  test('the last address equals the discovered one → asked once', () async {
    await lastAddress.write(mac);
    final net = FakeNet(found: mac);
    final result = await run(net, ['a.jpg']);
    expect(result.message, notFound);
    expect(net.offerCalls, hasLength(1));
    expect(net.offerCalls.single.$4, const Duration(seconds: 5));
  });

  test(
    'discovered address gives no answer → the last address is asked',
    () async {
      await lastAddress.write(oldMac);
      final net = FakeNet(
        found: mac,
        offers: {oldMac: yes},
        outcomes: [saved, saved],
      );
      final result = await run(net, ['a.jpg', 'b.jpg']);
      expect(result.message, 'Sent 2');
      expect(net.uploads, [(oldMac, 'a.jpg', 'r1'), (oldMac, 'b.jpg', 'r1')]);
      expect(net.doneCalls, [(oldMac, 'r1')]);
    },
  );

  test('Bonjour finds nothing → the last address is asked', () async {
    await lastAddress.write(oldMac);
    final net = FakeNet(found: null, offers: {oldMac: yes}, outcomes: [saved]);
    final result = await run(net, ['a.jpg']);
    expect(result.message, 'Sent 1');
    expect(net.offerCalls.single.$1, oldMac);
  });

  test('a search for the Mac that never ends is cut off', () async {
    await lastAddress.write(oldMac);
    final net = FakeNet(offers: {oldMac: yes}, outcomes: [saved]);
    final runner = SyncRunner(
      me: const Peer(id: 'p1', name: 'Phone'),
      discover: () => Completer<Uri?>().future,
      offer: net.offer,
      check: net.check,
      done: net.done,
      upload: net.upload,
      sentList: sentList,
      lastAddress: lastAddress,
      discoverTimeout: const Duration(milliseconds: 50),
    );
    final result = await runner
        .run(files(['a.jpg']))
        .timeout(const Duration(seconds: 2));
    expect(result.message, 'Sent 1');
    expect(net.offerCalls.single.$1, oldMac);
  });

  test(
    'nothing found, no last address → Mac not found, no request sent',
    () async {
      final net = FakeNet(found: null);
      final result = await run(net, ['a.jpg']);
      expect(result.message, notFound);
      expect(net.offerCalls, isEmpty);
      expect(sentList.contains('a.jpg'), isFalse);
    },
  );

  test(
    'unavailable → The Mac can\'t save files, nothing uploaded or marked',
    () async {
      final net = FakeNet(
        found: mac,
        offers: {mac: const OfferReply(OfferState.unavailable)},
      );
      final result = await run(net, ['a.jpg']);
      expect(result.message, "The Mac can't save files");
      expect(net.uploads, isEmpty);
      expect(sentList.length, 0);
      expect(statuses, ['Looking for the Mac…']);
    },
  );

  test('declined at once → Declined on the Mac', () async {
    final net = FakeNet(
      found: mac,
      offers: {mac: const OfferReply(OfferState.declined, 'r1')},
    );
    final result = await run(net, ['a.jpg']);
    expect(result.message, 'Declined on the Mac');
    expect(net.uploads, isEmpty);
    expect(net.checkCalls, isEmpty);
  });

  test('asking → waiting status, then accepted → files are sent', () async {
    final net = FakeNet(
      found: mac,
      offers: {mac: asking},
      checks: [OfferState.asking, OfferState.accepted],
      outcomes: [saved],
    );
    final result = await run(net, ['a.jpg']);
    expect(result.message, 'Sent 1');
    expect(statuses, [
      'Looking for the Mac…',
      'Waiting for an answer on the Mac…',
      'Sending 1 of 1…',
    ]);
    expect(net.checkCalls, [(mac, 'r1'), (mac, 'r1')]);
    expect(net.uploads, [(mac, 'a.jpg', 'r1')]);
  });

  test('asking → declined → Declined on the Mac', () async {
    final net = FakeNet(
      found: mac,
      offers: {mac: asking},
      checks: [OfferState.declined],
    );
    final result = await run(net, ['a.jpg']);
    expect(result.message, 'Declined on the Mac');
    expect(net.uploads, isEmpty);
    expect(sentList.length, 0);
  });

  test('asking until askWait → No answer on the Mac, done is called', () async {
    final net = FakeNet(found: mac, offers: {mac: asking});
    final result = await run(net, ['a.jpg']);
    expect(result.message, 'No answer on the Mac');
    expect(net.checkCalls.length, inInclusiveRange(2, 7));
    expect(net.doneCalls, [(mac, 'r1')]);
    expect(net.uploads, isEmpty);
    expect(sentList.length, 0);
  });

  test('asking → gone → No answer on the Mac', () async {
    final net = FakeNet(
      found: mac,
      offers: {mac: asking},
      checks: [OfferState.gone],
    );
    final result = await run(net, ['a.jpg']);
    expect(result.message, 'No answer on the Mac');
    expect(net.uploads, isEmpty);
  });

  test('one failed check does not end the wait', () async {
    final net = FakeNet(
      found: mac,
      offers: {mac: asking},
      checks: [null, OfferState.accepted],
      outcomes: [saved],
    );
    final result = await run(net, ['a.jpg']);
    expect(result.message, 'Sent 1');
  });

  test('a failed file is skipped and stays unsent', () async {
    final net = FakeNet(
      found: mac,
      offers: {mac: yes},
      outcomes: [saved, failed, saved],
    );
    final result = await run(net, ['a.jpg', 'b.jpg', 'c.jpg']);
    expect(result.message, 'Sent 2, failed 1');
    expect(net.uploads, hasLength(3));
    expect(sentList.contains('b.jpg'), isFalse);
    expect(sentList.contains('c.jpg'), isTrue);
  });

  test('connection lost on the first file → Sent 0 of 3, stopped', () async {
    final net = FakeNet(
      found: mac,
      offers: {mac: yes},
      outcomes: [networkError],
    );
    final result = await run(net, ['a.jpg', 'b.jpg', 'c.jpg']);
    expect(result.message, 'Sent 0 of 3, stopped: connection lost');
    expect(net.uploads, hasLength(1));
    expect(await lastAddress.read(), isNull);
    expect(net.doneCalls, [(mac, 'r1')]);
  });

  test(
    'connection lost mid-run stops, keeps earlier marks, calls done',
    () async {
      final net = FakeNet(
        found: mac,
        offers: {mac: yes},
        outcomes: [saved, networkError, saved],
      );
      final result = await run(net, ['a.jpg', 'b.jpg', 'c.jpg']);
      expect(result.message, 'Sent 1 of 3, stopped: connection lost');
      expect(net.uploads, hasLength(2));
      expect(sentList.contains('a.jpg'), isTrue);
      expect(sentList.contains('b.jpg'), isFalse);
      expect(net.doneCalls, [(mac, 'r1')]);
    },
  );
}
