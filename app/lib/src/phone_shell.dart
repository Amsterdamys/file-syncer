import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design.dart';
import 'in_app.dart';
import 'recent_files.dart';
import 'l10n.dart';
import 'settings.dart';
import 'sheets.dart';
import 'shell.dart';
import 'symbols.dart';

/// The channel that `MainActivity.kt` answers.
const MethodChannel phoneChannel = MethodChannel('screensync/phone');

/// Lets the user choose an app in the phone's own share sheet, and hands
/// [text] to it.
Future<void> handText(String text) async {
  try {
    await phoneChannel.invokeMethod<void>('shareText', {'text': text});
  } on PlatformException {
    // Nothing to do about it here: it can be copied.
  } on MissingPluginException {
    // The same.
  }
}

/// How long copies of what another app shared are made before the page
/// that says so comes up: a photo is copied sooner, and a page that came
/// and went at once would only flicker.
const Duration kPreparingAfter = Duration(milliseconds: 400);

/// How many characters of a text its notification shows at most.
const int kNoticeTextLength = 300;

/// What a notification shows of a [text] that arrived: all of a short
/// one, the beginning of a long one. It is cut between whole signs, so
/// that a sign made of several parts (a flag, a family) is never halved.
String noticeText(String text) {
  final whole = text.trim();
  final start = whole.characters.take(kNoticeTextLength).string;
  if (start.length == whole.length) return whole;
  return '${start.trimRight()}…';
}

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
    this.awake,
    this.busy,
    this.storage = '/storage/',
  }) : _onScreen = onScreen ?? _resumed,
       _allowNotices = allowNotices ?? _yes,
       _inApp = InApp(navigator) {
    phoneChannel.setMethodCallHandler((call) async {
      switch (call.method) {
        // A button of the question's notification was tapped.
        case 'answer':
          _inApp.answer(call.arguments == true);
        // Copy of a text's notification was tapped: the text is copied
        // and its page, which nobody is looking at, closes. The app is
        // not brought to the screen.
        case 'copyTapped':
          await _inApp.copyAndClose();
        // Android did not replace the app with the update it was handed.
        case 'updateEnded':
          onUpdateEnded?.call(aborted: call.arguments == true);
        // Another app handed something over to be sent: the app takes
        // it ([takeShared]).
        case 'shared':
          onShared?.call();
      }
    });
  }

  /// Hears how Android ended an update without replacing the app: the
  /// user said no to Android's own question ([aborted]), or it could not
  /// be installed.
  void Function({required bool aborted})? onUpdateEnded;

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
  /// these two buttons; one with [copy] has that button. With [hidden],
  /// [text] is somebody's words: the phone's own part shows [hidden] in
  /// their place while the phone is locked or its screen is off.
  bool _notice(
    String id,
    String title,
    String text, {
    String? save,
    String? decline,
    String? copy,
    String? hidden,
  }) {
    if (_onScreen()) return false;
    _tell('notice', {
      'id': id,
      'title': title,
      'text': text,
      'save': ?save,
      'decline': ?decline,
      'copy': ?copy,
      'hidden': ?hidden,
    });
    return true;
  }

  void _cancelNotice(String id) => _tell('cancelNotice', {'id': id});

  /// The app's navigator, to put dialogs on whatever screen is showing.
  final GlobalKey<NavigatorState> navigator;

  /// The question and a received text, as sheets inside the app.
  final InApp _inApp;

  @override
  void Function()? onShowFolder;

  @override
  void Function()? onShared;

  /// Hears `true` when copies of what another app shared take long
  /// enough for their page to come up, and `false` when that is over: a
  /// long video takes longer than the screen stays on by itself.
  final void Function(bool on)? busy;

  /// Where the files lie that any app of the phone may hand over by their
  /// path: its shared storage. A path that another app names and that
  /// leads anywhere else (into this app's own files, say) is never read:
  /// what was shared is then copied through the app that shared it.
  final String storage;

  /// The taking of a share that is under way, or the last one: the next
  /// waits for it.
  Future<void>? _taking;

  /// What `MainActivity.kt` holds of the last share, taken once
  /// (`takeShare`): `items`, each as `pickFiles` describes a document;
  /// `unreadable`, how many more it would not take at all; and `text`.
  /// Files are sent from where they are when the phone can read them
  /// there, else copied at once, while the other app still lets them be
  /// read; a text counts only when no file came with it. What cannot be
  /// read is left out and said. One share is taken at a time.
  @override
  Future<Shared?> takeShared(Strings s) {
    final before = _taking;
    final taken = before == null
        ? _takeShared(s)
        : before.then((_) => _takeShared(s));
    _taking = taken.then<void>((_) {}, onError: (Object _) {});
    return taken;
  }

  Future<Shared?> _takeShared(Strings s) async {
    final Map<Object?, Object?>? share;
    try {
      share = await phoneChannel.invokeMapMethod<Object?, Object?>('takeShare');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
    if (share == null) return null;
    final listed = share['items'];
    final items = [
      if (listed is List)
        for (final item in listed)
          if (item is Map) item,
    ];
    final refused = share['unreadable'];
    var failed = refused is int && refused > 0 ? refused : 0;
    if (items.isEmpty && failed == 0) {
      final text = share['text'];
      return text is String && text.trim().isNotEmpty
          ? Shared.text(text)
          : null;
    }
    final files = <PickedFile>[];
    var cancelled = false;
    Timer? late;
    Route<void>? page;
    void cancel() {
      cancelled = true;
      _tell('cancelCopy', const {});
    }

    try {
      for (final item in items) {
        if (cancelled) break;
        final file = await _fileOf(
          item,
          within: storage,
          onCopy: () => late ??= Timer(kPreparingAfter, () {
            final state = navigator.currentState;
            if (state == null || cancelled) return;
            busy?.call(true);
            state.push(
              page = preparingRoute(state.context, s, onCancel: cancel),
            );
          }),
        );
        if (file == null) {
          failed++;
        } else {
          files.add(file);
        }
      }
    } finally {
      late?.cancel();
      if (page case final route?) {
        busy?.call(false);
        if (route.isActive) navigator.currentState?.removeRoute(route);
      }
    }
    if (cancelled) {
      for (final file in files) {
        if (!file.temporary) continue;
        try {
          file.file.deleteSync();
        } on FileSystemException {
          // Already gone.
        }
      }
      return null;
    }
    if (failed > 0) {
      await _sayNotRead(s.notRead(failed), s.sharedNotReadText, s);
    }
    return files.isEmpty ? null : Shared.files(files);
  }

  /// Says that [title] ([text] under it), and waits until that was read.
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

  /// Kept, never called: a phone has no app menu.
  @override
  void Function()? onOpenSettings;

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

  @override
  Future<void> setAppearance(Appearance appearance) async {}

  /// Hears `true` while **Add another device** is open, and `false` once it is
  /// not: the app keeps the screen on in one place, with what else keeps
  /// it on.
  final void Function(bool on)? awake;

  @override
  Future<void> keepAwake(bool on) async => awake?.call(on);

  /// The phone keeps the app running for a link, and says in its permanent
  /// notification what for; it goes back to what [setBackground] said when
  /// the link is over.
  @override
  Future<void> keepSharing(bool on, Strings s) =>
      _tell('sharing', {'on': on, 'text': s.linkNotice});

  @override
  bool get sharesText => true;

  @override
  Future<void> shareText(String text) => handText(text);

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

  /// Asks the phone's own part to do something with the file at [path],
  /// and hears whether it did.
  Future<bool> _withFile(String method, String path) async {
    try {
      return await phoneChannel.invokeMethod<bool>(method, {'path': path}) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// The system's file manager, at the folder of the file, where the
  /// phone has one that can be opened so; else the record writes the
  /// place out.
  @override
  Future<bool> revealFile(String path) => _withFile('revealFile', path);

  @override
  bool get revealsFiles => true;

  @override
  Future<Uint8List?> smallPicture(String path, int side) =>
      pictureFrom(phoneChannel, path, side);

  @override
  bool get opensFiles => true;

  /// The app the phone has for such a file, or its question which one.
  @override
  Future<bool> openFile(String path) => _withFile('openFile', path);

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
      // By the phone's own part and not by Flutter's: Flutter can copy
      // only while the app has a screen, and Copy in a notification is
      // tapped when it has none. A failure is the caller's to hear.
      phoneChannel.invokeMethod<void>('copy', {'text': text});

  @override
  bool get sendsFolders => true;

  @override
  bool get sendsMedia => true;

  /// The system's folder chooser. A folder the phone cannot read by a
  /// path (one in a cloud) gives no files.
  @override
  Future<List<PickedFile>?> chooseFolderToSend(Strings s) async {
    final picked = await phoneChannel.invokeMapMethod<String, Object?>(
      'pickFolder',
      {'docId': null},
    );
    if (picked == null) return null;
    final path = pickedFolder(
      authority: picked['authority'] as String? ?? '',
      docId: picked['docId'] as String? ?? '',
    );
    return path == null ? const [] : filesUnder(Directory(path));
  }

  /// The system's folder chooser, for the folder an auto-sync rule
  /// copies from: its path, which the phone reads by itself (the app has
  /// access to all files). A folder without a path (one in a cloud) is
  /// not taken, and a sheet says so, as for the receiving folder.
  @override
  Future<String?> chooseFolderToSync(Strings s) => chooseFolder('', s);

  /// Nothing is dragged onto a phone's app.
  @override
  FileDrops? get drops => null;

  @override
  Future<List<PickedFile>> chooseFiles(Strings s) => _pick('pickFiles');

  /// The system's photo picker, for photos and videos; where the phone
  /// has none, its chooser of documents showing only those.
  @override
  Future<List<PickedFile>> chooseMediaToSend(Strings s) => _pick('pickMedia');

  @override
  bool get listsRecent => true;

  /// Out of the system's media store, which knows every file of the
  /// shared storage; [received] is among them. More than are listed are
  /// asked for, since some of them are left out.
  @override
  Future<RecentFound> recentFiles(String received) async => recentOfRows(
    await phoneChannel.invokeListMethod<Object?>('recentFiles', {
          'most': kRecentMost * 3,
        }) ??
        const [],
  );

  /// What the chooser behind [method] gave, each as a file that can be
  /// read: by its own path, or as a copy.
  Future<List<PickedFile>> _pick(String method) async {
    final List<Map<Object?, Object?>> picked;
    try {
      picked =
          await phoneChannel.invokeListMethod<Map<Object?, Object?>>(method) ??
          const [];
    } on PlatformException {
      return const [];
    }
    final files = <PickedFile>[];
    for (final document in picked) {
      final file = await _fileOf(document);
      // One that can't be read at all is left out; the others are still
      // sent.
      if (file != null) files.add(file);
    }
    return files;
  }

  /// [document], as the phone's own part describes it, as a file that
  /// can be read: by its own path, or as a copy (before one is made,
  /// [onCopy] hears of it); `null` when it cannot be read at all. With
  /// [within], its own path counts only when it lies under that folder
  /// and names no way out of it.
  Future<PickedFile?> _fileOf(
    Map<Object?, Object?> document, {
    String? within,
    void Function()? onCopy,
  }) async {
    String? field(String key) {
      final value = document[key];
      return value is String ? value : null;
    }

    final path = pickedPath(
      authority: field('authority') ?? '',
      docId: field('docId') ?? '',
      data: field('data'),
    );
    final allowed =
        path != null &&
        (within == null ||
            (path.startsWith(within) && !path.split('/').contains('..')));
    if (allowed && _readable(path)) return PickedFile(File(path));
    // No path of its own (a cloud document, say): send a copy.
    onCopy?.call();
    try {
      final copy = await phoneChannel.invokeMethod<String>('copyToCache', {
        'uri': field('uri'),
        'name': field('name') ?? 'file',
      });
      if (copy == null) return null;
      // The copy is new; the day is that of what it was made from, where
      // the phone knows it.
      final at = document['modified'];
      return PickedFile(
        File(copy),
        temporary: true,
        modified: at is int && at > 0
            ? DateTime.fromMillisecondsSinceEpoch(at)
            : null,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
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
    if (!_inApp.ready) return false;
    // It stays until it is answered: by a button here, by one of the
    // notification, or by the sender giving up.
    final asked = _inApp.ask(
      request,
      s,
      folder: phoneFolderShown(request.folder),
    );
    final noticed = _notice(
      'ask',
      request.sentence(s),
      '',
      save: s.save,
      decline: s.decline,
    );
    final save = await asked;
    if (noticed) _cancelNotice('ask');
    return save;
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
    // With the beginning of the text and a Copy button, so that it can
    // be copied without leaving the app the user is working in (the
    // owner's choice, 2026-12-07). On a locked phone it says "Tap to
    // open" in place of the words: they come when the phone is unlocked.
    bool notice() => _notice(
      'text',
      s.textTitle(from),
      noticeText(text),
      copy: s.copy,
      hidden: s.tapToOpen,
    );
    _texts.add(notice);
    _noticeOf(notice);
    await _inApp.showText(
      from: from,
      text: text,
      s: s,
      copy: copy,
      save: save,
      gone: gone,
    );
    _texts.remove(notice);
    // An older text went from under the one that is announced.
    if (!identical(_noticed, notice)) return;
    // The one it lay over still waits: it is announced again.
    _noticeOf(_texts.lastOrNull);
  }

  /// What announces each text that is open, the newest last; and the one
  /// of them whose words the notification has now. It is always the
  /// newest's: its Copy copies the text on top.
  final _texts = <bool Function()>[];
  bool Function()? _noticed;

  /// Announces the text of [notice] in the place of the one before; with
  /// none, or while the user looks at the app, the notification goes.
  void _noticeOf(bool Function()? notice) {
    final before = _noticed;
    _noticed = notice != null && notice() ? notice : null;
    if (before != null && _noticed == null) _cancelNotice('text');
  }
}
