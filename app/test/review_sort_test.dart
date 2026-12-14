import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/review_sort.dart';
import 'package:screensync/src/transfer.dart';

/// The order the review shows its files in: a view of the list, which the
/// send itself never follows.
void main() {
  DateTime day(int d) => DateTime(2026, 12, d, 10);

  // The design's five files, in the order they were picked.
  final files = [
    FileView(name: 'Beach.jpg', bytes: 18, index: 0, modified: day(12)),
    FileView(name: 'Sunset.mov', bytes: 63, index: 1, modified: day(10)),
    FileView(name: 'City.jpg', bytes: 24, index: 2, modified: day(14)),
    FileView(name: 'Route.pdf', bytes: 4, index: 3, modified: day(13)),
    FileView(name: 'Day two.mov', bytes: 91, index: 4, modified: day(9)),
  ];

  List<int> places(ReviewOrder order, List<FileView> of) => [
    for (final file in order.of(of)) file.index,
  ];

  test('Original is the order they were picked in', () {
    expect(places(const ReviewOrder(), files), [0, 1, 2, 3, 4]);
  });

  test('Size is largest first; reversed, smallest first', () {
    expect(places(const ReviewOrder(ReviewSort.size), files), [4, 1, 2, 0, 3]);
    expect(places(const ReviewOrder(ReviewSort.size, true), files), [
      3,
      0,
      2,
      1,
      4,
    ]);
  });

  test('Date is newest first; reversed, oldest first', () {
    expect(places(const ReviewOrder(ReviewSort.date), files), [2, 3, 0, 1, 4]);
    expect(places(const ReviewOrder(ReviewSort.date, true), files), [
      4,
      1,
      0,
      3,
      2,
    ]);
  });

  test('files of one size, or of one date, keep the order they were picked '
      'in, both ways', () {
    final same = [
      FileView(name: 'a', bytes: 5, index: 0, modified: day(3)),
      FileView(name: 'b', bytes: 9, index: 1, modified: day(1)),
      FileView(name: 'c', bytes: 5, index: 2, modified: day(3)),
      FileView(name: 'd', bytes: 5, index: 3, modified: day(3)),
    ];
    expect(places(const ReviewOrder(ReviewSort.size), same), [1, 0, 2, 3]);
    expect(places(const ReviewOrder(ReviewSort.size, true), same), [
      0,
      2,
      3,
      1,
    ]);
    expect(places(const ReviewOrder(ReviewSort.date), same), [0, 2, 3, 1]);
    expect(places(const ReviewOrder(ReviewSort.date, true), same), [
      1,
      0,
      2,
      3,
    ]);
  });

  test('a file without a date is last, newest first and oldest first', () {
    final some = [
      const FileView(name: 'copy.jpg', bytes: 1, index: 0),
      FileView(name: 'old.jpg', bytes: 1, index: 1, modified: day(1)),
      const FileView(name: 'copy 2.jpg', bytes: 1, index: 2),
      FileView(name: 'new.jpg', bytes: 1, index: 3, modified: day(8)),
    ];
    expect(places(const ReviewOrder(ReviewSort.date), some), [3, 1, 0, 2]);
    expect(places(const ReviewOrder(ReviewSort.date, true), some), [
      1,
      3,
      0,
      2,
    ]);
  });

  test('the list itself is not touched', () {
    final before = [...files];
    const ReviewOrder(ReviewSort.size).of(files);
    expect(files, before);
  });

  test('Date can be chosen only when a file has a date', () {
    expect(ReviewOrder.choices(files), ReviewSort.values);
    expect(
      ReviewOrder.choices(const [
        FileView(name: 'a', bytes: 1),
        FileView(name: 'b', bytes: 2, index: 1),
      ]),
      [ReviewSort.original, ReviewSort.size],
    );
  });

  test('nothing is sorted with fewer than two files', () {
    expect(ReviewOrder.choices([files.first]), isEmpty);
    expect(ReviewOrder.choices(const []), isEmpty);
  });

  test('choosing the one that is chosen turns it round; another starts in '
      'its own first direction; Original has no direction', () {
    const start = ReviewOrder();
    final size = start.chosen(ReviewSort.size);
    expect((size.by, size.reversed), (ReviewSort.size, false));
    final smallest = size.chosen(ReviewSort.size);
    expect((smallest.by, smallest.reversed), (ReviewSort.size, true));
    final date = smallest.chosen(ReviewSort.date);
    expect((date.by, date.reversed), (ReviewSort.date, false));
    final again = date.chosen(ReviewSort.date).chosen(ReviewSort.date);
    expect((again.by, again.reversed), (ReviewSort.date, false));
    final back = smallest.chosen(ReviewSort.original);
    expect((back.by, back.reversed), (ReviewSort.original, false));
    final still = back.chosen(ReviewSort.original);
    expect((still.by, still.reversed), (ReviewSort.original, false));
  });

  test('sorted by date with no date left, the order is the original', () {
    const order = ReviewOrder(ReviewSort.date, true);
    final none = [
      const FileView(name: 'a', bytes: 1),
      const FileView(name: 'b', bytes: 2, index: 1),
    ];
    final held = order.among(none);
    expect((held.by, held.reversed), (ReviewSort.original, false));
    expect(order.among(files).by, ReviewSort.date);
  });

  group('words', () {
    final en = stringsOf(Lang.en);
    final ru = stringsOf(Lang.ru);
    final sr = stringsOf(Lang.sr);

    test('a day, as each language writes it', () {
      final at = DateTime(2026, 12, 9, 23, 59);
      expect(en.day(at), 'Dec 9, 2026');
      expect(ru.day(at), '9 дек. 2026 г.');
      expect(sr.day(at), '9. dec 2026.');
      expect(en.day(DateTime(2027, 5, 1)), 'May 1, 2027');
      expect(ru.day(DateTime(2027, 5, 1)), '1 мая 2027 г.');
      expect(sr.day(DateTime(2027, 5, 1)), '1. maj 2027.');
    });

    test('the row that sorts', () {
      expect(en.sortBy, 'Sort by');
      expect(
        [for (final by in ReviewSort.values) en.sortChoice(by)],
        ['Original', 'Size', 'Date'],
      );
      expect(
        [for (final by in ReviewSort.values) ru.sortChoice(by)],
        ['Исходный', 'Размер', 'Дата'],
      );
      expect(
        [for (final by in ReviewSort.values) sr.sortChoice(by)],
        ['Izvorni', 'Veličina', 'Datum'],
      );
    });

    test('what a screen reader is told of an order', () {
      expect(en.sortedAs(const ReviewOrder()), 'Original order');
      expect(en.sortedAs(const ReviewOrder(ReviewSort.size)), 'Largest first');
      expect(
        en.sortedAs(const ReviewOrder(ReviewSort.size, true)),
        'Smallest first',
      );
      expect(en.sortedAs(const ReviewOrder(ReviewSort.date)), 'Newest first');
      expect(
        en.sortedAs(const ReviewOrder(ReviewSort.date, true)),
        'Oldest first',
      );
      expect(
        ru.sortedAs(const ReviewOrder(ReviewSort.size)),
        'Сначала большие',
      );
      expect(
        sr.sortedAs(const ReviewOrder(ReviewSort.date, true)),
        'Prvo najstariji',
      );
    });

    test('several folders are counted as each language counts', () {
      expect(en.foldersCount(2), '2 folders');
      expect(ru.foldersCount(2), '2 папки');
      expect(ru.foldersCount(5), '5 папок');
      expect(ru.foldersCount(21), '21 папка');
      expect(sr.foldersCount(2), '2 fascikle');
      expect(sr.foldersCount(5), '5 fascikli');
      expect(sr.foldersCount(21), '21 fascikla');
      expect(en.includesSubfolders, 'Includes subfolders');
      expect(en.foldersAndFiles, 'Folders and separate files');
    });
  });
}
