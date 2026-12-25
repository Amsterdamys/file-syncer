import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show Listenable, visibleForTesting;
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_protocol/tls_socket.dart';

/// An HTTPS client that reaches only the devices of [identity]'s circle:
/// a connection is kept only when the server's own certificate holds the
/// circle's key ([holdsCircleKey]). With no [identity] (no key yet), no
/// device is reached. It is the one client for talking to the devices of a
/// circle, so that this check exists in one place.
///
/// The client checks against the [identity] it was made with, for as long
/// as it lives: a client for another key is another client.
///
/// [connectTimeout] is how long a connection may take to be there, its
/// handshake included; [reachTimeout], how long of it an address gets to
/// take the connection at all. The second is for asking many addresses,
/// most of which belong to nobody: one that has taken the connection is a
/// device, which may be slow, or this one is.
HttpClient circleClient(
  CircleIdentity? identity, {
  Duration? connectTimeout,
  Duration? reachTimeout,
}) => _tlsClient(
  (certificate) =>
      identity != null && holdsCircleKey(certificate.der, identity),
  connectTimeout: connectTimeout,
  reachTimeout: reachTimeout,
);

/// An HTTPS client that takes any certificate: for a device that is being
/// added, which has no key yet to check one with. Nothing secret of a
/// circle may go through it. The two times are those of [circleClient].
HttpClient anyCertificateClient({
  Duration? connectTimeout,
  Duration? reachTimeout,
}) => _tlsClient(
  (_) => true,
  connectTimeout: connectTimeout,
  reachTimeout: reachTimeout,
);

/// The client that [circleClient] and [anyCertificateClient] are, with a
/// check of the test's own: so that a test can see that the server's own
/// certificate is checked as well as the one the handshake was shown,
/// whichever certificate this system shows the handshake.
@visibleForTesting
HttpClient checkedClient(
  bool Function(X509Certificate certificate) accepts, {
  Duration? connectTimeout,
}) => _tlsClient(accepts, connectTimeout: connectTimeout);

/// An HTTPS client whose every connection is TLS 1.2 or later, kept only
/// when the server's own certificate passes [accepts]. No roots are
/// trusted, so that no certificate counts on any other ground.
///
/// The certificate is checked twice. The system's check hands one over
/// during the handshake, which may be another certificate of the chain the
/// server sent (Dart does not promise the server's own). Once TLS is up,
/// the server's own (the leaf, whose key the connection runs on) is checked
/// too, before the connection is handed to the client: no byte of a request
/// goes out before both checks have passed.
///
/// [connectTimeout] counts the handshake as well as the connecting,
/// [reachTimeout] the connecting alone. Given up, by either time or by
/// closing the client, a connection is closed at once, wherever it is
/// ([startTlsConnect]): a device that takes the connection and never
/// answers its TLS keeps nothing open here.
HttpClient _tlsClient(
  bool Function(X509Certificate certificate) accepts, {
  Duration? connectTimeout,
  Duration? reachTimeout,
}) {
  final context = SecurityContext(withTrustedRoots: false)
    ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_2;
  return HttpClient(context: context)
    ..connectionTimeout = connectTimeout
    // Always straight to the device: through a proxy, the TLS that is
    // checked here would be the proxy's.
    ..findProxy = ((_) => 'DIRECT')
    ..connectionFactory = (url, _, _) async {
      final task = await startTlsConnect(
        url.host,
        url.port,
        context: context,
        onBadCertificate: accepts,
        reachTimeout: reachTimeout,
      );
      // Given up by the client (its time ran out, or it was closed) just as
      // TLS came up: the connection that comes up after all is closed.
      var givenUp = false;
      final checked = task.socket.then((socket) {
        final leaf = socket.peerCertificate;
        if (!givenUp && leaf != null && accepts(leaf)) return socket;
        socket.destroy();
        if (givenUp) throw const SocketException('The connection was given up');
        throw const HandshakeException('The server\'s certificate is refused');
      });
      return ConnectionTask.fromSocket(checked, () {
        givenUp = true;
        task.cancel();
      });
    };
}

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

  /// The request's plan was made for another receiving folder than the
  /// device has now: nothing was done there.
  stale,
}

/// How a question of the check for duplicates was answered.
enum AskedHow {
  /// The device answered it.
  answered,

  /// The device knows no such question ("404"): a version from before.
  cannot,

  /// No usable answer: nothing there, no connection, not this circle.
  unreachable,
}

