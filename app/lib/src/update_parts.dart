import 'package:flutter/material.dart';

import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'parts.dart';
import 'popups.dart';
import 'settings_parts.dart';
import 'sheets.dart';
import 'symbols.dart';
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

/// The offer of an update, drawn from [Updater.shown]: the question with
/// yes and no; then how far the file is, with Cancel; then what comes
/// next, or that it did not work, with Close. On a phone it is a page
/// (the design's `android-update.png`); on a computer a box.
///
/// Leaving it (its buttons, the page's arrow, Android's back button) is
/// [Updater.dismiss]; it goes when the updater has nothing more to show.
class UpdatePopup extends StatelessWidget {
  const UpdatePopup({super.key, required this.app, required this.updater});

  final AppController app;
  final Updater updater;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app, updater]),
    builder: (context, _) {
      final view = updater.shown;
      // Gone a moment before the pop-up is taken away.
      if (view == null) return const SizedBox.shrink();
      final s = app.strings;
      final p = Palette.of(context);
      final phone = Device.phoneOf(context);
      final stage = view.stage;
      // What the version brings, in the reader's language.
      final news = newsFor(view.news, s.lang.code);
      // And what the versions the user skipped brought, the newest first.
      final skipped = [
        for (final one in view.earlier)
          if (newsFor(one.news, s.lang.code).isNotEmpty)
            (one.version, newsFor(one.news, s.lang.code)),
      ];
      final words = TextStyle(
        fontSize: phone ? 15 : 13,
        height: 1.45,
        color: p.ink,
      );
      // The design's `.aux>p`: the sentence under a phone's heading.
      final lead = TextStyle(fontSize: 14, height: 1.5, color: p.muted);
      final small = TextStyle(
        fontSize: phone ? 13 : 12,
        height: 1.4,
        color: p.muted,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
      // The lines of what is new: of the one version as they are; with
      // skipped versions, each version's under its number.
      final label = small.copyWith(fontWeight: FontWeight.w600);
      final newsLines = <Widget>[
        if (skipped.isEmpty)
          for (final line in news) _NewsLine(line, style: words)
        else
          for (final (index, (number, lines)) in [
            (view.version, news),
            ...skipped,
          ].indexed) ...[
            if (lines.isNotEmpty) ...[
              Padding(
                padding: EdgeInsets.only(top: index == 0 ? 4 : 12),
                child: Text(s.version(number), style: label),
              ),
              for (final line in lines) _NewsLine(line, style: words),
            ],
          ],
      ];
      final title = stage == UpdateStage.offered
          ? s.updateTitle
          : s.updatingTitle;
      // It opens by itself, and its buttons change under the finger: the
      // system's Back waits out the settle too, as the arrow does.
      return Steady(
        mark: stage,
        builder: (context, late) => PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) late(updater.dismiss)();
          },
          child: Builder(
            builder: (context) {
              // What it says; the phone sets the news apart in a section.
              final what = switch (stage) {
                UpdateStage.offered => [
                  Text(
                    s.updateText(view.version, updater.version),
                    style: phone ? lead : words,
                  ),
                  if (newsLines.isNotEmpty && !phone) ...[
                    const SizedBox(height: 12),
                    Text(
                      s.updateNews,
                      style: words.copyWith(fontWeight: FontWeight.w600),
                    ),
                    if (skipped.isEmpty)
                      ...newsLines
                    else
                      // Several versions can be more than the box holds.
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 260),
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: newsLines,
                          ),
                        ),
                      ),
                  ],
                  if (!updater.canInstall && !phone) ...[
                    SizedBox(height: newsLines.isEmpty ? 4 : 10),
                    Text(s.updateOpensPage, style: small),
                  ],
                ],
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
                UpdateStage.installing => [
                  Text(s.updateInstalling, style: words),
                ],
                UpdateStage.failed => [
                  Text(s.updateFailed, style: words.copyWith(color: p.danger)),
                ],
              };
              final yes = stage == UpdateStage.offered
                  ? (updater.canInstall ? s.updateNow : s.download)
                  : null;
              if (phone) {
                return AuxPage(
                  title: title,
                  backLabel: MaterialLocalizations.of(context)
                      .backButtonTooltip,
                  onBack: late(updater.dismiss),
                  body: [
                    Semantics(
                      liveRegion: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 15 under the heading and 9 more: 24 to the words.
                          const SizedBox(height: 9),
                          if (stage != UpdateStage.offered)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: Text(
                                s.version(view.version),
                                style: small,
                              ),
                            ),
                          ...what,
                          // `.aux-section`: what is new, in a box.
                          if (stage == UpdateStage.offered &&
                              newsLines.isNotEmpty) ...[
                            SectionTitle(s.updateNews, first: true),
                            SettingsGroup(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    10,
                                    14,
                                    14,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: newsLines,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (stage == UpdateStage.offered &&
                              !updater.canInstall)
                            Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(s.updateOpensPage, style: small),
                            ),
                        ],
                      ),
                    ),
                    // 21 under the box of news, 14 under a sentence.
                    SizedBox(
                      height:
                          stage == UpdateStage.offered && newsLines.isNotEmpty
                          ? 21
                          : 14,
                    ),
                    ...switch (stage) {
                      UpdateStage.offered => [
                        TxButton(
                          label: yes!,
                          kind: AppButtonKind.primary,
                          symbol: Symbol.download,
                          onPressed: late(updater.accept),
                        ),
                        const SizedBox(height: 9),
                        TxButton(
                          label: s.notNow,
                          kind: AppButtonKind.quiet,
                          onPressed: late(updater.dismiss),
                        ),
                      ],
                      UpdateStage.downloading || UpdateStage.waiting => [
                        TxButton(
                          label: s.cancel,
                          onPressed: late(updater.dismiss),
                        ),
                      ],
                      UpdateStage.installing || UpdateStage.failed => [
                        TxButton(
                          label: s.close,
                          kind: AppButtonKind.primary,
                          onPressed: late(updater.dismiss),
                        ),
                      ],
                    },
                  ],
                );
              }
              return Panel(
                title: title,
                kicker: s.version(view.version),
                symbol: Symbol.download,
                actions: switch (stage) {
                  UpdateStage.offered => [
                    AppButton(
                      label: yes!,
                      kind: AppButtonKind.primary,
                      symbol: Symbol.download,
                      onPressed: late(updater.accept),
                    ),
                    AppButton(
                      label: s.notNow,
                      onPressed: late(updater.dismiss),
                    ),
                  ],
                  UpdateStage.downloading || UpdateStage.waiting => [
                    AppButton(
                      label: s.cancel,
                      onPressed: late(updater.dismiss),
                    ),
                  ],
                  UpdateStage.installing || UpdateStage.failed => [
                    AppButton(
                      label: s.close,
                      kind: AppButtonKind.primary,
                      onPressed: late(updater.dismiss),
                    ),
                  ],
                },
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: what,
                  ),
                ),
              );
            },
          ),
        ),
      );
    },
  );
}

