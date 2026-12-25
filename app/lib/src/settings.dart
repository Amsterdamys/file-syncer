import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';

/// The device files are sent to: who it is, and where it last answered.
class SavedDevice {
  const SavedDevice({required this.id, required this.name, this.address});

  final String id;
  final String name;

  /// `https://host:port` the device last answered at, if it ever did; a
  /// version from before saved it as `http://host:port`.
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
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty &&
        uri.hasPort;
    return SavedDevice(id: id, name: name, address: usable ? uri : null);
  }
}

/// Which of the app's two looks this device shows: the one the system
/// has ([system], the default, followed at once when it changes), or one
/// that stays through the system's changes and restarts. It is this
/// device's own choice: no other device learns it.
enum Appearance {
  system,
  light,
  dark;

  /// The choice that was stored as [name]: [system] for none, and for a
  /// name this version does not know.
  static Appearance named(Object? name) =>
      values.firstWhere((value) => value.name == name, orElse: () => system);
}

/// The type a device has until its user says otherwise
/// (Settings → Setup → Device type): a [computer] is a PC, anything else
/// a phone. So is an iPad: the design has it so, and nothing is guessed
/// from a device's model or its name.
DeviceType defaultDeviceType({required bool computer}) =>
    computer ? DeviceType.pc : DeviceType.phone;

/// What the app remembers between starts.
class Settings {
  const Settings({
    this.id = '',
    this.name = '',
    required this.folder,
    this.askFirst = false,
    this.startAtLogin = true,
    this.showOnReceive = false,
    this.activityThumbnails = true,
    this.recentSquares = false,
    this.keepRunningSeen = false,
    this.targets = const [],
    this.language,
    this.background = true,
    this.key,
    this.code = '',
    this.codeChosen = true,
    this.autoUpdate = true,
    this.updateCheckedAt,
    this.updateOffered,
    this.updateTarget,
    this.appearance = Appearance.system,
    this.deviceType = DeviceType.phone,
  });

  /// What kind of device this one says it is to the user's other
  /// devices, which show it with that picture: a phone, a tablet or a
  /// PC, never [DeviceType.unknown]. Only this device changes it.
  final DeviceType deviceType;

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

  /// Activity shows a small picture of a photo in its lists (`true`,
  /// the default), or the sign of its kind. The pictures are made from
  /// the files themselves when they are shown, and are kept nowhere.
  final bool activityThumbnails;

  /// **Recent files** shows the files as squares, not one under the other.
  final bool recentSquares;

  /// On a phone that stops apps in the background: its owner opened the
  /// page that says how to keep this one running, and Home says it no more.
  final bool keepRunningSeen;

  /// The devices this one sends to, in the order they were chosen in;
  /// none before the first choice. Only the user chooses them: a device
  /// that is found is never ticked by itself.
  final List<SavedDevice> targets;

  /// The first of [targets]: "the" device wherever one is asked for.
  SavedDevice? get target => targets.firstOrNull;

  /// The language of the interface, as a code ("en", "ru", "sr"); `null`
  /// follows the system.
  final String? language;

  /// On a phone: keep receiving while the app is not on screen.
  final bool background;

  /// The key this device shares with the user's other devices, as
  /// [CircleKey.encode] writes it; `null` until the device has one. Only
  /// the devices with the same key reach each other. A secret: it is
  /// never shown, logged or sent but to a device that is being added.
  final String? key;

  /// Whether this device has its key: until then it is new to the user's
  /// devices, and nothing reaches it.
  bool get hasKey => key != null;

  /// The six digits that a device of version 1 shared with the user's
  /// other devices; empty for a device that never had them. Kept only to
  /// recognise those devices while they still have version 1.
  final String code;

  /// Whether the user made or typed [code], rather than the device making
  /// one for itself that no other device had.
  final bool codeChosen;

  /// Whether the app looks by itself for a newer version.
  final bool autoUpdate;

  /// When it last asked and got an answer; `null` when it never did.
  final DateTime? updateCheckedAt;

  /// The newer version the app put before the user last, by its number,
  /// and when; `null` when it never did. That version is not asked about
  /// again the same day; a newer one is.
  final (int, DateTime)? updateOffered;

