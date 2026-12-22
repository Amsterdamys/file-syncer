/// Sharing files by link with somebody who has a browser and no File
/// Syncer: one link from its files to its end.
///
/// The files, the link and the code are shown on its page
/// (`link_page.dart`); the server behind it is `link_door.dart`. A link is
/// in memory only: it ends with the app.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'activity.dart';
import 'activity_recording.dart';
import 'content_file.dart';
import 'controller.dart';
import 'link_door.dart';
import 'link_web.dart';
import 'peer_client.dart' show fileName;
import 'shell.dart';
import 'vpn.dart';

/// Where a link stands.
enum LinkStage {
  /// Its files are looked at and its server starts.
  opening,

  /// It works.
  open,

  /// It is over by itself ([SharedLink.end]). What was on its way then
  /// may still go on.
  closed,

  /// It never worked ([SharedLink.trouble]).
  failed,
}

/// Why there is no link.
enum LinkTrouble {
  /// This device is on no network that somebody else could be on.
  noNetwork,

  /// None of the chosen files is there any more.
  nothingLeft,

  /// No port could be listened on, or something nobody thought of.
  failed,
}

/// How one file of a link stands.
enum LinkFileState {
  /// Nobody asked for it yet.
  waiting,

  /// It is on its way to somebody.
  going,

  /// Somebody has it.
  given,

  /// It broke off on its way, and nobody has it.
  broken,

  /// It was changed or deleted since the link was made.
  gone,
}

/// One link, as its page shows it.
class SharedLink {
  SharedLink._(this.code);

  /// The six digits that are asked for before anything is given.
  final String code;

  List<LinkFile> _files = const [];

  /// Its record in Activity, and which of its files that names. After
  /// the history was cleared it is another one, without what went before.
  String _record = newActivityKey();
  final _recorded = <int>{};
  int? _history;
  LinkStage _stage = LinkStage.opening;
  LinkTrouble? _trouble;
  LinkEnd? _end;
  LinkKey? _key;
  String _host = '';
  int _port = 0;
  DateTime? _until;
  bool _opened = false;
  int? _triesLeft;
  bool _moved = false;
  bool _offline = false;
  bool _vpn = false;

  /// What is on its way: how much of which file went to which browser.
  final _going = <(int browser, int file), int>{};
  final _given = <int>{};
  final _broken = <int>{};
  final _gone = <int>{};

  /// What is shared.
  List<LinkFile> get files => _files;
  int get bytes => _files.fold(0, (all, file) => all + file.bytes);

  LinkStage get stage => _stage;
  LinkTrouble? get trouble => _trouble;
  LinkEnd? get end => _end;

  /// The link itself, with its key; `null` until it is open.
  String? get address => switch (_key) {
    final key? => linkTo(_host, _port, key),
    null => null,
  };

  /// When it is over; `null` until it is open.
  DateTime? get until => _until;

  /// Somebody gave the right code.
  bool get opened => _opened;

  /// How many wrong codes are left; `null` while none was given.
  int? get triesLeft => _triesLeft;

  /// This device has another address than when the link was last handed
  /// over: the old link leads nowhere.
  bool get moved => _moved;

  /// This device is on no network now.
  bool get offline => _offline;

  /// A VPN was on when the link was made: it may keep the others out.
  bool get vpn => _vpn;

  LinkFileState stateOf(int file) {
    if (_gone.contains(file)) return LinkFileState.gone;
    if (_going.keys.any((at) => at.$2 == file)) return LinkFileState.going;
    if (_given.contains(file)) return LinkFileState.given;
    if (_broken.contains(file)) return LinkFileState.broken;
    return LinkFileState.waiting;
  }

  /// How many of the files somebody has.
  int get givenCount => _given.length;

  /// The places of the files that are on their way now.
  Set<int> get going => {for (final at in _going.keys) at.$2};

