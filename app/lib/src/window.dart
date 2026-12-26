import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'activity_page.dart';
import 'circle_screens.dart';
import 'compose_page.dart';
import 'controller.dart';
import 'desk_home.dart';
import 'desk_settings.dart';
import 'design.dart';
import 'file_drops.dart';
import 'help_page.dart';
import 'joiner.dart';
import 'link_page.dart';
import 'popups.dart';
import 'send_controller.dart';
import 'sync_arrival.dart';
import 'sync_parts.dart';
import 'updater.dart';
import 'widgets.dart';

/// The app's one window on a computer: a home for sending (the devices
/// with their ticks, the cards and what runs) and, apart, the
/// Settings page, opened from the bar, with ⌘, on a Mac or Ctrl+, on
/// Windows, and from a Mac's app menu.
class DesktopWindow extends StatefulWidget {
  const DesktopWindow({
    super.key,
    required this.app,
    required this.send,
    required this.joiner,
    required this.home,
    this.windows = false,
    this.onQuit,
    this.updater,
  });

  final AppController app;
  final SendController send;

  /// Adds this computer to the user's other devices, with the six digits
  /// that one of them shows.
  final Joiner joiner;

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

  @override
  State<DesktopWindow> createState() => _DesktopWindowState();
}

class _DesktopWindowState extends State<DesktopWindow> {
  AppController get app => widget.app;
  SendController get send => widget.send;

  bool _settings = false;

  /// Whether Settings were opened with the focus on their button (the
  /// keyboard): only then it goes back there when they close.
  bool _settingsByKey = false;
  final _settingsButton = FocusNode(debugLabel: 'Settings button');
  final _windowKeys = FocusNode(debugLabel: 'Window', skipTraversal: true);
  final _settingsScope = FocusScopeNode(debugLabel: 'Settings');
  final _activityButton = FocusNode(debugLabel: 'Activity button');

  /// Opens Activity as a page over the window: Home stays as it is under
  /// it, with its devices, their ticks and order and where its list
  /// stands. Coming back puts the focus on the clock again when it was
  /// there: the clock was reached with the keyboard. After a click the
  /// focus was not on it, and nothing is drawn as focused afterwards.
  Future<void> _openActivity(BuildContext context) async {
    final focused = _activityButton.hasFocus;
    await ActivityScreen.open(context, app, send, home: widget.home);
    if (focused && mounted && !_settings) _activityButton.requestFocus();
  }

  @override
  void initState() {
    super.initState();
    app.shell.onOpenSettings = _openSettings;
    app.shell.onOpenHelp = _openHelp;
    send.addListener(_heldCame);
  }

  @override
  void didUpdateWidget(DesktopWindow old) {
    super.didUpdateWidget(old);
    if (old.send == send) return;
    old.send.removeListener(_heldCame);
    send.addListener(_heldCame);
  }

  /// What was shared from another program and waits for a device.
  Held? _held;

  /// Files were shared from another program and wait on Home: Settings,
  /// where nothing would show them, are left for it.
  void _heldCame() {
    final held = send.held;
    if (identical(held, _held)) return;
    _held = held;
    if (held != null && _settings && mounted) _closeSettings();
  }

  @override
  void dispose() {
    // A window that took this one's place has set its own already.
    if (app.shell.onOpenSettings == _openSettings) {
      app.shell.onOpenSettings = null;
    }
    if (app.shell.onOpenHelp == _openHelp) app.shell.onOpenHelp = null;
    send.removeListener(_heldCame);
    _settingsButton.dispose();
    _windowKeys.dispose();
    _activityButton.dispose();
    _settingsScope.dispose();
    super.dispose();
  }

