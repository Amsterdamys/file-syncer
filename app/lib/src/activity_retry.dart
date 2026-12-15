import 'dart:async';
import 'dart:io';

import 'activity.dart';
import 'controller.dart';
import 'send_controller.dart';
import 'settings.dart';
import 'shell.dart';

// Sending again from the history. A retry is a review first: what is
// worked out here only opens "Review before sending" for the files and
// devices that did not get there; nothing goes before Send is pressed
// there. What comes of it is a new record that names the old one.

/// What can be tried again of one sent transfer, or of one file of it,
/// looked at now: which files are still here, which devices are still
/// the user's, and which of them are there.
class RetryOffer {
  const RetryOffer({
    required this.op,
    required this.files,
    required this.missing,
    required this.to,
    required this.forgotten,
    required this.have,
    required this.offline,
    required this.exact,
  });

  final ActivityOp op;

  /// The files that did not get to a device of [to] and can be read
  /// here now, in the order they were sent in.
  final List<ActivityFile> files;

  /// Those whose original is not here any more, or was never kept (a
  /// copy made only for sending).
  final List<ActivityFile> missing;

  /// The devices that miss something and are still the user's, under
  /// the names they have now.
  final List<ActivityPeer> to;

  /// The devices that miss something and were forgotten: nothing is
  /// offered for them.
  final List<String> forgotten;

  /// The names of the devices that have everything that is asked about.
  final List<String> have;

  /// The names of the devices of [to] that are not there now.
  final List<String> offline;

  /// Whether every device of [to] misses every file of [files] and
  /// [missing]: the review is then for exactly the pairs that failed.
  /// Otherwise it lists every unfinished file for every such device,
  /// and its check for duplicates leaves out what a device has.
  final bool exact;

  /// Whether anything can be sent again without choosing a file anew.
  bool get ready => files.isNotEmpty && to.isNotEmpty;
}

/// What can be tried again of [op], or of its one [file]; `null` for
/// what is never tried again from the history: something received, a
/// text (nothing of it is kept), a batch of auto-sync (it tries again
/// by itself), and a transfer in which everything got everywhere.
RetryOffer? retryOffer(
  AppController app,
  SendController send,
  Activity activity,
  ActivityOp op, {
  ActivityFile? file,
}) {
  if (op.direction != ActivityDirection.sent ||
      op.kind == ActivityKind.text ||
      op.kind == ActivityKind.autoSync) {
    return null;
  }
  final known = app.knownDevices;
  final pairs = [
    for (final pair in activity.unfinished(op.id))
      if (file == null || pair.file.item == file.item) pair,
  ];
  if (pairs.isEmpty) return null;
  final to = <String, ActivityPeer>{};
  final forgotten = <String>{};
  final wanted = <String, ActivityFile>{};
  final byPeer = <String, Set<String>>{};
  for (final pair in pairs) {
    final peer = pair.outcome.peer;
    final now = known[peer.id];
    if (now == null) {
      forgotten.add(peer.name);
      continue;
    }
    to[peer.id] = ActivityPeer(peer.id, now.name);
    wanted[pair.file.item] = pair.file;
    byPeer.putIfAbsent(peer.id, () => {}).add(pair.file.item);
  }
  final files = wanted.values.toList()
    ..sort((a, b) => a.place.compareTo(b.place));
  final here = [
    for (final f in files)
      if (activity.fileState(f) == ActivityFileState.here) f,
  ];
  final good = <String, String>{};
  final bad = <String>{};
  for (final outcome in activity.outcomes(op.id, item: file?.item)) {
    if (outcome.outcome.ok) {
      good[outcome.peer.id] = outcome.peer.name;
    } else {
      bad.add(outcome.peer.id);
    }
  }
  return RetryOffer(
    op: op,
    files: here,
    missing: [
      for (final f in files)
        if (!here.contains(f)) f,
    ],
    to: to.values.toList(),
    forgotten: forgotten.toList(),
    have: [
      for (final MapEntry(:key, :value) in good.entries)
        if (!bad.contains(key)) value,
    ],
    offline: [
      for (final peer in to.values)
        if (!_there(send, peer.id)) peer.name,
    ],
    exact: byPeer.values.every((items) => items.length == wanted.length),
  );
}

