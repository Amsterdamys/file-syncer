import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'activity.dart';
import 'activity_parts.dart';
import 'activity_retry.dart';
import 'controller.dart';
import 'design.dart';
import 'l10n.dart';
import 'parts.dart' show Openable;
import 'send_controller.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'system_pictures.dart';
import 'tide_page.dart';
import 'transfer_parts.dart';

// One record of Activity, read: a file with where it is and how it went
// for each device, a text as the fact it is, and a transfer with all its
// files. [ActivityRecord] and [ActivityTransfer] are the contents, which
// a wide window shows beside the list; [ActivityRecordPage] is the page a
// phone and a narrow window open for them.

/// What is read: the transfer [op], one of its files ([item]), or, with
/// [transfer], all of it. A text and a request of which no file is known
/// have no [item].
class ActivityTarget {
  const ActivityTarget(this.op, {this.item, this.transfer = false});

  final int op;
  final String? item;
  final bool transfer;

  @override
  bool operator ==(Object other) =>
      other is ActivityTarget &&
      other.op == op &&
      other.item == item &&
      other.transfer == transfer;

  @override
  int get hashCode => Object.hash(op, item, transfer);
}

/// What the bar of a record says: "Received file", "Sent file", "File
/// details" for one with a trouble, "Text details", "Transfer details".
String recordTitle(Strings s, ActivityOp op, {required bool transfer}) {
  if (op.kind == ActivityKind.text) return s.textDetails;
  if (transfer) return s.transferDetails;
  if (op.attention) return s.fileDetails;
  return op.direction == ActivityDirection.sent ? s.sentFile : s.receivedFile;
}

/// The folder of [path] and its name in it.
(String folder, String name) _split(String path) {
  final at = path.lastIndexOf(RegExp(r'[/\\]'));
  return at < 0 ? ('', path) : (path.substring(0, at), path.substring(at + 1));
}

/// One file of a transfer, or a text, read in full: its name, when, how
/// large, which way, where it is on this device, and one line for each
/// device with how it went there. Under that what can be done with it
/// now: **View file** and **Show in folder**, where this device can and
/// the file is still there; where it cannot, the place is written out.
///
/// Whether the file is there is looked at when the record is shown and
/// again right before it is opened or shown.
class ActivityRecord extends StatefulWidget {
  const ActivityRecord({
    super.key,
    required this.app,
    required this.send,
    required this.activity,
    required this.op,
    this.file,
    this.home = '',
    this.onViewAll,
  });

  final AppController app;

  /// What a retry opens its review with, and who is there now.
  final SendController send;
  final Activity activity;
  final ActivityOp op;

  /// `null` for a text, and for a request of which no file is known.
  final ActivityFile? file;

  /// On a computer, the user's home folder: folders are shown without it.
  final String home;

  /// Opens the whole transfer; without it (the transfer has this one
  /// file) the link is not there.
  final VoidCallback? onViewAll;

  @override
  State<ActivityRecord> createState() => _ActivityRecordState();
}

class _ActivityRecordState extends State<ActivityRecord> {
  /// The last try to open the file did not start.
  bool _cantOpen = false;

  @override
  void didUpdateWidget(ActivityRecord old) {
    super.didUpdateWidget(old);
    if (old.file?.item != widget.file?.item || old.op.id != widget.op.id) {
      _cantOpen = false;
    }
  }

  AppController get app => widget.app;

  /// Whether the file is where the record says, looked at now.
  bool _here() {
    final file = widget.file;
    return file != null &&
        widget.activity.fileState(file) == ActivityFileState.here;
  }

  Future<void> _view() async {
    final path = widget.file?.localPath;
    // It may have gone since the page was drawn.
    if (path == null || !_here()) return setState(() {});
    final opened = await app.shell.openFile(path);
    if (mounted) setState(() => _cantOpen = !opened);
  }

  /// **Retry for … only**, **Send again**: the review, for what is
  /// missing as it is now. Nothing is sent by it.
  Future<void> _retry() async {
    final offer = retryOffer(
      app,
      widget.send,
      widget.activity,
      widget.op,
      file: widget.file,
    );
    if (offer == null || !offer.ready) return setState(() {});
    final opened = await startRetry(widget.send, widget.activity, offer);
    // The original went since the page was drawn: it says so now.
    if (!opened && mounted) setState(() {});
  }

