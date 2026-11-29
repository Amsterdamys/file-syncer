import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:screensync_protocol/protocol.dart';

import 'controller.dart';
import 'l10n.dart';
import 'send_controller.dart';
import 'text.dart';

/// The one status line of a device, for both directions.
String statusOf(AppController app, SendController send) => statusLine(
  s: app.strings,
  now: app.now(),
  problem: app.problem,
  sending: send.sending,
  receiving: app.receiving,
  sent: send.lastSent,
  received: app.lastReceived,
);

/// Shows the device files are sent to, or "Choose a device…". A tap starts
/// a search and opens the list of devices found on the Wi-Fi.
class SendToButton extends StatelessWidget {
  const SendToButton({super.key, required this.send});

  final SendController send;

  void _open(BuildContext context) {
    send.search();
    showDialog<void>(
      context: context,
      builder: (_) => DeviceList(send: send),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([send, send.app]),
    builder: (context, _) => OutlinedButton(
      onPressed: () => _open(context),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              send.target?.name ?? send.app.strings.chooseDevice,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const Icon(Icons.arrow_drop_down),
        ],
      ),
    ),
  );
}

/// The devices found on the Wi-Fi right now, by name; a tap chooses one.
class DeviceList extends StatelessWidget {
  const DeviceList({super.key, required this.send});

  final SendController send;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(send.app.strings.sendTo),
    contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
    content: SizedBox(
      width: 360,
      child: ListenableBuilder(
        listenable: Listenable.merge([send, send.app]),
        builder: (context, _) {
          final s = send.app.strings;
          final devices = send.devices;
          final chosen = send.target?.id;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (devices.isNotEmpty)
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final device in devices)
                        ListTile(
                          title: Text(
                            device.peer.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          selected: device.peer.id == chosen,
                          trailing: device.peer.id == chosen
                              ? const Icon(Icons.check)
                              : null,
                          // Closed first: a second tap while the
                          // choice is saved must not close the screen
                          // underneath.
                          onTap: () {
                            Navigator.of(context).pop();
                            send.choose(device);
                          },
                        ),
                    ],
                  ),
                ),
              if (send.searching)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 12),
                      Text(s.searching),
                    ],
                  ),
                )
              else if (devices.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
                  child: Text(s.noDevices),
                ),
            ],
          );
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(send.app.strings.cancel),
      ),
    ],
  );
}

/// Opens the "Send text" box in the language [s], with [initial] already
/// in it; the typed text on Share, `null` on Cancel.
Future<String?> showSendText(
  BuildContext context, {
  required Strings s,
  String initial = '',
}) => showDialog<String>(
  context: context,
  builder: (_) => _SendTextBox(initial: initial, s: s),
);

class _SendTextBox extends StatefulWidget {
  const _SendTextBox({required this.initial, required this.s});

  final String initial;
  final Strings s;

  @override
  State<_SendTextBox> createState() => _SendTextBoxState();
}

class _SendTextBoxState extends State<_SendTextBox> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A phone held sideways with its keyboard up leaves a strip: no title
    // and a short field there, so the text being typed stays in sight.
    final room =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    final tight = room < 400;
    return AlertDialog(
      title: tight ? null : Text(widget.s.sendTextTitle),
      scrollable: true,
      insetPadding: tight
          ? const EdgeInsets.symmetric(horizontal: 40, vertical: 4)
          : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      contentPadding: tight
          ? const EdgeInsets.fromLTRB(16, 8, 16, 0)
          : const EdgeInsets.fromLTRB(24, 16, 24, 0),
      actionsPadding: tight
          ? const EdgeInsets.fromLTRB(16, 0, 16, 4)
          : const EdgeInsets.fromLTRB(24, 8, 24, 16),
      content: SizedBox(
        width: 380,
        child: TextField(
          controller: _text,
          autofocus: true,
          minLines: tight ? 1 : 5,
          maxLines: tight ? 2 : 10,
          keyboardType: TextInputType.multiline,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            isDense: tight,
          ),
        ),
      ),
      actions: _actions(context),
    );
  }

  List<Widget> _actions(BuildContext context) => [
    TextButton(
      onPressed: () => Navigator.of(context).pop(),
      child: Text(widget.s.cancel),
    ),
    FilledButton(
      onPressed: _text.text.trim().isEmpty
          ? null
          : () => Navigator.of(context).pop(_text.text),
      child: Text(widget.s.share),
    ),
  ];
}

/// Opens the box a code is typed into, in the language [s]; the six digits
/// on Save, `null` on Cancel. With [offerNew] the box can also make a new
/// code up.
Future<String?> showCodeBox(
  BuildContext context, {
  required Strings s,
  bool offerNew = false,
}) => showDialog<String>(
  context: context,
  builder: (_) => _CodeBox(s: s, offerNew: offerNew),
);

class _CodeBox extends StatefulWidget {
  const _CodeBox({required this.s, required this.offerNew});

  final Strings s;
  final bool offerNew;

  @override
  State<_CodeBox> createState() => _CodeBoxState();
}

class _CodeBoxState extends State<_CodeBox> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final code = cleanCode(_text.text);
    if (code != null) Navigator.of(context).pop(code);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return AlertDialog(
      title: Text(s.enterCode),
      scrollable: true,
      content: SizedBox(
        width: 280,
        child: TextField(
          controller: _text,
          autofocus: true,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(letterSpacing: 4),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            helperText: s.codeHint,
          ),
        ),
      ),
      actions: [
        if (widget.offerNew)
          TextButton(
            onPressed: () => setState(() => _text.text = newCode()),
            child: Text(s.newCodeButton),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: cleanCode(_text.text) == null ? null : _save,
          child: Text(s.save),
        ),
      ],
    );
  }
}

