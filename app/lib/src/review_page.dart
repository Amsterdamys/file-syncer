import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:screensync_protocol/protocol.dart';

import 'activity_retry.dart';
import 'controller.dart';
import 'design.dart';
import 'duplicate_check.dart';
import 'l10n.dart';
import 'link_page.dart';
import 'parts.dart';
import 'popups.dart';
import 'prefs_parts.dart';
import 'review_sort.dart';
import 'send_controller.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'sync_manager.dart';
import 'sync_pages.dart';
import 'sync_parts.dart';
import 'tide_page.dart';
import 'transfer_parts.dart';
import 'widgets.dart';

/// What the foot of "Review before sending" says: the words of the main
/// button, whether it can be pressed, and the sum over it.
class ReviewFoot {
  const ReviewFoot(this.label, this.tally, {this.ready = true});

  final String label;
  final String tally;
  final bool ready;

  /// For the list [view]: by what the check found and the user chose.
  /// While a device is asked the button is off and says so; with a file
  /// that could not be checked it is off and says that a check is
  /// required. One device has its counts on the button ("Send 3 new
  /// files", "Send 3 files + 5 copies", "Send 8 copies"); several are
  /// counted ("Send to 2 devices"), and one alone that gets something is
  /// named. With nothing to send anywhere it is "Done". What is sent as
  /// a copy counts as sent: it travels like any file.
  factory ReviewFoot.of(SendView view, Strings s) {
    // A retry from the history goes to a device that is there: until
    // then it says who is waited for, and nothing can be sent.
    if (view.awaited.isNotEmpty) {
      return ReviewFoot(s.sendAgain, '', ready: false);
    }
    final check = view.check;
    if (check == null) {
      return ReviewFoot(s.sendToCount(view.targets.length), '');
    }
    if (check.checking) return ReviewFoot(s.checkingNow, '', ready: false);
    if (check.unresolved) {
      return ReviewFoot(s.checkRequired, s.nothingSentYet, ready: false);
    }
    final devices = check.devices;
    final working = check.working;
    final copies = devices.fold(0, (all, d) => all + d.copyCount);
    final fresh = devices.fold(0, (all, d) => all + d.newCount);
    final String label;
    if (working.isEmpty) {
      label = s.done;
    } else if (view.retryOf != null) {
      label = s.sendAgain;
    } else if (devices.length > 1) {
      label = working.length == 1
          ? s.sendToNamed(working.single.name)
          : s.sendToCount(working.length);
    } else if (!devices.single.checkedThere) {
      // Not asked: nothing is known to be new.
      label = s.sendToCount(1);
    } else if (fresh > 0 && copies > 0) {
      label = s.sendFilesAndCopies(fresh, copies);
    } else if (fresh > 0) {
      label = s.sendNew(fresh);
    } else {
      label = s.sendCopies(copies);
    }
    final tally = working.isEmpty
        ? ''
        : [
            s.toSend(s.size(check.bytesToSend)),
            if (copies > 0) s.asCopies(copies),
            if (check.bytesToSkip > 0) s.toSkip(s.size(check.bytesToSkip)),
          ].join(' · ');
    return ReviewFoot(label, tally);
  }
}

/// A device's panel in a few words, at the right of its name: "Send 3 ·
/// Skip 5", "Send 6 · 2 copies", "Up to date"; nothing while it is
/// asked.
String panelSummary(DeviceCheckView device, Strings s) {
  if (device.state == DeviceCheckState.checking) return '';
  if (!device.hasWork) return s.hasEverything;
  return [
    if (device.newCount > 0) s.planSend(device.newCount),
    if (device.copyCount > 0) s.copiesCount(device.copyCount),
    if (device.skipCount > 0) s.planSkip(device.skipCount),
  ].join(' · ');
}

/// The first three of [names], and how many more: "Trail.jpg, Town.jpg,
/// Guide.pdf +5".
String firstNames(Iterable<String> names) {
  final all = names.length;
  return names.take(3).join(', ') + (all > 3 ? ' +${all - 3}' : '');
}

/// Which page of the review is shown.
enum _Sub { review, fresh, matches, unverified, edit, devices }

/// "Review before sending": the chosen files before anything is sent,
/// drawn from [SendController.shown], with what the check for
/// duplicates found on each device they are for: what is new, what is
/// there already (skipped, or with the device's checkbox sent once more
/// as copies), and what could not be checked. From Send on the send is
/// followed on the page of the transfers.
///
/// The cards open lists: the new files, the files that are there (read
/// only) and those that could not be checked. **Edit files** opens
/// **Edit selection**, where files are taken out; applying it starts a
/// fresh check. Sorting a list changes what is shown and nothing else.
/// All of these are this page's own: the way back and Escape lead from
/// them to the review, and from the review out
/// ([SendController.closeShown]).
class SendPage extends StatefulWidget {
  const SendPage({super.key, required this.app, required this.send});

