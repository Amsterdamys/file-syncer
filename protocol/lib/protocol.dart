/// Values every device running File Syncer must agree on.
library;

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

export 'certificate.dart';
export 'check.dart';
export 'circle.dart';
export 'digest.dart';
export 'join.dart';
export 'link.dart';
export 'rest.dart';
export 'seal.dart' hide chachaHash, sealWithShortNonce;
export 'sync.dart';

/// TCP port the receiver listens on.
const int kPort = 8765;

/// Bonjour service type the receiver registers and the app browses for.
const String kServiceType = '_screensync._tcp';

/// Bonjour instance name the receiver registers.
const String kServiceName = 'screensync';

/// First path segment of an upload: `PUT /upload/<filename>`.
const String kUploadSegment = 'upload';

/// Request header with the file's modified time, in ms since epoch.
const String kTakenAtHeader = 'x-taken-at';

/// Body of the receiver's 200 reply, sent only once the file is on disk.
const String kSavedBody = 'saved';

/// First path segment of a request to send: `POST /offer`, `GET /offer/<id>`.
const String kOfferSegment = 'offer';

/// Last path segment that ends a request: `POST /offer/<id>/done`.
const String kDoneSegment = 'done';

/// Upload header naming the accepted request the file belongs to.
const String kOfferHeader = 'x-offer';

/// JSON keys of a request (`count`, `bytes`) and of its answers (`id`,
/// `state`). `id` is also the key of a device's id inside a [Peer].
const String kCountKey = 'count';
const String kBytesKey = 'bytes';
const String kIdKey = 'id';
const String kStateKey = 'state';

/// The receiver said yes: files may be uploaded with this request's id.
const String kStateAccepted = 'accepted';

/// The receiver is asking its user; check again.
const String kStateAsking = 'asking';

/// The receiver's user said no.
const String kStateDeclined = 'declined';

/// The receiver can't save files right now (its folder is unusable).
const String kStateUnavailable = 'unavailable';

/// The request is over or was never known.
const String kStateGone = 'gone';

/// Body of the 409 reply to an upload outside an accepted request.
const String kNoOfferBody = 'no offer';

/// What a request is about. On the wire: the value's name.
enum OfferKind {
  /// Files the user picked; nothing on the receiver is replaced.
  files,

  /// A text typed by the user. It travels as one upload named like a
  /// `.txt` file, and the receiver shows it instead of saving it.
  text,
}

/// More JSON keys of a request: what kind it is ([OfferKind]), who asks
/// (a [Peer]) and which device it is meant for (that device's id).
const String kKindKey = 'kind';
const String kFromKey = 'from';
const String kToKey = 'to';

/// JSON key of every answer: the answering device, as a [Peer].
const String kWhoKey = 'who';

/// Path segment of the question "who is there?" (`GET /who`), for finding
/// a device on a network that does not carry its announcement. The answer
/// is what the device announces: itself under [kWhoKey], the version, the
/// tag of its circle, and whether **Add another device** is open. It carries no
/// bearer, as the steps of adding do not: who asks may not know the key
/// yet.
const String kWhoSegment = 'who';

/// The receiver is asking about, or receiving, another sender's request.
const String kStateBusy = 'busy';

/// The request names a different device than the one that got it.
const String kStateOther = 'other';

/// JSON key of a device's name, and the name of the Bonjour TXT attribute
/// that carries it (encoded with [encodeName]).
const String kNameKey = 'name';

/// The most characters a device's name may have.
const int kMaxNameLength = 30;

/// A device running File Syncer: [id] tells devices apart and never
/// changes, [name] is what people see and may change.
class Peer {
  const Peer({required this.id, required this.name});

  final String id;
  final String name;

  Map<String, String> toJson() => {kIdKey: id, kNameKey: name};

  /// The peer in [json], or `null` when it isn't a map with a usable id and
  /// name.
  static Peer? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json[kIdKey];
    final name = json[kNameKey];
    if (id is! String || id.isEmpty || id.length > 64) return null;
    if (name is! String || name.isEmpty || name.length > 200) return null;
    return Peer(id: id, name: name);
  }

  @override
  bool operator ==(Object other) =>
      other is Peer && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);

  @override
  String toString() => 'Peer($id, $name)';
}

/// A new device id: 16 lowercase hex characters.
/// Whether [id] is an id a device gave itself with [newDeviceId]. Anything
/// else announcing the service (the app before devices had names, a name
/// the network changed) is not a device to send to.
bool isDeviceId(String id) => _deviceId.hasMatch(id);

