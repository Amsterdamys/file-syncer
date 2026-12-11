import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'announcer.dart';
import 'l10n.dart';
import 'login_item.dart';
import 'settings.dart';
import 'shell.dart';
import 'text.dart' as text;
import 'transfer.dart';

/// What the popup of an arrival shows: who sends, how many files and how
/// big in all, and how each file stands. The [files] are the ones the
/// sender listed; when it listed none (a device from before requests
/// listed their files), each file is there from the moment it starts.
class Arrival {
  const Arrival({
    required this.from,
    required this.count,
    required this.bytes,
    required this.files,
    this.over = false,
    this.saved = 0,
    this.ok = false,
    this.stopped = false,
    this.ended,
  });

  /// The name of the device that sends.
  final String from;
  final int count;
  final int bytes;
  final List<FileView> files;

  /// Whether it has ended; then [saved] of the [count] files are in the
  /// folder, and [ok] says whether that is all of them.
  final bool over;
  final int saved;
  final bool ok;

  /// Whether it was ended by this device's own Stop, and when it ended.
  final bool stopped;
  final DateTime? ended;
}

/// What was done with the last text that arrived, for Activity.
class TextReceipt {
  const TextReceipt({
    required this.from,
    required this.at,
    this.copied = false,
    this.folder,
  });

  final String from;
  final DateTime at;

  /// It was copied; or [folder] is where it was saved as a file; or
  /// neither: it was only closed.
  final bool copied;
  final String? folder;
}

/// One file of an arrival, while the arrival is shown.
class _Row {
  _Row(this.name, this.bytes);

  String name;
  int bytes;
  FileStage stage = FileStage.waiting;
  int received = 0;
  final pace = Pace();
  Transfer? progress;

  FileView get view => FileView(
    name: name,
    bytes: bytes,
    stage: stage,
    through: received,
    progress: progress,
  );
}

/// The files of one request that are arriving, or have arrived.
class _Coming {
  _Coming(this.offer) {
    for (final (i, file) in offer.files.indexed) {
      rows[i] = _Row(file.name, file.bytes);
    }
  }

  final Offer offer;

  /// By the row the receiver names; in the order to show them.
  final rows = <int, _Row>{};
  bool over = false;
  int saved = 0;
  bool ok = false;
  bool stopped = false;
  DateTime? ended;

  /// Whether its popup is open.
  bool shown = true;
}

/// Everything the app does besides drawing its window: keeps the settings,
/// runs the receiver, announces the device, asks and notifies through
/// [Shell], and says in one line how things stand.
class AppController extends ChangeNotifier {
  AppController({
    required this.store,
    required this.shell,
    this.loginItem,
    required this.secret,
    this.port = kPort,
    this.address,
    required this.announcer,
    this.notFindable = computerNotFindable,
    this.notificationsOff = macNotificationsOff,
    this.keepAwake,
    this.systemLanguages = _systemLanguages,
    this.now = DateTime.now,
    this.log = print,
    this.retryEvery = const Duration(seconds: 5),
    this.windows = false,
    this.apple,
    this.progressEvery = const Duration(milliseconds: 250),
    this.closeAfter = const Duration(seconds: 2),
  }) : _settings = Settings(folder: store.defaultFolder);

  /// How long the popup of an arrival that went well stays before it
  /// closes by itself.
  final Duration closeAfter;

  /// The shortest time between two redraws for the progress of files that
  /// are arriving.
  final Duration progressEvery;

  /// Whether this is a Windows computer: its words name the PC and
  /// Explorer, and what it saves gets a name Windows can store.
  final bool windows;

  /// "iPhone" or "iPad" on one of these, whose words name it; `null` on
  /// any other device.
  final String? apple;

  final SettingsStore store;
  final Shell shell;

  /// Starts the app at login; `null` on a device that has no such thing.
  final StartAtLogin? loginItem;

  /// What every copy of one build shares. With the code it gives the
  /// [token] and the [tag].
  final String secret;
  final int port;
  final InternetAddress? address;

