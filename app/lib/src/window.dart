import 'package:flutter/material.dart';

import 'controller.dart';
import 'widgets.dart';

/// The app's one window: where screenshots go, how they arrive, and how
/// things stand.
class SettingsWindow extends StatelessWidget {
  const SettingsWindow({
    super.key,
    required this.controller,
    required this.home,
  });

  final AppController controller;

  /// The user's home folder, shown as `~`.
  final String home;

  String _short(String folder) => folder == home || folder.startsWith('$home/')
      ? '~${folder.substring(home.length)}'
      : folder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = theme.textTheme.titleSmall;
    return Scaffold(
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final settings = controller.settings;
          final hint = controller.hint;
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("This device's name", style: heading),
                const SizedBox(height: 6),
                NameField(name: settings.name, onSubmit: controller.setName),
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
                      onPressed: controller.chooseFolder,
                      child: const Text('Change…'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: controller.showFolder,
                      child: const Text('Show in Finder'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text('When the phone sends screenshots', style: heading),
                RadioGroup<bool>(
                  groupValue: settings.askFirst,
                  onChanged: (value) {
                    if (value != null) controller.setAskFirst(value);
                  },
                  child: const Column(
                    children: [
                      RadioListTile<bool>(
                        value: false,
                        title: Text('Save automatically'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                      ),
                      RadioListTile<bool>(
                        value: true,
                        title: Text('Ask me first'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text('After screenshots are saved', style: heading),
                RadioGroup<bool>(
                  groupValue: settings.showOnReceive,
                  onChanged: (value) {
                    if (value != null) controller.setShowOnReceive(value);
                  },
                  child: const Column(
                    children: [
                      RadioListTile<bool>(
                        value: false,
                        title: Text('Just notify me'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                      ),
                      RadioListTile<bool>(
                        value: true,
                        title: Text('Show them in Finder'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                CheckboxListTile(
                  value: settings.startAtLogin,
                  onChanged: (value) {
                    if (value != null) controller.setStartAtLogin(value);
                  },
                  title: const Text('Start at login'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  controlAffinity: ListTileControlAffinity.leading,
                ),
                const Spacer(),
                Text(
                  controller.status,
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
