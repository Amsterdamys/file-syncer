import 'l10n.dart';

/// What kind of thing the status says, which decides its sign and colour.
enum Tone {
  /// Nothing is going on, and nothing has happened yet.
  ready,

  /// The last thing that happened went well.
  done,

  /// Files or a text are on their way out, or in.
  sending,
  receiving,

  /// Something is wrong, or the last send did not go through.
  warn,

  /// Something the user should do first.
  hint,
}

/// What the status says and what kind of news it is.
typedef Status = ({String line, Tone tone});

/// The one status of a device, which serves both directions, in the
/// language [s]: a [problem] that needs fixing, else what is being sent
/// ([sending]), else what is arriving ([receiving]), else whichever is newer
/// of the last send ([sent], shown as it is; [sentOk] says whether it went
/// through) and the last arrival ([received], shown as "Last received: …"),
/// else that the device is ready, or, with nowhere to send to
/// ([hasTarget] false), that a device must be chosen first.
Status status({
  required Strings s,
  required DateTime now,
  String? problem,
  String? sending,
  String? receiving,
  (String, DateTime)? sent,
  bool sentOk = true,
  (String, DateTime)? received,
  bool hasTarget = true,
}) {
  if (problem != null) return (line: problem, tone: Tone.warn);
  if (sending != null) return (line: sending, tone: Tone.sending);
  if (receiving != null) return (line: receiving, tone: Tone.receiving);
  Status arrival((String, DateTime) r) =>
      (line: s.readyLast(r.$1, s.when(r.$2, now)), tone: Tone.done);
  Status send((String, DateTime) r) =>
      (line: r.$1, tone: sentOk ? Tone.done : Tone.warn);
  if (sent != null && received != null) {
    return received.$2.isAfter(sent.$2) ? arrival(received) : send(sent);
  }
  if (sent != null) return send(sent);
  if (received != null) return arrival(received);
  return hasTarget
      ? (line: s.ready, tone: Tone.ready)
      : (line: s.chooseDeviceFirst, tone: Tone.hint);
}

/// The sentence of [status].
String statusLine({
  required Strings s,
  required DateTime now,
  String? problem,
  String? sending,
  String? receiving,
  (String, DateTime)? sent,
  (String, DateTime)? received,
}) => status(
  s: s,
  now: now,
  problem: problem,
  sending: sending,
  receiving: receiving,
  sent: sent,
  received: received,
).line;
