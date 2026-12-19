import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'design.dart';
import 'file_names.dart';
import 'parts.dart';
import 'review_sort.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'transfer.dart';
import 'transfer_parts.dart';

// The frame of the design "Tide" for a page that asks one thing before
// something travels or after it came: the review of the files, the
// writing of a text, the question about incoming files and a received
// text (`.composer` and `.footbar` in the design's `app.css`), and what
// those pages are made of.

/// How wide the column of such a page is at the most, with its 21 at each
/// side (`.composer{max-width:610px}`).
const double kTidePageWidth = 610;

/// How far what is on such a page stands from its sides (`--pad`).
const double kTidePagePad = 21;

/// How high the top bar of a computer's window is (`.desktop .appbar`).
const double _deskBar = 53;

/// One button of the foot of a [TidePage], or of a [ButtonRow].
class TideAction {
  const TideAction({
    required this.label,
    required this.onPressed,
    this.primary = false,
    this.stops = false,
    this.symbol,
    this.back,
    this.front,
    this.key,
  });

  /// It stops something that is under way: red on soft pink.
  final bool stops;

  final String label;

  /// Without it the button is off.
  final VoidCallback? onPressed;

  /// The one thing the page is for: solid, in the accent (or in [back]).
  final bool primary;
  final Symbol? symbol;

  /// Other colours than the kind's own: the text pages' violet.
  final Color? back;
  final Color? front;
  final Key? key;

  Widget _button() => TxButton(
    key: key,
    label: label,
    onPressed: onPressed,
    kind: primary
        ? AppButtonKind.primary
        : stops
        ? AppButtonKind.stop
        : AppButtonKind.base,
    symbol: symbol,
    back: back,
    front: front,
  );
}

/// Buttons side by side, each as high as the highest: all the same width,
/// or, with [lead], the first that much of each of the others (the
/// design's quiet Cancel beside Send is 0.65 of it). Where a word of one
/// of them would not fit its share, they stand one under the other, the
/// whole width each, the main one on top: a word is never cut in two.
class ButtonRow extends StatelessWidget {
  const ButtonRow({
    super.key,
    required this.actions,
    this.lead = 1,
    this.gap = 11,
  });

  final List<TideAction> actions;
  final double lead;
  final double gap;

  static const _style = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.14,
    height: 1.17,
  );

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();
    if (actions.length == 1) {
      return SizedBox(width: double.infinity, child: actions.single._button());
    }
    return LayoutBuilder(
      builder: (context, box) {
        final weights = [
          for (final (i, _) in actions.indexed) i == 0 ? lead : 1.0,
        ];
        final all = weights.reduce((a, b) => a + b);
        final room = box.maxWidth - gap * (actions.length - 1);
        // What a button holds besides its words: its padding, its symbol,
        // and a little for what the measuring does not see.
        bool fits(int i) => wordsFit(
          context,
          actions[i].label,
          _style,
          room * weights[i] / all - 30 - (actions[i].symbol == null ? 0 : 24),
        );
        final beside = [for (var i = 0; i < actions.length; i++) fits(i)];
        if (beside.every((fit) => fit)) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, action) in actions.indexed) ...[
                  if (i > 0) SizedBox(width: gap),
                  Expanded(
                    flex: (weights[i] * 100).round(),
                    child: action._button(),
                  ),
                ],
              ],
            ),
          );
        }
        final stacked = [
          ...actions.where((action) => action.primary),
          ...actions.where((action) => !action.primary),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, action) in stacked.indexed) ...[
              if (i > 0) SizedBox(height: gap * 0.8),
              action._button(),
            ],
          ],
        );
      },
    );
  }
}

/// The top bar of a page of "Tide": the white button that goes back and
/// "File Syncer" (or [title]), or, with nothing to go back to, the app's
/// icon and name. In a computer's window it is a bar with a line under
/// it.
class TideBar extends StatelessWidget {
  const TideBar({super.key, this.title, this.onBack, this.action});

  /// What stands at the bar's far end: one small button.
  final Widget? action;

  final String? title;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final head = Masthead(
      title: title,
      trailing: action,
      onBack: onBack,
      backLabel: onBack == null
          ? null
          : MaterialLocalizations.of(context).backButtonTooltip,
    );
    if (Device.phoneOf(context)) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kPageWidth),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: kTidePagePad),
            child: head,
          ),
        ),
      );
    }
    return SizedBox(
      height: _deskBar,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.bar,
          border: Border(bottom: BorderSide(color: p.line)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: kTidePagePad),
          child: head,
        ),
      ),
    );
  }
}

/// The foot of a page of "Tide", which stays in place: on a phone the
/// [actions] side by side (the first [lead] of each of the others wide),
/// in a computer's window at the right.
class TideFoot extends StatelessWidget {
  const TideFoot({super.key, required this.actions, this.lead = 1, this.note});

  final List<TideAction> actions;
  final double lead;

