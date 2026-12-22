import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'design.dart';
import 'own_bar.dart';
import 'symbols.dart';

/// Says whether the app runs on a phone or on a computer. The two share
/// their parts, which look and behave a little differently on each: a
/// pop-up is a sheet at the bottom of a phone and a box in the middle of a
/// computer's window.
class Device extends InheritedWidget {
  const Device({super.key, required this.phone, required super.child});

  final bool phone;

  /// Without a [Device] above, the system the app runs on decides.
  static bool phoneOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Device>()?.phone ??
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  bool updateShouldNotify(Device oldWidget) => oldWidget.phone != phone;
}

/// The route that shows the [Panel] made by [builder]: a sheet that comes
/// up from the bottom on a phone, a box in the middle on a computer. One
/// that is not [dismissible] stays until one of its buttons closes it: a
/// tap beside it or a pull downwards does nothing.
Route<T> panelRoute<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool dismissible = true,
}) {
  if (Device.phoneOf(context)) {
    return ModalBottomSheetRoute<T>(
      isScrollControlled: true,
      isDismissible: dismissible,
      enableDrag: dismissible,
      showDragHandle: false,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      modalBarrierColor: veilOf(context),
      // Held sideways, a sheet is not as wide as the screen.
      constraints: const BoxConstraints(maxWidth: 565),
      builder: (context) => Padding(
        // Above the keyboard, and never quite to the top.
        padding: EdgeInsets.only(
          top: 25,
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: builder(context),
      ),
    );
  }
  return DialogRoute<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierColor: veilOf(context),
    builder: (context) => Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: builder(context),
      ),
    ),
  );
}

/// Shows the [Panel] made by [builder]; completes with what it was closed
/// with, `null` when it was just dismissed.
Future<T?> showPanel<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool dismissible = true,
}) => Navigator.of(context)
    .push(panelRoute<T>(context, builder: builder, dismissible: dismissible));

/// The route of a page that fills the screen: it comes in the way the
/// system's pages do on a phone, and fades in over 150 ms in a computer's
/// window.
Route<T> pageRoute<T>(BuildContext context, {required WidgetBuilder builder}) {
  if (Device.phoneOf(context)) {
    return MaterialPageRoute<T>(builder: builder);
  }
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 150),
    reverseTransitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (context, _, _) => builder(context),
    transitionsBuilder: (context, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  );
}

/// Shows the page made by [builder]; completes with what it was closed
/// with, `null` when it was just left.
Future<T?> showPage<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => Navigator.of(context).push(pageRoute<T>(context, builder: builder));