  /// How long to wait before trying again to listen or to announce.
  final Duration retryEvery;

  /// Makes this device findable on the Wi-Fi.
  final Announcer announcer;

  /// What the status says while the other devices can't find this one.
  final String Function(Strings s) notFindable;

  /// The system's languages, most wanted first, as language codes.
  final List<String> Function() systemLanguages;

  static List<String> _systemLanguages() => [
    for (final locale in PlatformDispatcher.instance.locales)
      locale.languageCode,
  ];

  /// [notFindable] on a computer.
  static String computerNotFindable(Strings s) => s.computerNotFindable;

  /// What the second line says while notifications are turned off.
  final String Function(Strings s) notificationsOff;

  /// [notificationsOff] on a Mac.
  static String macNotificationsOff(Strings s) => s.notificationsOff;

  /// Keeps the screen on (`true`) while a request is being asked about or
  /// its files are arriving; a phone whose screen goes dark stops receiving.
  final void Function(bool on)? keepAwake;
  final DateTime Function() now;
  final void Function(String line) log;

  Settings _settings;
  Receiver? _receiver;
  StreamSubscription<ReceiverEvent>? _events;
  Timer? _retry;
  bool _closed = false;
  bool _suspended = false;

  /// The request the screen is kept on for, if any.
  String? _active;

  bool _portBusy = false;
  bool _folderBad = false;
  bool _notFindable = false;
  bool _notificationsOff = false;
  (int, int)? _receiving;
  Transfer? _arriving;
  Pace _pace = Pace();

  /// Ends when the last text shown to the user was dealt with, so texts are
  /// shown one at a time.
  Future<void> _textShown = Future.value();

  /// The request whose pop-up is on screen, if any.
  String? _asking;

  /// The request for files that was decided about last: the one whose
  /// files may start to arrive.
  Offer? _offered;

  /// The arrival a popup shows, and what closes it once it went well.
  _Coming? _coming;
  Timer? _closingArrival;

  /// What arrived last ("3 files from Xiaomi 11T Pro") and when.
  (String Function(Strings s), DateTime)? _last;

  Arrival? _lastArrival;
  bool _lastOpen = false;
  TextReceipt? _textReceipt;

  Settings get settings => _settings;

  /// The texts of the language the interface is shown in: the one chosen
  /// in the settings, else the system's.
  Strings get strings => stringsOf(
    langOf(settings.language, systemLanguages()),
    windows: windows,
    apple: apple,
  );

  /// What this device's requests carry and what it wants to see in the
  /// ones it gets: only a device of the same build with the same code
  /// knows it.
  String get token => codeToken(secret, _settings.code);

  /// What this device announces, so that devices with the same code show
  /// each other and no others.
  String get tag => codeTag(secret, _settings.code);

  /// The port the receiver listens on, or `null` while it can't.
  int? get listeningPort => _receiver?.port;

  /// What keeps this device from receiving, and what to do about it.
  String? get problem {
    if (_portBusy) return strings.portBusy(port);
    if (_folderBad) return strings.cantSave;
    if (_notFindable) return notFindable(strings);
    return null;
  }

  /// "Receiving 2 of 5…" while files arrive.
  String? get receiving => switch (_receiving) {
    (final i, final n) => strings.receiving(i, n),
    null => null,
  };

  /// How far the files that are arriving are, how fast they come and how
  /// long they still take; `null` when nothing is arriving.
  Transfer? get receivingProgress => _receiving == null ? null : _arriving;

  /// Whether files are arriving that the user can stop.
  bool get canCancelReceiving => _receiving != null;

  /// What the page of an arrival shows, or `null` when there is none:
  /// from the first file of a request that starts to arrive, until it is
  /// closed; and [lastArrival] while [showLastArrival] has it open.
  Arrival? get arrival {
    final coming = _coming;
    if (coming == null || !coming.shown) return _lastOpen ? _lastArrival : null;
    return _viewOf(coming);
  }

