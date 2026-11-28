/// A size for people: megabytes with one decimal, never "0.0" for a real
/// file.
String sizeText(int bytes) {
  if (bytes <= 0) return '0.0 MB';
  final tenths = (bytes / 100000).round();
  final shown = tenths < 1 ? 1 : tenths;
  return '${shown ~/ 10}.${shown % 10} MB';
}

/// "3 screenshots" / "1 screenshot".
String screenshots(int count) =>
    count == 1 ? '1 screenshot' : '$count screenshots';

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

/// The pop-up's question.
String askText(int count, int bytes) =>
    'Your phone wants to send ${screenshots(count)} (${sizeText(bytes)})';
