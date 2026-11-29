import 'package:flutter/material.dart';

import 'controller.dart';
import 'widgets.dart';

/// The phone's settings page: its name, and how files arrive.
class PhoneSettings extends StatelessWidget {
  const PhoneSettings({super.key, required this.app});

  final AppController app;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = theme.textTheme.titleSmall;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final s = app.strings;
        return Scaffold(
          appBar: AppBar(title: Text(s.settings)),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(s.deviceName, style: heading),
              const SizedBox(height: 8),
              NameField(name: app.settings.name, onSubmit: app.setName),
              const SizedBox(height: 24),
              Text(s.yourCode, style: heading),
              const SizedBox(height: 8),
              CodeRow(app: app),
              const SizedBox(height: 8),
              Text(s.codeNote, style: theme.textTheme.bodySmall),
              const SizedBox(height: 24),
              Text(s.whenFilesArrive, style: heading),
              RadioGroup<bool>(
                groupValue: app.settings.askFirst,
                onChanged: (value) {
                  if (value != null) app.setAskFirst(value);
                },
                child: Column(
                  children: [
                    RadioListTile<bool>(
                      value: false,
                      title: Text(s.saveAutomatically),
                      contentPadding: EdgeInsets.zero,
                    ),
                    RadioListTile<bool>(
                      value: true,
                      title: Text(s.askMeFirst),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(s.language, style: heading),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: LanguagePicker(app: app),
              ),
              const SizedBox(height: 16),
              Text(s.backgroundTitle, style: heading),
              SwitchListTile(
                value: app.settings.background,
                onChanged: app.setBackground,
                title: Text(s.receiveInBackground),
                contentPadding: EdgeInsets.zero,
              ),
              const SizedBox(height: 8),
              Text(
                app.settings.background ? s.phoneNoteBackground : s.phoneNote,
                style: theme.textTheme.bodySmall,
              ),
              if (app.hint case final hint?) ...[
                const SizedBox(height: 8),
                Text(
                  hint,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
