/// **Check connection**: what the page finds out, step by step, and the
/// report it copies. The page only draws this.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:screensync_protocol/protocol.dart';

import 'census.dart';
import 'events.dart';
import 'vpn.dart';

/// How long the list of devices heard must stand still before the page
/// stops saying "still listening".
const kCheckSettles = Duration(seconds: 3);

/// The longest the page says "still listening" after a check began, while
/// devices keep coming.
const kCheckWaitsAtMost = Duration(seconds: 15);

/// What **Check connection** asks of the system and the network; the app
/// makes one when it starts, and the page's check is built from it.
class CheckTools {
  CheckTools({Census? census, this.vpn = vpnState, this.addresses = _own})
    : census = census ?? Census();

  static Future<List<LocalAddress>> _own() => localAddresses();

  /// Hears every File Syncer on the network.
  final Census census;

  /// Whether a VPN is on.
  final Future<VpnState> Function() vpn;

  /// This device's addresses.
  final Future<List<LocalAddress>> Function() addresses;
}

/// What the report says of the app and the device, which the check
/// itself does not know.
class ReportHead {
  const ReportHead({
    required this.version,
    required this.system,
    required this.device,
    required this.language,
    required this.running,
    this.port = kPort,
    this.problem,
    this.saved = const [],
  });

  /// The app's version and build, "2.1.0 (9)".
  final String version;

  /// The system and its version.
  final String system;

  /// What kind of device: "phone", "iPad", "Mac", "PC".
  final String device;

  /// The language the app is shown in.
  final String language;

  /// How long the app has been running.
  final Duration running;
  final int port;

  /// What the app says is wrong with receiving, if anything.
  final String? problem;

  /// The devices the user has chosen to send to.
  final List<Peer> saved;
}

/// One run of the check after another, for as long as its page is open.
///
/// First the VPN: while one is on, or seems on, nothing else runs
/// ([blocked]). Where that is only a guess, the user may say it is off
/// ([continueWithVpn]). Then this device's own state, and the hearing of
/// every File Syncer on the network ([heard]), from which the three
/// pictures are drawn ([fruits]).
///
/// A device is heard when its announcement came or when it answered at
/// its address, whichever: two devices that reach each other either way
/// hear each other, and each counts itself, so both draw their pictures
/// from the same ids. Within one run a device that was heard stays.
class ConnectionCheck extends ChangeNotifier {
  ConnectionCheck({
    required this.vpn,
    required this.hear,
    required this.ownAddresses,
    required this.me,
    required this.tag,
    required this.listening,
    this.events,
    this.settles = kCheckSettles,
    this.waitsAtMost = kCheckWaitsAtMost,
    this.now = DateTime.now,
  });

  /// Whether a VPN is on, as far as the system tells.
  final Future<VpnState> Function() vpn;

  /// Starts hearing every File Syncer on the network (`Census.hear`).
  final Stream<Sighting> Function() hear;

  /// This device's addresses.
  final Future<List<LocalAddress>> Function() ownAddresses;

  /// This device, its circle's tag (`null` without a key), and whether it
  /// listens for its devices.
  final Peer Function() me;
  final String? Function() tag;
  final bool Function() listening;
  final EventLog? events;
  final Duration settles;
  final Duration waitsAtMost;
  final DateTime Function() now;

  bool _disposed = false;

  /// Counts runs, so that what an older one still brings is dropped.
  int _run = 0;
  StreamSubscription<Sighting>? _hearing;
  Timer? _still;
  Timer? _limit;

  bool _checkingVpn = true;
  VpnState? _vpn;
  bool _saidOff = false;
  List<LocalAddress>? _addresses;
  bool _setUp = false;
  bool _listening = false;
  final _heard = <String, Heard>{};
  bool _settled = false;
  bool? _matches;
  DateTime? _checkedAt;

  /// The VPN is being looked at: nothing is known yet.
  bool get checkingVpn => _checkingVpn;

  /// What the system said of the VPN in this run.
  VpnState? get vpnState => _vpn;

  /// A VPN is on, or seems on, and the user has not said otherwise: the
  /// other steps do not run.
  bool get blocked => (_vpn?.on ?? false) && !_saidOff;

  /// The VPN is only a guess: the user may go on.
  bool get canContinue => blocked && !(_vpn?.certain ?? false);

  /// The user said that the VPN is off, against the guess.
  bool get saidVpnOff => _saidOff;

  /// This device's addresses; `null` before they were read.
  List<LocalAddress>? get addresses => _addresses;

