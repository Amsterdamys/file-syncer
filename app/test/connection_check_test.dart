import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/census.dart';
import 'package:screensync/src/connection_check.dart';
import 'package:screensync/src/events.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/vpn.dart';
import 'package:screensync_protocol/protocol.dart';

import 'tls_helpers.dart';

const mine = 'a1b2c3d4e5f60718';
const me = Peer(id: 'p-0001', name: 'Pixel 8');

Sighting sight(
  String id,
  String name, {
  String? version = '2',
  String? tag = mine,
  bool setUp = true,
  String? host = '192.168.1.20',
  bool announced = true,
}) => Sighting(
  id: id,
  name: name,
  version: version,
  tag: tag,
  setUp: setUp,
  host: host,
  announced: announced,
);

void main() {
  late VpnState vpn;
  late StreamController<Sighting> air;
  late int hearings;
  late List<LocalAddress> addresses;
  late String? tag;
  late bool listening;
  late DateTime clock;
  late EventLog events;
  late ConnectionCheck check;
  late int told;
  late List<ConnectionCheck> made;

  ConnectionCheck build() => ConnectionCheck(
    vpn: () async => vpn,
    hear: () {
      hearings++;
      return (air = StreamController<Sighting>()).stream;
    },
    ownAddresses: () async => addresses,
    me: () => me,
    tag: () => tag,
    listening: () => listening,
    events: events,
    now: () => clock,
  )..addListener(() => told++);

  ConnectionCheck make() {
    final one = build();
    made.add(one);
    return one;
  }

  setUp(() {
    vpn = const VpnState(false, how: 'no tunnel');
    hearings = 0;
    addresses = const [LocalAddress('192.168.1.23', 'wlan0', NetKind.wifi)];
    tag = mine;
    listening = true;
    clock = DateTime(2026, 12, 13, 14, 5);
    events = EventLog(now: () => clock);
    told = 0;
    made = [];
    check = make();
  });

  /// A test in fake time. The check's timers are stopped before the test
  /// ends, as leaving the page stops them.
  void timed(String description, Future<void> Function(WidgetTester) body) =>
      testWidgets(description, (tester) async {
        try {
          await body(tester);
        } finally {
          for (final one in made) {
            one.dispose();
          }
        }
      });

  /// Lets what was asked for come back, and [time] go by.
  Future<void> after(WidgetTester tester, [Duration time = Duration.zero]) =>
      tester.pump(time);

  group('the VPN comes first', () {
    timed('with no VPN the check goes on to listen', (tester) async {
      expect(check.checkingVpn, isTrue);
      unawaited(check.run());
      await after(tester);
      expect(check.checkingVpn, isFalse);
      expect((check.vpnState!.on, check.blocked), (false, false));
      expect(hearings, 1);
      expect(told, greaterThan(0));
    });

    timed('a VPN the system is sure of stops everything, and there is '
        'no way round it but to check again', (tester) async {
      vpn = const VpnState(true, certain: true);
      unawaited(check.run());
      await after(tester);
      expect((check.blocked, check.canContinue), (true, false));
      expect(hearings, 0);
      expect(check.addresses, isNull);
      check.continueWithVpn();
      await after(tester);
      expect(check.blocked, isTrue);
      expect(hearings, 0);

      vpn = const VpnState(false);
      unawaited(check.run());
      await after(tester);
      expect(check.blocked, isFalse);
      expect(hearings, 1);
    });

    timed('a VPN that is only guessed stops it too, until the user '
        'says it is off', (tester) async {
      vpn = const VpnState(true);
      unawaited(check.run());
      await after(tester);
      expect((check.blocked, check.canContinue), (true, true));
      expect(hearings, 0);
      check.continueWithVpn();
      await after(tester);
      expect((check.blocked, check.vpnState!.on), (false, true));
      expect(check.saidVpnOff, isTrue);
      expect(hearings, 1);
      // Asked again, the guess stops it again.
      unawaited(check.run());
      await after(tester);
      expect((check.blocked, check.saidVpnOff), (true, false));
    });
  });

  group('this device', () {
    timed('its addresses, whether it is set up, whether it listens', (
      tester,
    ) async {
      unawaited(check.run());
      await after(tester);
      expect(check.addresses!.single.address, '192.168.1.23');
      expect(
        (check.hasAddress, check.setUp, check.isListening),
        (true, true, true),
      );
    });

    timed('mobile data alone is no local network', (tester) async {
      addresses = const [
        LocalAddress('10.20.30.40', 'rmnet_data0', NetKind.mobile),
      ];
      unawaited(check.run());
      await after(tester);
      expect(check.hasAddress, isFalse);
    });

    timed('without a network, a key or a listening port it says so', (
      tester,
    ) async {
      addresses = [];
      tag = null;
      listening = false;
      unawaited(check.run());
      await after(tester);
      expect(
        (check.hasAddress, check.setUp, check.isListening),
        (false, false, false),
      );
    });

    timed('whether it hears anybody is not said before the listening '
        'has stood still', (tester) async {
      unawaited(check.run());
      await after(tester);
      expect(check.hearsOthers, isNull);
      await after(tester, kCheckSettles);
      expect(check.hearsOthers, isFalse);
      air.add(sight('mac-0002', 'MacBook Pro'));
      await after(tester, kCheckSettles);
      expect(check.hearsOthers, isTrue);
    });
  });

  group('who is heard', () {
    timed('every device once, by its name, each with what it is to '
        'this one; this device itself is not in the list', (tester) async {
      unawaited(check.run());
      await after(tester);
      air
        ..add(sight('mac-0002', 'MacBook Pro'))
        ..add(sight('p-0001', 'Pixel 8'))
        ..add(sight('x-0009', 'iPad', tag: 'ffffffffffffffff'))
        ..add(sight('n-0007', 'Windows laptop', setUp: false, tag: null))
        ..add(sight('o-0005', 'Old Mac', version: null, tag: null))
        ..add(
          sight(
            'mac-0002',
            'MacBook Pro',
            host: '192.168.1.21',
            announced: false,
          ),
        );
      await after(tester);
      expect(
        [for (final h in check.heard) (h.name, h.kind)],
        [
          ('iPad', HeardKind.notAdded),
          ('MacBook Pro', HeardKind.yours),
          ('Old Mac', HeardKind.version1),
          ('Windows laptop', HeardKind.notSetUp),
        ],
      );
      final mac = check.heard[1];
      // Both ways it was heard; the address that answered is kept.
      expect(
        (mac.announced, mac.answered, mac.host),
        (true, true, '192.168.1.21'),
      );
    });

    timed('the pictures are of everybody heard and this device, and '
        'another device\'s check gives the same ones', (tester) async {
      unawaited(check.run());
      await after(tester);
      expect(check.fruits, fruitsOf(['p-0001']));
      air
        ..add(sight('mac-0002', 'MacBook Pro'))
        ..add(sight('x-0009', 'iPad', tag: 'ffffffffffffffff'));
      await after(tester);
      final here = check.fruits;
      expect(here, fruitsOf(['p-0001', 'mac-0002', 'x-0009']));

      // The Mac hears the phone and the iPad, in another order, the phone
      // only when asked.
      final onMac = ConnectionCheck(
        vpn: () async => const VpnState(false),
        hear: () => Stream.fromIterable([
          sight('x-0009', 'iPad', tag: 'ffffffffffffffff'),
          sight('p-0001', 'Pixel 8', announced: false),
          sight('mac-0002', 'MacBook Pro'),
        ]),
        ownAddresses: () async => const [],
        me: () => const Peer(id: 'mac-0002', name: 'MacBook Pro'),
        tag: () => mine,
        listening: () => true,
      );
      unawaited(onMac.run());
      await after(tester);
      expect(onMac.fruits, here);
      onMac.dispose();
    });

    timed('it is still listening until the list has stood still for '
        'three seconds; a new device starts the wait again', (tester) async {
      expect(kCheckSettles, const Duration(seconds: 3));
      unawaited(check.run());
      await after(tester);
      expect(check.settled, isFalse);
      await after(tester, const Duration(seconds: 2));
      air.add(sight('mac-0002', 'MacBook Pro'));
      await after(tester, const Duration(seconds: 2));
      expect(check.settled, isFalse);
      // The same device again changes nothing.
      air.add(sight('mac-0002', 'MacBook Pro'));
      await after(tester, const Duration(seconds: 1));
      expect(check.settled, isTrue);
      final before = told;
      air.add(sight('x-0009', 'iPad'));
      await after(tester);
      expect(check.settled, isFalse);
      expect(told, greaterThan(before));
      await after(tester, kCheckSettles);
      expect(check.settled, isTrue);
    });

    timed('with devices that keep coming it stops waiting after '
        'fifteen seconds', (tester) async {
      expect(kCheckWaitsAtMost, const Duration(seconds: 15));
      unawaited(check.run());
      await after(tester);
      for (var i = 0; i < 8; i++) {
        air.add(sight('d-000$i', 'Device $i'));
        await after(tester, const Duration(seconds: 2));
      }
      expect(check.settled, isTrue);
      expect(check.heard, hasLength(8));
    });

    timed('Check again starts from nothing, and leaves the first '
        'listening', (tester) async {
      unawaited(check.run());
      await after(tester);
      final first = air;
      first.add(sight('mac-0002', 'MacBook Pro'));
      await after(tester, kCheckSettles);
      check.answer(true);
      unawaited(check.run());
      await after(tester);
      expect(first.hasListener, isFalse);
      expect(hearings, 2);
      expect(check.heard, isEmpty);
      expect((check.settled, check.matches), (false, null));
    });

    timed('leaving the page leaves the listening', (tester) async {
      final other = build();
      unawaited(other.run());
      await after(tester);
      final listenedTo = air;
      expect(listenedTo.hasListener, isTrue);
      other.dispose();
      await after(tester, kCheckWaitsAtMost);
      expect(listenedTo.hasListener, isFalse);
    });
  });

  timed('the user\'s answer is kept: they match, or they differ', (
    tester,
  ) async {
    unawaited(check.run());
    await after(tester);
    expect(check.matches, isNull);
    check.answer(true);
    expect(check.matches, isTrue);
    check.answer(false);
    expect(check.matches, isFalse);
  });

  group('the report', () {
    const head = ReportHead(
      version: '2.1.0 (9)',
      system: 'android 14',
      device: 'phone',
      language: 'ru',
      running: Duration(hours: 2, minutes: 5),
      saved: [
        Peer(id: 'mac-0002', name: 'MacBook Pro'),
        Peer(id: 'ipad-0003', name: 'iPad'),
      ],
    );

    Future<String> report(WidgetTester tester) async {
      unawaited(check.run());
      await after(tester);
      air
        ..add(sight('mac-0002', 'MacBook Pro'))
        ..add(sight('mac-0002', 'MacBook Pro', announced: false))
        ..add(sight('n-0007', 'Windows laptop', setUp: false, tag: null));
      await after(tester, kCheckSettles);
      check.answer(false);
      clock = clock.add(const Duration(seconds: 9));
      return check.report(head);
    }

    timed('a summary first, then who was heard and how, the saved '
        'devices that were not, and the events, oldest first', (tester) async {
      events.searchStarted();
      final text = await report(tester);
      final hash = censusHash(['p-0001', 'mac-0002', 'n-0007']).substring(0, 8);
      expect(
        text,
        'File Syncer 2.1.0 (9) · android 14 · phone · language ru\n'
        'Report made 2026-12-13 14:05:09 · app running for 2 h 05 min · '
        'checked at 14:05:00\n'
        '\n'
        'SUMMARY\n'
        'VPN: off (no tunnel)\n'
        'Local addresses: 192.168.1.23 (wifi, wlan0)\n'
        'Set up (has a key): yes\n'
        'Listening on port 8765: yes\n'
        'Hears other devices: yes\n'
        'Pictures: ${[for (final f in check.fruits) f.name].join(', ')} '
        '(hash $hash, settled)\n'
        'User\'s answer: differ\n'
        'Verdict shown: the devices do not hear each other: different '
        'networks, the router keeps them apart, a firewall, or the app is '
        'closed there\n'
        '\n'
        'DEVICES HEARD: 2\n'
        '- MacBook Pro · id mac-0002 · yours · protocol 2 · '
        '192.168.1.20:8765 · announcement and direct answer · first '
        '14:05:00, last 14:05:00\n'
        '- Windows laptop · id n-0007 · not set up · protocol 2 · '
        '192.168.1.20:8765 · announcement · first 14:05:00, last 14:05:00\n'
        'SAVED DEVICES NOT HEARD: 1\n'
        '- iPad — not heard (id ipad-0003)\n'
        '\n'
        'EVENTS OF THE LAST HOUR (oldest first): 7\n'
        '14:05:00 Search started\n'
        '14:05:00 Check connection: started\n'
        '14:05:00 VPN: off\n'
        '14:05:00 Addresses: 192.168.1.23 (wifi, wlan0)\n'
        '14:05:00 Heard: MacBook Pro (192.168.1.20), yours, announcement\n'
        '14:05:00 Heard: MacBook Pro (192.168.1.20), yours, announcement and '
        'direct answer\n'
        '14:05:00 Heard: Windows laptop (192.168.1.20), not set up, '
        'announcement\n',
      );
    });

    timed('a listening problem, no address and no answer yet are '
        'said in the summary', (tester) async {
      addresses = [];
      listening = false;
      unawaited(check.run());
      await after(tester);
      final text = check.report(
        const ReportHead(
          version: '2.1.0 (9)',
          system: 'windows',
          device: 'PC',
          language: 'en',
          running: Duration(minutes: 3),
          problem: 'Port 8765 is in use',
        ),
      );
      expect(text, contains('Local addresses: none\n'));
      expect(
        text,
        contains('Listening on port 8765: no (Port 8765 is in use)\n'),
      );
      expect(text, contains('Hears other devices: still listening\n'));
      expect(text, contains('still listening)\n'));
      expect(text, contains('User\'s answer: not answered\n'));
      expect(
        text,
        contains(
          'Verdict shown: this device has no address on Wi-Fi or cable\n',
        ),
      );
      expect(text, contains('SAVED DEVICES NOT HEARD: 0\n'));
      expect(text, contains('app running for 0 h 03 min'));
    });

    timed('a VPN that stopped the check is all it can say, and that '
        'the user went on is said too', (tester) async {
      vpn = const VpnState(true, how: 'interface utun4');
      unawaited(check.run());
      await after(tester);
      var text = check.report(head);
      expect(text, contains('VPN: seems on (a guess) (interface utun4)\n'));
      expect(text, contains('The check stopped at the VPN'));
      expect(text, contains('Verdict shown: stopped at the VPN'));
      expect(text, isNot(contains('Pictures')));
      expect(text, isNot(contains('DEVICES HEARD')));
      check.continueWithVpn();
      await after(tester, kCheckSettles);
      text = check.report(head);
      expect(
        text,
        contains(
          'VPN: seems on (a guess) (interface utun4); the user pressed '
          '"The VPN is off: continue"\n',
        ),
      );
      expect(text, contains('DEVICES HEARD: 0\n'));
    });

    timed('it stays under three hundred lines, and says how many '
        'events it left out', (tester) async {
      events = EventLog(now: () => clock);
      check = make();
      for (var i = 0; i < 450; i++) {
        events.sendEnded('Device $i', 'done');
      }
      unawaited(check.run());
      await after(tester);
      for (var i = 0; i < 40; i++) {
        air.add(sight('d-00$i', 'Device $i'));
      }
      await after(tester, kCheckSettles);
      final text = check.report(head);
      expect('\n'.allMatches(text).length, lessThan(300));
      expect(text, contains(' older events left out)\n'));
      expect(text, contains('DEVICES HEARD: 40\n'));
    });

    timed('holds no key, no bearer, no tag of this device, no six '
        'digits, no file name and no sent text, whatever a device calls '
        'itself and whatever was sent', (tester) async {
      final secrets = [testKey.encode(), testKey.bearer, '418205', '418 205'];
      unawaited(check.run());
      await after(tester);
      for (final (i, secret) in secrets.indexed) {
        air.add(sight('s-000$i', 'Phone $secret'));
        events
          ..sendEnded(secret, 'notFound')
          ..arrivalEnded(secret, saved: 1, count: 1, bytes: 5, how: 'saved')
          ..searchEnded([
            FoundDevice(
              peer: Peer(id: 's-000$i', name: secret),
              address: Uri.parse('https://192.168.1.2$i:8765'),
            ),
          ])
          ..checked('s-000$i', '192.168.1.2$i', CheckOutcome.refused);
      }
      await after(tester, kCheckSettles);
      final text = check.report(
        ReportHead(
          version: '2.1.0 (9)',
          system: 'android 14',
          device: 'phone',
          language: 'en',
          running: const Duration(minutes: 1),
          problem: 'Cannot save to ${secrets[0]}',
          saved: [for (final s in secrets) Peer(id: 'x-1', name: s)],
        ),
      );
      for (final secret in secrets) {
        expect(text, isNot(contains(secret)), reason: secret);
      }
      expect(text, contains('[hidden]'));
      // This device's own tag is public on the network, and still not in it.
      expect(text, isNot(contains(mine)));
    });
  });
}
