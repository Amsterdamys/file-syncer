import 'dart:async';
import 'dart:io';

import 'package:screensync/src/peer_client.dart';
import 'package:screensync_protocol/protocol.dart';

/// Another device as the check sees it: what lies in its receiving
/// folder, by path, and how it answers.
class FakeDevice {
  FakeDevice(this.id, this.name, [Map<String, List<int>>? files])
    : files = files ?? {};

  final String id;
  final String name;
  final Map<String, List<int>> files;
  Uri get base => Uri.parse('https://$id.test:8765');

  /// It knows no check ("404"), or does not answer at all.
  bool old = false;
  bool away = false;

  /// From which request on it stops answering; never when `null`.
  int? silentFrom;
  String place = 'place-1';

  /// How many times a comparison answers "wait" first.
  int waits = 0;

  /// Paths it cannot tell about, with why.
  final unknown = <String, CheckWhy>{};

  final presenceCalls = <List<CheckItem>>[];
  final sameCalls = <List<SameItem>>[];
  final ended = <String>[];
  int requests = 0;

  /// Holds every answer until it is completed.
  Completer<void>? hold;

  static String pathOf(CheckItem item) =>
      item.folder == null ? item.name : '${item.folder}/${item.name}';

  Asked<T>? _refuse<T>() {
    final n = requests++;
    if (away || (silentFrom != null && n >= silentFrom!)) {
      return const Asked(AskedHow.unreachable);
    }
    if (old) return const Asked(AskedHow.cannot);
    return null;
  }

  Future<Asked<PresenceReply>> presence(
    String check,
    List<CheckItem> items,
  ) async {
    await hold?.future;
    final refused = _refuse<PresenceReply>();
    if (refused != null) return refused;
    presenceCalls.add(items);
    return Asked(
      AskedHow.answered,
      PresenceReply(place, [
        for (final item in items)
          if (unknown[pathOf(item)] case final why?)
            PresenceAnswer(item.index, Presence.unknown, why: why)
          else if (files[pathOf(item)] case final there?)
            there.length == item.bytes
                ? PresenceAnswer(item.index, Presence.same)
                : PresenceAnswer(item.index, Presence.size)
          else
            PresenceAnswer(item.index, Presence.absent),
      ]),
      Peer(id: id, name: name),
    );
  }

  Future<Asked<SameReply>> same(String check, List<SameItem> items) async {
    await hold?.future;
    final refused = _refuse<SameReply>();
    if (refused != null) return refused;
    sameCalls.add(items);
    final wait = waits > 0;
    if (wait) waits--;
    return Asked(
      AskedHow.answered,
      SameReply(place, [
        for (final item in items)
          if (wait)
            SameAnswer(item.index, Sameness.wait)
          else if (files[pathOf(item)] case final there?)
            sha256OfBytes(there) == item.sha256
                ? SameAnswer(item.index, Sameness.match)
                : SameAnswer(item.index, Sameness.differs)
          else
            SameAnswer(item.index, Sameness.absent),
      ]),
      Peer(id: id, name: name),
    );
  }

  // What the runner of a send asks of it.

  /// The requests to send it got: the plan and the list of each.
  final plans = <OfferPlan?>[];
  final lists = <List<OfferFile>>[];

  /// What it answers a request to send with.
  OfferState offerState = OfferState.accepted;

  /// The files it took, under the paths it saved them at, in order.
  final saved = <String>[];

  /// The names of files whose upload fails, as often as they are named.
  final failing = <String>[];

  /// When set, every upload waits for it.
  Completer<void>? uploadHold;
  final doneCalls = <String>[];

  Peer get peer => Peer(id: id, name: name);

  Future<OfferReply?> offer({
    required int count,
    required int bytes,
    List<OfferFile> files = const [],
    OfferPlan? plan,
  }) async {
    if (away) return null;
    plans.add(plan);
    lists.add(files);
    if (plan != null && plan.place != place) {
      return OfferReply(OfferState.stale, null, peer);
    }
    return OfferReply(offerState, 'r${plans.length}', peer, 3);
  }

  /// Saves as a device of today does: with a plan, into the folder of
  /// that name; under the next free number when the name is taken.
  Future<UploadOutcome> upload(
    File file,
    String request, {
    String? folder,
    void Function(String savedAs)? onSaved,
    CancelSignal? cancel,
  }) async {
    final held = uploadHold;
    if (held != null) await Future.any([held.future, ?cancel?.whenCancelled]);
    if (cancel?.cancelled ?? false) return UploadOutcome.cancelled;
    final name = fileName(file);
    if (failing.remove(name)) return UploadOutcome.failed;
    final dir = folder == null ? '' : '$folder/';
    var path = '$dir$name';
    for (var n = 2; files.containsKey(path); n++) {
      final dot = name.lastIndexOf('.');
      path = dot > 0
          ? '$dir${name.substring(0, dot)} ($n)${name.substring(dot)}'
          : '$dir$name ($n)';
    }
    files[path] = file.readAsBytesSync();
    saved.add(path);
    onSaved?.call(path);
    return UploadOutcome.saved;
  }
}
