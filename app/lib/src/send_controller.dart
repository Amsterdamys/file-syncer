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
    this.since,
    this.busy = const [],
    this.vpn = false,
  });

  /// The names of the devices that are waited for, in the order in which
  /// the first send to each was made.
  final List<String> targets;

  /// How many sends wait.
  final int count;

  /// How long the device whose time runs out first is still waited for;
  /// never less than nothing.
  final Duration left;

  /// When the oldest of the sends that wait was made. What failed since
  /// then is said with the waiting, or nobody would hear of it.
  final DateTime? since;

  /// Those of [targets] that answered, and said they are busy.
  final List<String> busy;

  /// A VPN was on when a device couldn't be found.
  final bool vpn;

  /// The line that says whom the sends wait for, and why. A device that
  /// is busy gets free by itself: when others don't answer at all, the
  /// line is about those, because they need the user.
  String line(Strings s) {
    if (vpn) return s.waitingVpn(targets);
    final silent = [
      for (final name in targets)
        if (!busy.contains(name)) name,
    ];
    return silent.isEmpty ? s.waitingBusy(targets) : s.waitingFor(silent);
  }

  /// What stands under it: how many sends, and for how long still.
  String detail(Strings s) => s.waitingDetail(count, left);
}

/// Where the send that a popup shows stands.
enum SendPhase {
  /// The files are chosen and listed; nothing is sent until the user
  /// says so.
  choosing,

  /// It is the send in front: looking for its device, asked about there,
  /// or travelling.
  underWay,

  /// It waits: for its device, or behind a send that travels.
  waiting,

  /// It is over.
  over,
}

/// What the popup of a send shows: the list of chosen files before they
/// are sent, or one send from then on.
class SendView {
  const SendView({
    required this.target,
    required this.files,
    required this.phase,
    this.line,
    this.detail,
    this.ok = false,
  });

  /// The name of the device the files are for.
  final String target;
  final List<FileView> files;
  final SendPhase phase;

  /// What it says above the files: the line the status has for this
  /// send. Nothing while the files are only chosen.
  final String Function(Strings s)? line;

  /// What stands under that line while the send waits for its device.
  final String Function(Strings s)? detail;

  /// Once it is over: whether everything went.
  final bool ok;

  /// All the files together.
  int get bytes => files.fold(0, (all, file) => all + file.bytes);
}

/// One file of a send, while the send exists.
class _Row {
  _Row(this.name, this.bytes);

  final String name;
  final int bytes;
  FileStage stage = FileStage.waiting;
  int sent = 0;
  Pace pace = Pace();
  Transfer? progress;

  /// As before the first try.
  void reset() {
    stage = FileStage.waiting;
    sent = 0;
    pace = Pace();
    progress = null;
  }

  FileView get view => FileView(
    name: name,
    bytes: bytes,
    stage: stage,
    through: sent,
    progress: progress,
  );
}

/// The files the user chose and has not sent yet.
class _Draft {
  _Draft(this.target, this.files, this.sizes);

  final SavedDevice target;
  final List<PickedFile> files;
  final List<int> sizes;
}

/// One thing the user sent: these files (or the one file a text travels
/// as), to the device that was chosen at that moment.
class _Send {
  _Send(this.files, this.kind, this.target, this.made, this.until, this.rows);

  final List<File> files;
  final OfferKind kind;
  final SavedDevice target;

  /// Its files, for a popup; none for a text.
  final List<_Row> rows;

  /// Once it is over: how it went, in words, and whether all of it went.
  bool ended = false;
  String Function(Strings s) message = _nothing;
  bool ok = false;

  static String _nothing(Strings s) => '';

  /// When the user sent it.
  final DateTime made;

  /// Until when it waits for a device that does not answer or is busy:
  /// the same moment for every send to one device, moved on by each new
  /// send to it.
  DateTime until;

  /// Whether it has waited for a device that did not answer, or was
  /// busy, since its popup last opened by itself: when it then reaches
  /// its device, the popup opens.
  bool waited = false;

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
    this.closeAfter = const Duration(seconds: 2),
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

  /// How long the popup of a send that went well stays before it closes
  /// by itself.
  final Duration closeAfter;

  List<FoundDevice> _devices = const [];
  Future<void>? _search;
  String? _unsentText;

  /// Counts the texts that were sent; [_keptText] is the number of the
  /// one in [_unsentText], and 0 while the box is empty.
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

  /// The files that are chosen and not sent yet: the list a popup shows
  /// before anything else it could show.
  _Draft? _draft;

