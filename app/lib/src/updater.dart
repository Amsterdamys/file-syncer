import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'update_info.dart';
import 'version.dart';

/// Where an update stands, for the pop-up that shows it.
enum UpdateStage {
  /// A newer version is there; the user is asked.
  offered,

  /// Its file is being fetched.
  downloading,

  /// The file is there; files are being sent or received, and the update
  /// waits for them.
  waiting,

  /// The file was handed to the system.
  installing,

  /// It did not work.
  failed,

  /// The app that runs is the version an update was begun to: it says so
  /// once, at its first start.
  updated,
}

/// What the pop-up of an update shows: the version that is offered, what
/// is new in it, where things stand, and how much of its file is there.
class UpdateView {
  const UpdateView({
    required this.stage,
    required this.version,
    this.received = 0,
    this.bytes = 0,
    this.news = const {},
    this.earlier = const [],
  });

  final UpdateStage stage;

  /// The newer version, e.g. "1.3.0".
  final String version;
  final int received;
  final int bytes;

  /// What is new in it, in a few lines, by language ("en", "ru"); empty
  /// when the version says nothing. `newsFor` picks the reader's lines.
  final Map<String, List<String>> news;

  /// What was new in the versions between this app's and that one, the
  /// newest first: the user skipped them and gets them with this update.
  final List<VersionNews> earlier;
}

/// What the settings say beside their button.
enum UpdateNote {
  none,

  /// The app is asking right now.
  checking,

  /// It asked: there is nothing newer.
  latest,

  /// It asked and got no answer.
  cantCheck,
}

/// Fetches [file] of the version [info]; `null` when it did not come as
/// it was signed. [progress] hears how many bytes are there; when
/// [stopped] says so, the download is dropped.
typedef FetchUpdate = Future<File?> Function(
  UpdateInfo info,
  UpdateFile file, {
  void Function(int received)? progress,
  bool Function()? stopped,
});

/// Looks for a newer version of the app, asks the user, and updates.
///
/// By itself it looks at most every two hours ([check]: when the app
/// starts, when it comes to the front, and on a computer also by a
/// timer), and puts one version before the user at most once a day: a
/// version it asked about is left alone until the next day, a newer one
/// is asked about at the next look. The button in the settings asks at
/// any moment ([checkNow]). An automatic check that gets no answer
/// leaves no trace: nothing is shown, nothing is remembered, the next
/// occasion tries again.
///
/// Everything it needs from outside is handed in, so that the rules can
/// be tested without a network, a clock or an installer.
class Updater extends ChangeNotifier {
  Updater({
    required this.system,
    required this.latest,
    required this.download,
    this.install,
    this.openPage,
    required this.enabled,
    required this.checkedAt,
    required this.saveChecked,
    required this.offered,
    required this.saveOffered,
    this.target = _none,
    this.saveTarget,
    this.busy = _never,
    this.bringForward,
    this.clear,
    this.version = kAppVersion,
    this.build = kAppBuild,
    this.every = const Duration(hours: 2),
    this.again = const Duration(hours: 20),
    this.retry = const Duration(hours: 1),
    this.tick,
    this.pause = const Duration(seconds: 1),
    this.progressEvery = const Duration(milliseconds: 250),
    this.now = DateTime.now,
    this.log = print,
  });

  /// Which of a version's files is this device's: "windows", "android" or
  /// "macos".
  final String system;

  /// The newest version published, or `null` when that can't be told.
  final Future<UpdateInfo?> Function() latest;

  final FetchUpdate download;

  /// Hands the fetched file to the system; `false` when that did not
  /// work. `null` where the app can't install by itself (a Mac): there
  /// **Yes** opens the page of the newest version ([openPage]).
  final Future<bool> Function(File file)? install;
  final Future<void> Function()? openPage;

  /// Whether the app may look by itself: the switch in the settings.
  final bool Function() enabled;