/// One line of what a newer version brings: a dot, and the words beside
/// it on as many lines as they need.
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
          width: 16,
          child: ExcludeSemantics(child: Text('•', style: style)),
        ),
        Expanded(child: Text(text, style: style)),
      ],
    ),
  );
}

/// The row of a computer's settings that names the app's version, small
/// "Version" over the number, with the button that looks for a newer one
/// now and takes it. What the look came to is [DeskUpdateResult].
class DeskUpdateRow extends StatelessWidget {
  const DeskUpdateRow({super.key, required this.updater, required this.s});

  final Updater updater;
  final Strings s;

  @override
  Widget build(BuildContext context) => DeskInfoRow(
    label: s.versionLabel,
    value: updater.version,
    action: AppButton(
      label: s.updateToLatest,
      onPressed: updater.note == UpdateNote.checking ? null : updater.checkNow,
    ),
  );
}

/// What the look for a newer version is doing or came to, as a line under
/// the Updates card (`.dp-feedback`): a check sign and the success colour
/// for "latest"; the same line in danger with the alert sign where the
/// look failed; while it runs, plain muted words. Nothing when there is
/// nothing to say.
class DeskUpdateResult extends StatelessWidget {
  const DeskUpdateResult({super.key, required this.updater, required this.s});

  final Updater updater;
  final Strings s;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final note = updater.note;
    final words = updateNoteText(s, note);
    if (words == null) return const SizedBox.shrink();
    final (Color color, Symbol? sign) = switch (note) {
      UpdateNote.latest => (p.good, Symbol.checkCircle),
      UpdateNote.cantCheck => (p.danger, Symbol.alert),
      _ => (p.muted, null),
    };
    return DeskFeedback(words, color: color, sign: sign);
  }
}

/// The Updates section of the phone's settings: the app's version in a
/// row whose tap looks for a newer one now and takes it, and the switch for
/// the check the app makes by itself.
class PhoneUpdateRows extends StatelessWidget {
  const PhoneUpdateRows({super.key, required this.app, required this.updater});

  final AppController app;
  final Updater updater;

  @override
  Widget build(BuildContext context) {
    final s = app.strings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionTitle(s.updates),
        SettingsGroup(
          children: [
            SettingRow(
              label: s.version(updater.version),
              value: updateNoteText(s, updater.note) ?? s.updateToLatest,
              symbol: Symbol.chevronRight,
              onTap: updater.note == UpdateNote.checking
                  ? null
                  : updater.checkNow,
            ),
            SwitchRow(
              label: s.autoUpdate,
              value: app.settings.autoUpdate,
              onChanged: app.setAutoUpdate,
            ),
          ],
        ),
      ],
    );
  }
}
