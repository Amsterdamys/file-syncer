import 'package:flutter/material.dart';

import 'circle_screens.dart';
import 'controller.dart';
import 'design.dart';
import 'joiner.dart';
import 'l10n.dart';
import 'parts.dart';
import 'phone_shell.dart';
import 'send_controller.dart';
import 'settings_parts.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'update_parts.dart';
import 'updater.dart';
import 'widgets.dart';
import 'tutorial_page.dart';
import 'connection_page.dart';

/// **Start over with a new key**, which says in its row, once it made a
/// new key, what to do next.
class _StartOverRow extends StatefulWidget {
  const _StartOverRow({required this.app});

  final AppController app;

  @override
  State<_StartOverRow> createState() => _StartOverRowState();
}

class _StartOverRowState extends State<_StartOverRow> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.app.strings;
    return SettingRow(
      label: s.startOver,
      value: _done ? s.startOverDone : null,
      symbol: Symbol.chevronRight,
      // Said when its line appears, as the version's row says what a look
      // for updates found; nothing is said of it before.
      live: _done,
      onTap: () async {
        if (await startOverWithNewKey(context, widget.app) && mounted) {
          setState(() => _done = true);
        }
      },
    );
  }
}

/// The phone's settings page, in four sections: this device, receiving,
/// preferences and updates. The name and the language each have a page of
/// their own; so have adding a device, joining other devices and starting
/// over with a new key.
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
    listenable: Listenable.merge([app, ?updater]),
    builder: (context, _) {
      final s = app.strings;
      final p = Palette.of(context);
      final settings = app.settings;
      final ios = app.apple != null;
      return AuxPage(
        title: s.settings,
        backLabel: MaterialLocalizations.of(context).backButtonTooltip,
        onBack: () => Navigator.of(context).maybePop(),
        body: [
          SectionTitle(s.thisPhone, first: true),
          SettingsGroup(
            children: [
              SettingRow(
                label: s.deviceName,
                value: settings.name,
                valueIsName: true,
                symbol: Symbol.edit,
                onTap: () => changeName(context, app),
              ),
              // Rows that open a page of their own carry the design's
              // default sign, the chevron (`settings.js:13`).
              SettingRow(
                label: s.addDevice,
                symbol: Symbol.chevronRight,
                onTap: () => showAddingBox(context, app),
              ),
              SettingRow(
                label: s.joinOther,
                symbol: Symbol.chevronRight,
                onTap: () => showJoinBox(
                  context,
                  app,
                  joiner,
                  leaving: devicesToLeave(send),
                ),
              ),
              _StartOverRow(app: app),
            ],
          ),
          Note(s.circleNote),
          SectionTitle(s.receivingGroup),
          SettingsGroup(
            children: [
              Semantics(
                container: true,
                label: s.whenFilesArrive,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ChoiceRow(
                      label: s.saveAutomatically,
                      selected: !settings.askFirst,
                      onTap: () => app.setAskFirst(false),
                    ),
                    Divider(height: 1, thickness: 1, color: p.line),
                    ChoiceRow(
                      label: s.askMeFirst,
                      selected: settings.askFirst,
                      onTap: () => app.setAskFirst(true),
                    ),
                  ],
                ),
              ),
              // An iPhone or iPad gives the app one folder: it is named as
              // the Files app shows it, and a tap opens it there.
              SettingRow(
                label: s.saveTo,
                value: ios ? s.filesFolder : phoneFolderShown(settings.folder),
                valueIsName: !ios,
                symbol: Symbol.folder,
                onTap: ios ? app.showFolder : app.chooseFolder,
              ),
              // An iPhone or iPad stops the app off the screen: there is
              // nothing to switch.
              if (!ios)
                SwitchRow(
                  label: s.receiveInBackground,
                  value: settings.background,
                  onChanged: app.setBackground,
                ),
            ],
          ),
          Note(
            ios || !settings.background ? s.phoneNote : s.phoneNoteBackground,
          ),
          if (app.hint case final hint?) Note(hint, color: p.danger),
          SectionTitle(s.preferences),
          SettingsGroup(
            children: [
              SettingRow(
                label: s.language,
                value: languageChoices(s)[languageChoice(app)]!,
                symbol: Symbol.chevronRight,
                onTap: () => showLanguagePage(context, app),
              ),
              SettingRow(
                label: s.tutorialRow,
                symbol: Symbol.chevronRight,
                onTap: () => TutorialPage.open(context, app),
              ),
              if (send.connection != null)
                SettingRow(
                  label: s.checkConnection,
                  symbol: Symbol.chevronRight,
                  onTap: () => ConnectionPage.open(context, app, send),
                ),
            ],
          ),
          if (updater case final updater?)
            PhoneUpdateRows(app: app, updater: updater),
        ],
      );
    },
  );
}

/// Opens the page of the languages to choose from. A tap on one sets it at
/// once and returns to Settings, now in that language; Back returns too.
Future<void> showLanguagePage(BuildContext context, AppController app) =>
    showPage<void>(context, builder: (_) => _LanguagePage(app: app));

class _LanguagePage extends StatelessWidget {
  const _LanguagePage({required this.app});

  final AppController app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final Strings s = app.strings;
      final chosen = languageChoice(app);
      return AuxPage(
        title: s.language,
        backLabel: MaterialLocalizations.of(context).backButtonTooltip,
        onBack: () => Navigator.of(context).maybePop(),
        body: [
          SettingsGroup(
            children: [
              for (final MapEntry(:key, value: words) in languageChoices(
                s,
              ).entries)
                ChoiceRow(
                  label: words,
                  selected: key == chosen,
                  onTap: () {
                    // At once, and back to Settings, in that language.
                    chooseLanguage(app, key);
                    Navigator.of(context).pop();
                  },
                ),
            ],
          ),
        ],
      );
    },
  );
}
