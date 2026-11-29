import 'package:screensync/src/l10n.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync/src/scanner.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/sent_lists.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync_protocol/protocol.dart';

import 'fakes.dart';

FoundDevice device(String id, String name, [String host = '192.168.1.23']) =>
    FoundDevice(
      peer: Peer(id: id, name: name),
      address: Uri.parse('http://$host:8765'),
    );

/// The other device: accepts every request and records what it was sent.
class FakePeer {
  FakePeer(this.who);

  final Peer who;
  final asked = <(OfferKind, Peer, String?, int)>[];
  final uploads = <(String name, String content)>[];

  /// What each upload answers; `saved` once used up.
  final outcomes = <UploadOutcome>[];

  /// When set, every upload waits for it.
  Completer<void>? hold;

  /// When set, a request throws.
  bool broken = false;

  Future<OfferReply?> offer(
    Uri base, {
    required int count,
    required int bytes,
    required OfferKind kind,
    required Peer from,
    String? to,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    if (broken) throw StateError('boom');
    asked.add((kind, from, to, count));
    return OfferReply(OfferState.accepted, 'r${asked.length}', who);
  }

  Future<OfferState?> check(Uri base, String id) async => OfferState.accepted;

  Future<void> done(Uri base, String id) async {}

  Future<UploadOutcome> upload(Uri base, File file, String id) async {
    await hold?.future;
    final outcome = outcomes.isEmpty
        ? UploadOutcome.saved
        : outcomes.removeAt(0);
    if (outcome == UploadOutcome.saved) {
      uploads.add((fileName(file), utf8.decode(file.readAsBytesSync())));
    }
    return outcome;
  }
}

void main() {
  const mac = Peer(id: 'mac1', name: 'Mac');
  late Directory tmp;
  late Directory temp;
  late Directory shots;
  late SettingsStore store;
  late AppController app;
  late FakePeer peer;
  late List<FoundDevice> onWifi;
  late List<bool> awake;
  late DateTime clock;
  late int browses;

  Future<SendController> build({bool phone = false}) async {
    app = AppController(
      store: store,
      shell: FakeShell(),
      loginItem: null,
      announcer: FakeAnnouncer(),
      secret: 't0k',
      port: 0,
      address: InternetAddress.loopbackIPv4,
      log: (_) {},
    );
    await app.start();
    final send = SendController(
      app: app,
      browse: () {
        browses++;
        return Stream.fromIterable(onWifi);
      },
      runner: SendRunner(
        me: () => const Peer(id: 'me1', name: 'This phone'),
        strings: () => en,
        find: (id) async =>
            onWifi.where((d) => d.peer.id == id).firstOrNull?.address,
        offer: peer.offer,
        check: peer.check,
        done: peer.done,
        upload: peer.upload,
      ),
      tempDir: temp,
      sentLists: phone
          ? SentLists(Directory('${tmp.path}/state')..createSync())
          : null,
      screenshots: phone ? shots : null,
      now: () => clock,
      keepAwake: awake.add,
      searchFor: const Duration(milliseconds: 50),
    );
    addTearDown(() async {
      send.dispose();
      await app.close();
    });
    return send;
  }

  File shot(String name, {int ageMinutes = 5}) => File('${shots.path}/$name')
    ..writeAsStringSync(name)
    ..setLastModifiedSync(clock.subtract(Duration(minutes: ageMinutes)));

  List<String> leftIn(Directory dir) => dir
      .listSync(recursive: true)
      .map((e) => e.path.substring(dir.path.length + 1))
      .toList();

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('send_controller_test');
    temp = Directory('${tmp.path}/temp')..createSync();
    shots = Directory('${tmp.path}/Screenshots')..createSync();
    store = SettingsStore(
      File('${tmp.path}/settings.json'),
      defaultFolder: '${tmp.path}/in',
      defaultName: () async => 'This phone',
      newId: () => 'me1',
    );
    peer = FakePeer(mac);
    onWifi = [device('mac1', 'Mac')];
    awake = [];
    browses = 0;
    clock = DateTime(2026, 11, 29, 12, 30, 5);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  group('choosing', () {
    test('search lists the found devices without this one', () async {
      onWifi = [
        device('me1', 'This phone'),
        device('mac1', 'Mac'),
        device('pc2', 'PC'),
      ];
      final send = await build();
      final states = <bool>[];
      send.addListener(() => states.add(send.searching));
      await send.search();
      expect(send.devices.map((d) => d.peer.id), ['mac1', 'pc2']);
      expect(states.first, isTrue);
      expect(send.searching, isFalse);
    });

    test('one device and nothing chosen → it is chosen and saved', () async {
      final send = await build();
      await send.search();
      expect(send.target!.id, 'mac1');
      final saved = (await store.load()).target!;
      expect(
        (saved.id, saved.name, '${saved.address}'),
        ('mac1', 'Mac', 'http://192.168.1.23:8765'),
      );
    });

    test('two devices and nothing chosen → nothing is chosen', () async {
      onWifi = [device('mac1', 'Mac'), device('pc2', 'PC')];
      final send = await build();
      await send.search();
      expect(send.target, isNull);
    });

    test('one device found while another is chosen → the choice '
        'stays', () async {
      final send = await build();
      await send.choose(device('pc2', 'PC'));
      await send.search();
      expect(send.target!.id, 'pc2');
    });

    test('the chosen device found under a new name or address → the saved '
        'one follows', () async {
      final send = await build();
      await send.search();
      onWifi = [device('mac1', 'Desk', '192.168.1.99')];
      await send.search();
      expect(send.target!.name, 'Desk');
      expect('${send.target!.address}', 'http://192.168.1.99:8765');
      expect((await store.load()).target!.name, 'Desk');
    });

    test('the chosen device not found now stays chosen', () async {
      final send = await build();
      await send.search();
      onWifi = [];
      await send.search();
      expect(send.devices, isEmpty);
      expect(send.target!.id, 'mac1');
    });

    test('a second search while one runs doesn\'t start another', () async {
      final send = await build();
      await Future.wait([send.search(), send.search()]);
      expect(browses, 1);
    });
  });

  group('sending', () {
    test('no target → "Choose a device first", nothing sent', () async {
      onWifi = [];
      final send = await build(phone: true);
      shot('a.png');
      final picked = File('${tmp.path}/a.pdf')..writeAsStringSync('pdf');
      await send.sendFiles([PickedFile(picked)]);
      expect(send.lastSent!.$1, 'Choose a device first');
      await send.sendText('hello');
      await send.sync();
      expect(peer.asked, isEmpty);
      expect(send.lastSent!.$1, 'Choose a device first');
      expect(leftIn(temp), isEmpty);
    });

    test('sendFiles sends kind files to the target', () async {
      final send = await build();
      await send.search();
      final a = File('${tmp.path}/a.pdf')..writeAsStringSync('A');
      final b = File('${tmp.path}/b.pdf')..writeAsStringSync('B');
      await send.sendFiles([PickedFile(a), PickedFile(b)]);
      expect(peer.asked.single.$1, OfferKind.files);
      expect(peer.asked.single.$3, 'mac1');
      expect(peer.uploads, [('a.pdf', 'A'), ('b.pdf', 'B')]);
      expect(send.lastSent, ('Sent 2', clock));
      expect(send.running, isFalse);
      expect(send.sending, isNull);
    });

    test('no files picked → nothing happens', () async {
      final send = await build();
      await send.search();
      await send.sendFiles([]);
      expect(peer.asked, isEmpty);
      expect(send.lastSent, isNull);
    });

    test('temporary files are deleted after sending, others are '
        'not', () async {
      final send = await build();
      await send.search();
      final own = File('${tmp.path}/keep.pdf')..writeAsStringSync('K');
      final copy = File('${temp.path}/copy.pdf')..writeAsStringSync('C');
      await send.sendFiles([
        PickedFile(own),
        PickedFile(copy, temporary: true),
      ]);
      expect(own.existsSync(), isTrue);
      expect(copy.existsSync(), isFalse);
    });

    test('temporary files are deleted when there is no target, too', () async {
      onWifi = [];
      final send = await build();
      final copy = File('${temp.path}/copy.pdf')..writeAsStringSync('C');
      await send.sendFiles([PickedFile(copy, temporary: true)]);
      expect(copy.existsSync(), isFalse);
    });

    test('sendText sends one file named after the moment, with the text in '
        'UTF-8, and leaves nothing behind', () async {
      final send = await build();
      await send.search();
      await send.sendText('Привет, мир\nline 2 📱');
      expect(peer.asked.single.$1, OfferKind.text);
      expect(peer.asked.single.$4, 1);
      expect(peer.uploads.single, (
        'Text 2026-11-29 12.30.05.txt',
        'Привет, мир\nline 2 📱',
      ));
      expect(send.lastSent!.$1, 'Text sent');
      expect(leftIn(temp), isEmpty);
    });

    test('a text over 1 MB is not sent: "Text is too long to send"', () async {
      final send = await build();
      await send.search();
      await send.sendText('a' * (1024 * 1024 + 1));
      expect(peer.asked, isEmpty);
      expect(send.lastSent!.$1, 'Text is too long to send');
      expect(leftIn(temp), isEmpty);
    });

    test('a text that could not be sent is kept for the next try, and '
        'let go once it is sent', () async {
      final send = await build();
      await send.search();
      expect(send.unsentText, isNull);
      onWifi = [];
      await app.setTarget(const SavedDevice(id: 'mac1', name: 'Mac'));
      await send.sendText('Buy milk\nand bread');
      expect(send.lastSent!.$1, startsWith('Mac not found.'));
      expect(send.unsentText, 'Buy milk\nand bread');

      onWifi = [device('mac1', 'Mac')];
      peer.outcomes.add(UploadOutcome.networkError);
      await send.sendText(send.unsentText!);
      expect(send.lastSent!.$1, 'Text not sent');
      expect(send.unsentText, 'Buy milk\nand bread');

      await send.sendText(send.unsentText!);
      expect(send.lastSent!.$1, 'Text sent');
      expect(send.unsentText, isNull);
    });

    test('a text that is too long is kept too', () async {
      final send = await build();
      await send.search();
      final long = 'a' * (1024 * 1024 + 1);
      await send.sendText(long);
      expect(send.unsentText, long);
    });

    test('how the last send went is said in the language of now', () async {
      final send = await build();
      await send.search();
      await send.sendText('hello');
      expect(send.lastSent!.$1, 'Text sent');
      await app.setLanguage('ru');
      expect(send.lastSent!.$1, 'Текст отправлен');
      await app.setLanguage('sr');
      expect(send.lastSent!.$1, 'Tekst je poslat');
    });

    test('blank text sends nothing', () async {
      final send = await build();
      await send.search();
      await send.sendText('  \n ');
      expect(peer.asked, isEmpty);
      expect(send.lastSent, isNull);
    });

    test('a second send while one runs does nothing', () async {
      final send = await build();
      await send.search();
      peer.hold = Completer<void>();
      final a = File('${tmp.path}/a.pdf')..writeAsStringSync('A');
      final first = send.sendFiles([PickedFile(a)]);
      await pumpEventQueue();
      expect(send.running, isTrue);
      expect(send.sending, 'Sending 1 of 1…');
      await send.sendText('hello');
      expect(peer.asked, hasLength(1));
      peer.hold!.complete();
      await first;
      expect(peer.uploads.single.$1, 'a.pdf');
    });

    test('keepAwake goes on and off around a send, also when it '
        'fails', () async {
      final send = await build();
      await send.search();
      final a = File('${tmp.path}/a.pdf')..writeAsStringSync('A');
      await send.sendFiles([PickedFile(a)]);
      expect(awake, [true, false]);
      peer.broken = true;
      await send.sendFiles([PickedFile(a)]);
      expect(awake, [true, false, true, false]);
      expect(send.lastSent!.$1, 'Something went wrong. Try again.');
      expect(send.running, isFalse);
    });

    test('the address that answered is stored in the saved target', () async {
      final send = await build();
      await send.choose(device('mac1', 'Mac', '192.168.1.50'));
      onWifi = [device('mac1', 'Mac', '192.168.1.77')];
      final a = File('${tmp.path}/a.pdf')..writeAsStringSync('A');
      await send.sendFiles([PickedFile(a)]);
      expect('${send.target!.address}', 'http://192.168.1.77:8765');
      expect(
        '${(await store.load()).target!.address}',
        'http://192.168.1.77:8765',
      );
    });
  });

  group('sync', () {
    test('sends what the target hasn\'t got and marks only saved '
        'files', () async {
      final send = await build(phone: true);
      shot('a.png', ageMinutes: 3);
      shot('b.png', ageMinutes: 2);
      shot('c.png', ageMinutes: 1);
      await send.search();
      expect(send.notSynced, 3);
      peer.outcomes.addAll([UploadOutcome.saved, UploadOutcome.failed]);
      await send.sync();
      expect(peer.asked.single.$1, OfferKind.sync);
      expect(peer.uploads.map((u) => u.$1), ['a.png', 'c.png']);
      expect(send.lastSent!.$1, 'Sent 2, failed 1');
      expect(send.notSynced, 1);

      await send.sync();
      expect(peer.uploads.map((u) => u.$1), ['a.png', 'c.png', 'b.png']);
      expect(send.notSynced, 0);
      await send.sync();
      expect(send.lastSent!.$1, 'Nothing to sync');
    });

    test('after choosing another device, notSynced counts everything '
        'again', () async {
      onWifi = [device('mac1', 'Mac'), device('pc2', 'PC')];
      final send = await build(phone: true);
      shot('a.png');
      shot('b.png');
      await send.search();
      await send.choose(send.devices.first);
      await send.sync();
      expect(send.notSynced, 0);
      await send.choose(send.devices.last);
      expect(send.notSynced, 2);
      await send.choose(send.devices.first);
      expect(send.notSynced, 0);
    });

    test('with nothing chosen, everything counts as not synced', () async {
      onWifi = [];
      final send = await build(phone: true);
      shot('a.png');
      await send.recount();
      expect(send.notSynced, 1);
    });

    test('a computer has no sync: notSynced stays null, sync does '
        'nothing', () async {
      final send = await build();
      await send.search();
      await send.recount();
      await send.sync();
      expect(send.notSynced, isNull);
      expect(peer.asked, isEmpty);
    });
  });
}
