import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/transfer.dart';

const mb = 1000 * 1000;

void main() {
  final start = DateTime(2026, 12, 2, 10);
  DateTime at(num seconds) =>
      start.add(Duration(milliseconds: (seconds * 1000).round()));

  group('the pace of a transfer', () {
    test('nothing is said about speed before there is something to go by', () {
      final pace = Pace();
      expect(pace.speed, isNull);
      pace.at(0, at(0));
      expect(pace.speed, isNull);
      // One second is too little: the first numbers jump about.
      pace.at(10 * mb, at(1));
      expect(pace.speed, isNull);
      expect(pace.left(100 * mb), isNull);
    });

    test('after two seconds: bytes per second, and the time for the rest', () {
      final pace = Pace()
        ..at(0, at(0))
        ..at(10 * mb, at(1))
        ..at(20 * mb, at(2));
      expect(pace.speed, 10 * mb);
      expect(pace.left(100 * mb), const Duration(seconds: 10));
      expect(pace.left(0), Duration.zero);
    });

    test('only the last five seconds count: a fast start is forgotten', () {
      final pace = Pace()
        ..at(0, at(0))
        ..at(500 * mb, at(5));
      expect(pace.speed, 100 * mb);
      for (var s = 6; s <= 10; s++) {
        pace.at(500 * mb + (s - 5) * 10 * mb, at(s));
      }
      expect(pace.speed, 10 * mb);
    });

    test('a transfer that stands still has no time left to name', () {
      final pace = Pace()..at(0, at(0));
      for (var s = 1; s <= 8; s++) {
        pace.at(s <= 2 ? s * mb : 2 * mb, at(s));
      }
      expect(pace.speed, 0);
      expect(pace.left(100 * mb), isNull);
    });

    test('two counts in the same instant give no speed, whatever the '
        'settings', () {
      final pace = Pace(settle: Duration.zero)
        ..at(0, at(0))
        ..at(10 * mb, at(0));
      expect(pace.speed, isNull);
      expect(pace.left(mb), isNull);
    });

    test('a count that goes back (a file did not go through) starts the '
        'reckoning again', () {
      final pace = Pace()
        ..at(0, at(0))
        ..at(50 * mb, at(3))
        ..at(0, at(4));
      expect(pace.speed, isNull);
      pace
        ..at(5 * mb, at(5))
        ..at(10 * mb, at(6));
      expect(pace.speed, 5 * mb);
    });
  });

  group('how far a transfer is, for the screen', () {
    test('the part that is through', () {
      expect(const Transfer(done: 0, total: 0).fraction, 0);
      expect(const Transfer(done: 1, total: 4).fraction, 0.25);
      expect(const Transfer(done: 9, total: 4).fraction, 1);
    });

    test('in one line, in the language given', () {
      const t = Transfer(
        done: 4200 * mb,
        total: 10000 * mb,
        speed: 31 * mb,
        left: Duration(minutes: 3, seconds: 10),
      );
      expect(
        t.line(en),
        '42% · 4.2 GB of 10.0 GB · 31.0 MB/s · about 4 min left',
      );
      expect(
        const Transfer(done: 0, total: 5 * mb).line(ru),
        '0% · 0,0 МБ из 5,0 МБ',
      );
    });

    test('made from a pace', () {
      final pace = Pace()
        ..at(0, at(0))
        ..at(20 * mb, at(2));
      final t = pace.transfer(done: 20 * mb, total: 120 * mb);
      expect(
        (t.done, t.total, t.speed, t.left),
        (20 * mb, 120 * mb, 10 * mb, const Duration(seconds: 10)),
      );
    });
  });
}
