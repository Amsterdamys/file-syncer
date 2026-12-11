import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';

import 'design.dart';
import 'parts.dart';
import 'sheets.dart';
import 'symbols.dart';

// ---------------------------------------------------------------- phone

/// A heading above a group of settings on the phone.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.first = false});

  final String text;

  /// The first heading of a page has no gap above it.
  final bool first;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: first ? 0 : 22, bottom: 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.55,
          height: 1.3,
          color: Palette.of(context).ink,
        ),
      ),
    ),
  );
}

/// A small explanation under a setting.
class Note extends StatelessWidget {
  const Note(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(1, 8, 1, 0),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12,
        height: 1.5,
        color: color ?? Palette.of(context).muted,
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
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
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
    );
  }
}

/// A setting that opens something: its name in small letters, what it
/// holds under it, and a sign at the end. A [code] is set in even digits.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.label,
    required this.value,
    required this.symbol,
    required this.onTap,
    this.code = false,
  });

  final String label;
  final String value;
  final Symbol symbol;
  final VoidCallback? onTap;
  final bool code;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      button: true,
      label: '$label, $value',
      child: InkWell(
        onTap: onTap,
        child: ExcludeSemantics(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          value,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            letterSpacing: code ? 1.44 : -0.3,
                            fontFeatures: code
                                ? const [FontFeature.tabularFigures()]
                                : null,
                            color: p.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  SymbolIcon(symbol, size: 17, color: p.ink),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One of several choices of which exactly one is [selected].
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: ExcludeSemantics(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 19,
                    height: 19,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected ? p.accent : p.muted,
                        width: 1.5,
                      ),
                    ),
                    child: selected
                        ? DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: p.accent,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.42,
                        color: p.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The knob that is on the right when [on].
class _Toggle extends StatelessWidget {
  const _Toggle({required this.on, required this.size, required this.knob});

  final bool on;
  final Size size;
  final double knob;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: size.width,
      height: size.height,
      padding: EdgeInsets.all((size.height - knob) / 2),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: on ? p.accent : p.muted,
        borderRadius: BorderRadius.circular(size.height),
      ),
      child: Container(
        width: knob,
        height: knob,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Palette.mobileLight.surface,
        ),
      ),
    );
  }
}

/// A setting that is on or off, in a frame of its own.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      toggled: value,
      label: label,
      child: Material(
        color: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: p.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onChanged == null ? null : () => onChanged!(!value),
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.42,
                          color: p.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    _Toggle(on: value, size: const Size(39, 24), knob: 18),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- computer

/// A group of settings in a computer's window: its name in small capitals,
/// then its rows in one frame with lines between them.
class DeskGroup extends StatelessWidget {
  const DeskGroup({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final line = Color.alphaBlend(p.line.withValues(alpha: 0.73), p.surface);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 1, bottom: 7),
          child: Semantics(header: true, child: Kicker(title)),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 13),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: p.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (i, child) in children.indexed) ...[
                if (i > 0) Divider(height: 1, thickness: 1, color: line),
                child,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// How a row of a computer's settings names what it holds.
TextStyle deskLabel(Palette p) =>
    TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: p.ink);

/// Whether the rows of a computer's settings stack their control under
/// their name: the window is 435 wide or less.
bool deskRowsStack(BuildContext context) =>
    MediaQuery.sizeOf(context).width <= 435;

/// One row of a [DeskGroup]: what it is on the left, what it holds on the
/// right.
class DeskRow extends StatelessWidget {
  const DeskRow({
    super.key,
    required this.label,
    required this.child,
    this.sentence = false,
    this.fill = false,
  });

  final String label;
  final Widget child;

  /// Whether, in a narrow window where the control goes under the name,
  /// it is as wide as the row (a select, a field) and not as wide as its
  /// own words.
  final bool fill;

  /// Whether the label is a whole sentence beside something small: it
  /// then takes all the room the [child] leaves, instead of sharing the
  /// row evenly.
  final bool sentence;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final words = Text(label, style: deskLabel(p));
    // In a narrow window (435 or less, measured on the window as the
    // design does) the control goes under its name, as wide as the row.
    final stacked = deskRowsStack(context);
    final value = DefaultTextStyle.merge(
      style: TextStyle(fontSize: 12.5, color: p.ink),
      textAlign: stacked ? TextAlign.left : TextAlign.right,
      child: child,
    );
    if (stacked) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: fill
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.start,
          children: [words, const SizedBox(height: 5), value],
        ),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 39),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        // The two share the row as their words need: neither is given a
        // half it does not fill, so what the row holds ends at its edge.
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            if (sentence) Expanded(child: words) else Flexible(child: words),
            const SizedBox(width: 12),
            if (sentence) value else Flexible(child: value),
          ],
        ),
      ),
    );
  }
}