  /// **Choose original again**: the chooser, then the review. Closing
  /// the chooser changes nothing.
  Future<void> _chooseAgain(List<ActivityPeer> to) => chooseOriginalAgain(
    app,
    widget.send,
    widget.op,
    to,
    folder: widget.file?.folder,
  );

  Future<void> _reveal() async {
    final path = widget.file?.localPath;
    if (path == null || !_here()) return setState(() {});
    final shown = await app.shell.revealFile(path);
    if (mounted) setState(() => _cantOpen = !shown);
  }

  @override
  Widget build(BuildContext context) {
    final s = app.strings;
    final p = Palette.of(context);
    final op = widget.op;
    final file = widget.file;
    final activity = widget.activity;
    final sent = op.direction == ActivityDirection.sent;
    final text = op.kind == ActivityKind.text;
    final outcomes = activity.outcomes(op.id, item: file?.item ?? '');
    final state = file == null ? null : activity.fileState(file);
    final here = state == ActivityFileState.here;
    final gone = state == ActivityFileState.gone;
    final path = file?.localPath;
    final shell = app.shell;
    final day = activity.dayOf(op.at);
    final bytes = file?.bytes;
    final when = [
      s.activityDate(day.date, year: !day.thisYear),
      s.timeOfDay(activity.localOf(op.at)),
      if (bytes != null) s.size(bytes),
    ].join(' · ');
    final name = text
        ? s.activityTextMessage
        : (file?.shownName.isNotEmpty ?? false)
        ? file!.shownName
        : summaryOf(s, op);
    final good = outcomes.where((o) => o.outcome.ok).length;
    // "Sent to 1 of 2 devices": the one line that says how far it got.
    final who = sent && outcomes.length > 1 && good < outcomes.length
        ? s.devicesOf(good, outcomes.length)
        : null;
    final offer = retryOffer(app, widget.send, activity, op, file: file);
    // The original is asked for anew where it cannot be read: it went,
    // or it was a copy made only for sending and something is missing.
    final lost = gone || (offer != null && offer.missing.isNotEmpty);
    final again = file != null && lost
        ? chooseAgainTargets(app, activity, op, file, offer)
        : const <ActivityPeer>[];
    final retries = offer != null && offer.ready;
    final notes = _notes(s, sent: sent, outcomes: outcomes, canRetry: retries);
    final canView = here && shell.opensFiles;
    final canReveal = here && shell.revealsFiles;
    final reveal = Device.phoneOf(context)
        ? (app.apple != null ? s.openInFiles : s.showInFolder)
        : s.showInFinder;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // A file that was opened on purpose shows itself, also with the
        // thumbnails of the list switched off.
        if (here &&
            path != null &&
            file?.category == FileCategory.media &&
            drawable(path))
          Padding(
            padding: const EdgeInsets.only(bottom: 15),
            child: _Preview(
              path: path,
              label: name,
              onTap: canView ? _view : null,
            ),
          ),
        Semantics(
          header: true,
          child: Text(
            name,
            key: const ValueKey('activity-name'),
            // All of it: a long name goes on to the next line.
            style: TextStyle(
              fontSize: 21,
              height: 1.2,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
              color: p.ink,
            ),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          when,
          key: const ValueKey('activity-when'),
          style: TextStyle(fontSize: 14, height: 1.35, color: p.muted),
        ),
        const SizedBox(height: 13),
        MergeSemantics(
          child: Row(
            children: [
              DirectionTile(op.direction, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: TransferHead(
                  key: const ValueKey('activity-direction'),
                  s: s,
                  op: op,
                  size: 15,
                  who: who,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 13),
        _Card(
          rows: [
            if (path != null)
              _Line(
                key: const ValueKey('activity-place'),
                label: gone
                    ? s.lastLocation
                    : (sent ? s.originalIn : s.activitySavedIn),
                value: folderShown(
                  context,
                  app,
                  _split(path).$1,
                  home: widget.home,
                ),
              ),
            if (file != null && file.renamed)
              _Line(
                key: const ValueKey('activity-original-name'),
                label: s.originalName,
                value: file.name!,
              ),
            if (op.folder case final folder? when folder.isNotEmpty)
              _Line(
                key: const ValueKey('activity-folder'),
                label: op.kind == ActivityKind.autoSync
                    ? s.activityAutoSync
                    : s.activityFolder,
                value: folder,
              ),
            if (text)
              _Line(
                key: const ValueKey('activity-text-kept'),
                label: s.textKind,
                value: s.contentsNotStored,
              ),
            for (final outcome in outcomes)
              _Line(
                key: ValueKey('activity-outcome-${outcome.peer.id}'),
                // What arrived has one line, of this device's saving.
                label: sent ? peerName(s, outcome.peer) : s.activityStatus,
                note: [
                  if (outcome.savedAs case final saved?
                      when saved != file?.name)
                    s.savedThereAs(saved),
                  if (outcome.copy) s.sentAsCopy,
                ].join(' · '),
                end: OutcomeChip(outcome.outcome, s: s),
              ),
          ],
        ),
        if (gone || (sent && lost))
          _Note(
            key: const ValueKey('activity-gone'),
            title: sent ? s.originalGoneTitle : s.fileGoneTitle,
            text: sent
                ? [
                    s.originalGoneText,
                    if (again.isNotEmpty) s.chooseAgainHint,
                  ].join(' ')
                : s.fileGoneText,
            warning: true,
          ),
        for (final (i, note) in notes.indexed)
          _Note(
            key: ValueKey('activity-note-$i'),
            text: note.$1,
            warning: note.$2,
          ),
        if (offer != null) ...[
          if (offer.to.isNotEmpty && offer.offline.isNotEmpty)
            _Note(
              key: const ValueKey('activity-offline'),
              text: s.offlineToRetry(offer.offline),
              warning: true,
            )
          else if (offer.to.isNotEmpty && offer.have.isNotEmpty)
            _Note(
              key: const ValueKey('activity-only'),
              text: s.onlyNeedsAttempt(offer.have, [
                for (final peer in offer.to) peer.name,
              ]),
              warning: true,
            ),
          if (offer.forgotten.isNotEmpty)
            _Note(
              key: const ValueKey('activity-forgotten'),
              text: s.notYourDevice(offer.forgotten),
            ),
        ],
        if (_cantOpen)
          _Note(
            key: const ValueKey('activity-cant-open'),
            text: s.cantOpenFile,
            warning: true,
          ),
        // What tries again stands over the buttons that open the file.
        // It opens the review; nothing is sent from here.
        if (retries) ...[
          const SizedBox(height: 14),
          ButtonRow(
            actions: [
              TideAction(
                key: const ValueKey('activity-retry'),
                label: offer.have.isEmpty
                    ? s.sendAgain
                    : offer.to.length == 1
                    ? s.retryForOnly(offer.to.single.name)
                    : s.retryForDevices(offer.to.length),
                symbol: Symbol.refresh,
                primary: true,
                onPressed: _retry,
              ),
            ],
          ),
        ] else if (again.isNotEmpty) ...[
          const SizedBox(height: 14),
          ButtonRow(
            actions: [
              TideAction(
                key: const ValueKey('activity-choose-again'),
                label: s.chooseOriginalAgain,
                symbol: Symbol.copy,
                primary: true,
                onPressed: () => _chooseAgain(again),
              ),
            ],
          ),
        ],
        if (canView || canReveal) ...[
          SizedBox(height: retries ? 10 : 14),
          ButtonRow(
            actions: [
              if (canView)
                TideAction(
                  key: const ValueKey('activity-view'),
                  label: sent ? s.viewOriginal : s.viewFile,
                  // The one thing to do, unless something waits to be
                  // sent again.
                  primary: !retries,
                  onPressed: _view,
                ),
              if (canReveal)
                TideAction(
                  key: const ValueKey('activity-reveal'),
                  label: reveal,
                  symbol: Symbol.folder,
                  onPressed: _reveal,
                ),
            ],
          ),
        ],
        if (widget.onViewAll case final onViewAll?) ...[
          const SizedBox(height: 8),
          Center(
            child: TxButton(
              key: const ValueKey('activity-view-all'),
              label: s.viewAllFiles(op.fileCount),
              symbol: Symbol.list,
              kind: AppButtonKind.quiet,
              onPressed: onViewAll,
            ),
          ),
        ],
      ],
    );
  }

  /// What is explained under the card, each with whether it is a
  /// trouble: a copy that was kept, a file that was there already, why
  /// something did not get there.
  List<(String, bool)> _notes(
    Strings s, {
    required bool sent,
    required List<ActivityFileOutcome> outcomes,
    bool canRetry = false,
  }) {
    final file = widget.file;
    final notes = <(String, bool)>[];
    if (widget.op.kind == ActivityKind.text) notes.add((s.textNote, false));
    if (!sent && file != null && file.renamed) notes.add((s.copyKept, false));
    for (final o in outcomes) {
      if (o.outcome == ActivityOutcome.alreadyThere) {
        notes.add((s.alreadyThereNote(o.peer.name), false));
      }
    }
    final said = <String>{};
    for (final o in outcomes) {
      if (o.outcome.ok) continue;
      final String? words;
      if (o.why case final why?) {
        words = s.activityWhy(why);
      } else {
        words = switch (o.outcome) {
          ActivityOutcome.declined when !sent => s.declinedHere,
          ActivityOutcome.declined => s.declinedThere(o.peer.name),
          ActivityOutcome.notSaved => s.notSavedHere,
          ActivityOutcome.stopped =>
            sent
                ? (canRetry ? s.stoppedCanRetry : s.stoppedSending)
                : s.stoppedHere,
          _ => null,
        };
      }
      if (words != null && said.add(words)) notes.add((words, true));
    }
    return notes;
  }
}

/// The card of a record: its lines with a hairline between them.
class _Card extends StatelessWidget {
  const _Card({required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return TxCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 2),
        child: Column(
          children: [
            for (final (i, row) in rows.indexed) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
              row,
            ],
          ],
        ),
      ),
    );
  }
}

