import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_protocol/tls_socket.dart' show resetOnClose;
import 'package:test/test.dart';

/// The identity of the circle that every test receiver belongs to.
final testIdentity = CircleIdentity.of(CircleKey(List.generate(32, (i) => i)));

/// A client context that trusts no roots and speaks TLS 1.2 or later.
SecurityContext _clientContext() =>
    SecurityContext(withTrustedRoots: false)
      ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2;

/// Polls [condition] every 20 ms until it holds; fails after [timeout].
Future<void> eventually(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 2),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('condition not met within $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

/// How many sockets of this computer wait in FIN_WAIT_1, holding what they
/// could not send, on a connection with the [local] port. Looked at on
/// macOS only; null elsewhere. Counts only: no address is printed.
Future<int?> finWait1({required int local}) async {
  if (!Platform.isMacOS) return null;
  final netstat = await Process.run('netstat', ['-an', '-p', 'tcp']);
  var count = 0;
  for (final line in (netstat.stdout as String).split('\n')) {
    final field = line.trim().split(RegExp(r'\s+'));
    if (field.length >= 6 &&
        field[5] == 'FIN_WAIT_1' &&
        field[3].endsWith('.$local')) {
      count++;
    }
  }
  return count;
}

/// A stranger, in an isolate of its own, who connects to [port] and resets
/// the connection at once, while this isolate, which holds the receiver,
/// is kept from taking it. The receiver then takes a connection that is
/// already gone, and Dart cannot even begin its TLS socket: the other
/// end's address cannot be read any more.
Future<void> resetBeforeTaken(int port) async {
  final dir = Directory.systemTemp.createTempSync('reset_before_taken');
  final signal = File('${dir.path}/reset');
  final ready = ReceivePort();
  await Isolate.spawn(_resetAtOnce, [port, signal.path, ready.sendPort]);
  final go = await ready.first as SendPort;
  go.send(null);
  // From here nothing runs in this isolate until the stranger has reset:
  // the connection waits, untaken, meanwhile.
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!signal.existsSync()) {
    if (DateTime.now().isAfter(deadline)) fail('the stranger did not reset');
    sleep(const Duration(milliseconds: 5));
  }
  dir.deleteSync(recursive: true);
}

Future<void> _resetAtOnce(List<Object> args) async {
  final go = ReceivePort();
  (args[2] as SendPort).send(go.sendPort);
  await go.first;
  final tcp = await RawSocket.connect(
    InternetAddress.loopbackIPv4,
    args[0] as int,
  );
  tcp.setRawOption(resetOnClose!);
  await tcp.close();
  File(args[1] as String).writeAsStringSync('');
}

/// How many descriptors this process has open: sockets, files, all.
int openDescriptors() {
  for (var tries = 0; ; tries++) {
    try {
      return Directory('/dev/fd').listSync(followLinks: false).length;
    } on FileSystemException {
      // One was closed while the list was read: read it again.
      if (tries == 100) rethrow;
    }
  }
}

/// How long after now the other side closes [socket], whatever it says
/// before; null when it is still open after [wait].
Future<Duration?> closedAfter(Stream<List<int>> socket, Duration wait) {
  final watch = Stopwatch()..start();
  final closed = Completer<Duration?>();
  void ended() {
    if (!closed.isCompleted) closed.complete(watch.elapsed);
  }

  socket.listen((_) {}, onError: (Object _) => ended(), onDone: ended);
  return closed.future.timeout(wait, onTimeout: () => null);
}

/// The first flight of a real TLS client, as it goes over the wire: its
/// ClientHello. A plain listener takes it, and the client is dropped.
Future<List<int>> recordedClientHello() async {
  final recorder = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final first = Completer<List<int>>();
  recorder.listen((socket) {
    socket.listen((bytes) {
      if (!first.isCompleted) first.complete(bytes);
      socket.destroy();
    }, onError: (Object _) {});
  });
  unawaited(
    SecureSocket.connect(
      InternetAddress.loopbackIPv4,
      recorder.port,
      context: _clientContext(),
      onBadCertificate: (_) => true,
    ).then((client) => client.destroy(), onError: (Object _) {}),
  );
  try {
    return await first.future.timeout(const Duration(seconds: 5));
  } finally {
    await recorder.close();
  }
}

