// Parts of this file are adapted from the Dart SDK: `_TlsSocket` and
// `_Writer` below follow `_Socket` and `_SocketStreamConsumer` in
// `sdk/lib/_internal/vm/bin/socket_patch.dart`. For those parts:
//
// Copyright (c) 2013, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.
//
// The Dart SDK's AUTHORS and LICENSE files are at
// https://github.com/dart-lang/sdk. Its LICENSE file reads:
//
// Copyright 2012, the Dart project authors.
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions are
// met:
//     * Redistributions of source code must retain the above copyright
//       notice, this list of conditions and the following disclaimer.
//     * Redistributions in binary form must reproduce the above
//       copyright notice, this list of conditions and the following
//       disclaimer in the documentation and/or other materials provided
//       with the distribution.
//     * Neither the name of Google LLC nor the names of its
//       contributors may be used to endorse or promote products derived
//       from this software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
// "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
// LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
// A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
// OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
// SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
// LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
// DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
// THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
// (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
// OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
//
// The rest of the file is File Syncer's own, under its licence.

/// TLS connections that can be given up at any moment, the handshake
/// included, on both sides.
///
/// Dart's own TLS sockets cannot be. Once `SecureSocket.secureServer`,
/// `SecureSocket.secure` or `SecureSocket.startConnect` has taken a
/// connection for its handshake, nothing closes it until the handshake
/// ends, and a peer that never answers makes it never end: a server keeps
/// every such connection open for good, and a client keeps the one it gave
/// up on. Here the handshake runs on a [RawSocket] that this code holds,
/// so closing that socket ends it. The finished connection is then handed
/// over as a [SecureSocket], which is what [HttpServer.listenOn] and
/// [HttpClient.connectionFactory] take.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:meta/meta.dart' show visibleForTesting;

/// How many TLS sockets made here, on either side, have not reached their
/// own end, those still in their handshake included. Dart frees what its
/// TLS keeps for a socket, outside Dart's memory, only at that end. For
/// tests, and to look into a leak.
///
/// The end is told by Dart's TLS itself: its `_close()`, which frees that
/// state, is the one place where it closes the plain socket under it, and
/// where the future of `RawSecureSocket.close()` comes from. An error or an
/// end on the TLS socket's stream comes before `_close()` and does not
/// prove it ran.
@visibleForTesting
int get openTlsSockets => _openTls;
int _openTls = 0;

/// Whether the TLS socket under [socket], one made here, has reached its
/// own end. For tests.
@visibleForTesting
bool tlsEnded(Socket socket) => (socket as _TlsSocket)._plain.closedByTls;

/// The socket option that makes closing a socket reset its connection:
/// `SO_LINGER` on, for 0 seconds. The system then throws away what it still
/// had to send, and keeps nothing for the connection, where a plain close
/// keeps it for as long as the other side holds its end without reading.
/// Null on a system whose values are not known here.
///
/// `struct linger` is two `int`s on macOS, iOS, Linux and Android, and two
/// `u_short`s on Windows; every one of them is little-endian, so the first
/// byte set to 1 is "on" and the rest, 0, is the time. On Windows the
/// option is taken and has no effect: the connection ends plainly
/// (`docs/open-items.md`).
RawSocketOption? get resetOnClose {
  if (Platform.isLinux || Platform.isAndroid) {
    return RawSocketOption(
      RawSocketOption.levelSocket,
      13,
      Uint8List(8)..[0] = 1,
    );
  }
  if (Platform.isMacOS || Platform.isIOS) {
    return RawSocketOption(
      RawSocketOption.levelSocket,
      0x80,
      Uint8List(8)..[0] = 1,
    );
  }
  if (Platform.isWindows) {
    return RawSocketOption(
      RawSocketOption.levelSocket,
      0x80,
      Uint8List(4)..[0] = 1,
    );
  }
  return null;
}

/// Counts a TLS socket from the start of its handshake. What it returns is
/// called at the socket's own end, and counts it off once.
void Function() _countTls() {
  _openTls++;
  var counted = true;
  return () {
    if (!counted) return;
    counted = false;
    _openTls--;
  };
}

