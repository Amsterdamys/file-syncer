import 'package:flutter/material.dart';

import 'file_names.dart';
import 'circle_screens.dart';
import 'controller.dart';
import 'design.dart';
import 'joiner.dart';
import 'send_controller.dart';
import 'settings_parts.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'update_parts.dart';
import 'updater.dart';
import 'widgets.dart';
import 'tutorial_page.dart';
import 'connection_page.dart';

/// The parts of a computer's Settings page.
enum DeskSection { device, receiving, general }

/// A computer's Settings page: the way back to home, the heading, the
/// three sections to choose from (a row of tabs in a narrow window, a
/// sidebar in a wide one) and the chosen section's groups.
///
/// Opening the page puts the focus on the chosen section's item, so that
/// the keyboard can go on from there.
class DeskSettings extends StatefulWidget {
  const DeskSettings({
    super.key,
    required this.app,
    required this.send,
    required this.joiner,
    required this.home,
    required this.windows,
    required this.section,
    required this.onSection,
    required this.onBack,
    this.updater,
    this.onQuit,
  });

  final AppController app;

  /// What the last search found: joining other devices leaves them.
  final SendController send;

  /// Adds this computer to the user's other devices, with the six digits
  /// that one of them shows.
  final Joiner joiner;

  /// The user's home folder: shown as `~` on a Mac, left out on Windows.
  final String home;
  final bool windows;
  final DeskSection section;
  final ValueChanged<DeskSection> onSection;

  /// Goes back to home.
  final VoidCallback onBack;

  /// Looks for newer versions of the app; `null` where there is no such
  /// thing.
  final Updater? updater;

  /// Ends the app, where the window's close button only minimises it.
  final VoidCallback? onQuit;

  @override
  State<DeskSettings> createState() => _DeskSettingsState();
}

class _DeskSettingsState extends State<DeskSettings> {
  /// Start over made a new key while these settings were open.
  bool _startedOver = false;