  /// How far what is on its way is, all of it together, from 0 to 1;
  /// `null` when nothing is.
  double? get progress {
    if (_going.isEmpty) return null;
    var all = 0;
    var sent = 0;
    for (final MapEntry(:key, :value) in _going.entries) {
      all += _files[key.$2].bytes;
      sent += value;
    }
    return all == 0 ? 1 : sent / all;
  }

  /// Something goes out, or can.
  bool get _active =>
      _stage == LinkStage.opening ||
      _stage == LinkStage.open ||
      _going.isNotEmpty;
}

/// Makes links and follows them; one is open at a time.
class LinkShare extends ChangeNotifier {
  LinkShare({
    required this.app,
    this.page = linkPageOf,
    this.open = openLinkApart,
    this.addresses = localAddresses,
    this.now = DateTime.now,
    this.keepAwake,
    this.lookEvery = const Duration(seconds: 15),
  });

  final AppController app;

  /// The page that a link opens, and its policy (`link_web.dart`).
  final Future<({String page, String policy})> Function() page;
  final OpenLink open;
  final Future<List<LocalAddress>> Function() addresses;
  final DateTime Function() now;

  /// Hears when something is shared and when nothing is any more: the
  /// device does not go to sleep meanwhile.
  final void Function(bool on)? keepAwake;

  /// How often this device's address is looked at while a link is open:
  /// the link leads to that address.
  final Duration lookEvery;

  SharedLink? _link;
  LinkDoor? _door;
  List<PickedFile> _picked = const [];
  Timer? _look;
  bool _shown = false;
  bool _active = false;
  bool _disposed = false;

  /// The link there is: also one that is over, until it was looked at.
  SharedLink? get link => _link;

  /// Whether its page is on the screen. Without a [link] the page asks
  /// what to share.
  bool get shown => _shown;

  /// Whether anything goes out or can.
  bool get isOpen => _link?._active ?? false;

  /// Shows the page: of the link there is, or the question what to share.
  void show() {
    if (_shown) return;
    _shown = true;
    _changed();
  }

  /// Puts the page away. An open link stays open; one that is over was
  /// looked at now, and goes.
  void hide() {
    if (!_shown) return;
    _shown = false;
    if (_link != null && !isOpen) return _forget();
    _changed();
  }

  /// Makes a link for [picked] and shows it. One that is open is closed.
  /// The copies among the files that were made only for this are the
  /// link's from now on, and are deleted with it.
  Future<void> share(List<PickedFile> picked) async {
    if (picked.isEmpty) return;
    if (_disposed) return _delete(picked);
    _letGo();
    _picked = [...picked];
    await _begin();
  }

  /// The same for files that another page shows until now: [from] lets go
  /// of them there and gives them. This page counts as shown by then, so
  /// that it takes the other's place and nothing is seen in between.
  Future<void> take(List<PickedFile> Function() from) async {
    final was = _shown;
    _shown = true;
    final picked = from();
    if (picked.isNotEmpty) return share(picked);
    _shown = was;
    _changed();
  }

  /// Another link for the same files, with another key and another code.
  Future<void> again() async {
    if (_picked.isEmpty || _disposed) return;
    unawaited(_closeDoor());
    await _begin();
  }

  /// Ends the link at once, and what is on its way with it.
  void stop() {
    if (_link == null) return;
    if (_link!.stage == LinkStage.open) app.events.linkStopped();
    _forget();
  }

  /// The link was copied or given to another app: whoever gets it now gets
  /// the address this device has now.
  void handedOver() {
    final link = _link;
    if (link == null || !link._moved) return;
    link._moved = false;
    _changed();
  }

  /// The phone's app left the screen: a link that is over is put away, as
  /// every result is. An open one stays.
  void leftScreen() {
    if (_link != null && !isOpen) _forget();
  }