final RegExp _deviceId = RegExp(r'^[0-9a-f]{16}$');

String newDeviceId([Random? random]) {
  final r = random ?? Random.secure();
  return [
    for (var i = 0; i < 8; i++)
      r.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

/// [raw] as a device name: trimmed, every run of whitespace turned into one
/// space, cut to [kMaxNameLength] characters. A blank name gives [fallback].
String cleanName(String raw, {required String fallback}) {
  final collapsed = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  final cut = String.fromCharCodes(collapsed.runes.take(kMaxNameLength)).trim();
  return cut.isEmpty ? fallback : cut;
}

/// [name] in plain ASCII, for the Bonjour announcement. An announcement's
/// attribute holds at most 255 bytes, so a name whose encoding is longer
/// than 200 characters is cut until it fits.
String encodeName(String name) {
  var runes = name.runes.toList();
  var encoded = Uri.encodeComponent(name);
  while (encoded.length > 200 && runes.isNotEmpty) {
    runes = runes.sublist(0, runes.length - 1);
    encoded = Uri.encodeComponent(String.fromCharCodes(runes));
  }
  return encoded;
}

/// The name in an announcement's [attribute]; `null` when it is missing,
/// blank or not what [encodeName] writes.
String? decodeName(String? attribute) {
  if (attribute == null || attribute.isEmpty) return null;
  try {
    final name = Uri.decodeComponent(attribute).trim();
    return name.isEmpty ? null : name;
  } on ArgumentError {
    return null;
  } on FormatException {
    return null;
  }
}

/// JSON key of the files of a request: a list, in the order in which
/// they will be sent, of each file's name ([kNameKey]) and size
/// ([kBytesKey]). A device that knows nothing of it ignores it.
const String kFilesKey = 'files';

/// JSON key, in the answer to a request, of how many files of one request
/// the receiver takes at the same time. An answer without it means one.
const String kAtOnceKey = 'atOnce';

/// How many files of one request travel at the same time, at most.
const int kUploadsAtOnce = 3;

/// Upload header with the file's place in the list of its request,
/// counted from 0.
const String kFileHeader = 'x-file';

/// The header of an upload that belongs to a folder the user sent: the
/// folder the file lies in, from the sent folder's own name down, its
/// parts joined with `/` and written as one URL component
/// (`Trip%2Fday%201`). Since 2.1.2. A receiver that does not know it saves
/// the file beside the others; one that does, saves it in that folder
/// inside its receiving folder.
const String kFolderHeader = 'x-folder';

/// The deepest folder that is taken, counted in parts.
const int kMaxFolderDepth = 24;

/// The longest request to send that is read, in bytes. (Before requests
/// listed their files it was 4096: a device from then answers a longer
/// one with "400".)
const int kMaxOfferBytes = 256 * 1024;

/// JSON key, in one file of a request's list ([kFilesKey]), of the folder
/// the file lies in when it was sent with a folder: from the sent
/// folder's own name down, its parts joined with `/` (`Trip/Day 1`), as
/// the upload says it in [kFolderHeader]. Since the version after 2.1.2,
/// for the question to show the folders before anything is saved. A file
/// that lies in no folder has no such key, and a device from before
/// reads the name and the size and passes this by.
const String kOfferFolderKey = 'folder';

/// JSON key, in one file of a request's list, that says the file is a
/// copy the user asked for of one that is there (`true`): see
/// [OfferFile.copy].
const String kOfferCopyKey = 'copy';

/// What a device says, in its announcement (as a TXT attribute with the
/// value [kKeepsFolders]) and in its answer to "who is there?" (as
/// `true`), when it saves a file that comes with [kFolderHeader] in that
/// folder. Since the version after 2.1.2. A device that says nothing may
/// keep folders (2.1.2 does) or not (older ones): it is not known. A
/// device from before passes the key by.
const String kFoldersKey = 'folders';
const String kKeepsFolders = '1';

/// What a device says it is, in its announcement (as a TXT attribute)
/// and in its answer to "who is there?": one of the names of
/// [DeviceType], as [DeviceType.wire] writes it. Since the version after
/// 2.1.2, for the picture the other devices show it with. A device from
/// before passes the key by, and says nothing itself: it is shown with
/// the picture of a device whose type is not known.
const String kTypeKey = 'type';

/// The kind of device a device is, as its user set it there (a phone, a
/// tablet, a computer): only for the picture the user's other devices
/// show it with. Nothing else depends on it.
enum DeviceType {
  phone,
  tablet,
  pc,

  /// It said nothing, or something this version does not know. Never
  /// sent.
  unknown;

  /// What travels under [kTypeKey]; `null` for [unknown], which says
  /// nothing.
  String? get wire => this == unknown ? null : name;

  /// The type in [value], as it came from another device: one of the
  /// three that are sent, written exactly as [wire] writes it. Anything
  /// else is [unknown].
  static DeviceType read(Object? value) => switch (value) {
    'phone' => phone,
    'tablet' => tablet,
    'pc' => pc,
    _ => unknown,
  };
}

/// One file of a request, as its sender names it before it sends.
class OfferFile {
  const OfferFile(this.name, this.bytes, {this.folder, this.copy = false});

  /// The sender checked that a file with this path, size and contents is
  /// on the receiving device already, and its user chose to send it once
  /// more ([kOfferCopyKey]): it will be saved under the next free name
  /// beside that file. Only for the question to say so; a device from
  /// before passes it by.
  final bool copy;

  final String name;
  final int bytes;

  /// The folder it lies in, as the sender says it ([kOfferFolderKey]);
  /// `null` for a file that lies in none. Whether its parts can be folders
  /// on this device is for whoever shows or saves it to check.
  final String? folder;

  /// The longest name that is read.
  static const int maxName = 1024;

  /// The longest folder that is read; a longer one is no folder.
  static const int maxFolder = 4096;

  Map<String, Object> toJson() => {
    kNameKey: name,
    kBytesKey: bytes,
    if (folder case final folder?) kOfferFolderKey: folder,
    if (copy) kOfferCopyKey: true,
  };

  /// The files in [json] when it lists exactly [count] of them, each with
  /// a name and a size, whose sizes add up to [bytes]. Anything else is
  /// no list: empty. A folder that is no text, or too long, is left out,
  /// and its file stays; any other key of an entry is passed by.
  static List<OfferFile> listFrom(
    Object? json, {
    required int count,
    required int bytes,
  }) {
    if (json is! List || json.length != count) return const [];
    final files = <OfferFile>[];
    var sum = 0;
    for (final entry in json) {
      if (entry is! Map) return const [];
      final name = entry[kNameKey];
      final size = entry[kBytesKey];
      if (name is! String || name.isEmpty || name.length > maxName) {
        return const [];
      }
      if (size is! int || size < 0) return const [];
      sum += size;
      final folder = entry[kOfferFolderKey];
      files.add(
        OfferFile(
          name,
          size,
          folder:
              folder is String &&
                  folder.isNotEmpty &&
                  folder.length <= maxFolder
              ? folder
              : null,
          copy: entry[kOfferCopyKey] == true,
        ),
      );
    }
    return sum == bytes ? List.unmodifiable(files) : const [];
  }
}

/// The longest text that can be sent, in UTF-8 bytes. A text is shown to
/// the receiver's user, not saved, so it is kept in memory.
const int kMaxTextBytes = 1024 * 1024;

/// The Bonjour TXT attribute in which a device of version 1 says which
/// code it has, as [codeTag] writes it: by it a device of version 2 tells
/// the user's own devices that still have to be updated. Version 2 never
/// announces it.
const String kCodeKey = 'code';

final RegExp _sixDigits = RegExp(r'^[0-9]{6}$');

/// What the user typed, as a code: its six digits, whatever spaces were
/// around or between them. `null` when it isn't six digits.
String? cleanCode(String raw) {
  final digits = raw.replaceAll(RegExp(r'\s'), '');
  return _sixDigits.hasMatch(digits) ? digits : null;
}

/// A new code: six digits, any of them.
String newCode([Random? random]) =>
    (random ?? Random.secure()).nextInt(1000000).toString().padLeft(6, '0');

/// [code] as it is shown: "483 920".
String spacedCode(String code) =>
    code.length == 6 ? '${code.substring(0, 3)} ${code.substring(3)}' : code;

String _digest(String purpose, String secret, String code) =>
    '${sha256.convert(utf8.encode('$purpose\n$secret\n$code'))}';

/// What a device of version 1 with [code] announces under [kCodeKey].
/// [secret] is what every copy of one build shares; neither it nor the
/// code can be read from the tag.
String codeTag(String secret, String code) =>
    _digest('tag', secret, code).substring(0, 16);
