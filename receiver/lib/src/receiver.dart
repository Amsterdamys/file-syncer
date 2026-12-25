import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_protocol/tls_socket.dart';

import 'filename.dart';
import 'free_name.dart';
import 'presence.dart';
import 'sync_book.dart';

/// What a device asks before it sends: [count] files, [bytes] in all, of
/// one [kind], from the device [from].
class Offer {
  const Offer({
    required this.id,
    required this.count,
    required this.bytes,
    required this.kind,
    required this.from,
    this.files = const [],
    this.plan,
    this.rest = false,
  });

  /// The sender said that it can be asked for what does not arrive
  /// ([kRestKey]).
  final bool rest;

  /// What the sender's user confirmed after a check for duplicates, when
  /// the sender made one: how many files it leaves out because they are
  /// here, and how many of [files] are copies the user asked for of files
  /// that are here (each marked, [OfferFile.copy]). `null` for a sender
  /// that did not check.
  final OfferPlan? plan;

  final String id;
  final int count;
  final int bytes;
  final OfferKind kind;
  final Peer from;

  /// The files, in the order in which they will be sent, when the sender
  /// told them; empty when it did not (a device from before requests
  /// listed their files) and for a text.
  final List<OfferFile> files;
}

/// Something the app around the receiver may want to show.
sealed class ReceiverEvent {}

/// A request that was still waiting for the user's answer is over: the
/// sender gave up, went away, or sent a new request.
class OfferWithdrawn extends ReceiverEvent {
  OfferWithdrawn(this.id);

  final String id;
}

/// Files of the accepted request [id] for [count] files are on their way
/// in: [received] of the request's [bytes] have arrived so far, over all
/// its files, and [index] (from 1) is the first that is not saved yet.
/// Said when a file starts and then no more often than the receiver was
/// asked to say it.
class Arriving extends ReceiverEvent {
  Arriving({
    required this.id,
    required this.index,
    required this.count,
    required this.received,
    required this.bytes,
  });

  final String id;
  final int index;
  final int count;
  final int received;
  final int bytes;
}

/// One file of the accepted request [id] is on its way in: [received] of
/// its [bytes] have arrived. [row] says which file: its place in the
/// request's list when the sender told it, else a number of its own, after
/// the list. [name] is the name it will be saved under. Said when the
/// file starts and then no more often than the receiver was asked to say
/// it; its end is a [FileSaved] or a [FileDropped].
class FileArriving extends ReceiverEvent {
  FileArriving({
    required this.id,
    required this.row,
    required this.name,
    required this.bytes,
    required this.received,
  });

  final String id;
  final int row;
  final String name;
  final int bytes;
  final int received;
}

/// A file is on disk under [name]: the [index]th (from 1) to be saved of
/// a request for [count] files. [id] and [row] say which file it is, as
/// in [FileArriving].
class FileSaved extends ReceiverEvent {
  FileSaved(this.index, this.count, this.name, {this.id = '', this.row = -1});

  final int index;
  final int count;
  final String name;
  final String id;
  final int row;
}

/// The file on [row] of request [id] started to arrive and was not saved:
/// it broke off, was stopped, or was not what it said. Nothing of it is in
/// the folder.
class FileDropped extends ReceiverEvent {
  FileDropped(this.id, this.row);

  final String id;
  final int row;
}

/// The accepted request [id], of [kind] from [from], is over; [names]
/// arrived in [folder], under the names they were saved as.
class BatchFinished extends ReceiverEvent {
  BatchFinished(this.id, this.folder, this.names, this.from, this.kind);

  final String id;

  final Directory folder;
  final List<String> names;
  final Peer from;
  final OfferKind kind;
}

/// A text arrived from [from]. It is not saved: the app shows it, and saves
/// it under [name] only if its user asks for that.
class TextReceived extends ReceiverEvent {
  TextReceived(this.from, this.name, this.text);

  final Peer from;

  /// The file name the sender gave it, e.g. `Text 2026-11-29 12.30.05.txt`.
  final String name;
  final String text;
}

/// A request was refused because [folder] can't be written to.
class FolderUnusable extends ReceiverEvent {
  FolderUnusable(this.folder);

  final Directory folder;
}

/// Something of auto-sync folders that the app around the receiver may
/// want to show. They have a stream of their own ([Receiver.syncEvents]):
/// nothing of a rule is told as something that was sent by hand.
sealed class SyncEvent {}

/// A device asked whether a folder of it may be copied here by itself:
/// [record] says which device, which rule and folder, for which files
/// ([SyncRecord.askedScope]) and how much. It is in the book already.
/// With [fresh] it is a question to put to the user; without, the
/// question that is open says something else now and is to be shown as
/// it is, without asking anew. The app answers by writing
/// [SyncRecord.answered] into the book.
class SyncAsked extends SyncEvent {
  SyncAsked(this.record, {required this.fresh});

  final SyncRecord record;
  final bool fresh;
}

/// The sender ended a rule, or took this device out of it: [record] is
/// how it stands in the book now. What was saved stays; a question that
/// was open is over.
class SyncEnded extends SyncEvent {
  SyncEnded(this.record);

  final SyncRecord record;
}

/// A request of the allowed rule [rule] of [from] was taken, without
/// asking: [count] files, [bytes] in all, will be saved into [folder].
class SyncBatchStarted extends SyncEvent {
  SyncBatchStarted({
    required this.id,
    required this.rule,
    required this.from,
    required this.count,
    required this.bytes,
    required this.folder,
  });

  final String id;
  final String rule;
  final Peer from;
  final int count;
  final int bytes;
  final Directory folder;
}

/// How far the batch [id] is: [done] of its [count] files are saved or
/// were found in the book, [received] of its [bytes] have arrived. Said
/// when a file starts or ends and then no more often than the receiver
/// was asked to say it.
class SyncProgress extends SyncEvent {
  SyncProgress({
    required this.id,
    required this.rule,
    required this.from,
    required this.done,
    required this.count,
    required this.received,
    required this.bytes,
  });

  final String id;
  final String rule;
  final Peer from;
  final int done;
  final int count;
  final int received;
  final int bytes;
}

/// The batch [id] of the rule [rule] of [from] is over. [names] were
/// saved now in [folder], as paths inside it; [already] more were in
/// the book (saved by an earlier batch whose answer was lost) and were
/// not written again. Said once for a batch. With [nothingSaved] there
/// is nothing new to tell the user of.
class SyncBatchFinished extends SyncEvent {
  SyncBatchFinished({
    required this.id,
    required this.rule,
    required this.from,
    required this.folder,
    required this.names,
    required this.already,
  });

  final String id;
  final String rule;
  final Peer from;
  final Directory folder;
  final List<String> names;
  final int already;

  bool get nothingSaved => names.isEmpty;
}

/// A request of an allowed rule was refused because [folder], where the
/// rule's files go, can't be written to.
class SyncFolderUnusable extends SyncEvent {
  SyncFolderUnusable(this.rule, this.from, this.folder);

  final String rule;
  final Peer from;
  final Directory folder;
}

const String _partSuffix = kPartSuffix;

class _Open {
  _Open(this.offer, this.folder, {this.rule, this.scope = SyncScope.fresh});

  final Offer offer;

  /// The rule of auto-sync the request belongs to, and which of the
  /// rule's files it brings; `null` for a request sent by hand.
  final String? rule;
  final SyncScope scope;

  /// How many uploads of a rule's request were in the book already, and
  /// were answered without being written again.
  int already = 0;

  /// The deliveries that are arriving right now.
  final Set<String> deliveries = {};

  /// Where this request's files go, fixed when the request arrived.
  final Directory folder;
  String state = kStateAsking;
  final List<String> names = [];

  /// Names being written right now, so two files can't take the same one.
  final Set<String> writing = {};

  /// The folders of this request that were sent as folders: the name each
  /// was sent with, and the name it got here, which nothing had yet.
  final Map<String, String> tops = {};

  /// Whether a file that is being written has [name], capitals aside:
  /// most disks take `Photo.jpg` and `photo.jpg` for one file.
  bool isWriting(String name) {
    final lower = name.toLowerCase();
    return writing.any((other) => other.toLowerCase() == lower);
  }

  /// The places in the request's list that an upload has taken, and how
  /// many uploads got a row of their own after the list.
  final Set<int> rows = {};

  /// Whether the last file that ended broke off in the middle, with
  /// nothing arriving since.
  bool broken = false;
  int extra = 0;

  /// The row of an upload of the file [name] that says it is the file
  /// at [place] in the list: that place when it is one, and free; else
  /// the first free row that lists this name; else the next row after
  /// the list.
  int rowOf(String? place, String name) {
    final files = offer.files;
    final told = place == null ? null : int.tryParse(place);
    if (told != null && told >= 0 && told < files.length && rows.add(told)) {
      return told;
    }
    for (var i = 0; i < files.length; i++) {
      if (files[i].name == name && rows.add(i)) return i;
    }
    return files.length + extra++;
  }

