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

/// What the Mac says about a request to send screenshots.
enum OfferState {
  /// Yes: send the files.
  accepted,

  /// It is asking its user; check again.
  asking,

  /// Its user said no.
  declined,

  /// It can't save files right now.
  unavailable,

  /// The request is over, or the Mac doesn't know it.
  gone,
}

/// The Mac's answer to a new request; [id] names the request from then on.
class OfferReply {
  const OfferReply(this.state, [this.id]);

  final OfferState state;
  final String? id;
}

/// Talks to the receiver on the Mac: asks before sending, then sends one
/// screenshot at a time.
class MacClient {
  MacClient({
    required this.token,
    Duration connectTimeout = const Duration(seconds: 3),
    this.stallTimeout = const Duration(seconds: 10),
  }) : _client = HttpClient()..connectionTimeout = connectTimeout;

  final String token;
  final HttpClient _client;

  /// How long a file may take before any allowance for its size.
  final Duration stallTimeout;

  /// The longest a file of [bytes] may take: [stall], plus a second for
  /// every 50 kB. The phone can't see how much of a file is still waiting in
  /// its own send buffer, so "nothing has moved" becomes a deadline that a
  /// working Wi-Fi link always beats.
  static Duration deadlineFor(
    int bytes, [
    Duration stall = const Duration(seconds: 10),
  ]) =>
      stall + Duration(seconds: bytes ~/ 50000);

  static const _states = {
    kStateAccepted: OfferState.accepted,
    kStateAsking: OfferState.asking,
    kStateDeclined: OfferState.declined,
    kStateUnavailable: OfferState.unavailable,
    kStateGone: OfferState.gone,
  };

  /// Asks the Mac at [base] whether it takes [count] screenshots of [bytes]
  /// in all. `null` when no usable answer came within [timeout]: nothing
  /// there, nothing said, or something that isn't the receiver.
  Future<OfferReply?> offer(
    Uri base, {
    required int count,
    required int bytes,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final json = await _call(
      'POST',
      base.replace(pathSegments: [kOfferSegment]),
      timeout,
      body: utf8.encode(jsonEncode({kCountKey: count, kBytesKey: bytes})),
    );
    final state = _states[json?[kStateKey]];
    final id = json?[kIdKey];
    return switch (state) {
      OfferState.accepted || OfferState.asking =>
        id is String && id.isNotEmpty ? OfferReply(state!, id) : null,
      OfferState.declined ||
      OfferState.unavailable =>
        OfferReply(state!, id is String ? id : null),
      OfferState.gone || null => null,
    };
  }

  /// Where request [id] stands now; `null` when the Mac gave no usable
  /// answer within [timeout].
  Future<OfferState?> check(
    Uri base,
    String id, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final json = await _call(
      'GET',
      base.replace(pathSegments: [kOfferSegment, id]),
      timeout,
    );
    return _states[json?[kStateKey]];
  }

  /// Tells the Mac that request [id] is over. Best effort: never throws and
  /// gives up after 3 s.
  Future<void> done(Uri base, String id) => _call(
        'POST',
        base.replace(pathSegments: [kOfferSegment, id, kDoneSegment]),
        const Duration(seconds: 3),
      );

  /// One small JSON exchange; `null` for anything but a 200 with a JSON
  /// object in it.
  Future<Map<String, dynamic>?> _call(
    String method,
    Uri url,
    Duration timeout, {
    List<int> body = const [],
  }) async {
    try {
      return await () async {
        final request = await _client.openUrl(method, url);
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        request.contentLength = body.length;
        request.add(body);
        final response = await request.close();
        final text = await _text(response);
        if (response.statusCode != 200 || text == null) return null;
        final json = jsonDecode(text);
        return json is Map<String, dynamic> ? json : null;
      }()
          .timeout(timeout);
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

  /// The reply body as text, or `null` when it is longer than any reply of
  /// the receiver or isn't UTF-8.
  static Future<String?> _text(HttpClientResponse response) async {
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

  /// PUTs [file] to `base/upload/<name>` as part of request [offerId];
  /// `saved` only on `200 saved`.
  Future<UploadOutcome> upload(Uri base, File file, String offerId) async {
    try {
      final length = await file.length();
      return await _send(base, file, offerId, length)
          .timeout(deadlineFor(length, stallTimeout));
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

  Future<UploadOutcome> _send(
    Uri base,
    File file,
    String offerId,
    int length,
  ) async {
    final modified = await file.lastModified();
    final request = await _client.openUrl(
      'PUT',
      base.replace(pathSegments: [kUploadSegment, fileName(file)]),
    );
    request.headers
      ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
      ..set(kTakenAtHeader, '${modified.millisecondsSinceEpoch}')
      ..set(kOfferHeader, offerId);
    request.contentLength = length;
    await request.addStream(file.openRead());
    final response = await request.close();
    final body = await _text(response);
    return response.statusCode == 200 && body == kSavedBody
        ? UploadOutcome.saved
        : UploadOutcome.failed;
  }

  void close() => _client.close(force: true);
}
