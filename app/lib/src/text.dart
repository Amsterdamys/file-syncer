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
/// 3 files (4.2 MB)", or "…wants to send a text".
String askText(String from, OfferKind kind, int count, int bytes) =>
    kind == OfferKind.text
    ? '$from wants to send a text'
    : '$from wants to send ${files(count)} (${sizeText(bytes)})';

/// The notification's title once something arrived.
String receivedTitle(String from, OfferKind kind, int count) => switch (kind) {
  OfferKind.text => 'Text received from $from',
  _ =>
    count == 1
        ? 'File received from $from'
        : '$count files received from $from',
};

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
