import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:test/test.dart';

void main() {
  test('keeps a screenshot name', () {
    const n = 'Screenshot_2026-11-20-18-30-12-123_com.android.chrome.jpg';
    expect(safeFileName(n), n);
  });

  test('keeps spaces, #, % and non-ASCII', () {
    expect(safeFileName('Shot 1 #ä%.png'), 'Shot 1 #ä%.png');
  });

  test('rejects unsafe names', () {
    for (final bad in [
      '',
      '.',
      '..',
      '.pending-1-a.jpg',
      'a/b.jpg',
      '../x.jpg',
      r'a\b.jpg',
      'a\u0000b.jpg',
    ]) {
      expect(safeFileName(bad), isNull, reason: bad);
    }
  });
}
