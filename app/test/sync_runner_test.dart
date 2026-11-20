import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/last_address.dart';
import 'package:screensync/src/scanner.dart';
import 'package:screensync/src/sent_list.dart';
import 'package:screensync/src/sync_runner.dart';
import 'package:screensync/src/uploader.dart';

/// Stands in for Bonjour and the network: answers uploads from [outcomes] in
/// order and records every call.
class FakeNet {
  FakeNet({this.found, this.outcomes = const [], this.unreachable = const {}});

  final Uri? found;
  final List<UploadOutcome> outcomes;

  /// Uploads to these addresses fail with a network error and use up no
  /// outcome.
  final Set<Uri> unreachable;
  int discoverCalls = 0;
  final uploads = <(Uri, String)>[];
  int _answered = 0;

  Future<Uri?> discover() async {
    discoverCalls++;
    return found;
  }

  Future<UploadOutcome> upload(Uri base, File file) async {
    uploads.add((base, fileName(file)));
    if (unreachable.contains(base)) return UploadOutcome.networkError;
    return outcomes[_answered++];
  }
}

void main() {
  const saved = UploadOutcome.saved;
  const failed = UploadOutcome.failed;
  const networkError = UploadOutcome.networkError;
  final mac = Uri.parse('http://192.168.1.23:8765');
  final oldMac = Uri.parse('http://192.168.1.50:8765');

  late Directory tmp;
  late File sentFile;
  late SentList sentList;
  late LastAddress lastAddress;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('sync_runner_test');
    sentFile = File('${tmp.path}/sent.txt');
    sentList = await SentList.load(sentFile);
    lastAddress = LastAddress(File('${tmp.path}/last_mac.txt'));
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  List<File> files(List<String> names) =>
      [for (final n in names) File('${tmp.path}/$n')];

  SyncRunner runnerFor(FakeNet net) => SyncRunner(
        discover: net.discover,
        upload: net.upload,
        sentList: sentList,
        lastAddress: lastAddress,
      );

  test('no files → Nothing to sync; discover not called', () async {
    final net = FakeNet(found: mac);
    final result = await runnerFor(net).run([]);
    expect(result.message, 'Nothing to sync');
    expect(net.discoverCalls, 0);
  });

  test('all saved → marked, address remembered, progress reported', () async {
    final net = FakeNet(found: mac, outcomes: [saved, saved, saved]);
    final progress = <(int, int)>[];
    final result = await runnerFor(net).run(
      files(['a.jpg', 'b.jpg', 'c.jpg']),
      onProgress: (current, total) => progress.add((current, total)),
    );
    expect(result.message, 'Sent 3');
    expect(net.uploads, [(mac, 'a.jpg'), (mac, 'b.jpg'), (mac, 'c.jpg')]);
    final reloaded = await SentList.load(sentFile);
    expect(reloaded.length, 3);
    expect(reloaded.contains('c.jpg'), isTrue);
    expect(await lastAddress.read(), mac);
    expect(progress, [(1, 3), (2, 3), (3, 3)]);
  });

  test('Bonjour finds nothing → the last address is used', () async {
    await lastAddress.write(oldMac);
    final net = FakeNet(found: null, outcomes: [saved]);
    final result = await runnerFor(net).run(files(['a.jpg']));
    expect(result.message, 'Sent 1');
    expect(net.uploads, [(oldMac, 'a.jpg')]);
  });

  test('discovered address unreachable → retries with the last address',
      () async {
    await lastAddress.write(oldMac);
    final net =
        FakeNet(found: mac, unreachable: {mac}, outcomes: [saved, saved]);
    final result = await runnerFor(net).run(files(['a.jpg', 'b.jpg']));
    expect(result.message, 'Sent 2');
    expect(
      net.uploads,
      [(mac, 'a.jpg'), (oldMac, 'a.jpg'), (oldMac, 'b.jpg')],
    );
  });

  test('last address equals the discovered one → no second try', () async {
    await lastAddress.write(mac);
    final net = FakeNet(found: mac, unreachable: {mac});
    final result = await runnerFor(net).run(files(['a.jpg']));
    expect(result.message, 'Mac not found');
    expect(net.uploads, hasLength(1));
  });

  test('nothing found, no last address → Mac not found', () async {
    final net = FakeNet(found: null);
    final result = await runnerFor(net).run(files(['a.jpg']));
    expect(result.message, 'Mac not found');
    expect(net.uploads, isEmpty);
    expect(sentList.contains('a.jpg'), isFalse);
  });

  test('a failed file is skipped and stays unsent', () async {
    final net = FakeNet(found: mac, outcomes: [saved, failed, saved]);
    final result = await runnerFor(net).run(files(['a.jpg', 'b.jpg', 'c.jpg']));
    expect(result.message, 'Sent 2, failed 1');
    expect(net.uploads, hasLength(3));
    expect(sentList.contains('b.jpg'), isFalse);
    expect(sentList.contains('c.jpg'), isTrue);
  });

  test('connection lost mid-run stops, keeps earlier marks', () async {
    final net = FakeNet(found: mac, outcomes: [saved, networkError, saved]);
    final result = await runnerFor(net).run(files(['a.jpg', 'b.jpg', 'c.jpg']));
    expect(result.message, 'Sent 1 of 3, stopped: connection lost');
    expect(net.uploads, hasLength(2));
    expect(sentList.contains('a.jpg'), isTrue);
    expect(sentList.contains('b.jpg'), isFalse);
  });

  test('unreachable from the first file → Mac not found', () async {
    final net = FakeNet(found: mac, outcomes: [networkError]);
    final result = await runnerFor(net).run(files(['a.jpg', 'b.jpg']));
    expect(result.message, 'Mac not found');
    expect(net.uploads, hasLength(1));
    expect(await lastAddress.read(), isNull);
  });
}
