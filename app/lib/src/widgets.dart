import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:screensync_protocol/protocol.dart';

import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'parts.dart';
import 'send_controller.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'transfer_parts.dart';

/// How a field to type into looks: on a phone and on a computer.
InputDecoration fieldDecoration(BuildContext context, {String? hint}) {
  final p = Palette.of(context);
  final phone = Device.phoneOf(context);
  final radius = BorderRadius.circular(phone ? 12 : 8);
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: p.muted, fontWeight: FontWeight.w400),
    filled: true,
    fillColor: phone ? p.surface : p.paper,
    hoverColor: Colors.transparent,
    isDense: true,
    counterText: '',
    contentPadding: phone
        ? const EdgeInsets.symmetric(horizontal: 14, vertical: 13)
        : const EdgeInsets.all(12),
    border: border(p.line),
    enabledBorder: border(phone ? p.muted : p.line),
    focusedBorder: border(p.accent, 2),
  );
}

/// The words above a field in a phone's sheet.
class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: Palette.of(context).ink,
      ),
    ),
  );
}

/// Tells [onFront] each time the app comes back to the front: a phone's
/// app opened again, a computer's window made the active one or shown
/// again after it was hidden.
class OnFront extends StatefulWidget {
  const OnFront({super.key, required this.onFront, required this.child});

  final VoidCallback onFront;
  final Widget child;

  @override
  State<OnFront> createState() => _OnFrontState();
}

class _OnFrontState extends State<OnFront> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) widget.onFront();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Asks for another name for this device and gives it to [app].
Future<void> changeName(BuildContext context, AppController app) async {
  final name = await showNameBox(
    context,
    s: app.strings,
    name: app.settings.name,
  );
  if (name != null) await app.setName(name);
}

/// Opens the page (on a phone) or the box (on a computer) this device's
/// [name] is changed in, in the language [s]; what was typed on Save,
/// `null` when it was left.
Future<String?> showNameBox(
  BuildContext context, {
  required Strings s,
  required String name,
}) {
  Widget build(BuildContext _) => _NameBox(s: s, name: name);
  return Device.phoneOf(context)
      ? showPage<String>(context, builder: build)
      : showPanel<String>(context, builder: build);
}

/// Where the name is changed: one state (the text, Save, the field's rules)
/// and two layouts. On a phone a page as the design's `android-name.png`:
/// the way back (which leaves the name as it was), the title, the words
/// about who sees it, the field, and Save. On a computer a box with the
/// field, Cancel and Save.
class _NameBox extends StatefulWidget {
  const _NameBox({required this.s, required this.name});

  final Strings s;
  final String name;

  @override
  State<_NameBox> createState() => _NameBoxState();
}

class _NameBoxState extends State<_NameBox> {
  late final _text = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _blank => _text.text.trim().isEmpty;

  void _save() {
    if (!_blank) Navigator.of(context).pop(_text.text);
  }

  /// The field, the same on both: at most [kMaxNameLength] letters, each
  /// word capital, Done saves.
  Widget _field(TextStyle style, InputDecoration decoration) => TextField(
    controller: _text,
    autofocus: true,
    maxLength: kMaxNameLength,
    textInputAction: TextInputAction.done,
    textCapitalization: TextCapitalization.words,
    onChanged: (_) => setState(() {}),
    onSubmitted: (_) => _save(),
    style: style,
    decoration: decoration,
  );

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final p = Palette.of(context);
    if (Device.phoneOf(context)) {
      OutlineInputBorder border(Color color, [double width = 1]) =>
          OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
            borderSide: BorderSide(color: color, width: width),
          );
      return AuxPage(
        title: s.deviceName,
        backLabel: MaterialLocalizations.of(context).backButtonTooltip,
        onBack: () => Navigator.of(context).maybePop(),
        body: [
          Semantics(
            container: true,
            label: s.nameHint,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      s.nameHint,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: p.muted,
                      ),
                    ),
                  ),
                ),
                _field(
                  TextStyle(fontSize: 17, color: p.ink),
                  fieldDecoration(context).copyWith(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    border: border(p.line),
                    enabledBorder: border(p.line),
                    focusedBorder: border(p.accent, 2),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TxButton(
            label: s.save,
            kind: AppButtonKind.primary,
            onPressed: _blank ? null : _save,
          ),
        ],
      );
    }
    return Panel(
      title: s.deviceName,
      symbol: Symbol.edit,
      cancelLabel: s.cancel,
      actions: [
        AppButton(
          label: s.save,
          kind: AppButtonKind.primary,
          onPressed: _blank ? null : _save,
        ),
      ],
      child: Semantics(
        container: true,
        label: s.nameHint,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(child: _FieldLabel(s.nameHint)),
            _field(
              TextStyle(fontSize: 16, color: p.ink),
              fieldDecoration(context),
            ),
          ],
        ),
      ),
    );
  }
}