/// What a pop-up holds: a heading, something in the middle, buttons.
///
/// On a phone the [kicker] stands above the [title] in small capitals, the
/// [description] under the [child], and the buttons are stacked with the
/// first of [actions] on top. On a computer the [symbol] stands before the
/// title, one line (the description, else the kicker) under it, and the
/// buttons are in a row with the first of [actions] rightmost.
///
/// With a [cancelLabel] the panel can be left without an answer: through a
/// cross on a phone, a button with that label on a computer.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.title,
    required this.child,
    this.kicker,
    this.description,
    this.symbol,
    this.actions = const [],
    this.aside,
    this.cancelLabel,
  });

  final String title;
  final String? kicker;
  final String? description;
  final Symbol? symbol;
  final Widget child;

  /// The buttons, the most important first.
  final List<Widget> actions;

  /// A lesser action, set apart from the others.
  final Widget? aside;
  final String? cancelLabel;

  @override
  Widget build(BuildContext context) =>
      Device.phoneOf(context) ? _sheet(context) : _box(context);

  Widget _sheet(BuildContext context) {
    final p = Palette.of(context);
    final media = MediaQuery.of(context);
    // Held sideways, or with the keyboard up: everything a little tighter.
    final tight = media.size.height - media.viewInsets.bottom < 490;
    final buttons = [...actions, ?aside];
    return Material(
      color: p.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(Tide.sheetRadius),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 33,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 4),
              decoration: BoxDecoration(
                color: p.line,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: tight
                    ? const EdgeInsets.fromLTRB(20, 5, 20, 15)
                    : const EdgeInsets.fromLTRB(22, 13, 22, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (kicker case final kicker?)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 2,
                                    bottom: 6,
                                  ),
                                  child: Kicker(kicker, color: p.accent),
                                ),
                              Semantics(
                                header: true,
                                child: Text(
                                  title,
                                  textScaler: headingScaler(context),
                                  style: TextStyle(
                                    fontSize: tight ? 21 : 27,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: tight ? -1.1 : -1.5,
                                    height: 1.1,
                                    color: p.ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (cancelLabel case final label?) ...[
                          const SizedBox(width: 10),
                          IconAction(
                            symbol: Symbol.close,
                            label: label,
                            round: true,
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                        ],
                      ],
                    ),
                    SizedBox(height: tight ? 7 : 16),
                    child,
                    if (description case final description?)
                      Padding(
                        padding: const EdgeInsets.only(top: 11),
                        child: Text(
                          description,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.42,
                            color: p.muted,
                          ),
                        ),
                      ),
                    if (buttons.isNotEmpty) SizedBox(height: tight ? 9 : 19),
                    if (tight)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final (i, button) in buttons.indexed) ...[
                            if (i > 0) const SizedBox(width: 8),
                            Expanded(child: button),
                          ],
                        ],
                      )
                    else
                      for (final (i, button) in buttons.indexed) ...[
                        if (i > 0) const SizedBox(height: 8),
                        button,
                      ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _box(BuildContext context) {
    final p = Palette.of(context);
    final under = description ?? kicker;
    // The design measures the window's whole width: the heading is 4.8 % of
    // it between 25 and 35 (`preferences.css:7`), the padding 4 % of it
    // between 17 and 29 (`:50`).
    final width = MediaQuery.sizeOf(context).width;
    final headingSize = deskHeadingSize(context);
    final padding = (width * 0.04).clamp(17.0, 29.0);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 458),
      child: Material(
        color: p.surface,
        elevation: 14,
        shadowColor: const Color(0x66142133),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Tide.boxRadius),
          side: BorderSide(color: p.line),
        ),
        clipBehavior: Clip.antiAlias,
        // What is above the buttons scrolls; the buttons stay in sight.
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            padding,
            padding,
            padding - kBarLane,
            padding,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                // Its bar stands in the box's edge, beside the words.
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(right: kBarLane),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          if (symbol case final symbol?) ...[
                            Container(
                              width: 36,
                              height: 36,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Color.alphaBlend(
                                  p.accent.withValues(alpha: 0.08),
                                  p.surface,
                                ),
                                borderRadius: BorderRadius.circular(
                                  Tide.iconRadius,
                                ),
                              ),
                              child: SymbolIcon(
                                symbol,
                                size: 21,
                                color: p.accent,
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                title,
                                textScaler: headingScaler(context),
                                style: TextStyle(
                                  fontSize: headingSize,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.045 * headingSize,
                                  height: 1.13,
                                  color: p.ink,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      // Right under the title, as the design draws it: the
                      // line's own height is the gap.
                      if (under != null)
                        Text(
                          under,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.55,
                            color: p.muted,
                          ),
                        ),
                      const SizedBox(height: 15),
                      child,
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 19),
              Padding(
                padding: const EdgeInsets.only(right: kBarLane),
                child: Row(
                  children: [
                    ?aside,
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 7,
                        runSpacing: 7,
                        children: [
                          if (cancelLabel case final label?)
                            AppButton(
                              label: label,
                              onPressed: () => Navigator.of(context).maybePop(),
                            ),
                          ...actions.reversed,
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small heading in spaced capitals: "SEND TO", "TRANSFER STATUS".
class Kicker extends StatelessWidget {
  const Kicker(this.text, {super.key, this.color, this.size = 10});

  final String text;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w700,
      letterSpacing: size * 0.105,
      height: 1.4,
      color: color ?? Palette.of(context).muted,
    ),
  );
}

enum AppButtonKind {
  /// The one thing to do here.
  primary,

  /// Something else to do: ink on a soft grey ground.
  base,

  /// The way out. It looks as [base] does.
  quiet,

  /// Looks like a link in a line of text.
  link,

  /// Stops what is under way: danger words on a soft danger ground.
  stop,

  /// Stops what is under way, in a line of text: danger words only.
  stopLink,

  /// For what ends the app, not what stops one transfer. It looks as
  /// [stop] does.
  danger,
}

/// A button with words on it, as the design "Tide" draws them (`.big`,
/// `.hide`, `.cancel`, `.link`): the main one solid blue with white words,
/// another one ink on soft grey, one that stops something red on soft pink,
/// a link blue words alone. None has a frame. 48 high at least on a phone,
/// in 15; in a computer's window still 32 high in 12.5, as the screens
/// there were laid out before this design. Without [onPressed] it is off. A label too
/// long for one line goes on in the next.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = AppButtonKind.base,
    this.symbol,
    this.symbolAfter = false,
    this.compact = false,
    this.focusNode,
    this.semanticLabel,
  });

  /// What a screen reader says in place of [label], where the words alone
  /// do not tell this button from another ("Change · Device name").
  final String? semanticLabel;

  final String label;
  final VoidCallback? onPressed;
  final AppButtonKind kind;

  /// Lets the screen put the focus here, as when a page is left for the
  /// one it was opened from.
  final FocusNode? focusNode;
  final Symbol? symbol;

  /// Puts the [symbol] after the words instead of before them.
  final bool symbolAfter;

  /// On a computer: as low as its words, with a smaller [symbol] close to
  /// them, for a link that stands under a line of text. A phone's button
  /// stays big enough for a finger.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final link = kind == AppButtonKind.link || kind == AppButtonKind.stopLink;
    // The design's stop link in a card (`.tx-status-stop`, `.dh-activity-card
    // .tx-status-stop`): 13 high words, 48 high on a phone and 32 on a
    // computer, with 2 by 4 padding.
    final stopLink = kind == AppButtonKind.stopLink;
    final tight = compact && !phone;
    final (Color back, Color front) = switch (kind) {
      AppButtonKind.primary => (p.accent, p.onAccent),
      AppButtonKind.base || AppButtonKind.quiet => (p.soft, p.ink),
      AppButtonKind.link => (Colors.transparent, p.accent),
      AppButtonKind.stop || AppButtonKind.danger => (p.dangerSoft, p.danger),
      AppButtonKind.stopLink => (Colors.transparent, p.danger),
    };
    final radius = BorderRadius.circular(
      phone ? Tide.buttonRadius : Tide.buttonRadiusDesktop,
    );
    final icon = symbol == null
        ? null
        : SymbolIcon(
            symbol!,
            size: phone ? 18 : (tight ? 12 : 15),
            color: front,
          );
    final gap = SizedBox(width: phone ? 8 : (tight ? 3 : 7));
    return Opacity(
      opacity: onPressed == null ? (phone ? 0.55 : 0.48) : 1,
      child: TextButton(
        onPressed: onPressed,
        focusNode: focusNode,
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(front),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => !phone && !link && states.contains(WidgetState.hovered)
                ? Color.alphaBlend(p.ink.withValues(alpha: 0.05), back)
                : back,
          ),
          overlayColor: WidgetStatePropertyAll(front.withValues(alpha: 0.08)),
          minimumSize: WidgetStatePropertyAll(
            tight
                ? Size.zero
                : Size(
                    0,
                    phone
                        ? Tide.buttonHeight
                        : (link && !stopLink ? 26 : Tide.buttonHeightDesktop),
                  ),
          ),
          padding: WidgetStatePropertyAll(
            tight
                ? const EdgeInsets.only(top: 3)
                : stopLink
                ? const EdgeInsets.symmetric(horizontal: 4, vertical: 2)
                : link
                ? const EdgeInsets.symmetric(vertical: 4)
                : phone
                ? const EdgeInsets.symmetric(horizontal: 14, vertical: 10)
                : const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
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
                : BorderSide.none,
          ),
          // On top of the theme's own style, which names the font: a
          // button takes its text style as it is given.
          textStyle: WidgetStatePropertyAll(
            (Theme.of(context).textTheme.labelLarge ?? const TextStyle())
                .copyWith(
                  fontSize: stopLink ? 13 : (phone ? 15 : (link ? 11.5 : 12.5)),
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0,
                  height: 1.22,
                ),
          ),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null && !symbolAfter) ...[icon, gap],
            Flexible(
              // The button's own words are what a screen reader gets, unless
              // the screen gave it others.
              child: Semantics(
                label: semanticLabel,
                excludeSemantics: semanticLabel != null,
                child: Text(label, textAlign: TextAlign.center),
              ),
            ),
            if (icon != null && symbolAfter) ...[gap, icon],
          ],
        ),
      ),
    );
  }
}