/// Tells its [builder] whether the pointer is over it and whether the
/// keyboard's focus is inside it. A click or a touch does not count as the
/// keyboard: its mark is for someone who moves with Tab.
class _Hot extends StatefulWidget {
  const _Hot({required this.builder});

  final Widget Function(BuildContext context, bool hovered, bool focused)
  builder;

  @override
  State<_Hot> createState() => _HotState();
}

class _HotState extends State<_Hot> {
  bool _hovered = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_modeChanged);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_modeChanged);
    super.dispose();
  }

  void _modeChanged(FocusHighlightMode _) {
    if (mounted && _focused) setState(() {});
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (has) => setState(() => _focused = has),
      child: widget.builder(
        context,
        _hovered,
        _focused &&
            FocusManager.instance.highlightMode ==
                FocusHighlightMode.traditional,
      ),
    ),
  );
}

/// Draws what the pointer and the keyboard do to a control on a computer,
/// without moving anything: a thin frame while [hovered], the accent's ring
/// a little outside it while [focused].
class HotFrame extends StatelessWidget {
  const HotFrame({
    super.key,
    required this.hovered,
    required this.focused,
    required this.radius,
    this.gap = 2,
    required this.child,
  });

  final bool hovered;
  final bool focused;
  final double radius;

  /// How far outside the control the ring of the focus stands.
  final double gap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return CustomPaint(
      foregroundPainter: _HotPainter(
        frame: hovered ? p.line : null,
        ring: focused ? p.accent : null,
        radius: radius,
        gap: gap,
      ),
      child: child,
    );
  }
}

class _HotPainter extends CustomPainter {
  const _HotPainter({
    required this.frame,
    required this.ring,
    required this.radius,
    required this.gap,
  });

  final Color? frame;
  final Color? ring;
  final double radius;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    if (frame case final color?) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(box.deflate(0.5), Radius.circular(radius)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = color,
      );
    }
    if (ring case final color?) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          box.inflate(gap + 1),
          Radius.circular(radius + gap + 1),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_HotPainter old) =>
      old.frame != frame ||
      old.ring != ring ||
      old.radius != radius ||
      old.gap != gap;
}

/// A row that holds one of a few [options]; a click offers them all.
class DeskSelect<T> extends StatelessWidget {
  const DeskSelect({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final T value;

  /// Each choice with the words it is shown by.
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    // Read as one thing: what it is for, and what is chosen.
    return MergeSemantics(
      child: DeskRow(
        label: label,
        fill: true,
        child: _Hot(
          builder: (context, hovered, focused) => HotFrame(
            hovered: hovered,
            focused: focused,
            radius: 4,
            child: _menu(p, deskRowsStack(context)),
          ),
        ),
      ),
    );
  }

  Widget _menu(Palette p, bool stacked) => PopupMenuButton<T>(
    // The row says what this is; a hint repeating it would only cover
    // the choice.
    tooltip: '',
    initialValue: value,
    onSelected: onChanged,
    position: PopupMenuPosition.under,
    color: p.surface,
    elevation: 6,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: BorderSide(color: p.line),
    ),
    itemBuilder: (context) => [
      for (final MapEntry(:key, value: words) in options.entries)
        PopupMenuItem<T>(
          value: key,
          height: 32,
          child: Text(words, style: TextStyle(fontSize: 12.5, color: p.ink)),
        ),
    ],
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
      child: Row(
        mainAxisSize: stacked ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Flexible(
            fit: stacked ? FlexFit.tight : FlexFit.loose,
            child: Text(
              options[value] ?? '',
              textAlign: stacked ? TextAlign.left : TextAlign.right,
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
          ),
          const SizedBox(width: 6),
          SymbolIcon(Symbol.chevronDown, size: 12, color: p.muted),
        ],
      ),
    ),
  );
}

