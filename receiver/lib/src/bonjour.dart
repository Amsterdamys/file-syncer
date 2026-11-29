import 'dart:io';

import 'package:screensync_protocol/protocol.dart';

/// The arguments that make `dns-sd` announce a device: instance [name]
/// (the device's id), [port], and [txt] as `key=value` attributes.
List<String> dnsSdArguments({
  required int port,
  required String name,
  Map<String, String> txt = const {},
}) => [
  '-R',
  name,
  kServiceType,
  'local',
  '$port',
  for (final entry in txt.entries) '${entry.key}=${entry.value}',
];

/// Announces a device on the local network with macOS's built-in Bonjour,
/// by running `dns-sd -R`. The registration lasts as long as the process.
Future<Process> advertise({
  required int port,
  required String name,
  Map<String, String> txt = const {},
}) => Process.start(
  '/usr/bin/dns-sd',
  dnsSdArguments(port: port, name: name, txt: txt),
);
