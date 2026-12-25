/// What travels when a device did not get every file of a send and asks
/// for the rest.
///
/// A sender that can be asked says so in its request to send
/// ([kRestKey]). The device that got it may then, once the request is
/// over, ask the sender back: `POST /offer/<id>/rest`, with the id that
/// request had. The sender sends what that device misses as it does for
/// its own user's **Resend**: with a new request to send, nothing else.
///
/// All of it is added: a device from before passes the key by, never says
/// it, and so is never asked.
library;

import 'protocol.dart';

/// JSON key of a request to send (`true`): its sender can be asked for
/// what did not arrive.
const String kRestKey = 'rest';

/// Last path segment of that question: `POST /offer/<id>/rest`.
const String kRestSegment = 'rest';

/// The longest question that is read.
const int kMaxRestBytes = 4096;

/// What the sender says to it. On the wire: the value's name, as the
/// answer's state.
enum RestAnswer {
  /// It sends what is missing.
  accepted,

  /// It is still at that send, or sends it to other devices: later.
  busy,

  /// It does not know that send any more, or can read none of the files.
  gone,
}

/// The question: who asks, and the id of the device it is meant for.
class RestAsk {
  const RestAsk({required this.from, required this.to});

  final Peer from;
  final String to;

  Map<String, Object> toJson() => {kFromKey: from.toJson(), kToKey: to};

  static RestAsk? fromJson(Object? json) {
    if (json is! Map) return null;
    final from = Peer.fromJson(json[kFromKey]);
    final to = json[kToKey];
    if (from == null || to is! String || to.isEmpty) return null;
    return RestAsk(from: from, to: to);
  }
}
