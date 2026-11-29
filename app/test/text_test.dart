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
}
