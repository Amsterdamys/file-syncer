import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/census.dart';

const mine = 'a1b2c3d4e5f60718';

Sighting sight(
  String id, {
  String name = 'Pixel 8',
  String? version = '2',
  String? tag = mine,
  bool setUp = true,
  String? host = '192.168.1.23',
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
  group('what a device heard on the network is to this one', () {
    test('yours: version 2 with this device\'s tag', () {
      expect(kindOf(sight('p1'), myTag: mine), HeardKind.yours);
    });

    test('not added: version 2 with another tag, or any tag while this '
        'device has none', () {
      expect(
        kindOf(sight('p1', tag: 'ffffffffffffffff'), myTag: mine),
        HeardKind.notAdded,
      );
      expect(kindOf(sight('p1'), myTag: null), HeardKind.notAdded);
    });

    test('not set up: it says so, or names no circle; never yours, '
        'whatever tag it carries', () {
      expect(
        kindOf(sight('p1', setUp: false, tag: null), myTag: mine),
        HeardKind.notSetUp,
      );
      expect(
        kindOf(sight('p1', setUp: false, tag: mine), myTag: mine),
        HeardKind.notSetUp,
      );
      expect(kindOf(sight('p1', tag: null), myTag: mine), HeardKind.notSetUp);
      expect(kindOf(sight('p1', tag: null), myTag: null), HeardKind.notSetUp);
    });

    test('version 1: anything that does not say version 2', () {
      expect(
        kindOf(sight('p1', version: null, tag: null), myTag: mine),
        HeardKind.version1,
      );
      expect(
        kindOf(sight('p1', version: '1'), myTag: mine),
        HeardKind.version1,
      );
    });
  });

  group('an announcement as a sighting', () {
    Sighting? from(
      Map<String, String> attributes, {
      String name = '00000000000000a1',
    }) => sightingFrom(
      name: name,
      attributes: attributes,
      hostAddresses: const ['fe80::1', '192.168.1.23'],
      port: 8765,
    );

    test('a device of version 2 in a circle', () {
      final s = from({'name': 'Pixel%208', 'v': '2', 'circle': mine})!;
      expect(
        (s.id, s.name, s.version, s.tag),
        ('00000000000000a1', 'Pixel 8', '2', mine),
      );
      expect((s.setUp, s.host, s.announced), (true, '192.168.1.23', true));
    });

    test('a device that is not set up', () {
      final s = from({'name': 'Pixel%208', 'v': '2', 'setup': '0'})!;
      expect((s.setUp, s.tag), (false, null));
      expect(kindOf(s, myTag: mine), HeardKind.notSetUp);
    });

    test('a device of version 1, by its code tag', () {
      final s = from({'name': 'Old%20Mac', 'code': 'abc'})!;
      expect(kindOf(s, myTag: mine), HeardKind.version1);
      expect(s.name, 'Old Mac');
    });

    test('it counts without an address that can be reached; a name that '
        'is no device id does not', () {
      final s = sightingFrom(
        name: '00000000000000a1',
        attributes: const {'v': '2', 'circle': mine},
        hostAddresses: const [],
        port: 8765,
      )!;
      expect((s.host, s.name), (null, '00000000000000a1'));
      expect(from({'v': '2'}, name: 'not an id!'), isNull);
    });
  });

  group('an answer to "who is there?" as a sighting', () {
    final base = Uri.parse('https://192.168.1.40:8765');

    test('a device in a circle, and one that is not set up', () {
      final s = sightingFromAnswer({
        'who': {'id': '00000000000000a1', 'name': 'Pixel 8'},
        'v': '2',
        'circle': mine,
      }, base)!;
      expect(
        (s.id, s.name, s.tag, s.setUp),
        ('00000000000000a1', 'Pixel 8', mine, true),
      );
      expect((s.host, s.announced), ('192.168.1.40', false));
      final bare = sightingFromAnswer({
        'who': {'id': '00000000000000a2', 'name': 'iPad'},
        'v': '2',
        'setup': false,
      }, base)!;
      expect(kindOf(bare, myTag: mine), HeardKind.notSetUp);
    });

    test('what is not a device\'s answer is nobody', () {
      expect(sightingFromAnswer({'v': '2'}, base), isNull);
      expect(
        sightingFromAnswer({
          'who': {'id': 'not an id!', 'name': 'x'},
          'v': '2',
        }, base),
        isNull,
      );
      expect(sightingFromAnswer({'who': 'me', 'v': 2}, base), isNull);
    });
  });

  group('the three pictures', () {
    test('there are twelve fruits, each with its own picture', () {
      expect(Fruit.values, hasLength(12));
      expect({for (final f in Fruit.values) f.picture}, hasLength(12));
    });

    test('the same devices give the same three, in whatever order they '
        'were heard, and heard twice', () {
      final a = fruitsOf(['p-0001', 'mac-0002', 'ipad-0003']);
      expect(a, hasLength(3));
      expect(fruitsOf(['ipad-0003', 'p-0001', 'mac-0002', 'p-0001']), a);
    });

    test('they are the same on every system: pinned', () {
      // SHA-256 of the ids, sorted, one to a line; a byte each, modulo 12.
      expect(fruitsOf(['p-0001', 'mac-0002']), [
        Fruit.values[pinned[0]],
        Fruit.values[pinned[1]],
        Fruit.values[pinned[2]],
      ]);
    });

    test('one device more or less gives other pictures (in these cases)', () {
      final two = fruitsOf(['p-0001', 'mac-0002']);
      expect(fruitsOf(['p-0001', 'mac-0002', 'ipad-0003']), isNot(two));
      expect(fruitsOf(['p-0001']), isNot(two));
    });
  });

  group('hearing', () {
    late StreamController<Sighting> air;
    late List<Uri> asked;
    late Map<String, Sighting> answers;

    Census census({List<String> addresses = const ['192.168.1.20']}) => Census(
      announced: () => air.stream,
      where: () async => [for (final a in addresses) InternetAddress(a)],
      ask: (base) async {
        asked.add(base);
        return answers[base.host];
      },
    );

    setUp(() {
      air = StreamController<Sighting>();
      asked = [];
      answers = {};
    });

    test('what is announced and what answers when asked come as one, and '
        'the hearing goes on until it is left', () async {
      answers['192.168.1.20'] = sight('mac-0002', announced: false);
      final heard = <Sighting>[];
      var done = false;
      final listening = census().hear().listen(
        heard.add,
        onDone: () => done = true,
      );
      air.add(sight('p-0001'));
      await pumpEventQueue();
      expect({for (final s in heard) s.id}, {'p-0001', 'mac-0002'});
      expect(asked, [Uri.parse('https://192.168.1.20:8765')]);
      // Every address was asked; announcements still come.
      expect(done, isFalse);
      air.add(sight('ipad-0003'));
      await pumpEventQueue();
      expect(heard.last.id, 'ipad-0003');
      await listening.cancel();
      expect(air.hasListener, isFalse);
    });

    test('an address that fails, and a device that cannot tell its own '
        'addresses, stop nothing', () async {
      final heard = <Sighting>[];
      final failing = Census(
        announced: () => air.stream,
        where: () async => throw const SocketException('no network'),
        ask: (_) async => throw const SocketException('refused'),
      );
      final a = failing.hear().listen(heard.add);
      air.add(sight('p-0001'));
      await pumpEventQueue();
      expect(heard.single.id, 'p-0001');
      await a.cancel();

      air = StreamController<Sighting>();
      final refusing = Census(
        announced: () => air.stream,
        where: () async => [InternetAddress('192.168.1.20')],
        ask: (_) async => throw const SocketException('refused'),
      );
      final b = refusing.hear().listen(heard.add);
      await pumpEventQueue();
      expect(heard, hasLength(1));
      await b.cancel();
    });
  });
}

/// The first three bytes of the SHA-256 of "mac-0002\np-0001", modulo 12:
/// worked out apart from the code, with `shasum -a 256`.
const pinned = [2, 1, 11];
