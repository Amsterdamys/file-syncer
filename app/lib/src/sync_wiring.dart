/// Puts auto-sync folders to work in the app: the receiving side on the
/// app's receiver, the rule manager on the app's client and its list of
/// devices. No page is made here.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'controller.dart';
import 'finder.dart';
import 'known_devices.dart';
import 'peer_client.dart';
import 'sync_arrival.dart';
import 'sync_incoming.dart';
import 'sync_manager.dart';
import 'sync_scan.dart';

/// Auto-sync folders of this device: [manager] for the folders it copies
/// from (`Setup → Auto-sync folders`), [incoming] for the folders it
/// receives (`Receiving → Incoming folders`, **Allow auto-sync?**).
class AutoSync {
  AutoSync._(
    this.incoming,
    this.manager,
    this._app,
    this._devices,
    this._found,
  );

  final SyncIncoming incoming;
  final SyncManager manager;

  /// The last batch that was saved and that the app itself tells of.
  final SyncNews news = SyncNews();
  final AppController _app;
  final Listenable _devices;
  final Iterable<FoundDevice> Function() _found;

  String? _tag;
  Set<String> _there = const {};

  /// Makes both sides and ties them to the app; call it before
  /// `app.start()`, then [start] after it.
  ///
  /// [devices] tells when the list of found devices ([found]) changed;
  /// [manualBusy] says whether something goes to a device by hand;
  /// [lookFor] is a short search for one device. On a device that
  /// cannot be a source (iPhone, iPad) [canSend] is `false`: it only
  /// receives. [canOpenFolder] is for computers. On an Android phone the
  /// app cannot look into a source folder or read its files by itself:
  /// [scan] and [fileAt] do it there, through the phone's own part.
  factory AutoSync.attach({
    required AppController app,
    required KnownDevices known,
    required PeerClient client,
    required Listenable devices,
    required Iterable<FoundDevice> Function() found,
    bool Function(String id)? manualBusy,
    Future<Uri?> Function(String id)? lookFor,
    bool canSend = true,
    bool canOpenFolder = true,
    bool windows = false,
    ArrivalWay? arrival,
    Future<ScanResult> Function(String path, {Set<String> skip})? scan,
    File Function(String path)? fileAt,
    void Function(String line)? log,
    SyncTimer timer = Timer.new,
  }) {
    final store = known.store;
    final incoming = SyncIncoming(
      store: store?.sync,
      circle: () => app.tag,
      receivingFolder: () => app.settings.folder,
      canOpenFolder: canOpenFolder,
      windowsNames: windows,
      log: log,
    );
    final manager = SyncManager(
      store: store?.sync,
      circle: () => app.tag,
      me: () => app.settings.me,
      client: client,
      find: (id) {
        for (final device in found()) {
          if (device.peer.id == id && !device.outdated) return device.address;
        }
        return null;
      },
      lookFor: lookFor,
      receivingFolder: () => app.settings.folder,
      incomingFolders: () => incoming.destinations,
      manualBusy: manualBusy,
      canSend: canSend,
      databaseLost: store?.startedAnew ?? false,
      timer: timer,
      scan: scan,
      fileAt: fileAt,
      // Where the phone's own part lists the folders.
      doubtsEmpty: scan != null,
      log: log,
    );
    incoming.sources = () => manager.sources;
    // Both sides write what they copied and what they saved into the
    // app's history, when it has one.
    incoming.activity = () => app.activity;
    manager.activity = () => app.activity;
    app.syncIncoming = incoming;
    final sync = AutoSync._(incoming, manager, app, devices, found);
    // How this system tells of a batch that was saved ([arrival]);
    // without one nothing is told.
    if (arrival != null) {
      incoming.sink = ShellArrivalSink(app: app, news: sync.news, way: arrival);
    }
    return sync;
  }

  /// Starts the rules: on launch, once the app listens.
  Future<void> start() async {
    _tag = _app.tag;
    _there = _ids();
    _app.addListener(_appChanged);
    _devices.addListener(_devicesChanged);
    await manager.start();
  }

  /// The app is on the screen again, or the computer woke: catch up.
  Future<void> resumed() => manager.reconcile();

  Set<String> _ids() => {
    for (final device in _found())
      if (!device.outdated) device.peer.id,
  };

  /// A device that was not in the list and is now gets its turn at once.
  void _devicesChanged() {
    final now = _ids();
    final came = now.difference(_there);
    _there = now;
    for (final id in came) {
      unawaited(manager.deviceSeen(id));
    }
  }

  /// A new key is a new circle: what ran for the one before stops.
  void _appChanged() {
    final tag = _app.tag;
    if (tag == _tag) return;
    _tag = tag;
    manager.keyChanged();
    unawaited(manager.reconcile());
  }

  /// Stops looking and sending; what waits stays written down.
  Future<void> close() async {
    _app.removeListener(_appChanged);
    _devices.removeListener(_devicesChanged);
    await manager.close();
  }
}
