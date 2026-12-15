import 'dart:async';
import 'dart:io';

import 'package:screensync/src/activity.dart';
import 'package:screensync/src/local_store.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync/src/sync_incoming.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'tls_helpers.dart';

/// Timers that run only when a test says that time has passed.
class FakeTimers {
  final _all = <_FakeTimer>[];
  Duration now = Duration.zero;

  Timer make(Duration after, void Function() then) {
    final timer = _FakeTimer(now + after, after, then);
    _all.add(timer);
    return timer;
  }

  /// The waits of the timers that are running, the shortest first.
  List<Duration> get waits => [
    for (final timer in _all)
      if (timer.isActive) timer.wait,
  ]..sort();

  /// Lets [time] pass: every timer that is due fires, in its order,
  /// also those that are made on the way.
  void elapse(Duration time) {
    final end = now + time;
    while (true) {
      final due = [
        for (final timer in _all)
          if (timer.isActive && timer.at <= end) timer,
      ]..sort((a, b) => a.at.compareTo(b.at));
      if (due.isEmpty) break;
      now = due.first.at;
      due.first.fire();
    }
    now = end;
    _all.removeWhere((timer) => !timer.isActive);
  }
}

class _FakeTimer implements Timer {
  _FakeTimer(this.at, this.wait, this._then);

  final Duration at;
  final Duration wait;
  final void Function() _then;
  bool _active = true;

  void fire() {
    _active = false;
    _then();
  }

  @override
  void cancel() => _active = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;
}

class ArrivalSink implements SyncArrivalSink {
  final arrivals = <SyncArrival>[];

  @override
  void arrived(SyncArrival arrival) => arrivals.add(arrival);
}

/// A receiving device of the test circle: the real receiver on this
/// machine, with the app's receiving side of auto-sync on a database
/// file of its own. It can be stopped and started again, as the app is.
class Dev {
  Dev(this.peer, Directory root, {this.hasBook = true})
    : inbox = Directory('${root.path}/${peer.id}/in'),
      _db = File('${root.path}/${peer.id}/data/local.db') {
    inbox.createSync(recursive: true);
  }

  final Peer peer;
  final Directory inbox;
  final File _db;

  /// Without one it is a device from before auto-sync.
  bool hasBook;

  /// Whether the sender finds it on the network.
  bool online = true;

  LocalStore? store;
  late SyncIncoming incoming;

  /// What this device's history holds.
  late Activity activity;
  Receiver? receiver;
  final sink = ArrivalSink();
  final events = <SyncEvent>[];
  final manual = <Offer>[];
  final log = <String>[];

  /// What a request by hand is answered with.
  FutureOr<bool> Function(Offer offer) decide = (_) => true;

  String get id => peer.id;

  Uri? get base {
    final r = receiver;
    return r == null || !online
        ? null
        : Uri.parse('https://127.0.0.1:${r.port}');
  }

  Future<void> start() async {
    store = LocalStore.open(_db, log: (_) {});
    incoming = SyncIncoming(
      store: store!.sync,
      circle: () => 'tag',
      receivingFolder: () => inbox.path,
    )..sink = sink;
    activity = Activity(store: store!.activity, circle: () => 'tag');
    incoming.activity = () => activity;
    final r = receiver = await Receiver.start(
      security: testIdentity.serverContext(),
      folder: () => inbox,
      token: () => 't0k',
      tag: () => 'tag',
      me: () => peer,
      decide: (offer) {
        manual.add(offer);
        return decide(offer);
      },
      port: 0,
      address: InternetAddress.loopbackIPv4,
      progressEvery: Duration.zero,
      log: log.add,
      syncBook: hasBook ? incoming.bookFor('tag') : null,
    );
    r.syncEvents.listen((event) {
      events.add(event);
      incoming.onEvent(event);
    });
  }

  Future<void> stop() async {
    await receiver?.close();
    receiver = null;
    store?.close();
    store = null;
  }

  /// The files under the folder [name] of the inbox, as sorted paths
  /// inside it.
  List<String> files([String name = 'Screenshots']) {
    final dir = Directory('${inbox.path}/$name');
    if (!dir.existsSync()) return const [];
    return [
      for (final entry in dir.listSync(recursive: true))
        if (entry is File) entry.path.substring(dir.path.length + 1),
    ]..sort();
  }

  /// Every file name that an arrival action named, in order.
  List<String> get told => [
    for (final arrival in sink.arrivals) ...arrival.names,
  ];
}

/// A client whose uploads reach the device, and whose answer to the
/// [loseAnswerOf]-th upload from now is lost on the way back.
class LossyClient extends PeerClient {
  LossyClient() : super(access: () => (identity: testIdentity, bearer: 't0k'));

  int? loseAnswerOf;
  int uploads = 0;
  int asks = 0;

  @override
  Future<SyncReply<SyncAnswer>> syncAsk(
    Uri base,
    SyncAsk ask, {
    Duration timeout = const Duration(seconds: 5),
  }) {
    asks++;
    return super.syncAsk(base, ask, timeout: timeout);
  }

  @override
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
    uploads++;
    var lose = false;
    if (loseAnswerOf case final left?) {
      lose = left <= 1;
      loseAnswerOf = lose ? null : left - 1;
    }
    String? name;
    final outcome = await super.upload(
      base,
      file,
      offerId,
      index: index,
      sharing: sharing,
      folder: folder,
      onProgress: onProgress,
      onSaved: (savedAs) => name = savedAs,
      cancel: cancel,
      delivery: delivery,
    );
    if (lose) return UploadOutcome.networkError;
    if (name case final name?) onSaved?.call(name);
    return outcome;
  }
}
