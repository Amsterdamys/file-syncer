import 'dart:async';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';

import 'l10n.dart';
import 'peer_client.dart';
import 'settings.dart';
import 'transfer.dart';

/// Where a send that is under way stands: its device is looked for, the
/// other device's user is asked about it, or it travels.
enum SendStage { looking, asking, sending }

enum SendEnd {
  done,
  notFound,
  connectionLost,
  declined,
  noAnswer,
  cantSave,
  busy,

  /// The user of this device stopped the send.
  cancelled,

  /// The user of the other device stopped it while files were arriving.
  cancelledThere,

  /// This device got a new key while the send was under way (Reset encryption,
  /// or it was added to other devices): it was stopped, as Cancel stops
  /// it.
  keyChanged,

  /// The last search found the device with version 1 of the app, which
  /// this one does not talk to: nothing was sent, and nothing waits.
  outdated,

  /// The files were checked against a receiving folder that the other
  /// device no longer has: nothing was sent. They are checked again by
  /// choosing them again.
  stale,
}

/// What was confirmed for one device after the check for duplicates, as
/// a send carries it to that device: where the check looked ([place]),
/// how many files are left out because they are there ([skipped]), and
/// which of the files that go are copies the user asked for ([copies]:
/// their places in the files handed to [SendRunner.run]).
class SendPlan {
  const SendPlan({
    required this.place,
    this.skipped = 0,
    this.skippedBytes = 0,
    this.copies = const {},
  });

  final String place;
  final int skipped;
  final int skippedBytes;
  final Set<int> copies;
}

/// What a check made at the start of a send found ([SendRunner.run]'s
/// `checkFirst`): whether the device answered as itself at the address
/// ([reached]); which of the files still go ([keep]: their places, all
/// when `null`); and the plan for them, none when the device cannot
/// check.
class StartCheck {
  const StartCheck({required this.reached, this.keep, this.plan});

  final bool reached;
  final List<int>? keep;
  final SendPlan? plan;
}

/// How far a send of files is: [sent] of all the files' [bytes] are
/// through, and file number [index] of [count] is the first that is not
/// over yet (several may be going at the same time).
class SendProgress {
  const SendProgress({
    required this.index,
    required this.count,
    required this.sent,
    required this.bytes,
  });

  final int index;
  final int count;
  final int sent;
  final int bytes;
}

/// How one send went.
class SendResult {
  const SendResult({
    required this.end,
    required this.kind,
    required this.target,
    required this.total,
    required this.sent,
    required this.failed,
    this.vpn = false,
    this.skipped = 0,
  });

  /// How many of the [total] files were left out because the check found
  /// them on the device already: they count as there, and are not among
  /// [sent].
  final int skipped;

  final SendEnd end;
  final OfferKind kind;

  /// The name of the device the files were meant for.
  final String target;
  final int total, sent, failed;

  /// A VPN was on when the device couldn't be found.
  final bool vpn;

  /// Everything that was to be sent arrived.
  bool get ok =>
      total > 0 &&
      end == SendEnd.done &&
      (kind == OfferKind.text ? sent == total : failed == 0);

  /// The status line that tells the user how it went, in the language [s].
  String message(Strings s) {
    if (total == 0) return s.nothingToSend;
    final text = kind == OfferKind.text;
    return switch (end) {
      SendEnd.notFound => vpn ? s.notFoundVpn(target) : s.notFound(target),
      SendEnd.declined => s.declined(target),
      SendEnd.noAnswer => s.noAnswer(target),
      SendEnd.cantSave => s.cantSaveThere(target),
      SendEnd.busy => s.busy(target),
      SendEnd.connectionLost => text ? s.textNotSent : s.stopped(sent, total),
      SendEnd.cancelled => text ? s.textNotSent : s.cancelled(sent, total),
      SendEnd.keyChanged => s.stoppedNewKey(sent, total),
      SendEnd.outdated => s.deviceLine(target, s.outdatedHint),
      SendEnd.stale => s.staleThere(target),
      SendEnd.cancelledThere =>
        text ? s.textNotSent : s.stoppedThere(target, sent, total),
      SendEnd.done =>
        text
            ? (sent == total ? s.textSent(target) : s.textNotSent)
            : failed > 0
            ? s.sentFailed(sent, failed)
            : skipped == 0
            ? s.sent(sent, target)
            : sent == 0
            ? s.alreadyThere(skipped, target)
            : s.sentSkipped(sent, skipped, target),
    };
  }
}

