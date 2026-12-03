import 'l10n.dart';
import 'transfer.dart';

/// What kind of thing the status says, which decides its sign and colour.
enum Tone {
  /// Nothing is going on, and nothing has happened yet.
  ready,

  /// The last thing that happened went well.
  done,

  /// Files or a text are on their way out, or in.
  sending,
  receiving,

  /// Sends wait for a device that does not answer or is busy.
  waiting,

  /// Something is wrong, or the last send did not go through.
  warn,

  /// Something the user should do first.
  hint,
}

/// What the status says, what kind of news it is and, while files are on
/// their way, how far they are ([progress]); or, while sends wait, what
/// stands under the line ([detail]) and what did not go in the meantime
/// ([also]).
typedef Status = ({
  String line,
  Tone tone,
  Transfer? progress,
  String? detail,
  String? also,
});

/// The one status of a device, which serves both directions, in the
/// language [s]: a [problem] that needs fixing, else what is being sent
/// ([sending]), else what is arriving ([receiving]), else the sends that
/// wait for their device ([waiting], with [waitingDetail] under it), else
/// whichever is newer of the last send ([sent], shown as it is; [sentOk]
/// says whether it went through) and the last arrival ([received], shown
/// as "Last received: …"), else that the device is ready, or, with nowhere
/// to send to ([hasTarget] false), that a device must be chosen first.
///
/// What waits is said before anything that is over: it is still to come,
/// and it is the line that carries the way to give it up. A send that
/// failed since the waiting began ([waitingSince]) would then never be
/// said at all, so its line goes with the waiting, as `also`. One that
/// failed before was on the screen when it happened.
///
/// How far the files are travels with the line it belongs to:
/// [sendingProgress] with a send that runs, [receivingProgress] with files
/// that arrive.
Status status({
  required Strings s,
  required DateTime now,
  String? problem,
  String? sending,
  String? receiving,
  Transfer? sendingProgress,
  Transfer? receivingProgress,
  String? waiting,
  String? waitingDetail,
  DateTime? waitingSince,
  (String, DateTime)? sent,
  bool sentOk = true,
  (String, DateTime)? received,
  bool hasTarget = true,
}) {
  Status say(String line, Tone tone, [Transfer? progress]) =>
      (line: line, tone: tone, progress: progress, detail: null, also: null);
  if (problem != null) return say(problem, Tone.warn);
  if (sending != null) return say(sending, Tone.sending, sendingProgress);
  if (receiving != null) {
    return say(receiving, Tone.receiving, receivingProgress);
  }
  if (waiting != null) {
    final failed =
        sent != null &&
        !sentOk &&
        (waitingSince == null || !sent.$2.isBefore(waitingSince));
    return (
      line: waiting,
      tone: Tone.waiting,
      progress: null,
      detail: waitingDetail,
      also: failed ? sent.$1 : null,
    );
  }
  Status arrival((String, DateTime) r) =>
      say(s.readyLast(r.$1, s.when(r.$2, now)), Tone.done);
  Status send((String, DateTime) r) =>
      say(r.$1, sentOk ? Tone.done : Tone.warn);
  if (sent != null && received != null) {
    return received.$2.isAfter(sent.$2) ? arrival(received) : send(sent);
  }
  if (sent != null) return send(sent);
  if (received != null) return arrival(received);
  return hasTarget
      ? say(s.ready, Tone.ready)
      : say(s.chooseDeviceFirst, Tone.hint);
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