/// How long a connection to a device may take to finish its TLS handshake.
const kHandshakeTimeout = Duration(seconds: 10);

/// How many connections a device keeps open at once, handshakes included.
const kMaxConnections = 64;

/// How long a connection that is being closed may take to hand over what
/// it still has to send, before its socket is closed anyway.
const kCloseLinger = Duration(seconds: 5);

/// The most a device reads of a connection before its first request and
/// between two: their headers. The longest there are name a folder of a
/// few thousand letters, each written as several. Dart's HTTP server takes
/// a megabyte, and what it keeps of many short headers is fifty times as
/// much: one stranger could fill a phone's memory.
const kHeadLimit = 64 * 1024;

/// Why a [TlsListener] closed a connection without handing it over.
enum TurnedAway {
  /// It came while all the places were taken.
  atTheCap,

  /// Its handshake did not finish: not within the time, or it failed (not
  /// TLS, a client that refused the certificate, a peer that left).
  handshake,
}

/// A listening TLS socket that gives every handshake [handshakeTimeout] and
/// keeps at most [maxConnections] connections open at once, handshakes
/// included: one more is closed as it comes. A connection counts until its
/// socket is really closed, which is at most [closeLinger] after it was
/// destroyed, so that the cap bounds the sockets held, not only the
/// connections in use. It hands over only connections whose handshake has
/// finished, for [HttpServer.listenOn]. Nothing about a connection it
/// closes is told, so that no line can quote a stranger's.
///
/// With a [headLimit] it reads no more of a connection but for the body of
/// a request that is being answered ([answering]).
///
/// An [HttpServer] does not close the socket it listens on: close this as
/// well.
class TlsListener extends Stream<Socket> implements ServerSocket {
  TlsListener._(
    this._listener,
    this._context,
    this.handshakeTimeout,
    this.maxConnections,
    this.closeLinger,
    this.headLimit,
    this._turnedAway,
  ) {
    _accepted.onCancel = _stop;
    _listener.listen(
      _take,
      onError: (Object error, StackTrace stack) {
        // Failing to accept at all (no file descriptors left): told to the
        // server's listener, which may say of it what it wants.
        if (!_closed) _accepted.addError(error, stack);
      },
      onDone: _stop,
    );
  }

  /// Listens on [address] and [port] (any free one when 0); both IPv4 and
  /// IPv6 on an IPv6 address that takes both, as [ServerSocket.bind].
  /// [onTurnedAway] is told of each connection closed without being handed
  /// over, only why, until the listener is closed.
  static Future<TlsListener> bind(
    Object address,
    int port,
    SecurityContext context, {
    Duration handshakeTimeout = kHandshakeTimeout,
    int maxConnections = kMaxConnections,
    Duration closeLinger = kCloseLinger,
    int? headLimit,
    void Function(TurnedAway why)? onTurnedAway,
  }) async => TlsListener._(
    await RawServerSocket.bind(address, port),
    context,
    handshakeTimeout,
    maxConnections,
    closeLinger,
    headLimit,
    onTurnedAway,
  );

  final RawServerSocket _listener;
  final SecurityContext _context;
  final Duration handshakeTimeout;
  final int maxConnections;
  final Duration closeLinger;

  /// The most that is read of a connection before its first request and
  /// between two ([kHeadLimit]); `null` for no limit.
  final int? headLimit;
  final void Function(TurnedAway why)? _turnedAway;
  final _accepted = StreamController<Socket>();

  /// The connections whose handshake runs, each with what gives it up.
  final _handshakes = <RawSocket, void Function()>{};
  int _open = 0;
  bool _closed = false;

  /// The connections that were handed over, by where they come from.
  final _handed = <(String, int), _TlsSocket>{};

  /// How many connections are open now, handshakes included.
  int get connections => _open;

  /// Answers [request], which came over one of these connections, with
  /// [answer]. What comes over it until then is the request's body, which
  /// may be as long as it likes. With a [headLimit], the [HttpServer] on
  /// this listener hands each of its requests to this: a longer body is
  /// cut otherwise.
  Future<T> answering<T>(
    HttpRequest request,
    Future<T> Function() answer,
  ) async {
    final from = request.connectionInfo;
    final connection = from == null
        ? null
        : _handed[(from.remoteAddress.address, from.remotePort)];
    connection?._heard = null;
    try {
      return await answer();
    } finally {
      connection?._heard = 0;
    }
  }

