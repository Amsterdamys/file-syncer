import 'package:screensync/src/l10n.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/controller.dart';
import 'package:screensync/src/finder.dart';
import 'package:screensync/src/peer_client.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_runner.dart';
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

  /// What an upload does before it answers: it is handed the way to say
  /// how far it is.
  FutureOr<void> Function(void Function(int sent) say)? during;

  /// The stop signal the last upload was handed.
  CancelSignal? signal;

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

  Future<UploadOutcome> upload(
    Uri base,
    File file,
    String id, {
    void Function(int sent)? onProgress,
    CancelSignal? cancel,
  }) async {
    signal = cancel;
    await during?.call(onProgress ?? (_) {});
    await hold?.future;
    // As the real upload: stopped is stopped, whatever else would be.
    if (cancel?.cancelled ?? false) return UploadOutcome.cancelled;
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
  late SettingsStore store;
  late AppController app;
  late FakePeer peer;
  late List<FoundDevice> onWifi;
  late List<bool> awake;
  late DateTime clock;
  late int browses;

  Future<SendController> build() async {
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

  List<String> leftIn(Directory dir) => dir
      .listSync(recursive: true)
      .map((e) => e.path.substring(dir.path.length + 1))
      .toList();

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('send_controller_test');
    temp = Directory('${tmp.path}/temp')..createSync();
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
    test(
      'no target → "Choose a device to start sending.", nothing sent',
      () async {
        onWifi = [];
        final send = await build();
        final picked = File('${tmp.path}/a.pdf')..writeAsStringSync('pdf');
        await send.sendFiles([PickedFile(picked)]);
        expect(send.lastSent!.$1, 'Choose a device to start sending.');
        await send.sendText('hello');
        expect(peer.asked, isEmpty);
        expect(send.lastSent!.$1, 'Choose a device to start sending.');
        expect(leftIn(temp), isEmpty);
      },
    );

    test('sendFiles sends kind files to the target', () async {
      final send = await build();
      await send.search();
      final a = File('${tmp.path}/a.pdf')..writeAsStringSync('A');
      final b = File('${tmp.path}/b.pdf')..writeAsStringSync('B');
      await send.sendFiles([PickedFile(a), PickedFile(b)]);
      expect(peer.asked.single.$1, OfferKind.files);
      expect(peer.asked.single.$3, 'mac1');
      expect(peer.uploads, [('a.pdf', 'A'), ('b.pdf', 'B')]);
      expect(send.lastSent, ('Sent 2 to Mac.', clock));
      expect(send.lastSentOk, isTrue);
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
      expect(send.lastSent!.$1, 'Text sent to Mac.');
      expect(leftIn(temp), isEmpty);
    });

    test('a text over 1 MB is not sent: "Text is too long…"', () async {
      final send = await build();
      await send.search();
      await send.sendText('a' * (1024 * 1024 + 1));
      expect(peer.asked, isEmpty);
      expect(
        send.lastSent!.$1,
        'Text is too long. Shorten your draft in Send text and try again.',
      );
      expect(send.lastSentOk, isFalse);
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
      expect(send.lastSent!.$1, startsWith('Mac wasn’t found.'));
      expect(send.unsentText, 'Buy milk\nand bread');

      onWifi = [device('mac1', 'Mac')];
      peer.outcomes.add(UploadOutcome.networkError);
      await send.sendText(send.unsentText!);
      expect(
        send.lastSent!.$1,
        'Text wasn’t sent. Open Send text to try your draft again.',
      );
      expect(send.unsentText, 'Buy milk\nand bread');

      await send.sendText(send.unsentText!);
      expect(send.lastSent!.$1, 'Text sent to Mac.');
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
      expect(send.lastSent!.$1, 'Text sent to Mac.');
      await app.setLanguage('ru');
      expect(send.lastSent!.$1, 'Текст отправлен на Mac.');
      await app.setLanguage('sr');
      expect(send.lastSent!.$1, 'Tekst je poslat na Mac.');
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

  group('how far a send is, and stopping it', () {
    const mb = 1000 * 1000;

    PickedFile sized(String name, int bytes) {
      final file = File('${tmp.path}/$name');
      final raf = file.openSync(mode: FileMode.write);
      raf.truncateSync(bytes);
      raf.closeSync();
      return PickedFile(file);
    }

    test('while a file goes out the screen knows how far it is; before and '
        'after there is nothing to show', () async {
      final send = await build();
      await send.search();
      expect(send.progress, isNull);
      peer.hold = Completer<void>();
      peer.during = (say) => say(2 * mb);
      final sending = send.sendFiles([sized('a.bin', 10 * mb)]);
      await pumpEventQueue();
      final shown = send.progress!;
      expect((shown.done, shown.total), (2 * mb, 10 * mb));
      expect(shown.fraction, 0.2);
      // Too early to name a speed.
      expect((shown.speed, shown.left), (null, null));
      peer.hold!.complete();
      await sending;
      expect(send.progress, isNull);
    });

    test('once two seconds have passed it names the speed and the time '
        'left', () async {
      final send = await build();
      await send.search();
      peer.hold = Completer<void>();
      peer.during = (say) {
        say(0);
        clock = clock.add(const Duration(seconds: 2));
        say(4 * mb);
      };
      final sending = send.sendFiles([sized('a.bin', 10 * mb)]);
      await pumpEventQueue();
      final shown = send.progress!;
      expect(shown.speed, 2 * mb);
      expect(shown.left, const Duration(seconds: 3));
      expect(
        shown.line(en),
        '40% · 4.0 MB of 10.0 MB · 2.0 MB/s · less than a minute left',
      );
      peer.hold!.complete();
      await sending;
    });

    test('the screen is not told more than five times a second, however '
        'often the network takes a piece', () async {
      final send = await build();
      await send.search();
      peer.hold = Completer<void>();
      var told = 0;
      peer.during = (say) {
        send.addListener(() => told++);
        for (var i = 1; i <= 1000; i++) {
          say(i * 1000);
        }
        clock = clock.add(const Duration(milliseconds: 250));
        say(2 * mb);
      };
      final sending = send.sendFiles([sized('a.bin', 10 * mb)]);
      await pumpEventQueue();
      // The thousand came in the same instant as the file's start, which
      // was told; then a quarter of a second passed.
      expect(told, 1);
      // What it shows is the latest all the same.
      expect(send.progress!.done, 2 * mb);
      peer.hold!.complete();
      await sending;
    });

    test('Cancel stops the send: the upload is told, the status says so, '
        'and the device may sleep again', () async {
      final send = await build();
      await send.search();
      expect(send.canCancel, isFalse);
      peer.hold = Completer<void>();
      final sending = send.sendFiles([sized('a.bin', mb), sized('b.bin', mb)]);
      await pumpEventQueue();
      expect(send.canCancel, isTrue);
      expect(peer.signal!.cancelled, isFalse);

      send.cancel();

      expect(peer.signal!.cancelled, isTrue);
      peer.hold!.complete();
      await sending;
      expect(send.running, isFalse);
      expect(send.canCancel, isFalse);
      expect(send.progress, isNull);
      expect(send.lastSent!.$1, 'Cancelled. Nothing was sent.');
      expect(send.lastSentOk, isFalse);
      expect(peer.uploads, isEmpty);
      expect(awake, [true, false]);
    });

    test('Cancel with nothing under way does nothing, and does not stop '
        'the next send', () async {
      final send = await build();
      await send.search();
      send.cancel();
      await send.sendFiles([sized('a.bin', 10)]);
      expect(send.lastSentOk, isTrue);
      send.cancel();
      await send.sendFiles([sized('b.bin', 10)]);
      expect(send.lastSentOk, isTrue);
      expect(peer.uploads.map((u) => u.$1), ['a.bin', 'b.bin']);
    });

    test('a text can be stopped too, and stays to be sent again', () async {
      final send = await build();
      await send.search();
      peer.hold = Completer<void>();
      final sending = send.sendText('do not lose me');
      await pumpEventQueue();
      send.cancel();
      peer.hold!.complete();
      await sending;
      expect(send.unsentText, 'do not lose me');
      expect(send.lastSentOk, isFalse);
    });
  });
}
