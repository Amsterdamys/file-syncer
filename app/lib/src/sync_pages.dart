/// The pages of the folders this device copies from: the list, the
/// editor (folder, what to copy, the devices), the review before a rule
/// starts, and one folder's details with everything that can be done to
/// it. They show and change what `SyncManager` keeps; nothing here sends
/// anything by hand.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:screensync_protocol/protocol.dart';

import 'circle_screens.dart';
import 'controller.dart';
import 'design.dart';
import 'known_devices.dart';
import 'l10n.dart';
import 'once.dart';
import 'parts.dart';
import 'prefs_parts.dart';
import 'send_controller.dart';
import 'sheets.dart';
import 'symbols.dart';
import 'sync_manager.dart';
import 'sync_parts.dart';
import 'tide_page.dart';
import 'transfer_parts.dart';

const double _width = kPrefsPageWidth + 2 * kTidePagePad;

/// Why a folder cannot be a source, in words.
String syncIssueText(Strings s, SyncFolderIssue issue, {String name = ''}) =>
    switch (issue) {
      SyncFolderIssue.unreadable => s.syncFolderUnreadable,
      SyncFolderIssue.overlapsReceiving => s.syncIssueReceiving,
      SyncFolderIssue.overlapsIncoming => s.syncIssueIncoming,
      SyncFolderIssue.overlapsRule ||
      SyncFolderIssue.alreadySetUp => s.syncIssueRule,
      SyncFolderIssue.anotherFolder => s.syncIssueAnother(name),
      SyncFolderIssue.notHere ||
      SyncFolderIssue.unavailable => s.syncIssueUnavailable,
    };

/// The row of the list of devices that is the device [id], if it is
/// listed.
DeviceChoice? _rowOf(SendController send, String id) =>
    send.recipients.where((row) => row.device.id == id).firstOrNull;

DeviceType _typeOf(AppController app, SendController send, String id) {
  final type = _rowOf(send, id)?.type ?? DeviceType.unknown;
  return type == DeviceType.unknown ? typeOfDevice(app, id) : type;
}

/// "Online", or "Offline · 12 min ago".
String presenceOf(AppController app, SendController send, String id) {
  final s = app.strings;
  final row = _rowOf(send, id);
  if (row?.online ?? false) return s.online;
  final seen = row?.lastSeen ?? app.knownDevices[id]?.lastSeen;
  final ago = seenAgo(app.now(), seen);
  return ago == null
      ? s.offline
      : '${s.offline} · ${s.seenLong(ago, now: app.now())}';
}

/// Whether the device of [row] is known not to take auto-sync folders:
/// it has version 1, or it is there and did not say that it can.
bool _needsUpdate(SendController send, DeviceChoice row) {
  if (row.outdated) return true;
  if (!row.found) return false;
  final found = send.devices
      .where((device) => device.peer.id == row.device.id)
      .firstOrNull;
  return found != null && !found.syncs;
}

/// Opens **Auto-sync folders** from the settings: the editor the first
/// time, the list once there is a folder (or something to say about the
/// folders).
Future<void> openAutoSync(
  BuildContext context,
  AppController app,
  SendController send,
) {
  final manager = AutoSyncScope.read(context)?.manager;
  final first =
      manager != null &&
      manager.rules.isEmpty &&
      !manager.lostRules &&
      !manager.suspended;
  if (first) return setUpFolder(context, app, send);
  return showPage<void>(
    context,
    builder: (_) => SyncListPage(app: app, send: send),
  );
}

/// Opens the editor of a new rule, for the folder at [initialPath] when
/// one is given, with [suggested] devices ticked; and, once a rule was
/// started (or the folder turned out to have one), that rule's page.
/// Leaving the editor makes nothing and sends nothing.
Future<void> setUpFolder(
  BuildContext context,
  AppController app,
  SendController send, {
  String? initialPath,
  List<SyncTarget> suggested = const [],
}) async {
  final navigator = Navigator.of(context);
  final rule = await navigator.push(
    pageRoute<String>(
      context,
      builder: (_) => SyncEditorPage(
        app: app,
        send: send,
        initialPath: initialPath,
        suggested: suggested,
      ),
    ),
  );
  if (rule == null || !navigator.mounted) return;
  await navigator.push(
    pageRoute<void>(
      navigator.context,
      builder: (_) => SyncRulePage(app: app, send: send, rule: rule),
    ),
  );
}

// ------------------------------------------------------------------- list

/// **Auto-sync folders**: the folders this device copies from, each with
/// its devices and how it stands, and **Add folder**.
class SyncListPage extends StatefulWidget {
  const SyncListPage({super.key, required this.app, required this.send});

  final AppController app;
  final SendController send;

  @override
  State<SyncListPage> createState() => _SyncListPageState();
}

class _SyncListPageState extends State<SyncListPage> with SyncWatching {
  /// The signs of the three steps ([Strings.syncSteps]).
  static const _stepSigns = [Symbol.folder, Symbol.laptop, Symbol.refresh];

