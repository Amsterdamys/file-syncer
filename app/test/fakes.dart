import 'package:screensync/src/l10n.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:screensync/src/announcer.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart' show addTearDown;
import 'package:screensync/src/census.dart';
import 'package:screensync/src/connection_check.dart';
import 'package:screensync/src/vpn.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/film_player.dart';
import 'package:screensync/src/duplicate_check.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/joiner.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync/src/recent_files.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/transfer.dart';
import 'package:screensync/src/tutorial.dart';
import 'package:screensync/src/tutorial_page.dart';
import 'package:screensync/src/updater.dart';
import 'package:screensync_protocol/protocol.dart';

import 'tls_helpers.dart';

/// What a test's user does with a text that is shown to them.
enum TextAction { copy, save, close }

/// Shows a text as the app does, for a test of a [Shell]'s own page.
extension ShownText on Shell {
  /// Shows [text]; completes, once its page is closed, with what was
  /// pressed there, in order: each Copy and each Save as file, and at
  /// the end the closing itself. Copy goes when [copies], and Save as
  /// file gives [file] as the file's name.
  Future<List<TextAction>> shownText({
    required String from,
    required String text,
    required Strings s,
    bool copies = true,
    String? file = 'Text.txt',
    Future<void>? gone,
  }) async {
    final pressed = <TextAction>[];
    await showText(
      from: from,
      text: text,
      s: s,
      copy: () async {
        pressed.add(TextAction.copy);
        return copies;
      },
      save: () async {
        pressed.add(TextAction.save);
        return file;
      },
      gone: gone ?? Completer<void>().future,
    );
    return pressed..add(TextAction.close);
  }
}

/// A text that is open in [FakeShell].
class _TextPage {
  _TextPage(this.text, this.copy, this.save);

  final String text;
  final Future<bool> Function() copy;
  final Future<String?> Function() save;
  final closed = Completer<void>();
}

/// Records what the app asks of macOS and lets a test play the user.
class FakeShell implements Shell {
  /// What is dragged onto the window; `null` as on a phone.
  @override
  FileDrops? drops;

  /// What the system calls this device.
  String systemName = "Jordan's MacBook Pro";

  @override
  Future<String> deviceName() async => systemName;

  final calls = <String>[];
  final asks = <String>[];

  /// The questions as they were handed over.
  final askedAbout = <Incoming>[];

  /// Everything put on the clipboard.
  final copied = <String>[];
  final notifications =
      <({String title, String body, String folder, List<String> names})>[];
  final shown = <(String, List<String>)>[];
  Completer<bool>? _ask;

  /// What the folder chooser returns next (`null` = cancelled).
  String? nextFolder;

  /// Whether macOS lets the app show notifications.
  bool notificationsAllowed = true;

  @override
  void Function()? onShowFolder;

  @override
  void Function()? onOpenSettings;

  @override
  void Function()? onOpenHelp;

  @override
  void Function()? onShared;

  /// What another app handed over and the app has not taken yet.
  Shared? nextShared;

  /// Another app hands [shared] over while the app runs.
  void share(Shared shared) {
    nextShared = shared;
    onShared?.call();
  }

  @override
  Future<Shared?> takeShared(Strings s) async {
    calls.add('takeShared');
    final shared = nextShared;
    nextShared = null;
    return shared;
  }

  /// The user chooses Settings… in the app menu, or presses ⌘, where the
  /// menu takes it first.
  void openSettings() => onOpenSettings?.call();

  /// The user chooses the app's Help in the Mac's Help menu.
  void openHelp() => onOpenHelp?.call();

  bool get askOpen => _ask != null && !_ask!.isCompleted;

  /// The user clicks Save (`true`) or Decline (`false`).
  void answer(bool save) => _ask!.complete(save);

  /// What the file chooser returns next (empty = cancelled).
  List<PickedFile> nextFiles = const [];

  /// Which cards this system has besides Files and Text.
  @override
  bool sendsFolders = true;

  @override
  bool sendsMedia = true;

  /// What the picker of photos and videos returns next.
  List<PickedFile> nextMedia = const [];

  @override
  Future<List<PickedFile>> chooseMediaToSend(Strings s) async {
    calls.add('chooseMediaToSend');
    return nextMedia;
  }

  /// Whether this system lists recent files, and which: an error is
  /// thrown.
  @override
  bool listsRecent = true;
  Object recent = const RecentFound([]);

  @override
  Future<RecentFound> recentFiles(String received) async {
    calls.add('recentFiles $received');
    return switch (recent) {
      final Completer<RecentFound> later => await later.future,
      final RecentFound found => found,
      final error => throw error,
    };
  }

  /// What [chooseFolderToSend] answers.
  List<PickedFile>? folderPicked;

  @override
  Future<List<PickedFile>?> chooseFolderToSend(Strings s) async {
    calls.add('chooseFolderToSend');
    return folderPicked;
  }

  @override
  Future<List<PickedFile>> chooseFiles(Strings s) async {
    calls.add('chooseFiles');
    return nextFiles;
  }

  @override
  Future<String?> chooseFolder(String current, Strings s) async {
    calls.add('chooseFolder $current');
    return nextFolder;
  }

  /// What the chooser of a folder to auto-sync returns next.
  String? nextSyncFolder;

  @override
  Future<String?> chooseFolderToSync(Strings s) async {
    calls.add('chooseFolderToSync');
    return nextSyncFolder;
  }

