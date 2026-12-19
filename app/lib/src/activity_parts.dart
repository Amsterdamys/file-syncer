import 'dart:io';

import 'package:flutter/material.dart';

import 'activity.dart';
import 'design.dart';
import 'l10n.dart';
import 'symbols.dart';

// What the pages of Activity are made of: the words of a transfer, the
// tile of its direction, a file's picture or sign, the chip of how it
// went. The pages themselves are in `activity_page.dart` (the list) and
// `activity_detail.dart` (one record).

/// The colour of a direction: violet for what was sent, green for what
/// was received.
Color directionColor(Palette p, ActivityDirection direction) =>
    direction == ActivityDirection.sent ? p.accent : p.good;

/// How the pages name [peer]: the device by its name; what was shared by
/// link has none, and says that.
String peerName(Strings s, ActivityPeer peer) =>
    peer.id == kLinkPeerId ? s.linkButton : peer.name;

/// The device of [op] as its header names it: its name, or how many
/// there are.
String whoOf(Strings s, ActivityOp op) => switch (op.peers) {
  [] => '',
  [final one] => peerName(s, one),
  final many => s.activityDevices(many.length),
};

/// The outcomes that are a trouble, in the order a header names them.
const kActivityTroubles = [
  ActivityOutcome.notSent,
  ActivityOutcome.notSaved,
  ActivityOutcome.stopped,
  ActivityOutcome.declined,
];

/// What went wrong with [op], as its header says it ("1 failed"); empty
/// when all went well.
List<String> troublesOf(Strings s, ActivityOp op) => [
  for (final outcome in kActivityTroubles)
    if (op.count(outcome) > 0) s.activityCount(outcome, op.count(outcome)),
];

/// The first line of a transfer, in two parts: the word that carries the
/// direction's colour ("Sent"; empty for a transfer with a trouble, which
/// has "To"/"From" in plain ink) and the rest.
(String lead, String rest) headOf(Strings s, ActivityOp op, {String? who}) {
  if (op.peers case [ActivityPeer(id: kLinkPeerId)]) {
    return (s.activitySent, s.activityByLink);
  }
  final name = who ?? whoOf(s, op);
  final sent = op.direction == ActivityDirection.sent;
  if (op.attention) {
    if (name.isEmpty) return ('', sent ? s.activitySent : s.activityReceived);
    return ('', sent ? s.toWhoHead(name) : s.fromWhoHead(name));
  }
  return (
    sent ? s.activitySent : s.activityReceived,
    name.isEmpty ? '' : (sent ? s.toWho(name) : s.fromWho(name)),
  );
}

/// The second line of a transfer: what it was and how large, its folder,
/// whether auto-sync made it, and how many files were there already.
/// With [matched] less than all its files, "2 of 10 files".
String summaryOf(Strings s, ActivityOp op, {bool matching = false}) {
  if (op.kind == ActivityKind.text) return s.activityTextMessage;
  final partial = matching && op.matched < op.fileCount;
  final skipped = op.count(ActivityOutcome.alreadyThere);
  return [
    if (partial)
      s.matchOf(op.matched, op.fileCount)
    else if (op.fileCount > 0)
      s.files(op.fileCount),
    if (op.bytes > 0) s.size(op.bytes),
    if (op.folder case final folder? when folder.isNotEmpty) folder,
    if (op.kind == ActivityKind.autoSync) s.activityAutoSync,
    if (skipped > 0) s.activityCount(ActivityOutcome.alreadyThere, skipped),
  ].join(' · ');
}

/// Everything a transfer's header says, once, for a screen reader.
String spokenOf(
  Strings s,
  ActivityOp op,
  String time, {
  bool matching = false,
}) {
  final (lead, rest) = headOf(s, op);
  return [
    [lead, rest].where((part) => part.isNotEmpty).join(' '),
    ...troublesOf(s, op),
    summaryOf(s, op, matching: matching),
    time,
  ].where((part) => part.isNotEmpty).join(', ');
}