  /// The send a popup shows, and those that get it, in this order, when
  /// what is shown is closed: a send that had the popup when a list was
  /// sent over it, and sends whose device answered while something else
  /// was shown.
  _Send? _shown;
  final _wanting = <_Send>[];

  /// Closes the popup of a send that went well.
  Timer? _closing;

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
      since: waits.first.made,
      busy: {
        for (final send in waits)
          if (_away[send.target.id]?.end == SendEnd.busy) send.target.name,
      }.toList(),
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

  /// What the popup of a send shows, or `null` when there is none: the
  /// list of the files that were chosen, until they are sent or given
  /// up; after that the send they became, until it is closed, or over
  /// with everything through.
  ///
  /// A popup that was closed opens again by itself only when a send that
  /// waited reaches its device; and by [showCurrent].
  SendView? get shown {
    final draft = _draft;
    if (draft != null) {
      return SendView(
        target: draft.target.name,
        files: [
          for (final (i, picked) in draft.files.indexed)
            FileView(name: fileName(picked.file), bytes: draft.sizes[i]),
        ],
        phase: SendPhase.choosing,
      );
    }
    final send = _shown;
    if (send == null) return null;
    final name = send.target.name;
    final files = [for (final row in send.rows) row.view];
    if (send.ended) {
      return SendView(
        target: name,
        files: files,
        phase: SendPhase.over,
        line: send.message,
        ok: send.ok,
      );
    }
    if (send == _front) {
      final line = _sending ?? '';
      return SendView(
        target: name,
        files: files,
        phase: SendPhase.underWay,
        line: (_) => line,
      );
    }
    final away = _away[send.target.id];
    if (away == null && (_front != null || _trying != null)) {
      // Its device is not known to be away: it stands behind the send
      // that travels.
      return SendView(
        target: name,
        files: files,
        phase: SendPhase.waiting,
        line: (s) => s.afterTransfer,
      );
    }
    final left = send.until.difference(now());
    final waiting = Waiting(
      targets: [name],
      count: 1,
      left: left.isNegative ? Duration.zero : left,
      busy: [if (away?.end == SendEnd.busy) name],
      vpn: away?.vpn ?? false,
    );
    return SendView(
      target: name,
      files: files,
      phase: SendPhase.waiting,
      line: waiting.line,
      detail: waiting.detail,
    );
  }

  /// Lists [picked] for the device that is chosen, for the user to look
  /// at: nothing is sent before [sendPrepared]. A list that is already
  /// shown gives way to this one.
  Future<void> prepare(List<PickedFile> picked) async {
    if (picked.isEmpty) return;
    final chosen = target;
    if (chosen == null || _disposed) {
      _deleteCopies(picked);
      if (!_disposed) _noTarget();
      return;
    }
    final sizes = <int>[];
    for (final file in picked) {
      try {
        sizes.add(await file.file.length());
      } on FileSystemException {
        // Gone since it was picked: it will not go, and says so then.
        sizes.add(0);
      }
    }
    if (_disposed) return _deleteCopies(picked);
    final old = _draft;
    if (old != null) _deleteCopies(old.files);
    _draft = _Draft(chosen, [...picked], sizes);
    _changed();
  }

  /// Takes the file at [index] out of the list: it is not sent. With the
  /// last file gone the list is given up.
  void leaveOut(int index) {
    final draft = _draft;
    if (draft == null || index < 0 || index >= draft.files.length) return;
    _deleteCopies([draft.files.removeAt(index)]);
    draft.sizes.removeAt(index);
    if (draft.files.isEmpty) return closeShown();
    _changed();
  }

