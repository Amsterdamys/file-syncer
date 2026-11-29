import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:screensync_protocol/token.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'bonjour_finder.dart';
import 'last_address.dart';
import 'mac_client.dart';
import 'phone_shell.dart';
import 'scanner.dart';
import 'sent_list.dart';
import 'settings.dart';
import 'sync_runner.dart';
import 'vpn.dart';

/// Where the phone saves its screenshots.
const String kScreenshotsDir = '/storage/emulated/0/DCIM/Screenshots';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  bool? _hasAccess; // null until checked
  int? _notSynced; // null until counted
  bool _running = false;
  String _status = '';
  SentList? _sentList;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_running) _refresh();
  }

  Future<File> _stateFile(String name) async =>
      File('${(await getApplicationSupportDirectory()).path}/$name');

  /// This phone's id and name, made on the first run.
  Future<Settings> _loadSettings() async => SettingsStore(
    await _stateFile('settings.json'),
    defaultFolder: '',
    defaultName: phoneDeviceName,
  ).load();

  Future<SentList> _loadSentList() async =>
      _sentList ??= await SentList.load(await _stateFile('sent.txt'));

  /// Rechecks file access and recounts what is waiting to be sent.
  Future<void> _refresh() async {
    final hasAccess = await Permission.manageExternalStorage.isGranted;
    if (!mounted) return;
    setState(() => _hasAccess = hasAccess);
    if (!hasAccess) return;
    try {
      final sentList = await _loadSentList();
      final files = await filesToSend(
        Directory(kScreenshotsDir),
        sentList.contains,
        DateTime.now(),
      );
      if (mounted) setState(() => _notSynced = files.length);
    } on FileSystemException {
      if (mounted) setState(() => _status = "Can't read $kScreenshotsDir");
    }
  }

  Future<void> _askAccess() async {
    await Permission.manageExternalStorage.request();
    await _refresh();
  }

  Future<void> _sync() async {
    setState(() {
      _running = true;
      _status = 'Looking for the Mac…';
    });
    final mac = MacClient(token: kToken);
    try {
      await WakelockPlus.enable();
      final sentList = await _loadSentList();
      final runner = SyncRunner(
        me: (await _loadSettings()).me,
        discover: discoverMac,
        offer: mac.offer,
        check: mac.check,
        done: mac.done,
        upload: mac.upload,
        sentList: sentList,
        lastAddress: LastAddress(await _stateFile('last_mac.txt')),
        vpnOn: vpnOn,
      );
      final files = await filesToSend(
        Directory(kScreenshotsDir),
        sentList.contains,
        DateTime.now(),
      );
      final result = await runner.run(
        files,
        onStatus: (status) {
          if (mounted) setState(() => _status = status);
        },
      );
      if (mounted) setState(() => _status = result.message);
    } on FileSystemException {
      if (mounted) setState(() => _status = "Can't read $kScreenshotsDir");
    } catch (_) {
      // Whatever went wrong, the screen must not stay on a progress line.
      if (mounted) setState(() => _status = 'Something went wrong. Try again.');
    } finally {
      mac.close();
      try {
        await WakelockPlus.disable();
      } catch (_) {
        // The screen lock is the system's to sort out.
      }
      if (mounted) setState(() => _running = false);
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('File Syncer')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: switch (_hasAccess) {
            null => const CircularProgressIndicator(),
            false => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Needs access to all files', style: text.titleMedium),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _askAccess,
                  child: const Text('Allow file access'),
                ),
              ],
            ),
            true => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _notSynced == null ? 'Counting…' : '$_notSynced not synced',
                  style: text.headlineMedium,
                ),
                const SizedBox(height: 32),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(200, 64),
                    textStyle: text.titleLarge,
                  ),
                  onPressed: _running ? null : _sync,
                  child: const Text('Sync'),
                ),
                const SizedBox(height: 24),
                Text(
                  _status,
                  style: text.bodyLarge,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          },
        ),
      ),
    );
  }
}
