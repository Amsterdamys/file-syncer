/// A file of the phone that the app cannot read by its path: Android
/// reads it for the app, with the leave the user gave when they chose it
/// or the folder it lies in. To everything that sends it, checks it or
/// shares it by a link, it is a file like any other.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// How many bytes of such a file the phone is asked for at a time.
const int kDocumentPiece = 256 * 1024;

/// Such a file. Nothing can be written to it, and deleting it deletes
/// nothing: it is the user's own, where they keep it.
///
/// The phone's own part answers `docStat`, `docOpen`, `docRead` and
/// `docClose` on the channel it is made with. What the phone refuses
/// comes out as a [FileSystemException], as from a file that cannot be
/// read.
class ContentFile implements File {
  /// A document the user picked, at [address] (a `content://…` address
  /// the app has leave to read). Its [bytes] and the day it was last
  /// [modified] are what its chooser said, and are never asked again; a
  /// document whose day nobody knows has the day it was picked. [path]
  /// is what it is called by here: it ends in the document's name and
  /// names no other document.
  ContentFile.document(
    this._channel, {
    required String this.address,
    required this.path,
    required int this._bytes,
    DateTime? modified,
  }) : _modified = modified ?? DateTime.now();

  /// The file at [path], which lies in a folder the user gave the app
  /// leave for. Without [bytes] it is asked about each time, as it is
  /// then (a file of an auto-sync rule's folder, which may change). With
  /// them it is what the phone listed in that folder, its size and the
  /// day it was last [modified], and is not asked again (a file of a
  /// folder that was picked to be sent).
  ContentFile.at(this._channel, this.path, {int? bytes, DateTime? modified})
    : address = null,
      _bytes = bytes,
      _modified = bytes == null ? null : (modified ?? DateTime.now());

  final MethodChannel _channel;

  @override
  final String path;

  /// The address the document is read at; `null` for a file that is
  /// found by its [path].
  final String? address;

  final int? _bytes;
  final DateTime? _modified;

  /// How the phone's own part is told which file is meant.
  Map<String, Object?> get _which =>
      address == null ? {'path': path} : {'uri': address};

  Future<T?> _ask<T>(String method, Map<String, Object?> arguments) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (e) {
      throw FileSystemException('The phone did not read it (${e.code})', path);
    } on MissingPluginException {
      throw FileSystemException('This phone reads no documents', path);
    }
  }

  @override
  Future<FileStat> stat() async {
    final bytes = _bytes;
    if (bytes != null) return _DocumentStat(bytes, _modified!);
    final said = await _ask<Map<Object?, Object?>>('docStat', _which);
    final size = said?['bytes'];
    if (size is! int) return _DocumentStat.gone();
    final at = said?['modified'];
    return _DocumentStat(
      size,
      DateTime.fromMillisecondsSinceEpoch(at is int ? at : 0),
    );
  }

  /// Only of a document that was picked: a file found by its path is
  /// known only by asking the phone ([stat]).
  @override
  FileStat statSync() {
    final bytes = _bytes;
    if (bytes == null) {
      throw FileSystemException('Not known without asking the phone', path);
    }
    return _DocumentStat(bytes, _modified!);
  }

  @override
  Future<int> length() async => _sizeOf(await stat());

  @override
  int lengthSync() => _sizeOf(statSync());

  int _sizeOf(FileStat stat) {
    if (stat.type == FileSystemEntityType.notFound) {
      throw FileSystemException('No such file', path);
    }
    return stat.size;
  }

  @override
  Future<DateTime> lastModified() async => _dayOf(await stat());

  @override
  DateTime lastModifiedSync() => _dayOf(statSync());

  DateTime _dayOf(FileStat stat) {
    if (stat.type == FileSystemEntityType.notFound) {
      throw FileSystemException('No such file', path);
    }
    return stat.modified;
  }

  @override
  Future<bool> exists() async =>
      (await stat()).type != FileSystemEntityType.notFound;

  @override
  bool existsSync() => statSync().type != FileSystemEntityType.notFound;

  @override
  Stream<List<int>> openRead([int? start, int? end]) async* {
    final from = start ?? 0;
    var left = end == null ? null : end - from;
    if (left != null && left <= 0) return;
    final id = await _ask<int>('docOpen', {..._which, 'from': from});
    if (id == null) throw FileSystemException('The phone opened nothing', path);
    try {
      while (left == null || left > 0) {
        final most = left == null || left > kDocumentPiece
            ? kDocumentPiece
            : left;
        final piece = await _ask<Uint8List>('docRead', {
          'id': id,
          'most': most,
        });
        if (piece == null || piece.isEmpty) break;
        yield piece;
        if (left != null) left -= piece.length;
      }
    } finally {
      await _close(id);
    }
  }

  /// Lets the phone let go of the reading [id], however it ended.
  Future<void> _close(int id) async {
    try {
      await _channel.invokeMethod<void>('docClose', {'id': id});
    } on Object {
      // The phone lets go of it when the app ends.
    }
  }

  /// For reading only, from wherever its place is set.
  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async {
    if (mode != FileMode.read) {
      throw UnsupportedError('A document of the phone is only read');
    }
    return _DocumentReader(this);
  }

  /// Says nothing about whether it can be read: the phone is asked when
  /// the reading begins.
  @override
  RandomAccessFile openSync({FileMode mode = FileMode.read}) {
    if (mode != FileMode.read) {
      throw UnsupportedError('A document of the phone is only read');
    }
    return _DocumentReader(this);
  }

  /// Deletes nothing: it is not a copy, it is the user's own. The app
  /// "deletes" what it needs no more: the phone is told that it is done
  /// with a document, and lets go of the leave it kept for it.
  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    await _letGo();
    return this;
  }

  @override
  void deleteSync({bool recursive = false}) => unawaited(_letGo());

  Future<void> _letGo() async {
    final address = this.address;
    if (address == null) return;
    try {
      await _channel.invokeMethod<void>('docLetGo', {'uri': address});
    } on Object {
      // The leave ends when the phone restarts.
    }
  }

  @override
  File get absolute => this;

  @override
  bool get isAbsolute => true;

  @override
  Uri get uri => Uri.file(path);

  @override
  Directory get parent => File(path).parent;

  @override
  String toString() => "ContentFile: '$path'";

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError(
    'A document of the phone cannot do this: ${invocation.memberName}',
  );
}

