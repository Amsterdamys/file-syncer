/// What the pages of auto-sync folders are made of: the folder's card,
/// the marks that say how something stands, the tinted notes, the choice
/// of what happens after files arrive, and how the states of the engine
/// (`sync_manager.dart`, `sync_incoming.dart`) are worded.
library;

import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';

import 'art.dart';
import 'controller.dart';
import 'design.dart';
import 'device_art.dart';
import 'file_names.dart';
import 'known_devices.dart';
import 'l10n.dart';
import 'prefs_parts.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'sync_arrival.dart';
import 'sync_incoming.dart';
import 'sync_manager.dart';
import 'transfer_parts.dart';

/// Auto-sync folders, for everything under the app: the rules of this
/// device ([manager]), what it receives ([incoming]) and what a batch
/// left to be said in the app ([news]). Without one above, the app has
/// no auto-sync and shows nothing of it.
class AutoSyncScope extends InheritedWidget {
  const AutoSyncScope({
    super.key,
    required this.manager,
    required this.incoming,
    required this.news,
    this.home = '',
    required super.child,
  });

  final SyncManager manager;
  final SyncIncoming incoming;
  final SyncNews news;

  /// On a computer, the user's home folder: folders are shown without
  /// it.
  final String home;

  static AutoSyncScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AutoSyncScope>();

  /// The same without listening for another one to come: for what is
  /// done once (a tap, the start of a page).
  static AutoSyncScope? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AutoSyncScope>();

  /// Everything a page of auto-sync redraws for.
  Listenable get changes => Listenable.merge([manager, incoming, news]);

  @override
  bool updateShouldNotify(AutoSyncScope old) =>
      old.manager != manager ||
      old.incoming != incoming ||
      old.news != news ||
      old.home != home;
}