  /// What stands with the buttons and stays with them: the sum of a
  /// review. Over them on a phone and in a narrow window, at their left
  /// in a wide one.
  final Widget? note;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return DecoratedBox(
      key: const ValueKey('tide-foot'),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: kTidePagePad,
          vertical: 12,
        ),
        child: _withNote(context, _buttons(context)),
      ),
    );
  }

  Widget _buttons(BuildContext context) => Device.phoneOf(context)
      ? Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: kTidePageWidth - 2 * kTidePagePad,
            ),
            child: ButtonRow(actions: actions, lead: lead),
          ),
        )
      : Wrap(
          alignment: WrapAlignment.end,
          spacing: 11,
          runSpacing: 9,
          children: [
            for (final action in actions)
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 135),
                child: IntrinsicWidth(child: action._button()),
              ),
          ],
        );

  Widget _withNote(BuildContext context, Widget buttons) {
    final note = this.note;
    if (note == null) return buttons;
    final beside =
        !Device.phoneOf(context) && MediaQuery.sizeOf(context).width >= 760;
    if (beside) {
      return Row(
        children: [
          Expanded(child: note),
          const SizedBox(width: 16),
          Expanded(flex: 2, child: buttons),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: note),
        const SizedBox(height: 9),
        buttons,
      ],
    );
  }
}

/// A page in the frame of "Tide": the top bar with the white button that
/// goes back and "File Syncer" (the app's icon and name where there is
/// nothing to go back to), a large [title], the [body], which scrolls,
/// and a foot that stays in place with the [actions]: on a phone side by
/// side, the quiet one at the left; in a computer's window at the right.
/// There the column is [kTidePageWidth] wide at the most, in the middle.
///
/// With a [list] (the rows of files, which scroll by themselves) the
/// [body] does not scroll: it stays over the list, [after] stays under
/// it, and the list takes the room that is left, as far as its rows
/// need it. Where that room would be less than about three rows (a short
/// phone, large text) the list keeps that much and the whole page
/// scrolls.
///
/// The foot stands over the keyboard, so its buttons stay in reach while
/// something is typed.
class TidePage extends StatelessWidget {
  const TidePage({
    super.key,
    required this.title,
    required this.body,
    required this.actions,
    this.onBack,
    this.onEscape,
    this.takesFocus = true,
    this.barTitle,
    this.width = kTidePageWidth,
    this.list,
    this.after = const [],
    this.footNote,
    this.lead,
    this.barAction,
  });

  /// One small button at the far end of the bar ([TideBar.action]).
  final Widget? barAction;

  /// How wide the first button of the foot is against each of the
  /// others on a phone ([TideFoot.lead]); without it, a little narrower
  /// when there are two (the quiet Cancel beside what the page is for).
  final double? lead;

  /// What stays with the buttons of the foot ([TideFoot.note]).
  final Widget? footNote;

  /// What scrolls by itself between [body] and [after]: a [FileList].
  final Widget? list;

  /// What stays under the [list].
  final List<Widget> after;

  /// How high the [list] is at the least, at the usual size of text:
  /// near three rows.
  static const double kLeastList = 150;

  /// What the bar says beside the way back in place of the app's name:
  /// "Settings" on the pages that the settings open.
  final String? barTitle;

  /// How wide the column is at the most, with its [kTidePagePad] at each
  /// side.
  final double width;

  final String title;
  final List<Widget> body;

  /// The buttons of the foot: the first is the left-most.
  final List<TideAction> actions;

  /// What the button at the top does; without it the bar holds the app's
  /// icon and name alone, and nothing on the page leaves it but its
  /// buttons.
  final VoidCallback? onBack;

  /// What Escape does on a computer; nothing without it.
  final VoidCallback? onEscape;