  /// The version an update was begun to from inside this app, by its
  /// number, until the next start has looked at it: the app that starts
  /// as that version says that it was updated. `null` when none was
  /// begun.
  final int? updateTarget;

  /// The look the user chose for this device.
  final Appearance appearance;

  static const Object _keep = Object();

  /// This device as the others see it.
  Peer get me => Peer(id: id, name: name);

  Settings copyWith({
    String? name,
    String? folder,
    bool? askFirst,
    bool? startAtLogin,
    bool? showOnReceive,
    bool? activityThumbnails,
    bool? recentSquares,
    bool? keepRunningSeen,
    // The one device to send to, in place of all that were chosen.
    SavedDevice? target,
    // Every device to send to; an empty list chooses none.
    List<SavedDevice>? targets,
    // Unlike the others this can be set back to `null`.
    Object? language = _keep,
    bool? background,
    // This too can be set back to `null`: a key that was not saved.
    Object? key = _keep,
    String? code,
    bool? codeChosen,
    bool? autoUpdate,
    DateTime? updateCheckedAt,
    (int, DateTime)? updateOffered,
    // This too can be set back to `null`.
    Object? updateTarget = _keep,
    Appearance? appearance,
    DeviceType? deviceType,
  }) => Settings(
    id: id,
    name: name ?? this.name,
    folder: folder ?? this.folder,
    askFirst: askFirst ?? this.askFirst,
    startAtLogin: startAtLogin ?? this.startAtLogin,
    showOnReceive: showOnReceive ?? this.showOnReceive,
    activityThumbnails: activityThumbnails ?? this.activityThumbnails,
    recentSquares: recentSquares ?? this.recentSquares,
    keepRunningSeen: keepRunningSeen ?? this.keepRunningSeen,
    targets: targets ?? (target != null ? [target] : this.targets),
    language: identical(language, _keep) ? this.language : language as String?,
    background: background ?? this.background,
    key: identical(key, _keep) ? this.key : key as String?,
    code: code ?? this.code,
    codeChosen: codeChosen ?? this.codeChosen,
    autoUpdate: autoUpdate ?? this.autoUpdate,
    updateCheckedAt: updateCheckedAt ?? this.updateCheckedAt,
    updateOffered: updateOffered ?? this.updateOffered,
    updateTarget: identical(updateTarget, _keep)
        ? this.updateTarget
        : updateTarget as int?,
    appearance: appearance ?? this.appearance,
    deviceType: deviceType == null || deviceType == DeviceType.unknown
        ? this.deviceType
        : deviceType,
  );
}

/// Keeps [Settings] in a small JSON file. The file holds the circle's key:
/// on a Mac (and Linux) it is readable by the user only, on Windows it is
/// in the user's own folder, and on a phone in the app's own storage. A
/// save never leaves it half written, and saves are written one at a time,
/// in the order they were made.
class SettingsStore {
  SettingsStore(
    this.file, {
    required this.defaultFolder,
    required this.defaultName,
    this.newId = newDeviceId,
    this.defaultShowOnReceive = false,
    this.fixedFolder = false,
    this.canBackground = true,
    this.defaultType = DeviceType.phone,
  });

  /// What kind of device this is until the user says otherwise
  /// ([defaultDeviceType]): also for a settings file from before types.
  final DeviceType defaultType;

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

  /// The name of a device whose system name can't be read.
  static const String kUnnamed = 'This device';

