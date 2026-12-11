/// Every text the app shows, in each language it speaks.
library;

/// The languages of the interface.
enum Lang {
  en('en'),
  ru('ru'),
  sr('sr');

  const Lang(this.code);

  /// How the choice is stored, and how the system names the language.
  final String code;
}

/// The language to show: the stored [choice] when the app has it, else the
/// first of the system's languages ([system], most wanted first, as
/// language codes) the app has, else English.
Lang langOf(String? choice, List<String> system) {
  for (final code in [?choice, ...system]) {
    for (final lang in Lang.values) {
      if (lang.code == code) return lang;
    }
  }
  return Lang.en;
}

/// The texts in [lang]. A Windows computer has a table of its own
/// ([windows]): the sentences that name the Mac and Finder name the PC and
/// Explorer there. So has an iPhone or iPad ([apple], "iPhone" or "iPad"):
/// the sentences that name the phone name it there.
Strings stringsOf(Lang lang, {bool windows = false, String? apple}) {
  if (apple != null) {
    final pad = apple == 'iPad';
    return switch (lang) {
      Lang.en => pad ? _enPad : _enIPhone,
      Lang.ru => pad ? _ruPad : _ruIPhone,
      Lang.sr => pad ? _srPad : _srIPhone,
    };
  }
  return switch (lang) {
    Lang.en => windows ? _enWindows : en,
    Lang.ru => windows ? _ruWindows : ru,
    Lang.sr => windows ? _srWindows : sr,
  };
}

const Strings en = _En();
const Strings ru = _Ru();
const Strings sr = _Sr();

const Strings _enWindows = _En(windows: true);
const Strings _ruWindows = _Ru(windows: true);
const Strings _srWindows = _Sr(windows: true);

const Strings _enPad = _En(apple: 'iPad');
const Strings _ruPad = _Ru(apple: 'iPad');
const Strings _srPad = _Sr(apple: 'iPad');
const Strings _enIPhone = _En(apple: 'iPhone');
const Strings _ruIPhone = _Ru(apple: 'iPhone');
const Strings _srIPhone = _Sr(apple: 'iPhone');

String _two(int n) => n.toString().padLeft(2, '0');

String _clock(DateTime at) => '${_two(at.hour)}:${_two(at.minute)}';

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Megabytes with one decimal, never "0.0" for a real file, as
/// (whole, tenth).
(int, int) _megabytes(int bytes) {
  if (bytes <= 0) return (0, 0);
  final tenths = (bytes / 100000).round();
  final shown = tenths < 1 ? 1 : tenths;
  return (shown ~/ 10, shown % 10);
}

/// [bytes] with one decimal as (whole, tenth, gigabytes): megabytes up to
/// a thousand of them, gigabytes from there on.
(int, int, bool) _sized(int bytes) {
  final (whole, tenth) = _megabytes(bytes);
  if (whole < 1000) return (whole, tenth, false);
  final tenths = (bytes / 100000000).round();
  return (tenths ~/ 10, tenths % 10, true);
}

/// How long is left, as (hours, minutes) with the minutes rounded up, or
/// `null` for less than a minute.
(int, int)? _left(Duration left) {
  if (left < const Duration(minutes: 1)) return null;
  final minutes = (left.inSeconds / 60).ceil();
  return (minutes ~/ 60, minutes % 60);
}

String _stamp(DateTime now) =>
    '${now.year}-${_two(now.month)}-${_two(now.day)} '
    '${_two(now.hour)}.${_two(now.minute)}.${_two(now.second)}';

/// Which of three word forms a count takes in Russian and in Serbian:
/// 1, 21, 31… → [one]; 2–4, 22–24… → [few]; everything else, 11–14 among
/// them → [many].
String _slavic(int n, String one, String few, String many) {
  final tens = n % 100;
  final units = n % 10;
  if (tens >= 11 && tens <= 14) return many;
  if (units == 1) return one;
  if (units >= 2 && units <= 4) return few;
  return many;
}

/// The texts of one language. A device's name ([from], [target]) is put in
/// as it is.
abstract class Strings {
  const Strings({this.windows = false, this.apple});

  /// Whether these are the texts of a Windows computer.
  final bool windows;

  /// "iPhone" or "iPad" in the texts of one of these; `null` on any other
  /// device.
  final String? apple;

  Lang get lang;

  /// The language's own name for itself, for the list of languages.
  String get languageName;

  // Sizes, counts, times.

  /// "4.2 MB".
  String size(int bytes);

  /// "3 files" / "1 file".
  String files(int count);

  // A transfer under way.

  /// "1.2 GB of 10.0 GB".
  String progressOf(int done, int total);

  /// "31.0 MB/s".
  String speed(int bytesPerSecond);

  /// "about 4 min left", "about 1 h 20 min left", "less than a minute
  /// left".
  String timeLeft(Duration left);

  /// "42%". Never a hundred before all of it is through.
  String percent(int done, int total) {
    if (total <= 0 || done <= 0) return '0%';
    return '${done >= total ? 100 : done * 100 ~/ total}%';
  }

  /// The line under a meter, which already shows how far it is: "21.2 MB
  /// of 50.2 MB · 4.2 MB/s · about 1 min left".
  String meter({
    required int done,
    required int total,
    int? speed,
    Duration? left,
  }) => [
    progressOf(done, total),
    if (speed != null) this.speed(speed),
    if (left != null) timeLeft(left),
  ].join(' · ');

  /// "today 14:09", or "26 Nov 09:05" for another day.
  String when(DateTime at, DateTime now);

  // Receiving.

  /// The question a receiver puts to its user.
  String ask(String from, int count, int bytes);

  /// The notification's title once files arrived.
  String receivedTitle(String from, int count);

  /// The heading of the window that shows a received text.
  String textTitle(String from);

  /// The notification's title once a received text was saved as a file.
  String textSavedTitle(String from);

  /// What arrived last, for the status line.
  String lastReceivedFiles(String from, int count);
  String lastReceivedText(String from);

  /// The notification's body for several files: "in phone-screenshots".
  String inFolder(String folder);
  String get ready;
  String readyLast(String what, String when);
  String receiving(int index, int count);
  String portBusy(int port);
  String get cantSave;

  /// What the status says while the other devices can't find this
  /// computer.
  String get computerNotFindable;
  String get phoneNotFindable;
  String get notificationsOff;

  // Sending.

  /// The name of the file a sent text travels as, in local time.
  String textFileName(DateTime now);
  String get nothingToSend;
  String notFound(String target);
  String notFoundVpn(String target);
  String declined(String target);
  String noAnswer(String target);
  String cantSaveThere(String target);
  String busy(String target);
  String textSent(String target);
  String get textNotSent;
  String sent(int count, String target);
  String sentFailed(int sent, int failed);
  String stopped(int sent, int total);

  /// How a send ended that the user of this device stopped.
  String cancelled(int sent, int total);

  /// How a send ended that the user of the device named [target] stopped
  /// while its files were arriving there.
  String stoppedThere(String target, int sent, int total);
  String looking(String target);
  String waiting(String target);

  // A send that waits for its device. [targets] are the names of the
  // devices waited for: one, seldom more.

  /// "2 sends".
  String sends(int count);

  /// The devices do not answer: the app is closed there, or they sleep.
  String waitingFor(List<String> targets);

  /// The same, with a VPN on this device that may be why.
  String waitingVpn(List<String> targets);

  /// The devices answer, but are taking something else right now.
  String waitingBusy(List<String> targets);

  /// What stands under those lines: how long the wait still lasts and,
  /// with more than one, how many sends wait. "2 sends · about 9 min
  /// left".
  String waitingDetail(int count, Duration left) =>
      count > 1 ? '${sends(count)} · ${timeLeft(left)}' : timeLeft(left);

  /// The heading of the list of files before they are sent.

  /// Ends the send a popup shows; the others in the queue stay.
  String get stopSending;

  /// Ends the arrival a popup shows.
  String get stopReceiving;

  /// Activity, while sends wait: the link that gives all of them up, how
  /// many wait, who already has what they carry, and what a screen reader
  /// is told a card opens.
  String get stopAllWaiting;
  String sendsWaiting(int count);
  String deliveredTo(String names);
  String get showDetails;

  /// A device that did not get what was sent, and why, in one line.
  String failedDevice(String name, String why);

  /// What the cross beside a file in the list says: it is not sent.
  String leaveOut(String name);

  /// How one file of a send or an arrival stands, where a sign alone
  /// would not be read out: through, saved, never went, went wrong, never
  /// came.
  String get fileSent;
  String get fileSaved;
  String get fileNotSent;
  String get fileFailed;
  String get fileNotReceived;

  /// How far one file is: "55% · 2.1 MB of 3.8 MB · about 1 min left".
  /// Without the time while it can't be told yet. As the line for the
  /// whole transfer says it, without the speed.
  String fileProgress({
    required int done,
    required int total,
    Duration? left,
  }) => [
    percent(done, total),
    progressOf(done, total),
    if (left != null) timeLeft(left),
  ].join(' · ');

  /// A send that stands behind another one that is travelling.
  String get afterTransfer;

  /// What a send or an arrival comes to: "3 files · 48.0 MB".
  String filesOf(int count, int bytes) => '${files(count)} · ${size(bytes)}';

  /// The page that lists the files before they are sent.
  String get reviewFiles;
  String get recipientHeading;
  String get recipientsHeading;
  String get filesHeading;
  String get perDevice;

  /// What a batch comes to, under the review's title: "3 files · 50.2 MB",
  /// with "per device" when it goes to several devices.
  String batchMeta(int count, int bytes, {required bool perDevice}) => perDevice
      ? '${filesOf(count, bytes)} ${this.perDevice}'
      : filesOf(count, bytes);

  /// The page where a text is written, and the pages that ask where the
  /// files come from on an iPhone or iPad.
  String get composeTo;
  String get message;
  String get chooseFiles;
  String get preparingTitle;

  /// How an arrival ended: how many of its files are in the folder.
  String savedOf(int saved, int count);
  String sendingOf(int index, int total);
  String get sendingText;
  String get textTooLong;
  String get wentWrong;
  String get chooseDeviceFirst;

