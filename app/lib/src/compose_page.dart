import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:screensync_protocol/protocol.dart';

import 'design.dart';
import 'l10n.dart';
import 'own_bar.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'tide_page.dart';

/// Opens the page where a text is written, in the language [s], for the
/// devices named [recipients], with [initial] already in it; the text as
/// typed on Send, `null` when the page was left: what was written there is
/// then given up.
Future<String?> showComposer(
  BuildContext context, {
  required Strings s,
  required List<String> recipients,
  required String initial,
}) => showPage<String>(
  context,
  builder: (_) => ComposePage(s: s, recipients: recipients, initial: initial),
);

/// Writing a text to send: who it goes to, a card with the field, **Paste**
/// and how long the text is, and Cancel and Send.
///
/// The clipboard is read only when **Paste** is pressed, never otherwise.
class ComposePage extends StatefulWidget {
  const ComposePage({
    super.key,
    required this.s,
    required this.recipients,
    required this.initial,
  });

  final Strings s;
  final List<String> recipients;
  final String initial;

  @override
  State<ComposePage> createState() => _ComposePageState();
}

/// What a phone's page holds besides the field: the bar, the title, who
/// it goes to, the card's head and foot, and the page's foot.
const _chrome = 400.0;

class _ComposePageState extends State<ComposePage> {
  late final _text = TextEditingController(text: widget.initial);
  final _focus = FocusNode();

  /// What Paste last had to say, when it put nothing in.
  String? _note;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_redraw);
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  /// Puts the clipboard's plain text in at the caret, or in place of what
  /// is selected; the caret then stands after it, in the field. With no
  /// text there, or when the system refuses, a line says so and nothing
  /// else changes.
  Future<void> _paste() async {
    final s = widget.s;
    String? got;
    var refused = false;
    try {
      got = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } on PlatformException {
      refused = true;
    } on MissingPluginException {
      refused = true;
    }
    if (!mounted) return;
    if (got == null || got.isEmpty) {
      setState(() => _note = refused ? s.clipboardRefused : s.nothingToPaste);
      return;
    }
    final value = _text.value;
    final chosen = value.selection;
    final start = chosen.isValid ? chosen.start : value.text.length;
    final end = chosen.isValid ? chosen.end : value.text.length;
    _text.value = TextEditingValue(
      text: value.text.replaceRange(start, end, got),
      selection: TextSelection.collapsed(offset: start + got.length),
    );
    _focus.requestFocus();
    setState(() => _note = null);
  }

  void _leave() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final p = Palette.of(context);
    final media = MediaQuery.of(context);
    final phone = Device.phoneOf(context);
    final tooLong = utf8.encode(_text.text).length > kMaxTextBytes;
    final blank = _text.text.trim().isEmpty;
    // The design draws the field 220 high on a phone and 150 in a
    // computer's window; with less room than the rest of the page leaves,
    // it shrinks, to 96 at the least.
    final room =
        media.size.height - media.viewInsets.bottom - media.padding.vertical;
    final height = (room - _chrome).clamp(96.0, phone ? 220.0 : 150.0);
    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(Tide.cardRadius),
        border: Border.all(color: _focus.hasFocus ? p.textInk : p.line),
        boxShadow: _focus.hasFocus
            ? [BoxShadow(color: p.textCard, spreadRadius: 3)]
            : p.shade,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 9, 12, 8),
            // Side by side; where the two words do not fit one line,
            // Paste stands under Message.
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 6,
              children: [
                Text(
                  s.message,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
                // A press on it is not a press beside the field: the field
                // keeps the keyboard, the caret and what is selected.
                TextFieldTapRegion(
                  child: _PasteButton(label: s.paste, onPressed: _paste),
                ),
              ],
            ),
          ),
          Divider(height: 1, thickness: 1, color: p.line),
          SizedBox(
            height: height,
            child: Semantics(
              container: true,
              label: s.message,
              child: OwnBar(
                builder: (context, scroll) => TextField(
                  controller: _text,
                  scrollController: scroll,
                  focusNode: _focus,
                  autofocus: true,
                  expands: true,
                  minLines: null,
                  maxLines: null,
                  textAlignVertical: TextAlignVertical.top,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  cursorColor: p.textInk,
                  onChanged: (_) => setState(() => _note = null),
                  style: TextStyle(fontSize: 17, height: 1.5, color: p.ink),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    hintText: s.textPlaceholder,
                    hintStyle: TextStyle(color: p.muted),
                    contentPadding: const EdgeInsets.fromLTRB(17, 15, 17, 6),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
            child: Text(
              s.characters(_text.text.characters.length),
              key: const ValueKey('character-count'),
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 13,
                height: 1.36,
                color: p.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
    return TidePage(
      title: s.sendTextTitle,
      onBack: _leave,
      onEscape: _leave,
      takesFocus: false,
      body: [
        Envelope(label: s.composeTo, names: widget.recipients, text: true),
        card,
        StatusNote(_note),
        if (tooLong) StatusNote(s.textTooLongHere, bad: true),
      ],
      actions: [
        TideAction(label: s.cancel, onPressed: _leave),
        TideAction(
          label: s.sendToCount(widget.recipients.length),
          primary: true,
          symbol: Symbol.send,
          back: p.textInk,
          onPressed: blank || tooLong
              ? null
              : () => Navigator.of(context).pop(_text.text),
        ),
      ],
    );
  }
}

/// **Paste**, in the head of the card: the clipboard's sign and the word
/// on the violet of the text card (`.padHeader .paste`).
class _PasteButton extends StatelessWidget {
  const _PasteButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return TextButton(
      key: const ValueKey('paste'),
      onPressed: onPressed,
      style: ButtonStyle(
        foregroundColor: WidgetStatePropertyAll(p.textInk),
        backgroundColor: WidgetStatePropertyAll(p.textCard),
        overlayColor: WidgetStatePropertyAll(p.textInk.withValues(alpha: 0.08)),
        minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Tide.smallRadius),
          ),
        ),
        side: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.focused) &&
                      FocusManager.instance.highlightMode ==
                          FocusHighlightMode.traditional
              ? BorderSide(color: p.textInk)
              : BorderSide.none,
        ),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.2),
        ),
        tapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.standard,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SymbolIcon(Symbol.clipboard, size: 17, color: p.textInk),
          const SizedBox(width: 7),
          Flexible(child: Text(label, textAlign: TextAlign.center)),
        ],
      ),
    );
  }
}