  Arrival _viewOf(_Coming coming) => Arrival(
    from: coming.offer.from.name,
    count: coming.offer.count,
    bytes: coming.offer.bytes,
    files: [for (final row in coming.rows.values) row.view],
    over: coming.over,
    saved: coming.saved,
    ok: coming.ok,
    stopped: coming.stopped,
    ended: coming.ended,
  );

  /// Closes the page of the arrival (also one that [showLastArrival]
  /// opened). The files go on arriving without it; one that is over is
  /// kept as [lastArrival] only.
  void closeArrival() {
    final coming = _coming;
    if (coming == null || !coming.shown) {
      if (_lastOpen) {
        _lastOpen = false;
        _changed();
      }
      return;
    }
    coming.shown = false;
    if (coming.over) _dropArrival();
    _changed();
  }

  /// Whether [showArrival] would open anything: files are arriving and
  /// their popup was put away.
  bool get canShowArrival => !(_coming?.shown ?? true);

  /// Opens the popup again for the files that are arriving, if any are.
  void showArrival() {
    final coming = _coming;
    if (coming == null || coming.shown) return;
    coming.shown = true;
    _lastOpen = false;
    _changed();
  }

  // What the receiving pages and Activity know besides the arrival that
  // is shown: the files that come in now, the last arrival that ended and
  // what was done with the last text.

  /// The arrival whose files come in now, its page shown or not.
  Arrival? get incoming {
    final coming = _coming;
    return coming == null || coming.over ? null : _viewOf(coming);
  }

  /// The last arrival that ended; kept until the next one ends.
  Arrival? get lastArrival => _lastArrival;

  /// Whether [showLastArrival] would open anything.
  ///
  /// Not while files come in with their page put away: the page would
  /// switch to them when they end.
  bool get canShowLastArrival =>
      lastArrival != null && arrival == null && incoming == null;

  /// Opens the page of [lastArrival] again, until [closeArrival]; a new
  /// arrival takes its place.
  void showLastArrival() {
    if (!canShowLastArrival) return;
    _lastOpen = true;
    _changed();
  }

  /// What was done with the last text that was shown, once its page or
  /// box was answered; `null` before any.
  TextReceipt? get textReceipt => _textReceipt;

  /// The arrival is over with [saved] files in the folder. A file that
  /// was still on its way did not come. A popup that was put away is
  /// gone with it; one that is shown goes by itself when everything was
  /// saved, and stays to say so when not.
  void _endArrival(_Coming coming, int saved) {
    for (final row in coming.rows.values) {
      if (row.stage == FileStage.going) {
        row
          ..stage = FileStage.failed
          ..received = 0;
      }
      row.progress = null;
    }
    coming
      ..over = true
      ..ended = now()
      ..saved = saved
      ..ok =
          saved == coming.offer.count &&
          coming.rows.values.every((r) => r.stage == FileStage.done);
    _lastArrival = _viewOf(coming);
    if (!coming.shown) {
      // Closed while it arrived: its end is the status line's.
      _dropArrival();
    } else if (coming.ok) {
      _closingArrival?.cancel();
      _closingArrival = Timer(closeAfter, () {
        if (_coming != coming) return;
        _dropArrival();
        _changed();
      });
    }
  }

  void _dropArrival() {
    _closingArrival?.cancel();
    _closingArrival = null;
    _coming = null;
  }

  /// The arrival that request [id] belongs to: the one that is shown, or
  /// a new one, in its place, for the request that was decided about
  /// last. `null` for any other request.
  _Coming? _comingFor(String id) {
    final coming = _coming;
    if (coming != null && coming.offer.id == id) return coming;
    final offer = _offered;
    if (offer == null || offer.id != id) return null;
    _dropArrival();
    _lastOpen = false;
    return _coming = _Coming(offer);
  }

  /// Stops the files that are arriving. The file that is on its way in is
  /// dropped; the files that arrived whole stay and are said as after any
  /// arrival. Nothing when none is arriving.
  void cancelReceiving() {
    final coming = _coming;
    if (coming != null && !coming.over && _receiving != null) {
      coming.stopped = true;
    }
    _receiver?.cancel();
  }

