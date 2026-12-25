import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/device_art.dart';
import 'package:screensync/src/once.dart';
import 'package:screensync_protocol/protocol.dart';

void main() {
  Widget on(Widget child, {bool still = false}) => MaterialApp(
    theme: appTheme(Brightness.light),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: Center(child: child),
    ),
  );

  testWidgets('Once runs a single time and comes to rest', (tester) async {
    final seen = <double>[];
    Widget once() => Once(
      duration: const Duration(milliseconds: 400),
      builder: (context, t) {
        seen.add(t);
        return const SizedBox();
      },
    );
    await tester.pumpWidget(on(once()));
    expect(seen.last, 0);
    await tester.pump(const Duration(milliseconds: 200));
    expect(seen.last, inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(seen.last, 1);
    // Built again: it does not start over.
    await tester.pumpWidget(on(once()));
    expect(seen.last, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('with less motion asked for it is at its end at once', (
    tester,
  ) async {
    final seen = <double>[];
    await tester.pumpWidget(
      on(
        still: true,
        Once(
          duration: const Duration(milliseconds: 400),
          builder: (context, t) {
            seen.add(t);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(seen, everyElement(1));
    // Nothing ticks.
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('two devices that meet: this one at the left, one of the '
      'other kind at the right, which lights up last; nothing of it is read '
      'out', (tester) async {
    final handle = tester.ensureSemantics();
    for (final (own, other) in [
      (DeviceType.phone, DeviceType.pc),
      (DeviceType.tablet, DeviceType.pc),
      (DeviceType.pc, DeviceType.phone),
    ]) {
      await tester.pumpWidget(on(DevicesMeet(own, key: ValueKey(own))));
      List<DeviceArt> arts() =>
          tester.widgetList<DeviceArt>(find.byType(DeviceArt)).toList();
      expect([for (final art in arts()) art.type], [own, other]);
      expect([for (final art in arts()) art.away], [false, true]);
      await tester.pumpAndSettle();
      expect([for (final art in arts()) art.away], [false, false]);
    }
    expect(find.bySemanticsLabel(RegExp('.')), findsNothing);
    handle.dispose();
  });
}
