import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';

import 'census.dart' show Sighting, sightingFromAnswer;
import 'events.dart';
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

/// How long the question who is there has, from its connecting to the end
/// of its answer.
const kQuestionTime = Duration(seconds: 2);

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
  Duration timeout = kQuestionTime,
}) => _who(
  client,
  base,
  timeout,
  (json) => json[kVersionKey] == kVersion && json[kCircleKey] == tag,
);

/// Asks whatever listens at [base] who it is, for the new device's side of
/// adding: the device there, when it has Add another device open (`join` true,
/// current version), whatever its circle. [client] takes any certificate
/// (`anyCertificateClient`), so nothing secret may be sent. Otherwise as
/// [askWho].
Future<FoundDevice?> askJoining(
  HttpClient client,
  Uri base, {
  Duration timeout = kQuestionTime,
}) => _who(
  client,
  base,
  timeout,
  (json) => json[kVersionKey] == kVersion && json[kJoinKey] == true,
);

/// As [askWho], but what answers at [base] without a certificate that
/// [client] takes, or without TLS, throws the [HandshakeException] that
/// says so: someone else is at that address, where [askWho] says only
/// that no device of the circle is. `null` is then no answer at all, or
/// an answer that is not of this circle at this version. The direct
/// search asks this way, and so does the check of an announced device
/// (`DirectSearch.ask`), which takes its proof away only from the one.
Future<FoundDevice?> askWhoTelling(
  HttpClient client,
  Uri base, {
  required String tag,
  Duration timeout = kQuestionTime,
}) => _who(
  client,
  base,
  timeout,
  (json) => json[kVersionKey] == kVersion && json[kCircleKey] == tag,
  refusals: true,
);

Future<FoundDevice?> _who(
  HttpClient client,
  Uri base,
  Duration timeout,
  bool Function(Map<dynamic, dynamic> json) accepts, {
  bool refusals = false,
}) => _answerOf(client, base, timeout, (json) {
  if (!accepts(json)) return null;
  final peer = Peer.fromJson(json[kWhoKey]);
  if (peer == null || !isDeviceId(peer.id)) return null;
  return FoundDevice(
    peer: peer,
    address: base,
    folders: json[kFoldersKey] == true,
    checks: json[kChecksKey] == true,
    syncs: json[kSyncKey] == true,
    type: DeviceType.read(json[kTypeKey]),
  );
}, refusals: refusals);

/// Asks whatever listens at [base] who it is, for **Check connection**:
/// the device there as it describes itself, whatever its circle and
/// whether it is set up; `null` for anything else and for no answer.
/// [client] takes any certificate (`anyCertificateClient`), and nothing
/// but the question is sent.
Future<Sighting?> askAnyone(
  HttpClient client,
  Uri base, {
  Duration timeout = kQuestionTime,
}) =>
    _answerOf(client, base, timeout, (json) => sightingFromAnswer(json, base));