  /// How many texts arrived; they count against the request like files.
  int texts = 0;
  int inFlight = 0;

  /// How many refused uploads of this request are being read to their end.
  int draining = 0;
  int bytes = 0;

  /// How many bytes of files have come in, the one arriving included.
  int received = 0;

  /// Each ends one upload that is arriving right now.
  final Set<void Function()> stops = {};

  /// The user of this device stopped the request while a file was still
  /// arriving: the app is told that it is over once that file has ended,
  /// kept or dropped, so that what it is told is what is in the folder.
  bool tellWhenStill = false;

  /// Ends the request when the phone has been silent for too long.
  Timer? silence;
}

/// [address] as other devices can be asked at: an IPv4 address that a
/// listener for both kinds hands over inside an IPv6 one
/// (`::ffff:a.b.c.d`) is that IPv4 address.
InternetAddress? plainAddress(InternetAddress? address) {
  if (address == null || address.type != InternetAddressType.IPv6) {
    return address;
  }
  final raw = address.rawAddress;
  if (raw.length != 16 || raw[10] != 0xff || raw[11] != 0xff) return address;
  for (var i = 0; i < 10; i++) {
    if (raw[i] != 0) return address;
  }
  return InternetAddress.fromRawAddress(raw.sublist(12));
}

/// Why an upload ended when the user of this device stopped the transfer.
class _Stopped implements Exception {
  const _Stopped();
}

/// The log line for an error of the server stream: its type only, so that
/// no line can quote a request.
String connectionFailedLine(Object error) =>
    'connection failed: ${error.runtimeType}';

/// The most bytes a request to a join route may have.
const _kMaxJoinBytes = 4 * 1024;

/// What was turned away, written down only as counts, in one line at most
/// once every [every]: anyone on the network can make a device refuse as
/// often as it likes, and a line for each would fill the log with what a
/// stranger chose to say. The line comes [every] after the first thing
/// counted, so that a burst writes one line and a quiet time none. Like
/// [connectionFailedLine], it holds no address, path, header or body.
class _Tally {
  _Tally(this._log, this.every);

  final void Function(String line) _log;
  final Duration every;
  Timer? _timer;
  int _atTheCap = 0;
  int _handshakes = 0;
  int _unauthorized = 0;
  int _notFound = 0;
  int _cut = 0;
  int _joinRefused = 0;
  bool _closed = false;

  void turnedAway(TurnedAway why) => _count(() {
    switch (why) {
      case TurnedAway.atTheCap:
        _atTheCap++;
      case TurnedAway.handshake:
        _handshakes++;
    }
  });

  /// A request without the right bearer (401).
  void unauthorized() => _count(() => _unauthorized++);

  /// A request for no route there is, or for one that is closed (404).
  void notFound() => _count(() => _notFound++);

  /// An answer that was not out by its deadline: its connection was closed.
  void cut() => _count(() => _cut++);

  /// A request to add a device that was refused, which anyone may send
  /// while adding is open.
  void joinRefused() => _count(() => _joinRefused++);

  void _count(void Function() add) {
    // What ends after the receiver's close, such as an answer still on its
    // way then, is not counted: nothing is written after the close.
    if (_closed) return;
    add();
    _timer ??= Timer(every, write);
  }

  /// Writes the counts down, if there are any, and counts anew.
  void write() {
    _timer?.cancel();
    _timer = null;
    if (_atTheCap +
            _handshakes +
            _unauthorized +
            _notFound +
            _cut +
            _joinRefused ==
        0) {
      return;
    }
    _log(
      'turned away: $_atTheCap at the cap, $_handshakes handshakes given up, '
      '$_unauthorized without the key (401), '
      '$_notFound for no such place (404), $_cut answers cut off, '
      '$_joinRefused refused while adding a device',
    );
    _atTheCap = _handshakes = _unauthorized = _notFound = _cut = 0;
    _joinRefused = 0;
  }

  /// Writes what was counted, and counts nothing more.
  void close() {
    write();
    _closed = true;
  }
}

/// A device's upload endpoint.
///
/// A sender first posts a request (`POST /offer`) that says who it is and
/// what kind of files it has; [decide] answers it at once or, by returning
/// a Future, after asking the user. Files are accepted
/// (`PUT /upload/<name>` with the request's id in `x-offer`) only inside a
/// request that was answered yes, and each is confirmed with `200 saved`
/// only once it is completely on disk. One sender is served at a time; every
/// answer says which device is answering. Every request must carry the
/// token of the moment it comes in: it changes when the device's code does.
///
/// The one exception is the question "who is there?" (`GET /who`), which
/// a device asks to find the others where the network does not carry their
/// announcements. It is answered without a token, with what the device
/// announces anyway: who it is, the version, the tag of its circle, and
/// whether **Add another device** is open. The routes of adding
/// (`POST /join/start`, `POST /join/finish`) are answered without the bearer
/// too: the new device has no key yet. The bearer is compared in constant
/// time. Everything arrives over TLS with the circle's certificate.
///
/// A connection has a time limit at every step, so that none stays open
/// for nothing: its TLS handshake ends within a deadline, a body that the
/// routes read ends within [idleTimeout], and so does an answer, which a
/// body nobody reads holds back (Dart's server reads such a body to its end
/// before it answers). At most so many connections are open at once.
class Receiver {
  Receiver._(
    this._server,
    this._listener,
    this._folder,
    this._token,
    this._tag,
    this._joining,
    this._join,
    this._me,
    this._type,
    this._decide,
    this.idleTimeout,
    this.pollTimeout,
    this.brokenWait,
    this._log,
    this._windowsNames,
    this._progressEvery,
    this._tally,
    this._setUp,
    this._hashes,
    this.checkHold,
    this._onHeard,
    this._sync,
    this._onRest,
  );

  /// Asked when a device that this one sent to wants what it did not get
  /// ([Receiver.start], `onRest`).
  final RestAnswer Function(Peer from, String request)? _onRest;

  /// What this device remembers about auto-sync; without it, it keeps no
  /// rules: it says nothing of auto-sync and takes nothing for a rule.
  final SyncBook? _sync;
  final _syncEvents = StreamController<SyncEvent>.broadcast();

  /// The folders of rules whose old half files were removed in this run.
  final Set<String> _swept = {};
  final DateTime _started = DateTime.now();

  /// What happens with auto-sync folders, for the app to show. A
  /// broadcast stream.
  Stream<SyncEvent> get syncEvents => _syncEvents.stream;

  void _tell(SyncEvent event) {
    if (!_syncEvents.isClosed) _syncEvents.add(event);
  }

  /// Told each time a device of the circle speaks to this one as itself
  /// ([Receiver.start], `onHeard`).
  final void Function(Peer from, InternetAddress? address)? _onHeard;

  /// The session of the adding that is under way, and the device that
  /// began it: when it ends with the key handed over, that device is one
  /// of the circle, and it is there.
  (String, Peer)? _joiner;

  /// The device [from] spoke to this one just now, with the circle's key,
  /// in [request]: the app is told, with the address it spoke from. What
  /// the app does with it cannot hold up or break the request.
  void _heardFrom(Peer from, HttpRequest request) {
    final tell = _onHeard;
    if (tell == null) return;
    InternetAddress? address;
    try {
      address = plainAddress(request.connectionInfo?.remoteAddress);
      tell(from, address);
    } on Object catch (e) {
      // The type only: no line holds an address.
      _log('heard: ${e.runtimeType}');
    }
  }

  /// The files that are read to compare them with a sender's.
  final HashJobs _hashes;

  /// How long a comparison waits for the files to be read before it
  /// answers "wait" for those that are not.
  final Duration checkHold;

  /// What makes the name of the receiving folder a token nobody can read
  /// the folder from: new with each start.
  late final String _salt = newCheckId(_random) + newCheckId(_random);

  /// The token of the receiving folder [folder] ([PresenceReply.place]):
  /// another when the folder is another, and after a new start.
  String _placeOf(Directory folder) =>
      sha256OfBytes(utf8.encode('$_salt\n${folder.path}')).substring(0, 16);

  /// Whether this device has its key. One that has none only says who it
  /// is, and that it is not set up; everything else is not there.
  final bool _setUp;

  final HttpServer _server;

  /// What [_server] listens on: an [HttpServer] does not close it.
  final TlsListener _listener;
  final Directory Function() _folder;
  final String Function() _token;

  /// What this device announces about its code, as it is now. Without it
  /// the question "who is there?" is not answered.
  final String Function()? _tag;

  /// Whether **Add another device** is open here: said in the answer to "who is
  /// there?".
  final bool Function()? _joining;

  /// The adding that is open, or null: what the join routes serve.
  final JoinHost? Function()? _join;
  final Peer Function() _me;

  /// What type of device this one says it is, as it is now: said in the
  /// answer to "who is there?", unless it is not known.
  final DeviceType Function()? _type;
  final FutureOr<bool> Function(Offer offer) _decide;
  final Duration idleTimeout;
  final Duration pollTimeout;

