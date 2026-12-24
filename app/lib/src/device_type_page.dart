import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';

import 'controller.dart';
import 'design.dart';
import 'device_art.dart';
import 'sheets.dart';
import 'symbols.dart';

/// The types a device can be given, in the order they are offered.
const kDeviceTypes = [DeviceType.phone, DeviceType.tablet, DeviceType.pc];

/// **Settings → Setup → Device type** (the design's `deviceicon`): which
/// picture this device has on the user's other devices. Three tiles with
/// the pictures, a sentence with this device's name, and a card that
/// shows the device as the others will. A tile chosen is saved and told
/// to the other devices at once ([AppController.setDeviceType]); **Done**
/// ([onDone]) goes back to Setup.
///
/// It stands inside the settings, under their three sections.
class DeviceTypeSection extends StatelessWidget {
  const DeviceTypeSection({super.key, required this.app, required this.onDone});

  final AppController app;
  final VoidCallback onDone;

  static const double _gap = 10;
  static const double _padX = 8;

  static TextStyle _style(Color color) => TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
    height: 1.2,
    color: color,
  );

  /// The sentence, with the device's name set apart in heavier letters.
  static List<InlineSpan> _sentence(String text, String name, Color ink) {
    final at = name.isEmpty ? -1 : text.indexOf(name);
    if (at < 0) return [TextSpan(text: text)];
    return [
      TextSpan(text: text.substring(0, at)),
      TextSpan(
        text: name,
        style: TextStyle(fontWeight: FontWeight.w600, color: ink),
      ),
      TextSpan(text: text.substring(at + name.length)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = app.strings;
    final name = app.settings.name;
    final type = app.settings.deviceType;
    Widget tile(DeviceType one, {required bool beside}) => _TypeTile(
      key: ValueKey('type-${one.name}'),
      type: one,
      words: s.typeName(one),
      chosen: one == type,
      beside: beside,
      style: _style,
      onTap: () => app.setDeviceType(one),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            s.deviceType,
            textScaler: headingScaler(context),
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.9,
              height: 1.2,
              color: p.ink,
            ),
          ),
        ),
        const SizedBox(height: 9),
        Text.rich(
          TextSpan(children: _sentence(s.deviceTypeText(name), name, p.ink)),
          style: TextStyle(fontSize: 15, height: 1.45, color: p.muted),
        ),
        const SizedBox(height: 17),
        Semantics(
          container: true,
          label: s.deviceType,
          child: LayoutBuilder(
            builder: (context, box) {
              final room = (box.maxWidth - 2 * _gap) / 3 - 2 * _padX;
              final beside = kDeviceTypes.every(
                (one) =>
                    wordsFit(context, s.typeName(one), _style(p.ink), room),
              );
              if (!beside) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: _gap,
                  children: [
                    for (final one in kDeviceTypes) tile(one, beside: false),
                  ],
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: _gap,
                  children: [
                    for (final one in kDeviceTypes)
                      Expanded(child: tile(one, beside: true)),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 22),
        // As the other devices show it.
        CustomPaint(
          key: const ValueKey('type-preview'),
          painter: SoftPainter(
            fill: p.chosen,
            degrees: 40,
            radius: 22,
            border: p.line,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 17, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.onOtherDevices,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                    height: 1.3,
                    color: p.muted,
                  ),
                ),
                const SizedBox(height: 11),
                Semantics(
                  container: true,
                  label: '$name, ${s.typeName(type)}',
                  child: ExcludeSemantics(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(17),
                        border: Border.all(color: p.line),
                      ),
                      child: Row(
                        children: [
                          DeviceArt(type, width: 66),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.4,
                                    height: 1.25,
                                    color: p.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                // A long word ("Компьютер") at a large
                                // text size on a small phone: drawn
                                // smaller, never cut in two.
                                LayoutBuilder(
                                  builder: (context, box) {
                                    final style = TextStyle(
                                      fontSize: 14,
                                      height: 1.38,
                                      color: p.muted,
                                    );
                                    return Text(
                                      s.typeName(type),
                                      textScaler: wholeWordScaler(
                                        context,
                                        s.typeName(type),
                                        style,
                                        box.maxWidth,
                                      ),
                                      style: style,
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        AppButton(
          key: const ValueKey('type-done'),
          label: s.done,
          kind: AppButtonKind.primary,
          onPressed: onDone,
        ),
      ],
    );
  }
}

/// One of the three types: its picture over its word, or beside it where
/// three in a row would cut a word. The chosen one has the violet rim and
/// the tick in its corner.
class _TypeTile extends StatefulWidget {
  const _TypeTile({
    super.key,
    required this.type,
    required this.words,
    required this.chosen,
    required this.beside,
    required this.style,
    required this.onTap,
  });

  final DeviceType type;
  final String words;
  final bool chosen;
  final bool beside;
  final TextStyle Function(Color color) style;
  final VoidCallback onTap;

  @override
  State<_TypeTile> createState() => _TypeTileState();
}

class _TypeTileState extends State<_TypeTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final chosen = widget.chosen;
    final ring =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final picture = DeviceArt(widget.type, width: widget.beside ? 78 : 54);
    // One under the other at a large text size on a small phone, a long
    // word ("Компьютер") may still be wider than its room beside the
    // picture: it is drawn smaller then, never cut in two.
    final wordStyle = widget.style(chosen ? p.glyph : p.ink);
    // (Side by side the tiles are measured for their height, and every
    // word is known to fit: `DeviceTypeSection`.)
    final Widget words = widget.beside
        ? Text(widget.words, textAlign: TextAlign.center, style: wordStyle)
        : LayoutBuilder(
            builder: (context, box) => Text(
              widget.words,
              textScaler: wholeWordScaler(
                context,
                widget.words,
                wordStyle,
                box.maxWidth,
              ),
              style: wordStyle,
            ),
          );
    final tick = Container(
      key: const ValueKey('type-tick'),
      width: 17,
      height: 17,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: p.selection, shape: BoxShape.circle),
      child: SymbolIcon(Symbol.check, size: 12, color: p.onAccent),
    );
    return Semantics(
      button: true,
      selected: chosen,
      inMutuallyExclusiveGroup: true,
      label: widget.words,
      child: CustomPaint(
        painter: SoftPainter(
          fill: chosen ? p.chosen : [p.surface, p.surface],
          degrees: 40,
          radius: Tide.deviceRadius,
          border: ring ? p.ink : (chosen ? p.selection : p.line),
          borderWidth: ring ? 2.5 : (chosen ? 2 : 1),
        ),
        child: Material(
          type: MaterialType.transparency,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Tide.deviceRadius),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onFocusChange: (focused) => setState(() => _focused = focused),
            child: ExcludeSemantics(
              child: Stack(
                children: [
                  Container(
                    constraints: BoxConstraints(
                      minHeight: widget.beside ? 118 : 60,
                    ),
                    padding: EdgeInsets.symmetric(
                      horizontal: widget.beside ? DeviceTypeSection._padX : 16,
                      vertical: 14,
                    ),
                    child: widget.beside
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Center(child: picture),
                              const SizedBox(height: 9),
                              words,
                            ],
                          )
                        : Row(
                            children: [
                              picture,
                              const SizedBox(width: 12),
                              Expanded(child: words),
                              // The tick's room.
                              const SizedBox(width: 22),
                            ],
                          ),
                  ),
                  if (chosen)
                    PositionedDirectional(top: 8, end: 8, child: tick),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
