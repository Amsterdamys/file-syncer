/// What travels for the check for duplicates before files are sent.
///
/// A sender asks a device of its circle which of the files it is about to
/// send are there already, in two steps: first by path and exact size
/// (`POST /check`), then, only for the files that have both, by the
/// SHA-256 of all their bytes (`POST /check/same`). What the user then
/// confirms travels as a plan in the request to send ([OfferPlan]). A
/// file that is there and that the user wants once more is uploaded like
/// any other and marked as a copy in the request's list
/// ([OfferFile.copy]); the receiver saves it under the next free name.
///
/// All of it is new since the version after 2.1.2 and additive: a device
/// from before knows none of these paths (it answers `404`) and never
/// says [kChecksKey], and it is sent to exactly as before.
library;

import 'dart:math';

import 'protocol.dart';

/// The rule a check belongs to and who asks, as they stand in [json]:
/// both or neither. `null` when one is there without the other, or is
/// not what it should be.
({String? sync, Peer? from})? _ruleOf(Map<Object?, Object?> json) {
  final sync = json[kSyncKey];
  if (sync == null) return (sync: null, from: null);
  final from = Peer.fromJson(json[kFromKey]);
  if (!isRuleId(sync) || from == null) return null;
  return (sync: sync as String, from: from);
}

/// What a device says, in its announcement (as a TXT attribute with the
/// value [kCanCheck]) and in its answer to "who is there?" (as `true`),
/// when it answers the check for duplicates. A device that says nothing
/// cannot be asked.
const String kChecksKey = 'check';
const String kCanCheck = '1';

/// `POST /check`: which of these files are there? And the first segment
/// of the two other paths of the check.
const String kCheckSegment = 'check';

/// `POST /check/same`: are these files the same as mine?
const String kSameSegment = 'same';

/// The longest body of a request of the check that is read, and the
/// longest answer to one.
const int kMaxCheckBytes = 256 * 1024;

/// The most files one `POST /check` may ask about: a longer list is sent
/// in several requests.
const int kMaxCheckItems = 500;

/// The most files one `POST /check/same` may compare.
const int kMaxSameItems = 100;

/// JSON keys of the check.
const String kItemsKey = 'items';
const String kIndexKey = 'i';
const String kIsKey = 'is';
const String kWhyKey = 'why';
const String kDigestKey = 'sha256';
const String kPlaceKey = 'place';
const String kCopyNameKey = 'copy';

/// JSON key of the confirmed plan in a request to send, and its keys.
const String kPlanKey = 'plan';
const String kSkippedKey = 'skipped';
const String kSkippedBytesKey = 'skippedBytes';
const String kCopiesKey = 'copies';
const String kCopyBytesKey = 'copyBytes';

/// The header of the answer `200 saved` to an upload: the name the file
/// was saved under, with the folder it lies in, from the receiving
/// folder down, as one URL component (`Trip%2FCoast%20(2).mov`). A
/// device from before sends none, and one from before passes it by.
const String kSavedAsHeader = 'x-saved-as';

/// The plan of a request was made for another receiving folder than the
/// device has now: nothing was done, the sender checks again.
const String kStateStale = 'stale';

final RegExp _digest = RegExp(r'^[0-9a-f]{64}$');
final RegExp _checkId = RegExp(r'^[0-9a-f]{16}$');

/// Whether [value] is a SHA-256 as it travels: 64 lowercase hex
/// characters.
bool isDigest(Object? value) => value is String && _digest.hasMatch(value);

/// Whether [value] is the id of a check, as [newCheckId] makes them.
bool isCheckId(Object? value) => value is String && _checkId.hasMatch(value);

/// A new id for a check: 16 hex characters.
String newCheckId([Random? random]) => newDeviceId(random);

/// One file a sender asks about: its place in what is being sent
/// ([index], stable for the whole check), the name it would be saved
/// under, its exact size and the folder it lies in.
class CheckItem {
  const CheckItem(this.index, this.name, this.bytes, {this.folder});

  final int index;
  final String name;
  final int bytes;
  final String? folder;

