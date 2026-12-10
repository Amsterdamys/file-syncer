import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_protocol/protocol.dart' as protocol show newCode;

/// The device files are sent to: who it is, and where it last answered.
class SavedDevice {
  const SavedDevice({required this.id, required this.name, this.address});

  final String id;
  final String name;

  /// `http://host:port` the device last answered at, if it ever did.
  final Uri? address;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    if (address != null) 'address': '$address',
  };

  /// The device in [json]; `null` without a usable id and name. An address
  /// that can't be used is left out.
  static SavedDevice? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    if (id is! String || id.isEmpty || name is! String || name.isEmpty) {
      return null;
    }
    final raw = json['address'];
    final uri = raw is String ? Uri.tryParse(raw) : null;
    final usable =
        uri != null &&
        uri.scheme == 'http' &&
        uri.host.isNotEmpty &&
        uri.hasPort;
    return SavedDevice(id: id, name: name, address: usable ? uri : null);
  }
}

/// What the app remembers between starts.
class Settings {
  const Settings({
    this.id = '',
    this.name = '',
    required this.folder,
    this.askFirst = false,
    this.startAtLogin = true,
    this.showOnReceive = false,
    this.targets = const [],
    this.targetsChosen = false,
    this.language,
    this.background = true,
    this.code = '',
    this.codeChosen = true,
    this.autoUpdate = true,
    this.updateCheckedAt,
    this.updateOffered,
  });

  /// What tells this device apart from the others; made once by
  /// [SettingsStore.load] and never changed.
  final String id;

  /// What the other devices show this one as.
  final String name;

  /// Where received files are saved.
  final String folder;

  /// Ask before saving (`true`), or save automatically.
  final bool askFirst;

  final bool startAtLogin;

  /// After files arrive, open the folder in Finder or Explorer with them
  /// selected (`true`), or only show the notification (on Windows, which
  /// has none: do nothing more than the window's status line).
  final bool showOnReceive;

  /// The devices this one sends to, in the order they were chosen in;
  /// none before the first choice.
  final List<SavedDevice> targets;

  /// The first of [targets]: "the" device wherever one is asked for.
  SavedDevice? get target => targets.firstOrNull;

  /// Whether devices were chosen at some time, also when none is left
  /// of them. Only before that is a device that is found alone chosen
  /// by itself: who unticked every device wants none.
  final bool targetsChosen;

  /// The language of the interface, as a code ("en", "ru", "sr"); `null`
  /// follows the system.
  final String? language;

  /// On a phone: keep receiving while the app is not on screen.
  final bool background;

  /// The six digits this device shares with the user's other devices; only
  /// devices with the same code see each other.
  final String code;

  /// Whether the user made or typed [code]. A new device starts with a
  /// code of its own and asks.
  final bool codeChosen;

  /// Whether the app looks by itself for a newer version.
  final bool autoUpdate;

  /// When it last asked and got an answer; `null` when it never did.
  final DateTime? updateCheckedAt;

  /// The newer version the app put before the user last, by its number,
  /// and when; `null` when it never did. That version is not asked about
  /// again the same day; a newer one is.
  final (int, DateTime)? updateOffered;

  static const Object _keep = Object();

  /// This device as the others see it.
  Peer get me => Peer(id: id, name: name);

  Settings copyWith({
    String? name,
    String? folder,
    bool? askFirst,
    bool? startAtLogin,
    bool? showOnReceive,
    // The one device to send to, in place of all that were chosen.
    SavedDevice? target,
    // Every device to send to; an empty list chooses none.
    List<SavedDevice>? targets,
    // Unlike the others this can be set back to `null`.
    Object? language = _keep,
    bool? background,
    String? code,
    bool? codeChosen,
    bool? autoUpdate,
    DateTime? updateCheckedAt,
    (int, DateTime)? updateOffered,
  }) => Settings(
    id: id,
    name: name ?? this.name,
    folder: folder ?? this.folder,
    askFirst: askFirst ?? this.askFirst,
    startAtLogin: startAtLogin ?? this.startAtLogin,
    showOnReceive: showOnReceive ?? this.showOnReceive,
    targets: targets ?? (target != null ? [target] : this.targets),
    targetsChosen: targetsChosen || targets != null || target != null,
    language: identical(language, _keep) ? this.language : language as String?,
    background: background ?? this.background,
    code: code ?? this.code,
    codeChosen: codeChosen ?? this.codeChosen,
    autoUpdate: autoUpdate ?? this.autoUpdate,
    updateCheckedAt: updateCheckedAt ?? this.updateCheckedAt,
    updateOffered: updateOffered ?? this.updateOffered,
  );
}

/// Keeps [Settings] in a small JSON file.
class SettingsStore {
  SettingsStore(
    this.file, {
    required this.defaultFolder,
    required this.defaultName,
    this.newId = newDeviceId,
    this.newCode = _newCode,
    this.oldCode,
    this.defaultShowOnReceive = false,
    this.fixedFolder = false,
    this.canBackground = true,
  });

  final File file;
  final String defaultFolder;

  /// Whether a device that was never told otherwise shows what arrives in
  /// its folder. A Mac and a phone say it with a notification; a Windows
  /// PC has none, so there the folder is opened.
  final bool defaultShowOnReceive;

