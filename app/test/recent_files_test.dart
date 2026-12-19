import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/recent_files.dart';
import 'package:screensync/src/recent_system.dart';

void main() {
  final now = DateTime(2026, 12, 19, 12);

  group('what is left out', () {
    test('what nobody sends', () {
      for (final path in [
        '/storage/emulated/0/.thumbnails/1.jpg',
        '/storage/emulated/0/DCIM/.trashed-123-IMG.jpg',
        '/storage/emulated/0/Download/film.mp4.crdownload',
        '/storage/emulated/0/Download/photo.jpg.screensync.part',
        '/storage/emulated/0/Android/data/some.app/cache/1.bin',
        '/storage/emulated/0/Android/obb/some.app/main.obb',
        '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Databases/msgstore.db.crypt14',
        '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Databases/msgstore-2026-12-18.1.db.crypt15',
        '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Backups/wa.db.crypt14',
        '/storage/emulated/0/MIUI/debug_log/powerinfo/result_reason',
        '/storage/emulated/0/MIUI/BugReportCache/bugreport-1.zip',
        '/Users/me/Documents/~\$report.docx',
        '/Users/me/Documents/site/node_modules/left-pad/index.js',
        r'C:\Users\me\Pictures\desktop.ini',
        r'C:\Users\me\Downloads\Unconfirmed 1.crdownload',
      ]) {
        expect(recentLeavesOut(path), isTrue, reason: path);
      }
    });

    test('and nothing else', () {
      for (final path in [
        '/storage/emulated/0/DCIM/Camera/IMG_2031.jpg',
        '/storage/emulated/0/Download/Report.pdf',
        '/storage/emulated/0/Download/File Syncer/Notes.txt',
        '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images/IMG-1.jpg',
        '/storage/emulated/0/MIUI/sound_recorder/2026-12-18 10.20.30.mp3',
        '/storage/emulated/0/Download/app.apk',
        '/Users/me/Desktop/Screenshot 2026-12-19 at 12.00.00.png',
        r'C:\Users\me\Downloads\setup.exe',
        '/Users/me/Documents/no ending',
      ]) {
        expect(recentLeavesOut(path), isFalse, reason: path);
      }
    });
  });

  group('a recent file', () {
    test('is called by its own name and that of its folder', () {
      final one = RecentFile(path: '/a/Camera/b.jpg', bytes: 1, at: now);
      expect((one.name, one.folder), ('b.jpg', 'Camera'));
      final two = RecentFile(path: r'C:\me\Downloads\c.pdf', bytes: 1, at: now);
      expect((two.name, two.folder), ('c.pdf', 'Downloads'));
    });

    test('lies in no folder when it is at the top of a phone\'s storage: '
        'that has only a number', () {
      for (final top in ['/storage/emulated/0', '/storage/1A2B-3C4D']) {
        final file = RecentFile(path: '$top/a.txt', bytes: 1, at: now);
        expect((file.name, file.folder), ('a.txt', ''));
        final below = RecentFile(path: '$top/Music/a.txt', bytes: 1, at: now);
        expect(below.folder, 'Music');
      }
    });

    test('came or was changed, whichever is later, and never in the '
        'future', () {
      final old = DateTime(2020);
      final today = DateTime(2026, 12, 19, 9);
      expect(recentTime(now, [old, today]), today);
      expect(recentTime(now, [today, old]), today);
      expect(recentTime(now, [old, null]), old);
      // A camera whose clock is wrong would be on top for years.
      expect(recentTime(now, [DateTime(2031), today]), today);
      // A clock that is a little ahead is none of that.
      final ahead = now.add(const Duration(minutes: 2));
      expect(recentTime(now, [old, ahead]), ahead);
      expect(recentTime(now, [DateTime(2031)]), isNull);
      expect(recentTime(now, [null]), isNull);
    });
  });

  group('what Android\'s media store says', () {
    Map<Object?, Object?> row(
      String path, {
      int bytes = 10,
      DateTime? added,
      DateTime? modified,
    }) => {
      'path': path,
      'bytes': bytes,
      'added': added?.millisecondsSinceEpoch,
      'modified': modified?.millisecondsSinceEpoch,
    };

    test('is listed newest first, each file once, without what is left '
        'out', () {
      final found = recentOfRows([
        row('/s/DCIM/Camera/a.jpg', added: DateTime(2026, 12, 19, 9)),
        row(
          '/s/Download/came.pdf',
          added: DateTime(2026, 12, 19, 11),
          modified: DateTime(2019),
        ),
        row(
          '/s/Documents/changed.txt',
          added: DateTime(2020),
          modified: DateTime(2026, 12, 19, 10),
        ),
        row('/s/Download/came.pdf', added: DateTime(2026, 12, 19, 11)),
        row('/s/.hidden/x.jpg', added: DateTime(2026, 12, 19, 11, 30)),
        row('/s/Download/empty.txt', bytes: 0, added: now),
        row('/s/Download/no time.txt'),
      ], now: now);
      expect(found.files.map((f) => f.path), [
        '/s/Download/came.pdf',
        '/s/Documents/changed.txt',
        '/s/DCIM/Camera/a.jpg',
      ]);
      expect(found.files.first.at, DateTime(2026, 12, 19, 11));
      expect(found.closed, isEmpty);
    });

    test('that is not what it should be is left out', () {
      expect(
        recentOfRows([
          null,
          'x',
          {'path': 3},
          {'path': '/s/a.jpg'},
        ], now: now).files,
        isEmpty,
      );
    });

    test('a date that no calendar has says nothing, and spoils nothing', () {
      for (final absurd in [8640000000000001, 1 << 62, -5]) {
        final found = recentOfRows([
          row('/s/Download/a.txt', added: DateTime(2026, 12, 19, 9)),
          {
            'path': '/s/Download/odd.txt',
            'bytes': 1,
            'added': DateTime(2026, 12, 19, 8).millisecondsSinceEpoch,
            'modified': absurd,
          },
          {
            'path': '/s/Download/never.txt',
            'bytes': 1,
            'added': absurd,
            'modified': absurd,
          },
        ], now: now);
        expect(found.files.map((file) => file.name), ['a.txt', 'odd.txt']);
      }
    });

    test('has the newest only, as many as are asked for', () {
      final found = recentOfRows([
        for (var i = 0; i < 500; i++)
          row('/s/$i.jpg', added: now.subtract(Duration(minutes: i))),
      ], now: now);
      expect(found.files, hasLength(kRecentMost));
      expect(found.files.first.path, '/s/0.jpg');
      expect(found.files.last.path, '/s/${kRecentMost - 1}.jpg');
    });
  });

  group('on a computer', () {
    late Directory home;

    setUp(() => home = Directory.systemTemp.createTempSync('recent_test'));
    tearDown(() => home.deleteSync(recursive: true));

    /// A file that was changed [daysAgo] and came today.
    File put(String path, {int daysAgo = 0, int bytes = 5}) {
      final file = File('${home.path}/$path')
        ..createSync(recursive: true)
        ..writeAsBytesSync(List.filled(bytes, 1));
      return file
        ..setLastModifiedSync(DateTime.now().subtract(Duration(days: daysAgo)));
    }

    String at(String path) => '${home.path}/$path';

    /// With the date of change alone, as where the system says no other.
    RecentFound look(List<String> folders, {int most = kRecentMost}) =>
        lookForRecent(
          [for (final folder in folders) at(folder)],
          most: most,
          cameAt: (_, stat) => null,
        );

    List<String> names(RecentFound found) => [
      for (final file in found.files) file.path.substring(home.path.length + 1),
    ];

    test('the files of the folders and all below them, newest first', () {
      put('Downloads/b.pdf', daysAgo: 1, bytes: 7);
      put('Desktop/a.png');
      put('Documents/Work/2026/plan.docx', daysAgo: 3);
      put('Elsewhere/secret.txt');
      final found = look(['Downloads', 'Desktop', 'Documents']);
      expect(names(found), [
        'Desktop/a.png',
        'Downloads/b.pdf',
        'Documents/Work/2026/plan.docx',
      ]);
      expect(found.files[1].bytes, 7);
      expect(found.closed, isEmpty);
    });

    test('nothing of hidden folders, programs, photo libraries, source code '
        'and no empty or half-written files', () {
      put('Documents/ok.txt');
      put('Documents/empty.txt', bytes: 0);
      put('Documents/.cache/x.txt');
      put('Documents/half.zip.part');
      put('Documents/Tool.app/Contents/Info.plist');
      put('Documents/Photos Library.photoslibrary/originals/1.jpg');
      put('Documents/code/node_modules/a/index.js');
      put('Documents/code/.git/HEAD');
      put('Documents/code/main.dart');
      put('Documents/code/build/out.bin');
      expect(names(look(['Documents'])), ['Documents/ok.txt']);
    });

    test('a folder inside another of the list is looked at once, and one '
        'that is not there is no trouble', () {
      put('Documents/phone-screenshots/a.png');
      final found = look([
        'Documents',
        'Documents/phone-screenshots',
        'Movies',
      ]);
      expect(names(found), ['Documents/phone-screenshots/a.png']);
      expect(found.closed, isEmpty);
    });

    test('a link that leads out of the folder, or round in a ring, is not '
        'followed', () {
      put('Elsewhere/secret.txt');
      put('Documents/ok.txt');
      Link(at('Documents/out')).createSync(at('Elsewhere'));
      Link(at('Documents/ring')).createSync(at('Documents'));
      expect(names(look(['Documents'])), ['Documents/ok.txt']);
    });

    test('a folder the system keeps closed is named, and the others are '
        'listed', () {
      put('Downloads/a.txt');
      put('Desktop/b.txt');
      Process.runSync('chmod', ['000', at('Desktop')]);
      addTearDown(() => Process.runSync('chmod', ['755', at('Desktop')]));
      final found = look(['Desktop', 'Downloads']);
      expect(names(found), ['Downloads/a.txt']);
      expect(found.closed, ['Desktop']);
    });

    test('has the newest only, however many there are', () {
      for (var i = 0; i < 60; i++) {
        put('Downloads/$i.txt', daysAgo: i);
      }
      expect(names(look(['Downloads'], most: 3)), [
        'Downloads/0.txt',
        'Downloads/1.txt',
        'Downloads/2.txt',
      ]);
    });

    test('does not count the time in which a Mac asks the user about a '
        'folder: what comes after it is looked into as well', () {
      for (final name in ['Downloads', 'Desktop', 'Documents', 'Pictures']) {
        put('$name/$name.txt');
      }
      final asking = {at('Downloads'), at('Desktop'), at('Documents')};
      final found = IOOverrides.runWithIOOverrides(
        () => lookForRecent([
          for (final name in ['Downloads', 'Desktop', 'Documents', 'Pictures'])
            at(name),
        ], patience: const Duration(milliseconds: 600)),
        _Asking(asking, const Duration(milliseconds: 300)),
      );
      expect(found.files.map((file) => file.name).toSet(), {
        'Downloads.txt',
        'Desktop.txt',
        'Documents.txt',
        'Pictures.txt',
      });
    });

    test('ends when its time is up, with what it found', () {
      put('Downloads/a.txt');
      final found = lookForRecent(
        [at('Downloads'), at('Documents')],
        patience: Duration.zero,
        cameAt: (_, _) => null,
      );
      expect(found.files.length, lessThanOrEqualTo(1));
    });

    test('a file that came today is new, whenever it was changed', () {
      final old = put('Downloads/old photo.jpg', daysAgo: 900);
      put('Downloads/last week.txt', daysAgo: 7);
      final came = cameHere(old.path, old.statSync());
      expect(came, isNotNull);
      expect(
        DateTime.now().difference(came!).abs(),
        lessThan(const Duration(minutes: 1)),
      );
      // Both came here just now: the list says when.
      final found = lookForRecent([at('Downloads')]);
      expect(found.files, hasLength(2));
      for (final file in found.files) {
        expect(
          DateTime.now().difference(file.at).abs(),
          lessThan(const Duration(minutes: 1)),
          reason: file.name,
        );
      }
    }, skip: !Platform.isMacOS);

    test('a file that is not there came never', () {
      expect(cameHere(at('nothing'), FileStat.statSync(at('nothing'))), isNull);
    });

    test('is looked for beside the app, which goes on', () async {
      put('Downloads/a.txt');
      final found = await recentInFolders([at('Downloads')]);
      expect(names(found), ['Downloads/a.txt']);
    });
  });

  test('a Mac\'s folders, and the one for received files', () {
    expect(macRecentFolders('/Users/me', received: '/Volumes/Disk/In'), [
      '/Users/me/Downloads',
      '/Users/me/Desktop',
      '/Users/me/Documents',
      '/Volumes/Disk/In',
      '/Users/me/Pictures',
      '/Users/me/Movies',
      '/Users/me/Music',
    ]);
  });

  test('a PC\'s folders are where the user has put them; what the system '
      'does not say is where it is by itself', () {
    expect(
      windowsRecentFolders(
        r'C:\Users\me',
        received: r'C:\Users\me\Downloads\File Syncer',
        known: (id) => switch (id) {
          WindowsFolder.desktop => r'C:\Users\me\OneDrive\Рабочий стол',
          WindowsFolder.downloads => r'D:\Downloads',
          _ => null,
        },
      ),
      [
        r'D:\Downloads',
        r'C:\Users\me\OneDrive\Рабочий стол',
        r'C:\Users\me\Documents',
        r'C:\Users\me\Downloads\File Syncer',
        r'C:\Users\me\Pictures',
        r'C:\Users\me\Videos',
        r'C:\Users\me\Music',
      ],
    );
  });

  test('a number of Windows is kept as Windows keeps it', () {
    expect(
      guidBytes(WindowsFolder.downloads.id)
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join(),
      '90e24d373f126545916439c4925e467b',
    );
  });
}

/// A Mac that asks the user before it opens one of [folders], and gets the
/// answer after [pause].
final class _Asking extends IOOverrides {
  _Asking(this.folders, this.pause);

  final Set<String> folders;
  final Duration pause;

  @override
  Directory createDirectory(String path) {
    final folder = super.createDirectory(path);
    return folders.contains(path) ? _Held(folder, pause) : folder;
  }
}

class _Held implements Directory {
  _Held(this._folder, this._pause);

  final Directory _folder;
  final Duration _pause;

  @override
  String get path => _folder.path;

  @override
  List<FileSystemEntity> listSync({
    bool recursive = false,
    bool followLinks = true,
  }) {
    sleep(_pause);
    return _folder.listSync(recursive: recursive, followLinks: followLinks);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
