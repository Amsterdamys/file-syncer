/// What a shared link opens: a small HTTP server that lives as long as the
/// link does, for somebody who has a browser and no File Syncer.
///
/// It has nothing to do with the `Receiver`, which is for the user's own
/// devices: it has its own port and its own key, gives files and takes
/// none. `package:screensync_protocol/link.dart` says what travels.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:screensync_protocol/protocol.dart';

/// One file that is shared, as it was when the link was made. A file that
/// is not like that any more is not given.
class LinkFile {
  const LinkFile({
    required this.path,
    required this.name,
    required this.bytes,
    required this.changed,
    this.source,
  });

  final String path;

  /// What the file is read from, where that is another thing than the
  /// file at [path]: a document of an Android phone, which the app reads
  /// only through the phone, and which has no path to be read by.
  final File? source;

  /// What it is read from.
  File get file => source ?? File(path);

  /// What the other person sees, and what their copy is called.
  final String name;
  final int bytes;
  final DateTime changed;
}

/// Why a link is over.
enum LinkEnd {
  /// Its user stopped it. Not told by the server: who stops it knows.
  stopped,

  /// Its time was up.
  expired,

  /// Wrong codes were given as often as they may be.
  tooManyTries,
}

/// What happens to a link. The files are told by their place in the list
/// and the browsers by a number, from 1 on: nothing here holds a name, the
/// code or a key.
sealed class LinkEvent {
  const LinkEvent();
}

/// Somebody gave the right code.
class LinkOpened extends LinkEvent {
  const LinkOpened(this.browser);
  final int browser;

  @override
  String toString() => 'LinkOpened($browser)';
}

/// Somebody gave a wrong code; [tries] are left.
class LinkWrongCode extends LinkEvent {
  const LinkWrongCode(this.tries);
  final int tries;

  @override
  String toString() => 'LinkWrongCode($tries)';
}

/// The first [sent] bytes of a file are on their way to a browser.
class LinkGiving extends LinkEvent {
  const LinkGiving(this.browser, this.file, this.sent);
  final int browser;
  final int file;
  final int sent;

  @override
  String toString() => 'LinkGiving($browser, $file, $sent)';
}

/// A browser has all of a file: its page said so.
class LinkGiven extends LinkEvent {
  const LinkGiven(this.browser, this.file);
  final int browser;
  final int file;

  @override
  String toString() => 'LinkGiven($browser, $file)';
}

/// A file broke off on its way to a browser, which did not come back.
class LinkBroken extends LinkEvent {
  const LinkBroken(this.browser, this.file);
  final int browser;
  final int file;

  @override
  String toString() => 'LinkBroken($browser, $file)';
}

/// A file that was asked for is not there any more as it was.
class LinkFileGone extends LinkEvent {
  const LinkFileGone(this.file);
  final int file;

  @override
  String toString() => 'LinkFileGone($file)';
}

/// The link is over by itself. What was on its way goes on, and is told
/// of, until it is through.
class LinkOver extends LinkEvent {
  const LinkOver(this.why);
  final LinkEnd why;

  @override
  String toString() => 'LinkOver(${why.name})';
}

/// The longest question that is read. The longest there is has about 150
/// bytes.
const _mostAsked = 4096;

/// The most that is read of one connection, which asks one thing: its
/// headers and its question. Dart's HTTP server takes a megabyte of
/// headers, and what it keeps of many short ones is fifty times as much.
const _mostHeard = 24 * 1024;

/// How many questions and browsers one link remembers: more than people
/// make, and few enough that nobody who has the link fills the memory.
const _mostSeen = 20000;
const _mostBrowsers = 64;

/// How often the server looks at the clock: a device that slept finds out
/// soon after that the hour is over.
const _often = Duration(seconds: 5);

class LinkServer {
  LinkServer._({
    required this._files,
    required this._secret,
    required String code,
    required String page,
    required this._policy,
    required this._from,
    required this._onEvent,
    required this._openFor,
    required this._tries,
    required this._now,
    required this._stall,
    required this._askTimeout,
    required this._comeBack,
    required this._progressEvery,
    required this._maxConnections,
  }) : _code = utf8.encode(code),
       _page = utf8.encode(page),
       _until = _now().add(_openFor);

