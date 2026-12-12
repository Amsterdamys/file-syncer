import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';

import 'finder.dart';
import 'peer_client.dart';
import 'vpn.dart';

/// Whether the network interface called [name] may be on the home network.
///
/// A phone, a tablet and a Mac name theirs in a few known ways (`wlan0`,
/// `en0`, `eth0`): only those count, so that the mobile network (`rmnet…`,
/// `pdp_ip…`), a tunnel and anything unknown are never asked. Windows
/// names its networks in words, in the user's language ([windows]): there
/// every one counts but those of virtual machines and tunnels.
bool homeNetwork(String name, {required bool windows}) {
  if (windows) {
    return !looksLikeVpn([name]) && !_notWindowsHome.hasMatch(name);
  }
  return _home.hasMatch(name);
}

final RegExp _home = RegExp(r'^(wlan|eth|en|ap|swlan|softap|mlan|bridge)\d+$');

final RegExp _notWindowsHome = RegExp(
  'vethernet|virtualbox|vmware|hyper-v|wsl|docker|loopback|tap-|tunnel|vpn|'
  'wireguard|tailscale|zerotier',
  caseSensitive: false,
);

/// The most blocks of 256 addresses one search asks.
const int kBlocksAsked = 4;

/// The addresses a direct search asks, given this device's [own]: for each
/// that is a home address (`10.…`, `172.16.…` to `172.31.…`, `192.168.…`),
/// the others of its block of 256, which is what a home network is. Nothing
/// outside those ranges is ever asked: not the internet, not the range
/// mobile networks share. At most [kBlocksAsked] blocks, which take turns.
List<InternetAddress> neighbours(Iterable<InternetAddress> own) {
  final mine = <String>{};
  final blocks = <String>[];
  for (final address in own) {
    if (!_isHome(address)) continue;
    mine.add(address.address);
    final raw = address.rawAddress;
    final block = '${raw[0]}.${raw[1]}.${raw[2]}';
    if (!blocks.contains(block) && blocks.length < kBlocksAsked) {
      blocks.add(block);
    }
  }
  return [
    for (var last = 1; last <= 254; last++)
      for (final block in blocks)
        if (!mine.contains('$block.$last')) InternetAddress('$block.$last'),
  ];
}

bool _isHome(InternetAddress address) {
  if (address.type != InternetAddressType.IPv4) return false;
  final raw = address.rawAddress;
  return raw[0] == 10 ||
      (raw[0] == 172 && raw[1] >= 16 && raw[1] <= 31) ||
      (raw[0] == 192 && raw[1] == 168);
}

/// This device's own addresses on what may be the home network.
Future<List<InternetAddress>> ownAddresses({bool? windows}) async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  );
  final onWindows = windows ?? Platform.isWindows;
  return [
    for (final interface in interfaces)
      if (homeNetwork(interface.name, windows: onWindows))
        ...interface.addresses,
  ];
}

/// The addresses to ask from this device, as its networks are now.
Future<List<InternetAddress>> whereToAsk() async =>
    neighbours(await ownAddresses());

/// Asks whatever listens at [base] who it is (`GET /who`): the device
/// there, when it is of the circle behind [tag] and has the current
/// version; `null` for a device of another circle or an older version, for
/// anything else that listens there (a plain HTTP listener included), and
/// when no answer came within [timeout]. No token goes along, so nothing
/// that listens there learns one. [client] checks the device's certificate
/// (`circleClient`); this only reads what it says.
Future<FoundDevice?> askWho(
  HttpClient client,
  Uri base, {
  required String tag,
  Duration timeout = const Duration(seconds: 2),
}) => _who(
  client,
  base,
  timeout,
  (json) => json[kVersionKey] == kVersion && json[kCircleKey] == tag,
);

/// Asks whatever listens at [base] who it is, for the new device's side of
/// adding: the device there, when it has Add a device open (`join` true,
/// current version), whatever its circle. [client] takes any certificate
/// (`anyCertificateClient`), so nothing secret may be sent. Otherwise as
/// [askWho].
Future<FoundDevice?> askJoining(
  HttpClient client,
  Uri base, {
  Duration timeout = const Duration(seconds: 2),
}) => _who(
  client,
  base,
  timeout,
  (json) => json[kVersionKey] == kVersion && json[kJoinKey] == true,
);

