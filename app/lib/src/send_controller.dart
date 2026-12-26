import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:screensync_protocol/protocol.dart';

import 'activity.dart';
import 'connection_check.dart';
import 'controller.dart';
import 'duplicate_check.dart';
import 'finder.dart';
import 'l10n.dart';
import 'peer_client.dart';
import 'send_runner.dart';
import 'settings.dart';
import 'shell.dart';
import 'transfer.dart';

/// What waits to be sent because its device does not answer or is busy,
/// as the status shows it.
class Waiting {
  const Waiting({
    required this.targets,
    required this.count,
    required this.left,
    this.since,
    this.busy = const [],
    this.vpn = false,
    this.have = const [],
  });

  /// The names of the devices that are waited for, in the order in which
  /// the first send to each was made.
  final List<String> targets;

  /// How many sends wait.
  final int count;

  /// How long the device whose time runs out first is still waited for;
  /// never less than nothing.
  final Duration left;

  /// When the oldest of the sends that wait was made. What failed since
  /// then is said with the waiting, or nobody would hear of it.
  final DateTime? since;

  /// Those of [targets] that answered, and said they are busy.
  final List<String> busy;

  /// A VPN was on when a device couldn't be found.
  final bool vpn;

  /// The devices that have what the others are waited for: the rest of
  /// a send to several devices.
  final List<String> have;
}

/// Where the send that a popup shows stands.
enum SendPhase {
  /// The files are chosen and listed; nothing is sent until the user
  /// says so.
  choosing,

  /// It is the send in front: looking for its device, asked about there,
  /// or travelling.
  underWay,

  /// It waits: for its device, or behind a send that travels.
  waiting,

  /// It is over.
  over,
}

/// Where one device of a send to several devices stands.
enum DeviceStage {
  /// Its turn has not come, or it is waited for.
  waiting,

  /// It is the one that is being sent to.
  underWay,

  /// It has everything.
  sent,

  /// It ended some other way.
  failed,
}

/// One device of a send to several devices, as the popup shows it.
class DeviceView {
  const DeviceView({
    required this.name,
    required this.stage,
    this.line = _noLine,
    this.progress,
    this.step,
    this.away = false,
    this.busy = false,
    this.left,
    this.result,
    this.outdated = false,
    this.id = '',
    this.files = const [],
    this.resending = false,
    this.nothingToSend = false,
    this.checking = false,
  });

  /// It was not there when the list was reviewed, and is being asked
  /// now, at the start of its send, which files it already has.
  final bool checking;

  /// How many of its files are to travel: all but those that were left
  /// out because it has them.
  int get plannedCount =>
      files.where((file) => file.stage != FileStage.skipped).length;

  /// The check found every file on it already, and no copy was asked
  /// for: nothing was sent to it and it was asked nothing.
  final bool nothingToSend;

  /// How many of its files were left out because they are on it
  /// already; how many were sent as copies of files that are on it; and
  /// how many were sent that it did not have. [sentCount] is the last
  /// two together: everything that travelled and arrived.
  int get skippedCount =>
      files.where((file) => file.stage == FileStage.skipped).length;
  int get copiedCount =>
      files.where((file) => file.stage == FileStage.done && file.copy).length;
  int get newSentCount =>
      files.where((file) => file.stage == FileStage.done && !file.copy).length;

  /// What it misses is being sent to it again, by the user's **Resend**:
  /// it waits or is under way with those files alone.
  final bool resending;

  /// The device's id: with a file's [FileView.index] it says which file
  /// for which device, whatever the device is called by now.
  final String id;

  /// Its files, each with where it stands for this device, in the order
  /// they were sent in; none for a text. Once the device is over, a file
  /// that is not [FileStage.done] did not get there ([missing]).
  final List<FileView> files;

  /// Whether nothing more is tried for it: it has everything, or it ended
  /// some other way.
  bool get over => stage == DeviceStage.sent || stage == DeviceStage.failed;

  /// All its files that travel together (what was left out because the
  /// device has it is no part of it), and what of them is on the device: the
  /// files that are there whole and what is through of those on their
  /// way.
  int get bytes => files.fold(
    0,
    (all, file) => all + (file.stage == FileStage.skipped ? 0 : file.bytes),
  );
  int get through => files.fold(
    0,
    (all, file) =>
        all +
        (file.stage == FileStage.skipped
            ? 0
            : file.stage == FileStage.done
            ? file.bytes
            : file.through),
  );

  /// How many of its files are on the device, whole.
  int get sentCount =>
      files.where((file) => file.stage == FileStage.done).length;

  /// The files that are not on the device, once it is [over]; none while
  /// it is not.
  List<FileView> get missing => over
      ? [
          for (final file in files)
            if (!file.stage.there) file,
        ]
      : const [];

  final String name;
  final DeviceStage stage;

  /// The last search found it with version 1 of the app: it is never
  /// reached.
  final bool outdated;

  /// While it is under way: whether it is looked for, asked about, or
  /// receives the files.
  final SendStage? step;

  /// It waits because its last try did not reach it; with [busy] it
  /// answered that it is busy.
  final bool away;
  final bool busy;

  /// How long it is still waited for.
  final Duration? left;

  /// How it ended, once it has.
  final SendResult? result;

  /// How it ended, in a few words, once it has failed; nothing for a
  /// device that is waited for or under way, which the page words itself.
  final String Function(Strings s) line;

  static String _noLine(Strings s) => '';

  /// While its files travel: how far all of them are.
  final Transfer? progress;
}

/// What the line under the devices says of the last move of two of them
/// (`SendController.swapDevices`): the two ids, and whether the order was
/// saved. Only the pair is kept, never the whole list.
class OrderNotice {
  const OrderNotice(this.a, this.b, {required this.saved, this.back = false});

  /// The two devices that exchanged their places, or were to.
  final String a;
  final String b;

  /// The order was saved, and the move can be undone; `false` when it
  /// could not be written.
  final bool saved;

  /// What could not be written was the way back (Undo).
  final bool back;
}

/// A device in the list the devices to send to are chosen from.
class DeviceChoice {
  const DeviceChoice(
    this.device, {
    required this.found,
    required this.chosen,
    this.outdated = false,
    this.searched = true,
    this.lastSeen,
    this.type = DeviceType.unknown,
  });

  /// What kind of device it said it is, in the last search or, for one
  /// that is not there, when it last said so: its picture.
  /// [DeviceType.unknown] for a device that never said (a version from
  /// before). It goes by the device's id, never by its name.
  final DeviceType type;

  final SavedDevice device;

  /// The last search found it. One that it did not find is listed
  /// because it is chosen, so that it can be unticked, or because it was
  /// reached at some time (a known device of the circle): it is offline.
  final bool found;
  final bool chosen;

  /// It is there now: the last search found it. The devices that are
  /// online come first in the list.
  bool get online => found;

  /// When it last answered as a device of the circle, or sent something
  /// here; `null` when that is not known (a device that was ticked by a
  /// version before these times were kept, and not reached since). What
  /// to say of it is [seenAgo]'s to sort out.
  final DateTime? lastSeen;

  /// A search with this device's key has ended: whether it found the
  /// device says something. Not so after a new key, until its search
  /// ends.
  final bool searched;

  /// The last search with this key did not find it: its row says so.
  bool get missing => searched && !found;

  /// The last search found it with version 1 of the app, which this one
  /// does not talk to: it cannot be ticked, and nothing is sent to it.
  /// One that is ticked from before can be unticked.
  final bool outdated;

  /// Select all ticks it: it does not still have version 1, or it is
  /// ticked already, and stays so. The button counts these rows.
  bool get selectable => !outdated || chosen;
}

/// What the files of a list were chosen with: the review opens the same
/// chooser again when its last file was left out.
enum PickSource { files, folder, media, recent, shared }

/// What the popup of a send shows: the list of chosen files before they
/// are sent, or what was sent from then on, to one device or to several.
class SendView {
  const SendView({
    required this.targets,
    required this.files,
    required this.phase,
    this.ok = false,
    this.devices = const [],
    this.kind = OfferKind.files,
    this.ended,
    this.id,
    this.source = PickSource.files,
    this.text,
    this.resending = false,
    this.canResend = false,
    this.mayLoseFolders = const [],
    this.draft,
    this.check,
    this.retryOf,
    this.awaited = const [],
  });

  /// Of a list that was made from the history: the operation it tries
  /// again. `null` for every other list, and from Send on.
  final int? retryOf;

  /// Of such a list: the names of its devices that are not there now.
  /// While there is one, nothing of it can be sent: a retry goes to a
  /// device that is there ([SendController.confirmChecked]).
  final List<String> awaited;

  /// Of a list that is reviewed: what the check for duplicates found on
  /// each of its devices, and the user's choices. `null` when nothing
  /// checks (and from Send on).
  final CheckView? check;

  /// Of a list that is reviewed: what it is, as one thing. Choosing
  /// files anew gives another, leaving a file out does not. `null` from
  /// Send on.
  final Object? draft;

  /// Of a list with a file that lies in a folder: the names of the
  /// devices it is for that have not said that they keep folders. A
  /// version from before 2.1.2 saves such files beside each other; 2.1.2
  /// keeps folders but does not say so, so this is "may", never "will".
  final List<String> mayLoseFolders;

  /// What was missing is being sent again ([SendController.resend]), and
  /// that is not over.
  final bool resending;

  /// It is over, files are missing on a device, and at least one of them
  /// was not found unreadable: [SendController.resend] has something to
  /// do.
  final bool canResend;

  /// Of a text: what was written, for its page to show on this device.
  final String? text;

  /// What the files of a list were chosen with.
  final PickSource source;

  /// The names of the devices the files are for.
  final List<String> targets;

  /// The first of them: the device, when there is one.
  String get target => targets.first;

  /// The files: of the send to one device; in a send to several, of the
  /// device that is being sent to, and without marks while there is none
  /// and once it is over with something missing.
  final List<FileView> files;
  final SendPhase phase;

  /// Once it is over: whether everything went, to every device.
  final bool ok;

  /// Of a send that was made: each device with how it stands, one row
  /// for a send to one device too. None while the files are only chosen.
  final List<DeviceView> devices;

  /// Files, or a text.
  final OfferKind kind;

  /// When the last of its devices was over; `null` while it is not.
  final DateTime? ended;

  /// What the user sent, as one thing: a later send, even to the same
  /// devices, has another. `null` while the files are only chosen.
  final Object? id;

  /// All the files together.
  int get bytes => files.fold(0, (all, file) => all + file.bytes);
}

/// What to say about the devices that were not found, in sentences that
/// go one after another (the owner's rule: "not found" says what to
/// check): none for none; for one device the words a send to one device
/// has; for several, who they are and what to check, or that a VPN may
/// hide them when [vpn].
List<String> notFoundSentences(
  Strings s,
  List<String> names, {
  required bool vpn,
}) => switch (names.length) {
  0 => const [],
  1 => [vpn ? s.notFoundVpn(names.single) : s.notFound(names.single)],
  _ => [s.werentFound(names), vpn ? s.vpnMayHide : s.notFoundCheck],
};

/// One device of a [ResendPlan], with the files that would go to it
/// again.
class ResendPart {
  const ResendPart({required this.id, required this.name, required this.files});

  /// The device's id and its name.
  final String id;
  final String name;

  /// The files it misses that can be read, in the order they were sent
  /// in.
  final List<FileView> files;
}

/// What **Resend** would send, for the question that asks first: for each
/// device the files it misses ([parts]), and the files that are missing
/// somewhere but can no longer be read on this device ([lost]: each once,
/// they are not sent). Of those, [copies] are the places
/// ([FileView.index]) of the ones the app had made a copy of for sending:
/// what is gone is that copy, not the file it was made from.
class ResendPlan {
  const ResendPlan({
    this.parts = const [],
    this.lost = const [],
    this.copies = const {},
  });

  final List<ResendPart> parts;
  final List<FileView> lost;
  final Set<int> copies;

  /// How many files go, counted once for each device.
  int get count => parts.fold(0, (all, part) => all + part.files.length);
}

/// What [SendController.confirmChecked] did.
enum Confirmed {
  /// The list became a send, as the check and the choices say.
  sent,

  /// Everything is on every device already, and no copy was asked for:
  /// nothing was sent, nobody was asked, and the list is closed.
  nothing,

  /// A file changed on this device since it was checked: nothing was
  /// sent, the list is being checked again (every choice of copies is
  /// off), and **Send** has to be pressed again.
  changed,

  /// A device is still being asked, or has files that could not be
  /// checked: nothing was done.
  notReady,

  /// There is no list, or it is empty: nothing was done.
  none,
}

/// What is done with one file for one device.
enum _Act {
  /// It is sent: it is not there, or another version is.
  send,

  /// It is there, and is sent once more because the user asked.
  copy,

  /// It is there, and is left out.
  skip,
}

/// One file of a send, while the send exists.
class _Row {
  _Row(this.index, this.name, this.bytes, this.folder);

  /// Its place among the files that were sent, from 0.
  final int index;
  final String name;
  final int bytes;

  /// The folder it lies in, when it was picked with a folder.
  final String? folder;
  FileStage stage = FileStage.waiting;
  int sent = 0;
  Pace pace = Pace();
  Transfer? progress;

  /// What the check and the user's choice made of it.
  _Act act = _Act.send;

  /// The name the other device saved it under, when it said.
  String? savedAs;

  /// Where it is read from on this device: the page of the send draws
  /// a small picture of it from there, and opens it.
  String? path;

  /// Whether [path] is a copy made only for sending, which no other
  /// app can open.
  bool own = false;

  /// It is on the other device.
  bool get there => stage.there;

  /// It was to be sent again and could not be read.
  bool lost = false;

  /// Why it could not be read is in the log.
  bool told = false;

  /// As before the first try.
  void reset() {
    stage = FileStage.waiting;
    sent = 0;
    pace = Pace();
    progress = null;
  }

  FileView get view => FileView(
    name: name,
    bytes: bytes,
    stage: stage,
    through: sent,
    progress: progress,
    folder: folder,
    index: index,
    lost: lost,
    copy: act == _Act.copy,
    savedAs: savedAs,
    source: path,
    opens: !own,
  );
}

/// The files the user chose and has not sent yet, and the devices that
/// were chosen at that moment.
class _Draft {
  _Draft(this.targets, this.files, this.sizes, this.dates, this.source);

  /// The operation of the history that this list tries again, when it
  /// was made from there.
  int? retryOf;

  /// When each file was last changed, where that is known for certain.
  final List<DateTime?> dates;

  /// What the files were chosen with.
  final PickSource source;

  final List<SavedDevice> targets;
  final List<PickedFile> files;
  final List<int> sizes;

  /// The check of this list, while it is the list.
  DuplicateCheck? check;

  /// A file of it changed between its check and Send.
  bool changed = false;

  /// No file was taken out of it since it was picked.
  bool whole = true;
}

/// One thing the user sent, for one device: these files (or the one file
/// a text travels as), to a device that was chosen at that moment.
class _Send {
  _Send(
    this.group,
    this.files,
    this.kind,
    this.target,
    this.made,
    this.until,
    this.rows,
  );

  /// What the user sent: this send, and those to the other devices that
  /// were chosen with this one.
  final _Group group;
  final List<File> files;
  final OfferKind kind;
  final SavedDevice target;

  /// Its files, for a popup; none for a text.
  final List<_Row> rows;

  /// While what it missed is sent again: the places of the files that
  /// go, in [files]. `null` for the first sending, which is of all.
  List<int>? only;

  /// The receiving folder its files were checked against, as the other
  /// device named it: the send then carries a plan. `null` for a send
  /// that was not checked.
  String? place;

  /// Its device was not there at the review: it is checked when the
  /// send starts.
  bool checkAtStart = false;

  /// Nothing was to be sent to its device.
  bool idle = false;

  /// Once it is over: how it went ([result]; none when something went
  /// wrong that nobody planned for), the same in words, and whether all
  /// of it went.
  bool ended = false;
  SendResult? result;
  String Function(Strings s) message = _nothing;
  bool ok = false;

  static String _nothing(Strings s) => '';

  /// When the user sent it.
  final DateTime made;

  /// The ids under which its device knows the requests of this send: the
  /// first one, and one for each time something was sent again.
  final requests = <String>{};

  /// Until when it waits for a device that does not answer or is busy:
  /// the same moment for every send to one device, moved on by each new
  /// send to it.
  DateTime until;