  /// The phone's app is on the screen again. An iPhone took the link's
  /// socket away meanwhile, and the network may be another one.
  Future<void> backOnScreen() async {
    final link = _link;
    if (link == null || link.stage != LinkStage.open) return;
    await _door?.wake();
    await _lookAround(link);
  }

  Future<void> _begin() async {
    final link = _link = SharedLink._(newCode());
    _shown = true;
    _changed();
    bool over() => !identical(_link, link);

    final files = await _filesOf(_picked);
    if (over()) return;
    link._files = files;
    if (files.isEmpty) return _fail(link, LinkTrouble.nothingLeft);
    final LinkDoor door;
    final LinkSecret secret;
    final String host;
    try {
      final found = await addresses();
      if (over()) return;
      final own = linkHost(found);
      if (own == null) return _fail(link, LinkTrouble.noNetwork);
      host = own;
      link._vpn = vpnStateOf(found, system: Platform.operatingSystem).on;
      final web = await page();
      if (over()) return;
      secret = LinkSecret.random();
      door = await open(
        LinkSetup(
          files: files,
          secret: secret.bytes,
          code: link.code,
          page: web.page,
          policy: web.policy,
          from: app.settings.name,
        ),
        (event) => _hear(link, event),
      );
    } on Object catch (error) {
      if (over()) return;
      app.events.linkFailed('${error.runtimeType}');
      return _fail(link, LinkTrouble.failed);
    }
    if (over()) return unawaited(door.close());
    _door = door;
    link
      .._key = secret.link
      .._host = host
      .._port = door.port
      .._until = now().add(kLinkOpenFor)
      .._stage = LinkStage.open;
    app.events.linkOpened(
      port: door.port,
      files: files.length,
      bytes: link.bytes,
    );
    _look = Timer.periodic(lookEvery, (_) => _lookAround(link));
    _changed();
  }

  void _fail(SharedLink link, LinkTrouble trouble) {
    link
      .._trouble = trouble
      .._stage = LinkStage.failed;
    _changed();
  }

  /// The files that are there, as they are now.
  static Future<List<LinkFile>> _filesOf(List<PickedFile> picked) async {
    final files = <LinkFile>[];
    for (final one in picked) {
      final FileStat stat;
      try {
        stat = await one.file.stat();
      } on FileSystemException {
        continue;
      }
      if (stat.type != FileSystemEntityType.file) continue;
      final file = one.file;
      final name = fileName(file);
      files.add(
        LinkFile(
          path: file.path,
          name: one.folder == null ? name : '${one.folder}/$name',
          bytes: stat.size,
          changed: stat.modified,
          // An Android phone reads it for the app: by its path the app
          // could not, or it has none.
          source: file is ContentFile ? file : null,
        ),
      );
    }
    return List.unmodifiable(files);
  }

  void _hear(SharedLink link, LinkEvent event) {
    if (!identical(link, _link)) return;
    var first = true;
    switch (event) {
      case LinkOpened():
        link._opened = true;
      case LinkWrongCode(:final tries):
        link._triesLeft = tries;
      case LinkGiving(:final browser, :final file, :final sent):
        first = !link._going.containsKey((browser, file));
        link._going[(browser, file)] = sent;
      case LinkGiven(:final browser, :final file):
        link._going.remove((browser, file));
        link._given.add(file);
        _record(link, file);
      case LinkBroken(:final browser, :final file):
        link._going.remove((browser, file));
        link._broken.add(file);
      case LinkFileGone(:final file):
        link._going.removeWhere((at, _) => at.$2 == file);
        link._gone.add(file);
      case LinkOver(:final why):
        link
          .._stage = LinkStage.closed
          .._end = why;
        _look?.cancel();
    }
    if (first) app.events.linkEvent(event);
    // Nobody has to be told of a link that did all it was for.
    if (!_shown && !link._active && link._given.length == link._files.length) {
      return _forget();
    }
    _changed();
  }