Future<FoundDevice?> _who(
  HttpClient client,
  Uri base,
  Duration timeout,
  bool Function(Map<dynamic, dynamic> json) accepts,
) async {
  // At [timeout] the asking is given up wherever it stands, and its
  // connection is closed with it: a stranger that takes the question and
  // never answers would otherwise keep one of this device's sockets, one
  // more at every search.
  final givenUp = Completer<void>();
  final deadline = Timer(timeout, givenUp.complete);
  HttpClientRequest? asking;
  try {
    return await Future.any([
      () async {
        final request = await client.getUrl(
          base.replace(path: '/$kWhoSegment'),
        );
        if (givenUp.isCompleted) {
          request.abort();
          return null;
        }
        asking = request
          ..followRedirects = false
          ..persistentConnection = false;
        final response = await request.close();
        final text = await _text(response, givenUp.future);
        if (response.statusCode != 200 || text == null) return null;
        final json = jsonDecode(text);
        if (json is! Map || !accepts(json)) return null;
        final peer = Peer.fromJson(json[kWhoKey]);
        if (peer == null || !isDeviceId(peer.id)) return null;
        return FoundDevice(peer: peer, address: base);
      }(),
      givenUp.future.then((_) {
        // Before the answer has begun; after, the reading ends it.
        asking?.abort();
        return null;
      }),
    ]);
  } on IOException {
    // No answer, a refused certificate, a handshake that failed.
    return null;
  } on TimeoutException {
    // The client's own limit for connecting.
    return null;
  } on FormatException {
    return null;
  } finally {
    deadline.cancel();
  }
}

/// The answer's body as text; `null` when it is longer than any device's
/// answer, isn't UTF-8, or has not come whole when [stop] completes. An
/// answer not read to its end has its connection closed.
Future<String?> _text(HttpClientResponse response, Future<void> stop) async {
  final bytes = <int>[];
  final whole = Completer<bool>();
  void end(bool complete) {
    if (!whole.isCompleted) whole.complete(complete);
  }

  final reading = response.listen(
    (chunk) {
      bytes.addAll(chunk);
      if (bytes.length > 4096) end(false);
    },
    onError: (Object _) => end(false),
    onDone: () => end(true),
    cancelOnError: true,
  );
  unawaited(stop.then((_) => end(false)));
  if (!await whole.future) {
    await reading.cancel();
    return null;
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return null;
  }
}

/// How many addresses are asked at the same time. A program may hold only
/// so many connections at once: few on Apple's systems, more on Android,
/// any number on Windows, where virtual machines also add blocks to ask.
int _atOnceHere() => Platform.isWindows
    ? 256
    : Platform.isAndroid
    ? 128
    : 64;

/// Finds the user's other devices by asking every address of the home
/// network who is there, one by one, instead of waiting for announcements.
///
/// Announcements (Bonjour) travel as multicast, and some routers do not
/// carry that between their cable side and their Wi-Fi side, while
/// ordinary connections pass. There a device is found only by asking.
/// This search runs beside the announced one (`both` in `finder.dart`).
class DirectSearch {
  DirectSearch({
    required this.tag,
    required this.identity,
    this.where = whereToAsk,
    this.ask = askWho,
    this.askJoin = askJoining,
    this.port = kPort,
    int? atOnce,
    this.connectTimeout = const Duration(milliseconds: 500),
    this.rest = const Duration(seconds: 30),
    this.sendAfter = const Duration(milliseconds: 700),
    this.now = DateTime.now,
  }) : atOnce = atOnce ?? _atOnceHere();

  /// What the devices of this device's circle announce, as it is now;
  /// `null` while there is no key, and then nothing is asked.
  final String? Function() tag;

  /// This device's circle, as it is now: the one that the devices it asks
  /// must prove to be in (`null`: none, and none is reached).
  final CircleIdentity? Function() identity;

  /// The addresses to ask.
  final Future<List<InternetAddress>> Function() where;

  /// Asks one address; `null` when no device of the user's answers there.
  final Future<FoundDevice?> Function(
    HttpClient client,
    Uri base, {
    required String tag,
  })
  ask;

  /// Asks one address whether Add a device is open there.
  final Future<FoundDevice?> Function(HttpClient client, Uri base) askJoin;
  final int port;

  /// How many addresses are asked at the same time.
  final int atOnce;

  /// How long an address gets to take the connection. Most addresses of a
  /// home network belong to nobody, and each of them takes this long.
  final Duration connectTimeout;

  /// The shortest time between two askings for a send. A send that waits
  /// for its device tries every few seconds for minutes.
  final Duration rest;

