import 'dart:async';
import 'dart:ui' show AppExitResponse;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_protocol/token.dart';

import 'bar_area.dart';
import 'announcer.dart';
import 'awake.dart';
import 'computer.dart';
import 'connection_check.dart';
import 'controller.dart';
import 'direct_search.dart';
import 'joiner.dart';
import 'journal.dart';
import 'activity_recording.dart';
import 'known_devices.dart';
import 'link_share.dart';
import 'login_item.dart';
import 'duplicate_check.dart';
import 'peer_client.dart';
import 'send_controller.dart';
import 'send_runner.dart';
import 'settings.dart';
import 'shell.dart';
import 'sync_arrival.dart';
import 'sync_incoming_pages.dart';
import 'sync_parts.dart';
import 'sync_wiring.dart';
import 'update_install.dart';
import 'update_source.dart';
import 'updater.dart';
import 'version.dart';
import 'vpn.dart';
import 'widgets.dart';
import 'window.dart';
import 'window_shell.dart';

/// The `.app` this program runs from, e.g.
/// `/Applications/File Syncer.app`.
String appBundlePath() {
  final exe = Platform.resolvedExecutable;
  final end = exe.indexOf('.app/Contents/MacOS/');
  return end < 0 ? exe : exe.substring(0, end + '.app'.length);
}

/// A log that is written to [file], a line at a time.
void Function(String line) _logTo(File file) {
  try {
    file.parent.createSync(recursive: true);
  } on FileSystemException {
    // Then nothing is logged; see below.
  }
  return (line) {
    try {
      file.writeAsStringSync(
        '${DateTime.now().toIso8601String()} $line\n',
        mode: FileMode.append,
      );
    } on FileSystemException {
      // Logging must never stop the app.
    }
  };
}

/// What the app's parts report goes to [file], as ever, and into
/// [journal], the log the user can copy.
void Function(String line) _logBoth(
  void Function(String line) file,
  Journal journal,
) => (line) {
  file(line);
  journal.add(DateTime.now(), line);
};

/// The system as the log names it.
String _system() =>
    '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';

/// Starts the app on a computer: a Mac or a Windows PC.
Future<void> desktopMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows) {
    await _windowsMain();
  } else {
    await _macMain();
  }
}

Future<void> _macMain() async {
  final home = Platform.environment['HOME']!;
  final journal = Journal(
    Directory('$home/Library/Application Support/dev.screensync.mac/log'),
  );
  final log = _logBoth(
    _logTo(File('$home/Library/Logs/screensync.log')),
    journal,
  );

  // An announcement left behind by a copy that crashed would keep telling
  // the phone about a Mac that isn't listening.
  try {
    await Process.run('/usr/bin/pkill', ['-f', 'dns-sd -R .* $kServiceType']);
  } on ProcessException {
    // Nothing to clean up with.
  }

  final navigator = GlobalKey<NavigatorState>();
  final shell = ChannelShell(navigator: navigator);
  // A film takes longer than a Mac waits before it sleeps.
  final awake = Awake(caffeinate, log: log);
  final store = SettingsStore(
    File('$home/Library/Application Support/dev.screensync.mac/settings.json'),
    defaultFolder: '$home/Documents/phone-screenshots',
    defaultName: shell.deviceName,
    defaultType: defaultDeviceType(computer: true),
  );
  final known = KnownDevices.beside(store.file, log: log);
  final controller = AppController(
    store: store,
    // The devices that were reached, in the database beside the settings.
    known: known,
    shell: shell,
    announcer: DnsSdAnnouncer(log: log),
    loginItem: LoginItem(
      launchAgentsDir: Directory('$home/Library/LaunchAgents'),
      appPath: appBundlePath(),
    ),
    secret: kToken,
    log: log,
    keepAwake: awake.receiving,
  );
  controller.journal = journal;
  attachJournal(
    controller.events,
    journal,
    version: kAppVersion,
    system: _system(),
  );
  // The history of what is sent and received, in the same database.
  attachActivity(controller, known, log: log);
  // Files for somebody without the app: a Mac that sleeps answers nobody.
  controller.links = LinkShare(app: controller, keepAwake: awake.sharing);
  final (send, joiner, sync) = _sender(
    controller,
    known,
    log: log,
    keepAwake: awake.sending,
  );
  // A Mac is told of a newer version and shown where to download it: an
  // update the app installed by itself would make macOS ask for its
  // permissions again every time.
  final source = UpdateSource();
  await _run(
    DesktopApp(
      app: controller,
      send: send,
      joiner: joiner,
      sync: sync,
      home: home,
      // The question and a received text are pages inside the window.
      navigatorKey: navigator,
      onBarDoubleClick: () => unawaited(shell.zoomWindow()),
      updater: !_published
          ? null
          : makeUpdater(
              app: controller,
              send: send,
              system: 'macos',
              downloads: _downloads(),
              openPage: () => openOnMac(source.page),
              tick: _lookEvery,
              source: source,
              log: log,
            ),
    ),
  );
}

