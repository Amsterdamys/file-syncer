import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'parts.dart';
import 'popups.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'tide_page.dart';
import 'transfer_parts.dart';
import 'update_info.dart';
import 'updater.dart';

/// What the settings say beside their button, in words; `null` when
/// there is nothing to say.
String? updateNoteText(Strings s, UpdateNote note) => switch (note) {
  UpdateNote.none => null,
  UpdateNote.checking => s.checkingForUpdate,
  UpdateNote.latest => s.upToDate,
  UpdateNote.cantCheck => s.cantCheckUpdate,
};

/// The offer of an update, drawn from [Updater.shown], as a page in the
/// frame of "Tide" on a phone and in a computer's window (the design's
/// `update`, `install` and `uptodate`).
///
/// The offer: "Update available" with the version that runs and the one
/// that is offered, the cross that puts it away, a card "What's new in
/// 2.1.2" with that version's lines and, for each version the user
/// skipped, a row "Also included in 2.1.1" that opens its lines (the
/// newest first), then **Update now** (or, where the app cannot install
/// by itself, **Open download page** with what to do there) and
/// **Later**. After yes: how far the file is, with Cancel; that it waits
/// for a transfer; what comes next once the file is handed over; or that
/// it did not work. And once, at the first start as the new version:
/// "You're up to date".
///
/// Leaving it (its buttons, the cross, the arrow of the bar, Escape,
/// Android's back button) is [Updater.dismiss]; it goes when the updater
/// has nothing more to show.
class UpdatePopup extends StatefulWidget {
  const UpdatePopup({super.key, required this.app, required this.updater});

  final AppController app;
  final Updater updater;

  @override
  State<UpdatePopup> createState() => _UpdatePopupState();
}

class _UpdatePopupState extends State<UpdatePopup> {
  /// The skipped versions whose lines the user opened.
  final _open = <String>{};

