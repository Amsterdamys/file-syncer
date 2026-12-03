import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:screensync_protocol/protocol.dart';

import 'controller.dart';
import 'finder.dart';
import 'l10n.dart';
import 'peer_client.dart';
import 'send_runner.dart';
import 'settings.dart';
import 'shell.dart';
import 'transfer.dart';

/// What waits to be sent because its device does not answer or is busy,
/// as the status shows it.
class Waiting {
  const Waiting({
    required this.targets,
    required this.count,
    required this.left,
    this.busy = false,
    this.vpn = false,
  });

  /// The names of the devices that are waited for, in the order in which
  /// the first send to each was made.
  final List<String> targets;

  /// How many sends wait.
  final int count;

  /// How long the send that runs out first still waits; never less than
  /// nothing.
  final Duration left;

  /// Every device that is waited for answered, and said it is busy.
  final bool busy;

  /// A VPN was on when a device couldn't be found.
  final bool vpn;

  /// The line that says whom the sends wait for, and why.
  String line(Strings s) {
    final names = targets.join(', ');
    if (vpn) return s.waitingVpn(names);
    return busy ? s.waitingBusy(names) : s.waitingFor(names);
  }

  /// What stands under it: how many sends, and for how long still.
  String detail(Strings s) => s.waitingDetail(count, left);
}

/// One thing the user sent: these files (or the one file a text travels
/// as), to the device that was chosen at that moment.
class _Send {
  _Send(this.files, this.kind, this.target, this.until);

  final List<File> files;
  final OfferKind kind;
  final SavedDevice target;

  /// Until when it waits for a device that does not answer or is busy.
  final DateTime until;

  /// Completes when the send is over, with how it went; with `null` when
  /// something went wrong that nobody planned for.
  final over = Completer<SendResult?>();
}

/// The sending side of a device: which devices are around, which one is
/// chosen, and the two things that can be sent to it (picked files and a
/// text).
///
/// What is sent goes into a queue. One send at a time is tried. A send
/// whose device does not answer, or is busy, stays in the queue and is
/// tried again every [retryEvery] for [waitFor]: the user opens the app
/// on the other device, and what waited goes by itself. Meanwhile more
/// can be sent, to that device (it goes after what waits for it) or to
/// another one (it goes at once).
class SendController extends ChangeNotifier {
  SendController({
    required this.app,
    required this.browse,
    required this.runner,
    required this.tempDir,
    this.now = DateTime.now,
    this.keepAwake,
    this.searchFor = const Duration(seconds: 3),
    this.progressEvery = const Duration(milliseconds: 200),
    this.waitFor = const Duration(minutes: 10),
    this.retryEvery = const Duration(seconds: 3),
  });

  /// Holds the settings, the chosen device among them.
  final AppController app;

  /// Starts a search for devices on the Wi-Fi.
  final Stream<FoundDevice> Function() browse;
  final SendRunner runner;

  /// Where a text waits as a file while it is being sent.
  final Directory tempDir;
  final DateTime Function() now;

  /// Keeps the screen on (`true`) while a send runs.
  final void Function(bool on)? keepAwake;

  /// How long one search for devices takes.
  final Duration searchFor;

  /// The shortest time between two redraws for the progress of a send: the
  /// network takes a piece far more often than anyone can read.
  final Duration progressEvery;

  /// How long a send waits for a device that does not answer or is busy,
  /// from the moment the send was made.
  final Duration waitFor;

  /// The pause after a try that did not reach its device, before the next.
  final Duration retryEvery;

  List<FoundDevice> _devices = const [];
  Future<void>? _search;
  String? _unsentText;

  /// Counts the texts that were sent, and names the one in [_unsentText].
  int _texts = 0;
  int _keptText = 0;
  String? _sending;
  Transfer? _progress;
  DateTime? _progressTold;
  (String Function(Strings s), DateTime)? _lastSent;
  bool _lastSentOk = true;
  bool _disposed = false;

  /// What was sent and is not over yet, in the order it was sent.
  final _queue = <_Send>[];

  /// The send the line on the screen is about: one that is being tried
  /// for the first time, or whose device has answered.
  _Send? _front;

  /// The send that is being tried right now, and the way to stop the try.
  _Send? _trying;
  CancelSignal? _cancel;

  /// The try under way was stopped to let another send go first, not by
  /// the user: its send stays in the queue.
  bool _makeWay = false;

  /// The devices whose last try ended with "not found" or "busy", each
  /// with how that try ended. A try for one of them shows nothing until
  /// the device answers.
  final _away = <String, SendResult>{};

