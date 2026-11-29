import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'announcer.dart';
import 'login_item.dart';
import 'settings.dart';
import 'shell.dart';
import 'text.dart' as text;

/// Everything the app does besides drawing its window: keeps the settings,
/// runs the receiver, announces the device, asks and notifies through
/// [Shell], and says in one line how things stand.
class AppController extends ChangeNotifier {
  AppController({
    required this.store,
    required this.shell,
    this.loginItem,
    required this.token,
    this.port = kPort,
    this.address,
    required this.announcer,
    this.now = DateTime.now,
    this.log = print,
    this.retryEvery = const Duration(seconds: 5),
  }) : _settings = Settings(folder: store.defaultFolder);

  final SettingsStore store;
  final Shell shell;

  /// Starts the app at login; `null` on a device that has no such thing.
  final LoginItem? loginItem;
  final String token;
  final int port;
  final InternetAddress? address;

  /// How long to wait before trying again to listen or to announce.
  final Duration retryEvery;

  /// Makes this device findable on the Wi-Fi.
  final Announcer announcer;
  final DateTime Function() now;
  final void Function(String line) log;

  Settings _settings;
  Receiver? _receiver;
  StreamSubscription<ReceiverEvent>? _events;
  Timer? _retry;
  bool _closed = false;

  bool _portBusy = false;
  bool _folderBad = false;
  bool _notFindable = false;
  bool _notificationsOff = false;
  (int, int)? _receiving;

  /// Ends when the last text shown to the user was dealt with, so texts are
  /// shown one at a time.
  Future<void> _textShown = Future.value();

  /// The request whose pop-up is on screen, if any.
  String? _asking;

  /// What arrived last ("3 files from Xiaomi 11T Pro") and when.
  (String, DateTime)? _last;

  Settings get settings => _settings;

  /// The port the receiver listens on, or `null` while it can't.
  int? get listeningPort => _receiver?.port;

  static String sizeText(int bytes) => text.sizeText(bytes);

  static String whenText(DateTime at, DateTime now) => text.whenText(at, now);

  /// What keeps this device from receiving, and what to do about it.
  String? get problem {
    if (_portBusy) {
      return 'Port $port is in use. Quit the other copy of File Syncer.';
    }
    if (_folderBad) return "Can't save to this folder. Choose another one.";
    if (_notFindable) {
      return "The phone can't find this Mac. Allow File Syncer under "
          'System Settings › Privacy & Security › Local Network.';
    }
    return null;
  }

  /// "Receiving 2 of 5…" while files arrive.
  String? get receiving => switch (_receiving) {
    (final i, final n) => 'Receiving $i of $n…',
    null => null,
  };

  /// What arrived last ("3 files from Xiaomi 11T Pro") and when.
  (String, DateTime)? get lastReceived => _last;

  /// How receiving stands, in one line: a problem and what to do about it,
  /// or what is arriving, or what arrived last.
  String get status => text.statusLine(
    now: now(),
    problem: problem,
    receiving: receiving,
    received: _last,
  );

  /// A second line for something worth fixing that doesn't stop the app.
  String? get hint => _notificationsOff
      ? 'Notifications are off. Turn them on in System Settings › '
            'Notifications.'
      : null;

  void _changed() {
    if (!_closed) notifyListeners();
  }

  Future<void> start() async {
    _settings = await store.load();
    shell.onShowFolder = showFolder;
    await _applyLoginItem();
    unawaited(shell.allowNotifications().then(_notificationsAllowed));
    await _listen();
  }

  void _notificationsAllowed(bool allowed) {
    if (_notificationsOff == !allowed) return;
    _notificationsOff = !allowed;
    _changed();
  }

  Future<void> _applyLoginItem() async {
    try {
      await loginItem?.set(_settings.startAtLogin);
    } on FileSystemException catch (e) {
      log('login item: ${e.message}');
    }
  }

  Future<void> _listen() async {
    if (_closed) return;
    try {
      final receiver = await Receiver.start(
        folder: () => Directory(_settings.folder),
        token: token,
        me: () => _settings.me,
        decide: _decide,
        port: port,
        address: address,
        log: log,
      );
      if (_closed) {
        await receiver.close();
        return;
      }
      _receiver = receiver;
      _events = receiver.events.listen(_onEvent);
      _portBusy = false;
      log('listening on port ${receiver.port}, saving to ${_settings.folder}');
      _changed();
      await _startAnnouncing();
    } on SocketException catch (e) {
      log('cannot listen on port $port: ${e.message}');
      _portBusy = true;
      _changed();
      _retry = Timer(retryEvery, _listen);
    }
  }

  /// Announces this device under its current id and name.
  Future<void> _startAnnouncing() async {
    final receiver = _receiver;
    if (_closed || receiver == null) return;
    await announcer.start(
      me: _settings.me,
      port: receiver.port,
      onState: (findable) {
        if (_closed || _notFindable == !findable) return;
        _notFindable = !findable;
        _changed();
      },
    );
  }

