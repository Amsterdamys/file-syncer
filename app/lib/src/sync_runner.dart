import 'dart:io';

import 'package:screensync_protocol/protocol.dart';

import 'last_address.dart';
import 'peer_client.dart';
import 'scanner.dart';
import 'sent_list.dart';

enum SyncEnd { done, macNotFound, connectionLost, declined, noAnswer, cantSave }

/// How one tap on Sync went.
class SyncResult {
  const SyncResult({
    required this.end,
    required this.total,
    required this.sent,
    required this.failed,
    this.vpn = false,
  });

  final SyncEnd end;
  final int total, sent, failed;

  /// A VPN was on when the Mac couldn't be found.
  final bool vpn;

  /// The status line shown under the Sync button.
  String get message {
    if (total == 0) return 'Nothing to sync';
    return switch (end) {
      SyncEnd.macNotFound =>
        vpn
            ? 'Mac not found. A VPN is on and may be hiding the Mac. Turn it '
                  "off, or exclude this app in the VPN's settings."
            : 'Mac not found. Make sure the phone and the Mac are on the same '
                  'Wi-Fi, and that File Syncer is running on the Mac.',
      SyncEnd.declined => 'Declined on the Mac',
      SyncEnd.noAnswer => 'No answer on the Mac',
      SyncEnd.cantSave => "The Mac can't save files",
      SyncEnd.connectionLost =>
        'Sent $sent of $total, stopped: connection lost',
      SyncEnd.done => failed == 0 ? 'Sent $sent' : 'Sent $sent, failed $failed',
    };
  }
}

/// One Sync run: find the Mac, ask whether it takes the files, send each
/// one, remember what arrived.
class SyncRunner {
  SyncRunner({
    required this.me,
    required this.discover,
    required this.offer,
    required this.check,
    required this.done,
    required this.upload,
    required this.sentList,
    required this.lastAddress,
    this.askWait = const Duration(seconds: 60),
    this.pollEvery = const Duration(seconds: 1),
    this.discoverTimeout = const Duration(seconds: 5),
    this.vpnOn,
  });

  /// This device, named in every request.
  final Peer me;
  final Future<Uri?> Function() discover;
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
  final SentList sentList;
  final LastAddress lastAddress;

  /// How long to wait for the person at the Mac to answer.
  final Duration askWait;

  /// How often to ask the Mac whether they have answered.
  final Duration pollEvery;

  /// The longest the search for the Mac may take, whatever the phone's
  /// network service does.
  final Duration discoverTimeout;

  /// Tells whether a VPN is on; asked only when the Mac can't be found, to
  /// say why that may be.
  final Future<bool> Function()? vpnOn;

  /// [onStatus] gets each line to show while the run is under way.
  Future<SyncResult> run(
    List<File> files, {
    void Function(String status)? onStatus,
  }) async {
    final total = files.length;
    SyncResult result(SyncEnd end, {int sent = 0, int failed = 0}) =>
        SyncResult(end: end, total: total, sent: sent, failed: failed);
    Future<SyncResult> notFound() async {
      var vpn = false;
      try {
        vpn = await vpnOn?.call() ?? false;
      } catch (_) {
        // Not knowing about a VPN must not change the outcome.
      }
      return SyncResult(
        end: SyncEnd.macNotFound,
        total: total,
        sent: 0,
        failed: 0,
        vpn: vpn,
      );
    }

    if (total == 0) return result(SyncEnd.done);

    onStatus?.call('Looking for the Mac…');
    final last = await lastAddress.read();
    final found = await discover().timeout(
      discoverTimeout,
      onTimeout: () => null,
    );
    // Where the Mac may be: where Bonjour says, then where it was last time.
    final candidates = [?found, if (last != null && last != found) last];
    if (candidates.isEmpty) return notFound();

    var bytes = 0;
    for (final file in files) {
      try {
        bytes += await file.length();
      } on FileSystemException {
        // Gone since the list was taken; its upload will count as failed.
      }
    }

    // The first usable answer decides. With two places to try, each gets
    // less time, so "Mac not found" still comes within about ten seconds.
    final patience = Duration(seconds: candidates.length > 1 ? 3 : 5);
    Uri? base;
    OfferReply? reply;
    for (final candidate in candidates) {
      reply = await offer(
        candidate,
        count: total,
        bytes: bytes,
        kind: OfferKind.sync,
        from: me,
        timeout: patience,
      );
      if (reply != null) {
        base = candidate;
        break;
      }
    }
    if (base == null || reply == null) return notFound();

    var state = reply.state;
    final id = reply.id;
    if (state == OfferState.asking && id != null) {
      onStatus?.call('Waiting for an answer on the Mac…');
      final waited = Stopwatch()..start();
      while (state == OfferState.asking) {
        if (waited.elapsed >= askWait) {
          await done(base, id);
          return result(SyncEnd.noAnswer);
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
        return result(SyncEnd.declined);
      case OfferState.unavailable:
        return result(SyncEnd.cantSave);
      case OfferState.accepted ||
          OfferState.asking ||
          OfferState.gone ||
          OfferState.busy ||
          OfferState.other:
        return result(SyncEnd.noAnswer);
    }

    var sent = 0;
    var failed = 0;
    for (var i = 0; i < total; i++) {
      onStatus?.call('Sending ${i + 1} of $total…');
      switch (await upload(base, files[i], id)) {
        case UploadOutcome.saved:
          await sentList.add(fileName(files[i]));
          if (sent == 0) await lastAddress.write(base);
          sent++;
        case UploadOutcome.failed:
          failed++;
        case UploadOutcome.networkError:
          await done(base, id);
          return result(SyncEnd.connectionLost, sent: sent, failed: failed);
      }
    }
    await done(base, id);
    return result(SyncEnd.done, sent: sent, failed: failed);
  }
}