  final AppController app;
  final SendController send;

  @override
  State<SendPage> createState() => _SendPageState();
}

class _SendPageState extends State<SendPage> {
  AppController get app => widget.app;
  SendController get send => widget.send;

  /// The order the rows of a list are shown in, of the list [_of].
  var _order = const ReviewOrder();
  Object? _of;

  /// What a screen reader was told of the order last.
  String _said = '';
  final _rows = ScrollController();

  var _sub = _Sub.review;

  /// The device whose list is shown.
  String? _device;

  /// In Edit selection: the places of the files that stay.
  var _picked = <int>{};

  /// In Change devices: the ids of the devices the list is to go to.
  var _chosen = <String>{};

  /// Send was pressed, and what it made has not shown yet.
  bool _sent = false;

  @override
  void dispose() {
    _rows.dispose();
    super.dispose();
  }

  void _sort(ReviewSort by) {
    final next = _order.chosen(by);
    setState(() {
      _order = next;
      _said = app.strings.sortedAs(next);
    });
    // A new order is read from its start.
    if (_rows.hasClients) _rows.jumpTo(0);
  }

  void _open(_Sub sub, [String? device]) => setState(() {
    _sub = sub;
    _device = device;
    _order = const ReviewOrder();
    _said = '';
  });

  void _back() => _open(_Sub.review);

  /// Leaves what is shown: a list for the review, the review for good.
  void _leave() => _sub == _Sub.review ? send.closeShown() : _back();

