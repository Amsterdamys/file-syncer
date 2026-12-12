import 'dart:async';

import 'package:flutter/material.dart';

import 'design.dart';
import 'l10n.dart';
import 'parts.dart';
import 'popups.dart';
import 'sheets.dart';
import 'shell.dart';
import 'symbols.dart';
import 'transfer.dart';
import 'transfer_parts.dart';

/// The question about incoming files and a received text, shown inside the
/// app: sheets at the bottom of a phone, boxes in the middle of a
/// computer's window. For a device whose system has no pop-up of its own
/// for them.
class InApp {
  InApp(this.navigator);

  /// The app's navigator, to put the boxes over whatever is showing.
  final GlobalKey<NavigatorState> navigator;

  /// The route of the question that is open now, if any.
  Route<bool>? _ask;

  /// Completes the [ask] of the question that is open now with its answer.
  Completer<bool>? _answered;

  /// The route of the received text that is open now, if any.
  Route<TextAction>? _text;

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
      builder: (context) => PopScope(
        canPop: false,
        // It opens by itself, over whatever the user was doing: a stray tap
        // on Save or Decline would act on someone else's files.
        child: Steady(
          mark: request,
          builder: (context, late) => TransferScaffold(
            title: s.askTitle,
            meta: s.batchMeta(request.count, request.bytes, perDevice: false),
            body: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionHead(s.fromHeading),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: NameChip(request.from),
                  ),
                ],
              ),
              if (request.files.isNotEmpty)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionHead(s.filesHeading),
                    PlainFileList(
                      files: [
                        for (final file in request.files)
                          FileView(name: file.name, bytes: file.bytes),
                      ],
                      s: s,
                    ),
                  ],
                ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [SectionHead(s.saveToHeading), FolderLine(folder)],
              ),
            ],
            actions: [
              TxButton(label: s.decline, onPressed: late(() => answer(false))),
              TxButton(
                label: s.save,
                kind: AppButtonKind.primary,
                symbol: Symbol.download,
                onPressed: late(() => answer(true)),
              ),
            ],
          ),
        ),
      ),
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

  /// Shows a [text] that arrived from the device named [from]; completes
  /// with the button that was chosen, which also closes the box.
  Future<TextAction> showText({
    required String from,
    required String text,
    required Strings s,
  }) async {
    final state = navigator.currentState;
    if (state == null) return TextAction.close;
    final phone = Device.phoneOf(state.context);
    final Route<TextAction> route;
    if (phone) {
      // Only its buttons close it; Back counts as Close.
      route = pageRoute<TextAction>(
        state.context,
        builder: (context) => AuxPage(
          title: s.receivedTextTitle,
          backLabel: MaterialLocalizations.of(context).backButtonTooltip,
          // The way back is Close.
          onBack: () => Navigator.of(context).pop(TextAction.close),
          // The whole page scrolls: the byline, the quote and the buttons,
          // as the design's `.aux` page does.
          body: [
            _Byline(s.fromDevice(from)),
            _Quote(text),
            for (final (label, symbol, kind, action) in [
              (s.copy, Symbol.copy, AppButtonKind.primary, TextAction.copy),
              (s.saveAsFile, Symbol.file, AppButtonKind.base, TextAction.save),
              (s.close, null, AppButtonKind.quiet, TextAction.close),
            ])
              Padding(
                padding: const EdgeInsets.only(top: 9),
                child: TxButton(
                  label: label,
                  kind: kind,
                  symbol: symbol,
                  onPressed: () => Navigator.of(context).pop(action),
                ),
              ),
          ],
        ),
      );
    } else {
      route = panelRoute<TextAction>(
        state.context,
        dismissible: false,
        builder: (context) => Panel(
          title: s.textTitle(from),
          actions: [
            AppButton(
              label: s.copy,
              kind: AppButtonKind.primary,
              symbol: Symbol.copy,
              onPressed: () => Navigator.of(context).pop(TextAction.copy),
            ),
            AppButton(
              label: s.saveAsFile,
              onPressed: () => Navigator.of(context).pop(TextAction.save),
            ),
          ],
          aside: AppButton(
            label: s.close,
            kind: AppButtonKind.quiet,
            onPressed: () => Navigator.of(context).pop(TextAction.close),
          ),
          child: _Message(text),
        ),
      );
    }
    _text = route;
    final clicked = await state.push(route);
    if (identical(_text, route)) _text = null;
    return clicked ?? TextAction.close;
  }

  /// Answers the open text as if [action] had been tapped in its box,
  /// wherever it lies among the boxes; nothing when none is open.
  void answerText(TextAction action) {
    final route = _text;
    if (route == null || !route.isActive) return;
    _text = null;
    navigator.currentState?.removeRoute(route, action);
  }
}

/// Who a text is from, under the page's heading, as the design's
/// `.aux-byline`: the device mark and the name in bold.
class _Byline extends StatelessWidget {
  const _Byline(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 13),
      child: Row(
        children: [
          BrandMark(size: 19, color: p.ink),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 15,
                height: 1.3,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A text that arrived, on a phone's page, as the design's `blockquote`:
/// a card with a bar of the accent at its start, to select from.
class _Quote extends StatelessWidget {
  const _Quote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border.all(color: p.line),
        borderRadius: BorderRadius.circular(9),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(17),
              child: SizedBox(
                width: double.infinity,
                child: SelectableText(
                  text,
                  style: TextStyle(fontSize: 18, height: 1.5, color: p.ink),
                ),
              ),
            ),
            PositionedDirectional(
              start: 0,
              top: 0,
              bottom: 0,
              width: 3,
              child: ColoredBox(color: p.accent),
            ),
          ],
        ),
      ),
    );
  }
}

/// A text that arrived, in a computer's box, as the design's
/// `.dp-message-body blockquote`. A long one scrolls inside its box, so
/// the buttons under it stay in reach.
class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      constraints: const BoxConstraints(maxHeight: 260),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.paper,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: p.line),
      ),
      child: Scrollbar(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: SizedBox(
            width: double.infinity,
            child: SelectableText(
              text,
              style: TextStyle(fontSize: 14, height: 1.55, color: p.ink),
            ),
          ),
        ),
      ),
    );
  }
}
