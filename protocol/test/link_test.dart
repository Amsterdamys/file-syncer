import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:screensync_protocol/protocol.dart';
import 'package:test/test.dart';

void main() {
  group('the key of a link', () {
    test('has only letters and digits, so that no messenger cuts the link', () {
      for (var i = 0; i < 1000; i++) {
        expect(
          LinkKey.random().encode(),
          matches(RegExp(r'^[A-Za-z0-9]{43}$')),
        );
      }
    });

    test('is another one each time', () {
      final keys = {for (var i = 0; i < 100; i++) LinkKey.random().encode()};
      expect(keys, hasLength(100));
    });

    test('comes back from what stands in the link', () {
      final key = LinkKey.random(Random(7));
      expect(LinkKey.decode(key.encode())!.bytes, key.bytes);
      expect(key.bytes, hasLength(32));
    });

    test('is nothing else', () {
      final text = LinkKey.random().encode();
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

    test('is not written by accident', () {
      final key = LinkKey.random();
      expect('$key', isNot(contains(key.encode())));
    });
  });

  test('a link is an address that a browser opens, with the key after #', () {
    final key = LinkKey.random();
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

  group('words', () {
    final key = LinkKey.random(Random(1)).bytes;

    test('travel sealed, and open for the same purpose only', () {
      final ask = sealWords(key, {'code': '418205'}, kLinkAsk);
      expect(latin1.decode(ask), isNot(contains('418205')));
      expect(openWords(key, ask, kLinkAsk), {'code': '418205'});
      expect(openWords(key, ask, linkAnswerTo(ask)), isNull);
      expect(openWords(LinkKey.random(Random(2)).bytes, ask, kLinkAsk), isNull);
    });

    test('are another message each time', () {
      final words = {'code': '418205'};
      expect(
        sealWords(key, words, kLinkAsk),
        isNot(sealWords(key, words, kLinkAsk)),
      );
    });

    test('an answer belongs to the one question it was given to', () {
      final one = sealWords(key, {'code': '418205'}, kLinkAsk);
      final two = sealWords(key, {'code': '418205'}, kLinkAsk);
      final answer = sealWords(key, {'ok': true}, linkAnswerTo(one));
      expect(openWords(key, answer, linkAnswerTo(one)), {'ok': true});
      expect(openWords(key, answer, linkAnswerTo(two)), isNull);
    });

    test('keep every letter', () {
      final words = {
        'from': 'Ноутбук Đorđa',
        'files': [
          {'name': 'Пляж 🏖.jpg', 'bytes': 1234567890123},
        ],
      };
      expect(openWords(key, sealWords(key, words, kLinkAsk), kLinkAsk), words);
    });

    test('anything else is no message', () {
      expect(openWords(key, Uint8List(0), kLinkAsk), isNull);
      expect(openWords(key, Uint8List(39), kLinkAsk), isNull);
      expect(openWords(key, Uint8List(200), kLinkAsk), isNull);
      // Sealed rightly, and not an object.
      for (final text in ['[1]', '"a"', '7', 'null', '{', '']) {
        final nonce = Uint8List(24);
        final sealed = BytesBuilder()
          ..add(nonce)
          ..add(seal(key, nonce, utf8.encode(text), purpose: kLinkAsk));
        expect(openWords(key, sealed.toBytes(), kLinkAsk), isNull);
      }
      final nonce = Uint8List(24);
      final broken = BytesBuilder()
        ..add(nonce)
        ..add(seal(key, nonce, [0xff, 0xfe], purpose: kLinkAsk));
      expect(openWords(key, broken.toBytes(), kLinkAsk), isNull);
    });
  });

  test('a file is sealed for its own place in the list', () {
    expect(utf8.decode(linkFilePurpose(3)), 'file syncer link file 3');
    expect(linkFilePurpose(1), isNot(linkFilePurpose(11)));
  });
}
