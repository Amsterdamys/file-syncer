import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'controller.dart';
import 'design.dart';
import 'file_names.dart';
import 'l10n.dart';
import 'parts.dart';
import 'phone_shell.dart';
import 'send_controller.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'transfer.dart';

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

/// [path], the folder files are saved to, as this device's user knows it:
/// on an iPhone or iPad as the Files app shows it, on another phone as
/// its file manager does, on a computer shortened by its [home] folder.
String folderShown(
  BuildContext context,
  AppController app,
  String path, {
  String home = '',
}) {
  if (Device.phoneOf(context)) {
    return app.apple != null ? app.strings.filesFolder : phoneFolderShown(path);
  }
  return home.isEmpty ? path : shortFolder(path, home, windows: app.windows);
}

/// The buttons of the foot of a page under 600 wide: side by side, each
/// as wide and as high as the others. Where a word of one of them would
/// not fit its share ("Остановить отправку" at twice the text size), one
/// under the other, each the whole width: a word is never cut over two
/// lines.
class _FootButtons extends MultiChildRenderObjectWidget {
  const _FootButtons({required super.children});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFootButtons();
}

class _FootParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderFootButtons extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FootParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FootParentData> {
  static const _gap = 9.0;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FootParentData) {
      child.parentData = _FootParentData();
    }
  }

  List<RenderBox> get _buttons => getChildrenAsList();

  /// How wide each button is side by side in [width].
  double _share(double width) => (width - _gap * (childCount - 1)) / childCount;

  /// Whether the buttons stand side by side in [width]: every one of them
  /// holds its longest word in its share.
  bool _beside(double width) =>
      childCount < 2 ||
      _buttons.every(
        (button) =>
            button.getMinIntrinsicWidth(double.infinity) <= _share(width),
      );

  double _height(double width, double Function(RenderBox, double) of) {
    if (childCount == 0) return 0;
    if (_beside(width)) {
      final share = _share(width);
      return _buttons.map((button) => of(button, share)).reduce(math.max);
    }
    return _buttons.map((button) => of(button, width)).reduce((a, b) => a + b) +
        _gap * (childCount - 1);
  }

  @override
  double computeMinIntrinsicWidth(double height) => childCount == 0
      ? 0
      : _buttons
            .map((button) => button.getMinIntrinsicWidth(height))
            .reduce(math.max);

  @override
  double computeMaxIntrinsicWidth(double height) => childCount == 0
      ? 0
      : _buttons
                .map((button) => button.getMaxIntrinsicWidth(height))
                .reduce((a, b) => a + b) +
            _gap * (childCount - 1);

  @override
  double computeMinIntrinsicHeight(double width) =>
      _height(width, (button, w) => button.getMinIntrinsicHeight(w));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _height(width, (button, w) => button.getMaxIntrinsicHeight(w));

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final width = constraints.maxWidth;
    if (childCount == 0 || !width.isFinite) return constraints.smallest;
    final height = _beside(width)
        ? _buttons
              .map(
                (button) => button
                    .getDryLayout(BoxConstraints.tightFor(width: _share(width)))
                    .height,
              )
              .reduce(math.max)
        : _buttons
                  .map(
                    (button) => button
                        .getDryLayout(BoxConstraints.tightFor(width: width))
                        .height,
                  )
                  .reduce((a, b) => a + b) +
              _gap * (childCount - 1);
    return constraints.constrain(Size(width, height));
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    if (childCount == 0 || !width.isFinite) {
      size = constraints.smallest;
      return;
    }
    if (_beside(width)) {
      final share = _share(width);
      // As high as the highest.
      var height = 0.0;
      for (final button in _buttons) {
        button.layout(
          BoxConstraints.tightFor(width: share),
          parentUsesSize: true,
        );
        height = math.max(height, button.size.height);
      }
      var x = 0.0;
      for (final button in _buttons) {
        button.layout(
          BoxConstraints.tightFor(width: share, height: height),
          parentUsesSize: true,
        );
        (button.parentData! as _FootParentData).offset = Offset(x, 0);
        x += share + _gap;
      }
      size = constraints.constrain(Size(width, height));
      return;
    }
    var y = 0.0;
    for (final button in _buttons) {
      button.layout(
        BoxConstraints.tightFor(width: width),
        parentUsesSize: true,
      );
      (button.parentData! as _FootParentData).offset = Offset(0, y);
      y += button.size.height + _gap;
    }
    size = constraints.constrain(Size(width, y - _gap));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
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
    final foot = actions.isEmpty && note == null
        ? null
        : Container(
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
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.45,
                        color: p.muted,
                      ),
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
                  _FootButtons(children: actions),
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
                ?foot,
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
    final titleStyle = TextStyle(
      fontSize: 16,
      height: 1.3,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
      color: p.ink,
    );
    final trailingStyle = TextStyle(
      fontSize: 12,
      height: 1.4,
      fontWeight: FontWeight.w500,
      color: p.muted,
    );
    final heading = Semantics(
      header: true,
      child: Text(title, style: titleStyle),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: LayoutBuilder(
        builder: (context, box) {
          final trailing = this.trailing;
          if (trailing == null) return heading;
          // The title takes what the trailing leaves: the trailing keeps
          // its natural width, up to half of the row. Where a word of the
          // title would not fit there, the trailing goes under it.
          final besideWidth = math.min(
            textWidths(context, trailing, trailingStyle).line,
            box.maxWidth / 2,
          );
          if (!wordsFit(
            context,
            title,
            titleStyle,
            box.maxWidth - 10 - besideWidth,
          )) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading,
                const SizedBox(height: 2),
                Text(trailing, style: trailingStyle),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: heading),
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth / 2),
                child: Text(
                  trailing,
                  textAlign: TextAlign.end,
                  style: trailingStyle,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The small square before a file's name: green with a picture for an
/// image, the accent with a film for a video, grey with a page for the
/// rest. Without a [size] it is 33 wide and 38 high, as the review draws
/// it; [small] is the 28 by 32 of the files inside a device's row.
class FileTile extends StatelessWidget {
  const FileTile(this.name, {super.key, this.size, this.small = false});

  final String name;

  /// Both sides, when the tile must be a square.
  final double? size;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (Color back, Color front, Symbol symbol) = switch (fileKind(name)) {
      FileKind.image => (p.goodSoft, p.good, Symbol.image),
      FileKind.video => (p.tint, p.accent, Symbol.film),
      FileKind.other => (p.soft, p.muted, Symbol.file),
    };
    return Container(
      width: size ?? (small ? 28 : 33),
      height: size ?? (small ? 32 : 38),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: back,
        borderRadius: BorderRadius.circular(8),
      ),
      child: ExcludeSemantics(
        child: SymbolIcon(symbol, size: small ? 17 : 21, color: front),
      ),
    );
  }
}