  // Both screens.
  String get sendTo;
  String get searching;
  String get noDevices;
  String get cancel;
  String get sendFiles;
  String get sendTextButton;
  String get sendTextTitle;
  String get deviceName;
  String get whenFilesArrive;
  String get saveAutomatically;
  String get askMeFirst;
  String get language;
  String get systemDefault;

  // The pop-ups.
  String get save;
  String get decline;
  String get copy;
  String get saveAsFile;
  String get close;

  // The computer's window and menu.
  String get saveTo;
  String get change;
  String get showInFinder;
  String get afterSaved;
  String get justNotify;
  String get showThemInFinder;
  String get startAtLogin;
  String get menuOpen;
  String get menuShowFolder;
  String get menuQuit;

  /// Beside [quit] in a window whose close button only minimises it.
  String get keepsRunning;

  /// Ends the app.
  String get quit;
  String get chooseFolderPrompt;
  String get chooseFolderMessage;
  String get chooseFilesPrompt;
  String get chooseFilesMessage;

  // The phone's screens.
  String get settings;

  /// A computer's home: what it says about transfers, the way back from
  /// Settings, and what stands there before the first transfer.
  String get activity;
  String get backToHome;
  String get noTransfersYet;

  /// Why the phone asks for access to files; [folder] is where received
  /// files go, as the phone's file manager shows it.
  String needsAccess(String folder);
  String get allowAccess;

  /// Said when the folder picked for received files is not one the phone
  /// can write to by a path (a folder in a cloud, say).
  String get folderUnusableTitle;
  String get folderUnusableText;
  String get phoneNote;

  // An iPhone or iPad only.

  /// The two places files to send come from.
  String get photosAndVideos;
  String get fromFiles;

  /// Said while picked photos are copied out of the library.
  String get preparingFiles;

  /// Where received files are: the app's folder as the Files app has it.
  String get filesFolder;

  /// The heading when [count] of the picked items could not be handed
  /// over by the system, and what the user can do about it.
  String notRead(int count);
  String get notReadText;

  /// [phoneNote] for a phone that receives in the background.
  String get phoneNoteBackground;
  String get backgroundTitle;
  String get receiveInBackground;

  /// The permanent notification of a phone that receives in the background.
  String get listeningText;

  /// Under the notification of a text, whose words are not shown there.
  String get tapToOpen;

  /// [notificationsOff] on a phone.
  String get noticesOff;

  /// The names of the two kinds of notification in the phone's settings.
  String get channelListening;
  String get channelEvents;

  // The code that keeps one person's devices apart from another's.

  String get yourCode;

  /// Under the code, in the settings.
  String get codeNote;

  /// The heading of the box a code is typed into.
  String get enterCode;

  /// Puts a new code into that box.
  String get newCodeButton;

  /// What a new device says before it asks about the code.
  String get codeSetupText;
  String get createCode;
  String get haveCode;

  // The redesign's words.

  /// Under "No devices found".
  String get noDevicesHelp;
  String get searchAgain;

  /// The home list of devices: how many are ticked, what stands under a
  /// ticked device the search did not find, the wait that is promised for
  /// it, the computer's search button, and what tells two devices of one
  /// name apart (the last characters of the id).
  String selectedCount(int count);
  String get notFoundInLastSearch;
  String get waitsForSelected;
  String get searchForDevices;
  String sameNameId(String tail);

  /// Above a text about to be sent, and above what came from a device.
  /// "To iPad". No page reads it now; the activity card of Task 7 does.
  String toTarget(String target);

  // Sending to several devices.

  /// The way to tick every listed device.
  String get selectAll;

  /// Several names in a sentence: "A", "A and B", "A, B and C".
  String names(List<String> names);

  /// How a device of such a send stands, beside its name. The one in
  /// front is first looked for, then perhaps asked about there (its user
  /// decides), then it is "now", with how far it is.
  String get deviceSent;
  String get deviceLooking;
  String get deviceWaits;
  String get briefNotFound;
  String get briefDeclined;
  String get briefNoAnswer;
  String get briefCantSave;
  String get briefBusy;
  String get briefStopped;
  String get briefStoppedThere;
  String get briefNotSent;
  String get briefLost;
  String briefPart(int sent, int total);

  /// The headings of the sending page, by what the send does.
  String get sendingFilesTitle;
  String get sendingTextTitle;
  String get waitingForApproval;
  String get filesSent;
  String get textSentTitle;
  String get partiallyDelivered;
  String get transferIncomplete;
  String get waitExpired;
  String get sendingStopped;
  String get waitingForDevice;
  String get waitingForBusy;
  String get waitingTurn;

  /// How a device and its files stand on the sending page.
  String get deviceUnavailable;
  String get deviceBusyState;
  String get sendingNow;
  String get fileQueued;
  String get textKind;
  String get hide;

  /// What to do about a device that is waited for: "Open File Syncer on
  /// iPad. Sending resumes when it answers. About 10 min left."
  String waitHelp(String name, Duration left);
  String busyHelp(String name, Duration left);
  String get askHelp;

  /// The note under the buttons of a send to several devices, and of a
  /// send that was stopped.
  String get stopsAllRemaining;
  String get completedStay;

  /// "1/3 delivered", "Files for iPad", "Confirmed files: 1 of 3".
  String deliveredCount(int done, int total);
  String filesFor(String name);
  String get confirmedLabel;
  String countOf(int a, int b);

  /// Under a device whose wait ran out.
  String get expiredHelp;

  /// How a send to several devices went, in sentences that go one after
  /// another: who has it, who was not found, for whom it was stopped.
  String sentToNames(String names);
  String werentFound(List<String> targets);
  String stoppedFor(String names);

  /// After [werentFound] for several devices, when a VPN was on.
  String get vpnMayHide;

  /// After [werentFound] for several devices, when no VPN was on: what
  /// to check, as a send to one device says it.
  String get notFoundCheck;

  /// A sentence about one device of several that does not name it, with
  /// the name in front: "PC: Sent 1 of 2. The connection was lost."
  String deviceLine(String target, String line) => '$target: $line';

  /// How a device that got only some of the files stands, with [why]:
  /// "Connection lost · 2 of 3 sent".
  String partThen(int sent, int total, String why) =>
      '$why · ${briefPart(sent, total)}';

  /// The status line of such a send: when its [line] names the device
  /// already, and when it does not.
  String deviceOf(String line, int index, int count);
  String toDeviceOf(String line, String target, int index, int count);
  String fromDevice(String from);
  String get textPlaceholder;
  String get send;

  /// The headings of the pop-ups for a text and for a question.
  String get receivedTextTitle;
  String get askTitle;
  String askDetail(String from);

  /// "2.4 MB total"; [size] is already written out.
  String total(String size);

  // The headings of the settings.
  String get thisPhone;

  /// "This Mac", or "This PC" on Windows.
  String get thisComputer;
  String get receivingGroup;
  String get general;
  String get deviceCode;
  String get nameHint;
  String get changeCodeTitle;
  String get sixDigitCode;
  String get changeCodeHelp;
  String get changeCodeHelpDesktop;
  String get enterCodeHelp;

  // The first screens.
  String get accessTitle;
  String get codeSetupTitle;
  String get codeCreatedTitle;
  String get codeCreatedText;
  String get codeCreatedTextDesktop;
  String get continueButton;
  String get done;

  /// The small heading above the status.

  // Updates: the rows of the settings, and the pop-up.

  /// "Version 1.2.0".
  String version(String number);

  /// The heading of the rows on a phone.
  String get updates;

  /// The button that looks for a newer version now and takes it.
  String get updateToLatest;
  String get checkingForUpdate;
  String get upToDate;
  String get cantCheckUpdate;

  /// The switch for the check the app makes by itself, every two hours.
  String get autoUpdate;

  /// The question, and the heading once it was answered with yes.
  String get updateTitle;
  String get updatingTitle;

  /// "Version 1.3.0 is available. You have 1.2.0."
  String updateText(String next, String current);

  /// The heading over the few lines that say what the newer version
  /// brings. The lines themselves come with the version, in the signed
  /// file that names it, and are written in `tool/whats_new.json`.
  String get updateNews;

  /// Where the app can't install by itself (a Mac): what **Yes** does.
  String get updateOpensPage;

  /// Yes and no; on a Mac yes is [download].
  String get updateNow;
  String get notNow;
  String get download;

  /// The file is there, and files are still being sent or received.
  String get updateWaiting;

  /// The file was handed to the system: a PC restarts the app by itself;
  /// Android may ask the user first, and closes the app either way.
  String get updateInstalling;
  String get updateFailed;
}

class _En extends Strings {
  const _En({super.windows, super.apple});

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  Lang get lang => Lang.en;
  @override
  String get languageName => 'English';

  @override
  String size(int bytes) {
    final (whole, tenth, giga) = _sized(bytes);
    return '$whole.$tenth ${giga ? 'GB' : 'MB'}';
  }

  @override
  String progressOf(int done, int total) => '${size(done)} of ${size(total)}';
  @override
  String speed(int bytesPerSecond) => '${size(bytesPerSecond)}/s';
  @override
  String timeLeft(Duration left) => switch (_left(left)) {
    null => 'less than a minute left',
    (0, final m) => 'about $m min left',
    (final h, 0) => 'about $h h left',
    (final h, final m) => 'about $h h $m min left',
  };

  @override
  String files(int count) => count == 1 ? '1 file' : '$count files';
  @override
  String when(DateTime at, DateTime now) => _sameDay(at, now)
      ? 'today at ${_clock(at)}'
      : '${at.day} ${_months[at.month - 1]} at ${_clock(at)}';

