import 'package:flutter/material.dart';

import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'parts.dart';
import 'phone_settings.dart';
import 'phone_shell.dart';
import 'popups.dart';
import 'send_controller.dart';
import 'settings_parts.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'updater.dart';
import 'widgets.dart';

/// The phone's one screen: where to send, the two things to send, and how
/// things stand.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.app,
    required this.send,
    required this.hasAccess,
    required this.askAccess,
    this.updater,
  });

  final AppController app;
  final SendController send;

  /// Looks for newer versions of the app; `null` on a device that has no
  /// updates from inside the app (an iPhone, an iPad).
  final Updater? updater;

  /// Whether the app may read and write the phone's files.
  final Future<bool> Function() hasAccess;

  /// Takes the user to where they can allow it.
  final Future<void> Function() askAccess;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  bool? _hasAccess; // null until checked

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAccess();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // The user may be coming back from the system's settings.
    _checkAccess();
    // And the chosen device may be somewhere else by now.
    widget.send.cameToFront();
    // And a day may have gone by since a newer version was looked for.
    widget.updater?.cameToFront();
  }

  Future<void> _checkAccess() async {
    final has = await widget.hasAccess();
    if (!mounted) return;
    setState(() => _hasAccess = has);
  }

  Future<void> _askAccess() async {
    await widget.askAccess();
    await _checkAccess();
  }

  /// The chosen files are listed in a popup; nothing is sent before the
  /// user says so there.
  Future<void> _sendFiles() async {
    final picked = await widget.app.shell.chooseFiles(widget.app.strings);
    if (picked.isNotEmpty) await widget.send.prepare(picked);
  }

  Future<void> _sendText() async {
    final targets = widget.send.targets;
    if (targets.isEmpty) return;
    // What the box shows now: a text that comes back while it is open
    // was not seen in it, and must not be lost with the one sent from it.
    final draft = widget.send.unsentText ?? '';
    final s = widget.app.strings;
    final text = await showSendText(
      context,
      s: s,
      target: s.names([for (final device in targets) device.name]),
      initial: draft,
    );
    if (text != null) await widget.send.sendText(text, draft: draft);
  }

  void _openSettings() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PhoneSettings(app: widget.app, updater: widget.updater),
    ),
  );

  @override
  Widget build(BuildContext context) => PopupHost(
    app: widget.app,
    send: widget.send,
    updater: widget.updater,
    child: _page(context),
  );

  Widget _page(BuildContext context) => ListenableBuilder(
    listenable: widget.app,
    builder: (context, _) {
      final s = widget.app.strings;
      final p = Palette.of(context);
      return Scaffold(
        backgroundColor: p.paper,
        body: switch (_hasAccess) {
          null => Center(child: CircularProgressIndicator(color: p.accent)),
          false => IntroPage(
            art: const Schematic(lead: Symbol.folder, end: Symbol.file),
            title: s.accessTitle,
            text: s.needsAccess(phoneFolderShown(widget.app.settings.folder)),
            actions: [
              AppButton(
                label: s.allowAccess,
                kind: AppButtonKind.primary,
                symbol: Symbol.folder,
                onPressed: _askAccess,
              ),
            ],
          ),
          true when !widget.app.settings.codeChosen => CodeSetup(
            app: widget.app,
            onDone: () {
              if (widget.send.target == null) widget.send.search();
            },
          ),
          true => _home(context, s),
        },
      );
    },
  );

  Widget _home(BuildContext context, Strings s) {
    final pad = pageGutter(context);
    final short = isShort(context);
    final top = short ? 12.0 : 22.0;
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: Masthead(
              trailing: IconAction(
                symbol: Symbol.settings,
                label: s.settings,
                onPressed: _openSettings,
              ),
            ),
          ),
          Expanded(
            // Scrolls: held sideways, the screen is shorter than its
            // content. With room to spare the status stands at the bottom.
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(pad, top, pad, 16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (box.maxHeight - top - 16).clamp(
                      0,
                      double.infinity,
                    ),
                  ),
                  child: ListenableBuilder(
                    listenable: Listenable.merge([widget.app, widget.send]),
                    builder: (context, _) => _content(context, s),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, Strings s) {
    final send = widget.send;
    final canSend = send.target != null && !send.running;
    final wide = MediaQuery.sizeOf(context).width >= 580;
    final target = SendToButton(send: send);
    final actions = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ActionTile(
          symbol: Symbol.file,
          label: s.sendFiles,
          onTap: canSend ? _sendFiles : null,
        ),
        SizedBox(height: wide ? 8 : 10),
        ActionTile(
          symbol: Symbol.text,
          label: s.sendTextButton,
          onTap: canSend ? _sendText : null,
        ),
      ],
    );
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: target),
              const SizedBox(width: 14),
              Expanded(child: actions),
            ],
          )
        else
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [target, const SizedBox(height: 14), actions],
          ),
        Padding(
          padding: EdgeInsets.only(top: wide ? 10 : 14),
          child: statusView(widget.app, send),
        ),
      ],
    );
  }
}