  /// Writes into Activity that somebody has [file] of [link]: one record
  /// for the link, which grows with each file. What nobody took is not in
  /// it.
  void _record(SharedLink link, int file) {
    final activity = app.activity;
    if (activity == null) return;
    if (link._history != activity.generation) {
      if (link._recorded.isNotEmpty) link._record = newActivityKey();
      link._recorded.clear();
      link._history = activity.generation;
    }
    link._recorded.add(file);
    activity.record(
      linkRecord(
        key: link._record,
        at: now(),
        name: app.strings.linkButton,
        files: link._files,
        given: link._recorded,
        // The path of a copy that goes with the link leads nowhere.
        copies: {
          for (final picked in _picked)
            if (picked.temporary) picked.file.path,
        },
      ),
    );
  }

  Future<void> _lookAround(SharedLink link) async {
    final List<LocalAddress> found;
    try {
      found = await addresses();
    } on Object {
      return;
    }
    final door = _door;
    if (!identical(link, _link) || link.stage != LinkStage.open) return;
    if (door == null) return;
    final host = linkHost(found);
    if (host == null) {
      if (link._offline) return;
      link._offline = true;
    } else if (link._offline || host != link._host || door.port != link._port) {
      if (host != link._host || door.port != link._port) {
        link
          .._host = host
          .._port = door.port
          .._moved = true;
        app.events.linkMoved();
      }
      link._offline = false;
    } else {
      return;
    }
    _changed();
  }

  Future<void> _closeDoor() {
    _look?.cancel();
    final door = _door;
    _door = null;
    return door?.close() ?? Future.value();
  }

  /// Closes the link there is, if any, and deletes its copies once its
  /// server has let go of them.
  void _letGo() {
    final copies = _picked;
    _picked = const [];
    _link = null;
    unawaited(
      _closeDoor().catchError((Object _) {}).whenComplete(() {
        _delete(copies);
      }),
    );
  }

  void _forget() {
    _letGo();
    _shown = false;
    _changed();
  }

  static void _delete(List<PickedFile> files) {
    for (final picked in files) {
      if (!picked.temporary) continue;
      try {
        picked.file.deleteSync();
      } on FileSystemException {
        // Already gone.
      }
    }
  }

  void _changed() {
    final active = isOpen;
    if (active != _active) {
      _active = active;
      keepAwake?.call(active);
      unawaited(
        app.shell.keepSharing(active, app.strings).catchError((Object _) {}),
      );
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _letGo();
    _changed();
    super.dispose();
  }
}

/// The page that the app ships, ready to be served.
Future<({String page, String policy})> linkPageOf() async => linkWebPage(
  html: await rootBundle.loadString(kLinkPageAsset),
  cipher: await rootBundle.loadString(kLinkCipherAsset),
);

/// The address to put into a link, out of this device's own [addresses]:
/// one that somebody on the same network can reach. The Wi-Fi comes
/// first, and what a virtual machine or a shared connection makes
/// (`bridge…`) last. `null` when this device is on no such network.
String? linkHost(Iterable<LocalAddress> addresses) {
  int place(LocalAddress address) => switch (address.kind) {
    NetKind.wifi => 0,
    NetKind.wifiOrCable when address.interface.startsWith('bridge') => 3,
    NetKind.wifiOrCable => 1,
    NetKind.cable => 2,
    _ => -1,
  };
  LocalAddress? best;
  for (final address in addresses) {
    if (place(address) < 0 || !_isHome(address.address)) continue;
    if (best == null || place(address) < place(best)) best = address;
  }
  return best?.address;
}

/// Whether [address] is one that home networks and hotspots hand out.
bool _isHome(String address) {
  final parts = address.split('.').map(int.tryParse).toList();
  if (parts.length != 4 || parts.contains(null)) return false;
  return parts[0] == 10 ||
      (parts[0] == 172 && parts[1]! >= 16 && parts[1]! <= 31) ||
      (parts[0] == 192 && parts[1] == 168);
}
