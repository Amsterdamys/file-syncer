import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/text.dart';
import 'package:screensync_protocol/protocol.dart';

void main() {
  test('files: "1 file", "3 files"', () {
    expect(files(1), '1 file');
    expect(files(3), '3 files');
  });

  test('askText names the sender, the count and the size', () {
    expect(
      askText('Xiaomi 11T Pro', OfferKind.files, 3, 4200000),
      'Xiaomi 11T Pro wants to send 3 files (4.2 MB)',
    );
    expect(
      askText('Xiaomi 11T Pro', OfferKind.sync, 1, 400000),
      'Xiaomi 11T Pro wants to send 1 file (0.4 MB)',
    );
    expect(
      askText('Xiaomi 11T Pro', OfferKind.text, 1, 12),
      'Xiaomi 11T Pro wants to send a text',
    );
  });

  test('receivedTitle', () {
    expect(receivedTitle('S', OfferKind.files, 3), '3 files received from S');
    expect(receivedTitle('S', OfferKind.sync, 1), 'File received from S');
    expect(receivedTitle('S', OfferKind.text, 1), 'Text received from S');
  });

  test('lastReceivedText', () {
    expect(lastReceivedText('S', OfferKind.files, 3), '3 files from S');
    expect(lastReceivedText('S', OfferKind.sync, 1), '1 file from S');
    expect(lastReceivedText('S', OfferKind.text, 1), 'a text from S');
  });

  test('firstLine: the first line that has something, cut to 80 '
      'characters', () {
    expect(firstLine('Buy milk\nand bread'), 'Buy milk');
    expect(firstLine('\n\n  hello  \nworld'), 'hello');
    expect(firstLine('a' * 80), 'a' * 80);
    expect(firstLine('a' * 81), '${'a' * 80}…');
    expect(firstLine(''), '');
    expect(firstLine(' \n '), '');
  });

  test('textFileName pads every part', () {
    expect(
      textFileName(DateTime(2026, 11, 29, 12, 30, 5)),
      'Text 2026-11-29 12.30.05.txt',
    );
    expect(
      textFileName(DateTime(2027, 1, 2, 3, 4, 5)),
      'Text 2027-01-02 03.04.05.txt',
    );
  });

  group('statusLine', () {
    final now = DateTime(2026, 11, 29, 15);
    final earlier = DateTime(2026, 11, 29, 14, 9);
    final later = DateTime(2026, 11, 29, 14, 30);

    test('nothing yet → Ready.', () {
      expect(statusLine(now: now), 'Ready.');
    });

    test('a problem comes before everything', () {
      expect(
        statusLine(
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
          now: now,
          sending: 'Sending 1 of 2…',
          receiving: 'Receiving 1 of 3…',
        ),
        'Sending 1 of 2…',
      );
      expect(
        statusLine(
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
          now: now,
          sent: ('Sent 5', later),
          received: ('3 files from Phone', earlier),
        ),
        'Sent 5',
      );
      expect(
        statusLine(
          now: now,
          sent: ('Sent 5', earlier),
          received: ('3 files from Phone', later),
        ),
        'Ready. Last received: 3 files from Phone, today 14:30',
      );
      expect(
        statusLine(now: now, sent: ('Declined on Mac', earlier)),
        'Declined on Mac',
      );
      expect(
        statusLine(now: now, received: ('a text from Phone', earlier)),
        'Ready. Last received: a text from Phone, today 14:09',
      );
    });
  });
}
