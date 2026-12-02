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

  group('a name Windows can store', () {
    test('an ordinary name stays as it is', () {
      expect(windowsFileName('photo.jpg'), 'photo.jpg');
      expect(windowsFileName('Shot 1 #ä%.png'), 'Shot 1 #ä%.png');
      expect(windowsFileName(' leading space.txt'), ' leading space.txt');
    });

    test('every sign Windows refuses becomes an underscore', () {
      expect(windowsFileName('a:b?.txt'), 'a_b_.txt');
      for (final sign in ['<', '>', ':', '"', '|', '?', '*', '\u0001', '\t']) {
        expect(windowsFileName('a${sign}b.txt'), 'a_b.txt', reason: sign);
      }
    });

    test('dots and spaces at the end are dropped', () {
      expect(windowsFileName('notes.'), 'notes');
      expect(windowsFileName('notes. . '), 'notes');
      expect(windowsFileName('notes.txt '), 'notes.txt');
    });

    test('a name Windows keeps for itself gets an underscore in front', () {
      expect(windowsFileName('NUL.txt'), '_NUL.txt');
      expect(windowsFileName('com1'), '_com1');
      expect(windowsFileName('Lpt9.tar.gz'), '_Lpt9.tar.gz');
      expect(windowsFileName('aux .txt'), '_aux .txt');
      // Only the whole first part counts.
      expect(windowsFileName('CONSOLE.txt'), 'CONSOLE.txt');
      expect(windowsFileName('com10.txt'), 'com10.txt');
    });

    test('a name with nothing left is still a name', () {
      expect(windowsFileName('   '), '_');
      expect(windowsFileName('?'), '_');
    });
  });
}