  /// How long a send's search gives the announcements before it asks.
  final Duration sendAfter;
  final DateTime Function() now;

  DateTime? _last;

  /// The checked client for the circle it was made for, kept for as long as
  /// [identity] gives that same object; the old one is closed when it gives
  /// another.
  HttpClient? _checked;
  CircleIdentity? _checkedFor;

  /// The client that takes any certificate, for asking who is adding.
  HttpClient? _anyCertificate;

  HttpClient _circleClient(CircleIdentity? now) {
    final kept = _checked;
    if (kept != null && identical(_checkedFor, now)) return kept;
    kept?.close(force: true);
    _checkedFor = now;
    return _checked = circleClient(now, connectTimeout: connectTimeout);
  }

  HttpClient get _anyClient =>
      _anyCertificate ??= anyCertificateClient(connectTimeout: connectTimeout);

  /// For the list of devices: asks at once, every time.
  Stream<FoundDevice> all() => _search(after: Duration.zero, always: true);

  /// The devices that have Add a device open, whatever their circle: for
  /// the new device. Asks at once, every time.
  Stream<FoundDevice> joining() =>
      _search(after: Duration.zero, always: true, joining: true);

  /// For a send that looks for its device: asks only when the search is
  /// still wanted after [sendAfter], because a device that its
  /// announcement brings up at once needs no asking, and not when the last
  /// asking began less than [rest] ago. The stream then ends with nothing.
  Stream<FoundDevice> forSend() => _search(after: sendAfter, always: false);

  Stream<FoundDevice> _search({
    required Duration after,
    required bool always,
    bool joining = false,
  }) {
    late final StreamController<FoundDevice> out;
    Timer? waiting;
    var left = false;

    Future<void> run() async {
      _last = now();
      try {
        final asking = tag();
        if (!joining && asking == null) return;
        final http = joining ? _anyClient : _circleClient(identity());
        final addresses = await where();
        if (left) return;
        var next = 0;
        Future<void> one() async {
          while (!left && next < addresses.length) {
            final base = Uri(
              scheme: 'https',
              host: addresses[next++].address,
              port: port,
            );
            FoundDevice? found;
            try {
              found = joining
                  ? await askJoin(http, base)
                  : await ask(http, base, tag: asking!);
            } catch (_) {
              // An address that can't be asked is one that doesn't answer.
            }
            if (found != null && !left && !out.isClosed) out.add(found);
          }
        }

        await Future.wait([for (var i = 0; i < atOnce; i++) one()]);
      } catch (_) {
        // A device that can't tell its own addresses finds nothing.
      } finally {
        if (!out.isClosed) await out.close();
      }
    }

    void start() {
      final last = _last;
      if (!always && last != null && now().difference(last) < rest) {
        unawaited(out.close());
        return;
      }
      if (after == Duration.zero) {
        unawaited(run());
      } else {
        waiting = Timer(after, () => unawaited(run()));
      }
    }

    void stop() {
      left = true;
      waiting?.cancel();
    }

    out = StreamController<FoundDevice>(onListen: start, onCancel: stop);
    return out.stream;
  }
}

/// The app's search for the user's other devices: what they announce
/// (Bonjour) and what they answer when asked directly, as one. Only devices
/// of this circle, and, as outdated ones that are never sent to, the
/// version 1 devices with the old code.
///
/// The tag in an announcement is public: anyone on the Wi-Fi hears it and
/// can announce it too, with any name and any id. So an announced device is
/// passed on only once it has answered at the address it announces, through
/// the client that checks its certificate (`DirectSearch.ask`), with the id
/// it announces. That is one question for each id at each address, kept
/// while the circle stays; a device that did not prove itself is asked
/// again by the next search, as it may only have been asleep. What the
/// direct search finds has proved itself the same way, and is not asked
/// again. A version 1 device has no TLS and can prove nothing: it is passed
/// on as outdated, as before, and never sent to.
class Search {
  Search({
    required this.tag,
    required this.oldTag,
    required this.identity,
    this.announced = browse,
    this.announcedJoining = browseJoining,
    DirectSearch? direct,
    this.findFor = const Duration(seconds: 3),
  }) : direct = direct ?? DirectSearch(tag: tag, identity: identity);

  /// What the devices of this device's circle announce, as it is now;
  /// `null` while there is no key: then nothing is found.
  final String? Function() tag;

  /// What version 1 devices with this device's old code announce, as it is
  /// now; `null` for none.
  final String? Function() oldTag;