  @override
  Future<void> showInFinder(String folder, List<String> names) async {
    calls.add('showInFinder');
    shown.add((folder, names));
  }

  /// Whether the next [revealFile] shows anything.
  bool reveals = true;

  @override
  Future<bool> revealFile(String path) async {
    final at = path.lastIndexOf('/');
    await showInFinder(path.substring(0, at), [path.substring(at + 1)]);
    return reveals;
  }

  /// What this system can do with a file of the history, and what it was
  /// asked to open; [opens] is whether the next one opens.
  bool canReveal = true;
  bool canOpen = true;
  bool opens = true;
  final opened = <String>[];

  @override
  bool get revealsFiles => canReveal;

  /// The small pictures this system makes, by the path of the file.
  final pictures = <String, Uint8List>{};
  final picturesAsked = <String>[];

  @override
  Future<Uint8List?> smallPicture(String path, int side) async {
    picturesAsked.add(path);
    return pictures[path];
  }

  @override
  bool get opensFiles => canOpen;

  @override
  Future<bool> openFile(String path) async {
    calls.add('openFile');
    opened.add(path);
    return opens;
  }

  /// The web pages asked for, and whether the system opens them.
  final addresses = <String>[];
  bool opensAddresses = true;

  @override
  Future<bool> openAddress(String address) async {
    addresses.add(address);
    return opensAddresses;
  }

  @override
  Future<bool> ask(Incoming request, Strings s) {
    calls.add('ask');
    asks.add(request.sentence(s));
    askedAbout.add(request);
    askedIn.add(s.lang);
    return (_ask = Completer<bool>()).future;
  }

  /// The texts shown to the user, and the pages that are open now, the
  /// one on top last.
  final shownTexts = <({String from, String text})>[];
  final _pages = <_TextPage>[];

  bool get textOpen => _pages.isNotEmpty;

  /// What the open pages show, the one on top last.
  List<String> get openTexts => [for (final page in _pages) page.text];

  /// What the page's Copy last said (whether it went), and its Save as
  /// file (the name of the file).
  bool? copyWent;
  String? savedAs;

  /// The user presses Copy or Save as file on the page on top, and it
  /// stays; or Close.
  Future<void> clickText(TextAction action) async {
    switch (action) {
      case TextAction.copy:
        copyWent = await _pages.last.copy();
      case TextAction.save:
        savedAs = await _pages.last.save();
      case TextAction.close:
        _pages.removeLast().closed.complete();
    }
  }

  @override
  Future<void> showText({
    required String from,
    required String text,
    required Strings s,
    required Future<bool> Function() copy,
    required Future<String?> Function() save,
    required Future<void> gone,
  }) {
    calls.add('showText');
    shownTexts.add((from: from, text: text));
    final page = _TextPage(text, copy, save);
    _pages.add(page);
    unawaited(
      gone.then((_) {
        if (_pages.remove(page)) page.closed.complete();
      }),
    );
    return page.closed.future;
  }

  /// The language each question was asked in, and each menu was set in.
  final askedIn = <Lang>[];
  final menus = <Lang>[];

  @override
  Future<void> setMenu(Strings s) async => menus.add(s.lang);

  /// The looks the window's frame was given, in order.
  final appearances = <Appearance>[];
  bool appearanceFails = false;

  @override
  Future<void> setAppearance(Appearance appearance) async {
    if (appearanceFails) throw PlatformException(code: 'no');
    appearances.add(appearance);
  }

  /// Each time the app said whether to receive in the background, and in
  /// which language.
  final backgrounds = <(bool, Lang)>[];

  @override
  Future<void> setBackground(bool on, Strings s) async {
    calls.add('setBackground');
    backgrounds.add((on, s.lang));
  }

  /// Each time the screen was to be kept on (`true`), or let go.
  final keptAwake = <bool>[];

  @override
  Future<void> keepAwake(bool on) async => keptAwake.add(on);

  /// Each time files began to be shared by link, or that was over.
  final sharing = <bool>[];

  @override
  Future<void> keepSharing(bool on, Strings s) async => sharing.add(on);

  /// Whether a text can be handed to another app, and those that were.
  @override
  bool sharesText = false;
  final handedOver = <String>[];

  @override
  Future<void> shareText(String text) async => handedOver.add(text);

  /// When set, the next Copy fails with it.
  Object? copyError;

  @override
  Future<void> copyText(String text) async {
    calls.add('copyText');
    final error = copyError;
    if (error != null) {
      copyError = null;
      throw error;
    }
    copied.add(text);
  }

  @override
  Future<void> closeAsk() async {
    calls.add('closeAsk');
    if (askOpen) _ask!.complete(false);
  }

  @override
  Future<bool> allowNotifications() async {
    calls.add('allowNotifications');
    return notificationsAllowed;
  }

  @override
  Future<bool> notify({
    required String title,
    required String body,
    required String folder,
    required List<String> names,
  }) async {
    calls.add('notify');
    notifications.add((title: title, body: body, folder: folder, names: names));
    return notificationsAllowed;
  }
}

/// A `dns-sd` stand-in whose output and exit the test controls.
class FakeProcess implements Process {
  final _out = StreamController<List<int>>();
  final _err = StreamController<List<int>>();
  final _exit = Completer<int>();
  bool killed = false;

  void say(String line) => _out.add(utf8.encode('$line\n'));

  void exit(int code) {
    if (!_exit.isCompleted) _exit.complete(code);
    _out.close();
    _err.close();
  }

  @override
  Stream<List<int>> get stdout => _out.stream;