  FutureOr<bool> _decide(Offer offer) {
    // The receiver only asks once the folder proved usable.
    if (_folderBad) {
      _folderBad = false;
      _changed();
    }
    // A text is shown, not saved: its window is the question.
    if (offer.kind == OfferKind.text || !_settings.askFirst) return true;
    _asking = offer.id;
    final question = text.askText(
      offer.from.name,
      offer.kind,
      offer.count,
      offer.bytes,
    );
    return shell.ask(question).whenComplete(() {
      if (_asking == offer.id) _asking = null;
    });
  }

  void _onEvent(ReceiverEvent event) {
    switch (event) {
      case OfferWithdrawn(:final id):
        // A newer request may already have put up its own pop-up; only the
        // withdrawn request's pop-up is closed.
        if (id == _asking) {
          _asking = null;
          unawaited(shell.closeAsk());
        }
      case FileSaved(:final index, :final count):
        _receiving = (index, count);
        _changed();
      case FolderUnusable():
        _folderBad = true;
        _changed();
      case TextReceived():
        _last = (
          text.lastReceivedText(event.from.name, OfferKind.text, 1),
          now(),
        );
        _changed();
        _textShown = _textShown.then((_) => _showText(event));
      case BatchFinished():
        _receiving = null;
        if (event.names.isNotEmpty) unawaited(_arrived(event));
        _changed();
    }
  }

  /// Says what arrived, and shows it if the user wants that.
  Future<void> _arrived(BatchFinished batch) async {
    final names = batch.names;
    final from = batch.from.name;
    _last = (text.lastReceivedText(from, batch.kind, names.length), now());
    _changed();
    if (_settings.showOnReceive) {
      unawaited(shell.showInFinder(batch.folder.path, names));
    }
    final where = batch.folder.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
    unawaited(
      shell
          .notify(
            title: text.receivedTitle(from, batch.kind, names.length),
            body: names.length == 1 ? names.single : 'in $where',
            folder: batch.folder.path,
            names: names,
          )
          .then(_notificationsAllowed),
    );
  }

  /// Shows a received text and does what the user clicks: copy it, save it
  /// as a file, or nothing.
  Future<void> _showText(TextReceived received) async {
    if (_closed) return;
    final TextAction action;
    try {
      action = await shell.showText(
        from: received.from.name,
        text: received.text,
      );
    } catch (e) {
      log('show text: $e');
      return;
    }
    if (_closed) return;
    switch (action) {
      case TextAction.copy:
        await shell.copyText(received.text);
      case TextAction.save:
        await _saveText(received);
      case TextAction.close:
        break;
    }
  }

  /// Writes a received text into the folder, under the name it was sent
  /// with, or a free one when that is taken.
  Future<void> _saveText(TextReceived received) async {
    final folder = Directory(_settings.folder);
    final String name;
    try {
      await folder.create(recursive: true);
      name = freeName(
        safeFileName(received.name) ?? text.textFileName(now()),
        (candidate) =>
            FileSystemEntity.typeSync('${folder.path}/$candidate') !=
            FileSystemEntityType.notFound,
      );
      await File('${folder.path}/$name')
          .writeAsString(received.text, flush: true);
    } on FileSystemException catch (e) {
      log('save text: ${e.message}');
      _folderBad = true;
      _changed();
      return;
    }
    if (_folderBad) {
      _folderBad = false;
      _changed();
    }
    if (_settings.showOnReceive) {
      unawaited(shell.showInFinder(folder.path, [name]));
    }
    unawaited(
      shell
          .notify(
            title: text.textSavedTitle(received.from.name),
            body: name,
            folder: folder.path,
            names: [name],
          )
          .then(_notificationsAllowed),
    );
  }

  Future<void> _save(Settings next) async {
    _settings = next;
    _changed();
    await store.save(next);
  }

  /// Lets the user pick another folder; it applies from the next request.
  Future<void> chooseFolder() async {
    final picked = await shell.chooseFolder(_settings.folder);
    if (picked == null || picked == _settings.folder) return;
    _folderBad = false;
    await _save(_settings.copyWith(folder: picked));
  }

  /// Gives this device another name; a blank one keeps the name it has.
  Future<void> setName(String raw) async {
    final name = cleanName(raw, fallback: _settings.name);
    if (name == _settings.name) return;
    await _save(_settings.copyWith(name: name));
    await _startAnnouncing();
  }

  /// Remembers the device this one sends to.
  Future<void> setTarget(SavedDevice device) =>
      _save(_settings.copyWith(target: device));

  Future<void> setAskFirst(bool value) =>
      _save(_settings.copyWith(askFirst: value));

  /// Whether Finder opens with the new files selected after each Sync.
  Future<void> setShowOnReceive(bool value) =>
      _save(_settings.copyWith(showOnReceive: value));

  Future<void> setStartAtLogin(bool value) async {
    await _save(_settings.copyWith(startAtLogin: value));
    await _applyLoginItem();
  }

  /// Opens the folder in Finder, creating it first if it isn't there yet.
  Future<void> showFolder() async {
    try {
      await Directory(_settings.folder).create(recursive: true);
    } on FileSystemException {
      // Finder will say what's wrong.
    }
    await shell.showInFinder(_settings.folder, const []);
  }

  /// Stops announcing and listening.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _retry?.cancel();
    await announcer.stop();
    await _events?.cancel();
    await _receiver?.close();
    _receiver = null;
  }

  @override
  void dispose() {
    unawaited(close());
    super.dispose();
  }
}