/// Whether this is the published app: only that one looks for newer
/// versions ([isPublishedBuild]).
final bool _published = isPublishedBuild(kToken);

/// How often a computer, whose app runs for days, looks whether a check
/// for a newer version is due. A check is due every two hours; with this
/// it is made at most half an hour late.
const Duration _lookEvery = Duration(minutes: 30);

/// Where a computer downloads an update to.
Directory _downloads() => Directory(
  '${Directory.systemTemp.path}${Platform.pathSeparator}FileSyncer-update',
);

/// On Windows the question and a received text are boxes inside the
/// window, so the shell needs the app's navigator; the window's close
/// button only hides it (its icon stays next to the clock), so the window
/// offers Quit itself.
Future<void> _windowsMain() async {
  final places = windowsPlaces((name) => Platform.environment[name]);
  final journal = Journal(Directory('${File(places.log).parent.path}\\log'));
  final log = _logBoth(_logTo(File(places.log)), journal);
  final navigator = GlobalKey<NavigatorState>();
  final window = ChannelWindow();
  final shell = WindowShell(navigator, home: places.home, window: window);
  final store = windowsStore(places, name: shell.deviceName);
  final known = KnownDevices.beside(store.file, log: log);
  final controller = AppController(
    store: store,
    // The devices that were reached, in the database beside the settings.
    known: known,
    shell: shell,
    announcer: BonsoirAnnouncer(),
    loginItem: RunKeyLoginItem(exePath: Platform.resolvedExecutable, log: log),
    secret: kToken,
    windows: true,
    log: log,
  );
  controller.journal = journal;
  attachJournal(
    controller.events,
    journal,
    version: kAppVersion,
    system: _system(),
  );
  // The history of what is sent and received, in the same database.
  attachActivity(controller, known, log: log);
  // Files for somebody without the app. Nothing keeps a PC from sleeping
  // yet, here as while files are sent.
  controller.links = LinkShare(app: controller);
  // Set once auto-sync is made, below: it stops with the app.
  AutoSync? autoSync;
  Future<void> quit() async {
    await autoSync?.close();
    await quitApp(controller, window);
  }

  window.onQuitAsked = quit;
  // The menu of the icon next to the clock speaks the app's language.
  (String, String)? told;
  void tellTray() {
    final s = controller.strings;
    final words = (s.menuOpen, s.menuQuit);
    if (words == told) return;
    told = words;
    unawaited(window.tray(open: words.$1, quit: words.$2));
  }

  controller.addListener(tellTray);
  tellTray();
  final (send, joiner, sync) = _sender(
    controller,
    known,
    log: log,
    windows: true,
  );
  autoSync = sync;
  await _run(
    DesktopApp(
      app: controller,
      send: send,
      joiner: joiner,
      sync: sync,
      home: places.home,
      windows: true,
      navigatorKey: navigator,
      onQuit: quit,
      // A PC updates by itself: the installer asks the app to quit,
      // replaces it and starts it again. The window, which may be
      // closed, is shown for the question.
      updater: !_published
          ? null
          : makeUpdater(
              app: controller,
              send: send,
              system: 'windows',
              downloads: _downloads(),
              install: (setup) => installOnWindows(setup, log: log),
              bringForward: window.show,
              tick: _lookEvery,
              log: log,
            ),
    ),
  );
}

