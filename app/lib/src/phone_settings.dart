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
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListenableBuilder(
        listenable: app,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text("This device's name", style: heading),
            const SizedBox(height: 8),
            NameField(name: app.settings.name, onSubmit: app.setName),
            const SizedBox(height: 24),
            Text('When files arrive', style: heading),
            RadioGroup<bool>(
              groupValue: app.settings.askFirst,
              onChanged: (value) {
                if (value != null) app.setAskFirst(value);
              },
              child: const Column(
                children: [
                  RadioListTile<bool>(
                    value: false,
                    title: Text('Save automatically'),
                    contentPadding: EdgeInsets.zero,
                  ),
                  RadioListTile<bool>(
                    value: true,
                    title: Text('Ask me first'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Received files are saved to Download/File Syncer. This phone '
              'receives only while File Syncer is open on its screen.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