  AppController get app => widget.app;
  Updater get updater => widget.updater;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app, updater]),
    builder: (context, _) {
      final view = updater.shown;
      // Gone a moment before the page is taken away.
      if (view == null) return const SizedBox.shrink();
      final s = app.strings;
      final p = Palette.of(context);
      final stage = view.stage;
      // It opens by itself, and its buttons change under the finger: the
      // system's Back waits out the settle too, as the arrow does.
      return Steady(
        mark: stage,
        builder: (context, late) {
          final leave = late(updater.dismiss);
          final page = Scaffold(
            backgroundColor: p.paper,
            body: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TideBar(onBack: leave),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: kTidePageWidth,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              kTidePagePad,
                              19,
                              kTidePagePad,
                              19,
                            ),
                            child: Semantics(
                              liveRegion: true,
                              container: true,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: stage == UpdateStage.offered
                                    ? _offer(context, view, s, p, late)
                                    : _after(context, view, s, p, late),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) leave();
            },
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape): leave,
              },
              child: Focus(autofocus: true, skipTraversal: true, child: page),
            ),
          );
        },
      );
    },
  );

  /// "File Syncer 2.1.0 → 2.1.2".
  String _versions(UpdateView view, Strings s) =>
      s.updateFromTo(updater.version, view.version);

  /// The offer itself.
  List<Widget> _offer(
    BuildContext context,
    UpdateView view,
    Strings s,
    Palette p,
    VoidCallback Function(VoidCallback act) late,
  ) {
    // What the version brings, in the reader's language.
    final news = newsFor(view.news, s.lang.code);
    // And what the versions the user skipped brought, the newest first.
    final skipped = [
      for (final one in view.earlier)
        if (newsFor(one.news, s.lang.code).isNotEmpty)
          (one.version, newsFor(one.news, s.lang.code)),
    ];
    final words = TextStyle(fontSize: 14.5, height: 1.48, color: p.ink);
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.fileCard,
                borderRadius: BorderRadius.circular(15),
              ),
              child: SymbolIcon(Symbol.download, size: 26, color: p.fileInk),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    s.updateAvailable,
                    key: const ValueKey('update-title'),
                    textScaler: headingScaler(context),
                    style: TextStyle(
                      fontSize: 22,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.8,
                      color: p.ink,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _versions(view, s),
                  key: const ValueKey('update-versions'),
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.36,
                    color: p.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: const ValueKey('update-close'),
            tooltip: s.dismissUpdate,
            onPressed: late(updater.dismiss),
            icon: SymbolIcon(Symbol.close, size: 20, color: p.muted),
            style: IconButton.styleFrom(
              fixedSize: const Size(44, 44),
              minimumSize: const Size(44, 44),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ),
      if (news.isNotEmpty || skipped.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 21),
          child: Container(
            key: const ValueKey('update-news'),
            decoration: Tide.card(p),
            padding: EdgeInsets.fromLTRB(
              18,
              news.isEmpty ? 4 : 18,
              18,
              skipped.isEmpty ? 14 : 4,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (news.isNotEmpty) ...[
                  Semantics(
                    header: true,
                    child: Text(
                      s.whatsNewIn(view.version),
                      style: TextStyle(
                        fontSize: 17,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.4,
                        color: p.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final line in news) _NewsLine(line, style: words),
                  if (skipped.isNotEmpty) const SizedBox(height: 12),
                ],
                for (final (i, (number, lines)) in skipped.indexed) ...[
                  if (i > 0 || news.isNotEmpty)
                    Divider(height: 1, thickness: 1, color: p.line),
                  _Skipped(
                    number: number,
                    label: s.alsoIncludedIn(number),
                    lines: lines,
                    style: words,
                    open: _open.contains(number),
                    onToggle: () => setState(() {
                      if (!_open.remove(number)) _open.add(number);
                    }),
                  ),
                ],
              ],
            ),
          ),
        ),
      if (!updater.canInstall)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            s.updateOpensPage,
            key: const ValueKey('update-replace'),
            style: TextStyle(fontSize: 13.5, height: 1.45, color: p.muted),
          ),
        ),
      const SizedBox(height: 21),
      TxButton(
        key: const ValueKey('update-yes'),
        label: updater.canInstall ? s.updateNow : s.openDownloadPage,
        kind: AppButtonKind.primary,
        onPressed: late(updater.accept),
      ),
      const SizedBox(height: 9),
      TxButton(
        key: const ValueKey('update-later'),
        label: s.later,
        kind: AppButtonKind.quiet,
        onPressed: late(updater.dismiss),
      ),
    ];
  }

  /// What follows a yes, and the word after an update: a heading, what
  /// is so, and one button.
  List<Widget> _after(
    BuildContext context,
    UpdateView view,
    Strings s,
    Palette p,
    VoidCallback Function(VoidCallback act) late,
  ) {
    final stage = view.stage;
    final title = switch (stage) {
      UpdateStage.installing => s.readyToInstall,
      UpdateStage.updated => s.upToDateTitle,
      _ => s.updatingTitle,
    };
    final words = TextStyle(fontSize: 15, height: 1.5, color: p.muted);
    final small = TextStyle(
      fontSize: 13,
      height: 1.4,
      color: p.muted,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    const titleStyle = TextStyle(
      fontSize: 26,
      height: 1.15,
      fontWeight: FontWeight.w700,
      letterSpacing: -1.0,
    );
    return [
      Semantics(
        header: true,
        child: LayoutBuilder(
          builder: (context, box) => Text(
            title,
            key: const ValueKey('update-title'),
            textScaler: wholeWordScaler(
              context,
              title,
              titleStyle,
              box.maxWidth,
              wanted: headingScaler(context),
            ),
            style: titleStyle.copyWith(color: p.ink),
          ),
        ),
      ),
      const SizedBox(height: 8),
      if (stage != UpdateStage.updated)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            _versions(view, s),
            key: const ValueKey('update-versions'),
            style: small.copyWith(fontSize: 14),
          ),
        ),
      ...switch (stage) {
        UpdateStage.downloading => [
          TransferBar(
            fraction: view.bytes > 0 ? view.received / view.bytes : 0,
            color: p.accent,
          ),
          const SizedBox(height: 6),
          Text(
            s.fileProgress(done: view.received, total: view.bytes),
            style: small,
          ),
        ],
        UpdateStage.waiting => [Text(s.updateWaiting, style: words)],
        UpdateStage.installing => [Text(s.updateInstalling, style: words)],
        UpdateStage.failed => [
          Text(s.updateFailed, style: words.copyWith(color: p.danger)),
        ],
        UpdateStage.updated => [
          Text(s.versionInstalled(view.version), style: words),
        ],
        UpdateStage.offered => const <Widget>[],
      },
      const SizedBox(height: 21),
      switch (stage) {
        UpdateStage.downloading || UpdateStage.waiting => TxButton(
          key: const ValueKey('update-cancel'),
          label: s.cancel,
          onPressed: late(updater.dismiss),
        ),
        UpdateStage.updated => TxButton(
          key: const ValueKey('update-done'),
          label: s.done,
          kind: AppButtonKind.primary,
          onPressed: late(updater.dismiss),
        ),
        _ => TxButton(
          key: const ValueKey('update-done'),
          label: s.close,
          kind: AppButtonKind.primary,
          onPressed: late(updater.dismiss),
        ),
      },
    ];
  }
}

/// The row of a version the user skipped: "Also included in 2.1.1" with
/// a chevron; a tap opens that version's lines under it, and closes them.
class _Skipped extends StatelessWidget {
  const _Skipped({
    required this.number,
    required this.label,
    required this.lines,
    required this.style,
    required this.open,
    required this.onToggle,
  });

  final String number;
  final String label;
  final List<String> lines;
  final TextStyle style;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            key: ValueKey('update-more-$number'),
            onTap: onToggle,
            borderRadius: BorderRadius.circular(8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 46),
              child: Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                          color: p.accent,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ExcludeSemantics(
                    child: SymbolIcon(
                      open ? Symbol.chevronUp : Symbol.chevronDown,
                      size: 16,
                      color: p.accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (open)
          Padding(
            key: ValueKey('update-lines-$number'),
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final line in lines) _NewsLine(line, style: style),
              ],
            ),
          ),
      ],
    );
  }
}

/// One line of what a newer version brings: a dot in the accent, and the
/// words beside it on as many lines as they need.
class _NewsLine extends StatelessWidget {
  const _NewsLine(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 18,
          child: ExcludeSemantics(
            child: Text(
              '•',
              style: style.copyWith(color: Palette.of(context).accent),
            ),
          ),
        ),
        Expanded(child: Text(text, style: style)),
      ],
    ),
  );
}