/// This device's code, and the way to give it another one.
class CodeRow extends StatelessWidget {
  const CodeRow({super.key, required this.app, this.dense = false});

  final AppController app;

  /// Takes as little height as it can: for a window with much in it.
  final bool dense;

  Future<void> _change(BuildContext context) async {
    final code = await showCodeBox(context, s: app.strings, offerNew: true);
    if (code != null) await app.setCode(code);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) => Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 4,
      children: [
        Text(
          spacedCode(app.settings.code),
          style:
              (dense
                      ? Theme.of(context).textTheme.titleMedium
                      : Theme.of(context).textTheme.titleLarge)
                  ?.copyWith(letterSpacing: 2),
        ),
        OutlinedButton(
          style: dense
              ? OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                )
              : null,
          onPressed: () => _change(context),
          child: Text(app.strings.changeCode),
        ),
      ],
    ),
  );
}

/// What a new device shows before anything else: what a code is for, and
/// the two ways to get one. [onDone] is called once the device has one.
class CodeSetup extends StatelessWidget {
  const CodeSetup({super.key, required this.app, this.onDone});

  final AppController app;
  final void Function()? onDone;

  /// Keeps the code the device made for itself, and shows it: it has to be
  /// typed on the other devices.
  Future<void> _create(BuildContext context) async {
    final s = app.strings;
    final code = app.settings.code;
    // Put up before the code counts as chosen: this screen goes away then.
    final shown = showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        content: Text(s.codeCreated(spacedCode(code))),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(s.close),
          ),
        ],
      ),
    );
    final chosen = await app.setCode(code);
    await shown;
    if (chosen) onDone?.call();
  }

  Future<void> _enter(BuildContext context) async {
    final code = await showCodeBox(context, s: app.strings);
    if (code != null && await app.setCode(code)) onDone?.call();
  }

  @override
  Widget build(BuildContext context) {
    final s = app.strings;
    return Center(
      child: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                s.codeSetupText,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => _create(context),
                child: Text(s.createCode),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => _enter(context),
                child: Text(s.haveCode),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A one-line field for this device's name. It hands the text to [onSubmit]
/// on Enter and when the field loses focus, but only when it differs from
/// [name].
class NameField extends StatefulWidget {
  const NameField({super.key, required this.name, required this.onSubmit});

  final String name;
  final void Function(String name) onSubmit;

  @override
  State<NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<NameField> {
  late final TextEditingController _text = TextEditingController(
    text: widget.name,
  );
  late final FocusNode _focus = FocusNode()..addListener(_focusChanged);

  void _focusChanged() {
    if (!_focus.hasFocus) _submit();
  }

  /// What was handed over last, so Enter followed by the loss of focus
  /// doesn't hand the same text over twice.
  late String _handed = widget.name;

  void _submit() {
    if (_text.text == _handed) return;
    _handed = _text.text;
    widget.onSubmit(_text.text);
  }

  @override
  void didUpdateWidget(NameField old) {
    super.didUpdateWidget(old);
    // The saved name may differ from what was typed (trimmed, cut short).
    if (widget.name != old.name) {
      _handed = widget.name;
      if (widget.name != _text.text) _text.text = widget.name;
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    focusNode: _focus,
    maxLength: kMaxNameLength,
    textInputAction: TextInputAction.done,
    onSubmitted: (_) => _submit(),
    decoration: const InputDecoration(
      isDense: true,
      counterText: '',
      border: OutlineInputBorder(),
    ),
  );
}

/// How Flutter names a language of the interface. Serbian is written in
/// Latin letters here.
Locale localeOf(Lang lang) => switch (lang) {
  Lang.en => const Locale('en'),
  Lang.ru => const Locale('ru'),
  Lang.sr => const Locale.fromSubtags(languageCode: 'sr', scriptCode: 'Latn'),
};

/// The app around [home], in the language of [app], so the words Flutter
/// brings itself ("Paste", "Back") are in it too.
class LocalizedApp extends StatelessWidget {
  const LocalizedApp({
    super.key,
    required this.app,
    required this.home,
    this.navigatorKey,
  });

  final AppController app;
  final Widget home;
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) => MaterialApp(
      title: 'File Syncer',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      locale: localeOf(app.strings.lang),
      supportedLocales: [for (final lang in Lang.values) localeOf(lang)],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.dark,
      ),
      home: home,
    ),
  );
}

/// Chooses the language of the interface: the system's, or one of the
/// app's, each under its own name.
class LanguagePicker extends StatelessWidget {
  const LanguagePicker({super.key, required this.app});

  final AppController app;

  /// Stands for "the system's language" in the list.
  static const String _system = '';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final chosen = app.settings.language;
      final known = Lang.values.any((lang) => lang.code == chosen);
      return DropdownButton<String>(
        value: known ? chosen : _system,
        isDense: true,
        underline: const SizedBox.shrink(),
        onChanged: (code) {
          if (code != null) app.setLanguage(code == _system ? null : code);
        },
        items: [
          DropdownMenuItem(
            value: _system,
            child: Text(app.strings.systemDefault),
          ),
          for (final lang in Lang.values)
            DropdownMenuItem(
              value: lang.code,
              child: Text(stringsOf(lang).languageName),
            ),
        ],
      );
    },
  );
}