  /// Of those, the ones tried less than [retryEvery] ago, each with the
  /// timer that ends its rest.
  final _resting = <String, Timer>{};

  /// Wakes the loop that has nothing to try at the moment.
  Completer<void>? _wake;
  bool _working = false;
  bool _awake = false;

  /// The devices the last search found, by name, without this one.
  List<FoundDevice> get devices => _devices;

  bool get searching => _search != null;

  /// The device files are sent to, once one was chosen.
  SavedDevice? get target => app.settings.target;

  /// The text of the last "Send text" that didn't arrive, to offer again.
  String? get unsentText => _unsentText;

  /// Whether a send is in front: it is looking for its device for the
  /// first time, is asked about there, or travels. Sends that only wait
  /// don't count.
  bool get running => _front != null;

  /// The line to show for the send in front.
  String? get sending => _sending;

  /// How far the files of the send in front are, how fast they go and how
  /// long they still take; `null` when no files are going out.
  Transfer? get progress => _progress;

  /// Whether there is a send in front to stop.
  bool get canCancel => _front != null;

  /// Stops the send in front, wherever it stands. The file that is going
  /// out is dropped by the receiver; the files that went through stay
  /// there. What waits goes on waiting. Nothing when no send is in front.
  void cancel() {
    final front = _front;
    if (front == null) return;
    if (_trying == front) {
      _cancel?.cancel();
      return;
    }
    // Its turn has not come yet (a try for another device is still
    // ending): there is nothing to stop, it just never starts.
    _finish(front, _resultOf(front, SendEnd.cancelled));
    _wakeUp();
  }

  /// The sends that wait for their devices; `null` when none does.
  Waiting? get waiting {
    final waits = [
      for (final send in _queue)
        if (send != _front) send,
    ];
    if (waits.isEmpty) return null;
    final ids = {for (final send in waits) send.target.id};
    final soonest = waits
        .map((send) => send.until)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final left = soonest.difference(now());
    return Waiting(
      targets: {for (final send in waits) send.target.name}.toList(),
      count: waits.length,
      left: left.isNegative ? Duration.zero : left,
      busy: ids.every((id) => _away[id]?.end == SendEnd.busy),
      vpn: ids.any((id) => _away[id]?.vpn ?? false),
    );
  }

  /// Gives up everything that waits. The send in front, if there is one,
  /// goes on.
  void cancelWaiting() {
    final waits = [
      for (final send in _queue)
        if (send != _front) send,
    ];
    if (waits.isEmpty) return;
    // A try that shows nothing is of a send that waits: it is stopped,
    // and finds its send gone when it comes back.
    if (_front == null) _cancel?.cancel();
    // The oldest last: its line is the one that stays on the screen.
    for (final send in waits.reversed) {
      _finish(send, _resultOf(send, SendEnd.cancelled));
    }
    _wakeUp();
  }

  /// How the last send ended, and when.
  (String, DateTime)? get lastSent => switch (_lastSent) {
    (final line, final at) => (line(app.strings), at),
    null => null,
  };

