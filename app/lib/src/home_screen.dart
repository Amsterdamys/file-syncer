import 'package:flutter/material.dart';

import 'controller.dart';
import 'l10n.dart';
import 'phone_settings.dart';
import 'send_controller.dart';
import 'widgets.dart';

/// Where the phone saves its screenshots.
const String kScreenshotsDir = '/storage/emulated/0/DCIM/Screenshots';

/// The phone's one screen: where to send, the three things to send, and how
/// things stand.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.app,
    required this.send,
    required this.hasAccess,
    required this.askAccess,
  });

  final AppController app;
  final SendController send;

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
    // The user may be coming back from the system's settings.
    if (state == AppLifecycleState.resumed) _checkAccess();
  }

  Future<void> _checkAccess() async {
    final had = _hasAccess;
    final has = await widget.hasAccess();
    if (!mounted) return;
    setState(() => _hasAccess = has);
    if (has && had != true) await widget.send.recount();
  }

  Future<void> _askAccess() async {
    await widget.askAccess();
    await _checkAccess();
  }

  Future<void> _sendFiles() async {
    final picked = await widget.app.shell.chooseFiles(widget.app.strings);
    if (picked.isNotEmpty) await widget.send.sendFiles(picked);
  }

  Future<void> _sendText() async {
    final text = await showSendText(
      context,
      s: widget.app.strings,
      initial: widget.send.unsentText ?? '',
    );
    if (text != null) await widget.send.sendText(text);
  }

  void _openSettings() => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => PhoneSettings(app: widget.app)),
  );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: widget.app,
      builder: (context, _) => _screen(text, widget.app.strings),
    );
  }

  Widget _screen(TextTheme text, Strings s) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('File Syncer'),
        actions: [
          IconButton(
            onPressed: _openSettings,
            icon: const Icon(Icons.settings),
            tooltip: s.settings,
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: switch (_hasAccess) {
            null => const Center(child: CircularProgressIndicator()),
            false => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(s.needsAccess, style: text.titleMedium),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _askAccess,
                    child: Text(s.allowAccess),
                  ),
                ],
              ),
            ),
            true when !widget.app.settings.codeChosen => CodeSetup(
              app: widget.app,
              onDone: () {
                if (widget.send.target == null) widget.send.search();
              },
            ),
            // Scrolls: held sideways, the screen is shorter than its content.
            true => SingleChildScrollView(
              child: ListenableBuilder(
                listenable: Listenable.merge([widget.app, widget.send]),
                builder: (context, _) => _content(text),
              ),
            ),
          },
        ),
      ),
    );
  }

  static final ButtonStyle _sendStyle = FilledButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: 12),
  );

  /// A button's label that is made smaller rather than broken in two when
  /// a language's words are long.
  static Widget _oneLine(String label) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(label, maxLines: 1, softWrap: false),
  );

  Widget _content(TextTheme text) {
    final send = widget.send;
    final s = widget.app.strings;
    final canSend = send.target != null && !send.running;
    final count = send.notSynced;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.sendTo, style: text.titleSmall),
        const SizedBox(height: 8),
        SendToButton(send: send),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonal(
                style: _sendStyle,
                onPressed: canSend ? _sendFiles : null,
                child: _oneLine(s.sendFiles),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.tonal(
                style: _sendStyle,
                onPressed: canSend ? _sendText : null,
                child: _oneLine(s.sendTextButton),
              ),
            ),
          ],
        ),
        const SizedBox(height: 36),
        Text(s.screenshotsFolder, style: text.titleSmall),
        const SizedBox(height: 8),
        // Side by side when they fit; in a language with longer words the
        // button goes underneath.
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              Text(
                count == null ? s.counting : s.notSynced(count),
                style: text.titleLarge,
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(120, 52),
                  textStyle: text.titleMedium,
                ),
                onPressed: canSend ? send.sync : null,
                child: Text(s.sync),
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
        Text(statusOf(widget.app, send), style: text.bodyLarge),
      ],
    );
  }
}
