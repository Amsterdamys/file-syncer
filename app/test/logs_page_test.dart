import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/journal.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/logs_page.dart';
import 'package:screensync/src/phone_settings.dart';
import 'package:screensync/src/prefs_parts.dart';
import 'package:screensync/src/settings_page.dart';
import 'package:screensync/src/sheets.dart';

import 'fakes.dart';

/// Settings → App → Logs: three buttons, each copies the log of its time.
void main() {
  late FakeApp app;
  late FakeSend send;
  late Directory dir;
  late DateTime clock;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
    dir = Directory.systemTemp.createTempSync('logs-page');
    clock = DateTime(2026, 12, 18, 10, 30);
    final journal = Journal(dir, now: () => clock);
    journal
      ..add(clock.subtract(const Duration(days: 3)), 'three days ago')
      ..add(clock.subtract(const Duration(hours: 5)), 'five hours ago')
      ..add(clock.subtract(const Duration(minutes: 5)), 'five minutes ago');
    app.journal = journal;
  });
  tearDown(() {
    app.journal?.close();
    dir.deleteSync(recursive: true);
  });

  Future<void> pumpSettings(WidgetTester tester, {bool phone = true}) async {
    tester.view.physicalSize = phone
        ? const Size(396, 1600)
        : const Size(810, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          theme: appTheme(Brightness.light, desktop: !phone),
          home: PhoneSettings(app: app, send: send, joiner: FakeJoiner()),
        ),
      ),
    );
    await tester.tap(find.byKey(ValueKey('segment-${SettingsTab.app}')));
    await tester.pumpAndSettle();
  }

  Future<void> pumpPage(
    WidgetTester tester, {
    Size size = const Size(396, 840),
    Lang lang = Lang.en,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    app.current = app.current.copyWith(language: lang.name);
    await tester.pumpWidget(
      Device(
        phone: size.width < 500,
        child: MaterialApp(
          theme: appTheme(Brightness.light, desktop: size.width >= 500),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: LogsPage(app: app, head: () => 'File Syncer test'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, LogPeriod period) async {
    final button = find.byKey(ValueKey('logs-copy-${period.name}'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    // The copy reads real files.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
  }

  for (final phone in [true, false]) {
    testWidgets(
      'Settings → App has Logs on ${phone ? 'a phone' : 'a '
                'computer'}, which opens its page',
      (tester) async {
        await pumpSettings(tester, phone: phone);
        final link = find.byKey(const ValueKey('app-logs'));
        await tester.ensureVisible(link);
        await tester.pumpAndSettle();
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(find.byType(LogsPage), findsOneWidget);
        expect(find.text('Copy the last hour'), findsOneWidget);
        expect(find.text('Copy the last 24 hours'), findsOneWidget);
        expect(find.text('Copy the last week'), findsOneWidget);
      },
    );
  }

  testWidgets('Logs has a heading of its own, under Privacy and not in '
      'it: it is help, and holds nothing private to manage', (tester) async {
    await pumpSettings(tester);
    final heading = find.text(en.troubleTitle);
    expect(en.troubleTitle, 'If something goes wrong');
    expect(ru.troubleTitle, 'Если что-то не работает');
    expect(sr.troubleTitle, 'Ako nešto ne radi');
    expect(heading, findsOneWidget);
    final top = tester.getRect(heading).top;
    expect(top, greaterThan(tester.getRect(find.text(en.privacy)).bottom));
    expect(
      top,
      greaterThan(tester.getRect(find.text(en.activityHistoryNote)).bottom),
    );
    expect(
      tester.getRect(find.byKey(const ValueKey('app-logs'))).top,
      greaterThan(tester.getRect(heading).bottom),
    );
  });

  testWidgets('without a log there is no Logs in Settings, nor its '
      'heading', (tester) async {
    app.journal!.close();
    app.journal = null;
    await pumpSettings(tester);
    expect(find.byKey(const ValueKey('app-logs')), findsNothing);
    expect(find.text(en.troubleTitle), findsNothing);
  });

  testWidgets('each button copies the lines of its time, under the head, '
      'and says how many', (tester) async {
    await pumpPage(tester);
    expect(find.byKey(const ValueKey('logs-copied')), findsNothing);

    await press(tester, LogPeriod.hour);
    var text = app.fakeShell.copied.last;
    expect(text, startsWith('File Syncer test\nLog from '));
    expect(text, contains('five minutes ago'));
    expect(text, isNot(contains('five hours ago')));
    expect(
      find.text('Copied: 1 lines. Paste them into a message.'),
      findsOneWidget,
    );

    await press(tester, LogPeriod.day);
    text = app.fakeShell.copied.last;
    expect(text, contains('five hours ago'));
    expect(text, isNot(contains('three days ago')));

    await press(tester, LogPeriod.week);
    text = app.fakeShell.copied.last;
    expect(text, contains('three days ago'));
    expect(
      find.text('Copied: 3 lines. Paste them into a message.'),
      findsOneWidget,
    );
  });

  testWidgets('a time with nothing in it says so', (tester) async {
    clock = clock.add(const Duration(days: 30));
    await pumpPage(tester);
    await press(tester, LogPeriod.hour);
    expect(find.text('Nothing was written down in that time.'), findsOneWidget);
    // It is no success: not on the green ground.
    expect(find.byType(NoticeBox), findsNothing);
    expect(app.fakeShell.copied.last, contains('0 lines'));
  });

  for (final lang in Lang.values) {
    for (final size in const [Size(320, 640), Size(396, 840), Size(810, 620)]) {
      testWidgets('the page holds in ${lang.name} at ${size.width.toInt()}, '
          'also with large text', (tester) async {
        for (final scale in [1.0, 1.5]) {
          await pumpPage(tester, size: size, lang: lang, textScale: scale);
          await press(tester, LogPeriod.week);
          expect(tester.takeException(), isNull);
        }
      });
    }
  }
}