  /// Whether it has waited for a device that did not answer, or was
  /// busy, since its popup last opened by itself: when it then reaches
  /// its device, the popup opens.
  bool waited = false;
}

/// What the user sent with one **Send**: one [_Send] for each device that
/// was chosen. The popup and the last line of the status are about all
/// of it; with one device it is that send and nothing more.
class _Group {
  _Group(this.kind, {this.text});

  final OfferKind kind;

  /// Of a text: what was written.
  final String? text;

  /// One for each device, in the order the devices were chosen in.
  final sends = <_Send>[];

  /// The copies among its files that were made only for sending: they
  /// are deleted when all of it went, or when its result is gone.
  final copies = <File>[];

  /// Something of it is being sent again.
  bool resending = false;

  /// What it is to the history: the same from its first end through
  /// every time something of it is sent again.
  final String activityKey = newActivityKey();

  /// The operation of the history that it tries again, when the user
  /// started it from there.
  int? retryOf;

  /// Every device is over, and every device got everything.
  bool get ended => sends.every((send) => send.ended);
  bool get ok => sends.every((send) => send.ended && send.ok);

  /// Completes when the last of its sends is over, however they went;
  /// a new one each time something of it is sent again.
  var over = Completer<void>();

  /// When its last send was over; `null` until then.
  DateTime? endedAt;

  /// How it went, once it is over. For one device: what that send says.
  /// For several: who has it, then each device that ended its own way,
  /// then those that were not found, with what to check, then those it
  /// was stopped for.
  String message(Strings s) {
    if (sends.length == 1) return sends.single.message(s);
    final got = <String>[];
    final missing = <String>[];
    final stopped = <String>[];
    final named = <String>[];
    // The sentences that don't name their device, each with the devices
    // it is about.
    final unnamed = <String, List<String>>{};
    var vpn = false;
    for (final send in sends) {
      final name = send.target.name;
      final result = send.result;
      if (send.ok) {
        got.add(name);
      } else if (result == null) {
        unnamed.putIfAbsent(send.message(s), () => []).add(name);
      } else if (result.end == SendEnd.notFound) {
        missing.add(name);
        vpn = vpn || result.vpn;
      } else if ((result.end == SendEnd.cancelled ||
              result.end == SendEnd.keyChanged) &&
          result.sent == 0) {
        stopped.add(name);
      } else if (_namesDevice(result)) {
        named.add(send.message(s));
      } else {
        unnamed.putIfAbsent(send.message(s), () => []).add(name);
      }
    }
    // Stopped before anything went anywhere: as one send that was.
    if (stopped.length == sends.length) return sends.first.message(s);
    return [
      if (got.isEmpty)
        ...const <String>[]
      else if (kind == OfferKind.text)
        s.textSent(s.names(got))
      else if (sends.every((send) => (send.result?.skipped ?? 0) == 0))
        s.sent(sends.first.files.length, s.names(got))
      else
      // What was left out differs by device: each says its own.
      ...[
        for (final send in sends)
          if (send.ok) send.message(s),
      ],
      ...named,
      for (final MapEntry(key: line, value: names) in unnamed.entries)
        s.deviceLine(s.names(names), line),
      ...notFoundSentences(s, missing, vpn: vpn),
      if (stopped.isNotEmpty) s.stoppedFor(s.names(stopped)),
    ].join(' ');
  }

  /// Whether the sentence [SendResult.message] has for [result] names
  /// the device.
  static bool _namesDevice(SendResult result) =>
      result.total > 0 &&
      switch (result.end) {
        SendEnd.declined ||
        SendEnd.noAnswer ||
        SendEnd.cantSave ||
        SendEnd.busy ||
        SendEnd.outdated => true,
        SendEnd.cancelledThere => result.kind != OfferKind.text,
        _ => false,
      };

  /// How a device of a send to several stands once it is over, in a few
  /// words for its row.
  static String Function(Strings s) brief(_Send send) {
    final result = send.result;
    if (result == null) return (s) => s.briefNotSent;
    if (send.ok) return (s) => s.deviceSent;
    final text = result.kind == OfferKind.text;
    final String Function(Strings s) why = switch (result.end) {
      SendEnd.notFound => (s) => s.briefNotFound,
      SendEnd.declined => (s) => s.briefDeclined,
      SendEnd.noAnswer => (s) => s.briefNoAnswer,
      SendEnd.cantSave => (s) => s.briefCantSave,
      SendEnd.busy => (s) => s.briefBusy,
      SendEnd.connectionLost => (s) => text ? s.briefNotSent : s.briefLost,
      SendEnd.cancelled || SendEnd.keyChanged => (s) => s.briefStopped,
      SendEnd.outdated => (s) => s.outdatedHint,
      SendEnd.stale => (s) => s.briefStale,
      SendEnd.cancelledThere => (
        s,
      ) => text ? s.briefNotSent : s.briefStoppedThere,
      SendEnd.done => (s) => s.briefNotSent,
    };
    if (text || result.sent == 0) return why;
    // Some of the files are there: how many, and why not the rest.
    final (sent, total) = (result.sent, result.total);
    return result.end == SendEnd.done
        ? (s) => s.briefPart(sent, total)
        : (s) => s.partThen(sent, total, why(s));
  }
}

/// What another app handed over to be sent and Home holds until the user
/// says where it goes: [files] with their size together ([bytes]), or a
/// [text].
class Held {
  const Held({this.files = const [], this.bytes = 0, this.text});

  final List<PickedFile> files;
  final int bytes;
  final String? text;
}

/// The sending side of a device: which devices are around, which of them
/// are chosen, and the two things that can be sent to them (picked files
/// and a text).
///
/// What is sent goes into a queue, as one send for each chosen device.
/// One send at a time is tried. A send whose device does not answer, or
/// is busy, stays in the queue and is tried again every [retryEvery] for
/// [waitFor]: the user opens the app on the other device, and what
/// waited goes by itself. Meanwhile more can be sent, to that device (it
/// goes after what waits for it) or to another one (it goes at once).
///
/// The sends that one **Send** made for several devices are tied
/// together: the popup shows them as one, the status says at the end how
/// all of them went, and stopping stops all that are not over.
class SendController extends ChangeNotifier {
  SendController({
    required this.app,
    required this.browse,
    required this.runner,
    required this.tempDir,
    this.now = DateTime.now,
    this.keepAwake,
    this.searchFor = const Duration(seconds: 3),
    this.progressEvery = const Duration(milliseconds: 200),
    this.waitFor = const Duration(minutes: 10),
    this.retryEvery = const Duration(seconds: 3),
    this.lookEvery = const Duration(seconds: 5),
    this.searchEvery = const Duration(seconds: 60),
    this.touchSearchAfter = const Duration(seconds: 5),
    this.connection,
    this.checker,
    this.isThere,
    this.restNet,
    String? Function()? receivingFrom,
  }) : _seenKey = app.settings.key,
       _receivingFrom = receivingFrom ?? (() => app.receivingFrom),
       _digests = SourceDigests(checker?.hasher ?? sha256OfFile) {
    app.addListener(_appChanged);
    app.onHeard = heardFrom;
    app.onRest = sendRest;
    app.askRest = askRest;
  }

  /// Holds the settings, the chosen device among them.
  final AppController app;

  /// What **Check connection** works with; without it the app offers no
  /// such page. Each search also writes down, through it, this device's
  /// addresses and whether a VPN is on, when they changed.
  final CheckTools? connection;

  /// How the check for duplicates asks the other devices. Without it
  /// nothing is checked, and everything is sent as it always was.
  final CheckNet? checker;

  /// How another device is asked for the rest of what it sent
  /// (`PeerClient.rest`).
  Future<RestAnswer?> Function(Uri base, String request, RestAsk ask)? restNet;

  /// Asks the device with this id, at the address it was last at, whether
  /// it is there now (`Search.isThere`: one direct "who is there?" with a
  /// short time limit): the device as it answers, or `null`. Without it
  /// nothing is asked: a send that breaks off says nothing about its
  /// device, and [checkChosen] does nothing.
  final Future<FoundDevice?> Function(String id, Uri address)? isThere;

  /// The id of the device that is talking to this one right now
  /// (`AppController.receivingFrom`), or `null`.
  final String? Function() _receivingFrom;

  /// The digests of this device's files, each read once.
  final SourceDigests _digests;

  /// Starts a search for devices on the Wi-Fi.
  final Stream<FoundDevice> Function() browse;
  final SendRunner runner;

  /// Where a text waits as a file while it is being sent.
  final Directory tempDir;
  final DateTime Function() now;

  /// Keeps the screen on (`true`) while a send runs.
  final void Function(bool on)? keepAwake;

  /// How long one search for devices takes.
  final Duration searchFor;

  /// How often the devices are looked for again while the app is on the
  /// screen ([onScreen]).
  final Duration searchEvery;

  /// How long after the last tick or untick the devices are looked for
  /// again, without a word: five taps in a row make one search.
  final Duration touchSearchAfter;

  /// The shortest time between two redraws for the progress of a send: the
  /// network takes a piece far more often than anyone can read.
  final Duration progressEvery;

  /// How long a send waits for a device that does not answer or is busy,
  /// from the moment the send was made.
  final Duration waitFor;

  /// The pause after a try that did not reach its device, before the next.
  final Duration retryEvery;

  /// How often the review of a retry from the history looks for a device
  /// of it that is not there: Home, which looks otherwise, lies under it.
  final Duration lookEvery;
  Timer? _looking;

  /// Looks for the devices a retry waits for, until they are there or
  /// its list is gone. Nothing is sent by it.
  void _lookForAwaited() {
    _looking?.cancel();
    _looking = Timer.periodic(lookEvery, (timer) {
      final draft = _draft;
      if (_disposed || draft == null || _awaited(draft).isEmpty) {
        timer.cancel();
        if (identical(_looking, timer)) _looking = null;
        return;
      }
      if (_search == null) unawaited(search());
    });
  }

  List<FoundDevice> _devices = const [];
  Future<void>? _search;

  /// The key of this device that the app had when it last told of a
  /// change.
  String? _seenKey;

  /// The key the search under way looks with.
  String? _searchKey;

  /// Ends the search under way early: its key is gone.
  Completer<void>? _cut;

  /// Whether a search has ended, and the key it looked with: [devices]
  /// are what was found with that key.
  bool _searched = false;
  String? _searchedWith;
  String? _unsentText;

  /// Counts the texts that were sent; [_keptText] is the number of the
  /// one in [_unsentText], and 0 while the box is empty.
  int _texts = 0;
  int _keptText = 0;

  /// Where the send in front stands, for its row in a send to several.
  SendStage? _stage;

  /// The send whose device is being asked what it has, at its start.
  _Send? _checkingAtStart;
  Transfer? _progress;
  DateTime? _progressTold;
  (String Function(Strings s), DateTime)? _lastSent;
  bool _lastSentOk = true;
  bool _disposed = false;

  /// What was sent and is not over yet, in the order it was sent.
  final _queue = <_Send>[];

  /// The send in front ([active]): one that is being tried for the first
  /// time, or whose device has answered.
  _Send? _front;

  /// The send that is being tried right now, and the way to stop the try.
  _Send? _trying;
  CancelSignal? _cancel;

  /// The key this device had when the try under way began.
  String? _triedWith;

  /// The try under way was stopped because this device got a new key.
  bool _keyStopped = false;

  /// The try under way was stopped to let another send go first, not by
  /// the user: its send stays in the queue.
  bool _makeWay = false;

  /// The devices whose last try ended with "not found" or "busy", each
  /// with how that try ended. A try for one of them shows nothing until
  /// the device answers.
  final _away = <String, SendResult>{};

  /// Of those, the ones tried less than [retryEvery] ago, each with the
  /// timer that ends its rest.
  final _resting = <String, Timer>{};

  /// Wakes the loop that has nothing to try at the moment.
  Completer<void>? _wake;
  bool _working = false;
  bool _awake = false;

  /// The files that are chosen and not sent yet: the list a popup shows
  /// before anything else it could show.
  _Draft? _draft;

  /// What another app handed over and waits on Home ([held]).
  Held? _held;

  /// A text another app handed over, for the box for texts to open with
  /// ([sharedText]).
  String? _sharedText;

  /// What a popup shows of what was sent, and what gets it, in this
  /// order, when that is closed: what had the popup when a list was sent
  /// over it, and what has a device that answered while something else
  /// was shown.
  _Group? _shown;

  /// The last group that ended.
  _Group? _latest;

  /// The last group that ended with something unsent, until its page was
  /// opened and closed ([undelivered]).
  _Group? _unreviewed;

  /// The last few sends that ended with something missing, for a device
  /// that asks for the rest ([sendRest]).
  final _incomplete = <_Group>[];
  static const _kIncomplete = 5;

  /// What was said with no send behind it ([notice]).
  String Function(Strings s)? _notice;
  final _wanting = <_Group>[];

  /// The devices the last search found, by name, without this one.
  List<FoundDevice> get devices => _devices;

  bool get searching => _search != null && !_quiet;

  /// The search under way is one of those that [onScreen] starts, which
  /// nobody asked for: it is not shown as searching.
  bool _quiet = false;

  /// Looks again every [searchEvery] while the app is on the screen.
  Timer? _again;

  /// Says whether the app is on the screen: a phone's app open. While it
  /// is, the devices are looked for again every [searchEvery], without a
  /// word. A computer's window does not say it: a window stays open
  /// behind other programs all day, and its searches knocked at every
  /// device each minute (they look when it comes to the front). What the list shows is
  /// what the last search found, and nothing else brings news of the
  /// other devices: without this a device that came, went, was renamed
  /// or now says its type stayed as it was until the app was started
  /// again, was brought to the front, or **Search again** was pressed.
  /// Off the screen nothing looks, nor while something is sent or waits
  /// to be.
  void onScreen(bool visible) {
    if (_disposed) return;
    if (!visible) {
      _again?.cancel();
      _again = null;
      return;
    }
    _again ??= Timer.periodic(searchEvery, (_) {
      if (_disposed || !app.hasKey || _search != null) return;
      // A send looks for its own device, and the network is busy.
      if (_queue.isNotEmpty) return;
      _quiet = true;
      unawaited(search());
    });
  }

  /// The ids of the devices that [checkChosen] is asking right now.
  final _asking = <String>{};

  /// The user is about to send something: a card of Home was pressed,
  /// another app handed something over, or **Review** of what is held
  /// was pressed. Each ticked device that is listed as online is asked,
  /// directly and once, whether it is there ([isThere]), all of them at
  /// the same time. Nothing waits for the answers: the picker or the
  /// page opens at once, and by the time the user is back the list and
  /// the review know. One that does not answer is offline from then on,
  /// as when a send finds no connection to it; one that answers is seen
  /// now, as it is now (its name, its picture, what it can do).
  ///
  /// Not asked: a device that is not ticked, one that is listed as
  /// offline or has version 1, one that is being asked, and one that
  /// something is being sent to or that is waited for (its send says how
  /// it is).
  void checkChosen({String? only}) {
    final ask = isThere;
    if (ask == null || _disposed || !app.hasKey) return;
    for (final target in targets) {
      final id = target.id;
      if (only != null && id != only) continue;
      final found = _devices
          .where((device) => device.peer.id == id && !device.outdated)
          .firstOrNull;
      if (found == null || _asking.contains(id) || _sendingTo(id)) continue;
      _asking.add(id);
      unawaited(_askChosen(ask, found));
    }
  }

  /// Whether something is being sent to the device with [id], or waits
  /// for it.
  bool _sendingTo(String id) => _queue.any((send) => send.target.id == id);

  /// The same, for auto-sync: it starts no batch to a device while
  /// something goes to it by hand.
  bool sendingTo(String id) => _sendingTo(id);

  Future<void> _askChosen(
    Future<FoundDevice?> Function(String id, Uri address) ask,
    FoundDevice found,
  ) async {
    final id = found.peer.id;
    final key = app.settings.key;
    FoundDevice? answer;
    try {
      answer = await ask(id, found.address);
    } on Object {
      answer = null;
    } finally {
      _asking.remove(id);
    }
    // Another circle by now, or a send to it began: that says how it is.
    if (_disposed || app.settings.key != key || _sendingTo(id)) return;
    if (answer == null) return _unreachable(id);
    final now = answer;
    _lost.remove(id);
    _lostInSearch.remove(id);
    final listed = _devices.any((device) => device.peer.id == id);
    _devices = [
      for (final device in _devices) device.peer.id == id ? now : device,
      if (!listed) now,
    ];
    if (now.folders) _keepsFolders.add(id);
    app.sawDevice(
      now.peer,
      type: now.type,
      folders: now.folders ? true : null,
      checks: now.checks ? true : null,
    );
    if (_draft case final draft?) draft.check?.retarget(_checkTargets(draft));
    _changed();
  }

