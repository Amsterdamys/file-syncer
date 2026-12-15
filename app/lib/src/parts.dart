import 'package:flutter/material.dart';

import 'controller.dart';
import 'design.dart';
import 'settings.dart';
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

/// The words "File Syncer" in a top bar, as the design's `.appbar strong`:
/// 19 and bold on a phone, 16 in a computer's window.
TextStyle barNameStyle(BuildContext context) => TextStyle(
  fontSize: Device.phoneOf(context) ? 19 : 16,
  fontWeight: FontWeight.w700,
  letterSpacing: Device.phoneOf(context) ? -0.65 : -0.5,
  height: 1.2,
  color: Palette.of(context).ink,
);

/// The app's icon and its name, as they stand at the start of a top bar on
/// every system. Where there is no room for the name it is cut short;
/// where there is none even for the icon, nothing is drawn.
class BarBrand extends StatelessWidget {
  const BarBrand({super.key});

  /// The name in [room]: as it is where it fits; a little smaller where
  /// it nearly does (a small phone with large letters, whose bar has
  /// three buttons); cut short where it would have to be much smaller.
  Widget _name(BuildContext context, double room) {
    final style = barNameStyle(context);
    final scaler = headingScaler(context);
    final name = Text(
      'File Syncer',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
      textScaler: scaler,
    );
    final system = MediaQuery.textScalerOf(context).scale(100) / 100;
    final wide =
        textWidths(context, 'File Syncer', style).line *
        (scaler.scale(100) / 100) /
        system;
    if (wide <= room || room < wide * 0.7) return name;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text('File Syncer', maxLines: 1, style: style, textScaler: scaler),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = Device.phoneOf(context) ? Tide.barIcon : Tide.barIconDesktop;
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth < size
          ? const SizedBox.shrink()
          : Row(
              children: [
                AppIcon(size: size),
                // The name only where at least a letter or two of it fit.
                if (box.maxWidth >= size + 8 + 24) ...[
                  const SizedBox(width: 8),
                  Expanded(child: _name(context, box.maxWidth - size - 8)),
                ],
              ],
            ),
    );
  }
}

/// The top of a phone's page: the app's icon and name with something at
/// the end ([trailing]); or, with [onBack], the form of the pages inside
/// it: the way back in its square button, and the app's name.
class Masthead extends StatelessWidget {
  const Masthead({
    super.key,
    this.trailing,
    this.backLabel,
    this.onBack,
    this.inset = 0,
    this.title,
  });

  /// What stands beside the way back in place of the app's name: the
  /// "Settings" of the settings' pages.
  final String? title;

  final Widget? trailing;
  final String? backLabel;
  final VoidCallback? onBack;

  /// How far its content stands from each side. Only the home form has it.
  final double inset;

  @override
  Widget build(BuildContext context) {
    if (onBack != null) return _back(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 62),
      padding: EdgeInsets.symmetric(horizontal: inset),
      child: Row(
        children: [
          const Expanded(child: BarBrand()),
          ?trailing,
        ],
      ),
    );
  }

  /// At least 58 high: the 44 square button with the arrow, 12 of space,
  /// the name. The button's whole box stands inside the bar, so all of it
  /// answers a tap.
  Widget _back(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 58),
    child: Row(
      children: [
        BarButton(
          symbol: Symbol.arrowLeft,
          label: backLabel ?? '',
          onPressed: onBack,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title ?? 'File Syncer',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: barNameStyle(context),
            textScaler: headingScaler(context),
          ),
        ),
        ?trailing,
      ],
    ),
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
                    // The arrow's button starts where the cards do.
                    padding: const EdgeInsets.symmetric(horizontal: 23),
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

/// The top bar of a first screen, which has nothing to go back to: the
/// app's icon and name, at least 58 high.
class _NameBar extends StatelessWidget {
  const _NameBar();

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 58),
    child: const Align(
      alignment: AlignmentDirectional.centerStart,
      child: BarBrand(),
    ),
  );
}

/// A button of a top bar, as the design's `.square`: a symbol in a white
/// rounded square with a hairline round it and a soft shadow under it. 44
/// square on a phone; lower in a computer's window, where [showLabel] puts
/// the [label] beside the symbol ("Settings"). Otherwise the label is what
/// it tells a screen reader and shows when pointed at.
class BarButton extends StatelessWidget {
  const BarButton({
    super.key,
    required this.symbol,
    required this.label,
    required this.onPressed,
    this.showLabel = false,
    this.focusNode,
  });

  final Symbol symbol;
  final String label;
  final VoidCallback? onPressed;
  final bool showLabel;

  /// Lets the screen put the focus here, as when a page is left for the
  /// one it was opened from.
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final side = phone ? Tide.barButton : Tide.barButtonDesktop;
    final radius = BorderRadius.circular(
      phone ? Tide.barButtonRadius : Tide.barButtonRadiusDesktop,
    );
    final icon = SymbolIcon(symbol, size: phone ? 21 : 17, color: p.glyph);
    final style = ButtonStyle(
      foregroundColor: WidgetStatePropertyAll(p.glyph),
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.hovered) ? p.tint : p.surface,
      ),
      overlayColor: WidgetStatePropertyAll(p.accent.withValues(alpha: 0.08)),
      minimumSize: WidgetStatePropertyAll(Size(side, side)),
      fixedSize: showLabel ? null : WidgetStatePropertyAll(Size(side, side)),
      padding: WidgetStatePropertyAll(
        showLabel
            ? const EdgeInsets.symmetric(horizontal: 11)
            : EdgeInsets.zero,
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: radius),
      ),
      side: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.focused) &&
                FocusManager.instance.highlightMode ==
                    FocusHighlightMode.traditional
            ? BorderSide(color: p.accent, width: 2)
            : BorderSide(color: p.line),
      ),
      textStyle: WidgetStatePropertyAll(
        (Theme.of(context).textTheme.labelLarge ?? const TextStyle()).copyWith(
          // As a computer's other buttons, for now (`AppButton`).
          fontSize: phone ? 14 : 12.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
          height: 1.22,
        ),
      ),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
    );
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: radius, boxShadow: p.shade),
      child: showLabel
          ? TextButton(
              onPressed: onPressed,
              focusNode: focusNode,
              style: style,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  icon,
                  const SizedBox(width: 7),
                  Flexible(child: Text(label, textAlign: TextAlign.center)),
                ],
              ),
            )
          : IconButton(
              tooltip: label,
              onPressed: onPressed,
              focusNode: focusNode,
              icon: icon,
              style: style,
            ),
    );
  }
}

/// The button of a top bar that changes the look of the app, where the
/// bar has Help and Settings: it stands before Help and shows what a tap
/// does. On a light screen a moon, which sets Dark; on a dark one a sun,
/// which sets Light. Either stays, on this device, until it is changed
/// here or in Settings → App, where System follows the system again.
class AppearanceButton extends StatelessWidget {
  const AppearanceButton({super.key, required this.app});

  final AppController app;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final s = app.strings;
    return BarButton(
      key: const ValueKey('bar-appearance'),
      symbol: dark ? Symbol.sun : Symbol.moon,
      label: dark ? s.switchToLight : s.switchToDark,
      onPressed: () =>
          app.setAppearance(dark ? Appearance.light : Appearance.dark),
    );
  }
}

/// The button at the end of the home's [Masthead]: a [BarButton].
class MastheadButton extends BarButton {
  const MastheadButton({
    super.key,
    required super.symbol,
    required super.label,
    required super.onPressed,
    super.focusNode,
  });
}
