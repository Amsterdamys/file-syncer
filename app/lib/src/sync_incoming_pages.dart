/// The pages of what this device receives by itself: the question
/// **Allow auto-sync?**, the list **Incoming folders** and one folder's
/// details. They show and change what `SyncIncoming` keeps.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:screensync_protocol/protocol.dart';

import 'controller.dart';
import 'design.dart';
import 'device_art.dart';
import 'l10n.dart';
import 'popups.dart';
import 'prefs_parts.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'sync_incoming.dart';
import 'sync_parts.dart';
import 'tide_page.dart';
import 'transfer_parts.dart';

/// Whether this system can show a folder from the app: a computer in its
/// file manager, an iPhone or iPad in Files. An Android phone cannot.
bool _canReveal(BuildContext context, AppController app) =>
    !Device.phoneOf(context) || app.apple != null;

/// Whether another folder can be chosen to save into: everywhere but on
/// an iPhone or iPad, which has one folder.
bool _canChoose(AppController app) => app.apple == null;

/// Opens **Incoming folders**.
Future<void> showIncomingFolders(BuildContext context, AppController app) =>
    showPage<void>(context, builder: (_) => IncomingFoldersPage(app: app));

/// The route of the question about the rule [rule] of [sender]. One that
/// opens by itself ([settle]) lets its buttons wait a moment.
Route<void> allowSyncRoute(
  BuildContext context,
  AppController app, {
  required String sender,
  required String rule,
  bool settle = false,
}) => pageRoute<void>(
  context,
  builder: (_) =>
      AllowSyncPage(app: app, sender: sender, rule: rule, settle: settle),
);

/// Puts a new question (**Allow auto-sync?**) before the user, as a page
/// over whatever [child] and the pages above it show: on a phone and in
/// a computer's window alike. One at a time, the oldest first.
///
/// It never comes over the question about files that were sent by hand:
/// while that one is open, this one waits, and it comes when that one is
/// answered. A question that was left without an answer does not come
/// back by itself; it stays in **Incoming folders**.
class SyncHost extends StatefulWidget {
  const SyncHost({super.key, required this.app, required this.child});

  final AppController app;
  final Widget child;

  @override
  State<SyncHost> createState() => _SyncHostState();
}

class _SyncHostState extends State<SyncHost> {
  SyncIncoming? _incoming;

  /// The questions that are new and were not put before the user yet.
  final _fresh = <(String, String)>[];
  Route<void>? _open;

  @override
  void initState() {
    super.initState();
    widget.app.addListener(_look);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final incoming = AutoSyncScope.maybeOf(context)?.incoming;
    if (identical(incoming, _incoming)) return;
    _unhook();
    _incoming = incoming;
    if (incoming == null) return;
    incoming
      ..onQuestion = _asked
      ..addListener(_look);
  }

  @override
  void didUpdateWidget(SyncHost old) {
    super.didUpdateWidget(old);
    if (old.app != widget.app) {
      old.app.removeListener(_look);
      widget.app.addListener(_look);
    }
  }

  void _unhook() {
    final incoming = _incoming;
    if (incoming == null) return;
    incoming.removeListener(_look);
    if (incoming.onQuestion == _asked) incoming.onQuestion = null;
  }

  @override
  void dispose() {
    widget.app.removeListener(_look);
    _unhook();
    super.dispose();
  }

  void _asked(IncomingQuestion question) {
    final id = (question.sender.id, question.rule);
    if (!_fresh.contains(id)) _fresh.add(id);
    _look();
  }