  /// Whether the last send went through; false when it ended with
  /// something to put right.
  bool get lastSentOk => _lastSentOk;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  /// Ends what runs and what waits: nothing is tried after this.
  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _cancel?.cancel();
    for (final timer in _resting.values) {
      timer.cancel();
    }
    _resting.clear();
    for (final send in [..._queue]) {
      if (!send.over.isCompleted) send.over.complete(null);
    }
    _queue.clear();
    _letSleep();
    _wakeUp();
    super.dispose();
  }

  /// Looks for devices on the Wi-Fi. With nothing chosen yet and exactly one
  /// device found, that device is chosen. A chosen device that is found
  /// under a new name or address is remembered that way.
  Future<void> search() {
    final already = _search;
    if (already != null) return already;
    final started = _search = _doSearch().whenComplete(() {
      _search = null;
      _changed();
    });
    _changed();
    return started;
  }

  Future<void> _doSearch() async {
    List<FoundDevice> found;
    try {
      found = await collect(
        browse(),
        self: app.settings.id,
        timeout: searchFor,
      );
    } catch (_) {
      found = const [];
    }
    _devices = found;
    final chosen = target;
    if (chosen == null) {
      if (found.length == 1) await choose(found.single);
      return;
    }
    final same = found.where((d) => d.peer.id == chosen.id).firstOrNull;
    if (same != null &&
        (same.peer.name != chosen.name || same.address != chosen.address)) {
      await app.setTarget(_saved(same));
    }
  }

  static SavedDevice _saved(FoundDevice device) => SavedDevice(
    id: device.peer.id,
    name: device.peer.name,
    address: device.address,
  );

  /// Makes [device] the one files are sent to.
  Future<void> choose(FoundDevice device) async {
    await app.setTarget(_saved(device));
    _changed();
  }

  /// Sends the files the user picked, and returns when that is over: at
  /// once if their device is there, after the wait if it is not. Copies
  /// made only for sending are deleted afterwards.
  Future<void> sendFiles(List<PickedFile> files) async {
    try {
      if (files.isEmpty) return;
      await _send([for (final f in files) f.file], OfferKind.files);
    } finally {
      for (final picked in files.where((f) => f.temporary)) {
        try {
          await picked.file.delete();
        } on FileSystemException {
          // Already gone.
        }
      }
    }
  }

  /// Sends [text] as a `.txt` file named after this moment. Nothing is left
  /// on this device.
  ///
  /// While the text is on its way, or waits for its device, the box it
  /// was typed into is empty for the next one. A text that did not arrive
  /// is back in the box ([unsentText]), so that it doesn't cost the typing;
  /// of several, the one typed last.
  Future<void> sendText(String text) async {
    if (text.trim().isEmpty) return;
    final number = ++_texts;
    _unsentText = null;
    void keep() {
      if (number < _keptText) return;
      _keptText = number;
      _unsentText = text;
    }

    if (target == null) {
      keep();
      return _noTarget();
    }
    if (utf8.encode(text).length > kMaxTextBytes) {
      keep();
      return _ended((s) => s.textTooLong);
    }
    Directory? holder;
    try {
      holder = await tempDir.createTemp('text');
      final file = File('${holder.path}/${app.strings.textFileName(now())}');
      await file.writeAsString(text, flush: true);
      final result = await _send([file], OfferKind.text);
      if (result?.end != SendEnd.done || result?.sent != 1) keep();
      _changed();
    } on FileSystemException {
      keep();
      _ended((s) => s.wentWrong);
    } finally {
      try {
        await holder?.delete(recursive: true);
      } on FileSystemException {
        // Already gone.
      }
    }
  }

  void _noTarget() => _ended((s) => s.chooseDeviceFirst);

  void _ended(String Function(Strings s) line) {
    _lastSent = (line, now());
    _lastSentOk = false;
    _changed();
  }

  /// Puts [files] into the queue for the chosen device and returns how
  /// that send went, once it is over.
  Future<SendResult?> _send(List<File> files, OfferKind kind) {
    final chosen = target;
    if (chosen == null) {
      _noTarget();
      return Future.value(null);
    }
    if (_disposed) return Future.value(null);
    final id = chosen.id;
    // Nothing waits for this device and nothing says it is away: it may
    // be right here, and its send must not stand behind a try for a
    // device that is not.
    final mayBeHere =
        !_away.containsKey(id) && !_queue.any((s) => s.target.id == id);
    final send = _Send(files, kind, chosen, now().add(waitFor));
    _queue.add(send);
    if (!_awake) {
      _awake = true;
      keepAwake?.call(true);
    }
    if (mayBeHere && _front == null) {
      // It is the send in front from this moment, not one more that
      // waits; a try that shows nothing makes way for it.
      _front = send;
      _sending = app.strings.looking(chosen.name);
      if (_trying != null) {
        _makeWay = true;
        _cancel?.cancel();
      }
    }
    _wakeUp();
    unawaited(_work());
    _changed();
    return send.over.future;
  }

  /// Tries the sends of the queue, one at a time, until it is empty.
  Future<void> _work() async {
    if (_working) return;
    _working = true;
    try {
      while (_queue.isNotEmpty && !_disposed) {
        final send = _next();
        if (send == null) {
          final wake = _wake = Completer<void>();
          await wake.future;
          continue;
        }
        await _try(send);
      }
    } finally {
      _working = false;
    }
  }

  void _wakeUp() {
    final wake = _wake;
    _wake = null;
    if (wake != null && !wake.isCompleted) wake.complete();
  }

  /// The send to try now, or `null` when every device that is waited for
  /// was tried a moment ago. Of each device only the oldest send can be
  /// tried: the order of sending is the order of arriving. A device that
  /// is not known to be away comes first.
  _Send? _next() {
    final oldest = <String, _Send>{};
    for (final send in _queue) {
      oldest.putIfAbsent(send.target.id, () => send);
    }
    for (final send in oldest.values) {
      if (!_away.containsKey(send.target.id)) return send;
    }
    for (final send in oldest.values) {
      if (!_resting.containsKey(send.target.id)) return send;
    }
    return null;
  }

  /// One try of [send]. For a device that was not there a moment ago the
  /// try shows nothing, and the waiting stays on the screen, until the
  /// device answers; then, and for any other device from the start, the
  /// send is the one in front.
  Future<void> _try(_Send send) async {
    final id = send.target.id;
    final cancel = _cancel = CancelSignal();
    _trying = send;
    final pace = Pace();
    var reached = false;
    void show(String line) {
      if (_disposed || !_queue.contains(send)) return;
      _front = send;
      _sending = line;
      _changed();
    }

    if (!_away.containsKey(id)) show(app.strings.looking(send.target.name));
    SendResult? result;
    try {
      result = await runner.run(
        send.files,
        kind: send.kind,
        target: send.target,
        cancel: cancel,
        onStatus: (status) {
          if (_front != send) {
            // Still looking, in silence.
            if (!reached) return;
            // It answered: it is no longer away, whatever comes of this.
            _away.remove(id);
          }
          show(status);
        },
        onProgress: (progress) {
          if (_front != send) return;
          final at = now();
          pace.at(progress.sent, at);
          _progress = pace.transfer(done: progress.sent, total: progress.bytes);
          final told = _progressTold;
          if (told != null && at.difference(told) < progressEvery) return;
          _progressTold = at;
          _changed();
        },
        onReached: (address) async {
          reached = true;
          // Under the name it has now: a search may have renamed it.
          final current = target;
          if (current == null || current.id != id) return;
          if (current.address == address) return;
          await app.setTarget(
            SavedDevice(id: current.id, name: current.name, address: address),
          );
        },
      );
    } catch (_) {
      // Whatever went wrong, the screen must not stay on a progress line.
      result = null;
    } finally {
      if (_trying == send) _trying = null;
      if (_cancel == cancel) _cancel = null;
    }
    final madeWay = _makeWay;
    _makeWay = false;
    // Given up while it was tried, or the app is closing.
    if (_disposed || !_queue.contains(send)) return;
    if (result == null) {
      _finish(send, null);
      return;
    }
    if (madeWay && result.end == SendEnd.cancelled) {
      // It stays where it is in the queue, and is tried again right after
      // the send it made way for.
      _changed();
      return;
    }
    if (result.end != SendEnd.notFound && result.end != SendEnd.busy) {
      _away.remove(id);
      _finish(send, result);
      return;
    }

    // The device is not there, or busy. Every send for it whose time is
    // up ends the way this try did; the others wait, and the device is
    // left alone for a moment.
    _away[id] = result;
    if (_front == send) _leaveFront();
    final at = now();
    final late = [
      for (final other in _queue)
        if (other.target.id == id && !at.isBefore(other.until)) other,
    ];
    // The oldest last: its line is the one that stays on the screen.
    for (final other in late.reversed) {
      _finish(other, _resultOf(other, result.end, vpn: result.vpn));
    }
    if (_queue.any((s) => s.target.id == id)) {
      _resting[id]?.cancel();
      _resting[id] = Timer(retryEvery, () {
        _resting.remove(id);
        _wakeUp();
      });
    }
    _changed();
  }

  /// How [send] ended when it never got to its device.
  static SendResult _resultOf(_Send send, SendEnd end, {bool vpn = false}) =>
      SendResult(
        end: end,
        kind: send.kind,
        target: send.target.name,
        total: send.files.length,
        sent: 0,
        failed: 0,
        vpn: vpn,
      );

  void _leaveFront() {
    _front = null;
    _sending = null;
    _progress = null;
    _progressTold = null;
  }

  /// Takes [send] out of the queue and says how it went: [result], or
  /// that something went wrong when there is none. With the last send
  /// gone the device may sleep again, and that is so before whoever sent
  /// it hears that it is over.
  void _finish(_Send send, SendResult? result) {
    _queue.remove(send);
    if (_front == send) _leaveFront();
    final id = send.target.id;
    if (!_queue.any((s) => s.target.id == id)) {
      _away.remove(id);
      _resting.remove(id)?.cancel();
    }
    _lastSent = (result?.message ?? (s) => s.wentWrong, now());
    _lastSentOk = result?.ok ?? false;
    if (_queue.isEmpty) _letSleep();
    _changed();
    if (!send.over.isCompleted) send.over.complete(result);
  }

  void _letSleep() {
    if (!_awake) return;
    _awake = false;
    keepAwake?.call(false);
  }
}
