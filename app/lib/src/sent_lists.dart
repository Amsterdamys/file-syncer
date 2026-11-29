import 'dart:convert';
import 'dart:io';

import 'sent_list.dart';

/// The phone's Sync memory, one list per device it syncs to: `sent-<id>.txt`
/// in [dir]. What was synced to one device says nothing about another.
class SentLists {
  SentLists(this.dir);

  final Directory dir;
  final _loading = <String, Future<SentList>>{};

  /// The list of the device with [deviceId]; always the same instance for
  /// the same id.
  ///
  /// Before there were several devices the phone kept one list, `sent.txt`.
  /// The first device asked for takes it over, if no per-device list exists
  /// yet: that device is where those files went.
  Future<SentList> of(String deviceId) =>
      _loading[deviceId] ??= _load(deviceId);

  Future<SentList> _load(String deviceId) async {
    final file = File('${dir.path}/sent-${_fileKey(deviceId)}.txt');
    final old = File('${dir.path}/sent.txt');
    if (!await file.exists() && await old.exists() && !await _anyList()) {
      await old.rename(file.path);
    }
    return SentList.load(file);
  }

  Future<bool> _anyList() async {
    if (!await dir.exists()) return false;
    await for (final entity in dir.list(followLinks: false)) {
      final name = entity.uri.pathSegments.last;
      if (entity is File && name.startsWith('sent-') && name.endsWith('.txt')) {
        return true;
      }
    }
    return false;
  }

  /// An id made by this app is used as it is; anything else, which could
  /// only come from another program on the network, is spelled out in hex so
  /// it can't name a file outside [dir].
  static String _fileKey(String id) =>
      RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(id)
      ? id
      : 'x${utf8.encode(id).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
}
