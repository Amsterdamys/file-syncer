import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';

import 'design.dart';
import 'sheets.dart';
import 'symbols.dart';

// ---------------------------------------------------------------- phone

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

/// A small explanation under a group of settings, as the design's
/// `.aux-section>p`.
class Note extends StatelessWidget {
  const Note(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(1, 9, 1, 0),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 14,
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
    return DecoratedBox(
      decoration: Tide.shadowOf(Tide.cardRadius),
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

/// A setting that opens something, as the design's `.aux-row`
/// (`settings.css:9-11`): its name in small letters with what it holds
/// under it, or, holding nothing, its name alone; and a sign at the end.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.label,
    this.value,
    required this.symbol,
    required this.onTap,
    this.live = false,
    this.valueIsName = false,
  });

  final String label;
  final String? value;
  final Symbol symbol;
  final VoidCallback? onTap;

  /// A change of what it says is announced: it tells of something just
  /// done.
  final bool live;

  /// [value] is a name that the user gave or chose (a device's, a folder):
  /// it may have no space at all and break anywhere, so its words do not
  /// send the sign under the words ([_WordsAndEnd]).
  final bool valueIsName;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final value = this.value;
    final labelStyle = value == null
        ? TextStyle(fontSize: 15, color: p.ink)
        : TextStyle(fontSize: 12, color: p.muted);
    final valueStyle = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.3,
      color: p.ink,
    );
    return Semantics(
      button: true,
      liveRegion: live,
      label: value == null ? label : '$label, $value',
      child: InkWell(
        onTap: onTap,
        child: ExcludeSemantics(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 51),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: _WordsAndEnd(
                texts: [
                  (label, labelStyle),
                  if (value != null && !valueIsName) (value, valueStyle),
                ],
                words: value == null
                    ? Text(label, style: labelStyle)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(label, style: labelStyle),
                          const SizedBox(height: 2),
                          Text(value, style: valueStyle),
                        ],
                      ),
                endWidth: 16,
                end: SymbolIcon(symbol, size: 16, color: p.accent),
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
    final style = TextStyle(fontSize: 15, height: 1.42, color: p.ink);
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        child: ExcludeSemantics(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 51),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              // `.aux-row` with an `.aux-radio` at its end: 18 round, a
              // thin ring, or the accent with a check on it.
              child: _WordsAndEnd(
                texts: [(label, style)],
                words: Text(label, style: style),
                endWidth: 18,
                end: Container(
                  width: 18,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? p.accent : null,
                    border: Border.all(color: selected ? p.accent : p.muted),
                  ),
                  child: selected
                      ? SymbolIcon(Symbol.check, size: 13, color: p.onAccent)
                      : null,
                ),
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
  const _Toggle({
    required this.on,
    required this.size,
    required this.knob,
    this.outlined = false,
  });

  final bool on;
  final Size size;
  final double knob;

  /// The computer's switch (`.dp-toggle i`): off it is the surface with a
  /// muted line and a muted knob, on the accent with the accent's own
  /// knob; the phone's is solid.
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: size.width,
      height: size.height,
      // The line of an outlined one is inside its size, with 2 of room.
      padding: EdgeInsets.all(outlined ? 2 : (size.height - knob) / 2),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: outlined
            ? (on ? p.accent : p.surface)
            : (on ? p.accent : p.muted),
        borderRadius: BorderRadius.circular(size.height),
        border: outlined ? Border.all(color: on ? p.accent : p.muted) : null,
      ),
      child: Container(
        width: knob,
        height: knob,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: outlined
              ? (on ? p.onAccent : p.muted)
              : Palette.mobileLight.surface,
        ),
      ),
    );
  }
}

