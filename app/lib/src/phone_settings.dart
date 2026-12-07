import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';

import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'parts.dart';
import 'phone_shell.dart';
import 'settings_parts.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'update_parts.dart';
import 'updater.dart';
import 'widgets.dart';

/// The phone's settings page: its name and code, and how files arrive.
class PhoneSettings extends StatelessWidget {
  const PhoneSettings({super.key, required this.app, this.updater});

  final AppController app;

  /// Looks for newer versions of the app; `null` on a device that has no
  /// updates from inside the app (an iPhone, an iPad).
  final Updater? updater;

  Future<void> _rename(BuildContext context) async {
    final name = await showNameBox(
      context,
      s: app.strings,
      name: app.settings.name,
    );
    if (name != null) await app.setName(name);
  }

  void _chooseLanguage(BuildContext context) =>
      showPanel<void>(context, builder: (_) => _LanguageSheet(app: app));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app, ?updater]),
    builder: (context, _) {
      final s = app.strings;
      final p = Palette.of(context);
      final settings = app.settings;
      final ios = app.apple != null;
      final pad = pageGutter(context);
      return Scaffold(
        backgroundColor: p.paper,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                child: Masthead(
                  title: s.settings,
                  backLabel: MaterialLocalizations.of(context)
                      .backButtonTooltip,
                  onBack: () => Navigator.of(context).maybePop(),
                ),
              ),
              Expanded(
                // Everything is built at once: the page is short, and a
                // screen reader finds all of it.
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    pad,
                    isShort(context) ? 12 : 22,
                    pad,
                    16,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionTitle(s.thisPhone, first: true),
                      SettingsGroup(
                        children: [
                          SettingRow(
                            label: s.deviceName,
                            value: settings.name,
                            symbol: Symbol.edit,
                            onTap: () => _rename(context),
                          ),
                          SettingRow(
                            label: s.deviceCode,
                            value: spacedCode(settings.code),
                            symbol: Symbol.edit,
                            code: true,
                            onTap: () => changeCode(context, app),
                          ),
                        ],
                      ),
                      Note(s.codeNote),
                      SectionTitle(s.whenFilesArrive),
                      Semantics(
                        container: true,
                        label: s.whenFilesArrive,
                        child: SettingsGroup(
                          children: [
                            ChoiceRow(
                              label: s.saveAutomatically,
                              selected: !settings.askFirst,
                              onTap: () => app.setAskFirst(false),
                            ),
                            ChoiceRow(
                              label: s.askMeFirst,
                              selected: settings.askFirst,
                              onTap: () => app.setAskFirst(true),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      SettingsGroup(
                        children: [
                          // An iPhone or iPad gives the app one folder:
                          // it is named as the Files app shows it, and a
                          // tap opens it there.
                          SettingRow(
                            label: s.saveTo,
                            value: ios
                                ? s.filesFolder
                                : phoneFolderShown(settings.folder),
                            symbol: Symbol.folder,
                            onTap: ios ? app.showFolder : app.chooseFolder,
                          ),
                        ],
                      ),
                      // And it stops the app off the screen: there is
                      // nothing to switch.
                      if (ios)
                        Note(s.phoneNote)
                      else ...[
                        SectionTitle(s.backgroundTitle),
                        SwitchRow(
                          label: s.receiveInBackground,
                          value: settings.background,
                          onChanged: app.setBackground,
                        ),
                        Note(
                          settings.background
                              ? s.phoneNoteBackground
                              : s.phoneNote,
                        ),
                      ],
                      if (app.hint case final hint?)
                        Note(hint, color: p.danger),
                      const SizedBox(height: 18),
                      SettingsGroup(
                        children: [
                          SettingRow(
                            label: s.language,
                            value: languageChoices(s)[languageChoice(app)]!,
                            symbol: Symbol.globe,
                            onTap: () => _chooseLanguage(context),
                          ),
                        ],
                      ),
                      if (updater case final updater?)
                        PhoneUpdateRows(app: app, updater: updater),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// The languages to choose from; a tap sets one and closes the sheet.
class _LanguageSheet extends StatelessWidget {
  const _LanguageSheet({required this.app});

  final AppController app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final Strings s = app.strings;
      final chosen = languageChoice(app);
      return Panel(
        title: s.language,
        cancelLabel: s.cancel,
        child: SettingsGroup(
          children: [
            for (final MapEntry(:key, value: words) in languageChoices(
              s,
            ).entries)
              ChoiceRow(
                label: words,
                selected: key == chosen,
                onTap: () {
                  Navigator.of(context).pop();
                  chooseLanguage(app, key);
                },
              ),
          ],
        ),
      );
    },
  );
}
