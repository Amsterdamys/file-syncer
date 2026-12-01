import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/text.dart';

void main() {
  group('statusLine', () {
    final now = DateTime(2026, 11, 29, 15);
    final earlier = DateTime(2026, 11, 29, 14, 9);
    final later = DateTime(2026, 11, 29, 14, 30);

    test('nothing yet → ready', () {
      expect(statusLine(s: en, now: now), 'Ready to send and receive.');
    });

    test('a problem comes before everything', () {
      expect(
        statusLine(
          s: en,
          now: now,
          problem: 'Port 8765 is in use.',
          sending: 'Sending 1 of 2…',
          receiving: 'Receiving 1 of 3…',
          sent: ('Sent 5', later),
        ),
        'Port 8765 is in use.',
      );
    });

    test('sending comes before receiving, receiving before the past', () {
      expect(
        statusLine(
          s: en,
          now: now,
          sending: 'Sending 1 of 2…',
          receiving: 'Receiving 1 of 3…',
        ),
        'Sending 1 of 2…',
      );
      expect(
        statusLine(
          s: en,
          now: now,
          receiving: 'Receiving 1 of 3…',
          sent: ('Sent 5', later),
        ),
        'Receiving 1 of 3…',
      );
    });

    test('the newer of the last send and the last arrival', () {
      expect(
        statusLine(
          s: en,
          now: now,
          sent: ('Sent 5', later),
          received: ('3 files from Phone', earlier),
        ),
        'Sent 5',
      );
      expect(
        statusLine(
          s: en,
          now: now,
          sent: ('Sent 5', earlier),
          received: ('3 files from Phone', later),
        ),
        'Last received: 3 files from Phone, today at 14:30.',
      );
      expect(
        statusLine(s: en, now: now, sent: ('Declined on Mac', earlier)),
        'Declined on Mac',
      );
      expect(
        statusLine(s: en, now: now, received: ('text from Phone', earlier)),
        'Last received: text from Phone, today at 14:09.',
      );
    });
  });
}
