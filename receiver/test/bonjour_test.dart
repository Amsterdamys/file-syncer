@TestOn('mac-os')
library;

import 'dart:convert';
import 'dart:io';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';
import 'package:test/test.dart';

void main() {
  test('advertise registers the service with dns-sd', () async {
    final name = 'screensync-test-$pid';
    final reg = await advertise(port: 45678, name: name);
    addTearDown(reg.kill);
    final lookup = await Process.start('/usr/bin/dns-sd', [
      '-L',
      name,
      kServiceType,
      'local',
    ]);
    addTearDown(lookup.kill);
    final hit = await lookup.stdout
        .transform(utf8.decoder)
        .firstWhere(
          (s) => s.contains('can be reached at') && s.contains(':45678'),
        )
        .timeout(const Duration(seconds: 5));
    expect(hit, contains(':45678'));
  });
}
