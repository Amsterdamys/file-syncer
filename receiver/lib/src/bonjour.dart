import 'dart:io';

import 'package:screensync_protocol/protocol.dart';

/// Announces the receiver on the local network with macOS's built-in Bonjour,
/// by running `dns-sd -R`. The registration lasts as long as the process.
Future<Process> advertise({required int port, String name = kServiceName}) =>
    Process.start('/usr/bin/dns-sd', [
      '-R',
      name,
      kServiceType,
      'local',
      '$port',
    ]);