  /// Shows the next new question when nothing stands in its way. Routes
  /// can't be pushed while the frame is being built: then right after
  /// it.
  void _look() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _look());
      return;
    }
    final incoming = _incoming;
    if (incoming == null || _fresh.isEmpty) return;
    if (_open?.isActive ?? false) return;
    // The question about files sent by hand goes first, alone.
    if (widget.app.asking) return;
    final open = {
      for (final question in incoming.questions)
        (question.sender.id, question.rule),
    };
    _fresh.removeWhere((id) => !open.contains(id));
    if (_fresh.isEmpty) return;
    final (sender, rule) = _fresh.removeAt(0);
    final route = allowSyncRoute(
      context,
      widget.app,
      sender: sender,
      rule: rule,
      settle: true,
    );
    _open = route;
    unawaited(
      Navigator.of(context).push(route).then((_) {
        if (identical(_open, route)) _open = null;
        _look();
      }),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Leaves the page of something that is no longer there (a question that
/// was answered, a folder that was taken off the list), wherever the
/// page lies among the others. The first page of all stays, empty.
mixin _LeavesWhenGone<T extends StatefulWidget> on State<T> {
  ModalRoute<Object?>? _route;
  bool _leaving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  void leave() {
    if (_leaving || !mounted) return;
    _leaving = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final route = _route;
      if (!mounted || route == null || !route.isActive || route.isFirst) {
        return;
      }
      Navigator.of(context).removeRoute(route);
    });
    WidgetsBinding.instance.scheduleFrame();
  }
}

/// **Allow auto-sync?**: who wants to copy which folder here, how much
/// comes first, where it goes and what happens after files arrive; and
/// **Decline** and **Allow**. Leaving it answers nothing: the question
/// stays in **Incoming folders**. A question for the earlier files of a
/// folder that is allowed already is **Include earlier files?**.
class AllowSyncPage extends StatefulWidget {
  const AllowSyncPage({
    super.key,
    required this.app,
    required this.sender,
    required this.rule,
    this.settle = false,
  });

  final AppController app;
  final String sender;
  final String rule;

  /// It opened by itself: its buttons wait a moment before they act.
  final bool settle;

  @override
  State<AllowSyncPage> createState() => _AllowSyncPageState();
}

class _AllowSyncPageState extends State<AllowSyncPage> with _LeavesWhenGone {
  SyncIncoming? _incoming;
  String? _destination;
  var _after = AfterArrival.notify;
  String? _error;

