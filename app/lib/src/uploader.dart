import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';

import 'scanner.dart';

enum UploadOutcome {
  /// The Mac confirmed the file is on disk.
  saved,

  /// This file didn't make it (rejected, or gone from the phone); others may.
  failed,

  /// The Mac can't be reached; stop trying for now.
  networkError,
}

/// Sends one screenshot at a time to the receiver.
class Uploader {
  Uploader({
    required String token,
    Duration connectTimeout = const Duration(seconds: 3),
    this.fileTimeout = const Duration(seconds: 60),
  })  : _token = token,
        _client = HttpClient()..connectionTimeout = connectTimeout;

  final String _token;
  final HttpClient _client;
  final Duration fileTimeout;

  /// PUTs [file] to `base/upload/<name>`; `saved` only on `200 saved`.
  Future<UploadOutcome> upload(Uri base, File file) async {
    try {
      return await _send(base, file).timeout(fileTimeout);
    } on FileSystemException {
      return UploadOutcome.failed;
    } on SocketException {
      return UploadOutcome.networkError;
    } on HttpException {
      return UploadOutcome.networkError;
    } on TimeoutException {
      return UploadOutcome.networkError;
    }
  }

  Future<UploadOutcome> _send(Uri base, File file) async {
    final length = await file.length();
    final modified = await file.lastModified();
    final request = await _client.openUrl(
      'PUT',
      base.replace(pathSegments: [kUploadSegment, fileName(file)]),
    );
    request.headers
      ..set(HttpHeaders.authorizationHeader, 'Bearer $_token')
      ..set(kTakenAtHeader, '${modified.millisecondsSinceEpoch}');
    request.contentLength = length;
    await request.addStream(file.openRead());
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    return response.statusCode == 200 && body == kSavedBody
        ? UploadOutcome.saved
        : UploadOutcome.failed;
  }

  void close() => _client.close(force: true);
}
