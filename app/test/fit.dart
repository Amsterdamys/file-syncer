/// What the checks of Review Focus 3 ask of a screen at its smallest:
/// what can be clicked takes the click, and what is said is whole.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Matches a rectangle that holds [point].
Matcher _containsPoint(Offset point) =>
    predicate<Rect>((rect) => rect.contains(point), 'holds $point');

/// What can be clicked, after scrolling to it where the page scrolls,
/// takes the click: it is not under anything, and it is inside the
/// [window].
///
/// Before the click, a scroll still under way ends, as it has for a user:
/// while a page scrolls by itself, as a text field does for a moment to
/// bring its caret into view after a key, what it holds takes no click.
Future<void> reachable(
  WidgetTester tester,
  Finder finder,
  Size window,
  String reason,
) async {
  expect(finder, findsWidgets, reason: reason);
  await tester.ensureVisible(finder.first);
  await tester.pump();
  final scrolling = Scrollable.maybeOf(tester.element(finder.first))
      ?.position
      .isScrollingNotifier;
  for (var i = 0; i < 40 && (scrolling?.value ?? false); i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  final box = tester.renderObject<RenderBox>(finder.first);
  final middle = box.localToGlobal(box.size.center(Offset.zero));
  expect(
    Offset.zero & window,
    _containsPoint(middle),
    reason: '$reason is in the window',
  );
  final hit = tester.hitTestOnBinding(middle);
  expect(
    hit.path.any((entry) => entry.target == box),
    isTrue,
    reason: '$reason can be hit',
  );
}

/// Text that was not cut to nothing: it is whole, and it has room to be
/// read.
void whole(WidgetTester tester, Finder finder, String reason) {
  final shown = tester.renderObject<RenderParagraph>(finder.first);
  expect(shown.didExceedMaxLines, isFalse, reason: reason);
  expect(shown.size.width, greaterThan(20), reason: reason);
  expect(shown.size.height, greaterThan(8), reason: reason);
}

/// A name on one line that may end in "…" but still shows enough of
/// itself to be read.
void notCutToNothing(WidgetTester tester, Finder finder, String reason) {
  final shown = tester.renderObject<RenderParagraph>(finder.first);
  expect(shown.size.width, greaterThan(40), reason: reason);
  expect(shown.size.height, greaterThan(8), reason: reason);
}

/// The family [wordsWhole] lays text out in: Roboto, the font of Android,
/// as Flutter itself ships it, under a name of its own, so that the
/// screens under test keep the test font.
const _wordFont = 'RobotoForWords';

Future<void>? _wordFontLoaded;

/// Loads the font [wordsWhole] measures with, from Flutter's own copy of
/// Roboto (`bin/cache/artifacts/material_fonts`, near the engine that runs
/// the tests). Call it from `setUpAll`.
Future<void> loadWordFont() => _wordFontLoaded ??= _loadWordFont();

Future<void> _loadWordFont() async {
  // The engine lives in bin/cache/artifacts/engine/<platform>/.
  var dir = File(Platform.resolvedExecutable).parent;
  Directory? fonts;
  for (var up = 0; up < 6 && fonts == null; up++) {
    final candidate = Directory('${dir.path}/material_fonts');
    if (candidate.existsSync()) fonts = candidate;
    dir = dir.parent;
  }
  if (fonts == null) {
    throw StateError('Roboto not found near ${Platform.resolvedExecutable}');
  }
  final loader = FontLoader(_wordFont);
  for (final weight in ['Light', 'Regular', 'Medium', 'Bold', 'Black']) {
    final bytes = File('${fonts.path}/Roboto-$weight.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}

/// What the tests name devices, files and folders: names that a user
/// gives may have no space, and may break anywhere ([wordsWhole]).
final sampleNames = [
  'MacBook Pro',
  'Pixel 8',
  'iPad',
  'Windows laptop',
  "Jordan's MacBook Pro",
  'Jordan’s MacBook Pro',
  'Office laptop with a very long device name',
  'Jordan’s MacBook Pro with a long name too',
  'Windows laptop of the second floor office',
  'A very long device name of thirty chars',
  'Xiaomi 11T Pro рабочий телефон 12',
  for (final letter in 'ABCDEVW'.split('')) letter * 30,
  for (var i = 0; i <= 8; i++) '${'W' * 28} $i',
  'Quarterly-report-final-version-with-a-very-long-name.docx',
  'Another-quite-long-file-name-for-the-second.pdf',
  'A-third-file-with-a-name-that-is-long.mp4',
  'Отчёт о проделанной работе за четвёртый квартал 2026 года '
      '(окончательная версия).docx',
  'holiday-in-the-mountains.mp4',
];

/// [theme] with its words in Roboto, the font [wordsWhole] measures in:
/// for a test whose screen must decide what fits as a phone does. The test
/// font, near twice as wide, decides otherwise: in it, for one, Send file
/// and Send text stand one under the other in Russian on any small phone.
/// Needs [loadWordFont].
ThemeData inWordFont(ThemeData theme) => theme.copyWith(
  textTheme: theme.textTheme.apply(fontFamily: _wordFont),
  primaryTextTheme: theme.primaryTextTheme.apply(fontFamily: _wordFont),
);

/// Whether a line may end after [char] without cutting a word.
bool _breaksAfter(String char) => const {
  ' ',
  '\t',
  '\n',
  '-',
  // A hyphen, an en dash, an em dash, a slash.
  '\u2010',
  '\u2013',
  '\u2014',
  '/',
  // A soft hyphen and a zero-width space.
  '\u00AD',
  '\u200B',
}.contains(char);

/// [span] with every piece of text in [_wordFont], all else as it was.
InlineSpan _inWordFont(InlineSpan span) {
  if (span is! TextSpan) return span;
  return TextSpan(
    text: span.text,
    style: (span.style ?? const TextStyle()).copyWith(
      fontFamily: _wordFont,
      fontFamilyFallback: const [],
    ),
    children: span.children?.map(_inWordFont).toList(),
    locale: span.locale,
    spellOut: span.spellOut,
  );
}

/// Fails when a word of a text on the screen is cut over two lines: in
/// every paragraph shown, each line must end at a space or a hyphen (or a
/// dash or a slash), or where its text ends. What lies inside one of
/// [sampleNames] or of [names] (what a user typed or chose: a device's or
/// a file's name, a folder) may break anywhere, as it may have no space
/// at all. A paragraph whose whole text is one of [known] is not looked
/// at: a cut that `docs/open-items.md` lists, until it is fixed.
///
/// The test font draws every letter one em wide, near twice what a real
/// font does, so each paragraph is laid out again in Roboto, at the width
/// it was given. Roboto is the font of Android; those of Apple and
/// Microsoft are close to it.
void wordsWhole(
  WidgetTester tester,
  String reason, {
  Iterable<String> names = const [],
  Iterable<String> known = const [],
}) {
  assert(
    _wordFontLoaded != null,
    'wordsWhole needs loadWordFont() in setUpAll',
  );
  final cuts = <String>[];
  for (final element in find.byType(RichText).evaluate()) {
    final paragraph = element.renderObject;
    if (paragraph is! RenderParagraph || !paragraph.hasSize) continue;
    if (!paragraph.softWrap) continue;
    final text = paragraph.text.toPlainText(includeSemanticsLabels: false);
    if (known.contains(text)) continue;
    // A widget inside the text: what stands around it cannot be laid out
    // without it.
    if (text.contains('\uFFFC')) continue;
    final width = paragraph.constraints.maxWidth;
    if (!width.isFinite) continue;
    final painter = TextPainter(
      text: _inWordFont(paragraph.text),
      textAlign: paragraph.textAlign,
      textDirection: paragraph.textDirection,
      textScaler: paragraph.textScaler,
      maxLines: paragraph.maxLines,
      ellipsis: paragraph.overflow == TextOverflow.ellipsis ? '\u2026' : null,
      locale: paragraph.locale,
      strutStyle: paragraph.strutStyle,
      textWidthBasis: paragraph.textWidthBasis,
      textHeightBehavior: paragraph.textHeightBehavior,
    )..layout(maxWidth: width);
    final free = <int>{};
    for (final name in [
      ...sampleNames,
      ...names,
    ].where((name) => name.isNotEmpty)) {
      for (
        var at = text.indexOf(name);
        at >= 0;
        at = text.indexOf(name, at + 1)
      ) {
        for (var i = at + 1; i < at + name.length; i++) {
          free.add(i);
        }
      }
    }
    // Each place where a line starts: there the caret moves down.
    var line = painter
        .getOffsetForCaret(const TextPosition(offset: 0), Rect.zero)
        .dy;
    for (var at = 1; at < text.length; at++) {
      // Not between the two halves of one character.
      if (text.codeUnitAt(at) & 0xFC00 == 0xDC00) continue;
      final dy = painter
          .getOffsetForCaret(TextPosition(offset: at), Rect.zero)
          .dy;
      // Past what "…" cut off.
      if (dy < line - 0.5) break;
      if (dy <= line + 0.5) continue;
      line = dy;
      if (free.contains(at) || _breaksAfter(text[at - 1])) continue;
      cuts.add('"${text.substring(0, at)}|${text.substring(at)}"');
    }
    painter.dispose();
  }
  if (cuts.isNotEmpty) {
    fail('$reason: a word is cut at a line\'s end (|): ${cuts.join(', ')}');
  }
}
