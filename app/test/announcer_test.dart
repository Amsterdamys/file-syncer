import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/announcer.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'fakes.dart';

void main() {
  const me = Peer(id: 'mac1', name: "Jordan's Mac ü");
  const registered =
      'Got a reply for service x: Name now registered and active';
  late FakeDnsSd dnsSd;
  late DnsSdAnnouncer announcer;
  late List<bool> states;

  setUp(() {
    dnsSd = FakeDnsSd();
    states = [];
    announcer = DnsSdAnnouncer(
      run: dnsSd.call,
      retryEvery: const Duration(milliseconds: 50),
      log: (_) {},
    );
  });
  tearDown(() => announcer.stop());

  Future<void> start([Peer who = me, bool joining = false]) => announcer.start(
    me: who,
    tag: 'tag1',
    joining: joining,
    port: 8765,
    onState: states.add,
  );

  test('dnsSdArguments: the id as the name, attributes as k=v', () {
    expect(dnsSdArguments(port: 8765, name: 'mac1', txt: {'name': 'A%20B'}), [
      '-R',
      'mac1',
      '_screensync._tcp',
      'local',
      '8765',
      'name=A%20B',
    ]);
    expect(dnsSdArguments(port: 1, name: 'x'), [
      '-R',
      'x',
      '_screensync._tcp',
      'local',
      '1',
    ]);
  });

  test('starts dns-sd with the id as the name and the encoded name as an '
      'attribute', () async {
    await start();
    final call = dnsSd.calls.single;
    expect((call.port, call.name), (8765, 'mac1'));
    expect(call.txt, announcement(me, 'tag1', false));
    expect(states, isEmpty, reason: 'not known to be findable yet');
  });

  test('both announcers announce v 2 and the circle, no code', () async {
    // The text of an announcement is made in one place for both announcers
    // (the Bonjour one needs a plugin, which a test cannot run).
    expect(announcement(me, 'tag1', false), {
      'name': "Jordan's%20Mac%20%C3%BC",
      'v': '2',
      'circle': 'tag1',
      // It keeps the folders of the files it is sent.
      'folders': '1',
      // It answers the check for duplicates.
      'check': '1',
    });
    await start();
    expect(dnsSd.calls.single.txt, announcement(me, 'tag1', false));
    expect(dnsSd.calls.single.txt.containsKey('code'), isFalse);
  });

  test('a device says what type it is, in a short attribute that a '
      'version from before passes by; a type that is not known is not '
      'said', () async {
    expect(announcement(me, 'tag1', false, type: DeviceType.pc)['type'], 'pc');
    expect(
      announcement(me, 'tag1', true, type: DeviceType.tablet)['type'],
      'tablet',
    );
    expect(
      announcement(me, 'tag1', false, type: DeviceType.phone)['type'],
      'phone',
    );
    expect(
      announcement(
        me,
        'tag1',
        false,
        type: DeviceType.unknown,
      ).containsKey('type'),
      isFalse,
    );
    // Without a key it says only that it is not set up.
    expect(
      announcement(me, null, false, type: DeviceType.pc).containsKey('type'),
      isFalse,
    );
    await announcer.start(
      me: me,
      tag: 'tag1',
      joining: false,
      type: DeviceType.tablet,
      port: 8765,
      onState: states.add,
    );
    expect(dnsSd.calls.single.txt['type'], 'tablet');
  });

  test('a device without a key announces that it is not set up: its name '
      'and the version, no circle and no adding', () async {
    expect(announcement(me, null, false), {
      'name': "Jordan's%20Mac%20%C3%BC",
      'v': '2',
      'setup': '0',
    });
    // Nothing can be added to a device that has no key.
    expect(announcement(me, null, true).containsKey('join'), isFalse);
    expect(announcement(me, 'tag1', false).containsKey('setup'), isFalse);
  });

  test('join 1 only while joining', () async {
    expect(announcement(me, 'tag1', false).containsKey('join'), isFalse);
    expect(announcement(me, 'tag1', true)['join'], '1');
    await start(me, true);
    expect(dnsSd.calls.last.txt['join'], '1');
    await start(me, false);
    expect(dnsSd.calls.last.txt.containsKey('join'), isFalse);
  });

  test('"Name now registered and active" → findable', () async {
    await start();
    dnsSd.started.single.say(registered);
    await pumpEventQueue();
    expect(states, [true]);
  });

  test('a line with "failed" → not findable', () async {
    await start();
    dnsSd.started.single.say('DNSService call failed -65570');
    await pumpEventQueue();
    expect(states, [false]);
  });

  test('the child exiting → not findable, started again after '
      'retryEvery', () async {
    await start();
    dnsSd.started[0].exit(1);
    await eventually(() => dnsSd.started.length == 2);
    expect(states, [false]);
    expect(dnsSd.calls[1].name, 'mac1');
    dnsSd.started[1].say(registered);
    await pumpEventQueue();
    expect(states, [false, true]);
  });

  test('start again → the old child is killed, one child runs', () async {
    await start();
    await start(const Peer(id: 'mac1', name: 'Desk'));
    expect(dnsSd.started[0].killed, isTrue);
    expect(dnsSd.started[1].killed, isFalse);
    expect(
      dnsSd.calls[1].txt,
      announcement(const Peer(id: 'mac1', name: 'Desk'), 'tag1', false),
    );
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(
      dnsSd.started,
      hasLength(2),
      reason:
          'the killed child is not '
          'restarted',
    );
    expect(states, isEmpty, reason: 'the old child\'s end is not a problem');
  });

  test('stop kills the child and nothing restarts', () async {
    await start();
    await announcer.stop();
    expect(dnsSd.started.single.killed, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(dnsSd.started, hasLength(1));
    expect(states, isEmpty);
  });

  test('dns-sd can\'t be started → not findable, tried again', () async {
    dnsSd.failures = 1;
    await start();
    expect(states, [false]);
    await eventually(() => dnsSd.started.length == 1);
    expect(dnsSd.calls, hasLength(2));
  });

  test('stop right after start → dns-sd is never started', () async {
    final starting = start();
    await announcer.stop();
    await starting;
    expect(dnsSd.calls, isEmpty);
  });

  test('stop while dns-sd is coming up → that child is killed at '
      'once', () async {
    final hold = dnsSd.hold = Completer<void>();
    final starting = start();
    await pumpEventQueue();
    expect(dnsSd.calls, hasLength(1));
    await announcer.stop();
    hold.complete();
    await starting;
    expect(dnsSd.started.single.killed, isTrue);
    expect(states, isEmpty);
  });
}