  /// Whether received files always go to [defaultFolder], whatever was
  /// saved: an iPhone or iPad gives the app one folder of its own, whose
  /// path is another one after every install.
  final bool fixedFolder;

  /// Whether the device can receive while the app is not on screen. One
  /// that can't (an iPhone, an iPad) never has `background` on.
  final bool canBackground;

  /// The system's own name for this device, used until the user sets one.
  final Future<String> Function() defaultName;

  /// Makes the id of a device that has none yet.
  final String Function() newId;

  /// Makes the code of a device that has none yet.
  final String Function() newCode;

  static String _newCode() => protocol.newCode();

  /// The chosen devices in a settings file: its list, each device once
  /// and what is no device left out; without a list, the one device a
  /// version from before the list wrote.
  static List<SavedDevice> _targets(Map<dynamic, dynamic> map) {
    final list = map['targets'];
    if (list is! List) {
      return [?SavedDevice.fromJson(map['target'])];
    }
    final ids = <String>{};
    return [
      for (final entry in list)
        if (SavedDevice.fromJson(entry) case final device?)
          if (ids.add(device.id)) device,
    ];
  }

  /// The code of a device that was set up before there were codes; such a
  /// device takes it without asking.
  final String? oldCode;

  /// The name of a device whose system name can't be read.
  static const String kUnnamed = 'This device';

  /// A missing or unreadable file gives the defaults; so does each value
  /// that is missing or of the wrong kind. A device without an id or a name
  /// gets them here, and they are saved at once. So is a code: the old
  /// one for a device that was already set up, else a new one that the
  /// user is then asked about.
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
    final targets = _targets(map);
    final id = map['id'];
    final name = map['name'];
    final folder = map['folder'];
    final askFirst = map['askFirst'];
    final startAtLogin = map['startAtLogin'];
    final showOnReceive = map['showOnReceive'];
    final language = map['language'];
    final background = map['background'];
    final hasId = id is String && id.isNotEmpty;
    final hasName = name is String && name.trim().isNotEmpty;
    final code = map['code'];
    final codeChosen = map['codeChosen'];
    final autoUpdate = map['autoUpdate'];
    final checkedAt = map['updateCheckedAt'];
    final offeredBuild = map['updateOfferedBuild'];
    final offeredAt = map['updateOfferedAt'];
    final offeredMoment = offeredAt is String
        ? DateTime.tryParse(offeredAt)
        : null;
    final savedCode = code is String ? cleanCode(code) : null;
    final adopted = savedCode == null && hasId ? oldCode : null;
    final settings = Settings(
      id: hasId ? id : newId(),
      name: hasName ? cleanName(name, fallback: kUnnamed) : await _systemName(),
      folder: !fixedFolder && folder is String && folder.isNotEmpty
          ? folder
          : defaultFolder,
      askFirst: askFirst is bool ? askFirst : false,
      startAtLogin: startAtLogin is bool ? startAtLogin : true,
      showOnReceive: showOnReceive is bool
          ? showOnReceive
          : defaultShowOnReceive,
      targets: targets,
      targetsChosen: targets.isNotEmpty || map['targets'] is List,
      language: language is String && language.isNotEmpty ? language : null,
      background: canBackground && (background is bool ? background : true),
      code: savedCode ?? adopted ?? newCode(),
      codeChosen: savedCode != null
          ? (codeChosen is bool ? codeChosen : true)
          : adopted != null,
      autoUpdate: autoUpdate is bool ? autoUpdate : true,
      updateCheckedAt: checkedAt is String
          ? DateTime.tryParse(checkedAt)
          : null,
      // The two belong together: one without the other says nothing.
      updateOffered: offeredBuild is int && offeredMoment != null
          ? (offeredBuild, offeredMoment)
          : null,
    );
    if (!hasId || !hasName || savedCode == null) {
      try {
        await save(settings);
      } on FileSystemException {
        // The next start tries again; this run works with what it has.
      }
    }
    return settings;
  }

  Future<String> _systemName() async {
    try {
      return cleanName(await defaultName(), fallback: kUnnamed);
    } catch (_) {
      return kUnnamed;
    }
  }

  Future<void> save(Settings s) async {
    await file.parent.create(recursive: true);
    await file.writeAsString(
      jsonEncode({
        'id': s.id,
        'name': s.name,
        'folder': s.folder,
        'askFirst': s.askFirst,
        'startAtLogin': s.startAtLogin,
        'showOnReceive': s.showOnReceive,
        // The first one also as a version from before the list reads
        // it: that version then still has its device.
        if (s.target != null) 'target': s.target!.toJson(),
        // An empty list says that every device was unticked.
        if (s.targets.isNotEmpty || s.targetsChosen)
          'targets': [for (final device in s.targets) device.toJson()],
        if (s.language != null) 'language': s.language,
        'background': s.background,
        'code': s.code,
        'codeChosen': s.codeChosen,
        'autoUpdate': s.autoUpdate,
        if (s.updateCheckedAt case final at?)
          'updateCheckedAt': at.toUtc().toIso8601String(),
        if (s.updateOffered case (final number, final at)?) ...{
          'updateOfferedBuild': number,
          'updateOfferedAt': at.toUtc().toIso8601String(),
        },
      }),
      flush: true,
    );
  }
}
