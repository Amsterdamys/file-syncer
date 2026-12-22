/// The server of a shared link, in an isolate of its own: sealing and
/// sending a big file does not make the app's screen stutter there.
library;

import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show RootIsolateToken;

import 'package:flutter/services.dart' show BackgroundIsolateBinaryMessenger;
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

/// What a link's server is started with ([LinkServer.start]), in plain
/// values that can go to another isolate.
class LinkSetup {
  const LinkSetup({
    required this.files,
    required this.secret,
    required this.code,
    required this.page,
    required this.policy,
    required this.from,
    this.port = kLinkPort,
    this.openFor = kLinkOpenFor,
  });

  final List<LinkFile> files;

  /// The bytes of the link's secret ([LinkSecret]).
  final Uint8List secret;
  final String code;
  final String page;
  final String policy;
  final String from;
  final int port;
  final Duration openFor;
}

/// A link's server, seen from the app.
abstract interface class LinkDoor {
  /// Where it listens.
  int get port;

  /// Listens again when the system took its socket away; [port] may be
  /// another one then.
  Future<void> wake();

  /// Stops at once; nothing is told any more.
  Future<void> close();
}

/// Opens a link's server and tells [onEvent] what happens to it.
typedef OpenLink = Future<LinkDoor> Function(
  LinkSetup setup,
  void Function(LinkEvent event) onEvent,
);

/// [OpenLink] as the app does it. Throws when no port can be listened on.
Future<LinkDoor> openLinkApart(
  LinkSetup setup,
  void Function(LinkEvent event) onEvent,
) async {
  final inbox = ReceivePort('link');
  final door = _Apart(inbox, onEvent);
  try {
    await Isolate.spawn(
      _serve,
      // With what lets the other isolate talk to the phone's own part.
      (inbox.sendPort, setup, RootIsolateToken.instance),
      debugName: 'link',
      // One request that fails in a way nobody thought of must not take
      // the others with it.
      errorsAreFatal: false,
    );
    await door._ready.future;
  } on Object {
    inbox.close();
    rethrow;
  }
  return door;
}

/// What the isolate says besides [LinkEvent]s.
class _Open {
  const _Open(this.port, this.orders);
  final int port;
  final SendPort orders;
}

class _Failed {
  const _Failed(this.why);
  final String why;
}

class _Awake {
  const _Awake(this.port);
  final int port;
}

class _Closed {
  const _Closed();
}

/// What it is told.
enum _Order { wake, close }

Future<void> _serve((SendPort, LinkSetup, RootIsolateToken?) start) async {
  final (out, setup, token) = start;
  // A document of an Android phone is read by the phone's own part
  // ([LinkFile.source]), which an isolate reaches only when it was told
  // how. What listens there for the phone's answers keeps the isolate
  // alive, so it is ended by hand then.
  final phone = token != null && setup.files.any((file) => file.source != null);
  if (phone) BackgroundIsolateBinaryMessenger.ensureInitialized(token);
  void last(Object word) => phone ? Isolate.exit(out, word) : out.send(word);
  final LinkServer server;
  try {
    server = await LinkServer.start(
      files: setup.files,
      secret: LinkSecret(setup.secret),
      code: setup.code,
      page: setup.page,
      policy: setup.policy,
      from: setup.from,
      port: setup.port,
      openFor: setup.openFor,
      onEvent: out.send,
    );
  } on Exception catch (error) {
    last(_Failed('${error.runtimeType}'));
    return;
  }
  final orders = ReceivePort();
  out.send(_Open(server.port, orders.sendPort));
  await for (final order in orders) {
    switch (order as _Order) {
      case _Order.wake:
        try {
          await server.wake();
        } on Exception {
          // It cannot listen now; the next time it may.
        }
        out.send(_Awake(server.port));
      case _Order.close:
        await server.close();
        orders.close();
    }
  }
  last(const _Closed());
}

class _Apart implements LinkDoor {
  _Apart(this._inbox, this._onEvent) {
    _inbox.listen(_hear);
  }

  final ReceivePort _inbox;
  final void Function(LinkEvent event) _onEvent;
  final _ready = Completer<void>();
  final _closed = Completer<void>();
  Completer<void>? _woken;
  late SendPort _orders;
  bool _closing = false;

  @override
  int port = 0;

  void _hear(Object? message) {
    switch (message) {
      case _Open(:final port, :final orders):
        this.port = port;
        _orders = orders;
        _ready.complete();
      case _Failed(:final why):
        _ready.completeError(StateError('The link cannot be opened: $why'));
      case _Awake(:final port):
        this.port = port;
        _woken?.complete();
        _woken = null;
      case _Closed():
        _inbox.close();
        _woken?.complete();
        _closed.complete();
      case final LinkEvent event:
        if (!_closing) _onEvent(event);
    }
  }

  @override
  Future<void> wake() {
    if (_closing) return Future.value();
    final running = _woken;
    if (running != null) return running.future;
    final woken = _woken = Completer<void>();
    _orders.send(_Order.wake);
    return woken.future;
  }

  @override
  Future<void> close() {
    if (!_closing) {
      _closing = true;
      _orders.send(_Order.close);
    }
    return _closed.future;
  }
}
