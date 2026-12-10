import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/update_info.dart';
import 'package:screensync/src/update_install.dart';
import 'package:screensync/src/update_source.dart';
import 'package:screensync/src/updater.dart';

import 'fakes.dart';

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('update_install_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  group('on Windows', () {
    test('the installer is started without its windows, apart from the '
        'app, and told to start the app again', () async {
      final started = <(String, List<String>, ProcessStartMode)>[];
      final setup = File('${tmp.path}/FileSyncer-windows-setup.exe');
      final ok = await installOnWindows(
        setup,
        start: (exe, arguments, {mode = ProcessStartMode.normal}) async {
          started.add((exe, arguments, mode));
          return Process.start('/usr/bin/true', const []);
        },
      );
      expect(ok, isTrue);
      final (exe, arguments, mode) = started.single;
      expect(exe, setup.path);
      expect(arguments, [
        '/VERYSILENT',
        '/SUPPRESSMSGBOXES',
        '/NORESTART',
        '/SP-',
        '/RELAUNCH=1',
      ]);
      // The installer ends the app; it must not end with it.
      expect(mode, ProcessStartMode.detached);
    });

    test('an installer that can\'t be started: it did not work', () async {
      final lines = <String>[];
      final ok = await installOnWindows(
        File('${tmp.path}/none.exe'),
        start: (exe, arguments, {mode = ProcessStartMode.normal}) =>
            throw const ProcessException('none.exe', []),
        log: lines.add,
      );
      expect(ok, isFalse);
      expect(lines, hasLength(1));
    });
  });

  group('on a Mac', () {
    test('the page is opened in the browser', () async {
      final ran = <(String, List<String>)>[];
      await openOnMac(
        Uri.parse('https://example.org/releases/latest'),
        run: (exe, arguments) async {
          ran.add((exe, arguments));
          return ProcessResult(1, 0, '', '');
        },
      );
      expect(ran.single.$1, '/usr/bin/open');
      expect(ran.single.$2, ['https://example.org/releases/latest']);
    });
  });

  group('what an earlier download left behind', () {
    test('is cleared away, folder and all', () async {
      final dir = Directory('${tmp.path}/update')..createSync();
      File('${dir.path}/FileSyncer-android.apk').writeAsStringSync('old');
      File('${dir.path}/FileSyncer-android.apk.part').writeAsStringSync('o');
      await clearDownloads(dir);
      expect(dir.existsSync(), isFalse);
    });

    test('that is not there is no trouble', () async {
      await clearDownloads(Directory('${tmp.path}/never'));
    });
  });

  group('the updater as the app has it', () {
    late HttpServer server;

    /// Where the played releases are; still their address when the
    /// server is gone.
    late String from;
    late FakeApp app;
    late FakeSend send;
    late List<int> seed;
    late List<File> installed;
    final content = utf8.encode('the new installer ' * 2000);
    Updater? made;

    Future<void> publishVersion(
      String version,
      int build, {
      Map<String, List<String>> news = const {},
    }) async {
      final info = UpdateInfo(
        version: version,
        build: build,
        files: {
          'windows': UpdateFile(
            name: 'FileSyncer-windows-setup.exe',
            bytes: content.length,
            sha256: '${sha256.convert(content)}',
          ),
        },
        news: news,
      );
      final bytes = info.encode();
      final signature = utf8.encode(await sign(bytes, seed));
      final pages = <String, List<int>>{
        '/releases/latest/download/update.json': bytes,
        '/releases/latest/download/update.json.sig': signature,
        '/releases/download/v$version/FileSyncer-windows-setup.exe': content,
      };
      server.listen((request) async {
        final page = pages[request.uri.path];
        if (page == null) {
          request.response.statusCode = HttpStatus.notFound;
        } else {
          request.response.add(page);
        }
        await request.response.close();
      });
    }

    Future<Updater> updater({Future<void> Function()? bringForward}) async =>
        made = makeUpdater(
          app: app,
          send: send,
          system: 'windows',
          downloads: Directory('${tmp.path}/update'),
          install: (file) async {
            installed.add(file);
            return true;
          },
          bringForward: bringForward,
          source: UpdateSource(from: from, key: await publicKeyOf(seed)),
          build: 3,
          log: (_) {},
        );

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      from = 'http://127.0.0.1:${server.port}/releases/';
      app = FakeApp(windows: true);
      send = FakeSend(app);
      seed = List.generate(32, (i) => 200 - i);
      installed = [];
      made = null;
    });

    tearDown(() async {
      made?.dispose();
      send.dispose();
      await server.close(force: true);
    });

    test('what the published version says is new comes with the question, '
        'out of the signed file', () async {
      const news = {
        'en': ['Copy a text from its notification', 'Faster search'],
        'ru': ['Копирование текста из уведомления', 'Быстрый поиск'],
        'sr': ['Kopiranje teksta iz obaveštenja', 'Brža pretraga'],
      };
      await publishVersion('1.3.0', 4, news: news);
      final u = await updater();
      await u.start();
      expect(u.shown?.stage, UpdateStage.offered);
      expect(u.shown?.news, news);
      // And the update itself goes as it always did.
      await u.accept();
      expect(u.shown?.stage, UpdateStage.installing);
      expect(installed.single.readAsBytesSync(), content);
    });

    test('finds the published version, and Yes brings its file, checked, '
        'to the installer', () async {
      await publishVersion('1.3.0', 4);
      var forwards = 0;
      final u = await updater(bringForward: () async => forwards++);
      // What an earlier run left is gone before anything else.
      final old = File('${tmp.path}/update/old.part')
        ..createSync(recursive: true);
      await u.start();
      expect(old.existsSync(), isFalse);
      expect(u.shown?.stage, UpdateStage.offered);
      expect(u.shown?.version, '1.3.0');
      expect(forwards, 1);
      expect(app.settings.updateCheckedAt, isNotNull);

      await u.accept();
      expect(u.shown?.stage, UpdateStage.installing);
      final file = installed.single;
      expect(file.path, '${tmp.path}/update/FileSyncer-windows-setup.exe');
      expect(file.readAsBytesSync(), content);
    });

    test('the version it asks about is written into the settings, and the '
        'app started again the same day looks and is quiet', () async {
      await publishVersion('1.3.0', 4);
      final first = await updater();
      await first.start();
      expect(first.shown?.stage, UpdateStage.offered);
      expect(app.calls, ['setUpdateChecked', 'setUpdateOffered 4']);
      expect(app.settings.updateOffered?.$1, 4);
      first.dispose();
      // Three hours on, the app is started again.
      app.current = app.current.copyWith(
        updateCheckedAt: DateTime.now().subtract(const Duration(hours: 3)),
        updateOffered: (4, DateTime.now().subtract(const Duration(hours: 3))),
      );
      var forwards = 0;
      final u = await updater(bringForward: () async => forwards++);
      await u.start();
      expect(app.calls, [
        'setUpdateChecked',
        'setUpdateOffered 4',
        'setUpdateChecked',
      ]);
      expect(u.shown, isNull);
      expect(forwards, 0);
      // The button of the settings still takes it.
      await u.checkNow();
      expect(u.shown?.stage, UpdateStage.installing);
    });

    test('with nothing newer published says nothing', () async {
      await publishVersion('1.2.0', 3);
      final u = await updater();
      await u.start();
      expect(u.shown, isNull);
      expect(app.calls, ['setUpdateChecked']);
    });

    test('with nobody there does nothing, as if nothing was checked', () async {
      await server.close(force: true);
      final u = await updater();
      await u.start();
      expect(u.shown, isNull);
      expect(u.note, UpdateNote.none);
      expect(app.calls, isEmpty);
      expect(app.settings.updateCheckedAt, isNull);
    });

    test('does not ask by itself when the switch is off', () async {
      await publishVersion('1.3.0', 4);
      app.current = app.current.copyWith(autoUpdate: false);
      final u = await updater();
      await u.start();
      expect(u.shown, isNull);
      expect(app.calls, isEmpty);
    });

    test('does not come with its question while files are sent, received '
        'or waiting to be sent', () async {
      await publishVersion('1.3.0', 4);
      final u = await updater();
      send.busySending = true;
      await u.check();
      expect(u.shown, isNull);
      send.busySending = false;
      app.receivingLine = 'Receiving file 1 of 2…';
      await u.check();
      expect(u.shown, isNull);
      app.receivingLine = null;
      send.waits = const Waiting(
        count: 1,
        targets: ['iPad'],
        left: Duration(minutes: 5),
      );
      await u.check();
      expect(u.shown, isNull);
      expect(app.calls, isEmpty);
      send.waits = null;
      await u.check();
      expect(u.shown?.stage, UpdateStage.offered);
    });
  });
}