  void _confirm() {
    if (_sent) return;
    final did = send.confirmChecked();
    // Nothing more is taken until the page shows what came of it.
    if (did == Confirmed.sent || did == Confirmed.nothing) _sent = true;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app, send]),
    builder: (context, _) {
      final view = send.shown;
      // Gone a moment before the page is taken away.
      if (view == null) return const SizedBox.shrink();
      // From Send on the page of the transfers has it.
      if (view.phase != SendPhase.choosing) return const SizedBox.shrink();
      // Files that are chosen anew start at the review, as picked.
      if (!identical(view.draft, _of)) {
        _of = view.draft;
        _order = const ReviewOrder();
        _said = '';
        _sub = _Sub.review;
        _sent = false;
      }
      final device = view.check?.of(_device ?? '');
      final page = switch (_sub) {
        _ when view.files.isEmpty => _empty(context, view),
        _Sub.edit => _edit(context, view),
        _Sub.devices => _devices(context, view),
        _Sub.review => _review(context, view),
        // A list whose device is gone has nothing to show.
        _ when device == null && view.check != null => _review(context, view),
        _ => _list(context, view, device),
      };
      // From the review the system's way back leaves, as Cancel does; from
      // a step inside it, it leads back to the review.
      return LeaveScope(
        leaves: _sub == _Sub.review,
        onLeave: _leave,
        child: CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): _leave},
          child: Focus(autofocus: true, skipTraversal: true, child: page),
        ),
      );
    },
  );

  /// Opens again the chooser the files of [view] were chosen with.
  Future<void> _chooseAgain(SendView view) => switch (view.source) {
    PickSource.files || PickSource.shared => chooseFilesToSend(app, send),
    PickSource.folder => chooseFolderToSend(app, send),
    PickSource.media => chooseMediaToSend(app, send),
    PickSource.recent => chooseRecentToSend(context, app, send),
  };

  /// A list every file was taken out of: it says so and offers to choose
  /// again.
  Widget _empty(BuildContext context, SendView view) {
    final s = app.strings;
    final p = Palette.of(context);
    return TidePage(
      title: s.nothingSelected,
      onBack: send.closeShown,
      body: [
        Envelope(label: s.composeTo, names: view.targets),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TxButton(
            key: const ValueKey('choose-more'),
            label: s.chooseMoreFiles,
            symbol: Symbol.plus,
            back: p.fileCard,
            front: p.fileInk,
            onPressed: () => _chooseAgain(view),
          ),
        ),
      ],
      actions: [
        TideAction(label: s.cancel, onPressed: send.closeShown),
        TideAction(
          label: s.sendToCount(view.targets.length),
          primary: true,
          symbol: Symbol.send,
          onPressed: null,
        ),
      ],
    );
  }

  /// "Trip · 8 files · 1.2 GB": the folder, or the one file's name, then
  /// how many and, with [size], what they come to.
  String _basket(SendView view, {bool size = true}) {
    final s = app.strings;
    final files = view.files;
    return [
      ?folderHead(files),
      if (files.length == 1) files.single.name else s.files(files.length),
      if (size) s.size(view.bytes),
    ].join(' · ');
  }

  Symbol _symbolOf(String id) => switch (app.knownDevices[id]?.type) {
    DeviceType.phone || DeviceType.tablet => Symbol.phone,
    _ => Symbol.laptop,
  };

  Widget _review(BuildContext context, SendView view) {
    final s = app.strings;
    final p = Palette.of(context);
    final check = view.check;
    final foot = ReviewFoot.of(view, s);
    final several = view.targets.length > 1;
    final wide =
        several &&
        !Device.phoneOf(context) &&
        MediaQuery.sizeOf(context).width >= 760;
    final quiet = TextStyle(fontSize: 13.5, height: 1.4, color: p.muted);
    final panels = [
      if (check == null)
        ReviewCards(
          key: const ValueKey('panel-all'),
          blocks: [_filesCard(context, view, null)],
        )
      else
        for (final device in check.devices)
          ReviewCards(
            key: ValueKey('panel-${device.id}'),
            head: several
                ? PanelHead(
                    symbol: _symbolOf(device.id),
                    name: device.name,
                    summary: panelSummary(device, s),
                  )
                : null,
            label: device.name,
            blocks: _blocks(context, view, device, several: several),
          ),
    ];
    final nothing = check != null && check.nothingToDo;
    return TidePage(
      title: s.reviewBefore,
      onBack: send.closeShown,
      width: wide ? 980 : kTidePageWidth,
      body: [
        ReviewHead(
          to: several
              ? s.toDevices(view.targets.length)
              : s.toDevice(view.target),
          names: view.targets,
          symbol: several || check == null
              ? Symbol.laptop
              : _symbolOf(check.devices.first.id),
          folder: folderHead(view.files) != null,
          basket: _basket(view),
          // Whatever the files were chosen with: who gets them can
          // still be changed here.
          change: s.changeDevices,
          onChange: () {
            _chosen = {for (final device in send.draftTargets) device.id};
            _open(_Sub.devices);
          },
          edit: s.editFiles,
          onEdit: () {
            _picked = {for (final file in view.files) file.index};
            _open(_Sub.edit);
          },
        ),
        if (check?.sourcesChanged ?? false)
          ReviewNote(
            s.fileChanged,
            key: const ValueKey('changed-note'),
            warns: true,
            live: true,
          ),
        // A retry from the history: who gets it, and who has it.
        if (view.retryOf case final op?)
          if (retryHave(app.activity, op, view.targets) case final have
              when have.isNotEmpty)
            ReviewNote(
              s.onlyWillReceive(view.targets, have, view.files.length),
              key: const ValueKey('retry-note'),
            ),
        if (view.awaited.isNotEmpty)
          ReviewNote(
            s.offlineNoSend(view.awaited),
            key: const ValueKey('retry-offline'),
            warns: true,
            live: true,
          ),
        if (send.running)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(s.afterTransfer, style: quiet),
          ),
        if (wide)
          for (var i = 0; i < panels.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: panels[i]),
                  const SizedBox(width: 14),
                  Expanded(
                    child: i + 1 < panels.length
                        ? panels[i + 1]
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            )
        else
          for (final panel in panels)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: panel),
        if (check != null && check.checking && !several)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(s.checkingHint, style: quiet),
          ),
        // What is not this send stands as one quiet line of links under
        // the lists, not as cards of the files' weight: the list to
        // somebody who is none of the user's devices, and a list that is
        // one whole folder copied by itself from now on (it opens the
        // editor; the list stays as it is, unsent).
        Wrap(
          spacing: 18,
          children: [
            if (app.links != null)
              Tooltip(
                message: s.linkFor,
                child: PrefsLink(
                  key: const ValueKey('review-by-link'),
                  symbol: Symbol.link,
                  label: s.linkTitle,
                  onPressed: () => giveToLink(context, app, send.takeDraft),
                ),
              ),
            if (send.draftFolder case final folder?)
              if (AutoSyncScope.maybeOf(context)?.manager.canSend ?? false)
                Tooltip(
                  message: s.syncThisFolderHint,
                  child: PrefsLink(
                    key: const ValueKey('review-auto-sync'),
                    symbol: Symbol.refresh,
                    label: s.syncThisFolder,
                    onPressed: () => setUpFolder(
                      context,
                      app,
                      send,
                      initialPath: folder,
                      suggested: [
                        for (final target in send.draftTargets)
                          SyncTarget(target.id, target.name),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ],
      footNote: Semantics(
        key: const ValueKey('review-said'),
        container: true,
        liveRegion: true,
        // The counts and what the button does, said when they change.
        label: [if (foot.tally.isNotEmpty) foot.tally, foot.label].join('. '),
        child: ExcludeSemantics(
          child: Text(
            foot.tally,
            key: const ValueKey('review-tally'),
            textAlign: wide ? TextAlign.start : TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.36,
              fontWeight: FontWeight.w600,
              color: p.ink,
            ),
          ),
        ),
      ),
      actions: [
        if (!nothing) TideAction(label: s.cancel, onPressed: send.closeShown),
        TideAction(
          key: const ValueKey('review-send'),
          label: foot.label,
          primary: true,
          symbol: foot.ready && !nothing ? Symbol.send : null,
          onPressed: foot.ready ? _confirm : null,
        ),
      ],
    );
  }

  /// The card of the files that go to [device] (to every device when
  /// nothing checks): how many, what they come to, the first names.
  Widget _filesCard(
    BuildContext context,
    SendView view,
    DeviceCheckView? device, {
    bool several = false,
  }) {
    final s = app.strings;
    final p = Palette.of(context);
    final places = device?.fresh ?? [for (final f in view.files) f.index];
    final bytes = places.fold(0, (all, i) => all + view.files[i].bytes);
    final asked = device?.checkedThere ?? false;
    return PlanCard(
      key: ValueKey('new-${device?.id ?? 'all'}'),
      symbol: asked ? Symbol.plus : Symbol.file,
      back: p.fileCard,
      front: p.fileInk,
      title: asked ? s.newFiles(places.length) : s.files(places.length),
      detail: several && asked
          ? s.readyToSend(places.length)
          : firstNames(places.map((i) => view.files[i].name)),
      value: s.size(bytes),
      onTap: () => _open(_Sub.fresh, device?.id),
    );
  }

  /// What the panel of [device] holds, by where its check stands.
  List<Widget> _blocks(
    BuildContext context,
    SendView view,
    DeviceCheckView device, {
    required bool several,
  }) {
    final s = app.strings;
    final p = Palette.of(context);
    final name = device.name;
    final folders = view.mayLoseFolders.contains(name);
    switch (device.state) {
      case DeviceCheckState.checking:
        final current = device.current;
        return [
          CheckingBlock(
            key: ValueKey('checking-${device.id}'),
            words: current != null && current < device.names.length
                ? s.checkingFile(
                    device.names[current],
                    device.checked,
                    device.total,
                  )
                : s.checkingOn(name),
            fraction: device.total == 0 ? 0 : device.checked / device.total,
          ),
        ];
      case DeviceCheckState.cannotCheck:
        return [
          _filesCard(context, view, device),
          ReviewNote(
            s.cannotCheck(name, folders: folders),
            key: ValueKey('note-${device.id}'),
            warns: true,
            inside: true,
          ),
        ];
      case DeviceCheckState.offline:
        return [
          _filesCard(context, view, device),
          // A retry from the history waits for the device, and says so
          // above: it is not sent to a device that is away.
          if (!view.awaited.contains(name) || folders)
            ReviewNote(
              [
                if (!view.awaited.contains(name)) s.offlineAtReview(name),
                if (folders) s.mayLoseFolders(name),
              ].join(' '),
              key: ValueKey('note-${device.id}'),
              inside: true,
            ),
        ];
      case DeviceCheckState.done:
      case DeviceCheckState.unverified:
    }
    final matches = device.matchCount;
    final unknown = device.unverified;
    final all = matches == device.findings.length;
    final example = device.copyExample;
    return [
      if (device.newCount > 0)
        _filesCard(context, view, device, several: several),
      if (device.differentCount > 0)
        ReviewNote(
          s.differentNote(
            device.differentCount,
            device.newCount,
            name,
            numberedName(device.names[device.different.first]),
          ),
          key: ValueKey('different-${device.id}'),
          inside: true,
        ),
      if (folders)
        ReviewNote(
          s.mayLoseFolders(name),
          key: ValueKey('note-${device.id}'),
          inside: true,
        ),
      if (unknown.isNotEmpty)
        UnverifiedBlock(
          key: ValueKey('unverified-block-${device.id}'),
          id: device.id,
          title: unknown.length == 1
              ? s.couldntCheck(device.names[unknown.single])
              : s.couldntCheckCount(unknown.length),
          help: s.couldntCheckHelp(unknown.length),
          again: s.checkAgain,
          onAgain: () => send.retryCheck(device.id),
          onOpen: unknown.length == 1
              ? null
              : () => _open(_Sub.unverified, device.id),
        ),
      if (matches > 0) ...[
        PlanCard(
          key: ValueKey('match-${device.id}'),
          symbol: Symbol.check,
          back: p.goodSoft,
          front: p.good,
          title: s.alreadyOn(matches, name, all: all),
          detail: device.copies
              ? s.originalsStay(matches)
              : '${s.contentsMatch} '
                    '${all ? s.nothingNeedsSending : s.willSkip(matches)}',
          onTap: () => _open(_Sub.matches, device.id),
        ),
        CopiesChoice(
          key: ValueKey('copies-${device.id}'),
          on: device.copies,
          label: s.copiesAnyway(matches),
          said: s.copiesAnywayOn(matches, name),
          example: device.copies && example != null
              ? s.copyArrow(example.$1, example.$2)
              : null,
          onChanged: (on) => send.setCopies(device.id, on),
        ),
      ],
    ];
  }

  /// One of the lists behind a card of [device]: its new files (every
  /// file when nothing checks), the files it has, or those that could
  /// not be checked.
  Widget _list(BuildContext context, SendView view, DeviceCheckView? device) {
    final s = app.strings;
    final p = Palette.of(context);
    final sub = device == null ? _Sub.fresh : _sub;
    final places = switch (sub) {
      _Sub.matches => device!.matches,
      _Sub.unverified => device!.unverified,
      _ => device?.fresh ?? [for (final file in view.files) file.index],
    };
    final files = [for (final i in places) view.files[i]];
    final head = folderHead(view.files);
    final sorts = sub == _Sub.fresh;
    final choices = sorts ? ReviewOrder.choices(files) : const <ReviewSort>[];
    final order = _order = sorts ? _order.among(files) : const ReviewOrder();
    final shown = order.of(files);
    final bytes = files.fold(0, (all, file) => all + file.bytes);
    final name = device?.name ?? '';
    return TidePage(
      title: switch (sub) {
        _Sub.matches => s.alreadyOnTitle(name),
        _Sub.unverified => s.couldntCheckCount(files.length),
        _ => device?.checkedThere ?? false ? s.newFilesTitle : s.reviewFiles,
      },
      onBack: _back,
      body: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            [s.files(files.length), s.size(bytes), ?head].join(' · '),
            style: TextStyle(fontSize: 14, height: 1.36, color: p.muted),
          ),
        ),
        if (sub == _Sub.matches)
          ReviewNote(s.sentBefore(files.length), good: true),
        if (choices.isNotEmpty)
          SortRow(
            label: s.sortBy,
            choices: choices,
            order: order,
            wordOf: s.sortChoice,
            saidOf: s.sortedAs,
            said: _said,
            onChoose: _sort,
          ),
      ],
      list: FileList(
        count: shown.length,
        controller: _rows,
        label: s.files(files.length),
        rowBuilder: (context, i) {
          final file = shown[i];
          final under = folderUnder(file.folder, head);
          final copy = device?.findings[file.index].copyName;
          return FileRow(
            place: i,
            name: file.name,
            folder: under,
            detail: [
              s.size(file.bytes),
              if (file.modified case final at?) s.day(at),
            ].join(' · '),
            source: file.source,
            good: sub == _Sub.matches ? s.alreadyOnTitle(name) : null,
            note: sub == _Sub.matches && device!.copies
                ? s.copyAs(
                    '${under.isEmpty ? '' : '$under/'}'
                    '${copy ?? numberedName(file.name)}',
                  )
                : null,
          );
        },
      ),
      actions: [
        TideAction(
          key: const ValueKey('back-to-review'),
          label: s.backToReview,
          primary: true,
          onPressed: _back,
        ),
      ],
    );
  }

  /// **Edit selection**: every file of the list with a checkbox. What a
  /// device verifiably has says so. Cancel leaves the review as it was;
  /// **Review** keeps what is selected and has it checked afresh.
  /// **Change devices**: every device of the user, the ones that are
  /// away too, each to be ticked. One at least: **Done** is off without.
  /// It makes the list one for the ticked devices
  /// ([SendController.changeDraftTargets]); the way back leaves it as it
  /// was.
  Widget _devices(BuildContext context, SendView view) {
    final s = app.strings;
    final rows = [
      for (final row in send.recipients)
        if (row.device.id != app.settings.id) row,
    ];
    final chosen = [
      for (final row in rows)
        if (_chosen.contains(row.device.id) && !row.outdated) row.device,
    ];
    return TidePage(
      title: s.changeDevices,
      onBack: _back,
      body: [
        PrefsCard(
          children: [
            for (final row in rows)
              Semantics(
                container: true,
                checked: row.outdated ? null : _chosen.contains(row.device.id),
                enabled: !row.outdated,
                child: SyncDeviceLine(
                  key: ValueKey('review-device-${row.device.id}'),
                  type: row.type,
                  name: row.device.name,
                  sub: row.outdated
                      ? s.syncNeedsUpdate
                      : presenceOf(app, send, row.device.id),
                  away: !row.online || row.outdated,
                  end: row.outdated
                      ? null
                      : SyncTick(on: _chosen.contains(row.device.id)),
                  semanticLabel: row.device.name,
                  onTap: row.outdated
                      ? null
                      : () => setState(() {
                          if (!_chosen.remove(row.device.id)) {
                            _chosen.add(row.device.id);
                          }
                        }),
                ),
              ),
          ],
        ),
        if (chosen.isEmpty)
          PrefsNote(
            s.syncChooseDevicesHint,
            key: const ValueKey('review-devices-none'),
          ),
      ],
      actions: [
        TideAction(label: s.cancel, onPressed: _back),
        TideAction(
          key: const ValueKey('review-devices-done'),
          label: s.syncDone(chosen.length),
          primary: true,
          onPressed: chosen.isEmpty
              ? null
              : () {
                  unawaited(send.changeDraftTargets(chosen));
                  _back();
                },
        ),
      ],
    );
  }

  Widget _edit(BuildContext context, SendView view) {
    final s = app.strings;
    final p = Palette.of(context);
    final files = view.files;
    final head = folderHead(files);
    final choices = ReviewOrder.choices(files);
    final order = _order = _order.among(files);
    final shown = order.of(files);
    final picked = _picked;
    final bytes = files.fold(
      0,
      (all, file) => all + (picked.contains(file.index) ? file.bytes : 0),
    );
    final asked = [
      for (final device in view.check?.devices ?? const <DeviceCheckView>[])
        if (device.checkedThere) device,
    ];
    final everything = picked.length == files.length;
    return TidePage(
      title: s.editSelection,
      onBack: _back,
      body: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            _basket(view, size: false),
            style: TextStyle(fontSize: 14, height: 1.36, color: p.muted),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 9,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                s.pickedCount(picked.length, s.size(bytes)),
                key: const ValueKey('picked-count'),
                style: TextStyle(
                  fontSize: 15,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: p.ink,
                ),
              ),
            ),
            TxButton(
              key: const ValueKey('select-all'),
              label: everything ? s.clearSelection : s.selectAll,
              kind: AppButtonKind.link,
              onPressed: () => setState(() {
                _picked = everything
                    ? {}
                    : {for (final file in files) file.index};
              }),
            ),
          ],
        ),
        if (choices.isNotEmpty)
          SortRow(
            label: s.sortBy,
            choices: choices,
            order: order,
            wordOf: s.sortChoice,
            saidOf: s.sortedAs,
            said: _said,
            onChoose: _sort,
          ),
      ],
      list: FileList(
        count: shown.length,
        controller: _rows,
        label: s.files(files.length),
        rowBuilder: (context, i) {
          final file = shown[i];
          final there = [
            for (final device in asked)
              if (device.findings[file.index].finding == Finding.match)
                device.name,
          ];
          return FileRow(
            place: i,
            name: file.name,
            folder: folderUnder(file.folder, head),
            detail: [
              s.size(file.bytes),
              if (file.modified case final at?) s.day(at),
            ].join(' · '),
            source: file.source,
            good: there.isEmpty ? null : s.alreadyOnTitle(there.join(', ')),
            checked: picked.contains(file.index),
            checkLabel: s.includeFile(file.path),
            onCheck: (on) => setState(() {
              on ? _picked.add(file.index) : _picked.remove(file.index);
            }),
          );
        },
      ),
      after: [
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            s.willCheckOn(view.targets),
            key: const ValueKey('will-check'),
            style: TextStyle(fontSize: 13.5, height: 1.4, color: p.muted),
          ),
        ),
      ],
      actions: [
        TideAction(label: s.cancel, onPressed: _back),
        TideAction(
          key: const ValueKey('review-picked'),
          label: s.reviewCount(picked.length),
          primary: true,
          onPressed: picked.isEmpty
              ? null
              : () {
                  send.keepOnly(picked.toList()..sort());
                  _back();
                },
        ),
      ],
    );
  }
}

