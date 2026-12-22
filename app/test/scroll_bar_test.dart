import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/compose_page.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/recipients.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/settings.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/transfer_detail.dart' as detail;

import 'fakes.dart';
import 'transfer_samples.dart';

/// On a computer Flutter draws the bar of a list over the list's own end,
/// this wide: 8, and 2 from the edge. What is there is covered by it, and
/// a press there takes the bar.
const barWidth = 10.0;

/// Where the bar of [scroller] begins; there must be one, and only one.
double barLeft(WidgetTester tester, Finder scroller) {
  final bars = [
    ...find
        .ancestor(of: scroller, matching: find.byType(Scrollbar))
        .evaluate()
        .where((bar) => !_between(bar, scroller.evaluate().single)),
    ...find
        .descendant(of: scroller, matching: find.byType(Scrollbar))
        .evaluate()
        .where((bar) => !_between(scroller.evaluate().single, bar)),
  ];
  expect(bars, hasLength(1), reason: 'one bar, not two over each other');
  final box = bars.single.renderObject! as RenderBox;
  return box.localToGlobal(box.size.topRight(Offset.zero)).dx - barWidth;
}

/// Whether [below] lies in what scrolls under [above]: then the bar of
/// the two is another list's.
bool _between(Element above, Element below) {
  var found = false;
  below.visitAncestorElements((element) {
    if (element == above) return false;
    if (element is RenderObjectElement &&
        element.renderObject is RenderAbstractViewport) {
      found = true;
    }
    return !found;
  });
  return found;
}

void main() {
  const mac = TargetPlatformVariant({TargetPlatform.macOS});
  late FakeApp app;
  late FakeSend send;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
  });

  Future<void> host(WidgetTester tester, Widget body, {Size? size}) {
    tester.view.physicalSize = size ?? const Size(810, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      Device(
        phone: false,
        child: MaterialApp(
          theme: appTheme(Brightness.light, desktop: true),
          home: Scaffold(body: body),
        ),
      ),
    );
  }

  testWidgets('the bar of the devices stands beside their tiles, and the '
      'tiles end where what is over and under them does', (tester) async {
    send.rows = [
      for (var i = 0; i < 9; i++)
        DeviceChoice(
          SavedDevice(id: 'd$i', name: 'Device $i'),
          found: true,
          chosen: false,
        ),
    ];
    await host(
      tester,
      Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 372,
          child: RecipientList(send: send, s: app.strings, desktop: true),
        ),
      ),
    );
    final scroller = find.descendant(
      of: find.byKey(const ValueKey('recipients-grid')),
      matching: find.byType(SingleChildScrollView),
    );
    final left = barLeft(tester, scroller);
    final ends = [
      for (final tile in find.byType(RecipientTile).evaluate())
        tester.getRect(find.byWidget(tile.widget)).right,
    ]..sort();
    expect(ends, isNotEmpty);
    expect(ends.last, lessThanOrEqualTo(left));
    expect(
      tester.getRect(find.byKey(const ValueKey('search-again'))).right,
      lessThanOrEqualTo(left),
    );
  }, variant: mac);

  testWidgets('on a transfer\'s page the bar of the devices stands beside '
      'their tiles, and that of the left column beside the column', (
    tester,
  ) async {
    await pumpHost(
      tester,
      app,
      send,
      desktop: true,
      size: const Size(1190, 420),
      wordFont: true,
    );
    send.show(
      sendOf([
        sendingTo('MacBook Pro', trip(const [14.4, 32.76, 9.12, 0, 0])),
        for (final name in ['iPad', 'Laptop', 'Studio', 'Tablet', 'Office'])
          next(name),
      ]),
    );
    await rest(tester);
    final tiles = find.byKey(const ValueKey('tiles-scroll'));
    final left = barLeft(tester, tiles);
    for (final tile in find.byType(detail.RecipientTile).evaluate()) {
      expect(
        tester.getRect(find.byWidget(tile.widget)).right,
        lessThanOrEqualTo(left),
      );
    }
    final column = find
        .ancestor(of: tiles, matching: find.byType(SingleChildScrollView))
        .first;
    expect(
      tester.getRect(find.byType(detail.RecipientTiles)).right,
      lessThanOrEqualTo(barLeft(tester, column)),
    );
    final list = find.byKey(const ValueKey('queue-list'));
    final beside = barLeft(tester, list);
    for (final line
        in find
            .descendant(of: list, matching: find.byType(detail.FileLine))
            .evaluate()) {
      expect(
        tester.getRect(find.byWidget(line.widget)).right,
        lessThanOrEqualTo(beside),
      );
    }
  }, variant: mac);

  testWidgets('the bar of a long text stands beside its lines while it is '
      'written', (tester) async {
    await host(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showComposer(
            context,
            s: en,
            recipients: const ['Pixel 8'],
            initial: 'a line of the text ' * 200,
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final words = find.byType(EditableText);
    expect(
      tester.getRect(words).right,
      lessThanOrEqualTo(barLeft(tester, words)),
    );
  }, variant: mac);

  testWidgets('the bar of a box stands beside what it says', (tester) async {
    await host(
      tester,
      Center(
        child: Panel(
          title: 'Title',
          actions: [AppButton(label: 'Go', onPressed: () {})],
          child: const SizedBox(key: ValueKey('body'), height: 900),
        ),
      ),
    );
    final body = tester.getRect(find.byKey(const ValueKey('body')));
    final scroller = find.byType(SingleChildScrollView);
    expect(body.right, lessThanOrEqualTo(barLeft(tester, scroller)));
    // The buttons end where the words do.
    expect(tester.getRect(find.byType(AppButton)).right, body.right);
  }, variant: mac);
}
