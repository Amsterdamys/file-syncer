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

  group('whether the app updates itself', () {
    test('the published app does, from the releases', () {
      expect(updatesItself(published: true, fromStore: false), isTrue);
    });

    test('an app from a store does not: the store updates it, and forbids '
        'an app to install a newer version of itself', () {
      expect(updatesItself(published: true, fromStore: true), isFalse);
    });

    test('an app somebody built themselves does not', () {
      expect(updatesItself(published: false, fromStore: false), isFalse);
      expect(updatesItself(published: false, fromStore: true), isFalse);
    });

    test('the app as it is built by default is not the one for a store: '
        'only the packaging for a store says so', () {
      expect(kFromStore, isFalse);
    });
  });

  test('the version the app knows of itself is the one it is built with', () {
    final line = File('pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((line) => line.startsWith('version:'));
    expect(line, 'version: $kAppVersion+$kAppBuild');
  });
}