/// The last part of [path], whichever way its separators lean.
String lastPart(String path) {
  var end = path.length;
  while (end > 1 && (path[end - 1] == '/' || path[end - 1] == r'\')) {
    end--;
  }
  final trimmed = path.substring(0, end);
  final slash = trimmed.lastIndexOf('/');
  final backslash = trimmed.lastIndexOf(r'\');
  return trimmed.substring((slash > backslash ? slash : backslash) + 1);
}

/// The folder at [path] as this device's user knows it, its parts set
/// apart: "Pictures / Screenshots". An iPhone or iPad has one place, the
/// app's folder in Files, and the folder's own name under it.
String syncPathShown(
  BuildContext context,
  AppController app,
  String path, {
  String home = '',
}) {
  if (Device.phoneOf(context) && app.apple != null) {
    return path == app.settings.folder
        ? app.strings.filesFolder
        : '${app.strings.filesFolder} › ${lastPart(path)}';
  }
  return folderWords(folderShown(context, app, path, home: home));
}

/// What kind of device the one with [id] said it is: its picture.
DeviceType typeOfDevice(AppController app, String id) =>
    app.knownDevices[id]?.type ?? DeviceType.unknown;

/// "12 min ago", "just now": how long ago [at] was, as a line says it.
String agoWords(AppController app, DateTime at) {
  final now = app.now();
  final ago = seenAgo(now, at) ?? const SeenAgo(SeenUnit.justNow);
  return app.strings.seenLong(ago, now: now);
}

// ------------------------------------------------------------------ marks

/// What a mark or a note says by its colour; the words say it too.
enum SyncTone { good, warn, bad, info }

(Color back, Color front) _colours(Palette p, SyncTone tone) => switch (tone) {
  SyncTone.good => (p.goodSoft, p.good),
  SyncTone.warn => (p.warningSoft, p.warning),
  SyncTone.bad => (p.dangerSoft, p.danger),
  SyncTone.info => (p.tint, p.accent),
};

/// How something stands, as a mark: words, a tone, perhaps a sign.
class SyncMark {
  const SyncMark(this.label, this.tone, [this.symbol]);

  final String label;
  final SyncTone tone;
  final Symbol? symbol;
}

/// The mark of a rule as a whole: Active, Paused, Pending, or Needs
/// attention.
SyncMark ruleMark(SyncRuleView rule, Strings s) {
  if (rule.state == SyncRuleState.sourceGone ||
      rule.state == SyncRuleState.sourceNoAccess) {
    return SyncMark(s.syncNeedsAttention, SyncTone.warn);
  }
  if (rule.paused) return SyncMark(s.syncPaused, SyncTone.warn);
  const attention = {
    SyncDestState.receiverFull,
    SyncDestState.needsUpdate,
    SyncDestState.declined,
    SyncDestState.stopped,
  };
  final devices = rule.destinations;
  if (devices.any((device) => attention.contains(device.state))) {
    return SyncMark(s.syncNeedsAttention, SyncTone.warn);
  }
  if (devices.isNotEmpty && devices.every((device) => device.needsApproval)) {
    return SyncMark(s.syncPending, SyncTone.warn);
  }
  return SyncMark(s.syncActive, SyncTone.good, Symbol.check);
}

/// The mark of one device of a rule.
SyncMark destMark(SyncDestinationView device, Strings s) =>
    switch (device.state) {
      SyncDestState.needsUpdate => SyncMark(s.syncNeedsUpdate, SyncTone.warn),
      SyncDestState.waitingForApproval => SyncMark(
        s.syncPending,
        SyncTone.warn,
      ),
      SyncDestState.offline => SyncMark(s.offline, SyncTone.bad),
      SyncDestState.copying => SyncMark(
        s.syncSyncing,
        SyncTone.info,
        Symbol.upload,
      ),
      SyncDestState.waiting => SyncMark(s.syncWaitingPill, SyncTone.info),
      SyncDestState.checking => SyncMark(s.syncCheckingPill, SyncTone.info),
      SyncDestState.upToDate => SyncMark(
        s.syncUpToDate,
        SyncTone.good,
        Symbol.check,
      ),
      SyncDestState.paused ||
      SyncDestState.sourceLost => SyncMark(s.syncPaused, SyncTone.warn),
      SyncDestState.declined => SyncMark(s.syncDeclinedPill, SyncTone.warn),
      SyncDestState.stopped => SyncMark(s.syncStoppedPill, SyncTone.warn),
      SyncDestState.receiverFull => SyncMark(s.syncStorageFull, SyncTone.warn),
    };

/// The line under a device's name: what it has, what waits for it, and
/// what it is asked. What it confirmed as saved and what it had already
/// are said apart.
String destLine(SyncDestinationView device, Strings s) {
  String saved() => device.saved == 0 && device.matched == 0
      ? s.syncNothingYet
      : [
          if (device.saved > 0 || device.matched == 0)
            s.syncFilesSaved(device.saved),
          if (device.matched > 0) s.syncAlreadyThere(device.matched),
        ].join(' · ');
  String waitingOr(String otherwise) =>
      device.pending > 0 ? s.syncFilesWaiting(device.pending) : otherwise;
  final main = switch (device.state) {
    SyncDestState.needsUpdate => s.syncUpdateText,
    SyncDestState.waitingForApproval => s.waitingForApproval,
    SyncDestState.offline =>
      device.needsApproval ? s.syncApproveWhenOnline : waitingOr(saved()),
    SyncDestState.copying => s.syncCopyingFiles(
      device.progress?.count ?? device.pending,
    ),
    SyncDestState.waiting => waitingOr(saved()),
    SyncDestState.checking => s.syncLookingIn,
    SyncDestState.upToDate => saved(),
    SyncDestState.paused => waitingOr(saved()),
    SyncDestState.declined => s.syncDeclinedLine,
    SyncDestState.stopped => s.syncStoppedLine,
    SyncDestState.sourceLost => s.syncChecksStopped,
    SyncDestState.receiverFull => waitingOr(saved()),
  };
  return [
    main,
    if (device.state == SyncDestState.waiting && device.unreadable > 0)
      s.syncUnreadable(device.unreadable),
    if (device.earlierAsked) s.syncEarlierAsked,
    if (device.earlierDeclined) s.syncEarlierDeclined,
  ].join(' · ');
}

/// A mark as a pill: its words on its tone's soft colour. The words are
/// never cut: a long one takes a second line.
class SyncPill extends StatelessWidget {
  const SyncPill(this.mark, {super.key});

  final SyncMark mark;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (back, front) = _colours(p, mark.tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: back,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (mark.symbol case final symbol?) ...[
            SymbolIcon(symbol, size: 14, color: front),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              mark.label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                height: 1.25,
                color: front,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A note on a tinted ground: a sign, a line in bold, and what it means
/// under it. A screen reader hears it when it appears.
class SyncNote extends StatelessWidget {
  const SyncNote({
    super.key,
    required this.title,
    this.text,
    this.tone = SyncTone.info,
    this.symbol = Symbol.info,
  });

  final String title;
  final String? text;
  final SyncTone tone;
  final Symbol symbol;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (back, front) = _colours(p, tone);
    final titleStyle = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.2,
      height: 1.3,
      color: front,
    );
    final textStyle = TextStyle(
      fontSize: 14,
      height: 1.42,
      color: tone == SyncTone.info ? p.ink : front,
    );
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: back,
          borderRadius: BorderRadius.circular(15),
        ),
        child: _Fitted(
          top: true,
          lead: Padding(
            padding: const EdgeInsets.only(top: 1),
            child: SymbolIcon(symbol, size: 18, color: front),
          ),
          leadWidth: 18,
          gap: 10,
          texts: [
            (title, titleStyle),
            if (text case final text?) (text, textStyle),
          ],
          words: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: titleStyle),
              if (text case final text?)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(text, style: textStyle),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Words with a small picture before them and perhaps a mark after
/// them. While no word would be cut, all stand in one row; on a narrow
/// screen with large letters the picture goes over the words, and then
/// the mark at the end goes too.
class _Fitted extends StatelessWidget {
  const _Fitted({
    required this.words,
    required this.texts,
    this.lead,
    this.leadWidth = 0,
    this.gap = 12,
    this.trail,
    this.trailWidth = 0,
    this.top = false,
  });

  final Widget words;

  /// What [words] says, each with its style: what is measured.
  final List<(String, TextStyle)> texts;
  final Widget? lead;
  final double leadWidth;
  final double gap;
  final Widget? trail;
  final double trailWidth;

  /// Whether the picture stands at the top of the words, not at their
  /// middle.
  final bool top;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      var words = this.words;
      bool fits(double room) =>
          texts.every((text) => wordsFit(context, text.$1, text.$2, room));
      final lead = this.lead;
      final trail = this.trail;
      final before = lead == null ? 0.0 : leadWidth + gap;
      final after = trail == null ? 0.0 : trailWidth;
      if (fits(box.maxWidth - before - after)) {
        return Row(
          crossAxisAlignment: top
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            if (lead != null) ...[lead, SizedBox(width: gap)],
            Expanded(child: words),
            ?trail,
          ],
        );
      }
      final keeps = trail != null && fits(box.maxWidth - after);
      // A word that is wider than all the room there is (the largest
      // letters on the narrowest phone): the letters give way a little,
      // the word stays whole.
      if (!keeps && !fits(box.maxWidth)) {
        final scaler = MediaQuery.textScalerOf(context);
        for (final less in const [0.92, 0.85, 0.78, 0.7]) {
          final whole = texts.every(
            (text) => wordsFit(
              context,
              text.$1,
              text.$2.copyWith(fontSize: (text.$2.fontSize ?? 14) * less),
              box.maxWidth,
            ),
          );
          if (!whole && less != 0.7) continue;
          words = MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scaler.scale(100) / 100 * less),
            ),
            child: words,
          );
          break;
        }
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (lead != null) ...[lead, const SizedBox(height: 6)],
          if (keeps)
            Row(
              children: [
                Expanded(child: words),
                trail,
              ],
            )
          else
            words,
        ],
      );
    },
  );
}