  void _take(RawSocket raw) {
    if (_closed || _open >= maxConnections) {
      raw.close();
      if (!_closed) _turnedAway?.call(TurnedAway.atTheCap);
      return;
    }
    _open++;
    var counted = true;
    void ended() {
      if (!counted) return;
      counted = false;
      _open--;
    }

    final plain = _Plain(raw, _countTls());
    late final Timer deadline;
    void giveUp() {
      // Once, whichever comes first: the deadline, the listener's close or
      // the handshake's failure, which giving it up brings about as well.
      // Reset, as a connection given up at the end of its linger: what this
      // side sent of the handshake is not kept for a stranger who holds its
      // end without reading. A failed handshake is closed by Dart already.
      if (_handshakes.remove(raw) == null) return;
      deadline.cancel();
      plain.end(reset: true);
      ended();
      if (!_closed) _turnedAway?.call(TurnedAway.handshake);
    }

    deadline = Timer(handshakeTimeout, giveUp);
    _handshakes[raw] = giveUp;
    Future.sync(() => RawSecureSocket.secureServer(plain, _context)).then(
      (secure) {
        if (_handshakes.remove(raw) == null) {
          // Given up meanwhile, by its deadline or by closing.
          secure.close().ignore();
          return;
        }
        deadline.cancel();
        (String, int)? from;
        try {
          from = (secure.remoteAddress.address, secure.remotePort);
        } on Object {
          // Gone already. Whoever takes it finds out.
        }
        late final _TlsSocket socket;
        socket = _TlsSocket(secure, plain, () {
          if (identical(_handed[from], socket)) _handed.remove(from);
          ended();
        }, closeLinger).._headLimit = headLimit;
        if (from != null) _handed[from] = socket;
        _accepted.add(socket);
      },
      // Not TLS, another circle's client, a peer that left: nothing to
      // tell, and the connection is closed.
      onError: (Object _) => giveUp(),
    );
  }

  /// Takes no connection any more and gives up the handshakes that run.
  void _stop() {
    if (_closed) return;
    _closed = true;
    for (final giveUp in _handshakes.values.toList()) {
      giveUp();
    }
    _accepted.close();
  }

