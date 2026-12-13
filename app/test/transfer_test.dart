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
      final pace = Pace();
      for (var s = 0; s <= 5; s++) {
        pace.at(s * 100 * mb, at(s));
      }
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

    test('after a pause the reckoning starts again: the pause is not '
        'counted as slowness, and no time left is made up from it', () {
      final pace = Pace();
      for (var s = 0; s <= 10; s++) {
        pace.at(s * 30 * mb, at(s));
      }
      expect(pace.speed, 30 * mb);
      // Eight seconds in which nothing moved, then it goes on as before.
      pace.at(300 * mb + 8 * mb, at(18.25));
      expect(pace.speed, isNull);
      expect(pace.left(20000 * mb), isNull);
      pace.at(300 * mb + 38 * mb, at(19.25));
      expect(pace.speed, isNull, reason: 'one second is too little again');
      pace.at(300 * mb + 68 * mb, at(20.25));
      expect(pace.speed, 30 * mb);
    });

    test('a short pause does not take the speed away: it counts as '
        'slowness, as that is how fast it really went', () {
      final pace = Pace();
      for (var s = 0; s <= 10; s++) {
        pace.at(s * 30 * mb, at(s));
      }
      // Three seconds in which nothing moved, again and again.
      pace.at(300 * mb + 30 * mb, at(13));
      expect(pace.speed, isNotNull);
      expect(pace.speed, lessThan(30 * mb));
      pace.at(300 * mb + 60 * mb, at(16));
      expect(pace.speed, isNotNull);
      expect(pace.left(1000 * mb), isNotNull);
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

  group('the meter line', () {
    test('the meter line has no percent', () {
      const transfer = Transfer(
        done: 21200000,
        total: 50200000,
        speed: 4200000,
        left: Duration(minutes: 1),
      );
      expect(
        transfer.meter(en),
        '21.2 MB of 50.2 MB · 4.2 MB/s · about 1 min left',
      );
      expect(
        const Transfer(done: 0, total: 10 * mb).meter(en),
        '0.0 MB of 10.0 MB',
      );
    });
  });
}
