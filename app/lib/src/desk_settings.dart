import 'package:flutter/material.dart';

import 'controller.dart';
import 'joiner.dart';
import 'send_controller.dart';
import 'settings_page.dart';
import 'updater.dart';

/// A computer's Settings, under the window's bar with the way back and
/// "Settings": the same settings as a phone's ([SettingsBody]), with what
/// a computer has besides: where the folder is shown, what happens after
/// saving, starting at login, and on Windows the way out of the app.
class DeskSettings extends StatelessWidget {
  const DeskSettings({
    super.key,
    required this.app,
    required this.send,
    required this.joiner,
    required this.home,
    required this.windows,
    this.updater,
    this.onQuit,
  });

  final AppController app;

  /// What the last search found: joining other devices leaves them.
  final SendController send;

  /// Adds this computer to the user's other devices, with the six digits
  /// that one of them shows.
  final Joiner joiner;

  /// The user's home folder: the receiving folder is shown without it.
  final String home;
  final bool windows;

  /// Looks for newer versions of the app; `null` where there is no such
  /// thing.
  final Updater? updater;

  /// Ends the app, where the window's close button only minimises it.
  final VoidCallback? onQuit;

  @override
  Widget build(BuildContext context) => SettingsBody(
    app: app,
    send: send,
    joiner: joiner,
    updater: updater,
    home: home,
    windows: windows,
    onQuit: onQuit,
  );
}