  @override
  String ask(String from, int count, int bytes) =>
      '$from wants to send ${files(count)} (${size(bytes)})';
  @override
  String receivedTitle(String from, int count) => count == 1
      ? 'File received from $from'
      : '$count files received from $from';
  @override
  String textTitle(String from) => 'Text from $from';
  @override
  String textSavedTitle(String from) => 'Text from $from saved';
  @override
  String lastReceivedFiles(String from, int count) =>
      '${files(count)} from $from';
  @override
  String lastReceivedText(String from) => 'text from $from';
  @override
  String inFolder(String folder) => 'in $folder';
  @override
  String get ready => 'Ready to send and receive.';
  @override
  String readyLast(String what, String when) => 'Last received: $what, $when.';
  @override
  String receiving(int index, int count) => 'Receiving file $index of $count…';
  @override
  String portBusy(int port) =>
      'Port $port is in use. Quit the other copy of File Syncer.';
  @override
  String get cantSave => "Can't save to this folder. Choose another one.";
  @override
  String get computerNotFindable => windows
      ? "Other devices can't find this PC. Check that Wi-Fi is on."
      : "Other devices can't find this Mac. Allow File Syncer under "
            'System Settings › Privacy & Security › Local Network.';
  @override
  String get phoneNotFindable => apple == null
      ? "Other devices can't find this phone. Check that Wi-Fi is on."
      : "Other devices can't find this $apple. Check that Wi-Fi is on, "
            'and allow File Syncer under Settings › Privacy & Security › '
            'Local Network.';
  @override
  String get notificationsOff =>
      'Notifications are off. Turn them on in System Settings › '
      'Notifications.';

  @override
  String textFileName(DateTime now) => 'Text ${_stamp(now)}.txt';
  @override
  String get nothingToSend => 'Nothing to send.';
  @override
  String notFound(String target) =>
      '$target wasn’t found. Check that both devices use the same '
      'Wi-Fi and code, and open File Syncer on $target.';
  @override
  String notFoundVpn(String target) =>
      '$target wasn’t found. A VPN is on and may be hiding it. Turn '
      'off the VPN or exclude File Syncer in its settings.';
  @override
  String declined(String target) => 'Declined on $target.';
  @override
  String noAnswer(String target) => 'No answer from $target.';
  @override
  String cantSaveThere(String target) => '$target can’t save files.';
  @override
  String busy(String target) => '$target is busy. Try again in a moment.';
  @override
  String textSent(String target) => 'Text sent to $target.';
  @override
  String get textNotSent =>
      'Text wasn’t sent. Open Send text to try your draft again.';
  @override
  String sent(int count, String target) => 'Sent $count to $target.';
  @override
  String sentFailed(int sent, int failed) =>
      'Sent ${files(sent)}. ${files(failed)} could not be sent.';
  @override
  String stopped(int sent, int total) =>
      'Sent $sent of $total. The connection was lost.';
  @override
  String cancelled(int sent, int total) => sent == 0
      ? 'Cancelled. Nothing was sent.'
      : 'Cancelled. Sent $sent of $total.';
  @override
  String stoppedThere(String target, int sent, int total) =>
      'Stopped on $target. Sent $sent of $total.';
  @override
  String looking(String target) => 'Looking for $target…';
  @override
  String waiting(String target) => 'Waiting for an answer on $target…';
  @override
  String sends(int count) => count == 1 ? '1 send' : '$count sends';
  @override
  String waitingFor(List<String> targets) =>
      'Waiting for ${targets.join(', ')}. Open File Syncer there.';
  @override
  String waitingVpn(List<String> targets) =>
      'Waiting for ${targets.join(', ')}. A VPN is on and may be in the way.';
  @override
  String waitingBusy(List<String> targets) => targets.length == 1
      ? '${targets.single} is busy. Waiting until it is free.'
      : '${targets.join(', ')} are busy. Waiting until they are free.';
  @override
  String get stopSending => 'Stop sending';
  @override
  String get stopReceiving => 'Stop';
  @override
  String get stopAllWaiting => 'Stop all waiting sends';
  @override
  String sendsWaiting(int count) => '$count sends waiting';
  @override
  String deliveredTo(String names) => 'Delivered — $names';
  @override
  String get showDetails => 'Show details';
  @override
  String failedDevice(String name, String why) => '$name — $why';
  @override
  String leaveOut(String name) => 'Don’t send $name';
  @override
  String get fileSent => 'Sent';
  @override
  String get fileSaved => 'Saved';
  @override
  String get fileNotSent => 'Not sent';
  @override
  String get fileFailed => 'Could not be sent';
  @override
  String get fileNotReceived => 'Not received';
  @override
  String get afterTransfer => 'Starts when the transfer under way is over.';

  @override
  String get reviewFiles => 'Review files';
  @override
  String get recipientHeading => 'Recipient';
  @override
  String get recipientsHeading => 'Recipients';
  @override
  String get filesHeading => 'Files';
  @override
  String get perDevice => 'per device';
  @override
  String get composeTo => 'To';
  @override
  String get message => 'Message';
  @override
  String get chooseFiles => 'Choose files';
  @override
  String get preparingTitle => 'Preparing files';
  @override
  String savedOf(int saved, int count) => 'Saved $saved of $count.';
  @override
  String sendingOf(int index, int total) => 'Sending $index of $total…';
  @override
  String get sendingText => 'Sending text…';
  @override
  String get textTooLong =>
      'Text is too long. Shorten your draft in Send text and try '
      'again.';
  @override
  String get wentWrong => 'Something went wrong. Try again.';
  @override
  String get chooseDeviceFirst => 'Choose a device to start sending.';

  @override
  String get sendTo => 'Send to';
  @override
  String get searching => 'Searching your Wi-Fi…';
  @override
  String get noDevices => 'No devices found';
  @override
  String get cancel => 'Cancel';
  @override
  String get sendFiles => 'Send file';
  @override
  String get sendTextButton => 'Send text';
  @override
  String get sendTextTitle => 'Send text';
  @override
  String get deviceName => 'Device name';
  @override
  String get whenFilesArrive => 'When files arrive';
  @override
  String get saveAutomatically => 'Save automatically';
  @override
  String get askMeFirst => 'Ask me first';
  @override
  String get language => 'Language';
  @override
  String get systemDefault => 'System default';

  @override
  String get save => 'Save';
  @override
  String get decline => 'Decline';
  @override
  String get copy => 'Copy';
  @override
  String get saveAsFile => 'Save as file';
  @override
  String get close => 'Close';

  @override
  String get saveTo => 'Save files to';
  @override
  String get change => 'Change';
  @override
  String get showInFinder => windows ? 'Show in Explorer' : 'Show in Finder';
  @override
  String get afterSaved => 'After saving';
  @override
  String get justNotify => windows ? 'Do nothing' : 'Just notify me';
  @override
  String get showThemInFinder =>
      windows ? 'Show in Explorer' : 'Show in Finder';
  @override
  String get startAtLogin => 'Start at login';
  @override
  String get menuOpen => 'Open File Syncer';
  @override
  String get menuShowFolder => 'Show folder';
  @override
  String get menuQuit => 'Quit';
  @override
  String get keepsRunning => 'Closing the window keeps the app running';
  @override
  String get quit => 'Quit';
  @override
  String get chooseFolderPrompt => 'Choose';
  @override
  String get chooseFolderMessage => 'Choose where received files are saved';
  @override
  String get chooseFilesPrompt => 'Send';
  @override
  String get chooseFilesMessage => 'Choose the files to send';

  @override
  String get settings => 'Settings';
  @override
  String get activity => 'Activity';
  @override
  String get backToHome => 'Back to home';
  @override
  String get noTransfersYet => 'No transfers yet';
  @override
  String needsAccess(String folder) =>
      'Allow file access so File Syncer can save incoming files to '
      '$folder.';
  @override
  String get folderUnusableTitle => 'This folder can’t be used';
  @override
  String get folderUnusableText =>
      'Choose a folder in the phone’s own storage or on its memory card.';
  @override
  String get allowAccess => 'Allow file access';
  @override
  String get phoneNote =>
      'This ${apple ?? 'phone'} receives only while File Syncer is on '
      'screen.';
  @override
  String get photosAndVideos => 'Photos and videos';
  @override
  String get fromFiles => 'Files';
  @override
  String get preparingFiles => 'Getting the files ready…';
  @override
  String get filesFolder => 'Files app › File Syncer';
  @override
  String notRead(int count) => "Couldn't read ${files(count)}";
  @override
  String get notReadText =>
      'They may be in iCloud and not on this device. Connect to the '
      'internet, open them in Photos, then send them again.';
  @override
  String get phoneNoteBackground =>
      'Android shows a persistent notification while File Syncer is '
      'listening.';
  @override
  String get backgroundTitle => 'Background receiving';
  @override
  String get receiveInBackground => 'Receive when closed';
  @override
  String get listeningText => 'Ready to receive';
  @override
  String get tapToOpen => 'Tap to open';
  @override
  String get noticesOff =>
      'Notifications are off for File Syncer, so questions and received '
      'texts show only when you open it.';
  @override
  String get channelListening => 'Ready to receive (permanent)';
  @override
  String get channelEvents => 'Files, texts and questions';

  @override
  String get yourCode => 'Your code';
  @override
  String get codeNote => 'Only devices with the same code see each other.';
  @override
  String get enterCode => 'Enter your code';
  @override
  String get newCodeButton => 'New code';
  @override
  String get codeSetupText =>
      'Use the same six-digit code on every device. Create one on '
      'your first device or enter the code you already have.';
  @override
  String get createCode => 'Create a new code';
  @override
  String get haveCode => 'I have a code';

