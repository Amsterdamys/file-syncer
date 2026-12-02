import 'dart:io';

import 'package:screensync_protocol/protocol.dart';

import 'l10n.dart';
import 'peer_client.dart';
import 'settings.dart';

enum SendEnd {
  done,
  notFound,
  connectionLost,
  declined,
  noAnswer,
  cantSave,
  busy,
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
  });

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
      SendEnd.done =>
        text
            ? (sent == total ? s.textSent(target) : s.textNotSent)
            : (failed == 0 ? s.sent(sent, target) : s.sentFailed(sent, failed)),
    };
  }
}

/// One send to one device: find it, ask whether it takes the files, make
/// sure the device that answers is the one that was chosen, send each file.
///
/// How a device is found ([find]) and how it is talked to ([offer], [check],
/// [done], [upload]) are handed in, so nothing here knows about Wi-Fi.
class SendRunner {
  SendRunner({
    required this.me,
    required this.strings,
    required this.find,
    required this.offer,
    required this.check,
    required this.done,
    required this.upload,
    this.askWait = const Duration(seconds: 60),
    this.pollEvery = const Duration(seconds: 1),
    this.findTimeout = const Duration(seconds: 5),
    this.vpnOn,
  });

  /// This device as it is now (its name can change), named in every
  /// request.
  final Peer Function() me;

  /// The language of the lines handed to `onStatus`, as it is now.
  final Strings Function() strings;

  /// Where the device with this id answers right now, or `null`.
  final Future<Uri?> Function(String id) find;
  final Future<OfferReply?> Function(
    Uri base, {
    required int count,
    required int bytes,
    required OfferKind kind,
    required Peer from,
    String? to,
    Duration timeout,
  })
  offer;
  final Future<OfferState?> Function(Uri base, String id) check;
  final Future<void> Function(Uri base, String id) done;
  final Future<UploadOutcome> Function(Uri base, File file, String id) upload;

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
  /// [onStatus] gets each line to show while the send is under way, and
  /// [onReached] the address at which [target] itself answered.
  Future<SendResult> run(
    List<File> files, {
    required OfferKind kind,
    required SavedDevice target,
    void Function(String status)? onStatus,
    Future<void> Function(Uri address)? onReached,
  }) async {
    final total = files.length;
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

    onStatus?.call(strings().looking(target.name));
    Uri? found;
    try {
      // Awaited in a function of its own, so the time limit is put on a
      // future of the right type whatever [find] hands back.
      Future<Uri?> search() async => await find(target.id);
      found = await search().timeout(findTimeout, onTimeout: () => null);
    } catch (_) {
      // A search that can't run finds nothing.
    }
    // Where the device may be: where it announces itself now, then where it
    // answered last time.
    final last = target.address;
    final candidates = [?found, if (last != null && last != found) last];
    if (candidates.isEmpty) return notFound();

    var bytes = 0;
    for (final file in files) {
      try {
        bytes += await file.length();
      } on FileSystemException {
        // Gone since it was picked; its upload will count as failed.
      }
    }

    // The first answer from the chosen device decides. An answer from any
    // other device (the address may be someone else's by now) is no answer.
    // With two places to try, each gets less time, so "not found" still
    // comes within about ten seconds.
    final patience = Duration(seconds: candidates.length > 1 ? 3 : 5);
    Uri? base;
    OfferReply? reply;
    for (final candidate in candidates) {
      final answer = await offer(
        candidate,
        count: total,
        bytes: bytes,
        kind: kind,
        from: me(),
        to: target.id,
        timeout: patience,
      );
      if (answer == null ||
          answer.who?.id != target.id ||
          answer.state == OfferState.other) {
        continue;
      }
      base = candidate;
      reply = answer;
      break;
    }
    if (base == null || reply == null) return notFound();
    await onReached?.call(base);

    var state = reply.state;
    final id = reply.id;
    if (state == OfferState.asking && id != null) {
      onStatus?.call(strings().waiting(target.name));
      final waited = Stopwatch()..start();
      while (state == OfferState.asking) {
        if (waited.elapsed >= askWait) {
          await done(base, id);
          return result(SendEnd.noAnswer);
        }
        await Future<void>.delayed(pollEvery);
        // One check without an answer doesn't end the wait.
        state = await check(base, id) ?? OfferState.asking;
      }
    }
    switch (state) {
      case OfferState.accepted when id != null:
        break;
      case OfferState.declined:
        return result(SendEnd.declined);
      case OfferState.unavailable:
        return result(SendEnd.cantSave);
      case OfferState.busy:
        return result(SendEnd.busy);
      case OfferState.accepted ||
          OfferState.asking ||
          OfferState.gone ||
          OfferState.other:
        return result(SendEnd.noAnswer);
    }

    var sent = 0;
    var failed = 0;
    for (var i = 0; i < total; i++) {
      onStatus?.call(
        kind == OfferKind.text
            ? strings().sendingText
            : strings().sendingOf(i + 1, total),
      );
      switch (await upload(base, files[i], id)) {
        case UploadOutcome.saved:
          sent++;
        case UploadOutcome.failed:
          failed++;
        case UploadOutcome.networkError || UploadOutcome.cancelled:
          await done(base, id);
          return result(SendEnd.connectionLost, sent: sent, failed: failed);
      }
    }
    await done(base, id);
    return result(SendEnd.done, sent: sent, failed: failed);
  }
}
