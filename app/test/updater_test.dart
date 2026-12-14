import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/update_info.dart';
import 'package:screensync/src/updater.dart';

import 'fakes.dart';

const _sum = '9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08';

UpdateInfo _version(
  String version,
  int build, {
  String system = 'windows',
  Map<String, List<String>> news = const {},
}) => UpdateInfo(
  version: version,
  build: build,
  files: {
    system: const UpdateFile(
      name: 'FileSyncer-windows-setup.exe',
      bytes: 1000,
      sha256: _sum,
    ),
  },
  news: news,
);

void main() {
  late Directory tmp;
  late DateTime clock;
  late bool enabled;
  late DateTime? checkedAt;
  late List<DateTime> saved;

  /// The version the app put before the user last (its number), and
  /// when; and whether remembering it works.
  late (int, DateTime)? offered;
  late bool rememberThrows;

  /// The version an update of this app was begun to, by its number, as
  /// the settings keep it; and each thing that was saved for it.
  late int? target;
  late List<int?> targets;

  /// What the place of the versions answers; `null` is no answer.
  late UpdateInfo? published;
  late bool askThrows;
  late int asks;
  Completer<void>? holdAsk;

  late bool busy;
  late int forwards;
  late int pages;
  late int cleared;

  /// What a download does: the steps it reports, then whether it comes.
  late List<int> steps;
  late bool arrives;
  late bool downloadThrows;
  late int downloads;
  Completer<void>? holdDownload;
  bool Function()? stoppedSeen;

  late List<File> installed;
  late bool installs;
  late bool installThrows;

  Updater? made;

  Future<UpdateInfo?> latest() async {
    asks++;
    final hold = holdAsk;
    if (hold != null) await hold.future;
    if (askThrows) throw const SocketException('no route');
    return published;
  }

  Future<File?> download(
    UpdateInfo info,
    UpdateFile file, {
    void Function(int received)? progress,
    bool Function()? stopped,
  }) async {
    downloads++;
    stoppedSeen = stopped;
    for (final step in steps) {
      progress?.call(step);
    }
    final hold = holdDownload;
    if (hold != null) await hold.future;
    if (downloadThrows) throw const SocketException('gone');
    if (!arrives) return null;
    return File('${tmp.path}/${info.version}-${file.name}')
      ..writeAsStringSync('new');
  }

  Future<bool> install(File file) async {
    installed.add(file);
    if (installThrows) throw const ProcessException('setup', []);
    return installs;
  }

  Updater updater({
    String system = 'windows',
    bool canInstall = true,
    String version = '1.2.0',
    int build = 3,
    Duration? tick,
    Duration pause = const Duration(milliseconds: 10),
  }) => made = Updater(
    system: system,
    latest: latest,
    download: download,
    install: canInstall ? install : null,
    openPage: () async => pages++,
    enabled: () => enabled,
    checkedAt: () => checkedAt,
    saveChecked: (at) async {
      saved.add(at);
      checkedAt = at;
    },
    offered: () => offered,
    saveOffered: (number, at) async {
      if (rememberThrows) throw const FileSystemException('disk full');
      offered = (number, at);
    },
    target: () => target,
    saveTarget: (build) async {
      targets.add(build);
      target = build;
    },
    busy: () => busy,
    bringForward: () async => forwards++,
    clear: () async => cleared++,
    version: version,
    build: build,
    tick: tick,
    pause: pause,
    progressEvery: Duration.zero,
    now: () => clock,
    log: (_) {},
  );

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('updater_test');
    clock = DateTime(2026, 12, 7, 10);
    enabled = true;
    checkedAt = null;
    saved = [];
    offered = null;
    rememberThrows = false;
    target = null;
    targets = [];
    published = _version('1.3.0', 4);
    askThrows = false;
    asks = 0;
    holdAsk = null;
    busy = false;
    forwards = 0;
    pages = 0;
    cleared = 0;
    steps = const [400, 1000];
    arrives = true;
    downloadThrows = false;
    downloads = 0;
    holdDownload = null;
    stoppedSeen = null;
    installed = [];
    installs = true;
    installThrows = false;
    made = null;
  });

  tearDown(() {
    made?.dispose();
    tmp.deleteSync(recursive: true);
  });

  group('the check the app makes by itself', () {
    test('finds a newer version and offers it', () async {
      final u = updater();
      expect(u.shown, isNull);
      await u.check();
      final shown = u.shown!;
      expect(shown.stage, UpdateStage.offered);
      expect(shown.version, '1.3.0');
      expect(u.version, '1.2.0');
      expect(saved, [clock]);
      expect(
        downloads,
        0,
        reason: 'nothing is fetched before the user says so',
      );
    });

    test('offers it with what the version says is new', () async {
      const news = {
        'en': ['Copy a text from its notification'],
        'ru': ['Копирование текста из уведомления'],
      };
      published = _version('1.3.0', 4, news: news);
      final u = updater();
      await u.check();
      expect(u.shown!.stage, UpdateStage.offered);
      expect(u.shown!.news, news);
    });

    test('offers a version that says nothing of it with no lines', () async {
      final u = updater();
      await u.check();
      expect(u.shown!.news, isEmpty);
    });

    test(
      'brings the window forward for the question, before it is shown',
      () async {
        final u = updater();
        var forwardsWhenShown = -1;
        u.addListener(() {
          if (u.shown != null && forwardsWhenShown < 0) {
            forwardsWhenShown = forwards;
          }
        });
        await u.check();
        expect(forwardsWhenShown, 1);
        expect(forwards, 1);
      },
    );

    test('says nothing when the app is the newest', () async {
      published = _version('1.2.0', 3);
      final u = updater();
      var told = 0;
      u.addListener(() => told++);
      await u.check();
      expect(u.shown, isNull);
      expect(u.note, UpdateNote.none);
      expect(told, 0);
      expect(saved, [clock], reason: 'it did get an answer');
      expect(forwards, 0);
    });

    test('never offers an older version', () async {
      published = _version('1.1.0', 2);
      final u = updater();
      await u.check();
      expect(u.shown, isNull);
    });

    test('says nothing of a newer version that has no file for this '
        'system', () async {
      published = _version('1.3.0', 4, system: 'android');
      final u = updater();
      await u.check();
      expect(u.shown, isNull);
      expect(saved, [clock]);
    });

    test(
      'with no answer does nothing at all, as if nothing was checked',
      () async {
        published = null;
        final u = updater();
        var told = 0;
        u.addListener(() => told++);
        await u.check();
        expect(u.shown, isNull);
        expect(u.note, UpdateNote.none);
        expect(told, 0);
        expect(saved, isEmpty);
        expect(forwards, 0);
      },
    );

    test('that goes wrong does nothing at all either', () async {
      askThrows = true;
      final u = updater();
      await u.check();
      expect(u.shown, isNull);
      expect(u.note, UpdateNote.none);
      expect(saved, isEmpty);
    });

    test(
      'asks every two hours: not again within two hours of an answer',
      () async {
        published = _version('1.2.0', 3);
        final u = updater();
        await u.check();
        expect(asks, 1);
        clock = clock.add(const Duration(hours: 1, minutes: 59));
        await u.check();
        expect(asks, 1);
        clock = clock.add(const Duration(minutes: 1));
        await u.check();
        expect(asks, 2);
        expect(saved.last, clock);
      },
    );

    test('counts from the answer the last run of the app got', () async {
      checkedAt = clock.subtract(const Duration(minutes: 30));
      final u = updater();
      await u.check();
      expect(asks, 0);
      clock = clock.add(const Duration(minutes: 90));
      await u.check();
      expect(asks, 1);
    });

    test('after no answer tries again, but not within the hour', () async {
      published = null;
      final u = updater();
      await u.check();
      expect(asks, 1);
      clock = clock.add(const Duration(minutes: 59));
      await u.check();
      expect(asks, 1);
      clock = clock.add(const Duration(minutes: 1));
      published = _version('1.3.0', 4);
      await u.check();
      expect(asks, 2);
      expect(u.shown?.stage, UpdateStage.offered);
    });

    test('asks when the clock was set back behind the last answer', () async {
      checkedAt = clock.add(const Duration(days: 300));
      final u = updater();
      await u.check();
      expect(asks, 1);
    });

    test('is not made when it is switched off', () async {
      enabled = false;
      final u = updater();
      await u.check();
      await u.cameToFront();
      expect(asks, 0);
      expect(u.shown, isNull);
    });

    test('is not made while files are on their way; later it is', () async {
      busy = true;
      final u = updater();
      await u.check();
      expect(asks, 0);
      busy = false;
      await u.check();
      expect(asks, 1);
    });

    test(
      'is made once when it is asked for twice at the same moment',
      () async {
        holdAsk = Completer<void>();
        final u = updater();
        final first = u.check();
        final second = u.check();
        holdAsk!.complete();
        await Future.wait([first, second]);
        expect(asks, 1);
        expect(u.shown?.stage, UpdateStage.offered);
      },
    );

    test('is not made while the question is open', () async {
      final u = updater();
      await u.check();
      clock = clock.add(const Duration(days: 2));
      await u.check();
      expect(asks, 1);
    });

    test('is made when the app starts, after what an earlier run left '
        'behind is cleared away', () async {
      final u = updater();
      await u.start();
      expect(cleared, 1);
      expect(u.shown?.stage, UpdateStage.offered);
    });

    test('is made when the app comes to the front', () async {
      final u = updater();
      await u.cameToFront();
      expect(u.shown?.stage, UpdateStage.offered);
    });

    test('is made again by itself on a computer that runs for days', () async {
      published = _version('1.2.0', 3);
      final u = updater(tick: const Duration(milliseconds: 20));
      await u.start();
      expect(asks, 1);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(asks, 1, reason: 'not two hours later yet');
      clock = clock.add(const Duration(hours: 3));
      published = _version('1.3.0', 4);
      await eventually(() => u.shown != null);
      expect(asks, 2);
    });

    test('a phone has no such timer', () async {
      published = _version('1.2.0', 3);
      final u = updater();
      await u.start();
      clock = clock.add(const Duration(hours: 21));
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(asks, 1);
    });
  });

  group('No', () {
    test('closes the question, and the next day it is asked again', () async {
      final u = updater();
      await u.check();
      u.dismiss();
      expect(u.shown, isNull);
      expect(downloads, 0);
      // The app goes on looking, and finds the version it asked about.
      clock = clock.add(const Duration(hours: 5));
      await u.check();
      expect(asks, 2);
      expect(u.shown, isNull);
      expect(forwards, 1);
      clock = clock.add(const Duration(hours: 14, minutes: 59));
      await u.check();
      expect(asks, 3);
      expect(u.shown, isNull, reason: 'a minute short of twenty hours');
      // The next look, two hours on, is the next day's.
      clock = clock.add(const Duration(hours: 2));
      await u.check();
      expect(u.shown?.stage, UpdateStage.offered);
      expect(u.shown?.version, '1.3.0');
      expect(forwards, 2);
    });

    test('a version that comes out the same day is asked about at the '
        'next look', () async {
      final u = updater();
      await u.check();
      expect(u.shown?.version, '1.3.0');
      u.dismiss();
      published = _version('1.4.0', 5);
      clock = clock.add(const Duration(hours: 1));
      await u.check();
      expect(u.shown, isNull, reason: 'no look within two hours');
      clock = clock.add(const Duration(hours: 1));
      await u.check();
      expect(u.shown?.stage, UpdateStage.offered);
      expect(u.shown?.version, '1.4.0');
      expect(forwards, 2);
      // And that one is now the one that was asked about.
      u.dismiss();
      clock = clock.add(const Duration(hours: 2));
      await u.check();
      expect(u.shown, isNull);
    });
  });

  group('the version the app asked about', () {
    test('is remembered when the question is put up: its number and the '
        'moment', () async {
      final u = updater();
      expect(offered, isNull);
      await u.check();
      expect(u.shown?.stage, UpdateStage.offered);
      expect(offered, (4, clock));
    });

    test('is not asked about again that day, also when nobody answered '
        '(the app was closed with the question open)', () async {
      final first = updater();
      await first.check();
      expect(first.shown, isNotNull);
      first.dispose();
      made = null;
      clock = clock.add(const Duration(hours: 3));
      final u = updater();
      await u.check();
      expect(asks, 2);
      expect(u.shown, isNull);
      expect(u.note, UpdateNote.none);
      expect(forwards, 1, reason: 'the window is left where it is');
      clock = clock.add(const Duration(hours: 17));
      await u.check();
      expect(u.shown?.stage, UpdateStage.offered);
    });

    test('is asked about when another version was the last one', () async {
      offered = (3, clock.subtract(const Duration(minutes: 5)));
      final u = updater();
      await u.check();
      expect(u.shown?.version, '1.3.0');
      expect(offered, (4, clock));
    });

    test('is asked about when the clock was set back behind that '
        'moment', () async {
      offered = (4, clock.add(const Duration(days: 300)));
      final u = updater();
      await u.check();
      expect(u.shown?.stage, UpdateStage.offered);
    });

    test('is asked about even when it can\'t be remembered', () async {
      rememberThrows = true;
      final u = updater();
      await u.check();
      expect(u.shown?.stage, UpdateStage.offered);
      expect(offered, isNull);
    });

    test('the button of the settings takes it whatever was asked, and '
        'that counts as asked too', () async {
      offered = (4, clock.subtract(const Duration(hours: 1)));
      checkedAt = clock.subtract(const Duration(minutes: 10));
      final u = updater();
      await u.check();
      expect(asks, 0);
      clock = clock.add(const Duration(minutes: 1));
      await u.checkNow();
      expect(asks, 1);
      expect(downloads, 1);
      expect(u.shown?.stage, UpdateStage.installing);
      expect(offered, (4, clock));
    });
  });

  group('Yes', () {
    test('fetches the file, shows how far it is, and installs it', () async {
      final u = updater();
      await u.check();
      final seen = <(UpdateStage, int, int)>[];
      u.addListener(() {
        final s = u.shown;
        if (s != null) seen.add((s.stage, s.received, s.bytes));
      });
      await u.accept();
      expect(seen, [
        (UpdateStage.downloading, 0, 1000),
        (UpdateStage.downloading, 400, 1000),
        (UpdateStage.downloading, 1000, 1000),
        (UpdateStage.installing, 1000, 1000),
      ]);
      expect(
        installed.single.path,
        endsWith('1.3.0-FileSyncer-windows-setup.exe'),
      );
      expect(u.shown?.stage, UpdateStage.installing);
      expect(u.shown?.version, '1.3.0');
    });

    test('given twice fetches once', () async {
      final u = updater();
      await u.check();
      holdDownload = Completer<void>();
      final first = u.accept();
      final second = u.accept();
      holdDownload!.complete();
      await Future.wait([first, second]);
      expect(downloads, 1);
      expect(installed, hasLength(1));
    });

    test('with nothing offered does nothing', () async {
      final u = updater();
      await u.accept();
      expect(downloads, 0);
      expect(u.shown, isNull);
    });

    test('a file that does not come whole is not installed, and the app '
        'says that it did not work', () async {
      arrives = false;
      final u = updater();
      await u.check();
      await u.accept();
      expect(installed, isEmpty);
      expect(u.shown?.stage, UpdateStage.failed);
      u.dismiss();
      expect(u.shown, isNull);
    });

    test(
      'a download that goes wrong counts as one that did not come',
      () async {
        downloadThrows = true;
        final u = updater();
        await u.check();
        await u.accept();
        expect(installed, isEmpty);
        expect(u.shown?.stage, UpdateStage.failed);
      },
    );

    test(
      'after one that did not work it is offered again the next day',
      () async {
        arrives = false;
        final u = updater();
        await u.check();
        await u.accept();
        u.dismiss();
        clock = clock.add(const Duration(hours: 18));
        arrives = true;
        await u.check();
        expect(u.shown, isNull, reason: 'not every two hours');
        clock = clock.add(const Duration(hours: 2));
        await u.check();
        expect(u.shown?.stage, UpdateStage.offered);
      },
    );

    test('an installer that can\'t be started: it did not work', () async {
      installs = false;
      final u = updater();
      await u.check();
      await u.accept();
      expect(u.shown?.stage, UpdateStage.failed);
      installs = true;
      installThrows = true;
      u.dismiss();
      clock = clock.add(const Duration(days: 1));
      await u.check();
      await u.accept();
      expect(u.shown?.stage, UpdateStage.failed);
    });

    test('stopped while the file is on its way: the download is told, '
        'nothing is installed, and what came is thrown away', () async {
      final u = updater();
      await u.check();
      holdDownload = Completer<void>();
      final going = u.accept();
      await eventually(() => downloads == 1);
      expect(stoppedSeen!(), isFalse);
      u.dismiss();
      expect(u.shown, isNull);
      expect(stoppedSeen!(), isTrue);
      holdDownload!.complete();
      await going;
      expect(installed, isEmpty);
      expect(u.shown, isNull);
      expect(tmp.listSync(), isEmpty);
    });

    test('waits with installing while files are on their way', () async {
      final u = updater();
      await u.check();
      busy = true;
      final going = u.accept();
      await eventually(() => u.shown?.stage == UpdateStage.waiting);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(installed, isEmpty);
      busy = false;
      await going;
      expect(installed, hasLength(1));
      expect(u.shown?.stage, UpdateStage.installing);
    });

    test('stopped while it waits: nothing is installed', () async {
      final u = updater();
      await u.check();
      busy = true;
      final going = u.accept();
      await eventually(() => u.shown?.stage == UpdateStage.waiting);
      u.dismiss();
      busy = false;
      await going;
      expect(installed, isEmpty);
      expect(u.shown, isNull);
    });

    test('where the app can\'t install by itself (a Mac) opens the page '
        'of the newest version', () async {
      published = _version('1.3.0', 4, system: 'macos');
      final u = updater(system: 'macos', canInstall: false);
      expect(u.canInstall, isFalse);
      await u.check();
      expect(u.shown?.stage, UpdateStage.offered);
      await u.accept();
      expect(pages, 1);
      expect(downloads, 0);
      expect(u.shown, isNull);
    });

    test('where it can, says so', () {
      expect(updater().canInstall, isTrue);
    });
  });

  group('what the system says after it was handed the file', () {
    test('the user said no there: the question is gone', () async {
      final u = updater();
      await u.check();
      await u.accept();
      u.installEnded(aborted: true);
      expect(u.shown, isNull);
    });

    test('it could not install: the app says that it did not work', () async {
      final u = updater();
      await u.check();
      await u.accept();
      u.installEnded(aborted: false);
      expect(u.shown?.stage, UpdateStage.failed);
    });

    test('counts for nothing when nothing is being installed', () async {
      final u = updater();
      u.installEnded(aborted: false);
      expect(u.shown, isNull);
      await u.check();
      u.installEnded(aborted: true);
      expect(u.shown?.stage, UpdateStage.offered);
    });
  });

  group('Yes after the question stood there for a while', () {
    test('takes the version that came out meanwhile, not the offered '
        'one', () async {
      final u = updater();
      await u.check();
      expect(u.shown?.version, '1.3.0');
      published = _version('1.3.1', published!.build + 1);
      await u.accept();
      expect(asks, 2);
      expect(u.shown?.version, '1.3.1');
      expect(u.shown?.stage, UpdateStage.installing);
      expect(installed, hasLength(1));
      expect(offered?.$1, published!.build);
    });

    test('with no answer now takes the offered one', () async {
      final u = updater();
      await u.check();
      published = null;
      await u.accept();
      expect(u.shown?.version, '1.3.0');
      expect(installed, hasLength(1));
    });

    test('forgets the last look before it installs, so that the app '
        'that starts after it looks at once', () async {
      final u = updater();
      await u.check();
      await u.accept();
      expect(checkedAt, DateTime.fromMillisecondsSinceEpoch(0));
      expect(installed, hasLength(1));
    });
  });

  group('the versions between this app and the newest', () {
    UpdateInfo withEarlier() => UpdateInfo(
      version: '1.3.0',
      build: published!.build,
      files: published!.files,
      news: const {
        'en': ['Newest'],
      },
      earlier: const [
        VersionNews('1.2.5', {
          'en': ['Skipped'],
        }),
        VersionNews('1.2.0', {
          'en': ['This app has it'],
        }),
        VersionNews('1.1.0', {
          'en': ['Long ago'],
        }),
      ],
    );

    test('come with the question: those the user skipped only', () async {
      published = withEarlier();
      final u = updater();
      await u.check();
      expect(u.shown?.earlier.map((e) => e.version), ['1.2.5']);
      await u.accept();
      expect(u.shown?.earlier.map((e) => e.version), ['1.2.5']);
    });

    test('come with the button of the settings too', () async {
      published = withEarlier();
      holdDownload = Completer<void>();
      final u = updater();
      final going = u.checkNow();
      await eventually(() => downloads == 1);
      expect(u.shown?.earlier.map((e) => e.version), ['1.2.5']);
      holdDownload!.complete();
      await going;
    });
  });

  group('the button in the settings', () {
    test('with a newer version starts the update at once', () async {
      final u = updater();
      await u.checkNow();
      expect(u.note, UpdateNote.none);
      expect(installed, hasLength(1));
      expect(u.shown?.stage, UpdateStage.installing);
      // The look, and then its forgetting: the new app looks at once.
      expect(saved, [clock, DateTime.fromMillisecondsSinceEpoch(0)]);
      expect(asks, 1, reason: 'the button asked: Yes does not ask again');
      expect(forwards, 0, reason: 'the user is looking at the app');
    });

    test('with nothing newer says that this is the latest', () async {
      published = _version('1.2.0', 3);
      final u = updater();
      await u.checkNow();
      expect(u.note, UpdateNote.latest);
      expect(u.shown, isNull);
      expect(saved, [clock]);
    });

    test('with no answer says that it can\'t check now', () async {
      published = null;
      final u = updater();
      await u.checkNow();
      expect(u.note, UpdateNote.cantCheck);
      expect(u.shown, isNull);
      expect(saved, isEmpty);
    });

    test('says that it is checking while it does', () async {
      published = _version('1.2.0', 3);
      holdAsk = Completer<void>();
      final u = updater();
      final notes = <UpdateNote>[];
      u.addListener(() => notes.add(u.note));
      final going = u.checkNow();
      expect(u.note, UpdateNote.checking);
      holdAsk!.complete();
      await going;
      expect(notes, [UpdateNote.checking, UpdateNote.latest]);
    });

    test(
      'checks at any moment: switched off, and right after a check',
      () async {
        published = _version('1.2.0', 3);
        enabled = false;
        checkedAt = clock.subtract(const Duration(minutes: 1));
        final u = updater();
        await u.checkNow();
        expect(asks, 1);
        await u.checkNow();
        expect(asks, 2);
        published = null;
        await u.checkNow();
        await u.checkNow();
        expect(asks, 4, reason: 'no hour to wait after no answer either');
      },
    );

    test('pressed twice asks once', () async {
      published = _version('1.2.0', 3);
      holdAsk = Completer<void>();
      final u = updater();
      final first = u.checkNow();
      final second = u.checkNow();
      holdAsk!.complete();
      await Future.wait([first, second]);
      expect(asks, 1);
      expect(u.note, UpdateNote.latest);
    });

    test('pressed while the app checks by itself: one question, and the '
        'update starts without being offered first', () async {
      holdAsk = Completer<void>();
      final u = updater();
      final auto = u.check();
      final pressed = u.checkNow();
      expect(u.note, UpdateNote.checking);
      holdAsk!.complete();
      await Future.wait([auto, pressed]);
      expect(asks, 1);
      expect(downloads, 1);
      expect(installed, hasLength(1));
      expect(forwards, 0);
      expect(u.note, UpdateNote.none);
    });

    test('what it said is gone when the app next comes to the front', () async {
      published = _version('1.2.0', 3);
      final u = updater();
      await u.checkNow();
      expect(u.note, UpdateNote.latest);
      await u.cameToFront();
      expect(u.note, UpdateNote.none);
    });

    test('on a Mac opens the page of the newest version', () async {
      published = _version('1.3.0', 4, system: 'macos');
      final u = updater(system: 'macos', canInstall: false);
      await u.checkNow();
      expect(pages, 1);
      expect(u.shown, isNull);
      expect(u.note, UpdateNote.none);
    });

    test('does nothing while an update is already shown', () async {
      final u = updater();
      await u.check();
      await u.checkNow();
      expect(asks, 1);
      expect(u.shown?.stage, UpdateStage.offered);
      expect(downloads, 0);
    });
  });

  group('after an update', () {
    test('the version it goes to is remembered before the file is handed '
        'to the system', () async {
      final u = updater();
      await u.check();
      await u.accept();
      expect(u.shown!.stage, UpdateStage.installing);
      expect(target, 4);
      expect(installed, hasLength(1));
    });

    test('on a Mac too, before the page opens', () async {
      published = _version('1.3.0', 4, system: 'macos');
      final u = updater(system: 'macos', canInstall: false);
      await u.check();
      await u.accept();
      expect(pages, 1);
      expect(target, 4);
    });

    test('the first start as that version says so, once', () async {
      target = 4;
      published = _version('1.3.0', 4);
      final u = updater(version: '1.3.0', build: 4);
      await u.start();
      expect(u.shown!.stage, UpdateStage.updated);
      expect(u.shown!.version, '1.3.0');
      expect(target, isNull);
      // It does not bring a hidden window forward for it.
      expect(forwards, 0);
      u.dismiss();
      expect(u.shown, isNull);
      // The next start says nothing.
      made!.dispose();
      final next = updater(version: '1.3.0', build: 4);
      await next.start();
      expect(next.shown, isNull);
    });

    test('a start as a newer version than that says so too', () async {
      target = 4;
      published = _version('1.4.0', 5);
      final u = updater(version: '1.4.0', build: 5);
      await u.start();
      expect(u.shown!.stage, UpdateStage.updated);
      expect(u.shown!.version, '1.4.0');
    });

    test('a start as the old version says nothing, and forgets it: the '
        'update was not installed', () async {
      target = 4;
      published = _version('1.2.0', 3);
      final u = updater();
      await u.start();
      expect(u.shown, isNull);
      expect(target, isNull);
    });

    test('a start with no update begun says nothing', () async {
      published = _version('1.2.0', 3);
      final u = updater();
      await u.start();
      expect(u.shown, isNull);
      expect(targets, isEmpty);
    });

    test('an update that did not work is forgotten', () async {
      installs = false;
      final u = updater();
      await u.check();
      await u.accept();
      expect(u.shown!.stage, UpdateStage.failed);
      expect(target, isNull);
    });

    test('an update the user refused in the system is forgotten', () async {
      final u = updater();
      await u.check();
      await u.accept();
      expect(target, 4);
      u.installEnded(aborted: true);
      await pumpEventQueue();
      expect(target, isNull);
    });

    test('an update that is stopped before the file is handed over was '
        'never remembered', () async {
      holdDownload = Completer<void>();
      final u = updater();
      await u.check();
      final going = u.accept();
      await pumpEventQueue();
      u.dismiss();
      holdDownload!.complete();
      await going;
      expect(targets, isEmpty);
    });

    test('while it says so, the app does not come with a question', () async {
      target = 4;
      published = _version('1.4.0', 5);
      final u = updater(version: '1.3.0', build: 4);
      await u.start();
      expect(u.shown!.stage, UpdateStage.updated);
      expect(asks, 0);
    });
  });

  group('once the app is closed', () {
    test('nothing is told any more and the timer is gone', () async {
      published = _version('1.2.0', 3);
      final u = updater(tick: const Duration(milliseconds: 10));
      await u.start();
      var told = 0;
      u.addListener(() => told++);
      u.dispose();
      made = null;
      clock = clock.add(const Duration(days: 2));
      published = _version('1.3.0', 4);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(asks, 1);
      expect(told, 0);
    });

    test('an answer that comes after shows nothing', () async {
      holdAsk = Completer<void>();
      final u = updater();
      final going = u.check();
      u.dispose();
      made = null;
      holdAsk!.complete();
      await going;
      expect(forwards, 0);
    });
  });
}
