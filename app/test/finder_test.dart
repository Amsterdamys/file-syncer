import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/announcer.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync_protocol/protocol.dart';

FoundDevice device(String id, String name, [String host = '192.168.1.23']) =>
    FoundDevice(
      peer: Peer(id: id, name: name),
      address: Uri.parse('https://$host:8765'),
    );

void main() {
  group('macUri', () {
    test('prefers IPv4', () {
      expect(
        macUri(['fe80::1', '192.168.1.23'], 8765),
        Uri.parse('https://192.168.1.23:8765'),
      );
    });

    test('IPv6 only', () {
      expect(macUri(['fd00::5'], 8765).toString(), 'https://[fd00::5]:8765');
    });

    test('skips garbage', () {
      expect(
        macUri(['', 'nonsense', '10.0.0.7'], 8765),
        Uri.parse('https://10.0.0.7:8765'),
      );
    });

    test('skips link-local IPv6, which needs a zone to connect', () {
      expect(macUri(['fe80::1'], 8765), isNull);
      expect(
        macUri(['fe80::1', 'fd00::5'], 8765).toString(),
        'https://[fd00::5]:8765',
      );
    });

    test('skips this machine\'s own loopback addresses', () {
      expect(
        macUri(['::1', 'fe80::1%lo0', '127.0.0.1', '192.168.0.12'], 8765),
        Uri.parse('https://192.168.0.12:8765'),
      );
      expect(macUri(['::1', '127.0.0.1'], 8765), isNull);
    });

    test('nothing → null', () {
      expect(macUri([], 8765), isNull);
    });
  });

  group('foundFrom', () {
    test('a device that announces it is not set up is nobody\'s: not of '
        'this circle, not an old one, not one that adds (as version 2.0.0 '
        'reads it too)', () {
      const bare = {'name': 'Pixel%208', 'v': '2', 'setup': '0'};
      expect(
        foundFrom(
          name: '0123456789abcdef',
          attributes: bare,
          hostAddresses: const ['192.168.1.23'],
          port: 8765,
          tag: 'tag1',
          oldTag: 'old1',
        ),
        isNull,
      );
      expect(
        joiningFrom(
          name: '0123456789abcdef',
          attributes: bare,
          hostAddresses: const ['192.168.1.23'],
          port: 8765,
        ),
        isNull,
      );
    });

    test('the id is the service\'s name, the display name is decoded', () {
      final found = foundFrom(
        name: 'fedcba9876543210',
        attributes: {'name': "Jordan's%20Phone%20%C3%BC"},
        hostAddresses: ['fe80::a0b0:41ff:fe98:2b92%en0', '192.168.0.20'],
        port: 8765,
      )!;
      expect(
        found.peer,
        const Peer(id: 'fedcba9876543210', name: "Jordan's Phone ü"),
      );
      expect(found.address, Uri.parse('https://192.168.0.20:8765'));
    });

    test('a device that announces that it keeps folders is known to; one '
        'that says nothing of it (2.1.2 and older) is not', () {
      FoundDevice read(Map<String, String> attributes) => foundFrom(
        name: '0123456789abcdef',
        attributes: attributes,
        hostAddresses: ['10.0.0.7'],
        port: 8765,
        tag: 'tag1',
      )!;
      const old = {'name': 'Pixel%208', 'v': '2', 'circle': 'tag1'};
      expect(read(old).folders, isFalse);
      expect(read({...old, 'folders': '1'}).folders, isTrue);
      // Anything else is not a yes.
      expect(read({...old, 'folders': '0'}).folders, isFalse);
      expect(read({...old, 'folders': ''}).folders, isFalse);
      // What a device of today announces is read by the rules of 2.1.2
      // (`v`, `circle`, `name`, `join`): the new key changes none of them.
      final now = announcement(
        const Peer(id: '0123456789abcdef', name: 'Pixel 8'),
        'tag1',
        false,
      );
      expect(
        {...now}
          ..remove('folders')
          ..remove('check'),
        old,
      );
      expect(read(now).folders, isTrue);
    });

    test('a device that announces that it can check for duplicates is '
        'known to; one that says nothing of it cannot be asked', () {
      FoundDevice read(Map<String, String> attributes) => foundFrom(
        name: '0123456789abcdef',
        attributes: attributes,
        hostAddresses: ['10.0.0.7'],
        port: 8765,
        tag: 'tag1',
      )!;
      const old = {'name': 'Pixel%208', 'v': '2', 'circle': 'tag1'};
      expect(read(old).checks, isFalse);
      expect(read({...old, 'folders': '1'}).checks, isFalse);
      expect(read({...old, 'check': '1'}).checks, isTrue);
      expect(read({...old, 'check': '0'}).checks, isFalse);
      final now = announcement(
        const Peer(id: '0123456789abcdef', name: 'Pixel 8'),
        'tag1',
        false,
      );
      expect(now['check'], '1');
      expect(read(now).checks, isTrue);
      // A device that is not set up takes no files, and says nothing.
      expect(
        announcement(
          const Peer(id: '0123456789abcdef', name: 'Pixel 8'),
          null,
          false,
        ).containsKey('check'),
        isFalse,
      );
    });

    test('the type a device announces is read: one of the three; an '
        'announcement from before types, or another word, is not known', () {
      FoundDevice read(Map<String, String> attributes) => foundFrom(
        name: '0123456789abcdef',
        attributes: attributes,
        hostAddresses: ['10.0.0.7'],
        port: 8765,
        tag: 'tag1',
      )!;
      // As 2.1.2 and the version after it announce.
      const old = {'name': 'Pixel%208', 'v': '2', 'circle': 'tag1'};
      expect(read(old).type, DeviceType.unknown);
      expect(read({...old, 'folders': '1'}).type, DeviceType.unknown);
      expect(read({...old, 'type': 'phone'}).type, DeviceType.phone);
      expect(read({...old, 'type': 'tablet'}).type, DeviceType.tablet);
      expect(read({...old, 'type': 'pc'}).type, DeviceType.pc);
      for (final word in ['', 'watch', 'PC', 'unknown', '1']) {
        expect(read({...old, 'type': word}).type, DeviceType.unknown);
      }
      // What a device of today announces is still read by the old rules.
      final now = announcement(
        const Peer(id: '0123456789abcdef', name: 'Pixel 8'),
        'tag1',
        false,
        type: DeviceType.tablet,
      );
      expect(
        {...now}
          ..remove('folders')
          ..remove('check')
          ..remove('type'),
        old,
      );
      expect(read(now).type, DeviceType.tablet);
      expect(read(now).peer.name, 'Pixel 8');
    });

    test('a device with Add another device open says its type too', () {
      final found = joiningFrom(
        name: '0123456789abcdef',
        attributes: const {
          'name': 'iPad',
          'v': '2',
          'join': '1',
          'type': 'tablet',
        },
        hostAddresses: ['10.0.0.7'],
        port: 8765,
      )!;
      expect(found.type, DeviceType.tablet);
    });

    test('without the attribute the id stands in for the name', () {
      final found = foundFrom(
        name: '0123456789abcdef',
        attributes: {},
        hostAddresses: ['10.0.0.7'],
        port: 8765,
      )!;
      expect(
        found.peer,
        const Peer(id: '0123456789abcdef', name: '0123456789abcdef'),
      );
    });

    test('a service whose name is not a device id is not a device: the app '
        'before devices had names announced itself as "screensync"', () {
      for (final name in ['screensync', 'fedcba9876543210 (2)', 'Printer']) {
        expect(
          foundFrom(
            name: name,
            attributes: {'name': 'Mac'},
            hostAddresses: ['10.0.0.7'],
            port: 8765,
          ),
          isNull,
          reason: name,
        );
      }
    });

    test('with a tag asked for, only a device announcing that tag is one: '
        'not one with another code, nor one from before there were codes', () {
      FoundDevice? found(Map<String, String> attributes) => foundFrom(
        name: 'fedcba9876543210',
        attributes: attributes,
        hostAddresses: ['10.0.0.7'],
        port: 8765,
        tag: 'aaaa',
      );
      expect(
        found({'name': 'Mac', 'v': '2', 'circle': 'aaaa'})?.peer.name,
        'Mac',
      );
      expect(found({'name': 'Mac', 'v': '2', 'circle': 'bbbb'}), isNull);
      expect(found({'name': 'Mac'}), isNull);
    });

    group('with a tag and the old code\'s tag', () {
      FoundDevice? found(Map<String, String> attributes, {String? oldTag}) =>
          foundFrom(
            name: 'fedcba9876543210',
            attributes: attributes,
            hostAddresses: ['10.0.0.7'],
            port: 8765,
            tag: 'aaaa',
            oldTag: oldTag,
          );

      test('a v 2 device of this circle is found, over https', () {
        final device = found({'name': 'Mac', 'v': '2', 'circle': 'aaaa'})!;
        expect(device.outdated, isFalse);
        expect(device.address, Uri.parse('https://10.0.0.7:8765'));
      });

      test('another circle is not', () {
        expect(
          found({'name': 'Mac', 'v': '2', 'circle': 'bbbb'}, oldTag: 'cccc'),
          isNull,
        );
      });

      test('a 1.x device with the old code\'s tag is found as outdated', () {
        final device = found({'name': 'Mac', 'code': 'cccc'}, oldTag: 'cccc')!;
        expect(device.outdated, isTrue);
        expect(device.peer.name, 'Mac');
      });

      test('a 1.x device with another code is not', () {
        expect(found({'name': 'Mac', 'code': 'dddd'}, oldTag: 'cccc'), isNull);
      });

      test('a device without the old tag rule (oldTag null) never shows as '
          'outdated', () {
        expect(found({'name': 'Mac', 'code': 'cccc'}), isNull);
        expect(found({'name': 'Mac'}), isNull);
      });

      test('a version 2 device never counts by a code', () {
        expect(
          found({'name': 'Mac', 'v': '2', 'code': 'cccc'}, oldTag: 'cccc'),
          isNull,
        );
      });
    });

    group('joiningFrom', () {
      FoundDevice? joining(Map<String, String> attributes) => joiningFrom(
        name: 'fedcba9876543210',
        attributes: attributes,
        hostAddresses: ['10.0.0.7'],
        port: 8765,
      );

      test('takes any circle with join 1, and nothing without it', () {
        expect(
          joining({'name': 'Mac', 'v': '2', 'circle': 'x', 'join': '1'})!
              .peer
              .name,
          'Mac',
        );
        expect(
          joining({'name': 'Mac', 'v': '2', 'circle': 'y', 'join': '1'}),
          isNotNull,
        );
        expect(joining({'name': 'Mac', 'v': '2', 'circle': 'x'}), isNull);
        expect(
          joining({'name': 'Mac', 'v': '2', 'circle': 'x', 'join': '0'}),
          isNull,
        );
        // A 1.x device has no such thing.
        expect(joining({'name': 'Mac', 'join': '1'}), isNull);
      });

      test('not a service that is no device', () {
        expect(
          joiningFrom(
            name: 'Printer',
            attributes: {'v': '2', 'join': '1'},
            hostAddresses: ['10.0.0.7'],
            port: 8765,
          ),
          isNull,
        );
      });
    });

    test('no usable address → null', () {
      expect(
        foundFrom(
          name: 'fedcba9876543210',
          attributes: {},
          hostAddresses: ['fe80::1'],
          port: 8765,
        ),
        isNull,
      );
    });

    test('an empty name → null', () {
      expect(
        foundFrom(
          name: '',
          attributes: {},
          hostAddresses: ['10.0.0.7'],
          port: 8765,
        ),
        isNull,
      );
    });
  });

  group('collect', () {
    test('drops this device, keeps the latest per id, sorts by name', () async {
      final found = Stream.fromIterable([
        device('me', 'This Mac'),
        device('p2', 'tablet'),
        device('p1', 'Phone', '192.168.1.5'),
        device('p3', 'Phone'),
        device('p1', 'Phone renamed', '192.168.1.6'),
      ]);
      final list = await collect(
        found,
        self: 'me',
        timeout: const Duration(milliseconds: 100),
      );
      expect(list.map((d) => (d.peer.id, d.peer.name)), [
        ('p3', 'Phone'),
        ('p1', 'Phone renamed'),
        ('p2', 'tablet'),
      ]);
      expect(list[1].address, Uri.parse('https://192.168.1.6:8765'));
    });

    test('ends after the timeout with what it has, and stops '
        'listening', () async {
      var cancelled = false;
      final source = StreamController<FoundDevice>(
        onCancel: () => cancelled = true,
      );
      source.add(device('p1', 'Phone'));
      final sw = Stopwatch()..start();
      final list = await collect(
        source.stream,
        self: 'me',
        timeout: const Duration(milliseconds: 100),
      );
      expect(list.single.peer.id, 'p1');
      expect(sw.elapsedMilliseconds, inInclusiveRange(90, 600));
      expect(cancelled, isTrue);
    });

    test('one that is stopped ends at once with what it has, and stops '
        'listening', () async {
      var cancelled = false;
      final source = StreamController<FoundDevice>(
        onCancel: () => cancelled = true,
      );
      source.add(device('p1', 'Phone'));
      final stop = Completer<void>();
      final sw = Stopwatch()..start();
      final listing = collect(
        source.stream,
        self: 'me',
        timeout: const Duration(seconds: 5),
        stop: stop.future,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      stop.complete();
      final list = await listing;
      expect(list.single.peer.id, 'p1');
      expect(sw.elapsedMilliseconds, lessThan(1000));
      expect(cancelled, isTrue);
    });

    test('a stop that fails stops it as one that completes, with what it '
        'has, and no error escapes', () async {
      var cancelled = false;
      final source = StreamController<FoundDevice>(
        onCancel: () => cancelled = true,
      );
      source.add(device('p1', 'Phone'));
      final stop = Completer<void>();
      final sw = Stopwatch()..start();
      final listing = collect(
        source.stream,
        self: 'me',
        timeout: const Duration(seconds: 5),
        stop: stop.future,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      stop.completeError(StateError('the stop failed'));
      final list = await listing;
      expect(list.single.peer.id, 'p1');
      expect(sw.elapsedMilliseconds, lessThan(1000));
      expect(cancelled, isTrue);
    });

    test('a search that fails gives what was found so far', () async {
      final source = StreamController<FoundDevice>();
      source
        ..add(device('p1', 'Phone'))
        ..addError(StateError('no network'));
      final list = await collect(
        source.stream,
        self: 'me',
        timeout: const Duration(milliseconds: 100),
      );
      expect(list.single.peer.id, 'p1');
    });
  });

  group('addressOf', () {
    test('returns at the first match without waiting for the '
        'timeout', () async {
      final source = StreamController<FoundDevice>();
      source
        ..add(device('p2', 'Tablet', '192.168.1.9'))
        ..add(device('p1', 'Phone', '192.168.1.5'));
      final sw = Stopwatch()..start();
      final address = await addressOf(
        source.stream,
        'p1',
        timeout: const Duration(seconds: 5),
      );
      expect(address, Uri.parse('https://192.168.1.5:8765'));
      expect(sw.elapsed, lessThan(const Duration(seconds: 1)));
    });

    test('null after the timeout, and the search is stopped', () async {
      var cancelled = false;
      final source = StreamController<FoundDevice>(
        onCancel: () => cancelled = true,
      );
      source.add(device('p2', 'Tablet'));
      final address = await addressOf(
        source.stream,
        'p1',
        timeout: const Duration(milliseconds: 100),
      );
      expect(address, isNull);
      expect(cancelled, isTrue);
    });

    test('a search that ends early → null', () async {
      expect(
        await addressOf(
          const Stream<FoundDevice>.empty(),
          'p1',
          timeout: const Duration(seconds: 5),
        ),
        isNull,
      );
    });
  });

  group('both', () {
    test('brings up what either search finds', () async {
      final found = await both(
        Stream.fromIterable([device('p1', 'Phone', '192.168.1.5')]),
        Stream.fromIterable([device('m1', 'Mac', '192.168.1.9')]),
      ).toList();
      expect(found.map((d) => d.peer.id).toSet(), {'p1', 'm1'});
    });

    test('a device that answered when asked keeps that address: its '
        'announcement may name one that cannot be reached', () async {
      final announced = StreamController<FoundDevice>();
      final asked = StreamController<FoundDevice>();
      final found = <FoundDevice>[];
      final listening = both(announced.stream, asked.stream).listen(found.add);
      asked.add(device('m1', 'Mac', '192.168.1.9'));
      await pumpEventQueue();
      announced.add(device('m1', 'Mac', '172.20.0.1'));
      announced.add(device('p1', 'Phone', '192.168.1.5'));
      await pumpEventQueue();
      expect(found.map((d) => d.address.host), ['192.168.1.9', '192.168.1.5']);
      await listening.cancel();
    });

    test('announced first and then answering: the address that answered '
        'comes last, and the list keeps the last', () async {
      final announced = StreamController<FoundDevice>();
      final asked = StreamController<FoundDevice>();
      final all = collect(
        both(announced.stream, asked.stream),
        self: 'me',
        timeout: const Duration(milliseconds: 100),
      );
      announced.add(device('m1', 'Mac', '172.20.0.1'));
      await pumpEventQueue();
      asked.add(device('m1', 'Mac', '192.168.1.9'));
      expect((await all).single.address.host, '192.168.1.9');
    });

    test(
      'goes on while one of the two runs, and ends when both have',
      () async {
        final announced = StreamController<FoundDevice>();
        final asked = StreamController<FoundDevice>();
        var ended = false;
        final found = <FoundDevice>[];
        both(
          announced.stream,
          asked.stream,
        ).listen(found.add, onDone: () => ended = true);
        await asked.close();
        await pumpEventQueue();
        expect(ended, isFalse);
        announced.add(device('p1', 'Phone'));
        await pumpEventQueue();
        expect(found, hasLength(1));
        await announced.close();
        await pumpEventQueue();
        expect(ended, isTrue);
      },
    );

    test('a listener that leaves ends both searches', () async {
      var announcedEnded = false;
      var askedEnded = false;
      final announced = StreamController<FoundDevice>(
        onCancel: () => announcedEnded = true,
      );
      final asked = StreamController<FoundDevice>(
        onCancel: () => askedEnded = true,
      );
      final listening = both(announced.stream, asked.stream).listen((_) {});
      await pumpEventQueue();
      await listening.cancel();
      expect(announcedEnded, isTrue);
      expect(askedEnded, isTrue);
    });

    test('a search that fails does not end the other', () async {
      final announced = StreamController<FoundDevice>();
      final asked = StreamController<FoundDevice>();
      final found = <FoundDevice>[];
      final listening = both(announced.stream, asked.stream).listen(found.add);
      asked.addError(StateError('no'));
      await pumpEventQueue();
      announced.add(device('p1', 'Phone'));
      await pumpEventQueue();
      expect(found, hasLength(1));
      await listening.cancel();
    });

    test('nothing is searched before somebody listens', () async {
      var started = 0;
      final announced = StreamController<FoundDevice>(
        onListen: () => started++,
      );
      final asked = StreamController<FoundDevice>(onListen: () => started++);
      final stream = both(announced.stream, asked.stream);
      await pumpEventQueue();
      expect(started, 0);
      final listening = stream.listen((_) {});
      await pumpEventQueue();
      expect(started, 2);
      await listening.cancel();
    });
  });
}
