import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:screensync/src/activity.dart';
import 'package:screensync/src/activity_page.dart';
import 'package:screensync/src/activity_privacy.dart';
import 'package:screensync/src/design.dart';
import 'package:screensync/src/l10n.dart';
import 'package:screensync/src/phone_settings.dart';
import 'package:screensync/src/prefs_parts.dart';
import 'package:screensync/src/settings_page.dart';
import 'package:screensync/src/sheets.dart';

import 'activity_samples.dart';
import 'fakes.dart';

/// Settings → App → Privacy → Activity history: the thumbnails and
/// clearing the history.
void main() {
  late FakeApp app;
  late FakeSend send;
  late History history;

  setUp(() {
    app = FakeApp();
    send = FakeSend(app);
    history = History();
    app.activity = history.activity;
    seed(history);
  });

  Future<void> pump(
    WidgetTester tester, {
    bool phone = true,
    Size size = const Size(396, 1400),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Device(
        phone: phone,
        child: MaterialApp(
          theme: appTheme(Brightness.light, desktop: !phone),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: PhoneSettings(app: app, send: send, joiner: FakeJoiner()),
        ),
      ),
    );
    await tester.tap(find.byKey(ValueKey('segment-${SettingsTab.app}')));
    await tester.pumpAndSettle();
  }

  Future<void> openPrivacy(WidgetTester tester) async {
    final link = find.byKey(const ValueKey('app-activity-history'));
    await tester.ensureVisible(link);
    await tester.pumpAndSettle();
    await tester.tap(link);
    await tester.pumpAndSettle();
  }

  const clear = ValueKey('privacy-clear');

  testWidgets('App has Privacy with Activity history, which opens its '
      'page: Show photo thumbnails, on, and Clear history', (tester) async {
    await pump(tester);
    expect(find.text('Privacy'), findsOneWidget);
    expect(find.text('Activity history'), findsOneWidget);
    await openPrivacy(tester);
    expect(find.byType(ActivityPrivacyPage), findsOneWidget);
    expect(find.text('Activity history'), findsOneWidget);
    expect(find.text('Show photo thumbnails'), findsOneWidget);
    final thumbs = find.byKey(const ValueKey('privacy-thumbnails'));
    expect(tester.widget<PrefsSwitch>(thumbs).value, isTrue);
    expect(find.text('Clear history'), findsOneWidget);
  });

  testWidgets('the switch turns the thumbnails off and on, and the '
      'history is not touched', (tester) async {
    await pump(tester);
    await openPrivacy(tester);
    final thumbs = find.byKey(const ValueKey('privacy-thumbnails'));
    await tester.tap(thumbs);
    await tester.pumpAndSettle();
    expect(app.calls, contains('setActivityThumbnails false'));
    expect(app.settings.activityThumbnails, isFalse);
    expect(tester.widget<PrefsSwitch>(thumbs).value, isFalse);
    expect(history.activity.isEmpty, isFalse);
  });

  for (final phone in [true, false]) {
    final where = phone ? 'a phone' : 'a computer';
    testWidgets('on $where Clear history asks first and says what stays; '
        'Cancel changes nothing', (tester) async {
      await pump(
        tester,
        phone: phone,
        size: phone ? const Size(396, 1400) : const Size(810, 1000),
      );
      await openPrivacy(tester);
      await tester.tap(find.byKey(clear));
      await tester.pumpAndSettle();
      expect(find.text('Clear this device’s history?'), findsOneWidget);
      expect(
        find.text(
          'Only the activity records on this device will be removed. Saved '
          'files, ongoing transfers, your devices and their order, and '
          'auto-sync folders stay unchanged.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(history.activity.isEmpty, isFalse);
      expect(find.byType(ActivityPrivacyPage), findsOneWidget);
      expect(find.byType(ActivityScreen), findsNothing);
    });

    testWidgets('on $where confirming clears the history and shows the '
        'empty list; Back from it is Settings, and the setting is as it '
        'was', (tester) async {
      app.current = app.current.copyWith(activityThumbnails: false);
      await pump(
        tester,
        phone: phone,
        size: phone ? const Size(396, 1400) : const Size(810, 1000),
      );
      await openPrivacy(tester);
      await tester.tap(find.byKey(clear));
      await tester.pumpAndSettle();
      // The question's own button, over the page's.
      await tester.tap(find.text('Clear history').last);
      await tester.pumpAndSettle();
      expect(history.activity.isEmpty, isTrue);
      expect(find.byType(ActivityScreen), findsOneWidget);
      expect(find.text('No activity yet'), findsOneWidget);
      expect(find.byType(ActivityPrivacyPage), findsNothing);
      expect(app.settings.activityThumbnails, isFalse);
      await tester.tap(find.byTooltip('Back to home'));
      await tester.pumpAndSettle();
      expect(find.byType(ActivityScreen), findsNothing);
      expect(find.byType(PhoneSettings), findsOneWidget);
    });
  }

  testWidgets('a clearing that fails keeps the records and says so', (
    tester,
  ) async {
    // No database to clear: it answers that it could not.
    final broken = Activity(store: null, circle: () => 'aaaaaaaaaaaaaaaa');
    addTearDown(broken.dispose);
    app.activity = broken;
    await pump(tester);
    await openPrivacy(tester);
    await tester.tap(find.byKey(clear));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear history').last);
    await tester.pumpAndSettle();
    expect(find.byType(ActivityPrivacyPage), findsOneWidget);
    expect(find.byType(ActivityScreen), findsNothing);
    expect(
      find.text(
        'The history couldn’t be cleared. The records are still there.',
      ),
      findsOneWidget,
    );
    expect(history.activity.isEmpty, isFalse);
  });

  for (final language in ['ru', 'sr']) {
    testWidgets('$language: the page and its question hold at 320 wide '
        'with letters 1.5 times as large', (tester) async {
      app.current = app.current.copyWith(language: language);
      final s = stringsOf(Lang.values.byName(language));
      await pump(tester, size: const Size(320, 2400), textScale: 1.5);
      expect(tester.takeException(), isNull);
      await openPrivacy(tester);
      expect(find.text(s.showThumbnails), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(clear));
      await tester.pumpAndSettle();
      expect(find.text(s.clearHistoryTitle), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
