import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';

import 'peer_client.dart';

/// Works out the SHA-256 of a file, as `sha256OfFile` does.
typedef SourceHasher = Future<String> Function(
  File file, {
  bool Function()? cancelled,
  void Function(int bytes)? onProgress,
});

/// How the check for duplicates talks to another device, and how it
/// reads this device's own files: handed in, so that nothing here knows
/// about Wi-Fi.
class CheckNet {
  const CheckNet({
    required this.presence,
    required this.same,
    required this.end,
    this.hasher = sha256OfFile,
    this.pollEvery = const Duration(milliseconds: 300),
    this.busyFor = const Duration(seconds: 60),
    this.tries = 3,
  });

  /// `PeerClient.presence`, `PeerClient.same` and `PeerClient.endCheck`.
  final Future<Asked<PresenceReply>> Function(
    Uri base,
    String check,
    List<CheckItem> items,
  )
  presence;
  final Future<Asked<SameReply>> Function(
    Uri base,
    String check,
    List<SameItem> items,
  )
  same;
  final Future<void> Function(Uri base, String check) end;

  final SourceHasher hasher;

  /// The pause before files that are still being read on the other
  /// device are asked about again.
  final Duration pollEvery;

  /// How long a device may answer "busy" before its files count as not
  /// checked.
  final Duration busyFor;

  /// How many times in a row a comparison may get no answer.
  final int tries;
}

/// One file that is about to be sent: its place among the files
/// ([index]), where it is read from, and the name, folder and size it is
/// sent with.
class CheckSource {
  const CheckSource(
    this.index,
    this.file,
    this.name,
    this.bytes, {
    this.folder,
  });

  final int index;
  final File file;
  final String name;
  final int bytes;
  final String? folder;
}

/// What the check found about one file on one device.
enum Finding {
  /// Not asked yet, or the device is not asked at all.
  pending,

  /// Nothing has that name there: it is new, and is sent.
  fresh,

  /// A file with the same path, name, size and SHA-256 is there.
  match,

  /// A file of that name with another size or other contents is there:
  /// this one is sent and saved beside it under a numbered name.
  different,

  /// It could not be told ([FileFinding.why]). Never skipped.
  unverified,
}

/// Why a file could not be checked.
enum CheckFailure {
  /// The other device cannot read the place.
  access,

  /// The name or folder cannot be one there, or a link is in the way.
  path,

  /// A folder stands where the file would be, or a file where a folder.
  conflict,

  /// The file on the other device changed while it was read.
  unstable,

  /// The other device was busy comparing for too long.
  busy,

  /// This device's own file could not be read, or changed meanwhile.
  source,

  /// The other device stopped answering in the middle. In a review
  /// ([DuplicateCheck]) that makes the whole device offline; no file is
  /// shown with it.
  network,

  /// The other device said it cannot tell, and not why.
  other,
}

/// The finding for one file on one device.
class FileFinding {
  const FileFinding(this.finding, {this.why, this.copyName});

  static const pending = FileFinding(Finding.pending);

  final Finding finding;

  /// With [Finding.unverified]: why.
  final CheckFailure? why;

  /// With [Finding.match]: the name a copy would get beside the file
  /// that is there, as the device proposed it or as the next number
  /// (`Coast (2).mov`). An example only: the name is chosen when the
  /// copy is saved.
  final String? copyName;
}

/// The digests of this device's own files, each worked out once for a
/// file as it is (its path, size and time of change) and used for every
/// device it is compared on.
class SourceDigests {
  SourceDigests([this._hasher = sha256OfFile]);

  final SourceHasher _hasher;
  final _known = <String, (int, DateTime, String)>{};
  final _reading = <String, _Reading>{};

  /// How many files were read to their end: for tests.
  int read = 0;