/// One send to one device: find it, ask whether it takes the files, make
/// sure the device that answers is the one that was chosen, send each file,
/// as many at the same time as the device says it takes.
///
/// How a device is found ([find]) and how it is talked to ([offer], [check],
/// [done], [upload]) are handed in, so nothing here knows about Wi-Fi.
class SendRunner {
  SendRunner({
    required this.me,
    required this.find,
    required this.offer,
    required this.check,
    required this.done,
    required this.upload,
    this.askWait = const Duration(seconds: 60),
    this.pollEvery = const Duration(seconds: 1),
    this.findTimeout = const Duration(seconds: 5),
    this.vpnOn,
    this.unreached,
    this.aloneOver = kAloneOver,
    this.retries = 3,
    this.retryWait = const Duration(seconds: 40),
  });

  /// How many times a file whose connection broke off is sent again, from
  /// its start, while the other device still holds the request open.
  final int retries;

  /// How long the other device is asked whether the request still stands,
  /// after a file's connection broke off, before the send is given up.
  final Duration retryWait;

  /// A file bigger than this goes alone, also to a device that takes
  /// several at once: big files that share the Wi-Fi and the other
  /// device's disk each go slower, and one of them standing still for too
  /// long ends the whole send.
  static const int kAloneOver = 200 * 1024 * 1024;

  /// The size above which a file goes alone ([kAloneOver]).
  final int aloneOver;

  /// Told that the device with this id did not answer as itself at an
  /// address: nothing answered there, another device did, or the request
  /// reached another device. The search then asks there again before it
  /// takes the device to be there.
  final void Function(String id, Uri address)? unreached;

  /// This device as it is now (its name can change), named in every
  /// request.
  final Peer Function() me;

  /// Where the device with this id answers right now, or `null`.
  final Future<Uri?> Function(String id) find;
  final Future<OfferReply?> Function(
    Uri base, {
    required int count,
    required int bytes,
    required OfferKind kind,
    required Peer from,
    String? to,
    List<OfferFile> files,
    OfferPlan? plan,
    Duration timeout,
  })
  offer;
  final Future<OfferState?> Function(Uri base, String id) check;
  final Future<void> Function(Uri base, String id) done;
  final Future<UploadOutcome> Function(
    Uri base,
    File file,
    String id, {
    int? index,
    int sharing,
    String? folder,
    void Function(int sent)? onProgress,
    void Function(String savedAs)? onSaved,
    CancelSignal? cancel,
  })
  upload;

  /// How long to wait for the person at the other device to answer.
  final Duration askWait;

  /// How often to ask whether they have answered.
  final Duration pollEvery;

  /// The longest the search may take, whatever the network service does.
  final Duration findTimeout;

  /// Tells whether a VPN is on; asked only when the device can't be found,
  /// to say why that may be.
  final Future<bool> Function()? vpnOn;

