/// What happened with the network in the last hour, in the app's memory
/// only, for the report of **Check connection**.
///
/// It can hold a device's name and its local address, and nothing else of
/// the user's: no key, no digits, no file name, no text that was sent.
/// That is kept two ways. Each kind of event has its own method, which
/// takes names, addresses, counts and fixed words, so that nothing else
/// has a way in. And every line is passed through [EventLog.scrub], which
/// strikes out what looks like a key or like six digits, wherever it
/// stands: a device may be named anything.
library;

import 'package:screensync_receiver/screensync_receiver.dart';

import 'census.dart';
import 'finder.dart';
import 'vpn.dart';

/// One line of the log.
class Event {
  const Event(this.at, this.text);

  final DateTime at;
  final String text;
}

class EventLog {
  EventLog({
    this.now = DateTime.now,
    this.keep = const Duration(hours: 1),
    this.most = 200,
  });

  final DateTime Function() now;

  /// How long an event is kept.
  final Duration keep;

  /// How many events are kept at most; the oldest go first.
  final int most;

  final _events = <Event>[];
  int _leftOut = 0;

  /// Hears every line as it is written down: the log that is kept in
  /// files (`Journal`).
  void Function(Event event)? sink;

  /// What the last search found, to say what the next one no longer does.
  Map<String, String> _lastFound = const {};
  String? _lastVpn;
  String? _lastAddresses;
  final _heard = <String>{};

  static final _long = RegExp(r'[A-Za-z0-9_\-]{24,}');
  static final _sixDigits = RegExp(r'(?<!\d)\d{3} ?\d{3}(?!\d)');
  static final _space = RegExp(r'\s+');

  /// [text] on one line, without anything that looks like a key or a
  /// bearer (24 or more letters and digits in a row) or like the six
  /// digits of **Add another device** (also as "418 205").
  static String scrub(String text) => text
      .replaceAll(_space, ' ')
      .replaceAll(_long, '[hidden]')
      .replaceAll(_sixDigits, '[hidden]');

  void _add(String text) {
    _drop();
    final event = Event(now(), scrub(text));
    _events.add(event);
    try {
      sink?.call(event);
    } on Object {
      // Whoever listens must not stop what is written down here.
    }
    while (_events.length > most) {
      _events.removeAt(0);
      _leftOut++;
    }
  }

  /// A line for the log that is kept in files only ([sink]): more than
  /// the report of **Check connection** has room for.
  void _detail(String text) {
    try {
      sink?.call(Event(now(), scrub(text)));
    } on Object {
      // As in [_add].
    }
  }

  void _drop() {
    final from = now().subtract(keep);
    _events.removeWhere((event) => event.at.isBefore(from));
  }

  /// The events of the last [keep], oldest first.
  List<Event> get recent {
    _drop();
    return List.unmodifiable(_events);
  }

  /// How many events went because there were more than [most].
  int get leftOut => _leftOut;

  static String _megabytes(int bytes) =>
      '${(bytes / 1000000).toStringAsFixed(1)} MB';

  void searchStarted() => _add('Search started');

  // What follows is for the log that is kept in files and copied from
  // Settings: more than **Check connection** needs, by the same rules.

  /// A line in the app's own words: what its parts report when
  /// something goes wrong. Scrubbed as every line.
  void note(String text) => _detail(text);

  /// The app started: its [version], on [system].
  void appStarted(String version, String system) =>
      _detail('App started: version $version, $system');

  /// The app closes in the ordinary way.
  void appClosing() => _detail('App closing');

  /// A phone's app left the screen, or is on it again.
  void screen({required bool on}) =>
      _detail(on ? 'On the screen again' : 'Left the screen');

  /// The app stood still for [gap]: nothing of it ran.
  void stalled(Duration gap) => _detail(
    'The app stood still for '
    '${(gap.inMilliseconds / 1000).toStringAsFixed(1)} s '
    '(or the device slept)',
  );

  /// An error nobody caught, [where]: what it says and where it came
  /// from, the first lines.
  void error(String where, Object error, StackTrace? stack) {
    final frames = '$stack'.split('\n').take(4).join(' | ');
    _detail('Error $where: $error${frames.trim().isEmpty ? '' : ' @ $frames'}');
  }

