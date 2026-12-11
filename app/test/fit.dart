/// What the checks of Review Focus 3 ask of a screen at its smallest:
/// what can be clicked takes the click, and what is said is whole.
library;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Matches a rectangle that holds [point].
Matcher _containsPoint(Offset point) =>
    predicate<Rect>((rect) => rect.contains(point), 'holds $point');

/// What can be clicked, after scrolling to it where the page scrolls,
/// takes the click: it is not under anything, and it is inside the
/// [window].
Future<void> reachable(
  WidgetTester tester,
  Finder finder,
  Size window,
  String reason,
) async {
  expect(finder, findsWidgets, reason: reason);
  await tester.ensureVisible(finder.first);
  await tester.pump();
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