  Map<String, Object> toJson() => {
    kIndexKey: index,
    kNameKey: name,
    kBytesKey: bytes,
    if (folder case final folder?) kOfferFolderKey: folder,
  };

  /// The fields of one entry, or `null` when it is no item.
  static (int, String, int, String?)? _read(Object? entry) {
    if (entry is! Map) return null;
    final index = entry[kIndexKey];
    final name = entry[kNameKey];
    final bytes = entry[kBytesKey];
    final folder = entry[kOfferFolderKey];
    if (index is! int || index < 0) return null;
    if (name is! String || name.isEmpty || name.length > OfferFile.maxName) {
      return null;
    }
    if (bytes is! int || bytes < 0) return null;
    if (folder != null &&
        (folder is! String ||
            folder.isEmpty ||
            folder.length > OfferFile.maxFolder)) {
      return null;
    }
    return (index, name, bytes, folder as String?);
  }

  /// The items in [json]; `null` when it is no list of items, holds more
  /// than [most], or names a place twice. Whether a name or a folder can
  /// be one on the receiving device is for that device to say, item by
  /// item.
  static List<CheckItem>? listFrom(Object? json, {int most = kMaxCheckItems}) {
    if (json is! List || json.length > most) return null;
    final items = <CheckItem>[];
    final seen = <int>{};
    for (final entry in json) {
      final read = _read(entry);
      if (read == null || !seen.add(read.$1)) return null;
      items.add(CheckItem(read.$1, read.$2, read.$3, folder: read.$4));
    }
    return items;
  }
}

/// `POST /check`: the files, and the id of the check they belong to
/// ([check]), by which the sender ends the work it caused
/// (`POST /check/<id>/done`).
class PresenceRequest {
  const PresenceRequest(this.check, this.items, {this.sync, this.from});

  final String check;
  final List<CheckItem> items;

  /// The rule of auto-sync the check is for, and the device that asks:
  /// the files are then looked for in the folder of that rule, and only
  /// when it is allowed for that device. Both or neither.
  final String? sync;
  final Peer? from;

  Map<String, Object> toJson() => {
    kCheckSegment: check,
    kItemsKey: [for (final item in items) item.toJson()],
    if (sync case final sync?) kSyncKey: sync,
    if (from case final from?) kFromKey: from.toJson(),
  };

  static PresenceRequest? fromJson(Object? json) {
    if (json is! Map) return null;
    final check = json[kCheckSegment];
    final items = CheckItem.listFrom(json[kItemsKey]);
    final rule = _ruleOf(json);
    if (!isCheckId(check) || items == null || rule == null) return null;
    return PresenceRequest(
      check as String,
      items,
      sync: rule.sync,
      from: rule.from,
    );
  }
}

/// What a device finds where a file would be saved.
enum Presence {
  /// Nothing has that name there: the file is new.
  absent,

  /// A file of that name with another size: another version.
  size,

  /// A file of that name and exactly that size: its contents decide.
  same,

  /// It cannot tell ([CheckWhy]).
  unknown;

  static Presence read(Object? value) => switch (value) {
    'absent' => absent,
    'size' => size,
    'same' => same,
    _ => unknown,
  };
}

/// Why a device cannot tell whether a file is there. Coarse on purpose:
/// it says nothing of what else is in the folder.
enum CheckWhy {
  /// The place cannot be read.
  access,

  /// The name or the folder cannot be one there, or a link stands in
  /// the way: links are never followed.
  path,

  /// A folder stands where the file would be, or a file where a folder.
  conflict,

  /// The file changed while it was read, or is still being written.
  unstable,

  /// Too much is being compared for this sender already: ask again.
  busy;

  static CheckWhy? read(Object? value) =>
      value is String ? values.asNameMap()[value] : null;
}

/// The answer about one file of a `POST /check`.
class PresenceAnswer {
  const PresenceAnswer(this.index, this.presence, {this.why, this.copyName});

  final int index;
  final Presence presence;

  /// With [Presence.unknown]: why, when the device said.
  final CheckWhy? why;