/// The framed card every list of the transfer pages stands in, as the
/// design's `.tx-file-list` and `.tx-devices`: surface, a line round it,
/// radius 15; [inline] is the smaller one that stands inside a row, 9.
class TxCard extends StatelessWidget {
  const TxCard({super.key, required this.child, this.inline = false});

  final Widget child;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border.all(color: p.line),
        borderRadius: BorderRadius.circular(inline ? 9 : 15),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(inline ? 8 : 14),
        child: child,
      ),
    );
  }
}

/// Rows with a line between them, in a [TxCard].
class TxRows extends StatelessWidget {
  const TxRows({super.key, required this.rows, this.inline = false});

  final List<Widget> rows;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return TxCard(
      inline: inline,
      child: Column(
        children: [
          for (final (i, row) in rows.indexed) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
            row,
          ],
        ],
      ),
    );
  }
}

/// A folder: its sign and its name, as the design's `.tx-save-folder`.
class FolderLine extends StatelessWidget {
  const FolderLine(this.folder, {super.key});

  final String folder;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Row(
      children: [
        SymbolIcon(Symbol.folder, size: 16, color: p.muted),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            folder,
            // A path reads from the left in every language.
            textDirection: TextDirection.ltr,
            style: TextStyle(fontSize: 13, height: 1.45, color: p.muted),
          ),
        ),
      ],
    );
  }
}

/// The files of a review or of a question, as the design's `plainFiles`:
/// a tile, the name and the size of each. With [onLeaveOut] each has the
/// minus that leaves it out.
class PlainFileList extends StatelessWidget {
  const PlainFileList({
    super.key,
    required this.files,
    required this.s,
    this.onLeaveOut,
  });

