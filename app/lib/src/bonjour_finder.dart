import 'dart:async';
import 'dart:io';

import 'package:bonsoir/bonsoir.dart';
import 'package:screensync_protocol/protocol.dart';

/// `http://<address>:<port>` for the first IPv4 address in [hostAddresses],
/// else the first IPv6 one, else `null`. Entries that don't parse are skipped,
/// and so are link-local IPv6 addresses (`fe80::…`), which can't be reached
/// without naming the network interface.
Uri? macUri(List<String> hostAddresses, int port) {
  final parsed = hostAddresses.map(InternetAddress.tryParse).nonNulls;
  final pick = parsed
          .where((a) => a.type == InternetAddressType.IPv4)
          .firstOrNull ??
      parsed
          .where((a) => a.type == InternetAddressType.IPv6 && !a.isLinkLocal)
          .firstOrNull;
  if (pick == null) return null;
  return Uri(scheme: 'http', host: pick.address, port: port);
}

/// Looks for the receiver on the Wi-Fi with Bonjour for up to [timeout].
/// Returns its address, or `null` when nothing answers. Never throws.
Future<Uri?> discoverMac({Duration timeout = const Duration(seconds: 3)}) async {
  final discovery = BonsoirDiscovery(type: kServiceType);
  StreamSubscription<BonsoirDiscoveryEvent>? events;
  try {
    await discovery.initialize();
    final found = Completer<Uri?>();
    events = discovery.eventStream?.listen((event) {
      switch (event) {
        case BonsoirDiscoveryServiceFoundEvent():
          event.service.resolve(discovery.serviceResolver);
        case BonsoirDiscoveryServiceResolvedEvent():
          final uri =
              macUri(event.service.hostAddresses, event.service.port);
          if (uri != null && !found.isCompleted) found.complete(uri);
        default:
          break;
      }
    });
    await discovery.start();
    return await found.future.timeout(timeout, onTimeout: () => null);
  } catch (_) {
    return null;
  } finally {
    await events?.cancel();
    try {
      await discovery.stop();
    } catch (_) {
      // Already stopped or never started; nothing to clean up.
    }
  }
}
