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

/// The way to stop a send that is under way: whoever holds it calls
/// [cancel], and whoever does the work looks at [cancelled] or waits for
/// [whenCancelled]. Once on, it stays on.
///
/// A signal made under another one is on as soon as that one is, and can
/// be turned on by itself: for a part of the work that may have to stop
/// while the rest goes on.
class CancelSignal {
  CancelSignal([this._above]) {
    unawaited(_above?.whenCancelled.then((_) => cancel()));
  }

  final CancelSignal? _above;
  final _done = Completer<void>();

  bool get cancelled => _done.isCompleted || (_above?.cancelled ?? false);

  /// Completes when the send is stopped; never when it isn't.
  Future<void> get whenCancelled => _done.future;

  void cancel() {
    if (!_done.isCompleted) _done.complete();
  }
}

enum UploadOutcome {
  /// The receiver confirmed the file is on disk.
  saved,

  /// The user of this device stopped the send before the file was through.
  cancelled,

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
  const OfferReply(this.state, [this.id, this.who, this.atOnce = 1]);

  final OfferState state;
  final String? id;

  /// Never `null` in a reply that [PeerClient.offer] returns.
  final Peer? who;

  /// How many files of the request the device takes at the same time:
  /// from 1 to [kUploadsAtOnce]. A device from before it could say so
  /// takes one.
  final int atOnce;
}