/// The day of a record as its heading says it.
String dayName(Strings s, ActivityDay day) => switch (day.kind) {
  ActivityDayKind.today => s.activityToday,
  ActivityDayKind.yesterday => s.activityYesterday,
  ActivityDayKind.earlier => s.activityDate(day.date, year: !day.thisYear),
};

/// The arrow of a direction on its soft tile: up and right for what was
/// sent, down and left for what was received. The arrow says the
/// direction without its colour.
class DirectionTile extends StatelessWidget {
  const DirectionTile(this.direction, {super.key, this.size = 35});

  final ActivityDirection direction;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final sent = direction == ActivityDirection.sent;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: sent ? p.tint : p.goodSoft,
        borderRadius: BorderRadius.circular(size * 0.31),
      ),
      child: SymbolIcon(
        sent ? Symbol.arrowUpRight : Symbol.arrowDownLeft,
        size: size * 0.5,
        color: directionColor(p, direction),
      ),
    );
  }
}

/// The first line of a transfer, drawn: the direction's word in its
/// colour, the device after it, and what went wrong in red.
class TransferHead extends StatelessWidget {
  const TransferHead({
    super.key,
    required this.s,
    required this.op,
    this.size = 15.5,
    this.who,
  });

  final Strings s;
  final ActivityOp op;
  final double size;

  /// Other words for the device than the header's own ("1 of 2 devices").
  final String? who;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (lead, rest) = headOf(s, op, who: who);
    final troubles = troublesOf(s, op);
    final style = TextStyle(
      fontSize: size,
      height: 1.25,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.2,
      color: p.ink,
    );
    return Text.rich(
      TextSpan(
        children: [
          if (lead.isNotEmpty)
            TextSpan(
              text: lead,
              style: TextStyle(color: directionColor(p, op.direction)),
            ),
          if (lead.isNotEmpty && rest.isNotEmpty) const TextSpan(text: ' '),
          TextSpan(text: rest),
          if (troubles.isNotEmpty)
            TextSpan(
              text: ' · ${troubles.join(' · ')}',
              style: TextStyle(color: p.danger),
            ),
        ],
      ),
      style: style,
    );
  }
}

/// The endings of pictures the app can draw by itself.
const _drawable = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'};

/// Whether the file at [path] is a picture the app can draw.
bool drawable(String path) {
  final dot = path.lastIndexOf('.');
  return dot >= 0 && _drawable.contains(path.substring(dot + 1).toLowerCase());
}

/// The sign of a file's kind: a picture, a sheet, lines of text.
Symbol symbolOf(ActivityFile? file) => switch (file?.category) {
  null => Symbol.text,
  FileCategory.media => Symbol.image,
  FileCategory.document => Symbol.file,
  FileCategory.other => Symbol.file,
};

/// The files of a transfer at a glance, under its card's words: the
/// first [most] of them, each as [ActivityThumb] draws it (its own
/// picture where [pictureOf] says so, else the sign of its kind), and
/// "+N" for the rest. Only to look at: a tap goes to the card it is in.
class ActivityThumbStrip extends StatelessWidget {
  const ActivityThumbStrip({
    super.key,
    required this.files,
    required this.pictureOf,
    this.most = 5,
  });

