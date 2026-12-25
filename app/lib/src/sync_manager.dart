/// The sending side of auto-sync folders: the rules of this device, the
/// looking into their folders, asking each receiving device, and the
/// batches that carry the files. Apart from what is sent by hand.
///
/// Everything a rule needs to go on after a restart is in the database
/// (`sync_store.dart`) before it is acted on; what is kept in memory
/// here can be lost at any moment.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:screensync_protocol/protocol.dart';

import 'activity.dart';
import 'activity_recording.dart';
import 'peer_client.dart';
import 'send_runner.dart';
import 'settings.dart' show SavedDevice;
import 'sync_scan.dart';
import 'sync_store.dart';
import 'transfer.dart' show FileStage;

export 'sync_store.dart' show SourceProblem;

/// Starts something later: `Timer.new`, or a test's own.
typedef SyncTimer = Timer Function(Duration after, void Function() then);

/// A device a rule is to copy to: its id and the name it has now.
class SyncTarget {
  const SyncTarget(this.id, this.name);

  final String id;
  final String name;
}

/// How much is in a folder, for the editor: [count] files of [bytes] in
/// all. Without [readable] nothing is known (never "empty"); without
/// [complete] there may be more than was counted.
class SyncCount {
  const SyncCount(
    this.count,
    this.bytes, {
    this.readable = true,
    this.complete = true,
  });

  final int count;
  final int bytes;
  final bool readable;
  final bool complete;
}

/// Why a folder cannot be the source of a (new) rule.
enum SyncFolderIssue {
  /// This device cannot copy from a folder by itself (iPhone, iPad).
  notHere,

  /// There is no database, or the device has no key yet.
  unavailable,

  /// The folder is not there, cannot be read, or has no usable name.
  unreadable,

  /// It is, holds or lies in the folder this device receives into.
  overlapsReceiving,

  /// It is, holds or lies in a folder that an incoming rule saves into.
  overlapsIncoming,

  /// It holds or lies in the folder of another rule.
  overlapsRule,

  /// There is a rule for this folder: open that one
  /// ([SyncManager.ruleFor]).
  alreadySetUp,

  /// **Choose folder again** was answered with another folder than the
  /// rule's: another folder is another rule.
  anotherFolder,
}

/// What [SyncManager.createRule] came to: the new rule's id, or why not.
class SyncCreated {
  const SyncCreated.rule(String this.rule) : issue = null;
  const SyncCreated.refused(SyncFolderIssue this.issue) : rule = null;

  final String? rule;
  final SyncFolderIssue? issue;
}

/// How a rule stands as a whole.
enum SyncRuleState {
  /// It looks into its folder and copies what is new.
  watching,

  /// The user paused it.
  paused,

  /// Its folder is not there: **Choose folder again**.
  sourceGone,

  /// Its folder cannot be read: **Choose folder again**.
  sourceNoAccess,

  /// Its folder had files and lists none now, on a system that can say
  /// so of a folder it only fails to read: **Check now**, or **The folder
  /// is empty**.
  sourceEmpty,
}

/// How one device of a rule stands: the rows of the guide's table "What
/// the sender shows".
enum SyncDestState {
  /// The device does not know auto-sync: **Update File Syncer on …**.
  /// Nothing of the rule is ever sent to it.
  needsUpdate,

  /// It is there and its user has not answered yet: **Waiting for
  /// approval**.
  waitingForApproval,

  /// It is not there: **Offline**, with the pending count and
  /// [SyncDestinationView.needsApproval].
  offline,

  /// A batch is moving: **Copying**, with
  /// [SyncDestinationView.progress].
  copying,

  /// Allowed and there, with files that wait for their turn (the device
  /// is busy, a send by hand goes first, or a try comes later).
  waiting,

  /// Allowed and there, and the folder has not been looked into whole
  /// yet in this run (or the last look was incomplete).
  checking,

  /// Looked into, allowed, there and caught up: **Up to date**.
  upToDate,

  /// The rule is paused: **Resume**.
  paused,

  /// Its user said no: the reason, **Ask again**.
  declined,

  /// Its user stopped receiving: the reason, **Ask again**.
  stopped,

  /// The rule's folder is lost: **Choose folder again**.
  sourceLost,

  /// It said that it cannot save there: **Free up space on …**.
  receiverFull,
}

/// How far a batch is: [done] of [count] files, [sent] of [bytes].
class SyncProgressView {
  const SyncProgressView({
    required this.done,
    required this.count,
    required this.sent,
    required this.bytes,
  });

  final int done;
  final int count;
  final int sent;
  final int bytes;
}

/// One device of a rule, as a page shows it.
class SyncDestinationView {
  const SyncDestinationView({
    required this.device,
    required this.name,
    required this.state,
    required this.reachable,
    required this.needsApproval,
    required this.pending,
    required this.pendingBytes,
    required this.earlierWaiting,
    required this.saved,
    required this.matched,
    required this.unreadable,
    required this.earlierAsked,
    required this.earlierDeclined,
    this.scopeAllowed,
    this.lastConfirmed,
    this.progress,
  });

  final String device;
  final String name;
  final SyncDestState state;
  final bool reachable;

  /// Its user has not allowed the rule (yet).
  final bool needsApproval;

  /// How many files wait for it, and their size. Earlier files that it
  /// has not allowed are apart ([earlierWaiting]).
  final int pending;
  final int pendingBytes;

  /// Earlier files that wait for its user to allow them.
  final int earlierWaiting;

  /// What it confirmed as saved, and what it had already (verified
  /// matches): kept apart.
  final int saved;
  final int matched;

  /// Files that wait and could not be read or were refused there.
  final int unreadable;

  /// Its user is being asked about the earlier files; new files go on.
  final bool earlierAsked;

  /// Its user said no to the earlier files; new files go on. **Ask
  /// again** asks for them once more.
  final bool earlierDeclined;
  final SyncScope? scopeAllowed;

  /// When it last confirmed a save or a match: not the same as the
  /// rule's last local check.
  final DateTime? lastConfirmed;

  /// The batch that is moving, with [SyncDestState.copying].
  final SyncProgressView? progress;
}

/// One rule, as a page shows it.
class SyncRuleView {
  const SyncRuleView({
    required this.id,
    required this.name,
    required this.parent,
    required this.path,
    required this.scope,
    required this.paused,
    required this.state,
    required this.scanIncomplete,
    required this.destinations,
    this.lastCheck,
  });

  final String id;

  /// The folder's own name, the folder it lies in, and its whole path.
  final String name;
  final String parent;
  final String path;
  final SyncScope scope;
  final bool paused;
  final SyncRuleState state;

  /// The last look could not see all of the folder: say so.
  final bool scanIncomplete;

  /// When the folder was last looked into with success (the local
  /// check).
  final DateTime? lastCheck;

  /// Whether nothing is known of its folder now.
  bool get folderLost =>
      state == SyncRuleState.sourceGone ||
      state == SyncRuleState.sourceNoAccess ||
      state == SyncRuleState.sourceEmpty;
  final List<SyncDestinationView> destinations;
}

/// A batch that is moving, for the transfer indicator on home.
class SyncTransferView {
  const SyncTransferView({
    required this.rule,
    required this.folder,
    required this.device,
    required this.deviceName,
    required this.progress,
  });

  final String rule;
  final String folder;
  final String device;
  final String deviceName;
  final SyncProgressView progress;
}

typedef _Key = (String rule, String device);

/// How a batch ended, for the loop that sends them.
enum _BatchEnd { progress, nothing, later, stop }

/// The rules of auto-sync of this device, at work.
///
/// It tells its listeners when anything a page shows changes.
class SyncManager extends ChangeNotifier {
  SyncManager({
    required this._store,
    required this._circle,
    required this._me,
    required this._client,
    required this._find,
    required this._receivingFolder,
    this._lookFor,
    this.incomingFolders,
    this.manualBusy,
    this.canSend = true,
    this.databaseLost = false,
    this.batchFiles = 50,
    this.batchBytes = 200 * 1024 * 1024,
    this.aloneOver = SendRunner.kAloneOver,
    this.maxTries = 3,
    this.scanEvery = const Duration(seconds: 30),
    this.settle = const Duration(seconds: 2),
    this._now = DateTime.now,
    this._timer = Timer.new,
    this._watch,
    Future<ScanResult> Function(String path, {Set<String> skip})? scan,
    File Function(String path)? fileAt,
    this.doubtsEmpty = false,
    this._log,
  }) : _scan = scan ?? _scanHere,
       _fileAt = fileAt ?? File.new;

  final SyncStore? _store;
  final String? Function() _circle;
  final Peer Function() _me;
  final PeerClient _client;
  final Uri? Function(String id) _find;
  final String Function() _receivingFolder;

