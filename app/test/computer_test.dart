import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/computer.dart';

void main() {
  group('a folder as the window shows it', () {
    test('on a Mac: the home folder is ~', () {
      const home = '/Users/sample';
      String short(String f) => shortFolder(f, home, windows: false);
      expect(short('/Users/sample/Documents/in'), '~/Documents/in');
      expect(short('/Users/sample'), '~');
      expect(short('/Volumes/Disk/in'), '/Volumes/Disk/in');
      // Another folder that only begins the same way.
      expect(short('/Users/sample2/in'), '/Users/sample2/in');
    });

    test('on Windows: inside the user\'s own folder, without its start', () {
      const home = r'C:\Users\sample';
      String short(String f) => shortFolder(f, home, windows: true);
      expect(
        short(r'C:\Users\sample\Downloads\File Syncer'),
        r'Downloads\File Syncer',
      );
      // Windows does not tell capitals from small letters in a path.
      expect(short(r'c:\users\SAMPLE\Desktop'), 'Desktop');
      expect(short(r'C:\Users\sample'), r'C:\Users\sample');
      expect(short(r'D:\Films'), r'D:\Films');
      expect(short(r'C:\Users\sample2\in'), r'C:\Users\sample2\in');
    });
  });
}