  /// The digest of [file]. [cancelled] stops the reading when everyone
  /// who waits for this file says so; it then throws `HashCancelled`.
  /// Throws as `sha256OfFile` for a file that cannot be read or changes.
  Future<String> of(File file, {required bool Function() cancelled}) async {
    final stat = await file.stat();
    if (stat.type == FileSystemEntityType.notFound) {
      throw FileSystemException('No such file', file.path);
    }
    final known = _known[file.path];
    if (known != null && known.$1 == stat.size && known.$2 == stat.modified) {
      return known.$3;
    }
    final key = '${file.path}\n${stat.size}\n${stat.modified}';
    final reading = _reading[key] ??= _start(key, file, stat);
    reading.waiters.add(cancelled);
    try {
      return await reading.done.future;
    } finally {
      reading.waiters.remove(cancelled);
    }
  }

  _Reading _start(String key, File file, FileStat stat) {
    final reading = _Reading();
    // Its own errors go to those who wait, never to the zone.
    reading.done.future.ignore();
    unawaited(() async {
      try {
        final digest = await _hasher(
          file,
          cancelled: () =>
              reading.waiters.isEmpty || reading.waiters.every((c) => c()),
        );
        read++;
        _known[file.path] = (stat.size, stat.modified, digest);
        reading.done.complete(digest);
      } on Object catch (e) {
        reading.done.completeError(e);
      } finally {
        _reading.remove(key);
      }
    }());
    return reading;
  }

  /// Lets go of the digest of [file]: it is read again when it is
  /// needed again.
  void forget(File file) => _known.remove(file.path);

  /// Whether [file] is no longer the file its digest was worked out
  /// for; `false` for a file that has none.
  bool changed(File file) {
    final known = _known[file.path];
    if (known == null) return false;
    try {
      final stat = file.statSync();
      return stat.type == FileSystemEntityType.notFound ||
          stat.size != known.$1 ||
          stat.modified != known.$2;
    } on FileSystemException {
      return true;
    }
  }
}

class _Reading {
  final done = Completer<String>();
  final waiters = <bool Function()>[];
}

/// What a check of some files against one device came to.
class DeviceFindings {
  const DeviceFindings._(this.reached, this.cannot, this.place, this.findings);

  /// The device did not answer as itself: it is not there now.
  const DeviceFindings.unreachable() : this._(false, false, null, const {});

  /// The device does not know the check: a version from before.
  const DeviceFindings.cannot() : this._(true, true, null, const {});

  const DeviceFindings.done(String place, Map<int, FileFinding> findings)
    : this._(true, false, place, findings);

  final bool reached;
  final bool cannot;

  /// The token of the receiving folder the device looked in.
  final String? place;

  /// By [CheckSource.index]: never [Finding.pending].
  final Map<int, FileFinding> findings;
}

CheckFailure _failure(CheckWhy? why) => switch (why) {
  CheckWhy.access => CheckFailure.access,
  CheckWhy.path => CheckFailure.path,
  CheckWhy.conflict => CheckFailure.conflict,
  CheckWhy.unstable => CheckFailure.unstable,
  CheckWhy.busy => CheckFailure.busy,
  null => CheckFailure.other,
};

/// The next numbered name after [name]: `Coast.mov` → `Coast (2).mov`.
String numberedName(String name) {
  final dot = name.lastIndexOf('.');
  final stem = dot > 0 ? name.substring(0, dot) : name;
  final extension = dot > 0 ? name.substring(dot) : '';
  return '$stem (2)$extension';
}

