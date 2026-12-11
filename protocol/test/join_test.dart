import 'dart:collection';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/api.dart' show AEADParameters, KeyParameter;
import 'package:pointycastle/block/aes.dart';
import 'package:pointycastle/block/modes/gcm.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_protocol/spake2.dart';
import 'package:test/test.dart';

const guestPeer = Peer(id: 'a1b2c3d4e5f60011', name: 'Pixel 8');
const hostPeer = Peer(id: 'c0ffee0000000001', name: 'MacBook Pro');

/// A clock the test moves.
class Clock {
  DateTime time = DateTime.utc(2026, 12, 11, 12);

  DateTime now() => time;

  void pass(Duration duration) => time = time.add(duration);
}

/// A list that notes which of its places were read.
class Watched extends ListBase<int> {
  Watched(this._bytes);

  final List<int> _bytes;
  final read = <int>[];

  @override
  int get length => _bytes.length;

  @override
  set length(int value) => throw UnsupportedError('A fixed list');

  @override
  int operator [](int index) {
    read.add(index);
    return _bytes[index];
  }

  @override
  void operator []=(int index, int value) =>
      throw UnsupportedError('A fixed list');
}

Uint8List flip(Uint8List bytes, int index) =>
    Uint8List.fromList(bytes)..[index] ^= 1;

/// A share that is not a point of P-256: 0x04 and 64 zero bytes.
Uint8List notAPoint() => Uint8List(65)..[0] = 0x04;

Matcher throwsJoin<T>() => throwsA(isA<T>());