/// A picture, shown from the file itself, as large as the column is
/// wide. Decoded for the screen, and kept nowhere.
class _Preview extends StatelessWidget {
  const _Preview({required this.path, required this.label, this.onTap});

  final String path;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final wide = (kTidePageWidth * ratio).round();
    final system = SystemPicturesScope.maybeOf(context);
    const key = ValueKey('activity-preview');
    Widget none(BuildContext _, Object _, StackTrace? _) =>
        const SizedBox.shrink();
    final picture = ClipRRect(
      borderRadius: BorderRadius.circular(17),
      child: Container(
        height: 190,
        color: p.soft,
        // What the app cannot read itself (on an Android phone, a photo
        // that another app made) is shown as the system makes it.
        child: system != null && system.only(path)
            ? Image(
                image: SystemPicture(
                  system,
                  path,
                  math.min(FilePicture.most, wide),
                ),
                key: key,
                fit: BoxFit.cover,
                width: double.infinity,
                semanticLabel: label,
                errorBuilder: none,
              )
            : Image.file(
                File(path),
                key: key,
                fit: BoxFit.cover,
                width: double.infinity,
                cacheWidth: wide,
                semanticLabel: label,
                errorBuilder: none,
              ),
      ),
    );
    final open = onTap;
    if (open == null) return picture;
    // A button to a screen reader, and within reach of the keyboard.
    return Semantics(
      button: true,
      onTap: open,
      child: Openable(onOpen: open, radius: 17, child: picture),
    );
  }
}

