import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:screensync_protocol/token.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'announcer.dart';
import 'connection_check.dart';
import 'controller.dart';
import 'direct_search.dart';
import 'home_screen.dart';
import 'ios_shell.dart';
import 'joiner.dart';
import 'journal.dart';
import 'activity_recording.dart';
import 'known_devices.dart';
import 'link_share.dart';
import 'duplicate_check.dart';
import 'peer_client.dart';
import 'phone_shell.dart';
import 'send_controller.dart';
import 'send_runner.dart';
import 'settings.dart';
import 'shell.dart';
import 'sync_arrival.dart';
import 'sync_incoming_pages.dart';
import 'sync_parts.dart';
import 'sync_wiring.dart';
import 'update_install.dart';
import 'updater.dart';
import 'version.dart';
import 'vpn.dart';
import 'widgets.dart';

/// Keeps the phone awake while anything needs it: a send, or a transfer or
/// a question on the receiving side. The screen stays on if the app is on
/// it; the phone's own part keeps the processor and the Wi-Fi going when
/// the app works in the background. An iPhone or iPad has no such thing:
/// there it asks for the short while iOS gives an app that has just left
/// the screen.
class _Awake {
  bool _sending = false;
  bool _receiving = false;
  bool _preparing = false;
  bool _adding = false;
  bool _sharing = false;

  void sending(bool on) => _apply(() => _sending = on);

  void receiving(bool on) => _apply(() => _receiving = on);

  /// Picked photos are being copied out of an iPhone's or iPad's library,
  /// or that is over.
  void preparing(bool on) => _apply(() => _preparing = on);

  /// **Add another device** is open, or that is over: the device keeps
  /// listening for the new one.
  void adding(bool on) => _apply(() => _adding = on);

  /// Files are shared by link on an iPhone or iPad, or not any more: a
  /// device that locks stops the link. An Android phone has a way of its
  /// own for it, which leaves the screen to itself (`keepSharing`).
  void sharing(bool on) => _apply(() => _sharing = on);

  void _apply(void Function() change) {
    change();
    // The screen lock is the system's to sort out if this fails.
    final on = _sending || _receiving || _preparing || _adding || _sharing;
    WakelockPlus.toggle(enable: on).catchError((Object _) {});
    phoneChannel
        .invokeMethod<void>('hold', {'on': on})
        .catchError((Object _) {});
  }
}

/// Starts the app on an Android phone.
Future<void> phoneMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  final support = await getApplicationSupportDirectory();
  final navigator = GlobalKey<NavigatorState>();
  final awake = _Awake();
  final shell = PhoneShell(
    navigator,
    awake: awake.adding,
    busy: awake.preparing,
    allowNotices: () async {
      try {
        return (await Permission.notification.request()).isGranted;
      } catch (_) {
        // Asked with no screen to ask on: what was decided earlier counts.
        return Permission.notification.isGranted;
      }
    },
  );
  await _run(
    navigator: navigator,
    shell: shell,
    awake: awake,
    store: SettingsStore(
      File('${support.path}/settings.json'),
      defaultFolder: kPhoneFolder,
      defaultName: shell.deviceName,
    ),
    // Since Android 11 (30) the app saves into Download without any
    // permission; before, the old one for the shared storage opens it.
    hasAccess: () async =>
        await shell.sdk() >= 30 || await Permission.storage.isGranted,
    askAccess: () => Permission.storage.request(),
    // Since Android 11 the phone lets the app save only into Download and
    // Documents: a folder elsewhere, chosen while the app could save
    // anywhere, takes nothing more, and the app says so when it opens.
    folderUsable: (folder) async =>
        await shell.sdk() < 30 || canReceiveInto(folder),
    updates: true,
    // Seen on a HONOR (2026-12-23); others may do the same.
    stopsApps: (await phoneMaker()).toLowerCase() == 'honor',
  );
}

