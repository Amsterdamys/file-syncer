import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'shell.dart';

/// The channel that `MainActivity.kt` answers.
const MethodChannel phoneChannel = MethodChannel('screensync/phone');

/// Where the phone saves what it receives; visible in any file manager.
const String kPhoneFolder = '/storage/emulated/0/Download/File Syncer';

/// What the phone calls itself in its own settings, e.g. "Xiaomi 11T Pro".
Future<String> phoneDeviceName() async =>
    await phoneChannel.invokeMethod<String>('deviceName') ?? '';

/// The real path of a document the user picked, so it can be sent from
/// where it is instead of being copied first; `null` when it has none.
///
/// [authority] and [docId] are the document's provider and its id there;
/// [data] is the path the system gives for it, if it gives one.
String? pickedPath({
  required String authority,
  required String docId,
  String? data,
}) {
  switch (authority) {
    case 'com.android.externalstorage.documents':
      final colon = docId.indexOf(':');
      if (colon <= 0) break;
      final volume = docId.substring(0, colon);
      final rest = docId.substring(colon + 1);
      if (rest.split('/').contains('..') || volume.contains('/')) return null;
      return volume == 'primary'
          ? '/storage/emulated/0/$rest'
          : '/storage/$volume/$rest';
    case 'com.android.providers.downloads.documents':
      if (docId.startsWith('raw:/')) return docId.substring('raw:'.length);
  }
  return data != null && data.startsWith('/') ? data : null;
}

/// [Shell] on the phone: questions and received texts are dialogs inside
/// the app, picked files come from the system's picker.
class PhoneShell implements Shell {
  PhoneShell(
    this.navigator, {
    bool Function()? onScreen,
    Future<bool> Function()? allowNotices,
  }) : _onScreen = onScreen ?? _resumed,
       _allowNotices = allowNotices ?? _yes {
    phoneChannel.setMethodCallHandler((call) async {
      // A button of the question's notification was tapped.
      if (call.method == 'answer') _answer(call.arguments == true);
    });
  }

  /// Whether the user is looking at the app right now.
  final bool Function() _onScreen;

  /// Asks the system whether the app may show notifications.
  final Future<bool> Function() _allowNotices;

  /// Whether the phone receives while the app is not on screen.
  bool _background = false;

  static bool _resumed() =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  static Future<bool> _yes() async => true;

  /// Tells the phone's own part something; a phone that can't do it is
  /// none of the caller's trouble.
  Future<void> _tell(String method, Map<String, Object?> arguments) async {
    try {
      await phoneChannel.invokeMethod<void>(method, arguments);
    } on PlatformException {
      // Nothing to do about it here.
    } on MissingPluginException {
      // The same.
    }
  }

  /// Shows a notification, but only while the user isn't looking at the
  /// app; `true` when one was shown. One with [save] and [decline] has
  /// these two buttons.
  bool _notice(
    String id,
    String title,
    String text, {
    String? save,
    String? decline,
  }) {
    if (_onScreen()) return false;
    _tell('notice', {
      'id': id,
      'title': title,
      'text': text,
      'save': ?save,
      'decline': ?decline,
    });
    return true;
  }

  void _cancelNotice(String id) => _tell('cancelNotice', {'id': id});

  /// The app's navigator, to put dialogs on whatever screen is showing.
  final GlobalKey<NavigatorState> navigator;

  /// The route of the question that is open now, if any.
  Route<bool>? _ask;

  @override
  void Function()? onShowFolder;

  @override
  Future<String> deviceName() => phoneDeviceName();

  @override
  Future<String?> chooseFolder(String current, Strings s) async => null;

  @override
  Future<void> setMenu(Strings s) async {}

  /// What the phone was last told about receiving in the background.
  Map<String, Object?>? _backgroundTold;

  @override
  Future<void> setBackground(bool on, Strings s) {
    _background = on;
    return _tell(
      'background',
      _backgroundTold = {
        'on': on,
        'text': s.listeningText,
        'listening': s.channelListening,
        'events': s.channelEvents,
      },
    );
  }