  final List<FileView> files;
  final Strings s;
  final void Function(int index)? onLeaveOut;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final narrow = MediaQuery.sizeOf(context).width <= 350;
    final leave = onLeaveOut;
    return TxRows(
      rows: [
        for (final (i, file) in files.indexed)
          Padding(
            padding: narrow
                ? const EdgeInsets.symmetric(horizontal: 9, vertical: 7)
                : const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 43),
              child: Row(
                children: [
                  FileTile(file.name),
                  SizedBox(width: narrow ? 7 : 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          file.name,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.25,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.27,
                            color: p.ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          s.size(file.bytes),
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.3,
                            color: p.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (leave != null)
                    IconButton(
                      tooltip: s.leaveOut(file.name),
                      onPressed: () => leave(i),
                      icon: SymbolIcon(Symbol.minus, size: 17, color: p.muted),
                      style: IconButton.styleFrom(
                        fixedSize: const Size(48, 48),
                        minimumSize: const Size(48, 48),
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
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
      // The way out, as the design's `.aux-btn.quiet`: no frame, the accent.
      AppButtonKind.quiet => (Colors.transparent, p.accent, Colors.transparent),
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

/// What a device's row of the sending page is like.
enum RowTone { quiet, live, wait, good, bad }

/// A bar that shows how far something is, with a line under it, as the
/// design's `.tx-track`: [thickness] high. The bar is named [label] for a
/// screen reader, which hears how far it is as its value.
class Meter extends StatelessWidget {
  const Meter({
    super.key,
    required this.fraction,
    required this.line,
    required this.label,
    this.thickness = 5,
  });

  final double fraction;

  /// What stands under the bar; nothing when it is empty.
  final String line;
  final String label;
  final double thickness;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final part = fraction.clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: label,
          value: '${(part * 100).floor()}%',
          child: ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(thickness),
              child: Container(
                height: thickness,
                color: Color.lerp(p.surface, p.line, 0.82),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: part,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: p.accent,
                      borderRadius: BorderRadius.circular(thickness),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (line.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              line,
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: p.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
      ],
    );
  }
}

/// One device on a transfer page, as the design's `.tx-device`: its
/// mark, [name] and, under it, [under]; how it stands ([label], coloured
/// by [tone]); then perhaps a [meter], a [hint] and its [files]. With an
/// [onTap] the row is a button that opens its files, and [open] says
/// whether they are; without [open] there is no chevron.
///
/// A row that sends has a tinted ground and a bar of the accent at its
/// left edge, a row that waits a bar of the warning colour.
class StatusRow extends StatelessWidget {
  const StatusRow({
    super.key,
    required this.name,
    required this.label,
    required this.tone,
    this.under,
    this.hint,
    this.meter,
    this.files,
    this.open,
    this.onTap,
  });

  final String name;
  final String label;
  final RowTone tone;
  final String? under;
  final String? hint;
  final Widget? meter;
  final Widget? files;
  final bool? open;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final narrow = MediaQuery.sizeOf(context).width <= 350;
    final live = tone == RowTone.live;
    final selectable = onTap != null;
    final gap = SizedBox(width: narrow ? 7 : 10);
    final color = switch (tone) {
      RowTone.quiet => p.muted,
      RowTone.live => p.accent,
      RowTone.wait => p.warning,
      RowTone.good => p.good,
      RowTone.bad => p.danger,
    };
    final stateStyle = TextStyle(
      fontSize: live ? 14 : 12,
      height: 1.35,
      fontWeight: live ? FontWeight.w700 : FontWeight.w600,
      color: color,
      fontFeatures: live ? const [FontFeature.tabularFigures()] : null,
    );
    Widget stateOf({required bool beside}) {
      final state = Text(
        label,
        textAlign: beside ? TextAlign.end : TextAlign.start,
        style: stateStyle,
      );
      return tone == RowTone.good
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SymbolIcon(Symbol.check, size: 14, color: color),
                const SizedBox(width: 3),
                Flexible(child: state),
              ],
            )
          : state;
    }

    final underStyle = TextStyle(fontSize: 12, height: 1.3, color: p.muted);
    final line = LayoutBuilder(
      builder: (context, box) {
        // Beside the name in at most 0.42 of the row; under it where a
        // word of it would not fit there, or where beside it a word of the
        // line under the name would not fit what is left.
        final sign = tone == RowTone.good ? 17.0 : 0.0;
        final most = box.maxWidth * 0.42;
        final beside =
            wordsFit(context, label, stateStyle, most - sign) &&
            (under == null ||
                wordsFit(
                  context,
                  under!,
                  underStyle,
                  box.maxWidth -
                      35 -
                      2 * gap.width! -
                      math.min(
                        most,
                        textWidths(context, label, stateStyle).line + sign,
                      ) -
                      (open == null ? 0 : 14 + gap.width!),
                ));
        return Row(
          children: [
            Container(
              width: 35,
              height: 35,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: live ? p.tint : p.soft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: BrandMark(size: 20, color: live ? p.accent : p.muted),
            ),
            gap,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.27,
                      color: p.ink,
                    ),
                  ),
                  if (under case final under?)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(under, style: underStyle),
                    ),
                  if (!beside)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: stateOf(beside: false),
                    ),
                ],
              ),
            ),
            if (beside) ...[
              gap,
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth * 0.42),
                child: stateOf(beside: true),
              ),
            ],
            if (open case final open?) ...[
              gap,
              SymbolIcon(
                open ? Symbol.chevronUp : Symbol.chevronDown,
                size: 14,
                color: p.muted,
              ),
            ],
          ],
        );
      },
    );
    final head = selectable
        ? Semantics(
            button: true,
            expanded: open,
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 53),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: line,
                ),
              ),
            ),
          )
        : line;
    final content = Padding(
      padding: EdgeInsets.fromLTRB(
        13,
        selectable ? 0 : 12,
        13,
        selectable ? 0 : 12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          head,
          if (meter case final meter?)
            Padding(
              padding: EdgeInsets.only(
                top: selectable ? 0 : 10,
                bottom: selectable ? 12 : 0,
              ),
              child: meter,
            ),
          if (hint case final hint?)
            Padding(
              padding: EdgeInsets.only(
                top: selectable ? 0 : 9,
                bottom: selectable ? 12 : 1,
              ),
              child: Text(
                hint,
                style: TextStyle(fontSize: 13, height: 1.45, color: p.muted),
              ),
            ),
          if (files case final files?)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 12),
              child: files,
            ),
        ],
      ),
    );
    final bar = live
        ? p.accent
        : tone == RowTone.wait
        ? p.warning
        : null;
    return Stack(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: live
                ? Color.alphaBlend(p.tint.withValues(alpha: 0.4), p.surface)
                : null,
          ),
          child: content,
        ),
        if (bar != null)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 3,
            child: ColoredBox(color: bar),
          ),
      ],
    );
  }
}