  /// The devices files are sent to, in the order they were chosen in;
  /// none before the first choice, and when every one was unticked.
  List<SavedDevice> get targets => app.settings.targets;

  /// The first of them: the device, when one is chosen.
  SavedDevice? get target => app.settings.target;

  /// Those of [targets] that something can be sent to: all but the ones
  /// the last search found with version 1. **Send** is off without any.
  List<SavedDevice> get sendable => [
    for (final device in targets)
      if (!_knownOutdated(device.id)) device,
  ];

  /// The last search found the device with [id] with version 1: nothing
  /// reaches it.
  bool _knownOutdated(String id) =>
      devices.any((device) => device.peer.id == id && device.outdated);

  /// The ids of the rows of [recipients], in the order they were first
  /// listed in. In memory only.
  final _order = <String>[];

  /// The ids ticked or unticked since the last search ended: their rows
  /// stay until then, found or not.
  final _touched = <String>{};

  /// The last known device of every id that was listed.
  final _known = <String, SavedDevice>{};

  /// The devices that were listed as found and then could not be reached
  /// ([_unreachable]), each as it was found and with when it was last
  /// seen then: taken out of [devices], so their rows are offline, until
  /// a search finds them or they answer something. A search that does
  /// not find one leaves it here: when it answers a send that waits for
  /// it, it is listed as found again.
  final _lost = <String, (FoundDevice, DateTime?)>{};

  /// Of those, the ones that fell silent while the search under way was
  /// looking: what that search heard of them is from before, and does
  /// not count.
  final _lostInSearch = <String>{};

  /// The search that follows the one under way is one nobody asked for.
  bool _onceMoreQuietly = false;

  /// The ids of the devices that spoke to this one while the search
  /// under way was looking: that search may have looked before they
  /// spoke, and cannot say that they are not there.
  final _heardInSearch = <String>{};

  /// The ids of the devices that are being asked who they are after
  /// they spoke ([heardFrom]).
  final _askingHeard = <String>{};

  /// The device [from] of this device's circle spoke to it just now, as
  /// itself: it asked to send, a file or a text of it arrived, or it was
  /// just added (`AppController.onHeard`). So it is there, whatever the
  /// last search found: its row is online from this moment, at [address]
  /// (where it spoke from, at the port every device listens on) when
  /// that is known, else where it was last found. That address is where
  /// a send looks for it from now on, and is saved with its tick. It is
  /// then asked once, without a word, who it is ([isThere]): its name,
  /// its picture and what it can do. When it does not answer that, it
  /// stays as it is: that it speaks is proof enough, and the next search
  /// that began after it fell silent decides.
  ///
  /// Each file of a transfer says this again; when nothing changed,
  /// nothing is done.
  void heardFrom(Peer from, Uri? address) {
    final id = from.id;
    if (_disposed || !app.hasKey || id == app.settings.id) return;
    // The search under way may have looked before this.
    if (_search != null) _heardInSearch.add(id);
    final listed = _devices
        .where((device) => device.peer.id == id && !device.outdated)
        .firstOrNull;
    final was = listed ?? _lost[id]?.$1;
    final at =
        address ??
        was?.address ??
        targets.where((target) => target.id == id).firstOrNull?.address;
    // Nowhere to list it at: when it was last seen says that it spoke.
    if (at == null) return;
    _lost.remove(id);
    _lostInSearch.remove(id);
    if (listed != null &&
        listed.address == at &&
        listed.peer.name == from.name) {
      return;
    }
    app.events.deviceSpoke(from.name, at.host);
    final known = app.knownDevices[id];
    final now = FoundDevice(
      peer: from,
      address: at,
      folders: was?.folders ?? known?.folders ?? false,
      type: was?.type ?? known?.type ?? DeviceType.unknown,
      checks: was?.checks ?? known?.checks ?? false,
      // What it said of auto-sync stays said: a row made anew without it
      // would read "needs an update" where folders are set up.
      syncs: was?.syncs ?? false,
    );
    _devices = [
      for (final device in _devices)
        if (device.peer.id != id) device,
      now,
    ];
    if (now.folders) _keepsFolders.add(id);
    if (_draft case final draft?) draft.check?.retarget(_checkTargets(draft));
    // A send that looks for it goes where it spoke from.
    final chosen = targets;
    final place = chosen.indexWhere((device) => device.id == id);
    if (place >= 0 &&
        (chosen[place].address != at || chosen[place].name != from.name)) {
      unawaited(
        app
            .setTargets([
              for (final (i, device) in chosen.indexed)
                i == place ? _saved(now) : device,
            ])
            .catchError((Object _) {}),
      );
    }
    _changed();
    final ask = isThere;
    if (ask != null && address != null && _askingHeard.add(id)) {
      unawaited(_askHeard(ask, id, at));
    }
  }

  /// Asks the device with [id], which spoke from [at], who it is. An
  /// answer is the device as it is now; no answer changes nothing.
  Future<void> _askHeard(
    Future<FoundDevice?> Function(String id, Uri address) ask,
    String id,
    Uri at,
  ) async {
    final key = app.settings.key;
    FoundDevice? answer;
    try {
      answer = await ask(id, at);
    } on Object {
      answer = null;
    } finally {
      _askingHeard.remove(id);
    }
    if (answer == null || _disposed || app.settings.key != key) return;
    // Found somewhere else since, or gone: what a search said stands.
    final listed = _devices.any(
      (device) => device.peer.id == id && device.address == at,
    );
    if (!listed) return;
    final now = answer;
    _devices = [
      for (final device in _devices) device.peer.id == id ? now : device,
    ];
    if (now.folders) _keepsFolders.add(id);
    app.sawDevice(
      now.peer,
      type: now.type,
      folders: now.folders ? true : null,
      checks: now.checks ? true : null,
    );
    if (_draft case final draft?) draft.check?.retarget(_checkTargets(draft));
    _changed();
  }

  /// The device with [id] cannot be reached: a connection to it was
  /// refused or got no answer. Its row is offline from this moment (when
  /// it was last seen stays as it is, and so does its tick), and the
  /// devices are looked for again, without a word, so that it is online
  /// again as soon as it answers. Nothing for a device that is not
  /// listed as found.
  void _unreachable(String id) {
    final was = _devices
        .where((device) => device.peer.id == id && !device.outdated)
        .firstOrNull;
    if (was == null || _disposed) return;
    app.events.deviceOffline(was.peer.name, 'it did not answer');
    _lost[id] = (was, app.knownDevices[id]?.lastSeen);
    _devices = [
      for (final device in _devices)
        if (device.peer.id != id) device,
    ];
    // In the review it is a device that is checked when it connects.
    if (_draft case final draft?) draft.check?.retarget(_checkTargets(draft));
    if (_search != null) {
      _lostInSearch.add(id);
      if (!_searchOnceMore) _onceMoreQuietly = true;
      _searchOnceMore = true;
    } else if (app.hasKey) {
      _quiet = true;
      unawaited(search());
    }
    _changed();
  }

  /// The device with [id] answered: when it was taken for unreachable,
  /// it is listed as found again, as it was found before, at [address]
  /// when that is known.
  void _reached(String id, [Uri? address]) {
    _lostInSearch.remove(id);
    final was = _lost.remove(id)?.$1;
    if (was == null) return;
    app.events.deviceBack(was.peer.name, (address ?? was.address).host);
    _devices = [
      for (final other in _devices)
        if (other.peer.id != id) other,
      address == null || address == was.address
          ? was
          : FoundDevice(
              peer: was.peer,
              address: address,
              folders: was.folders,
              type: was.type,
              checks: was.checks,
              syncs: was.syncs,
            ),
    ];
    if (_draft case final draft?) draft.check?.retarget(_checkTargets(draft));
    _changed();
  }

  /// The ids of the devices that said, in a search of this run of the
  /// app, that they keep the folders of what they are sent
  /// ([FoundDevice.folders]). What a device of the circle said is also
  /// written down with it (`AppController.knownDevices`), so that it is
  /// known after a start, before any search has found the device.
  final _keepsFolders = <String>{};

  /// The rows of the list on the home screen: what the last search
  /// found, each chosen device it did not find, each device of the
  /// circle that was reached at some time (`AppController.knownDevices`),
  /// and each one touched since that search ended. Those that are online
  /// come first, then those that are offline; in each part, in the order
  /// they were first listed in.
  /// A device that is listed is found, or is the saved one, or the last
  /// one known by its id.
  ///
  /// Once the user has moved a device ([swapDevices]) the rows are in
  /// the order they gave, and a device that is new to it comes after the
  /// others. There too those that are offline come after those that are
  /// online (since 2026-12-25; before, whoever was there), but for the
  /// time between a move and the next opening of Home ([homeOpened]),
  /// when the rows stand exactly as they were put.
  List<DeviceChoice> get recipients {
    final rows = _ordered();
    if (_first.isEmpty) return rows;
    return [
      ...rows.where((row) => _first.contains(row.device.id)),
      ...rows.where((row) => !_first.contains(row.device.id)),
    ];
  }

  /// [recipients] before those of [homeOpened] are put first.
  List<DeviceChoice> _ordered() {
    final chosen = targets;
    final found = devices;
    final reached = app.knownDevices;
    final listed = <String>[
      for (final device in found) device.peer.id,
      for (final device in chosen) device.id,
      ...reached.keys,
      ..._touched,
    ];
    final rows = <String, DeviceChoice>{};
    final searched = _searched && _searchedWith == app.settings.key;
    for (final id in listed) {
      if (rows.containsKey(id)) continue;
      final foundOne = found.where((d) => d.peer.id == id).firstOrNull;
      final saved = chosen.where((t) => t.id == id).firstOrNull;
      final before = reached[id];
      final device = foundOne != null
          ? _saved(foundOne)
          : saved ??
                _known[id] ??
                (before == null
                    ? null
                    : SavedDevice(id: id, name: before.name));
      if (device == null) continue;
      _known[id] = device;
      rows[id] = DeviceChoice(
        device,
        found: foundOne != null,
        chosen: saved != null,
        outdated: foundOne?.outdated ?? false,
        searched: searched,
        lastSeen: before?.lastSeen,
        // What it says now; else what it last said, by its id.
        type: foundOne != null && foundOne.type != DeviceType.unknown
            ? foundOne.type
            : (before?.type ?? DeviceType.unknown),
      );
    }
    _order.removeWhere((id) => !rows.containsKey(id));
    for (final id in rows.keys) {
      if (!_order.contains(id)) _order.add(id);
    }
    final inOrder = [for (final id in _order) rows[id]!];
    // The user's own order, once they gave one; who is not in it yet
    // comes last. Right after a move it is shown as it was put.
    final own = app.deviceOrder;
    if (own != null) {
      final placed = <String>{};
      final theirs = [
        for (final id in own)
          if (rows.containsKey(id) && placed.add(id)) rows[id]!,
        for (final row in inOrder)
          if (placed.add(row.device.id)) row,
      ];
      if (_asPut) return theirs;
      return [
        ...theirs.where((row) => row.online),
        ...theirs.where((row) => !row.online),
      ];
    }
    return [
      ...inOrder.where((row) => row.online),
      ...inOrder.where((row) => !row.online),
    ];
  }

  /// The devices that were ticked when Home last opened ([homeOpened]):
  /// they stand first in [recipients] until it opens again or a device
  /// is moved. In memory only.
  Set<String> _first = const {};

  /// Whether a device was moved since Home last opened: until it opens
  /// again the rows stand as they were put, and no device goes after
  /// the others for not being there. In memory only.
  bool _asPut = false;

  /// Home has opened: the app started, came back to the screen, or a
  /// page over Home closed. The devices ticked now stand first in
  /// [recipients], each part in its order, so that those a send goes to
  /// are in view. A tick or untick until the next opening moves nobody:
  /// no tile jumps from under a finger. [quiet]: nobody is told, for
  /// the list that asks while it is being built and is built after.
  void homeOpened({bool quiet = false}) {
    if (_disposed) return;
    final ticked = {for (final target in targets) target.id};
    if (ticked.isEmpty && _first.isEmpty && !_asPut) return;
    _first = ticked;
    _asPut = false;
    if (!quiet) _changed();
  }

  /// Whether the user has given the devices an order of their own
  /// ([swapDevices]): from then on [recipients] is in it.
  bool get hasDeviceOrder => app.deviceOrder != null;

  /// What names the circle whose devices are listed: a move that began
  /// under one and ends under another is refused ([swapDevices]).
  String? get orderGroup => app.tag;

  /// What the line under the devices says of the last move: that it was
  /// saved (and can be undone), or that it could not be. `null` when
  /// there is nothing to say.
  OrderNotice? get orderNotice => _orderNotice;
  OrderNotice? _orderNotice;

  /// Whether Home is choosing two devices to exchange by tapping them
  /// ([beginReorder]). In memory only.
  bool get reordering => _reordering;
  bool _reordering = false;

  /// Home starts choosing two devices by tapping. Nothing with fewer
  /// than two devices listed.
  void beginReorder() {
    if (_disposed || _reordering || !app.hasKey) return;
    if (recipients.length < 2) return;
    _reordering = true;
    _changed();
  }

  /// Home is done choosing.
  void endReorder() {
    if (!_reordering) return;
    _reordering = false;
    _changed();
  }

  /// The devices [a] and [b] of the list exchange their places, and the
  /// order is saved at once, on this device, for this circle. Nothing
  /// else changes: not the ticks, not [targets], not what is being
  /// reviewed or sent, and nothing is said to any device.
  ///
  /// The first move writes down the list as it stands, with the two
  /// exchanged; [shown] is the order of the ids as the user saw them
  /// when it differs from [recipients] (a list that was held still while
  /// a tile was dragged). [group] is the [orderGroup] the move began
  /// under.
  ///
  /// `true` when it is saved: [orderNotice] then offers to undo it.
  /// `false`, and nothing written, for a device that is not listed (any
  /// more), for a move that began in another circle, and when the order
  /// could not be written: only then [orderNotice] says so, and the list
  /// stays as it was.
  bool swapDevices(String a, String b, {List<String>? shown, String? group}) {
    final done = _swap(a, b, shown: shown, group: group);
    if (done == null) return false;
    _orderNotice = OrderNotice(a, b, saved: done);
    _changed();
    return done;
  }

  /// Makes the move and saves it: `true` when saved, `false` when it
  /// could not be written, `null` when there was nothing to do.
  bool? _swap(String a, String b, {List<String>? shown, String? group}) {
    if (_disposed || a == b) return null;
    final circle = orderGroup;
    if (circle == null || (group != null && group != circle)) return null;
    final listed = [for (final row in recipients) row.device.id];
    if (!listed.contains(a) || !listed.contains(b)) return null;
    final seen = <String>{};
    final visible = [
      for (final id in shown ?? const <String>[])
        if (listed.contains(id) && seen.add(id)) id,
      for (final id in listed)
        if (seen.add(id)) id,
    ];
    final i = visible.indexOf(a);
    final j = visible.indexOf(b);
    visible[i] = b;
    visible[j] = a;
    // An id of the saved order that is not listed right now keeps its
    // place among the others.
    final next = <String>[];
    var at = 0;
    for (final id in app.deviceOrder ?? const <String>[]) {
      if (!listed.contains(id)) {
        next.add(id);
      } else if (at < visible.length) {
        next.add(visible[at++]);
      }
    }
    next.addAll(visible.skip(at));
    final saved = app.saveDeviceOrder(next);
    // The order saved is the one that was seen: a moved device stays
    // where it was put, ticked or not.
    if (saved) {
      _first = const {};
      _asPut = true;
    }
    return saved;
  }

  bool _listed(String id) => recipients.any((row) => row.device.id == id);

  /// Takes back the move [orderNotice] tells of: the two exchange their
  /// places again, where they stand now. Devices that were listed since
  /// stay where they are. `false` when nothing was taken back: there is
  /// no such move, one of the two is not listed any more, or it could
  /// not be written ([orderNotice] then says so, and [retryOrder] tries
  /// the way back again).
  bool undoOrder() {
    final notice = _orderNotice;
    if (notice == null || !notice.saved) return false;
    final done = _swap(notice.a, notice.b);
    _orderNotice = done == false
        ? OrderNotice(notice.a, notice.b, saved: false, back: true)
        : null;
    _changed();
    return done ?? false;
  }