  @override
  String get noDevicesHelp =>
      'Open File Syncer on the other device. Check that both devices use '
      'the same Wi-Fi and code. A VPN can hide devices.';
  @override
  String get searchAgain => 'Search again';
  @override
  String selectedCount(int count) => '$count selected';
  @override
  String get notFoundInLastSearch => 'Not found in last search';
  @override
  String get waitsForSelected =>
      'File Syncer waits up to 10 minutes for a selected device to return.';
  @override
  String get searchForDevices => 'Search for devices';
  @override
  String sameNameId(String tail) => 'ID ending $tail';
  @override
  String toTarget(String target) => 'To $target';
  @override
  String get selectAll => 'Select all';
  @override
  String names(List<String> names) => switch (names.length) {
    0 => '',
    1 => names.single,
    _ =>
      '${names.sublist(0, names.length - 1).join(', ')} and '
          '${names.last}',
  };
  @override
  String get deviceSent => 'Delivered';
  @override
  String get deviceLooking => 'Looking for it…';
  @override
  String get deviceWaits => 'Up next';
  @override
  String get briefNotFound => 'Not found';
  @override
  String get briefDeclined => 'Declined';
  @override
  String get briefNoAnswer => 'No answer';
  @override
  String get briefCantSave => 'Can’t save files';
  @override
  String get briefBusy => 'Busy';
  @override
  String get briefStopped => 'Stopped';
  @override
  String get briefStoppedThere => 'Stopped there';
  @override
  String get briefNotSent => 'Not sent';
  @override
  String get briefLost => 'Connection lost';
  @override
  String briefPart(int sent, int total) => '$sent of $total sent';
  @override
  String get sendingFilesTitle => 'Sending files';
  @override
  String get sendingTextTitle => 'Sending text';
  @override
  String get waitingForApproval => 'Waiting for approval';
  @override
  String get filesSent => 'Files sent';
  @override
  String get textSentTitle => 'Text sent';
  @override
  String get partiallyDelivered => 'Partially delivered';
  @override
  String get transferIncomplete => 'Transfer incomplete';
  @override
  String get waitExpired => 'Wait expired';
  @override
  String get sendingStopped => 'Sending stopped';
  @override
  String get waitingForDevice => 'Waiting for a device';
  @override
  String get waitingForBusy => 'Waiting for a busy device';
  @override
  String get waitingTurn => 'Waiting its turn';
  @override
  String get deviceUnavailable => 'Device unavailable';
  @override
  String get deviceBusyState => 'Device busy';
  @override
  String get sendingNow => 'Sending';
  @override
  String get fileQueued => 'Queued';
  @override
  String get textKind => 'Text';
  @override
  String get hide => 'Hide';
  @override
  String waitHelp(String name, Duration left) =>
      'Open File Syncer on $name. Sending resumes when it answers. '
      '${_sentence(timeLeft(left))}.';
  @override
  String busyHelp(String name, Duration left) =>
      'Sending resumes when $name finishes its current transfer. '
      '${_sentence(timeLeft(left))}.';
  @override
  String get askHelp => 'The recipient can save or decline this batch.';
  @override
  String get stopsAllRemaining =>
      'Stops this send for all remaining recipients.';
  @override
  String get completedStay => 'Completed files stay on each device.';
  @override
  String deliveredCount(int done, int total) => '$done/$total delivered';
  @override
  String filesFor(String name) => 'Files for $name';
  @override
  String get confirmedLabel => 'Confirmed files';
  @override
  String countOf(int a, int b) => '$a of $b';
  @override
  String get expiredHelp =>
      'Open File Syncer on the device and start a new send.';
  @override
  String sentToNames(String names) => 'Sent to $names.';
  @override
  String werentFound(List<String> targets) => targets.length == 1
      ? '${targets.single} wasn’t found.'
      : '${names(targets)} weren’t found.';
  @override
  String stoppedFor(String names) => 'Stopped for $names.';
  @override
  String get vpnMayHide =>
      'A VPN is on and may be hiding them. Turn off the VPN or exclude '
      'File Syncer in its settings.';
  @override
  String get notFoundCheck =>
      'Check that all the devices use the same Wi-Fi and code, and open '
      'File Syncer on them.';
  @override
  String deviceOf(String line, int index, int count) =>
      '$line Device $index of $count.';
  @override
  String toDeviceOf(String line, String target, int index, int count) =>
      '$line To $target, device $index of $count.';
  @override
  String fromDevice(String from) => 'From $from';
  @override
  String get textPlaceholder => 'Type or paste text…';
  @override
  String get send => 'Send';
  @override
  String get receivedTextTitle => 'Received text';
  @override
  String get askTitle => 'Save incoming files?';
  @override
  String askDetail(String from) =>
      '$from wants to send files to this ${windows ? 'PC' : 'Mac'}.';
  @override
  String total(String size) => '$size total';
  @override
  String get thisPhone => 'This ${apple ?? 'phone'}';
  @override
  String get thisComputer => windows ? 'This PC' : 'This Mac';
  @override
  String get receivingGroup => 'Receiving';
  @override
  String get general => 'General';
  @override
  String get deviceCode => 'Device code';
  @override
  String get nameHint => 'Shown on your other devices';
  @override
  String get changeCodeTitle => 'Change device code';
  @override
  String get sixDigitCode => 'Six-digit code';
  @override
  String get changeCodeHelp =>
      'Your devices will only see this ${apple ?? 'phone'} if they use '
      'the new code too.';
  @override
  String get changeCodeHelpDesktop =>
      'Use the same six digits on every device. After you save, '
      'devices with the old code will no longer see this '
      '${windows ? 'PC' : 'Mac'}.';
  @override
  String get enterCodeHelp =>
      'Find it in File Syncer settings on a device you’ve already '
      'connected.';
  @override
  String get accessTitle => 'Allow file access';
  @override
  String get codeSetupTitle => 'Connect your devices';
  @override
  String get codeCreatedTitle => 'Your device code';
  @override
  String get codeCreatedText =>
      'Enter this code on your other devices. You can find it again '
      'in Settings.';
  @override
  String get codeCreatedTextDesktop =>
      'Enter this code in File Syncer on your other devices. You can '
      'find it again under $thisComputer.';
  @override
  String get continueButton => 'Continue';
  @override
  String get done => 'Done';
  @override
  String version(String number) => 'Version $number';
  @override
  String get updates => 'Updates';
  @override
  String get updateToLatest => 'Update to the latest';
  @override
  String get checkingForUpdate => 'Checking…';
  @override
  String get upToDate => 'You have the latest version';
  @override
  String get cantCheckUpdate => 'Can’t check right now';
  @override
  String get autoUpdate => 'Check for updates automatically';
  @override
  String get updateTitle => 'Update File Syncer?';
  @override
  String get updatingTitle => 'Updating File Syncer';
  @override
  String updateText(String next, String current) =>
      'Version $next is available. You have $current.';
  @override
  String get updateNews => 'What is new';
  @override
  String get updateOpensPage => 'The download page opens in your browser.';
  @override
  String get updateNow => 'Update';
  @override
  String get notNow => 'Not now';
  @override
  String get download => 'Download';
  @override
  String get updateWaiting => 'Waiting for the transfer to finish…';
  @override
  String get updateInstalling => windows
      ? 'Installing… File Syncer will restart by itself.'
      : 'If Android asks, confirm the update. File Syncer closes while it '
            'is updated: open it again afterwards.';
  @override
  String get updateFailed =>
      'The update didn’t work. File Syncer will offer it again tomorrow.';
}

class _Ru extends Strings {
  const _Ru({super.windows, super.apple});

  static const _months = [
    'янв', 'фев', 'мар', 'апр', 'мая', 'июн', //
    'июл', 'авг', 'сен', 'окт', 'ноя', 'дек',
  ];

  @override
  Lang get lang => Lang.ru;
  @override
  String get languageName => 'Русский';

  @override
  String size(int bytes) {
    final (whole, tenth, giga) = _sized(bytes);
    return '$whole,$tenth ${giga ? 'ГБ' : 'МБ'}';
  }

  @override
  String progressOf(int done, int total) => '${size(done)} из ${size(total)}';
  @override
  String speed(int bytesPerSecond) => '${size(bytesPerSecond)}/с';
  @override
  String timeLeft(Duration left) => switch (_left(left)) {
    null => 'осталось меньше минуты',
    (0, final m) => 'осталось около $m мин',
    (final h, 0) => 'осталось около $h ч',
    (final h, final m) => 'осталось около $h ч $m мин',
  };

  @override
  String files(int count) =>
      '$count ${_slavic(count, 'файл', 'файла', 'файлов')}';
  @override
  String when(DateTime at, DateTime now) => _sameDay(at, now)
      ? 'сегодня в ${_clock(at)}'
      : '${at.day} ${_months[at.month - 1]} в ${_clock(at)}';

  @override
  String ask(String from, int count, int bytes) =>
      '$from хочет отправить ${files(count)} (${size(bytes)})';
  @override
  String receivedTitle(String from, int count) => count == 1
      ? 'Получен файл от $from'
      : '${_slavic(count, 'Получен', 'Получено', 'Получено')} '
            '${files(count)} от $from';
  @override
  String textTitle(String from) => 'Текст от $from';
  @override
  String textSavedTitle(String from) => 'Текст от $from сохранён';
  @override
  String lastReceivedFiles(String from, int count) =>
      '${files(count)} от $from';
  @override
  String lastReceivedText(String from) => 'текст от $from';
  @override
  String inFolder(String folder) => 'в папке $folder';
  @override
  String get ready => 'Можно отправлять и принимать.';
  @override
  String readyLast(String what, String when) =>
      'Последнее получение: $what, $when.';
  @override
  String receiving(int index, int count) => 'Получение файла $index из $count…';
  @override
  String portBusy(int port) =>
      'Порт $port занят. Закройте другую копию File Syncer.';
  @override
  String get cantSave => 'Не удаётся сохранить в эту папку. Выберите другую.';
  @override
  String get computerNotFindable => windows
      ? 'Другие устройства не видят этот компьютер. Проверьте, включён '
            'ли Wi-Fi.'
      : 'Другие устройства не видят этот Mac. Разрешите File Syncer в '
            '«Системные настройки › Конфиденциальность и безопасность › '
            'Локальная сеть».';
  @override
  String get phoneNotFindable => apple == null
      ? 'Другие устройства не видят этот телефон. Проверьте, включён ли '
            'Wi-Fi.'
      : 'Другие устройства не видят этот $apple. Проверьте, включён ли '
            'Wi-Fi, и разрешите File Syncer в «Настройки › '
            'Конфиденциальность и безопасность › Локальная сеть».';
  @override
  String get notificationsOff =>
      'Уведомления выключены. Включите их в «Системные настройки › '
      'Уведомления».';