/// The side of an [IconAction], which is also the least height of a heading
/// that has one at its end.
const double kIconActionSize = 48;

/// A button that is only an icon; [label] is what it tells a screen reader
/// and shows when pointed at. A white rounded square with a hairline round
/// it and a soft shadow, or [round] and quiet.
class IconAction extends StatelessWidget {
  const IconAction({
    super.key,
    required this.symbol,
    required this.label,
    required this.onPressed,
    this.round = false,
    this.turning = false,
  });

  final Symbol symbol;
  final String label;
  final VoidCallback? onPressed;
  final bool round;

  /// The symbol turns once a second: something is under way. It stands
  /// still where the system asks for less motion.
  final bool turning;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final button = IconButton(
      tooltip: label,
      onPressed: onPressed,
      icon: turning && !MediaQuery.disableAnimationsOf(context)
          ? _Turning(child: SymbolIcon(symbol, size: 21, color: p.ink))
          : SymbolIcon(symbol, size: 21, color: p.ink),
      style: IconButton.styleFrom(
        fixedSize: const Size(kIconActionSize, kIconActionSize),
        minimumSize: const Size(kIconActionSize, kIconActionSize),
        padding: EdgeInsets.zero,
        backgroundColor: round ? p.soft : p.surface,
        shape: round
            ? const CircleBorder()
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Tide.barButtonRadius),
                side: BorderSide(color: p.line),
              ),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
      ),
    );
    if (round) return button;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Tide.barButtonRadius),
        boxShadow: p.shade,
      ),
      child: button,
    );
  }
}