  /// Tries the move that could not be written once more, if both devices
  /// are still listed; else the notice goes. After a move it can be
  /// undone; after an Undo there is nothing more to say.
  bool retryOrder() {
    final notice = _orderNotice;
    if (notice == null || notice.saved) return false;
    if (!_listed(notice.a) || !_listed(notice.b)) {
      _orderNotice = null;
      _changed();
      return false;
    }
    final done = _swap(notice.a, notice.b);
    if (done != false) {
      _orderNotice = done == true && !notice.back
          ? OrderNotice(notice.a, notice.b, saved: true)
          : null;
    }
    _changed();
    return done ?? false;
  }

  /// The user let go of what [orderNotice] says. The order stays as it
  /// was last saved.
  void dismissOrderNotice() {
    if (_orderNotice == null) return;
    _orderNotice = null;
    _changed();
  }

  /// The time of the line that offered to undo [notice] ran out. A line
  /// that came after it stays, and so does one that says the order could
  /// not be saved: that one waits for an answer.
  void orderNoticeExpired(OrderNotice notice) {
    if (!identical(_orderNotice, notice) || !notice.saved) return;
    _orderNotice = null;
    _changed();
  }

  /// The devices that are written down since the user gave their order
  /// are written into it, after the others: they stay last after a
  /// start too. An order that cannot be written now is tried again when
  /// there is another device to add.
  void _orderGrows() {
    final own = app.deviceOrder;
    if (own == null) return;
    final fresh = [
      for (final id in app.knownDevices.keys)
        if (!own.contains(id)) id,
    ];
    if (fresh.isEmpty) return;
    final mark = fresh.join(' ');
    if (mark == _orderRefused) return;
    _orderRefused = app.saveDeviceOrder([...own, ...fresh]) ? null : mark;
  }

  String? _orderRefused;

  /// How many of the listed devices are ticked.
  int get selectedCount => recipients.where((row) => row.chosen).length;

  /// How many of the listed devices are there now.
  int get onlineCount => recipients.where((row) => row.online).length;

  /// How many of the listed devices are not there now.
  int get offlineCount => recipients.where((row) => !row.online).length;

  /// Ticks or unticks the listed device with this [id], and saves it at
  /// once, in the order of the rows. Sends that exist keep the devices
  /// they were made with. An outdated device is not ticked; one that is
  /// ticked from before is unticked.
  Future<void> toggle(String id) async {
    final rows = recipients;
    final row = rows.where((row) => row.device.id == id).firstOrNull;
    if (row == null || !row.selectable) return;
    _touched.add(id);
    await app.setTargets([
      for (final row in rows)
        if (row.device.id == id ? !row.chosen : row.chosen) row.device,
    ]);
    _changed();
    // Ticked just now: it is asked at once whether it is there.
    if (!row.chosen) checkChosen(only: id);
    _searchAfterTouch();
  }

  Timer? _touchSearch;

  /// The user ticked or unticked something: the list may be old (a
  /// phone whose Wi-Fi was switched off is still listed as there), so
  /// the devices are looked for again, without a word,
  /// [touchSearchAfter] after the last tap. Not at once: a search that
  /// ends sorts the rows anew, and they must not move under the finger.
  void _searchAfterTouch() {
    _touchSearch?.cancel();
    if (_disposed) return;
    _touchSearch = Timer(touchSearchAfter, () {
      _touchSearch = null;
      if (_disposed || !app.hasKey) return;
      // A search that is under way looked before the taps: one more.
      if (_search != null) {
        if (!_searchOnceMore) _onceMoreQuietly = true;
        _searchOnceMore = true;
        return;
      }
      _quiet = true;
      unawaited(search());
    });
  }

  /// Unticks every device, and saves that at once. Sends that exist keep
  /// the devices they were made with.
  Future<void> clearAll() async {
    if (targets.isEmpty) return;
    _touched.addAll(targets.map((device) => device.id));
    await app.setTargets(const []);
    _changed();
    _searchAfterTouch();
  }

  /// Ticks every listed device but the outdated ones, those that are
  /// offline too, and saves that at once. An outdated one that is ticked
  /// from before stays so.
  Future<void> selectAll() async {
    final rows = [
      for (final row in recipients)
        if (row.selectable) row,
    ];
    _touched.addAll(rows.map((row) => row.device.id));
    await app.setTargets([for (final row in rows) row.device]);
    _changed();
    _searchAfterTouch();
  }

  /// The text of the last "Send text" that didn't arrive, to offer again.
  String? get unsentText => _unsentText;

  /// Whether a send is in front: it is looking for its device for the
  /// first time, is asked about there, or travels. Sends that only wait
  /// don't count.
  bool get running => _front != null;

  /// How far the files of the send in front are, how fast they go and how
  /// long they still take; `null` when no files are going out.
  Transfer? get progress => _progress;

  /// Stops the send in front, wherever it stands. The file that is going
  /// out is dropped by the receiver; the files that went through stay
  /// there. Of a send to several devices everything that is not over
  /// stops with it: the devices that have not had their turn, and those
  /// that are waited for. What else waits goes on waiting. Nothing when
  /// no send is in front.
  void cancel() {
    final front = _front;
    if (front != null) _stop(front.group);
  }

  void _appChanged() {
    final key = app.settings.key;
    if (key != _seenKey) {
      _seenKey = key;
      // What was said of the old circle's order, or begun in it, is over.
      _orderNotice = null;
      _reordering = false;
      _orderRefused = null;
      _newKey(key);
    }
    _orderGrows();
    _keyChanged();
    // Something of a device that was taken for unreachable got here
    // since (its files arrived): it is there.
    for (final id in [..._lost.keys]) {
      final seen = app.knownDevices[id]?.lastSeen;
      if (seen != null && seen != _lost[id]?.$2) _reached(id);
    }
    // Add another device was closed: the device that was just added is on the
    // network now, so the list looks for it by itself. A search that is
    // under way may have looked before it joined; another follows it.
    final adding = app.adding != null;
    if (_wasAdding && !adding && key != null && !_disposed) {
      if (_search == null) {
        unawaited(search());
      } else {
        _searchOnceMore = true;
      }
    }
    _wasAdding = adding;
  }

  /// Whether **Add another device** was open at the app's last change.
  bool _wasAdding = false;

  /// Whether the search under way is followed by one more.
  bool _searchOnceMore = false;

  /// This device has [key] now: its first (Set up my first device), the
  /// one it was handed (joining) or a new one (Reset encryption). What was found
  /// with another key, or with none, is not shown as found any more, and
  /// a search with this one starts at once; a search under way with
  /// another key starts again. The ticks are the app's to clear, with
  /// what was known of the old circle's devices (`AppController`); the
  /// rows that were only kept here go with them.
  void _newKey(String? key) {
    if (_searched && _searchedWith == key) return;
    _devices = const [];
    _lost.clear();
    _lostInSearch.clear();
    _heardInSearch.clear();
    _touched.clear();
    _known.clear();
    _keepsFolders.clear();
    // Until a search with this key has ended, nothing is "not found": a
    // key that goes back (its save failed) would otherwise show what that
    // key found as missing.
    _searched = false;
    _changed();
    if (key == null) return;
    if (_search == null) {
      unawaited(search());
    } else if (_searchKey != key) {
      final cut = _cut;
      if (cut != null && !cut.isCompleted) cut.complete();
    }
  }

  /// This device's key changed (Reset encryption, or it was added to other
  /// devices) while a try was under way: the try stops, as with Cancel.
  /// It was made under the old key and may be going to a device that only
  /// the old key reaches, the very one that was lost. What waits is tried
  /// again under the new key.
  void _keyChanged() {
    if (_trying == null || app.settings.key == _triedWith) return;
    _keyStopped = true;
    _cancel?.cancel();
  }

  /// Ends every send of [group] that is not over.
  void _stop(_Group group) {
    final open = [
      for (final send in group.sends)
        if (!send.ended) send,
    ];
    if (open.isEmpty) return;
    final trying = _trying;
    // A try that is under way for one of them is stopped.
    if (trying != null && open.contains(trying)) _cancel?.cancel();
    // The oldest last: with one device its line is the one that stays.
    for (final send in open.reversed) {
      // The send in front that is being tried ends when its try comes
      // back, which knows how much of it went. A try that shows nothing
      // finds its send gone when it comes back; and a send in front
      // whose turn has not come yet (a try for another device is still
      // ending) has nothing to stop, it just never starts.
      if (send == trying && send == _front) continue;
      _finish(send, _resultOf(send, SendEnd.cancelled));
    }
    _wakeUp();
  }

  /// The sends that wait for their devices; `null` when none does.
  Waiting? get waiting => _waitingOf([
    for (final send in _queue)
      if (send != _front) send,
  ]);

  /// Those of the sends that wait which are no part of the send in front:
  /// what home shows as waiting beside it. The devices of the send in
  /// front that still wait are said with that send. `null` when there is
  /// none.
  Waiting? get waitingApart => _waitingOf(_apart);

  List<_Send> get _apart => [
    for (final send in _queue)
      if (send != _front && send.group != _front?.group) send,
  ];

  /// The oldest send that waits apart from the send in front: what
  /// [showWaiting] opens.
  _Group? get _waitingFiles => _apart.firstOrNull?.group;

  /// Whether [showWaiting] would open anything.
  bool get canShowWaiting {
    if (_draft != null) return false;
    final group = _waitingFiles;
    return group != null && group != _shown;
  }

  /// Opens the page of the oldest send that waits apart from the send in
  /// front. Nothing while a list of chosen files is shown.
  void showWaiting() {
    final group = _waitingFiles;
    if (!canShowWaiting || group == null) return;
    _shown = group;
    _wanting.remove(group);
    _changed();
  }

  Waiting? _waitingOf(List<_Send> waits) {
    if (waits.isEmpty) return null;
    final ids = {for (final send in waits) send.target.id};
    final groups = {for (final send in waits) send.group};
    final soonest = waits
        .map((send) => send.until)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final left = soonest.difference(now());
    return Waiting(
      targets: {for (final send in waits) send.target.name}.toList(),
      // What the user sent with one Send counts once, however many of
      // its devices are waited for.
      count: groups.length,
      left: left.isNegative ? Duration.zero : left,
      since: waits.first.made,
      busy: {
        for (final send in waits)
          if (_away[send.target.id]?.end == SendEnd.busy) send.target.name,
      }.toList(),
      vpn: ids.any((id) => _away[id]?.vpn ?? false),
      // Not a device that is waited for itself, whatever another send
      // gave it: the line would say both of it.
      have: {
        for (final group in groups)
          for (final send in group.sends)
            if (send.ended && send.ok && !ids.contains(send.target.id))
              send.target.name,
      }.toList(),
    );
  }

  /// Gives up everything that waits. The send in front, if there is one,
  /// goes on.
  void cancelWaiting() {
    final waits = [
      for (final send in _queue)
        if (send != _front) send,
    ];
    if (waits.isEmpty) return;
    // A try that shows nothing is of a send that waits: it is stopped,
    // and finds its send gone when it comes back.
    if (_front == null) _cancel?.cancel();
    // The oldest last: its line is the one that stays on the screen.
    for (final send in waits.reversed) {
      _finish(send, _resultOf(send, SendEnd.cancelled));
    }
    _wakeUp();
  }

  /// What the popup of a send shows, or `null` when there is none: the
  /// list of the files that were chosen, until they are sent or given
  /// up; after that what they became, until it is closed: one send, or
  /// the sends to several devices as one. A send that is over stays, also
  /// one that went well: its page says so until **Done**.
  ///
  /// A popup that was closed opens again by itself only when a send that
  /// waited reaches its device; and by [showCurrent].
  SendView? get shown {
    final draft = _draft;
    if (draft != null) {
      return SendView(
        targets: [for (final device in draft.targets) device.name],
        files: [
          for (final (i, picked) in draft.files.indexed)
            FileView(
              name: fileName(picked.file),
              bytes: draft.sizes[i],
              folder: picked.folder,
              index: i,
              modified: draft.dates[i],
              source: picked.file.path,
            ),
        ],
        phase: SendPhase.choosing,
        check: draft.check?.view(sourcesChanged: draft.changed),
        draft: draft,
        retryOf: draft.retryOf,
        awaited: _awaited(draft),
        source: draft.source,
        mayLoseFolders: draft.files.any((picked) => picked.folder != null)
            ? [
                for (final device in draft.targets)
                  if (!_keepsFolders.contains(device.id) &&
                      app.knownDevices[device.id]?.folders != true)
                    device.name,
              ]
            : const [],
      );
    }
    final group = _shown;
    return group == null ? null : _viewOf(group);
  }

  /// The devices a retry from the history waits for: those of [draft]
  /// that the last search did not find. None for any other list.
  List<String> _awaited(_Draft draft) {
    if (draft.retryOf == null) return const [];
    return [
      for (final device in draft.targets)
        if (!_devices.any((d) => d.peer.id == device.id && !d.outdated))
          device.name,
    ];
  }

  SendView _viewOf(_Group group) => group.sends.length == 1
      ? _viewOfOne(group.sends.single)
      : _viewOfSeveral(group);

  /// The send in front as its page would show it, whether that page is
  /// shown or put away; `null` when no send is in front. Sends that only
  /// wait are [waiting].
  SendView? get active {
    final front = _front;
    return front == null ? null : _viewOf(front.group);
  }

  /// The last send that ended, files or a text, as its page shows it,
  /// until the next one ends.
  SendView? get latest {
    final group = _latest;
    return group == null ? null : _viewOf(group);
  }

  /// Whether [showLatest] would open anything: the page of the last send
  /// is not shown, and no list of chosen files is.
  bool get canShowLatest {
    final group = _latest;
    return group != null && _draft == null && group != _shown;
  }

  /// Opens the page of the last send that ended. It stays until it is
  /// closed: nothing closes it by itself.
  void showLatest() {
    final group = _latest;
    if (!canShowLatest || group == null) return;
    _shown = group;
    _wanting.remove(group);
    _changed();
  }

  /// The last send that ended with something unsent, files or a text,
  /// until it was looked at: its page was opened (or stood open when it
  /// ended) and was closed, or [dismissUndelivered]. A later send that went
  /// well does not take it away; a later one that did not takes its
  /// place.
  SendView? get undelivered {
    final group = _unreviewed;
    return group == null ? null : _viewOf(group);
  }

  /// Whether [showUndelivered] would open anything: its page is not
  /// shown, and no list of chosen files is.
  bool get canShowUndelivered {
    final group = _unreviewed;
    return group != null && _draft == null && group != _shown;
  }

  /// Opens the page of [undelivered]. It stays until it is closed, and with
  /// that it was looked at.
  void showUndelivered() {
    final group = _unreviewed;
    if (!canShowUndelivered || group == null) return;
    _shown = group;
    _wanting.remove(group);
    _changed();
  }

  /// [undelivered] was looked at some other way.
  void dismissUndelivered() {
    if (_unreviewed == null) return;
    _unreviewed = null;
    _changed();
  }

  /// What was said with no send behind it (a text too long, a folder
  /// with nothing to send), until [dismissNotice] or the next send.
  String? get notice => _notice?.call(app.strings);

  void dismissNotice() {
    if (_notice == null) return;
    _notice = null;
    _changed();
  }

  SendView _viewOfOne(_Send send) {
    return SendView(
      targets: [send.target.name],
      files: [for (final row in send.rows) row.view],
      phase: send.ended
          ? SendPhase.over
          : send == _front
          ? SendPhase.underWay
          : SendPhase.waiting,
      ok: send.ok,
      devices: [_rowOf(send, send == _front ? send : null)],
      kind: send.kind,
      ended: send.group.endedAt,
      id: send.group,
      text: send.group.text,
      resending: send.group.resending,
      canResend: _canResend(send.group),
    );
  }

  /// How long [send] still waits for its device; never less than nothing.
  Duration _left(_Send send) {
    final left = send.until.difference(now());
    return left.isNegative ? Duration.zero : left;
  }