/// How one file stands in a device's list.
enum _Mark { sent, going, queued, notSent, failed }

/// The files of row [row] of [view], each with where it stands for that
/// device: all sent, all queued, those under way with their own meter, or,
/// for a device that failed among several, only how many are confirmed
/// (the sender knows no more). With [inline] the smaller list that stands
/// inside the row.
class FileStatusList extends StatelessWidget {
  const FileStatusList({
    super.key,
    required this.view,
    required this.row,
    required this.s,
    this.inline = false,
  });

  final SendView view;
  final int row;
  final Strings s;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final device = view.devices[row];
    final files = view.files;
    if (device.stage == DeviceStage.failed && view.devices.length > 1) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 15),
        decoration: BoxDecoration(
          color: p.surface,
          border: Border.all(color: p.line),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                s.confirmedLabel,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              s.countOf(
                device.result?.sent ?? 0,
                device.result?.total ?? files.length,
              ),
              style: TextStyle(
                fontSize: 14,
                height: 1.4,
                color: p.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
    }
    _Mark markOf(FileView file) => switch (device.stage) {
      DeviceStage.sent => _Mark.sent,
      DeviceStage.waiting => _Mark.queued,
      DeviceStage.failed =>
        file.stage == FileStage.done ? _Mark.sent : _Mark.notSent,
      DeviceStage.underWay => switch (file.stage) {
        FileStage.done => _Mark.sent,
        FileStage.going => _Mark.going,
        FileStage.failed => _Mark.failed,
        FileStage.waiting => _Mark.queued,
      },
    };
    return TxRows(
      inline: inline,
      rows: [
        for (final file in files)
          _FileStatus(file: file, mark: markOf(file), s: s, inline: inline),
      ],
    );
  }
}