  /// Whether the page takes the focus itself when it opens, so that
  /// Escape reaches it. A page with a field that takes it says no.
  final bool takesFocus;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final width = MediaQuery.sizeOf(context).width;
    final bar = TideBar(title: barTitle, onBack: onBack, action: barAction);
    final column = Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: this.width),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            kTidePagePad,
            !phone && width >= 760 ? 28 : 19,
            kTidePagePad,
            list == null ? 19 : 0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 17),
                child: Semantics(
                  header: true,
                  child: LayoutBuilder(
                    builder: (context, box) {
                      const style = TextStyle(
                        fontSize: 29,
                        height: 1.15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -1.1,
                      );
                      // A long word on a narrow phone stays whole.
                      return Text(
                        title,
                        textScaler: wholeWordScaler(
                          context,
                          title,
                          style,
                          box.maxWidth,
                          wanted: headingScaler(context),
                        ),
                        style: style.copyWith(color: p.ink),
                      );
                    },
                  ),
                ),
              ),
              ...body,
              // With no list, what would stand under it follows here.
              if (list == null) ...after,
            ],
          ),
        ),
      ),
    );
    final foot = actions.isEmpty
        ? null
        : TideFoot(
            actions: actions,
            lead: lead ?? (actions.length == 2 ? 0.65 : 1),
            note: footNote,
          );
    final page = Scaffold(
      backgroundColor: p.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            bar,
            Expanded(
              child: switch (list) {
                null => SingleChildScrollView(child: column),
                final list => _aroundList(context, column, list),
              },
            ),
            ?foot,
          ],
        ),
      ),
    );
    final escape = onEscape;
    if (escape == null) return page;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): escape},
      child: Focus(autofocus: takesFocus, skipTraversal: true, child: page),
    );
  }

  /// [head] over [list], which gets what is left of the page's height
  /// and never less than [kLeastList]: with less than that left, the page
  /// is higher than its room and scrolls as a whole.
  Widget _aroundList(BuildContext context, Widget head, Widget list) =>
      LayoutBuilder(
        builder: (context, box) {
          final scale = math.max(
            1.0,
            MediaQuery.textScalerOf(context).scale(100) / 100,
          );
          final side = math.max(
            kTidePagePad,
            (box.maxWidth - width) / 2 + kTidePagePad,
          );
          // What stays under the list, as far as can be told before it
          // is laid out.
          final under = after.isEmpty ? 0.0 : 60 * scale;
          return CustomScrollView(
            key: const ValueKey('tide-scroll'),
            slivers: [
              SliverToBoxAdapter(child: head),
              SliverFillRemaining(
                hasScrollBody: false,
                child: LeastHeight(
                  // Near three rows, and never more than the page shows
                  // at once: the list is never cut by the page.
                  height:
                      math.min(
                        kLeastList * scale,
                        math.max(120.0, box.maxHeight - 19 - under),
                      ) +
                      19 +
                      under,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(side, 0, side, 19),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Flexible(child: list),
                        ...after,
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
}

/// Says that its [child] needs [height] and no more, whatever the child
/// would say: what fills the rest of a page asks it for how high it
/// would be, and a list that scrolls has no answer to that.
class LeastHeight extends SingleChildRenderObjectWidget {
  const LeastHeight({super.key, required this.height, super.child});

  final double height;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLeast(height);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderLeast).height = height;
  }
}

class _RenderLeast extends RenderProxyBox {
  _RenderLeast(this._height);

  double _height;
  set height(double value) {
    if (value == _height) return;
    _height = value;
    markNeedsLayout();
  }

  @override
  double computeMinIntrinsicHeight(double width) => _height;

  @override
  double computeMaxIntrinsicHeight(double width) => _height;
}

/// The tinted bar under a page's title that says who: "To" and the
/// devices' names, or "From" and one (`.envelope`). Long names are cut
/// after two lines; pointing at the bar shows all of them, and a screen
/// reader hears all of them.
class Envelope extends StatelessWidget {
  const Envelope({
    super.key,
    required this.label,
    required this.names,
    this.text = false,
  });

  final String label;
  final List<String> names;

  /// In the colours of the card **Text**, not of the files'.
  final bool text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final ink = text ? p.textInk : p.fileInk;
    final all = names.join(', ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 19),
      child: Semantics(
        container: true,
        label: '$label $all',
        child: ExcludeSemantics(
          child: Tooltip(
            message: all,
            excludeFromSemantics: true,
            child: Container(
              key: const ValueKey('envelope'),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                color: text ? p.textCard : p.fileCard,
                borderRadius: BorderRadius.circular(14),
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  final labelStyle = TextStyle(
                    fontSize: 14,
                    height: 1.36,
                    color: ink,
                  );
                  final word = Text(label, style: labelStyle);
                  final who = Text(
                    all,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.36,
                      fontWeight: FontWeight.w600,
                      color: ink,
                    ),
                  );
                  // Beside the word while the names keep near half of
                  // the bar; under it otherwise ("Отправитель" at twice
                  // the text size).
                  final left =
                      box.maxWidth -
                      18 -
                      textWidths(context, label, labelStyle).line;
                  if (left < box.maxWidth * 0.45) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [word, const SizedBox(height: 2), who],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      word,
                      const SizedBox(width: 18),
                      Expanded(child: who),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The line over a list of files: how many at the left, what they come to
/// at the right (`.cap`). Where the two do not fit one line, the second
/// stands under the first.
class CountLine extends StatelessWidget {
  const CountLine({super.key, required this.count, required this.total});

  final String count;
  final String total;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 1, right: 1, bottom: 12),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 9,
        runSpacing: 2,
        children: [
          Semantics(
            header: true,
            child: Text(
              count,
              style: TextStyle(
                fontSize: 17,
                height: 1.3,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.43,
                color: p.ink,
              ),
            ),
          ),
          Text(
            total,
            style: TextStyle(fontSize: 14, height: 1.36, color: p.muted),
          ),
        ],
      ),
    );
  }
}

/// What kind of file a name says it is, for its small picture.
enum _Thumb { image, video, pdf, other }

_Thumb _thumbOf(String name) {
  if (name.toLowerCase().endsWith('.pdf')) return _Thumb.pdf;
  return switch (fileKind(name)) {
    FileKind.image => _Thumb.image,
    FileKind.video => _Thumb.video,
    FileKind.other => _Thumb.other,
  };
}

/// The small picture before a file's name, drawn, never the file's own
/// content: a coast by day for an image, the same at dusk with a play
/// sign for a video, a pink page that says PDF, a grey page for the rest
/// (`fileArt` in the design's `views.js`).
///
/// With a [source] (a picture that is chosen and can be read on this
/// device) the picture itself is drawn in that place, decoded no bigger
/// than it is shown, and never the whole picture into memory; the drawn
/// one stands there until it is ready and where it cannot be drawn. A
/// film keeps the drawn one: nothing here makes a picture of a film.
class FileThumb extends StatelessWidget {
  const FileThumb(this.name, {super.key, this.source});

  final String name;

  /// Where the file can be read, for a picture of its own.
  final String? source;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final kind = _thumbOf(name);
    final drawn = _drawn(context, p, kind);
    final source = this.source;
    if (kind != _Thumb.image || source == null) return drawn;
    final dots = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
    return ExcludeSemantics(
      child: SizedBox(
        width: 44,
        height: 40,
        child: Image(
          key: const ValueKey('thumb-own'),
          // Decoded 44 wide, as it is shown; its height follows.
          image: ResizeImage(
            FileImage(File(source)),
            width: (44 * dots).round(),
            policy: ResizeImagePolicy.fit,
          ),
          fit: BoxFit.cover,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          frameBuilder: (context, child, frame, _) => frame == null
              ? drawn
              : ClipRRect(borderRadius: BorderRadius.circular(7), child: child),
          errorBuilder: (context, _, _) => drawn,
        ),
      ),
    );
  }

  /// The drawn picture of a file of [kind].
  Widget _drawn(BuildContext context, Palette p, _Thumb kind) {
    final Widget picture = switch (kind) {
      _Thumb.image || _Thumb.video => SizedBox(
        width: 40,
        height: 30,
        child: CustomPaint(painter: _CoastPainter(dusk: kind == _Thumb.video)),
      ),
      _Thumb.pdf => Container(
        width: 35,
        height: 39,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: pdfBadgeOf(context).$1,
          borderRadius: BorderRadius.circular(7),
        ),
        // The name of the format, the same in every language.
        child: Text(
          'PDF',
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: 10,
            height: 1,
            fontWeight: FontWeight.w800,
            color: pdfBadgeOf(context).$2,
          ),
        ),
      ),
      _Thumb.other => Container(
        width: 35,
        height: 39,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: p.soft,
          borderRadius: BorderRadius.circular(7),
        ),
        child: SymbolIcon(Symbol.file, size: 20, color: p.muted),
      ),
    };
    return ExcludeSemantics(
      child: SizedBox(
        key: ValueKey('thumb-${kind.name}'),
        width: 44,
        height: 40,
        child: Center(child: picture),
      ),
    );
  }
}