  /// Sends [files] to [target] as one request of [kind].
  ///
  /// [onStatus] is told each time the send moves on while it is under
  /// way: it looks for the device, it is asked about there, and the first
  /// file that is not over changes. [onStage] hears where it stands, once
  /// each time that changes, just before [onStatus] is told so.
  /// [onReached] gets the address at which [target] itself answered, and
  /// [onProgress] how far the files are (not for a text, which is through
  /// before anyone could look). [onFile] hears of each file by its place
  /// in [files]: that it started, how many of its bytes are through, and
  /// how it ended; one that was stopped with the send is `waiting` again.
  /// [folderOf] says the folder a file lies in when it was picked with a
  /// folder (`Trip/day 1`): the receiver saves it there, and the request
  /// lists it with the file, for the other device's question to show.
  ///
  /// [cancel] stops the send wherever it stands: while it looks for the
  /// device, while the other device asks its user (the request is then
  /// taken back, which closes the question there), or in the middle of a
  /// file, which the receiver then drops.
  ///
  /// [plan] is what the user confirmed after a check for duplicates; it
  /// goes with the request. [checkFirst] makes that check now, for a send
  /// to a device that could not be asked before: it is called with each
  /// address the device may be at until one answers as the device, and
  /// what it finds replaces [plan] and may leave files out. [onSaved]
  /// hears the name a file was saved under on the other device, when
  /// that device says it. Neither is for a text.
  Future<SendResult> run(
    List<File> allFiles, {
    required OfferKind kind,
    required SavedDevice target,
    void Function()? onStatus,
    void Function(SendStage stage)? onStage,
    Future<void> Function(Uri address)? onReached,
    void Function(String id)? onRequest,
    void Function(SendProgress progress)? onProgress,
    void Function(int index, FileStage stage, int sent)? onFile,
    String? Function(File file)? folderOf,
    SendPlan? plan,
    Future<StartCheck> Function(Uri address)? checkFirst,
    void Function(int index, String savedAs)? onSaved,
    void Function(String step)? onTrace,
    CancelSignal? cancel,
  }) async {
    // What this try went through, for the log: addresses and fixed
    // words, never a file's name.
    void trace(String step) => onTrace?.call(step);
    // The files that go, and the place of each among all of them: a
    // check at the start may leave some out.
    var files = allFiles;
    var placeOf = [for (var i = 0; i < allFiles.length; i++) i];
    var total = files.length;
    bool stopped() => cancel?.cancelled ?? false;

    /// [wait], or sooner when the send is stopped.
    Future<T?> unlessStopped<T>(Future<T?> wait) => cancel == null
        ? wait
        : Future.any([wait, cancel.whenCancelled.then((_) => null)]);
    SendResult result(
      SendEnd end, {
      int sent = 0,
      int failed = 0,
      bool vpn = false,
    }) => SendResult(
      end: end,
      kind: kind,
      target: target.name,
      total: total,
      sent: sent,
      failed: failed,
      vpn: vpn,
    );
    Future<SendResult> notFound() async {
      var vpn = false;
      try {
        vpn = await vpnOn?.call() ?? false;
      } catch (_) {
        // Not knowing about a VPN must not change the outcome.
      }
      return result(SendEnd.notFound, vpn: vpn);
    }

    if (total == 0) return result(SendEnd.done);
    if (stopped()) return result(SendEnd.cancelled);

    SendStage? stage;
    void stageIs(SendStage now) {
      if (now == stage) return;
      stage = now;
      onStage?.call(now);
    }

    stageIs(SendStage.looking);
    onStatus?.call();
    Uri? found;
    try {
      // Awaited in a function of its own, so the time limit is put on a
      // future of the right type whatever [find] hands back.
      Future<Uri?> search() async => await find(target.id);
      found = await unlessStopped(
        search().timeout(findTimeout, onTimeout: () => null),
      );
    } catch (_) {
      // A search that can't run finds nothing.
    }
    if (stopped()) return result(SendEnd.cancelled);
    // Where the device may be: where it announces itself now, then where it
    // answered last time.
    final last = target.address;
    var candidates = [?found, if (last != null && last != found) last];
    trace(
      'search: ${found?.host ?? 'nothing'}'
      '${last == null ? ', no last address' : ', last address ${last.host}'}',
    );
    if (candidates.isEmpty) return notFound();

    var bytes = 0;
    final sizes = <int>[];
    Uri? base;
    OfferReply? reply;
    // Whether the device answered the check at the start nowhere.
    var unchecked = false;
    // At most twice: see the end of the loop.
    for (var pass = 0; ; pass++) {
      if (checkFirst != null && kind != OfferKind.text) {
        var answered = false;
        unchecked = false;
        for (final candidate in candidates) {
          final checked = await unlessStopped(checkFirst(candidate));
          if (stopped()) return result(SendEnd.cancelled);
          trace(
            'duplicates check at ${candidate.host}: '
            '${checked == null || !checked.reached ? 'not reached' : 'reached, ${checked.keep?.length ?? allFiles.length} of ${allFiles.length} to send'}',
          );
          if (checked == null || !checked.reached) continue;
          answered = true;
          // It is there: it is asked first, and only for what it misses.
          candidates = [
            candidate,
            for (final other in candidates)
              if (other != candidate) other,
          ];
          plan = checked.plan;
          final keep = checked.keep;
          if (keep != null) {
            placeOf = [
              for (final place in keep)
                if (place >= 0 && place < allFiles.length) place,
            ];
            files = [for (final place in placeOf) allFiles[place]];
            total = files.length;
          }
          if (total == 0) {
            // Everything is there already: nothing to ask for.
            await onReached?.call(candidate);
            return result(SendEnd.done);
          }
          break;
        }
        // It answered the check nowhere: it is asked to take the files as
        // ever, which says why it cannot (busy, no folder), or that it is
        // not there. Should it say yes, it has come just now: see below.
        unchecked = !answered;
      }

      bytes = 0;
      sizes.clear();
      for (final file in files) {
        var size = 0;
        try {
          size = await file.length();
        } on FileSystemException {
          // Gone since it was picked; its upload will count as failed.
        }
        sizes.add(size);
        bytes += size;
      }
      // A text is one upload that is shown, not saved: it has no list.
      final listed = kind == OfferKind.text
          ? const <OfferFile>[]
          : [
              for (var i = 0; i < total; i++)
                OfferFile(
                  fileName(files[i]),
                  sizes[i],
                  folder: folderOf?.call(files[i]),
                  copy: plan?.copies.contains(placeOf[i]) ?? false,
                ),
            ];
      final checked = plan;
      final offerPlan = checked == null || kind == OfferKind.text
          ? null
          : OfferPlan(
              place: checked.place,
              skipped: checked.skipped,
              skippedBytes: checked.skippedBytes,
              copies: listed.where((file) => file.copy).length,
              copyBytes: listed
                  .where((file) => file.copy)
                  .fold(0, (all, file) => all + file.bytes),
            );

      // The first answer from the chosen device decides. An answer from any
      // other device (the address may be someone else's by now) is no answer.
      // With two places to try, each gets less time, so "not found" still
      // comes within about ten seconds.
      final patience = Duration(seconds: candidates.length > 1 ? 3 : 5);
      base = null;
      reply = null;
      for (final candidate in candidates) {
        if (stopped()) return result(SendEnd.cancelled);
        final asked = offer(
          candidate,
          count: total,
          bytes: bytes,
          kind: kind,
          from: me(),
          to: target.id,
          files: listed,
          plan: offerPlan,
          timeout: patience,
        );
        final answer = await unlessStopped(asked);
        if (stopped()) {
          // The device may take the request after all: then it is taken
          // back, or a question would stay open there.
          unawaited(
            asked
                .then<void>((late) async {
                  final id = late?.id;
                  if (id != null) await done(candidate, id);
                })
                .catchError((Object _) {}),
          );
          return result(SendEnd.cancelled);
        }
        trace(
          'asked ${candidate.host}: '
          '${answer == null
              ? 'no answer'
              : answer.who?.id != target.id
              ? 'another device answered'
              : answer.state.name}',
        );
        if (answer == null ||
            answer.who?.id != target.id ||
            answer.state == OfferState.other) {
          unreached?.call(target.id, candidate);
          continue;
        }
        base = candidate;
        reply = answer;
        break;
      }
      if (base == null || reply == null) return notFound();
      // It did not answer the check and now says yes: it has come in
      // between (a phone that wakes up). Sent now, it would get every
      // file, also those it has, as copies. The request is taken back
      // and it is checked once more; if it is silent to the check again
      // though it takes requests, everything goes, as ever.
      final takes =
          reply.state == OfferState.accepted ||
          reply.state == OfferState.asking;
      if (!unchecked || pass > 0 || !takes) break;
      trace('it answers now: checking again');
      final early = reply.id;
      if (early != null) await done(base, early);
      candidates = [
        base,
        for (final other in candidates)
          if (other != base) other,
      ];
    }
    await onReached?.call(base);