/// Starts the app on an iPhone or iPad: the phone's app, with what iOS
/// sets. The app has one folder of its own, which needs no permission and
/// is somewhere else after every install; and it runs only while it is on
/// the screen.
Future<void> iosMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  final support = await getApplicationSupportDirectory();
  final documents = await getApplicationDocumentsDirectory();
  final model = await iosModel();
  final navigator = GlobalKey<NavigatorState>();
  final awake = _Awake();
  final shell = IosShell(
    navigator,
    busy: awake.preparing,
    awake: awake.adding,
    sharing: awake.sharing,
  );
  await _run(
    navigator: navigator,
    shell: shell,
    awake: awake,
    store: SettingsStore(
      File('${support.path}/settings.json'),
      defaultFolder: documents.path,
      defaultName: shell.deviceName,
      fixedFolder: true,
      canBackground: false,
    ),
    apple: model,
    hasAccess: () async => true,
    askAccess: () async {},
    // An iPhone or iPad cannot come back to a folder: it only receives.
    canSync: false,
  );
}

/// What both kinds of phone do from here on.
Future<void> _run({
  required GlobalKey<NavigatorState> navigator,
  required Shell shell,
  required SettingsStore store,
  _Awake? awake,
  String? apple,
  required Future<bool> Function() hasAccess,
  required Future<void> Function() askAccess,
  FutureOr<bool> Function(String folder)? folderUsable,
  bool updates = false,
  bool canSync = true,
  bool stopsApps = false,
}) async {
  final temp = await getTemporaryDirectory();
  // Copies of picked documents that an earlier run didn't get to delete.
  try {
    await Directory('${temp.path}/picked').delete(recursive: true);
  } on FileSystemException {
    // Nothing there.
  }

  awake ??= _Awake();
  // The log the user can copy, beside the settings: the app's own
  // storage, which no file manager shows.
  final journal = Journal(Directory('${store.file.parent.path}/log'));
  void log(String line) {
    debugPrint(line);
    journal.add(DateTime.now(), line);
  }

  final known = KnownDevices.beside(store.file, log: log);
  final app = AppController(
    store: store,
    // The devices that were reached, in the database beside the settings:
    // the app's own storage, which no file manager shows.
    known: known,
    shell: shell,
    folderUsable: folderUsable,
    announcer: BonsoirAnnouncer(),
    secret: kToken,
    apple: apple,
    notFindable: (s) => s.phoneNotFindable,
    notificationsOff: (s) => s.noticesOff,
    keepAwake: awake.receiving,
    log: log,
  );
  app.stopsApps = stopsApps;
  app.journal = journal;
  attachJournal(
    app.events,
    journal,
    version: kAppVersion,
    system: '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
  );
  // The history of what is sent and received, in the same database.
  attachActivity(app, known, log: log);
  // Files for somebody without the app. What keeps the phone awake for
  // them is the shell's part (`keepSharing`).
  app.links = LinkShare(app: app);
  // A new key ends the old key's connections at once.
  final client = PeerClient(access: () => app.access, keyChanges: app);
  // What the devices announce, and what they answer when asked directly:
  // a network may carry only one of the two.
  final search = Search(
    tag: () => app.tag,
    oldTag: () => app.oldTag,
    identity: () => app.identity,
    // The devices the user has chosen are checked first.
    saved: () => {for (final device in app.settings.targets) device.id},
    events: app.events,
  );
  final send = SendController(
    app: app,
    browse: search.all,
    runner: SendRunner(
      me: () => app.settings.me,
      find: search.find,
      offer: client.offer,
      check: client.check,
      done: client.done,
      upload: client.upload,
      vpnOn: vpnOn,
      unreached: search.unreached,
    ),
    tempDir: temp,
    keepAwake: awake.sending,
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
    app: app,
    search: search,
    client: client,
    afterAdded: send.search,
  );
  // An Android phone looks for newer versions of the app and installs
  // them; an iPhone or iPad gets the app from a computer. And only the
  // published app does: one built with a key of its own is another app.
  // The app from a store is updated by the store ([kFromStore]).
  final updater = updates && updatesItself(published: isPublishedBuild(kToken))
      ? makeUpdater(
          app: app,
          send: send,
          system: 'android',
          downloads: Directory('${temp.path}/update'),
          install: installOnAndroid,
        )
      : null;
  if (shell is PhoneShell) shell.onUpdateEnded = updater?.installEnded;
  // Auto-sync folders: what this phone copies from (not an iPhone or
  // iPad), and what it receives by itself.
  final sync = AutoSync.attach(
    app: app,
    known: known,
    client: client,
    devices: send,
    found: () => send.devices,
    manualBusy: send.sendingTo,
    lookFor: search.find,
    canSend: canSync,
    canOpenFolder: false,
    // Android posts a notification while the app is off the screen; an
    // iPhone or iPad is stopped then, and says it in the app.
    arrival: canSync ? ArrivalWay.phone : ArrivalWay.inApp,
    // An Android phone's own part looks into a rule's folder and reads
    // its files: the app has no access to all files.
    scan: shell is PhoneShell ? shell.scanFolder : null,
    fileAt: shell is PhoneShell ? shell.sourceFile : null,
    log: log,
  );
  if (shell is PhoneShell) {
    // The phone keeps the user's leave for the folders of the rules, and
    // lets go of it when a rule is gone.
    followSyncFolders(
      changes: sync.manager,
      sources: () => sync.manager.sourcesIfKnown,
      tell: (kept, gone) => unawaited(shell.keepFolders(kept, gone: gone)),
    );
  }
  runApp(
    PhoneApp(
      app: app,
      send: send,
      joiner: joiner,
      sync: sync,
      navigator: navigator,
      hasAccess: hasAccess,
      askAccess: askAccess,
      updater: updater,
    ),
  );
  await app.start();
  unawaited(sync.start());
  // What another app handed over to be sent, when that started the app.
  send.listenForShared();
  unawaited(updater?.start());
  // With nothing chosen yet, a lone device on the Wi-Fi is chosen at once.
  // With one chosen, it is looked for all the same: it may have another
  // address than the last time.
  unawaited(send.search());
}

