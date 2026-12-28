import 'file_drops.dart';
export 'file_drops.dart' show FileDrops, pickedFromPaths;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:screensync_protocol/protocol.dart';

import 'content_file.dart';
import 'file_names.dart';
import 'in_app.dart';
import 'recent_files.dart';
import 'recent_system.dart';
import 'l10n.dart';
import 'settings.dart';

/// A file the user picked to send. A [temporary] one is a copy made only for
/// sending and is deleted afterwards.
class PickedFile {
  const PickedFile(
    this.file, {
    this.temporary = false,
    this.folder,
    this.modified,
  });

  /// When what was picked was last changed, as the chooser said it of the
  /// thing itself. Without it the review asks the file, unless it is a
  /// [temporary] copy: a copy was changed when it was made, which says
  /// nothing about what it was made from.
  final DateTime? modified;

  final File file;
  final bool temporary;

  /// The folder the file lies in, when it was picked with a folder: from
  /// that folder's own name down, its parts joined with `/` (`Trip/day
  /// 1`). The other device saves the file in the same folder.
  final String? folder;
}

/// What another app handed to this one to be sent, through the system's
/// way of sharing: files, each as a file the user could have picked
/// ([PickedFile]), or a [text] (a link is one), never both.
class Shared {
  const Shared.files(this.files) : text = null, emptyFolder = false;
  const Shared.text(String this.text) : files = const [], emptyFolder = false;

  /// A folder with nothing in it that can be sent: that is said.
  const Shared.emptyFolder()
    : text = null,
      files = const [],
      emptyFolder = true;

  /// Files and folders from another program on a computer, by their
  /// [paths]: a folder as its files. `null` when there are none.
  static Shared? fromPaths(List<String> paths) {
    if (paths.isEmpty) return null;
    final files = pickedFromPaths(paths);
    return files.isEmpty ? const Shared.emptyFolder() : Shared.files(files);
  }

  final List<PickedFile> files;
  final String? text;
  final bool emptyFolder;
}