  /// Serves [files] on [port], or on any free one when it is taken, to
  /// whoever has the link of [secret] and the [code].
  ///
  /// [page] is the document that the link opens, and [policy] its content
  /// security policy; [from] is what this device is called there.
  ///
  /// The link is over after [openFor], at the [tries]th wrong code, and at
  /// [close]. [now] is the clock: the hour is over when either it or the
  /// time that this has run says so.
  ///
  /// Everything has its limit, so that nobody holds a place for nothing: a
  /// question and its answer [askTimeout], a reader that takes nothing
  /// [stall]. A download that breaks off is told as broken only when its
  /// browser did not come back for it within [comeBack].
  static Future<LinkServer> start({
    required List<LinkFile> files,
    required LinkSecret secret,
    required String code,
    required String page,
    required String policy,
    required String from,
    void Function(LinkEvent event)? onEvent,
    int port = kLinkPort,
    Duration openFor = kLinkOpenFor,
    int tries = kLinkTries,
    DateTime Function() now = DateTime.now,
    Duration stall = const Duration(seconds: 60),
    Duration askTimeout = const Duration(seconds: 15),
    Duration comeBack = const Duration(seconds: 45),
    Duration progressEvery = const Duration(milliseconds: 250),
    int maxConnections = 32,
  }) async {
    final server = LinkServer._(
      files: List.unmodifiable(files),
      secret: secret,
      code: code,
      page: page,
      policy: policy,
      from: from,
      onEvent: onEvent,
      openFor: openFor,
      tries: tries,
      now: now,
      stall: stall,
      askTimeout: askTimeout,
      comeBack: comeBack,
      progressEvery: progressEvery,
      maxConnections: maxConnections,
    );
    await server._listen(port);
    server._tick();
    return server;
  }

  final List<LinkFile> _files;
  final LinkSecret _secret;
  final List<int> _code;
  final List<int> _page;
  final String _policy;
  final String _from;
  final void Function(LinkEvent event)? _onEvent;
  final Duration _openFor;
  final int _tries;
  final DateTime Function() _now;
  final Duration _stall;
  final Duration _askTimeout;
  final Duration _comeBack;
  final Duration _progressEvery;
  final int _maxConnections;

  final DateTime _until;
  final _running = Stopwatch()..start();
  final _random = Random.secure();

  late ServerSocket _socket;
  late HttpServer _http;
  int _port = 0;
  Timer? _clock;
  Timer? _last;

  LinkEnd? _over;
  bool _shut = false;
  int _wrong = 0;
  int _opened = 0;

  /// The nonces of the questions that were answered: none is taken twice,
  /// so one that somebody recorded on the network is worth nothing.
  final _seen = <String>{};

  /// Who gave the right code, by the pass they got.
  final _browsers = <String, _Browser>{};

  /// The files that are going out, and those that are about to.
  final _streams = <_Stream>{};

  int get port => _port;

  /// How many connections are open now.
  int get connections => _http.connectionsInfo().total + _streams.length;

  Future<void> _listen(int port) async {
    ServerSocket socket;
    try {
      socket = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    } on SocketException {
      if (port == 0) rethrow;
      socket = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    }
    _socket = socket;
    _port = socket.port;
    final http = _http =
        HttpServer.listenOn(_Door(socket, () => connections >= _maxConnections))
          ..idleTimeout = _askTimeout
          ..serverHeader = null;
    http.defaultResponseHeaders
      ..clear()
      ..set(HttpHeaders.cacheControlHeader, 'no-store')
      ..set('referrer-policy', 'no-referrer')
      ..set('x-content-type-options', 'nosniff')
      ..set('x-frame-options', 'DENY');
    http.listen(
      (request) => unawaited(_handle(request)),
      // Failing to accept a connection (no file descriptors left): the next
      // one may go.
      onError: (Object _) {},
      cancelOnError: false,
    );
  }

  /// Listens again, on the same port when it is free, if nothing answers
  /// there any more: an iPhone takes an app's sockets away while it is not
  /// on the screen. What the link knows stays: its wrong codes, its passes,
  /// its time. Nothing when it answers.
  Future<void> wake() async {
    if (_shut || _settle() != null || await _answers()) return;
    await _http.close(force: true);
    await _socket.close();
    if (!_shut) await _listen(_port);
  }

