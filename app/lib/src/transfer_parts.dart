import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design.dart';
import 'parts.dart';
import 'sheets.dart';
import 'symbols.dart';

// The pieces of the pages that take over the whole screen: the review of
// the files, the writing of a text, and the iPhone's questions about
// where the files are. The sizes come from the design's own style sheets
// (`designs/mobile/transfers.css`, `send.css`, `designs/desktop/desktop.css`):
// every breakpoint there measures the page's container, which is the
// whole screen on a phone and the whole window on a computer.

/// How wide the design's `.tx-screen` is: the whole screen, and on a
/// computer at most 1100.
double _screenWidth(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  return Device.phoneOf(context) ? width : math.min(width, 1100);
}

/// The page that lists, sends or receives: a title with what it comes
/// to, sections that scroll, and a foot with the buttons.
///
/// Up to 350 wide it is padded tightly, from 600 wide the body is at most
/// 740 wide on a phone and 880 on a computer, in the middle, and the
/// buttons stand at the right, each at least 130 wide.
class TransferScaffold extends StatelessWidget {
  const TransferScaffold({
    super.key,
    required this.title,
    this.meta,
    required this.body,
    required this.actions,
    this.note,
    this.top,
  });

  final String title;

  /// What stands under the title: how much is in it.
  final String? meta;

  /// The sections, one after the other, 21 apart.
  final List<Widget> body;

  /// The buttons, in a row: the first is the left-most.
  final List<Widget> actions;

  /// A line over the buttons.
  final String? note;

