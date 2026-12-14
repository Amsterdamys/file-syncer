/// What travels for auto-sync folders.
///
/// A device (the sender) has a rule: one of its folders is copied, by
/// itself, to other devices of its circle. Before anything of the folder
/// travels, each receiving device is asked once (`POST /sync/ask`) and
/// its user allows or declines there. Files then travel with the request
/// to send that exists already, marked with the rule ([kSyncKey] in
/// `POST /offer`); the receiver takes such a request without asking only
/// when the rule of that sender is allowed, and saves into the folder of
/// that rule. Each upload names its delivery ([kSyncFileHeader]); the
/// receiver writes down what it saved before it answers, so that a file
/// whose answer was lost is never saved twice.
///
/// All of it is added: a device from before knows none of these paths
/// (`404`), never says [kSyncKey], and must never be sent a request
/// marked with a rule: it would take it for one the user sent by hand.
library;

import 'dart:convert';
import 'dart:math';

import 'protocol.dart';

/// What a device says, in its announcement (as a TXT attribute with the
/// value [kCanSync]) and in its answer to "who is there?" (as `true`),
/// when it can be asked to receive a folder by itself. Also the JSON key
/// that marks a request to send, and a check for duplicates, with the
/// rule they belong to.
const String kSyncKey = 'sync';
const String kCanSync = '1';

/// First path segment of the routes of auto-sync: `POST /sync/ask`,
/// `POST /sync/<rule>/end`, `POST /sync/<rule>/known`.
const String kSyncSegment = 'sync';
const String kSyncAskSegment = 'ask';
const String kSyncEndSegment = 'end';
const String kSyncKnownSegment = 'known';

/// JSON keys of auto-sync.
const String kRuleKey = 'rule';
const String kScopeKey = 'scope';
const String kAgainKey = 'again';
const String kWiderKey = 'wider';
const String kIdsKey = 'ids';
const String kKnownKey = 'known';
const String kSavedAsKey = 'as';

/// The header of an upload of a request marked with a rule: the id of
/// this delivery ([isDeliveryId]), which the sender makes from what it
/// sends ([syncDeliveryId]) and the receiver keeps in its book.
const String kSyncFileHeader = 'x-sync-file';

/// States of a rule on the receiving device, beside [kStateAsking] and
/// [kStateDeclined]: its user allowed it; its user stopped receiving it;
/// the sender ended it.
const String kStateAllowed = 'allowed';
const String kStateStopped = 'stopped';
const String kStateEnded = 'ended';

/// The answer to a request to send, a check or a question to the book
/// that names a rule which is not allowed for that sender: nothing was
/// written and nothing was looked at. With why, under [kWhyKey]
/// ([SyncWhy]).
const String kStateUnapproved = 'unapproved';

/// The longest question, end or question to the book that is read.
const int kMaxSyncBytes = 64 * 1024;

/// The most deliveries one `POST /sync/<rule>/known` may ask about.
const int kMaxKnownIds = 500;

final RegExp _ruleId = RegExp(r'^[0-9a-f]{16}$');
final RegExp _deliveryId = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

/// Whether [value] is the id of a rule, as [newRuleId] makes them.
bool isRuleId(Object? value) => value is String && _ruleId.hasMatch(value);

/// A new id for a rule: 16 hex characters. A rule keeps it for its life;
/// another source folder is another rule with another id.
String newRuleId([Random? random]) => newDeviceId(random);

/// Whether [value] can be the id of a delivery: 1 to 64 of the
/// characters `A-Z a-z 0-9 _ -`. The receiver reads nothing from it.
bool isDeliveryId(Object? value) =>
    value is String && _deliveryId.hasMatch(value);

/// The id of the delivery of one file as it is now: of [rule], the
/// file's [path] inside the source folder (its parts joined with `/`),
/// its size and its time of change in ms. The same file sent again has
/// the same id; a file that changed has another. 64 hex characters, from
/// which nothing can be read.
String syncDeliveryId({
  required String rule,
  required String path,
  required int bytes,
  required int modified,
}) => sha256OfBytes(utf8.encode('$rule\n$path\n$bytes\n$modified'));

