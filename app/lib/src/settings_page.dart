import 'dart:async';

import 'activity_privacy.dart';
import 'logs_page.dart';

import 'package:flutter/material.dart';

import 'circle_screens.dart';
import 'connection_page.dart';
import 'controller.dart';

import 'package:screensync_protocol/protocol.dart';

import 'design.dart';
import 'device_art.dart';
import 'device_type_page.dart';
import 'file_names.dart';
import 'joiner.dart';
import 'keep_running.dart';
import 'l10n.dart';
import 'phone_shell.dart';
import 'prefs_parts.dart';
import 'send_controller.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'sync_incoming_pages.dart';
import 'sync_pages.dart';
import 'sync_parts.dart';
import 'tide_page.dart';
import 'transfer_parts.dart';
import 'update_parts.dart';
import 'updater.dart';
import 'version.dart';
import 'widgets.dart';

/// The three sections of the settings, in their order.
enum SettingsTab { setup, receiving, app }

/// The settings of the design "Tide", the same on a phone and in a
/// computer's window: the three sections to choose from in one control,
/// **Setup**, **Receiving** and **App**, and under it what the chosen one
/// holds, in a column of [kPrefsWidth] at the most, in the middle.
///
/// The chosen section stays while the settings are open, also behind a
/// page they opened (the name, the digits, the languages); settings that
/// are opened again start on **Setup**.
class SettingsBody extends StatefulWidget {
  const SettingsBody({
    super.key,
    required this.app,
    required this.send,
    required this.joiner,
    this.updater,
    this.home,
    this.windows = false,
    this.onQuit,
  });

  final AppController app;

  /// What the last search found: joining other devices leaves them.
  final SendController send;

  /// Adds this device to the user's other devices, with the six digits
  /// that one of them shows.
  final Joiner joiner;

  /// Looks for newer versions of the app; `null` on a device that has no
  /// updates from inside the app (an iPhone, an iPad).
  final Updater? updater;

  /// On a computer, the user's home folder: the receiving folder is shown
  /// without it.
  final String? home;

  /// Whether this is a Windows computer.
  final bool windows;

  /// Ends the app, where the window's close button only hides it.
  final VoidCallback? onQuit;

  @override
  State<SettingsBody> createState() => _SettingsBodyState();
}

class _SettingsBodyState extends State<SettingsBody> {
  var _tab = SettingsTab.setup;

  /// Whether Setup shows **Device type** in place of itself.
  bool _typeOpen = false;

  /// Start at login was to be turned on and the system refused.
  bool _loginRefused = false;

  AppController get app => widget.app;

  /// The privacy policy was to be opened and no browser took it.
  bool _privacyFailed = false;

  Future<void> _openPrivacy() async {
    final opened = await app.openPrivacyPolicy();
    if (mounted) setState(() => _privacyFailed = !opened);
  }