/// The answer to a question of the check for duplicates: [reply] and
/// [who] gave it, when it was [AskedHow.answered].
class Asked<T> {
  const Asked(this.how, [this.reply, this.who]);

  final AskedHow how;
  final T? reply;
  final Peer? who;
}

/// The answer to a question of auto-sync: [reply] and [who] gave it; or
/// the rule is not allowed there ([refused] says why); or the device
/// knows no such question ([cannot]: a version from before); or no
/// usable answer came (none of them).
class SyncReply<T> {
  const SyncReply(T this.reply, Peer this.who) : refused = null, cannot = false;
  const SyncReply.refused(SyncWhy this.refused, Peer this.who)
    : reply = null,
      cannot = false;
  const SyncReply.cannot()
    : reply = null,
      who = null,
      refused = null,
      cannot = true;
  const SyncReply.none()
    : reply = null,
      who = null,
      refused = null,
      cannot = false;

  final T? reply;
  final Peer? who;
  final SyncWhy? refused;
  final bool cannot;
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

/// How this device reaches the devices of its circle, both made from one
/// key: a device is reached only when its certificate holds [identity]'s
/// key, and a request to it carries [bearer].
typedef CircleAccess = ({CircleIdentity identity, String bearer});

/// Talks to the receiver on another device: asks before sending, then
/// sends the files, each in a request of its own. Everything goes over TLS,
/// and only to a device of this device's circle.
///
/// It also carries the new device's two steps of being added
/// ([joinStart], [joinFinish]), which take any certificate.
class PeerClient {
  PeerClient({
    required this.access,
    Listenable? keyChanges,
    this.connectTimeout = const Duration(seconds: 3),
    this.stallTimeout = const Duration(seconds: 10),
    this.joinTimeout = kJoinStepTimeout,
  }) : _keyChanges = keyChanges {
    keyChanges?.addListener(_keyChanged);
  }

  /// This device's circle as it is now; `null` while it has no key, and
  /// then no device is reached. Asked for once at the start of each
  /// request, which keeps what it got to its end: the connection is
  /// checked against that identity and the request carries that bearer.
  /// A key that changes meanwhile never lends its bearer to a connection
  /// checked against the key before it; and a request whose key changed
  /// while it was connected is dropped before it sends a byte.
  final CircleAccess? Function() access;

  /// How long a device gets to take the connection, TLS included.
  final Duration connectTimeout;

  /// How long the network may refuse to take the next piece of a file
  /// before the transfer counts as stuck.
  final Duration stallTimeout;

  /// How long each step of being added may take, from the connection to
  /// the last byte of the answer.
  final Duration joinTimeout;

  /// Tells of changes that may be a new key (the app's settings): one
  /// that is closes the client of the key before at once, with every
  /// connection it holds or is still making.
  final Listenable? _keyChanges;

  /// The client of [_clientIdentity], the circle of the last request.
  HttpClient? _client;
  CircleIdentity? _clientIdentity;
  bool _closed = false;

  /// The key changed (Reset encryption, or this device was added to others):
  /// every connection made under the key before ends now, also one still
  /// waiting for a device that never finishes its handshake, and what was
  /// under way on it fails at once; the send it belonged to is stopped by
  /// the same change, in the send controller. Otherwise such a connection
  /// would end only at the next request, or at the connect limit.
  void _keyChanged() {
    final client = _client;
    if (client == null || identical(access()?.identity, _clientIdentity)) {
      return;
    }
    client.close(force: true);
    _client = null;
    _clientIdentity = null;
  }

  /// The client for the circle of [identity]. Each circle has a client of
  /// its own: when a request comes with another identity than the last
  /// one, the client of that one is closed with every connection it holds,
  /// so that a connection checked against another key never carries a
  /// request again, even when nobody told this client that the key
  /// changed.
  HttpClient _clientFor(CircleIdentity identity) {
    if (_closed) throw StateError('The client is closed');
    final client = _client;
    if (client != null && identical(identity, _clientIdentity)) return client;
    client?.close(force: true);
    _clientIdentity = identity;
    return _client = circleClient(identity, connectTimeout: connectTimeout);
  }

  /// Whether this device's key is still the one of [circle], which a
  /// request took at its start.
  bool _still(CircleAccess circle) =>
      identical(access()?.identity, circle.identity);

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
    kStateStale: OfferState.stale,
  };

