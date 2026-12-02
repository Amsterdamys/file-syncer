import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/text.dart';
import 'package:screensync/src/transfer.dart';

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

  group('how far a transfer is, in the status', () {
    const out = Transfer(done: 1, total: 4);
    const inward = Transfer(done: 3, total: 4);
    final now = DateTime(2026, 12, 2, 10);

    test('a send that runs brings its own', () {
      final state = status(
        s: en,
        now: now,
        sending: 'Sending 1 of 2…',
        sendingProgress: out,
        receivingProgress: inward,
      );
      expect(state.tone, Tone.sending);
      expect(state.progress, same(out));
    });

    test('files that arrive bring theirs', () {
      final state = status(
        s: en,
        now: now,
        receiving: 'Receiving file 1 of 2…',
        receivingProgress: inward,
      );
      expect(state.tone, Tone.receiving);
      expect(state.progress, same(inward));
    });

    test('a problem is said alone, and so is everything that is over', () {
      expect(
        status(
          s: en,
          now: now,
          problem: 'Port 8765 is in use.',
          sending: 'Sending 1 of 2…',
          sendingProgress: out,
        ).progress,
        isNull,
      );
      expect(
        status(s: en, now: now, sendingProgress: out).progress,
        isNull,
        reason: 'no send runs',
      );
      expect(status(s: en, now: now).progress, isNull);
    });
  });
}
