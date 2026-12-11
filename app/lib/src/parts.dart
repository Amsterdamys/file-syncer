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
/// the end ([trailing]); or, with [onBack], the form of the pages inside
/// it, as the design's `.aux-nav`: the way back and the app's name, with a
/// line under them.
class Masthead extends StatelessWidget {
  const Masthead({
    super.key,
    this.trailing,
    this.backLabel,
    this.onBack,
    this.inset = 0,
  });

  final Widget? trailing;
  final String? backLabel;
  final VoidCallback? onBack;

  /// How far its content stands from each side; its line under it runs
  /// the full width. Only the home form has it.
  final double inset;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    if (onBack != null) return _back(context, p);
    final name = TextStyle(
      fontSize: 22,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.5,
      height: 1.12,
      color: p.ink,
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 62),
      padding: EdgeInsets.symmetric(horizontal: inset),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.line)),
      ),
      child: Row(
        children: [
          BrandMark(size: 30, color: p.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'File Syncer',
              style: name,
              textScaler: headingScaler(context),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  /// `.aux-nav`: 58 high at least, a 44 square arrow, 12 of space, the name
  /// in 14, bold, and a line under them. The arrow's whole box stands inside
  /// the bar, so all of it answers a tap; the design's arrow starts 10 before
  /// the line, so the line starts 10 in from the bar's edge.
  Widget _back(BuildContext context, Palette p) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 57),
        child: Row(
          children: [
            IconButton(
              tooltip: backLabel ?? '',
              onPressed: onBack,
              icon: SymbolIcon(Symbol.arrowLeft, size: 20, color: p.ink),
              style: IconButton.styleFrom(
                fixedSize: const Size(44, 44),
                minimumSize: const Size(44, 44),
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'File Syncer',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: p.ink,
                ),
                textScaler: headingScaler(context),
              ),
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(left: 10),
        child: Divider(height: 1, thickness: 1, color: p.line),
      ),
    ],
  );
}

/// A page of the phone's inner screens (settings, the name, the language,
/// an update, a received text, the first screens), as the design's `.aux`:
/// the way back and the app's name on top, then the page's big [title] and
/// the [body], which scrolls. On a tablet it is [kPageWidth] wide, in the
/// middle.
///
/// Without [onBack] the bar holds the app's name alone: a first screen has
/// nothing to go back to.
class AuxPage extends StatelessWidget {
  const AuxPage({
    super.key,
    required this.title,
    this.backLabel,
    this.onBack,
    required this.body,
  });

  final String title;
  final String? backLabel;
  final VoidCallback? onBack;
  final List<Widget> body;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final width = MediaQuery.sizeOf(context).width;
    return Scaffold(
      backgroundColor: p.paper,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kPageWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (onBack case final onBack?)
                  Padding(
                    // The arrow's box starts 10 before the cards, the line
                    // under the bar at their edge.
                    padding: const EdgeInsets.fromLTRB(13, 0, 23, 0),
                    child: Masthead(backLabel: backLabel, onBack: onBack),
                  )
                else
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 23),
                    child: _NameBar(),
                  ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(23, 0, 23, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 24, bottom: 15),
                          child: Semantics(
                            header: true,
                            child: Text(
                              title,
                              textScaler: headingScaler(context),
                              style: TextStyle(
                                fontSize: (width * 0.078).clamp(28.0, 36.0),
                                fontWeight: FontWeight.w700,
                                letterSpacing:
                                    -0.05 * (width * 0.078).clamp(28.0, 36.0),
                                height: 1.07,
                                color: p.ink,
                              ),
                            ),
                          ),
                        ),
                        ...body,
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The design's `.aux-nav` without its arrow (`settings.css:3`): the app's
/// name, 14 and bold, at least 58 high with the line under it.
class _NameBar extends StatelessWidget {
  const _NameBar();

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 58),
      alignment: AlignmentDirectional.centerStart,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.line)),
      ),
      child: Text(
        'File Syncer',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: p.ink,
        ),
        textScaler: headingScaler(context),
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