/// Speaks the receiver's HTTP protocol the way the phone does, over TLS.
/// It accepts the certificate of [identity] only, or any when [acceptAny].
class Wire {
  Wire(
    this.port, {
    this.host = '127.0.0.1',
    CircleIdentity? identity,
    this.acceptAny = false,
  }) : identity = identity ?? testIdentity;

  final int port;
  final String host;
  final CircleIdentity identity;
  final bool acceptAny;

  HttpClient _client() =>
      HttpClient(context: _clientContext())
        ..badCertificateCallback = (cert, host, port) =>
            acceptAny || holdsCircleKey(cert.der, identity);

  /// Sends one request; [rawPath] goes out as written, so `%2F` stays encoded.
  Future<(int, String)> send(
    String method,
    String rawPath,
    List<int> body, {
    String? token = 't0k',
    int? takenAt,
    bool chunked = false,
    String offerId = '',
    String? file,
    String? folder,
    Map<String, String> headers = const {},
    void Function(HttpHeaders headers)? onHeaders,
  }) async {
    final client = _client();
    try {
      final req = await client.openUrl(
        method,
        Uri.parse('https://$host:$port$rawPath'),
      );
      if (token != null) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      if (takenAt != null) req.headers.set('x-taken-at', '$takenAt');
      if (offerId.isNotEmpty) req.headers.set('x-offer', offerId);
      if (file != null) req.headers.set('x-file', file);
      if (folder != null) req.headers.set('x-folder', folder);
      headers.forEach(req.headers.set);
      if (!chunked) req.contentLength = body.length;
      req.add(body);
      final res = await req.close();
      onHeaders?.call(res.headers);
      return (res.statusCode, await res.transform(utf8.decoder).join());
    } finally {
      client.close(force: true);
    }
  }

  Future<(int, Map<String, dynamic>?)> _json(
    String method,
    String path,
    List<int> body,
    String? token,
  ) async {
    final (status, text) = await send(method, path, body, token: token);
    Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      decoded = null;
    }
    return (status, decoded is Map<String, dynamic> ? decoded : null);
  }

  /// Asks to send. [kind] and [from] are left out of the request when
  /// `null`; [to] names the device the request is meant for; [files] is
  /// the list of the files, and [more] any other keys.
  Future<(int, Map<String, dynamic>?)> offer(
    int count,
    int bytes, {
    String? token = 't0k',
    String? kind = 'files',
    Object? from = const {'id': 'p1', 'name': 'Phone'},
    Object? to,
    Object? files,
    Map<String, Object?> more = const {},
  }) => _json(
    'POST',
    '/offer',
    utf8.encode(
      jsonEncode({
        'count': count,
        'bytes': bytes,
        'kind': ?kind,
        'from': ?from,
        'to': ?to,
        'files': ?files,
        ...more,
      }),
    ),
    token,
  );

  /// Posts [body] as JSON to [path] and reads the answer as JSON.
  Future<(int, Map<String, dynamic>?)> post(
    String path,
    Object? body, {
    String? token = 't0k',
  }) => _json('POST', path, utf8.encode(jsonEncode(body)), token);

  Future<(int, Map<String, dynamic>?)> check(
    String id, {
    String? token = 't0k',
  }) => _json('GET', '/offer/$id', const [], token);

  Future<(int, Map<String, dynamic>?)> done(
    String id, {
    String? token = 't0k',
  }) => _json('POST', '/offer/$id/done', const [], token);

  /// Sends [head] as-is over a raw socket and returns the response's status
  /// line; fails if nothing comes back within 2 s.
  Future<String> rawStatusLine(String head) async {
    final socket = await SecureSocket.connect(
      InternetAddress.loopbackIPv4,
      port,
      onBadCertificate: (_) => true,
    );
    try {
      socket.write(head);
      await socket.flush();
      final text = StringBuffer();
      await for (final chunk in socket.timeout(const Duration(seconds: 2))) {
        text.write(latin1.decode(chunk));
        final end = text.toString().indexOf('\r\n');
        if (end >= 0) return text.toString().substring(0, end);
      }
      return text.toString();
    } finally {
      socket.destroy();
    }
  }
}