/// The files of [folder] and of every folder inside it, each with the
/// folder it lies in ([PickedFile.folder]), sorted by where they lie.
///
/// Left out: what is hidden (a name that starts with a dot, and all that
/// lies in such a folder), since no device saves hidden files; links; and
/// what cannot be read. A folder with no file in it is not sent: only
/// files travel.
List<PickedFile> filesUnder(Directory folder) {
  // The last part of a path, whichever way its separators lean.
  String last(String path) {
    final slash = path.lastIndexOf('/');
    final backslash = path.lastIndexOf(r'\');
    return path.substring((slash > backslash ? slash : backslash) + 1);
  }

  var path = folder.absolute.path;
  while (path.length > 1 && (path.endsWith('/') || path.endsWith(r'\'))) {
    path = path.substring(0, path.length - 1);
  }
  final top = last(path);
  if (top.isEmpty || top.startsWith('.')) return const [];
  final found = <PickedFile>[];
  void walk(Directory dir, String under) {
    final List<FileSystemEntity> entries;
    try {
      entries = dir.listSync(followLinks: false);
    } on FileSystemException {
      return;
    }
    entries.sort((a, b) => a.path.compareTo(b.path));
    for (final entry in entries) {
      final name = last(entry.path);
      if (name.isEmpty || name.startsWith('.')) continue;
      if (entry is File) {
        found.add(PickedFile(entry, folder: under));
      } else if (entry is Directory) {
        walk(entry, '$under/$name');
      }
    }
  }

  walk(Directory(path), top);
  return found;
}

/// The folder that [files] are the files of, when they were picked as
/// one folder that the app can come back to: every file lies where its
/// [PickedFile.folder] says, under one and the same folder, and none is
/// a copy made for the send. `null` otherwise. It does not say that the
/// list holds all of that folder.
String? wholeFolderOf(List<PickedFile> files) {
  String? up(String path) {
    final slash = path.lastIndexOf('/');
    final backslash = path.lastIndexOf(r'\');
    final at = slash > backslash ? slash : backslash;
    return at <= 0 ? null : path.substring(0, at);
  }

  String last(String path) {
    final slash = path.lastIndexOf('/');
    final backslash = path.lastIndexOf(r'\');
    return path.substring((slash > backslash ? slash : backslash) + 1);
  }

  String? root;
  for (final picked in files) {
    final folder = picked.folder;
    // A copy lies nowhere the app could come back to. A phone's file
    // that is read through the folder the user picked does: it has its
    // real path, though the app cannot read it by that.
    final file = picked.file;
    final there = file is ContentFile && file.address == null;
    if (folder == null || (picked.temporary && !there)) return null;
    final parts = folder.split('/');
    String? dir = up(picked.file.path);
    for (var i = parts.length - 1; i > 0 && dir != null; i--) {
      if (last(dir) != parts[i]) return null;
      dir = up(dir);
    }
    if (dir == null || last(dir) != parts.first) return null;
    if (root != null && root != dir) return null;
    root = dir;
  }
  return root;
}

/// Files another device wants to send: who, how many, how big.
class Incoming {
  const Incoming({
    required this.from,
    required this.count,
    required this.bytes,
    required this.folder,
    this.files = const [],
    this.checked = false,
    this.skipped = 0,
    this.skippedBytes = 0,
    this.copies = 0,
    this.copyBytes = 0,
  });

  /// The sender checked for duplicates first. Its folders then go into
  /// the folders of those names that are here, and the numbers below
  /// say what it found; without a check they are all nothing.
  final bool checked;

  /// How many files the sender leaves out because they are here
  /// already, and their size.
  final int skipped;
  final int skippedBytes;

  /// How many of the [count] files are copies its user asked for of
  /// files that are here (each marked in [files], `OfferFile.copy`), and
  /// their size: they are saved under numbered names.
  final int copies;
  final int copyBytes;

  /// The files that are not here yet, or are here in another version,
  /// and their size: "Save 3 new files and 5 copies?".
  int get newCount => count - copies;
  int get newBytes => bytes - copyBytes;

  /// The files, when the sender listed them: for a question that has
  /// room to show them.
  final List<OfferFile> files;

  /// The name of the device that wants to send.
  final String from;
  final int count;
  final int bytes;

  /// The path of the folder the files would be saved to.
  final String folder;

  /// The whole question in one sentence, as a notification says it:
  /// "Pixel 8 wants to send 3 files (4.2 MB)".
  String sentence(Strings s) => s.ask(from, count, bytes);
}

/// What the app needs from the system it runs on.
abstract class Shell {
  /// The system's own name for this device, e.g. "Jordan's MacBook Pro".
  Future<String> deviceName();

  /// Shows the folder chooser, starting at [current]; `null` when cancelled.
  /// Like every call that shows words, it gets the language to show, [s].
  Future<String?> chooseFolder(String current, Strings s);

  /// Lets the user pick the files to send, any number of them; empty when
  /// cancelled.
  Future<List<PickedFile>> chooseFiles(Strings s);

  /// The files that are dragged onto the window from another program;
  /// `null` where there is no such thing (a phone, a tablet).
  FileDrops? get drops;

  /// Whether a folder can be chosen to send here ([chooseFolderToSend]):
  /// home then has the card **Folder**. Not on an iPhone or iPad.
  bool get sendsFolders;

  /// The files of a folder the user chooses to send, each with the folder
  /// it lies in ([filesUnder]); `null` when nothing was chosen, empty when
  /// the folder holds nothing that can be sent.
  Future<List<PickedFile>?> chooseFolderToSend(Strings s);

  /// Lets the user choose the folder an auto-sync rule copies from, and
  /// gives its path: one the app can come back to by itself. `null` when
  /// nothing was chosen, or where no folder can be a source (an iPhone,
  /// an iPad).
  Future<String?> chooseFolderToSync(Strings s);

  /// Whether photos and videos can be chosen by themselves here
  /// ([chooseMediaToSend]): home then has the card **Media**. A phone
  /// and a tablet have a chooser of their own for it. A computer has
  /// none: its dialog of files shows photos and videos as well, and a
  /// second card that opens the same dialog adds nothing.
  bool get sendsMedia;

  /// Lets the user pick photos and videos to send, any number of them;
  /// empty when cancelled.
  Future<List<PickedFile>> chooseMediaToSend(Strings s);

  /// Whether the app can see for itself which files came to this device
  /// or were changed on it last ([recentFiles]): home then has the card
  /// **Recent files**. An iPhone or iPad lets no app list files.
  bool get listsRecent;

  /// Those files, the newest first, whatever kind they are. [received] is
  /// the folder for received files, which a computer looks into besides
  /// the user's own. Throws when they cannot be listed at all.
  Future<RecentFound> recentFiles(String received);

  /// Opens [folder] in Finder with [names] selected; with no names, just
  /// opens the folder.
  Future<void> showInFinder(String folder, List<String> names);

  /// Whether [showInFinder] shows anything on this system. Where it does
  /// not (an Android phone), a page writes the folder out instead of
  /// offering a button that does nothing.
  bool get revealsFiles;

  /// Shows the file at [path] in its folder, in the system's own file
  /// manager: what **Show in folder** of a record does. `false` when
  /// nothing could be shown; never throws. Apart from [showInFinder],
  /// which is also what files that arrive are shown with, and does
  /// nothing on an Android phone.
  Future<bool> revealFile(String path);

  /// A small picture of the file at [path] as this system makes one, of a
  /// film or a document: the bytes of a picture file, at most [side] wide
  /// and high. `null` where it makes none; never throws.
  Future<Uint8List?> smallPicture(String path, int side);

  /// Whether this system opens a file with its own viewer ([openFile]).
  bool get opensFiles;

  /// Opens the file at [path] with whatever this system opens such a file
  /// with. `false` when it could not be started; never throws.
  Future<bool> openFile(String path);

  /// Opens the web page at [address] in the browser this system has.
  /// `false` when it could not be started; never throws.
  Future<bool> openAddress(String address);

  /// Asks the user whether to save the files of [request]. `true` is Save;
  /// `false` is Decline, or the question was closed with [closeAsk].
  Future<bool> ask(Incoming request, Strings s);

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

  /// Shows a [text] that arrived from the device named [from], with the
  /// buttons Copy, Save as file and Close, until it is closed; completes
  /// then. Copy calls [copy] (whether the text is on the clipboard now)
  /// and Save as file [save] (the name of the file that was written,
  /// `null` when it could not be); the page stays and says how it went.
  /// A text that comes while another one is open is shown over it, at
  /// once. When [gone] completes, the text goes as if it had been closed.
  Future<void> showText({
    required String from,
    required String text,
    required Strings s,
    required Future<bool> Function() copy,
    required Future<String?> Function() save,
    required Future<void> gone,
  });

  /// Puts [text] on the clipboard.
  Future<void> copyText(String text);

  /// Puts the menu bar menu into the language [s]; nothing on a device
  /// without one.
  Future<void> setMenu(Strings s);

  /// Gives the frame of the window, which the system draws, the look the
  /// user chose: on a Mac its title bar, its menus and its dialogs. Nothing
  /// where Flutter draws all there is, or where it is not built.
  Future<void> setAppearance(Appearance appearance);

  /// On a phone: keeps the app receiving while it is not on screen ([on]),
  /// or stops doing so; [s] is the language of what the system shows about
  /// it. Nothing on a computer, which receives all the time anyway.
  Future<void> setBackground(bool on, Strings s);

  /// On a phone: keeps the screen on ([on]) while **Add another device** is
  /// open, or lets it go to sleep again. An iPhone or iPad that locks
  /// stops listening, and the new device would find nobody adding.
  /// Nothing on a computer.
  Future<void> keepAwake(bool on);

  /// Files are shared by link now ([on]), or not any more. An Android
  /// phone keeps the app running meanwhile, also when it does not receive
  /// while it is closed, and says so in its notification in the language
  /// [s]: the user leaves the app to send the link. Nothing elsewhere.
  Future<void> keepSharing(bool on, Strings s);

  /// Whether the system has a way to hand a text to another app, as a
  /// phone has ([shareText]).
  bool get sharesText;

  /// Lets the user choose an app, and hands [text] to it. Never throws.
  Future<void> shareText(String text);

  /// Called when another app hands something over to be sent while this
  /// one runs; [takeShared] then gives it. Never called where the system
  /// has no such way, or where it is not built (an iPhone and an iPad).
  abstract void Function()? onShared;

  /// What another app handed over to be sent and was not taken yet: also
  /// what the app was started with. Each is given once; `null` when
  /// there is nothing. What has no path of its own is copied first, so
  /// this may take a while.
  Future<Shared?> takeShared(Strings s);

  /// Called when the menu bar's "Show folder" is chosen.
  set onShowFolder(void Function()? handler);

  /// Called when the app menu's "Settings…" is chosen, as ⌘, chooses it
  /// too: only a Mac has that menu. The window that shows Settings sets it,
  /// and reads it back so as to clear only its own.
  abstract void Function()? onOpenSettings;

  /// Called when the app's Help is chosen in the Mac's Help menu: only a
  /// Mac has that menu. Set and cleared as [onOpenSettings] is.
  abstract void Function()? onOpenHelp;
}

/// Asks the native part behind [channel] for the small picture of the file
/// at [path] ([Shell.smallPicture]).
Future<Uint8List?> pictureFrom(
  MethodChannel channel,
  String path,
  int side,
) async {
  try {
    return await channel.invokeMethod<Uint8List>('smallPicture', {
      'path': path,
      'side': side,
    });
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
}

/// [Shell] on a Mac, through the method channel that `Shell.swift` answers.
/// The question about incoming files and a received text are pages inside
/// the app's window, which needs the app's [NavigatorState] for them.
class ChannelShell implements Shell {
  ChannelShell({
    GlobalKey<NavigatorState>? navigator,
    String? home,
    this.run = Process.run,
  }) : home = home ?? Platform.environment['HOME'] ?? '',
       _inApp = InApp(navigator ?? GlobalKey<NavigatorState>()) {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'showFolder':
          onShowFolder?.call();
        case 'openSettings':
          onOpenSettings?.call();
        case 'openHelp':
          onOpenHelp?.call();
      }
    });
  }

  static const _channel = MethodChannel('screensync/shell');

  @override
  final FileDrops drops = FileDrops.onChannel();

  /// The user's own folder, which a folder inside it is shown by
  /// ("~/Documents/File Syncer"); by default the one the system names.
  /// Empty when it is not known: folders are then shown whole.
  final String home;

  /// Starts the system's `open`, which opens a file with its own app.
  final Future<ProcessResult> Function(String program, List<String> arguments)
  run;

  /// Shows the question and a received text in the app's window.
  final InApp _inApp;

  @override
  void Function()? onShowFolder;

  /// Files and folders shared from another program ([FileDrops.onShared]).
  @override
  void Function()? get onShared => drops.onShared;

  @override
  set onShared(void Function()? handler) => drops.onShared = handler;

  @override
  Future<Shared?> takeShared(Strings s) async =>
      Shared.fromPaths(await drops.takeShared());

  /// Makes the window as large as the screen allows, or as it was before:
  /// what the user's Mac does at a double-click on a title bar
  /// ([WindowBar]).
  Future<void> zoomWindow() async {
    try {
      await _channel.invokeMethod<void>('zoomWindow');
    } on PlatformException {
      // The green button is still there.
    } on MissingPluginException {
      // The same.
    }
  }

  @override
  void Function()? onOpenSettings;

  @override
  void Function()? onOpenHelp;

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
  Future<String?> chooseFolder(String current, Strings s) =>
      _channel.invokeMethod<String>('chooseFolder', {
        'current': current,
        'prompt': s.chooseFolderPrompt,
        'message': s.chooseFolderMessage,
      });

  @override
  Future<void> setBackground(bool on, Strings s) async {}

  @override
  Future<void> keepAwake(bool on) async {}

  @override
  Future<void> keepSharing(bool on, Strings s) async {}

  @override
  bool get sharesText => false;

  @override
  Future<void> shareText(String text) async {}

  /// (Its menus get their words through [setMenu]: the menu bar icon's
  /// three lines, the app menu's Settings…, and every other item of the
  /// Mac's own menus.)
  @override
  Future<void> setAppearance(Appearance appearance) => _channel
      .invokeMethod<void>('setAppearance', {'appearance': appearance.name});

  @override
  Future<void> setMenu(Strings s) => _channel.invokeMethod<void>('setMenu', {
    'open': s.menuOpen,
    'showFolder': s.menuShowFolder,
    'settings': s.menuSettings,
    'quit': s.menuQuit,
    // The Mac's own menus, each item by what it does.
    'titles': s.macMenu,
  });

  @override
  Future<List<PickedFile>> chooseFiles(Strings s) async {
    final paths = await _channel.invokeListMethod<String>('chooseFiles', {
      'prompt': s.chooseFilesPrompt,
      'message': s.chooseFilesMessage,
    });
    // The Mac's chooser takes files and folders at once.
    return pickedFromPaths(paths ?? const []);
  }

  @override
  bool get sendsFolders => true;

  /// The Mac's folder chooser, the one that chooses the receiving folder,
  /// with the words of a send. It starts where the system last was.
  @override
  Future<List<PickedFile>?> chooseFolderToSend(Strings s) async {
    final path = await _channel.invokeMethod<String>('chooseFolder', {
      'current': '',
      'prompt': s.chooseFilesPrompt,
      'message': s.sendFolderMessage,
    });
    return path == null ? null : filesUnder(Directory(path));
  }

  /// The same chooser, with the words of auto-sync. The app is not
  /// sandboxed: a path it was given once it can read again.
  @override
  Future<String?> chooseFolderToSync(Strings s) =>
      _channel.invokeMethod<String>('chooseFolder', {
        'current': '',
        'prompt': s.chooseFolderPrompt,
        'message': s.syncFolderMessage,
      });

  @override
  bool get sendsMedia => false;

  /// A Mac has no chooser of photos and videos by themselves.
  @override
  Future<List<PickedFile>> chooseMediaToSend(Strings s) async => const [];

  @override
  bool get listsRecent => true;

  @override
  Future<RecentFound> recentFiles(String received) =>
      recentInFolders(macRecentFolders(home, received: received));

  @override
  Future<void> showInFinder(String folder, List<String> names) => _channel
      .invokeMethod<void>('showInFinder', {'folder': folder, 'names': names});

  @override
  Future<bool> revealFile(String path) => revealWith(this, path);

  @override
  bool get revealsFiles => true;

  @override
  Future<Uint8List?> smallPicture(String path, int side) =>
      pictureFrom(_channel, path, side);

  @override
  bool get opensFiles => true;

  /// As a double click in Finder does: `open` hands the file to the app
  /// the system has for it.
  @override
  Future<bool> openFile(String path) async {
    try {
      return (await run('/usr/bin/open', [path])).exitCode == 0;
    } on Object {
      return false;
    }
  }

  /// `open` hands a web address to the browser the Mac has.
  @override
  Future<bool> openAddress(String address) async {
    try {
      return (await run('/usr/bin/open', [address])).exitCode == 0;
    } on Object {
      return false;
    }
  }

  /// Brings the app's window to the front, as the menu bar's "Open File
  /// Syncer" does: a question or a text that arrived is shown in it.
  Future<void> _showWindow() async {
    try {
      await _channel.invokeMethod<void>('showWindow');
    } on PlatformException {
      // The page is in the window all the same.
    } on MissingPluginException {
      // The same.
    }
  }

  /// The question is a page inside the window (the owner's decision of
  /// 2026-12-14), which is brought forward for it.
  @override
  Future<bool> ask(Incoming request, Strings s) async {
    if (!_inApp.ready) return false;
    await _showWindow();
    return _inApp.ask(
      request,
      s,
      folder: home.isEmpty
          ? request.folder
          : shortFolder(request.folder, home, windows: false),
    );
  }

  /// A received text is a page inside the window too.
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
    await _showWindow();
    return _inApp.showText(
      from: from,
      text: text,
      s: s,
      copy: copy,
      save: save,
      gone: gone,
    );
  }

  @override
  Future<void> copyText(String text) =>
      _channel.invokeMethod<void>('copyText', {'text': text});

  @override
  Future<void> closeAsk() async => _inApp.answer(false);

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

/// [Shell.revealFile] on a system whose [Shell.showInFinder] selects a
/// file in its folder: the folder of [path], with the file selected.
Future<bool> revealWith(Shell shell, String path) async {
  final at = path.lastIndexOf(RegExp(r'[/\\]'));
  if (at < 0) return false;
  try {
    await shell.showInFinder(path.substring(0, at), [path.substring(at + 1)]);
    return true;
  } on Object {
    return false;
  }
}