/// The coast of the design's thumbnails, in a white frame: sky, sun, far
/// and near hills, water; at [dusk] in violet with a round play sign.
class _CoastPainter extends CustomPainter {
  const _CoastPainter({required this.dusk});

  final bool dusk;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(5),
    );
    canvas.drawRRect(
      frame.shift(const Offset(0, 1)),
      Paint()..color = const Color(0x3D182968),
    );
    canvas.drawRRect(frame, Paint()..color = Colors.white);
    final inner = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(2),
      const Radius.circular(3.5),
    );
    canvas.save();
    canvas.clipRRect(inner);
    // The design draws it in 88 by 64.
    canvas.translate(2, 2);
    canvas.scale((size.width - 4) / 88, (size.height - 4) / 64);
    const box = Rect.fromLTWH(0, 0, 88, 64);
    Paint down(List<Color> colors) => Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
      ).createShader(box);
    canvas.drawRect(
      box,
      down(
        dusk
            ? const [Color(0xFF743BE5), Color(0xFFDF74C5), Color(0xFFFFC178)]
            : const [Color(0xFF2583FA), Color(0xFF63CFFF), Color(0xFFFEFFFF)],
      ),
    );
    canvas.drawCircle(
      const Offset(62, 17),
      8.5,
      Paint()..color = const Color(0xFFFFF9BB),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, 39)
        ..lineTo(22, 22)
        ..quadraticBezierTo(26, 19, 31, 22)
        ..lineTo(50, 35)
        ..lineTo(68, 26)
        ..quadraticBezierTo(71, 24, 75, 27)
        ..lineTo(88, 35)
        ..lineTo(88, 65)
        ..lineTo(0, 65)
        ..close(),
      down(
        dusk
            ? const [Color(0xFF7745AB), Color(0xFF562790)]
            : const [Color(0xFF1295CD), Color(0xFF1465B2)],
      ),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, 51)
        ..quadraticBezierTo(19, 39, 42, 40)
        ..quadraticBezierTo(69, 42, 88, 29)
        ..lineTo(88, 65)
        ..lineTo(0, 65)
        ..close(),
      down(
        dusk
            ? const [Color(0xFF50327E), Color(0xFF27306B)]
            : const [Color(0xFF0BD2BA), Color(0xFF02888F)],
      ),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, 43)
        ..quadraticBezierTo(21, 41, 40, 50)
        ..quadraticBezierTo(60, 58, 88, 52)
        ..lineTo(88, 65)
        ..lineTo(0, 65)
        ..close(),
      Paint()
        ..color = (dusk ? const Color(0xFF281854) : const Color(0xFF0858A3))
            .withValues(alpha: 0.76),
    );
    if (dusk) {
      canvas.drawCircle(
        const Offset(44, 31),
        18,
        Paint()..color = Colors.white,
      );
      canvas.drawPath(
        Path()
          ..moveTo(39, 22)
          ..lineTo(55, 31)
          ..lineTo(39, 40)
          ..close(),
        Paint()..color = const Color(0xFF6631B5),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CoastPainter old) => old.dusk != dusk;
}

/// The folder a file lies in, as its line says it under a list's [head]:
/// under the name of the one folder that was chosen, what comes after
/// that name ("Day 1"; nothing for a file right in it); without such a
/// head, the folder whole.
String folderUnder(String? folder, String? head) {
  if (folder == null) return '';
  if (head == null) return folder;
  if (folder == head) return '';
  return folder.startsWith('$head/')
      ? folder.substring(head.length + 1)
      : folder;
}

/// The one folder all the files that lie in a folder were chosen with, or
/// `null` when none lies in a folder, or they come from several.
String? folderHead(List<FileView> files) {
  final tops = {
    for (final file in files)
      if (file.folder case final folder?) folder.split('/').first,
  };
  return tops.length == 1 ? tops.single : null;
}

/// A file's [name] on at most [lines] lines (as many as it needs, without
/// them). One that is too long loses its middle, because its end says as
/// much as its beginning: "Screenshot_2026-11-20-…labs-edit.jpg". What is
/// said aloud is the whole name.
class ShortName extends StatelessWidget {
  const ShortName(
    this.name, {
    super.key,
    required this.lines,
    required this.style,
    this.textKey,
  });