  @override
  String textFileName(DateTime now) => 'Текст ${_stamp(now)}.txt';
  @override
  String get nothingToSend => 'Нечего отправлять.';
  @override
  String notFound(String target) =>
      'Не удалось найти $target. Проверьте, что устройства в одной '
      'сети Wi-Fi и используют один код. Откройте File Syncer на '
      '$target.';
  @override
  String notFoundVpn(String target) =>
      '$target не найден. Включённый VPN может его скрывать. '
      'Отключите VPN или добавьте File Syncer в исключения в '
      'настройках VPN.';
  @override
  String declined(String target) => 'Отклонено на $target.';
  @override
  String noAnswer(String target) => 'Нет ответа от $target.';
  @override
  String cantSaveThere(String target) => '$target не может сохранить файлы.';
  @override
  String busy(String target) => '$target занят. Попробуйте ещё раз чуть позже.';
  @override
  String textSent(String target) => 'Текст отправлен на $target.';
  @override
  String get textNotSent =>
      'Не удалось отправить текст. Откройте «Отправить текст», чтобы '
      'повторить попытку.';
  @override
  String sent(int count, String target) => 'Отправлено на $target: $count.';
  @override
  String sentFailed(int sent, int failed) =>
      'Отправлено ${files(sent)}. Не удалось отправить '
      '${files(failed)}.';
  @override
  String stopped(int sent, int total) =>
      'Отправлено $sent из $total. Связь прервалась.';
  @override
  String cancelled(int sent, int total) => sent == 0
      ? 'Отменено. Ничего не отправлено.'
      : 'Отменено. Отправлено $sent из $total.';
  @override
  String stoppedThere(String target, int sent, int total) =>
      'Остановлено на $target. Отправлено $sent из $total.';
  @override
  String looking(String target) => 'Ищем $target…';
  @override
  String waiting(String target) => 'Ждём ответа на $target…';
  @override
  String sends(int count) =>
      '$count ${_slavic(count, 'отправка', 'отправки', 'отправок')}';
  @override
  String waitingFor(List<String> targets) =>
      'Ждём ${targets.join(', ')}. Откройте там File Syncer.';
  @override
  String waitingVpn(List<String> targets) =>
      'Ждём ${targets.join(', ')}. Включён VPN: возможно, он мешает.';
  @override
  String waitingBusy(List<String> targets) => targets.length == 1
      ? '${targets.single} занят. Ждём, пока освободится.'
      : 'Заняты: ${targets.join(', ')}. Ждём, пока освободятся.';
  @override
  String get stopSending => 'Остановить отправку';
  @override
  String get stopReceiving => 'Остановить';
  @override
  String get stopAllWaiting => 'Отменить все ожидающие отправки';
  @override
  String sendsWaiting(int count) => 'Отправок в ожидании: $count';
  @override
  String deliveredTo(String names) => 'Доставлено — $names';
  @override
  String get showDetails => 'Показать подробности';
  @override
  String failedDevice(String name, String why) => '$name — $why';
  @override
  String leaveOut(String name) => 'Не отправлять $name';
  @override
  String get fileSent => 'Отправлен';
  @override
  String get fileSaved => 'Сохранён';
  @override
  String get fileNotSent => 'Не отправлен';
  @override
  String get fileFailed => 'Не удалось отправить';
  @override
  String get fileNotReceived => 'Не получен';
  @override
  String get afterTransfer => 'Начнётся, когда закончится текущая передача.';

  @override
  String get reviewFiles => 'Проверьте файлы';
  @override
  String get recipientHeading => 'Получатель';
  @override
  String get recipientsHeading => 'Получатели';
  @override
  String get filesHeading => 'Файлы';
  @override
  String get perDevice => 'на устройство';
  @override
  String get composeTo => 'Кому';
  @override
  String get message => 'Сообщение';
  @override
  String get chooseFiles => 'Выберите файлы';
  @override
  String get preparingTitle => 'Подготовка файлов';
  @override
  String savedOf(int saved, int count) => 'Сохранено: $saved из $count.';
  @override
  String sendingOf(int index, int total) => 'Отправка: $index из $total…';
  @override
  String get sendingText => 'Отправка текста…';
  @override
  String get textTooLong =>
      'Текст слишком длинный. Откройте «Отправить текст», сократите '
      'его и попробуйте ещё раз.';
  @override
  String get wentWrong => 'Что-то пошло не так. Попробуйте ещё раз.';
  @override
  String get chooseDeviceFirst => 'Выберите устройство для отправки.';

  @override
  String get sendTo => 'Куда отправить';
  @override
  String get searching => 'Поиск устройств в сети Wi-Fi…';
  @override
  String get noDevices => 'Устройства не найдены';
  @override
  String get cancel => 'Отмена';
  @override
  String get sendFiles => 'Отправить файл';
  @override
  String get sendTextButton => 'Отправить текст';
  @override
  String get sendTextTitle => 'Отправить текст';
  @override
  String get deviceName => 'Имя устройства';
  @override
  String get whenFilesArrive => 'Когда приходят файлы';
  @override
  String get saveAutomatically => 'Сохранять автоматически';
  @override
  String get askMeFirst => 'Сначала спрашивать';
  @override
  String get language => 'Язык';
  @override
  String get systemDefault => 'Как в системе';

  @override
  String get save => 'Сохранить';
  @override
  String get decline => 'Отклонить';
  @override
  String get copy => 'Копировать';
  @override
  String get saveAsFile => 'Сохранить как файл';
  @override
  String get close => 'Закрыть';

  @override
  String get saveTo => 'Папка для файлов';
  @override
  String get change => 'Изменить';
  @override
  String get showInFinder =>
      windows ? 'Показать в Проводнике' : 'Показать в Finder';
  @override
  String get afterSaved => 'После сохранения';
  @override
  String get justNotify => windows ? 'Ничего не делать' : 'Только уведомлять';
  @override
  String get showThemInFinder =>
      windows ? 'Показывать в Проводнике' : 'Показывать в Finder';
  @override
  String get startAtLogin => 'Запускать при входе';
  @override
  String get menuOpen => 'Открыть File Syncer';
  @override
  String get menuShowFolder => 'Показать папку';
  @override
  String get menuQuit => 'Завершить';
  @override
  String get keepsRunning =>
      'После закрытия окна приложение продолжает работать';
  @override
  String get quit => 'Выйти';
  @override
  String get chooseFolderPrompt => 'Выбрать';
  @override
  String get chooseFolderMessage => 'Выберите, куда сохранять полученные файлы';
  @override
  String get chooseFilesPrompt => 'Отправить';
  @override
  String get chooseFilesMessage => 'Выберите файлы для отправки';

  @override
  String get settings => 'Настройки';
  @override
  String get activity => 'Передачи';
  @override
  String get backToHome => 'На главный экран';
  @override
  String get noTransfersYet => 'Передач пока нет';
  @override
  String needsAccess(String folder) =>
      'Разрешите доступ к файлам, чтобы File Syncer мог сохранять '
      'полученные файлы в папку $folder.';
  @override
  String get folderUnusableTitle => 'Эту папку нельзя использовать';
  @override
  String get folderUnusableText =>
      'Выберите папку в памяти телефона или на его карте памяти.';
  @override
  String get allowAccess => 'Разрешить доступ к файлам';
  @override
  String get phoneNote =>
      '${apple ?? 'Телефон'} принимает файлы, только пока File Syncer '
      'открыт на экране.';
  @override
  String get photosAndVideos => 'Фото и видео';
  @override
  String get fromFiles => 'Файлы';
  @override
  String get preparingFiles => 'Подготовка файлов…';
  @override
  String get filesFolder => 'Приложение «Файлы» › File Syncer';
  @override
  String notRead(int count) => 'Не удалось прочитать: ${files(count)}';
  @override
  String get notReadText =>
      'Возможно, они хранятся в iCloud, а не на устройстве. Подключитесь '
      'к интернету, откройте их в «Фото» и отправьте снова.';
  @override
  String get phoneNoteBackground =>
      'Пока File Syncer ожидает файлы, Android показывает постоянное '
      'уведомление.';
  @override
  String get backgroundTitle => 'Фоновый приём';
  @override
  String get receiveInBackground => 'Принимать, когда приложение закрыто';
  @override
  String get listeningText => 'Готов принимать файлы';
  @override
  String get tapToOpen => 'Нажмите, чтобы открыть';
  @override
  String get noticesOff =>
      'Уведомления для File Syncer выключены, поэтому вопросы и полученные '
      'тексты видны, только когда вы его открываете.';
  @override
  String get channelListening => 'Готовность к приёму (постоянное)';
  @override
  String get channelEvents => 'Файлы, тексты и вопросы';

  @override
  String get yourCode => 'Ваш код';
  @override
  String get codeNote =>
      'Друг друга видят только устройства с одинаковым кодом.';
  @override
  String get enterCode => 'Введите свой код';
  @override
  String get newCodeButton => 'Новый код';
  @override
  String get codeSetupText =>
      'Используйте один шестизначный код на всех устройствах. '
      'Создайте его на первом или введите уже существующий.';
  @override
  String get createCode => 'Создать новый код';
  @override
  String get haveCode => 'У меня есть код';

