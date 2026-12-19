/// How what arrives on this device gets into Activity: the requests that
/// were sent by hand ([ArrivalRecorder]) and the batches of auto-sync
/// folders ([syncArrivalRecord], [syncBatchRecord]).
///
/// Nothing here throws: whatever goes wrong with the history, receiving
/// and copying go on as they were.
library;

import 'dart:io';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'activity.dart';
import 'controller.dart';
import 'known_devices.dart';

/// Gives [app] its history: kept in the database of [known] (none
/// without one: nothing is recorded then), for the circle the app is in.
/// Call it before `app.start()`. Everything that sends or receives finds
/// it there (`app.activity`), and so do the pages.
Activity attachActivity(
  AppController app,
  KnownDevices known, {
  DateTime Function() now = DateTime.now,
  void Function(String line)? log,
}) => app.activity = Activity(
  store: known.store?.activity,
  circle: () => app.tag,
  now: now,
  log: log,
);

/// One file of a request, as far as the receiver told of it.
class _Seen {
  /// The name it arrives under, and its size as it really comes.
  String? name;
  int? bytes;

  /// The how-manieth file it was to be saved (from 1): its place among
  /// the names the request ends with.
  int? savedIndex;

  /// The name it was saved under, without its folder.
  String? savedName;
}

/// One request for files, from the moment it was decided about.
class _Request {
  _Request(this.offer);

  final Offer offer;
  final key = newActivityKey();
  final rows = <int, _Seen>{};

  /// The user is being asked, or was never asked: `false` once the files
  /// may come.
  bool undecided = true;

  /// The user of this device stopped it.
  bool stopped = false;
}

/// Follows the requests that arrive by hand and writes each into the
/// history when it is over: once, whatever came of it. `AppController`
/// tells it what its receiver says.
class ArrivalRecorder {
  ArrivalRecorder(this._activity, this._now);

  final Activity? Function() _activity;
  final DateTime Function() _now;

  final _open = <String, _Request>{};

  /// A request for files is there: the user is asked, or it is taken at
  /// once.
  void offered(Offer offer) {
    if (offer.kind != OfferKind.files) return;
    _open[offer.id] = _Request(offer);
    // What nobody ever ended is let go: only the last few can be open.
    while (_open.length > 8) {
      _open.remove(_open.keys.first);
    }
  }

  /// The user said yes (or is not asked): the files may come.
  void accepted(String id) => _open[id]?.undecided = false;

  /// The sender gave the request up, or sent another, before the user
  /// answered: nobody declined anything, and nothing is recorded.
  void withdrawn(String id) {
    if (_open[id]?.undecided ?? false) _open.remove(id);
  }

  /// The user said no to the request [id]: recorded now, as a decline.
  /// Nothing for a request that was withdrawn first: a question that was
  /// closed for the user is no answer of theirs.
  void declined(String id) => _safely(() {
    final request = _open.remove(id);
    if (request == null || !request.undecided) return;
    _write(request, const [], null, (_) => (ActivityOutcome.declined, null));
  });

  void arriving(String id, int row, String name, int bytes) {
    final seen = _open[id]?.rows.putIfAbsent(row, _Seen.new);
    seen
      ?..name = name
      ..bytes = bytes;
  }

  /// The file on [row] of request [id] is on disk under [name], the
  /// [index]th of the request to be saved.
  void saved(String id, int row, int index, String name) {
    final seen = _open[id]?.rows.putIfAbsent(row, _Seen.new);
    seen
      ?..savedIndex = index
      ..savedName = name;
  }

  /// The user of this device stopped what is arriving.
  void stoppedHere() {
    for (final request in _open.values) {
      if (!request.undecided) request.stopped = true;
    }
  }

  /// The request [id] is over; [names] are the paths its files were
  /// saved under inside [folder], in the order they were saved in.
  void finished(String id, Directory folder, List<String> names) => _safely(() {
    final request = _open.remove(id);
    if (request == null) return;
    _write(
      request,
      names,
      folder.path,
      (_) => request.stopped
          ? (ActivityOutcome.stopped, null)
          : (ActivityOutcome.notSaved, null),
    );
  });

  /// This device stopped listening (the app left the screen, the key
  /// changed). A question that was open is closed without an answer; a
  /// request whose end the receiver did not tell any more is recorded
  /// with what is known to be saved, in [folder].
  void cutOff(String folder) => _safely(() {
    final open = [..._open.values];
    _open.clear();
    for (final request in open) {
      if (request.undecided) continue;
      _write(
        request,
        null,
        folder,
        (_) => request.stopped
            ? (ActivityOutcome.stopped, null)
            : (ActivityOutcome.notSaved, ActivityWhy.cutOff),
      );
    }
  });

