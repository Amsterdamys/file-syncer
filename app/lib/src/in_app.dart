import 'dart:async';

import 'package:flutter/material.dart';

import 'design.dart';
import 'l10n.dart';
import 'own_bar.dart';
import 'popups.dart';
import 'sheets.dart';
import 'shell.dart';
import 'symbols.dart';
import 'tide_page.dart';
import 'transfer.dart';
import 'transfer_parts.dart';

/// The page that stays while what was chosen, or shared, is copied for
/// sending: a video of some length takes a while, and nothing else would
/// show that the tap was heard. It cannot be left but by its one button,
/// [onCancel], which gives the copying up, and by Android's Back, which
/// does the same; who opened the page takes it away.
Route<void> preparingRoute(
  BuildContext context,
  Strings s, {
  required VoidCallback onCancel,
}) => pageRoute<void>(
  context,
  // Android's Back is the page's one button; the page stays until who
  // opened it takes it away.
  builder: (context) => LeaveScope(
    leaves: false,
    onLeave: onCancel,
    child: StepScaffold(
      cancelLabel: s.cancel,
      onCancel: onCancel,
      escapeCancels: false,
      title: s.preparingTitle,
      body: [
        Padding(
          padding: const EdgeInsets.only(top: 17),
          child: Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Palette.of(context).accent,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  s.preparingFiles,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: Palette.of(context).muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  ),
);

/// The question about incoming files and a received text, shown inside the
/// app, each as a whole page, on every system.
class InApp {
  InApp(this.navigator);

  /// The app's navigator, to put the boxes over whatever is showing.
  final GlobalKey<NavigatorState> navigator;

  /// The route of the question that is open now, if any.
  Route<bool>? _ask;

  /// Completes the [ask] of the question that is open now with its answer.
  Completer<bool>? _answered;

  /// The received texts that are open now, the newest, which lies over
  /// the others, last.
  final _texts = <_OpenText>[];

  /// Whether the app has anything to show a box on yet.
  bool get ready => navigator.currentState != null;

  /// Asks whether to save the files of [request], which would go to
  /// [folder] (as the user knows it). `true` is Save; `false` is Decline,
  /// or the question was closed with [answer]. One question at a time: a
  /// new one answers the one before it with no.
  Future<bool> ask(
    Incoming request,
    Strings s, {
    required String folder,
  }) async {
    final state = navigator.currentState;
    if (state == null) return false;
    answer(false);
    final answered = _answered = Completer<bool>();
    final route = _ask = pageRoute<bool>(
      state.context,
      // It stays until it is answered.
      builder: (context) =>
          OfferPage(request: request, s: s, folder: folder, onAnswer: answer),
    );
    unawaited(
      state.push(route).then((save) {
        if (!answered.isCompleted) answered.complete(save ?? false);
      }),
    );
    final save = await answered.future;
    if (identical(_ask, route)) _ask = null;
    return save;
  }

  /// Answers the open question, wherever it lies among the boxes; nothing
  /// when none is open.
  ///
  /// After Save the page of the files that come takes the question's
  /// place: the question stays until that page has come over it, and goes
  /// then, unseen, so that home never shows between the two. When nothing
  /// comes over it by the next frame, it goes at once.
  void answer(bool save) {
    final route = _ask;
    final state = navigator.currentState;
    if (route == null || !route.isActive || state == null) return;
    _ask = null;
    final answered = _answered;
    _answered = null;
    // How far the page that comes over it has come.
    final cover = route is ModalRoute<bool> ? route.secondaryAnimation : null;
    if (!save || cover == null) {
      state.removeRoute(route, save);
      return;
    }
    answered?.complete(true);
    var gone = false;
    late final AnimationStatusListener covered;
    void leave() {
      if (gone) return;
      gone = true;
      cover.removeStatusListener(covered);
      if (route.isActive) state.removeRoute(route, true);
    }

    // Over it entirely, or taken away again before it was.
    covered = (status) {
      if (status.isCompleted || status.isDismissed) leave();
    };
    cover.addStatusListener(covered);
    // Nothing came over it, or what came does not come in over it.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (route.isCurrent || !cover.isAnimating) leave();
      })
      ..scheduleFrame();
  }

  /// Shows a [text] that arrived from the device named [from], on a page
  /// that stays until it is closed; completes then. Copy and Save as file
  /// there call [copy] (whether it went) and [save] (the name of the file
  /// it wrote, `null` when it could not), and the page says how it went.
  ///
  /// A text that is open already stays, under the new one: closing the
  /// new one shows it again. When [gone] completes, the page goes from
  /// wherever it lies.
  Future<void> showText({
    required String from,
    required String text,
    required Strings s,
    required Future<bool> Function() copy,
    required Future<String?> Function() save,
    required Future<void> gone,
  }) async {
    final state = navigator.currentState;
    if (state == null) return;
    final open = _OpenText(copy);
    final over = _texts.isNotEmpty;
    final route = open.route = pageRoute<void>(
      state.context,
      builder: (context) => ReceivedTextPage(
        from: from,
        text: text,
        s: s,
        copy: copy,
        save: save,
        over: over,
        onClose: () => _closeText(open),
      ),
    );
    _texts.add(open);
    unawaited(gone.then((_) => _closeText(open)));
    await state.push(route);
    _texts.remove(open);
  }

  void _closeText(_OpenText open) {
    if (!_texts.remove(open) || !open.route.isActive) return;
    navigator.currentState?.removeRoute(open.route);
  }

  /// Copies the newest open text and closes its page, wherever it lies
  /// among the pages, as Copy of its notification does while the app is
  /// not on the screen; nothing when none is open. When the copy fails
  /// the page stays, for another try.
  Future<void> copyAndClose() async {
    final open = _texts.lastOrNull;
    if (open == null || !open.route.isActive) return;
    if (await open.copy()) _closeText(open);
  }
}

/// A received text that is open: its page, and what copies it.
class _OpenText {
  _OpenText(this.copy);

  final Future<bool> Function() copy;
  late final Route<void> route;
}

/// The question about incoming files, as a whole page: who sends, how
/// many files and what they come to, the files the sender listed (all
/// of them, in a card they scroll in by themselves, then how many more
/// it sends without a name), where they would be saved, and Decline and
/// Save: everything but the rows stays where it is. When the sender said where the files lie
/// (a folder was sent), each folder is a row with its files under it
/// ([offerRows]); a sender from before that lists plain names.
///
/// Its two buttons answer, and Android's Back, which declines; Escape does
/// not, and the bar has no way back. It opens by itself, over whatever
/// the user was doing, so the buttons and Back wait a moment before they
/// act ([Steady]).
class OfferPage extends StatelessWidget {
  const OfferPage({
    super.key,
    required this.request,
    required this.s,
    required this.folder,
    required this.onAnswer,
  });

  final Incoming request;
  final Strings s;

  /// The folder the files would go to, as the user knows it.
  final String folder;
  final void Function(bool save) onAnswer;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final rows = offerRows([
      for (final (i, file) in request.files.indexed)
        FileView(
          name: file.name,
          bytes: file.bytes,
          folder: file.folder,
          index: i,
          copy: file.copy,
        ),
    ]);
    // The sender checked first: the question says what is new, what
    // comes once more as a copy, and what stays out.
    final checked = request.checked;
    final quiet = TextStyle(fontSize: 13.5, height: 1.4, color: p.muted);
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                height: 1.3,
                fontWeight: FontWeight.w600,
                color: p.ink,
              ),
            ),
          ),
          if (value.isNotEmpty) ...[
            const SizedBox(width: 10),
            Text(value, style: TextStyle(fontSize: 14, color: p.muted)),
          ],
        ],
      ),
    );
    // What the sender sends and did not list by name.
    final rest = request.count - request.files.length;
    final more = rest > 0 && rows.isNotEmpty;
    return Steady(
      mark: request,
      // Android's Back declines, once the page has settled; the page stays
      // until it is answered.
      builder: (context, late) => LeaveScope(
        leaves: false,
        onLeave: late(() => onAnswer(false)),
        child: TidePage(
          title: checked
              ? s.saveChecked(request.newCount, request.copies)
              : s.askTitle,
          body: [
            Envelope(label: s.fromHeading, names: [request.from]),
            if (checked)
              Padding(
                key: const ValueKey('offer-plan'),
                padding: const EdgeInsets.only(bottom: 12),
                child: TxRows(
                  rows: [
                    if (request.newCount > 0)
                      line(s.newFilesTitle, s.size(request.newBytes)),
                    if (request.copies > 0)
                      line(s.numberedCopies, s.size(request.copyBytes)),
                    if (request.skipped > 0)
                      line(s.alreadyHereSkipped(request.skipped), ''),
                  ],
                ),
              )
            else
              CountLine(
                count: s.files(request.count),
                total: s.size(request.bytes),
              ),
          ],
          list: rows.isEmpty
              ? null
              : FileList(
                  count: rows.length + (more ? 1 : 0),
                  label: s.files(request.count),
                  rowBuilder: (context, i) {
                    if (i == rows.length) return MoreRow(s.moreFiles(rest));
                    final row = rows[i];
                    if (row.folder case final folder?) {
                      return FileTreeFolder(
                        key: ValueKey('folder-row-$folder'),
                        name: folder,
                        count: s.files(row.count!),
                      );
                    }
                    final file = row.file!;
                    return FileRow(
                      place: row.place,
                      name: file.name,
                      detail: [
                        s.size(file.bytes),
                        if (file.copy) s.copyMark,
                      ].join(' · '),
                      indent: row.inside ? OfferRow.indent : 0,
                    );
                  },
                ),
          after: [
            Padding(
              padding: EdgeInsets.only(top: rows.isEmpty ? 0 : 15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (checked && (request.copies > 0 || request.skipped > 0))
                    Text(
                      s.originalsUnchanged,
                      key: const ValueKey('offer-originals'),
                      style: quiet.copyWith(color: p.ink),
                    ),
                  Text(
                    s.saveToFolder(folder),
                    key: const ValueKey('offer-folder'),
                    style: quiet,
                  ),
                ],
              ),
            ),
          ],
          actions: [
            TideAction(
              label: s.decline,
              onPressed: late(() => onAnswer(false)),
            ),
            TideAction(
              label: checked ? s.accept : s.save,
              primary: true,
              symbol: Symbol.download,
              onPressed: late(() => onAnswer(true)),
            ),
          ],
        ),
      ),
    );
  }
}