class PhoneApp extends StatefulWidget {
  const PhoneApp({
    super.key,
    required this.app,
    required this.send,
    required this.joiner,
    required this.navigator,
    required this.hasAccess,
    required this.askAccess,
    this.updater,
    this.sync,
  });

  /// Auto-sync folders: the rules of this phone and the folders it
  /// receives by itself. Its pages find it through [AutoSyncScope].
  final AutoSync? sync;

  final AppController app;
  final SendController send;

  /// Adds this phone to the user's other devices, with the six digits that
  /// one of them shows.
  final Joiner joiner;
  final GlobalKey<NavigatorState> navigator;

  /// Looks for newer versions of the app, where the app has such a thing.
  final Updater? updater;

  /// Whether the app may read and write the device's files, and the way
  /// to where the user allows it.
  final Future<bool> Function() hasAccess;
  final Future<void> Function() askAccess;

  @override
  State<PhoneApp> createState() => _PhoneAppState();
}

class _PhoneAppState extends State<PhoneApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// A phone that doesn't receive in the background receives only while
  /// the app is on its screen.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
        // What is over was on the screen long enough: who comes back
        // starts on Home, and Activity keeps what was.
        widget.send.leftScreen();
        widget.app.links?.leftScreen();
        widget.sync?.news.dismiss();
        // A send in progress goes on; only receiving may stop.
        widget.app.leftScreen();
      case AppLifecycleState.resumed:
        // An open link listens again, if the phone had stopped it.
        unawaited(widget.app.links?.backOnScreen());
        // Auto-sync catches up once the app listens again.
        unawaited(
          widget.app.backOnScreen().then((_) => widget.sync?.resumed()),
        );
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = widget.sync;
    final app = LocalizedApp(
      app: widget.app,
      phone: true,
      navigatorKey: widget.navigator,
      home: SyncHost(
        app: widget.app,
        child: HomeScreen(
          app: widget.app,
          send: widget.send,
          joiner: widget.joiner,
          hasAccess: widget.hasAccess,
          askAccess: widget.askAccess,
          updater: widget.updater,
        ),
      ),
    );
    if (sync == null) return app;
    return AutoSyncScope(
      manager: sync.manager,
      incoming: sync.incoming,
      news: sync.news,
      child: app,
    );
  }
}
