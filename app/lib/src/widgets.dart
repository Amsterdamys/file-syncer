import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';

/// A one-line field for this device's name. It hands the text to [onSubmit]
/// on Enter and when the field loses focus, but only when it differs from
/// [name].
class NameField extends StatefulWidget {
  const NameField({super.key, required this.name, required this.onSubmit});

  final String name;
  final void Function(String name) onSubmit;

  @override
  State<NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<NameField> {
  late final TextEditingController _text = TextEditingController(
    text: widget.name,
  );
  late final FocusNode _focus = FocusNode()..addListener(_focusChanged);

  void _focusChanged() {
    if (!_focus.hasFocus) _submit();
  }

  /// What was handed over last, so Enter followed by the loss of focus
  /// doesn't hand the same text over twice.
  late String _handed = widget.name;

  void _submit() {
    if (_text.text == _handed) return;
    _handed = _text.text;
    widget.onSubmit(_text.text);
  }

  @override
  void didUpdateWidget(NameField old) {
    super.didUpdateWidget(old);
    // The saved name may differ from what was typed (trimmed, cut short).
    if (widget.name != old.name) {
      _handed = widget.name;
      if (widget.name != _text.text) _text.text = widget.name;
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    focusNode: _focus,
    maxLength: kMaxNameLength,
    textInputAction: TextInputAction.done,
    onSubmitted: (_) => _submit(),
    decoration: const InputDecoration(
      isDense: true,
      counterText: '',
      border: OutlineInputBorder(),
    ),
  );
}