// ------------------------------------------------------------ explanation

/// Which side of auto-sync is explained: the device that has the folder,
/// or the one that receives.
enum SyncHow { sending, receiving }

/// How wide and high the "i" answers a tap.
const double kSyncInfoSize = 48;

/// The small circled "i" beside auto-sync: it opens **How auto-sync
/// works** for [how]. It stands on the two rows of the settings and in
/// the bar of each page of auto-sync.
class SyncInfoButton extends StatelessWidget {
  const SyncInfoButton({
    Key key = const ValueKey('sync-info'),
    required this.app,
    required this.how,
  }) : super(key: key);

  final AppController app;
  final SyncHow how;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final label = app.strings.syncHowTitle;
    // Said once to a screen reader, as the button's name.
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: IconButton(
        onPressed: () => showSyncHow(context, app, how),
        icon: Semantics(
          label: label,
          child: SymbolIcon(Symbol.info, size: 22, color: p.accent),
        ),
        style: IconButton.styleFrom(
          fixedSize: const Size.square(kSyncInfoSize),
          minimumSize: const Size.square(kSyncInfoSize),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
        ),
      ),
    );
  }
}

/// Shows **How auto-sync works**: a sheet on a phone, a box in a
/// computer's window, with Close.
Future<void> showSyncHow(BuildContext context, AppController app, SyncHow how) {
  final phone = Device.phoneOf(context);
  return showPanel<void>(
    context,
    builder: (context) {
      final s = app.strings;
      final p = Palette.of(context);
      final points = switch (how) {
        SyncHow.sending => s.syncHowSending,
        SyncHow.receiving => s.syncHowReceiving(phone: phone),
      };
      final style = TextStyle(
        fontSize: phone ? 15 : 13.5,
        height: 1.42,
        color: p.ink,
      );
      return Panel(
        key: const ValueKey('sync-how'),
        title: s.syncHowTitle,
        symbol: Symbol.info,
        actions: [
          AppButton(
            key: const ValueKey('sync-how-close'),
            label: s.close,
            kind: AppButtonKind.primary,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, point) in points.indexed)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 11),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The dot stands at the middle of the first line.
                    ExcludeSemantics(
                      child: Text(
                        '•  ',
                        style: style.copyWith(color: p.accent),
                      ),
                    ),
                    Expanded(
                      // On the narrowest phone with the largest letters
                      // a long word gives way a little and stays whole.
                      child: LayoutBuilder(
                        builder: (context, box) => Text(
                          point,
                          style: style,
                          textScaler: wholeWordScaler(
                            context,
                            point,
                            style,
                            box.maxWidth,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}

// ------------------------------------------------------------------- rows

TextStyle _sub(Palette p) =>
    TextStyle(fontSize: 14, height: 1.38, color: p.muted);

/// A picture, a name and a line under it, with something at the end:
/// where the end does not fit beside the words it stands under them, and
/// no word is cut. A row of a card.
class SyncLine extends StatelessWidget {
  const SyncLine({
    super.key,
    required this.title,
    this.sub,
    this.lead,
    this.end,
    this.under,
    this.onTap,
    this.semanticLabel,
    this.subLtr = false,
    this.leadWidth = 40,
  });

  final String title;
  final String? sub;

  /// The picture at the start, and how wide it is.
  final Widget? lead;
  final double leadWidth;

  /// What stands at the end: a mark, a link, an arrow.
  final Widget? end;

  /// What stands under all of it: a bar.
  final Widget? under;
  final VoidCallback? onTap;

  /// What a screen reader says of the whole row when it is a button.
  final String? semanticLabel;

  /// [sub] is a path, which reads from the left in every language.
  final bool subLtr;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: prefsLabel(p).copyWith(fontSize: 16)),
        if (sub case final sub?)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              sub,
              textDirection: subLtr ? TextDirection.ltr : null,
              style: _sub(p),
            ),
          ),
      ],
    );
    final lead = this.lead;
    final titleStyle = prefsLabel(p).copyWith(fontSize: 16);
    final row = LayoutBuilder(
      builder: (context, box) {
        // Beside the picture while no word would be cut there; else the
        // picture stands over the words.
        final room = box.maxWidth - leadWidth - 12;
        final beside =
            lead == null ||
            (wordsFit(context, title, titleStyle, room) &&
                (sub == null || wordsFit(context, sub!, _sub(p), room)));
        final main = lead == null
            ? words
            : beside
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  lead,
                  const SizedBox(width: 12),
                  Flexible(child: words),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [lead, const SizedBox(height: 6), words],
              );
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 55),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (end == null)
                  main
                else
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 6,
                    children: [main, end!],
                  ),
                if (under case final under?)
                  Padding(padding: const EdgeInsets.only(top: 9), child: under),
              ],
            ),
          ),
        );
      },
    );
    final tap = onTap;
    if (tap == null) return row;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        onTap: tap,
        child: semanticLabel == null ? row : ExcludeSemantics(child: row),
      ),
    );
  }
}