  /// A missing or unreadable file gives the defaults; so does each value
  /// that is missing or of the wrong kind. A device without an id or a name
  /// gets them here, and they are saved at once. A key or a code that is
  /// not one counts as none; neither is ever made here. What saves are
  /// still being written is waited for.
  Future<Settings> load() async {
    await _saving;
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
    final activityThumbnails = map['activityThumbnails'];
    final recentSquares = map['recentSquares'];
    final language = map['language'];
    final background = map['background'];
    final hasId = id is String && id.isNotEmpty;
    final hasName = name is String && name.trim().isNotEmpty;
    final key = map['key'];
    final code = map['code'];
    final codeChosen = map['codeChosen'];
    final autoUpdate = map['autoUpdate'];
    final checkedAt = map['updateCheckedAt'];
    final offeredBuild = map['updateOfferedBuild'];
    final offeredAt = map['updateOfferedAt'];
    final targetBuild = map['updateTargetBuild'];
    final offeredMoment = offeredAt is String
        ? DateTime.tryParse(offeredAt)
        : null;
    final savedCode = code is String ? cleanCode(code) : null;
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
      activityThumbnails: activityThumbnails is bool
          ? activityThumbnails
          : true,
      recentSquares: recentSquares is bool ? recentSquares : false,
      keepRunningSeen: map['keepRunningSeen'] == true,
      targets: targets,
      language: language is String && language.isNotEmpty ? language : null,
      background: canBackground && (background is bool ? background : true),
      key: key is String ? CircleKey.decode(key)?.encode() : null,
      code: savedCode ?? '',
      codeChosen: savedCode != null && (codeChosen is bool ? codeChosen : true),
      autoUpdate: autoUpdate is bool ? autoUpdate : true,
      updateCheckedAt: checkedAt is String
          ? DateTime.tryParse(checkedAt)
          : null,
      // The two belong together: one without the other says nothing.
      updateOffered: offeredBuild is int && offeredMoment != null
          ? (offeredBuild, offeredMoment)
          : null,
      updateTarget: targetBuild is int ? targetBuild : null,
      appearance: Appearance.named(map['appearance']),
      deviceType: switch (DeviceType.read(map['deviceType'])) {
        DeviceType.unknown => defaultType,
        final type => type,
      },
    );
    if (!hasId || !hasName) {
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

  /// Ends when the last save that was asked for is written, or failed.
  Future<void> _saving = Future.value();

  /// Writes [s], as it is at this call, once the saves asked for before
  /// it are written: a burst of saves ends with the last one on disk.
  Future<void> save(Settings s) {
    final text = jsonEncode({
      'id': s.id,
      'name': s.name,
      'folder': s.folder,
      'askFirst': s.askFirst,
      'startAtLogin': s.startAtLogin,
      'showOnReceive': s.showOnReceive,
      'activityThumbnails': s.activityThumbnails,
      'recentSquares': s.recentSquares,
      'keepRunningSeen': s.keepRunningSeen,
      // The first one also as a version from before the list reads
      // it: that version then still has its device.
      if (s.target != null) 'target': s.target!.toJson(),
      'targets': [for (final device in s.targets) device.toJson()],
      if (s.language != null) 'language': s.language,
      'background': s.background,
      'key': ?s.key,
      if (s.code.isNotEmpty) ...{'code': s.code, 'codeChosen': s.codeChosen},
      'autoUpdate': s.autoUpdate,
      if (s.updateCheckedAt case final at?)
        'updateCheckedAt': at.toUtc().toIso8601String(),
      if (s.updateOffered case (final number, final at)?) ...{
        'updateOfferedBuild': number,
        'updateOfferedAt': at.toUtc().toIso8601String(),
      },
      'updateTargetBuild': ?s.updateTarget,
      // The system's look is the absence of a choice.
      if (s.appearance != Appearance.system) 'appearance': s.appearance.name,
      'deviceType': ?s.deviceType.wire,
    });
    final written = _saving.then((_) => _write(text));
    // A save that failed holds up none after it.
    _saving = written.then((_) {}, onError: (Object _) {});
    return written;
  }

  /// Puts [text] in place of the file in one step: it is written whole
  /// to a file beside it, which is made the user's alone before anything
  /// goes into it, and that file then takes the settings file's name. So
  /// the file is never half written, and never readable by others.
  Future<void> _write(String text) async {
    await file.parent.create(recursive: true);
    final next = File('${file.path}.tmp');
    // What a save that was cut off left behind goes first.
    try {
      await next.delete();
    } on FileSystemException {
      // Nothing was left.
    }
    await next.create(exclusive: true);
    if (Platform.isMacOS || Platform.isLinux) await _userOnly(next);
    await next.writeAsString(text, flush: true);
    await next.rename(file.path);
  }

  /// Makes [file] readable and writable by its owner only (`0600`).
  static Future<void> _userOnly(File file) async {
    ProcessResult? result;
    try {
      result = await Process.run('/bin/chmod', ['600', file.path]);
    } on ProcessException {
      // Said below.
    }
    if (result?.exitCode != 0) {
      throw FileSystemException(
        'Could not make the settings readable by the user only',
        file.path,
      );
    }
  }
}
