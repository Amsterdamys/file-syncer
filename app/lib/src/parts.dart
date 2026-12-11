import 'package:flutter/material.dart';

import 'design.dart';
import 'sheets.dart';
import 'symbols.dart';

/// Whether there is little height to work with: a phone held sideways, or
/// one with its keyboard up.
bool isShort(BuildContext context) {
  final media = MediaQuery.of(context);
  return media.size.height - media.viewInsets.bottom < 490;
}

/// The widest a phone's page is drawn on a tablet: there it keeps this
/// width, in the middle of the screen.
const double kPageWidth = 720;

/// How far the phone's pages stand from the sides of a screen this wide.
double pageGutter(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  final width = size.width;
  // A tablet is long on both sides. A phone held sideways is wide too, but
  // its page fills the screen.
  if (size.shortestSide >= 600 && width > kPageWidth) {
    return (width - kPageWidth) / 2 + 30;
  }
  return width >= 580 ? 30 : (width <= 345 ? 15 : 22);
}

/// How things stand, with a sign for the kind of news: at the bottom of
/// the phone's screen under a small heading ([label]), and as the foot of a
/// computer's window, where a [warning] can stand under it.
/// How far a transfer is, as a thin bar: [fraction] of it, from 0 to 1, is
/// filled.
class TransferBar extends StatelessWidget {
  const TransferBar({super.key, required this.fraction, required this.color});

  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final height = Device.phoneOf(context) ? 4.0 : 3.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: Container(
        height: height,
        color: p.line,
        alignment: AlignmentDirectional.centerStart,
        child: FractionallySizedBox(
          widthFactor: fraction.clamp(0, 1).toDouble(),
          heightFactor: 1,
          child: ColoredBox(
            key: const ValueKey('transfer-bar-fill'),
            color: color,
          ),
        ),
      ),
    );
  }
}

/// The top of a phone's page: the app's mark and name with something at
/// the end ([trailing]), or, with a [title], the way back and that title.
class Masthead extends StatelessWidget {
  const Masthead({
    super.key,
    this.title,
    this.trailing,
    this.backLabel,
    this.onBack,
    this.inset = 0,
  });

  final String? title;
  final Widget? trailing;
  final String? backLabel;
  final VoidCallback? onBack;

  /// How far its content stands from each side; its line under it runs
  /// the full width.
  final double inset;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final short = isShort(context);
    // Only the home form is restyled; the one with a title (settings) is
    // built in its own task.
    final home = title == null;
    final name = TextStyle(
      fontSize: 22,
      fontWeight: FontWeight.w700,
      letterSpacing: home ? -0.5 : -1.2,
      height: 1.12,
      color: p.ink,
    );
    return Container(
      constraints: BoxConstraints(minHeight: home ? 62 : (short ? 48 : 72)),
      padding: EdgeInsets.fromLTRB(
        inset,
        home ? 0 : (short ? 3 : 15),
        inset,
        home ? 0 : (short ? 5 : 17),
      ),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.line)),
      ),
      child: Row(
        children: [
          if (title case final title?) ...[
            if (onBack != null) ...[
              IconAction(
                symbol: Symbol.arrowLeft,
                label: backLabel ?? '',
                onPressed: onBack,
              ),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: name,
                  textScaler: headingScaler(context),
                ),
              ),
            ),
          ] else ...[
            BrandMark(size: 30, color: p.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'File Syncer',
                style: name,
                textScaler: headingScaler(context),
              ),
            ),
          ],
          ?trailing,
        ],
      ),
    );
  }
}

/// The 44 square button at the end of the home's [Masthead]: a symbol in
/// a box with a line round it.
class MastheadButton extends StatelessWidget {
  const MastheadButton({
    super.key,
    required this.symbol,
    required this.label,
    required this.onPressed,
  });

  final Symbol symbol;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return IconButton(
      tooltip: label,
      onPressed: onPressed,
      icon: SymbolIcon(symbol, size: 21, color: p.ink),
      style: IconButton.styleFrom(
        fixedSize: const Size(44, 44),
        minimumSize: const Size(44, 44),
        padding: EdgeInsets.zero,
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: p.line),
        ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
      ),
    );
  }
}
