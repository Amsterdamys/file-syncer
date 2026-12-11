import 'dart:io';

import 'package:flutter/services.dart';

import 'package:screensync_protocol/protocol.dart';

import 'computer.dart';
import 'l10n.dart';
import 'transfer_parts.dart';

/// A file the user picked to send. A [temporary] one is a copy made only for
/// sending and is deleted afterwards.
class PickedFile {
  const PickedFile(this.file, {this.temporary = false});

  final File file;
  final bool temporary;
}

/// What the user did with a text that was shown to them.
enum TextAction {
  /// Put it on the clipboard.
  copy,

  /// Save it as a file in the receiving folder.
  save,

  /// Neither.
  close,
}

/// Files another device wants to send: who, how many, how big.
class Incoming {
  const Incoming({
    required this.from,
    required this.count,
    required this.bytes,
    required this.folder,
    this.files = const [],
  });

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

  /// Opens [folder] in Finder with [names] selected; with no names, just
  /// opens the folder.
  Future<void> showInFinder(String folder, List<String> names);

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
  /// buttons Copy, Save as file and Close; completes with the one clicked,
  /// which also closes the window.
  Future<TextAction> showText({
    required String from,
    required String text,
    required Strings s,
  });

  /// Puts [text] on the clipboard.
  Future<void> copyText(String text);

  /// Puts the menu bar menu into the language [s]; nothing on a device
  /// without one.
  Future<void> setMenu(Strings s);

  /// On a phone: keeps the app receiving while it is not on screen ([on]),
  /// or stops doing so; [s] is the language of what the system shows about
  /// it. Nothing on a computer, which receives all the time anyway.
  Future<void> setBackground(bool on, Strings s);

  /// On a phone: keeps the screen on ([on]) while **Add a device** is
  /// open, or lets it go to sleep again. An iPhone or iPad that locks
  /// stops listening, and the new device would find nobody adding.
  /// Nothing on a computer.
  Future<void> keepAwake(bool on);

  /// Called when the menu bar's "Show folder" is chosen.
  set onShowFolder(void Function()? handler);

  /// Called when the app menu's "Settings…" is chosen, as ⌘, chooses it
  /// too: only a Mac has that menu. The window that shows Settings sets it,
  /// and reads it back so as to clear only its own.
  abstract void Function()? onOpenSettings;
}

/// [Shell] on a Mac, through the method channel that `Shell.swift` answers.
class ChannelShell implements Shell {
  ChannelShell({String? home})
    : home = home ?? Platform.environment['HOME'] ?? '' {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'showFolder':
          onShowFolder?.call();
        case 'openSettings':
          onOpenSettings?.call();
      }
    });
  }

  static const _channel = MethodChannel('screensync/shell');

  /// The user's own folder, which a folder inside it is shown by
  /// ("~/Documents/File Syncer"); by default the one the system names.
  /// Empty when it is not known: folders are then shown whole.
  final String home;

  /// How many files the question lists by name; the others it counts.
  static const _listed = 4;

  @override
  void Function()? onShowFolder;

  @override
  void Function()? onOpenSettings;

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

  /// The menu bar icon's three lines, and the app menu's Settings…; the
  /// rest of the app menu stays in English.
  @override
  Future<void> setMenu(Strings s) => _channel.invokeMethod<void>('setMenu', {
    'open': s.menuOpen,
    'showFolder': s.menuShowFolder,
    'settings': s.menuSettings,
    'quit': s.menuQuit,
  });

  @override
  Future<List<PickedFile>> chooseFiles(Strings s) async {
    final paths = await _channel.invokeListMethod<String>('chooseFiles', {
      'prompt': s.chooseFilesPrompt,
      'message': s.chooseFilesMessage,
    });
    return [
      for (final path in paths ?? const <String>[]) PickedFile(File(path)),
    ];
  }

  @override
  Future<void> showInFinder(String folder, List<String> names) => _channel
      .invokeMethod<void>('showInFinder', {'folder': folder, 'names': names});

  /// The panel says who sends, the files the sender listed (the first
  /// four by name, size and kind, the rest as "and 2 more"; none when it
  /// listed none) and the folder they go to.
  @override
  Future<bool> ask(Incoming request, Strings s) async {
    final files = request.files;
    return await _channel.invokeMethod<bool>('ask', {
          'title': s.askTitle,
          'meta': s.batchMeta(request.count, request.bytes, perDevice: false),
          'fromTitle': s.fromHeading,
          'from': request.from,
          'filesTitle': s.filesHeading,
          'files': [
            for (final file in files.take(_listed))
              {
                'name': file.name,
                'size': s.size(file.bytes),
                'kind': fileKind(file.name).name,
              },
          ],
          'more': files.length > _listed
              ? s.moreFiles(files.length - _listed)
              : '',
          'saveToTitle': s.saveToHeading,
          'folder': home.isEmpty
              ? request.folder
              : shortFolder(request.folder, home, windows: false),
          'save': s.save,
          'decline': s.decline,
        }) ??
        false;
  }

  @override
  Future<TextAction> showText({
    required String from,
    required String text,
    required Strings s,
  }) async {
    final clicked = await _channel.invokeMethod<String>('showText', {
      'title': s.textTitle(from),
      'text': text,
      'copy': s.copy,
      'save': s.saveAsFile,
      'close': s.close,
    });
    return TextAction.values.asNameMap()[clicked] ?? TextAction.close;
  }

  @override
  Future<void> copyText(String text) =>
      _channel.invokeMethod<void>('copyText', {'text': text});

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
