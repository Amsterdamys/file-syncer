import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:screensync_protocol/protocol.dart';

import 'controller.dart';
import 'direct_search.dart';
import 'finder.dart';
import 'peer_client.dart';

/// How adding this device to the user's other devices ended.
enum JoinResult {
  /// A device of theirs handed its key over: this device is one of them.
  added,

  /// A device that is adding refused the digits.
  noMatch,

  /// No device is adding right now: none was found, or every one that was
  /// found had closed.
  nobodyAdding,

  /// The devices that were found could not be reached, or did not answer
  /// as a device that adds does.
  failed,

  /// These digits were proved in [kJoinTries] handshakes already and are
  /// not tried again: nothing was asked, or no proof went (another typing
  /// of them, running at the same time, spent them). The adding device has
  /// to be asked for new digits, by closing **Add a device** there and
  /// opening it again.
  newDigits,
}

/// How one adding device answered: [busy] when it was busy for longer than
/// it is waited for, or when it said so to a finish; [spent] when the digits
/// had been proved in [kJoinTries] handshakes by the time this one came to
/// its proof, which then never went.
enum _Outcome { added, noMatch, closed, busy, failed, spent }

/// The digits were proved as often as they may be while this handshake
/// waited for its start.
class _Spent implements Exception {
  const _Spent();
}

/// The new device's side of **Add to my devices**: with the six digits
/// that a device of the user's shows under **Add a device**, it finds the
/// devices that are adding, by their announcement or by asking, and runs
/// the handshake with each until one hands its key over.
///
/// For one typing of the digits it runs a handshake with [kJoinHostsToTry]
/// devices at most, each with a handshake of its own. A device is its id
/// at its address: a stranger that answers under the id of the user's
/// adding device is one more device to try, and does not hide that one.
/// A device that is busy with another new device is asked again every
/// second, for up to [kJoinStepTimeout]; that runs no handshake, and is not
/// one of the three.
///
/// A stranger posing as a device that adds gets a guess at the digits from
/// every proof it is sent. So one set of digits is proved in [kJoinTries]
/// handshakes at most, over all its typings, those that run at the same
/// time included, for as long as digits work ([kJoinOpenFor]); then it is
/// refused at once ([JoinResult.newDigits]).
/// A typing in which no proof went out spends nothing.
///
/// Nothing it sends or gets is logged: not the digits, a share, a proof, a
/// session or the key.
class Joiner {
  Joiner({
    required this._app,
    required this._search,
    required this._client,
    this._lookFor = const Duration(seconds: 5),
    this._busyEvery = const Duration(seconds: 1),
    this._busyFor = kJoinStepTimeout,
    this._afterAdded,
    this._now = DateTime.now,
  });

  final AppController _app;
  final Search _search;
  final PeerClient _client;

  /// How long devices that are adding are looked for; one that is found
  /// is tried at once.
  final Duration _lookFor;

  /// How often a device that is busy with another new device is asked
  /// again, and for how long at most.
  final Duration _busyEvery;
  final Duration _busyFor;

  /// What is done once this device has the key: the app looks for its new
  /// devices, so that they are there at once.
  final Future<void> Function()? _afterAdded;

  final DateTime Function() _now;

  /// When each set of digits typed lately was proved in a handshake: kept
  /// only while it counts, for [kJoinOpenFor].
  final _proved = <String, List<DateTime>>{};

  /// How many sets of typed digits are kept now.
  @visibleForTesting
  int get digitsHeld => _proved.length;

  /// Lets go of every set of digits whose proofs no longer count.
  void _forgetOld() {
    final now = _now();
    _proved.removeWhere((_, proved) {
      proved.removeWhere((at) => now.difference(at) >= kJoinOpenFor);
      return proved.isEmpty;
    });
  }

  /// How many more handshakes [digits] may be proved in now.
  int _proofsLeft(String digits) {
    final now = _now();
    final proved = _proved[digits];
    if (proved == null) return kJoinTries;
    proved.removeWhere((at) => now.difference(at) >= kJoinOpenFor);
    if (proved.isEmpty) _proved.remove(digits);
    return kJoinTries - proved.length;
  }

