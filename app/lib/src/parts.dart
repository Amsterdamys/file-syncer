import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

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
          const Expanded(child: IgnorePointer(child: BarBrand())),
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
          edge: BarEdge.start,
          onPressed: onBack,
        ),
        SizedBox(width: BarButton.gap(context, 12)),
        Expanded(
          child: IgnorePointer(
            child: LayoutBuilder(
              builder: (context, box) {
                final words = title ?? 'File Syncer';
                final style = barNameStyle(context);
                // A long word beside a button stays whole.
                return Text(
                  words,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                  textScaler: wholeWordScaler(
                    context,
                    words,
                    style,
                    box.maxWidth,
                    wanted: headingScaler(context),
                  ),
                );
              },
            ),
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
///
/// On a phone a button that says at which [edge] of its bar it stands
/// answers a finger on 48 by 48, Android's least: it is still drawn 44
/// square, at that edge, and the room it gains lies in the gap beside it
/// (which is 4 narrower for it: [BarButton.gap]), so nothing on the screen
/// moves.
class BarButton extends StatelessWidget {
  const BarButton({
    super.key,
    required this.symbol,
    required this.label,
    required this.onPressed,
    this.showLabel = false,
    this.focusNode,
    this.edge,
  });

  /// At which end of a phone's bar it stands; without it, it is 44 square
  /// and no more.
  final BarEdge? edge;

  /// The least a finger is given on a phone.
  static const double finger = 48;

  /// The gap of [wide] beside a button with an [edge]: on a phone what
  /// the button gained is taken off it.
  static double gap(BuildContext context, double wide) =>
      Device.phoneOf(context) ? wide - (finger - Tide.barButton) : wide;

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
    final edge = this.edge;
    if (phone && !showLabel && edge != null) {
      return TapRoom(
        least: const Size.square(finger),
        alignment: edge == BarEdge.start
            ? AlignmentDirectional.centerStart
            : AlignmentDirectional.centerEnd,
        child: _drawn(p, radius, icon, style),
      );
    }
    return _drawn(p, radius, icon, style);
  }

  Widget _drawn(
    Palette p,
    BorderRadius radius,
    Widget icon,
    ButtonStyle style,
  ) {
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
      edge: BarEdge.end,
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
  }) : super(edge: BarEdge.end);
}

/// At which end of a phone's bar a [BarButton] stands.
enum BarEdge { start, end }

/// Room for a finger round something that is drawn smaller: at least
/// [least] in size, with the child at [alignment] in it, and a touch
/// anywhere in it counts as one in the child's middle. Where the child is
/// larger than [least], it changes nothing.
class TapRoom extends SingleChildRenderObjectWidget {
  const TapRoom({
    super.key,
    required this.least,
    this.alignment = Alignment.center,
    super.child,
  });

  final Size least;
  final AlignmentGeometry alignment;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderTapRoom(least, alignment.resolve(Directionality.maybeOf(context)));

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderTapRoom renderObject,
  ) => renderObject
    ..least = least
    ..alignment = alignment.resolve(Directionality.maybeOf(context));
}

class RenderTapRoom extends RenderShiftedBox {
  RenderTapRoom(this._least, this._alignment) : super(null);

  Size _least;
  set least(Size value) {
    if (value == _least) return;
    _least = value;
    markNeedsLayout();
  }