  @override
  SyncManager get watched => AutoSyncScope.read(context)!.manager;

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final scope = AutoSyncScope.maybeOf(context)!;
    final manager = scope.manager;
    void close() => Navigator.of(context).maybePop();
    return ListenableBuilder(
      listenable: Listenable.merge([app, scope.changes]),
      builder: (context, _) {
        final s = app.strings;
        final rules = manager.rules;
        final usable = manager.available && !manager.suspended;
        return TidePage(
          barAction: SyncInfoButton(app: app, how: SyncHow.sending),
          barTitle: s.syncHeading,
          title: s.syncTitle,
          width: _width,
          onBack: close,
          onEscape: close,
          body: [
            if (manager.lostRules) ...[
              SyncNote(
                title: s.syncLostTitle,
                text: s.syncLostText,
                tone: SyncTone.warn,
                symbol: Symbol.alert,
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: PrefsLink(
                  key: const ValueKey('sync-lost-ok'),
                  label: s.syncGotIt,
                  onPressed: manager.acknowledgeLoss,
                ),
              ),
            ],
            if (manager.suspended) ...[
              SyncNote(
                title: s.syncSuspendedTitle,
                text: s.syncSuspendedText,
                tone: SyncTone.warn,
                symbol: Symbol.alert,
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: PrefsLink(
                  key: const ValueKey('sync-recover'),
                  label: s.syncTryAgain,
                  symbol: Symbol.refresh,
                  onPressed: manager.recover,
                ),
              ),
            ],
            if (rules.isEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: PrefsNote(s.syncRowHint, lead: true),
              ),
              PrefsCard(
                key: const ValueKey('sync-steps'),
                children: [
                  for (final (i, (title, sub)) in s.syncSteps.indexed)
                    SyncLine(
                      // What goes on by itself turns once.
                      lead: _stepSigns[i] == Symbol.refresh
                          ? Once(
                              key: const ValueKey('sync-turns'),
                              duration: const Duration(milliseconds: 800),
                              builder: (context, t) => SyncIconBox(
                                _stepSigns[i],
                                turned: Curves.easeInOutCubic.transform(t),
                              ),
                            )
                          : SyncIconBox(_stepSigns[i]),
                      title: title,
                      sub: sub,
                    ),
                ],
              ),
            ] else ...[
              PrefsHeading(
                s.fromDevice(app.settings.name),
                first: !manager.lostRules && !manager.suspended,
              ),
              PrefsCard(
                children: [
                  for (final rule in rules)
                    SyncLine(
                      key: ValueKey('sync-rule-${rule.id}'),
                      lead: const SyncFolderArt(),
                      leadWidth: 46,
                      title: rule.name,
                      sub: [for (final device in rule.destinations) device.name]
                          .join(', '),
                      end: SyncPill(ruleMark(rule, s)),
                      semanticLabel: '${rule.name}. ${ruleMark(rule, s).label}',
                      onTap: () => showPage<void>(
                        context,
                        builder: (_) => SyncRulePage(
                          app: app,
                          send: widget.send,
                          rule: rule.id,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
          actions: [
            TideAction(
              key: const ValueKey('sync-add'),
              label: rules.isEmpty ? s.syncSetUpFolder : s.syncAddFolder,
              primary: true,
              symbol: Symbol.plus,
              onPressed: usable
                  ? () => setUpFolder(context, app, widget.send)
                  : null,
            ),
          ],
        );
      },
    );
  }
}

// ----------------------------------------------------------------- editor

/// The editor of a new rule: **Folder**, **What to copy** (two choices,
/// with what the folder holds now) and **Copy to**; then **Review
/// auto-sync**, which is off until the folder can be read and a device
/// is chosen. Another folder starts over: new files only, no devices, a
/// fresh count. It leaves with the id of the rule that was started, or
/// of the rule the chosen folder has already; with nothing when it was
/// just left.
class SyncEditorPage extends StatefulWidget {
  const SyncEditorPage({
    super.key,
    required this.app,
    required this.send,
    this.initialPath,
    this.suggested = const [],
  });

  final AppController app;
  final SendController send;
  final String? initialPath;

  /// The devices that are ticked to begin with: those of the list this
  /// was opened from. From the settings, nobody.
  final List<SyncTarget> suggested;

  @override
  State<SyncEditorPage> createState() => _SyncEditorPageState();
}

class _SyncEditorPageState extends State<SyncEditorPage> {
  String? _path;
  SyncFolderIssue? _issue;
  SyncCount? _count;
  var _scope = SyncScope.fresh;
  var _targets = <SyncTarget>[];

  AppController get app => widget.app;
  SyncManager get _manager => AutoSyncScope.read(context)!.manager;

  @override
  void initState() {
    super.initState();
    _targets = [...widget.suggested];
    final path = widget.initialPath;
    if (path != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _take(path, first: true);
      });
    }
  }

  Future<void> _pick() async {
    final picked = await app.shell.chooseFolderToSync(app.strings);
    // A chooser that was closed changes nothing.
    if (picked == null || !mounted || picked == _path) return;
    _take(picked, first: _path == null);
  }

  /// Makes [path] the folder: a folder that has a rule opens that rule;
  /// any other starts the draft over and is counted.
  void _take(String path, {required bool first}) {
    final manager = _manager;
    final issue = manager.canUse(path);
    if (issue == SyncFolderIssue.alreadySetUp) {
      Navigator.of(context).pop(manager.ruleFor(path));
      return;
    }
    setState(() {
      _path = path;
      _issue = issue;
      _count = null;
      _scope = SyncScope.fresh;
      if (!first) _targets = [];
    });
    if (issue != null) return;
    unawaited(
      manager.measure(path).then((count) {
        if (mounted && _path == path) setState(() => _count = count);
      }),
    );
  }

  bool get _ready {
    final count = _count;
    return _path != null &&
        _issue == null &&
        count != null &&
        count.readable &&
        _targets.isNotEmpty;
  }

  /// What **Review** still waits for, or `null` when it is on or the
  /// page says it already (it counts, or the folder cannot be used).
  String? _missing(Strings s) => _path == null
      ? s.syncNeedsFolder
      : _targets.isEmpty && _issue == null && (_count?.readable ?? false)
      ? s.syncNeedsDevice
      : null;

  Future<void> _devices() async {
    final chosen = await showPage<List<SyncTarget>>(
      context,
      builder: (_) =>
          SyncDevicesPage(app: app, send: widget.send, selected: _targets),
    );
    // Left without Done: what was chosen before stays.
    if (chosen != null && mounted) setState(() => _targets = chosen);
  }

  Future<void> _review() async {
    final path = _path;
    final count = _count;
    if (path == null || count == null || !_ready) return;
    final rule = await showPage<String>(
      context,
      builder: (_) => _ReviewPage(
        app: app,
        send: widget.send,
        path: path,
        scope: _scope,
        targets: _targets,
        count: count,
      ),
    );
    if (rule != null && mounted) Navigator.of(context).pop(rule);
  }

  @override
  Widget build(BuildContext context) {
    final scope = AutoSyncScope.maybeOf(context)!;
    void close() => Navigator.of(context).maybePop();
    return ListenableBuilder(
      listenable: Listenable.merge([app, widget.send]),
      builder: (context, _) {
        final s = app.strings;
        final missing = _missing(s);
        final path = _path;
        final count = _count;
        final counted =
            path != null && _issue == null && count != null && count.readable;
        final counting = path != null && _issue == null && count == null;
        final String hintNew;
        final String hintAll;
        if (counting) {
          hintNew = hintAll = s.syncCounting;
        } else if (counted) {
          hintNew = s.syncNewOnlyHint(count.count);
          hintAll = s.syncExistingHint(count.count, count.bytes);
        } else {
          hintNew = s.syncNewOnlyReview;
          hintAll = s.syncExistingDetail;
        }
        return TidePage(
          barAction: SyncInfoButton(app: app, how: SyncHow.sending),
          barTitle: s.syncHeading,
          title: s.syncNewTitle,
          width: _width,
          onBack: close,
          onEscape: close,
          body: [
            PrefsHeading(s.syncFolderHeading, first: true),
            if (path == null)
              SyncOpenRow(
                key: const ValueKey('sync-folder'),
                symbol: Symbol.folder,
                title: s.syncChooseFolder,
                sub: s.syncChooseFolderHint,
                onTap: _pick,
              )
            else
              PrefsCard(
                children: [
                  SyncFolderLine(
                    name: lastPart(path),
                    where: syncPathShown(context, app, path, home: scope.home),
                    end: PrefsLink(
                      key: const ValueKey('sync-folder'),
                      label: s.syncChange,
                      onPressed: _pick,
                    ),
                  ),
                ],
              ),
            if (_issue case final issue?)
              NoticeBox(
                syncIssueText(s, issue),
                key: const ValueKey('sync-issue'),
                warning: true,
              )
            else if (count != null && !count.readable)
              // Nothing is known of it: never "empty".
              NoticeBox(
                s.syncFolderUnreadable,
                key: const ValueKey('sync-unreadable'),
                warning: true,
              ),
            PrefsHeading(s.syncWhatToCopy),
            Semantics(
              container: true,
              label: s.syncWhatToCopy,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                spacing: 10,
                children: [
                  SyncRadioCard(
                    key: const ValueKey('sync-scope-new'),
                    selected: _scope == SyncScope.fresh,
                    title: s.syncNewOnly,
                    hint: hintNew,
                    onTap: () => setState(() => _scope = SyncScope.fresh),
                  ),
                  SyncRadioCard(
                    key: const ValueKey('sync-scope-all'),
                    selected: _scope == SyncScope.all,
                    title: s.syncExistingAndNew,
                    hint: hintAll,
                    onTap: () => setState(() => _scope = SyncScope.all),
                  ),
                ],
              ),
            ),
            if (counted && !count.complete)
              NoticeBox(
                s.syncScanIncomplete,
                key: const ValueKey('sync-incomplete'),
                warning: true,
              ),
            PrefsHeading(s.syncCopyTo),
            SyncOpenRow(
              key: const ValueKey('sync-devices'),
              symbol: Symbol.laptop,
              title: _targets.isEmpty
                  ? s.syncChooseDevices
                  : [for (final target in _targets) target.name].join(', '),
              sub: _targets.isEmpty
                  ? s.syncChooseDevicesHint
                  : s.syncChangeDevices,
              onTap: _devices,
            ),
            PrefsNote(s.syncEditorNote),
          ],
          footNote: missing == null
              ? null
              : Semantics(
                  liveRegion: true,
                  child: Text(
                    missing,
                    key: const ValueKey('sync-missing'),
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.36,
                      color: Palette.of(context).muted,
                    ),
                  ),
                ),
          actions: [
            TideAction(
              key: const ValueKey('sync-review'),
              label: s.syncReview,
              primary: true,
              onPressed: _ready ? _review : null,
            ),
          ],
        );
      },
    );
  }
}

/// **Copy to**: the devices of the circle, those that are away among
/// them, each to be ticked; one that does not know auto-sync needs an
/// update and cannot be ticked. **Done** leaves with the choice; leaving
/// any other way leaves with nothing.
class SyncDevicesPage extends StatefulWidget {
  const SyncDevicesPage({
    super.key,
    required this.app,
    required this.send,
    this.selected = const [],
    this.exclude = const {},
  });