  /// One device of a send as the page shows it: over with how it went,
  /// the one in [front] with the step it is at, or waiting: for its turn,
  /// or for a device that is away.
  DeviceView _rowOf(_Send send, _Send? front) {
    final name = send.target.name;
    final id = send.target.id;
    // Found with version 1 by the last search: it is never reached.
    final outdated = _devices.any((d) => d.peer.id == id && d.outdated);
    final files = [for (final row in send.rows) row.view];
    if (send.ended) {
      return DeviceView(
        id: id,
        files: files,
        name: name,
        stage: send.ok ? DeviceStage.sent : DeviceStage.failed,
        line: _Group.brief(send),
        result: send.result,
        outdated: outdated,
        nothingToSend: send.idle,
      );
    }
    final resending = send.only != null;
    if (send == front) {
      return DeviceView(
        id: id,
        files: files,
        name: name,
        stage: DeviceStage.underWay,
        step: _stage,
        progress: _progress,
        outdated: outdated,
        resending: resending,
        checking: identical(_checkingAtStart, send),
      );
    }
    final away = _away[id];
    if (away == null) {
      return DeviceView(
        id: id,
        files: files,
        name: name,
        stage: DeviceStage.waiting,
        outdated: outdated,
        resending: resending,
      );
    }
    final left = _left(send);
    final busy = away.end == SendEnd.busy;
    return DeviceView(
      id: id,
      files: files,
      name: name,
      stage: DeviceStage.waiting,
      away: true,
      busy: busy,
      left: left,
      outdated: outdated,
      resending: resending,
    );
  }

  /// The sends of [group], to several devices, as one: each device with
  /// how it stands, and the files of the device that is being sent to.
  SendView _viewOfSeveral(_Group group) {
    final names = [for (final send in group.sends) send.target.name];
    final front = group.sends.where((send) => send == _front).firstOrNull;
    final devices = [for (final send in group.sends) _rowOf(send, front)];
    final kind = group.kind;
    // The files as a plain list: which of them a device has, or misses,
    // is said in that device's row.
    List<FileView> plain(_Send send) => [
      for (final row in send.rows)
        FileView(
          name: row.name,
          bytes: row.bytes,
          folder: row.folder,
          index: row.index,
        ),
    ];
    if (group.ended) {
      final first = group.sends.first;
      return SendView(
        targets: names,
        devices: devices,
        files: group.ok
            ? [for (final row in first.rows) row.view]
            : plain(first),
        phase: SendPhase.over,
        ok: group.ok,
        kind: kind,
        ended: group.endedAt,
        id: group,
        text: group.text,
        canResend: _canResend(group),
      );
    }
    if (front != null) {
      return SendView(
        targets: names,
        devices: devices,
        files: [for (final row in front.rows) row.view],
        phase: SendPhase.underWay,
        kind: kind,
        id: group,
        text: group.text,
        resending: group.resending,
      );
    }
    final open = [
      for (final send in group.sends)
        if (!send.ended) send,
    ];
    return SendView(
      targets: names,
      devices: devices,
      files: plain(open.first),
      phase: SendPhase.waiting,
      kind: kind,
      id: group,
      text: group.text,
      resending: group.resending,
    );
  }

  void _onShared() => unawaited(takeShared());

  /// From now on, what another app hands over is taken when the system
  /// says so, and what waits already is taken at once: also what the app
  /// was started with. Called when the app has started, not before: the
  /// system may speak of a share before the settings are read, and a
  /// share taken then would find no key and no ticked device.
  void listenForShared() {
    if (_disposed) return;
    app.shell.onShared = _onShared;
    _onShared();
  }

  /// Takes what another app handed over to be sent, if there is anything
  /// ([Shell.takeShared]), and puts it where the user goes on with it
  /// ([share]): [listenForShared] calls it.
  Future<void> takeShared() async {
    if (_disposed) return;
    final shared = await app.shell.takeShared(app.strings);
    if (shared != null) await share(shared);
  }

  /// What another app handed over waits on Home here, until the user
  /// says where it goes ([reviewHeld]) or lets go of it ([dropHeld]):
  /// Home shows it in place of the cards. `null` when nothing waits.
  /// Files whose review was left without sending wait here again
  /// ([closeShown]).
  Held? get held => _held;

  /// A text another app handed over that the box for texts should open
  /// with now; the screen takes it with [takeSharedText].
  String? get sharedText => _sharedText;

  /// Whether the user can go on from here with what another app handed
  /// over: this device has its key, a device that can be sent to is
  /// ticked, no send is under way (as for the cards of Home), and no
  /// other list is being reviewed.
  bool get _canTakeShared =>
      app.hasKey && sendable.isNotEmpty && !running && _draft == null;

  /// Whether **Review** of what is held does something now.
  bool get canReviewHeld => _held != null && _canTakeShared;

  /// Puts [shared] where the user goes on with it. Nothing is sent by
  /// it. Files are listed for review at once when that is possible
  /// ([canReviewHeld] says when), and a text asks for the box for texts
  /// ([sharedText]); otherwise it is held ([held]): with no device
  /// ticked, before this device has its key, while a send is under way,
  /// and while another list is reviewed, which is left as it is. What
  /// was held before gives way, and its copies are deleted.
  Future<void> share(Shared shared) async {
    final text = shared.text;
    if (_disposed) return _deleteCopies(shared.files);
    if (shared.emptyFolder) return nothingInFolder();
    if (shared.files.isEmpty && (text == null || text.trim().isEmpty)) return;
    // The ticked devices are asked whether they are there, meanwhile.
    checkChosen();
    _letGoOfHeld();
    _sharedText = null;
    if (shared.files.isEmpty) {
      if (_canTakeShared) {
        _sharedText = text;
      } else {
        _held = Held(text: text);
      }
      return _changed();
    }
    if (_canTakeShared) {
      return prepare(shared.files, from: PickSource.shared);
    }
    var bytes = 0;
    for (final picked in shared.files) {
      bytes += _sizeNow(picked.file);
    }
    _held = Held(files: [...shared.files], bytes: bytes);
    _changed();
  }

  /// **Review** of what is held: its files are listed for review
  /// ([prepare]), its text asks for the box for texts ([sharedText]).
  /// Nothing while [canReviewHeld] is not.
  Future<void> reviewHeld() async {
    final held = _held;
    if (held == null || !canReviewHeld) return;
    checkChosen();
    _held = null;
    if (held.text case final text?) {
      _sharedText = text;
      return _changed();
    }
    await prepare(held.files, from: PickSource.shared);
    // Whatever became of them, they are not held any more.
    _changed();
  }

  /// **Cancel** of what is held: it is let go, and the copies that were
  /// made of it for sending are deleted.
  void dropHeld() {
    if (_held == null) return;
    _letGoOfHeld();
    _changed();
  }

  void _letGoOfHeld() {
    final held = _held;
    _held = null;
    if (held != null) _deleteCopies(held.files);
  }

  /// The screen takes the text that asks for the box for texts: it is
  /// given once.
  String? takeSharedText() {
    final text = _sharedText;
    _sharedText = null;
    return text;
  }

  /// The box for texts cannot open now (it is open with another text):
  /// the text that asked for it is held instead.
  void holdSharedText() {
    final text = _sharedText;
    if (text == null) return;
    _sharedText = null;
    _letGoOfHeld();
    _held = Held(text: text);
    _changed();
  }

  /// The folder each file lies in that was picked with a folder, by the
  /// file's path: a send says it to the other device with the file.
  final _folders = <String, String>{};

  /// Keeps where the files of [picked] lie; one picked alone lies nowhere,
  /// whatever it was picked with before.
  void _noteFolders(List<PickedFile> picked) {
    for (final one in picked) {
      final folder = one.folder;
      if (folder == null) {
        _folders.remove(one.file.path);
      } else {
        _folders[one.file.path] = folder;
      }
    }
  }

  /// When [picked] was last changed, for the review: what its chooser
  /// said of it; else what the file says, unless it is a copy made for
  /// sending, whose time is that of the copying. `null` where nothing
  /// certain is known.
  static Future<DateTime?> _changedAt(PickedFile picked) async {
    if (picked.modified case final told?) return told;
    if (picked.temporary) return null;
    try {
      return await picked.file.lastModified();
    } on FileSystemException {
      return null;
    }
  }

  /// Lists [picked] for the devices that are chosen, for the user to
  /// look at: nothing is sent before [sendPrepared]. A list that is
  /// already shown gives way to this one.
  ///
  /// [from] is what they were chosen with, for the review to open the
  /// same chooser again.
  ///
  /// With [to] the list is for those devices and not for the chosen
  /// ones, which stay as they are: a retry from the history, which names
  /// with [retryOf] the operation it tries again. What comes of it is a
  /// send like any other, and a record of its own.
  Future<void> prepare(
    List<PickedFile> picked, {
    PickSource from = PickSource.files,
    List<SavedDevice>? to,
    int? retryOf,
  }) async {
    if (picked.isEmpty) return;
    _noteFolders(picked);
    final chosen = to ?? targets;
    if (chosen.isEmpty || _disposed) {
      _deleteCopies(picked);
      if (!_disposed) _noTarget();
      return;
    }
    final sizes = <int>[];
    final dates = <DateTime?>[];
    for (final file in picked) {
      try {
        sizes.add(await file.file.length());
      } on FileSystemException {
        // Gone since it was picked: it will not go, and says so then.
        sizes.add(0);
      }
      dates.add(await _changedAt(file));
    }
    if (_disposed) return _deleteCopies(picked);
    final old = _draft;
    if (old != null) {
      old.check?.cancel();
      _deleteCopies(old.files);
    }
    final draft = _draft = _Draft([...chosen], [...picked], sizes, dates, from)
      ..retryOf = retryOf;
    _startCheck(draft);
    if (_awaited(draft).isNotEmpty) _lookForAwaited();
    _changed();
  }

  /// Other devices for the list that is reviewed, chosen on its page:
  /// the same files (and the copies made of them for sending) in a list
  /// for [devices], which is checked anew. The ticks on Home follow, so
  /// that what is chosen is the same everywhere. Nothing with no device:
  /// a list goes to one at least.
  Future<void> changeDraftTargets(List<SavedDevice> devices) async {
    final old = _draft;
    if (old == null || devices.isEmpty || _disposed) return;
    old.check?.cancel();
    final draft = _draft =
        _Draft([...devices], old.files, old.sizes, old.dates, old.source)
          ..retryOf = old.retryOf
          ..whole = old.whole;
    _startCheck(draft);
    if (_awaited(draft).isNotEmpty) _lookForAwaited();
    // Whether they are there is asked now, as on a tick.
    checkChosen();
    _changed();
    // Written down last: the page has its list at once.
    await app.setTargets([...devices]);
  }

  /// The devices of [draft] as the check needs to know them now: where
  /// the last search found each, and whether it said it can check.
  List<CheckTarget> _checkTargets(_Draft draft) => [
    for (final device in draft.targets)
      () {
        final found = _devices
            .where((d) => d.peer.id == device.id && !d.outdated)
            .firstOrNull;
        return CheckTarget(
          id: device.id,
          name: found?.peer.name ?? device.name,
          base: found?.address,
          canCheck: found?.checks ?? false,
        );
      }(),
  ];

  /// Starts the check of [draft] anew: for the files it has now, with
  /// every choice of copies off. What an earlier check of it still hears
  /// is thrown away. Nothing without a [checker].
  void _startCheck(_Draft draft) {
    draft.check?.cancel();
    draft.check = null;
    final net = checker;
    if (net == null || _disposed) return;
    draft.check = DuplicateCheck(
      net: net,
      digests: _digests,
      sources: [
        for (final (i, picked) in draft.files.indexed)
          CheckSource(
            i,
            picked.file,
            fileName(picked.file),
            draft.sizes[i],
            folder: picked.folder,
          ),
      ],
      targets: _checkTargets(draft),
      onChanged: () {
        if (identical(_draft, draft)) _changed();
      },
      // One quick question says whether it is the device that is gone.
      onUnreachable: (id) => unawaited(_askWhetherThere(id)),
    )..start();
  }

  /// The user's choice for the device [id] of the list that is
  /// reviewed: send the files it already has once more, as copies
  /// ([on]), or skip them. Off after every check. Nothing is sent by it.
  void setCopies(String id, bool on) => _draft?.check?.setCopies(id, on);

  /// Asks again about the files of the list that could not be checked,
  /// on the device [id] or on every device that has some. Nothing is
  /// sent by it, and every choice of copies of a device that is asked
  /// again is off afterwards.
  void retryCheck([String? id]) => _draft?.check?.retry(id);

  /// **Send** of a list that was checked: what the check found and the
  /// user chose becomes a send for each device that something goes to.
  /// For each device, the files it does not have are sent; the files it
  /// has are skipped, or, with copies on, sent once more and marked as
  /// copies; a device with nothing to do is asked nothing. A device
  /// that cannot check gets everything, as ever; one that was not there
  /// is checked when the send to it starts.
  ///
  /// Nothing happens while a device is being asked or has files that
  /// could not be checked ([Confirmed.notReady]); and, for a list made
  /// from the history ([prepare] with `retryOf`), while one of its
  /// devices is not there. A file that changed on
  /// this device since it was read is checked again first, and nothing
  /// is sent ([Confirmed.changed]). A second call finds no list.
  /// Without a check it is [sendPrepared].
  Confirmed confirmChecked() {
    final draft = _draft;
    if (draft == null || draft.files.isEmpty || _disposed) {
      return Confirmed.none;
    }
    // A retry from the history goes to a device that is there.
    if (_awaited(draft).isNotEmpty) return Confirmed.notReady;
    final check = draft.check;
    if (check == null) {
      unawaited(sendPrepared());
      return Confirmed.sent;
    }
    final view = check.view();
    if (!view.canConfirm) return Confirmed.notReady;
    if (check.sourcesChanged) {
      for (final (i, picked) in draft.files.indexed) {
        draft.sizes[i] = _sizeNow(picked.file);
        // What was read of a file that is another now is let go.
        if (_digests.changed(picked.file)) _digests.forget(picked.file);
      }
      draft.changed = true;
      _startCheck(draft);
      _changed();
      return Confirmed.changed;
    }
    check.cancel();
    _draft = null;
    final files = draft.files;
    if (view.nothingToDo) {
      // Everything is everywhere already: no send, no request.
      _deleteCopies(files);
      final under = _shown;
      if (under != null && under.ended && under.ok) _shown = null;
      _showNext();
      _changed();
      return Confirmed.nothing;
    }
    final known = {for (final device in targets) device.id: device};
    final group = _enqueue(
      [for (final picked in files) picked.file],
      OfferKind.files,
      sizes: draft.sizes,
      to: [for (final device in draft.targets) known[device.id] ?? device],
      show: true,
      copies: files,
      checked: view,
      retryOf: draft.retryOf,
    );
    if (group == null) {
      _deleteCopies(files);
      _changed();
      return Confirmed.none;
    }
    return Confirmed.sent;
  }

  /// The folder of the list that is reviewed, when the list is exactly
  /// one folder as it was picked, lying where the app can read it again
  /// by itself ([wholeFolderOf]): the folder **Auto-sync this folder**
  /// is offered for. `null` for loose files, for a list a file was taken
  /// out of, and for copies made for the send.
  String? get draftFolder {
    final draft = _draft;
    if (draft == null || draft.source != PickSource.folder || !draft.whole) {
      return null;
    }
    return wholeFolderOf(draft.files);
  }

  /// The devices the list that is reviewed is for; none without a list.
  List<SavedDevice> get draftTargets => [...?_draft?.targets];

  /// Takes the file at [index] out of the list: it is not sent. With the
  /// last file gone the list stays, empty: the review says so and offers
  /// to choose again, and nothing can be sent from it.
  void leaveOut(int index) {
    final draft = _draft;
    if (draft == null || index < 0 || index >= draft.files.length) return;
    _deleteCopies([draft.files.removeAt(index)]);
    draft.sizes.removeAt(index);
    draft.dates.removeAt(index);
    draft.whole = false;
    // Another list: it is checked afresh.
    _startCheck(draft);
    _changed();
  }

  /// Keeps of the list only the files at [places] (**Edit selection**),
  /// in the order they were picked in; the others are not sent. The list
  /// is then checked from the start, once, with every choice of copies
  /// off. Nothing when no file would be left: a list is given up with
  /// [closeShown], never emptied here.
  void keepOnly(Iterable<int> places) {
    final draft = _draft;
    if (draft == null) return;
    final keep = {
      for (final place in places)
        if (place >= 0 && place < draft.files.length) place,
    };
    if (keep.isEmpty) return;
    for (var i = draft.files.length - 1; i >= 0; i--) {
      if (keep.contains(i)) continue;
      draft.whole = false;
      _deleteCopies([draft.files.removeAt(i)]);
      draft.sizes.removeAt(i);
      draft.dates.removeAt(i);
    }
    _startCheck(draft);
    _changed();
  }

