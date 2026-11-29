import 'dart:io';

/// Whether [interfaceNames] include a tunnel, which is how a VPN shows up
/// among the phone's network interfaces.
bool looksLikeVpn(Iterable<String> interfaceNames) => interfaceNames.any(
  (name) => RegExp(r'^(tun|tap|ppp|wg|ipsec)\d*$').hasMatch(name),
);

/// Whether a VPN is probably on right now. A VPN can keep the phone from
/// reaching anything on the home network, the Mac included.
Future<bool> vpnOn() async {
  final interfaces = await NetworkInterface.list(includeLoopback: false);
  return looksLikeVpn(interfaces.map((i) => i.name));
}