  final AppController app;
  final SendController send;
  final List<SyncTarget> selected;

  /// The devices that are not offered: those a rule has already.
  final Set<String> exclude;

  @override
  State<SyncDevicesPage> createState() => _SyncDevicesPageState();
}

class _SyncDevicesPageState extends State<SyncDevicesPage> {
  late final _chosen = <String, SyncTarget>{
    for (final target in widget.selected) target.id: target,
  };

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final send = widget.send;
    void close() => Navigator.of(context).maybePop();
    return ListenableBuilder(
      listenable: Listenable.merge([app, send]),
      builder: (context, _) {
        final s = app.strings;
        final rows = [
          for (final row in send.recipients)
            if (!widget.exclude.contains(row.device.id) &&
                row.device.id != app.settings.id)
              row,
        ];
        return TidePage(
          barTitle: s.syncHeading,
          title: s.syncCopyTo,
          width: _width,
          onBack: close,
          onEscape: close,
          body: [
            if (rows.isEmpty)
              PrefsNote(s.syncNoDevices, lead: true)
            else
              PrefsCard(
                children: [for (final row in rows) _row(context, row, s)],
              ),
            if (rows.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: PrefsNote(s.syncDevicesNote),
              ),
          ],
          actions: [
            TideAction(
              key: const ValueKey('sync-devices-done'),
              label: s.syncDone(_chosen.length),
              primary: true,
              onPressed: () => Navigator.of(context).pop([..._chosen.values]),
            ),
          ],
        );
      },
    );
  }