  /// Whether it has an address on Wi-Fi or cable; `null` before it is
  /// known.
  bool? get hasAddress => _addresses?.any((a) => a.kind.local);

  bool get setUp => _setUp;
  bool get isListening => _listening;

  /// Whether any other File Syncer is heard; `null` while still
  /// listening with none heard yet.
  bool? get hearsOthers => _heard.isNotEmpty ? true : (_settled ? false : null);

  /// Every File Syncer heard in this run but this device, by name.
  List<Heard> get heard => _heard.values.toList()
    ..sort((a, b) {
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return byName != 0 ? byName : a.id.compareTo(b.id);
    });

  /// The list has stood still for [settles], or [waitsAtMost] is over.
  bool get settled => _settled;

  /// The ids the pictures are drawn from: everybody heard, and this
  /// device.
  Iterable<String> get _ids => [me().id, ..._heard.keys];

  List<Fruit> get fruits => fruitsOf(_ids);

  /// What the user said of the pictures: they match, they differ, or
  /// nothing yet.
  bool? get matches => _matches;

  void _tell() {
    if (!_disposed) notifyListeners();
  }

  void _stop() {
    _still?.cancel();
    _limit?.cancel();
    unawaited(_hearing?.cancel());
    _hearing = null;
  }

  /// Checks from the start: the VPN, then, unless it stops there, this
  /// device and who is heard.
  Future<void> run() async {
    final mine = ++_run;
    _stop();
    _checkingVpn = true;
    _vpn = null;
    _saidOff = false;
    _addresses = null;
    _heard.clear();
    _settled = false;
    _matches = null;
    _checkedAt = now();
    events?.checkStarted();
    _tell();
    VpnState state;
    try {
      state = await vpn();
    } on Object {
      // A device that cannot say is not held up by it.
      state = const VpnState(false, how: 'could not be read');
    }
    if (_disposed || mine != _run) return;
    _checkingVpn = false;
    _vpn = state;
    events?.vpn(state);
    if (blocked) {
      _tell();
      return;
    }
    await _listen(mine);
  }

  /// The user says that the VPN is off: the check goes on. Nothing where
  /// the system is sure.
  void continueWithVpn() {
    if (!canContinue) return;
    _saidOff = true;
    _tell();
    unawaited(_listen(_run));
  }

  Future<void> _listen(int mine) async {
    _setUp = tag() != null;
    _listening = listening();
    _tell();
    List<LocalAddress> own;
    try {
      own = await ownAddresses();
    } on Object {
      own = const [];
    }
    if (_disposed || mine != _run) return;
    _addresses = own;
    events?.addresses(own);
    _limit = Timer(waitsAtMost, () {
      _still?.cancel();
      _settle();
    });
    _waitStill();
    _hearing = hear().listen(_onSighting, onError: (Object _) {});
    _tell();
  }

  void _waitStill() {
    _still?.cancel();
    _still = Timer(settles, _settle);
  }

  void _settle() {
    if (_disposed || _settled) return;
    _settled = true;
    _tell();
  }

  void _onSighting(Sighting seen) {
    if (_disposed) return;
    // Its own announcement, or its own answer: it counts itself anyway.
    if (seen.id == me().id) return;
    final at = now();
    final before = _heard[seen.id];
    final next = Heard(
      id: seen.id,
      name: seen.name,
      kind: kindOf(seen, myTag: tag()),
      version: seen.version,
      // The address that answered can be reached; an announced one may not.
      host: seen.announced && (before?.answered ?? false)
          ? before!.host
          : (seen.host ?? before?.host),
      port: seen.port,
      announced: seen.announced || (before?.announced ?? false),
      answered: !seen.announced || (before?.answered ?? false),
      first: before?.first ?? at,
      last: at,
    );
    _heard[seen.id] = next;
    events?.heard(next);
    if (before == null) {
      // Somebody new: the pictures changed, and may change again. Once
      // the longest wait is over they only change.
      if (_limit?.isActive ?? false) {
        _settled = false;
        _waitStill();
      }
      _tell();
    } else if (before.kind != next.kind ||
        before.name != next.name ||
        before.announced != next.announced ||
        before.answered != next.answered) {
      _tell();
    }
  }

  /// The user compared the pictures with the other device's.
  void answer(bool match) {
    _matches = match;
    _tell();
  }