  /// What arrived last ("3 files from Xiaomi 11T Pro") and when.
  (String, DateTime)? get lastReceived => switch (_last) {
    (final what, final at) => (what(strings), at),
    null => null,
  };

  /// How receiving stands, in one line: a problem and what to do about it,
  /// or what is arriving, or what arrived last.
  String get status => text.statusLine(
    s: strings,
    now: now(),
    problem: problem,
    receiving: receiving,
    received: lastReceived,
  );

  /// A second line for something worth fixing that doesn't stop the app.
  String? get hint => _notificationsOff ? notificationsOff(strings) : null;

  void _changed() {
    if (!_closed) notifyListeners();
  }

  Future<void> start() async {
    _settings = await store.load();
    shell.onShowFolder = showFolder;
    unawaited(_setMenu());
    await _applyLoginItem();
    await _setBackground();
    unawaited(shell.allowNotifications().then(_notificationsAllowed));
    await _inTurn(_listen);
  }

  /// Listening, suspending and resuming take turns, in the order they were
  /// asked for: a phone can leave and come back faster than a port closes.
  Future<void> _turn = Future.value();

  /// Runs [step] once everything asked for before it is over. A step that
  /// fails is logged and doesn't hold up the ones after it.
  Future<void> _inTurn(Future<void> Function() step) => _turn = _turn
      .then((_) => step())
      .catchError((Object e) => log('receiving: $e'));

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

  /// The app is no longer on the phone's screen: a phone that doesn't
  /// receive in the background stops receiving until [backOnScreen].
  Future<void> leftScreen() async {
    if (!_settings.background) await suspend();
  }

  /// The app is on the phone's screen again.
  Future<void> backOnScreen() => resume();

  /// Stops receiving and announcing until [resume]: on a phone that
  /// doesn't receive in the background, while the app is not on screen. A
  /// request that is open ends.
  Future<void> suspend() => _inTurn(_suspend);

  Future<void> _suspend() async {
    if (_closed || _suspended) return;
    _suspended = true;
    _retry?.cancel();
    await announcer.stop();
    final receiver = _receiver;
    _receiver = null;
    await receiver?.close();
    await _events?.cancel();
    _events = null;
    if (_asking != null) {
      _asking = null;
      unawaited(shell.closeAsk());
    }
    _offered = null;
    // What was arriving is cut off here. Its popup stays, to say what
    // was saved when the app is on the screen again.
    final coming = _coming;
    if (coming != null && !coming.over) {
      _endArrival(
        coming,
        coming.rows.values.where((r) => r.stage == FileStage.done).length,
      );
    }
    _receiving = null;
    _portBusy = false;
    _notFindable = false;
    _release(_active);
    _changed();
  }

  /// Receives and announces again after [suspend].
  Future<void> resume() => _inTurn(_resume);

  Future<void> _resume() async {
    if (_closed || !_suspended) return;
    _suspended = false;
    await _listen();
  }

  void _hold(String id) {
    final held = _active != null;
    _active = id;
    if (!held) keepAwake?.call(true);
  }

  void _release(String? id) {
    if (id == null || _active != id) return;
    _active = null;
    keepAwake?.call(false);
  }

