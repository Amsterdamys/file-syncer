/// Sharing by link: what the device that shares files and the page that
/// the link opens in somebody's browser must agree on. (The page has its
/// own copy of it, in `app/assets/link/page.html`.)
///
/// It has nothing to do with what travels between one person's own
/// devices: another port, another key, another server. A link is
/// `http://<address>:<port>/#<key>`, and a browser never sends what stands
/// after the `#`. So the device hands its page to whoever asks, and
/// everything else travels sealed with a key that only the link holds:
///
/// - `POST /open`, with the six digits, sealed with the link's key
///   ([sealWords], [kLinkAsk]). The answer, sealed for that one question
///   ([linkAnswerTo]), says how many tries are left or names the files and
///   gives a pass, which is another key.
/// - `POST /file`, with the pass, the file's place in the list and the
///   piece to begin at. The answer is the file itself: 16 bytes of salt,
///   then its pieces of [kLinkPiece] bytes, each sealed with the pass
///   (`PieceSealer`, [linkFilePurpose]).
/// - `POST /got`, with the pass and the file's place, once the browser has
///   all of it.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'seal.dart';

/// The port a shared link is served on; any free one when it is taken.
const int kLinkPort = 8766;

/// How long a link works.
const kLinkOpenFor = Duration(hours: 1);

/// The wrong code that closes a link.
const int kLinkTries = 5;

/// How much of a file is sealed at a time.
const int kLinkPiece = 256 * 1024;

/// The random bytes a file on its way begins with.
const int kLinkSalt = 16;

/// The path segments of the questions: `POST /open`, `POST /file`,
/// `POST /got`.
const kLinkOpenSegment = 'open';
const kLinkFileSegment = 'file';
const kLinkGotSegment = 'got';

/// JSON keys of the questions and the answers. The names and the sizes of
/// the files are under the keys a request to send uses.
const kLinkCodeKey = 'code';
const kLinkOkKey = 'ok';
const kLinkTriesKey = 'tries';
const kLinkPassKey = 'pass';
const kLinkSecondsKey = 'seconds';
const kLinkFileKey = 'file';
const kLinkPieceKey = 'piece';

/// The key of one link: 32 random bytes that stand in the link and nowhere
/// else. It has nothing to do with the key of the user's own devices.
class LinkKey {
  LinkKey(List<int> bytes) : bytes = Uint8List.fromList(bytes) {
    if (bytes.length != kSealKey) {
      throw ArgumentError('A link key is 32 bytes, not ${bytes.length}');
    }
  }

  /// A new key, whose text has only letters and digits. It is drawn again
  /// until that is so: a messenger may take a `-` or a `_` at the end of a
  /// link for something that is not part of it, or a pair of `_` for a
  /// sign of slanted text. (One draw in four does; what is left of the 256
  /// bits is 254.)
  factory LinkKey.random([Random? random]) {
    final r = random ?? Random.secure();
    while (true) {
      final key = LinkKey(List.generate(kSealKey, (_) => r.nextInt(256)));
      if (_plain.hasMatch(key.encode())) return key;
    }
  }

  static final _plain = RegExp(r'^[A-Za-z0-9]{43}$');

  final Uint8List bytes;

  /// What stands in the link: base64url without padding.
  String encode() => base64Url.encode(bytes).replaceAll('=', '');

  /// The key in [text], as [encode] wrote it; `null` for anything else.
  static LinkKey? decode(String text) {
    if (!_written.hasMatch(text)) return null;
    try {
      return LinkKey(base64Url.decode('$text='));
    } on FormatException {
      return null;
    }
  }

  static final _written = RegExp(r'^[A-Za-z0-9_-]{43}$');

  /// Says nothing of the key.
  @override
  String toString() => 'LinkKey';
}

/// The link that opens what this device shares at [host] and [port].
String linkTo(String host, int port, LinkKey key) =>
    'http://$host:$port/#${key.encode()}';

/// How many pieces a file of [bytes] bytes has. An empty one has one, so
/// that its end is sealed too.
int linkPieces(int bytes) =>
    bytes == 0 ? 1 : (bytes + kLinkPiece - 1) ~/ kLinkPiece;

/// How long a file of [bytes] bytes is on its way, from its piece [from]
/// on: the salt, then what is left of it, and a tag for each piece.
int linkStreamLength(int bytes, {int from = 0}) =>
    kLinkSalt +
    (bytes - from * kLinkPiece) +
    (linkPieces(bytes) - from) * kSealTag;

/// What a question is sealed for.
final Uint8List kLinkAsk = utf8.encode('file syncer link ask');

/// What the answer to [ask] is sealed for: that one question, so that an
/// old answer cannot be given to a new one.
Uint8List linkAnswerTo(Uint8List ask) => Uint8List.fromList([
  ...utf8.encode('file syncer link answer '),
  ...Uint8List.sublistView(ask, 0, kSealNonce),
]);

/// What the pieces of the file at [place] in the list are sealed for.
Uint8List linkFilePurpose(int place) =>
    utf8.encode('file syncer link file $place');

/// [words] as JSON, sealed for [purpose] with [key]: a new random nonce,
/// then the seal.
Uint8List sealWords(
  Uint8List key,
  Map<String, Object?> words,
  List<int> purpose, {
  Random? random,
}) {
  final r = random ?? Random.secure();
  final nonce = Uint8List.fromList(
    List.generate(kSealNonce, (_) => r.nextInt(256)),
  );
  final sealed = seal(
    key,
    nonce,
    utf8.encode(jsonEncode(words)),
    purpose: purpose,
  );
  return (BytesBuilder(copy: false)
        ..add(nonce)
        ..add(sealed))
      .toBytes();
}

/// The words in [sealed], as [sealWords] made it with [key] for [purpose];
/// `null` for anything else.
Map<String, Object?>? openWords(
  Uint8List key,
  Uint8List sealed,
  List<int> purpose,
) {
  if (sealed.length < kSealNonce + kSealTag) return null;
  final plain = unseal(
    key,
    Uint8List.sublistView(sealed, 0, kSealNonce),
    Uint8List.sublistView(sealed, kSealNonce),
    purpose: purpose,
  );
  if (plain == null) return null;
  try {
    final words = jsonDecode(utf8.decode(plain));
    return words is Map<String, Object?> ? words : null;
  } on FormatException {
    return null;
  }
}
