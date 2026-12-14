import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design.dart';
import 'file_names.dart';
import 'l10n.dart';
import 'parts.dart';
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
  const TideBar({super.key, this.title, this.onBack});

  final String? title;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final head = Masthead(
      title: title,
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
  const TideFoot({super.key, required this.actions, this.lead = 1});

  final List<TideAction> actions;
  final double lead;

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
        child: Device.phoneOf(context)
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
              ),
      ),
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
  });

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
    final bar = TideBar(title: barTitle, onBack: onBack);
    final column = Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: this.width),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            kTidePagePad,
            !phone && width >= 760 ? 28 : 19,
            kTidePagePad,
            19,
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
            ],
          ),
        ),
      ),
    );
    final foot = actions.isEmpty
        ? null
        : TideFoot(actions: actions, lead: actions.length == 2 ? 0.65 : 1);
    final page = Scaffold(
      backgroundColor: p.paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            bar,
            Expanded(child: SingleChildScrollView(child: column)),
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
class FileThumb extends StatelessWidget {
  const FileThumb(this.name, {super.key});

  final String name;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final kind = _thumbOf(name);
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
          color: const Color(0xFFFFEDEF),
          borderRadius: BorderRadius.circular(7),
        ),
        // The name of the format, the same in every language.
        child: const Text(
          'PDF',
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: 10,
            height: 1,
            fontWeight: FontWeight.w800,
            color: Color(0xFFBD3844),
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

/// The files of a review or of a question in one card (`.sheet` of
/// `.fileLine`): the picture of each, its name and, under it, the folder
/// it lies in (as [folderUnder] says it under [head]) and its size:
/// "Day 1 · 18 MB". With [onLeaveOut] each has the round cross that
/// leaves it out. A [more] stands as the last row: "and 3 more".
class FileRows extends StatelessWidget {
  const FileRows({
    super.key,
    required this.files,
    required this.s,
    this.head,
    this.onLeaveOut,
    this.more,
  });

  final List<FileView> files;
  final Strings s;
  final String? head;
  final void Function(int index)? onLeaveOut;
  final String? more;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final leave = onLeaveOut;
    Widget row(int i, FileView file) {
      final under = folderUnder(file.folder, head);
      return Padding(
        key: ValueKey('file-row-$i'),
        padding: EdgeInsets.fromLTRB(11, 8, leave == null ? 13 : 4, 8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 41),
          child: Row(
            children: [
              FileThumb(file.name),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      file.name,
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.28,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.34,
                        color: p.ink,
                      ),
                    ),
                    Text(
                      [
                        if (under.isNotEmpty) under,
                        s.size(file.bytes),
                      ].join(' · '),
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.4,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (leave != null)
                IconButton(
                  key: ValueKey('leave-out-$i'),
                  // Two files of one name are told apart by their folders.
                  tooltip: s.leaveOut(
                    file.folder == null
                        ? file.name
                        : '${file.folder}/${file.name}',
                  ),
                  onPressed: () => leave(i),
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

    return TxRows(
      rows: [
        for (final (i, file) in files.indexed) row(i, file),
        if (more case final more?)
          Padding(
            key: const ValueKey('file-rows-more'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                more,
                style: TextStyle(fontSize: 14, height: 1.36, color: p.muted),
              ),
            ),
          ),
      ],
    );
  }
}

/// One file's row of a list of files: its picture, its name and a line
/// under it.
Widget _fileRow(Palette p, String name, String under, {double indent = 0}) =>
    Padding(
      padding: EdgeInsets.fromLTRB(11 + indent, 8, 13, 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 41),
        child: Row(
          children: [
            FileThumb(name),
            const SizedBox(width: 10),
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
                    under,
                    style: TextStyle(
                      fontSize: 13.5,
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
    );

/// The row of a folder in a [FileTree]: the picture of a folder, where it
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

/// The files of a question whose sender said where each lies, as a tree
/// in one card: each folder a row ([FileTreeFolder]) with its files under
/// it, further in; the folders in the order their first file comes in,
/// and a file that lies in no folder where it comes. [counts] says how
/// many files a folder has in all, when not all of them are in [files]. A
/// [more] stands as the last row: "and 3 more".
class FileTree extends StatelessWidget {
  const FileTree({
    super.key,
    required this.files,
    required this.s,
    this.counts = const {},
    this.more,
  });

  final List<FileView> files;
  final Strings s;
  final Map<String, int> counts;
  final String? more;

  /// How far a file stands in under its folder.
  static const double indent = 22;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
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
    var row = 0;
    return TxRows(
      rows: [
        for (final (folder, inside) in groups) ...[
          if (folder != null)
            FileTreeFolder(
              key: ValueKey('folder-row-$folder'),
              name: folder,
              count: s.files(counts[folder] ?? inside.length),
            ),
          for (final file in inside)
            KeyedSubtree(
              key: ValueKey('file-row-${row++}'),
              child: _fileRow(
                p,
                file.name,
                s.size(file.bytes),
                indent: folder == null ? 0 : indent,
              ),
            ),
        ],
        if (more case final more?)
          Padding(
            key: const ValueKey('file-rows-more'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                more,
                style: TextStyle(fontSize: 14, height: 1.36, color: p.muted),
              ),
            ),
          ),
      ],
    );
  }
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

/// How many rows of files a question shows before it counts the rest:
/// six on a phone, and in a computer's window as many as its height has
/// room for, between four and twelve.
int offerCap(BuildContext context) {
  if (Device.phoneOf(context)) return 6;
  final height = MediaQuery.sizeOf(context).height;
  return math.max(4, math.min(12, ((height - 330) / 58).floor()));
}
