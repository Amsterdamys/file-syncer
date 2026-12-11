import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/parts.dart';
import 'package:screensync/src/sheets.dart';
import 'package:screensync/src/symbols.dart';
import 'package:screensync/src/text.dart';

Widget on({required bool phone, required Widget child, double? width}) =>
    Device(
      phone: phone,
      child: MaterialApp(
        theme: appTheme(Brightness.light),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: SingleChildScrollView(child: child),
            ),
          ),
        ),
      ),
    );

void size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The symbols drawn inside the widgets [finder] finds.
List<Symbol> symbolsIn(WidgetTester tester, Finder finder) => [
  for (final icon in tester.widgetList<SymbolIcon>(
    find.descendant(of: finder, matching: find.byType(SymbolIcon)),
  ))
    icon.symbol,
];

void main() {
  group('ActionTile', () {
    testWidgets('a phone shows a row to tap, with its sign', (tester) async {
      size(tester, const Size(390, 844));
      var taps = 0;
      await tester.pumpWidget(
        on(
          phone: true,
          child: ActionTile(
            symbol: Symbol.file,
            label: 'Send file',
            onTap: () => taps++,
          ),
        ),
      );
      expect(tester.getSize(find.byType(ActionTile)).height, 84);
      expect(symbolsIn(tester, find.byType(ActionTile)), [
        Symbol.file,
        Symbol.arrowRight,
      ]);
      await tester.tap(find.text('Send file'));
      expect(taps, 1);
    });

    testWidgets('a computer shows a lower button without the arrow', (
      tester,
    ) async {
      await tester.pumpWidget(
        on(
          phone: false,
          width: 200,
          child: ActionTile(
            symbol: Symbol.text,
            label: 'Send text',
            onTap: () {},
          ),
        ),
      );
      expect(tester.getSize(find.byType(ActionTile)).height, 45);
      expect(symbolsIn(tester, find.byType(ActionTile)), [Symbol.text]);
    });

    testWidgets('without an action it is off and pale', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        on(
          phone: true,
          child: const ActionTile(
            symbol: Symbol.file,
            label: 'Send file',
            onTap: null,
          ),
        ),
      );
      await tester.tap(find.text('Send file'));
      expect(tester.takeException(), isNull);
      expect(
        tester
            .widget<Opacity>(
              find.descendant(
                of: find.byType(ActionTile),
                matching: find.byType(Opacity),
              ),
            )
            .opacity,
        lessThan(1),
      );
      expect(
        tester.getSemantics(find.byType(ActionTile)),
        matchesSemantics(
          label: 'Send file',
          isButton: true,
          hasEnabledState: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('a long label breaks into lines', (tester) async {
      size(tester, const Size(320, 680));
      await tester.pumpWidget(
        on(
          phone: true,
          width: 200,
          child: ActionTile(
            symbol: Symbol.text,
            label: 'Отправить очень длинный текст',
            onTap: () {},
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(ActionTile)).height, greaterThan(84));
    });
  });

  group('StatusView', () {
    const signs = {
      Tone.ready: (Symbol.check, Symbol.wifi),
      Tone.done: (Symbol.check, Symbol.check),
      Tone.sending: (Symbol.clock, Symbol.upload),
      Tone.receiving: (Symbol.clock, Symbol.download),
      Tone.waiting: (Symbol.clock, Symbol.clock),
      Tone.warn: (Symbol.alert, Symbol.alert),
      Tone.hint: (Symbol.info, Symbol.info),
    };
    for (final MapEntry(key: tone, value: (onPhone, onDesk)) in signs.entries) {
      testWidgets('${tone.name} has its sign on each device', (tester) async {
        for (final (phone, sign) in [(true, onPhone), (false, onDesk)]) {
          await tester.pumpWidget(
            on(
              phone: phone,
              child: StatusView(
                line: 'How it stands.',
                tone: tone,
                label: 'Transfer status',
              ),
            ),
          );
          expect(find.text('How it stands.'), findsOneWidget);
          expect(symbolsIn(tester, find.byType(StatusView)), [sign]);
        }
      });
    }

    testWidgets('the phone names it in small capitals', (tester) async {
      await tester.pumpWidget(
        on(
          phone: true,
          child: const StatusView(
            line: 'Ready.',
            tone: Tone.ready,
            label: 'Transfer status',
          ),
        ),
      );
      expect(find.text('TRANSFER STATUS'), findsOneWidget);
    });

    testWidgets('a computer shows a warning under it', (tester) async {
      await tester.pumpWidget(
        on(
          phone: false,
          child: const StatusView(
            line: 'Ready.',
            tone: Tone.ready,
            label: 'Transfer status',
            warning: 'Notifications are off.',
          ),
        ),
      );
      expect(find.text('Notifications are off.'), findsOneWidget);
      expect(symbolsIn(tester, find.byType(StatusView)), [
        Symbol.wifi,
        Symbol.bell,
      ]);
      final status = tester.getRect(find.text('Ready.'));
      final warning = tester.getRect(find.text('Notifications are off.'));
      expect(warning.top, greaterThanOrEqualTo(status.bottom));
    });

    testWidgets('a change is read out', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        on(
          phone: true,
          child: const StatusView(
            line: 'Sent 3 to Pixel 8.',
            tone: Tone.done,
            label: 'Transfer status',
          ),
        ),
      );
      final node = tester.getSemantics(find.byType(StatusView));
      expect(node.flagsCollection.isLiveRegion, isTrue);
      expect(node.label, contains('Transfer status'));
      expect(node.label, contains('Sent 3 to Pixel 8.'));
      handle.dispose();
    });

    group('with sends that wait', () {
      const line = 'Waiting for iPad. Open File Syncer there.';
      const under = '2 sends · about 9 min left';

      for (final phone in [true, false]) {
        final where = phone ? 'a phone' : 'a computer';
        testWidgets('on $where: the line, under it for how long, Cancel '
            'beside it, and no bar', (tester) async {
          var cancelled = 0;
          await tester.pumpWidget(
            on(
              phone: phone,
              width: 390,
              child: StatusView(
                line: line,
                tone: Tone.waiting,
                label: 'Transfer status',
                detail: under,
                onCancel: () => cancelled++,
                cancelLabel: 'Cancel',
              ),
            ),
          );
          expect(find.byType(TransferBar), findsNothing);
          expect(
            tester.getRect(find.text(under)).top,
            greaterThanOrEqualTo(tester.getRect(find.text(line)).bottom),
          );
          expect(
            tester.getRect(find.text('Cancel')).left,
            greaterThanOrEqualTo(tester.getRect(find.text(line)).right),
          );
          await tester.tap(find.text('Cancel'));
          expect(cancelled, 1);
        });
      }

      for (final phone in [true, false]) {
        final where = phone ? 'a phone' : 'a computer';
        testWidgets('on $where: what did not go meanwhile stands under it, '
            'and is read out with it', (tester) async {
          const lost = 'Sent 0 of 2. The connection was lost.';
          await tester.pumpWidget(
            on(
              phone: phone,
              width: 390,
              child: StatusView(
                line: line,
                tone: Tone.waiting,
                label: 'Transfer status',
                detail: under,
                also: lost,
                onCancel: () {},
                cancelLabel: 'Cancel',
              ),
            ),
          );
          expect(
            tester.getRect(find.text(lost)).top,
            greaterThanOrEqualTo(tester.getRect(find.text(under)).bottom),
          );
          expect(
            tester.widget<Text>(find.text(lost)).style!.color,
            Palette.of(tester.element(find.text(lost))).danger,
          );
          expect(
            find.bySemanticsLabel('Transfer status. $line. $lost'),
            findsOneWidget,
          );
        });
      }

      testWidgets('all of it at its longest on a narrow phone, in Russian '
          'and Serbian: nothing runs over', (tester) async {
        for (final s in [ru, sr]) {
          await tester.pumpWidget(
            on(
              phone: true,
              width: 260,
              child: StatusView(
                line: s.waitingVpn(['MacBook Pro', 'Pixel 8']),
                tone: Tone.waiting,
                label: s.transferStatus,
                detail: s.waitingDetail(12, const Duration(minutes: 10)),
                also: s.notFound('MacBook Pro'),
                onCancel: () {},
                cancelLabel: s.cancel,
              ),
            ),
          );
          expect(tester.takeException(), isNull, reason: '${s.lang}');
          expect(find.text(s.notFound('MacBook Pro')), findsOneWidget);
        }
      });

      testWidgets('two devices, a VPN and many sends on a narrow phone, in '
          'Russian and Serbian: nothing runs over', (tester) async {
        for (final s in [ru, sr]) {
          await tester.pumpWidget(
            on(
              phone: true,
              width: 260,
              child: StatusView(
                line: s.waitingVpn(['MacBook Pro', 'Pixel 8']),
                tone: Tone.waiting,
                label: s.transferStatus,
                detail: s.waitingDetail(12, const Duration(minutes: 10)),
                onCancel: () {},
                cancelLabel: s.cancel,
              ),
            ),
          );
          expect(tester.takeException(), isNull, reason: '${s.lang}');
          expect(find.text(s.cancel), findsOneWidget);
        }
      });
    });

    group('with a transfer under way', () {
      const detail = '42% · 4.2 GB of 10.0 GB · 31.0 MB/s · about 4 min left';

      Widget view({
        required bool phone,
        double? fraction = 0.42,
        String? detail = detail,
        VoidCallback? onCancel,
        String line = 'Sending 1 of 1…',
        Tone tone = Tone.sending,
        double? width,
      }) => on(
        phone: phone,
        width: width,
        child: StatusView(
          line: line,
          tone: tone,
          label: 'Transfer status',
          fraction: fraction,
          detail: detail,
          onCancel: onCancel,
          cancelLabel: 'Cancel',
        ),
      );

      for (final phone in [true, false]) {
        final where = phone ? 'a phone' : 'a computer';

        testWidgets('on $where: a bar as far as the transfer is, and under '
            'it how much, how fast and how long', (tester) async {
          await tester.pumpWidget(view(phone: phone));
          final bar = tester.getRect(find.byType(TransferBar));
          final filled = tester.getRect(
            find.byKey(const ValueKey('transfer-bar-fill')),
          );
          expect(filled.left, bar.left);
          expect(filled.width / bar.width, closeTo(0.42, 0.005));
          expect(bar.height, lessThanOrEqualTo(6));
          expect(find.text(detail), findsOneWidget);
          final line = tester.getRect(find.text('Sending 1 of 1…'));
          expect(bar.top, greaterThanOrEqualTo(line.bottom));
          expect(
            tester.getRect(find.text(detail)).top,
            greaterThanOrEqualTo(bar.bottom),
          );
        });

        testWidgets('on $where: nothing of it without a transfer', (
          tester,
        ) async {
          await tester.pumpWidget(
            view(
              phone: phone,
              fraction: null,
              detail: null,
              line: 'Ready.',
              tone: Tone.ready,
            ),
          );
          expect(find.byType(TransferBar), findsNothing);
          expect(find.text('Cancel'), findsNothing);
        });

        testWidgets('on $where: Cancel stands beside the status and stops '
            'the transfer; also before there is anything to measure', (
          tester,
        ) async {
          var cancelled = 0;
          await tester.pumpWidget(
            view(
              phone: phone,
              fraction: null,
              detail: null,
              line: 'Looking for Pixel 8…',
              onCancel: () => cancelled++,
            ),
          );
          expect(find.byType(TransferBar), findsNothing);
          final line = tester.getRect(find.text('Looking for Pixel 8…'));
          final button = tester.getRect(find.text('Cancel'));
          expect(button.left, greaterThanOrEqualTo(line.right));
          await tester.tap(find.text('Cancel'));
          expect(cancelled, 1);
        });

        testWidgets('on $where: a bar that is full or empty stays inside '
            'its track', (tester) async {
          for (final fraction in [0.0, 1.0]) {
            await tester.pumpWidget(view(phone: phone, fraction: fraction));
            final bar = tester.getRect(find.byType(TransferBar));
            final filled = tester.getRect(
              find.byKey(const ValueKey('transfer-bar-fill')),
            );
            expect(filled.width, closeTo(bar.width * fraction, 0.5));
            expect(tester.takeException(), isNull);
          }
        });
      }

      testWidgets('Cancel can be reached by someone who cannot see it, and '
          'the numbers that change four times a second are not read out '
          'each time', (tester) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(view(phone: true, onCancel: () {}));
        expect(find.bySemanticsLabel('Cancel'), findsOneWidget);
        final node = tester.getSemantics(find.byType(StatusView));
        expect(node.flagsCollection.isLiveRegion, isTrue);
        expect(node.label, contains('Sending 1 of 1…'));
        expect(node.label, isNot(contains('42%')));
        handle.dispose();
      });

      testWidgets('on a narrow phone the long Russian line wraps and Cancel '
          'stays whole', (tester) async {
        size(tester, const Size(320, 680));
        await tester.pumpWidget(
          on(
            phone: true,
            child: StatusView(
              line: 'Отправка 1 из 1…',
              tone: Tone.sending,
              label: 'Статус передачи',
              fraction: 0.42,
              detail:
                  '42% · 4,2 ГБ из 10,0 ГБ · 31,0 МБ/с · осталось около '
                  '1 ч 20 мин',
              onCancel: () {},
              cancelLabel: 'Отмена',
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final cancel = tester.renderObject<RenderParagraph>(
          find.text('Отмена'),
        );
        expect(cancel.didExceedMaxLines, isFalse);
        expect(
          tester.getRect(find.text('Отмена')).right,
          lessThanOrEqualTo(320),
        );
      });
    });

    testWidgets('the longest sentence wraps', (tester) async {
      size(tester, const Size(320, 680));
      await tester.pumpWidget(
        on(
          phone: true,
          child: const StatusView(
            line:
                'MacBook Pro не найден. Включённый VPN может его скрывать. '
                'Отключите VPN или добавьте File Syncer в исключения в '
                'настройках VPN.',
            tone: Tone.warn,
            label: 'Статус передачи',
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Masthead', () {
    testWidgets('shows the app\'s name and what is put at its end', (
      tester,
    ) async {
      size(tester, const Size(390, 844));
      await tester.pumpWidget(
        on(phone: true, child: const Masthead(trailing: Text('gear'))),
      );
      expect(find.text('File Syncer'), findsOneWidget);
      expect(find.byType(BrandMark), findsOneWidget);
      expect(find.text('gear'), findsOneWidget);
    });

    testWidgets('with a title it is the top of an inner page', (tester) async {
      var back = 0;
      await tester.pumpWidget(
        on(
          phone: true,
          child: Masthead(
            title: 'Settings',
            backLabel: 'Back',
            onBack: () => back++,
          ),
        ),
      );
      expect(find.text('Settings'), findsOneWidget);
      expect(find.byType(BrandMark), findsNothing);
      await tester.tap(find.byTooltip('Back'));
      expect(back, 1);
    });
  });
  group('how far a page stands from the sides', () {
    Future<double> gutterAt(
      WidgetTester tester,
      double width, {
      double height = 900,
    }) async {
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late double gutter;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              gutter = pageGutter(context);
              return const SizedBox();
            },
          ),
        ),
      );
      return gutter;
    }

    testWidgets('on a phone: as before', (tester) async {
      expect(await gutterAt(tester, 320), 15);
      expect(await gutterAt(tester, 390), 22);
      expect(await gutterAt(tester, 600), 30);
      expect(await gutterAt(tester, 720), 30);
    });

    testWidgets('a phone held sideways is wide too, but it is no tablet: its '
        'page fills the screen as before', (tester) async {
      expect(await gutterAt(tester, 874, height: 402), 30);
      expect(await gutterAt(tester, 932, height: 430), 30);
    });

    testWidgets('on a tablet the page keeps a width one can read, in the '
        'middle of the screen', (tester) async {
      expect(kPageWidth, 720);
      // What is left of the screen beside the page, and the page's own 30.
      expect(await gutterAt(tester, 744), 42);
      expect(await gutterAt(tester, 1024), 182);
      expect(await gutterAt(tester, 1366), 353);
    });
  });
}
