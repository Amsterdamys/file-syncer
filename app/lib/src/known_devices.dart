import 'dart:io';

import 'package:screensync_protocol/protocol.dart';

import 'local_store.dart';

export 'local_store.dart' show KnownDevice;

/// The devices of the user's circles that this one has reached, each with
/// when it last answered: what lets the list show a device that is not
/// there right now, as offline.
///
/// They are kept in the app's database ([LocalStore]) when there is one,
/// and in memory in any case: a database that is missing, or that stops
/// working, costs only what was remembered between starts. Nothing here
/// throws.
///
/// A circle is named by its tag (`CircleKey.tag`): what its devices
/// announce on the Wi-Fi, made from the key one way. The key itself never
/// comes here.
class KnownDevices {
  KnownDevices({this._store, this._log});

  /// The devices kept in `local.db` in the folder of the [settings] file;
  /// in memory only when that database cannot be opened
  /// ([LocalStore.open]).
  factory KnownDevices.beside(
    File settings, {
    required void Function(String line) log,
  }) => KnownDevices(
    store: LocalStore.open(
      File('${settings.parent.path}${Platform.pathSeparator}$fileName'),
      log: log,
    ),
    log: log,
  );

  /// The name of the database's file.
  static const String fileName = 'local.db';

  LocalStore? _store;

  /// The database, for what else is kept in it (auto-sync folders);
  /// `null` when there is none or it stopped working.
  LocalStore? get store => _store;
  final void Function(String line)? _log;

  /// What is known of each circle that was asked about or written to.
  final _circles = <String, Map<String, KnownDevice>>{};

  /// Does [work] on the database, if there is one. A database that fails
  /// is said once and not used again in this run.
  T? _stored<T>(T Function(LocalStore store) work) {
    final store = _store;
    if (store == null) return null;
    try {
      return work(store);
    } on Object catch (e) {
      _store = null;
      _log?.call(
        'local database: stopped working (${e.runtimeType}); going on '
        'without it',
      );
      return null;
    }
  }

  Map<String, KnownDevice> _of(String circle) => _circles[circle] ??= {
    for (final device
        in _stored((store) => store.devices(circle)) ?? const <KnownDevice>[])
      device.id: device,
  };

  /// The devices of [circle], in the order they were first reached in.
  List<KnownDevice> of(String circle) => [..._of(circle).values];

  /// The same, by their ids.
  Map<String, KnownDevice> byId(String circle) => Map.unmodifiable(_of(circle));

  /// The device [id] of [circle] answered at the moment [at], under
  /// [name]. Only what really answered as a device of the circle is told
  /// here: a search that does not find a device says nothing about it.
  ///
  /// [type] and [folders] are what it said of itself this time (its
  /// kind, and that it keeps folders). A contact in which it said
  /// nothing of one, as when its files arrive, keeps what is known.
  void saw(
    String circle, {
    required String id,
    required String name,
    required DateTime at,
    DeviceType type = DeviceType.unknown,
    bool? folders,
    bool? checks,
  }) {
    final devices = _of(circle);
    final moment = at.toUtc();
    final before = devices[id];
    devices[id] = KnownDevice(
      id: id,
      name: name,
      lastSeen: moment,
      added: before?.added ?? moment,
      type: type == DeviceType.unknown
          ? (before?.type ?? DeviceType.unknown)
          : type,
      folders: folders == true ? true : before?.folders,
      checks: checks == true ? true : before?.checks,
    );
    _stored(
      (store) => store.saw(
        circle,
        id: id,
        name: name,
        at: moment,
        type: type,
        folders: folders,
        checks: checks,
      ),
    );
  }

  /// Drops the device [id] of [circle], and its place in the order.
  void forget(String circle, String id) {
    _of(circle).remove(id);
    _orderOf(circle).remove(id);
    _stored((store) => store.forget(circle, id));
  }

  /// Drops the devices of every circle but [circle]: this device has
  /// left the others. With `null`, of every circle. The orders the user
  /// gave them go with them.
  void keepOnly(String? circle) {
    _circles.removeWhere((tag, _) => tag != circle);
    _orders.removeWhere((tag, _) => tag != circle);
    _stored((store) => store.keepOnly(circle));
  }

  /// The order the user gave the devices of each circle that was asked
  /// about; empty for a circle they gave none.
  final _orders = <String, List<String>>{};

  List<String> _orderOf(String circle) =>
      _orders[circle] ??= [...?_stored((store) => store.order(circle))];

  /// The ids of the devices of [circle] in the order the user gave them
  /// on Home; `null` when they never gave one. Ids only: an id in it may
  /// be of a device that is not listed right now.
  List<String>? order(String circle) {
    final ids = _orderOf(circle);
    return ids.isEmpty ? null : List.unmodifiable(ids);
  }

  /// Takes [ids] as the order of the devices of [circle], each id once.
  /// `true` when it is kept: written to the database when there is one,
  /// in memory without one. `false` when the database refused it: the
  /// order before stays, here and there, and the database is tried again
  /// the next time (a full disk may have room again).
  bool saveOrder(String circle, List<String> ids) {
    final once = <String>{...ids}.toList();
    final store = _store;
    if (store != null) {
      try {
        store.setOrder(circle, once);
      } on Object catch (e) {
        _log?.call(
          'local database: the order of the devices was not saved '
          '(${e.runtimeType})',
        );
        return false;
      }
    }
    _orders[circle] = once;
    return true;
  }

  /// Closes the database. What is known stays in memory.
  void close() {
    final store = _store;
    _store = null;
    try {
      store?.close();
    } on Object {
      // Nothing more to do with it.
    }
  }
}

/// The kinds of "last seen" the interface has words for.
enum SeenUnit {
  /// Less than a minute ago.
  justNow,

  /// [SeenAgo.count] minutes ago: 1 to 59.
  minutes,

  /// [SeenAgo.count] hours ago: 1 to 23.
  hours,

  /// [SeenAgo.count] days ago: 1 to 6.
  days,

  /// A week ago or more: on the day [SeenAgo.date].
  date,
}

/// How long ago a device was seen, as the interface words it: a kind and
/// its number. No text is made here.
class SeenAgo {
  const SeenAgo(this.unit, {this.count = 0, this.date});

  final SeenUnit unit;

  /// How many minutes, hours or days; 0 for the other kinds.
  final int count;

  /// The moment it was seen at, for [SeenUnit.date] only.
  final DateTime? date;
}

/// How long before [now] the moment [lastSeen] was; `null` when it was
/// never seen. A moment after [now] (the clock was set back since) counts
/// as just now.
SeenAgo? seenAgo(DateTime now, DateTime? lastSeen) {
  if (lastSeen == null) return null;
  final ago = now.difference(lastSeen);
  if (ago < const Duration(minutes: 1)) return const SeenAgo(SeenUnit.justNow);
  if (ago < const Duration(hours: 1)) {
    return SeenAgo(SeenUnit.minutes, count: ago.inMinutes);
  }
  if (ago < const Duration(days: 1)) {
    return SeenAgo(SeenUnit.hours, count: ago.inHours);
  }
  if (ago < const Duration(days: 7)) {
    return SeenAgo(SeenUnit.days, count: ago.inDays);
  }
  return SeenAgo(SeenUnit.date, date: lastSeen);
}