  /// How long an accepted request stays open after a file of it broke
  /// off: the sender sends that file again when it reaches this device
  /// again (since 2.1.2), which can take longer than [idleTimeout].
  final Duration brokenWait;
  final void Function(String line) _log;

  /// Whether files are saved under names Windows can store.
  final bool _windowsNames;

  /// The shortest time between two [Arriving] events of one file.
  final Duration _progressEvery;

  /// What was turned away, written down as counts.
  final _Tally _tally;
  final _sinceProgress = Stopwatch();
  final _events = StreamController<ReceiverEvent>.broadcast();
  final _random = Random.secure();
  _Open? _open;

  /// How many half files are being written right now, whatever request
  /// they belong to.
  int _halves = 0;
  bool _closed = false;

  static Future<Receiver> start({
    required Directory Function() folder,
    required String Function() token,
    required Peer Function() me,
    required FutureOr<bool> Function(Offer offer) decide,
    required SecurityContext security,
    bool setUp = true,
    String Function()? tag,
    bool Function()? joining,
    JoinHost? Function()? join,
    DeviceType Function()? type,
    int port = kPort,
    InternetAddress? address,
    Duration idleTimeout = const Duration(seconds: 10),
    Duration pollTimeout = const Duration(seconds: 5),
    Duration brokenWait = const Duration(seconds: 30),
    void Function(String line) log = print,
    bool? windowsNames,
    Duration progressEvery = const Duration(milliseconds: 250),
    Duration handshakeTimeout = kHandshakeTimeout,
    int maxConnections = kMaxConnections,
    Duration closeLinger = kCloseLinger,
    Duration connectionIdleTimeout = const Duration(seconds: 20),
    Duration tallyEvery = const Duration(minutes: 1),
    FileHasher? hasher,
    int hashesAtOnce = 2,
    int maxCheckJobs = 16,
    Duration checkHold = const Duration(seconds: 3),
    Duration checkIdle = const Duration(seconds: 15),
    void Function(Peer from, InternetAddress? address)? onHeard,
    SyncBook? syncBook,
    RestAnswer Function(Peer from, String request)? onRest,
  }) async {
    // Not waited for: a folder the system is still asking the user about
    // takes as long to open as the user takes to answer.
    if (setUp) unawaited(_removeStaleParts(folder(), DateTime.now()));
    final tally = _Tally(log, tallyEvery);
    // anyIPv6 is dual-stack: it accepts IPv4 connections too.
    // Only TLS, with the circle's certificate: there is no plain mode.
    final listener = await TlsListener.bind(
      address ?? InternetAddress.anyIPv6,
      port,
      security,
      handshakeTimeout: handshakeTimeout,
      maxConnections: maxConnections,
      closeLinger: closeLinger,
      // Whoever is on the network can connect: no more is read of them
      // than the headers of a request can have.
      headLimit: kHeadLimit,
      onTurnedAway: tally.turnedAway,
    );
    // A connection that asks nothing is closed after between one and two
    // [connectionIdleTimeout]s, not Dart's 2 to 4 minutes, so that it holds
    // one of the few places only briefly. The app's own clients let an
    // unused connection go after 15 s, before this closes it under them.
    final server = HttpServer.listenOn(listener)
      ..idleTimeout = connectionIdleTimeout;
    final receiver = Receiver._(
      server,
      listener,
      folder,
      token,
      tag,
      joining,
      join,
      me,
      type,
      decide,
      idleTimeout,
      pollTimeout,
      brokenWait,
      log,
      windowsNames ?? Platform.isWindows,
      progressEvery,
      tally,
      setUp,
      HashJobs(
        hasher: hasher,
        atOnce: hashesAtOnce,
        most: maxCheckJobs,
        idle: checkIdle,
      ),
      checkHold,
      onHeard,
      setUp ? syncBook : null,
      setUp ? onRest : null,
    );
    server.listen(
      (request) {
        listener.answering(
          request,
          () => receiver._handle(request).catchError((Object e) async {
            // Last resort: no request may take the receiver down.
            log('500 $e: ${request.method} ${request.uri.path}');
            try {
              await receiver._reply(request, 500, 'error');
            } catch (_) {
              // The reply was already started or the phone is gone.
            }
          }),
        );
      },
      onError: (Object e) {
        // A failed or stalled TLS handshake (a 1.x device in plain HTTP,
        // another circle, a stranger who says nothing) never comes here: the
        // listener closes it and says nothing. What comes is a failure to
        // accept at all (no file descriptors left); the server must go on.
        // Only the type is logged, so that no line can quote a request.
        log(connectionFailedLine(e));
      },
      cancelOnError: false,
    );
    return receiver;
  }

  int get port => _server.port;

  /// How many connections are open now, handshakes included.
  int get connections => _listener.connections;

  /// What happens, for the app to show. A broadcast stream.
  Stream<ReceiverEvent> get events => _events.stream;

  /// The user of this device stops the transfer that is under way. The
  /// file that is arriving is dropped at once; what arrived whole stays
  /// and is told as a [BatchFinished]. A sender that asks is told
  /// "declined", which it can only hear after "accepted" when this
  /// happened; nothing new travels for it. Nothing when no accepted
  /// request is open.
  void cancel() {
    final open = _open;
    if (open == null || open.state != kStateAccepted) return;
    _log('request ${open.offer.id}: stopped here');
    open.state = kStateDeclined;
    for (final stop in open.stops.toList()) {
      stop();
    }
    // A file may be past stopping: all of it has arrived and it is being
    // put in place. It is kept, and told with the rest.
    if (open.inFlight == 0) {
      _finished(open);
    } else {
      open.tellWhenStill = true;
    }
    _heard(open);
  }

  /// Tells the app that [open] is over and what it left in the folder.
  void _finished(_Open open) {
    final rule = open.rule;
    if (rule != null) {
      return _tell(
        SyncBatchFinished(
          id: open.offer.id,
          rule: rule,
          from: open.offer.from,
          folder: open.folder,
          names: List.unmodifiable(open.names),
          already: open.already,
        ),
      );
    }
    _emit(
      BatchFinished(
        open.offer.id,
        open.folder,
        List.unmodifiable(open.names),
        open.offer.from,
        open.offer.kind,
      ),
    );
  }

  /// Ends the open batch of a rule at once, for something that comes
  /// first: a request by hand, the end of its rule, a permission that
  /// was taken back. The file that is arriving is dropped; what arrived
  /// whole stays and is told. Its sender hears "gone" and comes again.
  void _giveWay(_Open open) {
    if (!identical(open, _open) || open.rule == null) return;
    _log('request ${open.offer.id} of a rule: gave way');
    if (open.state == kStateAccepted) {
      open.state = kStateDeclined;
      for (final stop in open.stops.toList()) {
        stop();
      }
      if (open.inFlight == 0) {
        _finished(open);
      } else {
        open.tellWhenStill = true;
      }
    }
    _end(open);
  }

  /// Says how far [open] is; [always] when a file starts, else only when
  /// the last time is long enough ago. With several files arriving at
  /// once, the file it names is the first that is not saved yet.
  void _arriving(_Open open, {bool always = false}) {
    if (!always && _sinceProgress.elapsed < _progressEvery) return;
    _sinceProgress
      ..reset()
      ..start();
    if (!identical(_open, open) || open.state != kStateAccepted) return;
    final count = open.offer.count;
    final saved = open.names.length;
    final rule = open.rule;
    if (rule != null) {
      return _tell(
        SyncProgress(
          id: open.offer.id,
          rule: rule,
          from: open.offer.from,
          done: saved + open.already,
          count: count,
          received: open.received,
          bytes: open.offer.bytes,
        ),
      );
    }
    _emit(
      Arriving(
        id: open.offer.id,
        index: saved < count ? saved + 1 : count,
        count: count,
        received: open.received,
        bytes: open.offer.bytes,
      ),
    );
  }