  @override
  StreamSubscription<Socket> listen(
    void Function(Socket event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => _accepted.stream.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  int get port => _listener.port;

  @override
  InternetAddress get address => _listener.address;

  @override
  Future<ServerSocket> close() async {
    _stop();
    await _listener.close();
    return this;
  }
}

/// What `SecureSocket.startConnect` does, as a task that can be given up at
/// any moment, the handshake included: given up, its connection is closed
/// and the task fails, both at once. `SecureSocket.startConnect` can only
/// stop the connecting: with a server that takes the connection and never
/// answers, its handshake, and the connection, stay open for good.
///
/// The task gives itself up when nobody has taken the connection within
/// [reachTimeout]. The handshake is not counted: that somebody is there is
/// known by then, and a handshake takes as long as the slower of the two
/// devices needs for it. A phone that has just started the app may be busy
/// for longer than an address without a device is worth waiting for.
Future<ConnectionTask<SecureSocket>> startTlsConnect(
  String host,
  int port, {
  required SecurityContext context,
  required bool Function(X509Certificate certificate) onBadCertificate,
  Duration? reachTimeout,
  Duration closeLinger = kCloseLinger,
}) async {
  final connecting = await RawSocket.startConnect(host, port);
  final secured = Completer<SecureSocket>();
  _Plain? plain;
  Timer? reaching;
  void giveUp(String why) {
    reaching?.cancel();
    connecting.cancel();
    // A handshake given up is reset, as on the listener's side.
    plain?.end(reset: !secured.isCompleted);
    if (!secured.isCompleted) secured.completeError(SocketException(why));
  }

  if (reachTimeout != null) {
    reaching = Timer(
      reachTimeout,
      () => giveUp('Nobody took the connection within $reachTimeout'),
    );
  }
  connecting.socket.then(
    (raw) {
      reaching?.cancel();
      if (secured.isCompleted) {
        raw.close();
        return;
      }
      final under = plain = _Plain(raw, _countTls());
      Future.sync(
        () => RawSecureSocket.secure(
          under,
          context: context,
          onBadCertificate: onBadCertificate,
        ),
      ).then(
        (secure) {
          if (secured.isCompleted) {
            secure.close().ignore();
          } else {
            secured.complete(_TlsSocket(secure, under, null, closeLinger));
          }
        },
        onError: (Object error, StackTrace stack) {
          under.end();
          if (!secured.isCompleted) secured.completeError(error, stack);
        },
      );
    },
    onError: (Object error, StackTrace stack) {
      reaching?.cancel();
      if (!secured.isCompleted) secured.completeError(error, stack);
    },
  );
  return ConnectionTask.fromSocket(
    secured.future,
    () => giveUp('The connection was given up'),
  );
}

/// The plain socket under a TLS one, as Dart's TLS sees it: all goes
/// through to [_tcp], and [end] is added.
///
/// Dart's TLS frees what it keeps for a socket, outside Dart's memory, only
/// at that socket's own end. Closed while what the other side sent still
/// waits in it unread, a TLS socket does not reach that end, not even when
/// the plain socket under it is closed: Dart then ends it only if those
/// buffers are empty. An error from the plain socket ends it whatever it
/// holds, and that is what [end] gives it (docs/lessons.md).
///
/// Dart's TLS takes any [RawSocket]: it looks into its own kind only for a
/// subscription handed over with the socket, and for the owner that Dart's
/// own `SecureSocket` sets, neither of which is used here.
///
/// Dart's TLS closes this socket only in its `_close()`, at its own end:
/// [close] tells [_tlsEnd] when that close is done. This code closes the
/// socket under it through [_tcp], never through [close]. A TLS socket
/// that Dart failed to make never listened here: [end] tells [_tlsEnd]
/// then, since no `_close()` will come.
class _Plain extends Stream<RawSocketEvent> implements RawSocket {
  _Plain(this._tcp, this._tlsEnd);

  final RawSocket _tcp;
  final void Function() _tlsEnd;

  /// Dart's TLS has closed this socket: the TLS socket over it has reached
  /// its own end.
  bool closedByTls = false;

  /// Dart's TLS listens from the start of the TLS socket it makes over this
  /// one: with no listener, there is no TLS socket.
  bool _listened = false;
  StreamSubscription<RawSocketEvent>? _events;
  late final StreamController<RawSocketEvent> _controller =
      StreamController<RawSocketEvent>(
        sync: true,
        onListen: () => _events = _tcp.listen(
          _controller.add,
          onError: _controller.addError,
          onDone: _controller.close,
        ),
        onPause: () => _events?.pause(),
        onResume: () => _events?.resume(),
        onCancel: () => _events?.cancel(),
      );

  /// Ends the TLS socket over this one, whatever it still holds, which
  /// frees its TLS, and then closes this one. A handshake that runs fails.
  ///
  /// With [reset], the close resets the connection ([resetOnClose]), so that
  /// this computer keeps nothing of what it could not send: a plain close
  /// keeps it for as long as the other side holds its end without reading.
  /// If the option cannot be set, the socket is closed all the same.
  void end({bool reset = false}) {
    final option = reset ? resetOnClose : null;
    if (option != null) {
      // Before anything closes the socket: a closing one takes no option.
      try {
        _tcp.setRawOption(option);
      } on Object {
        // Closed plainly, then.
      }
    }
    // Dart's TLS listens from its start to its end: after its end, nothing
    // listens and there is nothing to end.
    if (_controller.hasListener && !_controller.isClosed) {
      _controller.addError(
        const SocketException('Closed by this side'),
        StackTrace.current,
      );
    }
    if (!_listened) _tlsEnd();
    _tcp.close().then((_) {}, onError: (Object _) {});
  }

  @override
  StreamSubscription<RawSocketEvent> listen(
    void Function(RawSocketEvent event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    _listened = true;
    return _controller.stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  bool get readEventsEnabled => _tcp.readEventsEnabled;

  @override
  set readEventsEnabled(bool value) => _tcp.readEventsEnabled = value;

  @override
  bool get writeEventsEnabled => _tcp.writeEventsEnabled;

  @override
  set writeEventsEnabled(bool value) => _tcp.writeEventsEnabled = value;

  @override
  int available() => _tcp.available();

  @override
  Uint8List? read([int? len]) => _tcp.read(len);

  @override
  SocketMessage? readMessage([int? count]) => _tcp.readMessage(count);

  @override
  int write(List<int> buffer, [int offset = 0, int? count]) =>
      _tcp.write(buffer, offset, count);

  @override
  int sendMessage(
    List<SocketControlMessage> controlMessages,
    List<int> data, [
    int offset = 0,
    int? count,
  ]) => _tcp.sendMessage(controlMessages, data, offset, count);

  @override
  int get port => _tcp.port;

  @override
  int get remotePort => _tcp.remotePort;

  @override
  InternetAddress get address => _tcp.address;

  @override
  InternetAddress get remoteAddress => _tcp.remoteAddress;

  @override
  Future<RawSocket> close() => _tcp
      .close()
      .whenComplete(() {
        closedByTls = true;
        _tlsEnd();
      })
      .then((_) => this);

  @override
  void shutdown(SocketDirection direction) => _tcp.shutdown(direction);

  @override
  bool setOption(SocketOption option, bool enabled) =>
      _tcp.setOption(option, enabled);

  @override
  Uint8List getRawOption(RawSocketOption option) => _tcp.getRawOption(option);

  @override
  void setRawOption(RawSocketOption option) => _tcp.setRawOption(option);
}

/// A [SecureSocket] over a [RawSecureSocket] whose handshake has finished:
/// what Dart's own `SecureSocket` is, made the way `_Socket` in
/// `socket_patch.dart` makes it, since Dart makes one only for itself.
/// [_plain] is the plain socket under the TLS. [_ended] is told once, when
/// the connection is over and its socket closed.
class _TlsSocket extends Stream<Uint8List> implements SecureSocket {
  _TlsSocket(RawSecureSocket raw, this._plain, this._ended, this._linger)
    : _raw = raw {
    _controller
      ..onListen = _onSubscriptionStateChange
      ..onCancel = _onSubscriptionStateChange
      ..onPause = _onPauseStateChange
      ..onResume = _onPauseStateChange;
    _consumer = _Writer(this);
    _sink = IOSink(_consumer);
    // No read events until there is a listener, and no write events until
    // the writer has something waiting.
    raw.readEventsEnabled = false;
    raw.writeEventsEnabled = false;
  }

  /// Null once destroyed.
  RawSecureSocket? _raw;
  final _Plain _plain;
  void Function()? _ended;
  final Duration _linger;

  /// Runs while a destroyed connection hands over what it still has to
  /// send; at its end the plain socket is closed.
  Timer? _closing;

  /// The most that may come over it between two requests, and how much
  /// came since the last one was answered; `null` while one is.
  int? _headLimit;
  int? _heard = 0;

  /// The connection is over: its socket is closed.
  bool _over = false;
  final _controller = StreamController<Uint8List>(sync: true);
  bool _controllerClosed = false;
  late final _Writer _consumer;
  late final IOSink _sink;
  StreamSubscription<RawSocketEvent>? _subscription;

  void _end() {
    if (_over) return;
    _over = true;
    _closing?.cancel();
    _ended?.call();
  }

  @override
  StreamSubscription<Uint8List> listen(
    void Function(Uint8List event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => _controller.stream.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  Encoding get encoding => _sink.encoding;

  @override
  set encoding(Encoding value) => _sink.encoding = value;

  @override
  void write(Object? object) => _sink.write(object);

  @override
  void writeln([Object? object = '']) => _sink.writeln(object);

  @override
  void writeCharCode(int charCode) => _sink.writeCharCode(charCode);

  @override
  void writeAll(Iterable<dynamic> objects, [String separator = '']) =>
      _sink.writeAll(objects, separator);

  @override
  void add(List<int> data) => _sink.add(data);

  /// Errors cannot be sent over a socket.
  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      throw UnsupportedError('Cannot send errors on sockets');

  @override
  Future<dynamic> addStream(Stream<List<int>> stream) =>
      _sink.addStream(stream);

  @override
  Future<dynamic> flush() => _sink.flush();

  @override
  Future<dynamic> close() => _sink.close();

  @override
  Future<dynamic> get done => _sink.done;

  @override
  void destroy() {
    final raw = _raw;
    if (raw == null) return;
    // Its end is what frees its place: heard even when nobody listened.
    _ensureRawSocketSubscription();
    _consumer.stop();
    _raw = null;
    // Dart's close of a TLS socket first hands over what is still waiting
    // to be sent, an answer included, for as long as the other side takes
    // to read it: a side that never reads would keep the socket for good.
    // So after [_linger] the TLS socket is ended anyway.
    raw.close().then((_) {}, onError: (Object _) {});
    if (!_over) _closing = Timer(_linger, _closeUnder);
    _controllerClosed = true;
    _controller.close();
  }

  /// Ends what still waits for the connection, then the TLS socket and the
  /// plain socket under it, which takes the descriptor with it. The other
  /// side did not take what was left within the linger: the connection is
  /// reset, so that this computer keeps none of it.
  void _closeUnder() {
    // A write that was waiting ends as at a close: what it had is dropped,
    // as [destroy] drops what was not yet handed over. It ends first, so
    // that the error which ends the TLS finds nothing waiting to fail.
    _consumer.done();
    _end();
    _plain.end(reset: true);
  }

  RawSecureSocket get _open => _raw ?? (throw const SocketException.closed());

  /// Whether [option] was set. A connection that is over already takes
  /// none: the other side reset it. Dart's HTTP server and its client set
  /// one on every connection before they listen to it, and where that
  /// throws they let go of the connection without closing it: its place
  /// among [TlsListener.maxConnections] was then taken for good, and after
  /// [kMaxConnections] of them nobody got in any more. So it does not
  /// throw: the connection is ended here, and they hear of its end as of
  /// any other.
  @override
  bool setOption(SocketOption option, bool enabled) {
    try {
      return _open.setOption(option, enabled);
    } on Object {
      destroy();
      return false;
    }
  }

  @override
  Uint8List getRawOption(RawSocketOption option) => _open.getRawOption(option);

  @override
  void setRawOption(RawSocketOption option) => _open.setRawOption(option);

  @override
  int get port => _open.port;

  @override
  InternetAddress get address => _open.address;

  @override
  int get remotePort => _open.remotePort;

  @override
  InternetAddress get remoteAddress => _open.remoteAddress;

  @override
  X509Certificate? get peerCertificate => _raw?.peerCertificate;

  @override
  String? get selectedProtocol => _raw?.selectedProtocol;

  /// Does nothing, as Dart's own.
  @override
  void renegotiate({
    bool useSessionCache = true,
    bool requestClientCertificate = false,
    bool requireClientCertificate = false,
  }) {}

  // The stream and the writer share the error and done events of the raw
  // socket, so either may be the first to need them.
  void _ensureRawSocketSubscription() {
    final raw = _raw;
    if (_subscription == null && raw != null) {
      _subscription = raw.listen(
        _onData,
        onError: _onError,
        onDone: _onDone,
        cancelOnError: true,
      );
    }
  }

  void _onSubscriptionStateChange() {
    final raw = _raw;
    if (_controller.hasListener) {
      _ensureRawSocketSubscription();
      raw?.readEventsEnabled = true;
    } else {
      _controllerClosed = true;
      raw?.shutdown(SocketDirection.receive);
    }
  }

  // A paused listener reads nothing: the other side then waits, and
  // nothing piles up here.
  void _onPauseStateChange() {
    _raw?.readEventsEnabled = !_controller.isPaused;
  }

  void _onData(RawSocketEvent event) {
    switch (event) {
      case RawSocketEvent.read:
        final raw = _raw;
        if (raw == null) break;
        final buffer = raw.read();
        if (buffer == null) break;
        _controller.add(buffer);
        // Only now: the server has read it, and where a request began in
        // it, that is being answered and the rest was its body.
        if ((_headLimit, _heard) case (final most?, final heard?)) {
          _heard = heard + buffer.length;
          if (heard + buffer.length > most) destroy();
        }
      case RawSocketEvent.write:
        _consumer.write();
      case RawSocketEvent.readClosed:
        _controllerClosed = true;
        _controller.close();
      case RawSocketEvent.closed:
        break;
    }
  }

  void _onDone() {
    if (!_controllerClosed) {
      _controllerClosed = true;
      _controller.close();
    }
    _consumer.done();
    _end();
  }

  void _onError(Object error, StackTrace stackTrace) {
    if (!_controllerClosed) {
      _controllerClosed = true;
      _controller.addError(error, stackTrace);
      _controller.close();
    }
    _consumer.done(error, stackTrace);
    _end();
  }

  int _write(List<int> data, int offset, int length) {
    final raw = _raw;
    if (raw == null) return 0;
    try {
      return raw.write(data, offset, length);
    } on StateError {
      // Written to after its end, Dart's TLS socket means to say so on its
      // stream, which it closed at that end, and that fails with a
      // StateError. A sender does not take that for a network error: it
      // comes when the other side resets the connection between two
      // writes, as a receiver does when its user stops a transfer.
      throw const SocketException('Writing to a closed socket');
    }
  }

  void _enableWriteEvent() => _raw?.writeEventsEnabled = true;

  void _disableWriteEvent() => _raw?.writeEventsEnabled = false;

  void _consumerDone() {
    final raw = _raw;
    if (raw == null) return;
    raw.shutdown(SocketDirection.send);
    _disableWriteEvent();
  }
}

/// Writes what is added to a [_TlsSocket], one piece at a time: a piece the
/// socket does not take whole pauses the stream it came from until the
/// socket has room again, so that nothing piles up here. After
/// `_SocketStreamConsumer` in `socket_patch.dart`.
class _Writer implements StreamConsumer<List<int>> {
  _Writer(this.socket);

  final _TlsSocket socket;
  StreamSubscription<List<int>>? subscription;
  List<int>? buffer;
  int offset = 0;
  bool paused = false;
  Completer<Socket>? streamCompleter;

  @override
  Future<Socket> addStream(Stream<List<int>> stream) {
    socket._ensureRawSocketSubscription();
    final completer = streamCompleter = Completer<Socket>();
    if (socket._raw != null) {
      subscription = stream.listen(
        (data) {
          assert(!paused);
          assert(buffer == null);
          buffer = data;
          offset = 0;
          try {
            write();
          } catch (error, stack) {
            buffer = null;
            offset = 0;
            socket.destroy();
            stop();
            done(error, stack);
          }
        },
        onError: (Object error, StackTrace stack) {
          socket.destroy();
          done(error, stack);
        },
        // The stream says it is done only while it is not paused, and it is
        // paused while a piece is still being written.
        onDone: done,
        cancelOnError: true,
      );
    } else {
      done();
    }
    return completer.future;
  }

  @override
  Future<Socket> close() {
    socket._consumerDone();
    return Future.value(socket);
  }

  void write() {
    final sub = subscription;
    final data = buffer;
    if (sub == null || data == null) return;
    if (offset < data.length) {
      offset += socket._write(data, offset, data.length - offset);
    }
    if (offset < data.length) {
      if (!paused) {
        paused = true;
        sub.pause();
      }
      socket._enableWriteEvent();
    } else {
      buffer = null;
      if (paused) {
        paused = false;
        sub.resume();
      }
    }
  }

  void done([Object? error, StackTrace? stack]) {
    final completer = streamCompleter;
    if (completer == null) return;
    streamCompleter = null;
    if (error != null) {
      completer.completeError(error, stack);
    } else {
      completer.complete(socket);
    }
  }

  void stop() {
    final sub = subscription;
    if (sub == null) return;
    sub.cancel();
    subscription = null;
    paused = false;
    socket._disableWriteEvent();
  }
}
