/// The receiving side of auto-sync folders in the app: the receiver's
/// book kept in the database, the questions other devices have asked,
/// the folders that are received, and what happens after a batch.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'activity.dart';
import 'activity_recording.dart';
import 'sync_scan.dart';
import 'sync_store.dart';

export 'sync_store.dart' show AfterArrival;

/// A question the user of this device has to answer: may the folder
/// [folder] of [sender] be copied here by itself?
class IncomingQuestion {
  const IncomingQuestion({
    required this.sender,
    required this.rule,
    required this.folder,
    required this.scope,
    required this.count,
    required this.bytes,
    required this.wider,
    required this.destination,
    this.askedAt,
  });

  final Peer sender;
  final String rule;

  /// The source folder's own name. Its subfolders come with it.
  final String folder;

  /// What is asked for: new files only, or the earlier ones too.
  final SyncScope scope;

  /// How much would come first, as the sender said.
  final int count;
  final int bytes;

  /// New files are allowed already; this asks for the earlier files.
  /// Saying no leaves the new files allowed.
  final bool wider;

  /// Where the files will go unless the user chooses another folder.
  final String destination;
  final DateTime? askedAt;
}

/// How far a batch that is arriving is.
class IncomingProgress {
  const IncomingProgress({
    required this.sender,
    required this.rule,
    required this.done,
    required this.count,
    required this.received,
    required this.bytes,
  });

  final Peer sender;
  final String rule;
  final int done;
  final int count;
  final int received;
  final int bytes;
}

/// A folder of another device that this one was asked to receive and
/// whose question is answered: allowed, declined, stopped here, or ended
/// by its sender.
class IncomingFolder {
  const IncomingFolder({
    required this.sender,
    required this.rule,
    required this.folder,
    required this.state,
    required this.destination,
    required this.after,
    required this.saved,
    this.scope,
    this.lastSavedAt,
    this.unusable = false,
    this.receiving,
  });

  final Peer sender;
  final String rule;
  final String folder;

  /// [SyncState.allowed], [SyncState.declined], [SyncState.stopped] or
  /// [SyncState.ended].
  final SyncState state;
  final SyncScope? scope;

  /// The folder its files are saved in from now on.
  final String destination;
  final AfterArrival after;

  /// How many files were saved for it here.
  final int saved;
  final DateTime? lastSavedAt;

  /// The folder could not be written to when files last came.
  final bool unusable;

  /// The batch that is arriving now, if one is.
  final IncomingProgress? receiving;
}

/// What a batch that saved something calls for, once: [action] is
/// [AfterArrival.notify] or [AfterArrival.open], never
/// [AfterArrival.quiet] (nothing is told then).
class SyncArrival {
  const SyncArrival({
    required this.from,
    required this.rule,
    required this.folderName,
    required this.directory,
    required this.names,
    required this.action,
  });

  final Peer from;
  final String rule;

  /// The source folder's own name.
  final String folderName;

  /// The folder the files were saved in.
  final Directory directory;

  /// The files that were saved now, as paths inside [directory].
  final List<String> names;
  final AfterArrival action;
}

/// Where the one action after a batch goes: the app's notifications and
/// its "show in folder".
abstract interface class SyncArrivalSink {
  void arrived(SyncArrival arrival);
}

/// Why something asked of [SyncIncoming] was not done.
enum IncomingRefusal {
  /// No such question or folder (any more).
  notFound,

  /// The folder is, holds or lies in a folder that this device copies
  /// from: files would go round in a circle.
  overlap,

  /// The database cannot be written to.
  unavailable,
}

/// The receiver's book in the app's database, for one circle.
class _Book implements SyncBook {
  _Book(this._owner, this._circle);

  final SyncIncoming _owner;
  final String _circle;

  SyncStore get _store => _owner._store ?? (throw StateError('no database'));

  @override
  SyncRecord? rule(String sender, String rule) =>
      _store.incoming(_circle, sender, rule)?.record;

  @override
  void save(SyncRecord record) {
    final store = _store;
    final before = store.incoming(_circle, record.sender.id, record.rule);
    final opens = record.isAsking && !(before?.record.isAsking ?? false);
    // Any device of the circle can open questions: past a number of
    // open ones, a new one is not kept and not shown. Its sender is
    // told "asking" and asks again later, when there may be room.
    if (opens && store.openQuestions(_circle) >= _owner.maxOpen) return;
    store.saveIncoming(
      _circle,
      record,
      askedAt: before == null ? _owner._now() : null,
    );
  }

