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

/// The one status line of a device, which serves both directions, in the
/// language [s]: a [problem] that needs fixing, else what is being sent
/// ([sending]), else what is arriving ([receiving]), else whichever is newer
/// of the last send ([sent], shown as it is) and the last arrival
/// ([received], shown as "Ready. Last received: …"), else "Ready.".
String statusLine({
  required Strings s,
  required DateTime now,
  String? problem,
  String? sending,
  String? receiving,
  (String, DateTime)? sent,
  (String, DateTime)? received,
}) {
  if (problem != null) return problem;
  if (sending != null) return sending;
  if (receiving != null) return receiving;
  String arrival((String, DateTime) r) => s.readyLast(r.$1, s.when(r.$2, now));
  if (sent != null && received != null) {
    return received.$2.isAfter(sent.$2) ? arrival(received) : sent.$1;
  }
  if (sent != null) return sent.$1;
  if (received != null) return arrival(received);
  return s.ready;
}