  Future<bool> _answers() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final request = await client.get('127.0.0.1', _port, '/');
      final response = await request.close().timeout(
        const Duration(seconds: 2),
      );
      return response.statusCode == HttpStatus.ok;
    } on Exception {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  /// For tests: the system takes the listening socket away.
  Future<void> loseListener() => _socket.close();

  /// Stops at once, and cuts what is on its way.
  Future<void> close() async {
    for (final stream in _streams.toList()) {
      stream.stop();
    }
    await _close(force: true);
  }

  Future<void> _close({required bool force}) async {
    final again = _shut;
    _shut = true;
    _clock?.cancel();
    _last?.cancel();
    for (final browser in _browsers.values) {
      for (final download in browser.downloads.values) {
        download.wait?.cancel();
      }
    }
    // Not forced, a connection that has its answer coming still gets it.
    await _http.close(force: force);
    if (!again) await _socket.close();
  }

  void _tell(LinkEvent event) {
    if (!_shut) _onEvent?.call(event);
  }

  /// How long the link still works, by the clock and by the time it has
  /// run, whichever says less: the one goes on while a device sleeps, the
  /// other does not mind a clock that is set.
  Duration get _left {
    final byClock = _until.difference(_now());
    final byRunning = _openFor - _running.elapsed;
    return byClock < byRunning ? byClock : byRunning;
  }

  void _tick() {
    _clock?.cancel();
    if (_settle() != null || _shut) return;
    final left = _left;
    _clock = Timer(left < _often ? left : _often, _tick);
  }

  /// Ends the link when its time is up; why it is over, or `null`.
  LinkEnd? _settle() {
    if (_over == null && _left <= Duration.zero) _end(LinkEnd.expired);
    return _over;
  }

  /// The link is over: nothing new begins. What is on its way may go to
  /// its end, but not for longer than the link itself was open.
  void _end(LinkEnd why) {
    if (_over != null || _shut) return;
    _tell(LinkOver(why));
    _over = why;
    _last = Timer(_openFor, _giveUp);
    _closeWhenDone();
  }

  /// The time of what was on its way is up too. Whoever follows it hears
  /// that it broke off: nothing is told after the close.
  void _giveUp() {
    for (final browser in _browsers.values) {
      for (final download in browser.downloads.values) {
        if (!download.going) continue;
        _tell(LinkBroken(browser.number, download.file));
      }
    }
    unawaited(close());
  }

  void _closeWhenDone() {
    if (_over == null || _shut) return;
    final going = _browsers.values.any(
      (browser) => browser.downloads.values.any((d) => d.going),
    );
    if (!going) unawaited(_close(force: false));
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response
      ..persistentConnection = false
      // Ends the connection, whatever it waits for by then. A file takes
      // its connection out of this.
      ..deadline = _askTimeout;
    try {
      // What could not be read at all comes with its answer.
      if (response.statusCode == HttpStatus.badRequest) {
        return await _refuse(request, HttpStatus.badRequest);
      }
      final path = request.uri.path;
      switch (request.method) {
        case 'GET' || 'HEAD' when path == '/':
          response
            ..headers.contentType = ContentType.html
            ..headers.set('content-security-policy', _policy)
            ..contentLength = _page.length
            ..add(_page);
          return await response.close();
        case 'POST' when path == '/$kLinkOpenSegment':
          return await _question(request, kLinkOpenSegment, _open);
        case 'POST' when path == '/$kLinkFileSegment':
          return await _question(request, kLinkFileSegment, _give);
        case 'POST' when path == '/$kLinkGotSegment':
          return await _question(request, kLinkGotSegment, _got);
        default:
          return await _refuse(request, HttpStatus.notFound);
      }
    } catch (_) {
      // The other side left or stood still: its connection is gone, or the
      // deadline ends it. Nothing is written down of it.
    }
  }

  Future<void> _refuse(HttpRequest request, int status) async {
    request.response
      ..statusCode = status
      ..contentLength = 0;
    await request.response.close();
  }

  /// Reads the question that came with [request] to the path [segment] and
  /// hands it to [answer], when somebody with the link asked it, meant it
  /// for that path, and it was not asked before. Anything else is refused
  /// and counts for nothing: whoever does not have the link cannot use up
  /// the tries.
  Future<void> _question(
    HttpRequest request,
    String segment,
    Future<void> Function(HttpRequest request, LinkQuestion question) answer,
  ) async {
    if (request.contentLength > _mostAsked) {
      return _refuse(request, HttpStatus.requestEntityTooLarge);
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in request) {
      bytes.add(chunk);
      if (bytes.length > _mostAsked) {
        return _refuse(request, HttpStatus.requestEntityTooLarge);
      }
    }
    final question = _secret.open(segment, bytes.toBytes());
    if (question == null) return _refuse(request, HttpStatus.badRequest);
    if (_seen.length >= _mostSeen) {
      return _refuse(request, HttpStatus.tooManyRequests);
    }
    if (!_seen.add(base64.encode(question.nonce))) {
      return _refuse(request, HttpStatus.badRequest);
    }
    await answer(request, question);
  }

  /// `POST /open`: the code.
  Future<void> _open(HttpRequest request, LinkQuestion question) async {
    if (_settle() != null) return _refuse(request, HttpStatus.gone);
    final given = question.words[kLinkCodeKey];
    final digits = given is String ? given.replaceAll(RegExp(r'\s'), '') : '';
    if (!sameBytes(utf8.encode(digits), _code)) {
      _wrong++;
      final left = _tries - _wrong;
      _tell(LinkWrongCode(left));
      // Over before the answer goes out: no other one slips in meanwhile.
      if (left <= 0) _end(LinkEnd.tooManyTries);
      return _answer(request, question, {
        kLinkOkKey: false,
        kLinkTriesKey: left,
      });
    }
    if (_browsers.length >= _mostBrowsers) {
      final idle = _browsers.entries
          .where((entry) => !entry.value.downloads.values.any((d) => d.going))
          .firstOrNull;
      if (idle == null) {
        return _refuse(request, HttpStatus.serviceUnavailable);
      }
      _browsers.remove(idle.key);
    }
    final browser = _Browser(++_opened, _bytes(kSealKey));
    final pass = base64Url.encode(browser.pass).replaceAll('=', '');
    _browsers[pass] = browser;
    _tell(LinkOpened(browser.number));
    return _answer(request, question, {
      kLinkOkKey: true,
      kLinkPassKey: pass,
      kFromKey: _from,
      kFilesKey: [
        for (final file in _files) {kNameKey: file.name, kBytesKey: file.bytes},
      ],
      kLinkSecondsKey: _left.inSeconds,
    });
  }

  Uint8List _bytes(int count) => Uint8List.fromList([
    for (var i = 0; i < count; i++) _random.nextInt(256),
  ]);

  Future<void> _answer(
    HttpRequest request,
    LinkQuestion question,
    Map<String, Object?> words,
  ) async {
    final sealed = question.answer(words, random: _random);
    request.response
      ..headers.contentType = ContentType.binary
      ..contentLength = sealed.length
      ..add(sealed);
    await request.response.close();
  }

  /// `POST /got`: a page has all of a file.
  Future<void> _got(HttpRequest request, LinkQuestion question) async {
    final words = question.words;
    final browser = _browsers[words[kLinkPassKey]];
    if (browser == null) return _refuse(request, HttpStatus.forbidden);
    final file = words[kLinkFileKey];
    final download = browser.downloads[file];
    if (download == null || !download.allOut) {
      return _refuse(request, HttpStatus.badRequest);
    }
    download.wait?.cancel();
    download.wait = null;
    if (!download.given) {
      download.given = true;
      _tell(LinkGiven(browser.number, download.file));
    }
    await _refuse(request, HttpStatus.noContent);
    _closeWhenDone();
  }

  /// `POST /file`: a file, from one of its pieces on.
  Future<void> _give(HttpRequest request, LinkQuestion question) async {
    final words = question.words;
    final browser = _browsers[words[kLinkPassKey]];
    if (browser == null) return _refuse(request, HttpStatus.forbidden);
    final place = words[kLinkFileKey];
    if (place is! int || place < 0 || place >= _files.length) {
      return _refuse(request, HttpStatus.badRequest);
    }
    final file = _files[place];
    final piece = words[kLinkPieceKey];
    if (piece is! int || piece < 0 || piece >= linkPieces(file.bytes)) {
      return _refuse(request, HttpStatus.badRequest);
    }
    // Once the link is over, only what had begun goes on.
    final begun = browser.downloads[place];
    if (_settle() != null && !(begun?.going ?? false)) {
      return _refuse(request, HttpStatus.gone);
    }
    final download = browser.downloads[place] ??= _Download(place);
    // The same browser asks for it again: what still hangs is over.
    download.stream?.stop();
    download.wait?.cancel();
    download
      ..wait = null
      ..allOut = false
      ..given = false;
    final stream = download.stream = _Stream();
    _streams.add(stream);
    var gone = false;
    try {
      gone = !await _send(request, browser, download, stream, piece);
    } on Exception {
      // It broke off. Whether for good, the next while will tell.
    } on StateError {
      // The same: written to when it was closed already.
    } finally {
      stream.stop();
      _streams.remove(stream);
      if (identical(download.stream, stream)) {
        download.stream = null;
        if (gone) {
          _tell(LinkFileGone(place));
        } else if (!download.given && !_shut) {
          download.wait = Timer(_comeBack, () {
            download.wait = null;
            _tell(LinkBroken(browser.number, place));
            _closeWhenDone();
          });
        }
        _closeWhenDone();
      }
    }
  }

  /// Sends the file of [download] from [piece] on. `false` when it is not
  /// there any more as it was: then nothing was sent of it, or it broke
  /// off before its last piece, without which no page takes it for whole.
  Future<bool> _send(
    HttpRequest request,
    _Browser browser,
    _Download download,
    _Stream stream,
    int piece,
  ) async {
    final file = _files[download.file];
    final RandomAccessFile reader;
    try {
      if (!await _isAsItWas(file)) throw const FileSystemException();
      reader = await file.file.open();
    } on FileSystemException {
      await _refuse(request, HttpStatus.conflict);
      return false;
    }
    try {
      if (piece > 0) await reader.setPosition(piece * kLinkPiece);
      if (stream.stopped) return true;
      final response = request.response
        ..headers.contentType = ContentType.binary
        ..contentLength = linkStreamLength(file.bytes, from: piece);
      final socket = stream.socket = await response.detachSocket();
      // How the connection ends is seen below, where it is waited for.
      socket.done.ignore();
      socket.listen(
        (_) {},
        onError: (Object _) => stream.stop(),
        onDone: stream.stop,
        cancelOnError: true,
      );
      if (stream.stopped) return true;

      final salt = _bytes(kLinkSalt);
      final sealer = PieceSealer(
        browser.pass,
        salt,
        purpose: linkFilePurpose(download.file),
      );
      final pieces = linkPieces(file.bytes);
      // One buffer for all pieces: what was flushed is the system's.
      final buffer = Uint8List(kLinkPiece + kSealTag);
      final since = Stopwatch()..start();
      _tell(LinkGiving(browser.number, download.file, piece * kLinkPiece));
      socket.add(salt);
      for (var n = piece; n < pieces; n++) {
        final last = n == pieces - 1;
        final length = last ? file.bytes - n * kLinkPiece : kLinkPiece;
        var read = 0;
        while (read < length) {
          final more = await reader.readInto(buffer, read, length);
          if (more == 0) return false;
          read += more;
        }
        if (last && !await _isAsItWas(file)) return false;
        sealer.seal(n, buffer, length, last: last);
        if (stream.stopped) return true;
        // The page may say that it has all before this knows that it went.
        if (last) download.allOut = true;
        socket.add(Uint8List.sublistView(buffer, 0, length + kSealTag));
        await Future.any([socket.flush(), stream.end]).timeout(_stall);
        if (download.given) break;
        if (stream.stopped) return true;
        if (last || since.elapsed >= _progressEvery) {
          since.reset();
          _tell(
            LinkGiving(browser.number, download.file, n * kLinkPiece + length),
          );
        }
      }
      // All is the system's to send. It is closed from this side, and the
      // other side does it when it has read it all.
      unawaited(socket.close().then((_) {}, onError: (Object _) {}));
      await stream.end.timeout(_stall);
      return true;
    } finally {
      await reader.close();
    }
  }

  static Future<bool> _isAsItWas(LinkFile file) async {
    final now = await file.file.stat();
    return now.type == FileSystemEntityType.file &&
        now.size == file.bytes &&
        now.modified == file.changed;
  }
}

