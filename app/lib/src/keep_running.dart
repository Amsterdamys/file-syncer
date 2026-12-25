import 'dart:async';

import 'package:flutter/material.dart';

import 'controller.dart';
import 'prefs_parts.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'sync_parts.dart';
import 'tide_page.dart';

/// How to keep File Syncer running on a phone that stops apps in the
/// background (`AppController.stopsApps`): the switch of the phone's own
/// settings, in three steps. The app cannot change it by itself, nor see
/// whether it was changed.
class KeepRunningPage extends StatelessWidget {
  const KeepRunningPage({super.key, required this.app});

  final AppController app;

  static const _signs = [Symbol.settings, Symbol.search, Symbol.check];

  static Future<void> open(BuildContext context, AppController app) {
    unawaited(app.sawKeepRunning());
    return showPage<void>(context, builder: (_) => KeepRunningPage(app: app));
  }

  @override
  Widget build(BuildContext context) {
    void close() => Navigator.of(context).maybePop();
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final s = app.strings;
        return TidePage(
          title: s.keepRunningTitle,
          onBack: close,
          onEscape: close,
          body: [
            PrefsNote(s.keepRunningText, lead: true),
            PrefsCard(
              children: [
                for (final (i, (title, sub)) in s.keepRunningSteps.indexed)
                  SyncLine(
                    lead: SyncIconBox(_signs[i]),
                    title: title,
                    sub: sub,
                  ),
              ],
            ),
            PrefsNote(s.keepRunningNames),
          ],
          actions: [
            TideAction(
              key: const ValueKey('keep-running-done'),
              label: s.done,
              primary: true,
              onPressed: close,
            ),
          ],
        );
      },
    );
  }
}
