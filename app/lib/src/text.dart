import 'package:screensync_protocol/protocol.dart';

/// A size for people: megabytes with one decimal, never "0.0" for a real
/// file.
String sizeText(int bytes) {
  if (bytes <= 0) return '0.0 MB';
  final tenths = (bytes / 100000).round();
  final shown = tenths < 1 ? 1 : tenths;
  return '${shown ~/ 10}.${shown % 10} MB';
}

/// "3 files" / "1 file".
String files(int count) => count == 1 ? '1 file' : '$count files';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// "today 14:09", or "26 Nov 09:05" for another day.
String whenText(DateTime at, DateTime now) {
  final time =
      '${at.hour.toString().padLeft(2, '0')}:'
      '${at.minute.toString().padLeft(2, '0')}';
  final sameDay =
      at.year == now.year && at.month == now.month && at.day == now.day;
  return sameDay ? 'today $time' : '${at.day} ${_months[at.month - 1]} $time';
}

/// The question a receiver puts to its user: "Xiaomi 11T Pro wants to send
/// 3 files (4.2 MB)". (A text is never asked about: it is shown.)
String askText(String from, OfferKind kind, int count, int bytes) =>
    '$from wants to send ${files(count)} (${sizeText(bytes)})';

/// The notification's title once files arrived.
String receivedTitle(String from, OfferKind kind, int count) => count == 1
    ? 'File received from $from'
    : '$count files received from $from';

/// The heading of the window that shows a received text.
String textTitle(String from) => 'Text from $from';

/// The notification's title once a received text was saved as a file.
String textSavedTitle(String from) => 'Text from $from saved';

/// What arrived last, for the status line: "3 files from Xiaomi 11T Pro".
String lastReceivedText(String from, OfferKind kind, int count) =>
    kind == OfferKind.text ? 'a text from $from' : '${files(count)} from $from';

/// The first line of [text] that has something in it, cut to 80 characters.
String firstLine(String text) {
  final line = text
      .split('\n')
      .map((l) => l.trim())
      .firstWhere((l) => l.isNotEmpty, orElse: () => '');
  final runes = line.runes.toList();
  return runes.length <= 80 ? line : '${String.fromCharCodes(runes.take(80))}…';
}

/// The name of the file a sent text travels as: "Text 2026-11-29
/// 12.30.05.txt", in local time.
String textFileName(DateTime now) {
  String two(int n) => n.toString().padLeft(2, '0');
  return 'Text ${now.year}-${two(now.month)}-${two(now.day)} '
      '${two(now.hour)}.${two(now.minute)}.${two(now.second)}.txt';
}

/// The one status line of a device, which serves both directions:
/// a [problem] that needs fixing, else what is being sent ([sending]), else
/// what is arriving ([receiving]), else whichever is newer of the last send
/// ([sent], shown as it is) and the last arrival ([received], shown as
/// "Ready. Last received: …"), else "Ready.".
String statusLine({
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
  String arrival((String, DateTime) r) =>
      'Ready. Last received: ${r.$1}, ${whenText(r.$2, now)}';
  if (sent != null && received != null) {
    return received.$2.isAfter(sent.$2) ? arrival(received) : sent.$1;
  }
  if (sent != null) return sent.$1;
  if (received != null) return arrival(received);
  return 'Ready.';
}
