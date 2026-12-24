import 'package:flutter/material.dart';

import 'controller.dart';
import 'design.dart';
import 'recipients.dart';
import 'send_controller.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'sync_pages.dart';
import 'sync_parts.dart';

/// The line of Home that opens **Auto-sync folders**, under the devices:
/// with no folder yet it offers to set auto-sync up, in the accent; with
/// folders it says quietly how many there are and how they stand, as the
/// row of the settings does, and in the colour of a warning where one
/// needs a look. Until 2026-12-24 the only way to auto-sync was through
/// the settings.
class HomeSyncLine extends StatelessWidget {
  const HomeSyncLine({
    super.key,
    required this.app,
    required this.send,
    this.compact = false,
  });

  final AppController app;
  final SendController send;

  /// A computer's small window: lower.
  final bool compact;

  /// The line where there is something for it to open: not without
  /// auto-sync, and not on a device that copies no folder of its own
  /// (an iPhone, an iPad).
  static Widget? of(
    BuildContext context,
    AppController app,
    SendController send, {
    bool compact = false,
  }) {
    final sync = AutoSyncScope.maybeOf(context);
    if (sync == null || !sync.manager.canSend) return null;
    return HomeSyncLine(app: app, send: send, compact: compact);
  }

  @override
  Widget build(BuildContext context) {
    final sync = AutoSyncScope.maybeOf(context);
    if (sync == null) return const SizedBox.shrink();
    final p = Palette.of(context);
    final s = app.strings;
    final standing = syncStanding(sync.manager, s);
    final color = standing == null
        ? p.accent
        : (standing.attention ? p.warningOnWash : p.muted);
    // On a phone a finger has 4 more over and under the link: over, in
    // the line above; under, in the line's own 4, which Home takes off
    // the air over **What to send**.
    return HomeLink.slackOf(
      context,
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: Device.phoneOf(context) ? HomeLink.slack : 0,
          ),
          child: HomeLink(
            key: const ValueKey('home-auto-sync'),
            label: standing == null
                ? s.syncHomeSetUp
                : s.syncHomeLine(standing.words),
            color: color,
            hover: p.accent,
            fontSize: 13.5,
            weight: standing == null ? FontWeight.w600 : FontWeight.w500,
            compact: compact,
            leading: SymbolIcon(Symbol.refresh, size: 16, color: color),
            onPressed: () => openAutoSync(context, app, send),
          ),
        ),
      ),
    );
  }
}
