/// Who is on this network with File Syncer, whatever their key: what
/// **Check connection** lists, and draws its three pictures from. It is
/// read-only. The list of devices to send to has its own, stricter search
/// (`Search`), which lists a device only once it has proved that it holds
/// the key; nothing here feeds it.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:screensync_protocol/protocol.dart';

import 'direct_search.dart';
import 'finder.dart';
import 'peer_client.dart';

/// One hearing of a device: what it announced, or what it answered when
/// asked who it is. All of it is public on the network.
class Sighting {
  const Sighting({
    required this.id,
    required this.name,
    this.version,
    this.tag,
    this.setUp = true,
    this.host,
    this.port = kPort,
    this.announced = true,
  });

  final String id;
  final String name;

  /// The protocol's version as the device says it; `null` for version 1,
  /// which says none.
  final String? version;

  /// The tag of its circle; `null` when it names none.
  final String? tag;

  /// `false` when it says that it has no key yet.
  final bool setUp;

  /// Where it answers, when that is known.
  final String? host;
  final int port;

  /// Heard by its announcement; else by its answer when asked.
  final bool announced;
}

/// What a device heard on the network is to this one.
enum HeardKind {
  /// It announces this device's circle.
  yours('yours'),

  /// It is set up, with a key that is not this device's.
  notAdded('not added'),

  /// It has no key yet.
  notSetUp('not set up'),

  /// It runs version 1 of the app, which version 2 does not talk to.
  version1('version 1');

  const HeardKind(this.words);

  /// How the report says it.
  final String words;
}

/// What [seen] is to a device whose circle announces [myTag] (`null`: this
/// device has no key). The tag is public, so "yours" here is what the
/// device says of itself: enough for a list to read, never for sending.
/// A device that says it is not set up is never "yours".
HeardKind kindOf(Sighting seen, {required String? myTag}) {
  if (seen.version != kVersion) return HeardKind.version1;
  if (!seen.setUp || seen.tag == null) return HeardKind.notSetUp;
  return myTag != null && seen.tag == myTag
      ? HeardKind.yours
      : HeardKind.notAdded;
}

/// A device as **Check connection** lists it: every way it was heard,
/// as one.
class Heard {
  const Heard({
    required this.id,
    required this.name,
    required this.kind,
    this.version,
    this.host,
    this.port = kPort,
    required this.announced,
    required this.answered,
    this.first,
    this.last,
  });

  final String id;
  final String name;
  final HeardKind kind;
  final String? version;
  final String? host;
  final int port;

  /// Heard by its announcement, by its answer when asked, or both.
  final bool announced;
  final bool answered;

  /// When it was heard first and last in this check.
  final DateTime? first;
  final DateTime? last;

  /// How it was heard, as the report says it.
  String get how => announced && answered
      ? 'announcement and direct answer'
      : (announced ? 'announcement' : 'direct answer');
}

/// The device behind one resolved Bonjour service, whatever it announces;
/// `null` when the instance name is no device id. Without an address that
/// can be reached it still counts: it was heard.
Sighting? sightingFrom({
  required String name,
  required Map<String, String> attributes,
  required List<String> hostAddresses,
  required int port,
}) {
  if (!isDeviceId(name)) return null;
  return Sighting(
    id: name,
    name: decodeName(attributes[kNameKey]) ?? name,
    version: attributes[kVersionKey],
    tag: attributes[kCircleKey],
    setUp: attributes[kSetUpKey] != kNotSetUp,
    host: macUri(hostAddresses, port)?.host,
    port: port,
  );
}

/// The device behind an answer to "who is there?" at [base], whatever it
/// says of itself; `null` for anything that is not a device's answer.
Sighting? sightingFromAnswer(Map<dynamic, dynamic> json, Uri base) {
  final peer = Peer.fromJson(json[kWhoKey]);
  if (peer == null || !isDeviceId(peer.id)) return null;
  final version = json[kVersionKey];
  final tag = json[kCircleKey];
  return Sighting(
    id: peer.id,
    name: peer.name,
    version: version is String ? version : null,
    tag: tag is String ? tag : null,
    setUp: json[kSetUpKey] != false,
    host: base.host,
    port: base.port,
    announced: false,
  );
}