  Alignment _alignment;
  set alignment(Alignment value) {
    if (value == _alignment) return;
    _alignment = value;
    markNeedsLayout();
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      math.max(child?.getMinIntrinsicWidth(height) ?? 0, _least.width);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      math.max(child?.getMaxIntrinsicWidth(height) ?? 0, _least.width);

  @override
  double computeMinIntrinsicHeight(double width) =>
      math.max(child?.getMinIntrinsicHeight(width) ?? 0, _least.height);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      math.max(child?.getMaxIntrinsicHeight(width) ?? 0, _least.height);

  Size _sized(BoxConstraints constraints, Size child) => constraints.constrain(
    Size(
      math.max(_least.width, child.width),
      math.max(_least.height, child.height),
    ),
  );

  @override
  Size computeDryLayout(BoxConstraints constraints) => _sized(
    constraints,
    child?.getDryLayout(constraints.loosen()) ?? Size.zero,
  );

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = _sized(constraints, Size.zero);
      return;
    }
    child.layout(constraints.loosen(), parentUsesSize: true);
    size = _sized(constraints, child.size);
    (child.parentData! as BoxParentData).offset = _alignment.alongOffset(
      size - child.size as Offset,
    );
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (super.hitTest(result, position: position)) return true;
    final child = this.child;
    if (child == null || !size.contains(position)) return false;
    // Beside what is drawn: as a touch in its middle.
    final middle = child.size.center(Offset.zero);
    return result.addWithRawTransform(
      transform: MatrixUtils.forceToPoint(middle),
      position: middle,
      hitTest: (result, position) => child.hitTest(result, position: middle),
    );
  }
}

/// A line with something to press in it that is lower than a finger
/// needs: a touch up to [over] above or below the line counts as one on
/// its edge, so a link 40 high answers on 48 and the line takes no more
/// room than it is drawn in. What stands further away, and what is not a
/// button in the line, is not touched by it. With [beside], a touch that
/// far to the left or right of it counts in the same way.
///
/// It reaches only as far as what stands around it takes a touch at all:
/// into the padding and the gaps of the row, column or stack it is in.
class HitSlack extends SingleChildRenderObjectWidget {
  const HitSlack({super.key, required this.over, this.beside = 0, super.child});

  final double over;
  final double beside;

  /// [child] with that much slack on a phone, where a finger presses; as
  /// it is on a computer.
  static Widget onPhone(
    BuildContext context, {
    required double over,
    double beside = 0,
    required Widget child,
  }) => Device.phoneOf(context)
      ? HitSlack(over: over, beside: beside, child: child)
      : child;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderHitSlack(over, beside);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderHitSlack renderObject,
  ) => renderObject
    ..over = over
    ..beside = beside;
}

class RenderHitSlack extends RenderProxyBox {
  RenderHitSlack(this.over, [this.beside = 0]);

  /// Read at each touch: nothing is laid out or painted from them.
  double over;
  double beside;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    final (wide, high) = (size.width, size.height);
    if (position.dx < -beside || position.dx >= wide + beside) return false;
    if (position.dy < -over || position.dy >= high + over) return false;
    // Over, under or beside it: as on its nearest edge.
    final dx = wide <= 0 ? 0.0 : position.dx.clamp(0.0, wide - 0.01);
    final dy = high <= 0 ? 0.0 : position.dy.clamp(0.0, high - 0.01);
    final at = Offset(dx, dy);
    if (!child.hitTest(result, position: at)) return false;
    // As any box that was hit: it stands in the path of the touch.
    result.add(BoxHitTestEntry(this, at));
    return true;
  }
}

/// Something that opens when it is pressed and is no button of its own:
/// the row of a saved file, a picture. A tap or a click opens it; so do
/// Enter and Space once Tab has reached it, and a ring round it, [radius]
/// at its corners, then shows where the keyboard is.
class Openable extends StatefulWidget {
  const Openable({
    super.key,
    required this.onOpen,
    required this.radius,
    required this.child,
  });

  final VoidCallback onOpen;
  final double radius;
  final Widget child;

  @override
  State<Openable> createState() => _OpenableState();
}

class _OpenableState extends State<Openable> {
  bool _ring = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      // Who uses it says what it is to a screen reader.
      includeFocusSemantics: false,
      onShowFocusHighlight: (shown) => setState(() => _ring = shown),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onOpen(),
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onOpen,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            border: _ring ? Border.all(color: p.ink, width: 2) : null,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