  /// A text arrived from [from]: that it did, and nothing of it.
  void text(Peer from) => _safely(() {
    _activity()?.record(
      ActivityDraft(
        key: newActivityKey(),
        at: _now(),
        direction: ActivityDirection.received,
        kind: ActivityKind.text,
        outcomes: [
          ActivityDraftOutcome(
            item: '',
            peer: ActivityPeer(from.id, from.name),
            outcome: ActivityOutcome.received,
          ),
        ],
      ),
    );
  });

  void _safely(void Function() work) {
    try {
      work();
    } on Object {
      // The history is not what receiving is for.
    }
  }

  /// Writes [request] down. [names] are the paths that were saved, by
  /// the order of saving; `null` when the receiver never said them, and
  /// then a file's place is only known when it lies in no folder.
  /// [missing] says how a file that is not here ended.
  void _write(
    _Request request,
    List<String>? names,
    String? base,
    (ActivityOutcome, ActivityWhy?) Function(int row) missing,
  ) {
    final activity = _activity();
    if (activity == null) return;
    final offer = request.offer;
    final peer = ActivityPeer(offer.from.id, offer.from.name);
    final files = <ActivityDraftFile>[];
    final outcomes = <ActivityDraftOutcome>[];
    final used = <int>{};

    /// The path inside the receiving folder that the file on [row] was
    /// saved under; `null` when it was not saved, or nobody said where.
    String? savedPath(int row, String? folder) {
      final seen = request.rows[row];
      final index = seen?.savedIndex;
      if (seen == null || index == null) return null;
      if (names != null) {
        if (index < 1 || index > names.length) return null;
        used.add(index - 1);
        return names[index - 1];
      }
      return folder == null ? seen.savedName : null;
    }

    void add(int row, String item, {String? name, String? folder, int? bytes}) {
      final seen = request.rows[row];
      final path = savedPath(row, folder);
      final wasSaved = seen?.savedIndex != null;
      final cut = path?.lastIndexOf('/') ?? -1;
      files.add(
        ActivityDraftFile(
          item: item,
          place: files.length,
          name: name ?? (wasSaved ? null : seen?.name),
          // Where it lies here when it is here, else where it lay there.
          folder: path == null
              ? folder
              : cut < 0
              ? null
              : path.substring(0, cut),
          bytes: seen?.bytes ?? bytes,
          localName: path == null
              ? (wasSaved ? seen?.savedName : null)
              : path.substring(cut + 1),
          localPath: path == null || base == null ? null : '$base/$path',
        ),
      );
      final (outcome, why) = wasSaved
          ? (ActivityOutcome.received, null)
          : missing(row);
      outcomes.add(
        ActivityDraftOutcome(
          item: item,
          peer: peer,
          outcome: outcome,
          why: why,
        ),
      );
    }

    for (final (row, file) in offer.files.indexed) {
      add(row, '$row', name: file.name, folder: file.folder, bytes: file.bytes);
    }
    // What came without being listed: a sender from before lists nothing.
    final unlisted =
        request.rows.keys.where((row) => row >= offer.files.length).toList()
          ..sort();
    for (final row in unlisted) {
      add(row, 'r$row');
    }
    // What the request ends with and no file told of: saved, and so
    // recorded, with nothing made up about it.
    for (final (i, path) in (names ?? const <String>[]).indexed) {
      if (used.contains(i)) continue;
      final cut = path.lastIndexOf('/');
      files.add(
        ActivityDraftFile(
          item: 'n$i',
          place: files.length,
          folder: cut < 0 ? null : path.substring(0, cut),
          localName: path.substring(cut + 1),
          localPath: base == null ? null : '$base/$path',
        ),
      );
      outcomes.add(
        ActivityDraftOutcome(
          item: 'n$i',
          peer: peer,
          outcome: ActivityOutcome.received,
        ),
      );
    }
    // Nothing is known of its files: the request itself says how it went.
    if (outcomes.isEmpty) {
      final (outcome, why) = missing(-1);
      outcomes.add(
        ActivityDraftOutcome(item: '', peer: peer, outcome: outcome, why: why),
      );
    }
    final sentAs = offer.files.isEmpty
        ? null
        : sharedTopFolder(offer.files.map((file) => file.folder));
    // The folder under the name it got here ("Trip (2)"), when it is here.
    final here = sharedTopFolder([
      for (final file in files)
        if (file.localName != null) file.folder,
    ]);
    activity.record(
      ActivityDraft(
        key: request.key,
        at: _now(),
        direction: ActivityDirection.received,
        kind: sentAs != null ? ActivityKind.folder : ActivityKind.files,
        folder: sentAs == null ? null : here ?? sentAs,
        files: files,
        outcomes: outcomes,
      ),
    );
  }
}

