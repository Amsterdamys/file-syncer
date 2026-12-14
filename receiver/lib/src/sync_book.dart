import 'package:screensync_protocol/protocol.dart';

/// Whether an arriving question is one to show to the user.
enum SyncPrompt {
  /// Nothing changed: the user is not asked, and nothing is to show.
  none,

  /// A new question: show it.
  fresh,

  /// The question that is open says something else now (how many files,
  /// which scope): show it as it is now, without asking anew.
  changed,
}

/// How one rule of one sending device stands on this device: what the
/// user was asked, what they answered, and where its files go.
///
/// It never changes; each step gives a new one. The steps are here, and
/// not in the app, so that every device answers a question the same way:
/// [asked] for a question that arrives, [answered] for the user's answer,
/// [stoppedHere] and [endedBySender] for the two ends.
class SyncRecord {
  const SyncRecord({
    required this.sender,
    required this.rule,
    required this.folder,
    required this.state,
    required this.askedScope,
    this.scope,
    this.wider,
    this.count = 0,
    this.bytes = 0,
    this.destination,
  });

  /// The sending device, as it named itself in its last question.
  final Peer sender;
  final String rule;

  /// The source folder's own name.
  final String folder;
  final SyncState state;

  /// What is allowed; `null` unless [state] is [SyncState.allowed].
  final SyncScope? scope;

  /// How the question for the earlier files stands, when it was asked
  /// while new files were allowed; else `null`.
  final SyncWider? wider;

  /// What the last question asked for, and how much it said would come.
  final SyncScope askedScope;
  final int count;
  final int bytes;

  /// The folder the rule's files are saved in, as a path; `null` while
  /// nobody chose one: the receiver then saves into the folder named
  /// [folder] inside the receiving folder.
  final String? destination;

  /// Whether the user has a question to answer.
  bool get isAsking => state == SyncState.asking || wider == SyncWider.asking;

  /// What the sender is told.
  SyncAnswer get answer => SyncAnswer(
    state,
    scope: state == SyncState.allowed ? scope : null,
    wider: state == SyncState.allowed ? wider : null,
  );

  /// Why files of the scope [wanted] may not come; `null` when they may.
  SyncWhy? refusal(SyncScope wanted) => switch (state) {
    SyncState.asking => SyncWhy.asking,
    SyncState.declined => SyncWhy.declined,
    SyncState.stopped => SyncWhy.stopped,
    SyncState.ended => SyncWhy.ended,
    SyncState.allowed =>
      (scope ?? SyncScope.fresh).covers(wanted) ? null : SyncWhy.scope,
  };

  SyncRecord _with({
    Peer? sender,
    String? folder,
    SyncState? state,
    SyncScope? Function()? scope,
    SyncWider? Function()? wider,
    SyncScope? askedScope,
    int? count,
    int? bytes,
    String? Function()? destination,
  }) => SyncRecord(
    sender: sender ?? this.sender,
    rule: rule,
    folder: folder ?? this.folder,
    state: state ?? this.state,
    scope: scope == null ? this.scope : scope(),
    wider: wider == null ? this.wider : wider(),
    askedScope: askedScope ?? this.askedScope,
    count: count ?? this.count,
    bytes: bytes ?? this.bytes,
    destination: destination == null ? this.destination : destination(),
  );

  bool _saysWhat(SyncAsk ask) =>
      askedScope == ask.scope &&
      count == ask.count &&
      bytes == ask.bytes &&
      folder == ask.folder &&
      sender == ask.from;

  /// The record after the question [ask] arrived, where [now] is what
  /// was known of that rule of that sender (`null`: nothing), and whether
  /// the user is to be asked.
  ///
  /// Asking again changes nothing and never asks the user again. After a
  /// "no" or a stop the user is asked again only when the sender's user
  /// asked by hand ([SyncAsk.again]). A question for the earlier files
  /// while new files are allowed leaves those allowed.
  static (SyncRecord, SyncPrompt) asked(SyncRecord? now, SyncAsk ask) {
    SyncRecord first() => SyncRecord(
      sender: ask.from,
      rule: ask.rule,
      folder: ask.folder,
      state: SyncState.asking,
      askedScope: ask.scope,
      count: ask.count,
      bytes: ask.bytes,
    );
    if (now == null) return (first(), SyncPrompt.fresh);
    SyncRecord updated() => now._with(
      sender: ask.from,
      folder: ask.folder,
      askedScope: ask.scope,
      count: ask.count,
      bytes: ask.bytes,
    );
    switch (now.state) {
      case SyncState.ended:
        return (first(), SyncPrompt.fresh);
      case SyncState.asking:
        return now._saysWhat(ask)
            ? (now, SyncPrompt.none)
            : (updated(), SyncPrompt.changed);
      case SyncState.declined || SyncState.stopped:
        return ask.again ? (first(), SyncPrompt.fresh) : (now, SyncPrompt.none);
      case SyncState.allowed:
        if ((now.scope ?? SyncScope.fresh).covers(ask.scope)) {
          return (now, SyncPrompt.none);
        }
        switch (now.wider) {
          case null:
            return (
              updated()._with(wider: () => SyncWider.asking),
              SyncPrompt.fresh,
            );
          case SyncWider.asking:
            return now._saysWhat(ask)
                ? (now, SyncPrompt.none)
                : (updated(), SyncPrompt.changed);
          case SyncWider.declined:
            return ask.again
                ? (
                    updated()._with(wider: () => SyncWider.asking),
                    SyncPrompt.fresh,
                  )
                : (now, SyncPrompt.none);
        }
    }
  }