/// The square with a sign that stands before a row's words.
class SyncIconBox extends StatelessWidget {
  const SyncIconBox(this.symbol, {super.key, this.solid = false});

  final Symbol symbol;

  /// White on the accent, as the row that opens auto-sync has it.
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return ExcludeSemantics(
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: solid ? p.accent : p.tint,
          borderRadius: BorderRadius.circular(Tide.iconRadius),
        ),
        child: SymbolIcon(
          symbol,
          size: 21,
          color: solid ? p.onAccent : p.accent,
        ),
      ),
    );
  }
}

/// The picture of a folder at the start of a row, 46 wide.
class SyncFolderArt extends StatelessWidget {
  const SyncFolderArt({super.key});

  @override
  Widget build(BuildContext context) =>
      const ActionArt(ActionKind.folders, size: 46);
}

/// A folder in a card: its picture, its name and where it lies.
class SyncFolderLine extends StatelessWidget {
  const SyncFolderLine({
    super.key,
    required this.name,
    required this.where,
    this.end,
    this.whereLtr = true,
  });

  final String name;
  final String where;
  final Widget? end;
  final bool whereLtr;

  @override
  Widget build(BuildContext context) => SyncLine(
    lead: const SyncFolderArt(),
    leadWidth: 46,
    title: name,
    sub: where,
    subLtr: whereLtr,
    end: end,
  );
}

