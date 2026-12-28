import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'activity.dart';
import 'activity_recording.dart';
import 'announcer.dart';
import 'events.dart';
import 'journal.dart';
import 'known_devices.dart';
import 'l10n.dart';
import 'link_share.dart';
import 'login_item.dart';
import 'peer_client.dart' show CircleAccess;
import 'settings.dart';
import 'shell.dart';
import 'sync_incoming.dart';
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
    this.folder,
    this.canShowSaved = false,
    this.id,
    this.fromId,
    this.request,
    this.checked = false,
    this.skipped = 0,
    this.skippedBytes = 0,
    this.copies = 0,
    this.copyBytes = 0,
  });

  /// The sender checked for duplicates first; the numbers below say
  /// what it found. Without a check they are all nothing.
  final bool checked;

  /// How many files the sender left out because they are here already,
  /// and their size: "Already here · skipped 5".
  final int skipped;
  final int skippedBytes;

  /// How many of the [count] files are copies the sender's user asked
  /// for of files that are here (each marked, [FileView.copy]), and
  /// their size.
  final int copies;
  final int copyBytes;

  /// The files that were not here, or were here in another version.
  int get newCount => count - copies;
  int get newBytes => bytes - copyBytes;

  /// How many copies are saved so far, and how many of the other files:
  /// "3 saved · 5 copies".
  int get copied =>
      files.where((file) => file.copy && file.stage == FileStage.done).length;
  int get savedNew =>
      files.where((file) => !file.copy && file.stage == FileStage.done).length;

  /// What arrives, as one thing: another request has another.
  final Object? id;

  /// The name of the device that sends.
  final String from;

  /// That device's id, and the id of its request when it said that it can
  /// be asked for what does not arrive.
  final String? fromId;
  final String? request;

  /// Whether the sender can be asked for the rest: it broke off, and
  /// nobody stopped it here.
  bool get canGetRest =>
      over && !ok && !stopped && fromId != null && request != null;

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

  /// Where the files were saved, kept with the arrival when it ends (the
  /// receiving folder may be another by the time it is reopened): the
  /// receiving folder, or, when they arrived as one folder, that folder
  /// in it under the name it got there ("Trip (2)" beside an older
  /// "Trip").
  final String? folder;

  /// Whether `AppController.showSaved` has files of it to show.
  final bool canShowSaved;
}

/// Where the privacy policy is published: a page of the studio's site,
/// with the text of `PRIVACY.md` (change both together). Google Play and
/// the App Store want the policy to be reachable from inside the app,
/// and the same address is given to them (`docs/stores.md`). One address
/// in every language.
const kPrivacyAddress = 'https://aicodestudio.dev/filesyncer/privacy/';

/// How long home shows a result of receiving that went well (files
/// that were all saved, what was done with a text) before it lets go of
/// it by itself.
const kResultStays = Duration(seconds: 3);

/// How long a received text that nobody copied, saved or closed stays
/// open. Nothing else keeps it, so it has to outlast a night or a day at
/// work; after that it only stands before what is new.
const kTextStays = Duration(hours: 12);

/// What was done with the last text that arrived, for home.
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

/// A received text whose page is open.
class _OpenText {
  _OpenText(this.received, this.at);

  final TextReceived received;

  /// When it arrived.
  final DateTime at;

  /// It was copied or saved: it is somewhere else too.
  bool acted = false;

  /// Completes when the app takes the page away.
  final gone = Completer<void>();
}

/// One file of an arrival, while the arrival is shown.
class _Row {
  _Row(this.index, this.name, this.bytes, {this.copy = false});

  /// The sender marked it as a copy of a file that is here.
  final bool copy;

  /// The row the receiver names it by: its place in the request.
  final int index;
  String name;
  int bytes;
  FileStage stage = FileStage.waiting;
  int received = 0;
  final pace = Pace();
  Transfer? progress;

  /// Where it was saved, once it was: its page draws a small picture of
  /// it from there, and opens it.
  String? path;

  FileView get view => FileView(
    name: name,
    bytes: bytes,
    stage: stage,
    through: received,
    progress: progress,
    index: index,
    copy: copy,
    source: path,
  );
}

/// The files of one request that are arriving, or have arrived.
class _Coming {
  _Coming(this.offer) {
    for (final (i, file) in offer.files.indexed) {
      rows[i] = _Row(i, file.name, file.bytes, copy: file.copy);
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

  /// Once it is over: the receiving folder its files went into, and the
  /// names they were saved under there (`Trip (2)/Day 1/a.jpg`).
  String? base;
  List<String> names = const [];

  /// Where the files are: [base], or, when all of them arrived in one
  /// folder of their own, that folder in it, under the name it was saved
  /// with (a second "Trip" is "Trip (2)").
  String? get folder {
    final base = this.base;
    if (base == null) return null;
    final tops = {
      for (final name in names) name.contains('/') ? name.split('/').first : '',
    };
    if (tops.length != 1 || tops.single.isEmpty) return base;
    final end = base.endsWith('/') || base.endsWith('\\');
    final slash = base.contains('\\') && !base.contains('/') ? '\\' : '/';
    return '$base${end ? '' : slash}${tops.single}';
  }

  /// Whether its popup is open.
  bool shown = true;
}

/// **Add another device** while it is shown: the six digits the new device types,
/// how long they still work, and how it stands. It tells its listeners of
/// every change: every second while the digits work, and at once when a
/// device was added or a try failed.
class Adding extends ChangeNotifier {
  Adding({
    required this.digits,
    required this._left,
    this._state = JoinHostState.open,
    this._failures = 0,
    this._addedName,
  });

  /// What the new device types. A secret: shown, never logged or sent.
  final String digits;

  Duration _left;
  JoinHostState _state;
  int _failures;
  String? _addedName;

  /// How long the digits still work, in whole seconds; zero once they
  /// don't.
  Duration get left => _left;

  JoinHostState get state => _state;

  /// How many handshakes failed: wrong digits, or one that was dropped.
  int get failures => _failures;

  /// The name of the device that was added; `null` until one was.
  String? get addedName => _addedName;

  /// Shows what is given, and tells the listeners when anything changed.
  void update({
    Duration? left,
    JoinHostState? state,
    int? failures,
    String? addedName,
  }) {
    final before = (_left, _state, _failures, _addedName);
    _left = left ?? _left;
    _state = state ?? _state;
    _failures = failures ?? _failures;
    _addedName = addedName ?? _addedName;
    if ((_left, _state, _failures, _addedName) != before) notifyListeners();
  }
}

/// What a device makes of its key, made once for each key: the identity
/// in particular is one object for as long as the key stays, because a
/// client keeps its connections for as long as it gets the same one.
class _Circle {
  _Circle(this.text, this.key);

  /// The key as the settings hold it.
  final String text;
  final CircleKey key;

  /// Made when it is first needed: making a certificate takes a while.
  late final CircleIdentity identity = CircleIdentity.of(key);
  late final String bearer = key.bearer;
  late final String tag = key.tag;
}

/// The host of **Add another device**, which tells the controller after every
/// step of a new device, so that what is shown and announced follows at
/// once.
class _Host extends JoinHost {
  _Host({
    required super.digits,
    required super.me,
    required super.key,
    required super.now,
    required this.stepped,
  });

  final void Function() stepped;

  @override
  JoinStart start(Peer from, Uint8List share) {
    try {
      return super.start(from, share);
    } finally {
      stepped();
    }
  }

  @override
  JoinFinish finish(String session, Uint8List confirm) {
    try {
      return super.finish(session, confirm);
    } finally {
      stepped();
    }
  }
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
    this.systemLanguages = systemLanguagesNow,
    this.now = DateTime.now,
    this.log = print,
    this.retryEvery = const Duration(seconds: 5),
    this.windows = false,
    this.apple,
    this.progressEvery = const Duration(milliseconds: 250),
    this.resultStays = kResultStays,
    this.textsEvery = const Duration(minutes: 1),
    this.countdownEvery = const Duration(seconds: 1),
    KnownDevices? known,
    this.folderUsable,
  }) : _settings = Settings(folder: store.defaultFolder),
       _known = known ?? KnownDevices();