/// Somebody who gave the right code: a page that is open in a browser.
class _Browser {
  _Browser(this.number, this.pass);

  final int number;

  /// The key its files are sealed with.
  final Uint8List pass;

  /// What it has asked for, by the place in the list.
  final downloads = <Object?, _Download>{};
}

/// One file on its way to one browser, with all its breaks.
class _Download {
  _Download(this.file);

  final int file;

  /// The connection it goes over now, and the time that is left for the
  /// browser to come back after one that broke.
  _Stream? stream;
  Timer? wait;

  /// Whether its last piece was sent, and whether the page said it has it.
  bool allOut = false;
  bool given = false;

  bool get going => stream != null || wait != null;
}

/// One connection a file goes out over.
class _Stream {
  Socket? socket;
  final _end = Completer<void>();

  /// Completes when it is over, whoever ended it.
  Future<void> get end => _end.future;
  bool get stopped => _end.isCompleted;

  void stop() {
    if (!_end.isCompleted) _end.complete();
    socket?.destroy();
  }
}

/// A listening socket that closes at once what comes while it is [_full],
/// and lets nobody send without an end ([_Visitor]).
class _Door extends Stream<Socket> implements ServerSocket {
  _Door(this._socket, this._full);

  final ServerSocket _socket;
  final bool Function() _full;