  final _items = {
    for (final section in DeskSection.values)
      section: FocusNode(debugLabel: section.name),
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _items[widget.section]!.requestFocus();
    });
  }

  @override
  void dispose() {
    for (final node in _items.values) {
      node.dispose();
    }
    super.dispose();
  }

  /// The design measures the window's whole width: the page is at most
  /// [_widest] wide with its padding; the sections stand in a sidebar,
  /// [_sidebarWidth] wide, from [_sidebarFrom]; at [_narrow] or less the
  /// tabs lose their signs and the rows put their control under their
  /// name.
  static const double _widest = 860;
  static const double _sidebarFrom = 760;
  static const double _sidebarWidth = 165;
  static const double _narrow = 435;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = widget.app.strings;
    final width = MediaQuery.sizeOf(context).width;
    final narrow = width <= _narrow;
    final pad = (width * 0.035).clamp(16.0, 36.0);
    // A word of a section that would not fit where it stands, as with very
    // large text, would be cut in two: then the sidebar gives way to the
    // tabs, and the tabs stand one under the other, each as wide as the
    // page. Each is measured as the chosen one draws it, in bold.
    bool wordsFitIn(double room) =>
        [s.thisComputer, s.receivingGroup, s.general].every(
          (label) =>
              wordsFit(context, label, _NavItem.style(p.accent, true), room),
        );
    final sidebar =
        width >= _sidebarFrom && wordsFitIn(_sidebarWidth - 2 * 10 - 16 - 7);
    final page = (width < _widest ? width : _widest) - 2 * pad;
    final tabsStack =
        !sidebar &&
        !wordsFitIn((page - 2 * 3) / 3 - (narrow ? 2 * 6 : 2 * 10 + 16 + 7));
    final items = [
      for (final (section, symbol, label) in [
        (DeskSection.device, Symbol.laptop, s.thisComputer),
        (DeskSection.receiving, Symbol.download, s.receivingGroup),
        (DeskSection.general, Symbol.settings, s.general),
      ])
        _NavItem(
          symbol: symbol,
          label: label,
          selected: widget.section == section,
          // Narrow tabs have no room for their signs.
          showSymbol: !narrow,
          focusNode: _items[section]!,
          onTap: () => widget.onSection(section),
        ),
    ];
    final body = _section(context);
    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _widest),
          child: Padding(
            padding: EdgeInsets.all(pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AppButton(
                    label: s.backToHome,
                    kind: AppButtonKind.link,
                    symbol: Symbol.arrowLeft,
                    onPressed: widget.onBack,
                  ),
                ),
                const SizedBox(height: 10),
                Semantics(
                  header: true,
                  child: Text(
                    s.settings,
                    textScaler: headingScaler(context),
                    style: TextStyle(
                      fontSize: deskHeadingSize(context),
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.045 * deskHeadingSize(context),
                      height: 1.13,
                      color: p.ink,
                    ),
                  ),
                ),
                SizedBox(height: narrow ? 14 : 20),
                if (sidebar)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: _sidebarWidth,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 3,
                          children: items,
                        ),
                      ),
                      const SizedBox(width: 28),
                      Expanded(child: body),
                    ],
                  )
                else ...[
                  Container(
                    padding: const EdgeInsets.only(bottom: 5),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: p.line)),
                    ),
                    child: tabsStack
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 3,
                            children: items,
                          )
                        // As high as the highest, when the words of one
                        // take a second line.
                        : IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 3,
                              children: [
                                for (final item in items) Expanded(child: item),
                              ],
                            ),
                          ),
                  ),
                  const SizedBox(height: 20),
                  body,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _short(String folder) =>
      shortFolder(folder, widget.home, windows: widget.windows);

  /// The chosen section: its heading (`.dp-pane h2`), then its cards, 10
  /// apart.
  Widget _section(BuildContext context) {
    final app = widget.app;
    final p = Palette.of(context);
    final s = app.strings;
    final settings = app.settings;
    final updater = widget.updater;
    final onQuit = widget.onQuit;
    final (title, cards) = switch (widget.section) {
      DeskSection.device => (
        s.thisComputer,
        <Widget>[
          DeskGroup(
            children: [
              DeskInfoRow(
                label: s.deviceName,
                value: settings.name,
                action: AppButton(
                  label: s.change,
                  semanticLabel: '${s.change} · ${s.deviceName}',
                  symbol: Symbol.edit,
                  onPressed: () => changeName(context, app),
                ),
              ),
              DeskRow(
                label: s.yourDevices,
                child: AppButton(
                  label: s.addDevice,
                  semanticLabel: '${s.addDevice} · ${s.yourDevices}',
                  symbol: Symbol.plus,
                  onPressed: () => showAddingBox(context, app),
                ),
              ),
              DeskRow(
                label: s.otherDevices,
                child: AppButton(
                  label: s.joinButton,
                  semanticLabel: '${s.joinButton} · ${s.otherDevices}',
                  symbol: Symbol.link,
                  onPressed: () => showJoinBox(
                    context,
                    app,
                    widget.joiner,
                    leaving: devicesToLeave(widget.send),
                  ),
                ),
              ),
              DeskRow(
                label: s.keyLabel,
                child: AppButton(
                  label: s.startOverButton,
                  semanticLabel: '${s.startOverButton} · ${s.keyLabel}',
                  kind: AppButtonKind.danger,
                  onPressed: () async {
                    if (await startOverWithNewKey(context, app) && mounted) {
                      setState(() => _startedOver = true);
                    }
                  },
                ),
              ),
            ],
          ),
          // What Start over did, as a look for updates says what it found
          // under its own card.
          if (_startedOver)
            DeskFeedback(
              s.startOverDone,
              color: p.good,
              sign: Symbol.checkCircle,
            ),
          // `.dp-note` under the card (`preferences.css:46`).
          Text(
            s.circleNote,
            style: TextStyle(fontSize: 13, height: 1.45, color: p.muted),
          ),
        ],
      ),
      DeskSection.receiving => (
        s.receivingGroup,
        <Widget>[
          DeskGroup(
            children: [
              _Folder(
                title: s.receivingFolder,
                path: _short(settings.folder),
                change: s.change,
                changeName: '${s.change} · ${s.receivingFolder}',
                onChange: app.chooseFolder,
                show: s.showInFinder,
                onShow: app.showFolder,
              ),
              DeskSelect<bool>(
                label: s.whenFilesArrive,
                value: settings.askFirst,
                options: {false: s.saveAutomatically, true: s.askMeFirst},
                onChanged: app.setAskFirst,
              ),
              DeskSelect<bool>(
                label: s.afterSaved,
                value: settings.showOnReceive,
                options: {false: s.justNotify, true: s.showThemInFinder},
                onChanged: app.setShowOnReceive,
              ),
            ],
          ),
        ],
      ),
      DeskSection.general => (
        s.general,
        <Widget>[
          DeskGroup(
            children: [
              DeskSelect<String>(
                label: s.language,
                value: languageChoice(app),
                options: languageChoices(s),
                onChanged: (key) => chooseLanguage(app, key),
              ),
              DeskSwitch(
                label: s.startAtLogin,
                value: settings.startAtLogin,
                onChanged: app.setStartAtLogin,
              ),
              // A row that is its button: the words are too long to
              // share a line with one.
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 57),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AppButton(
                      label: s.tutorialRow,
                      symbol: Symbol.play,
                      onPressed: () => TutorialPage.open(context, app),
                    ),
                  ),
                ),
              ),
              if (widget.send.connection != null)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 57),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AppButton(
                        label: s.checkConnection,
                        symbol: Symbol.wifi,
                        onPressed: () =>
                            ConnectionPage.open(context, app, widget.send),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (updater != null)
            DeskGroup(
              title: s.updates,
              children: [
                DeskUpdateRow(updater: updater, s: s),
                DeskSwitch(
                  label: s.autoUpdate,
                  value: settings.autoUpdate,
                  onChanged: app.setAutoUpdate,
                ),
              ],
            ),
          if (updater != null) DeskUpdateResult(updater: updater, s: s),
          if (onQuit != null)
            // `.dp-quit`: 14 more above it, 7 between the button and its
            // words.
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 7,
                children: [
                  AppButton(
                    label: s.quitApp,
                    kind: AppButtonKind.danger,
                    onPressed: onQuit,
                  ),
                  Text(
                    s.quitNote,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: p.muted,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.475,
              height: 1.25,
              color: p.ink,
            ),
          ),
        ),
        ...cards,
      ],
    );
  }
}