  /// The devices of the circle that were reached at some time; without a
  /// database, for this run only.
  final KnownDevices _known;

  /// Whether files can be saved into a folder, on a device that knows it
  /// before any file is tried: an Android phone, which saves only into
  /// some folders. Asked once, at the start, for the folder in force; one
  /// that cannot be used is the [problem] from then on, and not only
  /// after another device was turned away. `null` where only a file that
  /// arrives can tell (a computer: asking a Mac would make it ask its
  /// user about the folder at every start).
  final FutureOr<bool> Function(String folder)? folderUsable;

  /// The history of what was sent and received: every flow writes into
  /// it what reached its end. Set before [start]; without it nothing is
  /// recorded, and everything else is as ever.
  Activity? activity;

  /// Files shared by link with somebody who has no File Syncer; `null`
  /// where there is no such thing (in most tests).
  LinkShare? links;

  /// The log that is kept in files and copied from **Settings → App →
  /// Logs**; `null` where there is none (in tests).
  Journal? journal;

  /// Follows what arrives by hand, for the history.
  late final ArrivalRecorder _arrivals = ArrivalRecorder(() => activity, now);

  /// The receiving side of auto-sync folders: the receiver gets its book
  /// from it and tells it what happens. Set before [start]; without it
  /// this device takes no folder by itself and does not say it can.
  SyncIncoming? syncIncoming;
  StreamSubscription<SyncEvent>? _syncEvents;

  /// The devices of this device's circle that it has reached, by their
  /// ids, each with when it last answered; none without a key.
  Map<String, KnownDevice> get knownDevices {
    final circle = tag;
    return circle == null ? const {} : _known.byId(circle);
  }

  /// The device [peer] answered just now as one of this device's circle,
  /// or sent something to it: a search found it and it proved itself, a
  /// send reached it, or its files or text arrived. It is written down
  /// with this moment and the name it has now. Never called for a device
  /// that was only looked for, for one with version 1, or for one that is
  /// not of the circle.
  ///
  /// [type] and [folders] are what it said of itself in this contact:
  /// what kind of device it is, and that it keeps folders. A search says
  /// them; files that arrive say neither, and what is known stays.
  void sawDevice(
    Peer peer, {
    DeviceType type = DeviceType.unknown,
    bool? folders,
    bool? checks,
  }) {
    final circle = tag;
    if (circle == null || _closed || peer.id == _settings.id) return;
    _known.saw(
      circle,
      id: peer.id,
      name: peer.name,
      at: now(),
      type: type,
      folders: folders,
      checks: checks,
    );
    _changed();
  }

  /// Told each time a device of this device's circle speaks to it as
  /// itself (it asks to send, a file or a text of it arrives, it was
  /// just added): who, and where it can be asked back, when that is
  /// known. The list of devices listens (`SendController.heardFrom`).
  void Function(Peer from, Uri? address)? onHeard;

  /// Told that a device wants what it did not get of the request it knows
  /// by this id, and says whether that goes to it now
  /// (`SendController.sendRest`).
  RestAnswer Function(Peer from, String request)? onRest;

  /// Asks the device with this id for the rest of a request of its own
  /// (`SendController.askRest`); `null` when it does not answer.
  Future<RestAnswer?> Function(String device, String request)? askRest;

  /// Asks the sender of [arrival] for what did not arrive.
  Future<RestAnswer?> getRest(Arrival arrival) async {
    if (!arrival.canGetRest) return null;
    return askRest?.call(arrival.fromId!, arrival.request!);
  }

  /// How long a device that keeps speaking is not written down again
  /// ([sawDevice]): every file of a transfer speaks.
  static const heardEvery = Duration(seconds: 5);

  /// Whether the user is being asked about files sent by hand right
  /// now: nothing else is put before that question.
  bool get asking => _asking != null;

  /// The id of the device that is talking to this one right now: the one
  /// whose request the user is being asked about, or whose files are
  /// arriving. `null` when nobody is.
  String? get receivingFrom {
    final coming = _coming;
    if (coming != null && !coming.over) return coming.offer.from.id;
    final offered = _offered;
    if (offered != null && offered.id == _asking) return offered.from.id;
    return null;
  }

  /// The receiver heard [from], from [address]: only a device with the
  /// circle's key gets this far, so it is there now. It names itself,
  /// though, so what is no device's id is nobody. Nothing here waits:
  /// the request that brought it is answered meanwhile.
  void _heard(Peer from, InternetAddress? address) {
    if (_closed || tag == null) return;
    if (!isDeviceId(from.id) || from.id == _settings.id) return;
    onHeard?.call(from, askBackAt(address));
    final last = knownDevices[from.id]?.lastSeen;
    if (last == null || now().toUtc().difference(last).abs() >= heardEvery) {
      sawDevice(from);
    }
  }

