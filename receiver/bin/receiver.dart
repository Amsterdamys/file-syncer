import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/token.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

/// Run by the launchd daemon: `screensync-receiver <destination folder>`.
Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln('usage: screensync-receiver <destination folder>');
    exit(64);
  }
  final server = await startReceiver(
    destDir: Directory(args.single),
    token: kToken,
    log: _log,
  );
  _log('listening on port ${server.port}, saving to ${args.single}');

  final dnsSd = await advertise(port: server.port);
  for (final output in [dnsSd.stdout, dnsSd.stderr]) {
    output
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) => _log('dns-sd: $line'));
  }
  ProcessSignal.sigterm.watch().listen((_) {
    dnsSd.kill();
    exit(0);
  });

  // Without the announcement the phone can't find the Mac: exit and let
  // launchd start everything again.
  final code = await dnsSd.exitCode;
  _log('dns-sd exited with code $code');
  exit(1);
}

void _log(String message) =>
    stdout.writeln('${DateTime.now().toIso8601String()} $message');