  /// When the app last asked and got an answer, and the way to remember
  /// the next time.
  final DateTime? Function() checkedAt;
  final Future<void> Function(DateTime at) saveChecked;

  /// The version the app put before the user last, by its number, and
  /// when; `null` when it never did. And the way to remember the next.
  final (int, DateTime)? Function() offered;
  final Future<void> Function(int number, DateTime at) saveOffered;

  /// The version an update was begun to from inside the app, by its
  /// number, and the way to remember it (`null` forgets it). It is
  /// written just before the file is handed to the system, or the page
  /// is opened; the next start reads it, forgets it, and says "up to
  /// date" only when the app that runs is that version or a newer one.
  final int? Function() target;
  final Future<void> Function(int? number)? saveTarget;

  static int? _none() => null;

  /// Whether files are being sent or received. The app does not come
  /// with its question then, and does not install: both end a transfer.
  final bool Function() busy;

  /// Shows the app's window, where it may be closed (Windows), before the
  /// question is put into it.
  final Future<void> Function()? bringForward;

  /// Removes what an earlier download left behind.
  final Future<void> Function()? clear;

  /// This app's version and its number.
  final String version;
  final int build;

  /// The shortest time between two automatic checks that got an answer.
  /// Short, so that a version that comes out during the day is found
  /// that day.
  final Duration every;

  /// How long a version the app asked about is not asked about again by
  /// itself. Less than a day, so that somebody who opens the app at
  /// about the same time every day is asked every day.
  final Duration again;

  /// The shortest time between two automatic checks after one that got
  /// no answer.
  final Duration retry;

  /// How often a computer, whose app runs for days, looks whether a check
  /// is due; `null` on a phone, which checks when it is opened.
  final Duration? tick;

  /// How often an update that waits for a transfer looks whether it is
  /// over.
  final Duration pause;

  /// The shortest time between two redraws for the progress of a
  /// download.
  final Duration progressEvery;

  final DateTime Function() now;
  final void Function(String line) log;

  static bool _never() => false;

  UpdateView? _view;
  (UpdateInfo, UpdateFile)? _offer;
  UpdateNote _note = UpdateNote.none;
  Future<UpdateInfo?>? _asking;
  DateTime? _triedAt;
  Timer? _timer;
  bool _closed = false;

  /// Whether the button of the settings is waiting for the answer.
  bool _pressed = false;

  /// Counts the updates that were begun or stopped: one that finds
  /// another number than its own was stopped.
  int _runs = 0;
  DateTime? _drawn;

  /// What the pop-up shows, or `null` when there is none.
  UpdateView? get shown => _view;

  /// What the settings say beside their button.
  UpdateNote get note => _note;

  /// Whether **Yes** installs the update; else it opens the page to
  /// download it from.
  bool get canInstall => install != null;

  void _changed() {
    if (!_closed) notifyListeners();
  }

  void _show(UpdateStage stage, {int? received}) {
    final (info, file) = _offer!;
    _view = UpdateView(
      stage: stage,
      version: info.version,
      received: received ?? _view?.received ?? 0,
      bytes: file.bytes,
      news: info.news,
      earlier: info.earlierSince(version),
    );
    _changed();
  }

  /// Remembers that an update to the version with [number] is begun, or
  /// with `null` that none is.
  Future<void> _aim(int? number) async {
    if (number == null && target() == null) return;
    try {
      await saveTarget?.call(number);
    } catch (e) {
      log('update: $e');
    }
  }

  /// Clears away what an earlier run left, says once that the app was
  /// updated when this is its first start as the version an update was
  /// begun to, checks, and on a computer keeps checking.
  Future<void> start() async {
    try {
      await clear?.call();
    } catch (e) {
      log('update: $e');
    }
    final aimed = target();
    if (aimed != null) {
      await _aim(null);
      // Only what is so: the app that runs is that version. An update
      // that was not installed after all says nothing.
      if (build >= aimed && !_closed && _view == null) {
        _view = UpdateView(stage: UpdateStage.updated, version: version);
        _changed();
      }
    }
    final tick = this.tick;
    if (tick != null && !_closed) {
      _timer = Timer.periodic(tick, (_) => unawaited(check()));
    }
    await check();
  }

