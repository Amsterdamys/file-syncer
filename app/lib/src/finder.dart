import 'dart:async';
import 'dart:io';

import 'package:bonsoir/bonsoir.dart';
import 'package:screensync_protocol/protocol.dart';

/// A device found on the Wi-Fi: who it is and where it answers.
class FoundDevice {
  const FoundDevice({
    required this.peer,
    required this.address,
    this.outdated = false,
    this.folders = false,
    this.type = DeviceType.unknown,
    this.checks = false,
    this.syncs = false,
  });

  /// It said that it can be asked to receive a folder by itself
  /// (`kSyncKey`, in its announcement or in its answer to "who is
  /// there?"). A device that did not say so is never sent anything of
  /// an auto-sync rule.
  final bool syncs;

  /// It said that it answers the check for duplicates (`kChecksKey`, in
  /// its announcement or in its answer to "who is there?"). A device
  /// that did not say so cannot be asked.
  final bool checks;

  /// What kind of device it said it is (`kTypeKey`, in its announcement
  /// or in its answer to "who is there?"), for its picture.
  /// [DeviceType.unknown] for a device that said nothing (a version from
  /// before), or a word this version does not know.
  final DeviceType type;

  /// It said that it saves a file in the folder it comes with
  /// (`kFoldersKey`, in its announcement or in its answer to "who is
  /// there?"). A device that did not say so may keep folders (2.1.2
  /// does) or not: `false` is "not known".
  final bool folders;

  final Peer peer;

  /// `https://host:port`.
  final Uri address;

  /// A device of this user's with version 1, which still has the old code:
  /// it is shown, so that the user knows to update it, and is never sent
  /// to.
  final bool outdated;
}

/// `https://<address>:<port>` for the first usable IPv4 address in
/// [hostAddresses], else the first usable IPv6 one, else `null`. Skipped:
/// entries that don't parse, link-local addresses (`fe80::…`), which can't
/// be reached without naming the network interface, and loopback addresses,
/// which a device lists for services on itself.
Uri? macUri(List<String> hostAddresses, int port) {
  final parsed = hostAddresses
      .map(InternetAddress.tryParse)
      .nonNulls
      .where((a) => !a.isLoopback && !a.isLinkLocal);
  final pick =
      parsed.where((a) => a.type == InternetAddressType.IPv4).firstOrNull ??
      parsed.where((a) => a.type == InternetAddressType.IPv6).firstOrNull;
  if (pick == null) return null;
  return Uri(scheme: 'https', host: pick.address, port: port);
}

/// The device behind one resolved Bonjour service: its id is the service's
/// instance [name], its display name the decoded `name` attribute (the id
/// when that is missing). `null` when the instance name isn't a device id,
/// or without a usable address.
///
/// With a [tag] or an [oldTag] asked for, `null` also for a device that is
/// neither of this circle (version 2 announcing [tag]) nor, when [oldTag]
/// is given, an [FoundDevice.outdated] one (a version 1 device announcing
/// [oldTag], the tag of the old code). Without either, every device passes.
FoundDevice? foundFrom({
  required String name,
  required Map<String, String> attributes,
  required List<String> hostAddresses,
  required int port,
  String? tag,
  String? oldTag,
}) {
  if (!isDeviceId(name)) return null;
  var outdated = false;
  if (tag != null || oldTag != null) {
    final version2 = attributes[kVersionKey] == kVersion;
    if (version2 && tag != null && attributes[kCircleKey] == tag) {
      // One of this circle.
    } else if (!version2 && oldTag != null && attributes[kCodeKey] == oldTag) {
      outdated = true;
    } else {
      return null;
    }
  }
  return _found(name, attributes, hostAddresses, port, outdated: outdated);
}

/// The device behind one resolved service that has Add another device open
/// (`join` 1, version 2), whatever its circle: for the new device, which
/// has no circle yet. `null` for any other service.
FoundDevice? joiningFrom({
  required String name,
  required Map<String, String> attributes,
  required List<String> hostAddresses,
  required int port,
}) {
  if (!isDeviceId(name)) return null;
  if (attributes[kVersionKey] != kVersion || attributes[kJoinKey] != '1') {
    return null;
  }
  return _found(name, attributes, hostAddresses, port);
}

FoundDevice? _found(
  String name,
  Map<String, String> attributes,
  List<String> hostAddresses,
  int port, {
  bool outdated = false,
}) {
  final address = macUri(hostAddresses, port);
  if (address == null) return null;
  return FoundDevice(
    peer: Peer(id: name, name: decodeName(attributes[kNameKey]) ?? name),
    address: address,
    outdated: outdated,
    folders: attributes[kFoldersKey] == kKeepsFolders,
    checks: attributes[kChecksKey] == kCanCheck,
    syncs: attributes[kSyncKey] == kCanSync,
    type: DeviceType.read(attributes[kTypeKey]),
  );
}

/// Every device announcing itself on the Wi-Fi with [tag], which is to say
/// in this device's circle, and, when [oldTag] is given, the version 1
/// devices with the old code (as outdated), one event each time one is
/// resolved (a device may come up more than once). The search runs until
/// the listener cancels. Never throws: a search that can't run just ends.
///
/// The second seam between "reaching a device" and everything else; the
/// first is `Announcer`.
Stream<FoundDevice> browse({required String tag, String? oldTag}) => _browse(
  (service) => foundFrom(
    name: service.name,
    attributes: service.attributes,
    hostAddresses: service.hostAddresses,
    port: service.port,
    tag: tag,
    oldTag: oldTag,
  ),
);

