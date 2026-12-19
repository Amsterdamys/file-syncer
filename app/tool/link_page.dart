/// Shares files by link from a terminal, with the page and the server of
/// the app: to look at the page in a real browser, which no test does.
///
///     cd app && dart run tool/link_page.dart [--minutes 10] [--host h] file…
///
/// A folder is shared as its files, each named with where it lies, as the
/// app does. It prints the link and the code, says what happens, and stops with
/// Ctrl-C. Without a file it shares three it makes itself.
library;

import 'dart:io';
import 'dart:math';

import 'package:screensync/src/link_web.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

Future<void> main(List<String> args) async {
  var minutes = 10;
  var host = '127.0.0.1';
  final paths = <(String path, String name)>[];
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--minutes':
        minutes = int.parse(args[++i]);
      case '--host':
        host = args[++i];
      default:
        if (Directory(args[i]) case final folder when folder.existsSync()) {
          final above = folder.absolute.parent.path.length + 1;
          for (final one in folder.absolute.listSync(recursive: true)) {
            if (one is File) paths.add((one.path, one.path.substring(above)));
          }
        } else {
          paths.add((args[i], File(args[i]).uri.pathSegments.last));
        }
    }
  }
  Directory? made;
  if (paths.isEmpty) {
    made = Directory.systemTemp.createTempSync('link_page');
    final random = Random(1);
    for (final (name, bytes) in [
      ('Notes.txt', 1200),
      ('Report.pdf', 700 * 1000),
      ('Film.mp4', 30 * 1000 * 1000),
    ]) {
      final file = File('${made.path}/$name')
        ..writeAsBytesSync([
          for (var i = 0; i < bytes; i++) random.nextInt(256),
        ]);
      paths.add((file.path, name));
    }
  }
  final web = linkWebPage(
    html: File(kLinkPageAsset).readAsStringSync(),
    cipher: File(kLinkCipherAsset).readAsStringSync(),
  );
  final secret = LinkSecret.random();
  final code = newCode();
  final server = await LinkServer.start(
    files: [
      for (final (path, name) in paths)
        if (File(path).statSync() case final stat)
          LinkFile(
            path: path,
            name: name,
            bytes: stat.size,
            changed: stat.modified,
          ),
    ],
    secret: secret,
    code: code,
    page: web.page,
    policy: web.policy,
    from: 'MacBook Pro',
    openFor: Duration(minutes: minutes),
    onEvent: stdout.writeln,
  );
  stdout.writeln(
    '${linkTo(host, server.port, secret.link)}\n${spacedCode(code)}',
  );
  await ProcessSignal.sigint.watch().first;
  await server.close();
  made?.deleteSync(recursive: true);
  exit(0);
}