/// Turns [child] once a second for as long as it is there.
class _Turning extends StatefulWidget {
  const _Turning({required this.child});

  final Widget child;

  @override
  State<_Turning> createState() => _TurningState();
}

class _TurningState extends State<_Turning>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turns = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..repeat();

  @override
  void dispose() {
    _turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RotationTransition(turns: _turns, child: widget.child);
}

/// The small circled "i" beside something that has more to it than its
/// name says: it opens what explains it ([showPoints]), which [label]
/// names. [side] is how wide and high it answers a tap.
class InfoButton extends StatelessWidget {
  const InfoButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.side = 48,
  });

  final String label;
  final VoidCallback onPressed;
  final double side;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    // Said once to a screen reader, as the button's name.
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: IconButton(
        onPressed: onPressed,
        icon: Semantics(
          label: label,
          child: SymbolIcon(Symbol.info, size: 22, color: p.accent),
        ),
        style: IconButton.styleFrom(
          fixedSize: Size.square(side),
          minimumSize: Size.square(side),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
        ),
      ),
    );
  }
}

/// Explains something in a few short [points] under [title], over the page
/// it is asked on: a sheet on a phone, a box in a computer's window, with
/// the button [close]. Its key is [name], the button's `<name>-close`.
Future<void> showPoints(
  BuildContext context, {
  required String name,
  required String title,
  required List<String> points,
  required String close,
}) {
  final phone = Device.phoneOf(context);
  return showPanel<void>(
    context,
    builder: (context) {
      final p = Palette.of(context);
      final style = TextStyle(
        fontSize: phone ? 15 : 13.5,
        height: 1.42,
        color: p.ink,
      );
      return Panel(
        key: ValueKey(name),
        title: title,
        symbol: Symbol.info,
        actions: [
          AppButton(
            key: ValueKey('$name-close'),
            label: close,
            kind: AppButtonKind.primary,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, point) in points.indexed)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 11),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The dot stands at the middle of the first line.
                    ExcludeSemantics(
                      child: Text(
                        '•  ',
                        style: style.copyWith(color: p.accent),
                      ),
                    ),
                    Expanded(
                      // On the narrowest phone with the largest letters
                      // a long word gives way a little and stays whole.
                      child: LayoutBuilder(
                        builder: (context, box) => Text(
                          point,
                          style: style,
                          textScaler: wholeWordScaler(
                            context,
                            point,
                            style,
                            box.maxWidth,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}