  final List<ActivityFile> files;
  final bool Function(ActivityFile file) pictureOf;
  final int most;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final more = files.length - most;
    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Wrap(
        spacing: 5,
        runSpacing: 5,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final file in files.take(most))
            ActivityThumb(
              key: ValueKey('strip-${file.item}'),
              file: file,
              picture: pictureOf(file),
              width: 40,
              height: 36,
            ),
          if (more > 0)
            Padding(
              padding: const EdgeInsets.only(left: 2),
              child: Text(
                '+$more',
                key: const ValueKey('strip-more'),
                style: TextStyle(
                  fontSize: 13,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: p.muted,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// What stands before a file's name: its picture, small, made from the
/// file itself when [picture] is set (the setting is on, the file is
/// here and is a picture); else the sign of its kind. The picture is
/// decoded small, for this row alone: nothing of it is kept on disk. A
/// file that cannot be drawn after all has the sign.
class ActivityThumb extends StatelessWidget {
  const ActivityThumb({
    super.key,
    required this.file,
    required this.picture,
    this.width = 35,
    this.height = 32,
  });

  final ActivityFile? file;
  final bool picture;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final media = file?.category == FileCategory.media;
    final sign = Container(
      key: const ValueKey('activity-sign'),
      width: width,
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: media ? p.goodSoft : (file == null ? p.textCard : p.fileCard),
        borderRadius: BorderRadius.circular(9),
      ),
      child: SymbolIcon(
        symbolOf(file),
        size: 17,
        color: media ? p.good : (file == null ? p.textInk : p.fileInk),
      ),
    );
    final path = file?.localPath;
    if (!picture || path == null || !drawable(path)) return sign;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    // The sign stands under the picture until that is drawn.
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: Stack(
        children: [
          sign,
          Image.file(
            File(path),
            key: const ValueKey('activity-thumb'),
            width: width,
            height: height,
            fit: BoxFit.cover,
            cacheWidth: (width * ratio).round(),
            excludeFromSemantics: true,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => sign,
          ),
        ],
      ),
    );
  }
}

/// How it went for one file and one device, as a small chip: green with
/// a tick for what got there, red with a sign for what did not, amber
/// for what was stopped. The word says it without the colour.
class OutcomeChip extends StatelessWidget {
  const OutcomeChip(this.outcome, {super.key, required this.s});

  final ActivityOutcome outcome;
  final Strings s;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (Color back, Color front, Symbol symbol) = switch (outcome) {
      ActivityOutcome.delivered ||
      ActivityOutcome.alreadyThere ||
      ActivityOutcome.received => (p.goodSoft, p.good, Symbol.check),
      ActivityOutcome.stopped => (p.warningSoft, p.warning, Symbol.stop),
      ActivityOutcome.notSent ||
      ActivityOutcome.declined ||
      ActivityOutcome.notSaved => (p.dangerSoft, p.danger, Symbol.alert),
    };
    return Container(
      key: ValueKey('activity-chip-${outcome.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: back,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: SymbolIcon(symbol, size: 13, color: front)),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              s.activityOutcome(outcome),
              style: TextStyle(
                fontSize: 13,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: front,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// How a file went, said short on its row when it is not simply there:
/// the worst of its outcomes, with the device when there are several.
/// `null` for a file that got everywhere.
(String words, bool bad)? rowOutcome(
  Strings s,
  List<ActivityFileOutcome> outcomes,
) {
  if (outcomes.isEmpty) return null;
  for (final trouble in kActivityTroubles) {
    final hit = [
      for (final o in outcomes)
        if (o.outcome == trouble) o,
    ];
    if (hit.isEmpty) continue;
    final word = s.activityOutcome(trouble);
    return (
      outcomes.length > 1 && hit.length < outcomes.length
          ? '$word · ${hit.map((o) => o.peer.name).join(', ')}'
          : word,
      true,
    );
  }
  if (outcomes.any((o) => o.outcome == ActivityOutcome.alreadyThere)) {
    return (s.activityOutcome(ActivityOutcome.alreadyThere), false);
  }
  return null;
}

/// A state of the list that has no rows: a sign, a title, what it means,
/// and one way on.
class ActivityBlank extends StatelessWidget {
  const ActivityBlank({
    super.key,
    required this.symbol,
    required this.title,
    required this.text,
    this.action,
    this.onAction,
    this.actionKey,
  });

  final Symbol symbol;
  final String title;
  final String text;
  final String? action;
  final VoidCallback? onAction;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 44, 12, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 54,
            height: 54,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: p.tint,
              borderRadius: BorderRadius.circular(17),
            ),
            child: SymbolIcon(symbol, size: 25, color: p.accent),
          ),
          const SizedBox(height: 15),
          Semantics(
            header: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 19,
                height: 1.25,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: p.ink,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14.5, height: 1.45, color: p.muted),
          ),
          if (action case final action?) ...[
            const SizedBox(height: 10),
            TextButton(
              key: actionKey,
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: p.accent,
                minimumSize: const Size(44, 44),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: Text(action, textAlign: TextAlign.center),
            ),
          ],
        ],
      ),
    );
  }
}
