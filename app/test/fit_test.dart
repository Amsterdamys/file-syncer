import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fit.dart' as fit;

/// The check that no word is cut over two lines.
void main() {
  setUpAll(fit.loadWordFont);

  Future<void> show(WidgetTester tester, String text, double width) =>
      tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: width,
              child: Text(text, style: const TextStyle(fontSize: 28)),
            ),
          ),
        ),
      );

  testWidgets('lines that end at spaces pass', (tester) async {
    await show(tester, 'Stop sending now', 130);
    fit.wordsWhole(tester, 'spaces');
  });

  testWidgets('a word cut over two lines fails, and is named', (tester) async {
    await show(tester, 'Остановить отправку', 120);
    expect(
      () => fit.wordsWhole(tester, 'cut'),
      throwsA(
        isA<TestFailure>().having(
          (failure) => failure.message,
          'message',
          allOf(contains('cut'), contains('Остан'), contains('|')),
        ),
      ),
    );
  });

  testWidgets('a line that ends after a hyphen passes: the word goes on in '
      'the next line', (tester) async {
    await show(tester, 'self-contained', 150);
    // In Roboto too, the two halves stand on two lines.
    final painter = TextPainter(
      text: const TextSpan(
        text: 'self-contained',
        style: TextStyle(fontSize: 28, fontFamily: 'RobotoForWords'),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 150);
    expect(painter.computeLineMetrics(), hasLength(2));
    painter.dispose();
    fit.wordsWhole(tester, 'hyphen');
  });

  testWidgets('a known cut passes only as the whole text it names', (
    tester,
  ) async {
    await show(tester, 'Остановить отправку', 120);
    fit.wordsWhole(tester, 'known', known: const ['Остановить отправку']);
    expect(
      () => fit.wordsWhole(tester, 'a part', known: const ['Остановить']),
      throwsA(isA<TestFailure>()),
    );
  });

  testWidgets('a name may break anywhere', (tester) async {
    const name = 'Quarterly-report-final-version.docx';
    await show(tester, name, 90);
    fit.wordsWhole(tester, 'a name', names: const [name]);
  });

  testWidgets('it measures in Roboto, not in the test font: a word that the '
      'test font cuts and Roboto does not passes', (tester) async {
    // Seven letters at 28: 196 wide in the test font, about 120 in Roboto.
    await show(tester, 'Sending', 160);
    fit.wordsWhole(tester, 'Roboto');
  });
}