  /// Looks for a device that the list does not show right now (a short
  /// search of its own); `null` when it is not found. Used only for a
  /// device there is work for, and less and less often while it stays
  /// away.
  final Future<Uri?> Function(String id)? _lookFor;
  final DateTime Function() _now;
  final SyncTimer _timer;
  final Stream<void> Function(String path)? _watch;
  final void Function(String line)? _log;

  /// Looks into a source folder: by itself ([scanSyncFolder]) where the
  /// app can read any folder it knows the path of. An Android phone has
  /// no access to all files: there the phone's own part lists the folder,
  /// with the leave the user gave by choosing it.
  final Future<ScanResult> Function(String path, {Set<String> skip}) _scan;

  /// Whether an empty answer about a folder that had files is doubted.
  /// Android's own part for folders did once list every folder of a phone
  /// as empty, without an error, until the phone was restarted
  /// (2026-12-24). A computer says so when it cannot read a folder.
  final bool doubtsEmpty;

  /// The file at a path inside a source folder, to be read: a plain file
  /// where the app can read it by itself; on an Android phone one the
  /// phone's own part reads.
  final File Function(String path) _fileAt;

  static Future<ScanResult> _scanHere(
    String path, {
    Set<String> skip = const {},
  }) => scanSyncFolder(Directory(path), skip: skip);

  /// The folders that incoming rules save into: no source may overlap
  /// one.
  List<String> Function()? incomingFolders;

  /// Whether a send by hand to this device is under way: no batch is
  /// started to it meanwhile. The app wires it to its send queue.
  bool Function(String device)? manualBusy;

  /// Whether this device can be a source at all (not an iPhone or iPad,
  /// which cannot come back to a folder).
  final bool canSend;

  /// The database of the run before could not be used and a new one was
  /// started: the rules it held are gone. Nothing is copied by itself
  /// until the user sets a folder up again; a page says so once
  /// ([lostRules], [acknowledgeLoss]).
  final bool databaseLost;

  /// The most files, and the most bytes, of one batch: so that a send
  /// by hand gets in between two batches.
  final int batchFiles;
  final int batchBytes;

  /// A file bigger than this is a batch by itself.
  final int aloneOver;

  /// How many times a file that did not go through is tried by itself;
  /// **Check now** lets it be tried anew.
  final int maxTries;

  /// How often the folders are looked into while the app runs.
  final Duration scanEvery;

  /// How long changes are gathered before a look, and how long after a
  /// look a file must stay the same to count as written.
  final Duration settle;

  bool _started = false;
  bool _closed = false;
  bool _lossSeen = false;
  bool _failed = false;
  bool _watching = false;

  /// Whether rules can be kept at all: there is a database and it works.
  bool get available => _store != null && !_failed;

  /// The database failed in this run: nothing is copied by itself until
  /// [recover] finds it working again.
  bool get suspended => _failed;

  /// See [databaseLost]; `false` once [acknowledgeLoss] was called.
  bool get lostRules => databaseLost && !_lossSeen;

  void acknowledgeLoss() {
    _lossSeen = true;
    _changed();
  }

  /// A page that shows the rules is open: devices that are still asked
  /// are asked again more often.
  set watching(bool on) => _watching = on;

  // What is known only in this run.
  final _seen = <String, Map<String, SyncFile>>{};
  final _lastScan = <String, ScanResult>{};
  final _cannot = <String>{};
  final _progress = <_Key, SyncProgressView>{};
  final _cancels = <_Key, CancelSignal>{};
  final _retries = <_Key, (int, Timer)>{};
  final _serving = <String, Future<void>>{};
  final _wanted = <String>{};

  /// Where a device answered when it was last looked for by itself, and
  /// the wait before one that was not found is looked for again.
  final _at = <String, Uri>{};
  final _sought = <String, (int, Timer)>{};
  final _looking = <String, Future<void>>{};
  final _watchers = <String, StreamSubscription<void>>{};
  final _debounce = <String, Timer>{};
  final _again = <String, Timer>{};
  Timer? _tick;
  final _work = <Future<void>>{};

  /// Keeps [work] among what is under way, for [settled].
  Future<void> _track(Future<void> work) {
    late final Future<void> tracked;
    tracked = work.whenComplete(() => _work.remove(tracked));
    _work.add(tracked);
    return tracked;
  }

  /// Completes when nothing is under way any more: no look, no turn of
  /// a device. For tests, which drive the timers themselves.
  @visibleForTesting
  Future<void> settled() async {
    while (_work.isNotEmpty || _serving.isNotEmpty || _looking.isNotEmpty) {
      await Future.wait([..._work, ..._serving.values, ..._looking.values]);
    }
  }

  void _changed() {
    if (!_closed) notifyListeners();
  }

  /// Does [work] with the database; one that fails suspends auto-sync.
  T? _db<T>(T Function(SyncStore store, String circle) work) {
    final store = _store;
    final circle = _circle();
    if (store == null || circle == null || _failed || _closed) return null;
    try {
      return work(store, circle);
    } on Object catch (e) {
      _fail(e);
      return null;
    }
  }

  void _fail(Object e) {
    if (_failed) return;
    _failed = true;
    _log?.call('auto-sync: the database failed (${e.runtimeType}); stopped');
    for (final cancel in _cancels.values) {
      cancel.cancel();
    }
    _changed();
  }

  /// Tries the database again after it failed; whether it works.
  bool recover() {
    final store = _store;
    final circle = _circle();
    if (store == null) return false;
    try {
      if (circle != null) store.rules(circle);
      _failed = false;
    } on Object {
      return false;
    }
    _changed();
    unawaited(reconcile());
    return true;
  }

  // --- Life ------------------------------------------------------------

  /// Starts looking into the folders of the rules, and catches up.
  Future<void> start() async {
    if (_started || _closed) return;
    _started = true;
    _arm();
    await reconcile();
  }

  void _arm() {
    _tick?.cancel();
    if (_closed || !canSend) return;
    _tick = _timer(scanEvery, () {
      _arm();
      unawaited(_round(force: false));
    });
  }

  /// Looks into every folder and gives every device its turn at once:
  /// on start, when the app is back on the screen, after the computer
  /// woke, when the network changed.
  Future<void> reconcile() => _round(force: true);

  /// **Check now**: one look into the folder(s) and one turn for every
  /// device. It bypasses neither a pause, nor a permission, nor a device
  /// that is not there; files that did not go through are tried anew.
  Future<void> checkNow([String? rule]) async {
    _db((store, circle) {
      for (final row in store.rules(circle)) {
        if (rule == null || row.id == rule) store.resetTries(circle, row.id);
      }
    });
    await _round(force: true, only: rule);
  }

  Future<void> _round({required bool force, String? only}) =>
      _track(_roundNow(force: force, only: only));

  Future<void> _roundNow({required bool force, String? only}) async {
    if (_closed || !_started) return;
    final rules = _db((store, circle) => store.rules(circle)) ?? const [];
    _syncWatchers(rules);
    await Future.wait([
      for (final rule in rules)
        if (only == null || rule.id == only) _look(rule.id),
    ]);
    await _serveAll(force: force);
  }

  /// A device of the circle was just found or heard from: it gets its
  /// turn at once, whatever wait was running for it.
  Future<void> deviceSeen(String id) async {
    if (_closed || !_started) return;
    await _track(_serveDevice(id, force: true));
  }

  /// The circle's key changed: what was under way for the circle before
  /// is stopped. Its rows are dropped by the store's own cleanup.
  void keyChanged() {
    for (final cancel in _cancels.values) {
      cancel.cancel();
    }
    for (final (_, timer) in _retries.values) {
      timer.cancel();
    }
    _retries.clear();
    _at.clear();
    _seen.clear();
    _lastScan.clear();
    _cannot.clear();
    _changed();
  }