  /// The ids of the devices of this device's circle in the order the
  /// user gave them on Home; `null` when they never gave one, and without
  /// a key. It is kept on this device only, by the circle's tag, and goes
  /// with the circle when this device leaves it.
  List<String>? get deviceOrder {
    final circle = tag;
    return circle == null ? null : _known.order(circle);
  }

  /// Keeps [ids] as that order. `true` when it is kept; `false` when it
  /// could not be written, and then the order before stays.
  bool saveDeviceOrder(List<String> ids) {
    final circle = tag;
    if (circle == null || _closed) return false;
    return _known.saveOrder(circle, ids);
  }

  /// Drops the device with [id] from what is known of the circle: it has
  /// another id now. Its place in the order the user gave goes with it.
  void forgetDevice(String id) {
    final circle = tag;
    if (circle == null) return;
    _known.forget(circle, id);
    _changed();
  }

  /// How long a result of receiving that went well stays on home
  /// ([kResultStays]).
  final Duration resultStays;

  /// How often the open texts are looked over for old ones. Often, and
  /// not once when the oldest is due: a computer's timers stand still
  /// while it sleeps.
  final Duration textsEvery;

  /// How often **Add another device** counts down, and settles a handshake that
  /// ran out of time.
  final Duration countdownEvery;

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

  /// What every copy of one build shares. With the code of version 1 it
  /// gives the [oldTag].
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

  /// The system's languages as they are at this moment.
  static List<String> systemLanguagesNow() => [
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

  /// The circle the receiver shows the certificate of, and is announced in.
  _Circle? _listeningAs;
  StreamSubscription<ReceiverEvent>? _events;
  Timer? _retry;
  bool _closed = false;
  bool _suspended = false;

  /// What was made of the key the settings hold, or of the last one.
  _Circle? _made;

  /// **Add another device**: its host, what it shows, and its countdown. The host
  /// and what it shows stay once it closed by itself, to say how it
  /// ended, until [closeAdding].
  _Host? _host;
  Adding? _adding;
  Timer? _countdown;

  /// The request the screen is kept on for, if any.
  String? _active;

  bool _portBusy = false;

  /// The port it listens on is taken by another app.
  bool get portTaken => _portBusy;
  bool _folderBad = false;
  bool _notFindable = false;
  bool _notificationsOff = false;
  (int, int)? _receiving;
  Transfer? _arriving;
  Pace _pace = Pace();

  /// The received texts whose pages are open, the newest last, and what
  /// looks them over for old ones meanwhile.
  final _texts = <_OpenText>[];
  Timer? _textsWatch;

  /// The request whose pop-up is on screen, if any.
  String? _asking;

  /// The request for files that was decided about last: the one whose
  /// files may start to arrive.
  Offer? _offered;

  /// The arrival a page shows.
  _Coming? _coming;

  Arrival? _lastArrival;
  bool _lastOpen = false;
  TextReceipt? _textReceipt;

  /// What takes a result that went well off home: the last
  /// arrival's, and the receipt of a text.
  Timer? _arrivalGoing;
  Timer? _receiptGoing;
  DateTime? _resultsGone;

  Settings get settings => _settings;

  /// The texts of the language the interface is shown in: the one chosen
  /// in the settings, else the system's.
  Strings get strings => stringsOf(
    langOf(settings.language, systemLanguages()),
    windows: windows,
    apple: apple,
  );

  /// What is made of the key the settings hold; `null` without a key.
  _Circle? get _current {
    final text = settings.key;
    if (text == null) return null;
    final made = _made;
    if (made != null && made.text == text) return made;
    final key = CircleKey.decode(text);
    return key == null ? null : _made = _Circle(text, key);
  }

  /// The key this device shares with the user's other devices; `null`
  /// until it has one.
  CircleKey? get circle => _current?.key;

  /// Whether this device has its key. Without one it neither listens nor
  /// announces, and reaches nobody: it is new to the user's devices.
  bool get hasKey => _current != null;

  /// This device's circle: the certificate its receiver shows, and the key
  /// a device it sends to must hold; `null` without a key. One object for
  /// as long as the key stays, and a new one when the key changes.
  CircleIdentity? get identity => _current?.identity;

  /// How this device reaches the devices of its circle: the [identity]
  /// their certificates must hold and the bearer its requests carry (and
  /// that it wants to see in the requests it gets: only the devices with
  /// its key know it), both of one key, the key of the moment; `null`
  /// without a key.
  CircleAccess? get access {
    final circle = _current;
    if (circle == null) return null;
    return (identity: circle.identity, bearer: circle.bearer);
  }

  /// What the devices of this device's circle announce; `null` without a
  /// key.
  String? get tag => _current?.tag;

  /// What a device of version 1 with this device's old code announces, by
  /// which it is shown as one of the user's own that still has to be
  /// updated: only when the code was the user's (made or typed), and so
  /// shared with their other devices. `null` otherwise.
  String? get oldTag {
    final s = settings;
    return s.codeChosen && s.code.isNotEmpty ? codeTag(secret, s.code) : null;
  }

  /// The port the receiver listens on, or `null` while it can't.
  int? get listeningPort => _listeningAs == null ? null : _receiver?.port;

  /// The port on which this device answers who it is: [listeningPort], or,
  /// while it has no key, the port on which it says only that it is not
  /// set up.
  int? get answeringPort => _receiver?.port;

  /// What happened with the network in the last hour, for the report of
  /// **Check connection**. Kept in memory only.
  late final EventLog events = EventLog(now: now);

  /// When the app started, as far as this controller knows.
  late final DateTime _began = now();

  /// How long the app has been running.
  Duration get running => now().difference(_began);

  /// The certificate of a device that has no key: of a key that is made
  /// for it alone and that nobody else ever has. Made when it is first
  /// needed.
  late final CircleIdentity _nobody = CircleIdentity.of(CircleKey.random());

  /// What keeps this device from receiving, and what to do about it.
  String? get problem {
    if (_portBusy) return strings.portBusy(port);
    if (_folderBad) return strings.cantSave;
    if (_notFindable) return notFindable(strings);
    return null;
  }

  /// How far the files that are arriving are, how fast they come and how
  /// long they still take; `null` when nothing is arriving.
  Transfer? get receivingProgress => _receiving == null ? null : _arriving;

  /// Whether files are arriving that the user can stop: from the first
  /// file, or from Save on a request that was asked about, as its page.
  bool get canCancelReceiving => _receiving != null || incoming != null;

  /// What the page of an arrival shows, or `null` when there is none:
  /// from Save on a request that was asked about, or else from the first
  /// file of a request that starts to arrive, until it is closed; and
  /// [lastArrival] while [showLastArrival] has it open.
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
    folder: coming.folder,
    canShowSaved: coming.over && coming.names.isNotEmpty,
    id: coming,
    fromId: coming.offer.from.id,
    request: coming.offer.rest ? coming.offer.id : null,
    checked: coming.offer.plan != null,
    skipped: coming.offer.plan?.skipped ?? 0,
    skippedBytes: coming.offer.plan?.skippedBytes ?? 0,
    copies: coming.offer.plan?.copies ?? 0,
    copyBytes: coming.offer.plan?.copyBytes ?? 0,
  );