  /// Asks the device at [base] which of [items] are there, as part of
  /// the check [check] (`POST /check`). At most `kMaxCheckItems` at a
  /// time.
  Future<Asked<PresenceReply>> presence(
    Uri base,
    String check,
    List<CheckItem> items, {
    Duration timeout = const Duration(seconds: 10),
  }) => _ask(
    _at(base, [kCheckSegment]),
    PresenceRequest(check, items).toJson(),
    timeout,
    PresenceReply.fromJson,
  );

  /// Asks the device at [base] whether its files are the same as
  /// [items], by their digests (`POST /check/same`). An item answered
  /// "wait" is still being read there: ask again with it. At most
  /// `kMaxSameItems` at a time.
  Future<Asked<SameReply>> same(
    Uri base,
    String check,
    List<SameItem> items, {
    Duration timeout = const Duration(seconds: 10),
  }) => _ask(
    _at(base, [kCheckSegment, kSameSegment]),
    SameRequest(check, items).toJson(),
    timeout,
    SameReply.fromJson,
  );

  /// Tells the device at [base] that the check [check] is over: what it
  /// still reads for it is given up. Best effort, as [done].
  Future<void> endCheck(Uri base, String check) => _call(
    'POST',
    _at(base, [kCheckSegment, check, kDoneSegment]),
    const Duration(seconds: 3),
  );

  Future<Asked<T>> _ask<T>(
    Uri url,
    Map<String, Object> body,
    Duration timeout,
    T? Function(Object? json) read,
  ) async {
    final (status, json) = await _exchange(
      'POST',
      url,
      timeout,
      body: utf8.encode(jsonEncode(body)),
      limit: kMaxCheckBytes,
    );
    if (status == HttpStatus.notFound) return const Asked(AskedHow.cannot);
    final reply = read(json);
    final who = Peer.fromJson(json?[kWhoKey]);
    if (reply == null || who == null) return const Asked(AskedHow.unreachable);
    return Asked(AskedHow.answered, reply, who);
  }