/// One section to choose: a tab or an entry of the sidebar. The chosen one
/// has the tint ground and the accent words; the keyboard's focus, and
/// only it, is a ring round the item.
class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.symbol,
    required this.label,
    required this.selected,
    required this.showSymbol,
    required this.focusNode,
    required this.onTap,
  });

  final Symbol symbol;
  final String label;
  final bool selected;
  final bool showSymbol;
  final FocusNode focusNode;
  final VoidCallback onTap;

  /// Its words: bold when it is the chosen one.
  static TextStyle style(Color color, bool selected) => TextStyle(
    fontSize: 13,
    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
    height: 1.25,
    color: color,
  );

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addHighlightModeListener(_highlight);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_highlight);
    super.dispose();
  }

  void _highlight(FocusHighlightMode _) {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final selected = widget.selected;
    final showSymbol = widget.showSymbol;
    final color = selected ? p.accent : p.muted;
    final ring =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return Semantics(
      button: true,
      selected: selected,
      label: widget.label,
      child: Material(
        color: selected ? p.tint : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          focusNode: widget.focusNode,
          // The theme's grey would tint a tab that is not the chosen one.
          focusColor: Colors.transparent,
          onFocusChange: (focused) => setState(() => _focused = focused),
          onTap: widget.onTap,
          child: ExcludeSemantics(
            child: Container(
              constraints: const BoxConstraints(minHeight: 36),
              padding: EdgeInsets.symmetric(
                horizontal: showSymbol ? 10 : 6,
                vertical: 6,
              ),
              foregroundDecoration: ring
                  ? BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: p.accent, width: 2),
                    )
                  : null,
              child: Row(
                children: [
                  if (showSymbol) ...[
                    SymbolIcon(widget.symbol, size: 16, color: color),
                    const SizedBox(width: 7),
                  ],
                  Expanded(
                    child: Text(
                      widget.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: showSymbol
                          ? TextAlign.start
                          : TextAlign.center,
                      style: _NavItem.style(color, selected),
                    ),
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

/// Where received files go (`.dp-folder`): the folder's name small, then
/// its [path] beside a folder sign, and under them the way to another
/// folder with the way to look into it.
class _Folder extends StatelessWidget {
  const _Folder({
    required this.title,
    required this.path,
    required this.change,
    required this.changeName,
    required this.onChange,
    required this.show,
    required this.onShow,
  });

  final String title;
  final String path;
  final String change;

  /// What a screen reader says for the button.
  final String changeName;
  final VoidCallback onChange;
  final String show;
  final VoidCallback onShow;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              height: 1.45,
              color: p.muted,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: SymbolIcon(Symbol.folder, size: 20, color: p.ink),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  path,
                  // A path reads from the left in every language.
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.17,
                    height: 1.45,
                    color: p.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 13,
            runSpacing: 13,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppButton(
                label: change,
                semanticLabel: changeName,
                onPressed: onChange,
              ),
              AppButton(
                label: show,
                kind: AppButtonKind.link,
                symbol: Symbol.arrowRight,
                symbolAfter: true,
                onPressed: onShow,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
