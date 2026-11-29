import 'package:flutter/material.dart';

import 'controller.dart';
import 'send_controller.dart';
import 'widgets.dart';

/// The app's one window on a computer: where to send and what, this
/// device's name, where received files go and how they arrive, and how
/// things stand.
class DesktopWindow extends StatelessWidget {
  const DesktopWindow({
    super.key,
    required this.app,
    required this.send,
    required this.home,
  });

  final AppController app;
  final SendController send;

  /// The user's home folder, shown as `~`.
  final String home;

  String _short(String folder) => folder == home || folder.startsWith('$home/')
      ? '~${folder.substring(home.length)}'
      : folder;

  Future<void> _sendFiles() async {
    final picked = await app.shell.chooseFiles();
    if (picked.isNotEmpty) await send.sendFiles(picked);
  }

  Future<void> _sendText(BuildContext context) async {
    final text = await showSendText(context, initial: send.unsentText ?? '');
    if (text != null) await send.sendText(text);
  }

  static const _tile = (
    dense: true,
    padding: EdgeInsets.zero,
    density: VisualDensity.compact,
  );

  Widget _choice(String label, bool value) => RadioListTile<bool>(
    value: value,
    title: Text(label),
    dense: _tile.dense,
    contentPadding: _tile.padding,
    visualDensity: _tile.density,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = theme.textTheme.titleSmall;
    return Scaffold(
      body: ListenableBuilder(
        listenable: Listenable.merge([app, send]),
        builder: (context, _) {
          final settings = app.settings;
          final hint = app.hint;
          final canSend = send.target != null && !send.running;
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Send to', style: heading),
                const SizedBox(height: 6),
                SendToButton(send: send),
                const SizedBox(height: 8),
                Row(
                  children: [
                    FilledButton.tonal(
                      onPressed: canSend ? _sendFiles : null,
                      child: const Text('Send files…'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: canSend ? () => _sendText(context) : null,
                      child: const Text('Send text…'),
                    ),
                  ],
                ),
                const Divider(height: 28),
                Text("This device's name", style: heading),
                const SizedBox(height: 6),
                NameField(name: settings.name, onSubmit: app.setName),
                const SizedBox(height: 14),
                Text('Save to', style: heading),
                const SizedBox(height: 4),
                Text(
                  _short(settings.folder),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    OutlinedButton(
                      onPressed: app.chooseFolder,
                      child: const Text('Change…'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: app.showFolder,
                      child: const Text('Show in Finder'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text('When files arrive', style: heading),
                RadioGroup<bool>(
                  groupValue: settings.askFirst,
                  onChanged: (value) {
                    if (value != null) app.setAskFirst(value);
                  },
                  child: Column(
                    children: [
                      _choice('Save automatically', false),
                      _choice('Ask me first', true),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text('After files are saved', style: heading),
                RadioGroup<bool>(
                  groupValue: settings.showOnReceive,
                  onChanged: (value) {
                    if (value != null) app.setShowOnReceive(value);
                  },
                  child: Column(
                    children: [
                      _choice('Just notify me', false),
                      _choice('Show them in Finder', true),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                CheckboxListTile(
                  value: settings.startAtLogin,
                  onChanged: (value) {
                    if (value != null) app.setStartAtLogin(value);
                  },
                  title: const Text('Start at login'),
                  dense: _tile.dense,
                  contentPadding: _tile.padding,
                  visualDensity: _tile.density,
                  controlAffinity: ListTileControlAffinity.leading,
                ),
                const Spacer(),
                Text(
                  statusOf(app, send),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
                if (hint != null)
                  Text(
                    hint,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