class _FileStatus extends StatelessWidget {
  const _FileStatus({
    required this.file,
    required this.mark,
    required this.s,
    required this.inline,
    this.received = false,
  });

  /// Whether the file comes in, and its words are those of receiving.
  final bool received;
  final FileView file;
  final _Mark mark;
  final Strings s;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final narrow = MediaQuery.sizeOf(context).width <= 350;
    final going = mark == _Mark.going;
    final (String label, Color color) = switch (mark) {
      _Mark.sent => (received ? s.fileSaved : s.fileSent, p.good),
      _Mark.going => (s.percent(file.through, file.bytes), p.accent),
      _Mark.queued => (s.fileQueued, p.muted),
      _Mark.notSent => (received ? s.fileNotReceived : s.fileNotSent, p.muted),
      _Mark.failed => (received ? s.fileNotReceived : s.fileFailed, p.danger),
    };
    final stateStyle = TextStyle(
      fontSize: going ? 14 : 12,
      height: 1.35,
      fontWeight: going ? FontWeight.w700 : FontWeight.w600,
      color: color,
      fontFeatures: going ? const [FontFeature.tabularFigures()] : null,
    );
    Widget stateOf({required bool beside}) {
      final state = Text(
        label,
        textAlign: beside ? TextAlign.end : TextAlign.start,
        style: stateStyle,
      );
      return mark == _Mark.sent
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SymbolIcon(Symbol.check, size: 13, color: color),
                const SizedBox(width: 3),
                Flexible(child: state),
              ],
            )
          : state;
    }

    final horizontal = inline ? 9.0 : (narrow ? 9.0 : 12.0);
    final vertical = inline ? 6.0 : (narrow ? 7.0 : 9.0);
    final progress = file.progress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: horizontal,
            vertical: vertical,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: inline ? 48 : 61),
            child: LayoutBuilder(
              builder: (context, box) {
                // Beside the name in at most 0.42 of the row; under it
                // where a word of it would not fit there.
                final beside = wordsFit(
                  context,
                  label,
                  stateStyle,
                  box.maxWidth * 0.42 - (mark == _Mark.sent ? 16 : 0),
                );
                return Row(
                  children: [
                    FileTile(file.name, small: inline),
                    SizedBox(width: narrow ? 7 : 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            file.name,
                            style: TextStyle(
                              fontSize: inline ? 14 : 15,
                              height: 1.25,
                              fontWeight: FontWeight.w600,
                              letterSpacing: inline ? -0.25 : -0.27,
                              color: p.ink,
                            ),
                          ),
                          if (!going)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                s.size(file.bytes),
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.3,
                                  color: p.muted,
                                ),
                              ),
                            ),
                          if (!beside)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: stateOf(beside: false),
                            ),
                        ],
                      ),
                    ),
                    if (beside) ...[
                      SizedBox(width: narrow ? 7 : 10),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: box.maxWidth * 0.42,
                        ),
                        child: stateOf(beside: true),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
        if (going)
          Padding(
            padding: EdgeInsets.fromLTRB(
              inline ? 47 : (narrow ? 48 : 55),
              0,
              inline ? 11 : 13,
              inline ? 10 : 12,
            ),
            child: Meter(
              fraction: progress?.fraction ?? 0,
              line:
                  progress?.meter(s) ?? s.progressOf(file.through, file.bytes),
              label: file.name,
              thickness: 4,
            ),
          ),
      ],
    );
  }
}

/// The files of an arrival, each with where it stands: saved, under way
/// with its own meter, queued, or, once the arrival [over], not received.
/// With [inline] the smaller list that stands inside the sender's row.
class ArrivalFileList extends StatelessWidget {
  const ArrivalFileList({
    super.key,
    required this.files,
    required this.over,
    required this.s,
    this.inline = false,
  });

  final List<FileView> files;
  final bool over;
  final Strings s;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    _Mark markOf(FileView file) => switch (file.stage) {
      FileStage.done => _Mark.sent,
      FileStage.going => _Mark.going,
      FileStage.failed => _Mark.failed,
      FileStage.waiting => over ? _Mark.notSent : _Mark.queued,
    };
    return TxRows(
      inline: inline,
      rows: [
        for (final file in files)
          _FileStatus(
            file: file,
            mark: markOf(file),
            s: s,
            inline: inline,
            received: true,
          ),
      ],
    );
  }
}