  /// With [Presence.same]: the name a copy made beside the file would
  /// get now. Only an example: the name is chosen when the copy is made.
  final String? copyName;

  Map<String, Object> toJson() => {
    kIndexKey: index,
    kIsKey: presence.name,
    if (why case final why?) kWhyKey: why.name,
    if (copyName case final copyName?) kCopyNameKey: copyName,
  };
}

String? _name(Object? value) =>
    value is String && value.isNotEmpty && value.length <= OfferFile.maxName
    ? value
    : null;

/// The entries of an answer's list, each with its place; `null` when it
/// is no such list.
List<(int, Map<Object?, Object?>)>? _answers(Object? json) {
  if (json is! List) return null;
  final answers = <(int, Map<Object?, Object?>)>[];
  for (final entry in json) {
    if (entry is! Map) return null;
    final index = entry[kIndexKey];
    if (index is! int || index < 0) return null;
    answers.add((index, entry));
  }
  return answers;
}

/// The answer to a `POST /check`: [place] names the receiving folder the
/// files were looked for in, as a token that changes when that folder
/// does; the same token must come back with every later step.
class PresenceReply {
  const PresenceReply(this.place, this.items);

  final String place;
  final List<PresenceAnswer> items;

  Map<String, Object> toJson() => {
    kPlaceKey: place,
    kItemsKey: [for (final item in items) item.toJson()],
  };

  static PresenceReply? fromJson(Object? json) {
    if (json is! Map) return null;
    final place = json[kPlaceKey];
    final answers = _answers(json[kItemsKey]);
    if (place is! String || place.isEmpty || answers == null) return null;
    return PresenceReply(place, [
      for (final (index, entry) in answers)
        PresenceAnswer(
          index,
          Presence.read(entry[kIsKey]),
          why: CheckWhy.read(entry[kWhyKey]),
          copyName: _name(entry[kCopyNameKey]),
        ),
    ]);
  }
}

/// One file whose contents are compared: a [CheckItem] with the SHA-256
/// of the sender's file.
class SameItem extends CheckItem {
  const SameItem(
    super.index,
    super.name,
    super.bytes,
    this.sha256, {
    super.folder,
  });

  final String sha256;

  @override
  Map<String, Object> toJson() => {...super.toJson(), kDigestKey: sha256};

  /// The items in [json]; `null` when it is no list of them, one has no
  /// digest, or there are more than [most].
  static List<SameItem>? listFrom(Object? json, {int most = kMaxSameItems}) {
    if (json is! List || json.length > most) return null;
    final items = <SameItem>[];
    final seen = <int>{};
    for (final entry in json) {
      final read = CheckItem._read(entry);
      if (read == null || !seen.add(read.$1)) return null;
      final digest = (entry as Map)[kDigestKey];
      if (!isDigest(digest)) return null;
      items.add(
        SameItem(read.$1, read.$2, read.$3, digest as String, folder: read.$4),
      );
    }
    return items;
  }
}

/// `POST /check/same`: the files to compare, and the check they belong
/// to.
class SameRequest {
  const SameRequest(this.check, this.items, {this.sync, this.from});

  final String check;
  final List<SameItem> items;

  /// The rule of auto-sync the check is for, and the device that asks:
  /// the files are then looked for in the folder of that rule, and only
  /// when it is allowed for that device. Both or neither.
  final String? sync;
  final Peer? from;

  Map<String, Object> toJson() => {
    kCheckSegment: check,
    kItemsKey: [for (final item in items) item.toJson()],
    if (sync case final sync?) kSyncKey: sync,
    if (from case final from?) kFromKey: from.toJson(),
  };

  static SameRequest? fromJson(Object? json) {
    if (json is! Map) return null;
    final check = json[kCheckSegment];
    final items = SameItem.listFrom(json[kItemsKey]);
    final rule = _ruleOf(json);
    if (!isCheckId(check) || items == null || rule == null) return null;
    return SameRequest(
      check as String,
      items,
      sync: rule.sync,
      from: rule.from,
    );
  }
}

