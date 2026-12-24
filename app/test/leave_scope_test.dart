import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/popups.dart';

// The way back out of a page that a controller owns: the system may take
// the page away itself (the swipe from the edge of an iPhone, Android's
// Back with the page behind showing), and the controller hears of it.
void main() {
  late int left;

  setUp(() => left = 0);

  /// Opens [page] over a home, the way the host of the pages does; as the
  /// only page there is when [first].
  Future<void> open(
    WidgetTester tester,
    Widget page, {
    bool first = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(home: first ? page : const Scaffold(body: Text('home'))),
    );
    if (first) return;
    Navigator.of(tester.element(find.text('home')))
        .push(MaterialPageRoute<void>(builder: (_) => Leaving(child: page)));
    await tester.pumpAndSettle();
  }

  ModalRoute<Object?> routeOf(WidgetTester tester) =>
      ModalRoute.of(tester.element(find.text('page')))!;

  SnapshotController heldOf(WidgetTester tester) =>
      tester.widget<SnapshotWidget>(find.byType(SnapshotWidget)).controller;

  Widget page({bool leaves = true}) => LeaveScope(
    leaves: leaves,
    onLeave: () => left++,
    child: const Scaffold(body: Text('page')),
  );

  testWidgets('a page that leaving takes away can be swiped back, and the '
      'controller hears of it once', (tester) async {
    await open(tester, page());
    expect(routeOf(tester).popGestureEnabled, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(left, 1);
    expect(find.text('page'), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('what the page showed stays drawn while it goes: the '
      'controller hears a frame later, of a page that is held', (tester) async {
    await open(tester, page());
    expect(heldOf(tester).allowSnapshotting, isFalse);
    await tester.binding.handlePopRoute();
    expect(left, 0);
    expect(heldOf(tester).allowSnapshotting, isTrue);
    await tester.pump();
    expect(left, 1);
    await tester.pumpAndSettle();
    expect(left, 1);
  });

  testWidgets('a page that leaving does not take away is not swiped; Back '
      'tells it, and it stays', (tester) async {
    await open(tester, page(leaves: false));
    expect(routeOf(tester).popGestureEnabled, isFalse);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(left, 1);
    expect(find.text('page'), findsOneWidget);
  });

  testWidgets('a page that opened by itself waits out the settle before it '
      'can be swiped or backed away', (tester) async {
    await open(
      tester,
      Steady(
        mark: 1,
        builder: (context, late) => LeaveScope(
          onLeave: late(() => left++),
          child: const Scaffold(body: Text('page')),
        ),
      ),
    );
    expect(routeOf(tester).popGestureEnabled, isFalse);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(left, 0);
    expect(find.text('page'), findsOneWidget);
    await tester.pump(kPopupSettle);
    await tester.pump();
    expect(routeOf(tester).popGestureEnabled, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(left, 1);
    expect(find.text('page'), findsNothing);
  });

  testWidgets('the only page there is stays: Back tells it and the app is '
      'not left', (tester) async {
    await open(tester, page(), first: true);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(left, 1);
    expect(find.text('page'), findsOneWidget);
  });

  testWidgets('without a holder above, the controller hears at once', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('home'))),
    );
    Navigator.of(tester.element(find.text('home')))
        .push(MaterialPageRoute<void>(builder: (_) => page()));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    expect(left, 1);
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });
}
