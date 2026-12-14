/// Adding a device: the rules of the handshake that hands a person's key to
/// their new device. Nothing here touches the network: the receiver serves
/// [JoinHost] on the routes below, and the client carries [JoinGuest]'s side.
///
/// The device that adds (the host, SPAKE2's A) shows six digits while
/// **Add another device** is open; the new device (the guest, B) has them typed in.
/// Each takes part with its device id, in UTF-8.
///
/// 1. The guest sends `POST /join/start` with itself as a [Peer] under
///    [kFromKey] and its share under [kShareKey]. The host answers with a
///    [JoinStart]: a session and its own share, and no proof.
/// 2. The guest proves first: `POST /join/finish` with the session under
///    [kSessionKey] and its proof under [kConfirmKey]. Only when the proof is
///    right does the host answer, with a [JoinFinish]: its own proof, and the
///    key sealed with AES-128-GCM under the handshake's key Ke.
/// 3. The guest checks the host's proof, and only then opens the seal.
///
/// Bytes travel as standard base64. The host counts every handshake that
/// does not end with the key handed over, a dropped one too, and closes at
/// the [kJoinTries]th.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/api.dart'
    show AEADParameters, InvalidCipherTextException, KeyParameter;
import 'package:pointycastle/block/aes.dart';
import 'package:pointycastle/block/modes/gcm.dart';

import 'protocol.dart';
import 'spake2.dart';

/// How long the six digits of **Add another device** work.
const kJoinOpenFor = Duration(minutes: 5);

/// How many failed handshakes close **Add another device**.
const kJoinTries = 3;

/// How long one handshake may take from its start to its finish. One that
/// takes longer counts as dropped.
const kJoinStepTimeout = Duration(seconds: 20);

/// How many adding devices a new device tries, at most, for one typing of
/// the digits.
const kJoinHostsToTry = 3;

/// The path segments of adding: `POST /join/start` and `POST /join/finish`.
const kJoinSegment = 'join';
const kJoinStartSegment = 'start';
const kJoinFinishSegment = 'finish';

/// JSON key of a share: the guest's in its start, the host's in the answer.
const kShareKey = 'share';

/// JSON key of the session that a start opens and its finish names.
const kSessionKey = 'session';

/// JSON key of a proof: the guest's in its finish, the host's in the answer.
const kConfirmKey = 'confirm';

/// JSON keys of the sealed key in the answer to a finish: the nonce, and the
/// key with the seal's tag.
const kNonceKey = 'nonce';
const kSealedKey = 'sealed';

/// Sizes of what travels: a P-256 point, uncompressed; an HMAC-SHA256; the
/// GCM nonce; the 32 bytes of the key with GCM's 16-byte tag.
const _shareBytes = 65;
const _confirmBytes = 32;
const _nonceBytes = 12;
const _sealedBytes = 32 + 16;

/// What the seal is for: its additional authenticated data.
final Uint8List _sealPurpose = utf8.encode('file syncer key');

/// Nothing is being added: **Add another device** is closed, or it never opened.
class JoinClosed implements Exception {
  const JoinClosed();

  @override
  String toString() => 'JoinClosed: no device is being added';
}

/// Another handshake is running. It is not counted; ask again in a moment.
class JoinBusy implements Exception {
  const JoinBusy();

  @override
  String toString() => 'JoinBusy: another handshake is running';
}

/// The handshake failed: other digits, a wrong proof or seal, or a share or
/// a session that cannot be used.
class JoinNoMatch implements Exception {
  const JoinNoMatch();

  @override
  String toString() => 'JoinNoMatch: the handshake failed';
}

/// Where **Add another device** stands on the device that adds.
enum JoinHostState {
  /// The digits work.
  open,

  /// The key was handed over to [JoinHost.added]; nothing more is accepted.
  added,

  /// [kJoinTries] handshakes failed.
  tooManyTries,

  /// [kJoinOpenFor] went by.
  expired,

  /// Closed by the user.
  cancelled,
}

/// What the guest sends to `POST /join/start`: itself, and its share.
class JoinStartRequest {
  JoinStartRequest({required this.from, required Uint8List share})
    : share = _fixed(share);

  final Peer from;
  final Uint8List share;

  Map<String, Object> toJson() => {
    kFromKey: from.toJson(),
    kShareKey: base64.encode(share),
  };

  /// The request in [json], or null when it is not a map with a [Peer]
  /// that has an id, and a share of 65 bytes in base64.
  static JoinStartRequest? fromJson(Object? json) {
    if (json is! Map) return null;
    final from = Peer.fromJson(json[kFromKey]);
    final share = _bytes(json[kShareKey], _shareBytes);
    if (from == null || share == null) return null;
    return JoinStartRequest(from: from, share: share);
  }
}