  /// Adds this device with [digits], as the user typed them. On success
  /// this device keeps the key it was handed ([AppController.takeKey]) and
  /// stops at once: another device that is adding is left as it was.
  ///
  /// What the network does never comes out of here: a device that cannot
  /// be reached, or does not answer as it should, is one that did not
  /// work. Anything but six digits is [JoinResult.noMatch] at once, and
  /// digits that were proved too often are [JoinResult.newDigits] at once.
  Future<JoinResult> join(String digits) async {
    // Digits that no longer count are not kept, whatever is typed now.
    _forgetOld();
    final typed = cleanCode(digits);
    if (typed == null) return JoinResult.noMatch;
    if (_proofsLeft(typed) <= 0) return JoinResult.newDigits;
    final me = _app.settings.me;
    final waiting = <FoundDevice>[];
    final seen = <(String, Uri)>{};
    var looking = true;
    Completer<void>? wake;

    void poke() {
      final waker = wake;
      wake = null;
      waker?.complete();
    }

    final found = _search.joining().listen(
      (device) {
        // Each device once, whatever way it was found; never this one. The
        // same id at another address is another device.
        if (device.peer.id == me.id ||
            !seen.add((device.peer.id, device.address))) {
          return;
        }
        waiting.add(device);
        poke();
      },
      onError: (Object _) {},
      onDone: () {
        looking = false;
        poke();
      },
    );
    final enough = Timer(_lookFor, () {
      looking = false;
      poke();
    });
    final outcomes = <_Outcome>[];
    CircleKey? key;
    try {
      var tried = 0;
      while (key == null && tried < kJoinHostsToTry && _proofsLeft(typed) > 0) {
        if (waiting.isEmpty) {
          if (!looking) break;
          await (wake = Completer<void>()).future;
          continue;
        }
        final (outcome, ran, handed) = await _handshake(
          waiting.removeAt(0),
          typed,
          me,
        );
        outcomes.add(outcome);
        if (ran) tried++;
        key = handed;
      }
    } finally {
      enough.cancel();
      await found.cancel();
    }
    if (key != null) {
      // With the key here, no digits are of use any more: none is kept.
      _proved.clear();
      await _app.takeKey(key);
      final after = _afterAdded;
      if (after != null) unawaited(after());
      return JoinResult.added;
    }
    if (outcomes.contains(_Outcome.noMatch)) return JoinResult.noMatch;
    if (outcomes.contains(_Outcome.spent)) return JoinResult.newDigits;
    if (outcomes.every((outcome) => outcome == _Outcome.closed)) {
      return JoinResult.nobodyAdding;
    }
    return JoinResult.failed;
  }

  /// The handshake with [host], as [me] with [digits]: how it ended,
  /// whether it ran (the host answered the start with its share: from then
  /// on it is one of the three, however it ends), and the key, when it was
  /// handed over. While the host is busy, it is asked again.
  Future<(_Outcome, bool, CircleKey?)> _handshake(
    FoundDevice host,
    String digits,
    Peer me,
  ) async {
    final busy = Stopwatch()..start();
    while (true) {
      // A handshake of its own each time: SPAKE2 is never run twice.
      final guest = JoinGuest(digits: digits, me: me, host: host.peer);
      final (started, refused) = await _step(
        () => _client.joinStart(host.address, me, guest.share),
      );
      if (started == null) {
        if (refused == _Outcome.busy && busy.elapsed < _busyFor) {
          await Future<void>.delayed(_busyEvery);
          continue;
        }
        return (refused!, false, null);
      }
      final (key, failed) = await _step(() async {
        // Counted again, at once before the proof: another typing of the
        // same digits may have proved them meanwhile, while this one waited
        // for its start. The host counts a handshake left here as dropped.
        if (_proofsLeft(digits) <= 0) throw const _Spent();
        final confirm = guest.confirmFor(started);
        // From here on the host can check a guess at the digits against
        // the proof: it counts, however the handshake ends.
        (_proved[digits] ??= []).add(_now());
        return guest.open(
          await _client.joinFinish(host.address, started.session, confirm),
        );
      });
      return (failed ?? _Outcome.added, true, key);
    }
  }

  /// What [step] gives, or how the device refused it or failed. Only what
  /// a step of adding is known to throw is caught; anything else is a
  /// fault of this program, and goes on.
  static Future<(T?, _Outcome?)> _step<T extends Object>(
    Future<T> Function() step,
  ) async {
    try {
      return (await step(), null);
    } on JoinNoMatch {
      return (null, _Outcome.noMatch);
    } on JoinClosed {
      return (null, _Outcome.closed);
    } on JoinBusy {
      return (null, _Outcome.busy);
    } on _Spent {
      return (null, _Outcome.spent);
    } on IOException {
      // Unreachable, no TLS, or another status: SocketException,
      // TlsException (HandshakeException among them), HttpException.
      return (null, _Outcome.failed);
    } on TimeoutException {
      return (null, _Outcome.failed);
    } on FormatException {
      // An answer that is not the step's.
      return (null, _Outcome.failed);
    }
  }
}
