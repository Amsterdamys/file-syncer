import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bonsoir/bonsoir.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

/// Makes this device findable by the others on the Wi-Fi.
///
/// One of the two seams between "reaching a device" and everything else;
/// the other is `browse` in `finder.dart`.
abstract class Announcer {
  /// Announces this device as [me] on [port], with [tag] telling which
  /// circle it is in, and, while [joining], that Add another device is open on
  /// it; without a [tag], as a device that is not set up. An announcement
  /// that is already running is replaced.
  /// [type] is what kind of device it says it is. With [sync] it says
  /// that it can be asked to receive a folder by itself (auto-sync).
  /// [onState] gets `true` once the device is findable and `false` when it
  /// stops being so.
  Future<void> start({
    required Peer me,
    required String? tag,
    required bool joining,
    required int port,
    required void Function(bool findable) onState,
    DeviceType type = DeviceType.unknown,
    bool sync = false,
  });

  /// Ends the announcement, if one is running.
  Future<void> stop();
}

/// What a device announces: its name, the version, its circle's [tag],
/// that it keeps the folders of what it is sent (`folders`), what [type]
/// of device it is (`type`, unless that is not known) and, only
/// while Add another device is open ([joining]), `join`. Never the code.
/// A device that has no key yet (no [tag]) says that it is not set up, in
/// place of a circle; there is nothing to add to it.
Map<String, String> announcement(
  Peer me,
  String? tag,
  bool joining, {
  DeviceType type = DeviceType.unknown,
  bool sync = false,
}) => {
  kNameKey: encodeName(me.name),
  kVersionKey: kVersion,
  if (tag == null) kSetUpKey: kNotSetUp else kCircleKey: tag,
  if (tag != null && joining) kJoinKey: '1',
  // It saves a file in the folder it comes with. A device that cannot
  // take files says nothing of it.
  if (tag != null) kFoldersKey: kKeepsFolders,
  // It answers the check for duplicates.
  if (tag != null) kChecksKey: kCanCheck,
  // It can be asked to receive a folder by itself. Said only by a
  // device that keeps the permissions: one that does not say it is
  // never sent anything of a rule.
  if (tag != null && sync) kSyncKey: kCanSync,
  // The picture the other devices show it with.
  if (tag != null) kTypeKey: ?type.wire,
};

/// Announces through a `dns-sd` child process (macOS). The child is started
/// again every [retryEvery] for as long as it keeps ending.
class DnsSdAnnouncer implements Announcer {
  /// Whether the announcement says that this device knows auto-sync.
  bool _sync = false;

  DnsSdAnnouncer({
    this.run = advertise,
    this.retryEvery = const Duration(seconds: 5),
    this.log = print,
  });

  final Future<Process> Function({
    required int port,
    required String name,
    Map<String, String> txt,
  })
  run;
  final Duration retryEvery;
  final void Function(String line) log;

  Process? _child;
  Timer? _retry;

  /// Counts announcements, so what an older one still reports is ignored.
  int _current = 0;

  @override
  Future<void> start({
    required Peer me,
    required String? tag,
    required bool joining,
    required int port,
    required void Function(bool findable) onState,
    DeviceType type = DeviceType.unknown,
    bool sync = false,
  }) async {
    _sync = sync;
    // Stopping makes this announcement the current one; a stop that comes
    // in while it is starting makes it an old one again.
    final mine = _current + 1;
    await stop();
    if (mine != _current) return;
    await _launch(mine, me, tag, joining, type, port, onState);
  }

  Future<void> _launch(
    int mine,
    Peer me,
    String? tag,
    bool joining,
    DeviceType type,
    int port,
    void Function(bool findable) onState,
  ) async {
    void again() {
      _retry = Timer(
        retryEvery,
        () => _launch(mine, me, tag, joining, type, port, onState),
      );
    }

    final Process process;
    try {
      process = await run(
        port: port,
        name: me.id,
        txt: announcement(me, tag, joining, type: type, sync: _sync),
      );
    } on ProcessException catch (e) {
      if (mine != _current) return;
      log('announce: ${e.message}');
      onState(false);
      again();
      return;
    }
    if (mine != _current) {
      process.kill();
      return;
    }
    _child = process;
    for (final output in [process.stdout, process.stderr]) {
      output.transform(utf8.decoder).transform(const LineSplitter()).listen((
        line,
      ) {
        if (mine != _current) return;
        log('dns-sd: $line');
        if (line.contains('Name now registered and active')) {
          onState(true);
        } else if (line.contains('failed')) {
          onState(false);
        }
      }, onError: (Object _) {});
    }
    unawaited(
      process.exitCode.then((code) {
        if (mine != _current) return;
        _child = null;
        log('announce: dns-sd exited with code $code');
        onState(false);
        again();
      }),
    );
  }

  @override
  Future<void> stop() async {
    _current++;
    _retry?.cancel();
    _retry = null;
    _child?.kill();
    _child = null;
  }
}

/// Announces through the system's own Bonjour service, with the `bonsoir`
/// plugin (Android, and any system without `dns-sd`).
class BonsoirAnnouncer implements Announcer {
  BonsoirBroadcast? _broadcast;
  StreamSubscription<BonsoirBroadcastEvent>? _events;
  int _current = 0;

  @override
  Future<void> start({
    required Peer me,
    required String? tag,
    required bool joining,
    required int port,
    required void Function(bool findable) onState,
    DeviceType type = DeviceType.unknown,
    bool sync = false,
  }) async {
    final mine = _current + 1;
    await stop();
    if (mine != _current) return;
    try {
      final broadcast = BonsoirBroadcast(
        service: BonsoirService.ignoreNorms(
          name: me.id,
          type: kServiceType,
          port: port,
          attributes: announcement(me, tag, joining, type: type, sync: sync),
        ),
      );
      await broadcast.initialize();
      if (mine != _current) return;
      _broadcast = broadcast;
      _events = broadcast.eventStream?.listen((event) {
        if (mine != _current) return;
        switch (event) {
          case BonsoirBroadcastStartedEvent():
            onState(true);
          case BonsoirBroadcastStoppedEvent():
            onState(false);
          default:
            break;
        }
      }, onError: (Object _) => onState(false));
      await broadcast.start();
    } catch (_) {
      if (mine == _current) onState(false);
    }
  }

  @override
  Future<void> stop() async {
    _current++;
    await _events?.cancel();
    _events = null;
    final broadcast = _broadcast;
    _broadcast = null;
    try {
      await broadcast?.stop();
    } catch (_) {
      // Already stopped or never started.
    }
  }
}