  final String name;
  final int? lines;
  final TextStyle style;

  /// The key of the words themselves.
  final Key? textKey;

  /// How many letters of the end stay: fewer where one line is all.
  static int _endOf(int lines) => lines > 1 ? 12 : 8;

  /// What looks like more dots beside the three that stand for the middle.
  static final _before = RegExp(r'[\s._-]+$');
  static final _after = RegExp(r'^[\s._-]+');

  @override
  Widget build(BuildContext context) {
    final lines = this.lines;
    if (lines == null) return Text(name, key: textKey, style: style);
    return LayoutBuilder(
      builder: (context, room) => Text(
        _shown(context, lines, room.maxWidth),
        key: textKey,
        style: style,
        maxLines: lines,
        overflow: TextOverflow.ellipsis,
        semanticsLabel: name,
      ),
    );
  }

  String _shown(BuildContext context, int lines, double width) {
    var style = DefaultTextStyle.of(context).style.merge(this.style);
    if (MediaQuery.boldTextOf(context)) {
      style = style.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    final painter = TextPainter(
      maxLines: lines,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    );
    bool fits(String words) {
      painter
        ..text = TextSpan(text: words, style: style)
        ..layout(maxWidth: width);
      return !painter.didExceedMaxLines;
    }

    try {
      if (fits(name)) return name;
      // Letters as they are seen, so that none is cut in two.
      final letters = name.characters;
      // Little to take out: the line itself ends it where the room does.
      final last = _endOf(lines);
      if (letters.length <= last * 2) return name;
      final end = '${letters.takeLast(last)}'.replaceFirst(_after, '');
      String cut(int kept) =>
          '${'${letters.take(kept)}'.replaceFirst(_before, '')}…$end';
      // The most of the beginning that fits.
      var least = 1;
      var most = letters.length - last - 1;
      while (least < most) {
        final middle = (least + most + 1) ~/ 2;
        fits(cut(middle)) ? least = middle : most = middle - 1;
      }
      return cut(least);
    } finally {
      painter.dispose();
    }
  }
}

/// One file's row of a list of files (`.fileLine`): its picture, its
/// name and, under it, the folder it lies in ([folder], on a line of its
/// own, where it has one) and what else is said of it ([detail]: its
/// size, and the day it was changed: "18 MB · Dec 12, 2026"). With
/// [onLeaveOut] it has the round cross that leaves it out.
///
/// [place] is the row's place in the list as it is shown, from 0: its
/// keys on the screen are `file-row-<place>`, `file-name-<place>`,
/// `file-folder-<place>` and `leave-out-<place>`.
class FileRow extends StatelessWidget {
  const FileRow({
    super.key,
    required this.place,
    required this.name,
    required this.detail,
    this.folder = '',
    this.source,
    this.indent = 0,
    this.onLeaveOut,
    this.leaveOutLabel,
    this.good,
    this.note,
    this.checked,
    this.onCheck,
    this.checkLabel,
    this.nameLines,
    this.onView,
    this.viewLabel = '',
  });

  /// Shows the file in full size: a sign of its own before the checkbox
  /// ([ViewSign]), which [viewLabel] names for a screen reader. Only a row
  /// that is ticked has it.
  final VoidCallback? onView;
  final String viewLabel;

  /// The most lines the name may take, where files are looked through and
  /// not checked one by one: a longer one loses its middle ([ShortName]).
  /// Without it every name is whole.
  final int? nameLines;

  /// Under the name, with a green check: "Already on MacBook Pro".
  final String? good;

  /// One more quiet line under that: the name a copy would get.
  final String? note;

  /// With a value the row has a checkbox at its end and the whole row
  /// turns it ([onCheck]); [checkLabel] is what a screen reader calls
  /// it ("Include Coast.mov").
  final bool? checked;
  final ValueChanged<bool>? onCheck;
  final String? checkLabel;

  final int place;
  final String name;
  final String detail;
  final String folder;

  /// Where the file can be read, for a picture of its own ([FileThumb]).
  final String? source;

  /// How far in the row stands: a file under its folder, in a tree.
  final double indent;
  final VoidCallback? onLeaveOut;

