import 'dart:async';
import 'dart:io';

import 'package:bonsoir/bonsoir.dart';
import 'package:screensync_protocol/protocol.dart';

/// A device found on the Wi-Fi: who it is and where it answers.
class FoundDevice {
  const FoundDevice({required this.peer, required this.address});

  final Peer peer;

  /// `http://host:port`.
  final Uri address;
}

/// `http://<address>:<port>` for the first usable IPv4 address in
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
  return Uri(scheme: 'http', host: pick.address, port: port);
}

/// The device behind one resolved Bonjour service: its id is the service's
/// instance [name], its display name the decoded `name` attribute (the id
/// when that is missing). `null` when the instance name isn't a device id,
/// or without a usable address. With a [tag], also `null` for a device
/// that doesn't announce that tag: it has another code.
FoundDevice? foundFrom({
  required String name,
  required Map<String, String> attributes,
  required List<String> hostAddresses,
  required int port,
  String? tag,
}) {
  if (!isDeviceId(name)) return null;
  if (tag != null && attributes[kCodeKey] != tag) return null;
  final address = macUri(hostAddresses, port);
  if (address == null) return null;
  return FoundDevice(
    peer: Peer(id: name, name: decodeName(attributes[kNameKey]) ?? name),
    address: address,
  );
}

/// Every device announcing itself on the Wi-Fi with [tag], which is to say
/// with this device's code, one event each time one is resolved (a device
/// may come up more than once). The search runs until the listener cancels.
/// Never throws: a search that can't run just ends.
///
/// The second seam between "reaching a device" and everything else; the
/// first is `Announcer`.
Stream<FoundDevice> browse({required String tag}) {
  late final StreamController<FoundDevice> out;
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
            final service = event.service;
            final found = foundFrom(
              name: service.name,
              attributes: service.attributes,
              hostAddresses: service.hostAddresses,
              port: service.port,
              tag: tag,
            );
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

  out = StreamController<FoundDevice>(onListen: start, onCancel: stop);
  return out.stream;
}

/// Two searches as one: what the devices announce ([announced], see
/// [browse]) and what they answer when asked directly ([asked], see
/// `DirectSearch`). Either may be the only one that works on a network.
///
/// A device that answered when asked keeps that address: what is announced
/// for it afterwards is dropped, because an announcement may name an
/// address that cannot be reached, and the one that answered can. The
/// search runs until both have ended or the listener cancels.
Stream<FoundDevice> both(
  Stream<FoundDevice> announced,
  Stream<FoundDevice> asked,
) {
  late final StreamController<FoundDevice> out;
  final listening = <StreamSubscription<FoundDevice>>[];
  final answered = <String>{};
  var running = 2;

  void ended() {
    if (--running == 0 && !out.isClosed) out.close();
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
        announced.listen(
          (device) {
            if (!answered.contains(device.peer.id)) out.add(device);
          },
          onError: (Object _) {},
          onDone: ended,
        ),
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
/// latest), without the device whose id is [self], sorted by name.
Future<List<FoundDevice>> collect(
  Stream<FoundDevice> found, {
  required String self,
  Duration timeout = const Duration(seconds: 3),
}) async {
  final byId = <String, FoundDevice>{};
  final done = Completer<void>();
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
