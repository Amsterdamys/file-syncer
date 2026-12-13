import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/vpn.dart';

void main() {
  test('a tunnel interface means a VPN is probably on', () {
    expect(looksLikeVpn(['lo', 'wlan0', 'tun0']), isTrue);
    expect(looksLikeVpn(['wlan0', 'ppp0']), isTrue);
    expect(looksLikeVpn(['wlan0', 'wg0']), isTrue);
    expect(looksLikeVpn(['wlan0', 'ipsec1']), isTrue);
    expect(looksLikeVpn(['wlan0', 'tap0']), isTrue);
  });

  test('ordinary phone interfaces are not a VPN', () {
    expect(
      looksLikeVpn(['lo', 'wlan0', 'rmnet_data0', 'dummy0', 'p2p0']),
      isFalse,
    );
    expect(looksLikeVpn([]), isFalse);
    expect(looksLikeVpn(['wlan0', 'v4-rmnet_data1', 'bt-pan']), isFalse);
  });

  group('what kind of network an interface is on', () {
    test('a phone: Wi-Fi, mobile data, a tunnel', () {
      for (final system in ['android', 'ios']) {
        expect(netKindOf('rmnet_data0', system: system), NetKind.mobile);
        expect(netKindOf('pdp_ip0', system: system), NetKind.mobile);
        expect(netKindOf('tun0', system: system), NetKind.vpn);
        expect(netKindOf('ipsec0', system: system), NetKind.vpn);
        expect(netKindOf('utun4', system: system), NetKind.vpn);
        expect(netKindOf('dummy0', system: system), NetKind.other);
      }
      expect(netKindOf('wlan0', system: 'android'), NetKind.wifi);
      expect(netKindOf('eth0', system: 'android'), NetKind.cable);
      expect(netKindOf('en0', system: 'ios'), NetKind.wifi);
    });

    test('a Mac cannot tell its Wi-Fi from a cable by the name', () {
      expect(netKindOf('en0', system: 'macos'), NetKind.wifiOrCable);
      expect(netKindOf('utun3', system: 'macos'), NetKind.vpn);
      expect(netKindOf('awdl0', system: 'macos'), NetKind.other);
    });

    test('Windows names them in words', () {
      expect(netKindOf('Wi-Fi', system: 'windows'), NetKind.wifi);
      expect(netKindOf('Беспроводная сеть', system: 'windows'), NetKind.wifi);
      expect(netKindOf('Ethernet 2', system: 'windows'), NetKind.cable);
      expect(netKindOf('Сеть 3', system: 'windows'), NetKind.wifiOrCable);
      expect(netKindOf('OpenVPN TAP-Windows6', system: 'windows'), NetKind.vpn);
      expect(netKindOf('WireGuard Tunnel', system: 'windows'), NetKind.vpn);
      expect(netKindOf('vEthernet (WSL)', system: 'windows'), NetKind.other);
    });

    test('only Wi-Fi and cable are where other devices are heard', () {
      expect(
        [
          for (final kind in NetKind.values)
            if (kind.local) kind,
        ],
        [NetKind.wifi, NetKind.cable, NetKind.wifiOrCable],
      );
    });
  });

  group('whether a VPN is on, for Check connection', () {
    const wifi = LocalAddress('192.168.1.23', 'wlan0', NetKind.wifi);
    const tunnel = LocalAddress('10.8.0.2', 'tun0', NetKind.vpn);

    test('on Android it is certain, on or off', () {
      final off = vpnStateOf([wifi], system: 'android');
      expect((off.on, off.certain), (false, true));
      final on = vpnStateOf([wifi, tunnel], system: 'android');
      expect((on.on, on.certain, on.how), (true, true, 'interface tun0'));
    });

    test('everywhere else it is a guess', () {
      for (final system in ['ios', 'macos', 'windows', 'linux']) {
        final on = vpnStateOf([wifi, tunnel], system: system);
        expect((on.on, on.certain), (true, false), reason: system);
        final off = vpnStateOf([wifi], system: system);
        expect((off.on, off.certain), (false, false), reason: system);
      }
    });

    test('this computer can say its own addresses and its state', () async {
      final addresses = await localAddresses();
      for (final address in addresses) {
        expect(address.address, matches(r'^\d+\.\d+\.\d+\.\d+$'));
        expect(address.interface, isNotEmpty);
      }
      expect((await vpnState()).how, isNotEmpty);
    });
  });
}
