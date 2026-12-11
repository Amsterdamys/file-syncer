import 'package:flutter/material.dart';

import 'design.dart';
import 'l10n.dart';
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
    final route = _ask = pageRoute<bool>(
      state.context,
      // It stays until it is answered.
      builder: (context) => PopScope(
        canPop: false,
        child: TransferScaffold(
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
                  _Files([
                    for (final file in request.files)
                      FileView(name: file.name, bytes: file.bytes),
                  ], s),
                ],
              ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [SectionHead(s.saveToHeading), _Folder(folder)],
            ),
          ],
          actions: [
            TxButton(label: s.decline, onPressed: () => answer(false)),
            TxButton(
              label: s.save,
              kind: AppButtonKind.primary,
              symbol: Symbol.download,
              onPressed: () => answer(true),
            ),
          ],
        ),
      ),
    );
    final save = await state.push(route);
    if (identical(_ask, route)) _ask = null;
    return save ?? false;
  }

  /// Answers the open question, wherever it lies among the boxes; nothing
  /// when none is open.
  void answer(bool save) {
    final route = _ask;
    if (route == null || !route.isActive) return;
    _ask = null;
    navigator.currentState?.removeRoute(route, save);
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
        builder: (context) => TransferScaffold(
          title: s.receivedTextTitle,
          meta: s.fromDevice(from),
          body: [_Quote(text)],
          actions: [
            TxButton(
              label: s.copy,
              kind: AppButtonKind.primary,
              symbol: Symbol.copy,
              onPressed: () => Navigator.of(context).pop(TextAction.copy),
            ),
            TxButton(
              label: s.saveAsFile,
              symbol: Symbol.file,
              onPressed: () => Navigator.of(context).pop(TextAction.save),
            ),
            TxButton(
              label: s.close,
              onPressed: () => Navigator.of(context).pop(TextAction.close),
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

/// The files a question lists: a tile, the name and the size of each.
class _Files extends StatelessWidget {
  const _Files(this.files, this.s);

  final List<FileView> files;
  final Strings s;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final narrow = MediaQuery.sizeOf(context).width <= 350;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border.all(color: p.line),
        borderRadius: BorderRadius.circular(15),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Column(
          children: [
            for (final (i, file) in files.indexed) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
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
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A folder, as the design's `.tx-save-folder`: its sign and its name.
class _Folder extends StatelessWidget {
  const _Folder(this.folder);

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
    // At most 260 high, and less in a short window, so that the buttons
    // under it stay in sight.
    final room = MediaQuery.sizeOf(context).height;
    return Container(
      constraints: BoxConstraints(maxHeight: (room * 0.3).clamp(96, 260)),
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
