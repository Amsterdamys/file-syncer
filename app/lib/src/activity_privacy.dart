import 'package:flutter/material.dart';

import 'activity_page.dart';
import 'circle_screens.dart';
import 'controller.dart';
import 'prefs_parts.dart';
import 'send_controller.dart';
import 'sheets.dart';
import 'tide_page.dart';
import 'transfer_parts.dart';

/// Opens **Activity history**, from Settings → App → Privacy.
Future<void> showActivityPrivacy(
  BuildContext context,
  AppController app,
  SendController send, {
  String home = '',
}) => showPage<void>(
  context,
  builder: (_) => ActivityPrivacyPage(app: app, send: send, home: home),
);

/// **Activity history** (Settings → App → Privacy): whether the lists of
/// Activity show small pictures of photos, and **Clear history**, which
/// asks first and says what it leaves alone: every file, the transfers
/// under way, the devices and their order, and the auto-sync folders.
///
/// A cleared history is shown: Activity opens in place of this page,
/// empty. A clearing that failed leaves every record and says so here.
class ActivityPrivacyPage extends StatefulWidget {
  const ActivityPrivacyPage({
    super.key,
    required this.app,
    required this.send,
    this.home = '',
  });

  final AppController app;
  final SendController send;
  final String home;

  @override
  State<ActivityPrivacyPage> createState() => _ActivityPrivacyPageState();
}

class _ActivityPrivacyPageState extends State<ActivityPrivacyPage> {
  /// The last clearing failed: the records are still there.
  bool _failed = false;

  AppController get app => widget.app;

  Future<void> _clear() async {
    final s = app.strings;
    final yes = await confirmBox(
      context,
      s: s,
      title: s.clearHistoryTitle,
      text: s.clearHistoryText,
      action: s.clearHistory,
      danger: true,
    );
    // Cancel and Back change nothing.
    if (!yes || !mounted) return;
    final cleared = app.activity?.clear() ?? false;
    if (!cleared) return setState(() => _failed = true);
    setState(() => _failed = false);
    // The empty list, in place of this page: Back goes to Settings.
    await Navigator.of(context).pushReplacement(
      pageRoute<void>(
        context,
        builder: (_) =>
            ActivityScreen(app: app, send: widget.send, home: widget.home),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final s = app.strings;
      void close() => Navigator.of(context).maybePop();
      return TidePage(
        barTitle: s.settings,
        title: s.activityHistory,
        width: kPrefsPageWidth + 2 * kTidePagePad,
        onBack: close,
        onEscape: close,
        actions: const [],
        body: [
          PrefsCard(
            children: [
              PrefsSwitch(
                key: const ValueKey('privacy-thumbnails'),
                label: s.showThumbnails,
                value: app.settings.activityThumbnails,
                onChanged: app.setActivityThumbnails,
              ),
            ],
          ),
          PrefsNote(s.thumbnailsNote),
          PrefsNote(s.activityKeeps),
          const SizedBox(height: 18),
          TxButton(
            key: const ValueKey('privacy-clear'),
            label: s.clearHistory,
            kind: AppButtonKind.stop,
            onPressed: _clear,
          ),
          if (_failed)
            NoticeBox(
              s.clearHistoryFailed,
              key: const ValueKey('privacy-clear-failed'),
              warning: true,
            ),
        ],
      );
    },
  );
}