/// A device in a card: its picture (paler when it is [away]), its name
/// and a line under it.
class SyncDeviceLine extends StatelessWidget {
  const SyncDeviceLine({
    super.key,
    required this.type,
    required this.name,
    required this.sub,
    this.away = false,
    this.end,
    this.under,
    this.onTap,
    this.semanticLabel,
  });

  final DeviceType type;
  final String name;
  final String sub;
  final bool away;
  final Widget? end;
  final Widget? under;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => SyncLine(
    lead: DeviceArt(type, width: 54, away: away),
    leadWidth: 54,
    title: name,
    sub: sub,
    end: end,
    under: under,
    onTap: onTap,
    semanticLabel: semanticLabel,
  );
}

/// A row that opens something: a sign, a name, a line, an arrow. All of
/// it takes the tap. A card by itself, or, [inCard], a row of one.
class SyncOpenRow extends StatelessWidget {
  const SyncOpenRow({
    super.key,
    required this.title,
    required this.sub,
    required this.onTap,
    this.symbol,
    this.solid = false,
    this.inCard = false,
    this.info,
  });

  /// What stands at the row's end and takes its own tap: the "i" that
  /// explains ([SyncInfoButton]). The rest of the row stays [onTap]'s.
  final Widget? info;

  final String title;
  final String sub;

  /// Without it the row says something and opens nothing.
  final VoidCallback? onTap;
  final Symbol? symbol;
  final bool solid;
  final bool inCard;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final tap = onTap;
    final titleStyle = prefsLabel(p).copyWith(fontSize: 16);
    final content = Padding(
      padding: EdgeInsets.symmetric(horizontal: inCard ? 0 : 15, vertical: 13),
      child: _Fitted(
        lead: symbol == null ? null : SyncIconBox(symbol!, solid: solid),
        leadWidth: 40,
        texts: [(title, titleStyle), (sub, _sub(p))],
        trail: tap == null
            ? null
            : Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: SymbolIcon(
                  Symbol.chevronRight,
                  size: 17,
                  color: p.muted,
                ),
              ),
        trailWidth: 25,
        words: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: titleStyle),
            const SizedBox(height: 2),
            Text(sub, style: _sub(p)),
          ],
        ),
      ),
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(color: p.line),
    );
    final words = Semantics(
      container: true,
      button: tap != null,
      label: '$title. $sub',
      child: tap == null
          ? ExcludeSemantics(child: content)
          : InkWell(
              onTap: tap,
              customBorder: inCard ? null : shape,
              child: ExcludeSemantics(child: content),
            ),
    );
    final row = switch (info) {
      null => words,
      final info => Row(
        children: [
          Expanded(child: words),
          Padding(
            padding: EdgeInsetsDirectional.only(end: inCard ? 0 : 6),
            child: info,
          ),
        ],
      ),
    };
    if (inCard) return row;
    return Material(
      color: p.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: row,
    );
  }
}

// ---------------------------------------------------------------- choices

