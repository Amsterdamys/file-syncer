import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';

import 'design.dart';
import 'symbols.dart';

/// A heading above a group of settings on the phone.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.first = false});

  final String text;

  /// The first heading of a page stands 14 under the page's title; the others 21 under what is above.
  final bool first;

  @override
  Widget build(BuildContext context) => Padding(
    // `.aux-section h2`: 15, bold, 7 under it; sections stand 21 apart, and
    // the first 14 under the page's heading.
    padding: EdgeInsets.only(top: first ? 14 : 21, bottom: 7),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
          height: 1.3,
          color: Palette.of(context).ink,
        ),
      ),
    ),
  );
}

/// Rows of settings in one frame, with a line between them.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return DecoratedBox(
      decoration: Tide.shadowOf(p, Tide.cardRadius),
      child: Material(
        color: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Tide.cardRadius),
          side: BorderSide(color: p.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, child) in children.indexed) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
              child,
            ],
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------- the six digits

/// The six digits that a new device types, as the design shows a code
/// (`.ps-ticket`): two groups of three in the accent, on the tint, in
/// figures of one width, and read out as one; under them, after a clock,
/// [expires]: how long they still work.
class CodeTicket extends StatelessWidget {
  const CodeTicket(this.code, {super.key, this.expires, this.label});

  /// Six digits, unspaced.
  final String code;
  final String? expires;

  /// What the digits are, over them, where the page does not say it.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final spaced = spacedCode(code);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.tint,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label case final label?)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                label,
                style: TextStyle(fontSize: 14, height: 1.3, color: p.muted),
              ),
            ),
          Semantics(
            container: true,
            label: spaced,
            child: ExcludeSemantics(
              // Never in two lines: smaller where it does not fit.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  spaced,
                  key: const ValueKey('code-digits'),
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 38,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 4,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    height: 1.15,
                    color: p.accent,
                  ),
                ),
              ),
            ),
          ),
          if (expires case final expires?) ...[
            const SizedBox(height: 11),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: SymbolIcon(Symbol.clock, size: 16, color: p.ink),
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    expires,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: p.ink,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