void main() {
  late Clock clock;
  late CircleKey key;
  late JoinHost host;

  setUp(() {
    clock = Clock();
    key = CircleKey(List.generate(32, (i) => 255 - i));
    host = JoinHost(digits: '418205', me: hostPeer, key: key, now: clock.now);
  });

  JoinGuest guestWith(String digits) =>
      JoinGuest(digits: digits, me: guestPeer, host: hostPeer);

  /// A whole handshake of a guest that typed [digits]: the key it gets.
  CircleKey join(JoinHost host, String digits) {
    final guest = guestWith(digits);
    final start = host.start(guestPeer, guest.share);
    return guest.open(host.finish(start.session, guest.confirmFor(start)));
  }

  /// A handshake of a guest that typed other digits than the host's.
  void failOnce(JoinHost host) {
    final guest = guestWith('418206');
    final start = host.start(guestPeer, guest.share);
    expect(
      () => host.finish(start.session, guest.confirmFor(start)),
      throwsJoin<JoinNoMatch>(),
    );
  }

  test('right digits hand the key over', () {
    final guest = guestWith('418205');
    final s = host.start(guestPeer, guest.share);
    expect(guest.open(host.finish(s.session, guest.confirmFor(s))), key);
    expect(host.state, JoinHostState.added);
    expect(host.added!.name, 'Pixel 8');
    expect(host.added, guestPeer);
    expect(host.failures, 0);
  });

  test('the start reply carries no proof of the host', () {
    final s = host.start(guestPeer, guestWith('418205').share);
    final json = s.toJson();
    expect(json.containsKey('confirm'), isFalse);
    expect(json.keys, unorderedEquals(['session', 'share']));
  });

  test('wrong digits are refused and counted', () {
    final guest = guestWith('418206');
    final s = host.start(guestPeer, guest.share);
    expect(
      () => host.finish(s.session, guest.confirmFor(s)),
      throwsJoin<JoinNoMatch>(),
    );
    expect(host.failures, 1);
    expect(host.state, JoinHostState.open);
    expect(host.added, isNull);
    // The failed handshake is over: the right digits still work.
    expect(join(host, '418205'), key);
  });

  test('the third failure closes it', () {
    for (var i = 0; i < 3; i++) {
      expect(host.state, JoinHostState.open);
      failOnce(host);
    }
    expect(host.failures, 3);
    expect(host.state, JoinHostState.tooManyTries);
    expect(
      () => host.start(guestPeer, guestWith('418205').share),
      throwsJoin<JoinClosed>(),
    );
    expect(host.failures, 3);
  });

  test('a handshake dropped halfway counts', () {
    host.start(guestPeer, guestWith('418205').share);
    clock.pass(const Duration(seconds: 21));
    host.tick();
    expect(host.failures, 1);
    expect(host.state, JoinHostState.open);
    expect(join(host, '418205'), key);
  });

  test('a handshake may take 20 seconds, not more', () {
    host.start(guestPeer, guestWith('418205').share);
    clock.pass(const Duration(seconds: 19));
    host.tick();
    expect(host.failures, 0);
    clock.pass(const Duration(seconds: 1));
    host.tick();
    expect(host.failures, 1);
  });

  test('one handshake at a time', () {
    final first = guestWith('418205');
    final s = host.start(guestPeer, first.share);
    clock.pass(const Duration(seconds: 19));
    expect(
      () => host.start(guestPeer, guestWith('418205').share),
      throwsJoin<JoinBusy>(),
    );
    // Busy is not a failure, and the first handshake goes on.
    expect(host.failures, 0);
    expect(first.open(host.finish(s.session, first.confirmFor(s))), key);
  });

  test('it closes after five minutes', () {
    expect(host.closesAt, clock.time.add(const Duration(minutes: 5)));
    clock.pass(const Duration(minutes: 4, seconds: 59));
    host.tick();
    expect(host.state, JoinHostState.open);
    clock.pass(const Duration(seconds: 1));
    host.tick();
    expect(host.state, JoinHostState.expired);
    expect(
      () => host.start(guestPeer, guestWith('418205').share),
      throwsJoin<JoinClosed>(),
    );
  });

  test('cancel closes it', () {
    final guest = guestWith('418205');
    final s = host.start(guestPeer, guest.share);
    host.cancel();
    expect(host.state, JoinHostState.cancelled);
    expect(
      () => host.finish(s.session, guest.confirmFor(s)),
      throwsJoin<JoinClosed>(),
    );
    expect(
      () => host.start(guestPeer, guestWith('418205').share),
      throwsJoin<JoinClosed>(),
    );
    expect(host.added, isNull);
    expect(host.failures, 0);
  });

  test('a host that proves wrong is refused', () {
    final guest = guestWith('418205');
    final s = host.start(guestPeer, guest.share);
    final f = host.finish(s.session, guest.confirmFor(s));
    for (final index in [0, 31]) {
      final changed = JoinFinish(
        confirm: flip(f.confirm, index),
        nonce: f.nonce,
        sealed: f.sealed,
      );
      expect(() => guest.open(changed), throwsJoin<JoinNoMatch>());
    }
  });

  test('a changed seal is refused', () {
    final guest = guestWith('418205');
    final s = host.start(guestPeer, guest.share);
    final f = host.finish(s.session, guest.confirmFor(s));
    for (final changed in [
      JoinFinish(confirm: f.confirm, nonce: f.nonce, sealed: flip(f.sealed, 0)),
      JoinFinish(
        confirm: f.confirm,
        nonce: f.nonce,
        sealed: flip(f.sealed, 47),
      ),
      JoinFinish(
        confirm: f.confirm,
        nonce: flip(f.nonce, 11),
        sealed: f.sealed,
      ),
      JoinFinish(
        confirm: f.confirm,
        nonce: f.nonce,
        sealed: f.sealed.sublist(0, 40),
      ),
      // Sizes that the cipher itself would answer with an error of its own
      // (a RangeError, an ArgumentError), not with a refusal.
      JoinFinish(
        confirm: f.confirm,
        nonce: f.nonce,
        sealed: f.sealed.sublist(0, 15),
      ),
      JoinFinish(confirm: f.confirm, nonce: Uint8List(0), sealed: f.sealed),
      JoinFinish(confirm: f.confirm, nonce: f.nonce, sealed: Uint8List(0)),
    ]) {
      expect(() => guest.open(changed), throwsJoin<JoinNoMatch>());
    }
    expect(guest.open(f), key);
  });

  test('the host makes new digits each time', () {
    final one = JoinHost.open(
      me: hostPeer,
      key: key,
      now: clock.now,
      random: Random(1),
    );
    final two = JoinHost.open(
      me: hostPeer,
      key: key,
      now: clock.now,
      random: Random(2),
    );
    expect(one.digits, newCode(Random(1)));
    expect(two.digits, newCode(Random(2)));
    expect(one.digits, isNot(two.digits));
    // The digits it shows are the ones that work.
    final shown = JoinHost.open(me: hostPeer, key: key, now: clock.now);
    expect(shown.digits, matches(RegExp(r'^[0-9]{6}$')));
    expect(join(shown, shown.digits), key);
  });

  test('sameBytes compares every byte, wherever they differ', () {
    expect(sameBytes([], []), isTrue);
    expect(sameBytes([1, 2, 3], [1, 2, 3]), isTrue);
    expect(sameBytes(Uint8List.fromList([1, 2, 3]), [1, 2, 3]), isTrue);
    expect(sameBytes([1, 2, 3], [0, 2, 3]), isFalse);
    expect(sameBytes([1, 2, 3], [1, 2, 4]), isFalse);
    expect(sameBytes([1, 2, 3], [1, 2]), isFalse);
    expect(sameBytes([1, 2], [1, 2, 3]), isFalse);
    for (final other in [
      [9, 2, 3, 4],
      [1, 2, 3, 9],
      [1, 2, 3, 4],
    ]) {
      final a = Watched([1, 2, 3, 4]);
      final b = Watched(other);
      sameBytes(a, b);
      expect(a.read, [0, 1, 2, 3], reason: '$other');
      expect(b.read, [0, 1, 2, 3], reason: '$other');
    }
  });

  test('a share the host cannot use is refused and counted', () {
    expect(() => host.start(guestPeer, notAPoint()), throwsJoin<JoinNoMatch>());
    expect(host.failures, 1);
    expect(host.state, JoinHostState.open);
    // Nothing is left running.
    expect(join(host, '418205'), key);
  });

  test('a finish for another session is refused and counted; '
      'the running handshake goes on', () {
    final guest = guestWith('418205');
    final s = host.start(guestPeer, guest.share);
    expect(
      () => host.finish('${s.session}0', Uint8List(32)),
      throwsJoin<JoinNoMatch>(),
    );
    expect(host.failures, 1);
    expect(guest.open(host.finish(s.session, guest.confirmFor(s))), key);
    expect(host.state, JoinHostState.added);
  });

  test('a finish with no handshake running is refused and counted', () {
    expect(
      () => host.finish('00112233445566778899aabbccddeeff', Uint8List(32)),
      throwsJoin<JoinNoMatch>(),
    );
    expect(host.failures, 1);
  });

  test('every kind of failure counts toward the three', () {
    failOnce(host);
    expect(() => host.start(guestPeer, notAPoint()), throwsJoin<JoinNoMatch>());
    host.start(guestPeer, guestWith('418205').share);
    clock.pass(kJoinStepTimeout);
    host.tick();
    expect(host.failures, 3);
    expect(host.state, JoinHostState.tooManyTries);
  });

  test('a late start sees the clock without a tick', () {
    host.start(guestPeer, guestWith('418205').share);
    clock.pass(kJoinStepTimeout);
    expect(join(host, '418205'), key);
    expect(host.failures, 1);
  });

  test('a late finish sees the clock without a tick', () {
    final guest = guestWith('418205');
    final s = host.start(guestPeer, guest.share);
    clock.pass(kJoinStepTimeout);
    expect(
      () => host.finish(s.session, guest.confirmFor(s)),
      throwsJoin<JoinNoMatch>(),
    );
    // The finish itself finds the handshake run out of time: it counts once.
    expect(host.failures, 1);
    expect(host.added, isNull);
  });

  test('a handshake that ran out of time counts once, '
      'also when its finish comes after', () {
    final guest = guestWith('418205');
    final s = host.start(guestPeer, guest.share);
    clock.pass(const Duration(seconds: 21));
    host.tick();
    expect(host.failures, 1);
    expect(
      () => host.finish(s.session, guest.confirmFor(s)),
      throwsJoin<JoinNoMatch>(),
    );
    expect(host.failures, 1);
    expect(host.state, JoinHostState.open);
    expect(join(host, '418205'), key);
  });

  test('every handshake that ran out of time counts once; '
      'a session never issued still counts', () {
    final first = guestWith('418205');
    final s1 = host.start(guestPeer, first.share);
    clock.pass(kJoinStepTimeout);
    host.tick();
    final second = guestWith('418205');
    final s2 = host.start(guestPeer, second.share);
    clock.pass(kJoinStepTimeout);
    host.tick();
    expect(host.failures, 2);
    // The first one's finish comes after the second ran out too.
    for (final (guest, s) in [(first, s1), (second, s2)]) {
      expect(
        () => host.finish(s.session, guest.confirmFor(s)),
        throwsJoin<JoinNoMatch>(),
      );
    }
    expect(host.failures, 2);
    expect(host.state, JoinHostState.open);
    expect(
      () => host.finish('00112233445566778899aabbccddeeff', Uint8List(32)),
      throwsJoin<JoinNoMatch>(),
    );
    expect(host.failures, 3);
    expect(host.state, JoinHostState.tooManyTries);
  });

  test('a call after five minutes sees the clock without a tick', () {
    clock.pass(kJoinOpenFor);
    expect(
      () => host.finish('00112233445566778899aabbccddeeff', Uint8List(32)),
      throwsJoin<JoinClosed>(),
    );
    expect(host.state, JoinHostState.expired);
    expect(host.failures, 0);
  });

  test('a late tick settles what happened in the order it happened', () {
    final other = JoinHost(
      digits: '418205',
      me: hostPeer,
      key: key,
      now: clock.now,
    );
    clock.pass(const Duration(minutes: 4, seconds: 30));
    // Its 20 seconds end before the five minutes do.
    host.start(guestPeer, guestWith('418205').share);
    clock.pass(const Duration(seconds: 25));
    // Its 20 seconds would end after them.
    other.start(guestPeer, guestWith('418205').share);
    clock.pass(const Duration(minutes: 1));
    host.tick();
    other.tick();
    expect(host.state, JoinHostState.expired);
    expect(host.failures, 1);
    expect(other.state, JoinHostState.expired);
    expect(other.failures, 0);
  });

  test('after the key is handed over nothing more is accepted', () {
    expect(join(host, '418205'), key);
    expect(
      () => host.start(guestPeer, guestWith('418205').share),
      throwsJoin<JoinClosed>(),
    );
    expect(
      () => host.finish('00112233445566778899aabbccddeeff', Uint8List(32)),
      throwsJoin<JoinClosed>(),
    );
    host.cancel();
    clock.pass(kJoinOpenFor);
    host.tick();
    expect(host.state, JoinHostState.added);
    expect(host.failures, 0);
  });

  test('every handshake has a session and a share of its own', () {
    final first = host.start(guestPeer, guestWith('418205').share);
    clock.pass(kJoinStepTimeout);
    final second = host.start(guestPeer, guestWith('418205').share);
    expect(first.session, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(second.session, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(second.session, isNot(first.session));
    expect(second.share, isNot(first.share));
  });

  test('the guest reads the digits as typed: spaces do not matter', () {
    expect(join(host, '418 205'), key);
  });

  test('digits that are not six digits are refused, without showing them', () {
    final refused = throwsA(
      isA<ArgumentError>().having((e) => '$e', 'text', isNot(contains('4182'))),
    );
    for (final digits in ['', '41820', '4182055', '41820a', '4182O5']) {
      expect(() => guestWith(digits), refused, reason: digits);
      expect(
        () => JoinHost(digits: digits, me: hostPeer, key: key),
        refused,
        reason: digits,
      );
    }
    expect(
      JoinHost(digits: ' 418 205 ', me: hostPeer, key: key).digits,
      '418205',
    );
  });

  test('a device without an id takes no part', () {
    const noId = Peer(id: '', name: 'Pixel 8');
    expect(
      () => JoinGuest(digits: '418205', me: noId, host: hostPeer),
      throwsArgumentError,
    );
    expect(
      () => JoinGuest(digits: '418205', me: guestPeer, host: noId),
      throwsArgumentError,
    );
    expect(
      () => JoinHost(digits: '418205', me: noId, key: key),
      throwsArgumentError,
    );
    expect(
      () => host.start(noId, guestWith('418205').share),
      throwsArgumentError,
    );
    expect(host.failures, 0);
  });

  test('the guest refuses a host share it cannot use', () {
    final guest = guestWith('418205');
    expect(
      () => guest.confirmFor(JoinStart(session: 'abc', share: notAPoint())),
      throwsJoin<JoinNoMatch>(),
    );
  });

  test('the guest opens nothing before it has proved', () {
    final guest = guestWith('418205');
    expect(
      () => guest.open(
        JoinFinish(
          confirm: Uint8List(32),
          nonce: Uint8List(12),
          sealed: Uint8List(48),
        ),
      ),
      throwsStateError,
    );
  });

  test("the handshake is the design's: the host is A and the guest B, "
      'each with its id, and the key is sealed under Ke', () {
    // The guest's secret, drawn again by a SPAKE2 of the test's own.
    final guest = JoinGuest(
      digits: '418 205',
      me: guestPeer,
      host: hostPeer,
      random: Random(7),
    );
    final b = Spake2.b(
      w: joinPassword('418205'),
      idA: utf8.encode(hostPeer.id),
      idB: utf8.encode(guestPeer.id),
      random: Random(7),
    );
    expect(guest.share, b.share);
    final s = host.start(guestPeer, guest.share);
    final keys = b.finish(s.share);
    final proof = guest.confirmFor(s);
    expect(proof, keys.macB);
    final f = host.finish(s.session, proof);
    expect(f.confirm, keys.macA);
    expect(f.nonce, hasLength(12));
    expect(f.sealed, hasLength(48));
    final gcm = GCMBlockCipher(AESEngine())
      ..init(
        false,
        AEADParameters(
          KeyParameter(keys.ke),
          128,
          f.nonce,
          utf8.encode('file syncer key'),
        ),
      );
    expect(CircleKey(gcm.process(f.sealed)), key);
  });

  test('the replies travel as JSON, their bytes in base64', () {
    final guest = guestWith('418205');
    final s = host.start(guestPeer, guest.share);
    expect(s.toJson(), {'session': s.session, 'share': base64.encode(s.share)});
    final s2 = JoinStart.fromJson(jsonDecode(jsonEncode(s.toJson())))!;
    expect(s2.session, s.session);
    expect(s2.share, s.share);
    final f = host.finish(s2.session, guest.confirmFor(s2));
    expect(f.toJson(), {
      'confirm': base64.encode(f.confirm),
      'nonce': base64.encode(f.nonce),
      'sealed': base64.encode(f.sealed),
    });
    final f2 = JoinFinish.fromJson(jsonDecode(jsonEncode(f.toJson())))!;
    expect(guest.open(f2), key);
  });

  test('a start reply that is malformed reads as null', () {
    String bytes(int length) => base64.encode(List.filled(length, 4));
    expect(JoinStart.fromJson({'session': 'a', 'share': bytes(65)}), isNotNull);
    for (final json in <Object?>[
      null,
      'session',
      [],
      {},
      {'share': bytes(65)},
      {'session': 'a'},
      {'session': '', 'share': bytes(65)},
      {'session': 1, 'share': bytes(65)},
      {'session': 'a', 'share': 65},
      {'session': 'a', 'share': '${bytes(65)}!'},
      {'session': 'a', 'share': bytes(65).substring(1)},
      {'session': 'a', 'share': bytes(64)},
      {'session': 'a', 'share': bytes(66)},
    ]) {
      expect(JoinStart.fromJson(json), isNull, reason: '$json');
    }
  });

  test('a finish reply that is malformed reads as null', () {
    String bytes(int length) => base64.encode(List.filled(length, 4));
    Map<String, Object?> reply({
      Object? confirm = 32,
      Object? nonce = 12,
      Object? sealed = 48,
    }) => {
      'confirm': confirm is int ? bytes(confirm) : confirm,
      'nonce': nonce is int ? bytes(nonce) : nonce,
      'sealed': sealed is int ? bytes(sealed) : sealed,
    };
    expect(JoinFinish.fromJson(reply()), isNotNull);
    for (final json in <Object?>[
      null,
      'confirm',
      [],
      {},
      reply()..remove('confirm'),
      reply()..remove('nonce'),
      reply()..remove('sealed'),
      reply(confirm: 31),
      reply(confirm: 33),
      reply(nonce: 11),
      reply(nonce: 13),
      reply(sealed: 47),
      reply(sealed: 49),
      reply(confirm: '${bytes(32)}!'),
      reply(nonce: [1, 2, 3]),
      reply(sealed: null),
    ]) {
      expect(JoinFinish.fromJson(json), isNull, reason: '$json');
    }
  });

  group('the requests of the join routes', () {
    String b64(int n) => base64.encode(List.filled(n, 7));
    Map<String, Object?> start({Object? from, Object? share}) => {
      'from': from ?? guestPeer.toJson(),
      'share': share ?? b64(65),
    };
    Map<String, Object?> finish({Object? session, Object? confirm}) => {
      'session': session ?? 's1',
      'confirm': confirm ?? b64(32),
    };

    test('a start request round-trips through JSON', () {
      final request = JoinStartRequest(
        from: guestPeer,
        share: Uint8List.fromList(List.filled(65, 3)),
      );
      final back = JoinStartRequest.fromJson(
        jsonDecode(jsonEncode(request.toJson())),
      )!;
      expect(back.from, guestPeer);
      expect(back.share, List.filled(65, 3));
    });

    test('a finish request round-trips through JSON', () {
      final request = JoinFinishRequest(
        session: 'abc',
        confirm: Uint8List.fromList(List.filled(32, 5)),
      );
      final back = JoinFinishRequest.fromJson(
        jsonDecode(jsonEncode(request.toJson())),
      )!;
      expect(back.session, 'abc');
      expect(back.confirm, List.filled(32, 5));
    });

    test('a malformed start request is null', () {
      expect(JoinStartRequest.fromJson(start()), isNotNull);
      for (final json in <Object?>[
        null,
        'x',
        [],
        start(from: 'p1'),
        start(from: {'id': '', 'name': 'Pixel 8'}),
        start(from: {'id': 'p1'}),
        start(share: b64(64)),
        start(share: b64(66)),
        start(share: '!!!'),
        start(share: 5),
        start()..remove('from'),
        start()..remove('share'),
      ]) {
        expect(JoinStartRequest.fromJson(json), isNull, reason: '$json');
      }
    });

    test('a malformed finish request is null', () {
      expect(JoinFinishRequest.fromJson(finish()), isNotNull);
      for (final json in <Object?>[
        null,
        'x',
        [],
        finish(session: ''),
        finish(session: 5),
        finish(confirm: b64(31)),
        finish(confirm: b64(33)),
        finish(confirm: '!!!'),
        finish()..remove('session'),
        finish()..remove('confirm'),
      ]) {
        expect(JoinFinishRequest.fromJson(json), isNull, reason: '$json');
      }
    });
  });

  test('the numbers and names of the design', () {
    expect(kJoinOpenFor, const Duration(minutes: 5));
    expect(kJoinTries, 3);
    expect(kJoinStepTimeout, const Duration(seconds: 20));
    expect(kJoinHostsToTry, 3);
    expect(
      [kJoinSegment, kJoinStartSegment, kJoinFinishSegment],
      ['join', 'start', 'finish'],
    );
    expect(
      [kShareKey, kSessionKey, kConfirmKey, kNonceKey, kSealedKey],
      ['share', 'session', 'confirm', 'nonce', 'sealed'],
    );
  });
}
