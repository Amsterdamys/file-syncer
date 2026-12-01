import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';

/// The name [file] is sent under: the last part of its path. Both `/` and
/// `\` end a folder's name, whatever device this runs on, so a Windows path
/// gives the file's name too. A receiver refuses a name that has either.
String fileName(File file) {
  final path = file.path;
  final slash = path.lastIndexOf('/');
  final backslash = path.lastIndexOf(r'\');
  return path.substring((slash > backslash ? slash : backslash) + 1);
}

enum UploadOutcome {
  /// The receiver confirmed the file is on disk.
  saved,

  /// This file didn't make it (rejected, or gone from this device); others
  /// may.
  failed,

  /// The receiver can't be reached; stop trying for now.
  networkError,
}

/// What a receiver says about a request to send files.
enum OfferState {
  /// Yes: send the files.
  accepted,

  /// It is asking its user; check again.
  asking,

  /// Its user said no.
  declined,

  /// It can't save files right now.
  unavailable,

  /// It is asking about, or receiving, another sender's request.
  busy,

  /// The request named a different device than the one that got it.
  other,

  /// The request is over, or the receiver doesn't know it.
  gone,
}

/// A device's answer to a new request; [id] names the request from then
/// on, [who] is the device that answered.
class OfferReply {
  const OfferReply(this.state, [this.id, this.who]);

  final OfferState state;
  final String? id;

  /// Never `null` in a reply that [PeerClient.offer] returns.
  final Peer? who;
}

/// Talks to the receiver on another device: asks before sending, then
/// sends one file at a time.
class PeerClient {
  PeerClient({
    required this.token,
    Duration connectTimeout = const Duration(seconds: 3),
    this.stallTimeout = const Duration(seconds: 10),
  }) : _client = HttpClient()..connectionTimeout = connectTimeout;

  /// What every request carries; asked for each time, because it changes
  /// when this device's code does.
  final String Function() token;
  final HttpClient _client;

  /// How long the network may refuse to take the next piece of a file
  /// before the transfer counts as stuck.
  final Duration stallTimeout;

  /// As much of a file as may still sit in this device's own send buffers
  /// once its last piece was handed over.
  static const int kBuffered = 4 * 1000 * 1000;

  /// How long the answer may take once the last piece of a file of [bytes]
  /// was handed to the network: [stall], plus a second for every 50 kB that
  /// may still be waiting in this device's send buffers (at most
  /// [kBuffered]). A sender can't see those buffers drain, so for the end of
  /// a file "nothing has moved" becomes a deadline that a working Wi-Fi
  /// link always beats.
  static Duration answerDeadline(
    int bytes, [
    Duration stall = const Duration(seconds: 10),
  ]) =>
      stall +
      Duration(seconds: (bytes < kBuffered ? bytes : kBuffered) ~/ 50000);

  static const _states = {
    kStateAccepted: OfferState.accepted,
    kStateAsking: OfferState.asking,
    kStateDeclined: OfferState.declined,
    kStateUnavailable: OfferState.unavailable,
    kStateBusy: OfferState.busy,
    kStateOther: OfferState.other,
    kStateGone: OfferState.gone,
  };

  /// Asks the device at [base] whether it takes [count] files of [bytes] in
  /// all, of [kind], [from] this device; [to] names the device the request
  /// is meant for. `null` when no usable answer came within [timeout]:
  /// nothing there, nothing said, or something that isn't File Syncer.
  Future<OfferReply?> offer(
    Uri base, {
    required int count,
    required int bytes,
    required OfferKind kind,
    required Peer from,
    String? to,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final json = await _call(
      'POST',
      base.replace(pathSegments: [kOfferSegment]),
      timeout,
      body: utf8.encode(
        jsonEncode({
          kCountKey: count,
          kBytesKey: bytes,
          kKindKey: kind.name,
          kFromKey: from.toJson(),
          kToKey: ?to,
        }),
      ),
    );
    final state = _states[json?[kStateKey]];
    final id = json?[kIdKey];
    final who = Peer.fromJson(json?[kWhoKey]);
    if (who == null) return null;
    return switch (state) {
      OfferState.accepted || OfferState.asking =>
        id is String && id.isNotEmpty ? OfferReply(state!, id, who) : null,
      OfferState.declined ||
      OfferState.unavailable ||
      OfferState.busy ||
      OfferState.other => OfferReply(state!, id is String ? id : null, who),
      OfferState.gone || null => null,
    };
  }

  /// Where request [id] stands now; `null` when the receiver gave no usable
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

  /// Tells the receiver that request [id] is over. Best effort: never
  /// throws and gives up after 3 s.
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
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer ${token()}',
        );
        request.contentLength = body.length;
        request.add(body);
        final response = await request.close();
        final text = await _text(response);
        if (response.statusCode != 200 || text == null) return null;
        final json = jsonDecode(text);
        return json is Map<String, dynamic> ? json : null;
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
  ///
  /// The file is handed to the network piece by piece and never held in
  /// memory as a whole. The transfer ends with `networkError` as soon as the
  /// network won't take the next piece for [stallTimeout], whatever the
  /// file's size, or when the answer doesn't come within [answerDeadline].
  Future<UploadOutcome> upload(Uri base, File file, String offerId) async {
    try {
      final length = await file.length();
      return await _send(base, file, offerId, length);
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
    final request = await _client
        .openUrl(
          'PUT',
          base.replace(pathSegments: [kUploadSegment, fileName(file)]),
        )
        .timeout(stallTimeout);
    try {
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer ${token()}')
        ..set(kTakenAtHeader, '${modified.millisecondsSinceEpoch}')
        ..set(kOfferHeader, offerId);
      request.contentLength = length;
      await for (final chunk in file.openRead()) {
        request.add(chunk);
        // Completes once the network has taken the piece.
        await request.flush().timeout(stallTimeout);
      }
      final response = await request.close().timeout(
        answerDeadline(length, stallTimeout),
      );
      final body = await _text(response).timeout(stallTimeout);
      return response.statusCode == 200 && body == kSavedBody
          ? UploadOutcome.saved
          : UploadOutcome.failed;
    } on TimeoutException {
      request.abort();
      rethrow;
    }
  }

  void close() => _client.close(force: true);
}