/// One line of the record's card: what it is at the left, its value or
/// its chip at the right, and a small note under the label.
class _Line extends StatelessWidget {
  const _Line({
    super.key,
    required this.label,
    this.value,
    this.end,
    this.note = '',
  });

  final String label;
  final String? value;
  final Widget? end;
  final String note;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              flex: value == null ? 3 : 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.3,
                      color: p.muted,
                    ),
                  ),
                  if (note.isNotEmpty)
                    Text(
                      note,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: p.muted,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (value case final value?)
              Expanded(
                flex: 3,
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
              )
            else
              Expanded(
                flex: 3,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: end ?? const SizedBox.shrink(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Words on a tinted ground under the card: amber for a trouble, plain
/// for what is only explained.
class _Note extends StatelessWidget {
  const _Note({
    super.key,
    this.title,
    required this.text,
    this.warning = false,
  });

  final String? title;
  final String text;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final front = warning ? p.warning : p.muted;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: warning ? p.warningSoft : p.soft,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(top: 1),
              child: SymbolIcon(
                warning ? Symbol.alert : Symbol.info,
                size: 17,
                color: front,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (title case final title?)
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.35,
                      fontWeight: FontWeight.w700,
                      color: front,
                    ),
                  ),
                Text(
                  text,
                  style: TextStyle(fontSize: 14, height: 1.42, color: front),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A whole transfer: which way, when, how much, and every file of it
/// with how it went, whatever the list is narrowed to. A file opens its
/// own record ([onFile]).
class ActivityTransfer extends StatelessWidget {
  const ActivityTransfer({
    super.key,
    required this.app,
    required this.send,
    required this.activity,
    required this.op,
    required this.onFile,
  });

  final AppController app;
  final SendController send;
  final Activity activity;
  final ActivityOp op;
  final ValueChanged<ActivityFile> onFile;

  @override
  Widget build(BuildContext context) {
    final s = app.strings;
    final p = Palette.of(context);
    final files = activity.files(op.id);
    final byItem = <String, List<ActivityFileOutcome>>{};
    for (final outcome in activity.outcomes(op.id)) {
      byItem.putIfAbsent(outcome.item, () => []).add(outcome);
    }
    final day = activity.dayOf(op.at);
    final thumbs = app.settings.activityThumbnails;
    final offer = retryOffer(app, send, activity, op);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        MergeSemantics(
          child: Row(
            children: [
              DirectionTile(op.direction),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TransferHead(s: s, op: op, size: 17),
                    Text(
                      [
                        s.activityDate(day.date, year: !day.thisYear),
                        s.timeOfDay(activity.localOf(op.at)),
                        summaryOf(s, op),
                      ].where((part) => part.isNotEmpty).join(' · '),
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.35,
                        color: p.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (offer != null) ...[
          if (offer.to.isNotEmpty && offer.offline.isNotEmpty)
            _Note(
              key: const ValueKey('activity-offline'),
              text: s.offlineToRetry(offer.offline),
              warning: true,
            )
          else if (offer.ready && op.result == ActivityResult.stopped)
            _Note(
              key: const ValueKey('activity-stopped'),
              text: s.stoppedCanRetry,
              warning: true,
            ),
          if (offer.to.isNotEmpty && offer.missing.isNotEmpty)
            _Note(
              key: const ValueKey('activity-left-out'),
              text: s.originalsLeftOut(offer.missing.length),
              warning: true,
            ),
          if (offer.forgotten.isNotEmpty)
            _Note(
              key: const ValueKey('activity-forgotten'),
              text: s.notYourDevice(offer.forgotten),
            ),
          if (offer.ready) ...[
            const SizedBox(height: 14),
            ButtonRow(
              actions: [
                TideAction(
                  key: const ValueKey('activity-retry'),
                  label: s.retryUnfinished(offer.files.length),
                  symbol: Symbol.refresh,
                  primary: true,
                  onPressed: () => startRetry(send, activity, offer),
                ),
              ],
            ),
          ],
        ],
        if (files.isNotEmpty) ...[
          const SizedBox(height: 18),
          Semantics(
            header: true,
            child: Text(
              s.filesInTransfer,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
          ),
          const SizedBox(height: 8),
          TxRows(
            rows: [
              for (final file in files)
                ActivityFileRow(
                  key: ValueKey('activity-all-${file.item}'),
                  s: s,
                  file: file,
                  outcomes: byItem[file.item] ?? const [],
                  picture:
                      thumbs &&
                      file.category == FileCategory.media &&
                      activity.fileState(file) == ActivityFileState.here,
                  inset: 13,
                  onTap: () => onFile(file),
                ),
            ],
          ),
        ] else
          for (final outcome in byItem[''] ?? const <ActivityFileOutcome>[])
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutcomeChip(outcome.outcome, s: s),
              ),
            ),
      ],
    );
  }
}

/// One file on a row: its picture or sign, its name, how it went when
/// that is not simply "there", and its size at the end. At least 46 high;
/// a long name wraps and the row grows.
class ActivityFileRow extends StatelessWidget {
  const ActivityFileRow({
    super.key,
    required this.s,
    required this.file,
    required this.outcomes,
    required this.picture,
    required this.onTap,
    this.current = false,
    this.inset = 0,
  });

  final Strings s;
  final ActivityFile file;
  final List<ActivityFileOutcome> outcomes;

  /// Whether the file's own picture stands before its name.
  final bool picture;
  final VoidCallback onTap;

  /// The file that is read beside the list: a violet edge leads it.
  final bool current;

  /// How far the row's content stands from its sides.
  final double inset;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final outcome = rowOutcome(s, outcomes);
    final bytes = file.bytes;
    final size = bytes == null ? '' : s.size(bytes);
    return Semantics(
      button: true,
      selected: current ? true : null,
      label: [
        file.shownName,
        if (size.isNotEmpty) size,
        if (outcome != null) outcome.$1,
      ].join(', '),
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            decoration: BoxDecoration(
              color: current ? p.tint : null,
              border: current
                  ? Border(left: BorderSide(color: p.accent, width: 3))
                  : null,
            ),
            padding: EdgeInsets.fromLTRB(
              inset - (current ? 3 : 0),
              7,
              inset,
              7,
            ),
            child: Row(
              children: [
                ActivityThumb(file: file, picture: picture),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        file.shownName,
                        style: TextStyle(
                          fontSize: 14.5,
                          height: 1.3,
                          fontWeight: FontWeight.w600,
                          color: p.ink,
                        ),
                      ),
                      if (outcome != null)
                        Text(
                          outcome.$1,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            fontWeight: FontWeight.w600,
                            color: outcome.$2 ? p.danger : p.muted,
                          ),
                        ),
                    ],
                  ),
                ),
                if (size.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  Text(
                    size,
                    style: TextStyle(fontSize: 13, height: 1.3, color: p.muted),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The frame of a page of Activity: the bar with the way back and what
/// the page is, and under it [child] in a column in the middle, which
/// scrolls. Escape goes back.
class ActivityFrame extends StatelessWidget {
  const ActivityFrame({
    super.key,
    required this.title,
    required this.child,
    this.action,
  });

  final String title;
  final Widget child;

  /// One small thing at the far end of the bar.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    void leave() => Navigator.of(context).maybePop();
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): leave},
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        child: Scaffold(
          backgroundColor: p.paper,
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TideBar(title: title, onBack: leave, action: action),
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
                            14,
                            kTidePagePad,
                            24,
                          ),
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What [target] shows, from the history as it is now: the record of a
/// file or a text, or a whole transfer. Nothing when the record is not
/// kept any more.
///
/// [onOpen] is what **View all** and a file of a transfer do: a page
/// opens the next page, a pane shows it in place.
class ActivityContent extends StatelessWidget {
  const ActivityContent({
    super.key,
    required this.app,
    required this.send,
    required this.activity,
    required this.target,
    required this.onOpen,
    this.home = '',
  });

  final AppController app;
  final SendController send;
  final Activity activity;
  final ActivityTarget target;
  final ValueChanged<ActivityTarget> onOpen;
  final String home;

  /// The transfer and the file [target] names; `null` when they are gone.
  static (ActivityOp, ActivityFile?)? find(
    Activity activity,
    ActivityTarget target,
  ) {
    final op = activity.op(target.op);
    if (op == null) return null;
    final item = target.item;
    if (item == null) return (op, null);
    for (final file in activity.files(op.id)) {
      if (file.item == item) return (op, file);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final found = find(activity, target);
    if (found == null) return const SizedBox.shrink();
    final (op, file) = found;
    if (target.transfer) {
      return ActivityTransfer(
        app: app,
        send: send,
        activity: activity,
        op: op,
        onFile: (file) => onOpen(ActivityTarget(op.id, item: file.item)),
      );
    }
    return ActivityRecord(
      key: ValueKey('activity-record-${op.id}-${file?.item}'),
      app: app,
      send: send,
      activity: activity,
      op: op,
      file: file,
      home: home,
      // The exact transfer, not the folder: what else came with it.
      onViewAll: op.fileCount > 1
          ? () => onOpen(ActivityTarget(op.id, transfer: true))
          : null,
    );
  }
}

/// The page of one record on a phone and in a narrow window. It follows
/// the history: a record that is cleared while it is read leaves the
/// page.
class ActivityRecordPage extends StatelessWidget {
  const ActivityRecordPage({
    super.key,
    required this.app,
    required this.send,
    required this.activity,
    required this.target,
    this.home = '',
  });

  final AppController app;
  final SendController send;
  final Activity activity;
  final ActivityTarget target;
  final String home;

  static Future<void> open(
    BuildContext context,
    AppController app,
    SendController send,
    Activity activity,
    ActivityTarget target, {
    String home = '',
  }) => showPage<void>(
    context,
    builder: (_) => ActivityRecordPage(
      app: app,
      send: send,
      activity: activity,
      target: target,
      home: home,
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // Also the send: who is there decides what a retry says.
    listenable: Listenable.merge([app, send, activity]),
    builder: (context, _) {
      final s = app.strings;
      final op = activity.op(target.op);
      return ActivityFrame(
        title: op == null
            ? s.activity
            : recordTitle(s, op, transfer: target.transfer),
        child: ActivityContent(
          app: app,
          send: send,
          activity: activity,
          target: target,
          home: home,
          onOpen: (next) =>
              open(context, app, send, activity, next, home: home),
        ),
      );
    },
  );
}