  /// Ends the open request, if any, and stops listening.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _hashes.close();
    await _listener.close();
    // Every connection ends here, and what was arriving breaks off.
    await _server.close(force: true);
    await _still();
    _end(_open);
    _tally.close();
    await _events.close();
    await _syncEvents.close();
  }

  /// Waits until no file is being written any more. One that had arrived
  /// whole is put in place meanwhile, and is told with the rest: it is in
  /// the folder, and for a rule in the book, so it never comes again. What
  /// broke off is deleted. All of that takes moments; a disk that does not
  /// answer is not waited for.
  Future<void> _still() async {
    final waited = Stopwatch()..start();
    while ((_halves > 0 || (_open?.inFlight ?? 0) > 0) &&
        waited.elapsed < const Duration(seconds: 2)) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  /// Deletes what an earlier run left half-written. Files newer than
  /// [started] belong to this run and stay.
  static Future<void> _removeStaleParts(
    Directory folder,
    DateTime started,
  ) async {
    // A file's time may be kept to the second only.
    final before = started.subtract(const Duration(seconds: 2));
    try {
      if (!await folder.exists()) return;
      // Also in the folders that were received as folders.
      final all = folder.list(recursive: true, followLinks: false);
      await for (final entity in all) {
        if (entity is! File || !entity.path.endsWith(_partSuffix)) continue;
        try {
          if ((await entity.lastModified()).isBefore(before)) {
            await entity.delete();
          }
        } on FileSystemException {
          // Gone already, or not ours to delete.
        }
      }
    } on FileSystemException {
      // An unusable folder is reported when a request arrives.
    }
  }

  void _emit(ReceiverEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  /// (Re)starts the clock that ends [open] when the phone goes quiet: an
  /// unanswered or declined request must be checked every [pollTimeout], an
  /// accepted one must see traffic every [idleTimeout]. While a file is
  /// arriving, the transfer has its own clock instead.
  void _heard(_Open open) {
    open.silence?.cancel();
    open.silence = null;
    if (!identical(open, _open)) return;
    if (open.state == kStateAccepted) {
      if (open.inFlight > 0 || open.draining > 0) return;
      // After a file that broke off, the sender is given longer: it
      // comes back with that file when the network does.
      final wait = open.broken && brokenWait > idleTimeout
          ? brokenWait
          : idleTimeout;
      open.silence = Timer(wait, () => _end(open));
    } else {
      open.silence = Timer(pollTimeout, () => _end(open));
    }
  }

  /// Makes [open] history and tells the app how it ended.
  void _end(_Open? open) {
    if (open == null || !identical(open, _open)) return;
    open.silence?.cancel();
    open.silence = null;
    _open = null;
    switch (open.state) {
      case kStateAsking:
        _emit(OfferWithdrawn(open.offer.id));
      case kStateAccepted:
        _finished(open);
    }
    open.state = kStateGone;
  }

  Future<void> _handle(HttpRequest request) async {
    final where = '${request.method} ${request.uri.path}';

    Future<void> reject(int status, String reason) async {
      // What anyone may make this device answer, as often as it likes, is
      // only counted: no line quotes a stranger's request.
      switch (status) {
        case 401:
          _tally.unauthorized();
        case 404:
          _tally.notFound();
        default:
          _log('$status $reason: $where');
      }
      await _reply(request, status, reason);
    }

    final List<String> segments;
    try {
      segments = request.uri.pathSegments;
    } on FormatException {
      // A path that cannot even be read: no such place, and only counted.
      _tally.notFound();
      return _reply(request, 400, 'bad path');
    }
    final method = request.method;
    if (!_setUp) {
      // No key yet: who it is, and nothing else, whatever is asked and
      // whoever asks.
      if (method == 'GET' &&
          segments.length == 1 &&
          segments[0] == kWhoSegment) {
        return _replyJson(request, {kVersionKey: kVersion, kSetUpKey: false});
      }
      _tally.notFound();
      return _reply(request, 404, 'not found');
    }
    final tag = _tag;
    if (tag != null &&
        method == 'GET' &&
        segments.length == 1 &&
        segments[0] == kWhoSegment) {
      // Answered before the token is looked at: see the class comment.
      return _replyJson(request, {
        kVersionKey: kVersion,
        kCircleKey: tag(),
        if (_joining?.call() ?? false) kJoinKey: true,
        // It saves a file in the folder it comes with.
        kFoldersKey: true,
        // It answers the check for duplicates.
        kChecksKey: true,
        // It can be asked to receive a folder by itself.
        if (_sync != null) kSyncKey: true,
        // The picture the other devices show it with.
        kTypeKey: ?_type?.call().wire,
      });
    }
    if (method == 'POST' &&
        segments.length == 2 &&
        segments[0] == kJoinSegment &&
        (segments[1] == kJoinStartSegment ||
            segments[1] == kJoinFinishSegment)) {
      // Also answered before the bearer: the new device has no key yet.
      // So what it refuses, anyone may make it refuse, and it is only
      // counted.
      return _joinRoute(request, segments[1], (status, reason) async {
        if (status == 404) {
          _tally.notFound();
        } else {
          _tally.joinRefused();
        }
        await _reply(request, status, reason);
      });
    }
    final Future<void> Function() route;
    if (method == 'PUT' &&
        segments.length == 2 &&
        segments[0] == kUploadSegment) {
      route = () => _upload(request, segments[1], reject);
    } else if (method == 'POST' &&
        segments.length == 1 &&
        segments[0] == kOfferSegment) {
      route = () => _newOffer(request, reject);
    } else if (method == 'GET' &&
        segments.length == 2 &&
        segments[0] == kOfferSegment) {
      route = () {
        final open = _open;
        if (open != null && open.offer.id == segments[1]) _heard(open);
        return _replyState(request, _stateOf(segments[1]));
      };
    } else if (method == 'POST' &&
        segments.length == 3 &&
        segments[0] == kOfferSegment &&
        segments[2] == kDoneSegment) {
      route = () {
        final open = _open;
        if (open != null && open.offer.id == segments[1]) _end(open);
        return _replyState(request, kStateGone);
      };
    } else if (_onRest != null &&
        method == 'POST' &&
        segments.length == 3 &&
        segments[0] == kOfferSegment &&
        segments[2] == kRestSegment) {
      route = () => _rest(request, segments[1], reject);
    } else if (method == 'POST' &&
        segments.length == 1 &&
        segments[0] == kCheckSegment) {
      route = () => _presence(request, reject);
    } else if (method == 'POST' &&
        segments.length == 2 &&
        segments[0] == kCheckSegment &&
        segments[1] == kSameSegment) {
      route = () => _same(request, reject);
    } else if (method == 'POST' &&
        segments.length == 3 &&
        segments[0] == kCheckSegment &&
        segments[2] == kDoneSegment) {
      route = () {
        _hashes.end(segments[1]);
        return _replyState(request, kStateGone);
      };
    } else if (_sync != null &&
        method == 'POST' &&
        segments.length == 2 &&
        segments[0] == kSyncSegment &&
        segments[1] == kSyncAskSegment) {
      route = () => _syncAsk(request, reject);
    } else if (_sync != null &&
        method == 'POST' &&
        segments.length == 3 &&
        segments[0] == kSyncSegment &&
        isRuleId(segments[1]) &&
        segments[2] == kSyncEndSegment) {
      route = () => _syncEnd(request, segments[1], reject);
    } else if (_sync != null &&
        method == 'POST' &&
        segments.length == 3 &&
        segments[0] == kSyncSegment &&
        isRuleId(segments[1]) &&
        segments[2] == kSyncKnownSegment) {
      route = () => _syncKnown(request, segments[1], reject);
    } else {
      return reject(404, 'not found');
    }
    final auth = request.headers[HttpHeaders.authorizationHeader];
    if (auth == null ||
        auth.length != 1 ||
        !sameBytes(
          utf8.encode(auth.single),
          utf8.encode('Bearer ${_token()}'),
        )) {
      return reject(401, 'unauthorized');
    }
    await route();
  }

  /// `POST /join/start` and `POST /join/finish`: the new device and the
  /// open adding of this one. What is refused here is only counted: the
  /// proofs and the digits stay out of every line.
  Future<void> _joinRoute(
    HttpRequest request,
    String step,
    Future<void> Function(int status, String reason) reject,
  ) async {
    final host = _join?.call();
    if (host == null) return reject(404, 'not found');
    final read = await _readJson(request, _kMaxJoinBytes, reject);
    if (read == null) return;
    final json = read.json;
    try {
      if (step == kJoinStartSegment) {
        final asked = JoinStartRequest.fromJson(json);
        if (asked == null) return await reject(400, 'bad request');
        final started = host.start(asked.from, asked.share);
        _joiner = (started.session, asked.from);
        await _replyJson(request, started.toJson());
      } else {
        final asked = JoinFinishRequest.fromJson(json);
        if (asked == null) return await reject(400, 'bad request');
        final finished = host.finish(asked.session, asked.confirm);
        // It proved that it knows the digits and is handed the key: it
        // is a device of the circle from now on, and it is there.
        final joiner = _joiner;
        if (joiner != null && joiner.$1 == asked.session) {
          _joiner = null;
          _heardFrom(joiner.$2, request);
        }
        await _replyJson(request, finished.toJson());
      }
    } on JoinClosed {
      return reject(410, 'closed');
    } on JoinBusy {
      return reject(409, 'busy');
    } on JoinNoMatch {
      return reject(403, 'no match');
    }
  }

  String _stateOf(String id) {
    final open = _open;
    return open != null && open.offer.id == id ? open.state : kStateGone;
  }

  /// The body of [request] as JSON, for the routes that strangers can reach.
  /// Null when there is none to go on, said through [reject]: more than
  /// [limit] bytes or not JSON is a 400. A body that has not ended
  /// [idleTimeout] after this began is a 408, and the connection is closed
  /// as soon as that is out; the read, which throws away what still comes,
  /// ends with it. (Stopped any sooner, the read would leave bytes unread,
  /// and closing would then reset the connection under the answer.) A
  /// sender that broke off is not answered.
  Future<({Object? json})?> _readJson(
    HttpRequest request,
    int limit,
    Future<void> Function(int status, String reason) reject,
  ) async {
    final bytes = BytesBuilder(copy: false);
    var length = 0;
    // True once the body has ended, false when the sender broke off.
    final ended = Completer<bool?>();
    request.listen(
      (chunk) {
        length += chunk.length;
        if (length <= limit) bytes.add(chunk);
      },
      onError: (Object _) {
        if (!ended.isCompleted) ended.complete(false);
      },
      onDone: () {
        if (!ended.isCompleted) ended.complete(true);
      },
      cancelOnError: true,
    );
    final whole = await ended.future.timeout(
      idleTimeout,
      onTimeout: () => null,
    );
    if (whole == null) {
      request.response.persistentConnection = false;
      await reject(408, 'timeout');
      return null;
    }
    if (!whole) return null;
    if (length > limit) {
      await reject(400, 'bad request');
      return null;
    }
    try {
      return (json: jsonDecode(utf8.decode(bytes.takeBytes())));
    } on FormatException {
      await reject(400, 'bad request');
      return null;
    }
  }

  Future<void> _newOffer(
    HttpRequest request,
    Future<void> Function(int status, String reason) reject,
  ) async {
    // A request is a few small values and, at most, the names of its
    // files; anything longer is not one.
    final read = await _readJson(request, kMaxOfferBytes, reject);
    if (read == null) return;
    final body = read.json;
    final count = body is Map ? body[kCountKey] : null;
    final bytes = body is Map ? body[kBytesKey] : null;
    if (count is! int || bytes is! int || count < 1 || bytes < 0) {
      return reject(400, 'bad request');
    }
    final kind = OfferKind.values
        .asNameMap()[body is Map ? body[kKindKey] : null];
    final from = Peer.fromJson(body is Map ? body[kFromKey] : null);
    final to = body is Map ? body[kToKey] : null;
    if (kind == null || from == null || (to != null && to is! String)) {
      return reject(400, 'bad request');
    }
    // A request of a rule of auto-sync: only files, of a rule that can
    // be one, for a scope that is one.
    final rule = body is Map ? body[kSyncKey] : null;
    final said = body is Map ? body[kScopeKey] : null;
    final scope = said == null ? SyncScope.fresh : SyncScope.read(said);
    if (rule != null &&
        (!isRuleId(rule) || kind != OfferKind.files || scope == null)) {
      return reject(400, 'bad request');
    }

    // Meant for another device (this address was that device's once).
    if (to != null && to != _me().id) {
      _log('request from ${from.id} is for another device');
      await _replyState(request, kStateOther);
      return;
    }
    _heardFrom(from, request);
    final current = _open;
    if (rule != null) {
      return _syncOffer(
        request,
        from: from,
        rule: rule as String,
        scope: scope!,
        count: count,
        bytes: bytes,
        files: body is Map ? body[kFilesKey] : null,
      );
    }
    // One sender at a time: another sender's request that is being asked
    // about, or whose files are arriving, is not disturbed. A batch of a
    // rule is: what the user sends by hand comes first.
    if (current != null &&
        current.rule == null &&
        current.offer.from.id != from.id &&
        (current.state == kStateAsking || current.state == kStateAccepted)) {
      _log('request from ${from.id}: busy with ${current.offer.from.id}');
      await _replyState(request, kStateBusy);
      return;
    }

    final folder = _folder();
    // What the sender's user confirmed after a check. It was made for
    // one receiving folder: when that is another by now, nothing of it
    // holds, and the sender checks again. Nobody is asked, and a request
    // that is open stays.
    final plan = kind == OfferKind.files
        ? OfferPlan.fromJson(body is Map ? body[kPlanKey] : null)
        : null;
    if (plan != null && plan.place != _placeOf(folder)) {
      _log('request from ${from.id}: its check was for another folder');
      await _replyState(request, kStateStale);
      return;
    }
    if (current != null) _giveWay(current);
    _end(_open);
    // A text is shown, not saved, so it needs no folder.
    if (kind != OfferKind.text) {
      try {
        folder.createSync(recursive: true);
        File('${folder.path}/screensync-probe$_partSuffix')
          ..writeAsBytesSync(const [])
          ..deleteSync();
      } on FileSystemException catch (e) {
        _log('unusable folder ${folder.path}: ${e.message}');
        _emit(FolderUnusable(folder));
        await _replyJson(request, {kStateKey: kStateUnavailable});
        return;
      }
    }

    final id = _newOfferId();
    final open = _Open(
      Offer(
        id: id,
        count: count,
        bytes: bytes,
        kind: kind,
        from: from,
        // A list that does not fit the request is no list; the request is
        // taken all the same.
        files: kind == OfferKind.text
            ? const []
            : _listed(
                OfferFile.listFrom(
                  body is Map ? body[kFilesKey] : null,
                  count: count,
                  bytes: bytes,
                ),
              ),
        plan: plan,
        rest: kind == OfferKind.files && body is Map && body[kRestKey] == true,
      ),
      folder,
    );
    _open = open;

    void settle(bool yes) {
      if (identical(_open, open) && open.state == kStateAsking) {
        open.state = yes ? kStateAccepted : kStateDeclined;
        _log('request $id for $count files: ${open.state}');
        _heard(open);
      }
    }

    try {
      final answer = _decide(open.offer);
      if (answer is bool) {
        settle(answer);
      } else {
        _log('request $id for $count files: asking');
        unawaited(answer.then(settle, onError: (Object _) => settle(false)));
      }
    } catch (_) {
      settle(false);
    }
    if (open.silence == null) _heard(open);
    await _replyJson(request, {
      kIdKey: id,
      kStateKey: open.state,
      kAtOnceKey: kUploadsAtOnce,
    });
  }

  String _newOfferId() => [
    for (var i = 0; i < 8; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();

  /// The folder the files of the rule [record] are saved in: the one
  /// its user chose, else the folder of the source folder's name inside
  /// the receiving folder.
  Directory _destinationOf(SyncRecord record) {
    final chosen = record.destination;
    if (chosen != null) return Directory(chosen);
    final name = _windowsNames ? windowsFileName(record.folder) : record.folder;
    return Directory('${_folder().path}/$name');
  }

  /// Why the device [sender] may not bring files of the scope [scope]
  /// for its rule [rule] now, with how the rule stands; a `null` reason
  /// when it may.
  (SyncWhy?, SyncRecord?) _allowed(
    String sender,
    String rule, [
    SyncScope scope = SyncScope.fresh,
  ]) {
    final record = _sync?.rule(sender, rule);
    if (record == null) return (SyncWhy.never, null);
    return (record.refusal(scope), record);
  }

  /// A request to send that names a rule. It is taken at once, whatever
  /// the user set for requests by hand, when that rule of that sender
  /// is allowed for these files; else it is refused with the reason, and
  /// nobody is asked. It never takes the place of a request by hand.
  Future<void> _syncOffer(
    HttpRequest request, {
    required Peer from,
    required String rule,
    required SyncScope scope,
    required int count,
    required int bytes,
    required Object? files,
  }) async {
    final (why, record) = _allowed(from.id, rule, scope);
    if (why != null || record == null) {
      _log('request of a rule from ${from.id}: not allowed (${why?.name})');
      await _replyJson(request, SyncRefusal(why ?? SyncWhy.never).toJson());
      return;
    }
    final current = _open;
    if (current != null &&
        (current.state == kStateAsking || current.state == kStateAccepted) &&
        !(current.rule == rule && current.offer.from.id == from.id)) {
      _log('request of a rule from ${from.id}: busy');
      await _replyState(request, kStateBusy);
      return;
    }
    final folder = _destinationOf(record);
    try {
      folder.createSync(recursive: true);
      File('${folder.path}/screensync-probe$_partSuffix')
        ..writeAsBytesSync(const [])
        ..deleteSync();
    } on FileSystemException catch (e) {
      _log('unusable folder of a rule: ${e.message}');
      _tell(SyncFolderUnusable(rule, from, folder));
      await _replyJson(request, {kStateKey: kStateUnavailable});
      return;
    }
    // What an earlier run left half-written there, once a run.
    if (_swept.add(folder.path)) {
      unawaited(_removeStaleParts(folder, _started));
    }
    if (current != null) _giveWay(current);
    _end(_open);
    final id = _newOfferId();
    final open = _Open(
      Offer(
        id: id,
        count: count,
        bytes: bytes,
        kind: OfferKind.files,
        from: from,
        files: _listed(OfferFile.listFrom(files, count: count, bytes: bytes)),
      ),
      folder,
      rule: rule,
      scope: scope,
    )..state = kStateAccepted;
    _open = open;
    _log('request $id of a rule for $count files: accepted');
    _tell(
      SyncBatchStarted(
        id: id,
        rule: rule,
        from: from,
        count: count,
        bytes: bytes,
        folder: folder,
      ),
    );
    _heard(open);
    await _replyJson(request, {
      kIdKey: id,
      kStateKey: kStateAccepted,
      kAtOnceKey: kUploadsAtOnce,
    });
  }

  /// `POST /sync/ask`: may a folder of the sender be copied here by
  /// itself? The book is told, the app is told when the user is to be
  /// asked, and the answer is how the rule stands now; the user's own
  /// answer comes later, through the book.
  Future<void> _syncAsk(
    HttpRequest request,
    Future<void> Function(int status, String reason) reject,
  ) async {
    final read = await _readJson(request, kMaxSyncBytes, reject);
    if (read == null) return;
    final ask = SyncAsk.fromJson(read.json);
    if (ask == null || safeFileName(ask.folder) == null) {
      return reject(400, 'bad request');
    }
    if (ask.to != _me().id) return _replyState(request, kStateOther);
    _heardFrom(ask.from, request);
    final book = _sync!;
    final now = book.rule(ask.from.id, ask.rule);
    final (next, prompt) = SyncRecord.asked(now, ask);
    if (!identical(next, now)) book.save(next);
    if (prompt != SyncPrompt.none) {
      _log('rule of ${ask.from.id}: ${prompt.name} question');
      _tell(SyncAsked(next, fresh: prompt == SyncPrompt.fresh));
    }
    await _replyJson(request, next.answer.toJson());
  }

  /// `POST /offer/<id>/rest`: a device this one sent to asks for what it
  /// did not get of the request it knew as [offer].
  Future<void> _rest(
    HttpRequest request,
    String offer,
    Future<void> Function(int status, String reason) reject,
  ) async {
    final read = await _readJson(request, kMaxRestBytes, reject);
    if (read == null) return;
    final ask = RestAsk.fromJson(read.json);
    if (ask == null) return reject(400, 'bad request');
    if (ask.to != _me().id) return _replyState(request, kStateOther);
    _heardFrom(ask.from, request);
    final answer = _onRest!(ask.from, offer);
    _log('request $offer: ${ask.from.id} asks for the rest: ${answer.name}');
    await _replyState(request, answer.name);
  }

  /// `POST /sync/<rule>/end`: the sender ended the rule for this device.
  /// The files stay; the book and the app are told, and an open batch of
  /// the rule is over.
  Future<void> _syncEnd(
    HttpRequest request,
    String rule,
    Future<void> Function(int status, String reason) reject,
  ) async {
    final read = await _readJson(request, kMaxSyncBytes, reject);
    if (read == null) return;
    final end = SyncEnd.fromJson(read.json);
    if (end == null) return reject(400, 'bad request');
    if (end.to != null && end.to != _me().id) {
      return _replyState(request, kStateOther);
    }
    _heardFrom(end.from, request);
    final book = _sync!;
    final now = book.rule(end.from.id, rule);
    final next = now?.endedBySender();
    if (next != null && !identical(next, now)) {
      book.save(next);
      _log('rule of ${end.from.id}: ended by its sender');
      final open = _open;
      if (open != null &&
          open.rule == rule &&
          open.offer.from.id == end.from.id) {
        _giveWay(open);
      }
      _tell(SyncEnded(next));
    }
    await _replyState(request, kStateEnded);
  }

  /// `POST /sync/<rule>/known`: which of these deliveries are in the
  /// book? Only for a rule that is allowed.
  Future<void> _syncKnown(
    HttpRequest request,
    String rule,
    Future<void> Function(int status, String reason) reject,
  ) async {
    final read = await _readJson(request, kMaxSyncBytes, reject);
    if (read == null) return;
    final asked = SyncKnownRequest.fromJson(read.json);
    if (asked == null) return reject(400, 'bad request');
    if (asked.to != null && asked.to != _me().id) {
      return _replyState(request, kStateOther);
    }
    _heardFrom(asked.from, request);
    final (why, _) = _allowed(asked.from.id, rule);
    if (why != null) {
      return _replyJson(request, SyncRefusal(why).toJson());
    }
    final book = _sync!;
    await _replyJson(
      request,
      SyncKnownReply({
        for (final id in asked.ids)
          id: ?book.delivered(asked.from.id, rule, id),
      }).toJson(),
    );
  }

  Future<void> _upload(
    HttpRequest request,
    String rawName,
    Future<void> Function(int status, String reason) reject,
  ) async {
    final where = '${request.method} ${request.uri.path}';
    final asked = safeFileName(rawName);
    if (asked == null) return _refuseUpload(request, 400, 'bad name', reject);
    final expected = request.contentLength;
    if (expected < 0) {
      return _refuseUpload(request, 411, 'length required', reject);
    }
    final open = _open;
    if (open == null ||
        open.state != kStateAccepted ||
        request.headers.value(kOfferHeader) != open.offer.id) {
      return _refuse(request, where);
    }
    _heardFrom(open.offer.from, request);
    if (open.names.length + open.texts + open.inFlight + open.already >=
            open.offer.count ||
        open.bytes + expected > open.offer.bytes) {
      return _refuseUpload(request, 409, kNoOfferBody, reject);
    }
    if (open.offer.kind == OfferKind.text) {
      return _text(request, open, asked, expected, reject);
    }
    final rule = open.rule;
    final sender = open.offer.from.id;
    String? delivery;
    if (rule != null) {
      // The permission is looked at again for every file: the user may
      // have stopped receiving a moment ago.
      if (_allowed(sender, rule, open.scope).$1 != null) {
        _giveWay(open);
        return _refuse(request, where);
      }
      delivery = request.headers.value(kSyncFileHeader);
      if (!isDeliveryId(delivery) ||
          request.headers[kSyncFileHeader]!.length != 1) {
        return _refuseUpload(request, 400, 'bad delivery', reject);
      }
      if (request.headers[kFolderHeader] != null &&
          _folderOf(request) == null) {
        // By hand such a file is saved beside the others; by itself
        // nothing is saved where nobody said.
        return _refuseUpload(request, 400, 'bad folder', reject);
      }
      if (open.deliveries.contains(delivery)) {
        return _refuseUpload(request, 409, 'arriving', reject);
      }
      final savedAs = _sync!.delivered(sender, rule, delivery!);
      if (savedAs != null) {
        return _alreadySaved(request, open, savedAs);
      }
    }
    final folder = open.folder;
    // The place in the list, when the upload names one, once.
    final places = request.headers[kFileHeader];
    final place = places != null && places.length == 1 ? places.single : null;
    // Nothing is ever replaced: a file gets a name nothing has yet. The
    // disk has the last word on what "the same name" is (capitals, an
    // accent written in two ways): the half file is made here, and only
    // if there is none of that name. Several files arrive at once, and
    // two that shared a half file would end as one file with the wrong
    // content.
    // A file of a folder the user sent goes into that folder, inside the
    // receiving folder. The folder itself gets a name nothing has yet,
    // once for the whole request: nothing that is there is added to.
    var into = folder;
    var prefix = '';
    final under = _folderOf(request);
    if (under != null) {
      try {
        folder.createSync(recursive: true);
      } on FileSystemException {
        // Said below, as for any file.
      }
      // A request that was checked goes into the folder of that name
      // that is there: the sender looked in it, and sends only what it
      // found missing or different. Nothing in it is replaced: a name
      // that is taken there gets a number, as everywhere.
      final checked = open.offer.plan != null || rule != null;
      bool isFolderOrFree(String name) {
        final type = FileSystemEntity.typeSync(
          '${folder.path}/$name',
          followLinks: false,
        );
        return type == FileSystemEntityType.directory ||
            (type == FileSystemEntityType.notFound && !open.isWriting(name));
      }

      if (rule != null && !isFolderOrFree(under.first)) {
        // A rule's files go into the folders that are there, batch after
        // batch: where something else has the folder's name, they wait.
        return _refuseUpload(request, 409, 'bad place', reject);
      }
      final top = open.tops.putIfAbsent(
        under.first,
        () => checked && isFolderOrFree(under.first)
            ? under.first
            : freeName(
                under.first,
                (candidate) =>
                    open.tops.values.any(
                      (other) => other.toLowerCase() == candidate.toLowerCase(),
                    ) ||
                    open.isWriting(candidate) ||
                    FileSystemEntity.typeSync('${folder.path}/$candidate') !=
                        FileSystemEntityType.notFound,
              ),
      );
      final inside = [top, ...under.skip(1)].join('/');
      if (checked && !_plainFolders(folder, [top, ...under.skip(1)])) {
        // A link, or a file, stands where a folder would be: nothing is
        // written through it.
        return _refuseUpload(request, 409, 'bad place', reject);
      }
      prefix = '$inside/';
      into = Directory('${folder.path}/$inside');
    }
    final taken = <String>{};
    late String name;
    late File part;
    while (true) {
      name = freeName(
        _windowsNames ? windowsFileName(asked) : asked,
        (candidate) =>
            taken.contains(candidate) ||
            open.isWriting('$prefix$candidate') ||
            (prefix.isEmpty &&
                open.tops.values.any(
                  (other) => other.toLowerCase() == candidate.toLowerCase(),
                )) ||
            FileSystemEntity.typeSync('${into.path}/$candidate') !=
                FileSystemEntityType.notFound,
      );
      part = File('${into.path}/$name$_partSuffix');
      try {
        into.createSync(recursive: true);
        part.createSync(exclusive: true);
        break;
      } on PathExistsException {
        // With nothing arriving it is what an earlier run left behind,
        // and is written over. Otherwise it may be another file's.
        if (_halves == 0) break;
        taken.add(name);
      } on FileSystemException {
        // The folder cannot be written to: said below, as before.
        break;
      }
    }
    // The file as the receiving folder knows it: with its folder, if any.
    final known = '$prefix$name';
    _halves++;
    open
      ..broken = false
      ..inFlight += 1
      ..bytes += expected
      ..writing.add(known);
    if (delivery != null) open.deliveries.add(delivery);
    _heard(open);

    final row = open.rowOf(place, asked);
    var saved = false;
    var arrived = 0;
    // How far this one file is, said no more often than the whole.
    final sinceTold = Stopwatch();
    void told({bool always = false}) {
      if (!always && sinceTold.elapsed < _progressEvery) return;
      sinceTold
        ..reset()
        ..start();
      if (!identical(_open, open) || open.state != kStateAccepted) return;
      if (rule != null) return;
      _emit(
        FileArriving(
          id: open.offer.id,
          row: row,
          name: name,
          bytes: expected,
          received: arrived,
        ),
      );
    }

    told(always: true);
    _arriving(open, always: true);
    try {
      into.createSync(recursive: true);
      final sink = part.openWrite();
      // What comes in goes through a stream of this method's own, so that
      // it can be counted and, when the user stops the transfer, ended at
      // once and not at the next piece. When the disk is slower than the
      // network, the wait is passed on to the network.
      final pieces = StreamController<List<int>>(sync: true);
      // A transfer where nothing arrives for [idleTimeout] is dropped.
      final incoming = request
          .timeout(idleTimeout)
          .listen(
            (piece) {
              arrived += piece.length;
              open.received += piece.length;
              pieces.add(piece);
              told();
              _arriving(open);
            },
            onError: pieces.addError,
            onDone: pieces.close,
          );
      pieces
        ..onPause = incoming.pause
        ..onResume = incoming.resume
        ..onCancel = incoming.cancel;
      void stop() {
        if (!pieces.isClosed) pieces.addError(const _Stopped());
      }

      open.stops.add(stop);
      try {
        await sink.addStream(pieces.stream);
      } catch (_) {
        // What broke the stream has closed the file already, and closing
        // it again fails with "File closed". That must not take the place
        // of what really happened: stopped here, stalled, connection lost.
        await sink.close().then((_) {}, onError: (Object _) {});
        rethrow;
      } finally {
        open.stops.remove(stop);
      }
      await sink.close();
      final received = part.lengthSync();
      if (received != expected) {
        part.deleteSync();
        await reject(400, 'size mismatch');
        return;
      }
      final file = part.renameSync('${into.path}/$name');
      final takenAt = int.tryParse(request.headers.value(kTakenAtHeader) ?? '');
      if (takenAt != null) {
        file.setLastModifiedSync(DateTime.fromMillisecondsSinceEpoch(takenAt));
      }
      if (rule != null) {
        // Written down before the sender is answered: an answer that is
        // lost must find the file in the book. A book that cannot write
        // keeps the file from being kept: it would be saved again.
        try {
          _sync!.deliver(
            sender,
            rule,
            delivery!,
            known,
            destination: folder.path,
          );
        } on Object {
          file.deleteSync();
          rethrow;
        }
      }
      saved = true;
      open
        ..inFlight -= 1
        ..names.add(known);
      _log(
        rule != null
            ? 'saved a file of a rule ($received bytes)'
            : 'saved $known ($received bytes)',
      );
      if (rule != null) {
        _arriving(open, always: true);
      } else if (identical(_open, open)) {
        _emit(
          FileSaved(
            open.names.length,
            open.offer.count,
            name,
            id: open.offer.id,
            row: row,
          ),
        );
      }
      // The name it has here, for the sender to show.
      request.response.headers.set(kSavedAsHeader, Uri.encodeComponent(known));
      await _reply(request, 200, kSavedBody);
    } catch (e) {
      if (part.existsSync()) part.deleteSync();
      final stalled = e is TimeoutException;
      final stopped = e is _Stopped;
      // The sender may send this file again: its row is free for that.
      open.broken = !stopped;
      _log(
        stopped
            ? '409 stopped here: $where'
            : stalled
            ? '408 stalled: $where'
            : '500 $e: $where',
      );
      try {
        // An upload that broke off in the middle has lost its connection
        // with its stream, and this answer reaches nobody: the sender sees
        // the connection close and asks how the request stands. The answer
        // is for what fails with the connection whole.
        request.response.persistentConnection = false;
        await _reply(
          request,
          stopped
              ? 409
              : stalled
              ? 408
              : 500,
          stopped
              ? kNoOfferBody
              : stalled
              ? 'stalled'
              : 'error',
        );
      } catch (_) {
        // The phone is gone; nothing left to tell it.
      }
    } finally {
      _halves--;
      open.writing.remove(known);
      open.deliveries.remove(delivery);
      if (!saved) {
        open
          ..inFlight -= 1
          ..bytes -= expected
          ..received -= arrived;
        open.rows.remove(row);
        if (rule == null) _emit(FileDropped(open.offer.id, row));
      }
      if (open.tellWhenStill && open.inFlight == 0) {
        open.tellWhenStill = false;
        _finished(open);
      }
      _heard(open);
    }
  }

  /// Answers an upload of a rule whose delivery is in the book: it was
  /// saved before, under [savedAs], and the answer did not arrive. It is
  /// answered as saved, with that name, and nothing is written: not a
  /// second file beside the first, and not anew when the user has
  /// deleted the first since. The body is read to its end and dropped.
  Future<void> _alreadySaved(
    HttpRequest request,
    _Open open,
    String savedAs,
  ) async {
    open
      ..already += 1
      ..draining += 1;
    _heard(open);
    try {
      await request.timeout(idleTimeout).drain<void>();
    } on Object {
      open.already -= 1;
      return;
    } finally {
      open.draining -= 1;
      _heard(open);
    }
    _log('a file of a rule was saved before: not written again');
    _arriving(open, always: true);
    request.response.headers.set(kSavedAsHeader, Uri.encodeComponent(savedAs));
    await _reply(request, 200, kSavedBody);
  }

  /// Whether each of [parts], from [root] down, is a folder or is not
  /// there yet: no link, and nothing else.
  static bool _plainFolders(Directory root, List<String> parts) {
    var path = root.path;
    for (final part in parts) {
      path = '$path/$part';
      switch (FileSystemEntity.typeSync(path, followLinks: false)) {
        case FileSystemEntityType.directory:
          continue;
        case FileSystemEntityType.notFound:
          return true;
        default:
          return false;
      }
    }
    return true;
  }

  /// `POST /check`: which of these files are here? Each is looked for
  /// where it would be saved, and nowhere else; the answer says of each
  /// only whether a file of that name is there and whether it has that
  /// size. Nothing is read, nothing is written, and nobody is asked: only
  /// a device with the key gets here.
  Future<void> _presence(
    HttpRequest request,
    Future<void> Function(int status, String reason) reject,
  ) async {
    final read = await _readJson(request, kMaxCheckBytes, reject);
    if (read == null) return;
    final asked = PresenceRequest.fromJson(read.json);
    if (asked == null) return reject(400, 'bad request');
    final folder = await _checkedFolder(request, asked.sync, asked.from);
    if (folder == null) return;
    final listings = <String, Set<String>?>{};
    var candidates = 0;
    final answers = <PresenceAnswer>[];
    for (final item in asked.items) {
      final at = locate(
        folder,
        item.name,
        item.folder,
        windowsNames: _windowsNames,
        listings: listings,
      );
      if (at.why != null) {
        answers.add(PresenceAnswer(item.index, Presence.unknown, why: at.why));
      } else if (!at.exists) {
        answers.add(PresenceAnswer(item.index, Presence.absent));
      } else if (at.size != item.bytes) {
        answers.add(PresenceAnswer(item.index, Presence.size));
      } else {
        candidates++;
        answers.add(
          PresenceAnswer(
            item.index,
            Presence.same,
            copyName: copyNameIn(at.dir!, at.name!),
          ),
        );
      }
    }
    // How many, never which.
    _log(
      'check: ${asked.items.length} files asked about, $candidates to compare',
    );
    await _replyJson(
      request,
      PresenceReply(_placeOf(folder), answers).toJson(),
    );
  }

  /// The folder a check looks in: the receiving folder, or, for a check
  /// of the rule [rule] of [from], the folder of that rule. `null` when
  /// the rule is not allowed: that was answered, and nothing is said of
  /// what is where.
  Future<Directory?> _checkedFolder(
    HttpRequest request,
    String? rule,
    Peer? from,
  ) async {
    if (rule == null || from == null) return _folder();
    _heardFrom(from, request);
    final (why, record) = _allowed(from.id, rule);
    if (why != null || record == null) {
      await _replyJson(request, SyncRefusal(why ?? SyncWhy.never).toJson());
      return null;
    }
    return _destinationOf(record);
  }

  /// `POST /check/same`: are these files the same as the sender's? Each
  /// is read here, whole, and its SHA-256 compared with the one the
  /// sender says; the answer is yes or no, never a digest. A file that is
  /// still being read after [checkHold] is answered "wait", and the
  /// sender asks again with the same request.
  Future<void> _same(
    HttpRequest request,
    Future<void> Function(int status, String reason) reject,
  ) async {
    final read = await _readJson(request, kMaxCheckBytes, reject);
    if (read == null) return;
    final asked = SameRequest.fromJson(read.json);
    if (asked == null) return reject(400, 'bad request');
    final folder = await _checkedFolder(request, asked.sync, asked.from);
    if (folder == null) return;
    final listings = <String, Set<String>?>{};
    final answers = <int, SameAnswer>{};
    final reading = <SameItem, (Located, HashJob)>{};
    SameAnswer compared(SameItem item, Located at, String digest) =>
        digest == item.sha256
        ? SameAnswer(
            item.index,
            Sameness.match,
            copyName: copyNameIn(at.dir!, at.name!),
          )
        : SameAnswer(item.index, Sameness.differs);
    for (final item in asked.items) {
      final i = item.index;
      final at = locate(
        folder,
        item.name,
        item.folder,
        windowsNames: _windowsNames,
        listings: listings,
      );
      if (at.why != null) {
        answers[i] = SameAnswer(i, Sameness.unknown, why: at.why);
      } else if (!at.exists) {
        answers[i] = SameAnswer(i, Sameness.absent);
      } else if (at.size != item.bytes) {
        answers[i] = SameAnswer(i, Sameness.differs);
      } else if (_hashes.known(at) case final digest?) {
        answers[i] = compared(item, at, digest);
      } else {
        final job = _hashes.want(at, asked.check);
        if (job == null) {
          answers[i] = SameAnswer(i, Sameness.unknown, why: CheckWhy.busy);
        } else {
          reading[item] = (at, job);
        }
      }
    }
    if (reading.isNotEmpty) {
      await Future.wait([for (final (_, job) in reading.values) job.whenOver])
          .timeout(checkHold, onTimeout: () => const []);
    }
    for (final MapEntry(key: item, value: (at, job)) in reading.entries) {
      final i = item.index;
      final digest = job.digest;
      answers[i] = !job.over
          ? SameAnswer(i, Sameness.wait)
          : digest == null
          ? SameAnswer(i, Sameness.unknown, why: job.why)
          : compared(item, at, digest);
    }
    await _replyJson(
      request,
      SameReply(_placeOf(folder), [
        for (final item in asked.items) answers[item.index]!,
      ]).toJson(),
    );
  }

  /// [files] as the sender listed them, each with its folder only when
  /// that could be a folder here (as an upload's is checked): one that
  /// could not is left out, and its file is listed by its name alone, as
  /// it would be saved.
  static List<OfferFile> _listed(List<OfferFile> files) {
    if (files.every((file) => file.folder == null)) return files;
    return List.unmodifiable([
      for (final file in files)
        file.folder == null ||
                safeFolderPath(file.folder!, deepest: kMaxFolderDepth) != null
            ? file
            : OfferFile(file.name, file.bytes, copy: file.copy),
    ]);
  }

  /// The folder [request] names for its file, as parts that can each be a
  /// folder here; `null` when it names none, or one that cannot be used
  /// (the file is then saved beside the others).
  List<String>? _folderOf(HttpRequest request) {
    final said = request.headers[kFolderHeader];
    if (said == null || said.length != 1) return null;
    final String raw;
    try {
      raw = Uri.decodeComponent(said.single);
    } on ArgumentError {
      return null;
    }
    final parts = safeFolderPath(raw, deepest: kMaxFolderDepth);
    if (parts == null) return null;
    return _windowsNames ? [for (final p in parts) windowsFileName(p)] : parts;
  }

  /// Says no to an upload that belongs to no accepted request: the request
  /// is over, was stopped here, or never was.
  ///
  /// A small upload is read and answered as any other. A big one is not
  /// read: Dart's server reads a request to its end before it answers one
  /// that nobody listened to, and the sender would push a whole film only
  /// to hear "no". Its connection is closed instead, after the answer for
  /// a sender that happens to listen; the sender then asks how the request
  /// stands.
  Future<void> _refuse(HttpRequest request, String where) async {
    _log('409 $kNoOfferBody: $where');
    if (request.contentLength > _readAnyway) {
      request.listen((_) {}, onError: (Object _) {}, cancelOnError: true);
      request.response.persistentConnection = false;
    }
    try {
      await _reply(request, 409, kNoOfferBody);
    } catch (_) {
      // The sender is gone; nothing left to tell it.
    }
  }

  /// An upload up to this size is read before it is refused.
  static const _readAnyway = 64 * 1024;

  /// Refuses an upload of the user's own device (the bearer was right) only
  /// once its body has come to its end, read and dropped: the sender, still
  /// sending, then hears the refusal and counts one failed file, and its
  /// send goes on with the next. Answered at once, the connection would be
  /// closed under the body still coming, and the sender would see a broken
  /// connection and stop the whole send. The body may take as long as an
  /// upload, with no more than [idleTimeout] between two pieces; the
  /// request it was sent for is kept meanwhile. When it stops for longer,
  /// or the sender goes, the connection is closed and nobody is told.
  Future<void> _refuseUpload(
    HttpRequest request,
    int status,
    String reason,
    Future<void> Function(int status, String reason) reject,
  ) async {
    request.response.persistentConnection = false;
    final open = _open;
    final keeps =
        open != null &&
        open.state == kStateAccepted &&
        request.headers.value(kOfferHeader) == open.offer.id;
    if (keeps) {
      open.draining++;
      _heard(open);
    }
    try {
      await request.timeout(idleTimeout).drain<void>();
    } on Object {
      return;
    } finally {
      if (keeps) {
        open.draining--;
        _heard(open);
      }
    }
    await reject(status, reason);
  }

  /// Takes a text into memory and hands it to the app; nothing is written.
  Future<void> _text(
    HttpRequest request,
    _Open open,
    String name,
    int expected,
    Future<void> Function(int status, String reason) reject,
  ) async {
    if (expected > kMaxTextBytes) {
      // The body will never be read: drop the connection.
      request.response.persistentConnection = false;
      return reject(413, 'too long');
    }
    open
      ..inFlight += 1
      ..bytes += expected;
    _heard(open);
    var taken = false;
    try {
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in request.timeout(idleTimeout)) {
        bytes.add(chunk);
      }
      if (bytes.length != expected) {
        await reject(400, 'size mismatch');
        return;
      }
      final String text;
      try {
        text = utf8.decode(bytes.takeBytes());
      } on FormatException {
        await reject(400, 'not text');
        return;
      }
      taken = true;
      open
        ..inFlight -= 1
        ..texts += 1;
      _log('text from ${open.offer.from.id} ($expected bytes)');
      _emit(TextReceived(open.offer.from, name, text));
      await _reply(request, 200, kSavedBody);
    } on TimeoutException {
      _log('408 stalled: ${request.method} ${request.uri.path}');
      try {
        request.response.persistentConnection = false;
        await _reply(request, 408, 'stalled');
      } catch (_) {
        // The sender is gone; nothing left to tell it.
      }
    } finally {
      if (!taken) {
        open
          ..inFlight -= 1
          ..bytes -= expected;
      }
      _heard(open);
    }
  }

  Future<void> _replyState(HttpRequest request, String state) =>
      _replyJson(request, {kStateKey: state});

  /// Every answer says who is answering.
  Future<void> _replyJson(HttpRequest request, Map<String, Object> body) =>
      _answer(
        request.response
          ..statusCode = 200
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({...body, kWhoKey: _me().toJson()})),
      );

  Future<void> _reply(HttpRequest request, int status, String body) => _answer(
    request.response
      ..statusCode = status
      ..write(body),
  );

  /// Sends [response]. An answer that is not out within [idleTimeout]
  /// closes its connection (the response's deadline), and is counted. Dart's
  /// server reads a body that nobody read to its end before it answers, and
  /// a body that never ends, or a side that never reads the answer, which
  /// only a stranger does, would hold the connection for good.
  Future<void> _answer(HttpResponse response) async {
    response.deadline = idleTimeout;
    final cut = Timer(idleTimeout, _tally.cut);
    try {
      await response.close();
    } finally {
      cut.cancel();
    }
  }
}
