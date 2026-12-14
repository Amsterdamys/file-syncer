import 'transfer.dart';

/// What the review of the chosen files can be sorted by.
enum ReviewSort { original, size, date }

/// The order the review shows its files in. It is a view: the list that
/// is sent keeps the order the files were picked in, and so does each
/// file's place in it ([FileView.index]), by which a row is left out.
///
/// [ReviewSort.size] starts with the largest and [ReviewSort.date] with
/// the newest; [reversed] turns that round. Files that are equal keep the
/// order they were picked in, both ways, and a file without a date is
/// last, both ways.
class ReviewOrder {
  const ReviewOrder([this.by = ReviewSort.original, this.reversed = false]);

  final ReviewSort by;
  final bool reversed;

  /// What [files] can be sorted by: nothing with fewer than two of them,
  /// and by date only when one of them has a date that can be trusted.
  static List<ReviewSort> choices(List<FileView> files) => files.length < 2
      ? const []
      : [
          ReviewSort.original,
          ReviewSort.size,
          if (files.any((file) => file.modified != null)) ReviewSort.date,
        ];

  /// The order after [on] was chosen: the one that is chosen turns round,
  /// another starts in its own first direction, and the original order
  /// has no direction.
  ReviewOrder chosen(ReviewSort on) => on == ReviewSort.original
      ? const ReviewOrder()
      : on == by
      ? ReviewOrder(by, !reversed)
      : ReviewOrder(on);

  /// This order where [files] can have it, else the original one: no
  /// order by date is left once no file has a date.
  ReviewOrder among(List<FileView> files) =>
      choices(files).contains(by) ? this : const ReviewOrder();

  /// [files] in this order, as a new list.
  List<FileView> of(List<FileView> files) {
    if (by == ReviewSort.original) return [...files];
    final turn = reversed ? -1 : 1;
    // By place, so that two files that are equal keep theirs.
    final places = [for (var i = 0; i < files.length; i++) i];
    places.sort((i, j) {
      final (a, b) = (files[i], files[j]);
      var order = 0;
      if (by == ReviewSort.size) {
        order = turn * b.bytes.compareTo(a.bytes);
      } else {
        final (at, bt) = (a.modified, b.modified);
        if (at == null || bt == null) {
          // Without a date: after every file that has one.
          order = at == bt ? 0 : (at == null ? 1 : -1);
        } else {
          order = turn * bt.compareTo(at);
        }
      }
      return order != 0 ? order : i.compareTo(j);
    });
    return [for (final i in places) files[i]];
  }
}