/// What [ContentFile] says of itself.
class _DocumentStat implements FileStat {
  _DocumentStat(this.size, this.modified) : type = FileSystemEntityType.file;

  _DocumentStat.gone()
    : size = -1,
      modified = DateTime.fromMillisecondsSinceEpoch(0),
      type = FileSystemEntityType.notFound;

  @override
  final int size;

  @override
  final DateTime modified;

  @override
  final FileSystemEntityType type;

  @override
  DateTime get changed => modified;

  @override
  DateTime get accessed => modified;

  /// Read by its owner, and no more is known.
  @override
  int get mode => 256;

  @override
  String modeString() => 'r--------';
}

/// A [ContentFile] that is open: read forward from the place it stands
/// at. The phone is asked to open it at the first reading; setting
/// another place lets go of that and opens it anew there.
class _DocumentReader implements RandomAccessFile {
  _DocumentReader(this._file);

  final ContentFile _file;
  int _position = 0;
  int? _id;

  @override
  String get path => _file.path;

  Future<int> _opened() async {
    final open = _id;
    if (open != null) return open;
    final id = await _file._ask<int>('docOpen', {
      ..._file._which,
      'from': _position,
    });
    if (id == null) {
      throw FileSystemException('The phone opened nothing', _file.path);
    }
    return _id = id;
  }

  Future<void> _letGo() async {
    final id = _id;
    _id = null;
    if (id != null) await _file._close(id);
  }

  @override
  Future<RandomAccessFile> setPosition(int position) async {
    if (position != _position) {
      await _letGo();
      _position = position;
    }
    return this;
  }

  @override
  Future<int> position() async => _position;

  @override
  Future<int> length() => _file.length();

  @override
  Future<int> readInto(List<int> buffer, [int start = 0, int? end]) async {
    final want = (end ?? buffer.length) - start;
    if (want <= 0) return 0;
    final piece = await _file._ask<Uint8List>('docRead', {
      'id': await _opened(),
      'most': want > kDocumentPiece ? kDocumentPiece : want,
    });
    if (piece == null || piece.isEmpty) return 0;
    buffer.setRange(start, start + piece.length, piece);
    _position += piece.length;
    return piece.length;
  }

  @override
  Future<Uint8List> read(int count) async {
    final buffer = Uint8List(count);
    var read = 0;
    while (read < count) {
      final more = await readInto(buffer, read, count);
      if (more == 0) break;
      read += more;
    }
    return read == count ? buffer : Uint8List.sublistView(buffer, 0, read);
  }

  @override
  Future<void> close() => _letGo();

  @override
  void closeSync() => unawaited(_letGo());

  @override
  String toString() => "ContentFile reader: '${_file.path}'";

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnsupportedError(
    'A document of the phone cannot do this: ${invocation.memberName}',
  );
}