  /// The record after the user answered the open question: [allow] or
  /// not, and, with a yes, the folder they chose ([destination], a
  /// path); without one the folder stays as it was. Saying no to the
  /// earlier files leaves new files allowed. With no open question,
  /// nothing changes.
  SyncRecord answered(bool allow, {String? destination}) {
    if (state == SyncState.asking) {
      return allow
          ? _with(
              state: SyncState.allowed,
              scope: () => askedScope,
              wider: () => null,
              destination: destination == null ? null : () => destination,
            )
          : _with(state: SyncState.declined, scope: () => null);
    }
    if (state == SyncState.allowed && wider == SyncWider.asking) {
      return allow
          ? _with(scope: () => SyncScope.all, wider: () => null)
          : _with(wider: () => SyncWider.declined);
    }
    return this;
  }

  /// The record after the user of this device stopped receiving the
  /// rule: nothing of it is allowed any more. What was saved stays.
  SyncRecord stoppedHere() =>
      _with(state: SyncState.stopped, scope: () => null, wider: () => null);

  /// The record after the sender ended the rule. A rule the user said no
  /// to, or stopped, stays that: the sender's end must not make a later
  /// question pass for a first one.
  SyncRecord endedBySender() =>
      state == SyncState.asking || state == SyncState.allowed
      ? _with(state: SyncState.ended, scope: () => null, wider: () => null)
      : this;

  /// The record with another folder to save into: for what is saved from
  /// now on. What was saved stays where it is.
  SyncRecord movedTo(String destination) =>
      _with(destination: () => destination);
}

/// What a receiver must be able to remember about auto-sync, for good:
/// across starts of the app. The app keeps it in its database; a test
/// keeps it in memory ([MemorySyncBook]).
///
/// Each method answers at once. [save] and [deliver] must have written
/// to the disk when they return: the receiver answers the sender only
/// after them. One that cannot write throws, and the receiver then says
/// that it failed.
abstract interface class SyncBook {
  /// How the rule [rule] of the device with the id [sender] stands;
  /// `null` when nobody ever asked about it.
  SyncRecord? rule(String sender, String rule);

  /// Writes [record] down, in the place of what was known of its rule of
  /// its sender.
  void save(SyncRecord record);

  /// The path, inside the rule's folder, that the delivery [delivery] of
  /// that rule was saved under; `null` when no such delivery was saved.
  /// It stays known when the user has deleted or moved the file since.
  String? delivered(String sender, String rule, String delivery);

  /// Writes down that the delivery [delivery] is saved, whole, under
  /// [savedAs] inside the folder [destination] (a path).
  void deliver(
    String sender,
    String rule,
    String delivery,
    String savedAs, {
    required String destination,
  });
}

/// A [SyncBook] that lasts as long as it does: for tests.
class MemorySyncBook implements SyncBook {
  final Map<(String, String), SyncRecord> _rules = {};
  final Map<(String, String, String), String> _delivered = {};

  /// The whole paths of what was saved, in the order of saving.
  final List<String> savedPaths = [];

  @override
  SyncRecord? rule(String sender, String rule) => _rules[(sender, rule)];

  @override
  void save(SyncRecord record) =>
      _rules[(record.sender.id, record.rule)] = record;

  @override
  String? delivered(String sender, String rule, String delivery) =>
      _delivered[(sender, rule, delivery)];

  @override
  void deliver(
    String sender,
    String rule,
    String delivery,
    String savedAs, {
    required String destination,
  }) {
    _delivered[(sender, rule, delivery)] = savedAs;
    savedPaths.add('$destination/$savedAs');
  }

  /// The user answers the open question of that rule.
  void answer(String sender, String rule, bool allow, {String? destination}) {
    final record = _rules[(sender, rule)];
    if (record != null) {
      save(record.answered(allow, destination: destination));
    }
  }

  /// The user stops receiving that rule.
  void stop(String sender, String rule) {
    final record = _rules[(sender, rule)];
    if (record != null) save(record.stoppedHere());
  }
}