/// A text that arrived, as a whole page: who it is from, the text in a
/// card to select from (a long one scrolls inside the card, so the
/// buttons stay in reach), **Copy** and **Save as file**, and Close.
///
/// Copy and Save act only when pressed, and the page stays: a line under
/// them says "Copied" or "Saved as NAME", or what went wrong, and the
/// text is still there for another try. Close, Back and Escape leave;
/// on a page that came [over] another text only after a moment
/// ([Steady]): the press may have been meant for that one, and a closed
/// text is lost.
class ReceivedTextPage extends StatefulWidget {
  const ReceivedTextPage({
    super.key,
    required this.from,
    required this.text,
    required this.s,
    required this.copy,
    required this.save,
    this.over = false,
    required this.onClose,
  });

  final String from;
  final String text;
  final Strings s;

  /// Puts the text on the clipboard; whether it did.
  final Future<bool> Function() copy;

  /// Writes the text into the receiving folder; the file's name, `null`
  /// when it could not be written.
  final Future<String?> Function() save;

  /// It came while another text was open.
  final bool over;
  final VoidCallback onClose;

  @override
  State<ReceivedTextPage> createState() => _ReceivedTextPageState();
}

class _ReceivedTextPageState extends State<ReceivedTextPage> {
  String? _note;
  bool _bad = false;

