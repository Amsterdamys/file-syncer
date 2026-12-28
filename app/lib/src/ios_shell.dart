import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design.dart';
import 'in_app.dart';
import 'l10n.dart';
import 'phone_shell.dart';
import 'recent_files.dart';
import 'settings.dart';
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
  IosShell(this.navigator, {this.busy, this.awake, this.sharing})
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

  /// Hears `true` while **Add another device** is open, and `false` once it is
  /// not: a device that locks stops listening, and the new device would
  /// find nobody adding.
  final void Function(bool on)? awake;

  /// Hears `true` while files are shared by link, and `false` once they
  /// are not: a device that locks stops the link.
  final void Function(bool on)? sharing;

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

  /// Nothing is shared into the app here.
  @override
  void Function()? onShared;

  @override
  Future<Shared?> takeShared(Strings s) async => null;

  /// Kept, never called: an iPhone or an iPad has no app menu.
  @override
  void Function()? onOpenSettings;

  @override
  void Function()? onOpenHelp;

  @override
  Future<String> deviceName() async =>
      await phoneChannel.invokeMethod<String>('deviceName') ?? '';

  /// iOS gives the app one folder; there is no other to choose.
  @override
  Future<String?> chooseFolder(String current, Strings s) async => null;

  @override
  bool get sendsFolders => true;

  /// The Files app's picker, for one folder. iOS lets the app read the
  /// folder only for a moment, so `Phone.swift` copies it, with all that
  /// lies in it, to where picked files go; the copy is walked as a folder
  /// is on the other systems ([filesUnder]), and cleared away after the
  /// send. `null` when nothing was chosen.
  @override
  Future<List<PickedFile>?> chooseFolderToSend(Strings s) async {
    final picked = await _ask('pickFolder', null, s);
    final path = picked['path'];
    final failed = picked['failed'];
    if (failed is int && failed > 0) {
      // A folder with a part missing is not sent as if it were whole.
      await _sayNotRead(s.folderNotRead, s.folderNotReadText, s);
      return null;
    }
    if (path is! String) return null;
    return [
      for (final file in filesUnder(Directory(path)))
        PickedFile(file.file, temporary: true, folder: file.folder),
    ];
  }

  /// An iPhone or iPad cannot come back to a folder: it is no source.
  @override
  Future<String?> chooseFolderToSync(Strings s) async => null;

  @override
  bool get sendsMedia => true;

  /// The system lets no app see which files there are.
  @override
  bool get listsRecent => false;

  @override
  Future<RecentFound> recentFiles(String received) async =>
      const RecentFound([]);

  /// The Files app's picker.
  /// Nothing is dragged onto a phone's app.
  @override
  FileDrops? get drops => null;

  @override
  Future<List<PickedFile>> chooseFiles(Strings s) => _pick('files', s);

  /// The photo library's picker, for photos and videos.
  @override
  Future<List<PickedFile>> chooseMediaToSend(Strings s) => _pick('photos', s);

  /// Lets iOS show its picker for [from] (`files` or `photos`), and gives
  /// what was picked, each as a copy of its own.
  Future<List<PickedFile>> _pick(String from, Strings s) async {
    final picked = await _ask('pickFiles', {'from': from}, s);
    final paths = picked['paths'];
    final failed = picked['failed'];
    if (failed is int && failed > 0) {
      await _sayNotRead(s.notRead(failed), s.notReadText, s);
    }
    return [
      if (paths is List)
        for (final path in paths.whereType<String>())
          PickedFile(File(path), temporary: true),
    ];
  }

  /// Lets iOS show a picker ([method]) and waits for what it answers,
  /// with the page that says copies are being made while iOS says so.
  /// Empty when iOS answers nothing, or not what was agreed.
  Future<Map<Object?, Object?>> _ask(
    String method,
    Map<String, Object?>? arguments,
    Strings s,
  ) async {
    _picking = s;
    Object? answer;
    try {
      answer = await phoneChannel.invokeMethod<Object?>(method, arguments);
    } on PlatformException {
      answer = null;
    } on MissingPluginException {
      answer = null;
    } finally {
      _picking = null;
      _closePreparing();
    }
    return answer is Map ? answer : const <Object?, Object?>{};
  }

  /// Says that picked items could not be handed over ([title], and [text]
  /// under it), and waits until that was read. Without it they would be
  /// left out of the send in silence: a photo that is only in iCloud
  /// can't be fetched on a Wi-Fi without internet, which is where this
  /// app is at home.
  Future<void> _sayNotRead(String title, String text, Strings s) async {
    final context = navigator.currentContext;
    if (context == null || !context.mounted) return;
    await showPanel<void>(
      context,
      builder: (context) => Panel(
        title: title,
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
          text,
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
    final route = _preparing = preparingRoute(
      state.context,
      s,
      onCancel: _cancelPick,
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
  Future<bool> revealFile(String path) => revealWith(this, path);

  /// The folder opens in the Files app; a file is opened from there.
  @override
  bool get revealsFiles => true;

  @override
  bool get opensFiles => false;

  /// Not asked yet: a film has the sign of its kind here.
  @override
  Future<Uint8List?> smallPicture(String path, int side) async => null;

  @override
  Future<bool> openFile(String path) async => false;

  /// Safari, or the browser the person chose.
  @override
  Future<bool> openAddress(String address) =>
      openAddressWith(phoneChannel, address);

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
  Future<void> showText({
    required String from,
    required String text,
    required Strings s,
    required Future<bool> Function() copy,
    required Future<String?> Function() save,
    required Future<void> gone,
  }) async {
    if (!_inApp.ready) return;
    return _inApp.showText(
      from: from,
      text: text,
      s: s,
      copy: copy,
      save: save,
      gone: gone,
    );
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
  Future<void> setAppearance(Appearance appearance) async {}

  @override
  Future<void> setBackground(bool on, Strings s) async {}

  @override
  Future<void> keepAwake(bool on) async => awake?.call(on);

  @override
  Future<void> keepSharing(bool on, Strings s) async => sharing?.call(on);

  @override
  bool get sharesText => true;

  @override
  Future<void> shareText(String text) => handText(text);
}
