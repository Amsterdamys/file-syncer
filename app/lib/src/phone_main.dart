import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_protocol/token.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'announcer.dart';
import 'controller.dart';
import 'finder.dart';
import 'home_screen.dart';
import 'peer_client.dart';
import 'phone_shell.dart';
import 'send_controller.dart';
import 'send_runner.dart';
import 'sent_lists.dart';
import 'settings.dart';
import 'vpn.dart';
import 'widgets.dart';

/// Keeps the phone awake while anything needs it: a send, or a transfer or
/// a question on the receiving side. The screen stays on if the app is on
/// it; the phone's own part keeps the processor and the Wi-Fi going when
/// the app works in the background.
class _Awake {
  bool _sending = false;
  bool _receiving = false;

  void sending(bool on) => _apply(() => _sending = on);

  void receiving(bool on) => _apply(() => _receiving = on);

  void _apply(void Function() change) {
    change();
    // The screen lock is the system's to sort out if this fails.
    final on = _sending || _receiving;
    WakelockPlus.toggle(enable: on).catchError((Object _) {});
    phoneChannel
        .invokeMethod<void>('hold', {'on': on})
        .catchError((Object _) {});
  }
}

/// Starts the app on the phone.
Future<void> phoneMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  final support = await getApplicationSupportDirectory();
  final temp = await getTemporaryDirectory();
  // Copies of picked documents that an earlier run didn't get to delete.
  try {
    await Directory('${temp.path}/picked').delete(recursive: true);
  } on FileSystemException {
    // Nothing there.
  }

  final navigator = GlobalKey<NavigatorState>();
  final shell = PhoneShell(
    navigator,
    allowNotices: () async {
      try {
        return (await Permission.notification.request()).isGranted;
      } catch (_) {
        // Asked with no screen to ask on: what was decided earlier counts.
        return Permission.notification.isGranted;
      }
    },
  );
  final awake = _Awake();
  final app = AppController(
    store: SettingsStore(
      File('${support.path}/settings.json'),
      defaultFolder: kPhoneFolder,
      defaultName: shell.deviceName,
      oldCode: firstCode(kToken),
    ),
    shell: shell,
    announcer: BonsoirAnnouncer(),
    secret: kToken,
    notFindable: (s) => s.phoneNotFindable,
    notificationsOff: (s) => s.noticesOff,
    keepAwake: awake.receiving,
  );
  final client = PeerClient(token: () => app.token);
  final send = SendController(
    app: app,
    browse: () => browse(tag: app.tag),
    runner: SendRunner(
      me: () => app.settings.me,
      strings: () => app.strings,
      find: (id) => addressOf(browse(tag: app.tag), id),
      offer: client.offer,
      check: client.check,
      done: client.done,
      upload: client.upload,
      vpnOn: vpnOn,
    ),
    tempDir: temp,
    sentLists: SentLists(support),
    screenshots: Directory(kScreenshotsDir),
    keepAwake: awake.sending,
  );
  runApp(PhoneApp(app: app, send: send, navigator: navigator));
  await app.start();
  // With nothing chosen yet, a lone device on the Wi-Fi is chosen at once.
  if (send.target == null) unawaited(send.search());
}

class PhoneApp extends StatefulWidget {
  const PhoneApp({
    super.key,
    required this.app,
    required this.send,
    required this.navigator,
  });

  final AppController app;
  final SendController send;
  final GlobalKey<NavigatorState> navigator;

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
        // A send in progress goes on; only receiving may stop.
        widget.app.leftScreen();
      case AppLifecycleState.resumed:
        widget.app.backOnScreen();
        if (!widget.send.running) widget.send.recount();
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => LocalizedApp(
    app: widget.app,
    navigatorKey: widget.navigator,
    home: HomeScreen(
      app: widget.app,
      send: widget.send,
      hasAccess: () => Permission.manageExternalStorage.isGranted,
      askAccess: () => Permission.manageExternalStorage.request(),
    ),
  );
}
