import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity.dart';
import 'package:screensync/src/content_file.dart';
import 'package:screensync/src/link_share.dart';
import 'package:screensync/src/shell.dart';
import 'package:screensync/src/vpn.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_receiver/screensync_receiver.dart';

import 'activity_samples.dart';
import 'fakes.dart';
import 'link_fakes.dart';

void main() {
  late Directory folder;
  late FakeApp app;
  late FakeDoors doors;
  late LinkShare links;
  late List<LocalAddress> addresses;
  late DateTime now;
  final awake = <bool>[];

  const home = LocalAddress('192.168.1.20', 'en0', NetKind.wifiOrCable);

  setUp(() {
    folder = Directory.systemTemp.createTempSync('link_share');
    app = FakeApp();
    doors = FakeDoors();
    addresses = [home];
    now = DateTime(2026, 12, 19, 12);
    awake.clear();
    links = LinkShare(
      app: app,
      page: () async => (page: 'the page', policy: 'the policy'),
      open: doors.open,
      addresses: () async => addresses,
      now: () => now,
      keepAwake: awake.add,
      lookEvery: const Duration(milliseconds: 40),
    );
  });

  tearDown(() {
    links.dispose();
    app.dispose();
    folder.deleteSync(recursive: true);
  });

  PickedFile put(
    String name, {
    int bytes = 10,
    bool temporary = false,
    String? inside,
  }) {
    final file = File('${folder.path}/$name')
      ..writeAsBytesSync(List.filled(bytes, 7));
    return PickedFile(file, temporary: temporary, folder: inside);
  }

  test('nothing is shared at first', () {
    expect(links.link, isNull);
    expect(links.shown, isFalse);
    expect(links.isOpen, isFalse);
    expect(doors.all, isEmpty);
  });

  group('a new link', () {
    test('is open, and is shown', () async {
      await links.share([put('Beach.jpg', bytes: 10), put('a.txt', bytes: 5)]);
      final link = links.link!;
      expect(links.shown, isTrue);
      expect(links.isOpen, isTrue);
      expect(link.stage, LinkStage.open);
      expect(link.files.map((f) => f.name), ['Beach.jpg', 'a.txt']);
      expect(link.bytes, 15);
      expect(link.until, DateTime(2026, 12, 19, 13));
      expect(link.code, matches(RegExp(r'^\d{6}$')));
      final setup = doors.last.setup;
      expect(
        link.address,
        linkTo('192.168.1.20', 8766, LinkSecret(setup.secret).link),
      );
      expect(setup.code, link.code);
      expect(setup.from, "Jordan's MacBook Pro");
      expect(setup.page, 'the page');
      expect(setup.policy, 'the policy');
      expect(setup.files.map((f) => (f.name, f.bytes)), [
        ('Beach.jpg', 10),
        ('a.txt', 5),
      ]);
      expect(setup.files.first.path, '${folder.path}/Beach.jpg');
      expect(
        setup.files.first.changed,
        File('${folder.path}/Beach.jpg').lastModifiedSync(),
      );
    });

    test('a document of a phone, which has no path to be read by, is given '
        'from where the phone reads it', () async {
      final document = ContentFile.document(
        const MethodChannel('test/link-documents'),
        address: 'content://media/picker/0/media/7',
        path: '/content/1/IMG_0001.jpg',
        bytes: 4200,
        modified: DateTime(2026, 5, 1, 12),
      );
      await links.share([PickedFile(document, temporary: true), put('a.txt')]);
      final files = doors.last.setup.files;
      expect(files.map((f) => (f.name, f.bytes)), [
        ('IMG_0001.jpg', 4200),
        ('a.txt', 10),
      ]);
      expect(files.first.source, same(document));
      expect(files.first.changed, DateTime(2026, 5, 1, 12));
      // A plain file is read by its path, as ever.
      expect(files.last.source, isNull);
      expect(files.last.file.path, '${folder.path}/a.txt');
    });

    test('names a file of a folder with its folder', () async {
      await links.share([put('b.jpg', inside: 'Trip/day 1')]);
      expect(doors.last.setup.files.single.name, 'Trip/day 1/b.jpg');
    });

    test('has the port that was free', () async {
      doors.port = 51000;
      await links.share([put('a.txt')]);
      expect(links.link!.address, startsWith('http://192.168.1.20:51000/#'));
    });

    test('has another key and another code each time', () async {
      final keys = <String>{};
      final codes = <String>{};
      for (var i = 0; i < 6; i++) {
        await links.share([put('a.txt')]);
        keys.add(links.link!.address!.split('#').last);
        codes.add(links.link!.code);
      }
      expect(keys, hasLength(6));
      expect(codes.length, greaterThan(4));
    });

    test('closes the one before it', () async {
      await links.share([put('a.txt', temporary: true)]);
      final first = doors.last;
      await links.share([put('b.txt')]);
      expect(first.closed, isTrue);
      expect(File('${folder.path}/a.txt').existsSync(), isFalse);
      expect(links.link!.files.single.name, 'b.txt');
      // What the first one still says is nobody's.
      first.tell(const LinkOver(LinkEnd.expired));
      expect(links.link!.stage, LinkStage.open);
    });

    test('takes the files of another page in that page\'s place', () async {
      final seen = <(bool, SharedLink?)>[];
      await links.take(() {
        // The other page goes now: this one counts as shown already.
        seen.add((links.shown, links.link));
        return [put('a.txt')];
      });
      expect(seen, [(true, null)]);
      expect(links.link!.stage, LinkStage.open);
      // Nothing was there to take: nothing is shown.
      links.hide();
      await links.take(() => const []);
      expect(links.shown, isFalse);
      expect(links.link!.stage, LinkStage.open);
    });

    test('is not made of nothing', () async {
      await links.share(const []);
      expect(links.link, isNull);
      expect(links.shown, isFalse);
    });

    test('leaves out what is gone, and says so when nothing is left', () async {
      final gone = put('gone.txt');
      gone.file.deleteSync();
      await links.share([gone, put('a.txt')]);
      expect(links.link!.files.map((f) => f.name), ['a.txt']);
      expect(links.link!.stage, LinkStage.open);
      await links.share([gone]);
      expect(links.link!.stage, LinkStage.failed);
      expect(links.link!.trouble, LinkTrouble.nothingLeft);
      expect(links.link!.address, isNull);
    });

    test('needs a network that others can be on', () async {
      addresses = [
        const LocalAddress('10.64.0.2', 'rmnet0', NetKind.mobile),
        const LocalAddress('10.8.0.2', 'tun0', NetKind.vpn),
      ];
      await links.share([put('a.txt', temporary: true)]);
      expect(links.link!.stage, LinkStage.failed);
      expect(links.link!.trouble, LinkTrouble.noNetwork);
      expect(links.shown, isTrue);
      expect(doors.all, isEmpty);
      // The network is back: the same files.
      addresses = [home];
      await links.again();
      expect(links.link!.stage, LinkStage.open);
      expect(links.link!.files.single.name, 'a.txt');
    });

    test('that cannot be opened says so', () async {
      doors.fails = const SocketException('no');
      await links.share([put('a.txt')]);
      expect(links.link!.stage, LinkStage.failed);
      expect(links.link!.trouble, LinkTrouble.failed);
      expect(links.isOpen, isFalse);
    });

    test('stopped before it is open is closed as soon as it opens', () async {
      doors.hold = Completer<void>();
      final sharing = links.share([put('a.txt', temporary: true)]);
      await eventually(() => doors.asked == 1);
      expect(links.link!.stage, LinkStage.opening);
      links.stop();
      expect(links.link, isNull);
      doors.hold!.complete();
      await sharing;
      expect(doors.last.closed, isTrue);
      expect(links.link, isNull);
      expect(File('${folder.path}/a.txt').existsSync(), isFalse);
    });

    test('says when a VPN is on', () async {
      await links.share([put('a.txt')]);
      expect(links.link!.vpn, isFalse);
      addresses = [home, const LocalAddress('10.8.0.2', 'utun4', NetKind.vpn)];
      await links.share([put('a.txt')]);
      expect(links.link!.vpn, isTrue);
      expect(links.link!.address, startsWith('http://192.168.1.20:'));
    });
  });

  group('what happens to it', () {
    setUp(() => links.share([put('Beach.jpg', bytes: 100), put('a.txt')]));

    test('nobody, then somebody opened it', () {
      expect(links.link!.opened, isFalse);
      doors.last.tell(const LinkOpened(1));
      expect(links.link!.opened, isTrue);
    });

    test('a wrong code', () {
      expect(links.link!.triesLeft, isNull);
      doors.last.tell(const LinkWrongCode(3));
      expect(links.link!.triesLeft, 3);
    });

    test('a download', () {
      final link = links.link!;
      expect(link.progress, isNull);
      doors.last.tell(const LinkGiving(1, 0, 0));
      expect(link.progress, 0);
      doors.last.tell(const LinkGiving(1, 0, 60));
      expect(link.progress, 0.6);
      expect(link.stateOf(0), LinkFileState.going);
      expect(link.stateOf(1), LinkFileState.waiting);
      // Two at once: of all that is on its way.
      doors.last.tell(const LinkGiving(2, 1, 5));
      expect(link.progress, closeTo(65 / 110, 0.001));
      doors.last.tell(const LinkGiven(1, 0));
      expect(link.stateOf(0), LinkFileState.given);
      expect(link.progress, 0.5);
      doors.last.tell(const LinkGiven(2, 1));
      expect(link.progress, isNull);
      expect(link.givenCount, 2);
    });

    test('an empty file on its way is no division by nothing', () async {
      await links.share([put('empty', bytes: 0)]);
      doors.last.tell(const LinkGiving(1, 0, 0));
      expect(links.link!.progress, 1);
    });

    test('a download that broke off, and one that came later', () {
      final link = links.link!;
      doors.last.tell(const LinkGiving(1, 0, 60));
      doors.last.tell(const LinkBroken(1, 0));
      expect(link.stateOf(0), LinkFileState.broken);
      expect(link.progress, isNull);
      doors.last.tell(const LinkGiving(2, 0, 10));
      expect(link.stateOf(0), LinkFileState.going);
      doors.last.tell(const LinkGiven(2, 0));
      expect(link.stateOf(0), LinkFileState.given);
      // Somebody has it: another one that breaks off changes nothing.
      doors.last.tell(const LinkGiving(3, 0, 10));
      doors.last.tell(const LinkBroken(3, 0));
      expect(link.stateOf(0), LinkFileState.given);
    });

    test('a file that is gone', () {
      doors.last.tell(const LinkGiving(1, 1, 5));
      doors.last.tell(const LinkFileGone(1));
      expect(links.link!.stateOf(1), LinkFileState.gone);
      expect(links.link!.progress, isNull);
    });

    test('is told to whoever draws it', () {
      var told = 0;
      links.addListener(() => told++);
      doors.last.tell(const LinkOpened(1));
      doors.last.tell(const LinkWrongCode(4));
      expect(told, 2);
    });
  });

  group('its end', () {
    late File copy;
    setUp(() async {
      final picked = put('Beach.jpg', bytes: 100, temporary: true);
      copy = picked.file;
      await links.share([picked, put('own.txt')]);
    });

    test('by itself is said, and the files can be shared anew', () async {
      final first = links.link!.address;
      final code = links.link!.code;
      links.hide();
      doors.last.tell(const LinkOver(LinkEnd.expired));
      expect(links.link!.stage, LinkStage.closed);
      expect(links.link!.end, LinkEnd.expired);
      expect(links.isOpen, isFalse);
      expect(copy.existsSync(), isTrue);
      await links.again();
      expect(links.shown, isTrue);
      expect(links.link!.stage, LinkStage.open);
      expect(links.link!.files.map((f) => f.name), ['Beach.jpg', 'own.txt']);
      expect(links.link!.address, isNot(first));
      expect(
        '${links.link!.address} ${links.link!.code}',
        isNot(contains(code)),
      );
      expect(copy.existsSync(), isTrue);
    });

    test('by too many wrong codes', () {
      doors.last.tell(const LinkWrongCode(0));
      doors.last.tell(const LinkOver(LinkEnd.tooManyTries));
      expect(links.link!.end, LinkEnd.tooManyTries);
    });

    test('lets a download that runs go on', () {
      doors.last.tell(const LinkGiving(1, 0, 50));
      doors.last.tell(const LinkOver(LinkEnd.expired));
      expect(links.link!.stage, LinkStage.closed);
      expect(links.link!.progress, 0.5);
      expect(links.isOpen, isTrue, reason: 'something still goes out');
      expect(doors.last.closed, isFalse);
      doors.last.tell(const LinkGiven(1, 0));
      expect(links.isOpen, isFalse);
    });

    test('by Stop: it is gone, and so are the copies', () async {
      links.stop();
      expect(links.link, isNull);
      expect(links.shown, isFalse);
      expect(doors.last.closed, isTrue);
      await eventually(() => !copy.existsSync());
      expect(File('${folder.path}/own.txt').existsSync(), isTrue);
    });

    test('once it was looked at, it is put away', () async {
      doors.last.tell(const LinkOver(LinkEnd.expired));
      links.hide();
      expect(links.link, isNull);
      await eventually(() => !copy.existsSync());
    });

    test('with every file handed over and no page open, it needs no '
        'look', () async {
      links.hide();
      doors.last.tell(const LinkGiven(1, 0));
      doors.last.tell(const LinkGiving(1, 1, 5));
      doors.last.tell(const LinkOver(LinkEnd.expired));
      expect(links.link, isNotNull, reason: 'one is still on its way');
      doors.last.tell(const LinkGiven(1, 1));
      expect(links.link, isNull);
      await eventually(() => !copy.existsSync());
    });

    test('with every file handed over, its open page stays', () {
      doors.last.tell(const LinkGiven(1, 0));
      doors.last.tell(const LinkGiven(1, 1));
      doors.last.tell(const LinkOver(LinkEnd.expired));
      expect(links.link!.stage, LinkStage.closed);
      expect(links.shown, isTrue);
    });

    test('with a file nobody has, it is news also with no page open', () {
      links.hide();
      doors.last.tell(const LinkGiven(1, 0));
      doors.last.tell(const LinkOver(LinkEnd.expired));
      expect(links.link!.end, LinkEnd.expired);
    });

    test('a page that is put away leaves an open link open', () {
      links.hide();
      expect(links.shown, isFalse);
      expect(links.link!.stage, LinkStage.open);
      expect(doors.last.closed, isFalse);
      links.show();
      expect(links.shown, isTrue);
    });

    test('when the app closes', () async {
      links.dispose();
      expect(doors.last.closed, isTrue);
      await eventually(() => !copy.existsSync());
      links = LinkShare(
        app: app,
        page: () async => (page: '', policy: ''),
        open: doors.open,
      );
    });
  });

  group('the network', () {
    test('that gave this device another address makes another link', () async {
      await links.share([put('a.txt')]);
      final before = links.link!.address!;
      expect(links.link!.moved, isFalse);
      addresses = [
        const LocalAddress('192.168.1.77', 'en0', NetKind.wifiOrCable),
      ];
      await eventually(() => links.link!.moved);
      expect(
        links.link!.address,
        before.replaceFirst('192.168.1.20', '192.168.1.77'),
      );
    });

    test('that went away is said, and that it is back', () async {
      await links.share([put('a.txt')]);
      addresses = [];
      await eventually(() => links.link!.offline);
      addresses = [home];
      await eventually(() => !links.link!.offline);
      expect(links.link!.moved, isFalse);
    });

    test('is looked at again when the phone\'s app is back', () async {
      await links.share([put('a.txt')]);
      doors.last.portAfterWake = 51001;
      await links.backOnScreen();
      expect(doors.last.wakes, 1);
      expect(links.link!.address, contains(':51001/'));
      expect(links.link!.moved, isTrue);
    });
  });

  group('a phone\'s app that is left', () {
    test('keeps an open link, and puts one that is over away', () async {
      await links.share([put('a.txt')]);
      links.leftScreen();
      expect(links.link!.stage, LinkStage.open);
      doors.last.tell(const LinkOver(LinkEnd.expired));
      links.leftScreen();
      expect(links.link, isNull);
      expect(links.shown, isFalse);
    });

    test('while the files are being chosen changes nothing', () {
      links.show();
      links.leftScreen();
      expect(links.shown, isTrue);
    });
  });

  test('the device is kept awake while something is open', () async {
    await links.share([put('a.txt')]);
    expect(awake, [true]);
    expect(app.fakeShell.sharing, [true]);
    doors.last.tell(const LinkGiving(1, 0, 5));
    doors.last.tell(const LinkOver(LinkEnd.expired));
    expect(awake, [true]);
    doors.last.tell(const LinkGiven(1, 0));
    expect(awake, [true, false]);
    expect(app.fakeShell.sharing, [true, false]);
    await links.again();
    links.stop();
    expect(awake, [true, false, true, false]);
  });

  test(
    'the log holds what happened, and nothing that opens the link',
    () async {
      final lines = <String>[];
      app.events.sink = (event) => lines.add(event.text);
      await links.share([put('Beach.jpg', bytes: 4200000), put('a.txt')]);
      final link = links.link!;
      final secrets = ['Beach', link.code, link.address!.split('#').last];
      for (final event in const [
        LinkOpened(1),
        LinkWrongCode(4),
        LinkGiving(1, 0, 0),
        LinkGiving(1, 0, 262144),
        LinkGiven(1, 0),
        LinkGiving(1, 1, 0),
        LinkBroken(1, 1),
        LinkFileGone(1),
        LinkOver(LinkEnd.expired),
      ]) {
        doors.last.tell(event);
      }
      expect(lines, [
        'Link: open on port 8766, 2 files, 4.2 MB',
        'Link: browser 1 gave the right code',
        'Link: a wrong code, 4 tries left',
        'Link: file 1 goes to browser 1',
        'Link: file 1 arrived in browser 1',
        'Link: file 2 goes to browser 1',
        'Link: file 2 broke off on its way to browser 1',
        'Link: file 2 is not there any more as it was',
        'Link: closed, the hour is over',
      ]);
      for (final secret in secrets) {
        expect(lines.join('\n'), isNot(contains(secret)));
      }
    },
  );

  group('the address in a link', () {
    String? host(List<LocalAddress> list) => linkHost(list);

    test('is the one on the Wi-Fi', () {
      expect(
        host(const [
          LocalAddress('10.64.0.2', 'rmnet0', NetKind.mobile),
          LocalAddress('192.168.1.30', 'eth0', NetKind.cable),
          LocalAddress('192.168.1.20', 'wlan0', NetKind.wifi),
        ]),
        '192.168.1.20',
      );
    });

    test('is the network\'s before that of a virtual machine', () {
      expect(
        host(const [
          LocalAddress('192.168.64.1', 'bridge100', NetKind.wifiOrCable),
          LocalAddress('192.168.1.20', 'en0', NetKind.wifiOrCable),
        ]),
        '192.168.1.20',
      );
      expect(
        host(const [
          LocalAddress('172.29.0.1', 'vEthernet (WSL)', NetKind.other),
        ]),
        isNull,
      );
    });

    test('is a cable\'s when there is nothing else', () {
      expect(
        host(const [LocalAddress('10.0.0.5', 'eth0', NetKind.cable)]),
        '10.0.0.5',
      );
    });

    test('is never one that the network did not give, or a public one', () {
      expect(
        host(const [
          LocalAddress('169.254.10.2', 'en5', NetKind.wifiOrCable),
          LocalAddress('100.70.1.2', 'utun3', NetKind.vpn),
        ]),
        isNull,
      );
      expect(
        host(const [LocalAddress('85.12.4.9', 'en0', NetKind.wifiOrCable)]),
        isNull,
      );
    });

    test('is the phone\'s own, when others are on its hotspot', () {
      expect(
        host(const [
          LocalAddress('10.64.0.2', 'rmnet0', NetKind.mobile),
          LocalAddress('192.168.43.1', 'ap0', NetKind.wifi),
        ]),
        '192.168.43.1',
      );
      // An iPhone's hotspot.
      expect(
        host(const [
          LocalAddress('172.20.10.1', 'bridge100', NetKind.wifiOrCable),
        ]),
        '172.20.10.1',
      );
    });
  });

  group('Activity', () {
    late History history;

    setUp(() {
      history = History();
      app.activity = history.activity;
    });

    List<ActivityOp> ops() => history.activity.page()!.ops;

    test('has nothing of a link that nobody took anything from', () async {
      await links.share([put('a.txt'), put('b.txt')]);
      doors.last
        ..tell(const LinkWrongCode(4))
        ..tell(const LinkOpened(1))
        ..tell(const LinkGiving(1, 0, 5))
        ..tell(const LinkBroken(1, 0));
      links.stop();
      expect(ops(), isEmpty);
    });

    test('has one record of a link, with each file that somebody has, where '
        'it lies here, and when the last one went', () async {
      await links.share([
        put('Beach.jpg', bytes: 10),
        put('Report.pdf', bytes: 5),
        put('copy.txt', bytes: 3, temporary: true),
      ]);
      now = DateTime.utc(2026, 12, 19, 12, 1);
      doors.last.tell(const LinkGiven(1, 0));
      expect(ops().single.fileCount, 1);
      now = DateTime.utc(2026, 12, 19, 12, 2);
      doors.last
        ..tell(const LinkGiven(1, 2))
        // Again, and to somebody else.
        ..tell(const LinkGiven(2, 0));
      links.stop();
      final op = ops().single;
      expect(op.direction, ActivityDirection.sent);
      expect(op.kind, ActivityKind.files);
      expect(op.result, ActivityResult.done);
      expect(op.at.toUtc(), now);
      expect(op.bytes, 13);
      expect(op.peers.single.id, kLinkPeerId);
      expect(
        [
          for (final f in history.activity.files(op.id))
            (f.name, f.folder, f.bytes, f.localPath),
        ],
        [
          ('Beach.jpg', null, 10, '${folder.path}/Beach.jpg'),
          ('copy.txt', null, 3, null),
        ],
      );
      expect(history.activity.outcomes(op.id).map((o) => (o.item, o.outcome)), [
        ('0', ActivityOutcome.delivered),
        ('2', ActivityOutcome.delivered),
      ]);
    });

    test('names the folder when all of them are of one', () async {
      await links.share([
        put('a.jpg', inside: 'Trip'),
        put('b.jpg', inside: 'Trip/day 1'),
      ]);
      doors.last.tell(const LinkGiven(1, 1));
      final op = ops().single;
      expect(op.kind, ActivityKind.folder);
      expect(op.folder, 'Trip');
      final file = history.activity.files(op.id).single;
      expect((file.name, file.folder), ('b.jpg', 'Trip/day 1'));
    });

    test('has the last file of a link that goes by itself, and another '
        'record for another link', () async {
      await links.share([put('a.txt')]);
      links.hide();
      doors.last
        ..tell(const LinkGiving(1, 0, 5))
        ..tell(const LinkOver(LinkEnd.expired))
        ..tell(const LinkGiven(1, 0));
      expect(links.link, isNull);
      expect(ops(), hasLength(1));
      await links.share([put('b.txt')]);
      doors.last.tell(const LinkGiven(1, 0));
      expect(ops(), hasLength(2));
      await links.again();
      doors.last.tell(const LinkGiven(1, 0));
      expect(ops(), hasLength(3));
    });

    test('that was cleared gets only what is taken after that', () async {
      await links.share([put('a.txt'), put('b.txt')]);
      doors.last.tell(const LinkGiven(1, 0));
      expect(history.activity.clear(), isTrue);
      expect(ops(), isEmpty);
      doors.last.tell(const LinkGiven(1, 1));
      final op = ops().single;
      expect(history.activity.files(op.id).map((f) => f.name), ['b.txt']);
    });

    test('that cannot be written changes nothing about the link', () async {
      history.tag = null;
      await links.share([put('a.txt')]);
      doors.last.tell(const LinkGiven(1, 0));
      expect(links.link!.givenCount, 1);
      app.activity = null;
      doors.last.tell(const LinkGiven(1, 0));
      expect(links.link!.givenCount, 1);
    });
  });
}
