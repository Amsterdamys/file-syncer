import 'dart:io';

import 'package:screensync_protocol/protocol.dart';

import 'filename.dart';

/// Starts the upload endpoint.
///
/// `PUT /upload/<name>` with `Authorization: Bearer <token>` and a
/// `Content-Length` stores the body as `<name>` in [destDir] and answers
/// `200 saved` only once the whole file is on disk.
Future<HttpServer> startReceiver({
  required Directory destDir,
  required String token,
  int port = kPort,
  InternetAddress? address,
  void Function(String line) log = print,
}) async {
  destDir.createSync(recursive: true);
  for (final entity in destDir.listSync(followLinks: false)) {
    if (entity is File && entity.path.endsWith('.part')) entity.deleteSync();
  }
  // anyIPv6 is dual-stack: it accepts IPv4 connections too.
  final server =
      await HttpServer.bind(address ?? InternetAddress.anyIPv6, port);
  server.listen((request) {
    _handle(request, destDir, token, log).catchError((Object e) async {
      // Last resort: no request may take the receiver down.
      log('500 $e: ${request.method} ${request.uri.path}');
      try {
        await _reply(request, 500, 'error');
      } catch (_) {
        // The reply was already started or the phone is gone.
      }
    });
  });
  return server;
}

Future<void> _handle(
  HttpRequest request,
  Directory destDir,
  String token,
  void Function(String line) log,
) async {
  final where = '${request.method} ${request.uri.path}';

  Future<void> reject(int status, String reason) async {
    log('$status $reason: $where');
    await _reply(request, status, reason);
  }

  final List<String> segments;
  try {
    segments = request.uri.pathSegments;
  } on FormatException {
    return reject(400, 'bad path');
  }
  if (request.method != 'PUT' ||
      segments.length != 2 ||
      segments[0] != kUploadSegment) {
    return reject(404, 'not found');
  }
  final auth = request.headers[HttpHeaders.authorizationHeader];
  if (auth == null || auth.length != 1 || auth.single != 'Bearer $token') {
    return reject(401, 'unauthorized');
  }
  final name = safeFileName(segments[1]);
  if (name == null) return reject(400, 'bad name');
  final expected = request.contentLength;
  if (expected < 0) return reject(411, 'length required');

  destDir.createSync(recursive: true);
  final part = File('${destDir.path}/$name.part');
  try {
    final sink = part.openWrite();
    try {
      await sink.addStream(request);
    } finally {
      await sink.close();
    }
    final received = part.lengthSync();
    if (received != expected) {
      part.deleteSync();
      await reject(400, 'size mismatch');
      return;
    }
    final saved = part.renameSync('${destDir.path}/$name');
    final takenAt = int.tryParse(request.headers.value(kTakenAtHeader) ?? '');
    if (takenAt != null) {
      saved.setLastModifiedSync(DateTime.fromMillisecondsSinceEpoch(takenAt));
    }
    log('saved $name ($received bytes)');
    await _reply(request, 200, kSavedBody);
  } catch (e) {
    if (part.existsSync()) part.deleteSync();
    log('500 $e: $where');
    try {
      await _reply(request, 500, 'error');
    } catch (_) {
      // The phone is gone; nothing left to tell it.
    }
  }
}

Future<void> _reply(HttpRequest request, int status, String body) async {
  request.response
    ..statusCode = status
    ..write(body);
  await request.response.close();
}
