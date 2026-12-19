/// The page that a shared link opens in somebody's browser, put together:
/// `assets/link/page.html` with what it unlocks with
/// (`assets/link/cipher.js`) and the words in every language
/// ([Strings.linkPage]).
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'l10n.dart';

/// Where the two parts lie among the app's assets.
const kLinkPageAsset = 'assets/link/page.html';
const kLinkCipherAsset = 'assets/link/cipher.js';

/// The whole page, one document that loads nothing, and the content
/// security policy to serve it with: it names this page's own scripts and
/// styles by what they are, so that nothing else can ever run in it, and
/// lets it talk to the device it came from and to nobody else.
({String page, String policy}) linkWebPage({
  required String html,
  required String cipher,
}) {
  // A browser reads every line as ending so before it looks at what the
  // policy allows; a copy of the code on Windows may have others.
  String lines(String text) => text.replaceAll('\r\n', '\n');
  var page = lines(html);
  for (final (place, text) in [
    ('/*cipher*/', lines(cipher)),
    (
      '/*words*/',
      linkWords({
        for (final lang in Lang.values) lang.code: stringsOf(lang).linkPage,
      }),
    ),
    (
      '<!--noscript-->',
      [
        for (final lang in Lang.values)
          '<p>${stringsOf(lang).linkPage['noscript']}</p>',
      ].join(),
    ),
  ]) {
    if (!page.contains(place)) throw StateError('The page has no $place');
    page = page.replaceFirst(place, text);
  }
  String allowed(String tag) => [
    for (final part in RegExp(
      '<$tag([^>]*)>(.*?)</$tag>',
      dotAll: true,
    ).allMatches(page))
      // The words are read, not run.
      if (!part.group(1)!.contains('json'))
        "'sha256-${base64.encode(sha256.convert(utf8.encode(part.group(2)!)).bytes)}'",
  ].join(' ');
  return (
    page: page,
    policy: [
      "default-src 'none'",
      'script-src ${allowed('script')}',
      'style-src ${allowed('style')}',
      // A picture that was unlocked, and the little one in the tab.
      'img-src blob: data:',
      "connect-src 'self'",
      "base-uri 'none'",
      "form-action 'none'",
      "frame-ancestors 'none'",
    ].join('; '),
  );
}

/// [words] as JSON that can stand inside a script: nothing in it begins a
/// tag.
String linkWords(Object? words) => jsonEncode(words).replaceAll('<', r'\u003c');