  /// What the cross says it does: "Don't send Beach.jpg".
  final String? leaveOutLabel;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final leave = onLeaveOut;
    final quiet = TextStyle(fontSize: 13.5, height: 1.4, color: p.muted);
    final checked = this.checked;
    if (checked == null) return _row(context, p, leave, quiet);
    final row = Semantics(
      container: true,
      checked: checked,
      label: checkLabel,
      onTap: onCheck == null ? null : () => onCheck!(!checked),
      child: ExcludeSemantics(
        child: InkWell(
          key: ValueKey('pick-$place'),
          onTap: onCheck == null ? null : () => onCheck!(!checked),
          child: _row(context, p, leave, quiet),
        ),
      ),
    );
    final view = onView;
    if (view == null) return row;
    final over = _signOver(context);
    return Stack(
      children: [
        row,
        // A button of its own, in the room the row leaves for it.
        Positioned(
          top: 0,
          right: over ? _sides + (_box - ViewSign.side) / 2 : _sides + _box + 2,
          bottom: 0,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ViewSign(
                key: ValueKey('file-view-$place'),
                label: viewLabel,
                onPressed: view,
              ),
              if (over) const SizedBox(height: _box),
            ],
          ),
        ),
      ],
    );
  }

  /// The room at the end of a row, and how large its checkbox is.
  static const double _sides = 13;
  static const double _box = 22;

  /// With large text the sign that shows the file stands over the
  /// checkbox, not beside it: the names need the width, and the row is
  /// high enough.
  static bool _signOver(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(16) >= 22;

  Widget _row(
    BuildContext context,
    Palette p,
    VoidCallback? leave,
    TextStyle quiet,
  ) {
    return Padding(
      key: ValueKey('file-row-$place'),
      padding: EdgeInsets.fromLTRB(
        11 + indent,
        8,
        leave == null ? _sides : 4,
        8,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 41),
        child: Row(
          children: [
            FileThumb(name, source: source),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShortName(
                    name,
                    lines: nameLines,
                    textKey: ValueKey('file-name-$place'),
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.28,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.34,
                      color: p.ink,
                    ),
                  ),
                  if (folder.isNotEmpty)
                    Text(
                      folder,
                      key: ValueKey('file-folder-$place'),
                      style: quiet,
                    ),
                  Text(detail, style: quiet),
                  if (good case final good?)
                    Row(
                      key: ValueKey('file-good-$place'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 3, right: 5),
                          child: ExcludeSemantics(
                            child: SymbolIcon(
                              Symbol.checkCircle,
                              size: 14,
                              color: p.good,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            good,
                            style: quiet.copyWith(
                              color: p.good,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (note case final note?)
                    Text(note, key: ValueKey('file-note-$place'), style: quiet),
                ],
              ),
            ),
            if (checked != null) ...[
              if (onView != null && !_signOver(context))
                const SizedBox(width: ViewSign.side - 6),
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Column(
                  children: [
                    if (onView != null && _signOver(context))
                      const SizedBox(height: ViewSign.side),
                    PlanCheckbox(on: checked!),
                  ],
                ),
              ),
            ],
            if (leave != null)
              IconButton(
                key: ValueKey('leave-out-$place'),
                tooltip: leaveOutLabel,
                onPressed: leave,
                icon: Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: p.paper,
                    shape: BoxShape.circle,
                  ),
                  child: SymbolIcon(Symbol.close, size: 18, color: p.ink),
                ),
                style: IconButton.styleFrom(
                  fixedSize: const Size(48, 48),
                  minimumSize: const Size(48, 48),
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The sign with the two arrows: shows a file over the whole screen, to
/// see what it is. Over a picture ([over]) it stands on a shade of its
/// own.
class ViewSign extends StatelessWidget {
  const ViewSign({
    super.key,
    required this.label,
    required this.onPressed,
    this.over = false,
  });

  /// How wide and high it answers a tap.
  static const double side = 44;

  final String label;
  final VoidCallback onPressed;
  final bool over;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final sign = SymbolIcon(
      Symbol.expand,
      size: over ? 17 : 20,
      color: over ? Colors.white : p.accent,
    );
    // Said once to a screen reader, as the button's name.
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: IconButton(
        onPressed: onPressed,
        icon: Semantics(
          label: label,
          child: !over
              ? sign
              : Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: Color(0x99000000),
                    shape: BoxShape.circle,
                  ),
                  child: sign,
                ),
        ),
        style: IconButton.styleFrom(
          fixedSize: const Size.square(side),
          minimumSize: const Size.square(side),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
        ),
      ),
    );
  }
}

/// One file as a square, where several stand in a row: its picture,
/// [side] wide and high, and under it its name and what is said of it, a
/// line each. A tap anywhere turns its tick; the sign in the corner of the
/// picture shows it in full size.
///
/// A photo is the photo itself, read as large as it is shown; another
/// kind, and one that cannot be drawn, has its sign ([FileThumb]).
class FileSquare extends StatelessWidget {
  const FileSquare({
    super.key,
    required this.place,
    required this.name,
    required this.detail,
    required this.source,
    required this.side,
    required this.checked,
    required this.onCheck,
    required this.checkLabel,
    required this.onView,
    required this.viewLabel,
  });

