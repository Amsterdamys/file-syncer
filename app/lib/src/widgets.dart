import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';

import 'controller.dart';
import 'send_controller.dart';
import 'text.dart';

/// The one status line of a device, for both directions.
String statusOf(AppController app, SendController send) => statusLine(
  now: app.now(),
  problem: app.problem,
  sending: send.sending,
  receiving: app.receiving,
  sent: send.lastSent,
  received: app.lastReceived,
);

/// Shows the device files are sent to, or "Choose a device…". A tap starts
/// a search and opens the list of devices found on the Wi-Fi.
class SendToButton extends StatelessWidget {
  const SendToButton({super.key, required this.send});

  final SendController send;

  void _open(BuildContext context) {
    send.search();
    showDialog<void>(
      context: context,
      builder: (_) => DeviceList(send: send),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([send, send.app]),
    builder: (context, _) => OutlinedButton(
      onPressed: () => _open(context),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              send.target?.name ?? 'Choose a device…',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const Icon(Icons.arrow_drop_down),
        ],
      ),
    ),
  );
}

/// The devices found on the Wi-Fi right now, by name; a tap chooses one.
class DeviceList extends StatelessWidget {
  const DeviceList({super.key, required this.send});

  final SendController send;

  static const String kNone =
      'No devices found. Make sure both devices are on the same Wi-Fi, and '
      'that File Syncer is open on the other one.';

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Send to'),
    contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
    content: SizedBox(
      width: 360,
      child: ListenableBuilder(
        listenable: Listenable.merge([send, send.app]),
        builder: (context, _) {
          final devices = send.devices;
          final chosen = send.target?.id;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (devices.isNotEmpty)
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final device in devices)
                        ListTile(
                          title: Text(
                            device.peer.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          selected: device.peer.id == chosen,
                          trailing: device.peer.id == chosen
                              ? const Icon(Icons.check)
                              : null,
                          // Closed first: a second tap while the
                          // choice is saved must not close the screen
                          // underneath.
                          onTap: () {
                            Navigator.of(context).pop();
                            send.choose(device);
                          },
                        ),
                    ],
                  ),
                ),
              if (send.searching)
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 8, 24, 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 12),
                      Text('Searching…'),
                    ],
                  ),
                )
              else if (devices.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 8, 24, 8),
                  child: Text(kNone),
                ),
            ],
          );
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
    ],
  );
}

/// Opens the "Send text" box, with [initial] already in it; the typed text
/// on Share, `null` on Cancel.
Future<String?> showSendText(BuildContext context, {String initial = ''}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _SendTextBox(initial: initial),
    );

class _SendTextBox extends StatefulWidget {
  const _SendTextBox({required this.initial});

  final String initial;

  @override
  State<_SendTextBox> createState() => _SendTextBoxState();
}

class _SendTextBoxState extends State<_SendTextBox> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A phone held sideways with its keyboard up leaves a strip: no title
    // and a short field there, so the text being typed stays in sight.
    final room =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    final tight = room < 400;
    return AlertDialog(
      title: tight ? null : const Text('Send text'),
      scrollable: true,
      insetPadding: tight
          ? const EdgeInsets.symmetric(horizontal: 40, vertical: 4)
          : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      contentPadding: tight
          ? const EdgeInsets.fromLTRB(16, 8, 16, 0)
          : const EdgeInsets.fromLTRB(24, 16, 24, 0),
      actionsPadding: tight
          ? const EdgeInsets.fromLTRB(16, 0, 16, 4)
          : const EdgeInsets.fromLTRB(24, 8, 24, 16),
      content: SizedBox(
        width: 380,
        child: TextField(
          controller: _text,
          autofocus: true,
          minLines: tight ? 1 : 5,
          maxLines: tight ? 2 : 10,
          keyboardType: TextInputType.multiline,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            isDense: tight,
          ),
        ),
      ),
      actions: _actions(context),
    );
  }

  List<Widget> _actions(BuildContext context) => [
    TextButton(
      onPressed: () => Navigator.of(context).pop(),
      child: const Text('Cancel'),
    ),
    FilledButton(
      onPressed: _text.text.trim().isEmpty
          ? null
          : () => Navigator.of(context).pop(_text.text),
      child: const Text('Share'),
    ),
  ];
}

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