  @override
  String get noDevicesHelp =>
      'Откройте File Syncer на другом устройстве. Проверьте, что сеть '
      'Wi-Fi и код совпадают. VPN может скрывать устройства.';
  @override
  String get searchAgain => 'Искать снова';
  @override
  String selectedCount(int count) => 'Выбрано: $count';
  @override
  String get notFoundInLastSearch => 'Не найдено при последнем поиске';
  @override
  String get waitsForSelected =>
      'File Syncer ждёт выбранное устройство до 10 минут.';
  @override
  String get searchForDevices => 'Поиск устройств';
  @override
  String sameNameId(String tail) => 'ID оканчивается на $tail';
  @override
  String toTarget(String target) => 'На $target';
  @override
  String get selectAll => 'Выбрать все';
  @override
  String names(List<String> names) => switch (names.length) {
    0 => '',
    1 => names.single,
    _ =>
      '${names.sublist(0, names.length - 1).join(', ')} и '
          '${names.last}',
  };
  @override
  String get deviceSent => 'Доставлено';
  @override
  String get deviceLooking => 'Ищем…';
  @override
  String get deviceWaits => 'В очереди';
  @override
  String get briefNotFound => 'Не найдено';
  @override
  String get briefDeclined => 'Отклонено';
  @override
  String get briefNoAnswer => 'Нет ответа';
  @override
  String get briefCantSave => 'Не может сохранить файлы';
  @override
  String get briefBusy => 'Занято';
  @override
  String get briefStopped => 'Остановлено';
  @override
  String get briefStoppedThere => 'Остановлено там';
  @override
  String get briefNotSent => 'Не отправлено';
  @override
  String get briefLost => 'Связь прервалась';
  @override
  String briefPart(int sent, int total) => 'Отправлено $sent из $total';
  @override
  String get sendingFilesTitle => 'Отправка файлов';
  @override
  String get sendingTextTitle => 'Отправка текста';
  @override
  String get waitingForApproval => 'Ожидание разрешения';
  @override
  String get filesSent => 'Файлы отправлены';
  @override
  String get textSentTitle => 'Текст отправлен';
  @override
  String get partiallyDelivered => 'Доставлено частично';
  @override
  String get transferIncomplete => 'Передача не завершена';
  @override
  String get waitExpired => 'Время ожидания истекло';
  @override
  String get sendingStopped => 'Отправка остановлена';
  @override
  String get waitingForDevice => 'Ожидание устройства';
  @override
  String get waitingForBusy => 'Устройство занято';
  @override
  String get waitingTurn => 'Ожидает очереди';
  @override
  String get deviceUnavailable => 'Устройство недоступно';
  @override
  String get deviceBusyState => 'Устройство занято';
  @override
  String get sendingNow => 'Отправка';
  @override
  String get fileQueued => 'В очереди';
  @override
  String get textKind => 'Текст';
  @override
  String get hide => 'Свернуть';
  @override
  String waitHelp(String name, Duration left) =>
      'Откройте File Syncer на устройстве $name. Отправка продолжится, '
      'когда оно ответит. ${_sentence(timeLeft(left))}.';
  @override
  String busyHelp(String name, Duration left) =>
      'Отправка продолжится, когда $name завершит текущую передачу. '
      '${_sentence(timeLeft(left))}.';
  @override
  String get askHelp =>
      'Получатель может сохранить файлы или отклонить запрос.';
  @override
  String get stopsAllRemaining =>
      'Будет остановлена эта отправка всем оставшимся получателям.';
  @override
  String get completedStay => 'Уже полученные файлы останутся на устройствах.';
  @override
  String deliveredCount(int done, int total) => '$done/$total доставлено';
  @override
  String filesFor(String name) => 'Файлы для $name';
  @override
  String get confirmedLabel => 'Подтверждённые файлы';
  @override
  String countOf(int a, int b) => '$a из $b';
  @override
  String get expiredHelp =>
      'Откройте File Syncer на устройстве и отправьте заново.';
  @override
  String sentToNames(String names) => 'Отправлено на $names.';
  @override
  String werentFound(List<String> targets) =>
      'Не удалось найти ${names(targets)}.';
  @override
  String stoppedFor(String names) => 'Остановлено для $names.';
  @override
  String get vpnMayHide =>
      'Включённый VPN может их скрывать. Отключите VPN или добавьте '
      'File Syncer в исключения в настройках VPN.';
  @override
  String get notFoundCheck =>
      'Проверьте, что все устройства в одной сети Wi-Fi и используют '
      'один код. Откройте на них File Syncer.';
  @override
  String deviceOf(String line, int index, int count) =>
      '$line Устройство $index из $count.';
  @override
  String toDeviceOf(String line, String target, int index, int count) =>
      '$line На $target, устройство $index из $count.';
  @override
  String fromDevice(String from) => 'От $from';
  @override
  String get textPlaceholder => 'Введите или вставьте текст…';
  @override
  String get send => 'Отправить';
  @override
  String get receivedTextTitle => 'Получен текст';
  @override
  String get askTitle => 'Сохранить файлы?';
  @override
  String askDetail(String from) =>
      '$from хочет отправить файлы на этот ${windows ? 'компьютер' : 'Mac'}.';
  @override
  String total(String size) => 'Всего $size';
  @override
  String get thisPhone => 'Этот ${apple ?? 'телефон'}';
  @override
  String get thisComputer => windows ? 'Этот компьютер' : 'Этот Mac';
  @override
  String get receivingGroup => 'Приём файлов';
  @override
  String get general => 'Основные';
  @override
  String get deviceCode => 'Код устройств';
  @override
  String get nameHint => 'Это имя видно на других устройствах';
  @override
  String get changeCodeTitle => 'Изменить код устройств';
  @override
  String get sixDigitCode => 'Шестизначный код';
  @override
  String get changeCodeHelp =>
      'Другие устройства увидят этот ${apple ?? 'телефон'}, только если '
      'на них будет такой же новый код.';
  @override
  String get changeCodeHelpDesktop =>
      'Введите одинаковые шесть цифр на всех устройствах. После '
      'сохранения устройства со старым кодом перестанут видеть этот '
      '${windows ? 'компьютер' : 'Mac'}.';
  @override
  String get enterCodeHelp =>
      'Код указан в настройках File Syncer на устройстве, которое вы '
      'уже подключили.';
  @override
  String get accessTitle => 'Разрешите доступ к файлам';
  @override
  String get codeSetupTitle => 'Соедините устройства';
  @override
  String get codeCreatedTitle => 'Ваш код устройств';
  @override
  String get codeCreatedText =>
      'Введите этот код на остальных устройствах. Его всегда можно '
      'посмотреть в настройках.';
  @override
  String get codeCreatedTextDesktop =>
      'Введите этот код в File Syncer на других устройствах. Позже '
      'его можно посмотреть в разделе «$thisComputer».';
  @override
  String get continueButton => 'Продолжить';
  @override
  String get done => 'Готово';
  @override
  String version(String number) => 'Версия $number';
  @override
  String get updates => 'Обновления';
  @override
  String get updateToLatest => 'Обновить до последней версии';
  @override
  String get checkingForUpdate => 'Проверка…';
  @override
  String get upToDate => 'У вас последняя версия';
  @override
  String get cantCheckUpdate => 'Сейчас проверить не удаётся';
  @override
  String get autoUpdate => 'Проверять обновления автоматически';
  @override
  String get updateTitle => 'Обновить File Syncer?';
  @override
  String get updatingTitle => 'Обновление File Syncer';
  @override
  String updateText(String next, String current) =>
      'Доступна версия $next. У вас $current.';
  @override
  String get updateNews => 'Что нового';
  @override
  String get updateOpensPage => 'Страница загрузки откроется в браузере.';
  @override
  String get updateNow => 'Обновить';
  @override
  String get notNow => 'Не сейчас';
  @override
  String get download => 'Скачать';
  @override
  String get updateWaiting => 'Ждём окончания передачи…';
  @override
  String get updateInstalling => windows
      ? 'Установка… File Syncer перезапустится сам.'
      : 'Если Android спросит, подтвердите обновление. File Syncer '
            'закроется на время обновления: потом откройте его снова.';
  @override
  String get updateFailed =>
      'Обновить не удалось. File Syncer предложит обновление завтра ещё раз.';
}

class _Sr extends Strings {
  const _Sr({super.windows, super.apple});

  static const _months = [
    'jan', 'feb', 'mar', 'apr', 'maj', 'jun', //
    'jul', 'avg', 'sep', 'okt', 'nov', 'dec',
  ];

  @override
  Lang get lang => Lang.sr;
  @override
  String get languageName => 'Srpski';

  @override
  String size(int bytes) {
    final (whole, tenth, giga) = _sized(bytes);
    return '$whole,$tenth ${giga ? 'GB' : 'MB'}';
  }

  @override
  String progressOf(int done, int total) => '${size(done)} od ${size(total)}';
  @override
  String speed(int bytesPerSecond) => '${size(bytesPerSecond)}/s';
  @override
  String timeLeft(Duration left) => switch (_left(left)) {
    null => 'još manje od minuta',
    (0, final m) => 'još oko $m min',
    (final h, 0) => 'još oko $h h',
    (final h, final m) => 'još oko $h h $m min',
  };

  @override
  String files(int count) =>
      '$count ${_slavic(count, 'fajl', 'fajla', 'fajlova')}';
  @override
  String when(DateTime at, DateTime now) => _sameDay(at, now)
      ? 'danas u ${_clock(at)}'
      : '${at.day}. ${_months[at.month - 1]} u ${_clock(at)}';

  @override
  String ask(String from, int count, int bytes) =>
      '$from želi da pošalje ${files(count)} (${size(bytes)})';
  @override
  String receivedTitle(String from, int count) => count == 1
      ? 'Primljen fajl od $from'
      : '${_slavic(count, 'Primljen', 'Primljena', 'Primljeno')} '
            '${files(count)} od $from';
  @override
  String textTitle(String from) => 'Tekst od $from';
  @override
  String textSavedTitle(String from) => 'Tekst od $from je sačuvan';
  @override
  String lastReceivedFiles(String from, int count) =>
      '${files(count)} sa uređaja $from';
  @override
  String lastReceivedText(String from) => 'tekst sa uređaja $from';
  @override
  String inFolder(String folder) => 'u fascikli $folder';
  @override
  String get ready => 'Spremno za slanje i prijem.';
  @override
  String readyLast(String what, String when) =>
      'Poslednje primljeno: $what, $when.';
  @override
  String receiving(int index, int count) => 'Prijem fajla $index od $count…';
  @override
  String portBusy(int port) =>
      'Port $port je zauzet. Zatvorite drugu kopiju aplikacije File Syncer.';
  @override
  String get cantSave =>
      'Nije moguće sačuvati u ovu fasciklu. Izaberite drugu.';
  @override
  String get computerNotFindable => windows
      ? 'Drugi uređaji ne vide ovaj računar. Proverite da li je Wi-Fi '
            'uključen.'
      : 'Drugi uređaji ne vide ovaj Mac. Dozvolite File Syncer u '
            'Sistemska podešavanja › Privatnost i bezbednost › Lokalna '
            'mreža.';
  @override
  String get phoneNotFindable => apple == null
      ? 'Drugi uređaji ne vide ovaj telefon. Proverite da li je Wi-Fi '
            'uključen.'
      : 'Drugi uređaji ne vide ovaj $apple. Proverite da li je Wi-Fi '
            'uključen i dozvolite File Syncer u Podešavanja › Privatnost '
            'i bezbednost › Lokalna mreža.';
  @override
  String get notificationsOff =>
      'Obaveštenja su isključena. Uključite ih u Sistemska podešavanja › '
      'Obaveštenja.';

