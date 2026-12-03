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

  group('sends that wait for their device, in the status', () {
    final now = DateTime(2026, 12, 3, 15);
    const line = 'Waiting for iPad. Open File Syncer there.';
    const under = '2 sends · about 9 min left';

    Status of({String? problem, String? sending, String? receiving}) => status(
      s: en,
      now: now,
      problem: problem,
      sending: sending,
      receiving: receiving,
      waiting: line,
      waitingDetail: under,
      sent: ('Sent 1 to PC.', now),
      received: ('3 files from S', now),
    );

    test('they are said before anything that is over, with their second '
        'line and a tone of their own', () {
      final state = of();
      expect(state.line, line);
      expect(state.tone, Tone.waiting);
      expect(state.detail, under);
      expect(state.progress, isNull);
    });

    test('a send in front comes first, and files that arrive too', () {
      final sending = of(sending: 'Sending 1 of 2…');
      expect(sending.line, 'Sending 1 of 2…');
      expect(sending.tone, Tone.sending);
      expect(sending.detail, isNull);
      final receiving = of(receiving: 'Receiving file 1 of 3…');
      expect(receiving.line, 'Receiving file 1 of 3…');
      expect(receiving.tone, Tone.receiving);
      expect(receiving.detail, isNull);
    });

    test('a problem comes before them', () {
      final state = of(problem: 'Port 8765 is in use.');
      expect(state.line, 'Port 8765 is in use.');
      expect(state.tone, Tone.warn);
      expect(state.detail, isNull);
    });

    test('with nothing waiting there is no second line', () {
      expect(status(s: en, now: now).detail, isNull);
      expect(status(s: en, now: now, waitingDetail: under).detail, isNull);
    });
  });

  group('what did not go while sends wait', () {
    final began = DateTime(2026, 12, 3, 15);
    final later = DateTime(2026, 12, 3, 15, 4);
    final earlier = DateTime(2026, 12, 3, 14, 50);
    const line = 'Waiting for iPad. Open File Syncer there.';
    const lost = 'Sent 0 of 2. The connection was lost.';

    Status of({
      (String, DateTime)? sent,
      bool sentOk = false,
      DateTime? since,
      String? waiting = line,
    }) => status(
      s: en,
      now: later,
      waiting: waiting,
      waitingDetail: 'about 6 min left',
      waitingSince: since ?? began,
      sent: sent,
      sentOk: sentOk,
    );

    test('a send that failed since the waiting began is said with it', () {
      final state = of(sent: (lost, later));
      expect(state.line, line);
      expect(state.tone, Tone.waiting);
      expect(state.detail, 'about 6 min left');
      expect(state.also, lost);
      expect(of(sent: (lost, began)).also, lost);
    });

    test('one that failed before is not: it was on the screen then', () {
      expect(of(sent: (lost, earlier)).also, isNull);
    });

    test('one that went well is not', () {
      expect(of(sent: ('Sent 1 to PC.', later), sentOk: true).also, isNull);
    });

    test('with nothing waiting it is the line itself, as ever', () {
      final state = of(sent: (lost, later), waiting: null);
      expect(state.line, lost);
      expect(state.tone, Tone.warn);
      expect(state.also, isNull);
    });
  });
}
