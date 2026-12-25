import 'dart:io';

import 'package:flutter/material.dart';

import 'controller.dart';
import 'journal.dart';
import 'prefs_parts.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'tide_page.dart';
import 'transfer_parts.dart';
import 'version.dart';

/// Opens **Logs**, from Settings → App.
Future<void> showLogs(BuildContext context, AppController app) =>
    showPage<void>(context, builder: (_) => LogsPage(app: app));

/// The first line of a copied log: the app's version and the system.
String logHead() =>
    'File Syncer $kAppVersion, '
    '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';

/// **Logs** (Settings → App): what the log holds, and three buttons, each
/// of which copies the log of its time: the last hour, the last 24 hours,
/// the last week. Nothing else: the user pastes it into a message to
/// whoever looks for the cause of a problem.
class LogsPage extends StatefulWidget {
  const LogsPage({super.key, required this.app, this.head = logHead});

  final AppController app;

  /// The first line of what is copied.
  final String Function() head;

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  /// How many lines the last press copied; `null` before any.
  int? _copied;

  AppController get app => widget.app;

  Future<void> _copy(LogPeriod period) async {
    final journal = app.journal;
    if (journal == null) return;
    final copy = journal.read(period, head: widget.head());
    // Also with no line in it: the head says which app and system.
    await app.shell.copyText(copy.text);
    if (mounted) setState(() => _copied = copy.lines);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final s = app.strings;
      void close() => Navigator.of(context).maybePop();
      final copied = _copied;
      return TidePage(
        barTitle: s.settings,
        title: s.logs,
        width: kPrefsPageWidth + 2 * kTidePagePad,
        onBack: close,
        onEscape: close,
        actions: const [],
        body: [
          PrefsNote(s.logsText, lead: true),
          const SizedBox(height: 18),
          for (final (period, label) in [
            (LogPeriod.hour, s.copyLastHour),
            (LogPeriod.day, s.copyLastDay),
            (LogPeriod.week, s.copyLastWeek),
          ]) ...[
            TxButton(
              key: ValueKey('logs-copy-${period.name}'),
              label: label,
              symbol: Symbol.copy,
              onPressed: () => _copy(period),
            ),
            const SizedBox(height: 10),
          ],
          if (copied != null)
            if (copied == 0)
              // Nothing went wrong and nothing was done: plain words.
              Semantics(liveRegion: true, child: PrefsNote(s.logsEmpty))
            else
              NoticeBox(
                s.logsCopied(copied),
                key: const ValueKey('logs-copied'),
              ),
        ],
      );
    },
  );
}
