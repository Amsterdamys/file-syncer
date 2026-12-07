import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/update_info.dart';
import 'package:screensync/src/update_source.dart';

/// A place that publishes versions, played on this computer.
class _Published {
  _Published(this.server) : from = 'http://127.0.0.1:${server.port}/releases/' {
    server.listen(_answer);
  }

  final HttpServer server;

  /// Where its releases are; still its address when it is gone.
  final String from;

  /// What each path answers: a status and the bytes, or a function that
  /// answers by itself.
  final pages = <String, Object>{};

  /// The paths that were asked for, in order.
  final asked = <String>[];

  void put(String path, List<int> bytes) => pages['/releases/$path'] = bytes;

  Future<void> _answer(HttpRequest request) async {
    asked.add(request.uri.path);
    final page = pages[request.uri.path];
    final response = request.response;
    try {
      if (page is Future<void> Function(HttpRequest)) {
        await page(request);
        return;
      }
      if (page is List<int>) {
        response.contentLength = page.length;
        response.add(page);
      } else {
        response.statusCode = HttpStatus.notFound;
      }
      await response.close();
    } catch (_) {
      // The other side hung up: that is what some tests are about.
    }
  }
}

void main() {
  late Directory tmp;
  late _Published site;
  late List<int> seed;
  late String key;

  const version = '1.3.0';
  final content = utf8.encode('the new app, ' * 5000);
  late UpdateFile apk;
  late UpdateInfo info;

  UpdateSource source({
    Duration? timeout,
    Duration? idle,
    String? trust,
    String? from,
  }) => UpdateSource(
    from: from ?? site.from,
    key: trust ?? key,
    timeout: timeout ?? const Duration(seconds: 5),
    idle: idle ?? const Duration(seconds: 5),
  );

  Future<void> publishInfo(UpdateInfo what, {List<int>? signedWith}) async {
    final bytes = what.encode();
    site.put('latest/download/update.json', bytes);
    site.put(
      'latest/download/update.json.sig',
      utf8.encode('${await sign(bytes, signedWith ?? seed)}\n'),
    );
  }

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('update_source_test');
    site = _Published(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    seed = List.generate(32, (i) => i + 1);
    key = await publicKeyOf(seed);
    apk = UpdateFile(
      name: 'FileSyncer-android.apk',
      bytes: content.length,
      sha256: '${sha256.convert(content)}',
    );
    info = UpdateInfo(version: version, build: 4, files: {'android': apk});
    site.put('download/v$version/${apk.name}', content);
  });

  tearDown(() async {
    await site.server.close(force: true);
    tmp.deleteSync(recursive: true);
  });

  group('which version is the newest', () {
    test('is what the signed file says', () async {
      await publishInfo(info);
      final found = (await source().latest())!;
      expect(found.version, '1.3.0');
      expect(found.build, 4);
      expect(found.files['android']!.sha256, apk.sha256);
      expect(site.asked, [
        '/releases/latest/download/update.json',
        '/releases/latest/download/update.json.sig',
      ]);
    });

    test('is found behind a redirect, as GitHub answers', () async {
      await publishInfo(info);
      for (final name in ['update.json', 'update.json.sig']) {
        site.pages['/releases/elsewhere/$name'] = site.pages.remove(
          '/releases/latest/download/$name',
        )!;
        site.pages['/releases/latest/download/$name'] = (HttpRequest r) async {
          await r.response.redirect(
            Uri.parse('${site.from}elsewhere/$name'),
            status: HttpStatus.found,
          );
        };
      }
      expect((await source().latest())?.version, '1.3.0');
    });

    test('is not told by a file signed with another key', () async {
      await publishInfo(info, signedWith: List.filled(32, 9));
      expect(await source().latest(), isNull);
    });

    test(
      'is not told by a file that was changed after it was signed',
      () async {
        await publishInfo(info);
        final changed = UpdateInfo(
          version: '9.9.9',
          build: 99,
          files: info.files,
        );
        site.put('latest/download/update.json', changed.encode());
        expect(await source().latest(), isNull);
      },
    );

    test('is not told without a signature', () async {
      await publishInfo(info);
      site.pages.remove('/releases/latest/download/update.json.sig');
      expect(await source().latest(), isNull);
    });

    test('is not told when nothing is published there', () async {
      expect(await source().latest(), isNull);
    });

    test('is not told by a signed file that is no version', () async {
      final bytes = utf8.encode('{"hello": "world"}\n');
      site.put('latest/download/update.json', bytes);
      site.put(
        'latest/download/update.json.sig',
        utf8.encode(await sign(bytes, seed)),
      );
      expect(await source().latest(), isNull);
    });

    test('is not told by a file far too long to be one', () async {
      final bytes = utf8.encode(' ' * (kUpdateInfoMaxBytes + 1));
      site.put('latest/download/update.json', bytes);
      site.put(
        'latest/download/update.json.sig',
        utf8.encode(await sign(bytes, seed)),
      );
      expect(await source().latest(), isNull);
    });

    test('is not told when nobody is there: no internet', () async {
      await site.server.close(force: true);
      expect(await source().latest(), isNull);
    });

    test('is not told by a place that never answers', () async {
      final never = Completer<void>();
      addTearDown(never.complete);
      site.pages['/releases/latest/download/update.json'] = (HttpRequest r) =>
          never.future;
      final watch = Stopwatch()..start();
      expect(
        await source(timeout: const Duration(milliseconds: 300)).latest(),
        isNull,
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
    });

    test('the page of the newest version is among the releases', () {
      expect('${source().page}', '${site.from}latest');
    });
  });

  group('the file of a version', () {
    test('is fetched from the release it belongs to, whole', () async {
      final dir = Directory('${tmp.path}/update');
      final file = (await source().download(info, apk, dir))!;
      expect(file.path, '${dir.path}/FileSyncer-android.apk');
      expect(file.readAsBytesSync(), content);
      expect(site.asked, ['/releases/download/v1.3.0/FileSyncer-android.apk']);
      expect(dir.listSync(), hasLength(1));
    });

    test('says how far it is, up to all of it', () async {
      final steps = <int>[];
      await source().download(info, apk, tmp, progress: steps.add);
      expect(steps, isNotEmpty);
      expect(steps.last, content.length);
      expect(steps, orderedEquals([...steps]..sort()));
    });

    test('takes the place of one fetched earlier', () async {
      File('${tmp.path}/${apk.name}').writeAsStringSync('an old one');
      final file = (await source().download(info, apk, tmp))!;
      expect(file.readAsBytesSync(), content);
    });

    test('with other content than was signed is not kept', () async {
      final other = [...content]..[100] ^= 1;
      site.put('download/v$version/${apk.name}', other);
      expect(await source().download(info, apk, tmp), isNull);
      expect(tmp.listSync(), isEmpty);
    });

    test('shorter or longer than was signed is not kept', () async {
      site.put('download/v$version/${apk.name}', content.sublist(1));
      expect(await source().download(info, apk, tmp), isNull);
      site.put('download/v$version/${apk.name}', [...content, 0]);
      expect(await source().download(info, apk, tmp), isNull);
      expect(tmp.listSync(), isEmpty);
    });

    test('that goes on beyond its size is cut off there', () async {
      // No length given, and no end for as long as the test runs: only a
      // download that stops by itself ever comes back.
      var over = false;
      addTearDown(() => over = true);
      site.pages['/releases/download/v$version/${apk.name}'] =
          (HttpRequest r) async {
            try {
              while (!over) {
                r.response.add(content);
                await r.response.flush();
                await Future<void>.delayed(const Duration(milliseconds: 1));
              }
              await r.response.close();
            } catch (_) {}
          };
      expect(await source().download(info, apk, tmp), isNull);
      expect(tmp.listSync(), isEmpty);
    });

    test('that is not published is nothing', () async {
      site.pages.clear();
      expect(await source().download(info, apk, tmp), isNull);
      expect(tmp.listSync(), isEmpty);
    });

    test('that breaks off on the way is not kept', () async {
      // A server that hangs up after the first thousand bytes.
      final raw = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(raw.close);
      raw.listen((socket) async {
        socket.listen((_) {}, onError: (_) {});
        socket.write(
          'HTTP/1.1 200 OK\r\nContent-Length: ${content.length}\r\n\r\n',
        );
        socket.add(content.sublist(0, 1000));
        await socket.flush();
        socket.destroy();
      });
      final watch = Stopwatch()..start();
      expect(
        await source(from: 'http://127.0.0.1:${raw.port}/releases/')
            .download(info, apk, tmp),
        isNull,
      );
      // Noticed at once, not by waiting for more.
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
      expect(tmp.listSync(), isEmpty);
    });

    test('that stalls is given up', () async {
      final never = Completer<void>();
      addTearDown(never.complete);
      site.pages['/releases/download/v$version/${apk.name}'] =
          (HttpRequest r) async {
            r.response.contentLength = content.length;
            r.response.add(content.sublist(0, 1000));
            await r.response.flush();
            await never.future;
          };
      final watch = Stopwatch()..start();
      expect(
        await source(idle: const Duration(milliseconds: 300))
            .download(info, apk, tmp),
        isNull,
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
      expect(tmp.listSync(), isEmpty);
    });

    test('is dropped when the user stops it', () async {
      var chunks = 0;
      final file = await source().download(
        info,
        apk,
        tmp,
        progress: (_) => chunks++,
        stopped: () => true,
      );
      expect(file, isNull);
      expect(chunks, 0);
      expect(tmp.listSync(), isEmpty);
    });

    test('when nobody is there is nothing: no internet', () async {
      await site.server.close(force: true);
      expect(await source().download(info, apk, tmp), isNull);
      expect(tmp.listSync(), isEmpty);
    });
  });
}