/// What the guest sends to `POST /join/finish`: the session of its start,
/// and its proof.
class JoinFinishRequest {
  JoinFinishRequest({required this.session, required Uint8List confirm})
    : confirm = _fixed(confirm);

  final String session;
  final Uint8List confirm;

  Map<String, Object> toJson() => {
    kSessionKey: session,
    kConfirmKey: base64.encode(confirm),
  };

  /// The request in [json], or null when it is not a map with a non-empty
  /// session and a proof of 32 bytes in base64.
  static JoinFinishRequest? fromJson(Object? json) {
    if (json is! Map) return null;
    final session = json[kSessionKey];
    final confirm = _bytes(json[kConfirmKey], _confirmBytes);
    if (session is! String || session.isEmpty || confirm == null) return null;
    return JoinFinishRequest(session: session, confirm: confirm);
  }
}

/// The host's answer to a start: the session that the finish must name, and
/// the host's share. It carries no proof: the guest proves first.
class JoinStart {
  JoinStart({required this.session, required Uint8List share})
    : share = _fixed(share);

  final String session;
  final Uint8List share;

  Map<String, Object> toJson() => {
    kSessionKey: session,
    kShareKey: base64.encode(share),
  };

  /// The answer in [json], or null when it is not a map with a non-empty
  /// session and a share of 65 bytes in base64.
  static JoinStart? fromJson(Object? json) {
    if (json is! Map) return null;
    final session = json[kSessionKey];
    final share = _bytes(json[kShareKey], _shareBytes);
    if (session is! String || session.isEmpty || share == null) return null;
    return JoinStart(session: session, share: share);
  }
}

/// The host's answer to a right proof: its own proof, and the key sealed
/// under the handshake's Ke with [nonce].
class JoinFinish {
  JoinFinish({
    required Uint8List confirm,
    required Uint8List nonce,
    required Uint8List sealed,
  }) : confirm = _fixed(confirm),
       nonce = _fixed(nonce),
       sealed = _fixed(sealed);

  final Uint8List confirm, nonce, sealed;

  Map<String, Object> toJson() => {
    kConfirmKey: base64.encode(confirm),
    kNonceKey: base64.encode(nonce),
    kSealedKey: base64.encode(sealed),
  };

  /// The answer in [json], or null when it is not a map with a proof of 32
  /// bytes, a nonce of 12 and a seal of 48, each in base64.
  static JoinFinish? fromJson(Object? json) {
    if (json is! Map) return null;
    final confirm = _bytes(json[kConfirmKey], _confirmBytes);
    final nonce = _bytes(json[kNonceKey], _nonceBytes);
    final sealed = _bytes(json[kSealedKey], _sealedBytes);
    if (confirm == null || nonce == null || sealed == null) return null;
    return JoinFinish(confirm: confirm, nonce: nonce, sealed: sealed);
  }
}

/// **Add another device** on the device that adds, from its opening to its end.
///
/// It runs one handshake at a time and hands the key over at most once. It
/// counts every handshake that does not end with the key handed over: a
/// wrong proof, a share that cannot be used, a finish for a session that is
/// not the running one, and a handshake not finished within
/// [kJoinStepTimeout]. Each counts once: a finish that comes after its
/// handshake ran out of time is refused without counting again. It closes
/// at the [kJoinTries]th, after [kJoinOpenFor], once the key is handed
/// over, or with [cancel].
///
/// The clock is read by [start], [finish] and [tick], never by the getters:
/// call [tick] every second to settle a dropped handshake and the closing
/// time in between.
class JoinHost {
  /// [digits] are what the user sees, six digits ([cleanCode] reads them).
  /// [me] is this device, and [key] is what is handed over.
  ///
  /// [random] is for tests only: production code passes none, and
  /// `Random.secure()` draws each handshake's secret. Sessions and the
  /// seal's nonce always come from `Random.secure()`.
  JoinHost({
    required String digits,
    required Peer me,
    required CircleKey key,
    DateTime Function() now = DateTime.now,
    Random? random,
  }) : digits = _sixDigits(digits),
       _idA = _identity(me),
       _key = key,
       _now = now,
       _random = random,
       closesAt = now().add(kJoinOpenFor);

  /// A host with new digits, drawn with [newCode] before anything else.
  ///
  /// [random] is for tests only: production code passes none, and
  /// `Random.secure()` draws the digits and each handshake's secret.
  static JoinHost open({
    required Peer me,
    required CircleKey key,
    DateTime Function() now = DateTime.now,
    Random? random,
  }) => JoinHost(
    digits: newCode(random),
    me: me,
    key: key,
    now: now,
    random: random,
  );

