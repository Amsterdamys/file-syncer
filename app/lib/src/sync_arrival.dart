/// What this device does after a batch of an auto-sync folder was saved:
/// the one notification, the one look into the folder, or the one line
/// in the app. `SyncIncoming` decides whether anything is done at all (a
/// batch that wrote nothing, or "Save quietly", never gets here).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:screensync_protocol/protocol.dart';

import 'controller.dart';
import 'sync_incoming.dart';

/// A batch that was saved, as the app itself says it: "3 files saved ·
/// From Pixel 8 · Screenshots". It names no file.
class SyncNotice {
  const SyncNotice({
    required this.from,
    required this.rule,
    required this.folderName,
    required this.directory,
    required this.count,
    required this.shown,
  });

  final Peer from;
  final String rule;

  /// The source folder's own name.
  final String folderName;

  /// The folder the files were saved in.
  final String directory;

  /// How many files were saved.
  final int count;

  /// What to select when the folder is shown: the files at its top, and
  /// the folders the others lie in.
  final List<String> shown;
}

/// The last batch auto-sync saved that the app itself has to tell of
/// ("Show in app", or a system that refused the notification), until it
/// is looked at or closed.
class SyncNews extends ChangeNotifier {
  SyncNotice? _latest;

  SyncNotice? get latest => _latest;

  void put(SyncNotice notice) {
    _latest = notice;
    notifyListeners();
  }

  void dismiss() {
    if (_latest == null) return;
    _latest = null;
    notifyListeners();
  }
}

/// How this system tells of a batch under "Notify me".
enum ArrivalWay {
  /// A notification of the system (a Mac); the app says it itself only
  /// when the system refuses.
  system,

  /// An Android phone: a notification while the app is off the screen,
  /// and the line in the app.
  phone,

  /// The line in the app alone: Windows, which posts no notification,
  /// and an iPhone or iPad, which is stopped while it is off the screen.
  inApp,
}

/// What stands at the top of [names]: a file there by its name, a file
/// further down by the folder it lies in, each once.
List<String> topLevel(Iterable<String> names) => [
  ...{for (final name in names) name.split('/').first},
];

/// [SyncArrivalSink] through the app's shell.
class ShellArrivalSink implements SyncArrivalSink {
  ShellArrivalSink({required this.app, required this.news, required this.way});

  final AppController app;
  final SyncNews news;
  final ArrivalWay way;

  @override
  void arrived(SyncArrival arrival) {
    if (arrival.names.isEmpty) return;
    final folder = arrival.directory.path;
    final shown = topLevel(arrival.names);
    if (arrival.action == AfterArrival.open) {
      // Once for the batch; never a file itself.
      unawaited(_quietly(app.shell.showInFinder(folder, shown)));
      return;
    }
    final s = app.strings;
    final notice = SyncNotice(
      from: arrival.from,
      rule: arrival.rule,
      folderName: arrival.folderName,
      directory: folder,
      count: arrival.names.length,
      shown: shown,
    );
    final title = s.syncSavedTitle(notice.count);
    final body = s.syncSavedFrom(arrival.from.name, arrival.folderName);
    switch (way) {
      case ArrivalWay.system:
        unawaited(
          _quietly(
            app.shell
                // Without names its click shows the folder itself.
                .notify(title: title, body: body, folder: folder, names: [])
                .then((posted) {
                  if (!posted) news.put(notice);
                }),
            orElse: () => news.put(notice),
          ),
        );
      case ArrivalWay.phone:
        news.put(notice);
        unawaited(
          _quietly(
            // The names are for the phone's index of files, not for the
            // words of the notification.
            app.shell.notify(
              title: title,
              body: body,
              folder: folder,
              names: arrival.names,
            ),
          ),
        );
      case ArrivalWay.inApp:
        news.put(notice);
    }
  }

  /// The files are saved whatever the system says to this.
  Future<void> _quietly(Future<void> work, {void Function()? orElse}) async {
    try {
      await work;
    } on Object catch (e) {
      app.log('auto-sync: telling of a batch failed (${e.runtimeType})');
      orElse?.call();
    }
  }
}
