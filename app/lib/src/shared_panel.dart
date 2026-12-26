import 'package:flutter/material.dart';

import 'design.dart';
import 'l10n.dart';
import 'peer_client.dart';
import 'prefs_parts.dart';
import 'send_controller.dart';
import 'symbols.dart';
import 'tide_page.dart';

/// What another app handed over to be sent, on Home in place of the
/// cards, until the user says where it goes: the name of a single file,
/// or how many files and how big they are together, or the beginning of
/// a text; [hint], what has to happen before **Review** does something;
/// and the two buttons. **Review** is off without [onReview].
///
/// Made of the parts the app has: no design draws it yet.
class SharedPanel extends StatelessWidget {
  const SharedPanel({
    super.key,
    required this.s,
    required this.held,
    required this.onCancel,
    this.onReview,
    this.onLink,
    this.hint,
    this.tight = false,
  });

  /// With less air: in a small window of a computer.
  final bool tight;

  /// Shares the files by link instead of sending them to a device; for
  /// files, where there is such a thing.
  final VoidCallback? onLink;

  final Strings s;
  final Held held;
  final String? hint;
  final VoidCallback? onReview;
  final VoidCallback onCancel;

  static const double _pad = 16;
  static const double _sign = 40;
  static const double _beside = 12;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = held.text;
    final one = held.files.length == 1;
    final title = text != null
        ? s.sharedTextReady
        : one
        ? fileName(held.files.single.file)
        : s.sharedReady(held.files.length);
    final meta = text != null
        ? text.trim().split('\n').first.trim()
        : one
        ? '${s.sharedOneReady} · ${s.size(held.bytes)}'
        : s.size(held.bytes);
    final titleStyle = TextStyle(
      fontSize: 17,
      height: 1.25,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.38,
      color: p.ink,
    );
    final quiet = TextStyle(fontSize: 14, height: 1.4, color: p.muted);
    // A name may break anywhere and is cut after two lines; words are
    // never cut.
    final named = text == null && one;
    return Container(
      key: const ValueKey('shared-panel'),
      decoration: Tide.card(p),
      padding: EdgeInsets.all(tight ? 12 : _pad),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              // With large text the sign makes way for the words.
              final sign =
                  named ||
                  wordsFit(
                    context,
                    title,
                    titleStyle,
                    box.maxWidth - _sign - _beside,
                  );
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (sign) ...[
                    Container(
                      width: _sign,
                      height: _sign,
                      decoration: BoxDecoration(
                        color: text != null ? p.textCard : p.fileCard,
                        borderRadius: BorderRadius.circular(Tide.smallRadius),
                      ),
                      alignment: Alignment.center,
                      child: SymbolIcon(
                        text != null ? Symbol.text : Symbol.file,
                        size: 20,
                        color: text != null ? p.textInk : p.fileInk,
                      ),
                    ),
                    const SizedBox(width: _beside),
                  ],
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: titleStyle,
                          maxLines: named ? 2 : null,
                          overflow: named ? TextOverflow.ellipsis : null,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          meta,
                          style: quiet,
                          maxLines: text != null ? 1 : null,
                          overflow: text != null ? TextOverflow.ellipsis : null,
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          if (hint case final hint?) ...[
            SizedBox(height: tight ? 8 : 12),
            Text(hint, style: quiet),
          ],
          SizedBox(height: tight ? 10 : 14),
          ButtonRow(
            actions: [
              TideAction(
                key: const ValueKey('shared-review'),
                label: s.sharedReview,
                primary: true,
                onPressed: onReview,
              ),
              TideAction(
                key: const ValueKey('shared-cancel'),
                label: s.cancel,
                onPressed: onCancel,
              ),
            ],
          ),
          if (onLink case final onLink?)
            Padding(
              padding: EdgeInsets.only(top: tight ? 0 : 6),
              child: Center(
                child: PrefsLink(
                  key: const ValueKey('shared-link'),
                  label: s.linkTitle,
                  symbol: Symbol.link,
                  onPressed: onLink,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