  /// Stands above the title.
  final Widget? top;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final w = _screenWidth(context);
    final narrow = w <= 350;
    final wide = w >= 600;
    final EdgeInsets pad = narrow
        ? const EdgeInsets.fromLTRB(13, 20, 13, 16)
        : wide
        ? const EdgeInsets.fromLTRB(36, 30, 36, 30)
        : const EdgeInsets.fromLTRB(20, 26, 20, 20);
    final side = narrow
        ? 13.0
        : !wide
        ? 20.0
        : (!phone && w >= 640
              ? math.max(32.0, (w - 808) / 2)
              : math.max(36.0, (w - 664) / 2));
    final foot = Container(
      padding: narrow
          ? const EdgeInsets.fromLTRB(13, 10, 13, 10)
          : EdgeInsets.fromLTRB(side, 13, side, 16),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (note case final note?)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Text(
                note,
                textAlign: wide ? TextAlign.end : TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.45, color: p.muted),
              ),
            ),
          if (wide)
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 9,
              runSpacing: 9,
              children: [
                for (final action in actions)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 130),
                    child: IntrinsicWidth(child: action),
                  ),
              ],
            )
          else
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, action) in actions.indexed) ...[
                    if (i > 0) const SizedBox(width: 9),
                    Expanded(child: action),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
    return Scaffold(
      backgroundColor: p.paper,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: phone ? double.infinity : 1100,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: wide
                              ? (phone ? 740 : 880)
                              : double.infinity,
                        ),
                        child: Padding(
                          padding: pad,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ?top,
                              Semantics(
                                header: true,
                                child: Text(
                                  title,
                                  textScaler: headingScaler(context),
                                  style: _titleStyle(
                                    p,
                                    (w * 0.078).clamp(27.0, 35.0),
                                  ),
                                ),
                              ),
                              if (meta case final meta?)
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text(
                                    meta,
                                    style: TextStyle(
                                      fontSize: 14,
                                      height: 1.4,
                                      color: p.muted,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 23),
                              for (final (i, section) in body.indexed) ...[
                                if (i > 0) const SizedBox(height: 21),
                                section,
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                foot,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

TextStyle _titleStyle(Palette p, double size, {double spacing = 0.05}) =>
    TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w700,
      letterSpacing: -spacing * size,
      height: 1.1,
      color: p.ink,
    );

/// A heading of a section of a page, with something small at its end:
/// "Files" and "3 files".
class SectionHead extends StatelessWidget {
  const SectionHead(this.title, {super.key, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                  color: p.ink,
                ),
              ),
            ),
          ),
          if (trailing case final trailing?) ...[
            const SizedBox(width: 10),
            Text(
              trailing,
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                fontWeight: FontWeight.w500,
                color: p.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// What kind of file a name says it is.
enum FileKind { image, video, other }

const _images = {
  'jpg',
  'jpeg',
  'png',
  'heic',
  'heif',
  'gif',
  'webp',
  'bmp',
  'tif',
  'tiff',
};
const _videos = {'mp4', 'mov', 'm4v', 'avi', 'mkv', 'webm', '3gp'};

/// The kind of the file named [name], by its ending, whatever its case.
FileKind fileKind(String name) {
  final dot = name.lastIndexOf('.');
  if (dot < 0) return FileKind.other;
  final ending = name.substring(dot + 1).toLowerCase();
  if (_images.contains(ending)) return FileKind.image;
  if (_videos.contains(ending)) return FileKind.video;
  return FileKind.other;
}

/// The small square before a file's name: green with a picture for an
/// image, the accent with a film for a video, grey with a page for the
/// rest. Without a [size] it is 33 wide and 38 high, as the review draws
/// it.
class FileTile extends StatelessWidget {
  const FileTile(this.name, {super.key, this.size});

  final String name;

  /// Both sides, when the tile must be a square.
  final double? size;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (Color back, Color front, Symbol symbol) = switch (fileKind(name)) {
      FileKind.image => (p.goodSoft, p.good, Symbol.image),
      FileKind.video => (p.tint, p.accent, Symbol.film),
      FileKind.other => (p.soft, p.muted, Symbol.file),
    };
    return Container(
      width: size ?? 33,
      height: size ?? 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: back,
        borderRadius: BorderRadius.circular(8),
      ),
      child: ExcludeSemantics(
        child: SymbolIcon(symbol, size: 21, color: front),
      ),
    );
  }
}

/// A device's name in a frame, with the app's mark before it. With
/// [small] the lighter chip that stands after "To" in the composer.
class NameChip extends StatelessWidget {
  const NameChip(this.name, {super.key, this.small = false});

  final String name;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: small ? p.soft : p.surface,
        border: Border.all(color: p.line),
        borderRadius: BorderRadius.circular(small ? 7 : 9),
      ),
      child: Padding(
        padding: small
            ? const EdgeInsets.symmetric(horizontal: 7, vertical: 4)
            : const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BrandMark(size: small ? 15 : 18, color: small ? p.ink : p.muted),
            SizedBox(width: small ? 5 : 7),
            Flexible(
              child: Text(
                name,
                style: TextStyle(
                  fontSize: small ? 13 : 14,
                  height: 1.3,
                  fontWeight: small ? FontWeight.w500 : FontWeight.w600,
                  color: p.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A button of the transfer pages: 48 high, rounded 10, the same on a
/// phone and on a computer. [AppButtonKind.primary] is the one thing to do,
/// [AppButtonKind.stop] stops what is under way; anything else is a plain
/// framed button. Without [onPressed] it is off.
class TxButton extends StatelessWidget {
  const TxButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = AppButtonKind.base,
    this.symbol,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonKind kind;
  final Symbol? symbol;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (Color back, Color front, Color edge) = switch (kind) {
      AppButtonKind.primary => (p.accent, p.onAccent, p.accent),
      AppButtonKind.stop || AppButtonKind.stopLink => (
        Color.alphaBlend(p.danger.withValues(alpha: 0.04), p.surface),
        p.danger,
        Color.alphaBlend(p.danger.withValues(alpha: 0.42), p.line),
      ),
      _ => (p.surface, p.ink, p.line),
    };
    return Opacity(
      opacity: onPressed == null ? 0.5 : 1,
      child: TextButton(
        onPressed: onPressed,
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(front),
          backgroundColor: WidgetStatePropertyAll(back),
          overlayColor: WidgetStatePropertyAll(front.withValues(alpha: 0.08)),
          minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          side: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.focused) &&
                    FocusManager.instance.highlightMode ==
                        FocusHighlightMode.traditional
                ? BorderSide(color: p.accent, width: 2)
                : BorderSide(color: edge),
          ),
          textStyle: WidgetStatePropertyAll(
            (Theme.of(context).textTheme.labelLarge ?? const TextStyle())
                .copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.14,
                  height: 1.28,
                ),
          ),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (symbol case final symbol?) ...[
              SymbolIcon(symbol, size: 17, color: front),
              const SizedBox(width: 7),
            ],
            Flexible(child: Text(label, textAlign: TextAlign.center)),
          ],
        ),
      ),
    );
  }
}