  @override
  String textFileName(DateTime now) => 'Tekst ${_stamp(now)}.txt';
  @override
  String get nothingToSend => 'Nema šta da se pošalje.';
  @override
  String notFound(String target) =>
      'Uređaj $target nije pronađen. Proverite da oba uređaja koriste '
      'istu Wi-Fi mrežu i isti kod. Otvorite File Syncer na uređaju '
      '$target.';
  @override
  String notFoundVpn(String target) =>
      '$target nije pronađen. VPN je uključen i možda ga sakriva. '
      'Isključite VPN ili izuzmite File Syncer u njegovim '
      'podešavanjima.';
  @override
  String declined(String target) => 'Odbijeno na uređaju „$target“.';
  @override
  String noAnswer(String target) => 'Nema odgovora od uređaja „$target“.';
  @override
  String cantSaveThere(String target) =>
      'Uređaj „$target“ ne može da sačuva fajlove.';
  @override
  String busy(String target) =>
      'Uređaj „$target“ je zauzet. Pokušajte ponovo za koji trenutak.';
  @override
  String textSent(String target) => 'Tekst je poslat na $target.';
  @override
  String get textNotSent =>
      'Tekst nije poslat. Otvorite „Pošalji tekst“ da pokušate '
      'ponovo.';
  @override
  String sent(int count, String target) => 'Poslato na $target: $count.';
  @override
  String sentFailed(int sent, int failed) =>
      'Poslato: ${files(sent)}. Slanje nije uspelo: ${files(failed)}.';
  @override
  String stopped(int sent, int total) =>
      'Poslato $sent od $total. Veza je prekinuta.';
  @override
  String cancelled(int sent, int total) => sent == 0
      ? 'Otkazano. Ništa nije poslato.'
      : 'Otkazano. Poslato $sent od $total.';
  @override
  String stoppedThere(String target, int sent, int total) =>
      'Zaustavljeno na uređaju „$target“. Poslato $sent od $total.';
  @override
  String looking(String target) => 'Tražim uređaj „$target“…';
  @override
  String waiting(String target) => 'Čeka se odgovor na uređaju „$target“…';
  @override
  String sends(int count) =>
      '$count ${_slavic(count, 'slanje', 'slanja', 'slanja')}';
  @override
  String waitingFor(List<String> targets) =>
      '${_srAwaited(targets)}. Otvorite File Syncer '
      '${targets.length == 1 ? 'na njemu' : 'na njima'}.';
  @override
  String waitingVpn(List<String> targets) =>
      '${_srAwaited(targets)}. VPN je uključen i možda smeta.';
  @override
  String waitingBusy(List<String> targets) => targets.length == 1
      ? 'Uređaj „${targets.single}“ je zauzet. Čeka se da se oslobodi.'
      : 'Uređaji su zauzeti: ${targets.join(', ')}. Čeka se da se oslobode.';

  /// "Čeka se uređaj „iPad“" / "Čekaju se uređaji: iPad, Pixel 8".
  static String _srAwaited(List<String> targets) => targets.length == 1
      ? 'Čeka se uređaj „${targets.single}“'
      : 'Čekaju se uređaji: ${targets.join(', ')}';
  @override
  String get stopSending => 'Zaustavi slanje';
  @override
  String get stopReceiving => 'Zaustavi';
  @override
  String get stopAllWaiting => 'Zaustavi sva slanja na čekanju';
  @override
  String sendsWaiting(int count) => 'Slanja na čekanju: $count';
  @override
  String deliveredTo(String names) => 'Isporučeno — $names';
  @override
  String get showDetails => 'Prikaži detalje';
  @override
  String failedDevice(String name, String why) => '$name — $why';
  @override
  String leaveOut(String name) => 'Ne šalji $name';
  @override
  String get fileSent => 'Poslat';
  @override
  String get fileSaved => 'Sačuvan';
  @override
  String get fileNotSent => 'Nije poslat';
  @override
  String get fileFailed => 'Slanje nije uspelo';
  @override
  String get fileNotReceived => 'Nije primljen';
  @override
  String get afterTransfer => 'Počinje kad se završi prenos koji je u toku.';

  @override
  String get reviewFiles => 'Pregled fajlova';
  @override
  String get recipientHeading => 'Primalac';
  @override
  String get recipientsHeading => 'Primaoci';
  @override
  String get filesHeading => 'Fajlovi';
  @override
  String get perDevice => 'po uređaju';
  @override
  String get composeTo => 'Za';
  @override
  String get message => 'Poruka';
  @override
  String get chooseFiles => 'Izaberite fajlove';
  @override
  String get preparingTitle => 'Priprema fajlova';
  @override
  String savedOf(int saved, int count) => 'Sačuvano: $saved od $count.';
  @override
  String sendingOf(int index, int total) => 'Slanje: $index od $total…';
  @override
  String get sendingText => 'Slanje teksta…';
  @override
  String get textTooLong =>
      'Tekst je predugačak. Otvorite „Pošalji tekst“, skratite ga i '
      'pokušajte ponovo.';
  @override
  String get wentWrong => 'Nešto nije u redu. Pokušajte ponovo.';
  @override
  String get chooseDeviceFirst => 'Izaberite uređaj za slanje.';

  @override
  String get sendTo => 'Pošalji na';
  @override
  String get searching => 'Pretraga uređaja na Wi-Fi mreži…';
  @override
  String get noDevices => 'Nema pronađenih uređaja';
  @override
  String get cancel => 'Otkaži';
  @override
  String get sendFiles => 'Pošalji fajl';
  @override
  String get sendTextButton => 'Pošalji tekst';
  @override
  String get sendTextTitle => 'Pošalji tekst';
  @override
  String get deviceName => 'Ime uređaja';
  @override
  String get whenFilesArrive => 'Kada stignu fajlovi';
  @override
  String get saveAutomatically => 'Sačuvaj automatski';
  @override
  String get askMeFirst => 'Prvo me pitaj';
  @override
  String get language => 'Jezik';
  @override
  String get systemDefault => 'Kao u sistemu';

  @override
  String get save => 'Sačuvaj';
  @override
  String get decline => 'Odbij';
  @override
  String get copy => 'Kopiraj';
  @override
  String get saveAsFile => 'Sačuvaj kao fajl';
  @override
  String get close => 'Zatvori';

  @override
  String get saveTo => 'Fascikla za fajlove';
  @override
  String get change => 'Promeni';
  @override
  String get showInFinder =>
      windows ? 'Prikaži u Exploreru' : 'Prikaži u Finderu';
  @override
  String get afterSaved => 'Nakon čuvanja';
  @override
  String get justNotify => windows ? 'Ne radi ništa' : 'Samo me obavesti';
  @override
  String get showThemInFinder =>
      windows ? 'Prikaži u Exploreru' : 'Prikaži u Finderu';
  @override
  String get startAtLogin => 'Pokreni pri prijavi';
  @override
  String get menuOpen => 'Otvori File Syncer';
  @override
  String get menuShowFolder => 'Prikaži fasciklu';
  @override
  String get menuQuit => 'Izađi';
  @override
  String get keepsRunning =>
      'Kad zatvorite prozor, aplikacija nastavlja da radi';
  @override
  String get quit => 'Izađi';
  @override
  String get chooseFolderPrompt => 'Izaberi';
  @override
  String get chooseFolderMessage => 'Izaberite gde se čuvaju primljeni fajlovi';
  @override
  String get chooseFilesPrompt => 'Pošalji';
  @override
  String get chooseFilesMessage => 'Izaberite fajlove za slanje';

  @override
  String get settings => 'Podešavanja';
  @override
  String get activity => 'Prenosi';
  @override
  String get backToHome => 'Na početni ekran';
  @override
  String get noTransfersYet => 'Još nema prenosa';
  @override
  String needsAccess(String folder) =>
      'Dozvolite pristup fajlovima da bi File Syncer mogao da sačuva '
      'primljene fajlove u fascikli $folder.';
  @override
  String get folderUnusableTitle => 'Ova fascikla ne može da se koristi';
  @override
  String get folderUnusableText =>
      'Izaberite fasciklu u memoriji telefona ili na memorijskoj kartici.';
  @override
  String get allowAccess => 'Dozvoli pristup fajlovima';
  @override
  String get phoneNote =>
      '${apple ?? 'Telefon'} prima fajlove samo dok je File Syncer otvoren '
      'na ekranu.';
  @override
  String get photosAndVideos => 'Fotografije i video';
  @override
  String get fromFiles => 'Fajlovi';
  @override
  String get preparingFiles => 'Priprema fajlova…';
  @override
  String get filesFolder => 'Aplikacija Files › File Syncer';
  @override
  String notRead(int count) => 'Nije pročitano: ${files(count)}';
  @override
  String get notReadText =>
      'Možda su u iCloud-u, a ne na uređaju. Povežite se na internet, '
      'otvorite ih u aplikaciji Photos, pa ih pošaljite ponovo.';
  @override
  String get phoneNoteBackground =>
      'Dok File Syncer čeka fajlove, Android prikazuje stalno '
      'obaveštenje.';
  @override
  String get backgroundTitle => 'Prijem u pozadini';
  @override
  String get receiveInBackground => 'Primaj kada je aplikacija zatvorena';
  @override
  String get listeningText => 'Spreman za prijem';
  @override
  String get tapToOpen => 'Dodirnite da otvorite';
  @override
  String get noticesOff =>
      'Obaveštenja za File Syncer su isključena, pa se pitanja i primljeni '
      'tekstovi vide tek kad ga otvorite.';
  @override
  String get channelListening => 'Spremnost za prijem (stalno)';
  @override
  String get channelEvents => 'Fajlovi, tekstovi i pitanja';