  Future<void> _listen() async {
    if (_closed || _suspended || _receiver != null) return;
    try {
      final receiver = await Receiver.start(
        folder: () => Directory(_settings.folder),
        token: () => token,
        tag: () => tag,
        me: () => _settings.me,
        decide: _decide,
        port: port,
        address: address,
        log: log,
        windowsNames: windows,
        progressEvery: progressEvery,
      );
      if (_closed || _suspended) {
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
      _retry = Timer(retryEvery, () => _inTurn(_listen));
    }
  }

  /// Announces this device under its current id, name and code.
  Future<void> _startAnnouncing() async {
    final receiver = _receiver;
    if (_closed || receiver == null) return;
    await announcer.start(
      me: _settings.me,
      tag: tag,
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
    _hold(offer.id);
    // A text is shown, not saved: its window is the question.
    if (offer.kind == OfferKind.text) return true;
    // Its files may start to arrive: with the first of them its popup
    // opens.
    _offered = offer;
    if (!_settings.askFirst) return true;
    _asking = offer.id;
    final request = Incoming(
      from: offer.from.name,
      count: offer.count,
      bytes: offer.bytes,
      folder: _settings.folder,
      files: offer.files,
    );
    return shell
        .ask(request, strings)
        .then((save) {
          if (!save) _release(offer.id);
          return save;
        })
        .whenComplete(() {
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
        if (_offered?.id == id) _offered = null;
        _release(id);
      case Arriving(:final index, :final count, :final received, :final bytes):
        _receiving = (index, count);
        _pace.at(received, now());
        _arriving = _pace.transfer(done: received, total: bytes);
        _changed();
      case FileSaved(:final index, :final count):
        _receiving = (index, count);
        final row = _comingFor(event.id)?.rows[event.row];
        if (row != null) {
          row
            ..name = event.name
            ..stage = FileStage.done
            ..received = row.bytes
            ..progress = null;
        }
        _changed();
      case FileArriving(:final id, :final row, :final received):
        final coming = _comingFor(id);
        if (coming == null) break;
        final file = coming.rows.putIfAbsent(
          row,
          () => _Row(event.name, event.bytes),
        );
        file
          // What really comes counts, whatever the list said.
          ..bytes = event.bytes
          ..stage = FileStage.going
          ..received = received;
        file.pace.at(received, now());
        file.progress = file.pace.transfer(done: received, total: file.bytes);
        _changed();
      case FileDropped(:final id, :final row):
        final coming = _coming;
        final file = coming?.offer.id == id ? coming?.rows[row] : null;
        if (file == null) break;
        file
          ..stage = FileStage.failed
          ..received = 0
          ..progress = null;
        _changed();
      case FolderUnusable():
        _folderBad = true;
        _changed();
      case TextReceived():
        final from = event.from.name;
        _last = ((s) => s.lastReceivedText(from), now());
        _changed();
        _textShown = _textShown
            .then((_) => _showText(event))
            .catchError((Object e) => log('text: $e'));
      case BatchFinished():
        _release(event.id);
        if (_offered?.id == event.id) _offered = null;
        final coming = _coming;
        if (coming != null && coming.offer.id == event.id && !coming.over) {
          _endArrival(coming, event.names.length);
        }
        _receiving = null;
        _arriving = null;
        _pace = Pace();
        if (event.names.isNotEmpty) unawaited(_arrived(event));
        _changed();
    }
  }

  /// Says what arrived, and shows it if the user wants that.
  Future<void> _arrived(BatchFinished batch) async {
    final names = batch.names;
    final from = batch.from.name;
    _last = ((s) => s.lastReceivedFiles(from, names.length), now());
    _changed();
    if (_settings.showOnReceive) {
      unawaited(shell.showInFinder(batch.folder.path, names));
    }
    final where = batch.folder.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
    unawaited(
      shell
          .notify(
            title: strings.receivedTitle(from, names.length),
            body: names.length == 1 ? names.single : strings.inFolder(where),
            folder: batch.folder.path,
            names: names,
          )
          .then(_notificationsAllowed),
    );
  }

  /// Shows a received text and does what the user clicks: copy it, save it
  /// as a file, or nothing. A Copy that fails shows the text again, so it
  /// isn't lost: it can still be saved, or selected by hand.
  Future<void> _showText(TextReceived received) async {
    while (!_closed) {
      final TextAction action;
      try {
        action = await shell.showText(
          from: received.from.name,
          text: received.text,
          s: strings,
        );
      } catch (e) {
        log('show text: $e');
        return;
      }
      if (_closed) return;
      switch (action) {
        case TextAction.copy:
          try {
            await shell.copyText(received.text);
            _receipt(received, copied: true);
            return;
          } catch (e) {
            log('copy text: $e');
          }
        case TextAction.save:
          return _saveText(received);
        case TextAction.close:
          _receipt(received);
          return;
      }
    }
  }

  /// Copy and Save as file leave a receipt; Close (`neither`) takes the
  /// last one away, as the design's text page does.
  void _receipt(TextReceived received, {bool copied = false, String? folder}) {
    _textReceipt = copied || folder != null
        ? TextReceipt(
            from: received.from.name,
            at: now(),
            copied: copied,
            folder: folder,
          )
        : null;
    _changed();
  }

  /// Writes a received text into the folder, under the name it was sent
  /// with, or a free one when that is taken.
  Future<void> _saveText(TextReceived received) async {
    final folder = Directory(_settings.folder);
    final String name;
    try {
      await folder.create(recursive: true);
      final asked = safeFileName(received.name) ?? strings.textFileName(now());
      name = freeName(
        windows ? windowsFileName(asked) : asked,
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
    _receipt(received, folder: folder.path);
    if (_settings.showOnReceive) {
      unawaited(shell.showInFinder(folder.path, [name]));
    }
    unawaited(
      shell
          .notify(
            title: strings.textSavedTitle(received.from.name),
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
    final picked = await shell.chooseFolder(_settings.folder, strings);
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

  /// Gives this device the code in [raw], the one the user made or typed:
  /// from then on it sees, and is seen by, the devices with that code.
  /// `false`, and nothing changes, when [raw] isn't six digits.
  Future<bool> setCode(String raw) async {
    final code = cleanCode(raw);
    if (code == null) return false;
    final same = code == _settings.code;
    if (same && _settings.codeChosen) return true;
    await _save(_settings.copyWith(code: code, codeChosen: true));
    if (!same) await _startAnnouncing();
    return true;
  }

  /// Shows the interface in the language with this code; `null` follows
  /// the system again.
  Future<void> setLanguage(String? code) async {
    await _save(_settings.copyWith(language: code));
    await _setMenu();
    await _setBackground();
  }

  /// Whether a phone keeps receiving while the app is not on screen.
  Future<void> setBackground(bool value) async {
    await _save(_settings.copyWith(background: value));
    await _setBackground();
    _notificationsAllowed(await shell.allowNotifications());
  }

  Future<void> _setBackground() async {
    try {
      await shell.setBackground(_settings.background, strings);
    } catch (e) {
      log('background: $e');
    }
  }

  Future<void> _setMenu() async {
    try {
      await shell.setMenu(strings);
    } catch (e) {
      log('menu: $e');
    }
  }

  /// Remembers [device] as the one device this one sends to.
  Future<void> setTarget(SavedDevice device) =>
      _save(_settings.copyWith(target: device));

  /// Remembers the devices this one sends to, in this order; none with
  /// an empty list.
  Future<void> setTargets(List<SavedDevice> devices) =>
      _save(_settings.copyWith(targets: [...devices]));

  Future<void> setAskFirst(bool value) =>
      _save(_settings.copyWith(askFirst: value));

  /// Whether Finder opens with the new files selected after they arrive.
  Future<void> setShowOnReceive(bool value) =>
      _save(_settings.copyWith(showOnReceive: value));

  /// Whether the app looks by itself for a newer version.
  Future<void> setAutoUpdate(bool value) =>
      _save(_settings.copyWith(autoUpdate: value));

  /// Remembers that the app asked for the newest version at [at] and got
  /// an answer.
  Future<void> setUpdateChecked(DateTime at) =>
      _save(_settings.copyWith(updateCheckedAt: at));

  /// Remembers that the newer version with [number] was put before the
  /// user at [at].
  Future<void> setUpdateOffered(int number, DateTime at) =>
      _save(_settings.copyWith(updateOffered: (number, at)));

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
    _release(_active);
    _retry?.cancel();
    _closingArrival?.cancel();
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
