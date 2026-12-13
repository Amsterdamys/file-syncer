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

/// Whether a VPN is on, as far as this device can tell. [certain] when
/// the system leaves no doubt (Android, where every VPN is a `tun`
/// interface the system itself makes); everywhere else it is a guess from
/// the network interfaces, and the user may know better. [how] says in a
/// few words what it was read from, for the report.
class VpnState {
  const VpnState(this.on, {this.certain = false, this.how = ''});

  final bool on;
  final bool certain;
  final String how;
}

/// What kind of network an interface is on, as far as its name tells.
enum NetKind {
  wifi('wifi'),
  cable('cable'),

  /// A Mac's `en0` may be either.
  wifiOrCable('wifi or cable'),
  mobile('mobile'),
  vpn('vpn'),
  other('other');

  const NetKind(this.words);

  /// How the report says it.
  final String words;

  /// On what may be the home network: where other devices can be heard.
  bool get local => this == wifi || this == cable || this == wifiOrCable;
}

/// One IPv4 address of this device, with the interface it is on.
class LocalAddress {
  const LocalAddress(this.address, this.interface, this.kind);

  final String address;
  final String interface;
  final NetKind kind;
}

final RegExp _tunnelName = RegExp(r'^(tun|tap|ppp|wg|ipsec|utun)\d*$');
final RegExp _vpnWords = RegExp(
  'vpn|wireguard|openvpn|tap-|tunnel|tailscale|zerotier|nordlynx|wintun|'
  'anyconnect|fortinet|pangp',
  caseSensitive: false,
);
final RegExp _virtualWords = RegExp(
  'vethernet|virtualbox|vmware|hyper-v|wsl|docker|loopback|bluetooth',
  caseSensitive: false,
);

/// The kind of the interface called [name] on [system] (`android`, `ios`,
/// `macos`, `windows`, `linux`: what `Platform.operatingSystem` says).
NetKind netKindOf(String name, {required String system}) {
  if (system == 'windows') {
    if (_vpnWords.hasMatch(name) || looksLikeVpn([name])) return NetKind.vpn;
    if (_virtualWords.hasMatch(name)) return NetKind.other;
    if (RegExp(
      'wi-?fi|wlan|wireless|беспровод',
      caseSensitive: false,
    ).hasMatch(name)) {
      return NetKind.wifi;
    }
    if (RegExp('ethernet', caseSensitive: false).hasMatch(name)) {
      return NetKind.cable;
    }
    // Windows names its networks in words, in the user's language.
    return NetKind.wifiOrCable;
  }
  if (_tunnelName.hasMatch(name)) return NetKind.vpn;
  if (RegExp(r'^(rmnet|ccmni|pdp_ip|wwan|v4-rmnet|rmnet_data)')
      .hasMatch(name)) {
    return NetKind.mobile;
  }
  if (RegExp(r'^(wlan|swlan|mlan|ap|softap)\d+$').hasMatch(name)) {
    return NetKind.wifi;
  }
  if (RegExp(r'^eth\d+$').hasMatch(name)) return NetKind.cable;
  if (RegExp(r'^en\d+$').hasMatch(name)) {
    // An iPhone's and an iPad's `en0` is the Wi-Fi; a Mac's may be a cable.
    return system == 'ios' ? NetKind.wifi : NetKind.wifiOrCable;
  }
  if (RegExp(r'^bridge\d+$').hasMatch(name)) return NetKind.wifiOrCable;
  return NetKind.other;
}

/// Whether a VPN is on, read from the device's [addresses] (its IPv4
/// addresses with their interfaces) on [system].
///
/// On Android an interface of the tunnel kind is there only while a VPN
/// is: that is [VpnState.certain]. An iPhone, an iPad and a Mac always
/// have `utun` interfaces of the system's own, without an IPv4 address;
/// one that has an IPv4 address is most likely a VPN's. Windows names a
/// VPN's adapter in words. Those are guesses.
VpnState vpnStateOf(
  Iterable<LocalAddress> addresses, {
  required String system,
}) {
  final tunnels = {
    for (final address in addresses)
      if (address.kind == NetKind.vpn) address.interface,
  };
  if (tunnels.isEmpty) {
    return VpnState(
      false,
      certain: system == 'android',
      how: 'no tunnel interface with an address',
    );
  }
  return VpnState(
    true,
    certain: system == 'android',
    how: 'interface ${tunnels.join(', ')}',
  );
}

/// This device's IPv4 addresses, loopback left out, each with the kind of
/// its interface.
Future<List<LocalAddress>> localAddresses({String? system}) async {
  final on = system ?? Platform.operatingSystem;
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  );
  return [
    for (final interface in interfaces)
      for (final address in interface.addresses)
        LocalAddress(
          address.address,
          interface.name,
          netKindOf(interface.name, system: on),
        ),
  ];
}

/// Whether a VPN is on right now, for **Check connection** ([vpnStateOf]).
/// A device that cannot list its interfaces is taken to have none.
Future<VpnState> vpnState() async {
  try {
    return vpnStateOf(await localAddresses(), system: Platform.operatingSystem);
  } on SocketException {
    return const VpnState(false, how: 'the interfaces could not be read');
  }
}
