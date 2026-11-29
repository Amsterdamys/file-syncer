import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'login_item.dart';
import 'settings.dart';
import 'shell.dart';
import 'text.dart' as text;

/// Everything the app does besides drawing its window: keeps the settings,
/// runs the receiver, announces the Mac, asks and notifies through
/// [Shell], and says in one line how things stand.
class AppController extends ChangeNotifier {
  AppController({
    required this.store,
    required this.shell,
    required this.loginItem,
    required this.token,
    this.port = kPort,
    this.address,
    this.announce = advertise,
    this.now = DateTime.now,
    this.log = print,
    this.retryEvery = const Duration(seconds: 5),
  }) : _settings = Settings(folder: store.defaultFolder);

  final SettingsStore store;
  final Shell shell;
  final LoginItem loginItem;
  final String token;
  final int port;
  final InternetAddress? address;

  /// How long to wait before trying again to listen or to announce.
  final Duration retryEvery;

  /// Starts announcing the Mac on the Wi-Fi; the process lives as long as
  /// the announcement.
  final Future<Process> Function({required int port}) announce;
  final DateTime Function() now;
  final void Function(String line) log;

  Settings _settings;
  Receiver? _receiver;
  StreamSubscription<ReceiverEvent>? _events;
  Process? _announcer;
  Timer? _retry;
  bool _closed = false;

  bool _portBusy = false;
  bool _folderBad = false;
  bool _notFindable = false;
  bool _notificationsOff = false;
  (int, int)? _receiving;

  /// The largest text that is also put on the clipboard.
  static const int kClipboardLimit = 1024 * 1024;

  /// The request whose pop-up is on screen, if any.
  String? _asking;

  /// What arrived last ("3 files from Xiaomi 11T Pro") and when.
  (String, DateTime)? _last;

  Settings get settings => _settings;

  /// The port the receiver listens on, or `null` while it can't.
  int? get listeningPort => _receiver?.port;

  static String sizeText(int bytes) => text.sizeText(bytes);

  static String whenText(DateTime at, DateTime now) => text.whenText(at, now);

  /// The window's last line: a problem and what to do about it, or what is
  /// happening, or when screenshots last arrived.
  String get status {
    if (_portBusy) {
      return 'Port $port is in use. Quit the other copy of File Syncer.';
    }
    if (_folderBad) return "Can't save to this folder. Choose another one.";
    if (_notFindable) {
      return "The phone can't find this Mac. Allow File Syncer under "
          'System Settings › Privacy & Security › Local Network.';
    }
    if (_receiving case (final i, final n)) return 'Receiving $i of $n…';
    if (_last case (final what, final at)) {
      return 'Ready. Last received: $what, ${text.whenText(at, now())}';
    }
    return 'Ready.';
  }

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
      await loginItem.set(_settings.startAtLogin);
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

  Future<void> _startAnnouncing() async {
    final receiver = _receiver;
    if (_closed || receiver == null) return;

    void failed(String why) {
      log('announce: $why');
      if (!_notFindable) {
        _notFindable = true;
        _changed();
      }
    }

    final Process process;
    try {
      process = await announce(port: receiver.port);
    } on ProcessException catch (e) {
      failed(e.message);
      _retry = Timer(retryEvery, _startAnnouncing);
      return;
    }
    if (_closed) {
      process.kill();
      return;
    }
    _announcer = process;
    for (final output in [process.stdout, process.stderr]) {
      output.transform(utf8.decoder).transform(const LineSplitter()).listen((
        line,
      ) {
        log('dns-sd: $line');
        if (line.contains('Name now registered and active')) {
          if (_notFindable) {
            _notFindable = false;
            _changed();
          }
        } else if (line.contains('failed')) {
          failed(line);
        }
      }, onError: (Object _) {});
    }
    unawaited(
      process.exitCode.then((code) {
        if (_closed || !identical(_announcer, process)) return;
        _announcer = null;
        failed('dns-sd exited with code $code');
        _retry = Timer(retryEvery, _startAnnouncing);
      }),
    );
  }

  FutureOr<bool> _decide(Offer offer) {
    // The receiver only asks once the folder proved usable.
    if (_folderBad) {
      _folderBad = false;
      _changed();
    }
    if (!_settings.askFirst) return true;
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
      case BatchFinished():
        _receiving = null;
        if (event.names.isNotEmpty) unawaited(_arrived(event));
        _changed();
    }
  }

  /// Says what arrived, shows it if the user wants that, and puts a
  /// received text on the clipboard.
  Future<void> _arrived(BatchFinished batch) async {
    final names = batch.names;
    final from = batch.from.name;
    _last = (text.lastReceivedText(from, batch.kind, names.length), now());
    _changed();
    if (_settings.showOnReceive) {
      unawaited(shell.showInFinder(batch.folder.path, names));
    }
    final where = batch.folder.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
    var body = names.length == 1 ? names.single : 'in $where';
    if (batch.kind == OfferKind.text) {
      final content = await _readText(
        File('${batch.folder.path}/${names.first}'),
      );
      if (content != null) {
        body = text.firstLine(content);
        unawaited(shell.copyText(content));
      }
    }
    if (_closed) return;
    unawaited(
      shell
          .notify(
            title: text.receivedTitle(from, batch.kind, names.length),
            body: body,
            folder: batch.folder.path,
            names: names,
          )
          .then(_notificationsAllowed),
    );
  }

  /// The text in [file]; `null` when it is too long for the clipboard,
  /// isn't text, or can't be read.
  Future<String?> _readText(File file) async {
    try {
      if (await file.length() > kClipboardLimit) return null;
      return await file.readAsString();
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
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
  }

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
    _announcer?.kill();
    _announcer = null;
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