  Widget _row(BuildContext context, DeviceChoice row, Strings s) {
    final id = row.device.id;
    final old = _needsUpdate(widget.send, row);
    final on = _chosen.containsKey(id);
    final sub = old
        ? s.syncNeedsUpdate
        : presenceOf(widget.app, widget.send, id);
    return Semantics(
      container: true,
      checked: old ? null : on,
      enabled: !old,
      child: SyncDeviceLine(
        key: ValueKey('sync-device-$id'),
        type: row.type,
        name: row.device.name,
        sub: sub,
        away: !row.online || old,
        end: old ? null : SyncTick(on: on),
        semanticLabel: '${row.device.name}. $sub',
        onTap: old
            ? null
            : () => setState(() {
                if (on) {
                  _chosen.remove(id);
                } else {
                  _chosen[id] = SyncTarget(id, row.device.name);
                }
              }),
      ),
    );
  }
}

/// **Review auto-sync**: the folder, every device (and who is asked
/// when it is back), what comes first, and that copies go one way.
/// **Start auto-sync** makes the rule and leaves with its id; **Cancel**
/// leaves with nothing.
class _ReviewPage extends StatefulWidget {
  const _ReviewPage({
    required this.app,
    required this.send,
    required this.path,
    required this.scope,
    required this.targets,
    required this.count,
  });

  final AppController app;
  final SendController send;
  final String path;
  final SyncScope scope;
  final List<SyncTarget> targets;
  final SyncCount count;

