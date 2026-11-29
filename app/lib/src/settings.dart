import 'dart:convert';
import 'dart:io';

/// What the user can set in the window.
class Settings {
  const Settings({
    required this.folder,
    this.askFirst = false,
    this.startAtLogin = true,
    this.showOnReceive = false,
  });

  /// Where screenshots are saved.
  final String folder;

  /// Ask before saving (`true`), or save automatically.
  final bool askFirst;

  final bool startAtLogin;

  /// After a Sync, open the folder in Finder with the new files selected
  /// (`true`), or only show the notification.
  final bool showOnReceive;

  Settings copyWith({
    String? folder,
    bool? askFirst,
    bool? startAtLogin,
    bool? showOnReceive,
  }) => Settings(
    folder: folder ?? this.folder,
    askFirst: askFirst ?? this.askFirst,
    startAtLogin: startAtLogin ?? this.startAtLogin,
    showOnReceive: showOnReceive ?? this.showOnReceive,
  );
}

/// Keeps [Settings] in a small JSON file.
class SettingsStore {
  SettingsStore(this.file, {required this.defaultFolder});

  final File file;
  final String defaultFolder;

  /// A missing or unreadable file gives the defaults; so does each value
  /// that is missing or of the wrong kind.
  Future<Settings> load() async {
    Object? json;
    try {
      json = jsonDecode(await file.readAsString());
    } on FileSystemException {
      json = null;
    } on FormatException {
      json = null;
    }
    final map = json is Map<String, dynamic> ? json : const <String, dynamic>{};
    final folder = map['folder'];
    final askFirst = map['askFirst'];
    final startAtLogin = map['startAtLogin'];
    final showOnReceive = map['showOnReceive'];
    return Settings(
      folder: folder is String && folder.isNotEmpty ? folder : defaultFolder,
      askFirst: askFirst is bool ? askFirst : false,
      startAtLogin: startAtLogin is bool ? startAtLogin : true,
      showOnReceive: showOnReceive is bool ? showOnReceive : false,
    );
  }

  Future<void> save(Settings s) async {
    await file.parent.create(recursive: true);
    await file.writeAsString(
      jsonEncode({
        'folder': s.folder,
        'askFirst': s.askFirst,
        'startAtLogin': s.startAtLogin,
        'showOnReceive': s.showOnReceive,
      }),
      flush: true,
    );
  }
}
