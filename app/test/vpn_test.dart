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
}