  /// Opens Settings, which start on their first section. Before this
  /// computer has its key there is nothing to open, and an open Settings
  /// stays on its section. While a
  /// page or a box is in front of the window, the menu's Settings… does
  /// nothing, as the keys do there: the page keeps the keyboard, and what
  /// it holds (a send, an unsent text).
  void _openSettings() {
    if (!(ModalRoute.isCurrentOf(context) ?? true)) return;
    if (!app.hasKey || _settings) return;
    _settingsByKey = _settingsButton.hasFocus;
    setState(() => _settings = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _settings) _settingsScope.requestFocus();
    });
  }

  /// Opens the guide, as the question mark of the settings does, from
  /// the Mac's Help menu: over Home and over the settings. While a page
  /// or a box is in front of the window (the guide itself among them) it
  /// does nothing, as the menu's Settings… does there.
  void _openHelp() {
    if (!(ModalRoute.isCurrentOf(context) ?? true)) return;
    HelpPage.open(
      context,
      app,
      send: send,
      home: widget.home,
      toHome: _settings ? _closeSettings : null,
    );
  }

  void _closeSettings() {
    // A name that is being typed is handed over first, as when the field
    // loses its focus any other way.
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _settings = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Else the window itself takes the keyboard back: with the focus
      // nowhere its keys (Ctrl+V, Ctrl+,) would do nothing.
      (_settingsByKey ? _settingsButton : _windowKeys).requestFocus();
    });
  }

  Future<void> _sendText(BuildContext context) async {
    final targets = send.targets;
    if (targets.isEmpty) return;
    // While the box is open the ticked devices are asked whether they
    // are there.
    send.checkChosen();
    // What the box shows now: a text that comes back while it is open
    // was not seen in it, and must not be lost with the one sent from it.
    final draft = send.unsentText ?? '';
    final text = await showComposer(
      context,
      s: app.strings,
      recipients: [for (final device in targets) device.name],
      initial: draft,
    );
    if (text != null) await send.sendText(text, draft: draft);
  }

  /// Whether the window was shown the last time the system said.
  bool _shown = true;

  /// What auto-sync has to tell on home, if there is auto-sync: kept,
  /// because the tree cannot be asked while the window goes.
  SyncNews? _news;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _news = AutoSyncScope.read(context)?.news;
  }

  /// The window is shown, or hidden (closed: the app goes on beside the
  /// clock). Hidden, what is over is put away, as on a phone whose app
  /// is left: who opens the window again starts on home, and Activity
  /// keeps what was. Behind another program it is still shown.
  ///
  /// The devices are not looked for again every so often while it is
  /// shown (`SendController.onScreen`): only when it comes to the front
  /// and when **Search again** is pressed. A window left open behind
  /// other programs knocked at every device of the Wi-Fi each minute,
  /// and kept a phone that receives in the background awake.
  void _visible(bool visible) {
    final was = _shown;
    _shown = visible;
    // Written down: whether a system says "hidden" for a closed window
    // is only known from what it did.
    if (visible != was) app.events.screen(on: visible);
    // The window is open again: the ticked devices stand first. Not when
    // a shown window only comes to the front: a click that brings it
    // there could land on a tile that has just moved.
    if (visible && !was) send.homeOpened();
    if (visible || !was) return;
    send.leftScreen();
    app.links?.leftScreen();
    app.putAwayResults();
    _news?.dismiss();
  }

  @override
  Widget build(BuildContext context) => OnFront(
    onFront: () {
      // The chosen device may be somewhere else by now.
      send.cameToFront();
      // And a text that is open may be yesterday's.
      app.putAwayOldTexts();
      // And a day may have gone by since a newer version was looked for.
      widget.updater?.cameToFront();
    },
    onVisible: _visible,
    child: PopupHost(
      app: app,
      send: send,
      updater: widget.updater,
      home: widget.home,
      child: _window(context),
    ),
  );

  Widget _window(BuildContext context) {
    final p = Palette.of(context);
    return Scaffold(
      backgroundColor: p.paper,
      body: ListenableBuilder(
        listenable: Listenable.merge([app, send, ?widget.updater]),
        builder: (context, _) {
          final s = app.strings;
          // Nothing else until this computer has its key: it reaches no
          // device without one. The first start has the rest of the window
          // under the bar, on Windows as on a Mac.
          if (!app.hasKey) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DeskBar(s: s, windows: widget.windows),
                Expanded(
                  // The key, once there, starts a search of its own
                  // (`SendController`).
                  child: CircleSetup(app: app, joiner: widget.joiner),
                ),
              ],
            );
          }
          final canSend = send.sendable.isNotEmpty && !send.running;
          return CallbackShortcuts(
            bindings: {
              SingleActivator(
                LogicalKeyboardKey.comma,
                meta: !widget.windows,
                control: widget.windows,
              ): _openSettings,
              // Not in Settings: there the keys are the field's that is
              // typed in.
              if (!_settings)
                SingleActivator(
                  LogicalKeyboardKey.keyV,
                  meta: !widget.windows,
                  control: widget.windows,
                  includeRepeats: false,
                ): () =>
                    unawaited(app.shell.drops?.paste()),
            },
            // The window holds the keyboard from the start, so that the
            // shortcut works before anything was clicked.
            child: Focus(
              focusNode: _windowKeys,
              autofocus: true,
              skipTraversal: true,
              // Home stands on the design's wash, which goes on under
              // its bar; Settings on the plain page.
              child: DropZone(
                // Files dragged from another program: the whole of Home
                // takes them, and nothing else does (not Settings, not
                // a page over the window, not while a send runs).
                drops: app.shell.drops,
                active: !_settings && !send.running,
                label: s.dropToSend,
                // Files copied elsewhere and pasted here go the same way.
                onDropped: (paths) => dropToSend(app, send, paths),
                onNothingCopied: send.nothingCopied,
                child: PageGround(
                  wash: !_settings,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Over Settings the bar holds the way back and their
                      // name, on every system.
                      if (_settings)
                        DeskBar(
                          s: s,
                          windows: widget.windows,
                          title: s.settings,
                          onBack: _closeSettings,
                          // Help is here, on every section; the guide is
                          // a page over the window, so the section stays.
                          onHelp: () => HelpPage.open(
                            context,
                            app,
                            send: send,
                            home: widget.home,
                            toHome: _closeSettings,
                          ),
                        )
                      else
                        DeskBar(
                          s: s,
                          windows: widget.windows,
                          app: app,
                          clear: true,
                          onSettings: _openSettings,
                          onActivity: () => _openActivity(context),
                          activityFocus: _activityButton,
                          settingsFocus: _settingsButton,
                        ),
                      Expanded(
                        child: _settings
                            ? CallbackShortcuts(
                                bindings: {
                                  const SingleActivator(
                                    LogicalKeyboardKey.escape,
                                  ): _closeSettings,
                                },
                                // A scope of its own: what is focused on the page
                                // stays here, under the shortcut, and not with
                                // the route above it. It takes the keyboard when
                                // Settings open, so that Escape leaves them.
                                child: FocusScope(
                                  node: _settingsScope,
                                  child: DeskSettings(
                                    app: app,
                                    send: send,
                                    joiner: widget.joiner,
                                    home: widget.home,
                                    windows: widget.windows,
                                    updater: widget.updater,
                                    onQuit: widget.onQuit,
                                  ),
                                ),
                              )
                            : DeskHome(
                                app: app,
                                send: send,
                                // What is chosen is listed on a page;
                                // nothing is sent before the user says so
                                // there.
                                onSendFiles: canSend
                                    ? () => chooseFilesToSend(app, send)
                                    : null,
                                onSendFolder: canSend
                                    ? () => chooseFolderToSend(app, send)
                                    : null,
                                onSendText: canSend
                                    ? () => _sendText(context)
                                    : null,
                                onSendRecent: canSend
                                    ? () =>
                                          chooseRecentToSend(context, app, send)
                                    : null,
                                onShareLink: app.links == null
                                    ? null
                                    : () => shareByLink(app),
                                onAddDevice: () => showAddDevice(context, app),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
