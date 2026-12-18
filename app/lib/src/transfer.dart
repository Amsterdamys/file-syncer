import 'l10n.dart';

/// Where one file of a transfer stands.
enum FileStage {
  /// Not started, or stopped with its transfer before it was through.
  waiting,

  /// On its way.
  going,

  /// On the other device, whole.
  done,

  /// It did not go through, and the transfer went on without it.
  failed,

  /// It was not sent because the check for duplicates found it on the
  /// other device already, with the same path, name, size and contents.
  /// It counts as there, and is never sent again.
  skipped;

  /// The file is on the other device: sent there now, or found there.
  bool get there => this == done || this == skipped;
}

/// One file of a send or of an arrival, as a popup shows it.
class FileView {
  const FileView({
    required this.name,
    required this.bytes,
    this.stage = FileStage.waiting,
    this.through = 0,
    this.progress,
    this.folder,
    this.index = 0,
    this.lost = false,
    this.modified,
    this.source,
    this.opens = true,
    this.copy = false,
    this.savedAs,
  });

  /// The check found this file on the other device already, and it is
  /// sent once more because the user asked for copies: it is saved
  /// there under a numbered name beside the one that is there. With
  /// [FileStage.done] it was "copied", not "sent".
  final bool copy;

  /// Once it is on the other device: the name it was saved under there,
  /// with its folder (`Trip/Coast (2).mov`), when that device said it.
  final String? savedAs;

  /// Of a file that is chosen and not sent yet: when the file it was
  /// chosen from was last changed, where that is known for certain;
  /// `null` where it is not (a copy made for sending has the time of the
  /// copying, which is never shown). Only the review shows and sorts by
  /// it: it does not travel.
  final DateTime? modified;

  /// Of a file that is chosen and not sent yet: where it can be read on
  /// this device, for the review to draw a small picture of it. Of a
  /// file that arrived: where it was saved, for its page to draw that
  /// picture and to open the file.
  final String? source;

  /// Whether what lies at [source] can be opened by another app. Not a
  /// copy made only for sending: it lies in the app's own folder, where
  /// (on a phone) no viewer reads. It is drawn all the same.
  final bool opens;

  /// Of a file that was to be sent again: it can no longer be read on
  /// this device (it was moved or deleted, or its disk is gone), so it
  /// was left out. It has to be chosen again.
  final bool lost;

  /// Its place among the files of what was sent, or of what arrives, from
  /// 0: the same for every device of a send, and the same from the first
  /// moment to the last. With [folder] and [name] it says which file it
  /// is; two files of one name in different folders have different
  /// places.
  final int index;

  /// The folder it lies in and its name, as one path: `Trip/Day 1/a.jpg`,
  /// or the name alone for a file that lies in no folder.
  String get path => folder == null ? name : '$folder/$name';

  final String name;
  final int bytes;
  final FileStage stage;

  /// The folder it lies in, when it was chosen with a folder: from that
  /// folder's own name down (`Trip/Day 1`). Two files of one name in
  /// different folders are told apart by it.
  final String? folder;

  /// How many of its bytes are on the other side, or in.
  final int through;

  /// While it is going: how far, how fast and for how long still.
  final Transfer? progress;
}

/// How far a transfer of files is, for the screen: [done] of [total] bytes
/// are through, and, once they can be told, how fast it goes ([speed], in
/// bytes a second) and how long the rest will take ([left]).
class Transfer {
  const Transfer({
    required this.done,
    required this.total,
    this.speed,
    this.left,
  });

  final int done;
  final int total;
  final int? speed;
  final Duration? left;

  /// The part that is through, from 0 to 1.
  double get fraction => total <= 0 ? 0 : (done / total).clamp(0, 1).toDouble();

  /// The same without the percent, for under a meter that shows how far
  /// it is: "4.2 GB of 10.0 GB · 31.0 MB/s · about 4 min left".
  String meter(Strings s) =>
      s.meter(done: done, total: total, speed: speed, left: left);
}

/// Works out how fast a transfer goes from how far it was at which moment.
///
/// Only the last [window] counts, so the speed follows the network as it is
/// now; and nothing is said before [settle] has passed, because the first
/// numbers jump about. Counts come several times a second while a transfer
/// moves. A short gap between two of them counts as slowness, and the
/// speed stays on the screen; a gap longer than [window] is a pause, after
/// which the reckoning starts again.
class Pace {
  Pace({
    this.window = const Duration(seconds: 5),
    this.settle = const Duration(seconds: 2),
  });

  final Duration window;
  final Duration settle;

  final _marks = <(int, DateTime)>[];

  /// Notes that [done] bytes were through at [when].
  void at(int done, DateTime when) {
    if (_marks.isNotEmpty) {
      final (before, then) = _marks.last;
      // A file that did not go through takes its bytes back, and after a
      // long pause the time in which nothing moved must not count as
      // slowness: in both cases the reckoning starts again. A shorter
      // pause does count: a transfer that goes in bursts would otherwise
      // show its speed and take it away again every few seconds.
      if (done < before || when.difference(then) > window) _marks.clear();
    }
    _marks.add((done, when));
    // The newest mark that is a whole window old stays as the far end.
    while (_marks.length > 2 && when.difference(_marks[1].$2) >= window) {
      _marks.removeAt(0);
    }
  }

  /// Bytes a second over the last [window], or `null` while it is too
  /// early to say.
  int? get speed {
    if (_marks.length < 2) return null;
    final (first, from) = _marks.first;
    final (last, to) = _marks.last;
    final span = to.difference(from);
    if (span < settle || span.inMilliseconds == 0) return null;
    return (last - first) * 1000 ~/ span.inMilliseconds;
  }

  /// How long [remaining] bytes take at this speed; `null` while the speed
  /// is unknown or nothing moves.
  Duration? left(int remaining) {
    final speed = this.speed;
    if (speed == null || speed <= 0) return null;
    return Duration(milliseconds: remaining * 1000 ~/ speed);
  }

  /// The transfer as the screen shows it, with this pace.
  Transfer transfer({required int done, required int total}) => Transfer(
    done: done,
    total: total,
    speed: speed,
    left: left(total - done),
  );
}