  /// While one of the two is at work, neither starts again.
  bool _busy = false;

  /// Runs while the button says that the text was copied.
  Timer? _copied;
  static const _copiedFor = Duration(milliseconds: 2500);

  @override
  void dispose() {
    _copied?.cancel();
    super.dispose();
  }

  Future<void> _act(Future<(String?, bool)> Function() what) async {
    if (_busy) return;
    _busy = true;
    (String?, bool) said;
    try {
      said = await what();
    } finally {
      _busy = false;
    }
    if (!mounted) return;
    _copied?.cancel();
    setState(() {
      _note = said.$1;
      _bad = said.$2;
      // Only a text that was copied has no line of its own.
      _copied = said.$1 != null
          ? null
          : Timer(_copiedFor, () => setState(() => _copied = null));
    });
  }

  Future<void> _copy() => _act(() async {
    final s = widget.s;
    bool done;
    try {
      done = await widget.copy();
    } catch (_) {
      done = false;
    }
    // The button says it, where the finger or the pointer is.
    return done ? (null, false) : (s.cantCopy, true);
  });

  Future<void> _save() => _act(() async {
    final s = widget.s;
    String? name;
    try {
      name = await widget.save();
    } catch (_) {
      name = null;
    }
    return name != null ? (s.savedAs(name), false) : (s.cantSave, true);
  });

