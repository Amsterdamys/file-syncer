import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'shell.dart';
import 'text.dart';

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
  PhoneShell(this.navigator);

  /// The app's navigator, to put dialogs on whatever screen is showing.
  final GlobalKey<NavigatorState> navigator;

  /// The route of the question that is open now, if any.
  Route<bool>? _ask;

  @override
  void Function()? onShowFolder;

  @override
  Future<String> deviceName() => phoneDeviceName();

  @override
  Future<String?> chooseFolder(String current) async => null;

  @override
  Future<void> showInFinder(String folder, List<String> names) async {}

  @override
  Future<bool> allowNotifications() async => true;

  /// The app is on screen whenever it receives: its status line says what
  /// arrived, so there is no notification. The files are handed to the
  /// phone's index, so the gallery and the file apps show them at once.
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
    return true;
  }

  @override
  Future<void> copyText(String text) =>
      Clipboard.setData(ClipboardData(text: text));

  @override
  Future<List<PickedFile>> chooseFiles() async {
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
  Future<bool> ask(String question) async {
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
            TextButton(
              onPressed: () => _answer(false),
              child: const Text('Decline'),
            ),
            FilledButton(
              onPressed: () => _answer(true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final save = await state.push(route);
    if (identical(_ask, route)) _ask = null;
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
  }) async {
    final state = navigator.currentState;
    if (state == null) return TextAction.close;
    final clicked = await showDialog<TextAction>(
      context: state.context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(textTitle(from)),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(child: SelectableText(text)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(TextAction.close),
            child: const Text('Close'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(TextAction.save),
            child: const Text('Save as file'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(TextAction.copy),
            child: const Text('Copy'),
          ),
        ],
      ),
    );
    return clicked ?? TextAction.close;
  }
}
