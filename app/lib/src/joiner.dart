import 'dart:async';
import 'dart:io';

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
}

/// How one adding device answered: [busy] when it was busy for longer than
/// it is waited for, or when it said so to a finish.
enum _Outcome { added, noMatch, closed, busy, failed }

/// The new device's side of **Add to my devices**: with the six digits
/// that a device of the user's shows under **Add a device**, it finds the
/// devices that are adding, by their announcement or by asking, and runs
/// the handshake with each until one hands its key over.
///
/// For one typing of the digits it runs a handshake with [kJoinHostsToTry]
/// devices at most, each with a handshake of its own: a stranger posing as
/// a device that adds gets a guess at the digits from each. A device that
/// is busy with another new device is asked again every second, for up to
/// [kJoinStepTimeout]; that runs no handshake, and is not one of the three.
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

  /// Adds this device with [digits], as the user typed them. On success
  /// this device keeps the key it was handed ([AppController.takeKey]) and
  /// stops at once: another device that is adding is left as it was.
  ///
  /// What the network does never comes out of here: a device that cannot
  /// be reached, or does not answer as it should, is one that did not
  /// work. Anything but six digits is [JoinResult.noMatch] at once.
  Future<JoinResult> join(String digits) async {
    final typed = cleanCode(digits);
    if (typed == null) return JoinResult.noMatch;
    final me = _app.settings.me;
    final waiting = <FoundDevice>[];
    final seen = <String>{};
    var looking = true;
    Completer<void>? wake;

    void poke() {
      final waker = wake;
      wake = null;
      waker?.complete();
    }

    final found = _search.joining().listen(
      (device) {
        // Each device once, whatever way it was found; never this one.
        if (device.peer.id == me.id || !seen.add(device.peer.id)) return;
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
      while (key == null && tried < kJoinHostsToTry) {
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
      await _app.takeKey(key);
      final after = _afterAdded;
      if (after != null) unawaited(after());
      return JoinResult.added;
    }
    if (outcomes.contains(_Outcome.noMatch)) return JoinResult.noMatch;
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
      final (key, failed) = await _step(
        () async => guest.open(
          await _client.joinFinish(
            host.address,
            started.session,
            guest.confirmFor(started),
          ),
        ),
      );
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