  AppController get app => widget.app;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final incoming = AutoSyncScope.maybeOf(context)?.incoming;
    if (identical(incoming, _incoming)) return;
    _incoming?.removeListener(_changed);
    _incoming = incoming?..addListener(_changed);
  }

  @override
  void dispose() {
    _incoming?.removeListener(_changed);
    super.dispose();
  }

  IncomingQuestion? get _question => _incoming?.questions
      .where((q) => q.sender.id == widget.sender && q.rule == widget.rule)
      .firstOrNull;

  /// Answered here, on another page, or taken back by its sender.
  void _changed() {
    if (!mounted) return;
    if (_question == null) return leave();
    setState(() {});
  }

  String _refusal(IncomingRefusal refusal) => switch (refusal) {
    IncomingRefusal.overlap => app.strings.syncOverlap,
    IncomingRefusal.notFound ||
    IncomingRefusal.unavailable => app.strings.syncIssueUnavailable,
  };

  void _allow(IncomingQuestion question) {
    final refusal = _incoming?.allow(
      widget.sender,
      widget.rule,
      destination: question.wider ? null : _destination,
      after: question.wider ? null : _after,
    );
    if (refusal != null && mounted) {
      setState(() => _error = _refusal(refusal));
    }
  }

  void _decline() => _incoming?.decline(widget.sender, widget.rule);

  Future<void> _choose(IncomingQuestion question) async {
    final picked = await app.shell.chooseFolder(
      _destination ?? question.destination,
      app.strings,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _destination = picked;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final question = _question;
      if (question == null) {
        return Scaffold(backgroundColor: Palette.of(context).paper);
      }
      if (!widget.settle) return _page(context, question, (act) => act);
      return Steady(
        mark: (question.sender.id, question.rule, question.wider),
        builder: (context, late) => _page(context, question, late),
      );
    },
  );

  Widget _page(
    BuildContext context,
    IncomingQuestion question,
    VoidCallback Function(VoidCallback act) late,
  ) {
    final s = app.strings;
    final scope = AutoSyncScope.maybeOf(context);
    final phone = Device.phoneOf(context);
    final wider = question.wider;
    final name = question.sender.name;
    final all = question.scope == SyncScope.all;
    final into = _destination ?? question.destination;
    final choices = afterChoices(
      app,
      phone: phone,
      canOpen: _incoming?.canOpenFolder ?? false,
    );
    return TidePage(
      barAction: SyncInfoButton(app: app, how: SyncHow.receiving),
      title: wider ? s.syncEarlierTitle : s.syncAllowTitle,
      onBack: () => Navigator.of(context).maybePop(),
      onEscape: () => Navigator.of(context).maybePop(),
      body: [
        PrefsNote(
          wider ? s.syncEarlierLead(name) : s.syncAllowLead(name),
          lead: true,
        ),
        PrefsCard(
          children: [
            SyncDeviceLine(
              type: typeOfDevice(app, question.sender.id),
              name: s.syncFolderOn(question.folder, name),
              sub: wider
                  ? s.syncEarlierMeta(question.count, question.bytes)
                  : all
                  ? s.syncAllowMetaAll(question.count, question.bytes)
                  : s.syncAllowMetaNew,
            ),
            SyncLine(
              lead: const SyncIconBox(Symbol.folder),
              title: phone ? s.syncSavedIn : s.syncSaveTo,
              sub: syncPathShown(context, app, into, home: scope?.home ?? ''),
              subLtr: true,
              end: wider || !_canChoose(app)
                  ? null
                  : PrefsLink(
                      key: const ValueKey('allow-change'),
                      label: s.syncChange,
                      onPressed: () => _choose(question),
                    ),
            ),
          ],
        ),
        StatusNote(_error, bad: true),
        if (wider)
          SyncNote(
            title: s.syncNewKeep,
            text: s.syncNewKeepText,
            symbol: Symbol.copy,
          )
        else ...[
          PrefsHeading(s.syncAfterArrive),
          AfterChoice(
            app: app,
            value: _after,
            choices: choices,
            onChanged: (after) => setState(() => _after = after),
          ),
          PrefsNote(s.syncAllowNote),
        ],
      ],
      actions: [
        TideAction(
          key: const ValueKey('allow-no'),
          label: s.decline,
          onPressed: late(_decline),
        ),
        TideAction(
          key: const ValueKey('allow-yes'),
          label: wider ? s.syncAllowOnce : s.syncAllow,
          primary: true,
          symbol: Symbol.check,
          onPressed: late(() => _allow(question)),
        ),
      ],
    );
  }
}

/// How an incoming folder stands, as its mark.
SyncMark incomingMark(IncomingFolder folder, AppController app) {
  final s = app.strings;
  return switch (folder.state) {
    SyncState.allowed when folder.unusable => SyncMark(
      s.syncNeedsAttention,
      SyncTone.warn,
    ),
    SyncState.allowed => SyncMark(s.syncActive, SyncTone.good, Symbol.check),
    SyncState.declined => SyncMark(s.syncDeclinedPill, SyncTone.warn),
    _ => SyncMark(s.syncStoppedPill, SyncTone.warn),
  };
}

/// The line under an incoming folder's name: what is arriving, or how
/// many files were saved.
String incomingLine(IncomingFolder folder, AppController app) {
  final s = app.strings;
  if (folder.receiving case final going?) {
    return s.syncReceivingNow(going.done, going.count);
  }
  return folder.saved > 0 ? s.syncFilesSaved(folder.saved) : s.syncNoFilesYet;
}

/// What a question asks for, under its folder in the list.
String _asksFor(IncomingQuestion question, Strings s) => question.wider
    ? s.syncEarlierTitle
    : question.scope == SyncScope.all
    ? s.syncExistingAndNew
    : s.syncNewOnly;