/// The head of the review under its title: who the files are for, with
/// the picture of a device ("To MacBook Pro", "To 2 devices"; pointing
/// at it and a screen reader say every name), then what was chosen
/// ("Trip · 8 files · 1.2 GB") with **Edit files** at its end.
class ReviewHead extends StatelessWidget {
  const ReviewHead({
    super.key,
    required this.to,
    required this.names,
    required this.symbol,
    required this.folder,
    required this.basket,
    required this.edit,
    required this.onEdit,
    this.change,
    this.onChange,
  });

  /// **Change devices**, beside who the files are for: on the review of
  /// what another app handed over, where leaving keeps the files.
  /// Without it there is no such button.
  final String? change;
  final VoidCallback? onChange;

  final String to;
  final List<String> names;
  final Symbol symbol;

  /// What was chosen is a folder: its picture stands before its name.
  final bool folder;
  final String basket;
  final String edit;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final all = names.join(', ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (change case final change?)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 9,
              children: [
                _chip(p, all),
                TxButton(
                  key: const ValueKey('change-devices'),
                  label: change,
                  kind: AppButtonKind.link,
                  onPressed: onChange,
                ),
              ],
            )
          else
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _chip(p, all),
            ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 9,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (folder) ...[
                    ExcludeSemantics(
                      child: SymbolIcon(
                        Symbol.folder,
                        size: 18,
                        color: p.fileInk,
                      ),
                    ),
                    const SizedBox(width: 7),
                  ],
                  Flexible(
                    child: Text(
                      basket,
                      key: const ValueKey('review-basket'),
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.36,
                        fontWeight: FontWeight.w600,
                        color: p.ink,
                      ),
                    ),
                  ),
                ],
              ),
              TxButton(
                key: const ValueKey('edit-files'),
                label: edit,
                kind: AppButtonKind.link,
                onPressed: onEdit,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(Palette p, String all) => Semantics(
    container: true,
    label: names.length > 1 ? '$to: $all' : to,
    child: ExcludeSemantics(
      child: Tooltip(
        message: all,
        excludeFromSemantics: true,
        child: Container(
          key: const ValueKey('to-chip'),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: p.fileCard,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SymbolIcon(symbol, size: 16, color: p.fileInk),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  to,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: p.fileInk,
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

/// The cards of one device. Alone on the page each of its [blocks] is a
/// card of its own, with the choice of copies in the card of the files
/// it is about; with a [head] (one of several devices) they are one
/// panel under the device's name, with lines between.
class ReviewCards extends StatelessWidget {
  const ReviewCards({super.key, required this.blocks, this.head, this.label});

  final List<Widget> blocks;
  final Widget? head;

  /// What a screen reader calls the panel: the device.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final head = this.head;
    Widget lined(List<Widget> rows) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
          row,
        ],
      ],
    );
    final Widget child;
    if (head != null) {
      child = TxCard(
        child: Material(
          type: MaterialType.transparency,
          child: lined([head, ...blocks]),
        ),
      );
    } else {
      // The choice of copies stays in the card of what it is about.
      final cards = <List<Widget>>[];
      for (final block in blocks) {
        if (block is CopiesChoice && cards.isNotEmpty) {
          cards.last.add(block);
        } else {
          cards.add([block]);
        }
      }
      child = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, card) in cards.indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            TxCard(
              child: Material(
                type: MaterialType.transparency,
                child: lined(card),
              ),
            ),
          ],
        ],
      );
    }
    return Semantics(container: true, label: label, child: child);
  }
}

