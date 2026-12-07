import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/version.dart';

void main() {
  group('whether this is the published app', () {
    test('the mark of a key is the start of its SHA-256', () {
      expect(keyMark('abc'), 'ba7816bf8f01');
    });

    test('the mark the app knows is the one the release scripts check', () {
      expect(
        kPublishedMark,
        File('../tool/release_key_mark.txt').readAsStringSync().trim(),
      );
    });

    test('an app built with a key of its own is not: it must not replace '
        'itself with the published one, which could not talk to its '
        'devices', () {
      expect(isPublishedBuild('0123456789abcdef'), isFalse);
      expect(isPublishedBuild(''), isFalse);
    });
  });

  test('the version the app knows of itself is the one it is built with', () {
    final line = File('pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((line) => line.startsWith('version:'));
    expect(line, 'version: $kAppVersion+$kAppBuild');
  });
}