  /// Stops everything. What waits stays in the database.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _tick?.cancel();
    for (final cancel in _cancels.values) {
      cancel.cancel();
    }
    for (final (_, timer) in [..._retries.values, ..._sought.values]) {
      timer.cancel();
    }
    for (final timer in [..._debounce.values, ..._again.values]) {
      timer.cancel();
    }
    for (final watcher in _watchers.values) {
      unawaited(watcher.cancel());
    }
    await settled();
  }

  @override
  void dispose() {
    unawaited(close());
    super.dispose();
  }

  // --- Watching --------------------------------------------------------

  void _syncWatchers(List<SyncRuleRow> rules) {
    if (!canSend) return;
    final wanted = {for (final rule in rules) rule.id: rule.path};
    for (final id in [..._watchers.keys]) {
      if (!wanted.containsKey(id)) {
        unawaited(_watchers.remove(id)?.cancel());
        _debounce.remove(id)?.cancel();
      }
    }
    for (final MapEntry(key: id, value: path) in wanted.entries) {
      if (_watchers.containsKey(id)) continue;
      final Stream<void> changes;
      try {
        final watch = _watch;
        if (watch != null) {
          changes = watch(path);
        } else if (FileSystemEntity.isWatchSupported) {
          changes = Directory(path)
              .watch(recursive: Platform.isMacOS || Platform.isWindows);
        } else {
          continue;
        }
      } on Object {
        continue;
      }
      _watchers[id] = changes.listen(
        (_) => _noticed(id),
        // Without events the regular look finds what is new.
        onError: (Object _) {},
        cancelOnError: false,
      );
    }
  }

  /// Something changed in the folder of [rule]: changes are gathered
  /// for a moment, then it is looked into once.
  void _noticed(String rule) {
    if (_closed || (_debounce[rule]?.isActive ?? false)) return;
    _debounce[rule] = _timer(settle, () {
      unawaited(_lookAndServe(rule));
    });
  }

  Future<void> _lookAndServe(String rule) => _track(() async {
    await _look(rule);
    await _serveAll(force: false);
  }());

  // --- Folders ---------------------------------------------------------

  /// How much is in the folder at [path], for the editor.
  Future<SyncCount> measure(String path) async {
    final scan = await _scan(path);
    return SyncCount(
      scan.count,
      scan.bytes,
      readable: scan.problem == null,
      complete: scan.complete,
    );
  }

  /// The folders of the rules of this device.
  List<String> get sources => sourcesIfKnown ?? const [];

  /// The folders of the rules of this device; `null` while they cannot
  /// be known: there is no key yet, or the database cannot be asked.
  /// Not the same as none.
  List<String>? get sourcesIfKnown => _db(
    (store, circle) => [for (final rule in store.rules(circle)) rule.path],
  );

  /// The id of the rule whose folder is [path]; `null` when there is
  /// none.
  String? ruleFor(String path) {
    final key = syncPathKey(path);
    for (final rule
        in _db((store, circle) => store.rules(circle)) ??
            const <SyncRuleRow>[]) {
      if (syncPathKey(rule.path) == key) return rule.id;
    }
    return null;
  }

  /// Why the folder at [path] cannot be the source of a new rule;
  /// `null` when it can.
  SyncFolderIssue? canUse(String path) {
    if (!canSend) return SyncFolderIssue.notHere;
    if (!available || _circle() == null) return SyncFolderIssue.unavailable;
    if (!isSyncFolderName(syncFolderName(path))) {
      return SyncFolderIssue.unreadable;
    }
    if (ruleFor(path) != null) return SyncFolderIssue.alreadySetUp;
    if (sources.any((source) => syncFoldersOverlap(source, path))) {
      return SyncFolderIssue.overlapsRule;
    }
    if (syncFoldersOverlap(_receivingFolder(), path)) {
      return SyncFolderIssue.overlapsReceiving;
    }
    final incoming = incomingFolders?.call() ?? const <String>[];
    if (incoming.any((folder) => syncFoldersOverlap(folder, path))) {
      return SyncFolderIssue.overlapsIncoming;
    }
    return null;
  }

  /// **Start auto-sync**: a rule for the folder at [path], to
  /// [destinations]. What is in the folder now is written down for each
  /// device; the devices that are there are asked now, the others when
  /// they come back. Nothing is sent before a device allowed it.
  Future<SyncCreated> createRule({
    required String path,
    required SyncScope scope,
    required List<SyncTarget> destinations,
  }) async {
    final issue = canUse(path);
    if (issue != null) return SyncCreated.refused(issue);
    final inventory = await _inventory(path);
    if (inventory == null) {
      return const SyncCreated.refused(SyncFolderIssue.unreadable);
    }
    final id = newRuleId();
    final at = _now();
    final made = _db((store, circle) {
      store.transaction(() {
        store.putRule(
          circle,
          SyncRuleRow(
            id: id,
            path: path,
            name: syncFolderName(path),
            scope: scope,
            createdAt: at,
            lastScanAt: at,
            lastScanOk: inventory.complete,
          ),
        );
        for (final target in destinations) {
          _addDestination(store, circle, id, target, inventory.files, at);
        }
      });
      return true;
    });
    if (made != true) {
      return const SyncCreated.refused(SyncFolderIssue.unavailable);
    }
    _log?.call('auto-sync: a rule for ${destinations.length} devices');
    _changed();
    if (_started) {
      _syncWatchers(_db((store, circle) => store.rules(circle)) ?? const []);
      unawaited(_track(_serveAll(force: true)));
    }
    return SyncCreated.rule(id);
  }

  void _addDestination(
    SyncStore store,
    String circle,
    String rule,
    SyncTarget target,
    Iterable<SyncFile> baseline,
    DateTime at,
  ) {
    store.putDestination(
      circle,
      SyncDestRow(
        rule: rule,
        device: target.id,
        name: target.name,
        state: DestState.asking,
        baselineAt: at,
      ),
    );
    store.setBaseline(circle, rule, target.id, baseline);
  }

  /// What is in the folder at this moment, to be a device's baseline;
  /// `null` when the folder cannot be read. A file that is being
  /// written right now (its time of change is this very moment) is not
  /// part of it: it counts as new.
  Future<({List<SyncFile> files, bool complete})?> _inventory(
    String path, {
    Map<String, SyncFile>? seen,
  }) async {
    final began = DateTime.now().millisecondsSinceEpoch - 2000;
    final skip = _db((store, circle) => store.arrived(circle)) ?? const {};
    final scan = await _scan(path, skip: skip);
    if (scan.problem != null) return null;
    return (
      files: [
        for (final file in scan.files.values)
          if (file.modified < began ||
              (seen?[file.relPath]?.sameAs(file) ?? false))
            file,
      ],
      complete: scan.complete,
    );
  }

  /// Adds a device to a rule: a baseline of this moment and a question
  /// of its own. It inherits nothing of another device's permission.
  Future<bool> addDestination(String rule, SyncTarget target) async {
    final row = _db((store, circle) => store.rule(circle, rule));
    if (row == null || row.ended) return false;
    final inventory = await _inventory(row.path, seen: _seen[rule]);
    if (inventory == null) return false;
    final added = _db((store, circle) {
      final before = store.destination(circle, rule, target.id);
      if (before != null && !before.endDue) return false;
      store.transaction(() {
        store.deleteDestination(circle, rule, target.id);
        // What it has from before stays known to be there.
        _addDestination(store, circle, rule, target, inventory.files, _now());
      });
      return true;
    });
    if (added != true) return false;
    _changed();
    unawaited(_track(_serveDevice(target.id, force: true)));
    return true;
  }

  /// Takes one device out of a rule: what waited for it is dropped, a
  /// copy that is under way is stopped, and the device is told when it
  /// can be. The other devices go on.
  Future<void> removeDestination(String rule, String device) async {
    _cancels[(rule, device)]?.cancel();
    _db((store, circle) => _endFor(store, circle, rule, device));
    _changed();
    await _serveDevice(device, force: true);
  }

  void _endFor(SyncStore store, String circle, String rule, String device) {
    final dest = store.destination(circle, rule, device);
    if (dest == null) return;
    if (dest.askedAt == null) {
      // It never heard of the rule: there is nothing to tell it.
      store.deleteDestination(circle, rule, device);
      return;
    }
    store.transaction(() {
      store.clearPending(circle, rule, device);
      store.putDestination(circle, dest.copyWith(endDue: true));
    });
  }

  /// **Stop sync**: the folder is no longer looked into, what waited is
  /// dropped, copies that are under way are stopped, and each device is
  /// told when it can be. Files that were copied stay everywhere.
  Future<void> stopRule(String rule) async {
    for (final MapEntry(:key, :value) in _cancels.entries) {
      if (key.$1 == rule) value.cancel();
    }
    _db((store, circle) {
      store.setEnded(circle, rule);
      for (final dest in store.destinations(circle, rule)) {
        _endFor(store, circle, rule, dest.device);
      }
      _dropIfDone(store, circle, rule);
    });
    unawaited(_watchers.remove(rule)?.cancel());
    _seen.remove(rule);
    _lastScan.remove(rule);
    _changed();
    await _serveAll(force: true);
  }

  /// A rule the user stopped goes when every device was told.
  void _dropIfDone(SyncStore store, String circle, String rule) {
    final row = store.rule(circle, rule);
    if (row != null && row.ended && store.destinations(circle, rule).isEmpty) {
      store.deleteRule(circle, rule);
    }
  }

  /// **Pause**: nothing is asked and nothing is sent for the rule, also
  /// when a device comes back. The folder is still looked into.
  void pause(String rule) {
    _db((store, circle) => store.setPaused(circle, rule, true));
    for (final MapEntry(:key, :value) in _cancels.entries) {
      if (key.$1 == rule) value.cancel();
    }
    _changed();
  }

  /// **Resume**: what appeared during the pause and is still there goes.
  Future<void> resume(String rule) async {
    _db((store, circle) => store.setPaused(circle, rule, false));
    _changed();
    await _round(force: true, only: rule);
  }

  /// The earlier files that **Include existing files** would add, for
  /// each device that has not allowed them: those that are still in the
  /// folder and that the device was never given.
  Future<Map<String, SyncCount>> existingFor(String rule) async {
    await _look(rule);
    final scan = _lastScan[rule];
    return _db((store, circle) {
          final counts = <String, SyncCount>{};
          for (final dest in store.destinations(circle, rule)) {
            if (dest.endDue) continue;
            final files = _earlier(store, circle, rule, dest.device, scan);
            if (files.isEmpty) continue;
            counts[dest.device] = SyncCount(
              files.length,
              files.fold<int>(0, (all, file) => all + file.bytes),
              complete: scan?.ok ?? false,
            );
          }
          return counts;
        }) ??
        const {};
  }

  /// The earlier files of a device that still wait to be included.
  List<SyncFile> _earlier(
    SyncStore store,
    String circle,
    String rule,
    String device,
    ScanResult? scan,
  ) {
    final delivered = store.delivered(circle, rule, device);
    return [
      for (final file in store.baseline(circle, rule, device).values)
        if (!delivered.containsKey(file.relPath) &&
            (scan == null ||
                scan.problem != null ||
                scan.files.containsKey(file.relPath)))
          scan?.files[file.relPath] ?? file,
    ];
  }

  /// **Include N files**: the rule covers the earlier files from now
  /// on. Each device is asked for the wider scope; one that says no
  /// keeps getting the new files.
  Future<void> includeExisting(String rule) async {
    _db((store, circle) {
      store.setScope(circle, rule, SyncScope.all);
      for (final dest in store.destinations(circle, rule)) {
        // An earlier "no" is asked about again: the user asked for it.
        if (dest.wider == SyncWider.declined) {
          store.putDestination(circle, dest.copyWith(again: true));
        }
      }
    });
    _changed();
    await _serveAll(force: true);
  }

  /// **Ask again**: the user's explicit wish to ask a device once more
  /// after it said no or stopped receiving (the whole rule, from a
  /// baseline of now), or after it said no to the earlier files.
  Future<void> askAgain(String rule, String device) async {
    final row = _db((store, circle) => store.rule(circle, rule));
    final dest = _db(
      (store, circle) => store.destination(circle, rule, device),
    );
    if (row == null || dest == null || dest.endDue) return;
    if (dest.state == DestState.declined || dest.state == DestState.stopped) {
      final inventory = await _inventory(row.path, seen: _seen[rule]);
      if (inventory == null) return;
      _db((store, circle) {
        final delivered = store.delivered(circle, rule, device);
        store.transaction(() {
          store.clearPending(circle, rule, device);
          store.setBaseline(circle, rule, device, [
            for (final file in inventory.files)
              if (!delivered.containsKey(file.relPath)) file,
          ]);
          store.putDestination(
            circle,
            dest.copyWith(
              state: DestState.asking,
              scopeAllowed: () => null,
              wider: () => null,
              again: true,
              baselineAt: _now(),
            ),
          );
        });
      });
    } else if (dest.wider == SyncWider.declined) {
      _db(
        (store, circle) =>
            store.putDestination(circle, dest.copyWith(again: true)),
      );
    } else {
      return;
    }
    _changed();
    await _serveDevice(device, force: true);
  }

  /// **Choose folder again**: the user picked the rule's folder once
  /// more (which gives access to it anew where the system asks). Only
  /// the same folder: another one is another rule.
  Future<SyncFolderIssue?> folderChosenAgain(String rule, String path) async {
    final row = _db((store, circle) => store.rule(circle, rule));
    if (row == null) return SyncFolderIssue.unavailable;
    if (syncPathKey(row.path) != syncPathKey(path)) {
      return SyncFolderIssue.anotherFolder;
    }
    await _round(force: true, only: rule);
    final now = _db((store, circle) => store.rule(circle, rule));
    return now?.problem == null ? null : SyncFolderIssue.unreadable;
  }

  // --- Looking ---------------------------------------------------------

  Future<void> _look(String rule) {
    final going = _looking[rule];
    if (going != null) return going;
    late final Future<void> look;
    look = _lookNow(rule).whenComplete(() {
      if (identical(_looking[rule], look)) _looking.remove(rule);
    });
    return _looking[rule] = look;
  }

  Future<void> _lookNow(String id) async {
    if (!canSend) return;
    final rule = _db((store, circle) => store.rule(circle, id));
    final circleThen = _circle();
    if (rule == null || rule.ended) return;
    final skip = _db((store, circle) => store.arrived(circle)) ?? const {};
    final scan = await _scan(rule.path, skip: skip);
    if (_closed || _circle() != circleThen) return;
    if (scan.problem != null) {
      // Nothing is known: nothing is new, and nothing is gone.
      _db(
        (store, circle) =>
            store.setScan(circle, id, ok: false, problem: scan.problem),
      );
      _changed();
      return;
    }
    if (doubtsEmpty && scan.ok && scan.files.isEmpty && _hadFiles(id)) {
      // Not known either, until the user says that it is so.
      _db(
        (store, circle) =>
            store.setScan(circle, id, ok: false, problem: SourceProblem.empty),
      );
      _changed();
      return;
    }
    final before = _seen[id];
    _seen[id] = scan.files;
    _lastScan[id] = scan;
    var unsettled = false;
    final dests =
        _db((store, circle) => store.destinations(circle, id)) ?? const [];
    for (final dest in dests) {
      if (dest.endDue ||
          dest.state == DestState.declined ||
          dest.state == DestState.stopped) {
        continue;
      }
      if (await _lineUp(rule, dest.device, scan, before)) unsettled = true;
    }
    _db(
      (store, circle) =>
          store.setScan(circle, id, at: _now(), ok: scan.complete),
    );
    _changed();
    // What was seen for the first time, or changed, is looked at once
    // more before it counts as written.
    if (unsettled && !(_again[id]?.isActive ?? false) && !_closed) {
      _again[id] = _timer(settle, () => unawaited(_lookAndServe(id)));
    }
  }

  /// Whether files were known to be in the folder of [rule] the last time
  /// it was looked into, in this run or in one before.
  bool _hadFiles(String rule) =>
      (_seen[rule]?.isNotEmpty ?? false) ||
      (_db(
            (store, circle) => store
                .destinations(circle, rule)
                .any(
                  (dest) =>
                      store.baseline(circle, rule, dest.device).isNotEmpty ||
                      store.pending(circle, rule, dest.device).isNotEmpty ||
                      store
                          .delivered(circle, rule, dest.device)
                          .values
                          .any((row) => !row.gone),
                ),
          ) ??
          false);

  /// **The folder is empty**: the user says that nothing is in the folder
  /// of [rule]. If it lists nothing still, what was known of its files is
  /// let go, and it is watched as before.
  Future<void> folderIsEmpty(String rule) async {
    final row = _db((store, circle) => store.rule(circle, rule));
    if (row == null) return;
    final skip = _db((store, circle) => store.arrived(circle)) ?? const {};
    final scan = await _scan(row.path, skip: skip);
    if (_closed) return;
    if (scan.ok && scan.files.isEmpty) {
      _seen.remove(rule);
      _db((store, circle) {
        store.transaction(() {
          for (final dest in store.destinations(circle, rule)) {
            final device = dest.device;
            store.dropBaseline(circle, rule, device, [
              ...store.baseline(circle, rule, device).keys,
            ]);
            for (final wait in store.pending(circle, rule, device)) {
              store.deletePending(circle, rule, device, wait.relPath);
            }
            for (final sent in store.delivered(circle, rule, device).values) {
              store.setGone(circle, rule, device, sent.relPath, true);
            }
          }
        });
      });
    }
    await _round(force: true, only: rule);
  }

  /// Brings what waits for [device] in line with what [scan] found.
  /// Whether something is still to be looked at again.
  Future<bool> _lineUp(
    SyncRuleRow rule,
    String device,
    ScanResult scan,
    Map<String, SyncFile>? before,
  ) async {
    final loaded = _db(
      (store, circle) => (
        store.baseline(circle, rule.id, device),
        store.delivered(circle, rule.id, device),
        {
          for (final row in store.pending(circle, rule.id, device))
            row.relPath: row,
        },
      ),
    );
    if (loaded == null) return false;
    final (baseline, delivered, pending) = loaded;
    var unsettled = false;
    // New paths whose file may be one that the device has, moved: read
    // and compared before anything is written down.
    final fresh = <SyncFile>[];
    for (final file in scan.files.values) {
      final rel = file.relPath;
      if (baseline.containsKey(rel)) continue;
      final had = delivered[rel];
      if (had != null && !had.gone) continue;
      final stable = before?[rel]?.sameAs(file) ?? false;
      final waits = pending[rel];
      if (waits != null) {
        if (waits.sameAs(file)) continue;
        if (!stable) {
          unsettled = true;
          continue;
        }
      } else if (!stable) {
        unsettled = true;
        continue;
      }
      fresh.add(file);
    }
    bool away(String rel) => scan.ok && !scan.files.containsKey(rel);
    final moved = <String, SyncDeliveredRow>{};
    final movedBase = <String, SyncFile>{};
    for (final file in [...fresh]) {
      if (pending.containsKey(file.relPath)) continue;
      // A file of the baseline that was renamed keeps its size and its
      // time of change: it is still an earlier file.
      final base = baseline.values
          .where(
            (old) =>
                old.sameAs(file) &&
                away(old.relPath) &&
                !movedBase.containsValue(old),
          )
          .firstOrNull;
      if (base != null) {
        movedBase[file.relPath] = base;
        continue;
      }
      final candidates = [
        for (final row in delivered.values)
          if (row.bytes == file.bytes &&
              row.sha256 != null &&
              (row.gone || away(row.relPath)) &&
              !moved.containsValue(row))
            row,
      ];
      if (candidates.isEmpty) continue;
      try {
        final digest = await sha256OfFile(_fileAt(_pathOf(rule, file.relPath)));
        final same = candidates
            .where((row) => row.sha256 == digest)
            .firstOrNull;
        if (same != null) moved[file.relPath] = same;
      } on FileChanged {
        // Not settled after all: looked at again.
        unsettled = true;
        fresh.remove(file);
      } on FileSystemException {
        // It cannot be read now: it waits, and says so when it is tried.
      }
    }
    _db((store, circle) {
      store.transaction(() {
        for (final row in delivered.values) {
          if (!row.gone && away(row.relPath)) {
            store.setGone(circle, rule.id, device, row.relPath, true);
          }
        }
        for (final row in pending.values) {
          // Gone before it was delivered: only a look that saw the
          // whole folder can say so.
          if (away(row.relPath)) {
            store.deletePending(circle, rule.id, device, row.relPath);
          }
        }
        for (final file in fresh) {
          final rel = file.relPath;
          final base = movedBase[rel];
          if (base != null) {
            store.dropBaseline(circle, rule.id, device, [base.relPath]);
            store.putBaseline(circle, rule.id, device, file);
            continue;
          }
          final was = moved[rel];
          if (was != null) {
            if (was.relPath == rel) {
              store.setGone(circle, rule.id, device, rel, false);
            } else {
              store.moveDelivered(circle, rule.id, device, was.relPath, file);
            }
            continue;
          }
          store.putPending(
            circle,
            rule.id,
            device,
            SyncPendingRow(
              rel,
              file.bytes,
              file.modified,
              delivery: syncDeliveryId(
                rule: rule.id,
                path: rel,
                bytes: file.bytes,
                modified: file.modified,
              ),
              existing: pending[rel]?.existing ?? false,
            ),
          );
        }
      });
    });
    return unsettled;
  }

  String _pathOf(SyncRuleRow rule, String rel) {
    final windows = rule.path.contains(r'\') && !rule.path.contains('/');
    final sep = windows ? r'\' : '/';
    final root = rule.path.endsWith(sep)
        ? rule.path.substring(0, rule.path.length - 1)
        : rule.path;
    return '$root$sep${windows ? rel.replaceAll('/', r'\') : rel}';
  }

  // --- Serving ---------------------------------------------------------

  Future<void> _serveAll({required bool force}) async {
    final devices = _db((store, circle) {
      final ids = <String>{};
      for (final ended in const [false, true]) {
        for (final rule in store.rules(circle, ended: ended)) {
          for (final dest in store.destinations(circle, rule.id)) {
            ids.add(dest.device);
          }
        }
      }
      return ids;
    });
    if (devices == null) return;
    await Future.wait([
      for (final device in devices) _serveDevice(device, force: force),
    ]);
  }

  /// Gives [device] its turn for every rule it is in; one turn at a
  /// time for a device, and each device by itself.
  Future<void> _serveDevice(String device, {required bool force}) {
    final going = _serving[device];
    if (going != null) {
      if (force) _wanted.add(device);
      return going;
    }
    late final Future<void> turn;
    turn =
        () async {
          var forced = force;
          do {
            _wanted.remove(device);
            await _serveNow(device, force: forced);
            forced = true;
          } while (_wanted.contains(device) && !_closed);
        }().whenComplete(() {
          if (identical(_serving[device], turn)) _serving.remove(device);
        });
    return _serving[device] = turn;
  }

  Future<void> _serveNow(String device, {required bool force}) async {
    if (_closed || !_started || !canSend) return;
    final rules = _db(
      (store, circle) => [
        for (final rule in [
          ...store.rules(circle, ended: true),
          ...store.rules(circle),
        ])
          if (store.destination(circle, rule.id, device) case final dest?)
            if (_hasWork(store, circle, rule, dest)) rule,
      ],
    );
    // Nothing to do for it: nothing is asked of the network.
    if (rules == null || rules.isEmpty) return;
    final base = await _where(device, force: force);
    if (base == null) return;
    for (final rule in rules) {
      try {
        await _serve(rule.id, device, base, force: force);
      } on Object catch (e) {
        // One rule's trouble is not another's.
        _log?.call('auto-sync: a turn failed (${e.runtimeType})');
        _later((rule.id, device));
      }
    }
  }

  /// Whether there is something to ask, tell or send to the device.
  bool _hasWork(
    SyncStore store,
    String circle,
    SyncRuleRow rule,
    SyncDestRow dest,
  ) {
    if (dest.endDue) return true;
    if (rule.ended || rule.paused) return false;
    if (_needsAsk(rule, dest)) return true;
    if (dest.state != DestState.allowed || rule.problem != null) return false;
    final all = dest.scopeAllowed == SyncScope.all;
    return store
        .pending(circle, rule.id, dest.device)
        .any((row) => (!row.existing || all) && row.tries < maxTries);
  }

  /// Whether the device is known to be there now.
  bool _reachable(String device) =>
      _find(device) != null || _at.containsKey(device);

  /// Where the device answers now: where the list has it, else where it
  /// was found when it was last looked for (asked again, to be sure),
  /// else a search of its own, which is spaced out while the device
  /// stays away unless [force] says that something changed.
  Future<Uri?> _where(String device, {required bool force}) async {
    final listed = _find(device);
    if (listed != null) {
      _found(device, null);
      return listed;
    }
    final remembered = _at[device];
    if (remembered != null) {
      final who = await _client.whoSyncs(remembered);
      if (who != null && who.who.id == device) return remembered;
      _at.remove(device);
      _changed();
    }
    final lookFor = _lookFor;
    if (lookFor == null) return null;
    final waiting = _sought[device];
    if (waiting != null && waiting.$2.isActive && !force) return null;
    Uri? found;
    try {
      found = await lookFor(device);
    } on Object {
      found = null;
    }
    if (_closed) return null;
    if (found != null) {
      _found(device, found);
      _changed();
      return found;
    }
    const gaps = [
      Duration(seconds: 25),
      Duration(minutes: 1),
      Duration(minutes: 2),
      Duration(minutes: 5),
    ];
    final step = waiting?.$1 ?? 0;
    waiting?.$2.cancel();
    _sought[device] = (
      step + 1,
      _timer(gaps[step < gaps.length ? step : gaps.length - 1], () {}),
    );
    return null;
  }

  void _found(String device, Uri? at) {
    _sought.remove(device)?.$2.cancel();
    if (at == null) {
      _at.remove(device);
    } else {
      _at[device] = at;
    }
  }

  /// Comes back to [key] after a wait that grows with every try in a
  /// row; [gaps] are the waits of the first tries.
  void _later(
    _Key key, {
    List<Duration> gaps = const [
      Duration(seconds: 5),
      Duration(seconds: 15),
      Duration(seconds: 45),
      Duration(minutes: 2),
      Duration(minutes: 5),
    ],
  }) {
    if (_closed) return;
    final step = _retries[key]?.$1 ?? 0;
    _retries[key]?.$2.cancel();
    final wait = gaps[step < gaps.length ? step : gaps.length - 1];
    _retries[key] = (
      step + 1,
      _timer(wait, () => unawaited(_track(_serveDevice(key.$2, force: true)))),
    );
  }

  void _settled(_Key key) => _retries.remove(key)?.$2.cancel();

  /// Whether the device at [base] is [device] and knows auto-sync; a
  /// device that never said so is asked who it is first, and one that
  /// does not say it gets nothing of a rule, ever.
  Future<bool> _canSync(String device, Uri base) async {
    final known = _db((store, circle) => store.saidSync(circle, device));
    if (known == null) return false;
    if (known && !_cannot.contains(device)) return true;
    final who = await _client.whoSyncs(base);
    if (who == null || who.who.id != device) return false;
    if (!who.sync) {
      if (_cannot.add(device)) _changed();
      return false;
    }
    _db((store, circle) => store.setSaidSync(circle, device));
    if (_cannot.remove(device)) _changed();
    return true;
  }

  Future<void> _serve(
    String ruleId,
    String device,
    Uri base, {
    required bool force,
  }) async {
    final key = (ruleId, device);
    final waiting = _retries[key];
    if (waiting != null && waiting.$2.isActive && !force) return;
    if (!await _canSync(device, base)) return;
    var rule = _db((store, circle) => store.rule(circle, ruleId));
    var dest = _db(
      (store, circle) => store.destination(circle, ruleId, device),
    );
    if (rule == null || dest == null) return;

    if (dest.endDue) {
      final told = await _client.syncEnd(
        base,
        ruleId,
        SyncEnd(from: _me(), to: device),
      );
      if (!told) return _later(key);
      _settled(key);
      _db((store, circle) {
        store.deleteDestination(circle, ruleId, device);
        _dropIfDone(store, circle, ruleId);
      });
      _changed();
      return;
    }
    if (rule.ended || rule.paused) return;

    if (_needsAsk(rule, dest)) {
      final asked = await _ask(rule, dest, base);
      if (!asked) return _later(key);
      _settled(key);
    }
    final end = await _send(ruleId, device, base);
    rule = _db((store, circle) => store.rule(circle, ruleId));
    dest = _db((store, circle) => store.destination(circle, ruleId, device));
    if (rule == null || dest == null || rule.ended || rule.paused) return;
    switch (end) {
      case _BatchEnd.later:
        return _later(key);
      case _BatchEnd.stop:
        return;
      case _BatchEnd.progress || _BatchEnd.nothing:
        _settled(key);
    }
    if (!dest.endDue && _needsAsk(rule, dest)) {
      // Still deciding there: asked again later, the same question.
      _later(
        key,
        gaps: _watching
            ? const [Duration(seconds: 5), Duration(seconds: 30)]
            : const [
                Duration(seconds: 5),
                Duration(seconds: 30),
                Duration(minutes: 2),
                Duration(minutes: 5),
              ],
      );
    }
  }

  /// Sends what waits for the device, batch after batch, while the rule
  /// is allowed there and nothing stands in the way.
  Future<_BatchEnd> _send(String ruleId, String device, Uri base) async {
    var end = _BatchEnd.nothing;
    while (!_closed) {
      final rule = _db((store, circle) => store.rule(circle, ruleId));
      final dest = _db(
        (store, circle) => store.destination(circle, ruleId, device),
      );
      if (rule == null || dest == null) return _BatchEnd.stop;
      if (rule.ended || rule.paused || dest.endDue) return _BatchEnd.stop;
      if (dest.state != DestState.allowed || rule.problem != null) return end;
      // What the user sends by hand comes first.
      if (manualBusy?.call(device) ?? false) return _BatchEnd.later;
      final now = await _batch(rule, dest, base);
      if (now != _BatchEnd.progress) {
        return now == _BatchEnd.nothing ? end : now;
      }
      end = _BatchEnd.progress;
    }
    return _BatchEnd.stop;
  }

  bool _needsAsk(SyncRuleRow rule, SyncDestRow dest) =>
      dest.state == DestState.asking ||
      (dest.state == DestState.allowed &&
          rule.scope == SyncScope.all &&
          dest.scopeAllowed != SyncScope.all &&
          (dest.wider != SyncWider.declined || dest.again));

  /// Asks the device; whether it answered.
  Future<bool> _ask(SyncRuleRow rule, SyncDestRow dest, Uri base) async {
    final sums = _db((store, circle) {
      final fresh = store.pendingSum(
        circle,
        rule.id,
        dest.device,
        existing: false,
      );
      if (rule.scope != SyncScope.all) return fresh;
      final earlier = _earlier(
        store,
        circle,
        rule.id,
        dest.device,
        _lastScan[rule.id],
      );
      final waiting = store.pendingSum(
        circle,
        rule.id,
        dest.device,
        existing: true,
      );
      return (
        count: fresh.count + waiting.count + earlier.length,
        bytes:
            fresh.bytes +
            waiting.bytes +
            earlier.fold<int>(0, (all, file) => all + file.bytes),
      );
    });
    if (sums == null) return false;
    final reply = await _client.syncAsk(
      base,
      SyncAsk(
        from: _me(),
        to: dest.device,
        rule: rule.id,
        folder: rule.name,
        scope: rule.scope,
        count: sums.count,
        bytes: sums.bytes,
        again: dest.again,
      ),
    );
    if (reply.cannot) {
      // It said it knows auto-sync and does not: asked who it is anew.
      _cannot.add(dest.device);
      _changed();
      return false;
    }
    final answer = reply.reply;
    if (answer == null || reply.who?.id != dest.device) return false;
    final at = _now();
    _db((store, circle) {
      final now = store.destination(circle, rule.id, dest.device);
      if (now == null || now.endDue) return;
      final named = now.copyWith(
        name: reply.who!.name,
        askedAt: now.askedAt ?? at,
      );
      switch (answer.state) {
        case SyncState.asking:
          // The question is there; "again" was said and is not repeated.
          store.putDestination(
            circle,
            named.copyWith(state: DestState.asking, again: false),
          );
        case SyncState.allowed:
          final scope = answer.scope ?? SyncScope.fresh;
          store.transaction(() {
            store.putDestination(
              circle,
              named.copyWith(
                state: DestState.allowed,
                scopeAllowed: () => scope,
                wider: () => answer.wider,
                again: false,
              ),
            );
            if (scope == SyncScope.all) {
              _includeEarlier(store, circle, rule.id, dest.device);
            }
          });
        case SyncState.declined || SyncState.stopped:
          store.transaction(() {
            store.clearPending(circle, rule.id, dest.device);
            store.putDestination(
              circle,
              named.copyWith(
                state: answer.state == SyncState.declined
                    ? DestState.declined
                    : DestState.stopped,
                scopeAllowed: () => null,
                wider: () => null,
                again: false,
              ),
            );
          });
        case SyncState.ended:
          break;
      }
    });
    _changed();
    return true;
  }

  /// The device allowed the earlier files: those of its baseline that
  /// it was never given wait for it now. Once: the baseline is used up.
  void _includeEarlier(
    SyncStore store,
    String circle,
    String rule,
    String device,
  ) {
    final scan = _lastScan[rule];
    for (final file in _earlier(store, circle, rule, device, scan)) {
      store.putPending(
        circle,
        rule,
        device,
        SyncPendingRow(
          file.relPath,
          file.bytes,
          file.modified,
          delivery: syncDeliveryId(
            rule: rule,
            path: file.relPath,
            bytes: file.bytes,
            modified: file.modified,
          ),
          existing: true,
        ),
      );
    }
    store.setBaseline(circle, rule, device, const []);
  }

  /// What the device said about a rule that is not allowed there.
  _BatchEnd _refused(String rule, String device, SyncWhy why) {
    _log?.call('auto-sync: $device does not allow a rule (${why.name})');
    _db((store, circle) {
      final dest = store.destination(circle, rule, device);
      if (dest == null) return;
      switch (why) {
        case SyncWhy.never || SyncWhy.ended || SyncWhy.asking:
          // It knows nothing of the rule (any more), or still asks its
          // user: asked like a first time, never taken for a "yes".
          store.putDestination(
            circle,
            dest.copyWith(
              state: DestState.asking,
              scopeAllowed: () => null,
              wider: () => null,
            ),
          );
        case SyncWhy.declined || SyncWhy.stopped:
          store.transaction(() {
            store.clearPending(circle, rule, device);
            store.putDestination(
              circle,
              dest.copyWith(
                state: why == SyncWhy.declined
                    ? DestState.declined
                    : DestState.stopped,
                scopeAllowed: () => null,
                wider: () => null,
                again: false,
              ),
            );
          });
        case SyncWhy.scope:
          // New files only: the earlier ones wait for their own "yes".
          store.putDestination(
            circle,
            dest.copyWith(scopeAllowed: () => SyncScope.fresh),
          );
      }
    });
    _changed();
    return why == SyncWhy.declined || why == SyncWhy.stopped
        ? _BatchEnd.stop
        : _BatchEnd.later;
  }

  /// The history, which gets every batch of which a device confirmed a
  /// file. Without it nothing is recorded.
  Activity? Function()? activity;

  /// One batch to one device, and then its record in the history: what
  /// the device confirmed of it, however the batch ended. The ledger of
  /// what was delivered is the batch's own and is written as ever;
  /// nothing of the history is read back into it.
  Future<_BatchEnd> _batch(SyncRuleRow rule, SyncDestRow dest, Uri base) async {
    final confirmed = <SyncBatchFile>[];
    try {
      return await _copyBatch(rule, dest, base, confirmed);
    } finally {
      try {
        final record = syncBatchRecord(
          at: _now(),
          to: ActivityPeer(dest.device, dest.name),
          rule: rule.id,
          folderName: rule.name,
          files: confirmed,
        );
        if (record != null) activity?.call()?.record(record);
      } on Object {
        // The history is not what copying is for.
      }
    }
  }

  /// One batch to one device: what the device's book knows already,
  /// what is there already, then the rest as uploads. Each file the
  /// device confirmed is added to [confirmed].
  Future<_BatchEnd> _copyBatch(
    SyncRuleRow rule,
    SyncDestRow dest,
    Uri base,
    List<SyncBatchFile> confirmed,
  ) async {
    final device = dest.device;
    final key = (rule.id, device);
    final all =
        _db((store, circle) => store.pending(circle, rule.id, device)) ??
        const <SyncPendingRow>[];
    bool allowed(SyncPendingRow row) =>
        !row.existing || dest.scopeAllowed == SyncScope.all;
    final ready = [
      for (final row in all)
        if (allowed(row) && row.tries < maxTries) row,
    ];
    if (ready.isEmpty) return _BatchEnd.nothing;
    // New files first; earlier ones in batches of their own, which say
    // so.
    final earlier = ready.every((row) => row.existing);
    final batch = <SyncPendingRow>[];
    var bytes = 0;
    for (final row in ready) {
      if (row.existing != earlier) continue;
      if (row.bytes > aloneOver) {
        // A big file is a batch by itself, after the small ones.
        if (batch.isEmpty) batch.add(row);
        if (identical(batch.first, row)) break;
        continue;
      }
      if (batch.length >= batchFiles ||
          (batch.isNotEmpty && bytes + row.bytes > batchBytes)) {
        break;
      }
      batch.add(row);
      bytes += row.bytes;
    }
    var moved = false;
    final me = _me();
    final at = _now;

    void deliver(
      SyncPendingRow row, {
      required bool matched,
      String? digest,
      String? savedAs,
    }) {
      _db(
        (store, circle) => store.deliver(
          circle,
          rule.id,
          device,
          row,
          matched: matched,
          at: at(),
          sha256: digest,
          savedAs: savedAs,
        ),
      );
      moved = true;
      confirmed.add(
        SyncBatchFile(
          relPath: row.relPath,
          bytes: row.bytes,
          path: _pathOf(rule, row.relPath),
          matched: matched,
          savedAs: savedAs,
        ),
      );
    }

    void failed(SyncPendingRow row, String why, {bool counts = true}) {
      _db(
        (store, circle) => store.putPending(
          circle,
          rule.id,
          device,
          SyncPendingRow(
            row.relPath,
            row.bytes,
            row.modified,
            delivery: row.delivery,
            existing: row.existing,
            tries: row.tries + (counts ? 1 : 0),
            tried: row.tried,
            lastError: why,
          ),
        ),
      );
    }

    // 1. What has no known end: the device's book says whether it was
    // saved, before a byte goes again.
    final unsure = [
      for (final row in batch)
        if (row.tried) row,
    ];
    if (unsure.isNotEmpty) {
      final reply = await _client.syncKnown(
        base,
        rule.id,
        SyncKnownRequest(
          from: me,
          to: device,
          ids: [for (final row in unsure) row.delivery],
        ),
      );
      if (reply.refused case final why?) {
        return _refused(rule.id, device, why);
      }
      final known = reply.reply;
      if (known == null || reply.who?.id != device) return _BatchEnd.later;
      for (final row in unsure) {
        final savedAs = known.known[row.delivery];
        if (savedAs == null) continue;
        deliver(row, matched: false, savedAs: savedAs);
        batch.remove(row);
      }
    }

    // 2. Each file as it is now: one that changed since it was looked
    // at waits for the next look; one that cannot be read says so.
    final digests = <SyncPendingRow, String>{};
    for (final row in [...batch]) {
      final file = _fileAt(_pathOf(rule, row.relPath));
      try {
        final stat = await file.stat();
        if (stat.type != FileSystemEntityType.file ||
            stat.size != row.bytes ||
            stat.modified.millisecondsSinceEpoch != row.modified) {
          batch.remove(row);
          continue;
        }
        digests[row] = await sha256OfFile(
          file,
          cancelled: () => _closed || (_cancels[key]?.cancelled ?? false),
        );
      } on FileChanged {
        batch.remove(row);
      } on HashCancelled {
        return _BatchEnd.stop;
      } on FileSystemException {
        batch.remove(row);
        failed(row, 'unreadable');
      }
    }
    if (batch.isEmpty) {
      _changed();
      return moved ? _BatchEnd.progress : _BatchEnd.nothing;
    }

    // 3. Is it there already? Asked inside the rule's own folder there,
    // and only of a device that allows the rule.
    String name(SyncPendingRow row) => row.relPath.split('/').last;
    String? folder(SyncPendingRow row) {
      final cut = row.relPath.lastIndexOf('/');
      return cut < 0 ? null : row.relPath.substring(0, cut);
    }

    final check = newCheckId();
    final presence = await _client.syncPresence(
      base,
      check,
      [
        for (var i = 0; i < batch.length; i++)
          CheckItem(
            i,
            name(batch[i]),
            batch[i].bytes,
            folder: folder(batch[i]),
          ),
      ],
      rule: rule.id,
      from: me,
    );
    if (presence.refused case final why?) {
      _refused(rule.id, device, why);
      return _BatchEnd.stop;
    }
    final present = presence.reply;
    if (present == null || presence.who?.id != device) return _BatchEnd.later;
    final answers = {for (final item in present.items) item.index: item};
    final toSend = <SyncPendingRow>[];
    var toCompare = <int>[];
    for (var i = 0; i < batch.length; i++) {
      switch (answers[i]?.presence) {
        case Presence.absent || Presence.size:
          toSend.add(batch[i]);
        case Presence.same:
          toCompare.add(i);
        case Presence.unknown || null:
          // It cannot tell: not sent blind, asked again another time.
          failed(batch[i], 'unsure', counts: false);
      }
    }
    try {
      for (var round = 0; toCompare.isNotEmpty && round < 20; round++) {
        final same = await _client.syncSame(
          base,
          check,
          [
            for (final i in toCompare.take(kMaxSameItems))
              SameItem(
                i,
                name(batch[i]),
                batch[i].bytes,
                digests[batch[i]]!,
                folder: folder(batch[i]),
              ),
          ],
          rule: rule.id,
          from: me,
        );
        if (same.refused case final why?) {
          return _refused(rule.id, device, why);
        }
        final said = same.reply;
        if (said == null || same.who?.id != device) return _BatchEnd.later;
        final asked = toCompare.take(kMaxSameItems).toSet();
        final still = <int>[...toCompare.skip(kMaxSameItems)];
        final byIndex = {for (final item in said.items) item.index: item};
        for (final i in asked) {
          switch (byIndex[i]?.sameness) {
            case Sameness.match:
              deliver(batch[i], matched: true, digest: digests[batch[i]]);
            case Sameness.differs || Sameness.absent:
              toSend.add(batch[i]);
            case Sameness.wait:
              still.add(i);
            case Sameness.unknown || null:
              failed(batch[i], 'unsure', counts: false);
          }
        }
        toCompare = still;
      }
      for (final i in toCompare) {
        failed(batch[i], 'unsure', counts: false);
      }
    } finally {
      unawaited(_client.endCheck(base, check));
    }
    if (toSend.isEmpty) {
      _changed();
      return moved ? _BatchEnd.progress : _BatchEnd.nothing;
    }

    // 4. The rest travels, through the limits of every send.
    final files = [
      for (final row in toSend) _fileAt(_pathOf(rule, row.relPath)),
    ];
    final rowOf = {
      for (var i = 0; i < toSend.length; i++) files[i].path: toSend[i],
    };
    final savedAs = <int, String>{};
    final done = <int>{};
    SyncWhy? refusal;
    var accepted = false;
    final cancel = _cancels[key] = CancelSignal();
    final total = toSend.fold(0, (all, row) => all + row.bytes);
    var told = 0;
    void show(int sent) {
      _progress[key] = SyncProgressView(
        done: done.length,
        count: toSend.length,
        sent: sent,
        bytes: total,
      );
      _changed();
    }

    final runner = SendRunner(
      me: _me,
      find: (_) async => base,
      offer:
          (
            at, {
            required count,
            required bytes,
            required kind,
            required from,
            to,
            files = const [],
            plan,
            timeout = const Duration(seconds: 5),
          }) async {
            // No list of names goes with the request: the device takes
            // the files one by one.
            final reply = await _client.offer(
              at,
              count: count,
              bytes: bytes,
              kind: kind,
              from: from,
              to: to,
              timeout: timeout,
              sync: rule.id,
              syncScope: earlier ? SyncScope.all : SyncScope.fresh,
              onUnapproved: (why) => refusal = why,
            );
            if (reply?.state == OfferState.accepted) {
              accepted = true;
              // An end that is not heard is asked about next time.
              _db((store, circle) {
                store.transaction(() {
                  for (final row in toSend) {
                    store.putPending(
                      circle,
                      rule.id,
                      device,
                      SyncPendingRow(
                        row.relPath,
                        row.bytes,
                        row.modified,
                        delivery: row.delivery,
                        existing: row.existing,
                        tries: row.tries,
                        tried: true,
                      ),
                    );
                  }
                });
              });
              show(0);
            }
            return reply;
          },
      check: _client.check,
      done: _client.done,
      upload:
          (
            at,
            file,
            id, {
            index,
            sharing = 1,
            folder,
            onProgress,
            onSaved,
            cancel,
          }) => _client.upload(
            at,
            file,
            id,
            index: index,
            sharing: sharing,
            folder: folder,
            onProgress: onProgress,
            onSaved: onSaved,
            cancel: cancel,
            delivery: rowOf[file.path]!.delivery,
          ),
      retries: 0,
      aloneOver: aloneOver,
    );
    final SendResult result;
    try {
      result = await runner.run(
        files,
        kind: OfferKind.files,
        target: SavedDevice(id: device, name: dest.name),
        folderOf: (file) => folder(rowOf[file.path]!),
        onSaved: (index, name) => savedAs[index] = name,
        onFile: (index, stage, _) {
          if (stage != FileStage.done || !done.add(index)) return;
          // A confirmed save is written down at once, file by file.
          deliver(
            toSend[index],
            matched: false,
            digest: digests[toSend[index]],
            savedAs: savedAs[index],
          );
        },
        onProgress: (progress) {
          if (progress.sent - told >= 256 * 1024 || progress.sent < told) {
            told = progress.sent;
            show(progress.sent);
          }
        },
        cancel: cancel,
      );
    } finally {
      if (identical(_cancels[key], cancel)) _cancels.remove(key);
      _progress.remove(key);
    }
    if (accepted) {
      _log?.call(
        'auto-sync: a batch of ${toSend.length} files to $device: '
        '${done.length} saved (${result.end.name})',
      );
    }
    if (accepted && dest.problem != null) {
      _db((store, circle) {
        final now = store.destination(circle, rule.id, device);
        if (now != null) {
          store.putDestination(circle, now.copyWith(problem: () => null));
        }
      });
    }
    _changed();
    if (refusal case final why?) return _refused(rule.id, device, why);
    switch (result.end) {
      case SendEnd.done:
        // What the device would not take stays, and is said.
        for (var i = 0; i < toSend.length; i++) {
          if (!done.contains(i)) failed(toSend[i], 'refused');
        }
        _changed();
        return _BatchEnd.progress;
      case SendEnd.cantSave:
        _db((store, circle) {
          final now = store.destination(circle, rule.id, device);
          if (now != null) {
            store.putDestination(circle, now.copyWith(problem: () => 'full'));
          }
        });
        _changed();
        return _BatchEnd.later;
      case SendEnd.cancelled:
        // Paused, stopped or closed here.
        return _BatchEnd.stop;
      case SendEnd.keyChanged:
        return _BatchEnd.stop;
      case SendEnd.busy ||
          SendEnd.notFound ||
          SendEnd.connectionLost ||
          SendEnd.noAnswer ||
          SendEnd.declined ||
          // The user there stopped this batch: not a revocation. The
          // rule stays allowed, and what is left comes again later.
          SendEnd.cancelledThere ||
          SendEnd.outdated ||
          SendEnd.stale:
        return _BatchEnd.later;
    }
  }

  // --- What a page shows ----------------------------------------------

  /// The rules of this device, in the order they were made in, each
  /// with its devices.
  List<SyncRuleView> get rules =>
      _db(
        (store, circle) => [
          for (final rule in store.rules(circle))
            _ruleView(store, circle, rule),
        ],
      ) ??
      const [];

  SyncRuleView _ruleView(SyncStore store, String circle, SyncRuleRow rule) =>
      SyncRuleView(
        id: rule.id,
        name: rule.name,
        parent: syncParentPath(rule.path),
        path: rule.path,
        scope: rule.scope,
        paused: rule.paused,
        state: switch (rule.problem) {
          SourceProblem.gone => SyncRuleState.sourceGone,
          SourceProblem.noAccess => SyncRuleState.sourceNoAccess,
          SourceProblem.empty => SyncRuleState.sourceEmpty,
          null => rule.paused ? SyncRuleState.paused : SyncRuleState.watching,
        },
        scanIncomplete: rule.problem == null && rule.lastScanOk == false,
        lastCheck: rule.lastScanAt,
        destinations: [
          for (final dest in store.destinations(circle, rule.id))
            if (!dest.endDue) _destView(store, circle, rule, dest),
        ],
      );

  SyncDestinationView _destView(
    SyncStore store,
    String circle,
    SyncRuleRow rule,
    SyncDestRow dest,
  ) {
    final rows = store.pending(circle, rule.id, dest.device);
    final all = dest.scopeAllowed == SyncScope.all;
    final ready = [
      for (final row in rows)
        if (!row.existing || all) row,
    ];
    final reachable = _reachable(dest.device);
    final progress = _progress[(rule.id, dest.device)];
    final SyncDestState state;
    if (rule.problem != null) {
      state = SyncDestState.sourceLost;
    } else if (dest.state == DestState.declined) {
      state = SyncDestState.declined;
    } else if (dest.state == DestState.stopped) {
      state = SyncDestState.stopped;
    } else if (_cannot.contains(dest.device)) {
      state = SyncDestState.needsUpdate;
    } else if (rule.paused) {
      state = SyncDestState.paused;
    } else if (progress != null) {
      state = SyncDestState.copying;
    } else if (!reachable) {
      state = SyncDestState.offline;
    } else if (dest.state == DestState.asking) {
      state = SyncDestState.waitingForApproval;
    } else if (dest.problem != null) {
      state = SyncDestState.receiverFull;
    } else if (ready.isNotEmpty) {
      state = SyncDestState.waiting;
    } else if (rule.lastScanOk != true || !_lastScan.containsKey(rule.id)) {
      state = SyncDestState.checking;
    } else {
      state = SyncDestState.upToDate;
    }
    return SyncDestinationView(
      device: dest.device,
      name: dest.name,
      state: state,
      reachable: reachable,
      needsApproval: dest.state != DestState.allowed,
      pending: ready.length,
      pendingBytes: ready.fold<int>(0, (sum, row) => sum + row.bytes),
      earlierWaiting: rows.length - ready.length,
      saved: dest.saved,
      matched: dest.matched,
      unreadable: ready.where((row) => row.lastError != null).length,
      earlierAsked: dest.wider == SyncWider.asking,
      earlierDeclined: dest.wider == SyncWider.declined,
      scopeAllowed: dest.scopeAllowed,
      lastConfirmed: dest.lastConfirmedAt,
      progress: progress,
    );
  }

  /// The batches that are moving now, for the transfer indicator.
  List<SyncTransferView> get transfers =>
      _db(
        (store, circle) => [
          for (final MapEntry(:key, :value) in _progress.entries)
            if (store.rule(circle, key.$1) case final rule?)
              SyncTransferView(
                rule: rule.id,
                folder: rule.name,
                device: key.$2,
                deviceName:
                    store.destination(circle, key.$1, key.$2)?.name ?? key.$2,
                progress: value,
              ),
        ],
      ) ??
      const [];
}