  /// This device's circle, as it is now.
  final CircleIdentity? Function() identity;

  /// Starts a search for the devices that announce a tag (and, as
  /// outdated, the old one).
  final Stream<FoundDevice> Function({required String tag, String? oldTag})
  announced;

  /// Starts a search for the devices that announce that Add a device is
  /// open.
  final Stream<FoundDevice> Function() announcedJoining;
  final DirectSearch direct;

  /// How long a send looks for its device.
  final Duration findFor;

  /// The circle that [_proved] and [_proving] are of: both are dropped when
  /// [identity] gives another one.
  CircleIdentity? _provedFor;

  /// Each id at the address where it has proved itself, while the circle
  /// stays.
  final _proved = <(String, Uri)>{};

  /// The checks under way, so that two searches at once ask one question.
  final _proving = <(String, Uri), Future<bool>>{};

  /// Every device found, for the list. Runs until the listener cancels.
  /// Ends at once while there is no key.
  Stream<FoundDevice> all() {
    final asking = tag();
    if (asking == null) return const Stream.empty();
    return both(
      announced(tag: asking, oldTag: oldTag()),
      _remembered(direct.all()),
      proves: _checking(asking),
    );
  }

  /// Where the device with [id] answers right now, for a send; `null`
  /// when neither search brings it up within [findFor], while there is no
  /// key, and for an outdated device, which is never sent to. Of what is
  /// announced for [id], only what proves itself counts, wherever it is
  /// announced.
  Future<Uri?> find(String id) {
    final asking = tag();
    if (asking == null) return Future.value();
    return addressOf(
      both(
        announced(
          tag: asking,
          oldTag: oldTag(),
        ).where((device) => device.peer.id == id && !device.outdated),
        _remembered(direct.forSend()),
        proves: _checking(asking),
      ),
      id,
      timeout: findFor,
    );
  }

  /// The proofs of the circle that [identity] gives now; those of another
  /// circle are dropped.
  void _sameCircle() {
    final circle = identity();
    if (identical(circle, _provedFor)) return;
    _provedFor = circle;
    _proved.clear();
    _proving.clear();
  }

  /// [asked], each device it brings up kept as proved: the direct search
  /// asks through the client that checks the certificate. Not when the
  /// circle has changed since it began, as it asked for the one before.
  Stream<FoundDevice> _remembered(Stream<FoundDevice> asked) {
    final circle = identity();
    return asked.map((device) {
      if (identical(identity(), circle)) {
        _sameCircle();
        _proved.add((device.peer.id, device.address));
      }
      return device;
    });
  }

  /// Whether an announced device is the one it says, for one search that
  /// looks for the devices that announce [tag]: within it, a device that
  /// failed is not asked again.
  Future<bool> Function(FoundDevice device) _checking(String tag) {
    final failed = <(String, Uri)>{};
    return (device) async {
      if (device.outdated) return true;
      final pair = (device.peer.id, device.address);
      if (failed.contains(pair)) return false;
      final yes = await _proves(pair, tag);
      if (!yes) failed.add(pair);
      return yes;
    };
  }

  /// Whether the device with the id in [pair] answers at its address, of
  /// this circle: asked once while the circle stays, if it does.
  Future<bool> _proves((String, Uri) pair, String tag) {
    _sameCircle();
    if (_proved.contains(pair)) return Future.value(true);
    final running = _proving[pair];
    if (running != null) return running;
    final circle = _provedFor;
    final check = _ask(pair, tag, circle);
    _proving[pair] = check;
    check.whenComplete(() {
      if (identical(_proving[pair], check)) _proving.remove(pair);
    }).ignore();
    return check;
  }

  /// Asks at the address in [pair], as the direct search asks, who is
  /// there: yes when a device of [circle] answers with the id in [pair].
  Future<bool> _ask(
    (String, Uri) pair,
    String tag,
    CircleIdentity? circle,
  ) async {
    final (id, address) = pair;
    var yes = false;
    try {
      final answer = await direct.ask(
        direct._circleClient(circle),
        address,
        tag: tag,
      );
      yes = answer?.peer.id == id;
    } catch (_) {
      // A question that cannot be asked is one that brings no answer.
    }
    if (yes && identical(_provedFor, circle)) _proved.add(pair);
    return yes;
  }

  /// The devices with Add a device open, whatever their circle: for the
  /// new device's side of adding. Runs until the listener cancels.
  Stream<FoundDevice> joining() => both(announcedJoining(), direct.joining());
}