  /// Sends the files of the list, to every device the list names, and
  /// returns when all of that is over. The popup goes on with it. Nothing
  /// without a list.
  Future<void> sendPrepared() async {
    final draft = _draft;
    if (draft == null || draft.files.isEmpty) return;
    // The list is gone and the send is shown before anyone is told: the
    // popup turns from the one into the other and never leaves.
    _draft = null;
    // Sent as it is: what a check found is not used.
    draft.check?.cancel();
    final files = draft.files;
    // To the devices the list names, each as it is known now: a search
    // may have renamed it or found it at another address.
    final known = {for (final device in targets) device.id: device};
    final group = _enqueue(
      [for (final picked in files) picked.file],
      OfferKind.files,
      sizes: draft.sizes,
      to: [for (final device in draft.targets) known[device.id] ?? device],
      show: true,
      copies: files,
      retryOf: draft.retryOf,
    );
    if (group == null) {
      _deleteCopies(files);
      _changed();
      return;
    }
    await group.over.future;
  }

  /// Closes the popup. A list of chosen files is given up with it:
  /// nothing of it is sent. A send goes on, and waits on, without it.
  /// The files another app handed over are not given up: they are held
  /// again ([held]) until **Cancel** there, unless a newer share waits
  /// there already.
  void closeShown() {
    final draft = _draft;
    if (draft != null) {
      _draft = null;
      draft.check?.cancel();
      if (draft.source == PickSource.shared &&
          draft.files.isNotEmpty &&
          _held == null) {
        // What another app handed over is not lost with its review: it
        // waits on Home again, where other devices can be ticked.
        _held = Held(
          files: [...draft.files],
          bytes: draft.sizes.fold(0, (all, size) => all + size),
        );
      } else {
        _deleteCopies(draft.files);
      }
      // What stood under the list and went well meanwhile has nothing
      // left to say.
      final under = _shown;
      if (under != null && under.ended && under.ok) {
        _shown = null;
      }
    } else if (_shown != null) {
      // What ended with something unsent was looked at.
      if (_shown == _unreviewed && _shown!.ended) _unreviewed = null;
      _shown = null;
    } else {
      return;
    }
    _showNext();
    _changed();
  }

  /// Gives the list of chosen files to something else than a send (a
  /// link, `LinkShare.take`): its review is over, nothing of it is sent,
  /// and the files belong to whoever took them, with the copies made of
  /// them for sending. Empty when no list is reviewed.
  List<PickedFile> takeDraft() {
    final draft = _draft;
    if (draft == null) return const [];
    _draft = null;
    draft.check?.cancel();
    final under = _shown;
    if (under != null && under.ended && under.ok) _shown = null;
    _showNext();
    _changed();
    return draft.files;
  }

  /// The same with the files that another app handed over and that wait
  /// on Home ([held]). Empty when none do, or when it is a text.
  List<PickedFile> takeHeld() {
    final held = _held;
    if (held == null || held.files.isEmpty) return const [];
    _held = null;
    _changed();
    return held.files;
  }

  /// The phone's app is no longer on the screen: what is over is put
  /// away, as if it had been closed. The page of a send that ended, what
  /// Home says of one with something unsent, and what was said with no
  /// send behind it. Who opens the app again starts on Home, and
  /// Activity keeps what was, with **Send again** for what did not go
  /// (`docs/decisions.md`, "Results go when the phone's app is left").
  /// A list of chosen files, what another app handed over, a send that
  /// runs and what waits for its device stay as they are; what ends
  /// while the app is away is there to see when it is back.
  void leftScreen() {
    if (_disposed) return;
    var changed = false;
    if (_notice != null) {
      _notice = null;
      changed = true;
    }
    if (_unreviewed != null) {
      _unreviewed = null;
      changed = true;
    }
    final shown = _shown;
    if (_draft == null && shown != null && shown.ended) {
      _shown = null;
      _showNext();
      changed = true;
    }
    if (changed) _changed();
  }

  /// Ends what the popup shows, wherever it stands, and nothing else:
  /// one send, or of a send to several devices everything that is not
  /// over. On a list of chosen files it is [closeShown].
  void stopShown() {
    if (_draft != null) return closeShown();
    final group = _shown;
    if (group != null) _stop(group);
  }

  /// What [showCurrent] is about: what the send in front belongs to, or
  /// else the oldest send that waits.
  _Group? get _current => (_front ?? _queue.firstOrNull)?.group;

  /// Whether [showCurrent] would open anything: something is under way or
  /// waits, and its page was put away.
  bool get canShowCurrent {
    if (_draft != null) return false;
    final group = _current;
    return group != null && group != _shown;
  }

  /// Opens the page of the send in front, or else of the oldest that
  /// waits. Nothing while a list of chosen files is shown.
  void showCurrent() {
    if (_draft != null) return;
    final group = _current;
    if (group == null || group == _shown) return;
    _shown = group;
    _wanting.remove(group);
    _changed();
  }

  /// A send of [group] that waited has reached its device: the popup
  /// opens, or waits its turn behind what is shown and not dealt with.
  /// What is shown and went well has nothing left to say, and makes way.
  void _reopen(_Group group) {
    if (group == _shown) return;
    final shown = _shown;
    if (shown == null || (shown.ended && shown.ok)) {
      _shown = group;
      _wanting.remove(group);
    } else if (!_wanting.contains(group)) {
      _wanting.add(group);
    }
  }

  /// With nothing shown, the first that waits for the popup and is still
  /// under way gets it.
  void _showNext() {
    if (_shown != null) return;
    _wanting.removeWhere((group) => group.ended);
    if (_wanting.isNotEmpty) _shown = _wanting.removeAt(0);
  }

  /// Deletes those of [files] that are copies made only for sending.
  static void _deleteCopies(List<PickedFile> files) => _deleteFiles([
    for (final picked in files)
      if (picked.temporary) picked.file,
  ]);

  static void _deleteFiles(List<File> files) {
    for (final file in files) {
      try {
        file.deleteSync();
      } on FileSystemException {
        // Already gone.
      }
    }
  }

  /// What was sent with copies made only for sending, while the copies
  /// are kept.
  final _holding = <_Group>{};

  /// Deletes the copies of every send that needs them no more: all of it
  /// went, or its result is gone from the screen and from home (it was
  /// closed with **Done**, dismissed, or a later one took its place).
  /// Until then a file that did not go can be sent again from its copy.
  void _release() {
    _holding.removeWhere((group) {
      if (!group.ended) return false;
      // While its page is on the screen, also of a send that went well:
      // the page draws its pictures from the copies, and opens them.
      final kept =
          group == _shown ||
          (!group.ok && (group == _unreviewed || _wanting.contains(group)));
      if (kept) return false;
      _deleteFiles(group.copies);
      return true;
    });
  }

  /// Whether something of [group] can be sent again: files, all over, and
  /// a device misses one that was not found unreadable.
  bool _canResend(_Group group) =>
      group.kind == OfferKind.files &&
      group.ended &&
      group.sends.any(
        (send) => send.rows.any((row) => !row.there && !row.lost),
      );

  /// Whether the file of [row] in [send] can be read now. Why one cannot
  /// goes into the log, once: what kind of file and the system's error,
  /// never its name or where it lies.
  bool _readable(_Send send, _Row row) {
    final file = send.files[row.index];
    try {
      file.openSync().closeSync();
      return true;
    } on FileSystemException catch (e) {
      if (!row.told) {
        row.told = true;
        app.events.resendUnreadable(
          copy: _isCopy(send.group, file),
          there: _there(file),
          error: e.osError?.errorCode,
        );
      }
      return false;
    }
  }

  /// Whether [file] is a copy that was made only for sending [group].
  static bool _isCopy(_Group group, File file) =>
      group.copies.any((copy) => copy.path == file.path);

  static bool _there(File file) {
    try {
      return file.existsSync();
    } on FileSystemException {
      return false;
    }
  }

  /// The sends of the result that is shown, each with the rows that
  /// [device] and [index] choose among those its device misses: all of
  /// them, those of one device, or one file of one device.
  Map<_Send, List<_Row>> _missing({String? device, int? index}) {
    final group = _shown;
    if (_draft != null ||
        group == null ||
        group.kind != OfferKind.files ||
        !group.ended) {
      return const {};
    }
    return {
      for (final send in group.sends)
        if (device == null || send.target.id == device)
          send: [
            for (final row in send.rows)
              if (!row.there && (index == null || row.index == index)) row,
          ],
    };
  }

  /// What [resend] would send of the result that is shown: every file a
  /// device misses, or with [device] that device's, or with [index] too
  /// that one file. Each is looked at now: one that cannot be read is in
  /// [ResendPlan.lost], not among the files of its device. Empty while
  /// the send is not over, for a text, and when nothing is missing.
  ResendPlan resendPlan({String? device, int? index}) {
    final parts = <ResendPart>[];
    final lost = <int, FileView>{};
    final copies = <int>{};
    final seen = <int, bool>{};
    for (final MapEntry(key: send, value: rows) in _missing(
      device: device,
      index: index,
    ).entries) {
      final files = <FileView>[];
      for (final row in rows) {
        final readable = seen[row.index] ??= _readable(send, row);
        if (readable) {
          files.add(row.view);
        } else {
          lost[row.index] = FileView(
            name: row.name,
            bytes: row.bytes,
            folder: row.folder,
            index: row.index,
            lost: true,
            copy: row.act == _Act.copy,
          );
          if (_isCopy(send.group, send.files[row.index])) {
            copies.add(row.index);
          }
        }
      }
      if (files.isNotEmpty) {
        parts.add(
          ResendPart(id: send.target.id, name: send.target.name, files: files),
        );
      }
    }
    return ResendPlan(parts: parts, lost: lost.values.toList(), copies: copies);
  }

  /// Sends again what is missing of the result that is shown, and returns
  /// when that is over: every file a device misses, or with [device] that
  /// device's, or with [index] too that one file. Only what a device did
  /// not confirm goes, from its start and with its folder; a file whose
  /// connection broke off counts as not there (the device then keeps both
  /// under different names if it had it after all). What cannot be read
  /// any more is marked ([FileView.lost]) and left out; the rest goes.
  ///
  /// It goes through the queue as any send: after what is under way, and
  /// waiting for a device that does not answer. What comes of it is part
  /// of the same send: a file that gets there now is there, one that
  /// fails again can be sent again.
  Future<void> resend({String? device, int? index}) async {
    final group = _shown;
    final missing = _missing(device: device, index: index);
    if (group == null || missing.isEmpty || _disposed) return;
    if (_sendAgain(group, missing)) await group.over.future;
  }

  /// Puts the rows of [missing] that can be read back into the queue, and
  /// says whether there were any.
  bool _sendAgain(_Group group, Map<_Send, List<_Row>> missing) {
    final going = <_Send, List<int>>{};
    final seen = <int, bool>{};
    var marked = false;
    for (final MapEntry(key: send, value: rows) in missing.entries) {
      final places = <int>[];
      for (final row in rows) {
        final readable = seen[row.index] ??= _readable(send, row);
        if (row.lost == readable) {
          row.lost = !readable;
          marked = true;
        }
        if (readable) places.add(row.index);
      }
      if (places.isNotEmpty) going[send] = places;
    }
    if (going.isEmpty) {
      if (marked) _changed();
      return false;
    }
    group
      ..over = Completer<void>()
      ..endedAt = null
      ..resending = true;
    // It runs again: it is no longer something that was left unsent.
    if (_unreviewed == group) _unreviewed = null;
    _notice = null;
    final until = now().add(waitFor);
    for (final MapEntry(key: send, value: places) in going.entries) {
      send
        ..only = places
        ..ended = false
        ..result = null
        ..ok = false
        ..until = until;
      for (final row in send.rows) {
        if (places.contains(row.index)) {
          row.reset();
        } else if (!row.there) {
          // Not there, and not part of this try.
          row
            ..stage = FileStage.failed
            ..sent = 0
            ..progress = null;
        }
      }
    }
    _admit(going.keys.toList(), until);
    _changed();
    return true;
  }

  /// The device [from] asks for what it did not get of the request it
  /// knows as [request] (`POST /offer/<id>/rest`): the same as [resend]
  /// for that device, whatever is on the screen here.
  RestAnswer sendRest(Peer from, String request) {
    if (_disposed) return RestAnswer.gone;
    bool its(_Send send) =>
        send.target.id == from.id && send.requests.contains(request);
    if (_queue.any((send) => its(send) || send.group.sends.any(its))) {
      return RestAnswer.busy;
    }
    for (final group in _incomplete.reversed.toList()) {
      final send = group.sends.where(its).firstOrNull;
      if (send == null) continue;
      if (!group.ended) return RestAnswer.busy;
      final missing = send.rows.where((row) => !row.there).toList();
      return missing.isNotEmpty && _sendAgain(group, {send: missing})
          ? RestAnswer.accepted
          : RestAnswer.gone;
    }
    return RestAnswer.gone;
  }

  /// Asks the device with the id [device] to send what did not arrive of
  /// its request [request]; `null` when it is not found or says nothing.
  ///
  /// First where the list has it, then where it is found anew: on a
  /// network that lets no announcement through, looking anew finds
  /// nobody for half a minute after a search (`DirectSearch.rest`), and
  /// a window that comes to the front begins one.
  Future<RestAnswer?> askRest(String device, String request) async {
    final net = restNet;
    if (net == null) return null;
    final ask = RestAsk(from: runner.me(), to: device);
    final listed =
        _devices
            .where((one) => one.peer.id == device && !one.outdated)
            .firstOrNull
            ?.address ??
        _lost[device]?.$1.address ??
        targets.where((target) => target.id == device).firstOrNull?.address;
    if (listed != null) {
      final answer = await net(listed, request, ask);
      if (answer != null || _disposed) return answer;
    }
    final found = await runner.find(device);
    if (found == null || found == listed) return null;
    return net(found, request, ask);
  }

  /// How the last send ended, and when.
  (String, DateTime)? get lastSent => switch (_lastSent) {
    (final line, final at) => (line(app.strings), at),
    null => null,
  };

  /// Whether the last send went through; false when it ended with
  /// something to put right.
  bool get lastSentOk => _lastSentOk;

  void _changed() {
    if (_disposed) return;
    _release();
    notifyListeners();
  }

  /// Ends what runs and what waits: nothing is tried after this.
  @override
  void dispose() {
    if (_disposed) return;
    _again?.cancel();
    _again = null;
    _touchSearch?.cancel();
    _touchSearch = null;
    _looking?.cancel();
    _looking = null;
    _disposed = true;
    app.removeListener(_appChanged);
    _cancel?.cancel();
    for (final timer in _resting.values) {
      timer.cancel();
    }
    _resting.clear();
    for (final group in {for (final send in _queue) send.group}) {
      if (!group.over.isCompleted) group.over.complete();
    }
    _queue.clear();
    final draft = _draft;
    _draft = null;
    draft?.check?.cancel();
    if (draft != null) _deleteCopies(draft.files);
    _letGoOfHeld();
    _sharedText = null;
    if (app.shell.onShared == _onShared) app.shell.onShared = null;
    if (app.onHeard == heardFrom) app.onHeard = null;
    if (app.onRest == sendRest) app.onRest = null;
    if (app.askRest == askRest) app.askRest = null;
    for (final group in _holding) {
      _deleteFiles(group.copies);
    }
    _holding.clear();
    _shown = null;
    _latest = null;
    _unreviewed = null;
    _incomplete.clear();
    _notice = null;
    _wanting.clear();
    _letSleep();
    _wakeUp();
    super.dispose();
  }

  /// The app has come to the front: a phone's app opened again, a
  /// computer's window made the active one. The devices are looked for
  /// again, in the background and without a word, so that the chosen one
  /// is known where it is now: its address changes, and a device that
  /// sleeps is reached only at the address it was last seen at. Not
  /// before this device has its key: until then it finds nobody.
  void cameToFront() {
    if (!app.hasKey) return;
    unawaited(search());
  }