/// The top of a device's panel: its picture and name, and at the right
/// what happens there in a few words ("Send 3 · Skip 5"). Where the two
/// do not fit one line, the second stands under the first.
class PanelHead extends StatelessWidget {
  const PanelHead({
    super.key,
    required this.symbol,
    required this.name,
    required this.summary,
  });

  final Symbol symbol;
  final String name;
  final String summary;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      color: p.fileCard,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 2,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: SymbolIcon(symbol, size: 18, color: p.ink),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Semantics(
                  header: true,
                  child: Text(
                    name,
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.34,
                      color: p.ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (summary.isNotEmpty)
            Text(
              summary,
              style: TextStyle(
                fontSize: 14,
                height: 1.3,
                fontWeight: FontWeight.w600,
                color: p.fileInk,
              ),
            ),
        ],
      ),
    );
  }
}

/// One row of what the check found (`resultline` in the design): a
/// tinted square with a [symbol], a [title], a quiet [detail] under it,
/// perhaps a [value] at the right, and an arrow: the whole row opens
/// the list behind it.
class PlanCard extends StatelessWidget {
  const PlanCard({
    super.key,
    required this.symbol,
    required this.back,
    required this.front,
    required this.title,
    required this.detail,
    required this.onTap,
    this.value,
  });

  final Symbol symbol;
  final Color back;
  final Color front;
  final String title;
  final String detail;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    // The size stands at the right; under the words where the text is
    // large and the room is short.
    final under = MediaQuery.textScalerOf(context).scale(100) > 130;
    final valueStyle = TextStyle(
      fontSize: 14,
      height: 1.4,
      fontWeight: FontWeight.w600,
      color: p.ink,
    );
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 12, 10, 12),
          child: Row(
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: back,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: SymbolIcon(symbol, size: 20, color: front),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.28,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.34,
                        color: p.ink,
                      ),
                    ),
                    Text(
                      detail,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.4,
                        color: p.muted,
                      ),
                    ),
                    if (value case final value? when under)
                      Text(value, style: valueStyle),
                  ],
                ),
              ),
              if (value case final value? when !under) ...[
                const SizedBox(width: 8),
                Text(value, style: valueStyle),
              ],
              const SizedBox(width: 6),
              ExcludeSemantics(
                child: SymbolIcon(
                  Symbol.chevronRight,
                  size: 17,
                  color: p.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The choice of one device: skip what it has, or send it once more as
/// copies. The whole row turns it; a screen reader hears [said], which
/// names the device. Turned on, it shows an [example] of a copy's name.
class CopiesChoice extends StatelessWidget {
  const CopiesChoice({
    super.key,
    required this.on,
    required this.label,
    required this.said,
    required this.onChanged,
    this.example,
  });

  final bool on;
  final String label;
  final String said;
  final String? example;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      container: true,
      checked: on,
      label: said,
      value: example,
      onTap: () => onChanged(!on),
      child: ExcludeSemantics(
        child: InkWell(
          onTap: () => onChanged(!on),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 22),
              child: Row(
                children: [
                  PlanCheckbox(on: on),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                            color: p.ink,
                          ),
                        ),
                        if (example case final example?)
                          Text(
                            example,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.4,
                              color: p.muted,
                            ),
                          ),
                      ],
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

/// A device that is being asked: what is checked now and how far, with
/// a bar. A screen reader is told once, not with every file.
class CheckingBlock extends StatelessWidget {
  const CheckingBlock({super.key, required this.words, required this.fraction});

  final String words;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            words,
            style: TextStyle(
              fontSize: 15,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 10),
          ExcludeSemantics(
            child: TransferBar(fraction: fraction, color: p.accent),
          ),
        ],
      ),
    );
  }
}