  /// The app is in front of the user again: what the settings said last
  /// is old news, and a check may be due.
  Future<void> cameToFront() {
    if (_note == UpdateNote.latest || _note == UpdateNote.cantCheck) {
      _note = UpdateNote.none;
      _changed();
    }
    return check();
  }

  /// Asks for the newest version; one question at a time, whoever asks.
  Future<UpdateInfo?> _ask() =>
      _asking ??= _askOnce().whenComplete(() => _asking = null);

  Future<UpdateInfo?> _askOnce() async {
    UpdateInfo? info;
    try {
      info = await latest();
    } catch (_) {
      info = null;
    }
    if (info != null && !_closed) {
      try {
        await saveChecked(now());
      } catch (e) {
        log('update: $e');
      }
    }
    return info;
  }

  /// This device's file of [info], when [info] is newer than this app.
  UpdateFile? _newer(UpdateInfo info) =>
      info.build > build ? info.files[system] : null;

  /// How long ago [then] was; `null` when it lies ahead (the clock was
  /// set back), which says nothing.
  Duration? _since(DateTime? then) {
    if (then == null) return null;
    final at = now();
    return then.isAfter(at) ? null : at.difference(then);
  }

  /// Whether the user was asked about [info] a short while ago, in this
  /// run of the app or an earlier one, whatever they answered.
  bool _askedLately(UpdateInfo info) {
    final last = offered();
    if (last == null) return false;
    final (number, at) = last;
    if (number != info.build) return false;
    final since = _since(at);
    return since != null && since < again;
  }

  /// Remembers that [info] is put before the user now.
  Future<void> _remember(UpdateInfo info) async {
    try {
      await saveOffered(info.build, now());
    } catch (e) {
      log('update: $e');
    }
  }

  /// The check the app makes by itself: when one is due, and nothing
  /// stands in its way, asks for the newest version and offers it if it
  /// is newer and was not asked about lately. No answer: nothing
  /// happens.
  Future<void> check() async {
    if (_closed || _view != null || _asking != null) return;
    if (!enabled() || busy()) return;
    final answered = _since(checkedAt());
    if (answered != null && answered < every) return;
    final tried = _since(_triedAt);
    if (tried != null && tried < retry) return;
    _triedAt = now();
    final info = await _ask();
    // The button was pressed meanwhile: the answer is its to deal with.
    if (info == null || _closed || _pressed || _view != null) return;
    final file = _newer(info);
    if (file == null || _askedLately(info)) return;
    _offer = (info, file);
    try {
      await bringForward?.call();
    } catch (e) {
      log('update: $e');
    }
    if (_closed || _view != null) return;
    _show(UpdateStage.offered);
    await _remember(info);
  }

  /// The button in the settings: asks now, whatever was asked before, and
  /// with a newer version starts the update at once. Says what came of
  /// it in [note].
  Future<void> checkNow() async {
    if (_closed || _pressed || _view != null) return;
    _pressed = true;
    _note = UpdateNote.checking;
    _changed();
    final UpdateInfo? info;
    try {
      info = await _ask();
    } finally {
      _pressed = false;
    }
    if (_closed) return;
    final file = info == null ? null : _newer(info);
    if (info == null || file == null) {
      _note = info == null ? UpdateNote.cantCheck : UpdateNote.latest;
      _changed();
      return;
    }
    _note = UpdateNote.none;
    _offer = (info, file);
    _view = UpdateView(
      stage: UpdateStage.offered,
      version: info.version,
      bytes: file.bytes,
      news: info.news,
      earlier: info.earlierSince(version),
    );
    // The user has this version before them now: the app does not come
    // with its question about it later the same day.
    unawaited(_remember(info));
    await _accept(asked: true);
  }