  @override
  Stream<List<int>> get stderr => _err.stream;

  @override
  Future<int> get exitCode => _exit.future;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killed = true;
    exit(-15);
    return true;
  }

  @override
  int get pid => 1;

  @override
  IOSink get stdin => throw UnimplementedError();
}

/// Stands in for `dns-sd`: hands out a new [FakeProcess] per announcement
/// and remembers what was announced.
class FakeDnsSd {
  final started = <FakeProcess>[];
  final calls = <({int port, String name, Map<String, String> txt})>[];

  /// When set, starting dns-sd fails this many times first.
  int failures = 0;

  /// When set, dns-sd doesn't come up until this completes.
  Completer<void>? hold;

  Future<Process> call({
    required int port,
    required String name,
    Map<String, String> txt = const {},
  }) async {
    calls.add((port: port, name: name, txt: txt));
    await hold?.future;
    if (failures > 0) {
      failures--;
      throw const ProcessException('/usr/bin/dns-sd', [], 'not there');
    }
    final p = FakeProcess();
    started.add(p);
    return p;
  }
}

/// An [Announcer] that only remembers what it was asked, and lets a test
/// say whether the device is findable.
class FakeAnnouncer implements Announcer {
  final starts = <(Peer, int)>[];

  /// The tag of each announcement; `null` for "not set up".
  final tags = <String?>[];

  /// Whether each announcement said that Add another device is open.
  final joinings = <bool>[];

  /// The type each announcement said.
  final types = <DeviceType>[];

  /// Whether each announcement said that the device knows auto-sync.
  final syncs = <bool>[];
  int stops = 0;
  void Function(bool findable)? _onState;

  bool get running => _onState != null;

  void say(bool findable) => _onState?.call(findable);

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
    syncs.add(sync);
    starts.add((me, port));
    tags.add(tag);
    joinings.add(joining);
    types.add(type);
    final mine = ++_started;
    if (startTakes > Duration.zero) await Future<void>.delayed(startTakes);
    // Stopped, or started again, meanwhile: this start counts for nothing.
    if (mine == _started) _onState = onState;
  }

  /// How long starting takes.
  Duration startTakes = Duration.zero;
  int _started = 0;

  /// How long stopping takes.
  Duration stopTakes = Duration.zero;

  @override
  Future<void> stop() async {
    stops++;
    _started++;
    if (stopTakes > Duration.zero) await Future<void>.delayed(stopTakes);
    _onState = null;
  }
}

/// Speaks the receiver's protocol the way the phone does, as a device of
/// the circle of [identity]: one that shows another certificate is not
/// talked to.
class Phone {
  Phone(this.port, {CircleIdentity? identity, String? token})
    : identity = identity ?? testIdentity,
      token = token ?? testKey.bearer;

  final int port;

  /// The circle it is in: by default the test circle.
  final CircleIdentity identity;

  /// What its requests carry: by default the test circle's bearer.
  final String token;

  /// A connection to the device, for a test that writes a request itself:
  /// kept only when the device's certificate is the circle's.
  Future<SecureSocket> connect() async {
    final socket = await SecureSocket.connect(
      InternetAddress.loopbackIPv4,
      port,
      context: SecurityContext(withTrustedRoots: false),
      onBadCertificate: (certificate) =>
          holdsCircleKey(certificate.der, identity),
    );
    final leaf = socket.peerCertificate;
    if (leaf == null || !holdsCircleKey(leaf.der, identity)) {
      socket.destroy();
      throw const HandshakeException('Not the certificate of the circle');
    }
    return socket;
  }