  /// Where the announcement of this device stands: fixed words.
  void announcing(String what) => _detail('Announcing: $what');

  /// A direct search asked so many addresses, and so many answered as
  /// devices of the user's.
  void asked({
    required int addresses,
    required int answered,
    required Duration took,
  }) => _detail(
    'Asked $addresses addresses directly: $answered answered, '
    '${(took.inMilliseconds / 1000).toStringAsFixed(1)} s',
  );

  /// Something was put in the queue for [device]: so many files and
  /// bytes, or a text. Never what.
  void sendQueued(
    String device, {
    int? files,
    int? bytes,
    bool text = false,
    bool checksAtStart = false,
  }) => _detail(
    'Send to $device: queued'
    '${text ? ' (a text)' : ''}'
    '${files != null && bytes != null ? ' ($files files, ${_megabytes(bytes)})' : ''}'
    '${checksAtStart ? ' (checked for duplicates when it connects)' : ''}',
  );

  final _lastTry = <String, String>{};
  final _sameTries = <String, int>{};

  /// One try of a send to [device] went through [steps]. A send that
  /// waits tries every few seconds: a try that went as the one before is
  /// counted, not written, and the count is said when one goes another
  /// way or the send ends.
  void sendTry(String device, String steps) {
    if (_lastTry[device] == steps) {
      _sameTries[device] = (_sameTries[device] ?? 0) + 1;
      return;
    }
    _saySame(device);
    _lastTry[device] = steps;
    _detail('Send to $device: try: $steps');
  }

  void _saySame(String device) {
    final same = _sameTries.remove(device);
    if (same != null && same > 0) {
      _detail('Send to $device: $same more tries went the same way');
    }
  }

  /// A device is taken for offline from now ([why]: fixed words), or
  /// answered again.
  void deviceOffline(String device, String why) =>
      _detail('Offline now: $device ($why)');

  void deviceBack(String device, String? host) =>
      _detail('Reached again: $device${host == null ? '' : ' ($host)'}');

  /// A device spoke to this one, from [host].
  void deviceSpoke(String device, String? host) =>
      _detail('Spoke to us: $device (${host ?? 'no address'})');

  /// Something came in from [device]: [what] in fixed words, with counts.
  void incoming(String device, String what) => _detail('From $device: $what');