/// How a file on the device compares with the sender's.
enum Sameness {
  /// Same path, name, size and SHA-256: it is there.
  match,

  /// Another size or another digest: another version.
  differs,

  /// Nothing has that name there any more.
  absent,

  /// It is still being read: ask again with the same request.
  wait,

  /// It cannot tell ([CheckWhy]).
  unknown;

  static Sameness read(Object? value) => switch (value) {
    'match' => match,
    'differs' => differs,
    'absent' => absent,
    'wait' => wait,
    _ => unknown,
  };
}

/// The answer about one file of a `POST /check/same`.
class SameAnswer {
  const SameAnswer(this.index, this.sameness, {this.why, this.copyName});

  final int index;
  final Sameness sameness;
  final CheckWhy? why;

  /// With [Sameness.match]: as [PresenceAnswer.copyName].
  final String? copyName;

  Map<String, Object> toJson() => {
    kIndexKey: index,
    kIsKey: sameness.name,
    if (why case final why?) kWhyKey: why.name,
    if (copyName case final copyName?) kCopyNameKey: copyName,
  };
}

/// The answer to a `POST /check/same`.
class SameReply {
  const SameReply(this.place, this.items);

  final String place;
  final List<SameAnswer> items;

  Map<String, Object> toJson() => {
    kPlaceKey: place,
    kItemsKey: [for (final item in items) item.toJson()],
  };

  static SameReply? fromJson(Object? json) {
    if (json is! Map) return null;
    final place = json[kPlaceKey];
    final answers = _answers(json[kItemsKey]);
    if (place is! String || place.isEmpty || answers == null) return null;
    return SameReply(place, [
      for (final (index, entry) in answers)
        SameAnswer(
          index,
          Sameness.read(entry[kIsKey]),
          why: CheckWhy.read(entry[kWhyKey]),
          copyName: _name(entry[kCopyNameKey]),
        ),
    ]);
  }
}

/// What the sender's user confirmed after a check, as it travels in a
/// request to send ([kPlanKey]). The request's own `count`, `bytes` and
/// `files` are the files that are uploaded, as ever; the plan adds how
/// many of them are copies of files that are there, sent once more
/// because the user asked for it ([copies], each marked in the list with
/// [OfferFile.copy]), and how many files are left out because they are
/// there ([skipped]).
///
/// A request with a plan was checked: its folders are saved into the
/// folders of those names that are there, where a request without one
/// gets a new folder.
class OfferPlan {
  const OfferPlan({
    required this.place,
    this.skipped = 0,
    this.skippedBytes = 0,
    this.copies = 0,
    this.copyBytes = 0,
  });

  /// The receiving folder the check looked in ([PresenceReply.place]).
  final String place;

  final int skipped;
  final int skippedBytes;
  final int copies;
  final int copyBytes;

  Map<String, Object> toJson() => {
    kPlaceKey: place,
    if (skipped > 0) kSkippedKey: skipped,
    if (skippedBytes > 0) kSkippedBytesKey: skippedBytes,
    if (copies > 0) kCopiesKey: copies,
    if (copyBytes > 0) kCopyBytesKey: copyBytes,
  };

  /// The plan in [json]; `null` when there is none, or it is none.
  static OfferPlan? fromJson(Object? json) {
    if (json is! Map) return null;
    final place = json[kPlaceKey];
    if (place is! String || place.isEmpty || place.length > 64) return null;
    int? count(String key) {
      final value = json[key];
      if (value == null) return 0;
      return value is int && value >= 0 ? value : null;
    }

    final skipped = count(kSkippedKey);
    final skippedBytes = count(kSkippedBytesKey);
    final copies = count(kCopiesKey);
    final copyBytes = count(kCopyBytesKey);
    if (skipped == null ||
        skippedBytes == null ||
        copies == null ||
        copyBytes == null) {
      return null;
    }
    return OfferPlan(
      place: place,
      skipped: skipped,
      skippedBytes: skippedBytes,
      copies: copies,
      copyBytes: copyBytes,
    );
  }
}