/// The record of a batch of an auto-sync folder that arrived on this
/// device: [names] were saved now, as paths inside [directory]. The name
/// a file had on its device is not told with a batch, so only the name it
/// has here is kept. A file's size is read from the file.
ActivityDraft syncArrivalRecord({
  required DateTime at,
  required Peer from,
  required String rule,
  required String folderName,
  required Directory directory,
  required List<String> names,
}) {
  final peer = ActivityPeer(from.id, from.name);
  int? sizeOf(String path) {
    try {
      return File(path).lengthSync();
    } on Object {
      return null;
    }
  }

  return ActivityDraft(
    key: newActivityKey(),
    at: at,
    direction: ActivityDirection.received,
    kind: ActivityKind.autoSync,
    folder: folderName,
    rule: rule,
    files: [
      for (final (i, path) in names.indexed)
        () {
          final cut = path.lastIndexOf('/');
          final whole = '${directory.path}/$path';
          return ActivityDraftFile(
            item: '$i',
            place: i,
            folder: cut < 0 ? null : path.substring(0, cut),
            bytes: sizeOf(whole),
            localName: path.substring(cut + 1),
            localPath: whole,
          );
        }(),
    ],
    outcomes: [
      for (var i = 0; i < names.length; i++)
        ActivityDraftOutcome(
          item: '$i',
          peer: peer,
          outcome: ActivityOutcome.received,
        ),
    ],
  );
}

/// The record of what somebody took by link: of [files], those at the
/// places [given]. [name] is the user's word for "by link", for the
/// search. Nobody is named: who it was is not known. [copies] are the
/// paths that were made only for the link.
ActivityDraft linkRecord({
  required String key,
  required DateTime at,
  required String name,
  required List<LinkFile> files,
  required Set<int> given,
  Set<String> copies = const {},
}) {
  final places = given.toList()..sort();
  (String?, String) split(LinkFile file) {
    final cut = file.name.lastIndexOf('/');
    return (
      cut < 0 ? null : file.name.substring(0, cut),
      file.name.substring(cut + 1),
    );
  }

  final top = sharedTopFolder([for (final at in places) split(files[at]).$1]);
  return ActivityDraft(
    key: key,
    at: at,
    direction: ActivityDirection.sent,
    kind: top == null ? ActivityKind.files : ActivityKind.folder,
    folder: top,
    files: [
      for (final at in places)
        () {
          final (folder, own) = split(files[at]);
          return ActivityDraftFile(
            item: '$at',
            place: at,
            name: own,
            folder: folder,
            bytes: files[at].bytes,
            localName: own,
            localPath: copies.contains(files[at].path) ? null : files[at].path,
          );
        }(),
    ],
    outcomes: [
      for (final at in places)
        ActivityDraftOutcome(
          item: '$at',
          peer: ActivityPeer(kLinkPeerId, name),
          outcome: ActivityOutcome.delivered,
        ),
    ],
  );
}

/// One file of a batch of an auto-sync folder that this device copied to
/// another: where it lies in the source folder ([relPath], parts joined
/// with `/`), and whether the device took it now or had the same file.
class SyncBatchFile {
  const SyncBatchFile({
    required this.relPath,
    required this.bytes,
    required this.path,
    required this.matched,
    this.savedAs,
  });

  final String relPath;
  final int bytes;

  /// Where it is on this device.
  final String path;

  /// The device had the same file already: nothing was sent.
  final bool matched;

  /// The path the device said it saved it under, in its folder.
  final String? savedAs;
}

/// The record of a batch of the auto-sync folder [folderName] (rule
/// [rule]) that this device copied to [to]: [files] are what the device
/// confirmed in it. `null` when it confirmed no file that was sent: a
/// batch that found everything there, or that did not get through, is
/// not a transfer to tell of (auto-sync tries again by itself, and says
/// how it stands on its own pages).
ActivityDraft? syncBatchRecord({
  required DateTime at,
  required ActivityPeer to,
  required String rule,
  required String folderName,
  required List<SyncBatchFile> files,
}) {
  if (!files.any((file) => !file.matched)) return null;
  return ActivityDraft(
    key: newActivityKey(),
    at: at,
    direction: ActivityDirection.sent,
    kind: ActivityKind.autoSync,
    folder: folderName,
    rule: rule,
    files: [
      for (final (i, file) in files.indexed)
        () {
          final cut = file.relPath.lastIndexOf('/');
          final name = file.relPath.substring(cut + 1);
          return ActivityDraftFile(
            item: '$i',
            place: i,
            name: name,
            folder: cut < 0 ? null : file.relPath.substring(0, cut),
            bytes: file.bytes,
            localName: name,
            localPath: file.path,
          );
        }(),
    ],
    outcomes: [
      for (final (i, file) in files.indexed)
        ActivityDraftOutcome(
          item: '$i',
          peer: to,
          outcome: file.matched
              ? ActivityOutcome.alreadyThere
              : ActivityOutcome.delivered,
          savedAs: file.savedAs,
        ),
    ],
  );
}
