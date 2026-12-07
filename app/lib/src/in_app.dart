import 'package:flutter/material.dart';

import 'design.dart';
import 'l10n.dart';
import 'popups.dart';
import 'sheets.dart';
import 'shell.dart';
import 'symbols.dart';
import 'transfer.dart';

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
    final route = _ask = panelRoute<bool>(
      state.context,
      // It stays until it is answered.
      dismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: Panel(
          title: s.askTitle,
          kicker: s.fromDevice(request.from),
          actions: [
            AppButton(
              label: s.save,
              kind: AppButtonKind.primary,
              symbol: Symbol.download,
              onPressed: () => answer(true),
            ),
            AppButton(label: s.decline, onPressed: () => answer(false)),
          ],
          child: _Offer(
            count: s.files(request.count),
            size: s.total(s.size(request.bytes)),
            folder: folder,
            files: [
              for (final file in request.files)
                FileView(name: file.name, bytes: file.bytes),
            ],
            s: s,
          ),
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
    final route = panelRoute<TextAction>(
      state.context,
      // Only its buttons close it; Back counts as Close.
      dismissible: false,
      builder: (context) => Panel(
        title: s.receivedTextTitle,
        kicker: s.fromDevice(from),
        actions: [
          AppButton(
            label: s.copy,
            kind: AppButtonKind.primary,
            symbol: Symbol.copy,
            onPressed: () => Navigator.of(context).pop(TextAction.copy),
          ),
          AppButton(
            label: s.saveAsFile,
            symbol: Symbol.file,
            onPressed: () => Navigator.of(context).pop(TextAction.save),
          ),
          AppButton(
            label: s.close,
            kind: AppButtonKind.quiet,
            onPressed: () => Navigator.of(context).pop(TextAction.close),
          ),
        ],
        child: _Message(text),
      ),
    );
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

/// What is offered in a question: how many files and how big, which
/// files when the sender listed them, and where they would be saved.
class _Offer extends StatelessWidget {
  const _Offer({
    required this.count,
    required this.size,
    required this.folder,
    required this.files,
    required this.s,
  });

  final String count;
  final String size;

  /// The files by name, or none when the sender did not list them.
  final List<FileView> files;
  final Strings s;

  /// The folder, as the device's file manager shows it.
  final String folder;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.line),
          ),
          child: Row(
            children: [
              Container(
                width: 45,
                height: 45,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.soft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SymbolIcon(Symbol.file, size: 24, color: p.ink),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      count,
                      style: TextStyle(
                        fontSize: phone ? 17 : 15,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                        color: p.ink,
                      ),
                    ),
                    Text(
                      size,
                      style: TextStyle(
                        fontSize: 12,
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
        if (files.isNotEmpty) ...[
          const SizedBox(height: 10),
          FileRows(files: files, s: s, arriving: true),
        ],
        const SizedBox(height: 11),
        Row(
          children: [
            SymbolIcon(Symbol.folder, size: 16, color: p.muted),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                folder,
                // A path reads from the left in every language.
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontSize: phone ? 14 : 13,
                  height: 1.42,
                  color: p.muted,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A text that arrived, to read and to select from. A long one scrolls
/// inside its box, so the buttons under it stay in reach.
class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final media = MediaQuery.of(context);
    final room = media.size.height - media.viewInsets.bottom;
    return Container(
      constraints: BoxConstraints(maxHeight: (room * 0.32).clamp(96, 420)),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: const BorderRadius.horizontal(
          left: Radius.circular(4),
          right: Radius.circular(12),
        ),
        border: Border.all(color: p.line),
      ),
      child: Stack(
        children: [
          Scrollbar(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 15, 16, 15),
              child: SizedBox(
                width: double.infinity,
                child: SelectableText(
                  text,
                  style: TextStyle(
                    fontSize: phone ? 17 : 14,
                    height: 1.5,
                    color: p.ink,
                  ),
                ),
              ),
            ),
          ),
          // The mark down the side that sets a message apart.
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 3,
            child: ColoredBox(color: p.accent),
          ),
        ],
      ),
    );
  }
}