/// What sends from this computer, and what adds it to the user's other
/// devices, on either system. [keepAwake] hears when a send starts and when
/// it is over.
(SendController, Joiner, AutoSync) _sender(
  AppController controller,
  KnownDevices known, {
  required void Function(String line) log,
  bool windows = false,
  void Function(bool on)? keepAwake,
}) {
  // A new key ends the old key's connections at once.
  final client = PeerClient(
    access: () => controller.access,
    keyChanges: controller,
  );
  // What the devices announce, and what they answer when asked directly:
  // a network may carry only one of the two. A Windows computer only
  // asks (`Search.onSystem`).
  final search = Search.onSystem(
    windows: windows,
    tag: () => controller.tag,
    oldTag: () => controller.oldTag,
    identity: () => controller.identity,
    // The devices the user has chosen are checked first.
    saved: () => {for (final device in controller.settings.targets) device.id},
    events: controller.events,
  );
  final send = SendController(
    app: controller,
    browse: search.all,
    runner: SendRunner(
      me: () => controller.settings.me,
      find: search.find,
      offer: client.offer,
      check: client.check,
      done: client.done,
      upload: client.upload,
      vpnOn: vpnOn,
      unreached: search.unreached,
    ),
    tempDir: Directory.systemTemp,
    keepAwake: keepAwake,
    connection: CheckTools(),
    // Asks the other devices which of the files they already have.
    checker: CheckNet(
      presence: client.presence,
      same: client.same,
      end: client.endCheck,
    ),
    // One quick question to one device: is it there right now?
    isThere: search.isThere,
    restNet: client.rest,
  );
  final joiner = Joiner(
    app: controller,
    search: search,
    client: client,
    afterAdded: send.search,
  );
  // Auto-sync folders: what this computer copies from, and what it
  // receives by itself.
  final sync = AutoSync.attach(
    app: controller,
    known: known,
    client: client,
    devices: send,
    found: () => send.devices,
    manualBusy: send.sendingTo,
    lookFor: search.find,
    windows: windows,
    // A Mac posts a notification; Windows posts none, and says it in
    // its window.
    arrival: windows ? ArrivalWay.inApp : ArrivalWay.system,
    log: log,
  );
  return (send, joiner, sync);
}

Future<void> _run(DesktopApp app) async {
  runApp(app);
  await app.app.start();
  // What is shared from another program, also what the app was started
  // with.
  app.send.listenForShared();
  unawaited(app.sync?.start());
  // With nothing chosen yet, a lone device on the Wi-Fi is chosen at once.
  // With one chosen, it is looked for all the same: it may have another
  // address than the last time.
  unawaited(app.send.search());
  unawaited(app.updater?.start());
}

class DesktopApp extends StatefulWidget {
  const DesktopApp({
    super.key,
    required this.app,
    required this.send,
    required this.joiner,
    required this.home,
    this.sync,
    this.windows = false,
    this.navigatorKey,
    this.onQuit,
    this.updater,
    this.onBarDoubleClick,
  });

  /// What a double-click on the app's bar does ([WindowBar]); `null` where
  /// the system's own bar takes it.
  final VoidCallback? onBarDoubleClick;

  /// Auto-sync folders: the rules of this computer and the folders it
  /// receives by itself. Its pages find it through [AutoSyncScope].
  final AutoSync? sync;

  final AppController app;
  final SendController send;

  /// Adds this computer to the user's other devices, with the six digits
  /// that one of them shows.
  final Joiner joiner;
  final String home;

  /// Looks for newer versions of the app.
  final Updater? updater;

  /// Whether this is a Windows computer.
  final bool windows;

  /// For a shell that shows its boxes inside the window.
  final GlobalKey<NavigatorState>? navigatorKey;

  /// Ends the app, where the window has to offer that itself.
  final VoidCallback? onQuit;

  @override
  State<DesktopApp> createState() => _DesktopAppState();
}

class _DesktopAppState extends State<DesktopApp> {
  AppLifecycleListener? _life;

  @override
  void initState() {
    super.initState();
    final sync = widget.sync;
    if (sync == null) return;
    _life = AppLifecycleListener(
      // The app is in front again: what changed meanwhile is caught up
      // with. (There is no signal for a computer that woke.)
      onResume: () => unawaited(sync.resumed()),
      // A Mac that quits stops auto-sync first, so that nothing is cut
      // in the middle of writing down; it does not wait long. Windows
      // does the same in its own quit.
      onExitRequested: widget.windows
          ? null
          : () async {
              try {
                await sync.close().timeout(const Duration(seconds: 2));
              } on Object {
                // It quits all the same.
              }
              return AppExitResponse.exit;
            },
    );
  }

  @override
  void dispose() {
    _life?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sync = widget.sync;
    final app = WindowBar(
      onDoubleClick: widget.onBarDoubleClick,
      child: LocalizedApp(
        app: widget.app,
        phone: false,
        navigatorKey: widget.navigatorKey,
        home: SyncHost(
          app: widget.app,
          child: DesktopWindow(
            app: widget.app,
            send: widget.send,
            joiner: widget.joiner,
            home: widget.home,
            windows: widget.windows,
            onQuit: widget.onQuit,
            updater: widget.updater,
          ),
        ),
      ),
    );
    if (sync == null) return app;
    return AutoSyncScope(
      manager: sync.manager,
      incoming: sync.incoming,
      news: sync.news,
      home: widget.home,
      child: app,
    );
  }
}
