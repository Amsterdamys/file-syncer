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
    final picked = await app.shell.chooseFiles(app.strings);
    if (picked.isNotEmpty) await send.sendFiles(picked);
  }

  Future<void> _sendText(BuildContext context) async {
    final text = await showSendText(
      context,
      s: app.strings,
      initial: send.unsentText ?? '',
    );
    if (text != null) await send.sendText(text);
  }

  /// With nothing chosen yet, a lone device with the same code is chosen
  /// at once.
  void _codeChosen() {
    if (send.target == null) send.search();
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
          final s = app.strings;
          final settings = app.settings;
          final hint = app.hint;
          final canSend = send.target != null && !send.running;
          if (!settings.codeChosen) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: CodeSetup(app: app, onDone: _codeChosen),
            );
          }
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Everything but the status scrolls, so a long status in a
                // small window pushes nothing off the screen for good.
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.sendTo, style: heading),
                        const SizedBox(height: 6),
                        SendToButton(send: send),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Flexible(
                              child: FilledButton.tonal(
                                onPressed: canSend ? _sendFiles : null,
                                child: Text(s.sendFiles),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: FilledButton.tonal(
                                onPressed: canSend
                                    ? () => _sendText(context)
                                    : null,
                                child: Text(s.sendTextButton),
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 28),
                        Text(s.deviceName, style: heading),
                        const SizedBox(height: 6),
                        NameField(name: settings.name, onSubmit: app.setName),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Text(s.yourCode, style: heading),
                            const SizedBox(width: 12),
                            Flexible(child: CodeRow(app: app, dense: true)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(s.codeNote, style: theme.textTheme.bodySmall),
                        const SizedBox(height: 14),
                        Text(s.saveTo, style: heading),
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
                            Flexible(
                              child: OutlinedButton(
                                onPressed: app.chooseFolder,
                                child: Text(s.change),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: OutlinedButton(
                                onPressed: app.showFolder,
                                child: Text(s.showInFinder),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(s.whenFilesArrive, style: heading),
                        RadioGroup<bool>(
                          groupValue: settings.askFirst,
                          onChanged: (value) {
                            if (value != null) app.setAskFirst(value);
                          },
                          child: Column(
                            children: [
                              _choice(s.saveAutomatically, false),
                              _choice(s.askMeFirst, true),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(s.afterSaved, style: heading),
                        RadioGroup<bool>(
                          groupValue: settings.showOnReceive,
                          onChanged: (value) {
                            if (value != null) app.setShowOnReceive(value);
                          },
                          child: Column(
                            children: [
                              _choice(s.justNotify, false),
                              _choice(s.showThemInFinder, true),
                            ],
                          ),
                        ),
                        const SizedBox(height: 4),
                        CheckboxListTile(
                          value: settings.startAtLogin,
                          onChanged: (value) {
                            if (value != null) app.setStartAtLogin(value);
                          },
                          title: Text(s.startAtLogin),
                          dense: _tile.dense,
                          contentPadding: _tile.padding,
                          visualDensity: _tile.density,
                          controlAffinity: ListTileControlAffinity.leading,
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Text(s.language, style: heading),
                            const SizedBox(width: 12),
                            Flexible(child: LanguagePicker(app: app)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  statusOf(app, send),
                  // Room for the longest status in any language; the
                  // settings above scroll to make it.
                  maxLines: 6,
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
