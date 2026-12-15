import 'package:flutter/material.dart';

import 'controller.dart';
import 'design.dart';
import 'help_page.dart';
import 'joiner.dart';
import 'parts.dart';
import 'prefs_parts.dart';
import 'send_controller.dart';
import 'settings_page.dart';
import 'symbols.dart';
import 'tide_page.dart';
import 'updater.dart';

/// The phone's settings page: the bar with the way back and "Settings",
/// and under it the settings themselves ([SettingsBody]), the same as in a
/// computer's window.
class PhoneSettings extends StatelessWidget {
  const PhoneSettings({
    super.key,
    required this.app,
    required this.send,
    required this.joiner,
    this.updater,
  });

  final AppController app;

  /// What the last search found: joining other devices leaves them.
  final SendController send;

  /// Adds this phone to the user's other devices, with the six digits that
  /// one of them shows.
  final Joiner joiner;

  /// Looks for newer versions of the app; `null` on a device that has no
  /// updates from inside the app (an iPhone, an iPad).
  final Updater? updater;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) => Scaffold(
      backgroundColor: Palette.of(context).paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: ConstrainedBox(
                // As wide as the settings under it, so that the arrow starts
                // where they do, on a tablet too.
                constraints: const BoxConstraints(
                  maxWidth: kPrefsWidth + 2 * kTidePagePad,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: kTidePagePad),
                  child: Masthead(
                    title: app.strings.settings,
                    backLabel: MaterialLocalizations.of(context)
                        .backButtonTooltip,
                    onBack: () => Navigator.of(context).maybePop(),
                    // Help is here, on every section; the guide is a
                    // page over the settings, so the section stays.
                    trailing: MastheadButton(
                      key: const ValueKey('settings-help'),
                      symbol: Symbol.help,
                      label: app.strings.tutorialTitle,
                      onPressed: () => HelpPage.open(context, app, send: send),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: SettingsBody(
                app: app,
                send: send,
                joiner: joiner,
                updater: updater,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