/// The answer to `GET /who` at [base], as [read] reads its JSON; `null`
/// when [read] gives none, or no answer came in [timeout].
Future<T?> _answerOf<T>(
  HttpClient client,
  Uri base,
  Duration timeout,
  T? Function(Map<dynamic, dynamic> json) read, {
  bool refusals = false,
}) async {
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
        if (json is! Map) return null;
        return read(json);
      }(),
      givenUp.future.then((_) {
        // Before the answer has begun; after, the reading ends it.
        asking?.abort();
        return null;
      }),
    ]);
  } on HandshakeException {
    // A refused certificate, or no TLS: something else answers there.
    if (refusals) rethrow;
    return null;
  } on IOException {
    // No answer.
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

/// A checked client ([circleClient]) for one question after the other, kept
/// for the circle it was made for, for as long as it is asked for with that
/// same object; the old one is closed when it is asked for with another.
/// Its connecting has no more time than the question it is for, so that
/// none goes on after its question was given up.
class _KeptClient {
  _KeptClient({this.reachTimeout});

  final Duration? reachTimeout;
  HttpClient? _client;
  CircleIdentity? _for;

  HttpClient of(CircleIdentity? now) {
    final kept = _client;
    if (kept != null && identical(_for, now)) return kept;
    kept?.close(force: true);
    _for = now;
    return _client = circleClient(
      now,
      connectTimeout: kQuestionTime,
      reachTimeout: reachTimeout,
    );
  }
}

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
    this.ask = askWhoTelling,
    this.askJoin = askJoining,
    this.port = kPort,
    int? atOnce,
    this.reachTimeout = const Duration(milliseconds: 500),
    this.rest = const Duration(seconds: 30),
    this.sendAfter = const Duration(milliseconds: 700),
    this.now = DateTime.now,
    this.events,
  }) : atOnce = atOnce ?? _atOnceHere();

  /// Where each asking is written down: how many addresses, how many
  /// answered. Nothing it holds decides anything.
  final EventLog? events;

  /// What the devices of this device's circle announce, as it is now;
  /// `null` while there is no key, and then nothing is asked.
  final String? Function() tag;

  /// This device's circle, as it is now: the one that the devices it asks
  /// must prove to be in (`null`: none, and none is reached).
  final CircleIdentity? Function() identity;

  /// The addresses to ask.
  final Future<List<InternetAddress>> Function() where;

  /// Asks one address; `null` when no device of the user's answers there,
  /// a [HandshakeException] when something else does ([askWhoTelling]).
  final Future<FoundDevice?> Function(
    HttpClient client,
    Uri base, {
    required String tag,
  })
  ask;

  /// Asks one address whether Add another device is open there.
  final Future<FoundDevice?> Function(HttpClient client, Uri base) askJoin;
  final int port;

  /// How many addresses are asked at the same time.
  final int atOnce;

  /// How long an address gets to take the connection. Most addresses of a
  /// home network belong to nobody, and each of them takes this long. One
  /// that has taken it has the rest of [kQuestionTime] for the handshake
  /// and the answer: a phone that has just started the app, or that has
  /// just woken, needs more than this for them.
  final Duration reachTimeout;

  /// The shortest time between two askings for a send. A send that waits
  /// for its device tries every few seconds for minutes.
  final Duration rest;

  /// How long a send's search gives the announcements before it asks.
  final Duration sendAfter;
  final DateTime Function() now;

  DateTime? _last;

  /// The client that asks all the addresses, for the circle of the moment.
  late final _checked = _KeptClient(reachTimeout: reachTimeout);

  /// The client that asks a device that says it is there ([askChecked]).
  final _patient = _KeptClient();

  /// The client that takes any certificate, for asking who is adding.
  HttpClient? _anyCertificate;

  /// Asks [base], with [tag], who is there, through a client this search
  /// keeps for the circle of the moment, which takes only a certificate
  /// that holds the circle's key: what the check of an announced device
  /// asks (`Search`). `null` when no device of the circle answers there.
  ///
  /// The device has the whole [kQuestionTime] to take the connection, where
  /// a search gives each address [reachTimeout]: it says that it is there,
  /// and is not one of hundreds of addresses that mostly belong to nobody.
  /// A packet lost on the Wi-Fi is sent again only after about a second.
  Future<FoundDevice?> askChecked(Uri base, {required String tag}) =>
      ask(_patient.of(identity()), base, tag: tag);

  /// Asks [base] once, as [askChecked] does, through a client of its own:
  /// what comes of it says how it is there now, and no connection from
  /// before is used for it.
  Future<FoundDevice?> askOnce(Uri base, {required String tag}) async {
    final client = circleClient(identity(), connectTimeout: kQuestionTime);
    try {
      return await ask(client, base, tag: tag);
    } finally {
      client.close(force: true);
    }
  }

  HttpClient get _anyClient => _anyCertificate ??= anyCertificateClient(
    connectTimeout: kQuestionTime,
    reachTimeout: reachTimeout,
  );

  /// For the list of devices: asks at once, every time.
  Stream<FoundDevice> all() => _search(after: Duration.zero, always: true);

  /// The devices that have Add another device open, whatever their circle: for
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
        final http = joining ? _anyClient : _checked.of(identity());
        final addresses = await where();
        if (left) return;
        final began = now();
        var answered = 0;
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
            if (found != null) answered++;
            if (found != null && !left && !out.isClosed) out.add(found);
          }
        }

        await Future.wait([for (var i = 0; i < atOnce; i++) one()]);
        if (!joining) {
          events?.asked(
            addresses: next,
            answered: answered,
            took: now().difference(began),
          );
        }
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
/// the client that checks its certificate (`DirectSearch.askChecked`), with
/// the id it announces, and it is passed on under the name it gives itself
/// there. That is one question for each id at each address, kept while the
/// circle stays and until a send cannot reach the device there
/// ([unreached]). A device that did not prove itself is asked again by the
/// next search, as it may only have been asleep. What the direct search
/// finds has proved itself the same way, and is not asked again. A version
/// 1 device has no TLS and can prove nothing: it is passed on as outdated,
/// as before, and never sent to.
///
/// Each check holds a connection until it is answered or its time is up,
/// and a program may hold only so many: at most [checksAtOnce] checks are
/// under way at a time, in all searches together, so that a stranger who
/// announces hundreds of devices cannot use them up. The others wait for
/// their turn: those of the devices the user has [saved], and of the
/// device a send looks for, first; then the rest in the order they were
/// announced. A device that has proved itself, and a version 1 device,
/// need no check and wait for none.
class Search {
  Search({
    required this.tag,
    required this.oldTag,
    required this.identity,
    this.announced = browse,
    this.announcedJoining = browseJoining,
    DirectSearch? direct,
    this.findFor = const Duration(seconds: 3),
    this.saved = _noneSaved,
    this.checksAtOnce = 16,
    this.events,
  }) : direct =
           direct ?? DirectSearch(tag: tag, identity: identity, events: events);

