import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/census.dart';
import 'package:screensync/src/events.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/vpn.dart';
import 'package:screensync_protocol/protocol.dart';

import 'tls_helpers.dart';

FoundDevice found(String id, String name, {String host = '192.168.1.20'}) =>
    FoundDevice(
      peer: Peer(id: id, name: name),
      address: Uri.parse('https://$host:8765'),
    );

void main() {
  late DateTime clock;
  late EventLog log;

  setUp(() {
    clock = DateTime(2026, 12, 13, 14);
    log = EventLog(now: () => clock);
  });

  List<String> lines() => [for (final e in log.recent) e.text];

  test('a search is written down: its start, what it found and where, and '
      'what it no longer finds', () {
    log.searchStarted();
    log.searchEnded([
      found('mac-0002', 'MacBook Pro'),
      found('p-0001', 'iPad'),
    ]);
    clock = clock.add(const Duration(minutes: 1));
    log.searchStarted();
    log.searchEnded([found('p-0001', 'iPad')]);
    expect(lines(), [
      'Search started',
      'Search ended: 2 found: MacBook Pro (192.168.1.20), iPad (192.168.1.20)',
      'Search started',
      'Search ended: 1 found: iPad (192.168.1.20)',
      'No longer found: MacBook Pro',
    ]);
    expect(log.recent.first.at, DateTime(2026, 12, 13, 14));
  });

  test('how a send ended, to whom, and whether a VPN seemed on', () {
    log.sendEnded('MacBook Pro', 'done');
    log.sendEnded('iPad', 'notFound', vpn: true);
    expect(lines(), [
      'Send to MacBook Pro: done',
      'Send to iPad: notFound (a VPN seemed on)',
    ]);
  });

  test('the VPN is written down when it changes, not each time it is '
      'looked at', () {
    log.vpn(const VpnState(false));
    log.vpn(const VpnState(false));
    log.vpn(const VpnState(true));
    log.vpn(const VpnState(true, certain: true));
    log.vpn(const VpnState(false));
    expect(lines(), [
      'VPN: off',
      'VPN: seems on (a guess)',
      'VPN: on',
      'VPN: off',
    ]);
  });

  test('a device heard by Check connection, once for each way it is', () {
    const heard = Heard(
      id: 'p-0001',
      name: 'Pixel 8',
      kind: HeardKind.notAdded,
      host: '192.168.1.23',
      announced: true,
      answered: false,
    );
    log.heard(heard);
    log.heard(heard);
    expect(lines(), ['Heard: Pixel 8 (192.168.1.23), not added, announcement']);
    // Heard another way too: that is news. A new check says it all again.
    log.heard(
      const Heard(
        id: 'p-0001',
        name: 'Pixel 8',
        kind: HeardKind.notAdded,
        host: '192.168.1.23',
        announced: true,
        answered: true,
      ),
    );
    log.checkStarted();
    log.heard(heard);
    expect(lines().sublist(1), [
      'Heard: Pixel 8 (192.168.1.23), not added, announcement and direct '
          'answer',
      'Check connection: started',
      'Heard: Pixel 8 (192.168.1.23), not added, announcement',
    ]);
  });

  test('a file that cannot be sent again says why, never which', () {
    log.resendUnreadable(copy: true, there: false, error: 2);
    log.resendUnreadable(copy: false, there: true, error: 13);
    log.resendUnreadable(copy: false, there: true);
    expect(lines(), [
      'Resend: a file cannot be read (the copy made for sending, '
          'not there, error 2)',
      'Resend: a file cannot be read (its own path, there, error 13)',
      'Resend: a file cannot be read (its own path, there, no error number)',
    ]);
  });

  test('a send says how much went, never what; an arrival the same', () {
    log.sendEnded('MacBook Pro', 'done', files: 3, bytes: 4200000);
    log.sendEnded('MacBook Pro', 'declined', text: true);
    log.arrivalEnded(
      'Pixel 8',
      saved: 2,
      count: 3,
      bytes: 1250000,
      how: 'interrupted',
    );
    expect(lines(), [
      'Send to MacBook Pro: done (3 files, 4.2 MB)',
      'Send to MacBook Pro: declined (a text)',
      'Arrival from Pixel 8: interrupted, 2 of 3 files saved, 1.3 MB',
    ]);
  });

  test('how a search heard, how long it took, and each check of an '
      'announced device', () {
    log.searchHeard(announced: 2, answered: 1);
    log.searchEnded(const [], took: const Duration(milliseconds: 3040));
    log.checked('0123456789abcdef', '192.168.1.20', CheckOutcome.proved);
    log.checked('0123456789abcdef', '192.168.1.20', CheckOutcome.refused);
    log.checked('0123456789abcdef', '192.168.1.20', CheckOutcome.noAnswer);
    expect(lines(), [
      'Search heard: 2 announced, 1 answered directly',
      'Search ended in 3.0 s: 0 found',
      'Check of 0123456789abcdef at 192.168.1.20: proved',
      'Check of 0123456789abcdef at 192.168.1.20: certificate refused or no '
          'TLS',
      'Check of 0123456789abcdef at 192.168.1.20: no answer',
    ]);
  });

  test('the device\'s own state: addresses when they change, listening, '
      'adding, the key', () {
    const wifi = LocalAddress('192.168.1.23', 'wlan0', NetKind.wifi);
    log.addresses([wifi]);
    log.addresses([wifi]);
    log.addresses(const []);
    log.listening(8765);
    log.portBusy(8765);
    log.notSetUp(8765);
    log.stoppedListening();
    log.addingOpened();
    log.deviceAdded();
    log.addingClosed();
    log.keyChanged(first: true);
    log.keyChanged(first: false);
    expect(lines(), [
      'Addresses: 192.168.1.23 (wifi, wlan0)',
      'Addresses: none',
      'Listening on port 8765',
      'Cannot listen: port 8765 is taken',
      'Not set up: answering on port 8765, accepting nothing',
      'Stopped listening',
      'Add another device: opened',
      'Add another device: a device was added',
      'Add another device: closed',
      'Key: this device was set up',
      'Key: changed',
    ]);
  });

  test('only the last hour is kept, and no more than so many', () {
    log.searchStarted();
    clock = clock.add(const Duration(minutes: 59));
    log.sendEnded('iPad', 'done');
    expect(lines(), hasLength(2));
    clock = clock.add(const Duration(minutes: 2));
    expect(lines(), ['Send to iPad: done']);

    final small = EventLog(now: () => clock, most: 3);
    for (var i = 0; i < 5; i++) {
      small.sendEnded('Device $i', 'done');
    }
    expect(
      [for (final e in small.recent) e.text],
      [
        'Send to Device 2: done',
        'Send to Device 3: done',
        'Send to Device 4: done',
      ],
    );
    expect(small.leftOut, 2);
    expect(log.leftOut, 0);
  });

  group('nothing secret can be written down', () {
    final key = testKey.encode();
    final secrets = [key, testKey.bearer, '418205', '418 205'];

    test('a key, a bearer and six digits are struck out wherever they '
        'stand, a name included', () {
      for (final secret in secrets) {
        log.searchEnded([
          found('p-0001', secret),
          found('p-0002', 'Phone $secret x', host: '192.168.1.23'),
        ]);
        log.sendEnded(secret, 'done');
        log.sendEnded('to $secret', secret);
        log.heard(
          Heard(
            id: 'p-0003',
            name: 'My $secret',
            kind: HeardKind.yours,
            host: '192.168.1.24',
            announced: true,
            answered: true,
          ),
        );
      }
      final all = lines().join('\n');
      for (final secret in secrets) {
        expect(all, isNot(contains(secret)), reason: secret);
      }
      expect(all, contains('[hidden]'));
      // What may be read stays: addresses, ids, ordinary names.
      expect(all, contains('192.168.1.23'));
    });

    test('ordinary names, addresses, ids and times pass as they are', () {
      for (final plain in [
        'MacBook Pro',
        "Jordan's MacBook Pro",
        'Pixel 8',
        'Xiaomi 11T Pro рабочий телефон 12',
        '192.168.100.200',
        '0123456789abcdef',
        '2026-12-13 14:05:09',
      ]) {
        expect(EventLog.scrub(plain), plain);
      }
    });

    test('a name cannot start a line of its own', () {
      log.sendEnded('iPad\nSend to Mac: done', 'done');
      expect(lines().single, 'Send to iPad Send to Mac: done: done');
    });
  });
}