bool _there(SendController send, String id) =>
    send.devices.any((d) => d.peer.id == id && !d.outdated);

/// The devices a file whose original is gone would be sent to when it
/// is chosen again: those that miss it, or, when it got everywhere, all
/// it was sent to. Only devices that are still the user's.
List<ActivityPeer> chooseAgainTargets(
  AppController app,
  Activity activity,
  ActivityOp op,
  ActivityFile file,
  RetryOffer? offer,
) {
  if (op.direction != ActivityDirection.sent ||
      op.kind == ActivityKind.text ||
      op.kind == ActivityKind.autoSync) {
    return const [];
  }
  if (offer != null) return offer.to;
  final known = app.knownDevices;
  return [
    for (final outcome in activity.outcomes(op.id, item: file.item))
      if (known[outcome.peer.id] case final now?)
        ActivityPeer(outcome.peer.id, now.name),
  ];
}

SavedDevice _saved(SendController send, ActivityPeer peer) {
  final found = send.devices
      .where((d) => d.peer.id == peer.id && !d.outdated)
      .firstOrNull;
  return SavedDevice(
    id: peer.id,
    name: found?.peer.name ?? peer.name,
    address: found?.address,
  );
}

/// Opens the review for what [offer] names, looked at once more: a file
/// that went meanwhile is left out, and with none left nothing opens
/// (`false`). The devices that are ticked on Home stay as they are.
Future<bool> startRetry(
  SendController send,
  Activity activity,
  RetryOffer offer,
) async {
  final files = [
    for (final file in offer.files)
      if (activity.fileState(file) == ActivityFileState.here)
        PickedFile(File(file.localPath!), folder: file.folder),
  ];
  if (files.isEmpty || offer.to.isEmpty) return false;
  // Who is there is asked afresh: the review says so, and waits.
  unawaited(send.search());
  await send.prepare(
    files,
    to: [for (final peer in offer.to) _saved(send, peer)],
    retryOf: offer.op.id,
  );
  return true;
}

/// **Choose original again**: the system's chooser, and then the review
/// for what was chosen there, for [to]. Nothing when the chooser is
/// closed without a choice (`false`). What is chosen is shown by its own
/// name in the review: no file is taken for the old one by its name.
Future<bool> chooseOriginalAgain(
  AppController app,
  SendController send,
  ActivityOp op,
  List<ActivityPeer> to, {
  String? folder,
}) async {
  if (to.isEmpty) return false;
  final picked = await app.shell.chooseFiles(app.strings);
  if (picked.isEmpty) return false;
  unawaited(send.search());
  await send.prepare(
    [
      for (final one in picked)
        PickedFile(
          one.file,
          temporary: one.temporary,
          modified: one.modified,
          // Where the old one lay below what was sent.
          folder: picked.length == 1 ? folder : one.folder,
        ),
    ],
    to: [for (final peer in to) _saved(send, peer)],
    retryOf: op.id,
  );
  return true;
}

/// In the review of a retry of [opId] for the devices named [targets]:
/// the names of the devices of that transfer that are not asked again
/// because they have everything. None when the record is gone.
List<String> retryHave(Activity? activity, int opId, List<String> targets) {
  if (activity == null) return const [];
  final good = <String, String>{};
  final bad = <String>{};
  for (final outcome in activity.outcomes(opId)) {
    if (outcome.outcome.ok) {
      good[outcome.peer.id] = outcome.peer.name;
    } else {
      bad.add(outcome.peer.id);
    }
  }
  return [
    for (final MapEntry(:key, :value) in good.entries)
      if (!bad.contains(key) && !targets.contains(value)) value,
  ];
}
