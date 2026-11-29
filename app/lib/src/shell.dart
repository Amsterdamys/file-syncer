import 'dart:io';

import 'package:flutter/services.dart';

import 'text.dart';

/// What the app needs from the system it runs on.
abstract class Shell {
  /// The system's own name for this device, e.g. "Eugene's MacBook Pro".
  Future<String> deviceName();

  /// Shows the folder chooser, starting at [current]; `null` when cancelled.
  Future<String?> chooseFolder(String current);

  /// Opens [folder] in Finder with [names] selected; with no names, just
  /// opens the folder.
  Future<void> showInFinder(String folder, List<String> names);

  /// Shows the "your phone wants to send…" pop-up. `true` is Save; `false`
  /// is Decline, or the pop-up was closed with [closeAsk].
  Future<bool> ask(int count, int bytes);

  /// Closes the pop-up, if it is open.
  Future<void> closeAsk();

  /// Asks macOS for permission to show notifications if it hasn't been
  /// decided yet; `true` when they are allowed.
  Future<bool> allowNotifications();

  /// Shows a notification whose click selects [names] of [folder] in
  /// Finder; `false` when notifications are turned off for the app.
  Future<bool> notify({
    required String title,
    required String body,
    required String folder,
    required List<String> names,
  });

  /// Called when the menu bar's "Show folder" is chosen.
  set onShowFolder(void Function()? handler);
}

/// [Shell] on a Mac, through the method channel that `Shell.swift` answers.
class ChannelShell implements Shell {
  ChannelShell() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'showFolder') onShowFolder?.call();
    });
  }

  static const _channel = MethodChannel('screensync/shell');

  @override
  void Function()? onShowFolder;

  @override
  Future<String> deviceName() async {
    try {
      final result = await Process.run('/usr/sbin/scutil', [
        '--get',
        'ComputerName',
      ]);
      final name = '${result.stdout}'.trim();
      if (result.exitCode == 0 && name.isNotEmpty) return name;
    } on ProcessException {
      // Fall through to the network name.
    }
    return Platform.localHostname;
  }

  @override
  Future<String?> chooseFolder(String current) =>
      _channel.invokeMethod<String>('chooseFolder', {'current': current});

  @override
  Future<void> showInFinder(String folder, List<String> names) => _channel
      .invokeMethod<void>('showInFinder', {'folder': folder, 'names': names});

  @override
  Future<bool> ask(int count, int bytes) async =>
      await _channel.invokeMethod<bool>('ask', {
        'count': count,
        'bytes': bytes,
        'text': askText(count, bytes),
      }) ??
      false;

  @override
  Future<void> closeAsk() => _channel.invokeMethod<void>('closeAsk');

  @override
  Future<bool> allowNotifications() async =>
      await _channel.invokeMethod<bool>('allowNotifications') ?? false;

  @override
  Future<bool> notify({
    required String title,
    required String body,
    required String folder,
    required List<String> names,
  }) async =>
      await _channel.invokeMethod<bool>('notify', {
        'title': title,
        'body': body,
        'folder': folder,
        'names': names,
      }) ??
      false;
}
