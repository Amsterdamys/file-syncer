import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'update_info.dart';

/// The file that names the newest version is a few hundred bytes; one
/// longer than this is not it.
const int kUpdateInfoMaxBytes = 64 * 1024;

/// Takes the one sum a hashing gives.
class _Sum implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

/// The place where the versions are published: says which is the newest
/// and fetches its file.
///
/// It is the one part of the app that talks to the internet. Whatever
/// goes wrong there (no internet, no answer, a file that is not the
/// owner's) comes out as `null` and nothing else: the app then goes on as
/// if it had not asked.
class UpdateSource {
  UpdateSource({
    this.from = kUpdateFrom,
    this.key = kUpdateKey,
    this.timeout = const Duration(seconds: 20),
    this.idle = const Duration(seconds: 30),
  });

  /// The releases, e.g. `https://github.com/…/releases/`.
  final String from;

  /// The public half of the key the published file must be signed with.
  final String key;

  /// How long connecting, and each of the two small files, may take.
  final Duration timeout;

  /// How long a download may stand still before it is given up.
  final Duration idle;

  /// The page of the newest version, for a person.
  Uri get page => pageAddress(from);

  HttpClient _client() => HttpClient()..connectionTimeout = timeout;

  /// The newest version published, or `null` when that can't be told. A
  /// file is believed only when its signature fits [key].
  Future<UpdateInfo?> latest() async {
    final client = _client();
    try {
      final bytes = await _small(
        client,
        infoAddress(from),
        kUpdateInfoMaxBytes,
      ).timeout(timeout);
      if (bytes == null) return null;
      final signature = await _small(
        client,
        signatureAddress(from),
        1024,
      ).timeout(timeout);
      if (signature == null) return null;
      final signed = await signedBy(
        bytes,
        utf8.decode(signature, allowMalformed: true),
        key,
      );
      return signed ? UpdateInfo.parse(bytes) : null;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// What is at [address], when it is there and no longer than [most].
  Future<List<int>?> _small(HttpClient client, Uri address, int most) async {
    final response = await (await client.getUrl(address)).close();
    if (response.statusCode != HttpStatus.ok) return null;
    final bytes = <int>[];
    await for (final chunk in response) {
      bytes.addAll(chunk);
      if (bytes.length > most) return null;
    }
    return bytes;
  }

  /// Fetches [file] of the version [info] into [dir] and gives it back,
  /// or `null` when it did not come exactly as it was signed: with the
  /// size and the SHA-256 that [file] names. Nothing is left behind then.
  ///
  /// [progress] hears how many bytes are there; when [stopped] says so,
  /// the download is dropped.
  Future<File?> download(
    UpdateInfo info,
    UpdateFile file,
    Directory dir, {
    void Function(int received)? progress,
    bool Function()? stopped,
  }) async {
    final part = File('${dir.path}/${file.name}.part');
    final client = _client();
    RandomAccessFile? out;
    try {
      await dir.create(recursive: true);
      final request = await client
          .getUrl(fileAddress(from, info.version, file.name))
          .timeout(timeout);
      final response = await request.close().timeout(timeout);
      if (response.statusCode != HttpStatus.ok) return null;
      final announced = response.contentLength;
      if (announced >= 0 && announced != file.bytes) return null;
      out = await part.open(mode: FileMode.write);
      final sum = _Sum();
      final hasher = sha256.startChunkedConversion(sum);
      var received = 0;
      await for (final chunk in response.timeout(idle)) {
        if (stopped?.call() ?? false) return null;
        received += chunk.length;
        if (received > file.bytes) return null;
        hasher.add(chunk);
        await out.writeFrom(chunk);
        progress?.call(received);
      }
      hasher.close();
      await out.close();
      out = null;
      if (received != file.bytes || '${sum.value}' != file.sha256) return null;
      return await part.rename('${dir.path}/${file.name}');
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
      try {
        await out?.close();
      } catch (_) {
        // It is deleted next.
      }
      try {
        if (await part.exists()) await part.delete();
      } catch (_) {
        // Left for the next start to clear away.
      }
    }
  }
}