/// The amber block of files that could not be checked: which ([title];
/// with [onOpen] a tap lists them), what to do ([help]), and **Check
/// again**.
class UnverifiedBlock extends StatelessWidget {
  const UnverifiedBlock({
    super.key,
    required this.id,
    required this.title,
    required this.help,
    required this.again,
    required this.onAgain,
    this.onOpen,
  });

  final String id;
  final String title;
  final String help;
  final String again;
  final VoidCallback onAgain;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final words = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1, right: 10),
          child: ExcludeSemantics(
            child: SymbolIcon(Symbol.alert, size: 20, color: p.warning),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.28,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.34,
                  color: p.ink,
                ),
              ),
              Text(
                help,
                style: TextStyle(fontSize: 13.5, height: 1.4, color: p.ink),
              ),
            ],
          ),
        ),
        if (onOpen != null)
          ExcludeSemantics(
            child: SymbolIcon(Symbol.chevronRight, size: 17, color: p.muted),
          ),
      ],
    );
    return Semantics(
      liveRegion: true,
      child: Container(
        key: ValueKey('unverified-$id'),
        decoration: BoxDecoration(color: p.warningSoft),
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (onOpen == null)
              words
            else
              Semantics(
                button: true,
                child: InkWell(onTap: onOpen, child: words),
              ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TxButton(
                key: ValueKey('retry-$id'),
                label: again,
                symbol: Symbol.refresh,
                kind: AppButtonKind.link,
                onPressed: onAgain,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A sentence on the review that explains something: quiet, amber when
/// it [warns], green when it says something [good]. [inside] a device's
/// panel it is a block of it; else it stands on the page with room
/// under it. With [live] a screen reader hears it when it comes.
class ReviewNote extends StatelessWidget {
  const ReviewNote(
    this.text, {
    super.key,
    this.warns = false,
    this.good = false,
    this.inside = false,
    this.live = false,
  });

  final String text;
  final bool warns;
  final bool good;
  final bool inside;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final (back, mark) = warns
        ? (p.warningSoft, p.warning)
        : good
        ? (p.goodSoft, p.good)
        : (p.soft, p.muted);
    final note = Container(
      decoration: BoxDecoration(
        color: back,
        borderRadius: inside ? null : BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1, right: 9),
            child: ExcludeSemantics(
              child: SymbolIcon(
                warns
                    ? Symbol.alert
                    : good
                    ? Symbol.shield
                    : Symbol.info,
                size: 17,
                color: mark,
              ),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13.5, height: 1.4, color: p.ink),
            ),
          ),
        ],
      ),
    );
    return Semantics(
      liveRegion: live,
      child: inside
          ? note
          : Padding(padding: EdgeInsets.only(bottom: 12), child: note),
    );
  }
}