/// Talks to the receiver on another device: asks before sending, then
/// sends the files, each in a request of its own.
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
  /// link always beats. With [sharing] files going at the same time, each
  /// gets that part of the link, and that many times as long.
  static Duration answerDeadline(
    int bytes, [
    Duration stall = const Duration(seconds: 10),
    int sharing = 1,
  ]) =>
      stall +
      Duration(
        seconds:
            (bytes < kBuffered ? bytes : kBuffered) ~/
            50000 *
            (sharing < 1 ? 1 : sharing),
      );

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
  ///
  /// [files] is the list of the files, for the device to show. It goes
  /// along when the request stays within [kMaxOfferBytes]. A device from
  /// before requests listed their files ignores it in a short request
  /// and refuses a long one with "400": it is then asked once more,
  /// without the list.
  Future<OfferReply?> offer(
    Uri base, {
    required int count,
    required int bytes,
    required OfferKind kind,
    required Peer from,
    String? to,
    List<OfferFile> files = const [],
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final url = base.replace(pathSegments: [kOfferSegment]);
    List<int> body({required bool listed}) => utf8.encode(
      jsonEncode({
        kCountKey: count,
        kBytesKey: bytes,
        kKindKey: kind.name,
        kFromKey: from.toJson(),
        kToKey: ?to,
        if (listed) kFilesKey: [for (final file in files) file.toJson()],
      }),
    );
    var request = files.isEmpty ? null : body(listed: true);
    if (request != null && request.length > kMaxOfferBytes) request = null;
    final listed = request != null;
    var (status, json) = await _exchange(
      'POST',
      url,
      timeout,
      body: request ?? body(listed: false),
    );
    if (listed && status == HttpStatus.badRequest) {
      (status, json) = await _exchange(
        'POST',
        url,
        timeout,
        body: body(listed: false),
      );
    }
    final state = _states[json?[kStateKey]];
    final id = json?[kIdKey];
    final who = Peer.fromJson(json?[kWhoKey]);
    if (who == null) return null;
    final said = json?[kAtOnceKey];
    final atOnce = said is int && said >= 1
        ? (said > kUploadsAtOnce ? kUploadsAtOnce : said)
        : 1;
    return switch (state) {
      OfferState.accepted || OfferState.asking =>
        id is String && id.isNotEmpty
            ? OfferReply(state!, id, who, atOnce)
            : null,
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
  }) async => (await _exchange(method, url, timeout, body: body)).$2;

  /// One small JSON exchange: the status of the answer, `null` when none
  /// came, and the JSON object in a 200, `null` for anything else.
  Future<(int?, Map<String, dynamic>?)> _exchange(
    String method,
    Uri url,
    Duration timeout, {
    List<int> body = const [],
  }) async {
    int? status;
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
        status = response.statusCode;
        final text = await _text(response);
        if (status != 200 || text == null) return (status, null);
        final json = jsonDecode(text);
        return (status, json is Map<String, dynamic> ? json : null);
      }().timeout(timeout);
    } on SocketException {
      return (status, null);
    } on HttpException {
      return (status, null);
    } on TimeoutException {
      return (status, null);
    } on FormatException {
      return (status, null);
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
  ///
  /// [onProgress] hears how many bytes of the file the network has taken,
  /// after every piece. [cancel] stops the upload at once, also while the
  /// network takes nothing; the outcome is then `cancelled`.
  ///
  /// [index] is the file's place in the list of its request, which the
  /// receiver is told. [sharing] is how many files of the request go at
  /// the same time, this one among them: the answer may then take longer.
  Future<UploadOutcome> upload(
    Uri base,
    File file,
    String offerId, {
    int? index,
    int sharing = 1,
    void Function(int sent)? onProgress,
    CancelSignal? cancel,
  }) async {
    bool stopped() => cancel?.cancelled ?? false;
    if (stopped()) return UploadOutcome.cancelled;
    try {
      final length = await file.length();
      return await _send(
        base,
        file,
        offerId,
        length,
        index,
        sharing,
        onProgress,
        cancel,
      );
    } on FileSystemException {
      return stopped() ? UploadOutcome.cancelled : UploadOutcome.failed;
    } on SocketException {
      return stopped() ? UploadOutcome.cancelled : UploadOutcome.networkError;
    } on HttpException {
      return stopped() ? UploadOutcome.cancelled : UploadOutcome.networkError;
    } on TimeoutException {
      return stopped() ? UploadOutcome.cancelled : UploadOutcome.networkError;
    }
  }

  Future<UploadOutcome> _send(
    Uri base,
    File file,
    String offerId,
    int length,
    int? index,
    int sharing,
    void Function(int sent)? onProgress,
    CancelSignal? cancel,
  ) async {
    final modified = await file.lastModified();
    final request = await _client
        .openUrl(
          'PUT',
          base.replace(pathSegments: [kUploadSegment, fileName(file)]),
        )
        .timeout(stallTimeout);
    // A stop ends the request wherever it stands, also in the middle of a
    // wait for the network. Once the upload is over, a stop is not for it.
    var over = false;
    unawaited(
      cancel?.whenCancelled.then((_) {
        if (!over) request.abort();
      }),
    );
    try {
      if (cancel?.cancelled ?? false) {
        // Stopped while the request was being opened: nothing was sent,
        // but its connection is open and would stay so.
        request.abort();
        return UploadOutcome.cancelled;
      }
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer ${token()}')
        ..set(kTakenAtHeader, '${modified.millisecondsSinceEpoch}')
        ..set(kOfferHeader, offerId);
      if (index != null) request.headers.set(kFileHeader, '$index');
      request.contentLength = length;
      var sent = 0;
      await for (final chunk in file.openRead()) {
        if (cancel?.cancelled ?? false) return UploadOutcome.cancelled;
        request.add(chunk);
        // Completes once the network has taken the piece.
        await request.flush().timeout(stallTimeout);
        sent += chunk.length;
        onProgress?.call(sent);
      }
      final response = await request.close().timeout(
        answerDeadline(length, stallTimeout, sharing),
      );
      final body = await _text(response).timeout(stallTimeout);
      return response.statusCode == 200 && body == kSavedBody
          ? UploadOutcome.saved
          : UploadOutcome.failed;
    } on TimeoutException {
      request.abort();
      rethrow;
    } finally {
      over = true;
    }
  }

  void close() => _client.close(force: true);
}