  /// **Yes**: fetches the file of the offered version and hands it to the
  /// system; where the app can't install, opens the page instead.
  ///
  /// The question may have stood there for hours: it asks once more for
  /// the newest version and takes that one, so that no second update
  /// waits behind the first. Without an answer it takes the offered one.
  Future<void> accept() => _accept(asked: false);

  Future<void> _accept({required bool asked}) async {
    final offer = _offer;
    if (_closed || offer == null || _view?.stage != UpdateStage.offered) {
      return;
    }
    var (info, file) = offer;
    final install = this.install;
    if (install == null) {
      dismiss();
      await _forgetChecked();
      await _aim(info.build);
      try {
        await openPage?.call();
      } catch (e) {
        log('update: $e');
      }
      return;
    }
    final run = ++_runs;
    bool stopped() => run != _runs || _closed;
    _drawn = null;
    _show(UpdateStage.downloading, received: 0);
    if (!asked) {
      final fresh = await _ask();
      if (stopped()) return;
      final newer = fresh == null ? null : fresh.files[system];
      if (fresh != null && newer != null && fresh.build > info.build) {
        info = fresh;
        file = newer;
        _offer = (fresh, newer);
        _show(UpdateStage.downloading, received: 0);
        await _remember(fresh);
        if (stopped()) return;
      }
    }
    final size = file.bytes;
    File? got;
    try {
      got = await download(
        info,
        file,
        progress: (received) {
          if (stopped()) return;
          final drawn = _since(_drawn);
          if (received < size && drawn != null && drawn < progressEvery) {
            return;
          }
          _drawn = now();
          _show(UpdateStage.downloading, received: received);
        },
        stopped: stopped,
      );
    } catch (e) {
      log('update: $e');
      got = null;
    }
    if (stopped()) {
      await _drop(got);
      return;
    }
    if (got == null) {
      _show(UpdateStage.failed);
      return;
    }
    while (busy()) {
      if (_view?.stage != UpdateStage.waiting) _show(UpdateStage.waiting);
      await Future<void>.delayed(pause);
      if (stopped()) {
        await _drop(got);
        return;
      }
    }
    _show(UpdateStage.installing);
    await _forgetChecked();
    await _aim(info.build);
    bool ok;
    try {
      ok = await install(got);
    } catch (e) {
      log('update: $e');
      ok = false;
    }
    if (!ok) await _aim(null);
    if (stopped()) return;
    if (!ok) _show(UpdateStage.failed);
  }

  /// The app that starts after an update looks for a newer version at
  /// once, not two hours later: the last look is forgotten.
  Future<void> _forgetChecked() async {
    try {
      await saveChecked(DateTime.fromMillisecondsSinceEpoch(0));
    } catch (e) {
      log('update: $e');
    }
  }

  Future<void> _drop(File? file) async {
    try {
      await file?.delete();
    } on FileSystemException {
      // The next start clears it away.
    }
  }

  /// **No**, **Cancel** or **Close**: the pop-up goes. An update that is
  /// on its way is stopped; one that was handed to the system is the
  /// system's.
  void dismiss() {
    _runs++;
    if (_view == null) return;
    _view = null;
    _offer = null;
    _changed();
  }

  /// The system says how the installing ended without the app being
  /// replaced: the user said no there ([aborted]), or it could not be
  /// done.
  void installEnded({required bool aborted}) {
    if (_view?.stage != UpdateStage.installing) return;
    // The app was not replaced: its next start has nothing to say.
    unawaited(_aim(null));
    if (aborted) {
      dismiss();
    } else {
      _show(UpdateStage.failed);
    }
  }

  @override
  void dispose() {
    _closed = true;
    _runs++;
    _timer?.cancel();
    super.dispose();
  }
}
