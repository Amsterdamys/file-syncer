import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/fit_column.dart';

void main() {
  /// A box [height] high, with a key to find it by.
  Widget box(String key, double height) => SizedBox(
    key: ValueKey(key),
    height: height,
    child: const ColoredBox(color: Color(0xFF123456)),
  );

  /// Something that would be [wants] high, and is as high as it is let:
  /// it writes down the most it was given.
  Widget grid(String key, double wants, List<double> given) => LayoutBuilder(
    builder: (context, constraints) {
      given.add(constraints.maxHeight);
      return SizedBox(
        key: ValueKey(key),
        height: wants < constraints.maxHeight ? wants : constraints.maxHeight,
      );
    },
  );

  /// [column] in a page 400 wide and [height] high that scrolls.
  Future<void> pump(
    WidgetTester tester,
    Widget Function(double height) column, {
    double height = 600,
  }) {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 400,
            height: height,
            child: LayoutBuilder(
              builder: (context, page) => SingleChildScrollView(
                child: KeyedSubtree(
                  key: const ValueKey('column'),
                  child: column(page.maxHeight),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Rect at(WidgetTester tester, String key) =>
      tester.getRect(find.byKey(ValueKey(key)));

  testWidgets('with room for everything the children stand one under the '
      'other, as wide as the column, and the last one at the foot', (
    tester,
  ) async {
    final given = <double>[];
    await pump(
      tester,
      (height) => FitColumn(
        extent: height,
        flex: 1,
        anchorLast: true,
        children: [box('head', 50), grid('grid', 200, given), box('foot', 100)],
      ),
    );
    expect(at(tester, 'head'), const Rect.fromLTWH(0, 0, 400, 50));
    expect(at(tester, 'grid'), const Rect.fromLTWH(0, 50, 400, 200));
    expect(at(tester, 'foot'), const Rect.fromLTWH(0, 500, 400, 100));
    expect(at(tester, 'column').height, 600);
    // The one that gives way may be as high as what the others leave.
    expect(given.last, 450);
  });

  testWidgets('without the anchor the last one follows the others', (
    tester,
  ) async {
    await pump(
      tester,
      (height) => FitColumn(
        extent: height,
        flex: 1,
        children: [box('head', 50), grid('grid', 200, []), box('foot', 100)],
      ),
    );
    expect(at(tester, 'foot').top, 250);
  });

  testWidgets('with too little room, the one that gives way gets what is '
      'left, and nothing leaves the page', (tester) async {
    final given = <double>[];
    await pump(
      tester,
      height: 300,
      (height) => FitColumn(
        extent: height,
        flex: 1,
        minFlex: 80,
        anchorLast: true,
        children: [box('head', 50), grid('grid', 400, given), box('foot', 100)],
      ),
    );
    expect(given.last, 150);
    expect(at(tester, 'grid').height, 150);
    expect(at(tester, 'foot'), const Rect.fromLTWH(0, 200, 400, 100));
    expect(at(tester, 'column').height, 300);
  });

  testWidgets('it never gets less than its least: then the column is '
      'higher than the page, which scrolls', (tester) async {
    final given = <double>[];
    await pump(
      tester,
      height: 200,
      (height) => FitColumn(
        extent: height,
        flex: 1,
        minFlex: 80,
        anchorLast: true,
        children: [box('head', 50), grid('grid', 400, given), box('foot', 100)],
      ),
    );
    expect(given.last, 80);
    expect(at(tester, 'column').height, 230);
    expect(at(tester, 'foot').top, 130);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a column inside the one that gives way shrinks its own '
      'part, and says what it is short by when that is not enough', (
    tester,
  ) async {
    final given = <double>[];
    Widget page(double height) => FitColumn(
      extent: height,
      flex: 1,
      anchorLast: true,
      children: [
        box('panel', 60),
        // The list: its heading, its grid, the line under it.
        Padding(
          padding: EdgeInsets.zero,
          child: LayoutBuilder(
            builder: (context, _) => FitColumn(
              key: const ValueKey('list'),
              flex: 1,
              minFlex: 90,
              children: [
                box('heading', 40),
                grid('grid', 270, given),
                box('line', 30),
              ],
            ),
          ),
        ),
        box('cards', 200),
      ],
    );
    // Room for all of it: the list is as high as it wants to be.
    await pump(tester, page, height: 660);
    expect(at(tester, 'list').height, 340);
    expect(at(tester, 'grid').height, 270);
    expect(at(tester, 'cards').top, 460);
    // Less: the grid gives way, the cards stay at the foot.
    await pump(tester, page, height: 500);
    expect(at(tester, 'grid').height, 170);
    expect(at(tester, 'list').height, 240);
    expect(at(tester, 'cards'), const Rect.fromLTWH(0, 300, 400, 200));
    expect(at(tester, 'column').height, 500);
    // Too little even for the least of the grid: the page is higher.
    await pump(tester, page, height: 380);
    expect(at(tester, 'grid').height, 90);
    expect(at(tester, 'list').height, 160);
    expect(at(tester, 'column').height, 420);
    expect(at(tester, 'cards').top, 220);
    expect(tester.takeException(), isNull);
  });

  testWidgets('in a place of a set height it is as high as its children, '
      'and no higher than the place', (tester) async {
    final given = <double>[];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300, maxHeight: 250),
            child: FitColumn(
              key: const ValueKey('column'),
              flex: 0,
              minFlex: 20,
              children: [grid('grid', 400, given), box('foot', 100)],
            ),
          ),
        ),
      ),
    );
    expect(given.last, 150);
    expect(at(tester, 'column'), const Rect.fromLTWH(0, 0, 300, 250));
    expect(at(tester, 'foot').top, 150);
  });

  testWidgets('what it holds takes taps where it stands', (tester) async {
    var taps = 0;
    await pump(
      tester,
      (height) => FitColumn(
        extent: height,
        flex: 0,
        anchorLast: true,
        children: [
          grid('grid', 100, []),
          GestureDetector(onTap: () => taps++, child: box('foot', 100)),
        ],
      ),
    );
    await tester.tapAt(const Offset(200, 550));
    expect(taps, 1);
    await tester.tapAt(const Offset(200, 300));
    expect(taps, 1);
  });
}
