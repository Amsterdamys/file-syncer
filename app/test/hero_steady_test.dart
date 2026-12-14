import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/arrival_page.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/send_controller.dart';
import 'package:screensync/src/send_page.dart';
import 'package:screensync/src/send_runner.dart';
import 'package:screensync/src/transfer.dart';

import 'fakes.dart';
import 'fit.dart' as fit;
import 'transfer_samples.dart';

// The big panel of a transfer under way stands still: how many lines its
// numbers take is decided by the room and the language, never by the
// numbers of the moment.
void main() {
  setUpAll(fit.loadWordFont);

  late FakeApp app;
  late FakeSend send;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
  });
  tearDown(() => send.dispose());

  const kb = 1000;
  const gb = 1000 * mb;

  /// How far a transfer is, from its first moment (nothing measured) to
  /// large numbers: sizes from bytes to gigabytes, speeds of every width.
  const moments = <Transfer>[
    Transfer(done: 0, total: 5100 * mb),
    Transfer(done: 1, total: 900),
    Transfer(done: 5396 * mb ~/ 10, total: 5100 * mb),
    Transfer(
      done: 5396 * mb ~/ 10,
      total: 5100 * mb,
      speed: 118 * mb ~/ 10,
      left: Duration(minutes: 7),
    ),
    Transfer(
      done: 563 * mb ~/ 10,
      total: 200 * mb,
      speed: 99 * mb ~/ 10,
      left: Duration(seconds: 11),
    ),
    Transfer(
      done: 1200 * mb,
      total: 10 * gb,
      speed: 100 * mb,
      left: Duration(hours: 1, minutes: 20),
    ),
    Transfer(
      done: 9999 * mb ~/ 10,
      total: 9999 * gb ~/ 10,
      speed: 9999 * kb ~/ 10,
      left: Duration(hours: 23, minutes: 59),
    ),
    Transfer(
      done: 9999 * mb ~/ 10,
      total: 9999 * gb ~/ 10,
      speed: 9999 * mb ~/ 10,
      left: Duration(hours: 11, minutes: 11),
    ),
    Transfer(done: 111 * mb, total: 111 * gb, speed: 111 * mb ~/ 10),
  ];

  DeviceView sending(Transfer progress) => DeviceView(
    id: 'MacBook Pro',
    name: 'MacBook Pro',
    stage: DeviceStage.underWay,
    step: SendStage.sending,
    files: trip(const [14.4, 32.76, 9.12, 0, 0]),
    progress: progress,
  );

  final infoLines = find.byWidgetPredicate((widget) {
    final key = widget.key;
    return widget is Text &&
        key is ValueKey<String> &&
        key.value.startsWith('hero-info-');
  });

  /// The heights of the big panels on the screen, and the lines of
  /// numbers each has under its title.
  (List<double>, int) shape(WidgetTester tester) => (
    [
      for (final hero in find.byKey(const ValueKey('hero')).evaluate().toList())
        hero.size!.height,
    ],
    infoLines.evaluate().length,
  );

  /// Each line of the numbers is one line of text.
  void oneLineEach(WidgetTester tester, String what) {
    for (final line in infoLines.evaluate()) {
      final paragraph = tester.renderObject<RenderBox>(
        find.descendant(
          of: find.byWidget(line.widget),
          matching: find.byType(RichText),
        ),
      );
      final text = tester.widget<Text>(find.byWidget(line.widget));
      expect(text.maxLines, 1, reason: what);
      expect(text.softWrap, isFalse, reason: what);
      expect(paragraph.size.height, lessThan(60), reason: what);
    }
  }

  final places = <(String, bool, Size, bool)>[
    ('a phone', false, phoneSize, false),
    ('a narrow phone', false, const Size(320, 700), false),
    ('a small window', true, compactSize, false),
    ('a small window with both directions', true, compactSize, true),
    ('a standard window', true, standardSize, false),
    ('a standard window, side by side', true, standardSize, true),
    ('a wide window', true, wideSize, false),
    ('a wide window, side by side', true, wideSize, true),
    ('a phone with both directions', false, phoneSize, true),
  ];

  for (final (where, desktop, size, both) in places) {
    for (final code in ['en', 'ru', 'sr']) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('on $where in "$code" at text ×$scale the panel keeps '
            'its height and its lines, whatever the numbers, before and '
            'after the speed is known', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          app.current = app.current.copyWith(language: code);
          await pumpHost(
            tester,
            app,
            send,
            desktop: desktop,
            size: size,
            wordFont: true,
          );
          (List<double>, int)? first;
          for (final (i, moment) in moments.indexed) {
            send.show(sendOf([sending(moment)]));
            if (both) {
              app.arriving = moment;
              app.show(receivingScene());
            }
            await rest(tester);
            final what = '$where $code ×$scale, moment $i';
            expect(tester.takeException(), isNull, reason: what);
            final now = shape(tester);
            expect(now.$1, isNotEmpty, reason: what);
            expect(now.$2, greaterThan(0), reason: what);
            oneLineEach(tester, what);
            first ??= now;
            expect(now.$1, first.$1, reason: '$what: the height');
            expect(now.$2, first.$2, reason: '$what: the lines');
          }
        });
      }
    }
  }

  for (final code in ['en', 'ru', 'sr']) {
    testWidgets('receiving alone on a phone in "$code": the same', (
      tester,
    ) async {
      app.current = app.current.copyWith(language: code);
      await pumpHost(tester, app, send, wordFont: true);
      (List<double>, int)? first;
      for (final (i, moment) in moments.indexed) {
        app.arriving = moment;
        app.show(receivingScene());
        await rest(tester);
        final now = shape(tester);
        first ??= now;
        expect(now.$1, first.$1, reason: '$code, moment $i');
        expect(now.$2, first.$2, reason: '$code, moment $i');
        expect(now.$1, hasLength(1));
      }
    });
  }

  testWidgets('in a wide window the numbers are one line, the speed after '
      'the amount', (tester) async {
    await pumpHost(
      tester,
      app,
      send,
      desktop: true,
      size: wideSize,
      wordFont: true,
    );
    send.show(sendOf([sending(moments[3])]));
    await rest(tester);
    expect(infoLines, findsOneWidget);
    expect(
      find.text(partsWhole('539.6 MB of 5.1 GB · 11.8 MB/s')),
      findsOneWidget,
    );
  });

  testWidgets('where they do not fit on one line, the amount stands on '
      'the first and the speed on the second, and the second is kept '
      'free before the speed is known', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    app.current = app.current.copyWith(language: 'sr');
    await pumpHost(tester, app, send, wordFont: true);
    send.show(sendOf([sending(moments[2])]));
    await rest(tester);
    final before = infoLines.evaluate();
    expect(before.length, greaterThan(1));
    expect((before.last.widget as Text).data!.trim(), isEmpty);
    send.show(sendOf([sending(moments[3])]));
    await rest(tester);
    final after = infoLines.evaluate();
    expect(after.length, before.length);
    expect((after.last.widget as Text).data, contains('MB/'));
    expect((after.first.widget as Text).data, isNot(contains('/')));
  });

  group('the lines of the numbers, cut where the widest numbers would be', () {
    const sample = ['888.8 MB of 888.8 GB · 888.8 MB/s'];
    const nb = '\u00A0';
    bool upTo(int letters, String text) => text.length <= letters;

    test('all of it on one line where the widest fits', () {
      expect(
        steadyLines('5.1 MB of 9.0 MB · 1.0 MB/s', sample, (t) => upTo(40, t)),
        [partsWhole('5.1 MB of 9.0 MB · 1.0 MB/s')],
      );
      expect(steadyLines('5.1 MB of 9.0 MB', sample, (t) => upTo(40, t)), [
        partsWhole('5.1 MB of 9.0 MB'),
      ]);
    });

    test('else the amount and the speed, each on its line; the speed\'s '
        'line is there before the speed', () {
      expect(
        steadyLines('5.1 MB of 9.0 MB · 1.0 MB/s', sample, (t) => upTo(25, t)),
        ['5.1${nb}MB${nb}of${nb}9.0${nb}MB', '1.0${nb}MB/\u2060s'],
      );
      expect(steadyLines('5.1 MB of 9.0 MB', sample, (t) => upTo(25, t)), [
        '5.1${nb}MB${nb}of${nb}9.0${nb}MB',
        ' ',
      ]);
    });

    test('the units are not equally wide: a line is cut where the widest '
        'of them must be', () {
      // "GB" is drawn wider here than "MB".
      bool fits(String text) =>
          text.length + (text.contains('GB') ? 3 : 0) <= 20;
      expect(
        steadyLines('5.1 MB of 9.0 MB · 1.0 MB/s', const [
          '888.8 MB of 888.8 MB · 888.8 MB/s',
          '888.8 MB of 888.8 GB · 888.8 MB/s',
        ], fits),
        ['5.1${nb}MB${nb}of', '9.0${nb}MB', '1.0${nb}MB/\u2060s'],
      );
    });

    test('where even the amount is too wide, it is cut where the widest '
        'amount would be cut, never inside a number and its unit', () {
      expect(
        steadyLines('5.1 MB of 9.0 MB · 1.0 MB/s', sample, (t) => upTo(12, t)),
        ['5.1${nb}MB${nb}of', '9.0${nb}MB', '1.0${nb}MB/\u2060s'],
      );
      expect(steadyLines('5.1 MB of 9.0 MB', sample, (t) => upTo(8, t)), [
        '5.1${nb}MB',
        'of',
        '9.0${nb}MB',
        ' ',
      ]);
    });
  });

  test('a panel that moves files says what its widest numbers would be, '
      'in the language it is in', () {
    for (final lang in Lang.values) {
      final s = stringsOf(lang);
      final out = deviceHero(sending(moments[3]), s, text: false);
      final back = arrivalHero(receivingScene(), s, progress: moments[3]);
      for (final view in [out, back]) {
        final steady = view.steady!;
        expect(
          steady.info,
          contains(
            s.meter(
              done: 9999 * mb ~/ 10,
              total: 9999 * gb ~/ 10,
              speed: 9999 * mb ~/ 10,
            ),
          ),
        );
        expect(steady.info, hasLength(3));
        expect(steady.left, isNotEmpty);
      }
    }
  });

  testWidgets('the numbers of the panel, its percentage and each file\'s '
      'percentage are drawn with figures of one width', (tester) async {
    await pumpHost(tester, app, send, wordFont: true);
    send.show(sendOf([sending(moments[3])]));
    await rest(tester);
    bool tabular(Finder finder) {
      final context = tester.element(finder);
      final text = tester.widget<Text>(finder);
      final style = DefaultTextStyle.of(context).style.merge(text.style);
      return style.fontFeatures?.contains(const FontFeature.tabularFigures()) ??
          false;
    }

    expect(tabular(infoLines.first), isTrue);
    expect(tabular(find.byKey(const ValueKey('hero-percent'))), isTrue);
    expect(tabular(find.byKey(const ValueKey('hero-count'))), isTrue);
    expect(tabular(find.byKey(const ValueKey('hero-left'))), isTrue);
    expect(tabular(find.byKey(const ValueKey('file-state-0'))), isTrue);
  });
}