  @override
  StreamSubscription<Socket> listen(
    void Function(Socket event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => _socket
      .where((socket) {
        if (!_full()) return true;
        socket.destroy();
        return false;
      })
      .map<Socket>(_Visitor.new)
      .listen(
        onData,
        onError: onError,
        onDone: onDone,
        cancelOnError: cancelOnError,
      );

  @override
  int get port => _socket.port;

  @override
  InternetAddress get address => _socket.address;

  @override
  Future<ServerSocket> close() => _socket.close();
}

/// The connection of somebody who came: [_socket] itself, but for two
/// things. It is cut once more than [_mostHeard] came from it. And where
/// it was reset before anybody listened to it, it says that an option
/// could not be set, and ends, where [_socket] would throw: Dart's HTTP
/// server, which sets one first of all, then lets go of it without
/// closing it, and each one costs a descriptor for good.
class _Visitor extends Stream<Uint8List> implements Socket {
  _Visitor(this._socket);

  final Socket _socket;
  int _heard = 0;

  @override
  StreamSubscription<Uint8List> listen(
    void Function(Uint8List event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => _socket
      .where((chunk) {
        _heard += chunk.length;
        if (_heard <= _mostHeard) return true;
        _socket.destroy();
        return false;
      })
      .listen(
        onData,
        onError: onError,
        onDone: onDone,
        cancelOnError: cancelOnError,
      );

  @override
  bool setOption(SocketOption option, bool enabled) {
    try {
      return _socket.setOption(option, enabled);
    } on Object {
      _socket.destroy();
      return false;
    }
  }

  @override
  Uint8List getRawOption(RawSocketOption option) =>
      _socket.getRawOption(option);

  @override
  void setRawOption(RawSocketOption option) => _socket.setRawOption(option);

  @override
  void destroy() => _socket.destroy();

  @override
  int get port => _socket.port;

  @override
  int get remotePort => _socket.remotePort;

  @override
  InternetAddress get address => _socket.address;

  @override
  InternetAddress get remoteAddress => _socket.remoteAddress;

  @override
  Encoding get encoding => _socket.encoding;

  @override
  set encoding(Encoding value) => _socket.encoding = value;

  @override
  void add(List<int> data) => _socket.add(data);

  @override
  void write(Object? object) => _socket.write(object);

  @override
  void writeAll(Iterable<dynamic> objects, [String separator = '']) =>
      _socket.writeAll(objects, separator);

  @override
  void writeln([Object? object = '']) => _socket.writeln(object);

  @override
  void writeCharCode(int charCode) => _socket.writeCharCode(charCode);

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _socket.addError(error, stackTrace);

  @override
  Future<dynamic> addStream(Stream<List<int>> stream) =>
      _socket.addStream(stream);

  @override
  Future<dynamic> flush() => _socket.flush();

  @override
  Future<dynamic> close() => _socket.close();

  @override
  Future<dynamic> get done => _socket.done;
}