    var state = reply.state;
    final id = reply.id;
    if (id != null) onRequest?.call(id);

    /// Ends the request on the other device and this send with it.
    Future<SendResult> stop(SendEnd end, {int sent = 0, int failed = 0}) async {
      if (id != null) await done(base!, id);
      return result(end, sent: sent, failed: failed);
    }

    if (stopped()) return stop(SendEnd.cancelled);
    if (state == OfferState.asking && id != null) {
      stageIs(SendStage.asking);
      onStatus?.call();
      final waited = Stopwatch()..start();
      while (state == OfferState.asking) {
        if (waited.elapsed >= askWait) return stop(SendEnd.noAnswer);
        await unlessStopped(Future<void>.delayed(pollEvery));
        if (stopped()) return stop(SendEnd.cancelled);
        // One check without an answer doesn't end the wait.
        state = await check(base, id) ?? OfferState.asking;
      }
    }
    if (state != reply.state) trace('then: ${state.name}');
    switch (state) {
      case OfferState.accepted when id != null:
        break;
      case OfferState.declined:
        return result(SendEnd.declined);
      case OfferState.unavailable:
        return result(SendEnd.cantSave);
      case OfferState.busy:
        return result(SendEnd.busy);
      case OfferState.stale:
        return result(SendEnd.stale);
      case OfferState.accepted ||
          OfferState.asking ||
          OfferState.gone ||
          OfferState.other:
        return result(SendEnd.noAnswer);
    }