  /// A search for this device's own devices ended with [found], after
  /// [took].
  void searchEnded(Iterable<FoundDevice> found, {Duration? took}) {
    final now = {
      for (final device in found)
        device.peer.id:
            '${device.peer.name} (${device.address.host})'
            '${device.outdated ? ', version 1' : ''}',
    };
    final time = took == null
        ? ''
        : ' in ${(took.inMilliseconds / 1000).toStringAsFixed(1)} s';
    _add(
      'Search ended$time: ${now.length} found'
      '${now.isEmpty ? '' : ': ${now.values.join(', ')}'}',
    );
    for (final MapEntry(:key, :value) in _lastFound.entries) {
      if (!now.containsKey(key)) {
        _add('No longer found: ${value.split(' (').first}');
      }
    }
    _lastFound = now;
  }

  /// How a search heard its devices: so many by their announcement, so
  /// many by their answer when asked.
  void searchHeard({required int announced, required int answered}) =>
      _add('Search heard: $announced announced, $answered answered directly');

  /// An announced device was asked to prove that it holds the key, at
  /// [host]; [outcome] is one of a few fixed words.
  void checked(String id, String host, CheckOutcome outcome) =>
      _add('Check of $id at $host: ${outcome.words}');

  /// A send to [device] ended [how] (the name of how it ended): of so
  /// many files and bytes, or of a text. Never what was sent.
  void sendEnded(
    String device,
    String how, {
    int? files,
    int? bytes,
    bool text = false,
    bool vpn = false,
  }) {
    _saySame(device);
    _lastTry.remove(device);
    _add(
      'Send to $device: $how'
      '${text ? ' (a text)' : ''}'
      '${files != null && bytes != null ? ' ($files files, ${_megabytes(bytes)})' : ''}'
      '${vpn ? ' (a VPN seemed on)' : ''}',
    );
  }

  /// A file that was to be sent again could not be opened: whether it was
  /// a [copy] the app made for sending or the file at its own path,
  /// whether it is still [there], and the system's [error] number where it
  /// gave one. Never which file: no name and no path.
  void resendUnreadable({
    required bool copy,
    required bool there,
    int? error,
  }) => _add(
    'Resend: a file cannot be read '
    '(${copy ? 'the copy made for sending' : 'its own path'}, '
    '${there ? 'there' : 'not there'}, '
    '${error == null ? 'no error number' : 'error $error'})',
  );

  /// Files from [device] stopped arriving: [saved] of [count] were saved.
  void arrivalEnded(
    String device, {
    required int saved,
    required int count,
    required int bytes,
    required String how,
  }) => _add(
    'Arrival from $device: $how, $saved of $count files saved, '
    '${_megabytes(bytes)}',
  );

  /// The VPN as it is now; written down only when it changed.
  void vpn(VpnState state) {
    final words = vpnWords(state);
    if (words == _lastVpn) return;
    _lastVpn = words;
    _add('VPN: $words');
  }

  /// This device's addresses as they are now; written down only when
  /// they changed.
  void addresses(Iterable<LocalAddress> addresses) {
    final words = addresses.isEmpty
        ? 'none'
        : [
            for (final a in addresses)
              '${a.address} (${a.kind.words}, ${a.interface})',
          ].join(', ');
    if (words == _lastAddresses) return;
    _lastAddresses = words;
    _add('Addresses: $words');
  }

  // Sharing by link: counts, sizes and places in the list. Never a file's
  // name, the link, its code or its key.

  void linkOpened({
    required int port,
    required int files,
    required int bytes,
  }) => _detail(
    'Link: open on port $port, '
    '$files ${files == 1 ? 'file' : 'files'}, ${_megabytes(bytes)}',
  );

  void linkFailed(String why) => _detail('Link: could not be opened, $why');

  void linkMoved() => _detail('Link: this device has another address now');

  void linkStopped() => _detail('Link: stopped here');

  void linkEvent(LinkEvent event) => _detail(switch (event) {
    LinkOpened(:final browser) => 'Link: browser $browser gave the right code',
    LinkWrongCode(:final tries) => 'Link: a wrong code, $tries tries left',
    LinkGiving(:final browser, :final file) =>
      'Link: file ${file + 1} goes to browser $browser',
    LinkGiven(:final browser, :final file) =>
      'Link: file ${file + 1} arrived in browser $browser',
    LinkBroken(:final browser, :final file) =>
      'Link: file ${file + 1} broke off on its way to browser $browser',
    LinkFileGone(:final file) =>
      'Link: file ${file + 1} is not there any more as it was',
    LinkOver(:final why) => switch (why) {
      LinkEnd.stopped => 'Link: closed',
      LinkEnd.expired => 'Link: closed, the hour is over',
      LinkEnd.tooManyTries => 'Link: closed after too many wrong codes',
    },
  });

  void listening(int port) => _add('Listening on port $port');

  void notSetUp(int port) =>
      _add('Not set up: answering on port $port, accepting nothing');

  void portBusy(int port) => _add('Cannot listen: port $port is taken');

  void stoppedListening() => _add('Stopped listening');

  void addingOpened() => _add('Add another device: opened');

  void addingClosed() => _add('Add another device: closed');

  void deviceAdded() => _add('Add another device: a device was added');

  /// This device has another key than before ([first]: its first one).
  void keyChanged({required bool first}) =>
      _add(first ? 'Key: this device was set up' : 'Key: changed');

  /// A device that **Check connection** heard; once for each way it is.
  void heard(Heard device) {
    final line =
        'Heard: ${device.name} (${device.host ?? 'no address'}), '
        '${device.kind.words}, ${device.how}';
    if (!_heard.add('${device.id}\n$line')) return;
    _add(line);
  }

  /// A check of the connection starts: what it hears is written down
  /// anew.
  void checkStarted() {
    _heard.clear();
    _add('Check connection: started');
  }
}

/// How a check of an announced device went.
enum CheckOutcome {
  proved('proved'),
  refused('certificate refused or no TLS'),
  otherDevice('another device answers there'),
  noAnswer('no answer'),
  failed('could not be asked');

  const CheckOutcome(this.words);

  final String words;
}

/// [state] as the report says it.
String vpnWords(VpnState state) =>
    state.on ? (state.certain ? 'on' : 'seems on (a guess)') : 'off';
