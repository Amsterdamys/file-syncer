import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:screensync/src/announcer.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync_protocol/protocol.dart';

/// Records what the app asks of macOS and lets a test play the user.
class FakeShell implements Shell {
  /// What the system calls this device.
  String systemName = "Eugene's MacBook Pro";

  @override
  Future<String> deviceName() async => systemName;

  final calls = <String>[];
  final asks = <String>[];

  /// Everything put on the clipboard.
  final copied = <String>[];
  final notifications =
      <({String title, String body, String folder, List<String> names})>[];
  final shown = <(String, List<String>)>[];
  Completer<bool>? _ask;

  /// What the folder chooser returns next (`null` = cancelled).
  String? nextFolder;

  /// Whether macOS lets the app show notifications.
  bool notificationsAllowed = true;

  @override
  void Function()? onShowFolder;

  bool get askOpen => _ask != null && !_ask!.isCompleted;

  /// The user clicks Save (`true`) or Decline (`false`).
  void answer(bool save) => _ask!.complete(save);

  @override
  Future<String?> chooseFolder(String current) async {
    calls.add('chooseFolder $current');
    return nextFolder;
  }

  @override
  Future<void> showInFinder(String folder, List<String> names) async {
    calls.add('showInFinder');
    shown.add((folder, names));
  }

  @override
  Future<bool> ask(String question) {
    calls.add('ask');
    asks.add(question);
    return (_ask = Completer<bool>()).future;
  }

  @override
  Future<void> copyText(String text) async {
    calls.add('copyText');
    copied.add(text);
  }

  @override
  Future<void> closeAsk() async {
    calls.add('closeAsk');
    if (askOpen) _ask!.complete(false);
  }

  @override
  Future<bool> allowNotifications() async {
    calls.add('allowNotifications');
    return notificationsAllowed;
  }

  @override
  Future<bool> notify({
    required String title,
    required String body,
    required String folder,
    required List<String> names,
  }) async {
    calls.add('notify');
    notifications.add((title: title, body: body, folder: folder, names: names));
    return notificationsAllowed;
  }
}

/// A `dns-sd` stand-in whose output and exit the test controls.
class FakeProcess implements Process {
  final _out = StreamController<List<int>>();
  final _err = StreamController<List<int>>();
  final _exit = Completer<int>();
  bool killed = false;

  void say(String line) => _out.add(utf8.encode('$line\n'));

  void exit(int code) {
    if (!_exit.isCompleted) _exit.complete(code);
    _out.close();
    _err.close();
  }

  @override
  Stream<List<int>> get stdout => _out.stream;

  @override
  Stream<List<int>> get stderr => _err.stream;

  @override
  Future<int> get exitCode => _exit.future;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killed = true;
    exit(-15);
    return true;
  }

  @override
  int get pid => 1;

  @override
  IOSink get stdin => throw UnimplementedError();
}

/// Stands in for `dns-sd`: hands out a new [FakeProcess] per announcement
/// and remembers what was announced.
class FakeDnsSd {
  final started = <FakeProcess>[];
  final calls = <({int port, String name, Map<String, String> txt})>[];

  /// When set, starting dns-sd fails this many times first.
  int failures = 0;

  /// When set, dns-sd doesn't come up until this completes.
  Completer<void>? hold;

  Future<Process> call({
    required int port,
    required String name,
    Map<String, String> txt = const {},
  }) async {
    calls.add((port: port, name: name, txt: txt));
    await hold?.future;
    if (failures > 0) {
      failures--;
      throw const ProcessException('/usr/bin/dns-sd', [], 'not there');
    }
    final p = FakeProcess();
    started.add(p);
    return p;
  }
}

/// An [Announcer] that only remembers what it was asked, and lets a test
/// say whether the device is findable.
class FakeAnnouncer implements Announcer {
  final starts = <(Peer, int)>[];
  int stops = 0;
  void Function(bool findable)? _onState;

  bool get running => _onState != null;

  void say(bool findable) => _onState?.call(findable);

  @override
  Future<void> start({
    required Peer me,
    required int port,
    required void Function(bool findable) onState,
  }) async {
    starts.add((me, port));
    _onState = onState;
  }

  @override
  Future<void> stop() async {
    stops++;
    _onState = null;
  }
}

/// Speaks the receiver's protocol the way the phone does.
class Phone {
  Phone(this.port);

  final int port;

  Future<(int, String)> _send(
    String method,
    String path,
    List<int> body, {
    String offerId = '',
  }) async {
    final client = HttpClient();
    try {
      final req = await client.openUrl(
        method,
        Uri.parse('http://127.0.0.1:$port$path'),
      );
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer t0k');
      if (offerId.isNotEmpty) req.headers.set('x-offer', offerId);
      req.contentLength = body.length;
      req.add(body);
      final res = await req.close();
      return (res.statusCode, await res.transform(utf8.decoder).join());
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>> offer(
    int count,
    int bytes, {
    String kind = 'sync',
    Map<String, String> from = const {'id': 'p1', 'name': 'Phone'},
  }) async => jsonDecode(
    (await _send(
      'POST',
      '/offer',
      utf8.encode(
        jsonEncode({
          'count': count,
          'bytes': bytes,
          'kind': kind,
          'from': from,
        }),
      ),
    )).$2,
  ) as Map<String, dynamic>;

  Future<String> state(String id) async =>
      (jsonDecode((await _send('GET', '/offer/$id', const [])).$2)
              as Map<String, dynamic>)['state']
          as String;

  Future<void> done(String id) => _send('POST', '/offer/$id/done', const []);

  Future<int> put(String name, List<int> bytes, String id) async =>
      (await _send('PUT', '/upload/$name', bytes, offerId: id)).$1;
}

/// Polls [condition] every 20 ms until it holds; throws after [timeout].
Future<void> eventually(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 2),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      throw StateError('condition not met within $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}