  @override
  Future<void> showInFinder(String folder, List<String> names) async {}

  /// Only a phone that receives in the background has anything to notify
  /// about.
  @override
  Future<bool> allowNotifications() async {
    if (!_background) return true;
    final allowed = await _allowNotices();
    // The permanent notification was put up before the user was asked, and
    // the system drops what it may not show yet.
    final told = _backgroundTold;
    if (allowed && _background && told != null) await _tell('background', told);
    return allowed;
  }

  /// While the app is on screen its status line says what arrived;
  /// otherwise a notification does. The files are handed to the phone's
  /// index, so the gallery and the file apps show them at once.
  @override
  Future<bool> notify({
    required String title,
    required String body,
    required String folder,
    required List<String> names,
  }) async {
    try {
      await phoneChannel.invokeMethod<void>('scanFiles', {
        'paths': [for (final name in names) '$folder/$name'],
      });
    } on PlatformException {
      // They are saved all the same; the phone finds them later by itself.
    } on MissingPluginException {
      // The same.
    }
    _notice('received', title, body);
    return true;
  }

  @override
  Future<void> copyText(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  @override
  Future<List<PickedFile>> chooseFiles(Strings s) async {
    final picked =
        await phoneChannel.invokeListMethod<Map<Object?, Object?>>(
          'pickFiles',
        ) ??
        const [];
    final files = <PickedFile>[];
    for (final document in picked) {
      String? field(String key) => document[key] as String?;
      final path = pickedPath(
        authority: field('authority') ?? '',
        docId: field('docId') ?? '',
        data: field('data'),
      );
      if (path != null && _readable(path)) {
        files.add(PickedFile(File(path)));
        continue;
      }
      // No path of its own (a cloud document, say): send a copy.
      try {
        final copy = await phoneChannel.invokeMethod<String>('copyToCache', {
          'uri': field('uri'),
          'name': field('name') ?? 'file',
        });
        if (copy != null) files.add(PickedFile(File(copy), temporary: true));
      } on PlatformException {
        // It can't be read at all; the others are still sent.
      }
    }
    return files;
  }

  static bool _readable(String path) {
    try {
      File(path).openSync().closeSync();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  @override
  Future<bool> ask(String question, Strings s) async {
    final state = navigator.currentState;
    if (state == null) return false;
    _answer(false); // one question at a time
    final route = _ask = DialogRoute<bool>(
      context: state.context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Text(question),
          actions: [
            TextButton(onPressed: () => _answer(false), child: Text(s.decline)),
            FilledButton(onPressed: () => _answer(true), child: Text(s.save)),
          ],
        ),
      ),
    );
    final noticed = _notice(
      'ask',
      question,
      '',
      save: s.save,
      decline: s.decline,
    );
    final save = await state.push(route);
    if (identical(_ask, route)) _ask = null;
    if (noticed) _cancelNotice('ask');
    return save ?? false;
  }

  void _answer(bool save) {
    final route = _ask;
    if (route == null || !route.isActive) return;
    _ask = null;
    navigator.currentState?.removeRoute(route, save);
  }

  @override
  Future<void> closeAsk() async => _answer(false);

  @override
  Future<TextAction> showText({
    required String from,
    required String text,
    required Strings s,
  }) async {
    final state = navigator.currentState;
    if (state == null) return TextAction.close;
    // Without the text itself: a notification can be read by anyone who
    // picks up the phone.
    final noticed = _notice('text', s.textTitle(from), s.tapToOpen);
    final clicked = await showDialog<TextAction>(
      context: state.context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(s.textTitle(from)),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(child: SelectableText(text)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(TextAction.close),
            child: Text(s.close),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(TextAction.save),
            child: Text(s.saveAsFile),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(TextAction.copy),
            child: Text(s.copy),
          ),
        ],
      ),
    );
    if (noticed) _cancelNotice('text');
    return clicked ?? TextAction.close;
  }
}