  @override
  String get yourCode => 'Vaš kod';
  @override
  String get codeNote => 'Samo uređaji sa istim kodom vide jedan drugog.';
  @override
  String get enterCode => 'Unesite svoj kod';
  @override
  String get newCodeButton => 'Novi kod';
  @override
  String get codeSetupText =>
      'Koristite isti šestocifreni kod na svim uređajima. Napravite '
      'ga na prvom uređaju ili unesite kod koji već imate.';
  @override
  String get createCode => 'Napravi novi kod';
  @override
  String get haveCode => 'Imam kod';

  @override
  String get noDevicesHelp =>
      'Otvorite File Syncer na drugom uređaju. Proverite da li oba uređaja '
      'koriste istu Wi-Fi mrežu i kod. VPN može da sakrije uređaje.';
  @override
  String get searchAgain => 'Pretraži ponovo';
  @override
  String selectedCount(int count) => 'Izabrano: $count';
  @override
  String get notFoundInLastSearch => 'Poslednja pretraga ga nije pronašla';
  @override
  String get waitsForSelected =>
      'File Syncer čeka izabrani uređaj do 10 minuta.';
  @override
  String get searchForDevices => 'Potraži uređaje';
  @override
  String sameNameId(String tail) => 'ID se završava na $tail';
  @override
  String toTarget(String target) => 'Na $target';
  @override
  String get selectAll => 'Izaberi sve';
  @override
  String names(List<String> names) => switch (names.length) {
    0 => '',
    1 => names.single,
    _ =>
      '${names.sublist(0, names.length - 1).join(', ')} i '
          '${names.last}',
  };
  @override
  String get deviceSent => 'Isporučeno';
  @override
  String get deviceLooking => 'Tražim…';
  @override
  String get deviceWaits => 'Na redu';
  @override
  String get briefNotFound => 'Nije pronađen';
  @override
  String get briefDeclined => 'Odbijeno';
  @override
  String get briefNoAnswer => 'Nema odgovora';
  @override
  String get briefCantSave => 'Ne može da sačuva fajlove';
  @override
  String get briefBusy => 'Zauzet';
  @override
  String get briefStopped => 'Zaustavljeno';
  @override
  String get briefStoppedThere => 'Zaustavljeno tamo';
  @override
  String get briefNotSent => 'Nije poslato';
  @override
  String get briefLost => 'Veza je prekinuta';
  @override
  String briefPart(int sent, int total) => 'Poslato $sent od $total';
  @override
  String get sendingFilesTitle => 'Slanje fajlova';
  @override
  String get sendingTextTitle => 'Slanje teksta';
  @override
  String get waitingForApproval => 'Čeka se odobrenje';
  @override
  String get filesSent => 'Fajlovi su poslati';
  @override
  String get textSentTitle => 'Tekst je poslat';
  @override
  String get partiallyDelivered => 'Delimično isporučeno';
  @override
  String get transferIncomplete => 'Prenos nije završen';
  @override
  String get waitExpired => 'Čekanje je isteklo';
  @override
  String get sendingStopped => 'Slanje je zaustavljeno';
  @override
  String get waitingForDevice => 'Čekanje uređaja';
  @override
  String get waitingForBusy => 'Uređaj je zauzet';
  @override
  String get waitingTurn => 'Čeka svoj red';
  @override
  String get deviceUnavailable => 'Uređaj nije dostupan';
  @override
  String get deviceBusyState => 'Uređaj je zauzet';
  @override
  String get sendingNow => 'Slanje';
  @override
  String get fileQueued => 'Na čekanju';
  @override
  String get textKind => 'Tekst';
  @override
  String get hide => 'Skloni';
  @override
  String waitHelp(String name, Duration left) =>
      'Otvorite File Syncer na uređaju $name. Slanje se nastavlja kada '
      'odgovori. ${_sentence(timeLeft(left))}.';
  @override
  String busyHelp(String name, Duration left) =>
      'Slanje se nastavlja kada $name završi trenutni prenos. '
      '${_sentence(timeLeft(left))}.';
  @override
  String get askHelp => 'Primalac može sačuvati fajlove ili odbiti zahtev.';
  @override
  String get stopsAllRemaining =>
      'Zaustavlja ovo slanje svim preostalim primaocima.';
  @override
  String get completedStay => 'Završeni fajlovi ostaju na uređajima.';
  @override
  String deliveredCount(int done, int total) => '$done/$total isporučeno';
  @override
  String filesFor(String name) => 'Fajlovi za $name';
  @override
  String get confirmedLabel => 'Potvrđeni fajlovi';
  @override
  String countOf(int a, int b) => '$a od $b';
  @override
  String get expiredHelp =>
      'Otvorite File Syncer na uređaju i pošaljite ponovo.';
  @override
  String sentToNames(String names) => 'Poslato na $names.';
  @override
  String werentFound(List<String> targets) => targets.length == 1
      ? 'Uređaj ${targets.single} nije pronađen.'
      : 'Uređaji ${names(targets)} nisu pronađeni.';
  @override
  String stoppedFor(String names) => 'Zaustavljeno za $names.';
  @override
  String get vpnMayHide =>
      'VPN je uključen i možda ih sakriva. Isključite VPN ili izuzmite '
      'File Syncer u njegovim podešavanjima.';
  @override
  String get notFoundCheck =>
      'Proverite da svi uređaji koriste istu Wi-Fi mrežu i isti kod. '
      'Otvorite File Syncer na njima.';
  @override
  String deviceOf(String line, int index, int count) =>
      '$line Uređaj $index od $count.';
  @override
  String toDeviceOf(String line, String target, int index, int count) =>
      '$line Na $target, uređaj $index od $count.';
  @override
  String fromDevice(String from) => 'Sa uređaja $from';
  @override
  String get textPlaceholder => 'Unesite ili nalepite tekst…';
  @override
  String get send => 'Pošalji';
  @override
  String get receivedTextTitle => 'Primljen tekst';
  @override
  String get askTitle => 'Sačuvati primljene fajlove?';
  @override
  String askDetail(String from) =>
      '$from želi da pošalje fajlove na ovaj ${windows ? 'računar' : 'Mac'}.';
  @override
  String total(String size) => 'Ukupno $size';
  @override
  String get thisPhone => 'Ovaj ${apple ?? 'telefon'}';
  @override
  String get thisComputer => windows ? 'Ovaj računar' : 'Ovaj Mac';
  @override
  String get receivingGroup => 'Prijem fajlova';
  @override
  String get general => 'Opšte';
  @override
  String get deviceCode => 'Kod uređaja';
  @override
  String get nameHint => 'Prikazuje se na drugim uređajima';
  @override
  String get changeCodeTitle => 'Promenite kod uređaja';
  @override
  String get sixDigitCode => 'Šestocifreni kod';
  @override
  String get changeCodeHelp =>
      'Drugi uređaji će videti ovaj ${apple ?? 'telefon'} samo ako i na '
      'njima unesete novi kod.';
  @override
  String get changeCodeHelpDesktop =>
      'Koristite istih šest cifara na svakom uređaju. Kada sačuvate '
      'novi kod, uređaji sa starim kodom više neće videti ovaj '
      '${windows ? 'računar' : 'Mac'}.';
  @override
  String get enterCodeHelp =>
      'Potražite ga u podešavanjima aplikacije File Syncer na uređaju '
      'koji je već povezan.';
  @override
  String get accessTitle => 'Dozvolite pristup fajlovima';
  @override
  String get codeSetupTitle => 'Povežite svoje uređaje';
  @override
  String get codeCreatedTitle => 'Vaš kod uređaja';
  @override
  String get codeCreatedText =>
      'Unesite ovaj kod na ostalim uređajima. Uvek ga možete naći u '
      'podešavanjima.';
  @override
  String get codeCreatedTextDesktop =>
      'Unesite ovaj kod u File Syncer na ostalim uređajima. Kasnije '
      'ga možete pronaći u odeljku „$thisComputer“.';
  @override
  String get continueButton => 'Nastavi';
  @override
  String get done => 'Gotovo';
  @override
  String version(String number) => 'Verzija $number';
  @override
  String get updates => 'Ažuriranja';
  @override
  String get updateToLatest => 'Ažuriraj na najnoviju verziju';
  @override
  String get checkingForUpdate => 'Provera…';
  @override
  String get upToDate => 'Imate najnoviju verziju';
  @override
  String get cantCheckUpdate => 'Provera trenutno nije moguća';
  @override
  String get autoUpdate => 'Automatski proveravaj ažuriranja';
  @override
  String get updateTitle => 'Ažurirati File Syncer?';
  @override
  String get updatingTitle => 'Ažuriranje aplikacije File Syncer';
  @override
  String updateText(String next, String current) =>
      'Dostupna je verzija $next. Imate $current.';
  @override
  String get updateNews => 'Šta je novo';
  @override
  String get updateOpensPage =>
      'Stranica za preuzimanje otvoriće se u pregledaču.';
  @override
  String get updateNow => 'Ažuriraj';
  @override
  String get notNow => 'Ne sada';
  @override
  String get download => 'Preuzmi';
  @override
  String get updateWaiting => 'Čeka se kraj prenosa…';
  @override
  String get updateInstalling => windows
      ? 'Instaliranje… File Syncer će se sam ponovo pokrenuti.'
      : 'Ako Android pita, potvrdite ažuriranje. File Syncer se zatvara '
            'dok se ažurira: posle ga ponovo otvorite.';
  @override
  String get updateFailed =>
      'Ažuriranje nije uspelo. File Syncer će ga sutra ponovo ponuditi.';
}

/// [text] with its first letter capital, to stand at the start of a
/// sentence.
String _sentence(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