  @override
  State<_ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<_ReviewPage> {
  late SyncCount _count = widget.count;
  String? _error;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    // The folder may have changed since it was counted: what the review
    // says is counted now.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final manager = AutoSyncScope.read(context)!.manager;
      final count = await manager.measure(widget.path);
      if (mounted && count.readable) setState(() => _count = count);
    });
  }

  Future<void> _start() async {
    if (_starting) return;
    final manager = AutoSyncScope.read(context)!.manager;
    setState(() => _starting = true);
    final made = await manager.createRule(
      path: widget.path,
      scope: widget.scope,
      destinations: widget.targets,
    );
    if (!mounted) return;
    final rule = made.rule;
    if (rule != null) return Navigator.of(context).pop(rule);
    setState(() {
      _starting = false;
      _error = syncIssueText(
        widget.app.strings,
        made.issue ?? SyncFolderIssue.unavailable,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final send = widget.send;
    final scope = AutoSyncScope.maybeOf(context)!;
    void cancel() => Navigator.of(context).pop();
    return ListenableBuilder(
      listenable: Listenable.merge([app, send]),
      builder: (context, _) {
        final s = app.strings;
        final p = Palette.of(context);
        final all = widget.scope == SyncScope.all;
        return TidePage(
          barTitle: s.syncHeading,
          title: s.syncReview,
          width: _width,
          onBack: cancel,
          onEscape: cancel,
          body: [
            PrefsCard(
              children: [
                SyncFolderLine(
                  name: lastPart(widget.path),
                  where: syncPathShown(
                    context,
                    app,
                    widget.path,
                    home: scope.home,
                  ),
                ),
              ],
            ),
            PrefsHeading(s.syncCopyTo),
            PrefsCard(
              children: [
                for (final target in widget.targets)
                  () {
                    final online = _rowOf(send, target.id)?.online ?? false;
                    return SyncDeviceLine(
                      type: _typeOf(app, send, target.id),
                      name: target.name,
                      sub: presenceOf(app, send, target.id),
                      away: !online,
                      end: online
                          ? null
                          : Text(
                              s.syncWhenOnline,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                height: 1.3,
                                color: p.accent,
                              ),
                            ),
                    );
                  }(),
              ],
            ),
            SyncNote(
              title: all ? s.syncExistingAndNew : s.syncNewOnly,
              text: all
                  ? s.syncExistingReview(_count.count, _count.bytes)
                  : s.syncNewOnlyReview,
              symbol: Symbol.copy,
            ),
            if (all && !_count.complete)
              NoticeBox(s.syncScanIncomplete, warning: true),
            StatusNote(_error, bad: true),
            PrefsNote(s.syncReviewNote),
          ],
          actions: [
            TideAction(
              key: const ValueKey('sync-cancel'),
              label: s.cancel,
              onPressed: cancel,
            ),
            TideAction(
              key: const ValueKey('sync-start'),
              label: s.syncStart,
              primary: true,
              onPressed: _starting ? null : _start,
            ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------- details

/// One folder that is copied by itself: how it stands, when it was last
/// looked into, what is copied, each device with its own state, and
/// what the user can do: **Check now**, **Include existing files**, add
/// or take out a device, **Ask again**, **Choose folder again**,
/// **Pause** or **Resume**, and **Stop**.
class SyncRulePage extends StatefulWidget {
  const SyncRulePage({
    super.key,
    required this.app,
    required this.send,
    required this.rule,
  });

  final AppController app;
  final SendController send;
  final String rule;

  @override
  State<SyncRulePage> createState() => _SyncRulePageState();
}

class _SyncRulePageState extends State<SyncRulePage> with SyncWatching {
  /// The earlier files that could still be included, for each device.
  Map<String, SyncCount> _existing = const {};
  bool _stopped = false;
  String? _error;

  AppController get app => widget.app;
  SendController get send => widget.send;

  @override
  SyncManager get watched => AutoSyncScope.read(context)!.manager;

  @override
  void initState() {
    super.initState();
    unawaited(_countExisting());
  }

  SyncRuleView? get _rule =>
      watched.rules.where((rule) => rule.id == widget.rule).firstOrNull;

  Future<void> _countExisting() async {
    final rule = _rule;
    if (rule == null || rule.scope != SyncScope.fresh) {
      if (mounted && _existing.isNotEmpty) setState(() => _existing = const {});
      return;
    }
    final counts = await watched.existingFor(widget.rule);
    if (mounted) setState(() => _existing = counts);
  }

  SyncCount? get _most => _existing.values.fold<SyncCount?>(
    null,
    (most, count) => most == null || count.count > most.count ? count : most,
  );

  Future<void> _include(SyncRuleView rule) async {
    final yes = await showPage<bool>(
      context,
      builder: (_) =>
          _IncludePage(app: app, send: send, rule: rule, counts: _existing),
    );
    if (!(yes ?? false) || !mounted) return;
    await watched.includeExisting(rule.id);
    await _countExisting();
  }

  Future<void> _stop(SyncRuleView rule) async {
    final yes = await showPage<bool>(
      context,
      builder: (_) => _StopPage(app: app, rule: rule),
    );
    if (!(yes ?? false) || !mounted) return;
    setState(() => _stopped = true);
    // Each device is told when it can be; the page does not wait for it.
    unawaited(watched.stopRule(rule.id));
  }

  Future<void> _chooseAgain(SyncRuleView rule) async {
    final picked = await app.shell.chooseFolderToSync(app.strings);
    if (picked == null || !mounted) return;
    final issue = await watched.folderChosenAgain(rule.id, picked);
    if (!mounted) return;
    setState(
      () => _error = issue == null
          ? null
          : syncIssueText(app.strings, issue, name: rule.name),
    );
  }

  Future<void> _addDevice(SyncRuleView rule) async {
    final chosen = await showPage<List<SyncTarget>>(
      context,
      builder: (_) => SyncDevicesPage(
        app: app,
        send: send,
        exclude: {for (final device in rule.destinations) device.device},
      ),
    );
    if (chosen == null || !mounted) return;
    for (final target in chosen) {
      await watched.addDestination(rule.id, target);
    }
    await _countExisting();
  }

  @override
  Widget build(BuildContext context) {
    final scope = AutoSyncScope.maybeOf(context)!;
    void close() => Navigator.of(context).maybePop();
    return ListenableBuilder(
      listenable: Listenable.merge([app, send, scope.changes]),
      builder: (context, _) {
        final s = app.strings;
        final rule = _rule;
        if (_stopped || rule == null) {
          return TidePage(
            barAction: SyncInfoButton(app: app, how: SyncHow.sending),
            barTitle: s.syncHeading,
            title: s.syncTitle,
            width: _width,
            onBack: close,
            onEscape: close,
            body: [
              SyncNote(
                title: s.syncStoppedTitle,
                text: s.syncStoppedText,
                tone: SyncTone.good,
                symbol: Symbol.checkCircle,
              ),
            ],
            actions: [
              TideAction(
                key: const ValueKey('sync-set-up'),
                label: s.syncSetUpFolder,
                primary: true,
                symbol: Symbol.plus,
                onPressed: () => setUpFolder(context, app, send),
              ),
            ],
          );
        }
        final lost = rule.folderLost;
        return TidePage(
          barAction: SyncInfoButton(app: app, how: SyncHow.sending),
          barTitle: s.syncHeading,
          title: rule.name,
          width: _width,
          onBack: close,
          onEscape: close,
          // Pause is the wider of the two, as the design draws them.
          lead: 1.5,
          body: _body(context, scope, rule, lost: lost),
          actions: [
            if (lost)
              ...[]
            else if (rule.paused)
              TideAction(
                key: const ValueKey('sync-resume'),
                label: s.syncResume,
                primary: true,
                symbol: Symbol.play,
                onPressed: () => unawaited(watched.resume(rule.id)),
              )
            else
              TideAction(
                key: const ValueKey('sync-pause'),
                label: s.syncPause,
                symbol: Symbol.pause,
                onPressed: () => watched.pause(rule.id),
              ),
            TideAction(
              key: const ValueKey('sync-stop'),
              // As the question it opens names it: "Stop sync".
              label: s.syncStopAction,
              stops: true,
              symbol: Symbol.stop,
              onPressed: () => _stop(rule),
            ),
          ],
        );
      },
    );
  }

  List<Widget> _body(
    BuildContext context,
    AutoSyncScope scope,
    SyncRuleView rule, {
    required bool lost,
  }) {
    final s = app.strings;
    final p = Palette.of(context);
    final most = _most;
    final checked = rule.lastCheck;
    return [
      PrefsCard(
        children: [
          // Its name is the heading of the page.
          SyncLine(
            lead: const SyncFolderArt(),
            leadWidth: 46,
            title: syncPathShown(context, app, rule.path, home: scope.home),
            end: SyncPill(ruleMark(rule, s)),
          ),
          if (rule.state == SyncRuleState.watching ||
              rule.state == SyncRuleState.sourceEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  Text(
                    checked == null
                        ? s.syncNotChecked
                        : s.syncLastChecked(agoWords(app, checked)),
                    style: TextStyle(fontSize: 14, height: 1.4, color: p.muted),
                  ),
                  PrefsLink(
                    key: const ValueKey('sync-check'),
                    label: s.syncCheckNow,
                    onPressed: () => unawaited(watched.checkNow(rule.id)),
                  ),
                ],
              ),
            ),
        ],
      ),
      if (rule.scanIncomplete) NoticeBox(s.syncScanIncomplete, warning: true),
      PrefsHeading(s.syncWhatToCopy),
      PrefsCard(
        children: [
          SyncLine(
            lead: const SyncIconBox(Symbol.copy),
            title: rule.scope == SyncScope.all
                ? s.syncExistingAndNew
                : s.syncNewOnly,
            sub: rule.scope == SyncScope.all
                ? s.syncExistingDetail
                : s.syncNewOnlyDetail,
          ),
          if (most != null && rule.scope == SyncScope.fresh && !lost)
            SyncOpenRow(
              key: const ValueKey('sync-include'),
              inCard: true,
              title: s.syncIncludeExisting,
              sub: s.syncIncludeMeta(most.count, most.bytes),
              onTap: () => _include(rule),
            ),
        ],
      ),
      PrefsHeading(s.syncCopyTo),
      PrefsCard(
        children: [
          for (final device in rule.destinations)
            SyncDeviceLine(
              key: ValueKey('sync-dest-${device.device}'),
              type: _typeOf(app, send, device.device),
              name: device.name,
              sub: destLine(device, s),
              away: !device.reachable,
              end: SyncPill(destMark(device, s)),
              under: device.progress == null
                  ? null
                  : TransferBar(
                      fraction: device.progress!.bytes <= 0
                          ? 0
                          : device.progress!.sent / device.progress!.bytes,
                      color: p.accent,
                    ),
              semanticLabel:
                  '${device.name}. ${destMark(device, s).label}. '
                  '${destLine(device, s)}',
              onTap: () => showPage<void>(
                context,
                builder: (_) => _DevicePage(
                  app: app,
                  send: send,
                  rule: rule.id,
                  device: device.device,
                ),
              ),
            ),
        ],
      ),
      if (!lost)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: PrefsLink(
            key: const ValueKey('sync-add-device'),
            label: s.syncAddDevice,
            symbol: Symbol.plus,
            onPressed: () => _addDevice(rule),
          ),
        ),
      ..._notice(context, rule, lost: lost),
      StatusNote(_error, bad: true),
      // A phone that is not kept running off the screen copies only
      // while the app is open.
      if (!lost && Device.phoneOf(context) && !app.settings.background)
        SyncNote(
          title: s.syncCatchUp,
          text: s.syncCatchUpText,
          symbol: Symbol.clock,
        ),
    ];
  }

  /// The one thing most worth saying of the rule now, with the way out
  /// where there is one.
  List<Widget> _notice(
    BuildContext context,
    SyncRuleView rule, {
    required bool lost,
  }) {
    final s = app.strings;
    if (rule.state == SyncRuleState.sourceEmpty) {
      return [
        SyncNote(
          title: s.syncFolderEmpty,
          text: s.syncFolderEmptyText,
          tone: SyncTone.warn,
          symbol: Symbol.folder,
        ),
        const SizedBox(height: 12),
        TxButton(
          key: const ValueKey('sync-folder-empty'),
          label: s.syncFolderIsEmpty,
          symbol: Symbol.check,
          onPressed: () => unawaited(watched.folderIsEmpty(rule.id)),
        ),
      ];
    }
    if (lost) {
      return [
        SyncNote(
          title: rule.state == SyncRuleState.sourceGone
              ? s.syncFolderGone
              : s.syncAccessLost,
          text: s.syncAccessText,
          tone: SyncTone.warn,
          symbol: Symbol.folder,
        ),
        const SizedBox(height: 12),
        TxButton(
          key: const ValueKey('sync-choose-again'),
          label: s.syncChooseAgain,
          symbol: Symbol.folder,
          onPressed: () => _chooseAgain(rule),
        ),
      ];
    }
    if (rule.paused) {
      return [
        SyncNote(
          title: s.syncPausedTitle,
          text: s.syncPausedText(rule.name),
          tone: SyncTone.warn,
          symbol: Symbol.pause,
        ),
      ];
    }
    SyncDestinationView? first(SyncDestState state) =>
        rule.destinations.where((d) => d.state == state).firstOrNull;
    if (first(SyncDestState.receiverFull) case final device?) {
      return [
        SyncNote(
          title: s.syncFreeUp(device.name),
          text: s.syncFreeUpText,
          tone: SyncTone.warn,
          symbol: Symbol.alert,
        ),
        Center(
          child: PrefsLink(
            key: const ValueKey('sync-try-again'),
            label: s.syncTryAgain,
            symbol: Symbol.refresh,
            onPressed: () => unawaited(watched.checkNow(rule.id)),
          ),
        ),
      ];
    }
    if (first(SyncDestState.needsUpdate) case final device?) {
      return [
        SyncNote(
          title: s.syncUpdateOn(device.name),
          text: s.syncUpdateText,
          tone: SyncTone.warn,
          symbol: Symbol.alert,
        ),
      ];
    }
    if (first(SyncDestState.declined) case final device?) {
      return [
        SyncNote(
          title: s.syncDeclinedOn(device.name),
          text: s.syncAskAgainText,
          symbol: Symbol.shield,
        ),
      ];
    }
    if (first(SyncDestState.stopped) case final device?) {
      return [
        SyncNote(
          title: s.syncStoppedOn(device.name),
          text: s.syncAskAgainText,
          symbol: Symbol.shield,
        ),
      ];
    }
    if (first(SyncDestState.copying) != null) {
      return [
        SyncNote(
          title: s.syncCopyingTitle,
          text: s.syncCopyingText,
          symbol: Symbol.copy,
        ),
      ];
    }
    if (first(SyncDestState.waitingForApproval) case final device?) {
      return [
        SyncNote(
          title: s.syncApproveOn(device.name),
          text: s.syncApproveText,
          symbol: Symbol.shield,
        ),
      ];
    }
    final there = rule.destinations.where((d) => d.reachable);
    if (there.isNotEmpty &&
        there.every((d) => d.state == SyncDestState.upToDate)) {
      return [
        SyncNote(
          title: s.syncAllUpToDate,
          text: s.syncAllUpToDateText,
          tone: SyncTone.good,
          symbol: Symbol.checkCircle,
        ),
      ];
    }
    return const [];
  }
}

/// One device of a rule: how it stands, **Ask again** after a no (to
/// the folder, or to its earlier files), and the way to take the device
/// out of the rule, which asks first.
class _DevicePage extends StatelessWidget {
  const _DevicePage({
    required this.app,
    required this.send,
    required this.rule,
    required this.device,
  });

  final AppController app;
  final SendController send;
  final String rule;
  final String device;

  @override
  Widget build(BuildContext context) {
    final scope = AutoSyncScope.maybeOf(context)!;
    final manager = scope.manager;
    void close() => Navigator.of(context).maybePop();
    return ListenableBuilder(
      listenable: Listenable.merge([app, send, scope.changes]),
      builder: (context, _) {
        final s = app.strings;
        final view = manager.rules
            .where((r) => r.id == rule)
            .expand((r) => r.destinations)
            .where((d) => d.device == device)
            .firstOrNull;
        if (view == null) {
          return TidePage(
            barTitle: s.syncHeading,
            title: s.syncCopyTo,
            width: _width,
            onBack: close,
            onEscape: close,
            body: const [],
            actions: const [],
          );
        }
        final asks =
            view.state == SyncDestState.declined ||
            view.state == SyncDestState.stopped ||
            view.earlierDeclined;
        return TidePage(
          barTitle: s.syncHeading,
          title: view.name,
          width: _width,
          onBack: close,
          onEscape: close,
          actions: const [],
          body: [
            PrefsCard(
              children: [
                SyncDeviceLine(
                  type: _typeOf(app, send, device),
                  name: view.name,
                  sub: destLine(view, s),
                  away: !view.reachable,
                  end: SyncPill(destMark(view, s)),
                ),
              ],
            ),
            if (view.state == SyncDestState.needsUpdate)
              SyncNote(
                title: s.syncUpdateOn(view.name),
                text: s.syncUpdateText,
                tone: SyncTone.warn,
                symbol: Symbol.alert,
              ),
            if (asks) ...[
              PrefsNote(s.syncAskAgainText),
              const SizedBox(height: 12),
              TxButton(
                key: const ValueKey('sync-dest-ask'),
                label: s.syncAskAgain,
                symbol: Symbol.refresh,
                onPressed: () {
                  unawaited(manager.askAgain(rule, device));
                  Navigator.of(context).maybePop();
                },
              ),
            ],
            const SizedBox(height: 12),
            TxButton(
              key: const ValueKey('sync-dest-remove'),
              label: s.syncRemoveDevice,
              kind: AppButtonKind.stop,
              onPressed: () async {
                final navigator = Navigator.of(context);
                final yes = await confirmBox(
                  context,
                  s: s,
                  title: s.syncRemoveTitle(view.name),
                  text: s.syncRemoveText,
                  action: s.syncRemoveAction,
                  danger: true,
                );
                if (!yes) return;
                unawaited(manager.removeDestination(rule, device));
                if (navigator.mounted) unawaited(navigator.maybePop());
              },
            ),
          ],
        );
      },
    );
  }
}

/// **Include existing files?**: the folder, the devices that would get
/// earlier files (each with its own count where they differ), and how
/// many there are. `true` on **Include N files**.
class _IncludePage extends StatelessWidget {
  const _IncludePage({
    required this.app,
    required this.send,
    required this.rule,
    required this.counts,
  });

  final AppController app;
  final SendController send;
  final SyncRuleView rule;
  final Map<String, SyncCount> counts;

  @override
  Widget build(BuildContext context) {
    final s = app.strings;
    final scope = AutoSyncScope.maybeOf(context);
    void answer(bool yes) => Navigator.of(context).pop(yes);
    final devices = [
      for (final device in rule.destinations)
        if (counts.containsKey(device.device)) device,
    ];
    final most = counts.values.fold<SyncCount?>(
      null,
      (most, count) => most == null || count.count > most.count ? count : most,
    );
    final differ =
        counts.values
            .map((count) => (count.count, count.bytes))
            .toSet()
            .length >
        1;
    return TidePage(
      barTitle: s.syncHeading,
      title: s.syncIncludeTitle,
      width: _width,
      onBack: () => answer(false),
      onEscape: () => answer(false),
      body: [
        PrefsCard(
          children: [
            SyncFolderLine(
              name: rule.name,
              where: syncPathShown(
                context,
                app,
                rule.path,
                home: scope?.home ?? '',
              ),
            ),
          ],
        ),
        if (most == null)
          PrefsNote(s.syncNothingToInclude)
        else ...[
          PrefsHeading(s.syncCopyTo),
          PrefsCard(
            children: [
              for (final device in devices)
                SyncDeviceLine(
                  type: _typeOf(app, send, device.device),
                  name: device.name,
                  sub: differ
                      ? '${s.files(counts[device.device]!.count)} · '
                            '${s.size(counts[device.device]!.bytes)}'
                      : presenceOf(app, send, device.device),
                  away: !device.reachable,
                ),
            ],
          ),
          SyncNote(
            title: s.syncExistingCount(most.count, most.bytes),
            text: s.syncIncludeText,
            symbol: Symbol.copy,
          ),
          if (counts.values.any((count) => !count.complete))
            NoticeBox(s.syncScanIncomplete, warning: true),
          PrefsNote(s.syncIncludeNote),
        ],
      ],
      actions: [
        TideAction(
          key: const ValueKey('sync-include-cancel'),
          label: s.cancel,
          onPressed: () => answer(false),
        ),
        TideAction(
          key: const ValueKey('sync-include-confirm'),
          label: s.syncIncludeAction(most?.count ?? 0),
          primary: true,
          onPressed: most == null ? null : () => answer(true),
        ),
      ],
    );
  }
}

/// **Stop auto-sync?**: which folder, and that what was copied stays
/// everywhere. `true` on **Stop sync**.
class _StopPage extends StatelessWidget {
  const _StopPage({required this.app, required this.rule});

  final AppController app;
  final SyncRuleView rule;

  @override
  Widget build(BuildContext context) {
    final s = app.strings;
    final scope = AutoSyncScope.maybeOf(context);
    void answer(bool yes) => Navigator.of(context).pop(yes);
    return TidePage(
      barTitle: s.syncHeading,
      title: s.syncStopTitle,
      width: _width,
      onBack: () => answer(false),
      onEscape: () => answer(false),
      body: [
        PrefsCard(
          children: [
            SyncFolderLine(
              name: rule.name,
              where: syncPathShown(
                context,
                app,
                rule.path,
                home: scope?.home ?? '',
              ),
            ),
          ],
        ),
        SyncNote(
          title: s.syncStopHead,
          text: s.syncStopText,
          tone: SyncTone.warn,
          symbol: Symbol.stop,
        ),
      ],
      actions: [
        TideAction(
          key: const ValueKey('sync-stop-cancel'),
          label: s.cancel,
          onPressed: () => answer(false),
        ),
        TideAction(
          key: const ValueKey('sync-stop-confirm'),
          label: s.syncStopAction,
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
