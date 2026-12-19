import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/link_web.dart';
import 'package:screensync_protocol/protocol.dart';

void main() {
  final html = File('assets/link/page.html').readAsStringSync();
  final cipher = File('assets/link/cipher.js').readAsStringSync();
  final web = linkWebPage(html: html, cipher: cipher);

  /// The texts between `<tag …>` and `</tag>`, without those of type JSON.
  List<String> inside(String tag) => [
    for (final found in RegExp(
      '<$tag([^>]*)>(.*?)</$tag>',
      dotAll: true,
    ).allMatches(web.page))
      if (!found.group(1)!.contains('json')) found.group(2)!,
  ];

  Map<String, Object?> words() => jsonDecode(
    RegExp(
      '<script type="application/json" id="words">(.*?)</script>',
      dotAll: true,
    ).firstMatch(web.page)!.group(1)!,
  ) as Map<String, Object?>;

  test('the page is one document that asks nobody else for anything', () {
    // Nothing is loaded by a tag…
    expect(web.page, isNot(contains(' src=')));
    expect(web.page, isNot(contains('@import')));
    // (A drawing may name a part of itself.)
    expect(web.page, isNot(matches(RegExp(r'url\((?!#)'))));
    // …and no address stands in it but the names the drawings need and
    // those of the cipher's licence.
    final addresses = RegExp(
      r'https?:[^\s"'
      "'"
      r')<>]+',
    ).allMatches(web.page).map((m) => m.group(0)!).toSet();
    expect(
      addresses.where(
        (a) =>
            !a.startsWith('http://www.w3.org/2000/svg') &&
            !a.startsWith('https://paulmillr.com'),
      ),
      isEmpty,
    );
  });

  test('its policy lets exactly its own scripts and styles run', () {
    expect(inside('script'), hasLength(2));
    expect(inside('style'), hasLength(1));
    String hash(String text) =>
        "'sha256-${base64.encode(sha256.convert(utf8.encode(text)).bytes)}'";
    final parts = {
      for (final part in web.policy.split('; '))
        part.split(' ').first: part.split(' ').skip(1).toList(),
    };
    expect(parts['default-src'], ["'none'"]);
    expect(parts['script-src'], inside('script').map(hash).toList());
    expect(parts['style-src'], inside('style').map(hash).toList());
    expect(parts['connect-src'], ["'self'"]);
    expect(parts['img-src'], ['blob:', 'data:']);
    for (final nobody in ['base-uri', 'form-action', 'frame-ancestors']) {
      expect(parts[nobody], ["'none'"], reason: nobody);
    }
    expect(web.policy, isNot(contains('unsafe')));
    // No style or handler stands in a tag: the policy would stop it.
    expect(web.page, isNot(matches(RegExp(r'<[a-z][^>]* style='))));
    expect(web.page, isNot(matches(RegExp(r'<[a-z][^>]* on[a-z]+='))));
  });

  test('it has the cipher, whole', () {
    expect(inside('script').first, cipher);
    expect(cipher, contains('Paul Miller'));
  });

  test('its lines end as a browser reads them, whatever the files on this '
      'computer have: the policy would stop it otherwise', () {
    String windows(String text) => text.replaceAll('\n', '\r\n');
    final there = linkWebPage(html: windows(html), cipher: windows(cipher));
    expect(there.page, web.page);
    expect(there.policy, web.policy);
  });

  test('it has every word in every language', () {
    final all = words();
    expect(all.keys, [for (final lang in Lang.values) lang.code]);
    final english = all['en']! as Map<String, Object?>;
    for (final lang in Lang.values) {
      final own = all[lang.code]! as Map<String, Object?>;
      expect(own, stringsOf(lang).linkPage);
      expect(own.keys, english.keys, reason: lang.code);
      for (final MapEntry(:key, :value) in own.entries) {
        expect(value, isNotEmpty);
        // What the page puts into a sentence is there in each language.
        Set<String> places(Object? text) => {
          for (final m in RegExp(r'\{\w+\}').allMatches('$text')) m.group(0)!,
        };
        expect(
          places(value),
          places(english[key]),
          reason: '$key ${lang.code}',
        );
      }
      if (lang != Lang.en) {
        final same = [
          for (final key in own.keys)
            if (own[key] == english[key]) key,
        ];
        // "KB" is "KB" in Serbian too.
        expect(same.where((key) => !key.startsWith('unit')), isEmpty);
      }
    }
  });

  test('it uses every word it is given, and no other', () {
    final script = inside('script').last;
    final used = {
      for (final m in RegExp(r'\bt\.(\w+)').allMatches(script)) m.group(1)!,
    };
    final given = (words()['en']! as Map<String, Object?>).keys.toSet();
    expect(used.difference(given), isEmpty, reason: 'words nobody wrote');
    expect(
      given.difference(used),
      // Said without a script, where it cannot run.
      {'noscript'},
      reason: 'words nobody sees',
    );
    for (final lang in Lang.values) {
      expect(web.page, contains(stringsOf(lang).linkPage['noscript']));
    }
  });

  test('no word can end its script or begin a tag', () {
    final between = RegExp(
      '<script type="application/json" id="words">(.*?)</script>',
      dotAll: true,
    ).firstMatch(web.page)!.group(1)!;
    expect(between, isNot(contains('<')));
    expect(linkWords({'a': '</script><b>'}), r'{"a":"\u003c/script>\u003cb>"}');
  });

  test('the page counts as the device does', () {
    final script = inside('script').last;
    for (final line in [
      'const PIECE = $kLinkPiece;',
      'const TAG = $kSealTag;',
      'const SALT = $kLinkSalt;',
      'const NONCE = $kSealNonce;',
      'const HALF = $kLinkHalf;',
      "const ASK = 'file syncer link ask ';",
      "const ANSWER = 'file syncer link answer ';",
      "const FILE = 'file syncer link file ';",
    ]) {
      expect(script, contains(line));
    }
    expect(
      utf8.decode(linkFilePurpose(0)),
      startsWith('file syncer link file '),
    );
    for (final path in [kLinkOpenSegment, kLinkFileSegment, kLinkGotSegment]) {
      expect(script, contains("ask('/$path'"));
      expect(
        utf8.decode(linkAskTo(path)),
        'file syncer link ask /$path',
        reason: 'the page seals each question for the path it goes to',
      );
    }
    expect(script, contains('utf8.encode(ASK + path)'));
  });

  test('a page without its places is refused, not served half made', () {
    expect(
      () => linkWebPage(html: '<p>nothing</p>', cipher: cipher),
      throwsStateError,
    );
  });
}