/// Whether [value] can be the name of a source folder as it travels: one
/// name, no path, not hidden, at most 255 characters. Whether it can be
/// a folder on the receiving device is for that device to say.
bool isSyncFolderName(Object? value) =>
    value is String &&
    value.isNotEmpty &&
    value.length <= 255 &&
    !value.startsWith('.') &&
    !value.contains('/') &&
    !value.contains(r'\') &&
    !value.contains('\u0000');

/// Which files of the source folder a permission covers.
enum SyncScope {
  /// The files that are added after the rule started for this device.
  fresh('new'),

  /// Those, and the files that were there before.
  all('all');

  const SyncScope(this.wire);

  /// The word that travels.
  final String wire;

  /// Whether a permission for this scope is one for [other] too.
  bool covers(SyncScope other) => this == all || other == fresh;

  static SyncScope? read(Object? value) => switch (value) {
    'new' => fresh,
    'all' => all,
    _ => null,
  };
}

/// How a rule of one sender stands on a receiving device. On the wire:
/// the value's name.
enum SyncState {
  /// The user is being asked.
  asking,

  /// The user allowed it ([SyncAnswer.scope] says for which files).
  allowed,

  /// The user said no. Asked again only with [SyncAsk.again].
  declined,

  /// The user allowed it once and then stopped receiving. Asked again
  /// only with [SyncAsk.again].
  stopped,

  /// The sender ended it. Never the answer to a question: a new question
  /// for such a rule is asked like a first one.
  ended;

  static SyncState? read(Object? value) =>
      value is String ? values.asNameMap()[value] : null;
}

/// How the question for the earlier files stands while new files are
/// allowed. On the wire: the value's name.
enum SyncWider {
  /// The user is being asked; new files go on meanwhile.
  asking,

  /// The user said no to the earlier files; new files stay allowed.
  declined;

  static SyncWider? read(Object? value) =>
      value is String ? values.asNameMap()[value] : null;
}

/// Why a rule is not allowed ([kStateUnapproved]). On the wire: the
/// value's name.
enum SyncWhy {
  /// Nobody was asked about this rule of this sender, or the device does
  /// not keep rules.
  never,

  /// The user is still being asked.
  asking,

  /// The user said no.
  declined,

  /// The user stopped receiving.
  stopped,

  /// The sender ended the rule.
  ended,

  /// The rule is allowed for new files only, and the request was for the
  /// earlier ones.
  scope;

  static SyncWhy read(Object? value) =>
      (value is String ? values.asNameMap()[value] : null) ?? never;
}

/// `POST /sync/ask`: may the folder [folder] of the device [from], rule
/// [rule], be copied to the device [to] by itself? [count] and [bytes]
/// say how much would come first (the earlier files for [SyncScope.all],
/// what waits already for [SyncScope.fresh]); they are only for the
/// question, and no name of a file travels with it.
class SyncAsk {
  const SyncAsk({
    required this.from,
    required this.to,
    required this.rule,
    required this.folder,
    required this.scope,
    required this.count,
    required this.bytes,
    this.again = false,
  });

  final Peer from;

  /// The id of the device that is asked.
  final String to;
  final String rule;

  /// The source folder's own name, for the question and for the folder
  /// the files are saved in.
  final String folder;
  final SyncScope scope;
  final int count;
  final int bytes;

  /// The sender's user asked once more, by hand, after a "no" or a stop:
  /// only then is the receiving user asked again.
  final bool again;

  Map<String, Object> toJson() => {
    kFromKey: from.toJson(),
    kToKey: to,
    kRuleKey: rule,
    kOfferFolderKey: folder,
    kScopeKey: scope.wire,
    kCountKey: count,
    kBytesKey: bytes,
    if (again) kAgainKey: true,
  };

  /// The question in [json], or `null` when it is none.
  static SyncAsk? fromJson(Object? json) {
    if (json is! Map) return null;
    final from = Peer.fromJson(json[kFromKey]);
    final to = json[kToKey];
    final rule = json[kRuleKey];
    final folder = json[kOfferFolderKey];
    final scope = SyncScope.read(json[kScopeKey]);
    final count = json[kCountKey];
    final bytes = json[kBytesKey];
    if (from == null || to is! String || to.isEmpty || to.length > 64) {
      return null;
    }
    if (!isRuleId(rule) || !isSyncFolderName(folder) || scope == null) {
      return null;
    }
    if (count is! int || count < 0 || bytes is! int || bytes < 0) return null;
    return SyncAsk(
      from: from,
      to: to,
      rule: rule as String,
      folder: folder as String,
      scope: scope,
      count: count,
      bytes: bytes,
      again: json[kAgainKey] == true,
    );
  }
}

/// The answer to a `POST /sync/ask`: how the rule stands now. The
/// receiver adds who answers ([kWhoKey]).
class SyncAnswer {
  const SyncAnswer(this.state, {this.scope, this.wider});

  final SyncState state;

  /// With [SyncState.allowed]: what is allowed.
  final SyncScope? scope;

  /// With [SyncState.allowed] for new files, after the earlier ones were
  /// asked for too: how that question stands. New files stay allowed
  /// whatever it says.
  final SyncWider? wider;

  Map<String, Object> toJson() => {
    kStateKey: state.name,
    if (scope case final scope?) kScopeKey: scope.wire,
    if (wider case final wider?) kWiderKey: wider.name,
  };

  /// The answer in [json], or `null` when it is none: another state, or
  /// "allowed" that does not say for what.
  static SyncAnswer? fromJson(Object? json) {
    if (json is! Map) return null;
    final state = SyncState.read(json[kStateKey]);
    if (state == null) return null;
    final scope = SyncScope.read(json[kScopeKey]);
    if (state == SyncState.allowed && scope == null) return null;
    return SyncAnswer(
      state,
      scope: scope,
      wider: SyncWider.read(json[kWiderKey]),
    );
  }
}

/// The answer [kStateUnapproved], with why.
class SyncRefusal {
  const SyncRefusal(this.why);

  final SyncWhy why;

  Map<String, Object> toJson() => {
    kStateKey: kStateUnapproved,
    kWhyKey: why.name,
  };

  /// The refusal in [json], or `null` when it is another answer.
  static SyncRefusal? fromJson(Object? json) {
    if (json is! Map || json[kStateKey] != kStateUnapproved) return null;
    return SyncRefusal(SyncWhy.read(json[kWhyKey]));
  }
}

String? _to(Object? value) =>
    value is String && value.isNotEmpty && value.length <= 64 ? value : null;

/// `POST /sync/<rule>/end`: the sender stopped the rule, or took this
/// device out of it.
class SyncEnd {
  const SyncEnd({required this.from, this.to});

  final Peer from;

  /// The id of the device it is meant for, when the sender says it.
  final String? to;

  Map<String, Object> toJson() => {
    kFromKey: from.toJson(),
    if (to case final to?) kToKey: to,
  };

  static SyncEnd? fromJson(Object? json) {
    if (json is! Map) return null;
    final from = Peer.fromJson(json[kFromKey]);
    if (from == null) return null;
    final to = json[kToKey];
    if (to != null && _to(to) == null) return null;
    return SyncEnd(from: from, to: to as String?);
  }
}

/// `POST /sync/<rule>/known`: which of these deliveries are in the
/// receiver's book? Asked before a file is sent again after a break.
class SyncKnownRequest {
  const SyncKnownRequest({required this.from, required this.ids, this.to});

  final Peer from;
  final String? to;
  final List<String> ids;

  Map<String, Object> toJson() => {
    kFromKey: from.toJson(),
    if (to case final to?) kToKey: to,
    kIdsKey: ids,
  };

  static SyncKnownRequest? fromJson(Object? json) {
    if (json is! Map) return null;
    final from = Peer.fromJson(json[kFromKey]);
    final ids = json[kIdsKey];
    final to = json[kToKey];
    if (from == null || ids is! List || ids.length > kMaxKnownIds) return null;
    if (to != null && _to(to) == null) return null;
    if (!ids.every(isDeliveryId)) return null;
    return SyncKnownRequest(
      from: from,
      to: to as String?,
      ids: List.unmodifiable(ids.cast<String>()),
    );
  }
}

/// The answer to a `POST /sync/<rule>/known` for an allowed rule: each
/// delivery that is in the book, with the path it was saved under inside
/// the rule's folder. One that is not named is not in the book.
class SyncKnownReply {
  const SyncKnownReply(this.known);

  /// Delivery id → the path it was saved under.
  final Map<String, String> known;

  Map<String, Object> toJson() => {
    kStateKey: kStateAllowed,
    kKnownKey: [
      for (final MapEntry(:key, :value) in known.entries)
        {kIdKey: key, kSavedAsKey: value},
    ],
  };

  static SyncKnownReply? fromJson(Object? json) {
    if (json is! Map || json[kStateKey] != kStateAllowed) return null;
    final list = json[kKnownKey];
    if (list is! List) return null;
    final known = <String, String>{};
    for (final entry in list) {
      if (entry is! Map) return null;
      final id = entry[kIdKey];
      final savedAs = entry[kSavedAsKey];
      if (!isDeliveryId(id) || savedAs is! String || savedAs.isEmpty) {
        return null;
      }
      known[id as String] = savedAs;
    }
    return SyncKnownReply(Map.unmodifiable(known));
  }
}