/// A row that is on or off.
class DeskSwitch extends StatelessWidget {
  const DeskSwitch({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      toggled: value,
      label: label,
      child: _Hot(
        builder: (context, _, focused) => InkWell(
          onTap: () => onChanged(!value),
          hoverColor: Colors.transparent,
          focusColor: Colors.transparent,
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 39),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: Text(label, style: deskLabel(p))),
                    const SizedBox(width: 12),
                    HotFrame(
                      hovered: false,
                      focused: focused,
                      radius: 17,
                      gap: 3,
                      child: _Toggle(
                        on: value,
                        size: const Size(30, 17),
                        knob: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------- the first screens

/// The code in big digits, as shown once after it was made: two halves on
/// a dark ticket on the phone, in a plain frame on a computer.
class CodeTicket extends StatelessWidget {
  const CodeTicket(this.code, {super.key});

  /// Six digits, unspaced.
  final String code;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final spaced = spacedCode(code);
    final Widget ticket;
    if (!Device.phoneOf(context)) {
      ticket = Container(
        padding: const EdgeInsets.all(13),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.line),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            spaced,
            style: TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.w600,
              fontFamily: 'Menlo',
              fontFamilyFallback: kFixedWidthFallback,
              letterSpacing: 3,
              height: 1.1,
              color: p.ink,
            ),
          ),
        ),
      );
    } else {
      final short = isShort(context);
      ticket = LayoutBuilder(
        builder: (context, box) {
          final size = short
              ? 35.0
              : ((box.maxWidth + 44) * 0.125).clamp(39.0, 57.0);
          final style = TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w600,
            letterSpacing: size * 0.035,
            fontFeatures: const [FontFeature.tabularFigures()],
            height: 1.2,
            color: const Color(0xFFFFB385),
          );
          final half = code.length ~/ 2;
          return ClipPath(
            clipper: const _Notched(),
            child: Container(
              color: p.night,
              padding: EdgeInsets.symmetric(
                vertical: short ? 14 : 30,
                horizontal: 10,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(code.substring(0, half), style: style),
                    SizedBox(width: size * 0.9),
                    Text(code.substring(half), style: style),
                  ],
                ),
              ),
            ),
          );
        },
      );
    }
    return Semantics(
      container: true,
      label: spaced,
      child: ExcludeSemantics(child: ticket),
    );
  }
}

/// A rounded box with a bite out of the middle of each side, like a ticket.
class _Notched extends CustomClipper<Path> {
  const _Notched();

  @override
  Path getClip(Size size) {
    final box = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(16)),
      );
    final bites = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(-1.5, size.height / 2), radius: 8.5),
      )
      ..addOval(
        Rect.fromCircle(
          center: Offset(size.width + 1.5, size.height / 2),
          radius: 8.5,
        ),
      );
    return Path.combine(PathOperation.difference, box, bites);
  }

  @override
  bool shouldReclip(_Notched oldClipper) => false;
}

/// The drawing above the phone's first screens: one thing going to
/// another, on the dark panel.
class Schematic extends StatelessWidget {
  const Schematic({super.key, required this.lead, required this.end});

  final Symbol lead;
  final Symbol end;

  Widget _glyph(Symbol symbol, Color back, double turn, double size) =>
      Transform.rotate(
        angle: turn * math.pi / 180,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: back,
            borderRadius: BorderRadius.circular(17),
            boxShadow: const [
              BoxShadow(color: Color(0xFF101C2C), offset: Offset(4, 5)),
            ],
          ),
          child: SymbolIcon(
            symbol,
            size: size * 0.52,
            color: const Color(0xFF1A2C40),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final short = isShort(context);
    final glyph = short ? 47.0 : 65.0;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: CustomPaint(
          painter: const _Rings(),
          child: Container(
            constraints: BoxConstraints(minHeight: short ? 74 : 165),
            color: p.night.withValues(alpha: 0),
            alignment: Alignment.center,
            padding: EdgeInsets.symmetric(
              vertical: short ? 8 : 28,
              horizontal: 10,
            ),
            // Smaller where there is not the width for it.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _glyph(lead, const Color(0xFFFFF2DA), -7, glyph),
                  const SizedBox(width: 9),
                  for (var i = 0; i < 3; i++)
                    Container(
                      width: 4,
                      height: 4,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFFFFBD8E),
                      ),
                    ),
                  const SizedBox(width: 9),
                  _glyph(end, p.orange, 7, glyph),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The dark ground of [Schematic], with rings around its middle.
class _Rings extends CustomPainter {
  const _Rings();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width * 0.83 / 2;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF19283B),
    );
    for (final (extra, color) in const [
      (45.0, Color(0xFF1A2B41)),
      (25.0, Color(0xFF304157)),
      (24.0, Color(0xFF1C2D43)),
      (0.0, Color(0xFF19283B)),
    ]) {
      canvas.drawCircle(center, radius + extra, Paint()..color = color);
    }
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xFF38455A),
    );
  }

  @override
  bool shouldRepaint(_Rings oldDelegate) => false;
}

/// The drawing above a computer's first screen: a computer and a phone,
/// joined by a dashed line.
class PairArt extends StatelessWidget {
  const PairArt({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget box(Symbol symbol, double size, Color color) => Container(
      width: 66,
      height: 66,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFF738397)),
      ),
      child: SymbolIcon(symbol, size: size, color: color),
    );
    return ExcludeSemantics(
      child: Container(
        height: 134,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: p.night,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            box(Symbol.laptop, 40, p.onNight),
            for (var i = 0; i < 4; i++)
              Container(
                width: 7,
                height: 2,
                margin: EdgeInsets.only(
                  left: i == 0 ? 4 : 2,
                  right: i == 3 ? 4 : 2,
                ),
                color: p.orange,
              ),
            box(Symbol.phone, 30, p.orange),
          ],
        ),
      ),
    );
  }
}