/// Every device announcing that Add another device is open on it, whatever its
/// circle (see [joiningFrom]). Otherwise as [browse].
Stream<FoundDevice> browseJoining() => _browse(
  (service) => joiningFrom(
    name: service.name,
    attributes: service.attributes,
    hostAddresses: service.hostAddresses,
    port: service.port,
  ),
);

Stream<FoundDevice> _browse(FoundDevice? Function(BonsoirService) pick) =>
    browseWith((service) => pick(service));

/// Everything that announces itself as File Syncer on the Wi-Fi, each
/// resolved service as [pick] reads it (what it gives `null` for is
/// dropped). Runs until the listener cancels; never throws.
Stream<T> browseWith<T extends Object>(
  T? Function(BonsoirService service) pick,
) {
  late final StreamController<T> out;
  BonsoirDiscovery? discovery;
  StreamSubscription<BonsoirDiscoveryEvent>? events;
  var cancelled = false;

  Future<void> stop() async {
    cancelled = true;
    await events?.cancel();
    try {
      await discovery?.stop();
    } catch (_) {
      // Already stopped or never started.
    }
  }

  Future<void> start() async {
    try {
      final d = discovery = BonsoirDiscovery(type: kServiceType);
      await d.initialize();
      if (cancelled) return;
      events = d.eventStream?.listen((event) {
        switch (event) {
          case BonsoirDiscoveryServiceFoundEvent():
            event.service.resolve(d.serviceResolver);
          case BonsoirDiscoveryServiceResolvedEvent():
            final found = pick(event.service);
            if (found != null && !out.isClosed) out.add(found);
          default:
            break;
        }
      }, onError: (Object _) {});
      await d.start();
    } catch (_) {
      if (!out.isClosed) await out.close();
    }
  }

  out = StreamController<T>(onListen: start, onCancel: stop);
  return out.stream;
}

/// Two searches as one: what the devices announce ([announced], see
/// [browse]) and what they answer when asked directly ([asked], see
/// `DirectSearch`). Either may be the only one that works on a network.
///
/// A device that answered when asked keeps that address: what is announced
/// for it afterwards is dropped, because an announcement may name an
/// address that cannot be reached, and the one that answered can.
///
/// Given [proves], an announced device is passed on only as that gives it
/// back, and not when it gives nothing or the device has answered when
/// asked by then: anyone can announce anything (see `Search`). What it
/// gives back carries the name the device gives itself. A device that
/// answered when asked is not proved again. The search runs until both
/// have ended, and the proofs under way with them, or until the listener
/// cancels.
Stream<FoundDevice> both(
  Stream<FoundDevice> announced,
  Stream<FoundDevice> asked, {
  Future<FoundDevice?> Function(FoundDevice device)? proves,
}) {
  late final StreamController<FoundDevice> out;
  final listening = <StreamSubscription<FoundDevice>>[];
  final answered = <String>{};
  // The two searches, and each proof under way.
  var running = 2;

  void ended() {
    if (--running == 0 && !out.isClosed) out.close();
  }

  void announcedOne(FoundDevice device) {
    if (answered.contains(device.peer.id)) return;
    final check = proves;
    if (check == null) {
      out.add(device);
      return;
    }
    running++;
    unawaited(
      Future.sync(() => check(device))
          .then((proved) {
            if (proved != null && !answered.contains(proved.peer.id)) {
              out.add(proved);
            }
          }, onError: (Object _) {})
          .whenComplete(ended),
    );
  }

  void start() {
    listening
      ..add(
        asked.listen(
          (device) {
            answered.add(device.peer.id);
            out.add(device);
          },
          onError: (Object _) {},
          onDone: ended,
        ),
      )
      ..add(
        announced.listen(announcedOne, onError: (Object _) {}, onDone: ended),
      );
  }

  Future<void> stop() async {
    for (final one in listening) {
      await one.cancel();
    }
  }

  out = StreamController<FoundDevice>(onListen: start, onCancel: stop);
  return out.stream;
}

/// What [found] brings up within [timeout]: one entry per device (the
/// latest), without the device whose id is [self], sorted by name. When
/// [stop] completes first, or fails, what came up until then.
Future<List<FoundDevice>> collect(
  Stream<FoundDevice> found, {
  required String self,
  Duration timeout = const Duration(seconds: 3),
  Future<void>? stop,
}) async {
  final byId = <String, FoundDevice>{};
  final done = Completer<void>();
  void stopped() {
    if (!done.isCompleted) done.complete();
  }

  unawaited(stop?.then((_) => stopped(), onError: (Object _) => stopped()));
  final listening = found.listen(
    (device) {
      if (device.peer.id != self) byId[device.peer.id] = device;
    },
    onError: (Object _) {},
    onDone: () {
      if (!done.isCompleted) done.complete();
    },
  );
  await done.future.timeout(timeout, onTimeout: () {});
  await listening.cancel();
  return byId.values.toList()..sort((a, b) {
    final byName = a.peer.name.toLowerCase().compareTo(
      b.peer.name.toLowerCase(),
    );
    return byName != 0 ? byName : a.peer.id.compareTo(b.peer.id);
  });
}

/// Where the device with [id] answers, as soon as [found] brings it up;
/// `null` when it doesn't within [timeout].
Future<Uri?> addressOf(
  Stream<FoundDevice> found,
  String id, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final result = Completer<Uri?>();
  final listening = found.listen(
    (device) {
      if (device.peer.id == id && !result.isCompleted) {
        result.complete(device.address);
      }
    },
    onError: (Object _) {},
    onDone: () {
      if (!result.isCompleted) result.complete(null);
    },
  );
  final address = await result.future.timeout(timeout, onTimeout: () => null);
  await listening.cancel();
  return address;
}