  /// The six digits that **Add another device** shows.
  final String digits;

  /// When the digits stop working.
  final DateTime closesAt;

  final Uint8List _idA;
  final CircleKey _key;
  final DateTime Function() _now;
  final Random? _random;
  late final BigInt _w = joinPassword(digits);

  var _state = JoinHostState.open;
  var _failures = 0;
  Peer? _added;
  _Handshake? _running;

  /// The sessions of the handshakes that ran out of time, each counted when
  /// it did. At most [kJoinTries]: the host closes at the last.
  final _ranOut = <String>[];

  JoinHostState get state => _state;

  /// The device the key was handed to; null until then.
  Peer? get added => _added;

  /// How many handshakes failed.
  int get failures => _failures;

  /// The guest [from] starts a handshake with its [share]. The answer
  /// carries the host's share and no proof.
  ///
  /// Throws [JoinClosed] when the host is closed and [JoinBusy] while
  /// another handshake runs; neither counts. A share that cannot be used
  /// counts, and throws [JoinNoMatch]. A [from] without an id is an
  /// [ArgumentError].
  JoinStart start(Peer from, Uint8List share) {
    final idB = _identity(from);
    final now = _now();
    _settle(now);
    if (_state != JoinHostState.open) throw const JoinClosed();
    if (_running != null) throw const JoinBusy();
    // A SPAKE2 finishes once: every handshake has a new one, and a new secret.
    final spake = Spake2.a(w: _w, idA: _idA, idB: idB, random: _random);
    final Spake2Keys keys;
    try {
      keys = spake.finish(share);
    } on FormatException {
      _fail();
      throw const JoinNoMatch();
    }
    final session = _session();
    _running = _Handshake(session, from, keys, now.add(kJoinStepTimeout));
    return JoinStart(session: session, share: spake.share);
  }

  /// The guest of [session] proves, with [confirm], that it has the same
  /// digits. When it does, the host hands the key over and closes: the
  /// answer carries the host's proof and the key, sealed.
  ///
  /// Throws [JoinClosed] when the host is closed, which does not count. A
  /// session that is not the running one, or a wrong proof, counts and
  /// throws [JoinNoMatch]; the session of a handshake that ran out of time
  /// throws it without counting again.
  JoinFinish finish(String session, Uint8List confirm) {
    _settle(_now());
    if (_state != JoinHostState.open) throw const JoinClosed();
    final running = _running;
    if (running == null ||
        !sameBytes(session.codeUnits, running.session.codeUnits)) {
      if (!_hasRunOut(session)) _fail();
      throw const JoinNoMatch();
    }
    // One finish ends the handshake, right or wrong.
    _running = null;
    if (!sameBytes(confirm, running.keys.macB)) {
      _fail();
      throw const JoinNoMatch();
    }
    final nonce = _secureBytes(_nonceBytes);
    final sealed = _seal(running.keys.ke, nonce, _key.bytes);
    _added = running.guest;
    _state = JoinHostState.added;
    return JoinFinish(confirm: running.keys.macA, nonce: nonce, sealed: sealed);
  }

  /// Settles, by the clock, a handshake that took longer than
  /// [kJoinStepTimeout] (it counts) and the end of [kJoinOpenFor].
  void tick() => _settle(_now());

  /// Closes the host, unless it is closed already.
  void cancel() {
    if (_state != JoinHostState.open) return;
    _running = null;
    _state = JoinHostState.cancelled;
  }

  /// What happened by [now], in the order it happened: a handshake that ran
  /// out before the closing time counts; one still running at the closing
  /// time ends with the host.
  void _settle(DateTime now) {
    if (_state != JoinHostState.open) return;
    final running = _running;
    if (running != null &&
        !now.isBefore(running.deadline) &&
        running.deadline.isBefore(closesAt)) {
      _running = null;
      _ranOut.add(running.session);
      _fail();
    }
    if (_state == JoinHostState.open && !now.isBefore(closesAt)) {
      _running = null;
      _state = JoinHostState.expired;
    }
  }

  bool _hasRunOut(String session) =>
      _ranOut.any((old) => sameBytes(session.codeUnits, old.codeUnits));

  void _fail() {
    _failures++;
    if (_failures >= kJoinTries) {
      _running = null;
      _state = JoinHostState.tooManyTries;
    }
  }
}