/// How Flutter names a language of the interface. Serbian is written in
/// Latin letters here.
Locale localeOf(Lang lang) => switch (lang) {
  Lang.en => const Locale('en'),
  Lang.ru => const Locale('ru'),
  Lang.sr => const Locale.fromSubtags(languageCode: 'sr', scriptCode: 'Latn'),
};

/// The languages to choose from, each under the words it is shown by, in
/// the language [s]: the system's first (its key is empty), then the app's
/// own, each under its own name.
Map<String, String> languageChoices(Strings s) => {
  '': s.systemDefault,
  for (final lang in Lang.values) lang.code: stringsOf(lang).languageName,
};

/// Which of [languageChoices] is in force for [app].
String languageChoice(AppController app) {
  final chosen = app.settings.language;
  return Lang.values.any((lang) => lang.code == chosen) ? chosen! : '';
}

/// Sets the language to the one of [languageChoices] under [key].
Future<void> chooseLanguage(AppController app, String key) =>
    app.setLanguage(key.isEmpty ? null : key);

/// The app around [home], in the language of [app], so the words Flutter
/// brings itself ("Paste", "Back") are in it too, and in the design's
/// colours for light and dark. [phone] says which kind of device the parts
/// are drawn for; left out, the system the app runs on decides.
///
/// A change of the system's languages while the app runs reaches [app]
/// at once: with no language chosen, every page follows it.
class LocalizedApp extends StatefulWidget {
  const LocalizedApp({
    super.key,
    required this.app,
    required this.home,
    this.navigatorKey,
    this.phone,
  });

  final AppController app;
  final Widget home;
  final GlobalKey<NavigatorState>? navigatorKey;
  final bool? phone;

  @override
  State<LocalizedApp> createState() => _LocalizedAppState();
}

class _LocalizedAppState extends State<LocalizedApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    unawaited(widget.app.systemLanguagesChanged());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.app,
    builder: (context, _) {
      final app = widget.app;
      final phone = widget.phone;
      final material = MaterialApp(
        title: 'File Syncer',
        debugShowCheckedModeBanner: false,
        navigatorKey: widget.navigatorKey,
        locale: localeOf(app.strings.lang),
        supportedLocales: [for (final lang in Lang.values) localeOf(lang)],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: appTheme(Brightness.light, desktop: phone == false),
        darkTheme: appTheme(Brightness.dark, desktop: phone == false),
        // No page has a bar of its own to tell the system which colour its
        // clock and its buttons should have over the app's background.
        builder: (context, child) {
          final dark = Theme.of(context).brightness == Brightness.dark;
          final signs = dark ? Brightness.light : Brightness.dark;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: signs,
              statusBarBrightness: dark ? Brightness.dark : Brightness.light,
              systemNavigationBarColor: Palette.of(context).paper,
              systemNavigationBarIconBrightness: signs,
              // Newer Androids draw the app behind the bar and ignore the
              // colour; with three buttons they would lay a pale veil
              // over the page instead.
              systemNavigationBarContrastEnforced: false,
            ),
            child: child!,
          );
        },
        home: widget.home,
      );
      return switch (phone) {
        final phone? => Device(phone: phone, child: material),
        null => material,
      };
    },
  );
}

/// Lets the user choose what to send and lists it for them ([SendController
/// .prepare]): nothing is sent before they say so there.
///
/// Where the system chooses files and a folder in different dialogs
/// ([Shell.folderApart]: Windows, Android), the user is first asked which
/// of the two; elsewhere the one chooser takes both, or only files.
Future<void> chooseWhatToSend(
  BuildContext context,
  AppController app,
  SendController send,
) async {
  final shell = app.shell;
  final s = app.strings;
  var folder = false;
  if (shell.folderApart) {
    final what = await showPanel<bool>(
      context,
      builder: (context) => Panel(
        title: s.sendWhatTitle,
        symbol: Symbol.file,
        cancelLabel: s.cancel,
        actions: [
          AppButton(
            key: const ValueKey('send-what-files'),
            label: s.sendWhatFiles,
            kind: AppButtonKind.primary,
            symbol: Symbol.file,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          AppButton(
            key: const ValueKey('send-what-folder'),
            label: s.sendWhatFolder,
            symbol: Symbol.folder,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
        child: const SizedBox.shrink(),
      ),
    );
    if (what == null) return;
    folder = what;
  }
  if (!folder) {
    final picked = await shell.chooseFiles(s);
    if (picked.isNotEmpty) await send.prepare(picked);
    return;
  }
  final picked = await shell.chooseFolderToSend(s);
  if (picked == null) return;
  if (picked.isEmpty) return send.nothingInFolder();
  await send.prepare(picked);
}
