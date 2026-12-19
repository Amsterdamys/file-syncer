import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:screensync_protocol/protocol.dart';
import 'package:screensync_protocol/seal.dart' show chachaHash;
import 'package:test/test.dart';

void main() {
  group('the key of a link', () {
    test('has only letters and digits, so that no messenger cuts the link', () {
      for (var i = 0; i < 200; i++) {
        expect(
          LinkSecret.random().link.encode(),
          matches(RegExp(r'^[A-Za-z0-9]{43}$')),
        );
      }
    });

    test('is another one each time', () {
      final keys = {
        for (var i = 0; i < 100; i++) LinkSecret.random().link.encode(),
      };
      expect(keys, hasLength(100));
    });

    test('comes back from what stands in the link', () {
      final key = LinkSecret.random(Random(7)).link;
      expect(LinkKey.decode(key.encode())!.bytes, key.bytes);
      expect(key.bytes, hasLength(32));
    });

    test('is nothing else', () {
      final text = LinkSecret.random().link.encode();
      for (final wrong in [
        '',
        'abc',
        text.substring(1),
        '${text}A',
        '$text=',
        ' $text',
        text.replaceRange(4, 5, '.'),
        'ж' * 43,
      ]) {
        expect(LinkKey.decode(wrong), isNull, reason: '"$wrong"');
      }
    });

    test('does not say what the secret is, which stays with the device', () {
      final secret = LinkSecret.random(Random(7));
      expect(secret.link.bytes, isNot(secret.bytes));
      // The same secret has the same link.
      expect(LinkSecret(secret.bytes).link.bytes, secret.link.bytes);
    });

    test('is not written by accident', () {
      final secret = LinkSecret.random();
      for (final text in [
        '$secret',
        '${secret.link}',
        '${LinkVisit(secret.link)}',
      ]) {
        expect(text, isNot(contains(secret.link.encode())));
        expect(text, isNot(contains(base64Url.encode(secret.bytes))));
        expect(text, hasLength(lessThan(20)));
      }
    });
  });

  test('a link is an address that a browser opens, with the key after #', () {
    final key = LinkSecret.random().link;
    final link = linkTo('192.168.1.20', 8766, key);
    expect(link, 'http://192.168.1.20:8766/#${key.encode()}');
    // What a browser asks the device for is all but the fragment.
    expect(Uri.parse(link).fragment, key.encode());
    expect('${Uri.parse(link).removeFragment()}', 'http://192.168.1.20:8766/');
  });

  test('a link lives for an hour and takes five codes', () {
    expect(kLinkOpenFor, const Duration(hours: 1));
    expect(kLinkTries, 5);
    expect(kLinkPort, isNot(kPort));
  });

  test('how many pieces a file has, the empty one too', () {
    expect(linkPieces(0), 1);
    expect(linkPieces(1), 1);
    expect(linkPieces(262144), 1);
    expect(linkPieces(262145), 2);
    expect(linkPieces(5 * 262144), 5);
  });

  test('how long a file is on its way, from any of its pieces', () {
    expect(linkStreamLength(0), 16 + 16);
    expect(linkStreamLength(1), 16 + 1 + 16);
    expect(linkStreamLength(262144), 16 + 262144 + 16);
    expect(linkStreamLength(262145), 16 + 262145 + 2 * 16);
    expect(linkStreamLength(262145, from: 1), 16 + 1 + 16);
    expect(linkStreamLength(5 * 262144, from: 3), 16 + 2 * 262144 + 2 * 16);
  });

  group('a question', () {
    final secret = LinkSecret.random(Random(1));
    final visit = LinkVisit(secret.link, random: Random(2));

    test('is read by the device alone, and its answer by who asked', () {
      final ask = visit.ask(kLinkOpenSegment, {'code': '418205'});
      expect(latin1.decode(ask), isNot(contains('418205')));
      final question = secret.open(kLinkOpenSegment, ask)!;
      expect(question.words, {'code': '418205'});
      final answer = question.answer({'ok': true});
      expect(visit.answer(ask, answer), {'ok': true});
    });

    test('tells nothing to somebody else who has the same link and hears '
        'it all', () {
      final ask = visit.ask(kLinkOpenSegment, {'code': '418205'});
      final answer = secret.open(kLinkOpenSegment, ask)!.answer({
        'pass': 'abc',
      });
      final other = LinkVisit(secret.link, random: Random(3));
      expect(other.answer(ask, answer), isNull);
      final rest = Uint8List.sublistView(ask, kLinkHalf);
      for (final known in [
        secret.link.bytes,
        Uint8List.sublistView(ask, 0, 32),
      ]) {
        expect(openWords(known, rest, linkAskTo(kLinkOpenSegment)), isNull);
        expect(
          openWords(
            known,
            answer,
            linkAnswerTo(Uint8List.sublistView(rest, 0, kSealNonce)),
          ),
          isNull,
        );
      }
    });

    test('is no question without the link', () {
      final stranger = LinkVisit(LinkSecret.random(Random(4)).link);
      expect(
        secret.open(
          kLinkOpenSegment,
          stranger.ask(kLinkOpenSegment, {'code': '418205'}),
        ),
        isNull,
      );
    });

    test('is none with a half that everybody finds the same with', () {
      // With it, whoever has no link could ask as if they had it.
      final zeros = Uint8List(32);
      final known = chachaHash(zeros, Uint8List(16)).buffer.asUint8List();
      for (final half in [
        zeros,
        Uint8List(32)..[0] = 1,
        Uint8List.fromList([0xec, ...List.filled(30, 0xff), 0x7f]),
      ]) {
        for (final key in [known, zeros]) {
          final ask = Uint8List.fromList([
            ...half,
            ...sealWords(key, {'code': '418205'}, linkAskTo(kLinkOpenSegment)),
          ]);
          expect(secret.open(kLinkOpenSegment, ask), isNull);
        }
      }
    });

    test('is another message each time', () {
      final words = {'code': '418205'};
      expect(
        visit.ask(kLinkOpenSegment, words),
        isNot(visit.ask(kLinkOpenSegment, words)),
      );
      expect(
        secret
            .open(kLinkOpenSegment, visit.ask(kLinkOpenSegment, words))!
            .nonce,
        isNot(
          secret
              .open(kLinkOpenSegment, visit.ask(kLinkOpenSegment, words))!
              .nonce,
        ),
      );
    });

    test('has its own answer, and no other', () {
      final one = visit.ask(kLinkOpenSegment, {'code': '418205'});
      final two = visit.ask(kLinkOpenSegment, {'code': '418205'});
      final answer = secret.open(kLinkOpenSegment, one)!.answer({'ok': true});
      expect(visit.answer(one, answer), {'ok': true});
      expect(visit.answer(two, answer), isNull);
      // Nor is a question an answer.
      expect(visit.answer(one, Uint8List.sublistView(one, kLinkHalf)), isNull);
    });

    test('asks one thing: taken to another door of the device, it is none', () {
      final doors = [kLinkOpenSegment, kLinkFileSegment, kLinkGotSegment];
      for (final meant in doors) {
        final ask = visit.ask(meant, {'pass': 'abc', 'file': 0});
        for (final door in doors) {
          expect(
            secret.open(door, ask)?.words,
            door == meant ? {'pass': 'abc', 'file': 0} : isNull,
            reason: '$meant at $door',
          );
        }
      }
    });

    test('keeps every letter', () {
      final words = {
        'from': 'Ноутбук Đorđa',
        'files': [
          {'name': 'Пляж 🏖.jpg', 'bytes': 1234567890123},
        ],
      };
      final ask = visit.ask(kLinkOpenSegment, words);
      final question = secret.open(kLinkOpenSegment, ask)!;
      expect(question.words, words);
      expect(visit.answer(ask, question.answer(words)), words);
    });

    test('is nothing else', () {
      for (final length in [0, 31, 32, 71, 72, 200]) {
        expect(
          secret.open(kLinkOpenSegment, Uint8List(length)),
          isNull,
          reason: '$length',
        );
      }
      final ask = visit.ask(kLinkOpenSegment, {'code': '418205'});
      for (final at in [0, 31, 32, 60, ask.length - 1]) {
        final changed = Uint8List.fromList(ask)..[at] ^= 1;
        expect(secret.open(kLinkOpenSegment, changed), isNull, reason: '$at');
      }
      // Sealed rightly, and not an object.
      final key = Uint8List.fromList(List.filled(32, 7));
      for (final text in ['[1]', '"a"', '7', 'null', '{', '']) {
        final nonce = Uint8List(24);
        final sealed = BytesBuilder()
          ..add(nonce)
          ..add(
            seal(
              key,
              nonce,
              utf8.encode(text),
              purpose: linkAskTo(kLinkOpenSegment),
            ),
          );
        expect(
          openWords(key, sealed.toBytes(), linkAskTo(kLinkOpenSegment)),
          isNull,
        );
      }
      final nonce = Uint8List(24);
      final broken = BytesBuilder()
        ..add(nonce)
        ..add(
          seal(key, nonce, [0xff, 0xfe], purpose: linkAskTo(kLinkOpenSegment)),
        );
      expect(
        openWords(key, broken.toBytes(), linkAskTo(kLinkOpenSegment)),
        isNull,
      );
    });
  });

  test('a file is sealed for its own place in the list', () {
    expect(utf8.decode(linkFilePurpose(3)), 'file syncer link file 3');
    expect(linkFilePurpose(1), isNot(linkFilePurpose(11)));
  });
}