  @override
  Widget build(BuildContext context) => Steady(
    mark: widget.text,
    builder: (context, late) =>
        _page(context, widget.over ? late(widget.onClose) : widget.onClose),
  );

  Widget _page(BuildContext context, VoidCallback close) {
    final s = widget.s;
    final p = Palette.of(context);
    final media = MediaQuery.of(context);
    // What the page holds besides the text: about 390; the card takes the
    // rest, and never less than a few lines.
    final most = (media.size.height - media.padding.vertical - 390).clamp(
      130.0,
      1e6,
    );
    return LeaveScope(
      onLeave: close,
      child: TidePage(
        title: s.receivedTextTitle,
        onBack: close,
        onEscape: close,
        body: [
          Envelope(label: s.fromHeading, names: [widget.from], text: true),
          Container(
            key: const ValueKey('received-text'),
            constraints: BoxConstraints(maxHeight: most.toDouble()),
            clipBehavior: Clip.antiAlias,
            decoration: Tide.card(p),
            child: OwnBar(
              builder: (context, scroll) => SingleChildScrollView(
                controller: scroll,
                primary: false,
                padding: const EdgeInsets.all(18),
                child: SizedBox(
                  width: double.infinity,
                  child: SelectableText(
                    widget.text,
                    style: TextStyle(fontSize: 18, height: 1.55, color: p.ink),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          ButtonRow(
            actions: [
              TideAction(
                key: const ValueKey('text-save'),
                label: s.saveAsFile,
                symbol: Symbol.save,
                back: p.textCard,
                front: p.textInk,
                onPressed: _save,
              ),
            ],
          ),
          StatusNote(_note, bad: _bad),
          Semantics(
            key: const ValueKey('copy-said'),
            liveRegion: true,
            label: _copied == null ? '' : s.copiedText,
            child: const SizedBox(height: 1),
          ),
        ],
        // Copy is what a text is opened for: the main button, beside Close.
        lead: 0.65,
        actions: [
          TideAction(label: s.close, onPressed: close),
          TideAction(
            key: const ValueKey('text-copy'),
            label: _copied == null ? s.copy : s.copiedText,
            symbol: _copied == null ? Symbol.copy : Symbol.check,
            primary: true,
            onPressed: _copy,
          ),
        ],
      ),
    );
  }
}