  /// Sends the files of the list, and returns when that send is over.
  /// The popup goes on with it. Nothing without a list.
  Future<void> sendPrepared() async {
    final draft = _draft;
    if (draft == null) return;
    // The list is gone and the send is shown before anyone is told: the
    // popup turns from the one into the other and never leaves.
    _draft = null;
    final files = draft.files;
    // To the device the list names, as it is known now: a search may
    // have renamed it or found it at another address.
    final current = target;
    final to = current != null && current.id == draft.target.id
        ? current
        : draft.target;
    try {
      final send = _enqueue(
        [for (final picked in files) picked.file],
        OfferKind.files,
        sizes: draft.sizes,
        to: to,
        show: true,
      );
      if (send == null) {
        _changed();
        return;
      }
      await send.over.future;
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

  /// Closes the popup. A list of chosen files is given up with it:
  /// nothing of it is sent. A send goes on, and waits on, without it.
  void closeShown() {
    final draft = _draft;
    if (draft != null) {
      _draft = null;
      _deleteCopies(draft.files);
      // What stood under the list and went well meanwhile has nothing
      // left to say.
      final under = _shown;
      if (under != null && under.ended && under.ok) {
        _closing?.cancel();
        _shown = null;
      }
    } else if (_shown != null) {
      _closing?.cancel();
      _shown = null;
    } else {
      return;
    }
    _showNext();
    _changed();
  }

  /// Ends the send the popup shows, wherever it stands, and no other.
  /// On a list of chosen files it is [closeShown].
  void stopShown() {
    if (_draft != null) return closeShown();
    final send = _shown;
    if (send == null || send.ended) return;
    if (send == _front) return cancel();
    // It waits. A try that shows nothing may be under way for it: that is
    // stopped, and finds its send gone when it comes back.
    if (_trying == send) _cancel?.cancel();
    _finish(send, _resultOf(send, SendEnd.cancelled));
    _wakeUp();
  }

  /// The send [showCurrent] is about: the one in front, or else the
  /// oldest that waits. A text has no popup.
  _Send? get _current {
    final front = _front;
    return front != null && front.kind == OfferKind.files
        ? front
        : _queue
              .where((s) => s != front && s.kind == OfferKind.files)
              .firstOrNull;
  }

  /// Whether [showCurrent] would open anything: files are under way or
  /// wait, and their popup was put away.
  bool get canShowCurrent {
    if (_draft != null) return false;
    final send = _current;
    return send != null && send != _shown;
  }

  /// Opens the popup for the send in front, or else for the oldest that
  /// waits. Nothing for a text, which has no popup, and nothing while a
  /// list of chosen files is shown.
  void showCurrent() {
    if (_draft != null) return;
    final send = _current;
    if (send == null || send == _shown) return;
    _closing?.cancel();
    _shown = send;
    _wanting.remove(send);
    _changed();
  }

  /// A send that waited has reached its device: its popup opens, or
  /// waits its turn behind what is shown and not dealt with. What is
  /// shown and went well has nothing left to say, and makes way.
  void _reopen(_Send send) {
    if (send.kind != OfferKind.files || send == _shown) return;
    final shown = _shown;
    if (shown == null || (shown.ended && shown.ok)) {
      _closing?.cancel();
      _shown = send;
      _wanting.remove(send);
    } else if (!_wanting.contains(send)) {
      _wanting.add(send);
    }
  }

  /// With nothing shown, the first send that waits for the popup and is
  /// still under way gets it.
  void _showNext() {
    if (_shown != null) return;
    _wanting.removeWhere((send) => send.ended || !_queue.contains(send));
    if (_wanting.isNotEmpty) _shown = _wanting.removeAt(0);
  }

  /// Deletes those of [files] that are copies made only for sending.
  static void _deleteCopies(List<PickedFile> files) {
    for (final picked in files.where((f) => f.temporary)) {
      try {
        picked.file.deleteSync();
      } on FileSystemException {
        // Already gone.
      }
    }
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
    _closing?.cancel();
    final draft = _draft;
    _draft = null;
    if (draft != null) _deleteCopies(draft.files);
    _shown = null;
    _wanting.clear();
    _letSleep();
    _wakeUp();
    super.dispose();
  }

  /// The app has come to the front: a phone's app opened again, a
  /// computer's window made the active one. The devices are looked for
  /// again, in the background and without a word, so that the chosen one
  /// is known where it is now: its address changes, and a device that
  /// sleeps is reached only at the address it was last seen at. Not
  /// before this device has its code: until then it finds nobody.
  void cameToFront() {
    if (!app.settings.codeChosen) return;
    unawaited(search());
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
  ///
  /// [draft] is what the box showed when it was opened. A text that came
  /// back into the box since then was never seen there: sending another
  /// one leaves it where it is. Without [draft] the box is taken to have
  /// shown what it holds.
  Future<void> sendText(String text, {String? draft}) async {
    if (text.trim().isEmpty) return;
    final number = ++_texts;
    if (draft == null || _unsentText == draft || _unsentText == text) {
      _unsentText = null;
      _keptText = 0;
    }
    void keep() {
      // An empty box takes any text; a full one only a later text.
      if (_unsentText != null && number < _keptText) return;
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
  Future<SendResult?> _send(List<File> files, OfferKind kind) =>
      _enqueue(files, kind)?.over.future ?? Future.value(null);

  /// Puts [files] into the queue for the chosen device, or for [to];
  /// `null` when there is no device (which is then said) or the app is
  /// closing. [sizes] are the files' sizes when they are known already.
  /// With [show] the popup shows this send from the first moment.
  _Send? _enqueue(
    List<File> files,
    OfferKind kind, {
    List<int>? sizes,
    SavedDevice? to,
    bool show = false,
  }) {
    final chosen = to ?? target;
    if (chosen == null) {
      _noTarget();
      return null;
    }
    if (_disposed) return null;
    final id = chosen.id;
    // Nothing waits for this device and nothing says it is away: it may
    // be right here, and its send must not stand behind a try for a
    // device that is not.
    final mayBeHere =
        !_away.containsKey(id) && !_queue.any((s) => s.target.id == id);
    final made = now();
    final until = made.add(waitFor);
    // Everything that waits for this device waits as long as its newest
    // send: whoever sends more to a device still wants what waits for it,
    // and one end for all of it is one line the user can understand.
    for (final other in _queue) {
      if (other.target.id == id) other.until = until;
    }
    final send = _Send(files, kind, chosen, made, until, [
      if (kind == OfferKind.files)
        for (final (i, file) in files.indexed)
          _Row(fileName(file), sizes?[i] ?? _sizeNow(file)),
    ]);
    // Its device does not answer: it waits with the others, and its
    // popup opens when it gets there.
    send.waited = _away.containsKey(id);
    if (show) {
      // A send that had the popup under the list and is still under way
      // gets it back after this one.
      final under = _shown;
      if (under != null && !under.ended && !_wanting.contains(under)) {
        _wanting.insert(0, under);
      }
      _closing?.cancel();
      _shown = send;
    }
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
    return send;
  }

  static int _sizeNow(File file) {
    try {
      return file.lengthSync();
    } on FileSystemException {
      // Gone since it was picked: it will not go, and says so then.
      return 0;
    }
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

  /// [device] with the address it is known at now. A send keeps the device
  /// as it was when the send was made; while it waits, a search may have
  /// found that device somewhere else, or the user may have chosen it
  /// again. A device that is no longer the chosen one stays as it was.
  SavedDevice _whereNow(SavedDevice device) {
    final chosen = target;
    final address = chosen?.address;
    if (chosen == null || chosen.id != device.id || address == null) {
      return device;
    }
    return SavedDevice(id: device.id, name: device.name, address: address);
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
    for (final row in send.rows) {
      row.reset();
    }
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
        target: _whereNow(send.target),
        cancel: cancel,
        onStatus: (status) {
          if (_front != send) {
            // Still looking, in silence.
            if (!reached) return;
            // It answered: it is no longer away, whatever comes of this.
            _away.remove(id);
          }
          if (reached && send.waited) {
            // What waited for this device is there now: once.
            send.waited = false;
            _reopen(send);
          }
          show(status);
        },
        onFile: (index, stage, sent) {
          if (index < 0 || index >= send.rows.length) return;
          final row = send.rows[index];
          final moved = row.stage != stage;
          row
            ..stage = stage
            ..sent = sent;
          if (stage == FileStage.going) {
            row.pace.at(sent, now());
            row.progress = row.pace.transfer(done: sent, total: row.bytes);
          } else {
            row.progress = null;
          }
          // How far a file is, is drawn with the whole send, which is
          // told right after this; where it stands, at once.
          if (moved) _changed();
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
    if (cancel.cancelled && !madeWay) {
      // The user stopped this try just as it found nobody: stopped is
      // stopped, the send does not go on to wait.
      _finish(send, _resultOf(send, SendEnd.cancelled));
      return;
    }

    // The device is not there, or busy. Every send for it whose time is
    // up ends the way this try did; the others wait, and the device is
    // left alone for a moment.
    _away[id] = result;
    for (final other in _queue) {
      if (other.target.id == id) other.waited = true;
    }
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
    final message = result?.message ?? (s) => s.wentWrong;
    send
      ..ended = true
      ..message = message
      ..ok = result?.ok ?? false;
    for (final row in send.rows) {
      row.progress = null;
    }
    _wanting.remove(send);
    if (_shown == send && send.ok) {
      // Everything went: nothing to deal with, so it goes by itself.
      _closing?.cancel();
      _closing = Timer(closeAfter, () {
        if (_shown != send) return;
        _shown = null;
        _showNext();
        _changed();
      });
    }
    _lastSent = (message, now());
    _lastSentOk = send.ok;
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
