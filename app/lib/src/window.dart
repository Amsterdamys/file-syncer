import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';

import 'computer.dart';
import 'controller.dart';
import 'design.dart';
import 'parts.dart';
import 'popups.dart';
import 'send_controller.dart';
import 'settings_parts.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'update_parts.dart';
import 'updater.dart';
import 'widgets.dart';

/// The app's one window on a computer: where to send and what, this
/// device's name and code, where received files go and how they arrive,
/// and, at its foot, how things stand.
class DesktopWindow extends StatelessWidget {
  const DesktopWindow({
    super.key,
    required this.app,
    required this.send,
    required this.home,
    this.windows = false,
    this.onQuit,
    this.updater,
  });

  final AppController app;
  final SendController send;

  /// Looks for newer versions of the app; `null` where there is no such
  /// thing.
  final Updater? updater;

  /// The user's home folder: shown as `~` on a Mac, left out on Windows.
  final String home;

  /// Whether this is a Windows computer.
  final bool windows;

  /// Ends the app. Where the window's close button only minimises it
  /// (Windows), the window itself has to offer the way out; a Mac has it
  /// in its menu bar.
  final VoidCallback? onQuit;

  String _short(String folder) => shortFolder(folder, home, windows: windows);

  /// The chosen files are listed in a popup; nothing is sent before the
  /// user says so there.
  Future<void> _sendFiles() async {
    final picked = await app.shell.chooseFiles(app.strings);
    if (picked.isNotEmpty) await send.prepare(picked);
  }

  Future<void> _sendText(BuildContext context) async {
    final targets = send.targets;
    if (targets.isEmpty) return;
    // What the box shows now: a text that comes back while it is open
    // was not seen in it, and must not be lost with the one sent from it.
    final draft = send.unsentText ?? '';
    final text = await showSendText(
      context,
      s: app.strings,
      target: app.strings.names([for (final device in targets) device.name]),
      initial: draft,
    );
    if (text != null) await send.sendText(text, draft: draft);
  }

  /// With nothing chosen yet, a lone device with the same code is chosen
  /// at once.
  void _codeChosen() {
    if (send.target == null) send.search();
  }

  @override
  Widget build(BuildContext context) => OnFront(
    onFront: () {
      // The chosen device may be somewhere else by now.
      send.cameToFront();
      // And a day may have gone by since a newer version was looked for.
      updater?.cameToFront();
    },
    child: PopupHost(
      app: app,
      send: send,
      updater: updater,
      child: _window(context),
    ),
  );

  Widget _window(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      backgroundColor: p.paper,
      body: ListenableBuilder(
        listenable: Listenable.merge([app, send, ?updater]),
        builder: (context, _) {
          final s = app.strings;
          final settings = app.settings;
          // The first screens lay themselves out: the whole window is
          // theirs.
          if (!settings.codeChosen) {
            return CodeSetup(app: app, onDone: _codeChosen);
          }
          final canSend = send.target != null && !send.running;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Everything but the status scrolls, so a long status in a
              // small window pushes nothing off the screen for good.
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(23, 22, 23, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SendToButton(send: send),
                      const SizedBox(height: 9),
                      // As high as the higher of the two, when the words
                      // of one take a second line.
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: ActionTile(
                                symbol: Symbol.file,
                                label: s.sendFiles,
                                onTap: canSend ? _sendFiles : null,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ActionTile(
                                symbol: Symbol.text,
                                label: s.sendTextButton,
                                onTap: canSend
                                    ? () => _sendText(context)
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 19),
                      DeskGroup(
                        title: s.thisComputer,
                        children: [
                          DeskRow(
                            label: s.deviceName,
                            child: NameField(
                              name: settings.name,
                              label: s.deviceName,
                              onSubmit: app.setName,
                            ),
                          ),
                          DeskRow(
                            label: s.yourCode,
                            child: _Code(
                              code: settings.code,
                              change: s.change,
                              onChange: () => changeCode(context, app),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 19),
                      DeskGroup(
                        title: s.receivingGroup,
                        children: [
                          _Folder(
                            title: s.saveTo,
                            path: _short(settings.folder),
                            change: s.change,
                            onChange: app.chooseFolder,
                            show: s.showInFinder,
                            onShow: app.showFolder,
                          ),
                          DeskSelect<bool>(
                            label: s.whenFilesArrive,
                            value: settings.askFirst,
                            options: {
                              false: s.saveAutomatically,
                              true: s.askMeFirst,
                            },
                            onChanged: app.setAskFirst,
                          ),
                          DeskSelect<bool>(
                            label: s.afterSaved,
                            value: settings.showOnReceive,
                            options: {
                              false: s.justNotify,
                              true: s.showThemInFinder,
                            },
                            onChanged: app.setShowOnReceive,
                          ),
                        ],
                      ),
                      const SizedBox(height: 19),
                      DeskGroup(
                        title: s.general,
                        children: [
                          DeskSwitch(
                            label: s.startAtLogin,
                            value: settings.startAtLogin,
                            onChanged: app.setStartAtLogin,
                          ),
                          DeskSelect<String>(
                            label: s.language,
                            value: languageChoice(app),
                            options: languageChoices(s),
                            onChanged: (key) => chooseLanguage(app, key),
                          ),
                          if (updater case final updater?) ...[
                            DeskUpdateRow(updater: updater, s: s),
                            DeskSwitch(
                              label: s.autoUpdate,
                              value: settings.autoUpdate,
                              onChanged: app.setAutoUpdate,
                            ),
                          ],
                          if (onQuit case final onQuit?)
                            DeskRow(
                              label: s.keepsRunning,
                              sentence: true,
                              child: AppButton(
                                label: s.quit,
                                kind: AppButtonKind.link,
                                onPressed: onQuit,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              statusView(app, send, warning: app.hint),
            ],
          );
        },
      ),
    );
  }
}

/// The code in two halves, never broken in two, and the way to another one.
class _Code extends StatelessWidget {
  const _Code({
    required this.code,
    required this.change,
    required this.onChange,
  });

  /// Six digits, unspaced.
  final String code;
  final String change;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        spacedCode(code),
        softWrap: false,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          fontFamily: 'Menlo',
          fontFamilyFallback: kFixedWidthFallback,
          letterSpacing: 0.85,
          height: 1.4,
          color: Palette.of(context).ink,
        ),
      ),
      const SizedBox(width: 12),
      Flexible(
        child: AppButton(
          label: change,
          kind: AppButtonKind.link,
          onPressed: onChange,
        ),
      ),
    ],
  );
}

/// Where received files go: the folder's [path] under its [title], the way
/// to another folder beside it, and the way to look into it underneath.
class _Folder extends StatelessWidget {
  const _Folder({
    required this.title,
    required this.path,
    required this.change,
    required this.onChange,
    required this.show,
    required this.onShow,
  });

  final String title;
  final String path;
  final String change;
  final VoidCallback onChange;
  final String show;
  final VoidCallback onShow;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 25),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: p.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                AppButton(
                  label: change,
                  kind: AppButtonKind.link,
                  onPressed: onChange,
                ),
              ],
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: SymbolIcon(Symbol.folder, size: 15, color: p.muted),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  path,
                  // A path reads from the left in every language.
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: 12, height: 1.45, color: p.muted),
                ),
              ),
            ],
          ),
          AppButton(
            label: show,
            kind: AppButtonKind.link,
            compact: true,
            symbol: Symbol.arrowRight,
            symbolAfter: true,
            onPressed: onShow,
          ),
        ],
      ),
    );
  }
}