  Future<void> _setStartAtLogin(bool on) async {
    final taken = await app.setStartAtLogin(on);
    if (mounted) setState(() => _loginRefused = !taken);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      app,
      ?widget.updater,
      ?AutoSyncScope.maybeOf(context)?.changes,
    ]),
    builder: (context, _) {
      final s = app.strings;
      final phone = Device.phoneOf(context);
      return SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: kPrefsWidth + 2 * kTidePagePad,
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                kTidePagePad,
                phone ? 8 : 18,
                kTidePagePad,
                24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Segmented<SettingsTab>(
                    key: const ValueKey('settings-tabs'),
                    label: s.settingsSections,
                    value: _tab,
                    options: {
                      SettingsTab.setup: s.tabSetup,
                      SettingsTab.receiving: s.tabReceiving,
                      SettingsTab.app: s.tabApp,
                    },
                    onChanged: (tab) => setState(() {
                      _tab = tab;
                      _typeOpen = false;
                    }),
                  ),
                  const SizedBox(height: 19),
                  ...switch (_tab) {
                    SettingsTab.setup when _typeOpen => [
                      DeviceTypeSection(
                        app: app,
                        onDone: () => setState(() => _typeOpen = false),
                      ),
                    ],
                    SettingsTab.setup => _setup(context, s),
                    SettingsTab.receiving => _receiving(context, s),
                    SettingsTab.app => _app(context, s),
                  },
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  // ---------------------------------------------------------------- setup

  List<Widget> _setup(BuildContext context, Strings s) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final send = widget.send;
    return [
      // What is used most comes first: the owner asked for it on
      // 2026-12-15. Then this device, and last the quiet row.
      PrefsHeading(s.codeSetupTitle, first: true),
      LayoutBuilder(
        builder: (context, box) {
          // Side by side, the picture on top, where there is room for two
          // (`@container (min-width:480px)`), and the letters are not so
          // large that half the width would cut a word.
          final beside =
              box.maxWidth >= 480 &&
              MediaQuery.textScalerOf(context).scale(10) <= 13;
          final add = _ChoiceCard(
            key: const ValueKey('setup-add'),
            title: s.addDevice,
            hint: s.addDeviceHint,
            back: p.fileCard,
            ink: p.fileInk,
            upright: beside,
            path: (color) => CodePath(
              join: false,
              computer: !phone,
              here: s.codeHere,
              other: s.codeOther,
              color: color,
            ),
            onTap: () => showAddDevice(context, app, fromSettings: true),
          );
          final join = _ChoiceCard(
            key: const ValueKey('setup-join'),
            title: s.joinMine,
            hint: s.joinMineCard,
            back: p.textCard,
            ink: p.textInk,
            upright: beside,
            path: (color) => CodePath(
              join: true,
              computer: !phone,
              here: s.codeHere,
              other: s.codeOther,
              color: color,
            ),
            onTap: () => showJoinDevices(
              context,
              app,
              widget.joiner,
              leaving: devicesToLeave(send),
              fromSettings: true,
            ),
          );
          if (!beside) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [add, join],
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Expanded(child: add),
                Expanded(child: join),
              ],
            ),
          );
        },
      ),
      if (send.connection != null)
        Container(
          key: const ValueKey('setup-missing'),
          margin: const EdgeInsets.only(top: 19),
          padding: const EdgeInsets.all(17),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(19),
            border: Border.all(color: p.line),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 14,
            runSpacing: 13,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    s.missingDevice,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.3,
                      height: 1.25,
                      color: p.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    s.missingDeviceText,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.38,
                      color: p.muted,
                    ),
                  ),
                ],
              ),
              TxButton(
                key: const ValueKey('setup-check'),
                label: s.checkConnection,
                symbol: Symbol.wifi,
                back: p.tint,
                front: p.accent,
                onPressed: () =>
                    ConnectionPage.open(context, app, send, fromSettings: true),
              ),
            ],
          ),
        ),
      const SizedBox(height: 24),
      _DeviceLine(
        type: app.settings.deviceType,
        kind: phone ? s.thisPhone : s.thisComputer,
        name: app.settings.name,
        rename: s.rename,
        onRename: () => changeName(context, app),
      ),
      const SizedBox(height: 14),
      _TypeRow(
        label: s.deviceType,
        value: s.typeName(app.settings.deviceType),
        onTap: () => setState(() => _typeOpen = true),
      ),
      ..._syncRow(context, s),
      const SizedBox(height: 9),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: PrefsLink(
          key: const ValueKey('setup-recovery'),
          label: s.recoveryTitle,
          symbol: Symbol.shield,
          after: Symbol.chevronRight,
          quiet: true,
          onPressed: () => showRecovery(context, app),
        ),
      ),
    ];
  }

  // ------------------------------------------------------------ receiving

  /// The folder files are saved to, as it is shown: short, its parts set
  /// apart ("Documents / File Syncer").
  String _folderShown(Strings s, {required bool phone, required bool ios}) {
    final folder = app.settings.folder;
    if (ios) return s.filesFolder;
    if (phone) return folderWords(phoneFolderShown(folder));
    final home = widget.home;
    return folderWords(
      home == null
          ? folder
          : shortFolder(folder, home, windows: widget.windows),
    );
  }

  /// **Auto-sync folders**, under the device's type: the editor the
  /// first time, then how many folders there are and how they stand. An
  /// iPhone or iPad says in one line that it receives only. Nothing
  /// where auto-sync is not there at all.
  List<Widget> _syncRow(BuildContext context, Strings s) {
    final sync = AutoSyncScope.maybeOf(context);
    if (sync == null) return const [];
    final manager = sync.manager;
    final sub = !manager.canSend
        ? s.syncReceiveOnly
        : (syncStanding(manager, s)?.words ?? s.syncRowHint);
    return [
      const SizedBox(height: 10),
      SyncOpenRow(
        key: const ValueKey('setup-sync'),
        symbol: Symbol.refresh,
        title: s.syncTitle,
        sub: sub,
        onTap: manager.canSend
            ? () => openAutoSync(context, app, widget.send)
            : null,
        // A device that only receives is told how receiving works.
        info: SyncInfoButton(
          key: const ValueKey('setup-sync-info'),
          app: app,
          how: manager.canSend ? SyncHow.sending : SyncHow.receiving,
        ),
      ),
    ];
  }

  /// **Incoming folders**, under **Auto-sync**: what this device
  /// receives by itself, and the requests that wait.
  List<Widget> _incomingRow(BuildContext context, Strings s) {
    final sync = AutoSyncScope.maybeOf(context);
    if (sync == null) return const [];
    final waiting = sync.incoming.questions.length;
    return [
      PrefsHeading(s.syncHeading),
      SyncOpenRow(
        key: const ValueKey('receiving-incoming'),
        symbol: Symbol.folder,
        solid: waiting > 0,
        title: s.syncIncomingTitle,
        sub: waiting > 0 ? s.syncRequestsWaiting(waiting) : s.syncIncomingHint,
        onTap: () => showIncomingFolders(context, app),
        info: SyncInfoButton(
          key: const ValueKey('receiving-incoming-info'),
          app: app,
          how: SyncHow.receiving,
        ),
      ),
    ];
  }

  List<Widget> _receiving(BuildContext context, Strings s) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final ios = app.apple != null;
    final settings = app.settings;
    final shown = _folderShown(s, phone: phone, ios: ios);
    // The whole of it for who points at it, and for a screen reader.
    final whole = ios ? shown : settings.folder;
    return [
      // With notifications off, a question shows only in the open app.
      if (phone)
        if (app.hint case final hint?)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: NoticeBox(
              hint,
              key: const ValueKey('receiving-hint'),
              warning: true,
            ),
          ),
      PrefsHeading(s.whenFilesArrive, first: true),
      PrefsCard(
        children: [
          Segmented<bool>(
            key: const ValueKey('receiving-ask'),
            label: s.whenFilesArrive,
            inCard: true,
            value: settings.askFirst,
            options: {false: s.saveAutomatically, true: s.askMeFirst},
            onChanged: app.setAskFirst,
          ),
        ],
      ),
      ..._incomingRow(context, s),
      PrefsHeading(s.saveTo),
      PrefsCard(
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  container: true,
                  label: whole,
                  child: Tooltip(
                    message: whole,
                    excludeFromSemantics: true,
                    child: ExcludeSemantics(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: SymbolIcon(
                              Symbol.folder,
                              size: 21,
                              color: p.accent,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              shown,
                              key: const ValueKey('receiving-folder'),
                              // A path reads from the left in every
                              // language.
                              textDirection: TextDirection.ltr,
                              style: prefsLabel(p),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 15,
                  children: [
                    if (!ios)
                      PrefsLink(
                        key: const ValueKey('receiving-change'),
                        label: s.changeFolder,
                        onPressed: app.chooseFolder,
                      ),
                    if (!phone || ios)
                      PrefsLink(
                        key: const ValueKey('receiving-show'),
                        label: ios ? s.openInFiles : s.showInFinder,
                        after: Symbol.arrowRight,
                        onPressed: app.showFolder,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      if (!phone) ...[
        PrefsHeading(s.afterSaved),
        PrefsCard(
          children: [
            Segmented<bool>(
              key: const ValueKey('receiving-after'),
              label: s.afterSaved,
              inCard: true,
              value: settings.showOnReceive,
              options: {false: s.justNotify, true: s.showThemInFinder},
              onChanged: app.setShowOnReceive,
            ),
          ],
        ),
      ] else if (ios)
        // An iPhone or iPad stops the app off the screen: there is
        // nothing to switch.
        PrefsNote(s.phoneNote)
      else ...[
        PrefsHeading(s.backgroundGroup),
        PrefsCard(
          children: [
            PrefsSwitch(
              key: const ValueKey('receiving-background'),
              label: s.receiveInBackground,
              value: settings.background,
              onChanged: app.setBackground,
            ),
          ],
        ),
        PrefsNote(settings.background ? s.phoneNoteBackground : s.phoneNote),
        if (app.mayBeStopped)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: PrefsLink(
              key: const ValueKey('receiving-keep-running'),
              label: s.keepRunningTitle,
              after: Symbol.arrowRight,
              onPressed: () => unawaited(KeepRunningPage.open(context, app)),
            ),
          ),
      ],
    ];
  }

  // ------------------------------------------------------------------ app

  List<Widget> _app(BuildContext context, Strings s) {
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final settings = app.settings;
    final updater = widget.updater;
    final onQuit = widget.onQuit;
    final note = updater == null ? null : updateNoteText(s, updater.note);
    return [
      PrefsHeading(s.appearance, first: true),
      AppearanceChoice(
        s: s,
        value: settings.appearance,
        onChanged: app.setAppearance,
      ),
      PrefsHeading(s.preferences),
      PrefsCard(
        children: [
          PrefsLine(
            label: s.language,
            end: PrefsLink(
              key: const ValueKey('app-language'),
              label: languageChoices(s)[languageChoice(app)]!,
              semanticLabel:
                  '${s.language}, ${languageChoices(s)[languageChoice(app)]!}',
              after: Symbol.chevronRight,
              onPressed: () => showLanguagePage(context, app),
            ),
          ),
          if (!phone)
            PrefsSwitch(
              key: const ValueKey('app-login'),
              label: s.startAtLogin,
              value: settings.startAtLogin,
              onChanged: _setStartAtLogin,
            ),
        ],
      ),
      if (!phone)
        StatusNote(_loginRefused ? s.startAtLoginFailed : null, bad: true),
      // What Activity shows of photos, and clearing its history.
      PrefsHeading(s.privacy),
      PrefsCard(
        children: [
          PrefsLine(
            label: s.activityHistory,
            end: PrefsLink(
              key: const ValueKey('app-activity-history'),
              label: s.activityHistoryOpen,
              semanticLabel: '${s.activityHistory}, ${s.activityHistoryOpen}',
              after: Symbol.chevronRight,
              onPressed: () => showActivityPrivacy(
                context,
                app,
                widget.send,
                home: widget.home ?? '',
              ),
            ),
          ),
        ],
      ),
      PrefsNote(s.activityHistoryNote),
      // The log, to copy and send to whoever looks for a problem's cause:
      // help, so under a heading of its own and not under Privacy.
      if (app.journal != null) ...[
        PrefsHeading(s.troubleTitle),
        PrefsCard(
          children: [
            PrefsLine(
              label: s.logs,
              end: PrefsLink(
                key: const ValueKey('app-logs'),
                label: s.activityHistoryOpen,
                semanticLabel: '${s.logs}, ${s.activityHistoryOpen}',
                after: Symbol.chevronRight,
                onPressed: () => showLogs(context, app),
              ),
            ),
          ],
        ),
        PrefsNote(s.logsNote),
      ],
      // The app's own name, the same in every language.
      const PrefsHeading('File Syncer'),
      PrefsCard(
        children: [
          if (updater == null)
            // No updates from inside the app here: the version alone.
            PrefsLine(
              label: s.version(kAppVersion),
              end: const SizedBox.shrink(),
            )
          else ...[
            PrefsLine(
              label: s.version(updater.version),
              end: PrefsLink(
                key: const ValueKey('app-update'),
                label: s.updateToLatest,
                onPressed: updater.note == UpdateNote.checking
                    ? null
                    : updater.checkNow,
              ),
            ),
            PrefsSwitch(
              key: const ValueKey('app-auto'),
              label: s.autoUpdate,
              value: settings.autoUpdate,
              onChanged: app.setAutoUpdate,
            ),
          ],
          // The stores want the policy reachable from inside the app; it
          // is a page on the web, so the arrow says that it leaves the app.
          PrefsLine(
            label: s.privacyPolicy,
            end: PrefsLink(
              key: const ValueKey('app-privacy'),
              label: s.activityHistoryOpen,
              semanticLabel: s.privacyPolicyOpens,
              after: Symbol.arrowUpRight,
              onPressed: _openPrivacy,
            ),
          ),
        ],
      ),
      // No browser took the page: where it is, to copy or to type.
      if (_privacyFailed) ...[
        StatusNote(s.privacyPolicyFailed, bad: true),
        SelectableText(
          kPrivacyAddress,
          style: TextStyle(fontSize: 13, height: 1.45, color: p.muted),
        ),
      ],
      // What the look for a newer version is doing, or came to.
      if (updater != null)
        StatusNote(note, bad: updater.note == UpdateNote.cantCheck),
      if (onQuit != null) ...[
        const SizedBox(height: 13),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: PrefsLink(
            key: const ValueKey('app-quit'),
            label: s.quitApp,
            quiet: true,
            onPressed: onQuit,
          ),
        ),
        Text(
          s.quitNote,
          style: TextStyle(fontSize: 13, height: 1.45, color: p.muted),
        ),
      ],
    ];
  }
}

/// This device at the top of **Setup** (`.ps-name`): its picture in a
/// tinted square, what it is ("This Mac"), its name large, and **Rename**
/// with the pencil at the end. A long name is cut after two lines; all of
/// it is said to a screen reader and shown when pointed at. Where
/// **Rename** would not fit beside the name, it stands under it.
class _DeviceLine extends StatelessWidget {
  const _DeviceLine({
    required this.type,
    required this.kind,
    required this.name,
    required this.rename,
    required this.onRename,
  });

  /// What this device is to the user's other devices: its picture.
  final DeviceType type;
  final String kind;
  final String name;
  final String rename;
  final VoidCallback onRename;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final link = PrefsLink(
      key: const ValueKey('setup-rename'),
      label: rename,
      symbol: Symbol.edit,
      onPressed: onRename,
    );
    final words = Semantics(
      container: true,
      label: '$kind, $name',
      child: Tooltip(
        message: name,
        excludeFromSemantics: true,
        child: ExcludeSemantics(
          child: Row(
            children: [
              DeviceArt(
                type,
                key: const ValueKey('setup-device-art'),
                width: 60,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      kind,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.38,
                        color: p.muted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      name,
                      key: const ValueKey('setup-name'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textScaler: headingScaler(context),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.9,
                        height: 1.2,
                        color: p.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        const style = TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        );
        // The pencil, the gaps and the link's own padding.
        final needs = textWidths(context, rename, style).line + 16 + 7 + 8;
        if (needs > box.maxWidth * 0.42) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              words,
              Align(alignment: AlignmentDirectional.centerStart, child: link),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: words),
            const SizedBox(width: 12),
            link,
          ],
        );
      },
    );
  }
}

/// The row under this device's line that says its type and opens
/// **Device type**: a white card, the words at the start, the type and
/// an arrow at the end.
class _TypeRow extends StatelessWidget {
  const _TypeRow({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(17),
      side: BorderSide(color: p.line),
    );
    return Semantics(
      button: true,
      label: '$label, $value',
      child: Material(
        key: const ValueKey('setup-type'),
        color: p.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 13),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 14,
                runSpacing: 4,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.3,
                      height: 1.3,
                      color: p.ink,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          value,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                            height: 1.3,
                            color: p.accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SymbolIcon(
                        Symbol.chevronRight,
                        size: 16,
                        color: p.accent,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One of the two cards under "Connect your devices" (`.ps-show`,
/// `.ps-enter`): its name large in its own colour, a line of what happens,
/// and the picture of which way the digits go. [upright], the picture
/// stands on top and the words in the middle (two cards side by side);
/// else the words are at the left and the picture at the right, or, where
/// a word would be cut beside it, over the words.
class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    super.key,
    required this.title,
    required this.hint,
    required this.back,
    required this.ink,
    required this.upright,
    required this.path,
    required this.onTap,
  });

  final String title;
  final String hint;
  final Color back;
  final Color ink;
  final bool upright;
  final Widget Function(Color color) path;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final titleStyle = TextStyle(
      fontSize: 19,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.7,
      height: 1.15,
      color: ink,
    );
    Widget words(TextAlign align) => Column(
      crossAxisAlignment: align == TextAlign.center
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Two cards side by side are made equally high, which asks for
        // plain words; the letters are not large there.
        if (upright)
          Text(title, textAlign: align, style: titleStyle)
        else
          SectionTitle(title, align: align, style: titleStyle),
        const SizedBox(height: 7),
        Text(
          hint,
          textAlign: align,
          style: TextStyle(fontSize: 14, height: 1.38, color: p.ink),
        ),
      ],
    );
    final picture = path(ink);
    return Semantics(
      button: true,
      label: '$title. $hint',
      child: Material(
        color: back,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: ink.withValues(alpha: 0.09)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 17, 14, 17),
              child: upright
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        picture,
                        const SizedBox(height: 14),
                        words(TextAlign.center),
                      ],
                    )
                  : LayoutBuilder(
                      builder: (context, box) {
                        // The picture is 124 wide, with 10 beside it.
                        final room = box.maxWidth - 124 - 10;
                        final fits = wordsFit(context, title, titleStyle, room);
                        if (!fits) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              picture,
                              const SizedBox(height: 14),
                              words(TextAlign.start),
                            ],
                          );
                        }
                        return ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 86),
                          child: Row(
                            children: [
                              Expanded(child: words(TextAlign.start)),
                              const SizedBox(width: 10),
                              picture,
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ),
      ),
    );
  }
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
      final p = Palette.of(context);
      final chosen = languageChoice(app);
      void close() => Navigator.of(context).maybePop();
      return TidePage(
        barTitle: s.settings,
        title: s.language,
        width: kPrefsPageWidth + 2 * kTidePagePad,
        onBack: close,
        onEscape: close,
        actions: const [],
        body: [
          PrefsCard(
            children: [
              for (final MapEntry(:key, value: words) in languageChoices(
                s,
              ).entries)
                Semantics(
                  button: true,
                  inMutuallyExclusiveGroup: true,
                  checked: key == chosen,
                  label: words,
                  child: InkWell(
                    key: ValueKey('language-$key'),
                    onTap: () {
                      // At once, and back to Settings, in that language.
                      chooseLanguage(app, key);
                      Navigator.of(context).pop();
                    },
                    child: ExcludeSemantics(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 55),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(words, style: prefsLabel(p)),
                              ),
                              if (key == chosen)
                                SymbolIcon(
                                  Symbol.check,
                                  size: 19,
                                  color: p.accent,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );
}