  /// Looks for devices on the Wi-Fi. No device is ticked by this: only
  /// the user chooses. Each device of the circle that is found (it has
  /// proved itself to the search) is written down as seen now, under the
  /// name it has now; one that is not found is left as it was. Each
  /// chosen device that is found under a new name or address is
  /// remembered that way.
  ///
  /// A chosen device that is not found, while exactly one device of the
  /// same name is, is taken to be that device under a new id: an app
  /// that is installed afresh makes itself a new one. The found device
  /// takes its place among the chosen, or, when it is chosen already,
  /// the old one is dropped. Two devices of one name that are both found
  /// are two devices, and nothing is changed for them.
  Future<void> search() {
    final already = _search;
    if (already != null) {
      // Asked for now: it is shown, though it began in silence.
      if (_quiet) {
        _quiet = false;
        _changed();
      }
      return already;
    }
    final started = _search = _doSearch().whenComplete(() {
      _search = null;
      _quiet = false;
      _touched.clear();
      _changed();
      // The key changed while this search wrote what it found, too late
      // to cut it: it looks again, with that key.
      final key = app.settings.key;
      final more = _searchOnceMore;
      _searchOnceMore = false;
      final quietly = _onceMoreQuietly;
      _onceMoreQuietly = false;
      if (!_disposed && key != null && (more || _searchedWith != key)) {
        _quiet = quietly && _searchedWith == key;
        unawaited(search());
      }
    });
    _changed();
    return started;
  }

  /// Writes down the device's addresses and the VPN as they are now, for
  /// the report of **Check connection**; each only when it changed.
  Future<void> _noteNetwork() async {
    final tools = connection;
    if (tools == null) return;
    try {
      final addresses = await tools.addresses();
      final vpn = await tools.vpn();
      if (_disposed) return;
      app.events
        ..addresses(addresses)
        ..vpn(vpn);
    } on Object {
      // A device that cannot say has nothing to write down.
    }
  }

  Future<void> _doSearch() async {
    var found = const <FoundDevice>[];
    String? key;
    final began = now();
    app.events.searchStarted();
    // A new key while it looks: it looks again, with that key.
    do {
      key = _searchKey = app.settings.key;
      final cut = _cut = Completer<void>();
      try {
        found = await collect(
          browse(),
          self: app.settings.id,
          timeout: searchFor,
          stop: cut.future,
        );
      } catch (_) {
        found = const [];
      }
      if (_disposed) return;
    } while (app.settings.key != key);
    _cut = null;
    app.events.searchEnded(found, took: now().difference(began));
    unawaited(_noteNetwork());
    // A device that fell silent while this search looked was heard
    // before that: the search that follows says whether it is there.
    // Any other that was taken for unreachable and is found is there.
    if (_lostInSearch.isNotEmpty) {
      found = [
        for (final device in found)
          if (!_lostInSearch.contains(device.peer.id)) device,
      ];
    }
    _lost.removeWhere((id, _) => found.any((device) => device.peer.id == id));
    _lostInSearch.clear();
    // A device that spoke to this one while the search looked, or that
    // is talking to it now (its files arrive), is there, found or not.
    final talking = {..._heardInSearch, ?_receivingFrom()};
    _heardInSearch.clear();
    for (final id in talking) {
      if (found.any((device) => device.peer.id == id)) continue;
      final listed = _devices
          .where((device) => device.peer.id == id && !device.outdated)
          .firstOrNull;
      if (listed != null) found = [...found, listed];
    }
    _devices = found;
    _keepsFolders.addAll([
      for (final device in found)
        if (device.folders) device.peer.id,
    ]);
    _searched = true;
    _searchedWith = key;
    // A device of the list that is reviewed may be there now.
    if (_draft case final draft?) draft.check?.retarget(_checkTargets(draft));
    _endOutdated();
    // An outdated device is never chosen here: nothing is sent to it.
    final reachable = [
      for (final device in found)
        if (!device.outdated) device,
    ];
    // What was found is of this circle and has proved itself: it is
    // known from now on, with this moment. What was not found is not
    // touched.
    for (final device in reachable) {
      app.sawDevice(
        device.peer,
        type: device.type,
        folders: device.folders ? true : null,
        checks: device.checks ? true : null,
      );
    }
    final chosen = targets;
    if (chosen.isEmpty) return;
    var moved = false;
    final fresh = <SavedDevice>[];
    // The ids that stand among the chosen after this search.
    final kept = {
      for (final device in chosen)
        if (found.any((d) => d.peer.id == device.id)) device.id,
    };
    for (final device in chosen) {
      final same = found.where((d) => d.peer.id == device.id).firstOrNull;
      if (same == null) {
        final named = reachable.where((d) => d.peer.name == device.name);
        if (named.length == 1) {
          // The same device under a new id.
          moved = true;
          final heir = named.single;
          final place = _order.indexOf(device.id);
          if (place >= 0 && !_order.contains(heir.peer.id)) {
            _order[place] = heir.peer.id;
          }
          if (kept.add(heir.peer.id)) fresh.add(_saved(heir));
          // The old id is nobody now: it is not listed as offline.
          app.forgetDevice(device.id);
          _known.remove(device.id);
        } else {
          fresh.add(device);
        }
      } else if (same.peer.name != device.name ||
          same.address != device.address) {
        moved = true;
        fresh.add(_saved(same));
      } else {
        fresh.add(device);
      }
    }
    if (moved) await app.setTargets(fresh);
  }

  /// Ends every send whose device the last search found with version 1,
  /// but the one that is being tried, which ends when its try comes back:
  /// such a device is never reached, and is not waited for.
  void _endOutdated() {
    final ending = [
      for (final send in _queue)
        if (send != _trying && _knownOutdated(send.target.id)) send,
    ];
    if (ending.isEmpty) return;
    // The oldest last: its line is the one that stays on the screen.
    for (final send in ending.reversed) {
      _finish(send, _resultOf(send, SendEnd.outdated));
    }
    _wakeUp();
  }

  static SavedDevice _saved(FoundDevice device) => SavedDevice(
    id: device.peer.id,
    name: device.peer.name,
    address: device.address,
  );

  /// Makes [device] the one device files are sent to.
  Future<void> choose(FoundDevice device) async {
    await app.setTarget(_saved(device));
    _changed();
  }

  /// Sends the files the user picked to every chosen device, and returns
  /// when all of that is over: at once if the devices are there, after
  /// the wait if one is not. Copies made only for sending are deleted
  /// afterwards.
  Future<void> sendFiles(List<PickedFile> files) async {
    if (files.isEmpty) return;
    _noteFolders(files);
    final group = await _send(
      [for (final f in files) f.file],
      OfferKind.files,
      copies: files,
    );
    if (group == null) _deleteCopies(files);
  }

  /// Sends [text] as a `.txt` file named after this moment, to every
  /// chosen device. Nothing is left on this device.
  ///
  /// While the text is on its way, or waits for a device, the box it
  /// was typed into is empty for the next one. A text that did not
  /// arrive on every chosen device is back in the box ([unsentText]), so
  /// that it doesn't cost the typing; of several, the one typed last.
  ///
  /// [draft] is what the box showed when it was opened. A text that came
  /// back into the box since then was never seen there: sending another
  /// one leaves it where it is. Without [draft] the box is taken to have
  /// shown what it holds.
  Future<void> sendText(String text, {String? draft}) async {
    if (text.trim().isEmpty) return;
    final number = ++_texts;
    if (draft == null || _unsentText == draft || _unsentText == text) {
      _unsentText = null;
      _keptText = 0;
    }
    void keep() {
      // An empty box takes any text; a full one only a later text.
      if (_unsentText != null && number < _keptText) return;
      _keptText = number;
      _unsentText = text;
    }

    if (target == null) {
      keep();
      return _noTarget();
    }
    if (utf8.encode(text).length > kMaxTextBytes) {
      keep();
      return _ended((s) => s.textTooLong);
    }
    Directory? holder;
    try {
      holder = await tempDir.createTemp('text');
      final file = File('${holder.path}/${app.strings.textFileName(now())}');
      await file.writeAsString(text, flush: true);
      // Its page shows it from the first moment, as the files' does.
      final sent = await _send([file], OfferKind.text, text: text, show: true);
      if (sent == null || !sent.ok) keep();
      _changed();
    } on FileSystemException {
      keep();
      _ended((s) => s.wentWrong);
    } finally {
      try {
        await holder?.delete(recursive: true);
      } on FileSystemException {
        // Already gone.
      }
    }
  }

  void _noTarget() => _ended((s) => s.chooseDeviceFirst);

  /// Says that the folder which was chosen holds nothing to send.
  void nothingInFolder() => _ended((s) => s.folderNothing);

  /// Something was pasted on Home, and no file was copied before.
  void nothingCopied() => _ended((s) => s.nothingCopied);

  void _ended(String Function(Strings s) line) {
    _notice = line;
    _lastSent = (line, now());
    _lastSentOk = false;
    _changed();
  }

  /// Puts [files] into the queue for the chosen devices and returns
  /// what that became, once all of it is over; `null` when nothing was
  /// sent because there is no device.
  Future<_Group?> _send(
    List<File> files,
    OfferKind kind, {
    String? text,
    bool show = false,
    List<PickedFile> copies = const [],
  }) async {
    final group = _enqueue(files, kind, text: text, show: show, copies: copies);
    await group?.over.future;
    return group;
  }

  /// Puts [files] into the queue, once for each chosen device, or for
  /// each of [to]; `null` when there is no device (which is then said)
  /// or the app is closing. [sizes] are the files' sizes when they are
  /// known already. With [show] the popup shows this from the first
  /// moment.
  _Group? _enqueue(
    List<File> files,
    OfferKind kind, {
    List<int>? sizes,
    List<SavedDevice>? to,
    bool show = false,
    String? text,
    List<PickedFile> copies = const [],
    CheckView? checked,
    int? retryOf,
  }) {
    final chosen = to ?? targets;
    if (chosen.isEmpty) {
      _noTarget();
      return null;
    }
    if (_disposed) return null;
    _notice = null;
    final made = now();
    final until = made.add(waitFor);
    final group = _Group(kind, text: text)..retryOf = retryOf;
    group.copies.addAll([
      for (final picked in copies)
        if (picked.temporary) picked.file,
    ]);
    if (group.copies.isNotEmpty) _holding.add(group);
    for (final device in chosen) {
      final send = _Send(group, files, kind, device, made, until, [
        if (kind == OfferKind.files)
          for (final (i, file) in files.indexed)
            _Row(
                i,
                fileName(file),
                sizes?[i] ?? _sizeNow(file),
                _folders[file.path],
              )
              ..path = file.path
              ..own = group.copies.any((copy) => copy.path == file.path),
      ]);
      group.sends.add(send);
      // What the check found on this device, and what the user chose
      // for it, is frozen here.
      final found = checked?.of(device.id);
      app.events.sendQueued(
        device.name,
        text: kind != OfferKind.files,
        files: kind == OfferKind.files ? send.rows.length : null,
        bytes: kind == OfferKind.files
            ? send.rows.fold<int>(0, (sum, row) => sum + row.bytes)
            : null,
        checksAtStart:
            found?.state == DeviceCheckState.offline && checker != null,
      );
      if (found == null) continue;
      switch (found.state) {
        case DeviceCheckState.done:
          send.place = found.place;
          for (final i in found.matches) {
            final row = send.rows[i];
            if (found.copies) {
              row.act = _Act.copy;
            } else {
              row
                ..act = _Act.skip
                ..stage = FileStage.skipped;
            }
          }
          send.idle = send.rows.every((row) => row.act == _Act.skip);
        case DeviceCheckState.offline:
          send.checkAtStart = checker != null;
        default:
          break;
      }
    }
    if (show) {
      // What had the popup under the list and is still under way gets it
      // back after this.
      final under = _shown;
      if (under != null && !under.ended && !_wanting.contains(under)) {
        _wanting.insert(0, under);
      }
      _shown = group;
    }
    // A device that has everything is asked nothing: it is over.
    for (final send in group.sends) {
      if (!send.idle) continue;
      final result = _merged(send, _resultOf(send, SendEnd.done));
      send
        ..ended = true
        ..result = result
        ..message = result.message
        ..ok = true;
    }
    _admit([
      for (final send in group.sends)
        if (!send.idle) send,
    ], until);
    _changed();
    return group;
  }

  /// Puts [sends], which wait until [until] for a device that does not
  /// answer, into the queue: new ones, or ones of which something is sent
  /// again.
  void _admit(List<_Send> sends, DateTime until) {
    // The devices the last search found go first: one that sleeps and
    // stood first would hold the others back while it is looked for,
    // because a device counts as away only after a try for it failed.
    final found = {for (final device in _devices) device.peer.id};
    final order = [
      ...sends.where((send) => found.contains(send.target.id)),
      ...sends.where((send) => !found.contains(send.target.id)),
    ];
    // A device the last search found with version 1 is never reached:
    // its send ends at once, and says so. Nothing waits for it.
    final outdated = [
      for (final send in sends)
        if (_knownOutdated(send.target.id)) send,
    ];
    for (final send in order) {
      if (outdated.contains(send)) continue;
      final id = send.target.id;
      // Nothing waits for this device and nothing says it is away: it
      // may be right here, and its send must not stand behind a try for
      // a device that is not.
      final mayBeHere =
          !_away.containsKey(id) && !_queue.any((s) => s.target.id == id);
      // Everything that waits for this device waits as long as its
      // newest send: whoever sends more to a device still wants what
      // waits for it, and one end for all of it is one line the user can
      // understand.
      for (final other in _queue) {
        if (other.target.id == id) other.until = until;
      }
      // Its device does not answer: it waits with the others, and its
      // popup opens when it gets there.
      send.waited = _away.containsKey(id);
      _queue.add(send);
      if (mayBeHere && _front == null) {
        // It is the send in front from this moment, not one more that
        // waits; a try that shows nothing makes way for it.
        _front = send;
        _stage = SendStage.looking;
        if (_trying != null) {
          _makeWay = true;
          _cancel?.cancel();
        }
      }
    }
    if (outdated.length < sends.length) {
      if (!_awake) {
        _awake = true;
        keepAwake?.call(true);
      }
      _wakeUp();
      unawaited(_work());
    }
    for (final send in outdated) {
      _finish(send, _resultOf(send, SendEnd.outdated));
    }
  }

  static int _sizeNow(File file) {
    try {
      return file.lengthSync();
    } on FileSystemException {
      // Gone since it was picked: it will not go, and says so then.
      return 0;
    }
  }

  /// Tries the sends of the queue, one at a time, until it is empty.
  Future<void> _work() async {
    if (_working) return;
    _working = true;
    try {
      while (_queue.isNotEmpty && !_disposed) {
        final send = _next();
        if (send == null) {
          final wake = _wake = Completer<void>();
          await wake.future;
          continue;
        }
        await _try(send);
      }
    } finally {
      _working = false;
    }
  }

  void _wakeUp() {
    final wake = _wake;
    _wake = null;
    if (wake != null && !wake.isCompleted) wake.complete();
  }

  /// The send to try now, or `null` when every device that is waited for
  /// was tried a moment ago. Of each device only the oldest send can be
  /// tried: the order of sending is the order of arriving. A device that
  /// is not known to be away comes first.
  _Send? _next() {
    final oldest = <String, _Send>{};
    for (final send in _queue) {
      oldest.putIfAbsent(send.target.id, () => send);
    }
    for (final send in oldest.values) {
      if (!_away.containsKey(send.target.id)) return send;
    }
    for (final send in oldest.values) {
      if (!_resting.containsKey(send.target.id)) return send;
    }
    return null;
  }

  /// [device] with the address it is known at now. A send keeps the device
  /// as it was when the send was made; while it waits, a search may have
  /// found that device somewhere else, or the user may have chosen it
  /// again. A device that is no longer a chosen one stays as it was.
  SavedDevice _whereNow(SavedDevice device) {
    final chosen = targets.where((t) => t.id == device.id).firstOrNull;
    final address = chosen?.address;
    if (address == null) return device;
    return SavedDevice(id: device.id, name: device.name, address: address);
  }

