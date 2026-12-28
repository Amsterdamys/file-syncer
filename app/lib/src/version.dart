/// The version of this app, as it knows it of itself.
///
/// The same two values stand in `app/pubspec.yaml` (`version: 1.2.0+3`);
/// a test holds them equal. A build made only to try the updater can be
/// given others (`--dart-define`); the packaging scripts never do that.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

/// The version as people read it, e.g. "1.2.0".
const String kAppVersion = String.fromEnvironment(
  'FS_VERSION',
  defaultValue: '2.10.0',
);

/// The number that grows with every release. A version is newer than
/// this app when its number is higher.
const int kAppBuild = int.fromEnvironment('FS_BUILD', defaultValue: 25);

/// The mark of the key that every published app carries: the first
/// twelve letters of its SHA-256, which say nothing about the key. The
/// same mark is in `tool/release_key_mark.txt`, where the packaging
/// scripts check it; a test holds the two equal.
const String kPublishedMark = '1a45aed7dd3c';

/// The mark of [key].
String keyMark(String key) =>
    '${sha256.convert(utf8.encode(key))}'.substring(0, 12);

/// Whether an app built with the key [key] is the published app.
///
/// Only that one looks for newer versions. An app somebody built
/// themselves has a key of its own and talks only to its own kind: the
/// published version is another app to it, and would cut it off from its
/// devices if it took its place.
bool isPublishedBuild(String key) => keyMark(key) == kPublishedMark;

/// Whether this app was built for a store (Google Play). A store brings
/// the newer versions itself and forbids an app to install one, so such
/// a build has no updater at all. Only `tool/package_play.sh` says so
/// (`--dart-define=FS_STORE=true`); the files published on the releases
/// page are built without it and update themselves as before.
const bool kFromStore = bool.fromEnvironment('FS_STORE');

/// Whether the app looks for newer versions of itself and installs them:
/// the published app does, unless a store does it for it.
bool updatesItself({required bool published, bool fromStore = kFromStore}) =>
    published && !fromStore;
