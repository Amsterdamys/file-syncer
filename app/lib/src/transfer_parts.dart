import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'controller.dart';
import 'design.dart';
import 'file_names.dart';
import 'parts.dart';
import 'phone_shell.dart';
import 'sheets.dart';
import 'symbols.dart';

// Pieces that several pages share: the card and the button of the
// design, the iPhone's questions about where the files are, and how a
// folder is written. (The frame of a page is in `tide_page.dart`; what
// the page that follows a transfer is made of, in `transfer_detail.dart`.)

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

TextStyle _titleStyle(Palette p, double size, {double spacing = 0.05}) =>
    TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w700,
      letterSpacing: -spacing * size,
      height: 1.1,
      color: p.ink,
    );

/// The framed card every list of the transfer pages stands in, as the
/// design's `.sheet`: surface, a line round it, the card's radius and its
/// soft shadow; [inline] is the smaller one that stands inside a row,
/// without a shadow.
class TxCard extends StatelessWidget {
  const TxCard({super.key, required this.child, this.inline = false});

  final Widget child;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final radius = inline ? Tide.smallRadius : Tide.cardRadius;
    return DecoratedBox(
      decoration: Tide.card(p, radius: radius, shadow: !inline),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius - 1),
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

/// A button of the transfer pages, as the design's `.footbar button`: 48
/// high, rounded 14, the same on a phone and on a computer, and without a
/// frame. [AppButtonKind.primary] is the one thing to do, solid blue;
/// [AppButtonKind.stop] stops what is under way, red on soft pink;
/// [AppButtonKind.quiet] is blue words alone; anything else is ink on soft
/// grey. Without [onPressed] it is off.
class TxButton extends StatelessWidget {
  const TxButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = AppButtonKind.base,
    this.symbol,
    this.back,
    this.front,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonKind kind;
  final Symbol? symbol;

  /// Other colours than the kind's own, as the violet of the text pages.
  final Color? back;
  final Color? front;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (Color ownBack, Color ownFront) = switch (kind) {
      AppButtonKind.primary => (p.accent, p.onAccent),
      AppButtonKind.stop ||
      AppButtonKind.stopLink ||
      AppButtonKind.danger => (p.dangerSoft, p.danger),
      // The way out, as a link: the accent's words alone.
      AppButtonKind.quiet ||
      AppButtonKind.link => (Colors.transparent, p.accent),
      AppButtonKind.base => (p.soft, p.ink),
    };
    // The main button that is off is grey, as the design draws it
    // (`.footbar .big:disabled`); the others fade.
    final offMain = onPressed == null && kind == AppButtonKind.primary;
    final back = offMain ? p.soft : (this.back ?? ownBack);
    final front = offMain ? p.muted : (this.front ?? ownFront);
    return Opacity(
      opacity: onPressed == null && !offMain ? 0.5 : 1,
      child: TextButton(
        onPressed: onPressed,
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(front),
          backgroundColor: WidgetStatePropertyAll(back),
          overlayColor: WidgetStatePropertyAll(front.withValues(alpha: 0.08)),
          minimumSize: const WidgetStatePropertyAll(Size(0, Tide.buttonHeight)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Tide.buttonRadius),
            ),
          ),
          side: WidgetStateProperty.resolveWith(
            (states) =>
                states.contains(WidgetState.focused) &&
                    FocusManager.instance.highlightMode ==
                        FocusHighlightMode.traditional
                ? BorderSide(color: p.accent, width: 2)
                : BorderSide.none,
          ),
          textStyle: WidgetStatePropertyAll(
            (Theme.of(context).textTheme.labelLarge ?? const TextStyle())
                .copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.14,
                  height: 1.17,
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
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Tide.buttonRadius),
        ),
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