/// The page of one step of a send, as the design's `.ms-page`: a link at
/// the top that leaves it, a big title, [body], and perhaps a [foot] with
/// the one button. The first questions of a send (where the files come
/// from, writing a text) are such pages.
class StepScaffold extends StatelessWidget {
  const StepScaffold({
    super.key,
    required this.cancelLabel,
    required this.onCancel,
    required this.title,
    required this.body,
    this.foot,
    this.escapeCancels = true,
    this.takesFocus = true,
  });

  /// Whether the page takes the focus itself when it opens. A page with a
  /// field that takes it must say no: Escape reaches the shortcut from the
  /// field all the same.
  final bool takesFocus;

  /// Whether Escape does what the link at the top does.
  final bool escapeCancels;

  final String cancelLabel;
  final VoidCallback onCancel;
  final String title;
  final List<Widget> body;

  /// The button under the page; on a phone it fills the width, on a
  /// computer it stands at the right.
  final Widget? foot;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final media = MediaQuery.of(context);
    final w = media.size.width;
    final ipad =
        phone &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        media.size.shortestSide >= 600 &&
        w >= 650;
    final gutter = ipad ? 34.0 : (w <= 345 ? 15.0 : 22.0);
    // The page is 740 wide on a tablet and 760 in a computer's window;
    // what is on it 740.
    final page = math.min(w, phone ? 740.0 : 760.0);
    final inner = math.min(page, 740.0);
    final cancel = TextButton(
      onPressed: onCancel,
      style: TextButton.styleFrom(
        foregroundColor: p.accent,
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      child: Text(cancelLabel),
    );
    final topRow = Center(
      child: Container(
        width: inner,
        constraints: BoxConstraints(minHeight: phone ? 52 : 50),
        padding: EdgeInsets.fromLTRB(gutter - 10, phone ? 0 : 10, gutter, 0),
        alignment: Alignment.centerLeft,
        child: cancel,
      ),
    );
    final bodyBox = Center(
      child: SizedBox(
        width: inner,
        child: Padding(
          padding: EdgeInsets.fromLTRB(gutter, phone ? 9 : 10, gutter, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  textScaler: headingScaler(context),
                  style: _titleStyle(
                    p,
                    (w * 0.075).clamp(28.0, 35.0),
                    spacing: 0.045,
                  ),
                ),
              ),
              ...body,
            ],
          ),
        ),
      ),
    );
    final footBox = foot == null
        ? null
        : Center(
            child: Container(
              width: inner,
              padding: phone
                  ? EdgeInsets.fromLTRB(gutter, 12, gutter, 12)
                  : const EdgeInsets.fromLTRB(22, 14, 22, 17),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: p.line)),
              ),
              // This page's button looks the same on a phone and on a
              // computer.
              child: Device(
                phone: true,
                child: phone || w < 640
                    ? foot!
                    : Align(
                        alignment: Alignment.centerRight,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 140),
                          child: IntrinsicWidth(child: foot!),
                        ),
                      ),
              ),
            ),
          );
    // Held sideways with the keyboard up there is no room to keep the link
    // and the button in place around the field: the whole page scrolls.
    final short = isShort(context);
    final scaffold = Scaffold(
      backgroundColor: p.paper,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: page),
            child: short
                ? SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [topRow, bodyBox, ?footBox],
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      topRow,
                      Expanded(child: SingleChildScrollView(child: bodyBox)),
                      ?footBox,
                    ],
                  ),
          ),
        ),
      ),
    );
    if (!escapeCancels) return scaffold;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): onCancel},
      child: Focus(autofocus: takesFocus, skipTraversal: true, child: scaffold),
    );
  }
}