  @override
  String? delivered(String sender, String rule, String delivery) =>
      _store.bookEntry(_circle, sender, rule, delivery);

  @override
  void deliver(
    String sender,
    String rule,
    String delivery,
    String savedAs, {
    required String destination,
  }) => _store.bookDeliver(
    _circle,
    sender,
    rule,
    delivery,
    savedAs,
    destination: destination,
    path: syncPathKey('$destination/$savedAs'),
    at: _owner._now(),
  );
}

/// The folders of other devices that this one receives by itself, and
/// the questions about them: what **Allow auto-sync?** and
/// **Settings → Receiving → Incoming folders** show and do.
///
/// It tells its listeners when anything of that changes.
class SyncIncoming extends ChangeNotifier {
  SyncIncoming({
    required this._store,
    required this._circle,
    required this._receivingFolder,
    this.sources,
    this.canOpenFolder = true,
    this.windowsNames = false,
    this.maxOpen = 10,
    this._now = DateTime.now,
    this._log,
  });

  SyncStore? _store;
  final String? Function() _circle;
  final String Function() _receivingFolder;
  final DateTime Function() _now;
  final void Function(String line)? _log;

  /// The folders this device copies from (its own rules): no incoming
  /// folder may overlap one. Set by whoever makes the rule manager.
  List<String> Function()? sources;

  /// Whether this device can show a folder by itself after a batch (a
  /// computer); elsewhere "open" is not offered and counts as "notify".
  final bool canOpenFolder;

  /// Whether folders get names Windows can store.
  final bool windowsNames;

  /// The most questions that are open at a time.
  final int maxOpen;

  /// Gets the one action after a batch that saved something.
  SyncArrivalSink? sink;

  /// The history, which gets every batch that saved something, also one
  /// that is saved quietly. Without it nothing is recorded.
  Activity? Function()? activity;

  /// Told of a question that is new, to put it before the user. A
  /// question that only changed (another count) is not told again: it
  /// is in [questions] as it is now.
  void Function(IncomingQuestion question)? onQuestion;

  /// Whether there is a database to keep permissions in. Without one
  /// this device takes no folder by itself and does not say it can.
  bool get available => _store != null;

  final _unusable = <(String, String)>{};
  IncomingProgress? _receiving;

  /// The batch that is arriving now, for the home indicator.
  IncomingProgress? get receiving => _receiving;

  T? _stored<T>(T Function(SyncStore store, String circle) work) {
    final store = _store;
    final circle = _circle();
    if (store == null || circle == null) return null;
    try {
      return work(store, circle);
    } on Object catch (e) {
      _log?.call('auto-sync: the database failed (${e.runtimeType})');
      return null;
    }
  }

  /// The book for the receiver that listens in [circle]; `null` without
  /// a database.
  SyncBook? bookFor(String circle) =>
      _store == null ? null : _Book(this, circle);