/// The pictures two devices compare: both show the same three when both
/// hear the same devices.
enum Fruit {
  apple('🍎'),
  banana('🍌'),
  grapes('🍇'),
  orange('🍊'),
  lemon('🍋'),
  watermelon('🍉'),
  strawberry('🍓'),
  cherries('🍒'),
  pineapple('🍍'),
  kiwi('🥝'),
  pear('🍐'),
  peach('🍑');

  const Fruit(this.picture);

  /// The emoji: all of them are in Android 7, in Windows 10 and in every
  /// iPhone and Mac the app runs on.
  final String picture;
}

/// The SHA-256 of [ids], each once, sorted, one to a line, as hex. The
/// ids are the announced ones, which anyone on the network hears; nothing
/// of a key goes in.
String censusHash(Iterable<String> ids) {
  final sorted = ids.toSet().toList()..sort();
  return '${sha256.convert(utf8.encode(sorted.join('\n')))}';
}

/// The three pictures for the devices with [ids] (this device's own
/// included): the first three bytes of [censusHash], each modulo the
/// number of fruits. The same on every system.
List<Fruit> fruitsOf(Iterable<String> ids) {
  final sorted = ids.toSet().toList()..sort();
  final bytes = sha256.convert(utf8.encode(sorted.join('\n'))).bytes;
  return [
    for (var i = 0; i < 3; i++) Fruit.values[bytes[i] % Fruit.values.length],
  ];
}

/// Everything that announces itself as File Syncer, whatever its circle.
Stream<Sighting> browseEverything() => browseWith(
  (service) => sightingFrom(
    name: service.name,
    attributes: service.attributes,
    hostAddresses: service.hostAddresses,
    port: service.port,
  ),
);

/// Hears every File Syncer on the network both ways: by its announcement,
/// and by its answer when each address of the home network is asked who
/// is there (some routers do not carry announcements). A device counts as
/// heard by either, so that two devices that can reach each other hear
/// each other whatever the router does with announcements.
///
/// The asking takes any certificate, and reads only what a device says to
/// anyone: nothing secret is sent, and nothing it brings up is ever sent
/// to. A device of version 1 has no such answer: it is heard only by its
/// announcement.
class Census {
  Census({
    this.announced = browseEverything,
    this.where = whereToAsk,
    this.ask,
    this.port = kPort,
    this.atOnce = 64,
    this.reachTimeout = const Duration(milliseconds: 500),
  });

  final Stream<Sighting> Function() announced;

  /// The addresses to ask.
  final Future<List<InternetAddress>> Function() where;

  /// Asks one address who is there; without it, [askAnyone] through a
  /// client that takes any certificate.
  final Future<Sighting?> Function(Uri base)? ask;
  final int port;

  /// How many addresses are asked at the same time.
  final int atOnce;

  /// How long an address gets to take the connection, as in the direct
  /// search.
  final Duration reachTimeout;

  HttpClient? _client;

  Future<Sighting?> _askOne(Uri base) {
    final given = ask;
    if (given != null) return given(base);
    final client = _client ??= anyCertificateClient(
      connectTimeout: kQuestionTime,
      reachTimeout: reachTimeout,
    );
    return askAnyone(client, base);
  }

  /// Every hearing, as it comes; a device may come more than once. Runs
  /// until the listener cancels: the asking ends by itself, announcements
  /// go on.
  Stream<Sighting> hear() {
    late final StreamController<Sighting> out;
    StreamSubscription<Sighting>? air;
    var left = false;

    Future<void> sweep() async {
      try {
        final addresses = await where();
        var next = 0;
        Future<void> one() async {
          while (!left && next < addresses.length) {
            final base = Uri(
              scheme: 'https',
              host: addresses[next++].address,
              port: port,
            );
            try {
              final seen = await _askOne(base);
              if (seen != null && !left && !out.isClosed) out.add(seen);
            } catch (_) {
              // An address that cannot be asked is one that does not answer.
            }
          }
        }

        await Future.wait([for (var i = 0; i < atOnce; i++) one()]);
      } catch (_) {
        // A device that cannot tell its own addresses asks nobody.
      }
    }

    out = StreamController<Sighting>(
      onListen: () {
        air = announced().listen((seen) {
          if (!out.isClosed) out.add(seen);
        }, onError: (Object _) {});
        unawaited(sweep());
      },
      onCancel: () {
        left = true;
        return air?.cancel();
      },
    );
    return out.stream;
  }

  /// Lets go of the connections it kept.
  void close() {
    _client?.close(force: true);
    _client = null;
  }
}
