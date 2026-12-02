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

/// The sending side of a device: which devices are around, which one is
/// chosen, and the two things that can be sent to it (picked files and a
/// text).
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

  List<FoundDevice> _devices = const [];
  Future<void>? _search;
  bool _running = false;
  String? _unsentText;
  String? _sending;
  Transfer? _progress;
  DateTime? _progressTold;
  CancelSignal? _cancel;
  (String Function(Strings s), DateTime)? _lastSent;
  bool _lastSentOk = true;
  bool _disposed = false;

  /// The devices the last search found, by name, without this one.
  List<FoundDevice> get devices => _devices;

  bool get searching => _search != null;

  /// The device files are sent to, once one was chosen.
  SavedDevice? get target => app.settings.target;

  /// The text of the last "Send text" that didn't arrive, to offer again.
  String? get unsentText => _unsentText;

  bool get running => _running;

  /// The line to show while a send runs.
  String? get sending => _sending;

  /// How far the files of the running send are, how fast they go and how
  /// long they still take; `null` when no files are going out.
  Transfer? get progress => _progress;

  /// Whether there is a send to stop.
  bool get canCancel => _cancel != null;

  /// Stops the send that runs, wherever it stands. The file that is going
  /// out is dropped by the receiver; the files that went through stay
  /// there. Nothing when no send runs.
  void cancel() => _cancel?.cancel();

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

  @override
  void dispose() {
    _disposed = true;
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

  /// Sends the files the user picked. Copies made only for sending are
  /// deleted afterwards.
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
  Future<void> sendText(String text) async {
    if (text.trim().isEmpty) return;
    // Kept until it has arrived, so a failed send doesn't cost the typing.
    _unsentText = text;
    if (_running) return;
    if (target == null) return _noTarget();
    if (utf8.encode(text).length > kMaxTextBytes) {
      return _ended((s) => s.textTooLong);
    }
    Directory? holder;
    try {
      holder = await tempDir.createTemp('text');
      final file = File('${holder.path}/${app.strings.textFileName(now())}');
      await file.writeAsString(text, flush: true);
      final result = await _send([file], OfferKind.text);
      if (result?.end == SendEnd.done && result?.sent == 1) {
        _unsentText = null;
        _changed();
      }
    } on FileSystemException {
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

  /// One send at a time: a call while another send runs does nothing.
  Future<SendResult?> _send(List<File> files, OfferKind kind) async {
    if (_running) return null;
    final chosen = target;
    if (chosen == null) {
      _noTarget();
      return null;
    }
    _running = true;
    _sending = app.strings.looking(chosen.name);
    final cancel = _cancel = CancelSignal();
    final pace = Pace();
    _changed();
    keepAwake?.call(true);
    try {
      final result = await runner.run(
        files,
        kind: kind,
        target: chosen,
        cancel: cancel,
        onStatus: (status) {
          _sending = status;
          _changed();
        },
        onProgress: (progress) {
          final at = now();
          pace.at(progress.sent, at);
          _progress = pace.transfer(done: progress.sent, total: progress.bytes);
          final told = _progressTold;
          if (told != null && at.difference(told) < progressEvery) return;
          _progressTold = at;
          _changed();
        },
        onReached: (address) async {
          // Under the name it has now: a search may have renamed it.
          final current = target;
          if (current == null || current.id != chosen.id) return;
          if (current.address == address) return;
          await app.setTarget(
            SavedDevice(id: current.id, name: current.name, address: address),
          );
        },
      );
      _lastSent = (result.message, now());
      _lastSentOk = result.ok;
      return result;
    } catch (_) {
      // Whatever went wrong, the screen must not stay on a progress line.
      _lastSent = ((s) => s.wentWrong, now());
      _lastSentOk = false;
      return null;
    } finally {
      _running = false;
      _sending = null;
      _progress = null;
      _progressTold = null;
      _cancel = null;
      keepAwake?.call(false);
      _changed();
    }
  }
}
