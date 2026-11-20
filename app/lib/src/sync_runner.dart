import 'dart:io';

import 'last_address.dart';
import 'scanner.dart';
import 'sent_list.dart';
import 'uploader.dart';

enum SyncEnd { done, macNotFound, connectionLost }

/// How one tap on Sync went.
class SyncResult {
  const SyncResult({
    required this.end,
    required this.total,
    required this.sent,
    required this.failed,
  });

  final SyncEnd end;
  final int total, sent, failed;

  /// The status line shown under the Sync button.
  String get message {
    if (total == 0) return 'Nothing to sync';
    return switch (end) {
      SyncEnd.macNotFound => 'Mac not found',
      SyncEnd.connectionLost =>
        'Sent $sent of $total, stopped: connection lost',
      SyncEnd.done =>
        failed == 0 ? 'Sent $sent' : 'Sent $sent, failed $failed',
    };
  }
}

/// One Sync run: find the Mac, send each file, remember what arrived.
class SyncRunner {
  SyncRunner({
    required this.discover,
    required this.upload,
    required this.sentList,
    required this.lastAddress,
  });

  final Future<Uri?> Function() discover;
  final Future<UploadOutcome> Function(Uri base, File file) upload;
  final SentList sentList;
  final LastAddress lastAddress;

  Future<SyncResult> run(
    List<File> files, {
    void Function(int current, int total)? onProgress,
  }) async {
    final total = files.length;
    if (total == 0) {
      return const SyncResult(end: SyncEnd.done, total: 0, sent: 0, failed: 0);
    }
    final last = await lastAddress.read();
    var base = await discover() ?? last;
    if (base == null) {
      return SyncResult(
          end: SyncEnd.macNotFound, total: total, sent: 0, failed: 0);
    }

    var sent = 0;
    var failed = 0;
    for (var i = 0; i < total; i++) {
      onProgress?.call(i + 1, total);
      var outcome = await upload(base!, files[i]);
      // The address Bonjour gave may be unusable (e.g. IPv6 on a phone that
      // got only that); before giving up, try where the Mac was last time.
      if (outcome == UploadOutcome.networkError &&
          sent == 0 &&
          failed == 0 &&
          last != null &&
          last != base) {
        base = last;
        outcome = await upload(base, files[i]);
      }
      switch (outcome) {
        case UploadOutcome.saved:
          await sentList.add(fileName(files[i]));
          if (sent == 0) await lastAddress.write(base);
          sent++;
        case UploadOutcome.failed:
          failed++;
        case UploadOutcome.networkError:
          final end = sent == 0 && failed == 0
              ? SyncEnd.macNotFound
              : SyncEnd.connectionLost;
          return SyncResult(end: end, total: total, sent: sent, failed: failed);
      }
    }
    return SyncResult(
        end: SyncEnd.done, total: total, sent: sent, failed: failed);
  }
}