/// A setting that is on or off: a row of a [SettingsGroup], its switch at
/// the end, as the design's `.aux-row` with an `.aux-switch`.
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
    final style = TextStyle(fontSize: 15, height: 1.42, color: p.ink);
    return Semantics(
      toggled: value,
      label: label,
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: ExcludeSemantics(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 51),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: _WordsAndEnd(
                texts: [(label, style)],
                words: Text(label, style: style),
                endWidth: 38,
                end: _Toggle(on: value, size: const Size(38, 22), knob: 16),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The words of a phone's row with what stands at its end (a sign, a
/// switch): beside each other while each word of [texts] fits beside
/// [end], which is [endWidth] wide. Else, as with very large text on a
/// small phone, [end] goes under the words, at the row's end, and no word
/// is cut in two.
class _WordsAndEnd extends StatelessWidget {
  const _WordsAndEnd({
    required this.texts,
    required this.words,
    required this.endWidth,
    required this.end,
  });

  /// What [words] says, each in its style.
  final List<(String, TextStyle)> texts;
  final Widget words;
  final double endWidth;
  final Widget end;

  static const double _gap = 12;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final room = box.maxWidth - _gap - endWidth;
      if (texts.every((text) => wordsFit(context, text.$1, text.$2, room))) {
        return Row(
          children: [
            Expanded(child: words),
            const SizedBox(width: _gap),
            end,
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          words,
          const SizedBox(height: 8),
          Align(alignment: AlignmentDirectional.centerEnd, child: end),
        ],
      );
    },
  );
}

// ------------------------------------------------------------- computer

/// A line under a card of a computer's settings that says what was just
/// done or found (`.dp-feedback`): in [color], after [sign] when there is
/// one. Announced when it appears or changes.
class DeskFeedback extends StatelessWidget {
  const DeskFeedback(this.words, {super.key, required this.color, this.sign});

  final String words;
  final Color color;
  final Symbol? sign;

  @override
  Widget build(BuildContext context) {
    final sign = this.sign;
    return Semantics(
      liveRegion: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (sign != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: SymbolIcon(sign, size: 17, color: color),
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(
              words,
              style: TextStyle(fontSize: 14, height: 1.45, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// A group of settings in a computer's window: one card with its rows
/// inside, lines between them. A [title] stands above the card
/// (`.dp-page h3`); the first card of a section has none, because the
/// section's own heading names it.
class DeskGroup extends StatelessWidget {
  const DeskGroup({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    // The design measures the window's whole width: 19 of room on the
    // card's sides from 760, 16 under it (`.dp-card`).
    final inset = MediaQuery.sizeOf(context).width >= 760 ? 19.0 : 16.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title case final title?)
          // 21 above the heading and 10 under it.
          Padding(
            padding: const EdgeInsets.only(top: 21, bottom: 10),
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  height: 1.45,
                  color: p.ink,
                ),
              ),
            ),
          ),
        Container(
          padding: EdgeInsets.symmetric(horizontal: inset),
          decoration: Tide.card(p),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (i, child) in children.indexed) ...[
                if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
                child,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// How a row of a computer's settings names what it holds: 14, weight 600
/// (the design's 560).
TextStyle deskLabel(Palette p) => TextStyle(
  fontSize: 14,
  fontWeight: FontWeight.w600,
  height: 1.45,
  color: p.ink,
);

/// Whether the rows of a computer's settings stack their control under
/// their name: the window is 435 wide or less.
bool deskRowsStack(BuildContext context) =>
    MediaQuery.sizeOf(context).width <= 435;

/// One row of a [DeskGroup]: what it is on the left, what it holds on the
/// right, at least 57 high (`.dp-row`).
class DeskRow extends StatelessWidget {
  const DeskRow({
    super.key,
    required this.label,
    required this.child,
    this.fill = false,
    this.share,
  });

  final String label;
  final Widget child;

  /// Whether, in a narrow window where the control goes under the name,
  /// it is as wide as the row (a select, a field) and not as wide as its
  /// own words.
  final bool fill;

  /// The most of the row the control may take beside its name, when it
  /// is to have its own share (a select: 58 %). Without one, the two
  /// share the row as their words need.
  final double? share;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final words = Text(label, style: deskLabel(p));
    // In a narrow window (435 or less, measured on the window as the
    // design does) the control goes under its name, as wide as the row.
    final stacked = deskRowsStack(context);
    final value = DefaultTextStyle.merge(
      style: TextStyle(fontSize: 14, color: p.ink),
      textAlign: stacked ? TextAlign.left : TextAlign.right,
      child: child,
    );
    if (stacked) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: fill
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.start,
          children: [words, const SizedBox(height: 5), value],
        ),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 57),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: LayoutBuilder(
          builder: (context, box) => Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: words),
              const SizedBox(width: 12),
              if (share case final share?)
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * share),
                  child: value,
                )
              else
                Flexible(child: value),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row of a [DeskGroup] that shows a thing under its small name, with the
/// button that changes it at the end (`.dp-info-row`): at least 73 high.
class DeskInfoRow extends StatelessWidget {
  const DeskInfoRow({
    super.key,
    this.label,
    required this.value,
    required this.action,
  });

  final String? label;
  final String value;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 73),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: LayoutBuilder(
          // The button keeps its own width up to half the row; the words
          // take the rest and go on in the next line.
          builder: (context, box) => Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 3,
                  children: [
                    if (label case final label?)
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          height: 1.45,
                          color: p.muted,
                        ),
                      ),
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.17,
                        height: 1.45,
                        color: p.ink,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth * 0.5),
                child: action,
              ),
            ],
          ),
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
        share: 0.58,
        child: _Hot(
          // The box's own line darkens under the pointer; the keyboard's ring
          // stands 2 off it (`:focus-visible`, desktop.css:38), its corners
          // following the box's 6.
          builder: (context, hovered, focused) => HotFrame(
            hovered: false,
            focused: focused,
            radius: 6,
            child: _menu(p, deskRowsStack(context), hovered),
          ),
        ),
      ),
    );
  }

  Widget _menu(Palette p, bool stacked, bool hovered) => PopupMenuButton<T>(
    // The row says what this is; a hint repeating it would only cover
    // the choice.
    tooltip: '',
    initialValue: value,
    onSelected: onChanged,
    position: PopupMenuPosition.under,
    color: p.surface,
    elevation: 6,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Tide.smallRadius),
      side: BorderSide(color: p.line),
    ),
    itemBuilder: (context) => [
      for (final MapEntry(:key, value: words) in options.entries)
        PopupMenuItem<T>(
          value: key,
          height: 32,
          child: Text(words, style: TextStyle(fontSize: 14, color: p.ink)),
        ),
    ],
    // `.dp-row select`: a framed box, 32 high at least, 4 round it.
    child: Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: hovered ? p.muted : p.line),
      ),
      child: Row(
        mainAxisSize: stacked ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Flexible(
            fit: stacked ? FlexFit.tight : FlexFit.loose,
            child: Text(
              options[value] ?? '',
              textAlign: TextAlign.left,
              style: TextStyle(fontSize: 14, height: 1.3, color: p.ink),
            ),
          ),
          const SizedBox(width: 6),
          SymbolIcon(Symbol.chevronDown, size: 12, color: p.ink),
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
              constraints: const BoxConstraints(minHeight: 57),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Expanded(child: Text(label, style: deskLabel(p))),
                    const SizedBox(width: 12),
                    HotFrame(
                      hovered: false,
                      focused: focused,
                      radius: 21,
                      gap: 3,
                      child: _Toggle(
                        on: value,
                        size: const Size(34, 21),
                        knob: 15,
                        outlined: true,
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

// ------------------------------------------------- the six digits

/// The six digits that a new device types, as the design shows a code:
/// two groups of three in the accent, on the tint, in figures of one
/// width, and read out as one. On a phone `.aux-code` (`settings.css:20-21`),
/// 32 high; on a computer `.dp-pair-code` (`preferences.css:60`), 6 % of
/// the window's width between 26 and 39.
class CodeTicket extends StatelessWidget {
  const CodeTicket(this.code, {super.key});

  /// Six digits, unspaced.
  final String code;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final spaced = spacedCode(code);
    final size = phone
        ? 32.0
        : (MediaQuery.sizeOf(context).width * 0.06).clamp(26.0, 39.0);
    return Semantics(
      container: true,
      label: spaced,
      child: ExcludeSemantics(
        child: Container(
          padding: phone
              ? const EdgeInsets.symmetric(horizontal: 18, vertical: 25)
              : const EdgeInsets.all(12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: p.tint,
            borderRadius: BorderRadius.circular(Tide.buttonRadius),
          ),
          // Never in two lines: smaller where it does not fit.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              spaced,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: size,
                fontWeight: FontWeight.w600,
                letterSpacing: size * 0.12,
                fontFeatures: const [FontFeature.tabularFigures()],
                height: 1.2,
                color: p.accent,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