  /// What the last arrival that ended left in the folder, to show there.
  (String, List<String>)? _savedLast;

  /// Shows the files of the last arrival that ended where they were
  /// saved: selected in Finder or Explorer, or their folder in the Files
  /// app. Of a folder that arrived as a folder, the folder itself.
  /// Nothing when none was saved.
  Future<void> showSaved() async {
    final saved = _savedLast;
    if (saved == null || saved.$2.isEmpty) return;
    final shown = <String>{for (final name in saved.$2) name.split('/').first};
    await shell.showInFinder(saved.$1, [...shown]);
  }

  /// Closes the page of the arrival (also one that [showLastArrival]
  /// opened). The files go on arriving without it; one that is over is
  /// kept as [lastArrival] only.
  void closeArrival() {
    final coming = _coming;
    if (coming == null || !coming.shown) {
      if (_lastOpen) {
        _lastOpen = false;
        _lookedAt();
        _changed();
      }
      return;
    }
    coming.shown = false;
    if (coming.over) {
      _dropArrival();
      _arrivalOnHome();
      _lookedAt();
    }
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

  // What the receiving pages and home know besides the arrival that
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
  /// box was answered; `null` before any, and again [resultStays] after
  /// it was said.
  TextReceipt? get textReceipt => _textReceipt;

  /// Results that ended at this moment or before have been shown long
  /// enough: home says nothing of them any more. It is when the last
  /// arrival that went well ended, from [resultStays] after its page was
  /// gone; `null` before any. An arrival that did not all come never
  /// sets it: it stays until something newer ends.
  DateTime? get resultsGoneAt => _resultsGone;

  /// The page of the last arrival was closed with its end on it. One
  /// that did not all come was looked at with that, and home lets go of
  /// it; one that went well goes by itself ([_arrivalOnHome]).
  void _lookedAt() {
    final last = _lastArrival;
    if (last == null || last.ok) return;
    _resultsGone = last.ended ?? now();
  }

  /// The last arrival is home's from now on: one that went well goes
  /// from there after [resultStays].
  void _arrivalOnHome() {
    _arrivalGoing?.cancel();
    _arrivalGoing = null;
    final last = _lastArrival;
    if (last == null || !last.ok) return;
    _arrivalGoing = Timer(resultStays, () {
      _arrivalGoing = null;
      if (_closed || !identical(_lastArrival, last)) return;
      _resultsGone = last.ended ?? now();
      _changed();
    });
  }

  /// The arrival is over with [saved] files in the folder: in [into],
  /// under [names], when the receiver said so. A file that was still on
  /// its way did not come. A page that was put away is gone with it; one
  /// that is shown stays to say how it went, until it is closed.
  void _endArrival(
    _Coming coming,
    int saved, {
    Directory? into,
    List<String> names = const [],
  }) {
    for (final row in coming.rows.values) {
      if (row.stage == FileStage.going) {
        row
          ..stage = FileStage.failed
          ..received = 0;
      }
      row.progress = null;
      // Where the receiver says it saved them.
      if (row.path != null && into != null) {
        row.path = '${into.path}/${row.name}';
      }
    }
    coming
      ..over = true
      ..ended = now()
      ..base = into?.path ?? _settings.folder
      ..names = names
      ..saved = saved
      ..ok =
          saved == coming.offer.count &&
          coming.rows.values.every((r) => r.stage == FileStage.done);
    _lastArrival = _viewOf(coming);
    _savedLast = (coming.base ?? _settings.folder, coming.names);
    events.arrivalEnded(
      coming.offer.from.name,
      saved: saved,
      count: coming.offer.count,
      bytes: coming.offer.bytes,
      how: coming.ok ? 'saved' : (coming.stopped ? 'stopped' : 'interrupted'),
    );
    if (!coming.shown) {
      // Closed while it arrived: its end is for home.
      _dropArrival();
      _arrivalOnHome();
    }
  }

  void _dropArrival() {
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

  /// Stops the files that are arriving, or, between Save and the first
  /// file, the request that was saved. The file that is on its way in is
  /// dropped; the files that arrived whole stay and are said as after any
  /// arrival. Nothing when there is neither.
  void cancelReceiving() {
    final coming = _coming;
    // Before its first file too: the page opens at Save.
    if (coming != null && !coming.over) coming.stopped = true;
    _arrivals.stoppedHere();
    _receiver?.cancel();
  }

  /// A second line for something worth fixing that doesn't stop the app.
  String? get hint => _notificationsOff ? notificationsOff(strings) : null;

  void _changed() {
    if (!_closed) notifyListeners();
  }

  Future<void> start() async {
    _began;
    _settings = await store.load();
    _savedKey = _settings.key;
    final usable = folderUsable;
    if (usable != null && !await usable(_settings.folder)) {
      events.note('The receiving folder cannot be used');
      _folderBad = true;
    }
    shell.onShowFolder = showFolder;
    unawaited(_setMenu());
    unawaited(_setAppearance());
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

  /// Tells the system to start the app at login, or not: as the settings
  /// say, or as [on] says. Whether the system took it.
  Future<bool> _applyLoginItem([bool? on]) async {
    try {
      await loginItem?.set(on ?? _settings.startAtLogin);
      return true;
    } on FileSystemException catch (e) {
      log('login item: ${e.message}');
      return false;
    } on LoginItemFailure catch (e) {
      log('login item: ${e.message}');
      return false;
    }
  }

  /// The app is no longer on the phone's screen: a phone that doesn't
  /// receive in the background stops receiving until [backOnScreen], and
  /// what **Add another device** kept awake is let go meanwhile.
  Future<void> leftScreen() async {
    _onScreen = false;
    events.screen(on: false);
    putAwayResults();
    _tellAwake();
    if (!_settings.background) await suspend();
  }

  /// What is over and stood on the screen is put away, as if each had
  /// been closed: the page of an arrival that ended, what Home says of
  /// the last arrival (also one that did not all come) and of the last
  /// text. The owner's rule: a result is for the time the app is open;
  /// who opens it again starts on Home, and Activity keeps what was
  /// (`docs/decisions.md`, "Results go when the phone's app is left").
  /// Files that are still arriving keep their page, and what ends while
  /// the app is away is there to see when it is back. A text that was
  /// not answered stays: nothing else keeps it. A phone does it when its
  /// app leaves the screen ([leftScreen]), a computer when its window is
  /// closed.
  void putAwayResults() {
    var changed = false;
    final coming = _coming;
    if (coming != null && coming.shown && coming.over) {
      coming.shown = false;
      _dropArrival();
      changed = true;
    }
    if (_lastOpen) {
      _lastOpen = false;
      changed = true;
    }
    _arrivalGoing?.cancel();
    _arrivalGoing = null;
    final last = _lastArrival;
    final ended = last?.ended;
    if (last != null && _coming == null) {
      final gone = _resultsGone;
      final at = ended ?? now();
      if (gone == null || gone.isBefore(at)) {
        _resultsGone = at;
        changed = true;
      }
    }
    if (_textReceipt != null) {
      _receiptGoing?.cancel();
      _receiptGoing = null;
      _textReceipt = null;
      changed = true;
    }
    if (changed) _changed();
  }

  /// Closes the received texts that have been open for [kTextStays] or
  /// longer: who opens the app is not shown yesterday's. Looked at when a
  /// text comes, when the app comes back to the screen, and every
  /// [textsEvery] while one is open.
  void putAwayOldTexts() {
    final at = now();
    _takeAway((text) => at.difference(text.at) >= kTextStays);
  }

  /// The app is on the phone's screen again: **Add another device**, if it is
  /// still open, keeps the phone awake again where it was let go. Its time
  /// may have run out meanwhile, while its countdown did not run.
  Future<void> backOnScreen() {
    _onScreen = true;
    events.screen(on: true);
    putAwayOldTexts();
    _followHost();
    _tellAwake();
    return resume();
  }

  /// Whether the app is on the phone's screen; a computer's always is.
  bool _onScreen = true;

  /// Stops receiving and announcing until [resume]: on a phone that
  /// doesn't receive in the background, while the app is not on screen. A
  /// request that is open ends.
  Future<void> suspend() => _inTurn(_suspend);

  Future<void> _suspend() async {
    if (_closed || _suspended) return;
    _suspended = true;
    await _stopReceiving();
  }

  /// Listens and announces anew, with the key of now: the certificate, the
  /// bearer and the tag change with it. What was arriving is cut off. With
  /// [unlessSame], nothing is done when, by its turn, the receiver listens
  /// with the key of now already.
  Future<void> _relisten({bool unlessSame = false}) => _inTurn(() async {
    if (_closed) return;
    if (unlessSame && _listeningAs?.text == _settings.key) return;
    await _stopReceiving();
    await _listen();
  });

  /// Stops announcing and listening. A request that is open ends.
  Future<void> _stopReceiving() async {
    _retry?.cancel();
    events.announcing('stopping');
    await announcer.stop();
    events.announcing('stopped');
    final receiver = _receiver;
    _receiver = null;
    _listeningAs = null;
    if (receiver != null) events.stoppedListening();
    await receiver?.close();
    await _events?.cancel();
    _events = null;
    await _syncEvents?.cancel();
    _syncEvents = null;
    syncIncoming?.stoppedListening();
    _arrivals.cutOff(_settings.folder);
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

  /// Listens with the circle's certificate, and announces. Without a key
  /// no device could reach this one: it only says that it is not set up
  /// ([_listenBare]).
  Future<void> _listen() async {
    if (_closed || _suspended || _receiver != null) return;
    final circle = _current;
    if (circle == null) return _listenBare();
    try {
      final receiver = await Receiver.start(
        security: circle.identity.serverContext(),
        folder: () => Directory(_settings.folder),
        // The bearer of the key of the moment: once the key changed, nothing
        // gets in until a receiver with the new certificate takes over.
        token: () => (_current ?? circle).bearer,
        tag: () => circle.tag,
        joining: _addingOpen,
        join: () => _host,
        me: () => _settings.me,
        type: () => _settings.deviceType,
        decide: _decide,
        port: port,
        address: address,
        log: log,
        windowsNames: windows,
        progressEvery: progressEvery,
        onHeard: _heard,
        onRest: (from, request) =>
            onRest?.call(from, request) ?? RestAnswer.gone,
        syncBook: syncIncoming?.bookFor(circle.tag),
      );
      if (_closed || _suspended) {
        await receiver.close();
        return;
      }
      _receiver = receiver;
      _listeningAs = circle;
      _events = receiver.events.listen(_onEvent);
      _syncEvents = receiver.syncEvents.listen(syncIncoming?.onEvent);
      _portBusy = false;
      events.listening(receiver.port);
      log('listening on port ${receiver.port}, saving to ${_settings.folder}');
      _changed();
      await _startAnnouncing();
    } on SocketException catch (e) {
      log('cannot listen on port $port: ${e.message}');
      if (!_portBusy) events.portBusy(port);
      _portBusy = true;
      _changed();
      _retry = Timer(retryEvery, () => _inTurn(_listen));
    }
  }

  /// A device without a key: it answers who it is and that it is not set
  /// up, and announces the same, so that **Check connection** on another
  /// device can say why this one is not in its list. It takes nothing: no
  /// request, no file, no adding. A port that is taken is tried again,
  /// and is no problem to tell the user of, who has nothing to receive
  /// yet.
  Future<void> _listenBare() async {
    try {
      final receiver = await Receiver.start(
        setUp: false,
        security: _nobody.serverContext(),
        folder: () => Directory(_settings.folder),
        token: () => '',
        me: () => _settings.me,
        decide: (_) => false,
        port: port,
        address: address,
        log: log,
      );
      if (_closed || _suspended || _current != null) {
        await receiver.close();
        return;
      }
      _receiver = receiver;
      _listeningAs = null;
      events.notSetUp(receiver.port);
      await _startAnnouncing();
    } on SocketException catch (e) {
      log('cannot answer on port $port: ${e.message}');
      _retry = Timer(retryEvery, () => _inTurn(_listen));
    }
  }

  /// Announces this device under its current id and name, in the circle it
  /// listens in, and whether **Add another device** is open; or, without a key,
  /// as not set up.
  Future<void> _startAnnouncing() async {
    final receiver = _receiver;
    final circle = _listeningAs;
    if (_closed || _suspended || receiver == null) return;
    // Before and after: a plugin that never comes back leaves the first
    // line without the second.
    events.announcing(
      'starting on port ${receiver.port}'
      '${circle == null ? ', not set up' : ''}'
      '${circle != null && _addingOpen() ? ', Add another device open' : ''}',
    );
    await announcer.start(
      me: _settings.me,
      type: _settings.deviceType,
      tag: circle?.tag,
      joining: circle != null && _addingOpen(),
      sync: circle != null && (syncIncoming?.available ?? false),
      port: receiver.port,
      onState: (findable) {
        events.announcing(findable ? 'findable' : 'not findable');
        // Nobody looks for a device that is not set up.
        if (circle == null) return;
        if (_closed || _notFindable == !findable) return;
        _notFindable = !findable;
        _changed();
      },
    );
    events.announcing('start came back');
  }

  FutureOr<bool> _decide(Offer offer) {
    // The receiver only asks once the folder proved usable.
    if (_folderBad) {
      _folderBad = false;
      _changed();
    }
    _hold(offer.id);
    events.incoming(
      offer.from.name,
      offer.kind == OfferKind.text
          ? 'a request: a text'
          : 'a request: ${offer.count} files, ${offer.bytes} bytes'
                '${offer.plan != null ? ', checked for duplicates' : ''}'
                '${_settings.askFirst ? ', the user is asked' : ''}',
    );
    // A text is shown, not saved: its window is the question.
    if (offer.kind == OfferKind.text) return true;
    // Its files may start to arrive: with the first of them its popup
    // opens.
    _offered = offer;
    _arrivals.offered(offer);
    if (!_settings.askFirst) {
      _arrivals.accepted(offer.id);
      return true;
    }
    _asking = offer.id;
    final request = Incoming(
      from: offer.from.name,
      count: offer.count,
      bytes: offer.bytes,
      folder: _settings.folder,
      files: offer.files,
      checked: offer.plan != null,
      skipped: offer.plan?.skipped ?? 0,
      skippedBytes: offer.plan?.skippedBytes ?? 0,
      copies: offer.plan?.copies ?? 0,
      copyBytes: offer.plan?.copyBytes ?? 0,
    );
    return shell
        .ask(request, strings)
        .then((save) {
          events.incoming(offer.from.name, save ? 'saved' : 'declined');
          if (!save) {
            _release(offer.id);
            // Their own "no"; a question that was closed for them is none.
            _arrivals.declined(offer.id);
          } else {
            _arrivals.accepted(offer.id);
          }
          if (save && _comingFor(offer.id) != null) {
            // Save leads straight to the page of the files, every one of
            // them waiting: nothing shows between the question and it.
            _changed();
          }
          return save;
        })
        .whenComplete(() {
          if (_asking == offer.id) _asking = null;
        });
  }

  void _onEvent(ReceiverEvent event) {
    switch (event) {
      case OfferWithdrawn(:final id):
        events.note('A request was taken back by its sender');
        _arrivals.withdrawn(id);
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
        _arrivals.saved(event.id, event.row, index, event.name);
        final row = _comingFor(event.id)?.rows[event.row];
        if (row != null) {
          row
            ..name = event.name
            // In the folder as it is set now; the end of the arrival
            // says where it really was ([_endArrival]).
            ..path = '${_settings.folder}/${event.name}'
            ..stage = FileStage.done
            ..received = row.bytes
            ..progress = null;
        }
        _changed();
      case FileArriving(:final id, :final row, :final received):
        _arrivals.arriving(id, row, event.name, event.bytes);
        final coming = _comingFor(id);
        if (coming == null) break;
        final file = coming.rows.putIfAbsent(
          row,
          () => _Row(row, event.name, event.bytes),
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
        events.note('The receiving folder cannot be used');
        _folderBad = true;
        _changed();
      case TextReceived():
        events.incoming(event.from.name, 'a text arrived');
        _arrivals.text(event.from);
        _sentHere(event.from);
        _changed();
        unawaited(_showText(event));
      case BatchFinished():
        _arrivals.finished(event.id, event.folder, event.names);
        _release(event.id);
        if (_offered?.id == event.id) _offered = null;
        final coming = _coming;
        if (coming != null && coming.offer.id == event.id && !coming.over) {
          _endArrival(
            coming,
            event.names.length,
            into: event.folder,
            names: event.names,
          );
        }
        _receiving = null;
        _arriving = null;
        _pace = Pace();
        if (event.names.isNotEmpty) {
          _sentHere(event.from);
          unawaited(_arrived(event));
        }
        _changed();
    }
  }

  /// Something of [from] arrived: only a device with the circle's key
  /// gets this far, so it is seen now. It names itself, though, so what
  /// is no device's id is not written down.
  void _sentHere(Peer from) {
    if (isDeviceId(from.id)) sawDevice(from);
  }

  /// Says what arrived, and shows it if the user wants that.
  Future<void> _arrived(BatchFinished batch) async {
    final names = batch.names;
    final from = batch.from.name;
    _changed();
    if (_settings.showOnReceive) {
      // Of a folder that arrived as a folder, the folder itself is shown.
      final shown = <String>{for (final name in names) name.split('/').first};
      unawaited(shell.showInFinder(batch.folder.path, [...shown]));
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

  /// Shows a received text, at once and over any that is open, until the
  /// user closes it. Copy and Save as file act while it is shown, as often
  /// as they are pressed, and it stays: a Copy or a Save that fails loses
  /// nothing.
  ///
  /// The older texts under it go if they were copied or saved, or are
  /// old ([putAwayOldTexts]); the others wait there, because nothing else
  /// keeps them.
  Future<void> _showText(TextReceived received) async {
    putAwayOldTexts();
    _takeAway((text) => text.acted);
    final open = _OpenText(received, now());
    _texts.add(open);
    _textsWatch ??= Timer.periodic(textsEvery, (_) => putAwayOldTexts());
    try {
      await shell.showText(
        from: received.from.name,
        text: received.text,
        s: strings,
        copy: () async {
          if (_closed) return false;
          try {
            await shell.copyText(received.text);
          } catch (e) {
            log('copy text: $e');
            return false;
          }
          open.acted = true;
          _receipt(received, copied: true);
          return true;
        },
        save: () async {
          if (_closed) return null;
          final name = await _saveText(received);
          if (name != null) open.acted = true;
          return name;
        },
        gone: open.gone.future,
      );
    } catch (e) {
      log('show text: $e');
      return;
    } finally {
      _texts.remove(open);
      _watchTexts();
    }
    // One that the app took away says nothing: the user did nothing.
    if (_closed || open.gone.isCompleted) return;
    // Closed with neither: the last receipt goes.
    if (!open.acted) _receipt(received);
  }

  /// Closes the pages of the open texts that [which] names.
  void _takeAway(bool Function(_OpenText text) which) {
    final going = _texts.where(which).toList();
    if (going.isEmpty) return;
    for (final text in going) {
      _texts.remove(text);
      text.gone.complete();
    }
    events.note('Older texts put away: ${going.length}');
    _watchTexts();
  }

  /// With no text open there is nothing to look over.
  void _watchTexts() {
    if (_texts.isNotEmpty) return;
    _textsWatch?.cancel();
    _textsWatch = null;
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
    _receiptGoing?.cancel();
    _receiptGoing = null;
    final receipt = _textReceipt;
    if (receipt != null) {
      _receiptGoing = Timer(resultStays, () {
        _receiptGoing = null;
        if (_closed || !identical(_textReceipt, receipt)) return;
        _textReceipt = null;
        _changed();
      });
    }
    _changed();
  }

  /// Writes a received text into the folder, under the name it was sent
  /// with, or a free one when that is taken; the name it has now, `null`
  /// when it could not be written.
  Future<String?> _saveText(TextReceived received) async {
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
      return null;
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
    return name;
  }

  Future<void> _save(Settings next) async {
    _settings = next;
    _changed();
    await store.save(next);
    _savedKey = next.key;
  }

  /// The key the settings file holds, as far as this run wrote or read it.
  String? _savedKey;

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

  /// Says what kind of device this one is (Settings → Setup → Device
  /// type): saved at once, and announced again at once, as a new name
  /// is, so that the other devices show the new picture without a
  /// restart. Nothing for the type it has, or for no type.
  Future<void> setDeviceType(DeviceType type) async {
    if (type == DeviceType.unknown || type == _settings.deviceType) return;
    await _save(_settings.copyWith(deviceType: type));
    await _startAnnouncing();
  }

  /// **Set up my first device**: a new key, which no other device has
  /// yet; this device listens and announces with it at once. Nothing when
  /// the device has a key already.
  Future<void> startFirstDevice() async {
    if (hasKey) return;
    await _useKey(CircleKey.random());
  }

  /// **Reset encryption**: every other device has to be added
  /// again, and a device that kept the old key (a lost one) reaches none.
  Future<void> startOver() => _useKey(CircleKey.random());

  /// Keeps [key], which a device of the user's handed over when it added
  /// this one, in place of the key it had, if any.
  Future<void> takeKey(CircleKey key) => _useKey(key);

  /// Makes [key] this device's key: saved, and listened and announced with.
  /// **Add another device** closes first: it would hand over the key it was
  /// opened with.
  ///
  /// The new key is this device's key at once, while it is being saved:
  /// a second tap, or a join that comes to its end meanwhile, sees it. A
  /// key that cannot be saved is not used: this run goes back to the key in
  /// the file, as the device would after a restart, and the error is the
  /// caller's to tell. Trying the same key again saves it again.
  ///
  /// A device that had a key leaves its circle with this: the devices it
  /// had ticked are of the old circle and are unticked, and what was
  /// known of them (their names, when they were last seen) is dropped
  /// once the new key is saved. A device that gets its first key keeps
  /// its ticks. Saved files are never touched.
  Future<void> _useKey(CircleKey key) async {
    if (_closed) return;
    final text = key.encode();
    if (text == _settings.key && text == _savedKey) return;
    // What was announced last: Add another device, open.
    final announced = _adding?.state == JoinHostState.open;
    final first = _savedKey == null;
    final ticked = _settings.targets;
    _endAdding();
    final turn = ++_keyTurns;
    try {
      await _save(
        _settings.copyWith(key: text, targets: first ? null : const []),
      );
    } catch (_) {
      // Unless another key came meanwhile, which goes on as its own.
      if (turn == _keyTurns && !_closed) {
        _settings = _settings.copyWith(key: _savedKey, targets: ticked);
        _changed();
        if (announced) unawaited(_startAnnouncing());
        // A listen that started while the key was being written (back on
        // the screen, a busy port tried again) took the key that was not
        // saved: it listens again with the one that was.
        unawaited(_relisten(unlessSame: true));
      }
      rethrow;
    }
    // Only the last key's circle is kept, when several came in a row.
    if (turn == _keyTurns) {
      _known.keepOnly(key.tag);
      // The history of the circle that was left went with it.
      activity?.circleChanged();
    }
    events.keyChanged(first: first);
    await _relisten();
  }

  /// How many new keys were asked for: only the last one goes back when it
  /// cannot be saved.
  int _keyTurns = 0;

  /// **Add another device**, from its opening until [closeAdding]; `null` while
  /// it is not open.
  Adding? get adding => _adding;

  /// Opens **Add another device** with six new digits, for [kJoinOpenFor]; one
  /// that was open closes. The device announces that it is adding, and
  /// says so when it is asked. Nothing without a key.
  ///
  /// It is open, and [adding] is the new one, as soon as this is called;
  /// what is waited for is the announcing.
  Future<void> openAdding() async {
    final circle = _current;
    if (_closed || circle == null) return;
    _endAdding();
    final host = _host = _Host(
      digits: newCode(),
      me: _settings.me,
      key: circle.key,
      now: now,
      stepped: _followHost,
    );
    _adding = Adding(digits: host.digits, left: _leftUntil(host.closesAt));
    _awakeForAdding(true);
    events.addingOpened();
    _countdown = Timer.periodic(countdownEvery, (_) => _followHost());
    _changed();
    await _startAnnouncing();
  }

  /// Closes **Add another device**: its digits stop working, and the device is
  /// announced without it. With [only], only when that is the one open: a
  /// box that goes away closes what it opened, and never one opened after
  /// it.
  void closeAdding({Adding? only}) {
    final adding = _adding;
    if (only != null && !identical(only, adding)) return;
    if (_host == null && adding == null) return;
    // What it shows is what was announced last: open, also when its time
    // has just run out and the countdown has not come by since.
    final announced = adding?.state == JoinHostState.open;
    _endAdding();
    if (announced) events.addingClosed();
    _changed();
    if (announced) unawaited(_startAnnouncing());
  }

  void _endAdding() {
    _countdown?.cancel();
    _countdown = null;
    _host?.cancel();
    _host = null;
    _adding = null;
    _awakeForAdding(false);
  }

  /// Whether **Add another device** wants the phone kept awake: it is open.
  bool _addingAwake = false;

  /// What the shell was told last.
  bool _awakeTold = false;

  /// Keeps the phone awake while **Add another device** is open ([on]), or lets
  /// it go.
  void _awakeForAdding(bool on) {
    _addingAwake = on;
    _tellAwake();
  }

  /// Tells the shell to keep the phone awake while **Add another device** is open:
  /// on the screen, and off it while the phone receives in the background.
  /// There Add another device still works, and the phone's locks on the
  /// processor and the Wi-Fi keep a dark phone reachable for the join it
  /// offers; its five minutes cap what they cost. Receiving in the
  /// background holds no lock of its own. A phone that does not receive in
  /// the background, and an iPhone or iPad, stops listening off the
  /// screen: there it is let go. Only a change is told.
  void _tellAwake() {
    final on = _addingAwake && (_onScreen || _settings.background);
    if (_awakeTold == on) return;
    _awakeTold = on;
    unawaited(shell.keepAwake(on));
  }

  /// Whether **Add another device** is open now. The host is read after its
  /// clock was looked at: one whose time ran out is closed, whether or
  /// not the countdown has come by since.
  bool _addingOpen() {
    final host = _host;
    if (host == null) return false;
    host.tick();
    return host.state == JoinHostState.open;
  }

  /// Brings what **Add another device** shows up to date with its host: every
  /// [countdownEvery], and after every step of a new device. When it has
  /// just closed, the device is announced without it.
  void _followHost() {
    final host = _host;
    final adding = _adding;
    if (host == null || adding == null) return;
    final was = adding.state;
    host.tick();
    final state = host.state;
    final open = state == JoinHostState.open;
    adding.update(
      left: open ? _leftUntil(host.closesAt) : Duration.zero,
      state: state,
      failures: host.failures,
      addedName: host.added?.name,
    );
    if (open) return;
    _countdown?.cancel();
    _countdown = null;
    _awakeForAdding(false);
    if (was == JoinHostState.open) {
      if (host.added != null) {
        events.deviceAdded();
      } else {
        events.addingClosed();
      }
      _changed();
      unawaited(_startAnnouncing());
    }
  }

  /// How long until [end], in whole seconds rounded up, as "Open for"
  /// counts: from 5:00 down to 0:01.
  Duration _leftUntil(DateTime end) {
    final left = end.difference(now()).inMilliseconds;
    return Duration(seconds: left <= 0 ? 0 : (left + 999) ~/ 1000);
  }

  /// Shows the interface in the language with this code; `null` follows
  /// the system again.
  Future<void> setLanguage(String? code) async {
    await _save(_settings.copyWith(language: code));
    await _setMenu();
    await _setBackground();
  }

  /// The system's languages changed while the app runs. With no language
  /// chosen in the settings, the screen, the menu and the notification
  /// take the new one at once; a chosen one stays.
  Future<void> systemLanguagesChanged() async {
    if (settings.language != null) return;
    _changed();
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

  /// Whether Activity shows small pictures of photos in its lists
  /// (**Show photo thumbnails**). The history itself is not touched.
  Future<void> setActivityThumbnails(bool value) =>
      _save(_settings.copyWith(activityThumbnails: value));

  /// Whether **Recent files** shows squares, or a list.
  Future<void> setRecentSquares(bool value) =>
      _save(_settings.copyWith(recentSquares: value));

  /// Whether this phone ends or freezes apps that are not on its screen
  /// until its owner changes a switch in its settings: a HONOR does
  /// (`docs/lessons.md`). Set at the start.
  bool stopsApps = false;

  /// Whether [stopsApps] matters here: the phone is to receive while the
  /// app is closed.
  bool get mayBeStopped => stopsApps && settings.background;

  /// The page that says how to keep the app running was opened.
  Future<void> sawKeepRunning() async {
    if (settings.keepRunningSeen) return;
    await _save(_settings.copyWith(keepRunningSeen: true));
  }

  /// Which look this device shows: the system's, or one that stays. It is
  /// saved here alone; the frame of the window takes it too, where the
  /// system draws one.
  Future<void> setAppearance(Appearance appearance) async {
    if (appearance == _settings.appearance) return;
    await _save(_settings.copyWith(appearance: appearance));
    await _setAppearance();
  }

  Future<void> _setAppearance() async {
    try {
      await shell.setAppearance(_settings.appearance);
    } catch (e) {
      // The window keeps the frame it has; what is inside it has the look.
      log('appearance: $e');
    }
  }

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

  /// Remembers the version, by its [number], that an update was begun to
  /// from inside the app; `null` forgets it.
  Future<void> setUpdateTarget(int? number) =>
      _save(_settings.copyWith(updateTarget: number));

  /// Whether the app starts when the user logs in. `false` when it was
  /// to be turned on and the system refused: then it is off, in the
  /// settings too, so that the switch says what is so.
  Future<bool> setStartAtLogin(bool value) async {
    final taken = await _applyLoginItem(value);
    final on = value && taken;
    if (on != _settings.startAtLogin) {
      await _save(_settings.copyWith(startAtLogin: on));
    }
    return taken || !value;
  }

  /// Opens the privacy policy ([kPrivacyAddress]) in the browser. `false`
  /// when the system could not open it.
  Future<bool> openPrivacyPolicy() => shell.openAddress(kPrivacyAddress);

  /// Opens the folder in Finder, creating it first if it isn't there yet.
  Future<void> showFolder() async {
    try {
      await Directory(_settings.folder).create(recursive: true);
    } on FileSystemException {
      // Finder will say what's wrong.
    }
    await shell.showInFinder(_settings.folder, const []);
  }

  /// Stops announcing and listening. **Add another device** closes with it.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _release(_active);
    _retry?.cancel();
    _arrivalGoing?.cancel();
    _receiptGoing?.cancel();
    _textsWatch?.cancel();
    _endAdding();
    links?.dispose();
    events.appClosing();
    await announcer.stop();
    await _events?.cancel();
    await _syncEvents?.cancel();
    await _receiver?.close();
    _receiver = null;
    _known.close();
  }

  @override
  void dispose() {
    unawaited(close());
    super.dispose();
  }
}

/// Where a device that spoke from [address] can be asked back: that
/// address, at the port every device listens on (never the port its
/// connection came from). `null` when there is none, and for an address
/// that only holds on one network card of this device (an IPv6
/// link-local one), which cannot be written as a place to ask.
Uri? askBackAt(InternetAddress? address) {
  if (address == null) return null;
  if (address.type == InternetAddressType.IPv6 && address.isLinkLocal) {
    return null;
  }
  try {
    return Uri(scheme: 'https', host: address.address, port: kPort);
  } on FormatException {
    return null;
  }
}
