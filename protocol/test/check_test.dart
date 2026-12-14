import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:screensync_protocol/protocol.dart';
import 'package:test/test.dart';

/// What travels for the check for duplicates: the question which files
/// are there, the comparison of their contents, the confirmed plan in a
/// request to send, and the copies the receiver makes of its own files.
void main() {
  final digest = 'a' * 64;

  Object? wire(Object json) => jsonDecode(jsonEncode(json));

  group('what a device says it can do', () {
    test('the key and the value of the announcement', () {
      expect(kChecksKey, 'check');
      expect(kCanCheck, '1');
    });
  });

  group('ids and digests', () {
    test('a digest is 64 lowercase hex characters', () {
      expect(isDigest(digest), isTrue);
      expect(isDigest('${sha256.convert(const [])}'), isTrue);
      for (final not in ['', 'a' * 63, 'a' * 65, 'A' * 64, 'g' * 64, 12]) {
        expect(isDigest(not), isFalse, reason: '$not');
      }
    });

    test('an id of a check is 16 hex characters, new each time', () {
      final a = newCheckId();
      expect(isCheckId(a), isTrue);
      expect(newCheckId(), isNot(a));
      for (final not in ['', 'abc', 'G' * 16, 'a' * 17, '../../../../etc', 7]) {
        expect(isCheckId(not), isFalse, reason: '$not');
      }
    });
  });

  group('the question which files are there', () {
    test('an item travels with its place, name, size and folder', () {
      const item = CheckItem(3, 'Beach.jpg', 4096, folder: 'Trip/Day 1');
      expect(item.toJson(), {
        'i': 3,
        'name': 'Beach.jpg',
        'bytes': 4096,
        'folder': 'Trip/Day 1',
      });
      final back = CheckItem.listFrom(wire([item.toJson()]))!.single;
      expect(back.index, 3);
      expect(back.name, 'Beach.jpg');
      expect(back.bytes, 4096);
      expect(back.folder, 'Trip/Day 1');
    });

    test('a file that lies in no folder says none; a key that is not '
        'known is passed by', () {
      expect(const CheckItem(0, 'a.txt', 0).toJson(), {
        'i': 0,
        'name': 'a.txt',
        'bytes': 0,
      });
      final back = CheckItem.listFrom(
        wire([
          {'i': 0, 'name': 'a.txt', 'bytes': 0, 'later': true},
        ]),
      )!.single;
      expect(back.folder, isNull);
      expect(back.bytes, 0);
    });

    test('a list that is no list of items is none at all', () {
      for (final bad in <Object?>[
        null,
        'x',
        {'i': 0},
        [
          {'i': -1, 'name': 'a', 'bytes': 1},
        ],
        [
          {'i': 0, 'name': '', 'bytes': 1},
        ],
        [
          {'i': 0, 'name': 'a', 'bytes': -1},
        ],
        [
          {'i': 0, 'name': 'a', 'bytes': '1'},
        ],
        [
          {'i': 0, 'name': 'a' * 1025, 'bytes': 1},
        ],
        [
          {'i': 0, 'name': 'a', 'bytes': 1, 'folder': 7},
        ],
        [
          {'i': 0, 'name': 'a', 'bytes': 1},
          {'i': 0, 'name': 'b', 'bytes': 1},
        ],
      ]) {
        expect(CheckItem.listFrom(bad), isNull, reason: '$bad');
      }
    });

    test('no more items than one request may hold', () {
      List<Object> items(int n) => [
        for (var i = 0; i < n; i++) {'i': i, 'name': 'a$i', 'bytes': 1},
      ];
      expect(CheckItem.listFrom(items(kMaxCheckItems)), hasLength(500));
      expect(CheckItem.listFrom(items(kMaxCheckItems + 1)), isNull);
      expect(CheckItem.listFrom(items(3), most: 2), isNull);
    });

    test('the request names its check, and reads back', () {
      final request = PresenceRequest('0123456789abcdef', const [
        CheckItem(0, 'a.txt', 5),
      ]);
      final back = PresenceRequest.fromJson(wire(request.toJson()))!;
      expect(back.check, '0123456789abcdef');
      expect(back.items.single.name, 'a.txt');
      expect(PresenceRequest.fromJson(const {'items': <Object>[]}), isNull);
      expect(
        PresenceRequest.fromJson(const {'check': 'x', 'items': <Object>[]}),
        isNull,
      );
    });

    test('the answer says of each item whether it is there, and of the '
        'place they were looked for in', () {
      const reply = PresenceReply('feedfeedfeedfeed', [
        PresenceAnswer(0, Presence.absent),
        PresenceAnswer(1, Presence.size),
        PresenceAnswer(2, Presence.same, copyName: 'Coast (2).mov'),
        PresenceAnswer(3, Presence.unknown, why: CheckWhy.conflict),
      ]);
      expect(reply.toJson(), {
        'place': 'feedfeedfeedfeed',
        'items': [
          {'i': 0, 'is': 'absent'},
          {'i': 1, 'is': 'size'},
          {'i': 2, 'is': 'same', 'copy': 'Coast (2).mov'},
          {'i': 3, 'is': 'unknown', 'why': 'conflict'},
        ],
      });
      final back = PresenceReply.fromJson(wire(reply.toJson()))!;
      expect(back.place, 'feedfeedfeedfeed');
      expect(back.items.map((a) => a.presence), [
        Presence.absent,
        Presence.size,
        Presence.same,
        Presence.unknown,
      ]);
      expect(back.items[2].copyName, 'Coast (2).mov');
      expect(back.items[3].why, CheckWhy.conflict);
    });

    test('an answer this version does not know is "cannot tell", never a '
        'match and never absent', () {
      final back = PresenceReply.fromJson(const {
        'place': 'p',
        'items': [
          {'i': 0, 'is': 'something-new'},
          {'i': 1, 'is': 'unknown', 'why': 'something-new'},
          {'i': 2},
        ],
      })!;
      expect(back.items.map((a) => a.presence), everyElement(Presence.unknown));
      expect(back.items[1].why, isNull);
    });

    test('an answer without a place or without items is no answer', () {
      expect(PresenceReply.fromJson(const {'items': <Object>[]}), isNull);
      expect(PresenceReply.fromJson(const {'place': 'p'}), isNull);
      expect(PresenceReply.fromJson('x'), isNull);
      expect(
        PresenceReply.fromJson(const {
          'place': 'p',
          'items': [7],
        }),
        isNull,
      );
    });
  });

  group('the comparison of contents', () {
    test('an item also carries the digest of the sender\'s file', () {
      final item = SameItem(1, 'Coast.mov', 9, digest, folder: 'Trip');
      expect(item.toJson(), {
        'i': 1,
        'name': 'Coast.mov',
        'bytes': 9,
        'folder': 'Trip',
        'sha256': digest,
      });
      final back = SameItem.listFrom(wire([item.toJson()]))!.single;
      expect(back.sha256, digest);
      expect(back.folder, 'Trip');
    });

    test('an item without a real digest makes the list no list', () {
      for (final bad in <Object?>['', 'abc', 'A' * 64, null, 7]) {
        expect(
          SameItem.listFrom([
            {'i': 0, 'name': 'a', 'bytes': 1, 'sha256': bad},
          ]),
          isNull,
          reason: '$bad',
        );
      }
      expect(
        SameItem.listFrom([
          for (var i = 0; i <= kMaxSameItems; i++)
            {'i': i, 'name': 'a', 'bytes': 1, 'sha256': digest},
        ]),
        isNull,
      );
    });

    test('the answer: the same, another, gone, not yet, or cannot tell', () {
      const reply = SameReply('p1', [
        SameAnswer(0, Sameness.match, copyName: 'a (2).txt'),
        SameAnswer(1, Sameness.differs),
        SameAnswer(2, Sameness.absent),
        SameAnswer(3, Sameness.wait),
        SameAnswer(4, Sameness.unknown, why: CheckWhy.unstable),
      ]);
      expect((reply.toJson()['items'] as List).map((a) => (a as Map)['is']), [
        'match',
        'differs',
        'absent',
        'wait',
        'unknown',
      ]);
      final back = SameReply.fromJson(wire(reply.toJson()))!;
      expect(back.place, 'p1');
      expect(back.items[0].sameness, Sameness.match);
      expect(back.items[0].copyName, 'a (2).txt');
      expect(back.items[3].sameness, Sameness.wait);
      expect(back.items[4].why, CheckWhy.unstable);
    });

    test('an answer this version does not know is never a match', () {
      final back = SameReply.fromJson(const {
        'place': 'p',
        'items': [
          {'i': 0, 'is': 'probably'},
        ],
      })!;
      expect(back.items.single.sameness, Sameness.unknown);
    });
  });

  group('the confirmed plan in a request to send', () {
    test('it says the place, what is skipped and what is sent as a copy, '
        'and reads back', () {
      const plan = OfferPlan(
        place: 'p1',
        skipped: 5,
        skippedBytes: 1200,
        copies: 2,
        copyBytes: 700,
      );
      expect(plan.toJson(), {
        'place': 'p1',
        'skipped': 5,
        'skippedBytes': 1200,
        'copies': 2,
        'copyBytes': 700,
      });
      final back = OfferPlan.fromJson(wire(plan.toJson()))!;
      expect(back.place, 'p1');
      expect(back.skipped, 5);
      expect(back.skippedBytes, 1200);
      expect(back.copies, 2);
      expect(back.copyBytes, 700);
    });

    test('a plan with nothing skipped and nothing copied is short; keys '
        'that are not known are passed by', () {
      expect(const OfferPlan(place: 'p1').toJson(), {'place': 'p1'});
      final back = OfferPlan.fromJson(const {'place': 'p1', 'later': 1})!;
      expect(back.skipped, 0);
      expect(back.copies, 0);
    });

    test('what is no plan is none: a request from before has none', () {
      for (final bad in <Object?>[
        null,
        'x',
        const <String, Object>{},
        {'place': ''},
        {'place': 7},
        {'place': 'p' * 65},
        {'place': 'p', 'skipped': -1},
        {'place': 'p', 'copies': 'two'},
        {'place': 'p', 'copyBytes': -5},
      ]) {
        expect(OfferPlan.fromJson(bad), isNull, reason: '$bad');
      }
    });

    test('a file of the list says when it is a copy the user asked for; '
        'one from before says nothing and is none', () {
      const copy = OfferFile('Coast.mov', 600, folder: 'Trip', copy: true);
      expect(copy.toJson(), {
        'name': 'Coast.mov',
        'bytes': 600,
        'folder': 'Trip',
        'copy': true,
      });
      expect(const OfferFile('a', 1).toJson(), {'name': 'a', 'bytes': 1});
      final back = OfferFile.listFrom(
        wire([
          copy.toJson(),
          {'name': 'Trail.jpg', 'bytes': 2},
          {'name': 'Town.jpg', 'bytes': 3, 'copy': 'yes'},
        ]),
        count: 3,
        bytes: 605,
      );
      expect(back.map((f) => f.copy), [true, false, false]);
    });

    test('the state a device answers when the plan is for another place, '
        'and the header that says what a file was saved as', () {
      expect(kStateStale, 'stale');
      expect(kSavedAsHeader, 'x-saved-as');
    });
  });

  group('the digest of a file', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('digest_test'));
    tearDown(() => tmp.deleteSync(recursive: true));

    test('is the SHA-256 of all its bytes, in lowercase hex', () async {
      final bytes = List.generate(300000, (i) => i % 251);
      final file = File('${tmp.path}/a.bin')..writeAsBytesSync(bytes);
      expect(await sha256OfFile(file), '${sha256.convert(bytes)}');
    });

    test('of bytes that are at hand, at once or piece by piece', () {
      final bytes = List.generate(1000, (i) => i % 7);
      expect(sha256OfBytes(bytes), '${sha256.convert(bytes)}');
      final running = RunningDigest()
        ..add(bytes.sublist(0, 400))
        ..add(bytes.sublist(400));
      expect(running.close(), '${sha256.convert(bytes)}');
    });

    test('of an empty file is the digest of nothing', () async {
      final file = File('${tmp.path}/empty')..writeAsBytesSync(const []);
      expect(await sha256OfFile(file), '${sha256.convert(const [])}');
    });

    test('says how far it is', () async {
      final file = File('${tmp.path}/a.bin')
        ..writeAsBytesSync(List.filled(200000, 1));
      final seen = <int>[];
      await sha256OfFile(file, onProgress: seen.add);
      expect(seen.last, 200000);
      expect(seen, orderedEquals([...seen]..sort()));
    });

    test('stops when it is cancelled, and says so', () async {
      final file = File('${tmp.path}/a.bin')
        ..writeAsBytesSync(List.filled(500000, 1));
      var pieces = 0;
      await expectLater(
        sha256OfFile(file, cancelled: () => ++pieces > 1),
        throwsA(isA<HashCancelled>()),
      );
    });

    test('a file that is not there is an error of the file system', () async {
      await expectLater(
        sha256OfFile(File('${tmp.path}/none')),
        throwsA(isA<FileSystemException>()),
      );
    });

    test('a file that changed while it was read has no digest', () async {
      final file = File('${tmp.path}/a.bin')
        ..writeAsBytesSync(List.filled(500000, 1));
      var grown = false;
      await expectLater(
        sha256OfFile(
          file,
          onProgress: (_) {
            if (grown) return;
            grown = true;
            file.writeAsBytesSync(const [1, 2, 3], mode: FileMode.append);
          },
        ),
        throwsA(isA<FileChanged>()),
      );
    });
  });
}