/// One of the choices of **What to copy**: a card of its own with the
/// round mark of a radio button, its name and what it means. All of it
/// takes the tap; a screen reader hears which one is chosen.
class SyncRadioCard extends StatelessWidget {
  const SyncRadioCard({
    super.key,
    required this.selected,
    required this.title,
    required this.hint,
    required this.onTap,
  });

  final bool selected;
  final String title;
  final String hint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final titleStyle = prefsLabel(p)
        .copyWith(fontSize: 16, color: selected ? p.accent : p.ink);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(
        color: selected ? p.accent : p.line,
        width: selected ? 2 : 1,
      ),
    );
    return Semantics(
      container: true,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: onTap != null,
      label: '$title. $hint',
      child: Material(
        color: selected
            ? Color.alphaBlend(p.accent.withValues(alpha: 0.05), p.surface)
            : p.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
              child: _Fitted(
                top: true,
                lead: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: _RadioDot(on: selected),
                ),
                leadWidth: 22,
                texts: [(title, titleStyle), (hint, _sub(p))],
                words: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: titleStyle),
                    const SizedBox(height: 2),
                    Text(hint, style: _sub(p)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RadioDot extends StatelessWidget {
  const _RadioDot({required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: on ? p.accent : p.muted, width: 1.5),
      ),
      child: on
          ? Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: p.accent,
              ),
            )
          : null,
    );
  }
}

/// The round mark at the end of a device that can be ticked.
class SyncTick extends StatelessWidget {
  const SyncTick({super.key, required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? p.accent : Colors.transparent,
        border: Border.all(color: on ? p.accent : p.muted, width: 1.5),
      ),
      child: on ? SymbolIcon(Symbol.check, size: 15, color: p.onAccent) : null,
    );
  }
}

/// What this system offers under **After files arrive**, in its order:
/// a Mac notifies, opens the folder or saves quietly; Windows shows it
/// in the app (it posts no notification), opens the folder or saves
/// quietly; an Android phone notifies or saves quietly; an iPhone or
/// iPad shows it in the app or saves quietly.
List<AfterArrival> afterChoices(
  AppController app, {
  required bool phone,
  required bool canOpen,
}) => [
  AfterArrival.notify,
  if (!phone && canOpen) AfterArrival.open,
  AfterArrival.quiet,
];

/// Whether "notify" is a message in the app here, and not one of the
/// system: Windows, an iPhone, an iPad.
bool notifiesInApp(AppController app) => app.windows || app.apple != null;

String afterLabel(AppController app, AfterArrival after) {
  final s = app.strings;
  return switch (after) {
    AfterArrival.notify =>
      notifiesInApp(app) ? s.syncShowInApp : s.syncNotifyMe,
    AfterArrival.open => s.syncOpenFolder,
    AfterArrival.quiet => s.syncSaveQuietly,
  };
}

String afterHint(AppController app, AfterArrival after) {
  final s = app.strings;
  return switch (after) {
    AfterArrival.notify =>
      notifiesInApp(app)
          ? s.syncInAppHint
          // The system refused: say where the message will be.
          : app.hint != null
          ? s.syncNoticesOffHint
          : s.syncNotifyHint,
    AfterArrival.open => s.syncOpenHint,
    AfterArrival.quiet => s.syncQuietHint,
  };
}

Symbol _afterSymbol(AfterArrival after) => switch (after) {
  AfterArrival.notify => Symbol.bell,
  AfterArrival.open => Symbol.folder,
  AfterArrival.quiet => Symbol.moon,
};

/// **After files arrive**: the choices as tiles, side by side where
/// their words fit, else one under the other, and under them what the
/// chosen one does.
class AfterChoice extends StatelessWidget {
  const AfterChoice({
    super.key,
    required this.app,
    required this.value,
    required this.choices,
    required this.onChanged,
  });

  final AppController app;
  final AfterArrival value;
  final List<AfterArrival> choices;
  final ValueChanged<AfterArrival> onChanged;