/// Checks [sources] against the device [deviceId] at [base]: first which
/// of them have a file of their name and size there, then, only for
/// those, whether the contents are the same, by SHA-256. This device's
/// files are read through [digests], at most once each.
///
/// [onProgress] hears how many files are settled, of how many, and the
/// place of the file that is being read or compared now. `null` when
/// [cancelled] said yes on the way: the other device is then told that
/// the check is over, and reads nothing more for it.
Future<DeviceFindings?> checkDevice({
  required CheckNet net,
  required Uri base,
  required String deviceId,
  required List<CheckSource> sources,
  required SourceDigests digests,
  required bool Function() cancelled,
  void Function(int checked, int total, int? current)? onProgress,
  String? check,
}) async {
  final id = check ?? newCheckId();
  final total = sources.length;
  final found = <int, FileFinding>{};
  String? place;
  var asked = false;

  void say([int? current]) => onProgress?.call(found.length, total, current);

  Future<DeviceFindings?> stop() async {
    if (asked) unawaited(net.end(base, id).catchError((Object _) {}));
    return null;
  }

  // Pages of the first step: by number and by length.
  final pages = <List<CheckSource>>[];
  var page = <CheckSource>[];
  var length = 0;
  for (final source in sources) {
    if (source.name.isEmpty ||
        source.name.length > OfferFile.maxName ||
        (source.folder?.length ?? 0) > OfferFile.maxFolder) {
      found[source.index] = const FileFinding(
        Finding.unverified,
        why: CheckFailure.path,
      );
      continue;
    }
    final size =
        utf8.encode(source.name).length * 2 +
        utf8.encode(source.folder ?? '').length * 2 +
        64;
    if (page.isNotEmpty &&
        (page.length >= kMaxCheckItems ||
            length + size > kMaxCheckBytes ~/ 2)) {
      pages.add(page);
      page = [];
      length = 0;
    }
    page.add(source);
    length += size;
  }
  // Also with nothing to ask: the question says whether the device is
  // there and whether it can check.
  if (page.isNotEmpty || pages.isEmpty) pages.add(page);

  final candidates = <CheckSource>[];
  final proposed = <int, String>{};
  for (final (n, items) in pages.indexed) {
    if (cancelled()) return stop();
    final answer = await net.presence(base, id, [
      for (final s in items)
        CheckItem(s.index, s.name, s.bytes, folder: s.folder),
    ]);
    asked = true;
    if (cancelled()) return stop();
    final reply = answer.reply;
    final failed =
        answer.how != AskedHow.answered ||
        reply == null ||
        answer.who?.id != deviceId ||
        (place != null && reply.place != place);
    if (failed) {
      if (n == 0) {
        return answer.how == AskedHow.cannot
            ? const DeviceFindings.cannot()
            : const DeviceFindings.unreachable();
      }
      // It answered before and not now: what is left could not be
      // checked.
      for (final later in pages.skip(n)) {
        for (final source in later) {
          found[source.index] = const FileFinding(
            Finding.unverified,
            why: CheckFailure.network,
          );
        }
      }
      break;
    }
    place = reply.place;
    final answers = {for (final a in reply.items) a.index: a};
    for (final source in items) {
      final a = answers[source.index];
      switch (a?.presence) {
        case Presence.absent:
          found[source.index] = const FileFinding(Finding.fresh);
        case Presence.size:
          found[source.index] = const FileFinding(Finding.different);
        case Presence.same:
          candidates.add(source);
          if (a?.copyName case final name?) proposed[source.index] = name;
        case Presence.unknown || null:
          found[source.index] = FileFinding(
            Finding.unverified,
            why: _failure(a?.why),
          );
      }
    }
    say();
  }
  if (place == null) return const DeviceFindings.unreachable();

  // The second step, for the files that have their name and size there:
  // this device's digest of each, compared on the other device.
  final batch = <SameItem>[];
  var batchBytes = 0;

  /// Compares the batch, asking again for what is still being read.
  /// False when it was stopped.
  Future<bool> flush() async {
    var waiting = [...batch];
    batch.clear();
    batchBytes = 0;
    var silent = 0;
    final busySince = Stopwatch();
    while (waiting.isNotEmpty) {
      if (cancelled()) return false;
      say(waiting.first.index);
      final answer = await net.same(base, id, waiting);
      if (cancelled()) return false;
      final reply = answer.reply;
      if (answer.how != AskedHow.answered ||
          reply == null ||
          answer.who?.id != deviceId ||
          reply.place != place) {
        // Another folder by now, or another device, is no answer at
        // all; no answer may be a moment's.
        final moved = reply != null && answer.who?.id == deviceId;
        if (moved || ++silent >= net.tries) {
          for (final item in waiting) {
            found[item.index] = FileFinding(
              Finding.unverified,
              why: moved ? CheckFailure.unstable : CheckFailure.network,
            );
          }
          return true;
        }
        await Future<void>.delayed(net.pollEvery);
        continue;
      }
      silent = 0;
      final answers = {for (final a in reply.items) a.index: a};
      final still = <SameItem>[];
      var busy = false;
      for (final item in waiting) {
        final a = answers[item.index];
        switch (a?.sameness) {
          case Sameness.match:
            found[item.index] = FileFinding(
              Finding.match,
              copyName:
                  a?.copyName ??
                  proposed[item.index] ??
                  numberedName(item.name),
            );
          case Sameness.differs:
            found[item.index] = const FileFinding(Finding.different);
          case Sameness.absent:
            found[item.index] = const FileFinding(Finding.fresh);
          case Sameness.wait:
            still.add(item);
          case Sameness.unknown when a?.why == CheckWhy.busy:
            busy = true;
            still.add(item);
          case Sameness.unknown || null:
            found[item.index] = FileFinding(
              Finding.unverified,
              why: _failure(a?.why),
            );
        }
      }
      // Busy with nothing being read for this sender is another
      // sender's work: it is waited for, but not for ever.
      if (busy && still.length == waiting.length) {
        if (!busySince.isRunning) busySince.start();
        if (busySince.elapsed >= net.busyFor) {
          for (final item in still) {
            found[item.index] = const FileFinding(
              Finding.unverified,
              why: CheckFailure.busy,
            );
          }
          return true;
        }
      } else {
        busySince
          ..stop()
          ..reset();
      }
      waiting = still;
      say(waiting.firstOrNull?.index);
      if (waiting.isNotEmpty) await Future<void>.delayed(net.pollEvery);
    }
    return true;
  }

  for (final source in candidates) {
    if (cancelled()) return stop();
    say(source.index);
    try {
      final digest = await digests.of(source.file, cancelled: cancelled);
      if (cancelled()) return await stop();
      // The size the other device was asked about must be the size
      // that was read.
      if (source.file.lengthSync() != source.bytes) {
        throw const FileChanged();
      }
      batch.add(
        SameItem(
          source.index,
          source.name,
          source.bytes,
          digest,
          folder: source.folder,
        ),
      );
      batchBytes += source.bytes;
    } on HashCancelled {
      return stop();
    } on Object {
      // Unreadable, gone or changing: never taken for a match.
      found[source.index] = const FileFinding(
        Finding.unverified,
        why: CheckFailure.source,
      );
      say();
      continue;
    }
    if (batch.length >= kMaxSameItems || batchBytes >= _batchBytes) {
      if (!await flush()) return stop();
    }
  }
  if (batch.isNotEmpty && !await flush()) return stop();
  say();
  // Nothing is left for the other device to read for this check.
  unawaited(net.end(base, id).catchError((Object _) {}));
  return DeviceFindings.done(place, found);
}