  /// One try of [send]. For a device that was not there a moment ago the
  /// try shows nothing, and the waiting stays on the screen, until the
  /// device answers; then, and for any other device from the start, the
  /// send is the one in front.
  Future<void> _try(_Send send) async {
    final id = send.target.id;
    final cancel = _cancel = CancelSignal();
    _trying = send;
    _triedWith = app.settings.key;
    _keyStopped = false;
    final pace = Pace();
    var reached = false;
    // Where this try stands, as the runner last said.
    var stage = SendStage.looking;
    // Of a send whose missing files go again, only those.
    final only = send.only;
    // Its device is checked now, because it was not there before: what
    // an earlier try found is found again.
    final checksNow =
        send.checkAtStart && only == null && send.kind == OfferKind.files;
    if (checksNow) {
      send.place = null;
      for (final row in send.rows) {
        row.act = _Act.send;
      }
    }
    for (final row in send.rows) {
      if (row.act == _Act.skip) continue;
      if (only == null || only.contains(row.index)) row.reset();
    }
    // The places of the files that go: all of them, or without what the
    // check found there, or what is sent again.
    final places =
        only ??
        (send.place == null
            ? null
            : [
                for (final row in send.rows)
                  if (row.act != _Act.skip) row.index,
              ]);
    final files = places == null
        ? send.files
        : [for (final place in places) send.files[place]];
    final place = send.place;
    final skipped = [
      for (final row in send.rows)
        if (row.act == _Act.skip) row,
    ];
    final plan = place == null || places == null
        ? null
        : SendPlan(
            place: place,
            // Said once: a resend is about what goes now.
            skipped: only == null ? skipped.length : 0,
            skippedBytes: only == null
                ? skipped.fold(0, (all, row) => all + row.bytes)
                : 0,
            copies: {
              for (final (k, index) in places.indexed)
                if (send.rows[index].act == _Act.copy) k,
            },
          );
    final net = checker;
    final steps = <String>[if (_away.containsKey(id)) 'in silence'];
    void show() {
      if (_disposed || !_queue.contains(send)) return;
      _front = send;
      _stage = stage;
      _changed();
    }

    if (!_away.containsKey(id)) show();
    SendResult? result;
    try {
      result = await runner.run(
        files,
        kind: send.kind,
        target: _whereNow(send.target),
        cancel: cancel,
        onRequest: send.requests.add,
        plan: plan,
        checkFirst: checksNow && net != null
            ? (base) async {
                _checkingAtStart = send;
                if (_front == send) _changed();
                final DeviceFindings? found;
                try {
                  found = await checkDevice(
                    net: net,
                    base: base,
                    deviceId: id,
                    sources: [
                      for (final row in send.rows)
                        CheckSource(
                          row.index,
                          send.files[row.index],
                          row.name,
                          row.bytes,
                          folder: row.folder,
                        ),
                    ],
                    digests: _digests,
                    cancelled: () => cancel.cancelled || _disposed,
                  );
                } finally {
                  _checkingAtStart = null;
                }
                if (found == null || !found.reached) {
                  return const StartCheck(reached: false);
                }
                // A version from before: everything goes, as ever.
                if (found.cannot) return const StartCheck(reached: true);
                // Only what was verified to be there is left out: what
                // could not be checked is sent.
                final keep = <int>[];
                var count = 0;
                var bytes = 0;
                for (final row in send.rows) {
                  if (found.findings[row.index]?.finding == Finding.match) {
                    row
                      ..act = _Act.skip
                      ..stage = FileStage.skipped;
                    count++;
                    bytes += row.bytes;
                  } else {
                    keep.add(row.index);
                  }
                }
                send.place = found.place;
                _changed();
                return StartCheck(
                  reached: true,
                  keep: keep,
                  plan: SendPlan(
                    place: found.place!,
                    skipped: count,
                    skippedBytes: bytes,
                  ),
                );
              }
            : null,
        onSaved: (at, name) {
          final index = places == null ? at : places[at];
          if (index >= 0 && index < send.rows.length) {
            send.rows[index].savedAs = name;
          }
        },
        folderOf: (file) => _folders[file.path],
        onTrace: steps.add,
        onStage: (now) => stage = now,
        onStatus: () {
          if (_front != send) {
            // Still looking, in silence.
            if (!reached) return;
            // It answered: it is no longer away, whatever comes of this.
            _away.remove(id);
          }
          if (reached && send.waited) {
            // What waited for this device is there now: once.
            send.waited = false;
            _reopen(send.group);
          }
          show();
        },
        onFile: (place, stage, sent) {
          if (place < 0 || place >= files.length) return;
          final index = places == null ? place : places[place];
          if (index < 0 || index >= send.rows.length) return;
          final row = send.rows[index];
          final moved = row.stage != stage;
          row
            ..stage = stage
            ..sent = sent;
          if (stage == FileStage.going) {
            row.pace.at(sent, now());
            row.progress = row.pace.transfer(done: sent, total: row.bytes);
          } else {
            row.progress = null;
          }
          // How far a file is, is drawn with the whole send, which is
          // told right after this; where it stands, at once.
          if (moved) _changed();
        },
        onProgress: (progress) {
          if (_front != send) return;
          final at = now();
          pace.at(progress.sent, at);
          _progress = pace.transfer(done: progress.sent, total: progress.bytes);
          final told = _progressTold;
          if (told != null && at.difference(told) < progressEvery) return;
          _progressTold = at;
          _changed();
        },
        onReached: (address) async {
          reached = true;
          _reached(id, address);
          // It answered as itself, with the circle's key: seen now.
          if (app.settings.key == _triedWith) {
            // Under the last name a search gave it, if one did.
            final name = app.knownDevices[id]?.name ?? send.target.name;
            app.sawDevice(Peer(id: id, name: name));
          }
          // Under the name it has now: a search may have renamed it.
          final chosen = targets;
          final at = chosen.indexWhere((device) => device.id == id);
          if (at < 0 || chosen[at].address == address) return;
          await app.setTargets([
            for (final (i, device) in chosen.indexed)
              i == at
                  ? SavedDevice(
                      id: device.id,
                      name: device.name,
                      address: address,
                    )
                  : device,
          ]);
        },
      );
    } catch (_) {
      // Whatever went wrong, the screen must not stay on a progress line.
      result = null;
    } finally {
      if (_trying == send) _trying = null;
      if (_cancel == cancel) _cancel = null;
    }
    final madeWay = _makeWay;
    _makeWay = false;
    app.events.sendTry(
      send.target.name,
      [
        ...steps,
        'ended: ${result?.end.name ?? 'failed'}'
            '${madeWay ? ' (made way for another send)' : ''}'
            '${(result?.vpn ?? false) ? ' (a VPN seemed on)' : ''}',
      ].join('; '),
    );
    // Stopped by a new key, it says so, in place of Cancel's words.
    final stopped = _keyStopped ? SendEnd.keyChanged : SendEnd.cancelled;
    _keyStopped = false;
    if (stopped == SendEnd.keyChanged && result?.end == SendEnd.cancelled) {
      result = _withEnd(result!, stopped);
    }
    // Given up while it was tried, or the app is closing.
    if (_disposed || !_queue.contains(send)) return;
    if (result == null) {
      _finish(send, null);
      return;
    }
    if (madeWay && result.end == SendEnd.cancelled) {
      // It stays where it is in the queue, and is tried again right after
      // the send it made way for.
      _changed();
      return;
    }
    // No connection to it: it is offline from now. Once for each time
    // it falls silent, not for every try while it is waited for.
    if (result.end == SendEnd.notFound && _away[id]?.end != SendEnd.notFound) {
      _unreachable(id);
    }
    if (result.end != SendEnd.notFound && result.end != SendEnd.busy) {
      _away.remove(id);
      _finish(send, result);
      // It answered and then fell silent: it is asked once whether it is
      // still there.
      if (result.end == SendEnd.connectionLost) unawaited(_askWhetherThere(id));
      return;
    }
    if (cancel.cancelled && !madeWay) {
      // The user stopped this try just as it found nobody: stopped is
      // stopped, the send does not go on to wait.
      _finish(send, _resultOf(send, stopped));
      return;
    }

    if (result.end == SendEnd.notFound && _knownOutdated(id)) {
      // A search found it with version 1 meanwhile: nothing waits for it.
      final ending = [
        for (final other in _queue)
          if (other.target.id == id) other,
      ];
      for (final other in ending.reversed) {
        _finish(other, _resultOf(other, SendEnd.outdated));
      }
      return;
    }

    // The device is not there, or busy. Every send for it whose time is
    // up ends the way this try did; the others wait, and the device is
    // left alone for a moment.
    _away[id] = result;
    for (final other in _queue) {
      if (other.target.id == id) other.waited = true;
    }
    if (_front == send) _leaveFront();
    final at = now();
    final late = [
      for (final other in _queue)
        if (other.target.id == id && !at.isBefore(other.until)) other,
    ];
    // The oldest last: its line is the one that stays on the screen.
    for (final other in late.reversed) {
      _finish(other, _resultOf(other, result.end, vpn: result.vpn));
    }
    if (_queue.any((s) => s.target.id == id)) {
      _resting[id]?.cancel();
      _resting[id] = Timer(retryEvery, () {
        _resting.remove(id);
        _wakeUp();
      });
    }
    _changed();
  }

  /// Something broke off with the device with [id] after it had been
  /// found: a send to it in the middle of a file, or its check for
  /// duplicates. It is asked once whether it is there ([isThere]), at the
  /// address it was found at, and is offline when it does not answer.
  /// One broken connection alone says little: the Wi-Fi may have stood
  /// still for a moment, or the device answered with an error.
  Future<void> _askWhetherThere(String id) async {
    final ask = isThere;
    final was = _devices
        .where((device) => device.peer.id == id && !device.outdated)
        .firstOrNull;
    if (ask == null || was == null) return;
    FoundDevice? answer;
    try {
      answer = await ask(id, was.address);
    } on Object {
      answer = null;
    }
    if (_disposed) return;
    // Something is being sent to it again: that says how it is.
    if (answer == null && !_sendingTo(id)) _unreachable(id);
  }

  /// [result] as it is, but ended as [end].
  static SendResult _withEnd(SendResult result, SendEnd end) => SendResult(
    end: end,
    kind: result.kind,
    target: result.target,
    total: result.total,
    sent: result.sent,
    failed: result.failed,
    vpn: result.vpn,
  );

  /// How [send] ended when it never got to its device.
  static SendResult _resultOf(_Send send, SendEnd end, {bool vpn = false}) =>
      SendResult(
        end: end,
        kind: send.kind,
        target: send.target.name,
        total: send.files.length,
        sent: 0,
        failed: 0,
        vpn: vpn,
      );

  /// How [send] stands with all its files, after some of them were sent
  /// again and that ended as [result] says.
  static SendResult _merged(_Send send, SendResult result) {
    final total = send.rows.length;
    final sent = send.rows.where((row) => row.stage == FileStage.done).length;
    final skipped = send.rows
        .where((row) => row.stage == FileStage.skipped)
        .length;
    return SendResult(
      end: result.end,
      kind: result.kind,
      target: result.target,
      total: total,
      sent: sent,
      failed: result.end == SendEnd.done
          ? total - sent - skipped
          : result.failed,
      vpn: result.vpn,
      skipped: skipped,
    );
  }

  void _leaveFront() {
    _front = null;
    _stage = null;
    _progress = null;
    _progressTold = null;
  }

  /// Takes [send] out of the queue and keeps how it went: [result], or
  /// that something went wrong when there is none. Once the last send of
  /// what the user sent is over, that is said. With the last send of all
  /// gone the device may sleep again, and that is so before whoever sent
  /// it hears that it is over.
  void _finish(_Send send, SendResult? result) {
    _queue.remove(send);
    if (_front == send) _leaveFront();
    final id = send.target.id;
    if (!_queue.any((s) => s.target.id == id)) {
      _away.remove(id);
      _resting.remove(id)?.cancel();
    }
    // Who, how it ended and how much: never the files' names or the text.
    final files = send.kind == OfferKind.files;
    app.events.sendEnded(
      send.target.name,
      result?.end.name ?? 'failed',
      text: !files,
      files: files ? send.rows.length : null,
      bytes: files
          ? send.rows.fold<int>(0, (sum, row) => sum + row.bytes)
          : null,
      vpn: result?.vpn ?? false,
    );
    // Of files that were sent again, the whole send says how it stands
    // now: what the device has of all its files.
    if (result != null &&
        send.kind == OfferKind.files &&
        (send.only != null || send.place != null || send.checkAtStart)) {
      result = _merged(send, result);
    }
    send
      ..ended = true
      ..result = result
      ..message = result?.message ?? ((s) => s.wentWrong)
      ..ok = result?.ok ?? false
      ..only = null;
    for (final row in send.rows) {
      row.progress = null;
    }
    final group = send.group;
    final over = group.ended;
    if (over) {
      final at = now();
      group.endedAt = at;
      group.resending = false;
      _latest = group;
      if (!group.ok) _unreviewed = group;
      _incomplete.remove(group);
      if (!group.ok && group.kind == OfferKind.files) {
        _incomplete.add(group);
        if (_incomplete.length > _kIncomplete) _incomplete.removeAt(0);
      }
      _wanting.remove(group);
      _lastSent = (group.message, at);
      _lastSentOk = group.ok;
      _record(group, at);
    }
    if (_queue.isEmpty) _letSleep();
    _changed();
    if (over && !group.over.isCompleted) group.over.complete();
  }

  /// Writes down for the history how [group] ended at [at]: one record
  /// for what the user sent with one **Send**, with how each file went
  /// for each device. Ending once more, after something of it was sent
  /// again, brings the same record up to date. Whatever goes wrong with
  /// it, the send is over as it was.
  void _record(_Group group, DateTime at) {
    final activity = app.activity;
    if (activity == null || group.sends.isEmpty) return;
    try {
      activity.record(_recordOf(group, at));
    } on Object {
      // The history is not what a send is for.
    }
  }

  static ActivityDraft _recordOf(_Group group, DateTime at) {
    final text = group.kind == OfferKind.text;
    final first = group.sends.first;
    // A copy made only for sending is deleted afterwards: no path to it
    // is kept.
    final copies = {for (final copy in group.copies) copy.path};
    final top = text ? null : sharedTopFolder(first.rows.map((r) => r.folder));
    return ActivityDraft(
      key: group.activityKey,
      at: at,
      direction: ActivityDirection.sent,
      kind: text
          ? ActivityKind.text
          : top != null
          ? ActivityKind.folder
          : ActivityKind.files,
      folder: top,
      retryOf: group.retryOf,
      files: [
        for (final row in first.rows)
          ActivityDraftFile(
            item: '${row.index}',
            place: row.index,
            name: row.name,
            folder: row.folder,
            bytes: row.bytes,
            localName: row.name,
            localPath: copies.contains(first.files[row.index].path)
                ? null
                : first.files[row.index].path,
          ),
      ],
      outcomes: [
        for (final send in group.sends)
          if (text)
            () {
              final (outcome, why) = send.ok
                  ? (ActivityOutcome.delivered, null)
                  : _notThere(send, null);
              return ActivityDraftOutcome(
                item: '',
                peer: ActivityPeer(send.target.id, send.target.name),
                outcome: outcome,
                why: why,
              );
            }()
          else
            for (final row in send.rows)
              () {
                final (outcome, why) = switch (row.stage) {
                  FileStage.done => (ActivityOutcome.delivered, null),
                  FileStage.skipped => (ActivityOutcome.alreadyThere, null),
                  _ => _notThere(send, row),
                };
                return ActivityDraftOutcome(
                  item: '${row.index}',
                  peer: ActivityPeer(send.target.id, send.target.name),
                  outcome: outcome,
                  why: why,
                  savedAs: row.savedAs,
                  copy: row.act == _Act.copy,
                );
              }(),
      ],
    );
  }

  /// What the history says of something of [send] that is not on its
  /// device: of the file [row], or of its text. Only what is known: a
  /// device that did not answer has not declined.
  static (ActivityOutcome, ActivityWhy?) _notThere(_Send send, _Row? row) {
    const notSent = ActivityOutcome.notSent;
    return switch (send.result?.end) {
      null => (notSent, null),
      SendEnd.done => (
        notSent,
        row != null && row.lost ? ActivityWhy.unreadable : null,
      ),
      SendEnd.declined => (ActivityOutcome.declined, null),
      SendEnd.cancelled => (ActivityOutcome.stopped, null),
      SendEnd.keyChanged => (ActivityOutcome.stopped, ActivityWhy.keyChanged),
      SendEnd.cancelledThere => (
        ActivityOutcome.stopped,
        ActivityWhy.stoppedThere,
      ),
      SendEnd.notFound => (notSent, ActivityWhy.notFound),
      SendEnd.connectionLost => (notSent, ActivityWhy.connectionLost),
      SendEnd.noAnswer => (notSent, ActivityWhy.noAnswer),
      SendEnd.cantSave => (notSent, ActivityWhy.cantSave),
      SendEnd.busy => (notSent, ActivityWhy.busy),
      SendEnd.outdated => (notSent, ActivityWhy.outdated),
      SendEnd.stale => (notSent, ActivityWhy.stale),
    };
  }

  void _letSleep() {
    if (!_awake) return;
    _awake = false;
    keepAwake?.call(false);
  }
}