  static const _style = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    height: 1.25,
  );

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final shown = choices.contains(value) ? value : choices.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          container: true,
          label: app.strings.syncAfterArrive,
          child: LayoutBuilder(
            builder: (context, box) {
              const gap = 10.0;
              final each =
                  (box.maxWidth - gap * (choices.length - 1)) / choices.length;
              final beside = choices.every(
                (choice) => wordsFit(
                  context,
                  afterLabel(app, choice),
                  _style,
                  each - 24,
                ),
              );
              final tiles = [
                for (final choice in choices)
                  _AfterTile(
                    key: ValueKey('after-${choice.name}'),
                    label: afterLabel(app, choice),
                    symbol: _afterSymbol(choice),
                    chosen: choice == shown,
                    upright: beside,
                    onTap: () => onChanged(choice),
                  ),
              ];
              if (!beside) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: tiles,
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: gap,
                  children: [for (final tile in tiles) Expanded(child: tile)],
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            afterHint(app, shown),
            key: const ValueKey('after-hint'),
            style: TextStyle(fontSize: 14, height: 1.45, color: p.muted),
          ),
        ),
      ],
    );
  }
}

class _AfterTile extends StatelessWidget {
  const _AfterTile({
    super.key,
    required this.label,
    required this.symbol,
    required this.chosen,
    required this.upright,
    required this.onTap,
  });

  final String label;
  final Symbol symbol;
  final bool chosen;

  /// The sign over the words, in the middle; else before them.
  final bool upright;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(17),
      side: BorderSide(
        color: chosen ? p.accent : p.line,
        width: chosen ? 2 : 1,
      ),
    );
    final style = AfterChoice._style.copyWith(color: chosen ? p.accent : p.ink);
    final icon = SymbolIcon(
      symbol,
      size: 23,
      color: chosen ? p.accent : p.warning,
    );
    final tick = Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: p.accent),
      child: SymbolIcon(Symbol.check, size: 13, color: p.onAccent),
    );
    return Semantics(
      container: true,
      button: true,
      inMutuallyExclusiveGroup: true,
      checked: chosen,
      label: label,
      child: Material(
        color: chosen
            ? Color.alphaBlend(p.accent.withValues(alpha: 0.05), p.surface)
            : p.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          child: ExcludeSemantics(
            child: upright
                ? Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 22, 10, 18),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              icon,
                              const SizedBox(height: 10),
                              Text(
                                label,
                                textAlign: TextAlign.center,
                                style: style,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (chosen)
                        PositionedDirectional(top: 8, end: 8, child: tick),
                    ],
                  )
                : ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 52),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          icon,
                          const SizedBox(width: 12),
                          Expanded(child: Text(label, style: style)),
                          if (chosen) ...[const SizedBox(width: 8), tick],
                        ],
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// The line in the app that says what a batch saved ("3 files saved ·
/// From MacBook Pro · Screenshots"), with **Show** where this system can
/// show a folder, and the cross that closes it.
class SyncNewsLine extends StatelessWidget {
  const SyncNewsLine({
    super.key,
    required this.app,
    required this.notice,
    required this.onClose,
    this.onShow,
  });

  final AppController app;
  final SyncNotice notice;
  final VoidCallback onClose;
  final VoidCallback? onShow;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = app.strings;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        key: const ValueKey('sync-news'),
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsetsDirectional.fromSTEB(15, 6, 6, 6),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: p.line),
        ),
        child: Row(
          children: [
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          s.syncSavedTitle(notice.count),
                          style: prefsLabel(p).copyWith(fontSize: 16),
                        ),
                        Text(
                          s.syncSavedFrom(notice.from.name, notice.folderName),
                          style: _sub(p),
                        ),
                      ],
                    ),
                  ),
                  if (onShow != null)
                    PrefsLink(
                      key: const ValueKey('sync-news-show'),
                      label: s.syncShow,
                      onPressed: onShow,
                    ),
                ],
              ),
            ),
            IconAction(
              key: const ValueKey('sync-news-close'),
              symbol: Symbol.close,
              label: s.close,
              onPressed: onClose,
            ),
          ],
        ),
      ),
    );
  }
}

/// Counts the pages that show the rules while they are open, so that
/// the devices that are still asked are asked again more often
/// ([SyncManager.watching]) until the last of them is left.
mixin SyncWatching<T extends StatefulWidget> on State<T> {
  static final _open = Expando<int>();

  SyncManager get watched;

  late final SyncManager _manager = watched;

  @override
  void initState() {
    super.initState();
    _open[_manager] = (_open[_manager] ?? 0) + 1;
    _manager.watching = true;
  }

  @override
  void dispose() {
    final left = (_open[_manager] ?? 1) - 1;
    _open[_manager] = left;
    if (left <= 0) _manager.watching = false;
    super.dispose();
  }
}