/// Files are compared in batches of up to this many bytes: the other
/// device reads a batch while it holds the question.
const int _batchBytes = 64 * 1024 * 1024;

/// A device the files are for, as the check needs to know it.
class CheckTarget {
  const CheckTarget({
    required this.id,
    required this.name,
    this.base,
    this.canCheck = false,
  });

  final String id;
  final String name;

  /// Where it answers now; `null` when the last search did not find it.
  final Uri? base;

  /// It said that it answers the check.
  final bool canCheck;
}

/// Where the check stands for one device.
enum DeviceCheckState {
  /// It cannot be asked: a version from before. Everything is sent the
  /// way it always was, and it may save numbered copies.
  cannotCheck,

  /// It is not there now: it was not found, did not answer, or stopped
  /// answering in the middle of its check. Everything can be confirmed
  /// all the same: it is checked by itself when the send to it starts,
  /// and what it has is skipped then.
  offline,

  /// It is being asked.
  checking,

  /// Every file has its finding.
  done,

  /// Asked, and some files could not be told: check again, or take them
  /// out. Nothing can be confirmed meanwhile.
  unverified,
}

/// One device of the review, as the check sees it.
class DeviceCheckView {
  const DeviceCheckView({
    required this.id,
    required this.name,
    required this.state,
    required this.findings,
    required this.sizes,
    required this.names,
    this.checked = 0,
    this.total = 0,
    this.current,
    this.copies = false,
    this.place,
  });