/// **Incoming folders**: the questions that wait for an answer, and the
/// folders this device was asked to receive, by their sender.
class IncomingFoldersPage extends StatelessWidget {
  const IncomingFoldersPage({super.key, required this.app});

  final AppController app;

  @override
  Widget build(BuildContext context) {
    final scope = AutoSyncScope.maybeOf(context);
    void close() => Navigator.of(context).maybePop();
    return ListenableBuilder(
      listenable: Listenable.merge([app, ?scope?.changes]),
      builder: (context, _) {
        final s = app.strings;
        final p = Palette.of(context);
        final questions = scope?.incoming.questions ?? const [];
        final folders = scope?.incoming.folders ?? const [];
        final senders = <String, List<IncomingFolder>>{};
        for (final folder in folders) {
          senders.putIfAbsent(folder.sender.id, () => []).add(folder);
        }
        return TidePage(
          barAction: SyncInfoButton(app: app, how: SyncHow.receiving),
          barTitle: s.syncHeading,
          title: s.syncIncomingTitle,
          width: kPrefsPageWidth + 2 * kTidePagePad,
          onBack: close,
          onEscape: close,
          actions: const [],
          body: [
            if (questions.isEmpty && folders.isEmpty) ...[
              PrefsNote(s.syncIncomingEmpty, lead: true),
              PrefsNote(s.syncIncomingEmptyText),
            ],
            if (questions.isNotEmpty) ...[
              PrefsHeading(s.syncRequests, first: true),
              PrefsCard(
                children: [
                  for (final question in questions)
                    SyncDeviceLine(
                      key: ValueKey('incoming-ask-${question.rule}'),
                      type: typeOfDevice(app, question.sender.id),
                      name: s.syncFolderOn(
                        question.folder,
                        question.sender.name,
                      ),
                      sub: _asksFor(question, s),
                      semanticLabel:
                          '${s.syncFolderOn(question.folder, question.sender.name)}. '
                          '${_asksFor(question, s)}',
                      end: Text(
                        s.syncReviewRequest,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                          color: p.accent,
                        ),
                      ),
                      onTap: () => Navigator.of(context).push(
                        allowSyncRoute(
                          context,
                          app,
                          sender: question.sender.id,
                          rule: question.rule,
                        ),
                      ),
                    ),
                ],
              ),
            ],
            for (final (i, group) in senders.values.indexed) ...[
              PrefsHeading(
                s.fromDevice(group.first.sender.name),
                first: i == 0 && questions.isEmpty,
              ),
              PrefsCard(
                children: [
                  for (final folder in group)
                    SyncLine(
                      key: ValueKey('incoming-${folder.rule}'),
                      lead: DeviceArt(
                        typeOfDevice(app, folder.sender.id),
                        width: 54,
                      ),
                      leadWidth: 54,
                      title: folder.folder,
                      sub: incomingLine(folder, app),
                      semanticLabel:
                          '${folder.folder}. ${incomingLine(folder, app)}. '
                          '${incomingMark(folder, app).label}',
                      end: SyncPill(incomingMark(folder, app)),
                      onTap: () => showPage<void>(
                        context,
                        builder: (_) => IncomingFolderPage(
                          app: app,
                          sender: folder.sender.id,
                          rule: folder.rule,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

/// One incoming folder: how many files were saved, where they go, what
/// happens after files arrive, and **Stop receiving**. All of it is for
/// this folder alone, and changes nothing for what is sent by hand.
class IncomingFolderPage extends StatefulWidget {
  const IncomingFolderPage({
    super.key,
    required this.app,
    required this.sender,
    required this.rule,
  });

  final AppController app;
  final String sender;
  final String rule;

  @override
  State<IncomingFolderPage> createState() => _IncomingFolderPageState();
}

class _IncomingFolderPageState extends State<IncomingFolderPage>
    with _LeavesWhenGone {
  String? _error;

  AppController get app => widget.app;

  IncomingFolder? _folder(SyncIncoming? incoming) => incoming?.folders
      .where((f) => f.sender.id == widget.sender && f.rule == widget.rule)
      .firstOrNull;

  String _refusal(IncomingRefusal refusal) => switch (refusal) {
    IncomingRefusal.overlap => app.strings.syncOverlap,
    IncomingRefusal.notFound ||
    IncomingRefusal.unavailable => app.strings.syncIssueUnavailable,
  };

  Future<void> _change(SyncIncoming incoming, IncomingFolder folder) async {
    final picked = await app.shell.chooseFolder(
      folder.destination,
      app.strings,
    );
    if (picked == null || !mounted) return;
    final refusal = incoming.changeDestination(
      widget.sender,
      widget.rule,
      picked,
    );
    setState(() => _error = refusal == null ? null : _refusal(refusal));
  }

  /// The folder its files go to now; when that one is gone, the one the
  /// last file that is still there was saved in.
  Future<void> _show(SyncIncoming incoming, IncomingFolder folder) async {
    var where = folder.destination;
    if (folder.saved > 0) {
      final last = incoming
          .savedFiles(widget.sender, widget.rule, limit: 1)
          .firstOrNull;
      if (last != null && !last.path.startsWith(where)) {
        where = last.parent.path;
      }
    }
    await app.shell.showInFinder(where, const []);
  }

  Future<void> _stop(SyncIncoming incoming, IncomingFolder folder) async {
    final yes = await showPage<bool>(
      context,
      builder: (_) => _StopReceivingPage(app: app, folder: folder),
    );
    if (yes ?? false) incoming.stopReceiving(widget.sender, widget.rule);
  }

  @override
  Widget build(BuildContext context) {
    final scope = AutoSyncScope.maybeOf(context);
    void close() => Navigator.of(context).maybePop();
    return ListenableBuilder(
      listenable: Listenable.merge([app, ?scope?.changes]),
      builder: (context, _) {
        final s = app.strings;
        final incoming = scope?.incoming;
        final folder = _folder(incoming);
        if (incoming == null || folder == null) {
          leave();
          return Scaffold(backgroundColor: Palette.of(context).paper);
        }
        return TidePage(
          barAction: SyncInfoButton(app: app, how: SyncHow.receiving),
          barTitle: s.syncIncomingTitle,
          title: s.fromDevice(folder.sender.name),
          width: kPrefsPageWidth + 2 * kTidePagePad,
          onBack: close,
          onEscape: close,
          actions: const [],
          body: switch (folder.state) {
            SyncState.allowed => _allowed(context, scope!, incoming, folder),
            SyncState.declined => [
              _head(folder),
              SyncNote(
                title: s.syncRequestDeclined,
                text: s.syncRequestDeclinedText,
                symbol: Symbol.shield,
              ),
            ],
            SyncState.ended => [
              _head(folder),
              SyncNote(
                title: s.syncEndedBy(folder.sender.name),
                text: s.syncEndedText,
                symbol: Symbol.shield,
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: PrefsLink(
                  key: const ValueKey('incoming-dismiss'),
                  label: s.syncRemoveFromList,
                  onPressed: () => incoming.dismiss(widget.sender, widget.rule),
                ),
              ),
            ],
            _ => [
              _head(folder),
              SyncNote(
                title: s.syncReceivingStopped,
                text: s.syncReceivingStoppedText,
                tone: SyncTone.warn,
                symbol: Symbol.shield,
              ),
            ],
          },
        );
      },
    );
  }

  /// The folder and how many of its files are here, for a folder that
  /// receives nothing (any more).
  Widget _head(IncomingFolder folder) => PrefsCard(
    children: [
      SyncFolderLine(
        name: folder.folder,
        where: incomingLine(folder, app),
        whereLtr: false,
      ),
    ],
  );

  List<Widget> _allowed(
    BuildContext context,
    AutoSyncScope scope,
    SyncIncoming incoming,
    IncomingFolder folder,
  ) {
    final s = app.strings;
    final p = Palette.of(context);
    final phone = Device.phoneOf(context);
    final reveal = _canReveal(context, app);
    final notice = scope.news.latest;
    final mine =
        notice != null &&
        notice.from.id == widget.sender &&
        notice.rule == widget.rule;
    return [
      PrefsCard(
        children: [
          SyncDeviceLine(
            type: typeOfDevice(app, folder.sender.id),
            name: folder.folder,
            sub: incomingLine(folder, app),
            end: reveal
                ? PrefsLink(
                    key: const ValueKey('incoming-show'),
                    label: s.syncShowFiles,
                    onPressed: () => _show(incoming, folder),
                  )
                : null,
          ),
          SyncLine(
            lead: const SyncIconBox(Symbol.folder),
            title: phone ? s.syncSavedIn : s.syncSaveTo,
            sub: syncPathShown(
              context,
              app,
              folder.destination,
              home: scope.home,
            ),
            subLtr: true,
            end: _canChoose(app)
                ? PrefsLink(
                    key: const ValueKey('incoming-change'),
                    label: s.syncChange,
                    onPressed: () => _change(incoming, folder),
                  )
                : null,
          ),
        ],
      ),
      StatusNote(_error, bad: true),
      if (folder.unusable)
        SyncNote(
          title: s.syncCannotSave,
          text: s.syncCannotSaveText,
          tone: SyncTone.warn,
          symbol: Symbol.alert,
        ),
      PrefsHeading(s.syncAfterArrive),
      AfterChoice(
        app: app,
        value: folder.after,
        choices: afterChoices(
          app,
          phone: phone,
          canOpen: incoming.canOpenFolder,
        ),
        onChanged: (after) =>
            incoming.changeAfterArrival(widget.sender, widget.rule, after),
      ),
      if (mine)
        SyncNewsLine(
          app: app,
          notice: notice,
          onClose: scope.news.dismiss,
          onShow: reveal
              ? () {
                  unawaited(
                    app.shell.showInFinder(notice.directory, notice.shown),
                  );
                  scope.news.dismiss();
                }
              : null,
        ),
      const SizedBox(height: 22),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 14,
        runSpacing: 8,
        children: [
          Text(
            s.syncOnlyThisFolder,
            style: TextStyle(fontSize: 14, height: 1.4, color: p.muted),
          ),
          TxButton(
            key: const ValueKey('incoming-stop'),
            label: s.stopReceiving,
            kind: AppButtonKind.stop,
            onPressed: () => _stop(incoming, folder),
          ),
        ],
      ),
    ];
  }
}

/// **Stop receiving?**: which folder, that what was saved stays, and
/// what brings it back. `true` on **Stop receiving**.
class _StopReceivingPage extends StatelessWidget {
  const _StopReceivingPage({required this.app, required this.folder});

  final AppController app;
  final IncomingFolder folder;

  @override
  Widget build(BuildContext context) {
    final s = app.strings;
    void answer(bool yes) => Navigator.of(context).pop(yes);
    return TidePage(
      title: s.stopReceivingTitle,
      onBack: () => answer(false),
      onEscape: () => answer(false),
      body: [
        PrefsCard(
          children: [
            SyncFolderLine(
              name: folder.folder,
              where: s.fromDevice(folder.sender.name),
              whereLtr: false,
            ),
          ],
        ),
        SyncNote(
          title: s.syncStopReceivingHead,
          text: s.syncStopReceivingText(app.settings.name),
          tone: SyncTone.warn,
          symbol: Symbol.shield,
        ),
      ],
      actions: [
        TideAction(
          key: const ValueKey('incoming-stop-cancel'),
          label: s.cancel,
          onPressed: () => answer(false),
        ),
        TideAction(
          key: const ValueKey('incoming-stop-confirm'),
          label: s.stopReceiving,
          primary: true,
          // Deeper on a dark screen, where the danger colour is a pale
          // one for words and white on it cannot be read.
          back: dangerFillOf(context),
          front: Colors.white,
          onPressed: () => answer(true),
        ),
      ],
    );
  }
}
