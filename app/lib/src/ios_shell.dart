import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design.dart';
import 'in_app.dart';
import 'l10n.dart';
import 'phone_shell.dart';
import 'sheets.dart';
import 'shell.dart';
import 'symbols.dart';
import 'transfer_parts.dart';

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
  IosShell(this.navigator, {this.busy, this.awake})
    : _inApp = InApp(navigator) {
    phoneChannel.setMethodCallHandler((call) async {
      // The picked photos are being copied out of the library.
      if (call.method == 'preparing') _showPreparing();
    });
  }

  /// Hears `true` when picked photos begin to be copied out of the library
  /// and `false` when that is over: a long video takes longer than the
  /// screen stays on by itself, and a device that locks stops the app.
  final void Function(bool on)? busy;

  /// Hears `true` while **Add a device** is open, and `false` once it is
  /// not: a device that locks stops listening, and the new device would
  /// find nobody adding.
  final void Function(bool on)? awake;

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

  /// Kept, never called: an iPhone or an iPad has no app menu.
  @override
  void Function()? onOpenSettings;

  @override
  Future<String> deviceName() async =>
      await phoneChannel.invokeMethod<String>('deviceName') ?? '';

  /// iOS gives the app one folder; there is no other to choose.
  @override
  Future<String?> chooseFolder(String current, Strings s) async => null;

  /// Asks where the files are, in the photo library or in the Files app,
  /// then lets iOS show its picker for that place.
  @override
  bool get folderApart => false;

  /// Folders are not sent from an iPhone or iPad yet.
  @override
  Future<List<PickedFile>?> chooseFolderToSend(Strings s) async => null;

  @override
  Future<List<PickedFile>> chooseFiles(Strings s) async {
    final context = navigator.currentContext;
    if (context == null || !context.mounted) return const [];
    final from = await showPage<String>(
      context,
      builder: (context) => StepScaffold(
        cancelLabel: s.cancel,
        onCancel: () => Navigator.of(context).pop(),
        title: s.chooseFiles,
        body: [
          const SizedBox(height: 25),
          _SourceChoice(
            symbol: Symbol.image,
            label: s.photosAndVideos,
            onTap: () => Navigator.of(context).pop('photos'),
          ),
          const SizedBox(height: 10),
          _SourceChoice(
            symbol: Symbol.folder,
            label: s.fromFiles,
            onTap: () => Navigator.of(context).pop('files'),
          ),
        ],
      ),
    );
    if (from == null) return const [];
    _picking = s;
    Object? answer;
    try {
      answer = await phoneChannel.invokeMethod<Object?>('pickFiles', {
        'from': from,
      });
    } on PlatformException {
      answer = null;
    } on MissingPluginException {
      answer = null;
    } finally {
      _picking = null;
      _closePreparing();
    }
    final picked = answer is Map ? answer : const <Object?, Object?>{};
    final paths = picked['paths'];
    final failed = picked['failed'];
    if (failed is int && failed > 0) await _sayNotRead(failed, s);
    return [
      if (paths is List)
        for (final path in paths.whereType<String>())
          PickedFile(File(path), temporary: true),
    ];
  }

  /// Says that [count] of the picked items could not be handed over, and
  /// waits until that was read. Without it they would be left out of the
  /// send in silence: a photo that is only in iCloud can't be fetched on a
  /// Wi-Fi without internet, which is where this app is at home.
  Future<void> _sayNotRead(int count, Strings s) async {
    final context = navigator.currentContext;
    if (context == null || !context.mounted) return;
    await showPanel<void>(
      context,
      builder: (context) => Panel(
        title: s.notRead(count),
        symbol: Symbol.alert,
        cancelLabel: s.close,
        actions: [
          AppButton(
            label: s.close,
            kind: AppButtonKind.primary,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
        child: Text(
          s.notReadText,
          style: TextStyle(
            fontSize: 15,
            height: 1.45,
            color: Palette.of(context).muted,
          ),
        ),
      ),
    );
  }

  /// A sheet that stays until the copies are made: a video of some length
  /// takes a while, and nothing else would show that the tap was heard.
  /// Its one button gives the pick up; iOS then answers it with nothing.
  void _showPreparing() {
    final s = _picking;
    final state = navigator.currentState;
    if (s == null || state == null || _preparing != null) return;
    busy?.call(true);
    final route = _preparing = pageRoute<void>(
      state.context,
      builder: (context) => PopScope(
        canPop: false,
        child: StepScaffold(
          cancelLabel: s.cancel,
          onCancel: _cancelPick,
          escapeCancels: false,
          title: s.preparingTitle,
          body: [
            Padding(
              padding: const EdgeInsets.only(top: 17),
              child: Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Palette.of(context).accent,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      s.preparingFiles,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.5,
                        color: Palette.of(context).muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    state.push(route);
  }

  /// Tells iOS to stop copying. The sheet stays until iOS has answered
  /// the pick, which it then does at once.
  Future<void> _cancelPick() async {
    try {
      await phoneChannel.invokeMethod<void>('cancelPick');
    } on PlatformException {
      // The pick goes on, and its sheet with it.
    } on MissingPluginException {
      // The same.
    }
  }

  void _closePreparing() {
    final route = _preparing;
    if (route == null) return;
    _preparing = null;
    busy?.call(false);
    if (route.isActive) navigator.currentState?.removeRoute(route);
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

  @override
  Future<void> keepAwake(bool on) async => awake?.call(on);
}

/// One place the files can come from, as a row on the source page: a tinted
/// icon, what it is called, and an arrow.
class _SourceChoice extends StatelessWidget {
  const _SourceChoice({
    required this.symbol,
    required this.label,
    required this.onTap,
  });

  final Symbol symbol;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      button: true,
      enabled: true,
      container: true,
      child: Material(
        color: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: p.line),
        ),
        child: InkWell(
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 68),
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Row(
                children: [
                  Container(
                    width: 39,
                    height: 39,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.tint,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: SymbolIcon(symbol, size: 24, color: p.accent),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        color: p.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 13),
                  SymbolIcon(Symbol.chevronRight, size: 19, color: p.ink),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