    final shows = kind != OfferKind.text;
    final atOnce = shows ? reply.atOnce : 1;
    final at = base;
    var sent = 0;
    var failed = 0;
    // What is through of the files that went, and what all the files that
    // went or may still go come to: a file that failed is in neither.
    var through = 0;
    var toSend = bytes;
    // The files that are going, each with how much of it is through.
    final going = <int, int>{};
    var next = 0;
    // Whether a file that goes alone is going, and what completes when a
    // file is over: those that wait for their turn then look again.
    var bigGoing = false;
    var freed = Completer<void>();
    // What ended the whole send, once something has.
    SendEnd? ended;
    // Stops every upload that is going: when the user stops the send, and
    // when one upload shows that the send is over.
    final halt = CancelSignal(cancel);
    void end(SendEnd how) {
      ended ??= how;
      halt.cancel();
    }

    // The first file that is not over: where the whole send stands.
    int first() => sent + failed < total ? sent + failed + 1 : total;
    int? said;
    void say() {
      final index = first();
      if (index == said) return;
      said = index;
      stageIs(SendStage.sending);
      onStatus?.call();
    }

    void tell() {
      if (!shows) return;
      onProgress?.call(
        SendProgress(
          index: first(),
          count: total,
          sent: through + going.values.fold(0, (all, one) => all + one),
          bytes: toSend,
        ),
      );
    }