  /// The search as the app makes it on its system. On [windows] it
  /// listens to no announcements and only asks: every search and every
  /// try of a send that waits started and stopped the system's listener
  /// there, in a part of the plugin that runs on the thread of the window
  /// and can stand still for ever when a device answers at that moment,
  /// and a window whose thread stands still is "not responding"
  /// (`docs/lessons.md`, "Windows"). What asks is Dart alone, and cannot
  /// hold the window. On the other systems, both.
  factory Search.onSystem({
    required bool windows,
    required String? Function() tag,
    required String? Function() oldTag,
    required CircleIdentity? Function() identity,
    DirectSearch? direct,
    Set<String> Function() saved = _noneSaved,
    EventLog? events,
  }) => Search(
    tag: tag,
    oldTag: oldTag,
    identity: identity,
    announced: windows ? _noAnnouncements : browse,
    announcedJoining: windows ? _noneJoining : browseJoining,
    direct: direct,
    saved: saved,
    events: events,
  );

  static Stream<FoundDevice> _noAnnouncements({
    required String tag,
    String? oldTag,
  }) => const Stream.empty();

  static Stream<FoundDevice> _noneJoining() => const Stream.empty();

  static Set<String> _noneSaved() => const {};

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

  /// Starts a search for the devices that announce that Add another device is
  /// open.
  final Stream<FoundDevice> Function() announcedJoining;
  final DirectSearch direct;

  /// How long a send looks for its device.
  final Duration findFor;

  /// The ids of the devices the user has saved: their checks go first.
  final Set<String> Function() saved;

  /// How many checks of announced devices are under way at a time, in all
  /// searches together.
  final int checksAtOnce;

  /// Where a search writes down how it heard its devices and how each
  /// check went, for the report of **Check connection**. Only read from
  /// what happens here: nothing it holds decides anything.
  final EventLog? events;

  /// The circle that [_proved] and [_proving] are of: both are dropped when
  /// [identity] gives another one.
  CircleIdentity? _provedFor;

  /// Each id at the address where it has proved itself, with the name it
  /// gave itself there, while the circle stays.
  final _proved = <(String, Uri), String>{};

  /// The checks that wait for their turn or are under way, so that two
  /// searches at once ask one question.
  final _proving = <(String, Uri), _Check>{};

  /// The checks that wait for their turn, in the order they came.
  final _waiting = <_Check>[];

  /// How many checks are under way.
  var _underWay = 0;

