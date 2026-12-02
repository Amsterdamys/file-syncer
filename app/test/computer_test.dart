import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/computer.dart';
import 'package:screensync/src/window_shell.dart';

import 'fakes.dart';

class _Window implements WindowControl {
  _Window(this.announcer);

  final FakeAnnouncer announcer;

  /// How often announcing had been stopped when Windows was told to quit.
  int? stopsAtQuit;

  @override
  Future<void> show() async {}

  @override
  Future<void> quit() async => stopsAtQuit = announcer.stops;
}

void main() {
  group('where the app keeps its things on Windows', () {
    test('settings with the roaming data, the log with the local data, '
        'received files under Downloads', () {
      final places = windowsPlaces(
        (name) => const {
          'USERPROFILE': r'C:\Users\sample',
          'APPDATA': r'C:\Users\sample\AppData\Roaming',
          'LOCALAPPDATA': r'D:\Local',
        }[name],
      );
      expect(places.home, r'C:\Users\sample');
      expect(
        places.settings,
        r'C:\Users\sample\AppData\Roaming\File Syncer\settings.json',
      );
      expect(places.log, r'D:\Local\File Syncer\file-syncer.log');
      expect(places.folder, r'C:\Users\sample\Downloads\File Syncer');
    });

    test('what Windows does not say is taken to be where it usually is', () {
      final places = windowsPlaces(
        (name) => const {'USERPROFILE': r'C:\Users\sample'}[name],
      );
      expect(
        places.settings,
        r'C:\Users\sample\AppData\Roaming\File Syncer\settings.json',
      );
      expect(
        places.log,
        r'C:\Users\sample\AppData\Local\File Syncer\file-syncer.log',
      );
      final bare = windowsPlaces(
        (name) => const {'HOMEDRIVE': 'D:', 'HOMEPATH': r'\Users\sample'}[name],
      );
      expect(bare.home, r'D:\Users\sample');
      expect(bare.folder, r'D:\Users\sample\Downloads\File Syncer');
    });
  });

  test('quitting stops announcing first, so the other devices stop offering '
      'this computer, and only then ends the program', () async {
    final app = FakeApp();
    final announcer = app.announcer as FakeAnnouncer;
    final window = _Window(announcer);
    await quitApp(app, window);
    expect(announcer.stops, greaterThan(0));
    expect(window.stopsAtQuit, announcer.stops);
  });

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
