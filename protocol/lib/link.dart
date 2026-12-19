/// Sharing by link: what the device that shares files and the page that
/// the link opens in somebody's browser must agree on. (The page has its
/// own copy of it, in `app/assets/link/page.html`.)
///
/// It has nothing to do with what travels between one person's own
/// devices: another port, other keys, another server. A link is
/// `http://<address>:<port>/#<key>`, and a browser never sends what stands
/// after the `#`. So the device hands its page to whoever asks, and
/// everything else travels sealed.
///
/// What stands in the link is the public half of a key that is made for
/// this link ([LinkSecret], [LinkKey]). The page makes a half of its own
/// for each visit and sends it with every question; the two halves give
/// both sides the same key ([LinkVisit], `x25519.dart`). So without the
/// link nobody can ask the device anything, and whoever has the link too
/// and listens on the Wi-Fi still does not read the code that somebody
/// else types, nor what comes back.
///
/// - `POST /open`, with the six digits. The answer, sealed for that one
///   question ([linkAnswerTo]), says how many tries are left or names the
///   files and gives a pass, which is another key.
/// - `POST /file`, with the pass, the file's place in the list and the
///   piece to begin at. The answer is the file itself: 16 bytes of salt,
///   then its pieces of [kLinkPiece] bytes, each sealed with the pass
///   (`PieceSealer`, [linkFilePurpose]).
/// - `POST /got`, with the pass and the file's place, once the browser has
///   all of it.
///
/// Each question is sealed for the one path it goes to ([linkAskTo]): taken
/// to another one, it is no question.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'seal.dart';
import 'x25519.dart';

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

/// The bytes a question begins with: the half of the key that the page
/// made. After it comes what [sealWords] makes.
const int kLinkHalf = kX25519;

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

/// The key that stands in a link: the public half of its [LinkSecret].
class LinkKey {
  LinkKey(List<int> bytes) : bytes = Uint8List.fromList(bytes) {
    if (bytes.length != kX25519) {
      throw ArgumentError('A link key is 32 bytes, not ${bytes.length}');
    }
  }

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

/// The secret half of one link's key. It never leaves the device that
/// shares, and is gone with the link: what somebody recorded meanwhile
/// stays shut, also when they get the link and the code later. It has
/// nothing to do with the key of the user's own devices.
class LinkSecret {
  LinkSecret(List<int> bytes) : this._(Uint8List.fromList(bytes));

  LinkSecret._(this.bytes) : link = LinkKey(x25519Half(bytes));

  /// A new one, whose [link] has only letters and digits. It is drawn again
  /// until that is so (one draw in four does): a messenger may take a `-`
  /// or a `_` at the end of a link for something that is not part of it,
  /// or a pair of `_` for a sign of slanted text.
  factory LinkSecret.random([Random? random]) {
    while (true) {
      final secret = LinkSecret._(_some(kX25519, random));
      if (_plain.hasMatch(secret.link.encode())) return secret;
    }
  }

  static final _plain = RegExp(r'^[A-Za-z0-9]{43}$');

  final Uint8List bytes;

  /// What stands in the link.
  final LinkKey link;

  /// The question in [ask] that came to the path [segment], as
  /// [LinkVisit.ask] made it for that one with [link]; `null` for anything
  /// else.
  LinkQuestion? open(String segment, Uint8List ask) {
    if (ask.length < kLinkHalf + kSealNonce + kSealTag) return null;
    final key = _common(bytes, Uint8List.sublistView(ask, 0, kLinkHalf));
    if (key == null) return null;
    final sealed = Uint8List.sublistView(ask, kLinkHalf);
    final words = openWords(key, sealed, linkAskTo(segment));
    if (words == null) return null;
    return LinkQuestion._(
      key,
      Uint8List.fromList(Uint8List.sublistView(sealed, 0, kSealNonce)),
      words,
    );
  }

  /// Says nothing of the secret.
  @override
  String toString() => 'LinkSecret';
}

/// A question that [LinkSecret.open] read.
class LinkQuestion {
  LinkQuestion._(this._key, this.nonce, this.words);

  final Uint8List _key;

  /// What makes it this one question: a page never uses one twice.
  final Uint8List nonce;
  final Map<String, Object?> words;

  /// [words] for whoever asked, and for nobody else.
  Uint8List answer(Map<String, Object?> words, {Random? random}) =>
      sealWords(_key, words, linkAnswerTo(nonce), random: random);
}

/// Somebody's visit to a link: what its page does in JavaScript, in Dart.
class LinkVisit {
  factory LinkVisit(LinkKey link, {Random? random}) {
    final secret = _some(kX25519, random);
    final key = _common(secret, link.bytes);
    if (key == null) throw ArgumentError('No device has such a link');
    return LinkVisit._(x25519Half(secret), key, random);
  }

  LinkVisit._(this._half, this._key, this._random);

  final Uint8List _half;
  final Uint8List _key;
  final Random? _random;

  /// [words] for the device of the link, at its path [segment], and for
  /// nobody else.
  Uint8List ask(String segment, Map<String, Object?> words) =>
      (BytesBuilder(copy: false)
            ..add(_half)
            ..add(sealWords(_key, words, linkAskTo(segment), random: _random)))
          .toBytes();

  /// The words in [answer], when it is the one to [ask]; `null` for
  /// anything else.
  Map<String, Object?>? answer(Uint8List ask, Uint8List answer) => openWords(
    _key,
    answer,
    linkAnswerTo(Uint8List.sublistView(ask, kLinkHalf, kLinkHalf + kSealNonce)),
  );

  /// Says nothing of its key.
  @override
  String toString() => 'LinkVisit';
}

/// The key that the holder of [secret] and the one who showed [half] seal
/// with, made as libsodium's `crypto_box` with XChaCha20 makes it. `null`
/// for a [half] with which everybody would have the same.
Uint8List? _common(Uint8List secret, Uint8List half) {
  final found = x25519(secret, half);
  if (x25519IsKnown(found)) return null;
  return chachaHash(found, Uint8List(16)).buffer.asUint8List();
}

Uint8List _some(int count, Random? random) {
  final r = random ?? Random.secure();
  return Uint8List.fromList([for (var i = 0; i < count; i++) r.nextInt(256)]);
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

/// What a question to the path [segment] is sealed for. Were the path not in
/// it, somebody without the link who heard a question for a file on the
/// Wi-Fi, and kept it from arriving, could bring it to the device as a code:
/// it would be a wrong one, and five of them close the link.
Uint8List linkAskTo(String segment) =>
    utf8.encode('file syncer link ask /$segment');

/// What the answer to the question with [nonce] is sealed for: that one
/// question, so that an old answer cannot be given to a new one.
Uint8List linkAnswerTo(Uint8List nonce) =>
    Uint8List.fromList([...utf8.encode('file syncer link answer '), ...nonce]);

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
  final nonce = _some(kSealNonce, random);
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