/// The new device's side of one handshake with one adding device: make a
/// new one for every handshake.
class JoinGuest {
  /// [digits] are as the user typed them; [cleanCode] reads them, and
  /// anything it refuses is an [ArgumentError]. [me] is this device and
  /// [host] the adding device.
  ///
  /// [random] is for tests only: production code passes none, and
  /// `Random.secure()` draws the handshake's secret.
  JoinGuest({
    required String digits,
    required Peer me,
    required Peer host,
    Random? random,
  }) : _spake = Spake2.b(
         w: joinPassword(_sixDigits(digits)),
         idA: _identity(host),
         idB: _identity(me),
         random: random,
       );

  final Spake2 _spake;
  Spake2Keys? _keys;

  /// What the guest sends in its start.
  Uint8List get share => _spake.share;

  /// The guest's proof for the host's [reply], sent in the finish. A host
  /// share that cannot be used throws [JoinNoMatch]. Once only: a second
  /// call is a [StateError].
  Uint8List confirmFor(JoinStart reply) {
    final Spake2Keys keys;
    try {
      keys = _spake.finish(reply.share);
    } on FormatException {
      throw const JoinNoMatch();
    }
    _keys = keys;
    return Uint8List.fromList(keys.macB);
  }

  /// The key in the host's [reply]. The host's proof is checked first, then
  /// the seal; either wrong throws [JoinNoMatch]. Before [confirmFor] it is a
  /// [StateError].
  CircleKey open(JoinFinish reply) {
    final keys = _keys;
    if (keys == null) throw StateError('The guest proves before it opens');
    if (!sameBytes(reply.confirm, keys.macA)) throw const JoinNoMatch();
    final key = _unseal(keys.ke, reply.nonce, reply.sealed);
    if (key == null) throw const JoinNoMatch();
    return CircleKey(key);
  }
}

/// Whether [a] and [b] hold the same bytes. Every byte is compared wherever
/// they differ, so the time taken does not tell where; only lists of
/// different lengths are answered at once.
bool sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var difference = 0;
  for (var i = 0; i < a.length; i++) {
    difference |= a[i] ^ b[i];
  }
  return difference == 0;
}

/// The running handshake of a host: what it needs for the finish.
class _Handshake {
  _Handshake(this.session, this.guest, this.keys, this.deadline);

  final String session;
  final Peer guest;
  final Spake2Keys keys;
  final DateTime deadline;
}

/// [digits] as [cleanCode] reads them. The error does not show them: they
/// are a secret.
String _sixDigits(String digits) =>
    cleanCode(digits) ?? (throw ArgumentError('Not six digits'));

/// The id of [peer] as a SPAKE2 identity: its UTF-8, never empty.
Uint8List _identity(Peer peer) {
  if (peer.id.isEmpty) throw ArgumentError('A device id is empty');
  return utf8.encode(peer.id);
}

/// 16 bytes from `Random.secure()`, as 32 hex characters.
String _session() =>
    _secureBytes(16)
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();

Uint8List _secureBytes(int length) {
  final random = Random.secure();
  return Uint8List.fromList([
    for (var i = 0; i < length; i++) random.nextInt(256),
  ]);
}

/// [key] sealed with AES-128-GCM under [ke] (16 bytes): its 32 bytes and
/// the 16-byte tag.
Uint8List _seal(Uint8List ke, Uint8List nonce, Uint8List key) {
  final gcm = GCMBlockCipher(AESEngine())
    ..init(true, AEADParameters(KeyParameter(ke), 128, nonce, _sealPurpose));
  return Uint8List.fromList(gcm.process(key));
}

/// The key in [sealed], or null when it was not sealed under [ke] with
/// [nonce], or has not the size of a sealed key.
Uint8List? _unseal(Uint8List ke, Uint8List nonce, Uint8List sealed) {
  // Shorter input would fail in the cipher with a RangeError, not a refusal.
  if (nonce.length != _nonceBytes || sealed.length != _sealedBytes) {
    return null;
  }
  final gcm = GCMBlockCipher(AESEngine())
    ..init(false, AEADParameters(KeyParameter(ke), 128, nonce, _sealPurpose));
  try {
    return Uint8List.fromList(gcm.process(sealed));
  } on InvalidCipherTextException {
    return null;
  }
}

/// The bytes that [value] holds in base64, or null when it is not a string
/// of base64 for exactly [length] bytes.
Uint8List? _bytes(Object? value, int length) {
  if (value is! String) return null;
  try {
    final bytes = base64.decode(value);
    return bytes.length == length ? bytes : null;
  } on FormatException {
    return null;
  }
}

/// A copy of [bytes] that nobody can change.
Uint8List _fixed(Uint8List bytes) =>
    Uint8List.fromList(bytes).asUnmodifiableView();
