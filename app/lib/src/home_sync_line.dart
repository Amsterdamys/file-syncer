import 'package:flutter/material.dart';

import 'controller.dart';
import 'design.dart';
import 'send_controller.dart';
import 'symbols.dart';
import 'sync_pages.dart';
import 'sync_parts.dart';

/// The row of Home that opens **Auto-sync folders**: a quiet card with
/// the sign of auto-sync, its words and a chevron. With no folder yet it
/// offers to set auto-sync up, in the accent; with folders it says how
/// many there are and how they stand, as the row of the settings does,
/// and in the colour of a warning where one needs a look. Until
/// 2026-12-24 the only way to auto-sync was through the settings; until
/// 2026-12-25 this was a link under the devices. On a phone it stands at
/// the foot of Home, under the cards; on a computer under the devices.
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
    final attention = standing?.attention ?? false;
    final sign = attention ? p.warning : p.accent;
    final words = standing == null
        ? s.syncHomeSetUp
        : s.syncHomeLine(standing.words);
    final style = TextStyle(
      fontSize: 14,
      height: 1.3,
      fontWeight: standing == null ? FontWeight.w600 : FontWeight.w500,
      letterSpacing: -0.15,
      color: standing == null ? p.accent : (attention ? p.warning : p.ink),
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: p.line),
    );
    return Semantics(
      button: true,
      label: words,
      child: Material(
        key: const ValueKey('home-auto-sync'),
        color: p.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openAutoSync(context, app, send),
          child: ConstrainedBox(
            // A finger has all of it.
            constraints: BoxConstraints(minHeight: compact ? 40 : 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              child: LayoutBuilder(
                builder: (context, box) {
                  // Where the longest word has no room, as with large
                  // text, the chevron makes way, and then the sign too.
                  const signRoom = 18.0 + 11;
                  const chevronRoom = 16.0 + 8;
                  final chevron = wordsFit(
                    context,
                    words,
                    style,
                    box.maxWidth - signRoom - chevronRoom,
                  );
                  final signed =
                      chevron ||
                      wordsFit(context, words, style, box.maxWidth - signRoom);
                  return Row(
                    children: [
                      if (signed) ...[
                        SymbolIcon(Symbol.refresh, size: 18, color: sign),
                        const SizedBox(width: 11),
                      ],
                      Expanded(
                        child: ExcludeSemantics(
                          child: Text(words, style: style),
                        ),
                      ),
                      if (chevron) ...[
                        const SizedBox(width: 8),
                        SymbolIcon(
                          Symbol.chevronRight,
                          size: 16,
                          color: p.muted,
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
