import 'package:flutter/material.dart';

import 'design.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'text.dart';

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

/// The dark panel that says where things are sent, and opens the list of
/// devices on a tap. [name] is the chosen device's name, or the invitation
/// to choose one when nothing is [chosen]. Without [onTap] it only shows.
class TargetPanel extends StatelessWidget {
  const TargetPanel({
    super.key,
    required this.label,
    required this.name,
    required this.chosen,
    required this.onTap,
    this.names = const [],
    this.listed,
  });

  final String label;

  /// What it shows in large letters, and reads out: the device's name,
  /// or what to do when none is chosen.
  final String name;
  final bool chosen;
  final VoidCallback? onTap;

  /// With several devices chosen: their names. They stand in smaller
  /// letters, as [listed] puts them (given those that are shown and how
  /// many more there are), as many as fit the card.
  final List<String> names;
  final String Function(List<String> shown, int more)? listed;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final radius = BorderRadius.circular(phone ? 18 : 15);
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: '$label, $name',
      child: Material(
        color: p.night,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ExcludeSemantics(
            child: LayoutBuilder(
              builder: (context, box) {
                final width = box.maxWidth;
                // As in the design: a share of the screen's width, within
                // limits.
                final several = names.length > 1;
                final oneSize = phone
                    ? ((width + 44) * 0.076).clamp(25.0, 31.0)
                    : (width * 0.055).clamp(22.0, 31.0);
                // Several names: small enough for three of them to stand
                // in the card as it is, large enough to read at a glance.
                final nameSize = !several
                    ? oneSize
                    : phone
                    ? (oneSize * 0.66).clamp(17.0, 20.0)
                    : (oneSize * 0.68).clamp(15.0, 18.0);
                return ConstrainedBox(
                  constraints: BoxConstraints(
                    // Lower where the screen is: beside the two actions
                    // of a phone held sideways.
                    minHeight: phone ? (isShort(context) ? 130 : 160) : 109,
                    minWidth: width,
                  ),
                  child: Stack(
                    alignment: phone
                        ? Alignment.bottomLeft
                        : Alignment.centerLeft,
                    children: [
                      Positioned(
                        top: 0,
                        bottom: 0,
                        right: 0,
                        width: width * (phone ? 0.45 : 0.46),
                        child: ShaderMask(
                          blendMode: BlendMode.dstIn,
                          shaderCallback: (rect) => LinearGradient(
                            colors: const [
                              Color(0x00000000),
                              Color(0xFF000000),
                            ],
                            stops: [0, phone ? 0.32 : 0.26],
                          ).createShader(rect),
                          child: Image.asset(
                            kRouteAsset,
                            fit: BoxFit.cover,
                            excludeFromSemantics: true,
                          ),
                        ),
                      ),
                      Padding(
                        padding: phone
                            ? const EdgeInsets.all(22)
                            : const EdgeInsets.symmetric(
                                horizontal: 22,
                                vertical: 19,
                              ),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: width * (phone ? 0.76 : 0.73),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (phone) ...[
                                    SymbolIcon(
                                      // Not a picture of the device: the app does not know
                                      // whether it is a phone or a computer.
                                      chosen
                                          ? Symbol.arrowRight
                                          : Symbol.search,
                                      size: 17,
                                      color: p.orange,
                                    ),
                                    const SizedBox(width: 7),
                                  ],
                                  Flexible(
                                    child: Kicker(
                                      label,
                                      color: phone
                                          ? p.onNight
                                          : const Color(0xFFFFD2B6),
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: phone ? 10 : 7),
                              _NameWithArrow(
                                name: name,
                                names: several ? names : null,
                                listed: listed,
                                // As many lines as the card has room
                                // for without growing.
                                maxLines: several ? (phone ? 3 : 2) : null,
                                style: TextStyle(
                                  fontSize: nameSize,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing:
                                      nameSize * (several ? -0.02 : -0.045),
                                  height: several ? 1.25 : 1.08,
                                  color: p.onNight,
                                ),
                                arrow: SymbolIcon(
                                  Symbol.chevronDown,
                                  size: 18,
                                  color: phone
                                      ? p.onNight
                                      : const Color(0xFFD5D9E0),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// A name with a small [arrow] right behind its last word. A name that
/// takes several lines keeps the arrow on the last one, where a reader
/// arrives, not somewhere beside the block.
class _NameWithArrow extends StatelessWidget {
  const _NameWithArrow({
    required this.name,
    required this.style,
    required this.arrow,
    this.names,
    this.listed,
    this.maxLines,
  });

  final String name;
  final TextStyle style;
  final SymbolIcon arrow;

  /// Several names in place of [name]: as many as fit into [maxLines]
  /// are shown, put together by [listed] with how many more there are.
  final List<String>? names;
  final String Function(List<String> shown, int more)? listed;
  final int? maxLines;

  static const double _gap = 9;

  @override
  Widget build(BuildContext context) {
    final scaler = headingScaler(context);
    final room = _gap + arrow.size;
    return LayoutBuilder(
      builder: (context, box) {
        // Every line leaves room for the arrow, so it fits behind any of
        // them. Measured the way the words below are laid out.
        final width = (box.maxWidth - room).clamp(0.0, double.infinity);
        TextPainter measured(String text) => TextPainter(
          text: TextSpan(
            text: text,
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          textDirection: Directionality.of(context),
          textScaler: scaler,
          locale: Localizations.maybeLocaleOf(context),
          maxLines: maxLines,
          ellipsis: maxLines == null ? null : '…',
        )..layout(maxWidth: width);
        var shown = name;
        var measure = measured(shown);
        final all = names;
        if (all != null && all.isNotEmpty) {
          final put = listed ?? (List<String> some, int _) => some.join(', ');
          // All of them if they fit, else one fewer and one fewer, each
          // time with how many are left out; the first one always.
          for (var count = all.length; count >= 1; count--) {
            measure.dispose();
            shown = put(all.sublist(0, count), all.length - count);
            measure = measured(shown);
            if (!measure.didExceedMaxLines) break;
          }
        }
        final line = measure.preferredLineHeight;
        // Cut short: the arrow stands at the end of the last line.
        final end = measure.didExceedMaxLines
            ? Offset(width, measure.height - line)
            : measure.getOffsetForCaret(
                TextPosition(offset: shown.length),
                Rect.zero,
              );
        measure.dispose();
        return Stack(
          children: [
            Padding(
              padding: EdgeInsets.only(right: room),
              child: Text(
                shown,
                style: style,
                textScaler: scaler,
                maxLines: maxLines,
                overflow: maxLines == null ? null : TextOverflow.ellipsis,
              ),
            ),
            Positioned(
              left: end.dx + _gap,
              top: end.dy + (line - arrow.size) / 2,
              child: arrow,
            ),
          ],
        );
      },
    );
  }
}

/// One of the things to send: "Send file", "Send text". A wide row with an
/// arrow on a phone, a lower button on a computer. Without [onTap] it is
/// off.
class ActionTile extends StatelessWidget {
  const ActionTile({
    super.key,
    required this.symbol,
    required this.label,
    required this.onTap,
  });

  final Symbol symbol;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final small = phone && isShort(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(phone ? 15 : 9),
      side: BorderSide(color: p.line),
    );
    final Widget content;
    if (phone) {
      final box = small ? 38.0 : 46.0;
      content = Padding(
        padding: small
            ? const EdgeInsets.symmetric(horizontal: 13, vertical: 8)
            : const EdgeInsets.symmetric(horizontal: 17, vertical: 14),
        child: Row(
          children: [
            Container(
              width: box,
              height: box,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.tint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: SymbolIcon(symbol, size: 25, color: p.accent),
            ),
            SizedBox(width: small ? 10 : 15),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: small ? 17 : 19,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.6,
                  height: 1.2,
                  color: p.ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SymbolIcon(Symbol.arrowRight, size: 18, color: p.muted),
          ],
        ),
      );
    } else {
      content = Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SymbolIcon(symbol, size: 19, color: p.accent),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                  color: p.ink,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      child: Opacity(
        opacity: onTap == null ? (phone ? 0.55 : 0.48) : 1,
        child: Material(
          color: p.surface,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            hoverColor: p.accent.withValues(alpha: 0.08),
            child: ExcludeSemantics(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: phone ? (small ? 61 : 84) : 45,
                ),
                child: Center(child: content),
              ),
            ),
          ),
        ),
      ),
    );
  }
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

/// The status of the device: a sign, the [line] and, on a computer, a
/// [warning] under it.
///
/// While files are on their way it also shows how far they are: a bar
/// filled to [fraction] and under it the [detail] (how much, how fast, how
/// long). While sends wait for their device there is no bar, and the
/// [detail] says for how long still. With [onCancel], a button named
/// [cancelLabel] stands beside the line; it is there from the first moment
/// of a transfer, also before there is anything to measure.
class StatusView extends StatelessWidget {
  const StatusView({
    super.key,
    required this.line,
    required this.tone,
    required this.label,
    this.warning,
    this.fraction,
    this.detail,
    this.also,
    this.onCancel,
    this.cancelLabel,
    this.onTap,
  }) : assert(onCancel == null || cancelLabel != null);

  final String line;
  final Tone tone;
  final String label;
  final String? warning;
  final double? fraction;
  final String? detail;

  /// What went wrong while the line had something else to say: a send
  /// that failed while others wait. It stands under everything the line
  /// brings, in the colour of a problem.
  final String? also;
  final VoidCallback? onCancel;

  /// What a tap on the status does, when it leads somewhere: to the popup
  /// of the send the line is about.
  final VoidCallback? onTap;
  final String? cancelLabel;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final color = switch (tone) {
      Tone.warn => p.danger,
      Tone.sending ||
      Tone.receiving ||
      Tone.waiting => phone ? p.accent : p.good,
      Tone.ready || Tone.done || Tone.hint => p.good,
    };
    // Something is under way, or about to be.
    final busy =
        tone == Tone.sending || tone == Tone.receiving || tone == Tone.waiting;
    final sign = switch (tone) {
      Tone.warn => Symbol.alert,
      Tone.hint => Symbol.info,
      Tone.sending => phone ? Symbol.clock : Symbol.upload,
      Tone.receiving => phone ? Symbol.clock : Symbol.download,
      Tone.waiting => Symbol.clock,
      Tone.done => Symbol.check,
      Tone.ready => phone ? Symbol.check : Symbol.wifi,
    };
    // The line is read out through the label of the whole; the numbers
    // under it change several times a second, so they are a thing of their
    // own that is read only when someone goes to it.
    Widget unread(Widget child) => ExcludeSemantics(child: child);
    final cancel = onCancel == null
        ? null
        : AppButton(
            label: cancelLabel!,
            kind: AppButtonKind.link,
            compact: true,
            onPressed: onCancel,
          );
    final bar = fraction == null
        ? null
        : TransferBar(fraction: fraction!, color: color);
    final numbers = detail == null
        ? null
        : Semantics(
            container: true,
            child: Text(
              detail!,
              style: TextStyle(
                fontSize: phone ? 12 : 11,
                height: 1.4,
                color: p.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          );
    final Widget view;
    if (phone) {
      view = Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: p.line)),
        ),
        padding: const EdgeInsets.only(top: 16, bottom: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            unread(
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: busy ? p.tint : p.wash(color),
                ),
                child: SymbolIcon(sign, size: 16, color: color),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: unread(
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Kicker(label, size: 9),
                              const SizedBox(height: 3),
                              Text(
                                line,
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 1.45,
                                  color: p.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (cancel != null) ...[
                        const SizedBox(width: 12),
                        cancel,
                      ],
                    ],
                  ),
                  if (bar != null) ...[const SizedBox(height: 8), bar],
                  if (numbers != null) ...[const SizedBox(height: 6), numbers],
                  if (also case final also?) ...[
                    const SizedBox(height: 8),
                    unread(
                      Text(
                        also,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          color: p.danger,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    } else {
      Widget row(
        Symbol sign,
        double size,
        Color signColor,
        String text, {
        Widget? end,
        bool problem = false,
      }) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          unread(
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: SymbolIcon(sign, size: size, color: signColor),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: unread(
              Text(
                text,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.45,
                  color: problem ? p.danger : p.ink,
                ),
              ),
            ),
          ),
          if (end != null) ...[const SizedBox(width: 12), end],
        ],
      );
      // Under the line, in step with its words: past the sign.
      Widget under(Widget child, double gap) => Padding(
        padding: EdgeInsets.only(left: 25, top: gap),
        child: child,
      );
      view = Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: p.surface,
          border: Border(top: BorderSide(color: p.line)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 23, vertical: 11),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            row(sign, 16, color, line, end: cancel),
            if (bar != null) under(bar, 7),
            if (numbers != null) under(numbers, 5),
            if (also case final also?) ...[
              const SizedBox(height: 6),
              row(Symbol.alert, 14, p.danger, also, problem: true),
            ],
            if (warning case final warning?) ...[
              const SizedBox(height: 6),
              row(Symbol.bell, 14, p.danger, warning, problem: true),
            ],
          ],
        ),
      );
    }
    final tap = onTap;
    return Semantics(
      container: true,
      liveRegion: true,
      label: [label, line, ?also, ?warning].join('. '),
      onTap: tap,
      child: tap == null
          ? view
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: tap,
              child: view,
            ),
    );
  }
}

/// The top of a phone's page: the app's mark and name with something at
/// the end ([trailing]), or, with a [title], the way back and that title.
class Masthead extends StatelessWidget {
  const Masthead({
    super.key,
    this.title,
    this.trailing,
    this.backLabel,
    this.onBack,
    this.inset = 0,
  });

  final String? title;
  final Widget? trailing;
  final String? backLabel;
  final VoidCallback? onBack;

  /// How far its content stands from each side; its line under it runs
  /// the full width.
  final double inset;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final short = isShort(context);
    // Only the home form is restyled; the one with a title (settings) is
    // built in its own task.
    final home = title == null;
    final name = TextStyle(
      fontSize: 22,
      fontWeight: FontWeight.w700,
      letterSpacing: home ? -0.5 : -1.2,
      height: 1.12,
      color: p.ink,
    );
    return Container(
      constraints: BoxConstraints(minHeight: home ? 62 : (short ? 48 : 72)),
      padding: EdgeInsets.fromLTRB(
        inset,
        home ? 0 : (short ? 3 : 15),
        inset,
        home ? 0 : (short ? 5 : 17),
      ),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.line)),
      ),
      child: Row(
        children: [
          if (title case final title?) ...[
            if (onBack != null) ...[
              IconAction(
                symbol: Symbol.arrowLeft,
                label: backLabel ?? '',
                onPressed: onBack,
              ),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: name,
                  textScaler: headingScaler(context),
                ),
              ),
            ),
          ] else ...[
            BrandMark(size: 30, color: p.accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'File Syncer',
                style: name,
                textScaler: headingScaler(context),
              ),
            ),
          ],
          ?trailing,
        ],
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