  /// Asks the device at [base] whether it takes [count] files of [bytes] in
  /// all, of [kind], [from] this device; [to] names the device the request
  /// is meant for. `null` when no usable answer came within [timeout]:
  /// nothing there, nothing said, or something that isn't File Syncer.
  ///
  /// [files] is the list of the files, for the device to show, each with
  /// the folder it lies in. It goes along when the request stays within
  /// [kMaxOfferBytes]: without the folders when they make it too long. A device from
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
    OfferPlan? plan,
    Duration timeout = const Duration(seconds: 5),
    String? sync,
    SyncScope syncScope = SyncScope.fresh,
    void Function(SyncWhy why)? onUnapproved,
  }) async {
    final url = _at(base, [kOfferSegment]);
    List<int> body({required bool listed, bool folders = true}) => utf8.encode(
      jsonEncode({
        kCountKey: count,
        kBytesKey: bytes,
        kKindKey: kind.name,
        kFromKey: from.toJson(),
        kToKey: ?to,
        // What the user confirmed after a check: a device from before
        // is never sent one.
        kPlanKey: ?plan?.toJson(),
        // This device can be asked for what does not arrive.
        if (kind == OfferKind.files && sync == null) kRestKey: true,
        // A batch of a rule of auto-sync: only ever to a device that
        // said it knows them ([syncOffer]).
        kSyncKey: ?sync,
        if (sync != null && syncScope == SyncScope.all)
          kScopeKey: syncScope.wire,
        if (listed)
          kFilesKey: [
            for (final file in files)
              folders
                  ? file.toJson()
                  : OfferFile(file.name, file.bytes, copy: file.copy).toJson(),
          ],
      }),
    );
    var request = files.isEmpty ? null : body(listed: true);
    // Too long with the folders: the names and sizes alone, which is what
    // the list is for first.
    if (request != null &&
        request.length > kMaxOfferBytes &&
        files.any((file) => file.folder != null)) {
      request = body(listed: true, folders: false);
    }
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
    if (sync != null) {
      if (SyncRefusal.fromJson(json) case final refusal?) {
        onUnapproved?.call(refusal.why);
        return null;
      }
    }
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
      OfferState.stale ||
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
    final json = await _call('GET', _at(base, [kOfferSegment, id]), timeout);
    return _states[json?[kStateKey]];
  }

  /// Tells the receiver that request [id] is over. Best effort: never
  /// throws and gives up after 3 s.
  Future<void> done(Uri base, String id) => _call(
    'POST',
    _at(base, [kOfferSegment, id, kDoneSegment]),
    const Duration(seconds: 3),
  );

  /// Asks the device at [base], which sent this one the request [id], for
  /// what did not arrive of it; `null` when it gave no usable answer.
  Future<RestAnswer?> rest(
    Uri base,
    String id,
    RestAsk ask, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final json = await _call(
      'POST',
      _at(base, [kOfferSegment, id, kRestSegment]),
      timeout,
      body: utf8.encode(jsonEncode(ask.toJson())),
    );
    return RestAnswer.values.asNameMap()[json?[kStateKey]];
  }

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
    int limit = 4096,
  }) async {
    int? status;
    final circle = access();
    if (circle == null) return (null, null);
    try {
      return await () async {
        final request = await _clientFor(circle.identity).openUrl(method, url);
        if (!_still(circle)) {
          request.abort();
          return (null, null);
        }
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer ${circle.bearer}',
        );
        request.contentLength = body.length;
        request.add(body);
        final response = await request.close();
        status = response.statusCode;
        final text = await _text(response, limit);
        if (status != 200 || text == null) return (status, null);
        final json = jsonDecode(text);
        return (status, json is Map<String, dynamic> ? json : null);
      }().timeout(timeout);
    } on SocketException {
      return (status, null);
    } on TlsException {
      // A certificate that is not the circle's, or no TLS at all.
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
  static Future<String?> _text(
    HttpClientResponse response, [
    int limit = 4096,
  ]) async {
    final bytes = <int>[];
    await for (final chunk in response) {
      bytes.addAll(chunk);
      if (bytes.length > limit) return null;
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
  /// [folder] is the folder the file lies in when it was picked with a
  /// folder, from that folder's own name down (`Trip/day 1`). [onSaved]
  /// hears the name the file was saved under on the other device, with
  /// its folder (`Trip/Coast (2).mov`), when that device says it.
  Future<UploadOutcome> upload(
    Uri base,
    File file,
    String offerId, {
    int? index,
    int sharing = 1,
    String? folder,
    void Function(int sent)? onProgress,
    void Function(String savedAs)? onSaved,
    CancelSignal? cancel,
    String? delivery,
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
        folder,
        onProgress,
        cancel,
        onSaved,
        delivery,
      );
    } on FileSystemException {
      return stopped() ? UploadOutcome.cancelled : UploadOutcome.failed;
    } on SocketException {
      return stopped() ? UploadOutcome.cancelled : UploadOutcome.networkError;
    } on TlsException {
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
    String? folder,
    void Function(int sent)? onProgress,
    CancelSignal? cancel,
    void Function(String savedAs)? onSaved,
    String? delivery,
  ) async {
    final modified = await file.lastModified();
    // Taken here, right before the connection, and kept to the end.
    final circle = access();
    if (circle == null) return UploadOutcome.networkError;
    final request = await _clientFor(circle.identity)
        .openUrl('PUT', _at(base, [kUploadSegment, fileName(file)]))
        .timeout(stallTimeout);
    // A stop ends the request wherever it stands, also in the middle of a
    // wait for the network. The stop signal is the whole send's and lives as
    // long as the send: it is waited for once for this file, and what it
    // reaches is let go when the file is over, as a stop is not for it
    // then. Each wait for the network races a completer of its own, which
    // the stop completes.
    HttpClientRequest? live = request;
    Completer<void>? waiting;
    unawaited(
      cancel?.whenCancelled.then((_) {
        live?.abort();
        final wait = waiting;
        if (wait != null && !wait.isCompleted) wait.complete();
      }),
    );
    try {
      if (cancel?.cancelled ?? false) {
        // Stopped while the request was being opened: nothing was sent,
        // but its connection is open and would stay so.
        request.abort();
        return UploadOutcome.cancelled;
      }
      if (!_still(circle)) {
        // This device's key changed while the connection was being made:
        // the device at the other end may be one that only the old key
        // reaches, a lost one. Nothing goes to it.
        request.abort();
        return UploadOutcome.networkError;
      }
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer ${circle.bearer}')
        ..set(kTakenAtHeader, '${modified.millisecondsSinceEpoch}')
        ..set(kOfferHeader, offerId);
      if (index != null) request.headers.set(kFileHeader, '$index');
      if (delivery != null) request.headers.set(kSyncFileHeader, delivery);
      if (folder != null && folder.isNotEmpty) {
        request.headers.set(kFolderHeader, Uri.encodeComponent(folder));
      }
      request.contentLength = length;
      var sent = 0;
      await for (final chunk in file.openRead()) {
        if (cancel?.cancelled ?? false) return UploadOutcome.cancelled;
        request.add(chunk);
        // Completes once the network has taken the piece, or at a stop: a
        // TLS connection that the network takes nothing from does not end
        // this wait when it is aborted.
        final wait = waiting = Completer<void>();
        await Future.any([request.flush(), wait.future]).timeout(stallTimeout);
        if (cancel?.cancelled ?? false) return UploadOutcome.cancelled;
        sent += chunk.length;
        onProgress?.call(sent);
      }
      final response = await request.close().timeout(
        answerDeadline(length, stallTimeout, sharing),
      );
      final body = await _text(response).timeout(stallTimeout);
      if (response.statusCode != 200 || body != kSavedBody) {
        return UploadOutcome.failed;
      }
      // The name it has there, when the device says it.
      final said = response.headers.value(kSavedAsHeader);
      if (said != null && said.isNotEmpty) {
        try {
          onSaved?.call(Uri.decodeComponent(said));
        } on ArgumentError {
          // Not a name: none was said.
        }
      }
      return UploadOutcome.saved;
    } on TimeoutException {
      request.abort();
      rethrow;
    } finally {
      live = null;
      waiting = null;
    }
  }

  /// Asks whatever listens at [base], as a device of this circle, who
  /// it is and whether it can be asked to receive a folder by itself
  /// (`"sync": true` in `GET /who`). `null` when no device of the circle
  /// answered.
  Future<({Peer who, bool sync})?> whoSyncs(
    Uri base, {
    Duration timeout = const Duration(seconds: 3),
  }) async {
    final json = await _call('GET', _at(base, [kWhoSegment]), timeout);
    final who = Peer.fromJson(json?[kWhoKey]);
    if (json == null || who == null) return null;
    return (who: who, sync: json[kSyncKey] == true);
  }

  /// One question of auto-sync: [body] to [segments], read with [read].
  /// Never sent to a device that did not say it knows them: the caller
  /// sees to that.
  Future<SyncReply<T>> _sync<T>(
    Uri base,
    List<String> segments,
    Map<String, Object> body,
    Duration timeout,
    T? Function(Object? json) read,
  ) async {
    final (status, json) = await _exchange(
      'POST',
      _at(base, segments),
      timeout,
      body: utf8.encode(jsonEncode(body)),
      limit: kMaxCheckBytes,
    );
    if (status == HttpStatus.notFound) return const SyncReply.cannot();
    final who = Peer.fromJson(json?[kWhoKey]);
    if (json == null || who == null) return const SyncReply.none();
    if (SyncRefusal.fromJson(json) case final refusal?) {
      return SyncReply.refused(refusal.why, who);
    }
    final reply = read(json);
    return reply == null ? const SyncReply.none() : SyncReply(reply, who);
  }

  /// `POST /sync/ask`: may the rule's folder be copied to the device at
  /// [base] by itself? The answer is how the rule stands there.
  Future<SyncReply<SyncAnswer>> syncAsk(
    Uri base,
    SyncAsk ask, {
    Duration timeout = const Duration(seconds: 5),
  }) => _sync(
    base,
    [kSyncSegment, kSyncAskSegment],
    ask.toJson(),
    timeout,
    SyncAnswer.fromJson,
  );

  /// `POST /sync/<rule>/end`: the rule is over for the device at [base].
  /// Whether it was told.
  Future<bool> syncEnd(
    Uri base,
    String rule,
    SyncEnd end, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final reply = await _sync(
      base,
      [kSyncSegment, rule, kSyncEndSegment],
      end.toJson(),
      timeout,
      (json) => json is Map && json[kStateKey] == kStateEnded ? true : null,
    );
    return reply.reply ?? false;
  }

  /// `POST /sync/<rule>/known`: which of these deliveries are in the
  /// book of the device at [base]?
  Future<SyncReply<SyncKnownReply>> syncKnown(
    Uri base,
    String rule,
    SyncKnownRequest request, {
    Duration timeout = const Duration(seconds: 10),
  }) => _sync(
    base,
    [kSyncSegment, rule, kSyncKnownSegment],
    request.toJson(),
    timeout,
    SyncKnownReply.fromJson,
  );

  /// [presence], for the rule [rule] of this device ([from]): the files
  /// are looked for in the folder of that rule, when it is allowed.
  Future<SyncReply<PresenceReply>> syncPresence(
    Uri base,
    String check,
    List<CheckItem> items, {
    required String rule,
    required Peer from,
    Duration timeout = const Duration(seconds: 10),
  }) => _sync(
    base,
    [kCheckSegment],
    PresenceRequest(check, items, sync: rule, from: from).toJson(),
    timeout,
    PresenceReply.fromJson,
  );

  /// [same], for the rule [rule] of this device ([from]).
  Future<SyncReply<SameReply>> syncSame(
    Uri base,
    String check,
    List<SameItem> items, {
    required String rule,
    required Peer from,
    Duration timeout = const Duration(seconds: 10),
  }) => _sync(
    base,
    [kCheckSegment, kSameSegment],
    SameRequest(check, items, sync: rule, from: from).toJson(),
    timeout,
    SameReply.fromJson,
  );

  /// The new device's first step of being added by the device at [base]:
  /// this device [from] and its [share]. The answer is the session that
  /// the second step names, and the adding device's share.
  ///
  /// Both steps take any certificate, since this device has no key yet to
  /// check one with, and neither carries the bearer: what they send is
  /// worth nothing to a stranger without the digits. Each throws
  /// [JoinClosed] when nothing is being added there (404, 410), [JoinBusy]
  /// while another device is (409), [JoinNoMatch] when the handshake failed
  /// (403), an [HttpException] that names only the status for any other
  /// answer, a [FormatException] for a 200 that is not the answer of its
  /// step or is longer than 4 kB, and a [TimeoutException] when the step
  /// takes longer than [joinTimeout]. What the network does comes as it
  /// comes: a [SocketException], or a [TlsException] from something that
  /// does not speak TLS.
  Future<JoinStart> joinStart(Uri base, Peer from, Uint8List share) async =>
      JoinStart.fromJson(
        await _joinStep(
          base,
          kJoinStartSegment,
          JoinStartRequest(from: from, share: share).toJson(),
        ),
      ) ??
      (throw const FormatException('Not the answer to a start'));

  /// The new device's second step: it proves with [confirm] that it has the
  /// digits of the handshake [session]. The answer is the adding device's
  /// proof and the key, sealed. It throws as [joinStart] does.
  Future<JoinFinish> joinFinish(
    Uri base,
    String session,
    Uint8List confirm,
  ) async =>
      JoinFinish.fromJson(
        await _joinStep(
          base,
          kJoinFinishSegment,
          JoinFinishRequest(session: session, confirm: confirm).toJson(),
        ),
      ) ??
      (throw const FormatException('Not the answer to a finish'));

  /// One step of being added: [body] to `POST /join/<step>` at [base], and
  /// the JSON of the 200 that answers it. Each step has a client of its
  /// own, closed with its connection when the step is over, whatever the
  /// outcome. Nothing of what was sent or answered goes into an exception.
  Future<Object?> _joinStep(
    Uri base,
    String step,
    Map<String, Object> body,
  ) async {
    final client = anyCertificateClient(connectTimeout: connectTimeout);
    try {
      return await () async {
        final request = await client.postUrl(_at(base, [kJoinSegment, step]));
        final bytes = utf8.encode(jsonEncode(body));
        request
          ..followRedirects = false
          ..contentLength = bytes.length
          ..add(bytes);
        final response = await request.close();
        switch (response.statusCode) {
          case HttpStatus.ok:
            break;
          case HttpStatus.notFound || HttpStatus.gone:
            throw const JoinClosed();
          case HttpStatus.conflict:
            throw const JoinBusy();
          case HttpStatus.forbidden:
            throw const JoinNoMatch();
          case final status:
            throw HttpException('status $status');
        }
        // The other device is not known yet: at most 4 kB of it is read.
        final text = await _text(response);
        if (text == null) throw const FormatException('An unreadable answer');
        try {
          return jsonDecode(text);
        } on FormatException {
          // Its text would quote the answer, which holds a session.
          throw const FormatException('An answer that is not JSON');
        }
      }().timeout(joinTimeout);
    } finally {
      client.close(force: true);
    }
  }

  void close() {
    _closed = true;
    _keyChanges?.removeListener(_keyChanged);
    _client?.close(force: true);
  }
}

/// [base] with [segments] as its path, over TLS whatever scheme it has: an
/// address saved by a version from before says `http`.
Uri _at(Uri base, List<String> segments) =>
    base.replace(scheme: 'https', port: base.port, pathSegments: segments);
