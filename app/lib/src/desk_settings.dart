import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';

import 'computer.dart';
import 'controller.dart';
import 'design.dart';
import 'settings_parts.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'update_parts.dart';
import 'updater.dart';
import 'widgets.dart';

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
    required this.home,
    required this.windows,
    required this.section,
    required this.onSection,
    required this.onBack,
    this.updater,
    this.onQuit,
  });

  final AppController app;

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
  /// [_widest] wide with its padding; the sections stand in a sidebar from
  /// [_sidebarFrom]; at [_narrow] or less the tabs lose their signs and
  /// the rows put their control under their name.
  static const double _widest = 860;
  static const double _sidebarFrom = 760;
  static const double _narrow = 435;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = widget.app.strings;
    final width = MediaQuery.sizeOf(context).width;
    final sidebar = width >= _sidebarFrom;
    final narrow = width <= _narrow;
    final pad = (width * 0.035).clamp(16.0, 36.0);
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
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.6,
                      height: 1.15,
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
                        width: 165,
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
                    // As high as the highest, when the words of one take a
                    // second line.
                    child: IntrinsicHeight(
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

  /// The groups of the chosen section.
  Widget _section(BuildContext context) {
    final app = widget.app;
    final s = app.strings;
    final settings = app.settings;
    final updater = widget.updater;
    final onQuit = widget.onQuit;
    return switch (widget.section) {
      DeskSection.device => DeskGroup(
        title: s.thisComputer,
        children: [
          DeskRow(
            label: s.deviceName,
            fill: true,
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
      DeskSection.receiving => DeskGroup(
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
      DeskSection.general => DeskGroup(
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
          if (updater != null) ...[
            DeskUpdateRow(updater: updater, s: s),
            DeskSwitch(
              label: s.autoUpdate,
              value: settings.autoUpdate,
              onChanged: app.setAutoUpdate,
            ),
          ],
          if (onQuit != null)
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
    };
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
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        height: 1.25,
                        color: color,
                      ),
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
