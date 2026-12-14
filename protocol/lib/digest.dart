/// The SHA-256 of a file's contents, as both sides of the check for
/// duplicates work it out.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// The work was stopped before the file was read to its end.
class HashCancelled implements Exception {
  const HashCancelled();
}

/// The file's size or time of change was another after reading it than
/// before: what was read is no digest of anything.
class FileChanged implements Exception {
  const FileChanged();
}

/// Collects the one digest a chunked conversion gives.
class _One implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

/// The SHA-256 of [bytes], as 64 lowercase hex characters.
String sha256OfBytes(List<int> bytes) => '${sha256.convert(bytes)}';

/// A SHA-256 that is worked out while its bytes pass by, as when a file
/// is copied: [add] each piece, then [close] for the digest.
class RunningDigest {
  RunningDigest() {
    _sink = sha256.startChunkedConversion(_out);
  }

  final _out = _One();
  late final ByteConversionSink _sink;

  void add(List<int> piece) => _sink.add(piece);

  /// The digest of everything that was added, as 64 lowercase hex
  /// characters. Nothing can be added after it.
  String close() {
    _sink.close();
    return '${_out.value}';
  }
}

/// The SHA-256 of all of [file]'s bytes, as 64 lowercase hex characters.
///
/// The file is read piece by piece and never held in memory; between two
/// pieces everything else that waits gets its turn, so a long file keeps
/// nothing from being drawn or answered. [cancelled] is asked before
/// each piece: once it says yes, the reading stops with [HashCancelled].
/// [onProgress] hears how many bytes are read, after each piece.
///
/// Throws [FileChanged] when the file's size or time of change differs
/// after the reading from before it, and a [FileSystemException] when it
/// cannot be read.
Future<String> sha256OfFile(
  File file, {
  bool Function()? cancelled,
  void Function(int bytes)? onProgress,
}) async {
  final before = await file.stat();
  if (before.type == FileSystemEntityType.notFound) {
    throw FileSystemException('No such file', file.path);
  }
  final running = RunningDigest();
  var read = 0;
  await for (final piece in file.openRead()) {
    if (cancelled?.call() ?? false) throw const HashCancelled();
    running.add(piece);
    read += piece.length;
    onProgress?.call(read);
  }
  if (cancelled?.call() ?? false) throw const HashCancelled();
  final digest = running.close();
  final after = await file.stat();
  if (after.type == FileSystemEntityType.notFound ||
      after.size != before.size ||
      after.modified != before.modified ||
      read != before.size) {
    throw const FileChanged();
  }
  return digest;
}
