import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design.dart';
import 'l10n.dart';
import 'sheets.dart';
import 'shell.dart';
import 'symbols.dart';

/// The channel that `MainActivity.kt` answers.
const MethodChannel phoneChannel = MethodChannel('screensync/phone');

/// Where the phone saves what it receives; visible in any file manager.
const String kPhoneFolder = '/storage/emulated/0/Download/File Syncer';

/// Where every folder of the phone's own storage begins.
const String _ownStorage = '/storage/emulated/0';

/// A folder as the phone's file manager shows it: one of the phone's own
/// storage without the start they all share ("Download/File Syncer"),
/// any other with its whole path.
String phoneFolderShown(String path) => path.startsWith('$_ownStorage/')
    ? path.substring(_ownStorage.length + 1)
    : path;

/// What the system's folder chooser calls the folder at [path], so that
/// it can open there; `null` for a folder it has no name for.
String? folderDocId(String path) {
  if (path == _ownStorage) return 'primary:';
  if (path.startsWith('$_ownStorage/')) {
    return 'primary:${path.substring(_ownStorage.length + 1)}';
  }
  final card = RegExp(r'^/storage/([^/]+)(?:/(.*))?$').firstMatch(path);
  if (card == null || card.group(1) == 'emulated') return null;
  return '${card.group(1)}:${card.group(2) ?? ''}';
}

/// The real path of a folder the user picked in the system's chooser, so
/// that files can be written into it; `null` when it has none (a folder
/// in a cloud). [authority] and [docId] are the folder's provider and its
/// id there.
String? pickedFolder({required String authority, required String docId}) {
  if (authority == 'com.android.providers.downloads.documents' &&
      docId == 'downloads') {
    return '$_ownStorage/Download';
  }
  final path = pickedPath(authority: authority, docId: docId);
  if (path == null) return null;
  return path.endsWith('/') ? path.substring(0, path.length - 1) : path;
}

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

/// [Shell] on the phone: questions and received texts are sheets inside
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

  /// The system's folder chooser, opened at [current]. A folder the
  /// phone cannot write to by a path is not taken, and a sheet says so.
  @override
  Future<String?> chooseFolder(String current, Strings s) async {
    final picked = await phoneChannel.invokeMapMethod<String, Object?>(
      'pickFolder',
      {'docId': folderDocId(current)},
    );
    if (picked == null) return null;
    final path = pickedFolder(
      authority: picked['authority'] as String? ?? '',
      docId: picked['docId'] as String? ?? '',
    );
    if (path != null) return path;
    final context = navigator.currentContext;
    if (context != null && context.mounted) {
      await showPanel<void>(
        context,
        builder: (context) => Panel(
          title: s.folderUnusableTitle,
          symbol: Symbol.folder,
          cancelLabel: s.close,
          actions: [
            AppButton(
              label: s.close,
              kind: AppButtonKind.primary,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
          child: Text(
            s.folderUnusableText,
            style: TextStyle(
              fontSize: 15,
              height: 1.45,
              color: Palette.of(context).muted,
            ),
          ),
        ),
      );
    }
    return null;
  }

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
  Future<bool> ask(Incoming request, Strings s) async {
    final state = navigator.currentState;
    if (state == null) return false;
    _answer(false); // one question at a time
    final route = _ask = panelRoute<bool>(
      state.context,
      // It stays until it is answered: by a button here, by one of the
      // notification, or by the sender giving up.
      dismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: Panel(
          title: s.askTitle,
          kicker: s.fromDevice(request.from),
          actions: [
            AppButton(
              label: s.save,
              kind: AppButtonKind.primary,
              symbol: Symbol.download,
              onPressed: () => _answer(true),
            ),
            AppButton(label: s.decline, onPressed: () => _answer(false)),
          ],
          child: _Offer(
            count: s.files(request.count),
            size: s.total(s.size(request.bytes)),
            folder: phoneFolderShown(request.folder),
          ),
        ),
      ),
    );
    final noticed = _notice(
      'ask',
      request.sentence(s),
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
    final clicked = await state.push(
      panelRoute<TextAction>(
        state.context,
        // Only its buttons close it; Back counts as Close.
        dismissible: false,
        builder: (context) => Panel(
          title: s.receivedTextTitle,
          kicker: s.fromDevice(from),
          actions: [
            AppButton(
              label: s.copy,
              kind: AppButtonKind.primary,
              symbol: Symbol.copy,
              onPressed: () => Navigator.of(context).pop(TextAction.copy),
            ),
            AppButton(
              label: s.saveAsFile,
              symbol: Symbol.file,
              onPressed: () => Navigator.of(context).pop(TextAction.save),
            ),
            AppButton(
              label: s.close,
              kind: AppButtonKind.quiet,
              onPressed: () => Navigator.of(context).pop(TextAction.close),
            ),
          ],
          child: _Message(text),
        ),
      ),
    );
    if (noticed) _cancelNotice('text');
    return clicked ?? TextAction.close;
  }
}

/// What is offered in a question: how many files and how big, and where
/// they would be saved.
class _Offer extends StatelessWidget {
  const _Offer({required this.count, required this.size, required this.folder});

  final String count;
  final String size;

  /// The folder, as the phone's file manager shows it.
  final String folder;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.line),
          ),
          child: Row(
            children: [
              Container(
                width: 45,
                height: 45,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.soft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SymbolIcon(Symbol.file, size: 24, color: p.ink),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      count,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                        color: p.ink,
                      ),
                    ),
                    Text(
                      size,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.4,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 11),
        Row(
          children: [
            SymbolIcon(Symbol.folder, size: 16, color: p.muted),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                folder,
                style: TextStyle(fontSize: 14, height: 1.42, color: p.muted),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A text that arrived, to read and to select from. A long one scrolls
/// inside its box, so the buttons under it stay in reach.
class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final media = MediaQuery.of(context);
    final room = media.size.height - media.viewInsets.bottom;
    return Container(
      constraints: BoxConstraints(maxHeight: (room * 0.32).clamp(96, 420)),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.horizontal(
          left: Radius.circular(4),
          right: Radius.circular(12),
        ),
        border: Border.all(color: p.line),
      ),
      child: Stack(
        children: [
          Scrollbar(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 15, 16, 15),
              child: SizedBox(
                width: double.infinity,
                child: SelectableText(
                  text,
                  style: TextStyle(fontSize: 17, height: 1.5, color: p.ink),
                ),
              ),
            ),
          ),
          // The mark down the side that sets a message apart.
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 3,
            child: ColoredBox(color: p.accent),
          ),
        ],
      ),
    );
  }
}