  /// The file's place among the files, from 0: its picture's key is
  /// `square-picture-<place>`.
  final int place;
  final String name;
  final String detail;
  final String source;
  final double side;
  final bool checked;
  final ValueChanged<bool> onCheck;
  final String checkLabel;
  final VoidCallback onView;
  final String viewLabel;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    void turn() => onCheck(!checked);
    return Stack(
      children: [
        Semantics(
          container: true,
          checked: checked,
          label: checkLabel,
          onTap: turn,
          child: ExcludeSemantics(
            child: Material(
              color: checked ? p.tint : p.surface,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: checked ? p.accent : p.line,
                  width: checked ? 2.5 : 1,
                ),
              ),
              child: InkWell(
                onTap: turn,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      key: ValueKey('square-picture-$place'),
                      height: side,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _picture(context, p),
                          Positioned(
                            top: 9,
                            right: 9,
                            child: PlanCheckbox(on: checked),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(9, 7, 9, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ShortName(
                            name,
                            lines: 1,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.28,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.2,
                              color: p.ink,
                            ),
                          ),
                          Text(
                            detail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.4,
                              color: p.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        // The disc stands as far from the corner as the checkbox.
        Positioned(
          top: side - ViewSign.side - 2,
          right: 2,
          child: ViewSign(label: viewLabel, onPressed: onView, over: true),
        ),
      ],
    );
  }

  Widget _picture(BuildContext context, Palette p) {
    final sign = ColoredBox(
      color: p.soft,
      child: Center(
        child: SizedBox(
          width: side * 0.44,
          height: side * 0.4,
          child: FittedBox(child: FileThumb(name)),
        ),
      ),
    );
    if (fileKind(name) != FileKind.image) return sign;
    final dots = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0);
    return Image(
      image: ResizeImage(
        FileImage(File(source)),
        width: (side * dots).round(),
        policy: ResizeImagePolicy.fit,
      ),
      fit: BoxFit.cover,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      frameBuilder: (context, child, frame, atOnce) =>
          frame == null && !atOnce ? sign : child,
      errorBuilder: (context, _, _) => sign,
    );
  }
}

/// The rows of a review or of a question in one card (`.sheet`), which
/// scroll inside it by themselves, with a thin bar at the side that says
/// how far: what stands round the card stays where it is. A row is made
/// when it comes into view, so a list of thousands costs no more than a
/// list of twenty.
///
/// A list of up to [kHug] rows is as high as its rows where it has the
/// room; a longer one takes all the room it is given.
class FileList extends StatefulWidget {
  const FileList({
    super.key,
    required this.count,
    required this.rowBuilder,
    this.controller,
    this.label,
    this.lines = true,
  });

  /// Whether a line stands between two rows.
  final bool lines;

  final int count;
  final IndexedWidgetBuilder rowBuilder;
  final ScrollController? controller;

  /// What a screen reader calls the list.
  final String? label;

  /// Up to how many rows a list is laid out whole, to be as high as they
  /// are.
  static const int kHug = 40;

  @override
  State<FileList> createState() => _FileListState();
}

class _FileListState extends State<FileList> {
  ScrollController? _own;
  ScrollController get _scroll =>
      widget.controller ?? (_own ??= ScrollController());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      container: true,
      label: widget.label,
      child: TxCard(
        child: Material(
          type: MaterialType.transparency,
          child: ScrollConfiguration(
            // The one bar is this list's own.
            behavior: ScrollConfiguration.of(context)
                .copyWith(scrollbars: false),
            child: Scrollbar(
              controller: _scroll,
              thumbVisibility: true,
              child: ListView.builder(
                key: const ValueKey('file-list'),
                controller: _scroll,
                primary: false,
                shrinkWrap: widget.count <= FileList.kHug,
                padding: EdgeInsets.zero,
                itemCount: widget.count,
                itemBuilder: (context, i) => Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (i > 0 && widget.lines)
                      Divider(height: 1, thickness: 1, color: p.line),
                    widget.rowBuilder(context, i),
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

/// The last row of a list that does not name every file: "and 3 more".
class MoreRow extends StatelessWidget {
  const MoreRow(this.words, {super.key});

  final String words;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      key: const ValueKey('file-rows-more'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          words,
          style: TextStyle(fontSize: 14, height: 1.36, color: p.muted),
        ),
      ),
    );
  }
}

/// The row over the list of a review that sorts it (`orderBar` in the
/// design): [label] ("Sort by") and one button for each of [choices], in
/// a soft bar; the one that is chosen is raised, and says with an arrow
/// which way it runs. Where the words do not fit one line the bar stands
/// under the label, and where they do not fit the bar either, one under
/// the other.
///
/// A screen reader hears each button with whether it is chosen and, of
/// the chosen one, which way it runs ([saidOf]); and, when the order
/// changes, [said] once.
class SortRow extends StatelessWidget {
  const SortRow({
    super.key,
    required this.label,
    required this.choices,
    required this.order,
    required this.wordOf,
    required this.saidOf,
    required this.onChoose,
    this.said = '',
  });

  final String label;
  final List<ReviewSort> choices;
  final ReviewOrder order;
  final String Function(ReviewSort by) wordOf;
  final String Function(ReviewOrder order) saidOf;
  final void Function(ReviewSort by) onChoose;
  final String said;

  static const _word = TextStyle(
    fontSize: 14,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
  );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final labelStyle = TextStyle(
      fontSize: 14,
      height: 1.3,
      fontWeight: FontWeight.w600,
      color: p.muted,
    );
    return Padding(
      key: const ValueKey('sort-row'),
      padding: const EdgeInsets.only(bottom: 12),
      child: LayoutBuilder(
        builder: (context, box) {
          double wide(String words, TextStyle style) =>
              textWidths(context, words, style).line;
          // Each button: its word, 13 at each side, and room for the
          // arrow, whichever is chosen.
          final each = [
            for (final by in choices) wide(wordOf(by), _word) + 26 + 20,
          ];
          final bar = each.fold(0.0, (all, one) => all + one) + 6;
          final beside = wide(label, labelStyle) + 14 + bar <= box.maxWidth;
          final inLine = bar <= box.maxWidth;
          Widget button(ReviewSort by) {
            final chosen = by == order.by;
            return _SortButton(
              key: ValueKey('sort-${by.name}'),
              word: wordOf(by),
              style: _word,
              chosen: chosen,
              arrow: !chosen || by == ReviewSort.original
                  ? null
                  : order.reversed
                  ? Symbol.arrowUp
                  : Symbol.arrowDown,
              value: chosen && by != ReviewSort.original ? saidOf(order) : null,
              onTap: () => onChoose(by),
            );
          }

          final buttons = Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: p.soft,
              borderRadius: BorderRadius.circular(13),
            ),
            child: inLine
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [for (final by in choices) button(by)],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [for (final by in choices) button(by)],
                  ),
          );
          final words = Text(label, style: labelStyle);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // What changed, for a screen reader: a line that is not
              // seen.
              Semantics(
                key: const ValueKey('sort-announce'),
                liveRegion: true,
                label: said,
                child: const SizedBox(height: 0, width: double.infinity),
              ),
              if (beside)
                Row(children: [words, const Spacer(), buttons])
              else ...[
                words,
                const SizedBox(height: 7),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: inLine ? null : 1,
                  child: inLine
                      ? buttons
                      : SizedBox(width: box.maxWidth, child: buttons),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _SortButton extends StatefulWidget {
  const _SortButton({
    super.key,
    required this.word,
    required this.style,
    required this.chosen,
    required this.arrow,
    required this.value,
    required this.onTap,
  });

  final String word;
  final TextStyle style;
  final bool chosen;
  final Symbol? arrow;
  final String? value;
  final VoidCallback onTap;

  @override
  State<_SortButton> createState() => _SortButtonState();
}

class _SortButtonState extends State<_SortButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final chosen = widget.chosen;
    final ink = chosen ? p.fileInk : p.muted;
    final ring =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return Semantics(
      button: true,
      selected: chosen,
      label: widget.word,
      value: widget.value,
      child: Material(
        color: chosen ? p.surface : Colors.transparent,
        elevation: chosen ? 1 : 0,
        shadowColor: const Color(0x330F3453),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: ring ? BorderSide(color: p.ink, width: 2) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (focused) => setState(() => _focused = focused),
          child: ExcludeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        widget.word,
                        style: widget.style.copyWith(color: ink),
                      ),
                    ),
                    if (widget.arrow case final arrow?) ...[
                      const SizedBox(width: 4),
                      SymbolIcon(
                        arrow,
                        key: ValueKey(
                          arrow == Symbol.arrowUp
                              ? 'sort-arrow-up'
                              : 'sort-arrow-down',
                        ),
                        size: 15,
                        color: ink,
                      ),
                    ],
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

/// The row of a folder in the tree of a question ([offerRows]): the
/// picture of a folder, where it
/// lies ([name]: `Trip/Day 1`) and how many files it has ([count]).
class FileTreeFolder extends StatelessWidget {
  const FileTreeFolder({super.key, required this.name, required this.count});

  final String name;
  final String count;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(11, 9, 13, 9),
        child: Row(
          children: [
            SizedBox(
              width: 41,
              child: ExcludeSemantics(
                child: SymbolIcon(Symbol.folder, size: 28, color: p.fileInk),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.28,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.3,
                      color: p.ink,
                    ),
                  ),
                  Text(
                    count,
                    style: TextStyle(fontSize: 13, height: 1.4, color: p.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One row of the list of a question about incoming files: a folder
/// with how many files it has ([count]), or a file ([file], with its
/// [place] among the files), further in when it lies in a folder.
class OfferRow {
  const OfferRow.folder(String this.folder, int this.count)
    : file = null,
      place = 0,
      inside = false;
  const OfferRow.file(FileView this.file, this.place, {required this.inside})
    : folder = null,
      count = null;

  final String? folder;
  final int? count;
  final FileView? file;
  final int place;
  final bool inside;

  /// How far a file stands in under its folder.
  static const double indent = 22;
}

/// The [files] of a question as rows: where the sender said where each
/// lies, a tree, each folder a row with its files under it, the folders
/// in the order their first file comes in, and a file that lies in no
/// folder where it comes; else each file a row.
List<OfferRow> offerRows(List<FileView> files) {
  // The files of each folder together, where the folder's first file
  // comes; a file in no folder is a group of its own.
  final groups = <(String?, List<FileView>)>[];
  final at = <String, int>{};
  for (final file in files) {
    final folder = file.folder;
    if (folder == null) {
      groups.add((null, [file]));
    } else if (at[folder] case final place?) {
      groups[place].$2.add(file);
    } else {
      at[folder] = groups.length;
      groups.add((folder, [file]));
    }
  }
  var place = 0;
  return [
    for (final (folder, inside) in groups) ...[
      if (folder != null) OfferRow.folder(folder, inside.length),
      for (final file in inside)
        OfferRow.file(file, place++, inside: folder != null),
    ],
  ];
}

/// The folder that was chosen, over the list of its files (`.path`): the
/// picture of a folder, its [name] and what it is ("Folder").
class FolderHead extends StatelessWidget {
  const FolderHead({super.key, required this.name, required this.kind});

  final String name;
  final String kind;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 19),
      child: Row(
        children: [
          ExcludeSemantics(
            child: SymbolIcon(Symbol.folder, size: 36, color: p.fileInk),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.28,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.34,
                    color: p.ink,
                  ),
                ),
                Text(
                  kind,
                  style: TextStyle(fontSize: 13.5, height: 1.4, color: p.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A short line that says what just happened on a page, or what went
/// wrong ([bad]); a screen reader hears it when it changes. Empty, it
/// takes no room.
class StatusNote extends StatelessWidget {
  const StatusNote(this.text, {super.key, this.bad = false});

  final String? text;
  final bool bad;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = this.text;
    return Semantics(
      liveRegion: true,
      child: text == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                text,
                key: const ValueKey('status-note'),
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: bad ? p.danger : p.muted,
                ),
              ),
            ),
    );
  }
}

/// The square of a checkbox as the design draws it: the accent with a
/// white check when [on], a line round nothing when not. It takes no
/// tap itself: the row it stands in does.
class PlanCheckbox extends StatelessWidget {
  const PlanCheckbox({super.key, required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: on ? p.accent : p.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: on ? p.accent : p.muted, width: 1.5),
      ),
      child: on ? SymbolIcon(Symbol.check, size: 15, color: p.onAccent) : null,
    );
  }
}