  String _defaultDestination(String folder) {
    final name = windowsNames ? windowsFileName(folder) : folder;
    final base = _receivingFolder();
    final sep = base.contains(r'\') && !base.contains('/') ? r'\' : '/';
    return base.endsWith(sep) ? '$base$name' : '$base$sep$name';
  }

  String _destinationOf(SyncRecord record) =>
      record.destination ?? _defaultDestination(record.folder);

  /// The questions that wait for an answer, the oldest first.
  List<IncomingQuestion> get questions =>
      _stored(
        (store, circle) => [
          for (final row in store.incomingAll(circle))
            if (row.record.isAsking) _question(row),
        ],
      ) ??
      const [];

  IncomingQuestion _question(SyncIncomingRow row) => IncomingQuestion(
    sender: row.record.sender,
    rule: row.record.rule,
    folder: row.record.folder,
    scope: row.record.askedScope,
    count: row.record.count,
    bytes: row.record.bytes,
    wider: row.record.state == SyncState.allowed,
    destination: _destinationOf(row.record),
    askedAt: row.askedAt,
  );

  /// The folders whose first question is answered, in the order they
  /// were first asked in.
  List<IncomingFolder> get folders =>
      _stored(
        (store, circle) => [
          for (final row in store.incomingAll(circle))
            if (row.record.state != SyncState.asking) _folder(row),
        ],
      ) ??
      const [];

  IncomingFolder _folder(SyncIncomingRow row) {
    final key = (row.record.sender.id, row.record.rule);
    final going = _receiving;
    return IncomingFolder(
      sender: row.record.sender,
      rule: row.record.rule,
      folder: row.record.folder,
      state: row.record.state,
      scope: row.record.scope,
      destination: _destinationOf(row.record),
      after: !canOpenFolder && row.after == AfterArrival.open
          ? AfterArrival.notify
          : row.after,
      saved: row.saved,
      lastSavedAt: row.lastSavedAt,
      unusable: _unusable.contains(key),
      receiving: going != null && (going.sender.id, going.rule) == key
          ? going
          : null,
    );
  }

  /// The folders that incoming rules save into now (those that are
  /// allowed or still asked about): no rule of this device may copy
  /// from one.
  List<String> get destinations =>
      _stored(
        (store, circle) => [
          for (final row in store.incomingAll(circle))
            if (row.record.state == SyncState.allowed ||
                row.record.state == SyncState.asking)
              _destinationOf(row.record),
        ],
      ) ??
      const [];

  bool _overlapsSource(String folder) => (sources?.call() ?? const <String>[])
      .any((source) => syncFoldersOverlap(source, folder));

  IncomingRefusal? _change(
    String sender,
    String rule,
    IncomingRefusal? Function(SyncStore store, String circle, SyncIncomingRow)
    change,
  ) {
    final store = _store;
    final circle = _circle();
    if (store == null || circle == null) return IncomingRefusal.unavailable;
    try {
      final row = store.incoming(circle, sender, rule);
      if (row == null) return IncomingRefusal.notFound;
      final refusal = change(store, circle, row);
      if (refusal == null) notifyListeners();
      return refusal;
    } on Object catch (e) {
      _log?.call('auto-sync: the database failed (${e.runtimeType})');
      return IncomingRefusal.unavailable;
    }
  }

  /// **Allow**: the open question of that rule is answered with yes.
  /// The files go to [destination], or to the folder the question
  /// showed; [after] is what happens after a batch (else "notify"). For
  /// a question about the earlier files, the folder stays as it is.
  IncomingRefusal? allow(
    String sender,
    String rule, {
    String? destination,
    AfterArrival? after,
  }) => _change(sender, rule, (store, circle, row) {
    final record = row.record;
    if (!record.isAsking) return IncomingRefusal.notFound;
    final first = record.state == SyncState.asking;
    // Written down as a path: a later change of the receiving folder
    // does not move this folder.
    final into = first
        ? destination ?? _destinationOf(record)
        : _destinationOf(record);
    if (_overlapsSource(into)) return IncomingRefusal.overlap;
    store.saveIncoming(circle, record.answered(true, destination: into));
    if (after != null) store.setAfterArrival(circle, sender, rule, after);
    return null;
  });

  /// **Decline**: the open question is answered with no. A question
  /// about the earlier files leaves the new files allowed.
  IncomingRefusal? decline(String sender, String rule) =>
      _change(sender, rule, (store, circle, row) {
        if (!row.record.isAsking) return IncomingRefusal.notFound;
        store.saveIncoming(circle, row.record.answered(false));
        return null;
      });

  /// **Stop receiving**: nothing of the rule is allowed from this moment
  /// on, also while its sender is away. What was saved stays.
  IncomingRefusal? stopReceiving(String sender, String rule) =>
      _change(sender, rule, (store, circle, row) {
        if (row.record.state != SyncState.allowed) {
          return IncomingRefusal.notFound;
        }
        store.saveIncoming(circle, row.record.stoppedHere());
        return null;
      });

  /// Another folder for what is saved from now on. What was saved stays
  /// where it is.
  IncomingRefusal? changeDestination(
    String sender,
    String rule,
    String destination,
  ) => _change(sender, rule, (store, circle, row) {
    if (_overlapsSource(destination)) return IncomingRefusal.overlap;
    store.saveIncoming(circle, row.record.movedTo(destination));
    _unusable.remove((sender, rule));
    return null;
  });

  /// What happens after a batch of that folder from now on. It changes
  /// nothing for what is sent by hand, or for another folder.
  IncomingRefusal? changeAfterArrival(
    String sender,
    String rule,
    AfterArrival after,
  ) => _change(sender, rule, (store, circle, row) {
    store.setAfterArrival(
      circle,
      sender,
      rule,
      !canOpenFolder && after == AfterArrival.open
          ? AfterArrival.notify
          : after,
    );
    return null;
  });

  /// Takes a folder that its sender ended out of the list. One that was
  /// declined or stopped here stays: forgetting it would let its sender
  /// ask anew.
  IncomingRefusal? dismiss(String sender, String rule) =>
      _change(sender, rule, (store, circle, row) {
        if (row.record.state != SyncState.ended) {
          return IncomingRefusal.notFound;
        }
        store.deleteIncoming(circle, sender, rule);
        return null;
      });

  /// **Show files**: the files that were saved for that folder and are
  /// still where they were saved, the last ones first.
  List<File> savedFiles(String sender, String rule, {int limit = 500}) =>
      _stored(
        (store, circle) => [
          for (final (folder, name) in store.bookSaved(
            circle,
            sender,
            rule,
            limit: limit,
          ))
            if (File('$folder/$name').existsSync()) File('$folder/$name'),
        ],
      ) ??
      const [];

  /// What the receiver tells of auto-sync ([Receiver.syncEvents]).
  void onEvent(SyncEvent event) {
    switch (event) {
      case SyncAsked(:final record, :final fresh):
        final row = _stored(
          (store, circle) =>
              store.incoming(circle, record.sender.id, record.rule),
        );
        // A question past the cap was not kept: nothing to show.
        if (row == null || !row.record.isAsking) return;
        notifyListeners();
        if (fresh) onQuestion?.call(_question(row));
      case SyncEnded():
        notifyListeners();
      case SyncBatchStarted(
        :final rule,
        :final from,
        :final count,
        :final bytes,
      ):
        _unusable.remove((from.id, rule));
        _receiving = IncomingProgress(
          sender: from,
          rule: rule,
          done: 0,
          count: count,
          received: 0,
          bytes: bytes,
        );
        notifyListeners();
      case SyncProgress():
        _receiving = IncomingProgress(
          sender: event.from,
          rule: event.rule,
          done: event.done,
          count: event.count,
          received: event.received,
          bytes: event.bytes,
        );
        notifyListeners();
      case SyncBatchFinished():
        _receiving = null;
        _finished(event);
        notifyListeners();
      case SyncFolderUnusable(:final rule, :final from):
        _unusable.add((from.id, rule));
        notifyListeners();
    }
  }

  /// One action for a batch, and only for one that saved something.
  void _finished(SyncBatchFinished event) {
    if (event.nothingSaved) return;
    final row = _stored((store, circle) {
      store.addSaved(
        circle,
        event.from.id,
        event.rule,
        event.names.length,
        _now(),
      );
      return store.incoming(circle, event.from.id, event.rule);
    });
    _record(event, row?.record.folder);
    final after = row?.after ?? AfterArrival.notify;
    if (after == AfterArrival.quiet) return;
    sink?.arrived(
      SyncArrival(
        from: event.from,
        rule: event.rule,
        folderName: row?.record.folder ?? syncFolderName(event.folder.path),
        directory: event.folder,
        names: List.unmodifiable(event.names),
        action: after == AfterArrival.open && canOpenFolder
            ? AfterArrival.open
            : AfterArrival.notify,
      ),
    );
  }

  /// Writes the batch into the history: what was written now, never what
  /// was in the book already. Whatever goes wrong with it, the batch is
  /// saved and told as it was.
  void _record(SyncBatchFinished event, String? folderName) {
    try {
      activity?.call()?.record(
        syncArrivalRecord(
          at: _now(),
          from: event.from,
          rule: event.rule,
          folderName: folderName ?? syncFolderName(event.folder.path),
          directory: event.folder,
          names: event.names,
        ),
      );
    } on Object {
      // The history is not what receiving is for.
    }
  }

  /// The receiver stopped listening (the app left the screen, the key
  /// changed): a batch that was arriving is over.
  void stoppedListening() {
    if (_receiving == null) return;
    _receiving = null;
    notifyListeners();
  }

  /// The database is gone (closed, or it failed elsewhere).
  void lostStore() {
    _store = null;
    notifyListeners();
  }
}