  Future<(int, String)> _send(
    String method,
    String path,
    List<int> body, {
    String offerId = '',
    int? file,
    String? folder,
  }) async {
    final client = circleClient(identity);
    try {
      final req = await client.openUrl(
        method,
        Uri.parse('https://127.0.0.1:$port$path'),
      );
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      if (offerId.isNotEmpty) req.headers.set('x-offer', offerId);
      if (file != null) req.headers.set('x-file', '$file');
      if (folder != null) {
        req.headers.set('x-folder', Uri.encodeComponent(folder));
      }
      req.contentLength = body.length;
      req.add(body);
      final res = await req.close();
      return (res.statusCode, await res.transform(utf8.decoder).join());
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> offer(
    int count,
    int bytes, {
    String kind = 'files',
    Map<String, String> from = const {'id': 'p1', 'name': 'Phone'},
    Map<String, int>? files,
    Set<String> copies = const {},
    Map<String, String> folders = const {},
    Map<String, Object>? plan,
  }) async => jsonDecode(
    (await _send(
      'POST',
      '/offer',
      utf8.encode(
        jsonEncode({
          'count': count,
          'bytes': bytes,
          'kind': kind,
          'from': from,
          // The files in the order they will be sent, as a new sender
          // lists them.
          if (files != null)
            'files': [
              for (final MapEntry(:key, :value) in files.entries)
                {
                  'name': key,
                  'bytes': value,
                  if (copies.contains(key)) 'copy': true,
                  // The folder a file lies in, by its name.
                  'folder': ?folders[key],
                },
            ],
          // What a sender that checked for duplicates confirmed.
          'plan': ?plan,
        }),
      ),
    )).$2,
  ) as Map<String, dynamic>;

  /// The token of the device's receiving folder, as its check says it.
  Future<String> place() async =>
      (jsonDecode(
            (await _send(
              'POST',
              '/check',
              utf8.encode(
                jsonEncode({'check': '00000000000000aa', 'items': <Object>[]}),
              ),
            )).$2,
          ) as Map<String, dynamic>)['place']
          as String;

  Future<String> state(String id) async =>
      (jsonDecode((await _send('GET', '/offer/$id', const [])).$2)
              as Map<String, dynamic>)['state']
          as String;

  Future<void> done(String id) => _send('POST', '/offer/$id/done', const []);

  /// Uploads a file; [file] is its place in the list of its request.
  Future<int> put(
    String name,
    List<int> bytes,
    String id, {
    int? file,
    String? folder,
  }) async => (await _send(
    'PUT',
    '/upload/$name',
    bytes,
    offerId: id,
    file: file,
    folder: folder,
  )).$1;
}

/// Polls [condition] every 20 ms until it holds; throws after [timeout].
Future<void> eventually(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 2),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      throw StateError('condition not met within $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

/// An [AppController] that only shows what a test sets and remembers what
/// the screen asked of it.
class FakeApp extends AppController {
  /// [systemLanguages] as the app's own, which reads the system's.
  FakeApp({
    bool windows = false,
    String? apple,
    List<String> Function()? systemLanguages,
  }) : this._(
         // Every system has the four cards; an iPhone lists no recent
         // files.
         FakeShell()..listsRecent = apple == null,
         windows,
         apple,
         systemLanguages,
       );

  FakeApp._(
    this.fakeShell,
    bool windows,
    String? apple,
    List<String> Function()? systemLanguages,
  ) : super(
        windows: windows,
        apple: apple,
        systemLanguages: systemLanguages ?? AppController.systemLanguagesNow,
        store: SettingsStore(
          File('/nowhere/settings.json'),
          defaultFolder: '/Users/me/Documents/phone-screenshots',
          defaultName: () async => 'Mac',
        ),
        shell: fakeShell,
        announcer: FakeAnnouncer(),
        secret: 't0k',
        now: () => DateTime(2026, 11, 29, 15),
      );

  final FakeShell fakeShell;

  /// A device of the test circle.
  Settings current = Settings(
    id: 'mac1',
    name: "Jordan's MacBook Pro",
    folder: '/Users/me/Documents/phone-screenshots',
    code: '483920',
    key: testKey.encode(),
  );

  /// The order the user gave the devices, as it is "saved"; the next
  /// save fails when [orderFails] is set, and every one while
  /// [orderBroken] is.
  List<String>? order;
  bool orderFails = false;
  bool orderBroken = false;

  @override
  List<String>? get deviceOrder => order;

  @override
  bool saveDeviceOrder(List<String> ids) {
    if (orderFails || orderBroken) {
      orderFails = false;
      return false;
    }
    order = [...ids];
    return true;
  }

  /// Whether the user is being asked about files sent by hand.
  bool askingNow = false;

  @override
  bool get asking => askingNow;

  String? problemLine;
  String? receivingLine;
  String? note;
  String? nextFolder;
  final calls = <String>[];

  @override
  Settings get settings => current;

  @override
  String? get problem => problemLine;

  @override
  String? get hint => note;

  /// How far the arriving files are, when a test says they are arriving.
  Transfer? arriving;

  @override
  Transfer? get receivingProgress => arriving;

  @override
  bool get canCancelReceiving => receivingLine != null;

  @override
  void cancelReceiving() => calls.add('cancelReceiving');

  /// What the popup of an arrival shows, when a test says there is one.
  Arrival? coming;

  @override
  Arrival? get arrival => coming;

  @override
  bool get canShowArrival => coming == null && receivingLine != null;

  @override
  void closeArrival() => calls.add('closeArrival');

  @override
  void putAwayResults() => calls.add('putAwayResults');

  @override
  void putAwayOldTexts() => calls.add('putAwayOldTexts');

  @override
  void showArrival() => calls.add('showArrival');

  /// The arrival whose files come in now: a sample while there is a
  /// receiving line.
  @override
  Arrival? get incoming => receivingLine == null
      ? null
      : const Arrival(from: 'Pixel 8', count: 2, bytes: 3000000, files: []);

  /// The last arrival that ended, when a test says so.
  Arrival? lastEnded;

  @override
  Arrival? get lastArrival => lastEnded;

  @override
  bool get canShowLastArrival => lastEnded != null && coming == null;

  @override
  void showLastArrival() => calls.add('showLastArrival');

  @override
  Future<void> showSaved() async => calls.add('showSaved');

  /// Up to when results have been shown long enough, when a test says so.
  DateTime? gone;

  @override
  DateTime? get resultsGoneAt => gone;

  /// What was done with the last text, when a test says so.
  TextReceipt? receipt;

  @override
  TextReceipt? get textReceipt => receipt;

  /// Shows [arrival] in the popup, or takes the popup away, and tells the
  /// screen.
  void show(Arrival? arrival) {
    coming = arrival;
    notifyListeners();
  }

  /// Changes what the controller reports and tells the screen.
  void set({String? problem, String? receiving, String? hint}) {
    problemLine = problem;
    receivingLine = receiving;
    note = hint;
    notifyListeners();
  }

  @override
  Future<void> chooseFolder() async {
    calls.add('chooseFolder');
    if (nextFolder != null) current = current.copyWith(folder: nextFolder);
    notifyListeners();
  }

  @override
  Future<void> setLanguage(String? code) async {
    calls.add('setLanguage $code');
    current = current.copyWith(language: code);
    notifyListeners();
  }

  @override
  Future<void> setBackground(bool value) async {
    calls.add('setBackground $value');
    current = current.copyWith(background: value);
    notifyListeners();
  }

  @override
  Future<void> setAskFirst(bool value) async {
    calls.add('setAskFirst $value');
    current = current.copyWith(askFirst: value);
    notifyListeners();
  }

  @override
  Future<void> setUpdateChecked(DateTime at) async {
    calls.add('setUpdateChecked');
    current = current.copyWith(updateCheckedAt: at);
    notifyListeners();
  }

  @override
  Future<void> setUpdateOffered(int number, DateTime at) async {
    calls.add('setUpdateOffered $number');
    current = current.copyWith(updateOffered: (number, at));
    notifyListeners();
  }

  @override
  Future<void> setAppearance(Appearance appearance) async {
    calls.add('setAppearance ${appearance.name}');
    current = current.copyWith(appearance: appearance);
    notifyListeners();
  }

  @override
  Future<void> setActivityThumbnails(bool value) async {
    calls.add('setActivityThumbnails $value');
    current = current.copyWith(activityThumbnails: value);
    notifyListeners();
  }

  /// What the sender says when it is asked for the rest.
  RestAnswer? restAnswer;

  @override
  Future<RestAnswer?> getRest(Arrival arrival) async {
    calls.add('getRest ${arrival.fromId} ${arrival.request}');
    return restAnswer;
  }

  @override
  Future<void> sawKeepRunning() async {
    calls.add('sawKeepRunning');
    current = current.copyWith(keepRunningSeen: true);
    notifyListeners();
  }

  @override
  Future<void> setRecentSquares(bool value) async {
    calls.add('setRecentSquares $value');
    current = current.copyWith(recentSquares: value);
    notifyListeners();
  }

  @override
  Future<void> setAutoUpdate(bool value) async {
    calls.add('setAutoUpdate $value');
    current = current.copyWith(autoUpdate: value);
    notifyListeners();
  }

  /// The system refuses to start the app at login.
  bool loginRefused = false;

  @override
  Future<bool> setStartAtLogin(bool value) async {
    calls.add('setStartAtLogin $value');
    final on = value && !loginRefused;
    current = current.copyWith(startAtLogin: on);
    notifyListeners();
    return on || !value;
  }

  @override
  Future<void> setShowOnReceive(bool value) async {
    calls.add('setShowOnReceive $value');
    current = current.copyWith(showOnReceive: value);
    notifyListeners();
  }

  @override
  Future<void> showFolder() async => calls.add('showFolder');

  /// Whether the system opens the privacy policy's page.
  bool opensPrivacy = true;

  @override
  Future<bool> openPrivacyPolicy() async {
    calls.add('openPrivacyPolicy');
    return opensPrivacy;
  }

  @override
  Future<void> setDeviceType(DeviceType type) async {
    // As the app: the type it has already is not set again.
    if (type == current.deviceType) return;
    calls.add('setDeviceType ${type.name}');
    current = current.copyWith(deviceType: type);
    notifyListeners();
  }

  @override
  Future<void> setName(String raw) async {
    calls.add('setName $raw');
    current = current.copyWith(name: raw);
    notifyListeners();
  }

  @override
  Future<void> setTarget(SavedDevice device) async {
    calls.add('setTarget ${device.id}');
    current = current.copyWith(target: device);
    notifyListeners();
  }

  @override
  Future<void> setTargets(List<SavedDevice> devices) async {
    calls.add('setTargets ${devices.map((d) => d.id).join(' ')}'.trimRight());
    current = current.copyWith(targets: [...devices]);
    notifyListeners();
  }

  @override
  Future<void> startFirstDevice() async {
    calls.add('startFirstDevice');
    current = current.copyWith(key: CircleKey.random().encode());
    notifyListeners();
  }

  @override
  Future<void> startOver() async {
    calls.add('startOver');
    current = current.copyWith(key: CircleKey.random().encode());
    notifyListeners();
  }

  @override
  Future<void> takeKey(CircleKey key) async {
    calls.add('takeKey');
    current = current.copyWith(key: key.encode());
    notifyListeners();
  }

  /// What Add another device shows, when a test says it is open.
  Adding? opened;

  @override
  Adding? get adding => opened;

  @override
  Future<void> openAdding() async {
    calls.add('openAdding');
    opened = Adding(digits: '418205', left: kJoinOpenFor);
    notifyListeners();
  }

  @override
  void closeAdding({Adding? only}) {
    calls.add('closeAdding');
    if (only != null && !identical(only, opened)) return;
    opened = null;
    notifyListeners();
  }
}

Future<OfferReply?> _noOffer(
  Uri base, {
  required int count,
  required int bytes,
  required OfferKind kind,
  required Peer from,
  String? to,
  List<OfferFile> files = const [],
  OfferPlan? plan,
  Duration timeout = Duration.zero,
}) async => null;

/// A [SendController] that only shows what a test sets and remembers what
/// the screen asked of it.
class FakeSend extends SendController {
  FakeSend(FakeApp app, {super.connection, super.now})
    : super(
        app: app,
        browse: () => const Stream.empty(),
        runner: SendRunner(
          me: () => const Peer(id: 'mac1', name: 'Mac'),
          find: (_) async => null,
          offer: _noOffer,
          check: (_, _) async => null,
          done: (_, _) async {},
          upload: (
            _,
            _,
            _, {
            index,
            sharing = 1,
            folder,
            onProgress,
            onSaved,
            cancel,
          }) async => UploadOutcome.failed,
        ),
        tempDir: Directory.systemTemp,
      );

  final calls = <String>[];

  /// How many times Home said it opened ([homeOpened]).
  int opened = 0;

  @override
  void homeOpened({bool quiet = false}) {
    opened++;
    super.homeOpened(quiet: quiet);
  }

  /// How many times the ticked devices were to be asked whether they are
  /// there ([checkChosen]), and what the shell had been asked by then,
  /// each time: the chooser opens after, and does not wait.
  int chosenChecks = 0;
  final shellAtCheck = <List<String>>[];

  @override
  void checkChosen({String? only}) {
    chosenChecks++;
    final shell = app.shell;
    shellAtCheck.add(shell is FakeShell ? [...shell.calls] : const []);
  }

  /// What the screen last said of itself ([onScreen]); `null` before it
  /// said anything. No search is started by it here.
  bool? visible;

  @override
  void onScreen(bool visible) => this.visible = visible;

  @override
  void leftScreen() => calls.add('leftScreen');

  List<FoundDevice> found = const [];
  bool busySearching = false;
  bool busySending = false;
  (String, DateTime)? last;

  /// What a search "finds" when it is started.
  List<FoundDevice>? searchFinds;

  /// The files of the last sendFiles, and the last text.
  List<PickedFile> sentFiles = const [];
  String? sentText;

  /// A text that is waiting to be sent again.
  String? unsent;

  @override
  String? get unsentText => unsent;

  /// When set, choosing a device waits for it.
  Completer<void>? chooseHold;

  @override
  List<FoundDevice> get devices => found;

  @override
  bool get searching => busySearching;

  @override
  bool get running => busySending;

  @override
  (String, DateTime)? get lastSent => last;

  /// How far the send is, when a test says one runs.
  Transfer? shownProgress;

  @override
  Transfer? get progress => shownProgress;

  @override
  void cancel() => calls.add('cancel');

  /// The sends that wait, when a test says some do.
  Waiting? waits;

  @override
  Waiting? get waiting => waits;

  @override
  void cancelWaiting() => calls.add('cancelWaiting');

  /// The sends that wait apart from the send in front; [waits] when a
  /// test names none and no send is in front.
  Waiting? apart;

  /// Whether what waits apart has a page (files) or not (a text).
  bool waitingShowable = true;

  @override
  Waiting? get waitingApart => apart ?? (activeView == null ? waits : null);

  @override
  bool get canShowWaiting =>
      view == null && waitingApart != null && waitingShowable;

  @override
  void showWaiting() => calls.add('showWaiting');

  /// A send that ended with something unsent and was not looked at yet,
  /// when a test says so, and whether it has a page.
  SendView? unsentView;
  bool unsentShowable = true;

  @override
  SendView? get undelivered => unsentView;

  @override
  bool get canShowUndelivered =>
      view == null && unsentView != null && unsentShowable;

  @override
  void showUndelivered() => calls.add('showUndelivered');

  @override
  void dismissUndelivered() {
    calls.add('dismissUndelivered');
    unsentView = null;
    notifyListeners();
  }

  /// What was said with no send behind it, when a test says so.
  String? noticeLine;

  @override
  String? get notice => noticeLine;

  @override
  void dismissNotice() {
    calls.add('dismissNotice');
    noticeLine = null;
    notifyListeners();
  }

  /// What the popup of a send shows, when a test says there is one.
  SendView? view;

  @override
  SendView? get shown => view;

  /// The files of the last prepare.
  List<PickedFile> prepared = const [];
  PickSource? preparedFrom;

  /// The devices and the operation of the last prepare that was a retry
  /// from the history.
  List<SavedDevice>? preparedTo;
  int? preparedRetryOf;

  @override
  Future<void> prepare(
    List<PickedFile> picked, {
    PickSource from = PickSource.files,
    List<SavedDevice>? to,
    int? retryOf,
  }) async {
    calls.add('prepare ${picked.length}');
    prepared = picked;
    preparedFrom = from;
    preparedTo = to;
    preparedRetryOf = retryOf;
    whenPrepared?.call();
  }

  /// What a test makes of it: the real one shows the list for review.
  void Function()? whenPrepared;

  @override
  void nothingInFolder() => calls.add('nothingInFolder');

  @override
  void nothingCopied() => calls.add('nothingCopied');

  /// What another app handed over and waits on Home.
  Held? handedOver;

  @override
  Held? get held => handedOver ?? super.held;

  @override
  void dropHeld() {
    calls.add('dropHeld');
    handedOver = null;
    super.dropHeld();
    notifyListeners();
  }

  /// Something changed that a test has set by itself.
  void poke() => notifyListeners();

  @override
  void leaveOut(int index) => calls.add('leaveOut $index');

  @override
  Future<void> sendPrepared() async => calls.add('sendPrepared');

  @override
  void keepOnly(Iterable<int> places) =>
      calls.add('keepOnly ${places.join(',')}');

  /// Notes the choice and shows it, as the controller would.
  @override
  void setCopies(String id, bool on) {
    calls.add('setCopies $id $on');
    final shown = view;
    final check = shown?.check;
    if (shown == null || check == null) return;
    show(
      SendView(
        targets: shown.targets,
        files: shown.files,
        phase: shown.phase,
        draft: shown.draft,
        source: shown.source,
        mayLoseFolders: shown.mayLoseFolders,
        check: CheckView(
          sourcesChanged: check.sourcesChanged,
          devices: [
            for (final d in check.devices)
              d.id != id
                  ? d
                  : DeviceCheckView(
                      id: d.id,
                      name: d.name,
                      state: d.state,
                      findings: d.findings,
                      sizes: d.sizes,
                      names: d.names,
                      checked: d.checked,
                      total: d.total,
                      current: d.current,
                      place: d.place,
                      copies: on,
                    ),
          ],
        ),
      ),
    );
  }

  @override
  void retryCheck([String? id]) => calls.add('retryCheck ${id ?? 'all'}');

  /// What Send of a checked list answers.
  Confirmed confirms = Confirmed.sent;

  @override
  Confirmed confirmChecked() {
    calls.add('confirmChecked');
    return confirms;
  }

  @override
  void closeShown() => calls.add('closeShown');

  /// The files of the review that is shown, for what takes them.
  List<PickedFile> drafted = const [];

  @override
  List<PickedFile> takeDraft() {
    calls.add('takeDraft');
    show(null);
    return drafted;
  }

  @override
  void stopShown() => calls.add('stopShown');

  /// What sending again would send, when a test says so; else what the
  /// devices of [view] miss.
  ResendPlan? plan;

  @override
  ResendPlan resendPlan({String? device, int? index}) {
    final said = plan;
    if (said != null) return said;
    final shown = view;
    if (shown == null) return const ResendPlan();
    final lost = <int, FileView>{};
    final parts = <ResendPart>[];
    for (final row in shown.devices) {
      if (device != null && row.id != device) continue;
      final missing = [
        for (final file in row.missing)
          if (index == null || file.index == index) file,
      ];
      for (final file in missing.where((file) => file.lost)) {
        lost[file.index] = file;
      }
      final files = [
        for (final file in missing)
          if (!file.lost) file,
      ];
      if (files.isNotEmpty) {
        parts.add(ResendPart(id: row.id, name: row.name, files: files));
      }
    }
    return ResendPlan(parts: parts, lost: lost.values.toList());
  }

  @override
  Future<void> resend({String? device, int? index}) async =>
      calls.add('resend ${device ?? 'all'} ${index ?? 'all'}');

  @override
  void showCurrent() => calls.add('showCurrent');

  @override
  bool get canShowCurrent => view == null && (running || waits != null);

  /// The send in front and the last one that ended, when a test says so.
  SendView? activeView;
  SendView? latestView;

  /// Whether the last send's page can be opened again.
  bool latestShowable = false;

  @override
  SendView? get active => activeView;

  @override
  SendView? get latest => latestView;

  @override
  bool get canShowLatest => latestShowable;

  @override
  void showLatest() => calls.add('showLatest');

  /// Shows [view] in the popup, or takes the popup away, and tells the
  /// screen.
  void show(SendView? view) {
    this.view = view;
    notifyListeners();
  }

  /// Whether the last send went through.
  bool ok = true;

  @override
  bool get lastSentOk => ok;

  /// Changes what the controller reports and tells the screen.
  void set({
    List<FoundDevice>? devices,
    bool? searching,
    bool? running,
    (String, DateTime)? lastSent,
    bool? lastSentOk,
  }) {
    ok = lastSentOk ?? ok;
    found = devices ?? found;
    busySearching = searching ?? busySearching;
    busySending = running ?? busySending;
    last = lastSent ?? last;
    notifyListeners();
  }

  /// A search does not end before this does, when a test sets it.
  Completer<void>? searchHold;

  @override
  Future<void> search() async {
    calls.add('search');
    await searchHold?.future;
    if (searchFinds != null) set(devices: searchFinds);
  }

  @override
  Future<void> choose(FoundDevice device) async {
    calls.add('choose ${device.peer.id}');
    await chooseHold?.future;
    await app.setTarget(
      SavedDevice(
        id: device.peer.id,
        name: device.peer.name,
        address: device.address,
      ),
    );
    notifyListeners();
  }

  /// The folder of the list that is reviewed, as a test says it.
  String? folderOfDraft;

  @override
  String? get draftFolder => folderOfDraft;

  /// The devices that list is for.
  List<SavedDevice> targetsOfDraft = const [];

  @override
  List<SavedDevice> get draftTargets => targetsOfDraft;

  /// What **Change devices** of a review asked the list to go to.
  List<SavedDevice>? retargeted;

  @override
  Future<void> changeDraftTargets(List<SavedDevice> devices) async {
    calls.add('changeDraftTargets ${devices.map((d) => d.id).join(' ')}');
    retargeted = devices;
  }

  /// The rows home shows, as a test sets them.
  List<DeviceChoice> rows = const [];

  /// In the order the user gave them, once they gave one, as the real
  /// list is.
  @override
  List<DeviceChoice> get recipients {
    final own = app.deviceOrder;
    if (own == null) return rows;
    return [
      for (final id in own) ...rows.where((row) => row.device.id == id),
      ...rows.where((row) => !own.contains(row.device.id)),
    ];
  }

  /// The circle the devices are of; a test changes it to leave it.
  String? group = 'circle';

  @override
  String? get orderGroup => group;

  @override
  Future<void> toggle(String id) async {
    calls.add('toggle $id');
  }

  @override
  Future<void> selectAll() async {
    calls.add('selectAll');
  }

  @override
  Future<void> clearAll() async {
    calls.add('clearAll');
  }

  @override
  Future<void> sendFiles(List<PickedFile> files) async {
    calls.add('sendFiles ${files.length}');
    sentFiles = files;
  }

  /// What the box showed when the last text was sent from it.
  String? sentDraft;

  @override
  Future<void> sendText(String text, {String? draft}) async {
    calls.add('sendText');
    sentText = text;
    sentDraft = draft;
  }
}

/// An [Updater] that only shows what a test sets and remembers what the
/// screen asked of it. It is version 1.2.0; [canInstall] is whether its
/// system lets the app install an update by itself.
class FakeUpdater extends Updater {
  FakeUpdater({bool canInstall = true})
    : super(
        system: 'windows',
        latest: () async => null,
        download: (info, file, {progress, stopped}) async => null,
        install: canInstall ? (_) async => true : null,
        enabled: () => true,
        checkedAt: () => null,
        saveChecked: (_) async {},
        offered: () => null,
        saveOffered: (_, _) async {},
        version: '1.2.0',
        build: 3,
        log: (_) {},
      );

  UpdateView? view;
  UpdateNote said = UpdateNote.none;
  final calls = <String>[];

  @override
  UpdateView? get shown => view;

  @override
  UpdateNote get note => said;

  @override
  Future<void> accept() async => calls.add('accept');

  @override
  void dismiss() => calls.add('dismiss');

  @override
  Future<void> checkNow() async => calls.add('checkNow');

  @override
  Future<void> cameToFront() async => calls.add('cameToFront');

  /// Shows [view] in the pop-up, or takes the pop-up away, and tells the
  /// screen.
  void show(UpdateView? view) {
    this.view = view;
    notifyListeners();
  }

  /// Changes what the settings say beside their button.
  void say(UpdateNote note) {
    said = note;
    notifyListeners();
  }
}

/// A [Joiner] that answers what a test sets, and remembers what it was
/// asked. Added, it hands [app] a key, as the real one does.
class FakeJoiner implements Joiner {
  FakeJoiner([this.app]);

  final AppController? app;

  /// What the next typing answers.
  JoinResult result = JoinResult.added;

  /// When set, a typing answers only once this completes; [cancel]
  /// answers it at once.
  Completer<void>? hold;

  /// When set, a typing that would add the device throws it instead: a
  /// key that could not be kept.
  Object? error;

  /// The digits of each typing, as they were typed.
  final typed = <String>[];
  var cancels = 0;

  Completer<JoinResult>? _running;

  /// A typing runs.
  bool get running => !(_running?.isCompleted ?? true);

  @override
  Future<JoinResult> join(String digits) async {
    typed.add(digits);
    final run = _running = Completer<JoinResult>();
    final wait = hold;
    if (wait == null) {
      run.complete(result);
    } else {
      unawaited(
        wait.future.then((_) {
          if (!run.isCompleted) run.complete(result);
        }),
      );
    }
    final answer = await run.future;
    if (answer == JoinResult.added) {
      if (error case final error?) throw error;
      await app?.takeKey(CircleKey.random());
    }
    return answer;
  }

  @override
  void cancel() {
    cancels++;
    final run = _running;
    if (run != null && !run.isCompleted) run.complete(JoinResult.cancelled);
  }

  @override
  int get digitsHeld => 0;
}

/// A film player that plays nothing and records what it is asked.
class FakePlayer extends FilmPlayer {
  final calls = <String>[];

  /// The film it was given to play.
  Film? film;

  /// Whether this device cannot play the film.
  bool failing = false;
  bool closed = false;
  bool _playing = false;
  Duration _at = Duration.zero;
  String? _words;

  @override
  Future<void> open(Film film) async {
    calls.add('open');
    if (failing) throw StateError('no decoder');
    this.film = film;
  }

  /// The user's own film it was given to play.
  String? path;

  @override
  Future<void> openFile(String path) async {
    calls.add('openFile');
    if (failing) throw StateError('no decoder');
    this.path = path;
  }

  @override
  Duration length = const Duration(seconds: 90);

  @override
  bool get playing => _playing;

  @override
  Duration get position => _at;

  @override
  String? get caption => _words;

  /// The film has come to [at], and says [words] there.
  void reach(Duration at, {String? words, bool? playing}) {
    _at = at;
    _words = words;
    _playing = playing ?? _playing;
    notifyListeners();
  }

  @override
  Widget view() => const SizedBox.expand(key: ValueKey('film'));

  @override
  Future<void> play() async {
    calls.add('play');
    _playing = true;
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    _playing = false;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration to) async {
    calls.add('seek ${to.inMilliseconds}');
    _at = to;
    notifyListeners();
  }

  @override
  Future<void> setSound(bool on) async => calls.add('sound $on');

  @override
  void dispose() {
    closed = true;
    super.dispose();
  }
}

/// For the length of a test, the tutorial's page plays its film with the
/// [FakePlayer] given back, wherever it is opened from.
FakePlayer fakeFilm() {
  // What an earlier test read of the assets was read in its own time.
  rootBundle.clear();
  final player = FakePlayer();
  final before = TutorialPage.newPlayer;
  TutorialPage.newPlayer = () => player;
  addTearDown(() => TutorialPage.newPlayer = before);
  return player;
}

/// What **Check connection** works with, on a network where nothing is
/// heard, no VPN is on and the device has one Wi-Fi address.
CheckTools quietTools() => CheckTools(
  census: Census(
    announced: () => const Stream.empty(),
    where: () async => const [],
    ask: (_) async => null,
  ),
  vpn: () async => const VpnState(false, how: 'no tunnel'),
  addresses: () async => const [
    LocalAddress('192.168.1.23', 'wlan0', NetKind.wifi),
  ],
);
