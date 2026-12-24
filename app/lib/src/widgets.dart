import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:screensync_protocol/protocol.dart';

import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'phone_shell.dart';
import 'prefs_parts.dart';
import 'recent_page.dart';
import 'send_controller.dart';
import 'settings.dart';
import 'sheets.dart';
import 'shell.dart';
import 'system_pictures.dart';
import 'tide_page.dart';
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

/// Whether the app is on the screen in [state]: a phone's app open, a
/// computer's window shown, also behind another program's. Before the
/// system has said anything it is taken to be.
bool onScreenIn(AppLifecycleState? state) => switch (state) {
  null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
  AppLifecycleState.hidden ||
  AppLifecycleState.paused ||
  AppLifecycleState.detached => false,
};

/// Tells [onFront] each time the app comes back to the front: a phone's
/// app opened again, a computer's window made the active one or shown
/// again after it was hidden. And tells [onVisible] whether the app is on
/// the screen ([onScreenIn]): from the start, at each change, and that it
/// is not when this goes.
class OnFront extends StatefulWidget {
  const OnFront({
    super.key,
    required this.onFront,
    this.onVisible,
    required this.child,
  });

  final VoidCallback onFront;
  final void Function(bool visible)? onVisible;
  final Widget child;

  @override
  State<OnFront> createState() => _OnFrontState();
}

class _OnFrontState extends State<OnFront> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.onVisible?.call(onScreenIn(WidgetsBinding.instance.lifecycleState));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.onVisible?.call(false);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    widget.onVisible?.call(onScreenIn(state));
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

/// Opens the page this device's [name] is changed on, in the language
/// [s]; what was typed on Save, `null` when it was left.
Future<String?> showNameBox(
  BuildContext context, {
  required Strings s,
  required String name,
}) => showPage<String>(
  context,
  builder: (_) => _NamePage(s: s, name: name),
);

/// **Rename this device**, as the design's page: who sees the name, the
/// field with the name it has now, Save and Cancel. A blank name is not
/// taken: Save says to enter one first. The way back and Cancel leave the
/// name as it was.
class _NamePage extends StatefulWidget {
  const _NamePage({required this.s, required this.name});

  final Strings s;
  final String name;

  @override
  State<_NamePage> createState() => _NamePageState();
}

class _NamePageState extends State<_NamePage> {
  late final _text = TextEditingController(text: widget.name);

  /// Save was pressed on a blank name; until something is typed.
  bool _refused = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    if (_text.text.trim().isEmpty) {
      setState(() => _refused = true);
      return;
    }
    Navigator.of(context).pop(_text.text);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final p = Palette.of(context);
    void close() => Navigator.of(context).maybePop();
    // While the keyboard is elsewhere: a rim that is seen on a phone's
    // white field, as its other fields have ([fieldDecoration]).
    final rest = Device.phoneOf(context) ? p.muted : p.line;
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );
    return TidePage(
      barTitle: s.settings,
      title: s.renameTitle,
      width: kPrefsPageWidth + 2 * kTidePagePad,
      onBack: close,
      onEscape: close,
      // The field has the keyboard.
      takesFocus: false,
      actions: const [],
      body: [
        PrefsNote(s.nameHint, lead: true),
        Semantics(
          container: true,
          label: s.deviceName,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: Text(
                    s.deviceName,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                ),
              ),
              // At most [kMaxNameLength] letters, each word capital; Done
              // saves.
              TextField(
                controller: _text,
                autofocus: true,
                maxLength: kMaxNameLength,
                textInputAction: TextInputAction.done,
                textCapitalization: TextCapitalization.words,
                onChanged: (_) => setState(() => _refused = false),
                onSubmitted: (_) => _save(),
                style: TextStyle(fontSize: 18, height: 1.2, color: p.ink),
                decoration: fieldDecoration(context).copyWith(
                  fillColor: p.surface,
                  contentPadding: const EdgeInsets.all(15),
                  border: border(rest),
                  enabledBorder: border(_refused ? p.danger : rest),
                  focusedBorder: border(_refused ? p.danger : p.accent, 2),
                ),
              ),
            ],
          ),
        ),
        StatusNote(_refused ? s.nameBlank : null, bad: true),
        const SizedBox(height: 10),
        TxButton(
          key: const ValueKey('name-save'),
          label: s.save,
          kind: AppButtonKind.primary,
          onPressed: _save,
        ),
        const SizedBox(height: 10),
        TxButton(
          key: const ValueKey('name-cancel'),
          label: s.cancel,
          kind: AppButtonKind.quiet,
          onPressed: close,
        ),
      ],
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
/// What Flutter calls the look the user chose.
ThemeMode themeModeOf(Appearance appearance) => switch (appearance) {
  Appearance.system => ThemeMode.system,
  Appearance.light => ThemeMode.light,
  Appearance.dark => ThemeMode.dark,
};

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
  /// The pictures of films and documents, for every list of files.
  late final _pictures = SystemPictures(
    widget.app.shell.smallPicture,
    only: _onlyByPhone(widget.app.shell),
  );

  /// On an Android phone: which files only the phone can make a picture
  /// of, a photo's too (documents the app reads through the phone).
  static bool Function(String path)? _onlyByPhone(Shell shell) =>
      shell is PhoneShell ? shell.pictureByPhone : null;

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
        // The system's look, or the one chosen for this device. A change
        // repaints what is on screen in place: no page is built anew.
        themeMode: themeModeOf(app.settings.appearance),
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
            child: SystemPicturesScope(pictures: _pictures, child: child!),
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

/// Lets the user choose files to send and lists them ([SendController
/// .prepare]): nothing is sent before they say so there. While the
/// chooser is open the ticked devices are asked whether they are there
/// ([SendController.checkChosen]); the chooser does not wait for that.
Future<void> chooseFilesToSend(AppController app, SendController send) async {
  send.checkChosen();
  final picked = await app.shell.chooseFiles(app.strings);
  if (picked.isNotEmpty) await send.prepare(picked);
}

/// What was dragged onto the window and let go there ([paths]) is
/// listed in the same way: a folder as its files. With no device ticked
/// it says to choose one, as the cards do.
Future<void> dropToSend(
  AppController app,
  SendController send,
  List<String> paths,
) async {
  send.checkChosen();
  final picked = pickedFromPaths(paths);
  if (picked.isEmpty) return send.nothingInFolder();
  await send.prepare(picked);
}

/// The same for photos and videos, from the system's own picker.
Future<void> chooseMediaToSend(AppController app, SendController send) async {
  send.checkChosen();
  final picked = await app.shell.chooseMediaToSend(app.strings);
  if (picked.isNotEmpty) await send.prepare(picked, from: PickSource.media);
}

/// The same for recent files, from the app's own page of them
/// ([RecentPage]).
Future<void> chooseRecentToSend(
  BuildContext context,
  AppController app,
  SendController send,
) async {
  send.checkChosen();
  await RecentPage.choose(
    context,
    app,
    action: recentReviewAction,
    goOn: (picked) => send.prepare(picked, from: PickSource.recent),
  );
}

/// The same for a folder: its files are listed with where they lie. A
/// folder with nothing to send is said, and nothing is listed.
Future<void> chooseFolderToSend(AppController app, SendController send) async {
  send.checkChosen();
  final picked = await app.shell.chooseFolderToSend(app.strings);
  if (picked == null) return;
  if (picked.isEmpty) return send.nothingInFolder();
  await send.prepare(picked, from: PickSource.folder);
}
