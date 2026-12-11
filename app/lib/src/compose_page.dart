import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';

import 'design.dart';
import 'l10n.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'transfer_parts.dart';

/// Opens the page where a text is written, in the language [s], for the
/// devices named [recipients], with [initial] already in it; the text as
/// typed on Send text, `null` when the page was left.
Future<String?> showComposer(
  BuildContext context, {
  required Strings s,
  required List<String> recipients,
  required String initial,
}) => showPage<String>(
  context,
  builder: (_) => ComposePage(s: s, recipients: recipients, initial: initial),
);

/// Writing a text to send: who it goes to, the field, and Send text.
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

/// What the page holds besides the field, in a phone's size: the link, the
/// title, who it goes to, the label and the foot.
const _chrome = 330.0;

class _ComposePageState extends State<ComposePage> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final p = Palette.of(context);
    final media = MediaQuery.of(context);
    final tooLong = utf8.encode(_text.text).length > kMaxTextBytes;
    final blank = _text.text.trim().isEmpty;
    // The design draws it 205 high; with less room than the head and the
    // foot leave, it shrinks, to 110 at the least.
    final room =
        media.size.height - media.viewInsets.bottom - media.padding.vertical;
    final height = (room - _chrome).clamp(110.0, 205.0);
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide(color: color, width: width),
    );
    return StepScaffold(
      takesFocus: false,
      cancelLabel: s.cancel,
      onCancel: () => Navigator.of(context).pop(),
      title: s.sendTextTitle,
      body: [
        Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 22),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  s.composeTo,
                  style: TextStyle(fontSize: 14, height: 1.4, color: p.muted),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Wrap(
                  spacing: 5,
                  runSpacing: 5,
                  children: [
                    for (final name in widget.recipients)
                      NameChip(name, small: true),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Text(
            s.message,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: p.ink,
            ),
          ),
        ),
        SizedBox(
          height: height,
          child: Semantics(
            container: true,
            label: s.message,
            child: TextField(
              controller: _text,
              autofocus: true,
              expands: true,
              minLines: null,
              maxLines: null,
              textAlignVertical: TextAlignVertical.top,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              style: TextStyle(fontSize: 16, height: 1.45, color: p.ink),
              decoration: InputDecoration(
                filled: true,
                fillColor: p.surface,
                hintText: s.textPlaceholder,
                hintStyle: TextStyle(color: p.muted),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                border: border(p.muted, 1),
                enabledBorder: border(p.muted, 1),
                focusedBorder: border(p.accent, 2),
              ),
            ),
          ),
        ),
        if (tooLong)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              s.textTooLong,
              style: TextStyle(fontSize: 13, height: 1.4, color: p.danger),
            ),
          ),
      ],
      foot: AppButton(
        label: s.sendTextButton,
        kind: AppButtonKind.primary,
        symbol: Symbol.send,
        onPressed: blank || tooLong
            ? null
            : () => Navigator.of(context).pop(_text.text),
      ),
    );
  }
}