  final String id;
  final String name;
  final DeviceCheckState state;

  /// While [DeviceCheckState.checking]: how many files are settled, of
  /// how many, and the place of the one being read or compared now
  /// ("Checking Coast.mov · 3 of 8").
  final int checked;
  final int total;
  final int? current;

  /// The user's choice for this device: send the files it already has
  /// once more, as numbered copies. Off after every check.
  final bool copies;

  /// The token of the receiving folder that was looked in.
  final String? place;

  /// The finding for each file of the list, by its place.
  final List<FileFinding> findings;

  /// The sizes and names of the files of the list, by their places.
  final List<int> sizes;
  final List<String> names;

  /// Whether the findings mean anything: the device was asked.
  bool get checkedThere =>
      state == DeviceCheckState.done || state == DeviceCheckState.unverified;

  List<int> _where(bool Function(Finding f) test) => [
    for (final (i, f) in findings.indexed)
      if (test(f.finding)) i,
  ];

  int _bytes(List<int> places) => places.fold(0, (all, i) => all + sizes[i]);

  /// The places of the files that are sent because they are not there,
  /// or are there in another version; for a device that is not asked,
  /// all of them.
  List<int> get fresh =>
      _where((f) => f != Finding.match && f != Finding.unverified);

  /// Of those, the ones that have another version there: they are saved
  /// under a numbered name beside it.
  List<int> get different => _where((f) => f == Finding.different);

  /// The places of the files that are there already, verified.
  List<int> get matches => _where((f) => f == Finding.match);

  /// The places of the files that could not be checked.
  List<int> get unverified => _where((f) => f == Finding.unverified);

  int get newCount => fresh.length;
  int get newBytes => _bytes(fresh);
  int get differentCount => different.length;
  int get matchCount => matches.length;
  int get matchBytes => _bytes(matches);

  /// What is sent once more as copies, by the user's choice.
  int get copyCount => copies ? matchCount : 0;
  int get copyBytes => copies ? matchBytes : 0;

  /// What is left out because it is there.
  int get skipCount => copies ? 0 : matchCount;
  int get skipBytes => copies ? 0 : matchBytes;

  /// Everything that travels to this device: the new files and the
  /// copies.
  int get sendCount => newCount + copyCount;
  int get sendBytes => newBytes + copyBytes;

  /// Whether anything is sent to it. A device with nothing to do is not
  /// asked anything, and its result says "nothing to send".
  bool get hasWork => sendCount > 0;

  /// An example of a copy's name: the first matching file and the name
  /// it would get (`Coast.mov` → `Coast (2).mov`). Provisional.
  (String, String)? get copyExample {
    final first = matches.firstOrNull;
    if (first == null) return null;
    return (
      names[first],
      findings[first].copyName ?? numberedName(names[first]),
    );
  }
}

/// The check of one list of files, for all its devices.
class CheckView {
  const CheckView({required this.devices, this.sourcesChanged = false});

  final List<DeviceCheckView> devices;

  /// A file changed on this device between its check and **Send**: it
  /// was checked again, nothing was sent, and the user confirms again.
  final bool sourcesChanged;

  DeviceCheckView? of(String id) =>
      devices.where((device) => device.id == id).firstOrNull;

  /// A device is still being asked.
  bool get checking =>
      devices.any((device) => device.state == DeviceCheckState.checking);