  /// What the page concludes, in the report's words.
  String get _verdict {
    if (_checkingVpn) return 'none yet (checking the VPN)';
    if (blocked) return 'stopped at the VPN: turn it off, then check again';
    if (hasAddress == false) {
      return 'this device has no address on Wi-Fi or cable';
    }
    if (!_setUp) return 'this device is not set up';
    if (!_listening) return 'this device is not listening';
    return switch (_matches) {
      null => 'none yet (the user has not compared the pictures)',
      true => 'same network, the devices hear each other',
      false =>
        'the devices do not hear each other: different networks, the '
            'router keeps them apart, a firewall, or the app is closed '
            'there',
    };
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _clock(DateTime at) =>
      '${_two(at.hour)}:${_two(at.minute)}:${_two(at.second)}';

  static String _day(DateTime at) =>
      '${at.year}-${_two(at.month)}-${_two(at.day)}';

  /// The report: a summary to read in a few seconds, then who was heard,
  /// the saved devices that were not, and the events of the last hour.
  /// Plain text, in English whatever the app's language: it is read by
  /// those who make the app.
  ///
  /// It holds devices' names and ids and local addresses. Every line is
  /// passed through [EventLog.scrub]; no key, no tag of this device, no
  /// digits, no file name and no sent text has a way in.
  String report(ReportHead head) {
    final at = now();
    final state = _vpn;
    final own = _addresses;
    final lines = <String>[
      'File Syncer ${head.version} · ${head.system} · ${head.device} · '
          'language ${head.language}',
      'Report made ${_day(at)} ${_clock(at)} · app running for '
          '${head.running.inHours} h ${_two(head.running.inMinutes % 60)} min'
          '${_checkedAt == null ? '' : ' · checked at ${_clock(_checkedAt!)}'}',
      '',
      'SUMMARY',
      'VPN: ${state == null ? 'not checked yet' : vpnWords(state)}'
          '${state == null || state.how.isEmpty ? '' : ' (${state.how})'}'
          '${_saidOff ? '; the user pressed "The VPN is off: continue"' : ''}',
    ];
    if (blocked) {
      lines.add('The check stopped at the VPN: nothing else was looked at.');
    } else if (state != null) {
      lines.addAll([
        'Local addresses: ${own == null
            ? 'not read yet'
            : own.isEmpty
            ? 'none'
            : [for (final a in own) '${a.address} (${a.kind.words}, ${a.interface})'].join(', ')}',
        'Set up (has a key): ${_setUp ? 'yes' : 'no'}',
        'Listening on port ${head.port}: ${_listening ? 'yes' : 'no'}'
            '${head.problem == null ? '' : ' (${head.problem})'}',
        'Hears other devices: ${switch (hearsOthers) {
          null => 'still listening',
          true => 'yes',
          false => 'no',
        }}',
        'Pictures: ${[for (final f in fruits) f.name].join(', ')} '
            '(hash ${censusHash(_ids).substring(0, 8)}, '
            '${_settled ? 'settled' : 'still listening'})',
        'User\'s answer: ${switch (_matches) {
          null => 'not answered',
          true => 'match',
          false => 'differ',
        }}',
      ]);
    }
    lines.add('Verdict shown: $_verdict');
    if (!blocked && state != null) {
      final all = heard;
      lines
        ..add('')
        ..add('DEVICES HEARD: ${all.length}');
      for (final h in all) {
        lines.add(
          '- ${h.name} · id ${h.id} · ${h.kind.words} · protocol '
          '${h.version ?? '1'} · '
          '${h.host == null ? 'no address' : '${h.host}:${h.port}'} · '
          '${h.how} · first ${h.first == null ? '?' : _clock(h.first!)}, '
          'last ${h.last == null ? '?' : _clock(h.last!)}',
        );
      }
      final missing = [
        for (final device in head.saved)
          if (!_heard.containsKey(device.id)) device,
      ];
      lines.add('SAVED DEVICES NOT HEARD: ${missing.length}');
      for (final device in missing) {
        lines.add('- ${device.name} — not heard (id ${device.id})');
      }
    }
    final log = events;
    if (log != null) {
      final recent = log.recent;
      lines
        ..add('')
        ..add('EVENTS OF THE LAST HOUR (oldest first): ${recent.length}');
      if (log.leftOut > 0) lines.add('(${log.leftOut} older events left out)');
      for (final event in recent) {
        lines.add('${_clock(event.at)} ${event.text}');
      }
    }
    return '${lines.map(EventLog.scrub).join('\n')}\n';
  }

  @override
  void dispose() {
    _disposed = true;
    _stop();
    super.dispose();
  }
}