  /// Every device found, for the list. Runs until the listener cancels.
  /// Ends at once while there is no key.
  Stream<FoundDevice> all() {
    final asking = tag();
    if (asking == null) return const Stream.empty();
    final searching = _Searching();
    final log = events;
    if (log == null) {
      return _until(
        searching,
        both(
          announced(tag: asking, oldTag: oldTag()),
          _remembered(direct.all()),
          proves: _checking(
            asking,
            searching,
            first: (id) => saved().contains(id),
          ),
        ),
      );
    }
    // The same search, counted: each device once for each way it came.
    final byAir = <String>{};
    final byAsking = <String>{};
    return _until(
      searching,
      both(
        announced(tag: asking, oldTag: oldTag()).map((device) {
          byAir.add(device.peer.id);
          return device;
        }),
        _remembered(direct.all()).map((device) {
          byAsking.add(device.peer.id);
          return device;
        }),
        proves: _checking(
          asking,
          searching,
          first: (id) => saved().contains(id),
        ),
      ),
      over: () =>
          log.searchHeard(announced: byAir.length, answered: byAsking.length),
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
    final searching = _Searching();
    return addressOf(
      _until(
        searching,
        both(
          announced(
            tag: asking,
            oldTag: oldTag(),
          ).where((device) => device.peer.id == id && !device.outdated),
          _remembered(direct.forSend()),
          // The device a send waits for goes first.
          proves: _checking(asking, searching, first: (_) => true),
        ),
      ),
      id,
      timeout: findFor,
    );
  }

  /// The device with [id] did not answer as itself at [address]: a send
  /// could not reach it there. The address may be someone else's by now,
  /// so the proof there is dropped, and the next search or send asks again.
  void unreached(String id, Uri address) => _proved.remove((id, address));

  /// Whether the device with [id] is at [address] right now: one direct
  /// "who is there?" (`GET /who`) to that address alone, answered or
  /// given up within about two seconds. The device as it answered (its
  /// name, its type, what it can do), or `null`: nothing answered there,
  /// something else did, or another device. Then its proof there is
  /// dropped as well ([unreached]). What the app asks when the user is
  /// about to send to a device, and when something broke off with one.
  Future<FoundDevice?> isThere(String id, Uri address) async {
    final asking = tag();
    if (asking == null) return null;
    FoundDevice? answer;
    try {
      answer = await direct.askOnce(address, tag: asking);
    } on Object {
      // Something that is no device of the circle answers there.
      answer = null;
    }
    if (answer != null && answer.peer.id == id && !answer.outdated) {
      return answer;
    }
    unreached(id, address);
    return null;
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
        _proved[(device.peer.id, device.address)] = device.peer.name;
      }
      return device;
    });
  }

  /// [found], until its listener leaves or it ends: then [searching] is
  /// over, and its checks that still wait for their turn are not asked.
  Stream<FoundDevice> _until(
    _Searching searching,
    Stream<FoundDevice> found, {
    void Function()? over,
  }) {
    late final StreamController<FoundDevice> out;
    StreamSubscription<FoundDevice>? listening;
    void end() {
      if (!searching.over) over?.call();
      searching.over = true;
    }

    out = StreamController<FoundDevice>(
      onListen: () {
        listening = found.listen(
          out.add,
          onError: out.addError,
          onDone: () {
            end();
            out.close();
          },
        );
      },
      onCancel: () {
        end();
        return listening?.cancel();
      },
    );
    return out.stream;
  }

  /// The device to pass on of what is announced, for [searching], which
  /// looks for the devices that announce [tag]: under the name it gives
  /// itself, once it has proved itself; `null` when it does not. Within
  /// one search, a device that failed is not asked again. Those for which
  /// [first] says yes go before the others.
  Future<FoundDevice?> Function(FoundDevice device) _checking(
    String tag,
    _Searching searching, {
    required bool Function(String id) first,
  }) {
    final failed = <(String, Uri)>{};
    return (device) async {
      if (device.outdated) return device;
      final id = device.peer.id;
      final pair = (id, device.address);
      if (failed.contains(pair)) return null;
      final name = await _proves(
        pair,
        tag,
        searching,
        first: first(id),
        announcedAs: device.peer.name,
      );
      if (name == null) {
        failed.add(pair);
        return null;
      }
      return name == device.peer.name
          ? device
          : FoundDevice(
              peer: Peer(id: id, name: name),
              address: device.address,
              folders: device.folders,
              checks: device.checks,
              syncs: device.syncs,
              type: device.type,
            );
    };
  }

  /// The name that the device with the id in [pair] gives itself at its
  /// address, as a device of this circle; `null` when it has not proved
  /// itself there. Asked once while the circle stays, if it does, in its
  /// turn; asked again when it is announced under another name than the
  /// one it gave, as after a rename ([announcedAs]): the name it gives
  /// then is kept, and while it does not answer, the one it gave before.
  Future<String?> _proves(
    (String, Uri) pair,
    String tag,
    _Searching searching, {
    required bool first,
    required String announcedAs,
  }) {
    _sameCircle();
    final kept = _proved[pair];
    if (kept != null && _announcedAs(kept, announcedAs)) {
      return Future.value(kept);
    }
    // Not proved yet, or announced under another name: asked, in its turn,
    // in one of the same places as every check. A proof stands while the
    // device does not answer, under the name it gave, whatever anyone
    // announces; it goes when someone else answers there ([_run]).
    final check = _proving[pair] ??= _waitFor(pair, tag);
    check.wanting.add(searching);
    if (first) check.first = true;
    _next();
    return check.result.then((name) => name ?? _proved[pair]);
  }

  /// Whether a device announced as [announced] is the one that gave itself
  /// the name [kept]: the same name, or the most of it that an
  /// announcement holds ([encodeName] cuts a long one).
  static bool _announcedAs(String kept, String announced) =>
      announced == kept || announced == decodeName(encodeName(kept));

  /// A new check of [pair], after those that wait already.
  _Check _waitFor((String, Uri) pair, String tag) {
    final check = _Check(pair, tag, _provedFor);
    _waiting.add(check);
    check.result.whenComplete(() {
      if (identical(_proving[pair], check)) _proving.remove(pair);
    }).ignore();
    return check;
  }

  /// Starts the checks whose turn it is, while there are places: those
  /// that go first, then the others in the order they came. A check that
  /// no search waits for any more, or that is of another circle, is
  /// dropped instead.
  void _next() {
    while (_underWay < checksAtOnce && _waiting.isNotEmpty) {
      final first = _waiting.indexWhere((check) => check.first);
      final check = _waiting.removeAt(first < 0 ? 0 : first);
      if (!check.wanted || !identical(identity(), check.circle)) {
        // Out of [_proving] before it ends: a search that asks for the
        // same device from now on, even in this turn, starts a check of
        // its own instead of taking this one's "no".
        if (identical(_proving[check.pair], check)) {
          _proving.remove(check.pair);
        }
        check.end(null);
        continue;
      }
      _underWay++;
      unawaited(_run(check));
    }
  }

  /// Asks at the address of [check], as the direct search asks, who is
  /// there: the check gets the name of the device of its circle that
  /// answers there with its id. When someone else answers there (another
  /// certificate, no TLS, a device of the circle with another id), a proof
  /// kept there goes; when nobody answers, it stands.
  Future<void> _run(_Check check) async {
    final (id, address) = check.pair;
    String? name;
    var someoneElse = false;
    var outcome = CheckOutcome.noAnswer;
    try {
      final answer = await direct.askChecked(address, tag: check.tag);
      if (answer != null) {
        if (answer.peer.id == id) {
          name = answer.peer.name;
          outcome = CheckOutcome.proved;
        } else {
          someoneElse = true;
          outcome = CheckOutcome.otherDevice;
        }
      }
    } on HandshakeException {
      someoneElse = true;
      outcome = CheckOutcome.refused;
    } catch (_) {
      // A question that cannot be asked is one that brings no answer.
      outcome = CheckOutcome.failed;
    }
    events?.checked(id, address.host, outcome);
    _underWay--;
    if (identical(identity(), check.circle)) {
      _sameCircle();
      if (name != null) {
        _proved[check.pair] = name;
      } else if (someoneElse) {
        _proved.remove(check.pair);
      }
    }
    check.end(name);
    _next();
  }

  /// The devices with Add another device open, whatever their circle: for the
  /// new device's side of adding. Runs until the listener cancels.
  Stream<FoundDevice> joining() => both(announcedJoining(), direct.joining());
}

/// One search of [Search], for as long as it is listened to.
class _Searching {
  /// Its listener has left, or it has ended.
  bool over = false;
}

/// The check of one announced id at one address: waiting for its turn, or
/// under way.
class _Check {
  _Check(this.pair, this.tag, this.circle);

  final (String, Uri) pair;
  final String tag;

  /// The circle it is asked for.
  final CircleIdentity? circle;

  /// It goes before those that do not: a device the user has saved, or
  /// the one a send looks for.
  bool first = false;

  /// The searches that wait for it.
  final wanting = <_Searching>{};

  final _done = Completer<String?>();

  /// The name the device gives itself, or `null` when it did not prove
  /// itself.
  Future<String?> get result => _done.future;

  /// Some search still waits for it.
  bool get wanted => wanting.any((searching) => !searching.over);

  void end(String? name) {
    if (!_done.isCompleted) _done.complete(name);
  }
}