    Future<void> worker() async {
      while (ended == null && next < total) {
        if (stopped()) return end(SendEnd.cancelled);
        if (going.isNotEmpty && (bigGoing || sizes[next] > aloneOver)) {
          // A big file goes alone: it waits for those that are going,
          // and the files after it wait for it.
          await freed.future;
          continue;
        }
        final i = next++;
        final big = sizes[i] > aloneOver;
        if (big) bigGoing = true;
        say();
        going[i] = 0;
        if (shows) onFile?.call(placeOf[i], FileStage.going, 0);
        tell();
        var outcome = UploadOutcome.failed;
        // How the request stands there, when a broken connection made
        // this file ask.
        OfferState? asked;
        for (var again = 0; ; again++) {
          asked = null;
          outcome = await upload(
            at,
            files[i],
            id,
            index: shows ? i : null,
            sharing: atOnce,
            folder: shows ? folderOf?.call(files[i]) : null,
            onProgress: shows
                ? (ofThisFile) {
                    if (!going.containsKey(i)) return;
                    going[i] = ofThisFile;
                    onFile?.call(placeOf[i], FileStage.going, ofThisFile);
                    tell();
                  }
                : null,
            onSaved: shows && onSaved != null
                ? (name) => onSaved(placeOf[i], name)
                : null,
            cancel: halt,
          );
          if (outcome != UploadOutcome.networkError ||
              ended != null ||
              again >= retries) {
            break;
          }
          // The connection broke off in the middle: the Wi-Fi stood still
          // for a moment, or the other device's disk did. While the
          // request stands there, the file goes again from its start.
          going[i] = 0;
          if (shows) onFile?.call(placeOf[i], FileStage.waiting, 0);
          tell();
          final waited = Stopwatch()..start();
          while (ended == null && waited.elapsed < retryWait) {
            await Future<void>.delayed(pollEvery);
            if (ended != null || halt.cancelled) break;
            asked = await check(at, id);
            if (asked == OfferState.accepted ||
                asked == OfferState.declined ||
                asked == OfferState.gone) {
              break;
            }
          }
          if (ended != null || halt.cancelled) break;
          if (asked != OfferState.accepted) break;
          if (shows) onFile?.call(placeOf[i], FileStage.going, 0);
        }
        going.remove(i);
        if (big) bigGoing = false;
        final turn = freed;
        freed = Completer<void>();
        turn.complete();
        if (outcome == UploadOutcome.saved) {
          sent++;
          through += sizes[i];
          if (shows) onFile?.call(placeOf[i], FileStage.done, sizes[i]);
          // With others still going, the number moves on now; alone, it
          // moves when the next file starts.
          if (going.isNotEmpty) say();
          continue;
        }
        if (ended != null || outcome == UploadOutcome.cancelled) {
          // Stopped with the send: by the user, or by what another file
          // found out.
          if (shows) onFile?.call(placeOf[i], FileStage.waiting, 0);
          return end(SendEnd.cancelled);
        }
        // The file did not go through. How the request stands there says
        // why: "declined" is only said after "accepted" when the user of
        // the other device stopped the transfer; "gone" means the request
        // is over there, and no file after this one would be taken.
        final there = asked ?? await check(at, id);
        if (ended != null) {
          if (shows) onFile?.call(placeOf[i], FileStage.waiting, 0);
          return;
        }
        if (there == OfferState.declined) {
          if (shows) onFile?.call(placeOf[i], FileStage.waiting, 0);
          return end(SendEnd.cancelledThere);
        }
        if (there == OfferState.gone || outcome == UploadOutcome.networkError) {
          if (shows) onFile?.call(placeOf[i], FileStage.waiting, 0);
          return end(SendEnd.connectionLost);
        }
        failed++;
        toSend -= sizes[i];
        if (shows) onFile?.call(placeOf[i], FileStage.failed, 0);
        if (going.isNotEmpty) say();
      }
    }

    await Future.wait([for (var w = 0; w < atOnce && w < total; w++) worker()]);
    trace('files: $sent sent, $failed failed of $total, $atOnce at once');
    final how = ended;
    if (how != null) return stop(how, sent: sent, failed: failed);
    await done(base, id);
    return result(SendEnd.done, sent: sent, failed: failed);
  }
}
