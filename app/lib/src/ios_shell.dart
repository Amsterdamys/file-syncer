import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design.dart';
import 'in_app.dart';
import 'l10n.dart';
import 'parts.dart';
import 'phone_shell.dart';
import 'sheets.dart';
import 'shell.dart';
import 'symbols.dart';

/// "iPad" on an iPad and "iPhone" on anything else that runs iOS, as the
/// app's words name the device. `Phone.swift` answers.
Future<String> iosModel() async {
  try {
    final model = await phoneChannel.invokeMethod<String>('model');
    return model == 'iPad' ? 'iPad' : 'iPhone';
  } on PlatformException {
    return 'iPhone';
  } on MissingPluginException {
    return 'iPhone';
  }
}

/// [Shell] on an iPhone or iPad, over the phone's channel, which
/// `Phone.swift` answers there.
///
/// What iOS sets: the app runs only while it is on the screen, so there is
/// nothing to notify about and no receiving in the background; received
/// files go to the app's one folder, which the Files app shows; files to
/// send come from two places, the photo library and the Files app, and
/// are handed over as copies.
class IosShell implements Shell {
  IosShell(this.navigator) : _inApp = InApp(navigator) {
    phoneChannel.setMethodCallHandler((call) async {
      // The picked photos are being copied out of the library.
      if (call.method == 'preparing') _showPreparing();
    });
  }

  /// The app's navigator, to put sheets on whatever screen is showing.
  final GlobalKey<NavigatorState> navigator;

  /// The question and a received text, as sheets inside the app.
  final InApp _inApp;

  /// The language of the pick that is under way; `null` when none is.
  Strings? _picking;

  /// The sheet that says the picked photos are being copied, while it is
  /// up.
  Route<void>? _preparing;

  @override
  void Function()? onShowFolder;

  @override
  Future<String> deviceName() async =>
      await phoneChannel.invokeMethod<String>('deviceName') ?? '';

  /// iOS gives the app one folder; there is no other to choose.
  @override
  Future<String?> chooseFolder(String current, Strings s) async => null;

  /// Asks where the files are, in the photo library or in the Files app,
  /// then lets iOS show its picker for that place.
  @override
  Future<List<PickedFile>> chooseFiles(Strings s) async {
    final context = navigator.currentContext;
    if (context == null || !context.mounted) return const [];
    final from = await showPanel<String>(
      context,
      builder: (context) => Panel(
        title: s.sendFiles,
        cancelLabel: s.cancel,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ActionTile(
              symbol: Symbol.photo,
              label: s.photosAndVideos,
              onTap: () => Navigator.of(context).pop('photos'),
            ),
            const SizedBox(height: 10),
            ActionTile(
              symbol: Symbol.folder,
              label: s.fromFiles,
              onTap: () => Navigator.of(context).pop('files'),
            ),
          ],
        ),
      ),
    );
    if (from == null) return const [];
    _picking = s;
    try {
      final paths = await phoneChannel.invokeListMethod<String>('pickFiles', {
        'from': from,
      });
      return [
        for (final path in paths ?? const <String>[])
          PickedFile(File(path), temporary: true),
      ];
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    } finally {
      _picking = null;
      _closePreparing();
    }
  }

  /// A sheet that stays until the copies are made: a video of some length
  /// takes a while, and nothing else would show that the tap was heard.
  void _showPreparing() {
    final s = _picking;
    final state = navigator.currentState;
    if (s == null || state == null || _preparing != null) return;
    final route = _preparing = panelRoute<void>(
      state.context,
      dismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: Panel(
          title: s.preparingFiles,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Center(
              child: CircularProgressIndicator(
                color: Palette.of(context).accent,
              ),
            ),
          ),
        ),
      ),
    );
    state.push(route);
  }

  void _closePreparing() {
    final route = _preparing;
    _preparing = null;
    if (route != null && route.isActive) {
      navigator.currentState?.removeRoute(route);
    }
  }

  /// Opens [folder] in the Files app. A device that can't is none of the
  /// caller's trouble.
  @override
  Future<void> showInFinder(String folder, List<String> names) async {
    try {
      await phoneChannel.invokeMethod<void>('openFolder', {'path': folder});
    } on PlatformException {
      // Nothing to do about it here.
    } on MissingPluginException {
      // The same.
    }
  }

  @override
  Future<bool> ask(Incoming request, Strings s) async {
    if (!_inApp.ready) return false;
    // The folder's own path means nothing to the user: it is named as
    // the Files app shows it.
    return _inApp.ask(request, s, folder: s.filesFolder);
  }

  @override
  Future<void> closeAsk() async => _inApp.answer(false);

  @override
  Future<TextAction> showText({
    required String from,
    required String text,
    required Strings s,
  }) async {
    if (!_inApp.ready) return TextAction.close;
    return _inApp.showText(from: from, text: text, s: s);
  }

  /// The app runs only on the screen, where its status line says what
  /// arrived: nothing is notified, so nothing is asked.
  @override
  Future<bool> allowNotifications() async => true;

  @override
  Future<bool> notify({
    required String title,
    required String body,
    required String folder,
    required List<String> names,
  }) async => true;

  @override
  Future<void> copyText(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  @override
  Future<void> setMenu(Strings s) async {}

  @override
  Future<void> setBackground(bool on, Strings s) async {}
}
