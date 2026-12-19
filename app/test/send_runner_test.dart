import 'package:screensync/src/l10n.dart';

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/transfer.dart';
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
    if (findHangs) return Completer<Uri?>().future;
    return found;
  }

  /// The list of files each request carried.
  final listed = <List<OfferFile>>[];

  /// The plan each request carried, or none.
  final plans = <OfferPlan?>[];

  /// The name the other device says it saved a file under, by the name
  /// it was sent with.
  final savedAs = <String, String>{};

  Future<OfferReply?> offer(
    Uri base, {
    required int count,
    required int bytes,
    required OfferKind kind,
    required Peer from,
    String? to,
    List<OfferFile> files = const [],
    OfferPlan? plan,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    plans.add(plan);
    asked.add((kind, from, to));
    offerCalls.add((base, count, bytes, timeout));
    listed.add(files);
    return offers[base];
  }

  Future<OfferState?> check(Uri base, String id) async =>
      _checked < checks.length ? checks[_checked++] : OfferState.asking;

  Future<void> done(Uri base, String id) async => doneCalls.add((base, id));

  /// What happens inside upload number n (from 0), before it answers: it
  /// may say how far it is, or stop the send.
  final during = <int, FutureOr<void> Function(void Function(int sent) say)>{};

  /// The stop signal each upload was handed.
  final signals = <CancelSignal?>[];

  /// A search that never ends, for a send that is stopped while looking.
  bool findHangs = false;

  /// The place in the list each upload said it has, and with how many
  /// others it was told it shares the Wi-Fi.
  final places = <int?>[];
  final shares = <int>[];

  /// How many uploads are going right now, and the most there ever were.
  int going = 0;
  int most = 0;

  /// An upload of a file with this name stays open until its completer
  /// is completed, or the upload is stopped (it then ends `cancelled`).
  final hold = <String, Completer<void>>{};

  /// How the upload of a file with this name ends, whenever it is its
  /// turn; without an entry [outcomes] says it, by the order of starting,
  /// and past its end every upload is saved.
  final outcomeOf = <String, UploadOutcome>{};

  /// The names of the files whose upload is over, in that order.
  final ended = <String>[];

  Future<UploadOutcome> upload(
    Uri base,
    File file,
    String id, {
    int? index,
    int sharing = 1,
    String? folder,
    void Function(int sent)? onProgress,
    void Function(String savedAs)? onSaved,
    CancelSignal? cancel,
  }) async {
    final n = _answered++;
    final name = fileName(file);
    uploads.add((base, name, id));
    signals.add(cancel);
    places.add(index);
    shares.add(sharing);
    going++;
    if (going > most) most = going;
    try {
      await during[n]?.call(onProgress ?? (_) {});
      final held = hold[name];
      if (held != null) {
        await Future.any([held.future, ?cancel?.whenCancelled]);
        if (cancel?.cancelled ?? false) return UploadOutcome.cancelled;
      }
      final outcome =
          outcomeOf[name] ??
          (n < outcomes.length ? outcomes[n] : UploadOutcome.saved);
      if (outcome == UploadOutcome.saved && savedAs[name] != null) {
        onSaved?.call(savedAs[name]!);
      }
      return outcome;
    } finally {
      going--;
      ended.add(name);
    }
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
      'Mac wasn’t found. Check that both devices use the same Wi-Fi, and '
      'open File Syncer on Mac.';

  late Directory tmp;

  /// Where the send stood each time `onStatus` was told: [stage] is what
  /// `onStage` said last.
  late List<SendStage> statuses;
  SendStage? stage;
  late List<Uri> reached;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('send_runner_test');
    statuses = [];
    stage = null;
    reached = [];
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  List<File> files(List<String> names) => [
    for (final n in names) File('${tmp.path}/$n')..writeAsBytesSync([1, 2, 3]),
  ];

  SendRunner runnerFor(
    FakeNet net, {
    Future<bool> Function()? vpnOn,
    void Function(String id, Uri address)? unreached,
    int? aloneOver,
  }) => SendRunner(
    me: () => me,
    find: net.find,
    offer: net.offer,
    check: net.check,
    done: net.done,
    upload: net.upload,
    askWait: const Duration(milliseconds: 60),
    pollEvery: const Duration(milliseconds: 10),
    vpnOn: vpnOn,
    unreached: unreached,
    aloneOver: aloneOver ?? SendRunner.kAloneOver,
    retryWait: const Duration(milliseconds: 80),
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
    onStage: (now) => stage = now,
    onStatus: () => statuses.add(stage!),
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
    // Looking for it, then once for each file as it is the first that is
    // not over.
    expect(statuses, [SendStage.looking, SendStage.sending, SendStage.sending]);
  });

  group('what a try went through, for the log', () {
    Future<List<String>> traced(FakeNet net, {SavedDevice? to}) async {
      final steps = <String>[];
      await runnerFor(net).run(
        files(['a.pdf', 'b.pdf']),
        kind: OfferKind.files,
        target: to ?? target,
        onTrace: steps.add,
      );
      return steps;
    }

    test('found and sent: where it was found, how it answered, how the '
        'files went; never a file\'s name', () async {
      final steps = await traced(
        FakeNet(found: here, offers: {here: yes}, outcomes: [saved, saved]),
      );
      expect(steps, [
        'search: ${here.host}, last address ${before.host}',
        'asked ${here.host}: accepted',
        'files: 2 sent, 0 failed of 2, 1 at once',
      ]);
      expect(steps.join(), isNot(contains('.pdf')));
    });

    test('nowhere to ask', () async {
      final steps = await traced(
        FakeNet(),
        to: const SavedDevice(id: 'mac1', name: 'Mac'),
      );
      expect(steps, ['search: nothing, no last address']);
    });

    test('nobody answers, and another device answers', () async {
      final steps = await traced(
        FakeNet(
          found: here,
          offers: {
            before: const OfferReply(OfferState.accepted, 'r9', stranger),
          },
        ),
      );
      expect(steps, [
        'search: ${here.host}, last address ${before.host}',
        'asked ${here.host}: no answer',
        'asked ${before.host}: another device answered',
      ]);
    });
  });

  group('a device that is silent to the check at the start and then '
      'takes the request has come in between', () {
    test('the request is taken back and it is checked once more: what '
        'the check finds then is what goes', () async {
      final net = FakeNet(found: here, offers: {here: yes}, outcomes: [saved]);
      var checks = 0;
      final steps = <String>[];
      final result = await runnerFor(net).run(
        files(['a.pdf', 'b.pdf']),
        kind: OfferKind.files,
        // One place to ask at: no last address.
        target: const SavedDevice(id: 'mac1', name: 'Mac'),
        onTrace: steps.add,
        checkFirst: (_) async => ++checks == 1
            ? const StartCheck(reached: false)
            : const StartCheck(
                reached: true,
                keep: [1],
                plan: SendPlan(place: 'p1', skipped: 1, skippedBytes: 3),
              ),
      );
      expect(result.end, SendEnd.done);
      expect(checks, 2);
      // The first request, for both files, was taken back.
      expect(net.offerCalls.map((c) => c.$2), [2, 1]);
      expect(net.doneCalls.first, (here, 'r1'));
      expect(net.uploads.map((u) => u.$2), ['b.pdf']);
      expect(steps, contains('it answers now: checking again'));
    });

    test('silent to the check again though it takes requests: everything '
        'goes, as ever', () async {
      final net = FakeNet(found: here, offers: {here: yes}, outcomes: [saved]);
      var checks = 0;
      final result = await runnerFor(net).run(
        files(['a.pdf']),
        kind: OfferKind.files,
        // One place to ask at: no last address.
        target: const SavedDevice(id: 'mac1', name: 'Mac'),
        checkFirst: (_) async {
          checks++;
          return const StartCheck(reached: false);
        },
      );
      expect(result.end, SendEnd.done);
      expect(checks, 2);
      expect(net.offerCalls, hasLength(2));
      expect(net.uploads.map((u) => u.$2), ['a.pdf']);
    });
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

  // The search believes a device at an address where it has proved itself
  // once. When a send cannot reach it there, the search must ask again.
  test('an address where the device did not answer as itself is reported '
      'with its id: another device answered there, the request named '
      'another device, or nothing answered; the address where it answered '
      'is not reported', () async {
    Future<List<(String, Uri)>> missedWith(Map<Uri, OfferReply> offers) async {
      final missed = <(String, Uri)>[];
      await runnerFor(
        FakeNet(found: here, offers: offers, outcomes: [saved]),
        unreached: (id, address) => missed.add((id, address)),
      ).run(files(['a.pdf']), kind: OfferKind.files, target: target);
      return missed;
    }

    expect(
      await missedWith({
        here: const OfferReply(OfferState.accepted, 'r9', stranger),
        before: yes,
      }),
      [('mac1', here)],
    );
    expect(
      await missedWith({
        here: const OfferReply(OfferState.other, null, macPeer),
      }),
      [('mac1', here), ('mac1', before)],
    );
    expect(await missedWith({here: yes}), isEmpty);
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
    expect(statuses, [SendStage.looking, SendStage.asking, SendStage.sending]);
  });

  test('onStage hears where the send stands, once each: looked for, asked '
      'about there, under way', () async {
    final net = FakeNet(
      offers: {before: asking},
      checks: [OfferState.asking, OfferState.accepted],
      outcomes: [saved, saved],
    );
    final stages = <SendStage>[];
    final result = await runnerFor(net).run(
      files(['a.pdf', 'b.pdf']),
      kind: OfferKind.files,
      target: target,
      onStage: stages.add,
    );
    expect(result.ok, isTrue);
    expect(stages, [SendStage.looking, SendStage.asking, SendStage.sending]);
  });

  test('onStage, when the other device takes it at once: looked for, under '
      'way', () async {
    final net = FakeNet(offers: {before: yes}, outcomes: [saved]);
    final stages = <SendStage>[];
    await runnerFor(net).run(
      files(['a.pdf']),
      kind: OfferKind.files,
      target: target,
      onStage: stages.add,
    );
    expect(stages, [SendStage.looking, SendStage.sending]);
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

  test('text: told as sending, result "Text sent"', () async {
    final net = FakeNet(offers: {before: yes}, outcomes: [saved]);
    final result = await run(net, [
      'Text 2026-11-29 12.30.05.txt',
    ], kind: OfferKind.text);
    expect(result.message(en), 'Text sent to Mac.');
    expect(result.ok, isTrue);
    expect(statuses.last, SendStage.sending);
    expect(net.asked.single.$1, OfferKind.text);
  });

  test('a text that failed or lost its connection → "Text not sent"', () async {
    for (final outcome in [failed, networkError]) {
      final net = FakeNet(offers: {before: yes}, outcomes: [outcome]);
      final result = await run(net, ['t.txt'], kind: OfferKind.text);
      expect(
        result.message(en),
        'Text wasn’t sent. Open Text to try your draft again.',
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

  test('results carry the device\'s name', () async {
    const pc = SavedDevice(id: 'pc2', name: "Jordan's PC");
    final result = await run(FakeNet(), ['a.pdf'], to: pc);
    expect(statuses, [SendStage.looking]);
    expect(result.message(en), startsWith("Jordan's PC wasn’t found."));
  });

  group('how far a send is', () {
    test('each file says where the whole send stands: it starts where the '
        'files before it ended', () async {
      final net = FakeNet(offers: {before: yes}, outcomes: [saved, saved])
        ..during[0] = (say) {
          say(1);
          say(3);
        }
        ..during[1] = (say) => say(2);
      final seen = <SendProgress>[];
      await runnerFor(net).run(
        files(['a', 'b']),
        kind: OfferKind.files,
        target: target,
        onProgress: seen.add,
      );
      expect(
        [for (final p in seen) (p.index, p.count, p.sent, p.bytes)],
        [(1, 2, 0, 6), (1, 2, 1, 6), (1, 2, 3, 6), (2, 2, 3, 6), (2, 2, 5, 6)],
      );
    });

    test('a file that did not go through is not counted as sent', () async {
      final net = FakeNet(offers: {before: yes}, outcomes: [failed, saved])
        ..during[0] = (say) => say(2);
      final seen = <SendProgress>[];
      await runnerFor(net).run(
        files(['a', 'b']),
        kind: OfferKind.files,
        target: target,
        onProgress: seen.add,
      );
      expect(seen.last.index, 2);
      expect(seen.last.sent, 0);
      // What is left to send is the second file alone, so the bar can
      // reach its end and the time left counts no file that is over.
      expect(seen.last.bytes, 3);
    });

    test('a text has nothing to show a bar for', () async {
      final net = FakeNet(offers: {before: yes}, outcomes: [saved]);
      final seen = <SendProgress>[];
      await runnerFor(net).run(
        files(['t.txt']),
        kind: OfferKind.text,
        target: target,
        onProgress: seen.add,
      );
      expect(seen, isEmpty);
    });
  });

  group('several files at the same time', () {
    const takesThree = OfferReply(OfferState.accepted, 'r1', macPeer, 3);
    const five = ['a', 'b', 'c', 'd', 'e'];

    /// Lets everything that can happen without the test's doing happen.
    Future<void> settle() => pumpEventQueue();

    /// Waits for [holds]: the files are real ones, and a busy disk takes
    /// its time.
    Future<void> until(bool Function() holds) async {
      for (var i = 0; i < 1000 && !holds(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    test('a device that takes three gets three, never more, and every '
        'file once', () async {
      final net = FakeNet(offers: {before: takesThree});
      final names = [for (var i = 0; i < 7; i++) 'f$i'];
      final result = await run(net, names);
      expect(net.most, 3);
      expect(net.uploads.map((u) => u.$2).toList()..sort(), names);
      expect((result.end, result.sent, result.failed), (SendEnd.done, 7, 0));
      expect(result.message(en), 'Sent 7 to Mac.');
      expect(net.doneCalls, [(before, 'r1')]);
      // Each says which file of the list it is, and that it shares.
      expect(net.places, [0, 1, 2, 3, 4, 5, 6]);
      expect(net.shares, everyElement(3));
    });

    test('the request lists the files as they will be sent: name and '
        'size', () async {
      final net = FakeNet(offers: {before: takesThree});
      File('${tmp.path}/big').writeAsBytesSync(List.filled(10, 1));
      await runnerFor(net).run(
        [
          File('${tmp.path}/big'),
          ...files(['a']),
        ],
        kind: OfferKind.files,
        target: target,
      );
      expect(
        [for (final f in net.listed.single) (f.name, f.bytes)],
        [('big', 10), ('a', 3)],
      );
      expect(net.offerCalls.single.$3, 13);
    });

    test('each listed file says the folder it lies in, when it was picked '
        'with a folder', () async {
      final net = FakeNet(offers: {before: yes});
      final picked = files(['a', 'b', 'c']);
      await runnerFor(net).run(
        picked,
        kind: OfferKind.files,
        target: target,
        folderOf: (file) => switch (picked.indexOf(file)) {
          0 => 'Trip/Day 1',
          1 => 'Trip',
          _ => null,
        },
      );
      expect(
        [for (final f in net.listed.single) (f.folder, f.name)],
        [('Trip/Day 1', 'a'), ('Trip', 'b'), (null, 'c')],
      );
    });

    test('a device that says nothing about it (version 1.0.0) gets one '
        'file at a time, in order', () async {
      final net = FakeNet(offers: {before: yes});
      final result = await run(net, five);
      expect(net.most, 1);
      expect(net.uploads.map((u) => u.$2), five);
      expect(net.ended, five);
      expect(net.shares, everyElement(1));
      expect(result.sent, 5);
    });

    test('a big file goes alone: nothing goes with it, the small ones '
        'before and after it go together, and the order is kept', () async {
      final net = FakeNet(offers: {before: takesThree});
      final all = [
        ...files(['a', 'b']),
        File('${tmp.path}/BIG')..writeAsBytesSync(List.filled(10, 1)),
        ...files(['c', 'd', 'e']),
      ];
      for (final name in ['a', 'b', 'BIG', 'c', 'd', 'e']) {
        net.hold[name] = Completer<void>();
      }
      final running = runnerFor(
        net,
        aloneOver: 5,
      ).run(all, kind: OfferKind.files, target: target);
      await settle();
      expect(net.uploads.map((u) => u.$2), ['a', 'b']);
      net.hold['a']!.complete();
      await settle();
      expect(net.uploads.map((u) => u.$2), ['a', 'b'], reason: 'b still goes');
      net.hold['b']!.complete();
      await settle();
      expect(net.uploads.map((u) => u.$2), ['a', 'b', 'BIG']);
      expect(net.going, 1);
      net.hold['BIG']!.complete();
      await settle();
      expect(net.going, 3);
      for (final name in ['c', 'd', 'e']) {
        net.hold[name]!.complete();
      }
      final result = await running;
      expect(net.uploads.map((u) => u.$2), ['a', 'b', 'BIG', 'c', 'd', 'e']);
      expect((result.end, result.sent, result.failed), (SendEnd.done, 6, 0));
    });

    test('a file whose connection broke off goes again while the request '
        'stands, and the send ends well', () async {
      final net = FakeNet(
        offers: {before: yes},
        outcomes: [saved, networkError, saved, saved],
        checks: [OfferState.accepted],
      );
      final result = await run(net, ['a', 'b', 'c']);
      expect(net.uploads.map((u) => u.$2), ['a', 'b', 'b', 'c']);
      expect((result.end, result.sent, result.failed), (SendEnd.done, 3, 0));
    });

    test('the other device does not answer for a moment after the break: '
        'it is asked again, and the file goes when it answers', () async {
      final net = FakeNet(
        offers: {before: yes},
        outcomes: [networkError, saved],
        checks: [null, null, OfferState.accepted],
      );
      final result = await run(net, ['a']);
      expect(net.uploads, hasLength(2));
      expect(result.end, SendEnd.done);
    });

    test('a file is sent again three times, not for ever', () async {
      final net = FakeNet(
        offers: {before: yes},
        outcomes: List.filled(9, networkError),
        checks: List.filled(9, OfferState.accepted),
      );
      final result = await run(net, ['a', 'b']);
      expect(net.uploads.map((u) => u.$2), ['a', 'a', 'a', 'a']);
      expect(result.end, SendEnd.connectionLost);
    });

    test('the request is over there after the break: nothing is sent '
        'again', () async {
      final net = FakeNet(
        offers: {before: yes},
        outcomes: [networkError],
        checks: [OfferState.gone],
      );
      final result = await run(net, ['a', 'b']);
      expect(net.uploads, hasLength(1));
      expect(result.end, SendEnd.connectionLost);
    });

    test('files over 200 MB are the big ones', () {
      expect(SendRunner.kAloneOver, 200 * 1024 * 1024);
    });

    test('fewer files than it takes: no more uploads than files', () async {
      final net = FakeNet(offers: {before: takesThree});
      await run(net, ['a', 'b']);
      expect(net.most, 2);
      expect(net.uploads, hasLength(2));
    });

    test('a text goes alone, and lists nothing', () async {
      final net = FakeNet(offers: {before: takesThree});
      final result = await run(net, ['t.txt'], kind: OfferKind.text);
      expect(result.ok, isTrue);
      expect(net.listed.single, isEmpty);
      expect(net.places, [null]);
      expect(net.shares, [1]);
    });

    test('one of three does not go through: the others arrive', () async {
      final net = FakeNet(
        offers: {before: takesThree},
        // Asked how the request stands, the device says it still does.
        checks: [OfferState.accepted],
      )..outcomeOf['b'] = failed;
      final result = await run(net, five);
      expect((result.end, result.sent, result.failed), (SendEnd.done, 4, 1));
      expect(result.message(en), 'Sent 4 files. 1 file could not be sent.');
      expect(net.uploads, hasLength(5));
      expect(net.doneCalls, [(before, 'r1')]);
    });

    test('stopped here with three going: all three stop, nothing more '
        'starts, the request is ended once', () async {
      final cancel = CancelSignal();
      final net = FakeNet(offers: {before: takesThree});
      for (final name in five) {
        net.hold[name] = Completer<void>();
      }
      final running = runnerFor(
        net,
      ).run(files(five), kind: OfferKind.files, target: target, cancel: cancel);
      await until(() => net.going == 3);
      await settle();
      expect(net.going, 3);
      net.hold['a']!.complete();
      await until(() => net.uploads.length == 4);
      await settle();
      // One is through, and the fourth has taken its place.
      expect(net.uploads.map((u) => u.$2), ['a', 'b', 'c', 'd']);
      cancel.cancel();
      final result = await running;
      expect(
        (result.end, result.sent, result.failed),
        (SendEnd.cancelled, 1, 0),
      );
      expect(result.message(en), 'Cancelled. Sent 1 of 5.');
      expect(net.uploads, hasLength(4));
      expect(net.going, 0);
      expect(net.doneCalls, [(before, 'r1')]);
    });

    test('stopped on the other device: what is going is stopped, nothing '
        'more starts', () async {
      final net = FakeNet(
        offers: {before: takesThree},
        checks: [OfferState.declined],
      )..outcomeOf['a'] = failed;
      net.hold['b'] = Completer<void>();
      net.hold['c'] = Completer<void>();
      final result = await run(net, five);
      expect(result.end, SendEnd.cancelledThere);
      expect((result.sent, result.failed), (0, 0));
      expect(net.uploads, hasLength(3));
      expect(net.going, 0);
      expect(net.signals.every((signal) => signal!.cancelled), isTrue);
      expect(net.doneCalls, [(before, 'r1')]);
    });

    test('the connection lost in one of them: the others stop too', () async {
      final net = FakeNet(offers: {before: takesThree}, checks: [null])
        ..outcomeOf['b'] = networkError;
      net.hold['a'] = Completer<void>();
      net.hold['c'] = Completer<void>();
      final result = await run(net, five);
      expect(result.end, SendEnd.connectionLost);
      expect(net.uploads, hasLength(3));
      expect(net.going, 0);
      expect(net.doneCalls, [(before, 'r1')]);
    });

    test('each file is told: started, how far, through; one that failed; '
        'one that was stopped with the send is back where it was', () async {
      final cancel = CancelSignal();
      final net =
          FakeNet(offers: {before: takesThree}, checks: [OfferState.accepted])
            ..outcomeOf['b'] = failed
            ..during[0] = (say) {
              say(1);
              say(3);
            };
      net.hold['c'] = Completer<void>();
      net.hold['d'] = Completer<void>();
      final told = <(int, FileStage, int)>[];
      final running = runnerFor(net).run(
        files(['a', 'b', 'c', 'd']),
        kind: OfferKind.files,
        target: target,
        cancel: cancel,
        onFile: (index, stage, sent) => told.add((index, stage, sent)),
      );
      await settle();
      cancel.cancel();
      await running;
      List<(FileStage, int)> of(int index) => [
        for (final (i, stage, sent) in told)
          if (i == index) (stage, sent),
      ];
      expect(of(0), [
        (FileStage.going, 0),
        (FileStage.going, 1),
        (FileStage.going, 3),
        (FileStage.done, 3),
      ]);
      expect(of(1), [(FileStage.going, 0), (FileStage.failed, 0)]);
      expect(of(2), [(FileStage.going, 0), (FileStage.waiting, 0)]);
      expect(of(3), [(FileStage.going, 0), (FileStage.waiting, 0)]);
    });

    test('the whole send counts what is through of every file that goes, '
        'and names the first file that is not over', () async {
      final net = FakeNet(offers: {before: takesThree})
        ..during[0] = ((say) => say(2))
        ..during[1] = ((say) => say(1));
      for (final name in ['a', 'b', 'c', 'd']) {
        net.hold[name] = Completer<void>();
      }
      final seen = <SendProgress>[];
      final running = runnerFor(net).run(
        files(['a', 'b', 'c', 'd']),
        kind: OfferKind.files,
        target: target,
        onProgress: seen.add,
        onStage: (now) => stage = now,
        onStatus: () => statuses.add(stage!),
      );
      await settle();
      // Three started; two of them said how far they are. The files were
      // told once: the first that is not over is the first.
      expect((seen.last.index, seen.last.count), (1, 4));
      expect((seen.last.sent, seen.last.bytes), (3, 12));
      expect(statuses, [SendStage.looking, SendStage.sending]);

      net.hold['b']!.complete();
      await settle();
      // One is over: "2 of 4", told again, and the fourth has started.
      expect(statuses, hasLength(3));
      expect(seen.last.index, 2);
      expect(seen.last.sent, 3 + 2);

      net.hold['a']!.complete();
      await settle();
      net.hold['c']!.complete();
      await settle();
      net.hold['d']!.complete();
      final result = await running;
      expect(result.sent, 4);
      // It was told once each time the first file that is not over
      // changed: 1, 2, 3 and 4 of 4.
      expect(statuses, [
        SendStage.looking,
        SendStage.sending,
        SendStage.sending,
        SendStage.sending,
        SendStage.sending,
      ]);
    });
  });

  group('stopped on this device', () {
    Future<SendResult> runWith(
      FakeNet net,
      CancelSignal cancel,
      List<String> names, {
      OfferKind kind = OfferKind.files,
    }) => runnerFor(net).run(
      files(names),
      kind: kind,
      target: target,
      onStage: (now) => stage = now,
      onStatus: () => statuses.add(stage!),
      cancel: cancel,
    );

    test('in the middle of a file: the request is ended, no more files go, '
        'and it says how many went', () async {
      final cancel = CancelSignal();
      final net = FakeNet(
        offers: {before: yes},
        outcomes: [saved, UploadOutcome.cancelled],
      )..during[1] = (_) => cancel.cancel();
      final result = await runWith(net, cancel, ['a', 'b', 'c']);
      expect(result.end, SendEnd.cancelled);
      expect(result.ok, isFalse);
      expect((result.sent, result.failed), (1, 0));
      expect(result.message(en), 'Cancelled. Sent 1 of 3.');
      expect(net.uploads, hasLength(2));
      expect(net.doneCalls, [(before, 'r1')]);
      // Each upload was handed a signal that stops with the user's, to
      // stop in the middle.
      expect(net.signals.every((signal) => signal!.cancelled), isTrue);
    });

    test('between two files: the next one is not started', () async {
      final cancel = CancelSignal();
      final net = FakeNet(offers: {before: yes}, outcomes: [saved, saved])
        ..during[0] = (_) => cancel.cancel();
      final result = await runWith(net, cancel, ['a', 'b']);
      expect(result.end, SendEnd.cancelled);
      expect(net.uploads, hasLength(1));
      expect(result.sent, 1);
      expect(net.doneCalls, [(before, 'r1')]);
    });

    test('with nothing sent yet it says so', () async {
      final cancel = CancelSignal();
      final net = FakeNet(
        offers: {before: yes},
        outcomes: [UploadOutcome.cancelled],
      )..during[0] = (_) => cancel.cancel();
      final result = await runWith(net, cancel, ['a']);
      expect(result.message(en), 'Cancelled. Nothing was sent.');
      expect(result.message(ru), 'Отменено. Ничего не отправлено.');
      expect(result.message(sr), 'Otkazano. Ništa nije poslato.');
    });

    test('before it began: nothing is looked for or asked', () async {
      final net = FakeNet(offers: {before: yes}, outcomes: [saved]);
      final result = await runWith(net, CancelSignal()..cancel(), ['a']);
      expect(result.end, SendEnd.cancelled);
      expect(net.finds, isEmpty);
      expect(net.offerCalls, isEmpty);
      expect(net.doneCalls, isEmpty);
    });

    test('while looking for the device: at once, without waiting for the '
        'search, and nothing is asked', () async {
      final cancel = CancelSignal();
      final net = FakeNet(offers: {before: yes}, outcomes: [saved])
        ..findHangs = true;
      Timer(const Duration(milliseconds: 20), cancel.cancel);
      final sw = Stopwatch()..start();
      final result = await runWith(net, cancel, ['a']);
      expect(result.end, SendEnd.cancelled);
      expect(sw.elapsed, lessThan(const Duration(seconds: 2)));
      expect(net.offerCalls, isEmpty);
    });

    test('while the other device is asking its user: the request is taken '
        'back, so the question there closes', () async {
      final cancel = CancelSignal();
      final slow = SendRunner(
        me: () => me,
        find: (_) async => null,
        offer: FakeNet(offers: {before: asking}).offer,
        check: (_, _) async => OfferState.asking,
        done: (base, id) async => reached.add(base),
        upload: (
          _,
          _,
          _, {
          index,
          sharing = 1,
          folder,
          onProgress,
          onSaved,
          cancel,
        }) async => saved,
        askWait: const Duration(seconds: 30),
        pollEvery: const Duration(seconds: 10),
      );
      Timer(const Duration(milliseconds: 30), cancel.cancel);
      final sw = Stopwatch()..start();
      final result = await slow.run(
        files(['a']),
        kind: OfferKind.files,
        target: target,
        cancel: cancel,
      );
      expect(result.end, SendEnd.cancelled);
      // Not after the next look at the answer, ten seconds away.
      expect(sw.elapsed, lessThan(const Duration(seconds: 2)));
      expect(reached, [before], reason: 'done was called');
    });

    /// A runner whose request to send is answered when [answer] completes.
    SendRunner waiting(Completer<OfferReply?> answer, List<String> taken) =>
        SendRunner(
          me: () => me,
          find: (_) async => null,
          offer: (
            base, {
            required count,
            required bytes,
            required kind,
            required from,
            to,
            files = const [],
            plan,
            timeout = Duration.zero,
          }) => answer.future,
          check: (_, _) async => OfferState.asking,
          done: (base, id) async => taken.add(id),
          upload: (
            _,
            _,
            _, {
            index,
            sharing = 1,
            folder,
            onProgress,
            onSaved,
            cancel,
          }) async => saved,
        );

    test('while the request to send waits for the device\'s first answer: '
        'at once, and as cancelled, not as "not found"', () async {
      final cancel = CancelSignal();
      final taken = <String>[];
      Timer(const Duration(milliseconds: 20), cancel.cancel);
      final sw = Stopwatch()..start();
      final result = await waiting(Completer<OfferReply?>(), taken).run(
        files(['a']),
        kind: OfferKind.files,
        target: target,
        cancel: cancel,
      );
      expect(result.end, SendEnd.cancelled);
      expect(sw.elapsed, lessThan(const Duration(seconds: 2)));
      expect(taken, isEmpty);
    });

    test('a request the device takes after the stop is taken back, so no '
        'question stays open there', () async {
      final cancel = CancelSignal();
      final answer = Completer<OfferReply?>();
      final taken = <String>[];
      Timer(const Duration(milliseconds: 20), cancel.cancel);
      final result = await waiting(answer, taken).run(
        files(['a']),
        kind: OfferKind.files,
        target: target,
        cancel: cancel,
      );
      expect(result.end, SendEnd.cancelled);
      answer.complete(asking);
      await pumpEventQueue();
      expect(taken, ['r1']);
    });

    test(
      'a text: the draft is kept, as after any text that did not go',
      () async {
        final cancel = CancelSignal();
        final net = FakeNet(
          offers: {before: yes},
          outcomes: [UploadOutcome.cancelled],
        )..during[0] = (_) => cancel.cancel();
        final result = await runWith(net, cancel, [
          't.txt',
        ], kind: OfferKind.text);
        expect(
          result.message(en),
          'Text wasn’t sent. Open Text to try your draft again.',
        );
      },
    );
  });

  group('stopped on the other device', () {
    test('a file that breaks off, and the receiver then says "declined": it '
        'was stopped there, and the send ends', () async {
      for (final outcome in [networkError, failed]) {
        final net = FakeNet(
          offers: {before: yes},
          checks: [OfferState.declined],
          outcomes: [saved, outcome],
        );
        final result = await run(net, ['a', 'b', 'c']);
        expect(result.end, SendEnd.cancelledThere, reason: outcome.name);
        expect(result.ok, isFalse);
        expect(result.message(en), 'Stopped on Mac. Sent 1 of 3.');
        expect(net.uploads, hasLength(2));
        expect(net.doneCalls, [(before, 'r1')]);
      }
    });

    test('in every language', () async {
      final net = FakeNet(
        offers: {before: yes},
        checks: [OfferState.declined],
        outcomes: [networkError],
      );
      final result = await run(net, ['a', 'b']);
      expect(result.message(ru), 'Остановлено на Mac. Отправлено 0 из 2.');
      expect(
        result.message(sr),
        'Zaustavljeno na uređaju „Mac“. Poslato 0 od 2.',
      );
    });

    test('a file that fails while the request still stands does not end the '
        'send, as before', () async {
      final net = FakeNet(
        offers: {before: yes},
        checks: [OfferState.accepted],
        outcomes: [failed, saved],
      );
      final result = await run(net, ['a', 'b']);
      expect(result.end, SendEnd.done);
      expect((result.sent, result.failed), (1, 1));
    });

    test(
      'a file that fails because the request is over there ("gone"): '
      'the send ends, and the files after it are not pushed for nothing',
      () async {
        final net = FakeNet(
          offers: {before: yes},
          checks: [OfferState.gone],
          outcomes: [saved, failed],
        );
        final result = await run(net, ['a', 'b', 'c', 'd']);
        expect(result.end, SendEnd.connectionLost);
        expect(result.message(en), 'Sent 1 of 4. The connection was lost.');
        expect(net.uploads, hasLength(2));
        expect(net.doneCalls, [(before, 'r1')]);
      },
    );

    test('a lost connection with no answer about the request is a lost '
        'connection', () async {
      final net = FakeNet(
        offers: {before: yes},
        checks: [null],
        outcomes: [networkError],
      );
      final result = await run(net, ['a', 'b']);
      expect(result.end, SendEnd.connectionLost);
    });
  });

  group('a send that was checked for duplicates', () {
    test('the request carries the plan and marks the copies; the other '
        'device is told each file\'s place in that request', () async {
      final net = FakeNet(offers: {before: yes});
      final result = await runnerFor(net).run(
        files(['Trail.jpg', 'Coast.mov']),
        kind: OfferKind.files,
        target: target,
        plan: const SendPlan(
          place: 'p1',
          skipped: 5,
          skippedBytes: 500,
          copies: {1},
        ),
      );
      expect(result.end, SendEnd.done);
      expect(result.sent, 2);
      final plan = net.plans.single!;
      expect(plan.place, 'p1');
      expect(plan.skipped, 5);
      expect(plan.skippedBytes, 500);
      expect(plan.copies, 1);
      expect(plan.copyBytes, 3);
      expect(net.listed.single.map((f) => (f.name, f.copy)), [
        ('Trail.jpg', false),
        ('Coast.mov', true),
      ]);
      expect(net.places, [0, 1]);
    });

    test('a send without a plan carries none', () async {
      final net = FakeNet(offers: {before: yes});
      await run(net, ['a.pdf']);
      expect(net.plans, [null]);
    });

    test('the other device has another receiving folder by now ("stale"): '
        'nothing is sent, and the send says so', () async {
      final net = FakeNet(
        offers: {before: const OfferReply(OfferState.stale, null, macPeer)},
      );
      final result = await runnerFor(net).run(
        files(['a.pdf']),
        kind: OfferKind.files,
        target: target,
        plan: const SendPlan(place: 'p1'),
      );
      expect(result.end, SendEnd.stale);
      expect(result.ok, isFalse);
      expect(
        result.message(en),
        'The receiving folder on Mac changed. Check the files again.',
      );
      expect(net.uploads, isEmpty);
    });

    test(
      'the name a file was saved under is told with the file\'s place',
      () async {
        final net = FakeNet(offers: {before: yes})
          ..savedAs['Coast.mov'] = 'Trip/Coast (2).mov';
        final saved = <(int, String)>[];
        await runnerFor(net).run(
          files(['Trail.jpg', 'Coast.mov']),
          kind: OfferKind.files,
          target: target,
          onSaved: (index, name) => saved.add((index, name)),
        );
        expect(saved, [(1, 'Trip/Coast (2).mov')]);
      },
    );

    group('checked only when the send starts', () {
      test('the files the check keeps are sent, each told by its own '
          'place; the request carries the plan the check made', () async {
        final net = FakeNet(found: here, offers: {here: yes})
          ..savedAs['c'] = 'c (2)';
        final asked = <Uri>[];
        final stages = <(int, FileStage)>[];
        final saved = <(int, String)>[];
        final result = await runnerFor(net).run(
          files(['a', 'b', 'c', 'd']),
          kind: OfferKind.files,
          target: target,
          checkFirst: (base) async {
            asked.add(base);
            return const StartCheck(
              reached: true,
              keep: [1, 2],
              plan: SendPlan(
                place: 'p9',
                skipped: 2,
                skippedBytes: 6,
                copies: {2},
              ),
            );
          },
          onFile: (index, stage, _) {
            if (stage == FileStage.done) stages.add((index, stage));
          },
          onSaved: (index, name) => saved.add((index, name)),
        );
        expect(asked, [here]);
        expect(net.uploads.map((u) => u.$2), ['b', 'c']);
        expect(net.places, [0, 1]);
        expect(stages, [(1, FileStage.done), (2, FileStage.done)]);
        expect(saved, [(2, 'c (2)')]);
        expect((net.offerCalls.single.$2, net.offerCalls.single.$3), (2, 6));
        expect(net.plans.single!.place, 'p9');
        expect(net.plans.single!.skipped, 2);
        expect(net.plans.single!.copies, 1);
        expect(net.listed.single.map((f) => (f.name, f.copy)), [
          ('b', false),
          ('c', true),
        ]);
        expect(result.end, SendEnd.done);
        expect((result.sent, result.failed), (2, 0));
      });

      test('everything is there already: nothing is asked for and nothing '
          'sent', () async {
        final net = FakeNet(found: here, offers: {here: yes});
        final result = await runnerFor(net).run(
          files(['a', 'b']),
          kind: OfferKind.files,
          target: target,
          onReached: (a) async => reached.add(a),
          checkFirst: (base) async => const StartCheck(
            reached: true,
            keep: [],
            plan: SendPlan(place: 'p9', skipped: 2),
          ),
        );
        expect(result.end, SendEnd.done);
        expect(result.sent, 0);
        expect(net.offerCalls, isEmpty);
        expect(net.uploads, isEmpty);
        expect(reached, [here]);
      });

      test('the address that answers the check is asked first; one that '
          'does not is passed by', () async {
        final net = FakeNet(found: here, offers: {before: yes});
        final asked = <Uri>[];
        final result = await runnerFor(net).run(
          files(['a']),
          kind: OfferKind.files,
          target: target,
          checkFirst: (base) async {
            asked.add(base);
            return StartCheck(reached: base == before);
          },
        );
        expect(asked, [here, before]);
        expect(net.offerCalls.first.$1, before);
        expect(result.end, SendEnd.done);
        expect(net.plans, [null]);
      });

      test('a device that answers nowhere is asked to take the files as '
          'ever, and is "not found" as ever', () async {
        final net = FakeNet(found: here);
        final result = await runnerFor(net).run(
          files(['a']),
          kind: OfferKind.files,
          target: target,
          checkFirst: (base) async => const StartCheck(reached: false),
        );
        expect(result.end, SendEnd.notFound);
        expect(net.offerCalls, hasLength(2));
      });

      test('stopped while it checks: nothing is asked for', () async {
        final net = FakeNet(found: here, offers: {here: yes});
        final cancel = CancelSignal();
        final result = await runnerFor(net).run(
          files(['a']),
          kind: OfferKind.files,
          target: target,
          cancel: cancel,
          checkFirst: (base) {
            cancel.cancel();
            return Completer<StartCheck>().future;
          },
        );
        expect(result.end, SendEnd.cancelled);
        expect(net.offerCalls, isEmpty);
      });

      test('a text is never checked', () async {
        final net = FakeNet(offers: {before: yes});
        var asked = false;
        await runnerFor(net).run(
          files(['t.txt']),
          kind: OfferKind.text,
          target: target,
          checkFirst: (base) async {
            asked = true;
            return const StartCheck(reached: true);
          },
        );
        expect(asked, isFalse);
      });
    });
  });
}