  /// A device has files that could not be checked.
  bool get unresolved =>
      devices.any((device) => device.state == DeviceCheckState.unverified);

  /// Whether the list can be confirmed as it stands.
  bool get canConfirm => devices.isNotEmpty && !checking && !unresolved;

  /// The devices something is sent to, and those with nothing to do.
  List<DeviceCheckView> get working => [
    for (final device in devices)
      if (device.hasWork) device,
  ];
  List<DeviceCheckView> get idle => [
    for (final device in devices)
      if (!device.hasWork) device,
  ];

  /// Everything is on every device already and no copy was asked for:
  /// confirming sends nothing and asks nobody ("Done").
  bool get nothingToDo => canConfirm && working.isEmpty;

  int _sum(int Function(DeviceCheckView device) of) =>
      devices.fold(0, (all, device) => all + of(device));

  /// Over all devices: the bytes of new files, of copies, of both (what
  /// travels over the Wi-Fi), and of what is skipped.
  int get bytesNew => _sum((device) => device.newBytes);
  int get bytesInCopies => _sum((device) => device.copyBytes);
  int get bytesToSend => _sum((device) => device.sendBytes);
  int get bytesToSkip => _sum((device) => device.skipBytes);
}

class _Device {
  _Device(this.target);

  CheckTarget target;
  DeviceCheckState state = DeviceCheckState.offline;
  final findings = <int, FileFinding>{};
  String? place;
  int checked = 0;
  int total = 0;
  int? current;
  bool copies = false;

  /// Counts its checks: an answer of an earlier one is thrown away.
  int run = 0;
}

/// The check of one list of files against the devices it is for, from
/// the review to **Send**. It asks each device that can be asked, keeps
/// what each said, and holds the user's choice for each device (copies
/// or not). Changing the files or the devices means a new check: this
/// one is [cancel]led, and whatever answers still come for it are
/// thrown away.
class DuplicateCheck {
  DuplicateCheck({
    required this.net,
    required this.digests,
    required List<CheckSource> sources,
    required List<CheckTarget> targets,
    required this.onChanged,
    this.onUnreachable,
  }) : sources = List.unmodifiable(sources) {
    for (final target in targets) {
      _devices[target.id] = _Device(target);
    }
  }

  final CheckNet net;
  final SourceDigests digests;
  final List<CheckSource> sources;
  final void Function() onChanged;

  /// Told the id of a device that did not answer the check, or stopped
  /// answering in the middle of it.
  final void Function(String id)? onUnreachable;
  final _devices = <String, _Device>{};
  bool _cancelled = false;

  bool get cancelled => _cancelled;

  /// Asks every device that can be asked now.
  void start() {
    for (final device in _devices.values) {
      _begin(device);
    }
    onChanged();
  }

  void _begin(_Device device, {List<int>? only}) {
    final target = device.target;
    final base = target.base;
    device
      ..copies = false
      ..current = null;
    if (base == null) {
      device.state = DeviceCheckState.offline;
      return;
    }
    if (!target.canCheck) {
      device.state = DeviceCheckState.cannotCheck;
      return;
    }
    final run = ++device.run;
    final asked = only == null
        ? sources
        : [
            for (final source in sources)
              if (only.contains(source.index)) source,
          ];
    if (only == null) device.findings.clear();
    device
      ..state = DeviceCheckState.checking
      ..checked = sources.length - asked.length
      ..total = sources.length;
    final settled = device.checked;
    bool stale() => _cancelled || device.run != run;
    unawaited(() async {
      DeviceFindings? result;
      try {
        result = await checkDevice(
          net: net,
          base: base,
          deviceId: target.id,
          sources: asked,
          digests: digests,
          cancelled: stale,
          onProgress: (checked, total, current) {
            if (stale()) return;
            device
              ..checked = settled + checked
              ..current = current;
            onChanged();
          },
        );
      } on Object {
        result = const DeviceFindings.unreachable();
      }
      if (result == null || stale()) return;
      device.current = null;
      // It did not answer, or stopped answering in the middle: the whole
      // device is not there, which is not the same as a file that
      // cannot be told about. Nothing of it is asked of the user: it is
      // checked when the send to it starts.
      final silent =
          !result.cannot &&
          (!result.reached ||
              result.findings.values.any((f) => f.why == CheckFailure.network));
      if (result.cannot) {
        device
          ..state = DeviceCheckState.cannotCheck
          ..findings.clear();
      } else if (silent) {
        device
          ..state = DeviceCheckState.offline
          ..findings.clear();
        onUnreachable?.call(target.id);
      } else if (only != null && result.place != device.place) {
        // Another receiving folder than the first check looked in:
        // nothing of that check holds.
        _begin(device);
      } else {
        device
          ..place = result.place
          ..findings.addAll(result.findings)
          ..checked = sources.length
          ..state =
              device.findings.values.any((f) => f.finding == Finding.unverified)
              ? DeviceCheckState.unverified
              : DeviceCheckState.done;
      }
      onChanged();
    }());
  }

