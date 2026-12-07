import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';

import 'finder.dart';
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
/// there, when it is one that has the code behind [tag]; `null` for a
/// device with another code or an older version, for anything else that
/// listens there, and when no answer came within [timeout]. No token goes
/// along, so nothing that listens there learns one.
Future<FoundDevice?> askWho(
  HttpClient client,
  Uri base, {
  required String tag,
  Duration timeout = const Duration(seconds: 2),
}) async {
  try {
    return await () async {
      final request = await client.getUrl(base.replace(path: '/$kWhoSegment'));
      request
        ..followRedirects = false
        ..persistentConnection = false;
      final response = await request.close();
      final text = await _text(response);
      if (response.statusCode != 200 || text == null) return null;
      final json = jsonDecode(text);
      if (json is! Map || json[kCodeKey] != tag) return null;
      final peer = Peer.fromJson(json[kWhoKey]);
      if (peer == null || !isDeviceId(peer.id)) return null;
      return FoundDevice(peer: peer, address: base);
    }().timeout(timeout);
  } on SocketException {
    return null;
  } on HttpException {
    return null;
  } on TimeoutException {
    return null;
  } on FormatException {
    return null;
  }
}

/// The answer's body as text; `null` when it is longer than any device's
/// answer, which is then not read to its end, or isn't UTF-8.
Future<String?> _text(HttpClientResponse response) async {
  final bytes = <int>[];
  await for (final chunk in response) {
    bytes.addAll(chunk);
    if (bytes.length > 4096) return null;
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
    this.where = whereToAsk,
    this.ask = askWho,
    this.port = kPort,
    int? atOnce,
    this.connectTimeout = const Duration(milliseconds: 500),
    this.rest = const Duration(seconds: 30),
    this.sendAfter = const Duration(milliseconds: 700),
    this.now = DateTime.now,
  }) : atOnce = atOnce ?? _atOnceHere();

  /// What devices with this device's code announce, as it is now.
  final String Function() tag;

  /// The addresses to ask.
  final Future<List<InternetAddress>> Function() where;

  /// Asks one address; `null` when no device of the user's answers there.
  final Future<FoundDevice?> Function(
    HttpClient client,
    Uri base, {
    required String tag,
  })
  ask;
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

  /// For the list of devices: asks at once, every time.
  Stream<FoundDevice> all() => _search(after: Duration.zero, always: true);

  /// For a send that looks for its device: asks only when the search is
  /// still wanted after [sendAfter], because a device that its
  /// announcement brings up at once needs no asking, and not when the last
  /// asking began less than [rest] ago. The stream then ends with nothing.
  Stream<FoundDevice> forSend() => _search(after: sendAfter, always: false);

  Stream<FoundDevice> _search({required Duration after, required bool always}) {
    late final StreamController<FoundDevice> out;
    HttpClient? client;
    Timer? waiting;
    var left = false;

    Future<void> run() async {
      _last = now();
      try {
        final asking = tag();
        final addresses = await where();
        if (left) return;
        final http = client = HttpClient()..connectionTimeout = connectTimeout;
        var next = 0;
        Future<void> one() async {
          while (!left && next < addresses.length) {
            final base = Uri(
              scheme: 'http',
              host: addresses[next++].address,
              port: port,
            );
            FoundDevice? found;
            try {
              found = await ask(http, base, tag: asking);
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
        client?.close(force: true);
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
      client?.close(force: true);
    }

    out = StreamController<FoundDevice>(onListen: start, onCancel: stop);
    return out.stream;
  }
}

/// The app's search for the user's other devices: what they announce
/// (Bonjour) and what they answer when asked directly, as one. A device
/// with an older version is found by its announcement only.
class Search {
  Search({
    required this.tag,
    this.announced = browse,
    DirectSearch? direct,
    this.findFor = const Duration(seconds: 3),
  }) : direct = direct ?? DirectSearch(tag: tag);

  /// What devices with this device's code announce, as it is now.
  final String Function() tag;

  /// Starts a search for the devices that announce a tag.
  final Stream<FoundDevice> Function({required String tag}) announced;
  final DirectSearch direct;

  /// How long a send looks for its device.
  final Duration findFor;

  /// Every device found, for the list. Runs until the listener cancels.
  Stream<FoundDevice> all() => both(announced(tag: tag()), direct.all());

  /// Where the device with [id] answers right now, for a send; `null`
  /// when neither search brings it up within [findFor].
  Future<Uri?> find(String id) => addressOf(
    both(announced(tag: tag()), direct.forSend()),
    id,
    timeout: findFor,
  );
}