  /// Asks again about the files that could not be checked, on the
  /// device [id] or on every device that has some; and asks a device
  /// that was not there. Every choice of copies of a device that is
  /// asked again is off afterwards.
  void retry([String? id]) {
    if (_cancelled) return;
    for (final device in _devices.values) {
      if (id != null && device.target.id != id) continue;
      switch (device.state) {
        case DeviceCheckState.unverified:
          _begin(
            device,
            only: [
              for (final MapEntry(:key, :value) in device.findings.entries)
                if (value.finding == Finding.unverified) key,
            ],
          );
        case DeviceCheckState.offline:
          _begin(device);
        default:
          break;
      }
    }
    onChanged();
  }

  /// What is known of the devices now ([targets], by their ids): one
  /// that was not there and is, or that now says it can check, is
  /// asked. A device that is being asked, or was, is left as it is.
  void retarget(List<CheckTarget> targets) {
    if (_cancelled) return;
    var began = false;
    for (final target in targets) {
      final device = _devices[target.id];
      if (device == null) continue;
      final waits =
          device.state == DeviceCheckState.offline ||
          device.state == DeviceCheckState.cannotCheck;
      if (!waits || target.base == null || !target.canCheck) continue;
      device.target = target;
      _begin(device);
      began = true;
    }
    if (began) onChanged();
  }

  /// The user's choice for the device [id]: send what it already has
  /// once more, as copies ([on]), or skip it. Only once the device was
  /// asked and has matches.
  void setCopies(String id, bool on) {
    final device = _devices[id];
    if (_cancelled || device == null || device.copies == on) return;
    if (device.state != DeviceCheckState.done) return;
    device.copies = on;
    onChanged();
  }

  /// Ends the check: nothing more is asked, what is being read stops,
  /// and answers that still come are thrown away.
  void cancel() {
    _cancelled = true;
  }

  /// Whether a file of the list is no longer the file that was read for
  /// its digest, or has another size than the list says.
  bool get sourcesChanged => sources.any((source) {
    if (digests.changed(source.file)) return true;
    try {
      return source.file.lengthSync() != source.bytes;
    } on FileSystemException {
      return true;
    }
  });

  CheckView view({bool sourcesChanged = false}) => CheckView(
    sourcesChanged: sourcesChanged,
    devices: [
      for (final device in _devices.values)
        DeviceCheckView(
          id: device.target.id,
          name: device.target.name,
          state: device.state,
          checked: device.checked,
          total: device.total,
          current: device.current,
          copies: device.copies,
          place: device.place,
          sizes: [for (final source in sources) source.bytes],
          names: [for (final source in sources) source.name],
          findings: [
            for (final source in sources)
              device.state == DeviceCheckState.cannotCheck ||
                      device.state == DeviceCheckState.offline
                  ? FileFinding.pending
                  : device.findings[source.index] ?? FileFinding.pending,
          ],
        ),
    ],
  );
}
