/// Every text the app shows, in each language it speaks.
library;

import 'package:screensync_protocol/protocol.dart' show DeviceType;

import 'activity_store.dart'
    show ActivityCategory, ActivityOutcome, ActivityWhy;
import 'known_devices.dart' show SeenAgo, SeenUnit;
import 'review_sort.dart';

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

/// How long the rest takes, for a short "~11 sec": (hours, minutes,
/// seconds), the seconds only under a minute, and never less than one.
(int, int, int) _eta(Duration left) {
  final seconds = (left.inMilliseconds / 1000).ceil();
  if (seconds < 60) return (0, 0, seconds < 1 ? 1 : seconds);
  final minutes = (seconds / 60).ceil();
  return (minutes ~/ 60, minutes % 60, 0);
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

  // Receiving.

  /// The question a receiver puts to its user.
  String ask(String from, int count, int bytes);

  /// The notification's title once files arrived.
  String receivedTitle(String from, int count);

  /// The heading of the window that shows a received text.
  String textTitle(String from);

  /// The notification's title once a received text was saved as a file.
  String textSavedTitle(String from);

  /// The notification's body for several files: "in phone-screenshots".
  String inFolder(String folder);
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

  /// A send ended because the other device's receiving folder is another
  /// than the one the files were checked against.
  String staleThere(String target);

  /// The same in a few words, for the device's row.
  String get briefStale;

  /// A checked send went well: [sent] files were sent and [skipped] were
  /// left out because they are on the device already.
  String sentSkipped(int sent, int skipped, String target);

  /// A checked send had nothing to send: all [count] files are on the
  /// device already.
  String alreadyThere(int count, String target);
  String sentFailed(int sent, int failed);
  String stopped(int sent, int total);

  /// How a send ended that the user of this device stopped.
  String cancelled(int sent, int total);

  /// How a send ended that the user of the device named [target] stopped
  /// while its files were arriving there.
  String stoppedThere(String target, int sent, int total);

  /// Ends the send a page shows; the others in the queue stay.
  String get stopSending;

  /// Ends the arrival a page shows.
  String get stopReceiving;

  String get filesSaved;
  String get receivingStopped;
  String get receivingInterrupted;
  String get fromHeading;

  /// Under the buttons of an arrival that ended before all was saved.
  String get receivedKept;

  /// Under an arrival that was cut off: how the rest is got.
  String get receivedAgain;

  /// How many of an arrival's files are in the folder.
  String savedCount(int saved, int count);

  /// Activity, while sends wait: the link that gives all of them up, how
  /// many wait, who already has what they carry, and what a screen reader
  /// is told a card opens.
  String get stopAllWaiting;
  String sendsWaiting(int count);
  String get showDetails;

  /// What the cross beside a file in the list says: it is not sent.
  String leaveOut(String name);

  /// How one file of a send or an arrival stands, where a sign alone
  /// would not be read out: through, saved, never went, went wrong, never
  /// came.
  String get fileSent;
  String get fileSaved;
  String get fileNotSent;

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

  // The check for duplicates before sending ("Review before sending").

  String get reviewBefore;

  /// Who a list is for, when it is for several: "To 2 devices".
  String toDevices(int count);
  String get editFiles;
  String newFiles(int count);
  String readyToSend(int count);

  /// "5 files are already on MacBook Pro"; with [all], when they are
  /// every file of the list: "All 8 files are already on MacBook Pro".
  String alreadyOn(int count, String name, {bool all = false});
  String get contentsMatch;
  String willSkip(int count);
  String get nothingNeedsSending;
  String originalsStay(int count);

  /// The checkbox of a device: send what it has once more, as copies.
  String copiesAnyway(int count);

  /// The same for a screen reader, with the device.
  String copiesAnywayOn(int count, String name);

  /// A file and the name its copy would get.
  String copyArrow(String from, String to) => '$from → $to';
  String toSend(String size);
  String toSkip(String size);
  String asCopies(int count);
  String get nothingSentYet;
  String sendNew(int count);
  String sendFilesAndCopies(int files, int copies);
  String sendCopies(int count);
  String sendToNamed(String name);
  String get checkRequired;
  String get checkingNow;

  /// A device's panel in a few words: "Send 3", "Skip 5", "2 copies",
  /// or that it has everything.
  String planSend(int count);
  String planSkip(int count);
  String copiesCount(int count);
  String get hasEverything;
  String checkingFile(String name, int done, int total);
  String checkingOn(String name);
  String get checkingHint;
  String couldntCheck(String name);
  String couldntCheckCount(int count);
  String couldntCheckHelp(int count);

  /// Of the [total] new files of a device, [count] have another version
  /// there: they are saved under a numbered name, as [example].
  String differentNote(int count, int total, String name, String example);

  /// A device that was not found when the list was reviewed.
  String offlineAtReview(String name);

  /// A device with a version from before the check; with [folders] it
  /// has not said that it keeps folders either.
  String cannotCheck(String name, {bool folders = false});

  /// A file changed on this device between the check and Send.
  String get fileChanged;
  String get newFilesTitle;
  String alreadyOnTitle(String names);
  String sentBefore(int count);
  String copyAs(String name);
  String get backToReview;
  String get editSelection;
  String pickedCount(int count, String size);
  String get clearSelection;
  String willCheckOn(List<String> names);
  String reviewCount(int count);
  String includeFile(String name);

  // A send that was checked, as it goes and as it ended.

  /// The files that were left out because the device has them: the
  /// heading of their group, and the word on each.
  String skippedGroup(int count, String name);
  String get fileSkipped;

  /// On a file that goes once more as a copy.
  String get copyMark;
  String get briefNothingToSend;
  String sentCount(int count);
  String skippedCount(int count);
  String copiesSaved(int count);
  String get checkingDuplicates;

  /// Every device said no.
  String get transferDeclined;
  String get nothingSentOrCopied;

  // The receiving side of a checked send.

  /// "Save 3 new files and 5 copies?", or one of the two alone.
  String saveChecked(int fresh, int copies);
  String get numberedCopies;
  String alreadyHereSkipped(int count);
  String get originalsUnchanged;
  String get accept;
  String savedOnly(int count);
  String skippedHere(int count);

  /// The page that lists the files before they are sent.
  String get reviewFiles;
  String get perDevice;

  /// Under the files a question lists by name, how many more come with
  /// them: "and 2 more".
  String moreFiles(int count);

  /// The review of the files with none left in it, and its way to choose
  /// again; under the name of a folder that was chosen, when files that
  /// lie outside it go with it.
  String get nothingSelected;
  String get chooseMoreFiles;
  String get folderAndFiles;

  /// Under the name of a folder that is about to be sent: what it is.
  /// The card that sends folders is [sendFolder].
  String get folderKind;

  /// Over a review of the files of several folders: how many folders
  /// ("2 folders"), and under that what they are: with all that lies in
  /// them, or with files that lie in none of them besides.
  String foldersCount(int count);
  String get includesSubfolders;
  String get foldersAndFiles;

  /// A day as a file's row says it: "Dec 9, 2026".
  String day(DateTime at);

  /// The row that sorts the review: its word, each thing to sort by, and
  /// what a screen reader is told of an order ("Largest first").
  String get sortBy;
  String sortChoice(ReviewSort by);
  String sortedAs(ReviewOrder order);

  /// What the files come to, beside their count: "200 MB per device".
  String sizePerDevice(int bytes) => '${size(bytes)} $perDevice';

  /// The button that sends: "Send" to one device, "Send to 2 devices".
  String sendToCount(int devices);

  /// Writing a text: the button that puts the clipboard's text into the
  /// field, what it says when there is none or the system refuses, how
  /// long the text is ("12 characters"), and that it is too long.
  String get paste;
  String get nothingToPaste;
  String get clipboardRefused;
  String characters(int count);
  String get textTooLongHere;

  /// Under the files of the question: "Save to Download/File Syncer".
  String saveToFolder(String folder);

  /// A received text: what its page says after Copy and Save as file, and
  /// when Copy failed.
  String get copiedText;
  String savedAs(String name);
  String get cantCopy;

  /// The page where a text is written, and the pages that ask where the
  /// files come from on an iPhone or iPad.
  String get composeTo;
  String get message;
  String get preparingTitle;

  String get textTooLong;
  String get wentWrong;
  String get chooseDeviceFirst;

  // Both screens.
  String get sendTo;
  String get noDevices;
  String get cancel;
  String get sendFiles;
  String get sendFolder;
  String get sendMedia;
  String get sendTextButton;
  String get sendTextTitle;
  String get deviceName;
  String get whenFilesArrive;
  String get saveAutomatically;
  String get askMeFirst;
  String get language;
  String get systemDefault;

  /// Settings → App: the look of the app, its three choices, and under
  /// them what the chosen one does.
  String get appearance;
  String get appearanceSystem;
  String get appearanceLight;
  String get appearanceDark;
  String get appearanceSystemNote;
  String get appearanceLightNote;
  String get appearanceDarkNote;

  /// The top bar's button that changes the look: what a tap does.
  String get switchToDark;
  String get switchToLight;

  // The pop-ups.
  String get save;
  String get decline;
  String get copy;
  String get saveAsFile;
  String get close;

  // The computer's window and menu.
  String get saveTo;
  String get showInFinder;
  String get afterSaved;
  String get justNotify;
  String get showThemInFinder;
  String get startAtLogin;
  String get menuOpen;
  String get menuShowFolder;

  /// The Mac's app menu item that opens Settings (⌘,).
  String get menuSettings;
  String get menuQuit;

  /// The words of the Mac's own menus at the top of the screen, each
  /// item by what it does (the name of its action; a menu as `menu:` and
  /// its English title). The native side puts them in
  /// (`AppDelegate.setMenu`).
  Map<String, String> get macMenu;

  /// Under Quit on Windows: closing the window only minimises the app.
  String get quitNote;

  /// Ends the app.
  String get quitApp;
  String get chooseFolderPrompt;
  String get chooseFolderMessage;
  String get chooseFilesPrompt;
  String get chooseFilesMessage;

  /// Over a computer's window while files are held over it.
  String get dropToSend;

  /// Under the cards of a computer's Home: files can be dragged there.
  String get dropInvite;
  String get sendFolderMessage;

  /// Said when the folder that was chosen to be sent has no file in it
  /// that can be sent.
  String get folderNothing;

  /// Said when something is pasted on a computer's Home and no file was
  /// copied before.
  String get nothingCopied;

  String get backToHome;

  // The phone's screens.
  String get settings;

  /// Why the phone asks for access to files; [folder] is where received
  /// files go, as the phone's file manager shows it.
  String needsAccess(String folder);
  String get allowAccess;

  /// Said when the folder picked for received files is not one the phone
  /// can write to by a path (a folder in a cloud, say).
  String get folderUnusableTitle;
  String get folderUnusableText;

  /// Under [folderUnusableTitle], for a folder that files are saved
  /// into: an Android phone lets the app save only into two folders.
  String get folderNotSavableText;
  String get phoneNote;

  // An iPhone or iPad only.

  /// Said while picked photos are copied out of the library.
  String get preparingFiles;

  /// Where received files are: the app's folder as the Files app has it.
  String get filesFolder;

  /// The heading when [count] of the picked items could not be handed
  /// over by the system, and what the user can do about it.
  String notRead(int count);
  String get notReadText;

  /// What another app handed over to be sent (Android's share sheet), on
  /// the panel that holds it on Home until the user says where it goes:
  /// [count] files ("3 files ready to send"); under the name of a single
  /// file; a text.
  String sharedReady(int count);
  String get sharedOneReady;
  String get sharedTextReady;

  /// Why the cards of **What to send** are off: no device is ticked, or
  /// a send is under way.
  String get cardsChoose;
  String get cardsBusy;

  /// The panel's hint while no device is ticked, and while another send
  /// is under way; and its button, which opens the review.
  String get sharedChoose;

  /// The same on a computer, which is clicked.
  String get sharedChooseDesk;
  String get sharedBusy;
  String get sharedReview;

  /// On the review of what another app handed over, by who the files
  /// are for: back to Home, where the files wait while other devices
  /// are ticked.
  String get changeDevices;

  /// Under [notRead], when the app that shared did not let the items be
  /// read.
  String get sharedNotReadText;

  /// A folder picked to send on an iPhone or iPad could not be copied for
  /// sending, or not all of it.
  String get folderNotRead;
  String get folderNotReadText;

  /// [phoneNote] for a phone that receives in the background.
  String get phoneNoteBackground;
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

  // The key that one person's devices share, and how a device gets it.

  /// The first start: the two ways, and what they are about.
  String get firstDevice;
  String get firstDeviceHint;
  String get joinMineHint;
  String get circleSetupText;

  /// **Add another device**: what the new device is to do, how long the
  /// digits still work ("Expires in 4:52"), and how it stands.
  String get addDevice;
  String get addingText;
  String addingOpenFor(Duration left);
  String get addingWaiting;
  String get addingKeepOpen;
  String get connectedTitle;
  String get connectedText;
  String get expiredTitle;
  String get showNewCode;
  String get tooManyTitle;

  String addedName(String name);
  String get addingTooMany;
  String get addingExpired;

  /// With [addingTooMany]: whom the wrong tries may come from.
  String get addingStrangers;

  /// **Add to my devices** on the new device: what to type, the search,
  /// and how it ended.
  String get joinText;
  String get joinLooking;
  String get joinIncomplete;
  String get joinLeaves;
  String get codeHere;
  String get codeOther;
  String get addDeviceHint;
  String get joinMineCard;
  String get missingDevice;
  String get missingDeviceText;
  String get recoveryTitle;
  String get recoveryText;
  String get lostDevice;
  String get lostDeviceText;
  String get resetEncryption;
  String get resetTitle;
  String get resetWarning;
  String get newKeyTitle;
  String get newKeyText;
  String get rename;
  String get renameTitle;
  String get nameBlank;
  String get tabSetup;
  String get tabReceiving;
  String get tabApp;
  String get settingsSections;
  String get changeFolder;
  String get backgroundGroup;
  String get openInFiles;
  String get startAtLoginFailed;

  /// Settings → App: the line that opens the privacy policy's page in the
  /// browser, what a screen reader says of it, and what stands under the
  /// card when no browser could be opened (the address follows it).
  String get privacyPolicy;
  String get privacyPolicyOpens;
  String get privacyPolicyFailed;
  String get joinNoMatch;
  String get joinNobody;
  String get joinFailed;

  /// The digits were tried as often as they may be.
  String get joinNewDigits;

  /// **Join my devices**, on the first screen and in the settings, and
  /// the button that joins.
  String get joinMine;
  String get joinButton;

  /// In place of the state of one's own device that runs version 1.
  String get outdatedHint;

  /// A send that a new key on this device stopped.
  String stoppedNewKey(int sent, int total);

  /// "4:52": minutes and seconds.
  String clock(Duration left) =>
      '${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}';

  // The redesign's words.

  /// Under "No devices found".
  String get noDevicesHelp;

  /// Home with no device, on a device that can add one: that none is
  /// added yet, how one is added, and what to do when one was.
  String get noDevicesYet;
  String get noDevicesYetHelp;
  String get alreadyAddedHelp;
  String get searchAgain;

  /// The home list of devices: how many are ticked, what stands under a
  /// ticked device the search did not find, the wait that is promised for
  /// it, the computer's search button, and what tells two devices of one
  /// name apart (the last characters of the id).
  String selectedCount(int count);
  String get waitsForSelected;
  String sameNameId(String tail);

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

  String get waitingForApproval;
  String get sendingStopped;
  String get waitingForDevice;
  String get waitingForBusy;
  String get waitingTurn;

  String get sendingNow;
  String get fileQueued;
  String get textKind;
  String get hide;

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

  String fromDevice(String from);
  String get textPlaceholder;
  String get send;

  /// The headings of the pop-ups for a text and for a question.
  String get receivedTextTitle;
  String get askTitle;

  // The headings of the settings.
  String get thisPhone;

  /// "This Mac", or "This PC" on Windows.
  String get thisComputer;
  String get nameHint;
  String get sixDigitCode;

  // The first screens.
  String get accessTitle;
  String get codeSetupTitle;
  String get done;

  /// The small heading above the status.

  // Updates: the rows of the settings, and the pop-up.

  /// "Version 1.2.0".
  String version(String number);

  /// The button that looks for a newer version now and takes it.
  String get updateToLatest;

  /// The section of settings about language and the like.
  String get preferences;
  String get checkingForUpdate;
  String get upToDate;
  String get cantCheckUpdate;

  /// The switch for the check the app makes by itself, every two hours.
  String get autoUpdate;

  String get updatingTitle;

  /// The heading once an update did not work.
  String get notUpdatedTitle;

  /// Where the app can't install by itself (a Mac): what **Yes** does.
  String get updateOpensPage;

  /// Yes, where the app installs the update itself; elsewhere yes is
  /// [openDownloadPage]. No is [later].
  String get updateNow;

  /// The file is there, and files are still being sent or received.
  String get updateWaiting;

  /// The file was handed to the system: a PC restarts the app by itself;
  /// Android may ask the user first, and closes the app either way.
  String get updateInstalling;
  String get updateFailed;

  /// The tutorial: the button of the first start, the row of the
  /// settings, and the name of the film and of its button on home.
  String get watchTutorial;

  // Check connection.
  String get checkConnection;
  String get checkAgain;
  String get checkReady;
  String get checkNotReady;
  String get checkLooking;
  String get checkVpnOn;
  String get checkVpnSeemsOn;
  String get checkVpnContinue;
  String get checkVpnOff;
  String get checkHasAddress;
  String get checkNoAddress;
  String get checkNoAddressHelp;
  String get checkSetUp;
  String get checkNotSetUp;
  String get checkNotSetUpHelp;
  String get checkNotListening;
  String get checkNotListeningHelp;
  String get checkHears;
  String get checkHearsNone;
  String get checkHearsNoneHelp;
  String get checkHearsNoneApple;
  String get checkHearsNoneWindows;
  String get checkStillListening;
  String get checkPictures;
  String get checkPicturesHelp;
  String get checkMatch;
  String get checkDiffer;
  String get checkMatched;
  String get checkMatchedMore;
  String get checkDiffered;
  String get checkCauseNetworks;
  String get checkCauseIsolation;
  String get checkCauseFirewall;
  String get checkCauseAsleep;
  String get checkOnNetwork;
  String get checkNobody;
  String get checkYours;
  String get checkNotAdded;

  /// Under the list, while it has a device that is "Not added": what the
  /// words mean, before the link that adds a device.
  String get checkNotAddedHelp;
  String get checkKindNotSetUp;
  String get checkVersion1;
  String get copyReport;
  String get reportTitle;
  String get reportNote;
  String get reportCopied;
  String get fruitApple;
  String get fruitBanana;
  String get fruitGrapes;
  String get fruitOrange;
  String get fruitLemon;
  String get fruitWatermelon;
  String get fruitStrawberry;
  String get fruitCherries;
  String get fruitPineapple;
  String get fruitKiwi;
  String get fruitPear;
  String get fruitPeach;
  String get tutorialTitle;

  /// The list of the film's parts. Their names come with the film.
  String get tutorialSteps;

  /// What the player's buttons do, for a screen reader and a pointer.
  String get tutorialSoundOn;
  String get tutorialSoundOff;
  String get tutorialCaptionsOn;
  String get tutorialCaptionsOff;
  String get tutorialPosition;
  String get play;
  String get pause;

  /// The device has no way to play the film.
  String get tutorialFailed;

  // Home, as the design "Tide" has it.

  /// The heading over the devices while a send is under way: what is
  /// ticked now is for the next one.
  String get nextSend;
  String get clearAll;

  /// A device's tile: whether it is there, and when it last was.
  String get online;
  String get offline;

  /// "Last seen 12m ago", around [seenShort] or [seenLong].
  String lastSeen(String ago);

  /// "12m ago", "2h ago", "3d ago", "just now", or a day: for a phone's
  /// small tile. [now] decides whether the day needs its year.
  String seenShort(SeenAgo ago, {required DateTime now});

  /// "12 min ago", "2 hr ago", "3 days ago": for a computer's tile and a
  /// screen reader.
  String seenLong(SeenAgo ago, {required DateTime now});

  /// The exact moment, in the device's own time: "Dec 14, 2026, 09:29".
  String seenExact(DateTime at);

  /// Under the devices: what to do while none is ticked, how many are
  /// there and how many are not ("4 online · 2 offline"), and which of
  /// them are in view ("1–9 of 12").
  String get tapToSelect;
  String devicesCount(int online, int offline);

  /// The two halves of [devicesCount], which the line under the devices
  /// shows in two colours: "4 online", "2 offline".
  String onlineCount(int count);
  String offlineCount(int count);

  /// When a device was last there, as its tile says it under its name:
  /// the time alone, "12 min ago", "2 hours ago".
  String seenTile(SeenAgo ago, {required DateTime now});

  /// Settings → Setup → **Device type**: the row, and the heading of its
  /// page.
  String get deviceType;

  /// The three types a device can say it is, and what a device that said
  /// none is called to a screen reader.
  String get typePhone;
  String get typeTablet;
  String get typePc;
  String get typeUnknown;

  /// The word for [type].
  String typeName(DeviceType type) => switch (type) {
    DeviceType.phone => typePhone,
    DeviceType.tablet => typeTablet,
    DeviceType.pc => typePc,
    DeviceType.unknown => typeUnknown,
  };

  /// Under the heading of the page: whose picture is chosen, and for
  /// whom. [name] is this device's.
  String deviceTypeText(String name);

  /// Over the card that shows this device as the others see it.
  String get onOtherDevices;

  String rangeOf(int from, int to, int total);
  String get showMoreDevices;

  /// Beside **Search again**, while a search the user asked for runs.
  String get searchingShort;
  String get whatToSend;

  /// The panels of what runs: "Sending to iPad", "Receiving from iPad",
  /// and under the bar "143.7 MB left", "~11 sec", "1 more device".
  String sendingTo(String name);
  String sendingTextTo(String name);
  String receivingFrom(String name);
  String bytesLeft(int bytes);
  String etaShort(Duration left);
  String moreDevices(int count);
  String get textMessage;

  /// A send that waits: for the other device's user, or for the device.
  String needsToAccept(String name);
  String waitingFor(String names);
  String leftToReconnect(String clock);
  String busyLeft(String clock);

  /// A send that ended with something unsent, until it was looked at.
  String get deliveryIncomplete;
  String unsentReview(int count);
  String get textUnsentReview;
  String viewAllTransfers(int count);

  /// The question before a text that waits is given up.
  String get stopWaitingTitle;
  String stopWaitingText(String names);
  // Following a transfer, in the design "Tide".

  /// The headings of the two pages while something moves: "Sending",
  /// "Receiving"; and of a send whose device did not come back in time.
  String get sendingTitle;
  String get receivingTitle;
  String get timedOut;

  /// Under a send's heading, after the files: "2 devices".
  String deviceCount(int count);

  /// How a device stands on its tile: "Sending · 28%", "Needs approval",
  /// "3 not sent".
  String sendingPercent(String percent);
  String get needsApproval;
  String notSentCount(int count);

  /// The panel of the device that is looked at: "To iPad", "Delivered to
  /// iPad", and under it what is the matter.
  String toDevice(String name);
  String deliveredTo(String name);
  String openAppOn(String name);
  String busyNow(String name);
  String get sameWifiVpn;
  String needsToAcceptFiles(String name);
  String get startsAfterCurrent;
  String get didNotReturn;
  String get followCurrent;

  /// "Less than a minute left": [timeLeft] as a line of its own.
  String timeLeftLine(Duration left);

  /// Under a text that was not sent to every device.
  String get textKept;

  /// The groups of files, each with how many: "Sending now · 3".
  String sendingNowCount(int count);
  String receivingNowCount(int count);
  String upNextCount(int count);
  String sentGroup(int count);
  String notSentGroup(int count);
  String savedGroup(int count);
  String notReceivedGroup(int count);

  /// What a screen reader says of the button over the list of files that
  /// goes to one of its groups: "Go to Sent · 7".
  String goTo(String group);
  String get largeAlone;
  String get fileNotSaved;

  /// The question before a send or an arrival is stopped.
  String get stopSendingTitle;
  String get stopSendingText;
  String get stopSendingTextOfText;
  String get keepSending;
  String get stopReceivingTitle;
  String stopReceivingText(String name);
  String get keepReceiving;

  /// Where an arrival was saved: "Saved in Documents/File Syncer".
  String savedIn(String folder);

  /// What a screen reader is told when a file did not get through.
  String notSentNamed(String name);
  String notSavedNamed(String name);

  /// What the two tabs are, for a screen reader.
  String get transfersTabs;

  /// The button beside a file that did not get to its device, and the one that confirms sending again.
  String get resend;

  /// The button of a result with files missing: every missing file goes again.
  String get resendAllUnsent;

  /// The question before one file is sent again.
  String get resendOneTitle;

  /// The question before every missing file is sent again.
  String get resendAllTitle;

  /// Under the question about sending again, over the list of what goes.
  String get resendText;

  /// What a screen reader says of the button beside a file: "Resend Beach.jpg to iPad".
  String resendFileTo(String file, String device);

  /// The heading of a send whose missing files go again.
  String get resendingTitle;

  /// A device's tile while its missing files go again: "Resending · 40%".
  String resendingPercent(String percent);

  /// Home's panel while missing files go again.
  String resendingTo(String name);

  /// Beside a file that was to be sent again and can no longer be read on this device.
  String get needsAttention;

  /// In the question about sending again: the files that can no longer be read here, which are not sent.
  String resendLost(String names);

  /// In the question about sending again: the files of which the copy the app made for sending is gone, which are not sent.
  String resendLostCopy(String names);

  /// On the review of a folder: the devices that have not said that they keep folders may save the files beside each other.
  String mayLoseFolders(String names);

  /// The heading of the offer of an update.
  String get updateAvailable;

  /// Under that heading: the version that runs and the one that is offered.
  String updateFromTo(String current, String next);

  /// Over the lines of what the offered version brings.
  String whatsNewIn(String number);

  /// The row of a version the user skipped: it opens that version's lines.
  String alsoIncludedIn(String number);

  /// The button of the offer where the app cannot install by itself (a Mac).
  String get openDownloadPage;

  /// Puts the offer of an update away.
  String get later;

  /// What a screen reader says of the cross of the offer.
  String get dismissUpdate;

  /// The heading once the file of an update is handed to the system.
  String get readyToInstall;

  /// The heading at the first start after an update.
  String get upToDateTitle;

  /// Under that heading.
  String versionInstalled(String number);

  /// What the bar of the short guide says, which the question mark opens.
  String get help;

  /// The first step of the guide.
  String get helpConnectTitle;

  /// Under it: where the two buttons of adding a device are.
  String get helpConnectText;

  /// The second step of the guide.
  String get helpChooseTitle;

  /// Under it.
  String get helpChooseText;

  /// The third step of the guide.
  String get helpPickTitle;

  /// Under it: the cards this device has ([cards], as [names] joins them), and what Recent files and Media are where there are such cards.
  String helpPickText(
    String cards, {
    required bool media,
    required bool recent,
  });

  /// The fourth step of the guide.
  String get helpReviewTitle;

  /// Under it; a computer is clicked, a phone tapped.
  String helpReviewText({required bool desktop});

  /// The quiet line under the devices before the first move: what a
  /// finger does ([touch]) or a mouse. It is a button too: it starts
  /// choosing two devices by tapping.
  String reorderHint({required bool touch});

  /// The button of the guide, and what a screen reader's action says,
  /// that starts choosing two devices to exchange.
  String get reorderDevices;

  /// Under the devices while one is lifted and is over no other.
  String get dropOnAnother;

  /// Under the devices while the lifted one is over the device [name].
  String swapWith(String name);

  /// Under the devices while two are chosen by tapping: none yet.
  String get chooseToMove;

  /// The same once the device [name] is chosen.
  String swapWhich(String name);

  /// Under the devices after a move: the order is kept on this device,
  /// [name].
  String orderSaved(String name);

  /// Takes the move back.
  String get undo;

  /// Under the devices when the order could not be written.
  String get orderNotSaved;

  /// Tries to write it again.
  String get retry;

  /// Lets go of that line.
  String get dismiss;

  /// Where a tile stands among the others, for a screen reader: "2 of 6".
  String positionOf(int place, int count);

  /// What a screen reader is told once after a move: the two devices and
  /// where each stands now.
  String swappedPlaces(String a, int placeA, String b, int placeB, int count);

  /// What a screen reader is told when a move is given up.
  String get moveCancelled;

  /// A screen reader's actions on a tile: exchange it with the device
  /// before it, with the one after it.
  String get moveEarlier;
  String get moveLater;

  /// The heading of the guide's part about the order of the devices.
  String get helpArrangeTitle;

  /// Under it: how a finger ([touch]) or a mouse moves a device, and
  /// where the order is kept.
  String helpArrangeText({required bool touch});

  /// Then: the way without dragging.
  String helpArrangeTap({required bool touch});

  // Auto-sync folders.

  String get syncTitle;

  /// The heading of the page that sets up another one.
  String get syncNewTitle;

  /// The label of the small "i" beside auto-sync, and the title of
  /// what it opens.
  String get syncHowTitle;

  /// How auto-sync works, in short points, for the device that has the
  /// folder.
  List<String> get syncHowSending;

  /// The same for the device that receives: a [phone] cannot open a
  /// folder by itself, an iPhone or iPad has one place to save in, and
  /// only a Mac and an Android phone have the system's notification.
  List<String> syncHowReceiving({required bool phone});
  String get syncRowHint;

  /// **Auto-sync folders** with no folder yet: the three steps, each
  /// with a line under it.
  List<(String, String)> get syncSteps;

  /// The three steps of [keepRunningTitle], in the settings of a HONOR.
  List<(String, String)> get keepRunningSteps;

  /// The line of Home that opens **Auto-sync folders**: with no folder
  /// yet, and with [standing], how the folders stand ("3 folders · Up to
  /// date").
  String get syncHomeSetUp;
  String syncHomeLine(String standing);
  String get syncReceiveOnly;
  String syncFolders(int count);
  String get syncActive;
  String get syncPaused;
  String get syncPending;
  String get syncNeedsAttention;
  String get syncUpToDate;
  String get syncSyncing;
  String get syncStorageFull;
  String get syncDeclinedPill;
  String get syncStoppedPill;
  String get syncWaitingPill;
  String get syncCheckingPill;
  String get syncNeedsUpdate;
  String get syncFolderHeading;
  String get syncChooseFolder;
  String get syncChooseFolderHint;

  /// Over **Review auto-sync** while it is off: what is missing.
  String get syncNeedsFolder;
  String get syncNeedsDevice;
  String get syncFolderMessage;
  String get syncChange;
  String get syncWhatToCopy;
  String get syncNewOnly;
  String syncNewOnlyHint(int count);
  String get syncExistingAndNew;
  String syncExistingHint(int count, int bytes);
  String get syncCounting;
  String get syncScanIncomplete;
  String get syncFolderUnreadable;
  String get syncIssueReceiving;
  String get syncIssueIncoming;
  String get syncIssueRule;
  String get syncIssueUnavailable;
  String syncIssueAnother(String name);
  String get syncCopyTo;
  String get syncChooseDevices;
  String get syncChooseDevicesHint;
  String get syncChangeDevices;
  String get syncEditorNote;
  String get syncReview;
  String syncDone(int count);
  String get syncDevicesNote;
  String get syncNoDevices;
  String syncUpdateOn(String name);
  String get syncUpdateText;
  String get syncWhenOnline;
  String get syncNewOnlyReview;
  String syncExistingReview(int count, int bytes);
  String get syncReviewNote;
  String get syncStart;
  String get syncAddFolder;
  String get syncSetUpFolder;
  String syncLastChecked(String ago);
  String get syncNotChecked;
  String get syncCheckNow;
  String get syncNewOnlyDetail;
  String get syncExistingDetail;
  String get syncIncludeExisting;
  String syncIncludeMeta(int count, int bytes);
  String get syncIncludeTitle;
  String syncExistingCount(int count, int bytes);
  String get syncIncludeText;
  String get syncIncludeNote;
  String syncIncludeAction(int count);
  String get syncNothingToInclude;
  String syncFilesSaved(int count);
  String syncAlreadyThere(int count);
  String syncFilesWaiting(int count);
  String syncCopyingFiles(int count);
  String get syncApproveWhenOnline;
  String get syncChecksStopped;
  String get syncDeclinedLine;
  String get syncStoppedLine;
  String get syncEarlierAsked;
  String get syncEarlierDeclined;
  String get syncNothingYet;
  String syncUnreadable(int count);
  String get syncLookingIn;
  String get syncAllUpToDate;
  String get syncAllUpToDateText;
  String syncApproveOn(String name);
  String get syncApproveText;
  String get syncCopyingTitle;
  String get syncCopyingText;
  String get syncPausedTitle;
  String syncPausedText(String folder);
  String get syncAccessLost;
  String get syncFolderGone;
  String get syncAccessText;
  String syncFreeUp(String name);
  String get syncFreeUpText;
  String get syncCatchUp;
  String get syncCatchUpText;
  String get syncStoppedTitle;
  String get syncStoppedText;
  String syncDeclinedOn(String name);
  String syncStoppedOn(String name);
  String get syncAskAgainText;
  String get syncPause;
  String get syncResume;
  String get syncTryAgain;
  String get syncChooseAgain;

  /// A folder of auto-sync had files and lists none now.
  String get syncFolderEmpty;

  /// Under [syncFolderEmpty], on an Android phone.
  String get syncFolderEmptyText;

  /// The user says that a folder which lists no files has none.
  String get syncFolderIsEmpty;
  String get syncAskAgain;
  String get syncAddDevice;
  String get syncRemoveDevice;
  String syncRemoveTitle(String name);
  String get syncRemoveText;
  String get syncRemoveAction;
  String get syncStopTitle;
  String get syncStopHead;
  String get syncStopText;
  String get syncStopAction;
  String get syncLostTitle;
  String get syncLostText;
  String get syncGotIt;
  String get syncSuspendedTitle;
  String get syncSuspendedText;
  String get syncIncomingTitle;
  String get syncIncomingHint;
  String get syncHeading;
  String syncRequestsWaiting(int count);
  String get syncRequests;
  String get syncReviewRequest;
  String get syncIncomingEmpty;
  String get syncIncomingEmptyText;
  String get syncAllowTitle;
  String syncAllowLead(String name);
  String syncFolderOn(String folder, String name);
  String syncAllowMetaAll(int count, int bytes);
  String get syncAllowMetaNew;
  String get syncSavedIn;
  String get syncSaveTo;
  String get syncAfterArrive;
  String get syncNotifyMe;
  String get syncOpenFolder;
  String get syncSaveQuietly;
  String get syncShowInApp;
  String get syncNotifyHint;
  String get syncOpenHint;
  String get syncQuietHint;
  String get syncInAppHint;
  String get syncNoticesOffHint;
  String get syncAllowNote;
  String get syncAllow;
  String get syncEarlierTitle;
  String syncEarlierLead(String name);
  String syncEarlierMeta(int count, int bytes);
  String get syncNewKeep;
  String get syncNewKeepText;
  String get syncAllowOnce;
  String get syncOverlap;
  String get syncShowFiles;
  String get syncOnlyThisFolder;
  String get syncStopReceivingHead;
  String syncStopReceivingText(String device);
  String get syncRequestDeclined;
  String get syncRequestDeclinedText;
  String get syncReceivingStopped;
  String get syncReceivingStoppedText;
  String syncEndedBy(String name);
  String get syncEndedText;
  String get syncRemoveFromList;
  String get syncCannotSave;
  String get syncCannotSaveText;
  String syncReceivingNow(int done, int count);
  String get syncNoFilesYet;
  String syncSavedTitle(int count);
  String syncSavedFrom(String from, String folder);
  String get syncShow;
  String syncCopyingTo(String folder, String name);
  String syncReceivingFolder(String folder, String name);
  String syncFilesOf(int done, int count);
  String get syncThisFolder;
  String get syncThisFolderHint;

  // Activity: the history of what was sent and received.

  /// The time of day of [local], as the history shows it: "09:12".
  String timeOfDay(DateTime local) =>
      '${_two(local.hour)}:${_two(local.minute)}';
  String get activity;
  String get backToSend;
  String get activityBackWord;
  String get activitySearchHint;
  String get activitySearchLabel;
  String get clearSearch;
  String get activityAll;
  String get activitySent;
  String get activityReceived;
  String get activityDirection;
  String get filterActivity;
  String get filterDevice;
  String get filterShow;
  String get allDevices;
  String activityCategory(ActivityCategory category);
  String get filterNote;
  String get filterReset;
  String get showActivity;
  String get filterClear;
  String get clearFilters;
  String get activityToday;
  String get activityYesterday;
  String activityDate(DateTime day, {required bool year});
  String transfers(int count);
  String get expandAll;
  String get collapseAll;

  /// On the arrow of a transfer in Activity's list: what a tap on it
  /// does, and the same said with the transfer for a screen reader.
  String get showFiles;
  String get hideFiles;
  String showFilesOf(String transfer);
  String hideFilesOf(String transfer);
  String toWho(String who);

  /// After "Sent": what was shared by link ("Sent by link").
  String get activityByLink;
  String fromWho(String who);
  String toWhoHead(String who);
  String fromWhoHead(String who);
  String activityDevices(int count);
  String devicesOf(int done, int all);
  String activityCount(ActivityOutcome outcome, int count);
  String activityOutcome(ActivityOutcome outcome);
  String activityWhy(ActivityWhy why);
  String matchOf(int matched, int total);
  String get activityTextMessage;
  String get activityAutoSync;
  String get noActivityTitle;
  String get noActivityText;
  String get noMatchTitle;
  String get noMatchText;
  String get activityUnreadTitle;
  String get activityUnreadText;
  String get activityTryAgain;
  String get receivedFile;
  String get sentFile;
  String get fileDetails;
  String get textDetails;
  String get transferDetails;
  String get activitySavedIn;
  String get originalIn;
  String get lastLocation;
  String get activityStatus;
  String get originalName;
  String get activityFolder;
  String get contentsNotStored;
  String get copyKept;
  String alreadyThereNote(String name);
  String savedThereAs(String name);
  String get sentAsCopy;
  String get textNote;
  String get fileGoneTitle;
  String get fileGoneText;
  String get originalGoneTitle;
  String get originalGoneText;
  String get declinedHere;
  String get notSavedHere;
  String get stoppedHere;
  String get stoppedSending;
  String get viewFile;
  String get viewOriginal;
  String get showInFolder;
  String viewAllFiles(int count);
  String get filesInTransfer;

  // Activity: sending again from the history.

  /// "Retry for iPad only".
  String retryForOnly(String device);

  /// "Retry for 2 devices only".
  String retryForDevices(int count);
  String get sendAgain;

  /// "Retry 5 unfinished files".
  String retryUnfinished(int count);
  String get chooseOriginalAgain;
  String get chooseAgainHint;

  /// "MacBook Pro received the file. Only iPad needs another attempt."
  String onlyNeedsAttempt(List<String> have, List<String> miss);

  /// "iPad is offline. Reconnect it to retry."
  String offlineToRetry(List<String> devices);

  /// In the review of a retry, while a device is away.
  String offlineNoSend(List<String> devices);

  /// "Only iPad will receive the file. MacBook Pro already has it."
  String onlyWillReceive(List<String> to, List<String> have, int count);

  /// A device that was forgotten: nothing is sent to it again.
  String notYourDevice(List<String> devices);

  /// Of a transfer: originals that are left out of a retry.
  String originalsLeftOut(int count);
  String get stoppedCanRetry;

  /// The other device said no to what was sent.
  String declinedThere(String device);
  String get cantOpenFile;

  /// **Show in folder** on a phone that has no app for it.
  String get cantShowFolder;

  /// The button that asks the sender for what did not arrive.
  String get getRest;

  /// What the sender [name] said when it was asked for what did not
  /// arrive ([getRest]): it sends it, it is still at it, it cannot any
  /// more; and that it said nothing.
  String restComing(String name);
  String restBusy(String name);
  String restGone(String name);
  String restNoAnswer(String name);

  /// How to keep the app from being stopped by the phone.
  String get keepRunningTitle;

  /// Under [keepRunningTitle], on Home of a HONOR phone.
  String get keepRunningMeta;

  /// What a tap on the panel does, for a screen reader.
  String get keepRunningHow;

  /// What [keepRunningTitle] is about.
  String get keepRunningText;

  /// Under the steps of [keepRunningTitle].
  String get keepRunningNames;
  String get selectFileHint;
  String get viewActivity;
  String get helpActivityText;
  String get helpActivityPrivate;
  String get privacy;
  String get activityHistory;
  String get activityHistoryNote;

  /// **Settings → App → Logs**: the log that can be copied and sent to
  /// whoever looks for the cause of a problem.
  String get logs;
  String get logsNote;

  /// The heading over Logs in the settings: help, not privacy.
  String get troubleTitle;
  String get logsText;
  String get copyLastHour;
  String get copyLastDay;
  String get copyLastWeek;
  String logsCopied(int lines);
  String get logsEmpty;
  String get activityHistoryOpen;
  String get showThumbnails;
  String get thumbnailsNote;
  String get activityKeeps;
  String get clearHistory;
  String get clearHistoryTitle;
  String get clearHistoryText;
  String get clearHistoryFailed;

  // The page of recent files.

  /// The page, and its card on Home; the short one for a small card.
  String get recentTitle;
  String get recentShort;

  /// Over the list while nothing is ticked.
  String get recentPick;

  /// The button of the page where the files go into a link; to the user's
  /// own devices it is [reviewCount].
  String recentShare(int count);
  String get recentNone;
  String get recentNoneText;
  String get recentFailed;

  /// Under the list: the folders the system keeps closed.
  String recentClosed(List<String> folders);

  /// The button that shows the files as squares, and the one that shows
  /// them one under the other again.
  String get recentAsSquares;
  String get recentAsList;

  // One file over the whole screen.

  /// What the sign with the two arrows does with the file [name].
  String viewFull(String name);

  /// A film or a picture that takes its time.
  String get viewOpening;

  /// The box under the file that ticks it, as the list does.
  String get viewSelect;
  String get viewBefore;
  String get viewNext;
  String get viewElsewhere;
  String get viewCant;

  // Sharing files by link with somebody who has no File Syncer.

  /// The page, and the row that opens it from the review.
  String get linkTitle;

  /// The button beside **What to send**, where there is little room.
  String get linkButton;
  String get linkLead;
  String get linkFor;
  String get linkOpening;

  /// Over the link and its code: what to do with them.
  String get linkHandOver;
  String get linkCode;

  /// "Works until 13:05".
  String linkUntil(DateTime until);
  String get linkSend;
  String get linkCopyBoth;
  String get linkCopyLink;
  String get linkCopied;

  /// What is given to a messenger: the link, the code, and what to do.
  String linkMessage(String address, String code, DateTime until);

  // How it stands.
  String get linkNobody;
  String get linkOpened;
  String linkGoing(String percent);
  String linkGivenCount(int given, int total);
  String linkTriesLeft(int tries);
  String get linkFileGoing;
  String get linkFileGiven;
  String get linkFileBroken;
  String get linkFileGone;

  // What to mind.
  String get linkSameWifi;
  String get linkKeepOpen;
  String get linkMoved;
  String get linkOffline;

  // Its end.
  String get linkStop;
  String get linkClosed;
  String get linkHourOver;
  String get linkHourOverGoing;
  String get linkTooMany;
  String get linkNew;
  String get linkFailed;
  String get linkNoNetwork;
  String get linkNothingLeft;

  /// One link at a time: what is asked before an open one is closed.
  String get linkReplaceTitle;
  String get linkReplaceText;
  String get linkReplace;

  /// The phone's permanent notification while a link is open.
  String get linkNotice;

  /// What the "i" beside **By link** explains, in short points: what is
  /// done, who it is for, and what it needs.
  String get linkHowTitle;
  List<String> get linkHow;

  /// What the page says that a shared link opens in somebody's browser, by
  /// the names its script has for the words (`assets/link/page.html`).
  /// What stands in braces is filled in there.
  Map<String, String> get linkPage;
}

class _En extends Strings {
  const _En({super.windows, super.apple});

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
  String inFolder(String folder) => 'in $folder';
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
      'Wi-Fi, and open File Syncer on $target.';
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
      'Text wasn’t sent. Open Text to try your draft again.';
  @override
  String sent(int count, String target) => 'Sent $count to $target.';

  @override
  String staleThere(String target) =>
      'The receiving folder on $target changed. Check the files again.';

  @override
  String get briefStale => 'Folder changed';

  @override
  String sentSkipped(int sent, int skipped, String target) =>
      'Sent $sent to $target. $skipped already there.';

  @override
  String alreadyThere(int count, String target) => count == 1
      ? 'The file is already on $target.'
      : 'All $count files are already on $target.';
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
  String get stopSending => 'Stop sending';
  @override
  String get stopReceiving => 'Stop receiving';
  @override
  String get filesSaved => 'Files saved';
  @override
  String get receivingStopped => 'Receiving stopped';
  @override
  String get receivingInterrupted => 'Receiving interrupted';
  @override
  String get fromHeading => 'From';
  @override
  String get receivedKept => 'Completed files stay in your receiving folder.';
  @override
  String get receivedAgain =>
      'To get the rest, send them again from the other device.';
  @override
  String savedCount(int saved, int count) => '$saved of $count saved';
  @override
  String get stopAllWaiting => 'Stop all waiting sends';
  @override
  String sendsWaiting(int count) => '$count sends waiting';
  @override
  String get showDetails => 'Show details';
  @override
  String leaveOut(String name) => 'Don’t send $name';
  @override
  String get fileSent => 'Sent';
  @override
  String get fileSaved => 'Saved';
  @override
  String get fileNotSent => 'Not sent';
  @override
  String get afterTransfer => 'Starts when the transfer under way is over.';

  @override
  String get reviewBefore => 'Review before sending';
  @override
  String toDevices(int count) => 'To ${deviceCount(count)}';
  @override
  String get editFiles => 'Edit files';
  @override
  String newFiles(int count) => count == 1 ? '1 new file' : '$count new files';
  @override
  String readyToSend(int count) => 'Ready to send';
  @override
  String alreadyOn(int count, String name, {bool all = false}) => count == 1
      ? '1 file is already on $name'
      : '${all ? 'All ' : ''}$count files are already on $name';
  @override
  String get contentsMatch => 'The contents match exactly.';
  @override
  String willSkip(int count) =>
      count == 1 ? 'We’ll skip it.' : 'We’ll skip them.';
  @override
  String get nothingNeedsSending => 'Nothing needs to be sent.';
  @override
  String originalsStay(int count) => count == 1
      ? 'The original will stay unchanged.'
      : 'The originals will stay unchanged.';
  @override
  String copiesAnyway(int count) => switch (count) {
    1 => 'Save a copy anyway',
    2 => 'Save both as copies anyway',
    _ => 'Save all $count as copies anyway',
  };
  @override
  String copiesAnywayOn(int count, String name) =>
      '${copiesAnyway(count)} on $name';
  @override
  String toSend(String size) => '$size to send';
  @override
  String toSkip(String size) => '$size to skip';
  @override
  String asCopies(int count) => count == 1 ? '1 as a copy' : '$count as copies';
  @override
  String get nothingSentYet => 'Nothing sent yet';
  @override
  String sendNew(int count) => 'Send ${newFiles(count)}';
  @override
  String sendFilesAndCopies(int files, int copies) =>
      'Send ${this.files(files)} + ${copiesCount(copies)}';
  @override
  String sendCopies(int count) => 'Send ${copiesCount(count)}';
  @override
  String sendToNamed(String name) => 'Send to $name';
  @override
  String get checkRequired => 'Check required';
  @override
  String get checkingNow => 'Checking…';
  @override
  String planSend(int count) => 'Send $count';
  @override
  String planSkip(int count) => 'Skip $count';
  @override
  String copiesCount(int count) => count == 1 ? '1 copy' : '$count copies';
  @override
  String get hasEverything => 'Up to date';
  @override
  String checkingFile(String name, int done, int total) =>
      'Checking $name · $done of $total';
  @override
  String checkingOn(String name) => 'Checking files on $name…';
  @override
  String get checkingHint =>
      'Comparing file details and contents. No files have been sent.';
  @override
  String couldntCheck(String name) => 'Couldn’t check $name';
  @override
  String couldntCheckCount(int count) => 'Couldn’t check ${files(count)}';
  @override
  String couldntCheckHelp(int count) =>
      'Try again or remove ${count == 1 ? 'it' : 'them'} from your '
      'selection. Nothing has been sent.';
  @override
  String differentNote(int count, int total, String name, String example) {
    final who = total == 1
        ? 'It has'
        : count == 1
        ? '1 of them has'
        : '$count of them have';
    return count == 1
        ? '$who the same name as a file on $name but different contents. '
              'It’ll be saved with a number, like $example.'
        : '$who the same name as files on $name but different contents. '
              'They’ll be saved with a number, like $example.';
  }

  @override
  String offlineAtReview(String name) =>
      '$name is offline. We’ll check it when it connects and skip files it '
      'already has.';
  @override
  String cannotCheck(String name, {bool folders = false}) =>
      '$name can’t check for duplicates yet'
      '${folders ? ' and may save these files without their folders' : ''}. '
      'Update File Syncer there. Files it already has will be saved as '
      'numbered copies.';
  @override
  String get fileChanged =>
      'A file changed. We checked again — review and send.';
  @override
  String get newFilesTitle => 'New files';
  @override
  String alreadyOnTitle(String names) => 'Already on $names';
  @override
  String sentBefore(int count) =>
      'You may have sent ${count == 1 ? 'this file' : 'these files'} '
      'before. The contents match exactly.';
  @override
  String copyAs(String name) => 'Copy as $name';
  @override
  String get backToReview => 'Back to review';
  @override
  String get editSelection => 'Edit selection';
  @override
  String pickedCount(int count, String size) => '$count selected · $size';
  @override
  String get clearSelection => 'Clear selection';
  @override
  String willCheckOn(List<String> names) {
    final where = switch (names.length) {
      1 => names.single,
      2 => 'both devices',
      final n => 'all $n devices',
    };
    return 'File Syncer will check the selected files on $where before '
        'you send.';
  }

  @override
  String reviewCount(int count) => 'Review ${files(count)}';
  @override
  String includeFile(String name) => 'Include $name';

  @override
  String skippedGroup(int count, String name) =>
      'Skipped · $count — already on $name';
  @override
  String get fileSkipped => 'Skipped';
  @override
  String get copyMark => 'Copy';
  @override
  String get briefNothingToSend => 'Nothing to send';
  @override
  String sentCount(int count) => '$count sent';
  @override
  String skippedCount(int count) => '$count skipped';
  @override
  String copiesSaved(int count) => '${copiesCount(count)} saved';
  @override
  String get checkingDuplicates => 'Checking for duplicates…';
  @override
  String get transferDeclined => 'Transfer declined';
  @override
  String get nothingSentOrCopied => 'Nothing was sent or copied.';
  @override
  String saveChecked(int fresh, int copies) => fresh > 0 && copies > 0
      ? 'Save ${newFiles(fresh)} and ${copiesCount(copies)}?'
      : copies > 0
      ? 'Save ${copiesCount(copies)}?'
      : 'Save ${newFiles(fresh)}?';
  @override
  String get numberedCopies => 'Numbered copies';
  @override
  String alreadyHereSkipped(int count) => 'Already here · skipped $count';
  @override
  String get originalsUnchanged => 'Your original files will stay unchanged.';
  @override
  String get accept => 'Accept';
  @override
  String savedOnly(int count) => '$count saved';
  @override
  String skippedHere(int count) => '$count already here — skipped';

  @override
  String get reviewFiles => 'Review files';
  @override
  String get perDevice => 'per device';
  @override
  String moreFiles(int count) => 'and $count more';
  @override
  String get nothingSelected => 'Nothing selected';
  @override
  String get chooseMoreFiles => 'Choose more files';
  @override
  String get folderAndFiles => 'Folder and separate files';
  @override
  String get folderKind => 'Folder';
  @override
  String foldersCount(int count) => count == 1 ? '1 folder' : '$count folders';
  @override
  String get includesSubfolders => 'Includes subfolders';
  @override
  String get foldersAndFiles => 'Folders and separate files';
  @override
  String day(DateTime at) => _day(at, year: true);
  @override
  String get sortBy => 'Sort by';
  @override
  String sortChoice(ReviewSort by) => switch (by) {
    ReviewSort.original => 'Original',
    ReviewSort.size => 'Size',
    ReviewSort.date => 'Date',
  };
  @override
  String sortedAs(ReviewOrder order) => switch ((order.by, order.reversed)) {
    (ReviewSort.original, _) => 'Original order',
    (ReviewSort.size, false) => 'Largest first',
    (ReviewSort.size, true) => 'Smallest first',
    (ReviewSort.date, false) => 'Newest first',
    (ReviewSort.date, true) => 'Oldest first',
  };
  @override
  String sendToCount(int devices) =>
      devices <= 1 ? 'Send' : 'Send to $devices devices';
  @override
  String get paste => 'Paste';
  @override
  String get nothingToPaste => 'Nothing to paste.';
  @override
  String get clipboardRefused => 'Can’t read the clipboard.';
  @override
  String characters(int count) =>
      count == 1 ? '1 character' : '$count characters';
  @override
  String get textTooLongHere => 'Text is too long. Shorten it to send.';
  @override
  String saveToFolder(String folder) => 'Save to $folder';
  @override
  String get copiedText => 'Copied';
  @override
  String savedAs(String name) => 'Saved as $name';
  @override
  String get cantCopy => 'Couldn’t copy. Try again.';
  @override
  String get composeTo => 'To';
  @override
  String get message => 'Message';
  @override
  String get preparingTitle => 'Preparing files';
  @override
  String get textTooLong =>
      'Text is too long. Shorten your draft in Text and try again.';
  @override
  String get wentWrong => 'Something went wrong. Try again.';
  @override
  String get chooseDeviceFirst => 'Choose a recipient to start sending.';

  @override
  String get sendTo => 'Send to';
  @override
  String get noDevices => 'No devices nearby';
  @override
  String get cancel => 'Cancel';
  @override
  String get sendFiles => 'Files';
  @override
  String get sendFolder => 'Folders';
  @override
  String get sendMedia => 'Media';
  @override
  String get sendTextButton => 'Text';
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
  String get appearance => 'Appearance';
  @override
  String get appearanceSystem => 'System';
  @override
  String get appearanceLight => 'Light';
  @override
  String get appearanceDark => 'Dark';
  @override
  String get appearanceSystemNote =>
      'Matches this device’s light or dark mode.';
  @override
  String get appearanceLightNote => 'Always use light mode on this device.';
  @override
  String get appearanceDarkNote => 'Always use dark mode on this device.';
  @override
  String get switchToDark => 'Switch to dark mode';
  @override
  String get switchToLight => 'Switch to light mode';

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
  String get showInFinder => windows ? 'Show in Explorer' : 'Show in Finder';
  @override
  String get afterSaved => 'After saving';
  @override
  String get justNotify => 'Just notify me';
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
  String get menuSettings => 'Settings…';
  @override
  Map<String, String> get macMenu => const {
    'orderFrontStandardAboutPanel:': 'About File Syncer',
    'menu:Services': 'Services',
    'hide:': 'Hide File Syncer',
    'hideOtherApplications:': 'Hide Others',
    'unhideAllApplications:': 'Show All',
    'terminate:': 'Quit File Syncer',
    'menu:Edit': 'Edit',
    'undo:': 'Undo',
    'redo:': 'Redo',
    'cut:': 'Cut',
    'copy:': 'Copy',
    'paste:': 'Paste',
    'delete:': 'Delete',
    'selectAll:': 'Select All',
    'menu:View': 'View',
    'menu:Window': 'Window',
    'performMiniaturize:': 'Minimize',
    'performZoom:': 'Zoom',
    'performClose:': 'Close Window',
    'arrangeInFront:': 'Bring All to Front',
    'menu:Help': 'Help',
    'openHelp:': 'File Syncer Help',
  };
  @override
  String get menuQuit => 'Quit';
  @override
  String get quitNote =>
      'Closing the window keeps File Syncer running: its icon stays next '
      'to the clock. Quit to stop receiving.';
  @override
  String get quitApp => 'Quit File Syncer';
  @override
  String get chooseFolderPrompt => 'Choose';
  @override
  String get chooseFolderMessage => 'Choose where received files are saved';
  @override
  String get chooseFilesPrompt => 'Send';
  @override
  String get chooseFilesMessage => 'Choose the files or folders to send';
  @override
  String get dropToSend => 'Drop the files here to send them';
  @override
  String get dropInvite => 'Or drag files and folders into this window';
  @override
  String get sendFolderMessage => 'Choose the folder to send';
  @override
  String get folderNothing => 'No files to send were found in that folder.';
  @override
  String get nothingCopied =>
      'No copied files to paste. Copy files first, then paste them here.';

  @override
  String get settings => 'Settings';
  @override
  String get backToHome => 'Back to home';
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
  String get folderNotSavableText =>
      'Android lets File Syncer save only into Download and Documents. '
      'Choose a folder inside one of them.';
  @override
  String get allowAccess => 'Allow file access';
  @override
  String get phoneNote =>
      'This ${apple ?? 'phone'} receives only while File Syncer is on '
      'screen.';
  @override
  String get preparingFiles => 'Getting your selection ready…';
  @override
  String get filesFolder => 'Files app › File Syncer';
  @override
  String notRead(int count) => "Couldn't read ${files(count)}";
  @override
  String sharedReady(int count) => '${files(count)} ready to send';
  @override
  String get sharedOneReady => 'Ready to send';
  @override
  String get sharedTextReady => 'Text ready to send';
  @override
  String get cardsChoose => 'Select a device first.';
  @override
  String get cardsBusy => 'You can send more when this send ends.';
  @override
  String get sharedChoose => 'Choose the devices to send to, then tap Review.';
  @override
  String get sharedChooseDesk =>
      'Choose the devices to send to, then click Review.';
  @override
  String get sharedBusy =>
      'Another send is under way. You can review when it is over.';
  @override
  String get sharedReview => 'Review';
  @override
  String get changeDevices => 'Change devices';
  @override
  String get sharedNotReadText =>
      'The app that shared them did not let File Syncer read them. Share '
      'them again, or choose them with Files.';
  @override
  String get notReadText =>
      'They may be in iCloud and not on this device. Connect to the '
      'internet, open them in Photos, then send them again.';
  @override
  String get folderNotRead => "Couldn't read the folder";
  @override
  String get folderNotReadText =>
      'Some of it may be in iCloud and not on this device, or there is '
      'not enough free space. Open the folder in Files, wait until it is '
      'downloaded, then send it again.';
  @override
  String get phoneNoteBackground =>
      'Android shows a notification for as long as File Syncer can '
      'receive.';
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
  String get firstDevice => 'Set up my first device';
  @override
  String get firstDeviceHint => 'Choose this on one device only: your first.';
  @override
  String get joinMineHint =>
      'File Syncer is already on another device? Enter its code here.';
  @override
  String get circleSetupText =>
      'Install File Syncer on each of your devices and use the same '
      'Wi\u2011Fi. You connect them once, with six digits.';
  @override
  String get addDevice => 'Add another device';
  @override
  String get addingText =>
      'On the new device, choose "Join my devices". Enter this code '
      'there.';
  @override
  String addingOpenFor(Duration left) => 'Expires in ${clock(left)}';
  @override
  String get addingWaiting => 'Waiting for the new device…';
  @override
  String get addingKeepOpen =>
      'Keep this screen open and use the same Wi-Fi on both devices.';
  @override
  String get connectedTitle => 'Connected';
  @override
  String get connectedText =>
      'You can now send files and text between these devices.';
  @override
  String get expiredTitle => 'Code expired';
  @override
  String get showNewCode => 'Show a new code';
  @override
  String get tooManyTitle => 'Too many attempts';
  @override
  String addedName(String name) => 'Added: $name';
  @override
  String get addingTooMany =>
      'Three wrong tries closed this code. Show a new code, then try '
      'again.';
  @override
  String get addingExpired =>
      'The five minutes are up. Start again with a fresh code.';
  @override
  String get addingStrangers =>
      'Wrong tries can come from someone else on this Wi-Fi.';
  @override
  String get joinText =>
      'On a device you already use, open Settings → Devices → Add '
      'another device. It will show six digits.';
  @override
  String get joinLooking => 'Looking for your other device…';
  @override
  String get joinIncomplete => 'Enter all six digits.';
  @override
  String get joinLeaves =>
      'Joining will disconnect this device from your current devices.';
  @override
  String get codeHere => 'Here';
  @override
  String get codeOther => 'Other';
  @override
  String get addDeviceHint => 'Show a code here. Type it on the new device.';
  @override
  String get joinMineCard =>
      'Get a code from your other device. Enter it here.';
  @override
  String get missingDevice => 'Missing a device?';
  @override
  String get missingDeviceText => 'Check both devices on the same Wi-Fi.';
  @override
  String get recoveryTitle => 'Encryption & recovery';
  @override
  String get recoveryText =>
      'Only your devices share the key that protects your files and '
      'text. Any device you’ve set up can add another.';
  @override
  String get lostDevice => 'Lost a device?';
  @override
  String get lostDeviceText =>
      'Create a new key and add just the devices you still have.';
  @override
  String get resetEncryption => 'Reset encryption';
  @override
  String get resetTitle => 'Reset encryption?';
  @override
  String get resetWarning =>
      'This device will get a new key. Active sends will stop. You’ll '
      'need to add each of your other devices again.';
  @override
  String get newKeyTitle => 'New key created';
  @override
  String get newKeyText => 'Add your other devices again, one at a time.';
  @override
  String get rename => 'Rename';
  @override
  String get renameTitle => 'Rename this device';
  @override
  String get nameBlank => 'Enter a name first.';
  @override
  String get tabSetup => 'Devices';
  @override
  String get tabReceiving => 'Receiving';
  @override
  String get tabApp => 'App';
  @override
  String get settingsSections => 'Settings sections';
  @override
  String get changeFolder => 'Change folder';
  @override
  String get backgroundGroup => 'Background';
  @override
  String get openInFiles => 'Open in Files';
  @override
  String get startAtLoginFailed =>
      'Couldn’t turn on Start at login. Check that the system allows '
      'it, then try again.';
  @override
  String get privacyPolicy => 'Privacy policy';
  @override
  String get privacyPolicyOpens => 'Privacy policy, opens in the browser';
  @override
  String get privacyPolicyFailed =>
      'Couldn’t open the browser. The policy is at this address:';
  @override
  String get joinNoMatch => 'That code didn’t match. Check the other screen.';
  @override
  String get joinNobody =>
      'No device is showing a code right now. Open "Add another '
      'device" on one of your devices.';
  @override
  String get joinFailed => "Couldn't add this device. Try again.";
  @override
  String get joinNewDigits =>
      'This code was tried too often. Show a new code on the other '
      'device, then try again.';
  @override
  String get joinMine => 'Join my devices';
  @override
  String get joinButton => 'Join devices';
  @override
  String get outdatedHint => 'update File Syncer there';
  @override
  String stoppedNewKey(int sent, int total) => sent == 0
      ? 'Stopped: this device has a new key.'
      : 'Stopped: this device has a new key. Sent $sent of $total.';

  @override
  String get noDevicesHelp => 'Open File Syncer on the same Wi-Fi.';
  @override
  String get noDevicesYet => 'No devices yet';
  @override
  String get noDevicesYetHelp =>
      'Add your other device here. It takes six digits, once.';
  @override
  String get alreadyAddedHelp =>
      'Already added? Open File Syncer on it, on the same Wi\u2011Fi.';
  @override
  String get searchAgain => 'Search again';
  @override
  String selectedCount(int count) => '$count selected';
  @override
  String get waitsForSelected => "We'll wait up to 10 min for offline devices.";
  @override
  String sameNameId(String tail) => 'ID ending $tail';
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
  String get deviceWaits => 'Next';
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
  String get waitingForApproval => 'Waiting for approval';
  @override
  String get sendingStopped => 'Sending stopped';
  @override
  String get waitingForDevice => 'Waiting for device';
  @override
  String get waitingForBusy => 'Waiting for a busy device';
  @override
  String get waitingTurn => 'Waiting its turn';
  @override
  String get sendingNow => 'Sending';
  @override
  String get fileQueued => 'Queued';
  @override
  String get textKind => 'Text';
  @override
  String get hide => 'Hide';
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
      'Check that all the devices use the same Wi-Fi, and open File Syncer '
      'on them.';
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
  String get thisPhone => 'This ${apple ?? 'phone'}';
  @override
  String get thisComputer => windows ? 'This PC' : 'This Mac';
  @override
  String get nameHint => 'This is the name your other devices see.';
  @override
  String get sixDigitCode => 'Enter that code here';
  @override
  String get accessTitle => 'Save incoming files';
  @override
  String get codeSetupTitle => 'Connect your devices';
  @override
  String get done => 'Done';
  @override
  String version(String number) => 'Version $number';
  @override
  String get updateToLatest => 'Check for updates';
  @override
  String get preferences => 'Preferences';
  @override
  String get checkingForUpdate => 'Checking…';
  @override
  String get upToDate => 'You have the latest version';
  @override
  String get cantCheckUpdate => 'Can’t check right now';
  @override
  String get autoUpdate => 'Check automatically';
  @override
  String get updatingTitle => 'Updating File Syncer';
  @override
  String get notUpdatedTitle => 'File Syncer was not updated';
  @override
  String get updateOpensPage =>
      'The download page opens in your browser. Replace the app in '
      'Applications, then open File Syncer again.';
  @override
  String get updateNow => 'Update now';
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
  @override
  String get watchTutorial => 'Watch how it works';

  @override
  String get checkConnection => 'Check connection';
  @override
  String get checkAgain => 'Check again';
  @override
  String get checkReady => 'This device is ready';
  @override
  String get checkNotReady => 'This device needs attention';
  @override
  String get checkLooking => 'Checking…';
  @override
  String get checkVpnOn =>
      'A VPN is on. Turn the VPN off on this device, then check again.';
  @override
  String get checkVpnSeemsOn =>
      'A VPN seems to be on. Turn the VPN off on this device, then check again.';
  @override
  String get checkVpnContinue => 'The VPN is off: continue';
  @override
  String get checkVpnOff => 'No VPN is on';
  @override
  String get checkHasAddress => 'Connected to Wi-Fi or cable';
  @override
  String get checkNoAddress => 'Not connected to Wi-Fi or cable';
  @override
  String get checkNoAddressHelp =>
      'Connect this device to the same Wi-Fi as the other one. Mobile data alone is not enough.';
  @override
  String get checkSetUp => 'Set up and ready to receive';
  @override
  String get checkNotSetUp => 'Not set up yet';
  @override
  String get checkNotSetUpHelp =>
      'Set up File Syncer on this device first. Until then other devices cannot send to it.';
  @override
  String get checkNotListening => 'Cannot receive right now';
  @override
  String get checkNotListeningHelp =>
      'Close File Syncer and open it again. If it does not help, restart this device.';
  @override
  String get checkHears => 'Hears other devices with File Syncer';
  @override
  String get checkHearsNone => 'Hears no other device with File Syncer';
  @override
  String get checkHearsNoneHelp =>
      'Open File Syncer on the other device and keep it on the screen, on the same Wi-Fi.';
  @override
  String get checkHearsNoneApple =>
      'Also check that File Syncer may find devices on the local network: Settings, Privacy & Security, Local Network.';
  @override
  String get checkHearsNoneWindows =>
      'Also check Windows Firewall: File Syncer must be allowed on private networks.';
  @override
  String get checkStillListening => 'Still listening…';
  @override
  String get checkPictures => 'Do the pictures match?';
  @override
  String get checkPicturesHelp =>
      'Open Check connection on the other device. Compare all three '
      'pictures in order.';
  @override
  String get checkMatch => 'They match';
  @override
  String get checkDiffer => 'They differ';
  @override
  String get checkMatched =>
      'These devices are on the same network and hear each other.';
  @override
  String get checkMatchedMore =>
      'If one is still missing in the app, the list below says why.';
  @override
  String get checkDiffered =>
      'These devices do not hear each other. The likely causes, most likely first:';
  @override
  String get checkCauseNetworks =>
      'They are on different Wi-Fi networks. A guest network is a different one, and two routers can hand out the same addresses.';
  @override
  String get checkCauseIsolation =>
      'The router keeps devices apart. In its settings this is called “client isolation” or “AP isolation”.';
  @override
  String get checkCauseFirewall =>
      'A firewall on the computer blocks File Syncer.';
  @override
  String get checkCauseAsleep =>
      'File Syncer is closed or asleep on the other device.';
  @override
  String get checkOnNetwork => 'On this network';
  @override
  String get checkNobody => 'No other device with File Syncer is heard.';
  @override
  String get checkYours => 'Yours';
  @override
  String get checkNotAdded => 'Not added';
  @override
  String get checkNotAddedHelp =>
      'Not added: File Syncer is on that device, but it is not connected '
      'to yours. If it is yours, add it here.';
  @override
  String get checkKindNotSetUp => 'Not set up';
  @override
  String get checkVersion1 => 'Version 1: update File Syncer there';
  @override
  String get copyReport => 'Copy report';
  @override
  String get reportTitle => 'Copy connection report?';
  @override
  String get reportNote =>
      'The report includes device names, local addresses and recent '
      'connection events. It excludes codes, keys, file names and '
      'sent text.';
  @override
  String get reportCopied => 'Report copied';
  @override
  String get fruitApple => 'apple';
  @override
  String get fruitBanana => 'banana';
  @override
  String get fruitGrapes => 'grapes';
  @override
  String get fruitOrange => 'orange';
  @override
  String get fruitLemon => 'lemon';
  @override
  String get fruitWatermelon => 'watermelon';
  @override
  String get fruitStrawberry => 'strawberry';
  @override
  String get fruitCherries => 'cherries';
  @override
  String get fruitPineapple => 'pineapple';
  @override
  String get fruitKiwi => 'kiwi';
  @override
  String get fruitPear => 'pear';
  @override
  String get fruitPeach => 'peach';
  @override
  String get tutorialTitle => 'How to use File Syncer';
  @override
  String get tutorialSteps => 'Steps';
  @override
  String get tutorialSoundOn => 'Turn sound on';
  @override
  String get tutorialSoundOff => 'Turn sound off';
  @override
  String get tutorialCaptionsOn => 'Show captions';
  @override
  String get tutorialCaptionsOff => 'Hide captions';
  @override
  String get tutorialPosition => 'Position in the video';
  @override
  String get play => 'Play';
  @override
  String get pause => 'Pause';
  @override
  String get tutorialFailed => 'This video can’t be played on this device.';

  @override
  String get nextSend => 'Next send';
  @override
  String get clearAll => 'Clear all';
  @override
  String get online => 'Online';
  @override
  String get offline => 'Offline';
  @override
  String lastSeen(String ago) => 'Last seen $ago';

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  String _day(DateTime at, {required bool year}) =>
      '${_months[at.month - 1]} ${at.day}${year ? ', ${at.year}' : ''}';

  @override
  String seenShort(SeenAgo ago, {required DateTime now}) => switch (ago.unit) {
    SeenUnit.justNow => 'just now',
    SeenUnit.minutes => '${ago.count}m ago',
    SeenUnit.hours => '${ago.count}h ago',
    SeenUnit.days => '${ago.count}d ago',
    SeenUnit.date => _day(
      ago.date!.toLocal(),
      year: ago.date!.toLocal().year != now.toLocal().year,
    ),
  };
  @override
  String seenLong(SeenAgo ago, {required DateTime now}) => switch (ago.unit) {
    SeenUnit.minutes => '${ago.count} min ago',
    SeenUnit.hours => '${ago.count} hr ago',
    SeenUnit.days => ago.count == 1 ? '1 day ago' : '${ago.count} days ago',
    _ => seenShort(ago, now: now),
  };
  @override
  String seenExact(DateTime at) =>
      '${_day(at, year: true)}, ${_two(at.hour)}:${_two(at.minute)}';
  @override
  String get tapToSelect => 'Tap to select';
  @override
  String devicesCount(int online, int offline) =>
      '$online online${offline > 0 ? ' · $offline offline' : ''}';
  @override
  String onlineCount(int count) => '$count online';
  @override
  String offlineCount(int count) => '$count offline';
  @override
  String seenTile(SeenAgo ago, {required DateTime now}) => switch (ago.unit) {
    SeenUnit.minutes => '${ago.count} min ago',
    SeenUnit.hours => ago.count == 1 ? '1 hour ago' : '${ago.count} hours ago',
    _ => seenLong(ago, now: now),
  };
  @override
  String get deviceType => 'Device type';
  @override
  String get typePhone => 'Phone';
  @override
  String get typeTablet => 'Tablet';
  @override
  String get typePc => 'Computer';
  @override
  String get typeUnknown => 'Device';
  @override
  String deviceTypeText(String name) =>
      'Choose how $name appears on your other devices over Wi-Fi.';
  @override
  String get onOtherDevices => 'On your other devices';
  @override
  String rangeOf(int from, int to, int total) => '$from–$to of $total';
  @override
  String get showMoreDevices => 'Show more devices';
  @override
  String get searchingShort => 'Searching';
  @override
  String get whatToSend => 'What to send';
  @override
  String sendingTo(String name) => 'Sending to $name';
  @override
  String sendingTextTo(String name) => 'Sending text to $name';
  @override
  String receivingFrom(String name) => 'Receiving from $name';
  @override
  String bytesLeft(int bytes) => '${size(bytes)} left';
  @override
  String etaShort(Duration left) => switch (_eta(left)) {
    (0, 0, final s) => '~$s sec',
    (0, final m, _) => '~$m min',
    (final h, 0, _) => '~$h h',
    (final h, final m, _) => '~$h h $m min',
  };
  @override
  String moreDevices(int count) =>
      count == 1 ? '1 more device' : '$count more devices';
  @override
  String get textMessage => 'Text message';
  @override
  String needsToAccept(String name) => '$name needs to accept';
  @override
  String waitingFor(String names) => 'Waiting for $names';
  @override
  String leftToReconnect(String clock) => '$clock left to reconnect';
  @override
  String busyLeft(String clock) => 'Busy · $clock left';
  @override
  String get deliveryIncomplete => 'Delivery incomplete';
  @override
  String unsentReview(int count) => '$count unsent · Review';
  @override
  String get textUnsentReview => 'Text not sent · Review';
  @override
  String viewAllTransfers(int count) => 'View all $count transfers';
  @override
  String get stopWaitingTitle => 'Stop waiting?';
  @override
  String stopWaitingText(String names) =>
      'What waits for $names will not be sent.';
  @override
  String get sendingTitle => 'Sending';
  @override
  String get receivingTitle => 'Receiving';
  @override
  String get timedOut => 'Timed out';
  @override
  String deviceCount(int count) => count == 1 ? '1 device' : '$count devices';
  @override
  String sendingPercent(String percent) => 'Sending · $percent';
  @override
  String get needsApproval => 'Needs approval';
  @override
  String notSentCount(int count) => '$count not sent';
  @override
  String toDevice(String name) => 'To $name';
  @override
  String deliveredTo(String name) => 'Delivered to $name';
  @override
  String openAppOn(String name) => 'Open File Syncer on $name.';
  @override
  String busyNow(String name) => '$name is busy with another transfer.';
  @override
  String get sameWifiVpn => 'Use the same Wi-Fi. A VPN can hide this device.';
  @override
  String needsToAcceptFiles(String name) => '$name needs to accept the files.';
  @override
  String get startsAfterCurrent => 'Starts after the current device.';
  @override
  String get didNotReturn => 'Device did not return in time.';
  @override
  String get followCurrent => 'Follow current transfer';
  @override
  String timeLeftLine(Duration left) => _sentence(timeLeft(left));
  @override
  String get textKept =>
      'The text is kept. Open $sendTextButton to send it again.';
  @override
  String sendingNowCount(int count) => 'Sending now · $count';
  @override
  String receivingNowCount(int count) => 'Receiving now · $count';
  @override
  String upNextCount(int count) => 'Up next · $count';
  @override
  String sentGroup(int count) => 'Sent · $count';
  @override
  String notSentGroup(int count) => 'Not sent · $count';
  @override
  String savedGroup(int count) => 'Saved · $count';
  @override
  String notReceivedGroup(int count) => 'Not received · $count';
  @override
  String goTo(String group) => 'Go to $group';
  @override
  String get largeAlone => 'Large files transfer one at a time.';
  @override
  String get fileNotSaved => 'Not saved';
  @override
  String get stopSendingTitle => 'Stop sending?';
  @override
  String get stopSendingText =>
      'This stops the send for every remaining device. Files already '
      'delivered stay on those devices. Partial files are discarded.';
  @override
  String get stopSendingTextOfText =>
      'This stops the send for every remaining device. What is already '
      'delivered stays there.';
  @override
  String get keepSending => 'Keep sending';
  @override
  String get stopReceivingTitle => 'Stop receiving?';
  @override
  String stopReceivingText(String name) =>
      'This stops all remaining files from $name. Files already saved stay '
      'here. Partial files are discarded.';
  @override
  String get keepReceiving => 'Keep receiving';
  @override
  String savedIn(String folder) => 'Saved in $folder';
  @override
  String notSentNamed(String name) => 'Not sent: $name';
  @override
  String notSavedNamed(String name) => 'Not saved: $name';
  @override
  String get transfersTabs => 'Transfers';

  @override
  String get resend => 'Resend';

  @override
  String get resendAllUnsent => 'Resend all unsent';

  @override
  String get resendOneTitle => 'Resend this file?';

  @override
  String get resendAllTitle => 'Resend all unsent files?';

  @override
  String get resendText =>
      'Only these files will be sent. Delivered copies stay as they are.';

  @override
  String resendFileTo(String file, String device) => 'Resend $file to $device';

  @override
  String get resendingTitle => 'Resending';

  @override
  String resendingPercent(String percent) => 'Resending · $percent';

  @override
  String resendingTo(String name) => 'Resending to $name';

  @override
  String get needsAttention => 'Needs attention';

  @override
  String resendLost(String names) =>
      'Can’t be read on this device any more: $names. Choose again to send.';

  @override
  String resendLostCopy(String names) =>
      'The copy made for sending is no longer on this device: $names. Choose again to send.';

  @override
  String mayLoseFolders(String names) =>
      '$names may save these files without their folders. Update File Syncer there to keep them.';

  @override
  String get updateAvailable => 'Update available';

  @override
  String updateFromTo(String current, String next) =>
      'File Syncer $current → $next';

  @override
  String whatsNewIn(String number) => 'What’s new in $number';

  @override
  String alsoIncludedIn(String number) => 'Also included in $number';

  @override
  String get openDownloadPage => 'Open download page';

  @override
  String get later => 'Later';

  @override
  String get dismissUpdate => 'Dismiss update';

  @override
  String get readyToInstall => 'Ready to install';

  @override
  String get upToDateTitle => 'You’re up to date';

  @override
  String versionInstalled(String number) => 'File Syncer $number is installed.';

  @override
  String get help => 'Help';

  @override
  String get helpConnectTitle => 'Connect your devices';

  @override
  String get helpConnectText =>
      'Use the same Wi-Fi. On the first device, open $settings → $tabSetup → $addDevice. On the new one, choose $joinMine on its first screen.';

  @override
  String get helpChooseTitle => 'Choose who gets a copy';

  @override
  String get helpChooseText =>
      'Under $sendTo, select one or more devices. A green dot means a device is online, a red ring that it is offline.';

  @override
  String get helpPickTitle => 'Pick what to send';

  @override
  String helpPickText(
    String cards, {
    required bool media,
    required bool recent,
  }) => [
    'Choose $cards.',
    if (recent) '$recentTitle lists the newest files of any kind.',
    if (media) '$sendMedia opens photos and videos.',
  ].join(' ');

  @override
  String get helpReviewTitle => 'Review and send';

  @override
  String helpReviewText({required bool desktop}) => desktop
      ? 'Check the names, then click ${sendToCount(1)}. Click $hide to keep working. Click the progress bar on Home to return.'
      : 'Check the names, then tap ${sendToCount(1)}. Tap $hide to keep working. Tap the progress bar on Home to return.';

  @override
  String reorderHint({required bool touch}) =>
      touch ? 'Hold and drag to swap devices' : 'Drag to swap devices';

  @override
  String get reorderDevices => 'Reorder devices';

  @override
  String get dropOnAnother => 'Drop on another device';

  @override
  String swapWith(String name) => 'Swap with $name';

  @override
  String get chooseToMove => 'Choose a device to move.';

  @override
  String swapWhich(String name) => 'Swap $name with which device?';

  @override
  String orderSaved(String name) => 'Order saved on $name.';

  @override
  String get undo => 'Undo';

  @override
  String get orderNotSaved => 'Couldn’t save order.';

  @override
  String get retry => 'Retry';

  @override
  String get dismiss => 'Dismiss';

  @override
  String positionOf(int place, int count) => '$place of $count';

  @override
  String swappedPlaces(String a, int placeA, String b, int placeB, int count) =>
      '$a and $b swapped places. $a is now $placeA of $count, $b is $placeB of $count.';

  @override
  String get moveCancelled => 'Move cancelled.';

  @override
  String get moveEarlier => 'Swap with the device before';

  @override
  String get moveLater => 'Swap with the device after';

  @override
  String get helpArrangeTitle => 'Arrange devices';

  @override
  String helpArrangeText({required bool touch}) => touch
      ? 'Hold a device until it lifts, then drag it onto another one to swap their places. Your order stays on this device.'
      : 'Drag a device onto another one to swap their places. Your order stays on this device.';

  @override
  String helpArrangeTap({required bool touch}) =>
      'Prefer ${touch ? 'tapping' : 'clicking'}? Choose $reorderDevices, then pick any two devices. Your recipients stay selected.';

  // Auto-sync folders.

  @override
  String get syncHowTitle => 'How auto-sync works';
  @override
  List<String> get syncHowSending => [
    'You choose a folder on this device and the devices that get a copy of it. You can set up several folders.',
    'Each device is asked once: “$syncAllowTitle” After a yes, new files go there by themselves.',
    'It stays set up until you stop it, also after the app or the device restarts.',
    'It works while File Syncer is running on both devices, on the same Wi-Fi. A device that was away catches up when it is back.',
    '“$syncNewOnly” skips what is in the folder already. “$syncExistingAndNew” copies those once too.',
    'It copies one way. Deleting or changing a file here changes nothing on the other device. Nothing is ever replaced there, and a file that is there already is skipped.',
    'You can pause or stop it here at any time. Files that were copied stay.',
  ];
  @override
  List<String> syncHowReceiving({required bool phone}) {
    final message = windows || apple != null
        ? 'a message in File Syncer'
        : 'a notification';
    return [
      'Another of your devices asks once to copy a folder here. After you allow it, its new files are saved without asking again.',
      apple != null
          ? 'They are saved in a folder of their own, in File Syncer’s folder in the Files app.'
          : 'They are saved in a folder of their own inside your receiving folder. You can choose another place.',
      'The permission is only for that folder from that device. “$askMeFirst” still decides about files that are sent by hand.',
      phone
          ? '“$syncAfterArrive” decides whether you get $message or it stays quiet.'
          : '“$syncAfterArrive” decides whether you get $message, the folder opens, or it stays quiet.',
      '${apple != null ? 'It works while File Syncer is open here.' : 'It works while File Syncer is running here.'} Nothing is replaced or deleted here, also when files are deleted on the other device.',
      'You can stop receiving at any time. Saved files stay.',
    ];
  }

  @override
  String get syncTitle => 'Auto-sync folders';
  @override
  String get syncNewTitle => 'New auto-sync folder';
  @override
  String get syncRowHint => 'Copy new files to your devices automatically.';
  @override
  List<(String, String)> get syncSteps => const [
    ('Choose a folder', 'Screenshots or the camera, for example.'),
    ('Choose your devices', 'Each one is asked once.'),
    (
      'New files copy themselves',
      'Whenever both devices are on the same Wi\u2011Fi.',
    ),
  ];
  @override
  List<(String, String)> get keepRunningSteps => const [
    ('Open App launch', 'In the phone’s settings: Apps → App launch.'),
    ('Find File Syncer', 'Turn off Manage automatically.'),
    (
      'Leave all three switches on',
      'Auto-launch, Secondary launch and Run in background. Then tap OK.',
    ),
  ];
  @override
  String get syncHomeSetUp => 'Set up auto-sync';
  @override
  String syncHomeLine(String standing) => 'Auto-sync: $standing';
  @override
  String get syncReceiveOnly =>
      'This ${apple ?? 'device'} can receive auto-sync folders, but it cannot be a source.';
  @override
  String syncFolders(int count) => count == 1 ? '1 folder' : '$count folders';
  @override
  String get syncActive => 'Active';
  @override
  String get syncPaused => 'Paused';
  @override
  String get syncPending => 'Pending';
  @override
  String get syncNeedsAttention => 'Needs attention';
  @override
  String get syncUpToDate => 'Up to date';
  @override
  String get syncSyncing => 'Syncing';
  @override
  String get syncStorageFull => 'Storage full';
  @override
  String get syncDeclinedPill => 'Declined';
  @override
  String get syncStoppedPill => 'Stopped';
  @override
  String get syncWaitingPill => 'Waiting';
  @override
  String get syncCheckingPill => 'Checking';
  @override
  String get syncNeedsUpdate => 'Needs an update';
  @override
  String get syncFolderHeading => 'Folder';
  @override
  String get syncChooseFolder => 'Choose folder';
  @override
  String get syncChooseFolderHint => 'Pick the folder to copy from.';
  @override
  String get syncNeedsFolder => 'Choose a folder to go on.';
  @override
  String get syncNeedsDevice => 'Choose at least one device to go on.';
  @override
  String get syncFolderMessage => 'Choose the folder to auto-sync';
  @override
  String get syncChange => 'Change';
  @override
  String get syncWhatToCopy => 'What to copy';
  @override
  String get syncNewOnly => 'New files only';
  @override
  String syncNewOnlyHint(int count) => count == 0
      ? 'The folder is empty now.'
      : 'Skip the ${files(count)} already here.';
  @override
  String get syncExistingAndNew => 'Existing and new files';
  @override
  String syncExistingHint(int count, int bytes) => count == 0
      ? 'Nothing to copy now. New files copy as they appear.'
      : 'Copy ${files(count)} (${size(bytes)}) now and new files as they appear.';
  @override
  String get syncCounting => 'Counting files…';
  @override
  String get syncScanIncomplete =>
      'Part of this folder could not be read. There may be more files than counted.';
  @override
  String get syncFolderUnreadable =>
      'This folder cannot be read. Choose another folder.';
  @override
  String get syncIssueReceiving =>
      'File Syncer saves received files in this folder. Choose another folder.';
  @override
  String get syncIssueIncoming =>
      'An incoming folder is saved here. Choose another folder.';
  @override
  String get syncIssueRule =>
      'This folder is inside, or holds, a folder that already auto-syncs.';
  @override
  String get syncIssueUnavailable => 'Auto-sync is not available right now.';
  @override
  String syncIssueAnother(String name) =>
      'That is another folder. Choose $name again.';
  @override
  String get syncCopyTo => 'Copy to';
  @override
  String get syncChooseDevices => 'Choose devices';
  @override
  String get syncChooseDevicesHint => 'Select one or more devices';
  @override
  String get syncChangeDevices => 'Change devices';
  @override
  String get syncEditorNote =>
      'One-way copies, including subfolders. Each device approves once.';
  @override
  String get syncReview => 'Review auto-sync';
  @override
  String syncDone(int count) => count == 0 ? 'Done' : 'Done · $count selected';
  @override
  String get syncDevicesNote =>
      'Each device approves once. Offline devices can approve when they reconnect.';
  @override
  String get syncNoDevices => 'No devices yet. Add another device first.';
  @override
  String syncUpdateOn(String name) => 'Update File Syncer on $name';
  @override
  String get syncUpdateText => 'Auto-sync starts there once it is updated.';
  @override
  String get syncWhenOnline => 'When online';
  @override
  String get syncNewOnlyReview =>
      'Files here before setup stay on this device.';
  @override
  String syncExistingReview(int count, int bytes) => count == 0
      ? 'Nothing to copy first. New files copy as they appear.'
      : '${files(count)} (${size(bytes)}) copy first, then new files.';
  @override
  String get syncReviewNote =>
      'After approval, new files copy automatically on the same Wi-Fi. Identical files are skipped. Deleting a file here never removes a saved copy.';
  @override
  String get syncStart => 'Start auto-sync';
  @override
  String get syncAddFolder => 'Add folder';
  @override
  String get syncSetUpFolder => 'Set up a folder';
  @override
  String syncLastChecked(String ago) => 'Last checked $ago';
  @override
  String get syncNotChecked => 'Not checked yet';
  @override
  String get syncCheckNow => 'Check now';
  @override
  String get syncNewOnlyDetail => 'From the day you started auto-sync.';
  @override
  String get syncExistingDetail => 'Earlier files copy once, then new files.';
  @override
  String get syncIncludeExisting => 'Include existing files';
  @override
  String syncIncludeMeta(int count, int bytes) =>
      '${files(count)} · ${size(bytes)} · One time';
  @override
  String get syncIncludeTitle => 'Include existing files?';
  @override
  String syncExistingCount(int count, int bytes) =>
      '${count == 1 ? '1 existing file' : '$count existing files'} · ${size(bytes)}';
  @override
  String get syncIncludeText =>
      'Copy these earlier files once. Skip identical files.';
  @override
  String get syncIncludeNote =>
      'Each device can approve this one-time copy separately. New files keep syncing.';
  @override
  String syncIncludeAction(int count) => 'Include ${files(count)}';
  @override
  String get syncNothingToInclude => 'No earlier files are left to include.';
  @override
  String syncFilesSaved(int count) =>
      count == 1 ? '1 file saved' : '$count files saved';
  @override
  String syncAlreadyThere(int count) => '$count already there';
  @override
  String syncFilesWaiting(int count) =>
      count == 1 ? '1 file waiting' : '$count files waiting';
  @override
  String syncCopyingFiles(int count) =>
      count == 1 ? 'Copying 1 file…' : 'Copying $count files…';
  @override
  String get syncApproveWhenOnline => 'Approve when online';
  @override
  String get syncChecksStopped => 'Checks stopped';
  @override
  String get syncDeclinedLine => 'Declined there';
  @override
  String get syncStoppedLine => 'Receiving stopped there';
  @override
  String get syncEarlierAsked => 'Earlier files wait for approval';
  @override
  String get syncEarlierDeclined => 'Earlier files declined';
  @override
  String get syncNothingYet => 'Nothing copied yet';
  @override
  String syncUnreadable(int count) => count == 1
      ? '1 file could not be copied'
      : '$count files could not be copied';
  @override
  String get syncLookingIn => 'Looking into the folder…';
  @override
  String get syncAllUpToDate => 'All connected devices are up to date';
  @override
  String get syncAllUpToDateText => 'New files will copy automatically.';
  @override
  String syncApproveOn(String name) => 'Approve on $name';
  @override
  String get syncApproveText =>
      'Open File Syncer there and allow this folder once.';
  @override
  String get syncCopyingTitle => 'Copying files';
  @override
  String get syncCopyingText => 'You can leave this screen while they copy.';
  @override
  String get syncPausedTitle => 'Auto-sync is paused';
  @override
  String syncPausedText(String folder) =>
      'Resume to catch up on files still in $folder.';
  @override
  String get syncAccessLost => 'Folder access lost';
  @override
  String get syncFolderGone => 'Folder not found';
  @override
  String get syncAccessText =>
      'Choose the same folder to continue. Your saved files are safe.';
  @override
  String syncFreeUp(String name) => 'Free up space on $name';
  @override
  String get syncFreeUpText => 'Other devices can keep receiving files.';
  @override
  String get syncCatchUp => 'Open File Syncer to catch up';
  @override
  String get syncCatchUpText =>
      'Auto-sync works while File Syncer is running. After a break, open it and new files copy.';
  @override
  String get syncStoppedTitle => 'Auto-sync stopped';
  @override
  String get syncStoppedText =>
      'Files already saved on your devices stay in place.';
  @override
  String syncDeclinedOn(String name) => '$name declined this folder';
  @override
  String syncStoppedOn(String name) => '$name stopped receiving this folder';
  @override
  String get syncAskAgainText => 'Nothing is copied to it. You can ask again.';
  @override
  String get syncPause => 'Pause';
  @override
  String get syncResume => 'Resume';
  @override
  String get syncTryAgain => 'Try again';
  @override
  String get syncChooseAgain => 'Choose folder again';
  @override
  String get syncFolderEmpty => 'No files found in this folder';
  @override
  String get syncFolderEmptyText =>
      'There were files here before. If they are still there, restart this phone, then tap Check now.';
  @override
  String get syncFolderIsEmpty => 'The folder is empty';
  @override
  String get syncAskAgain => 'Ask again';
  @override
  String get syncAddDevice => 'Add a device';
  @override
  String get syncRemoveDevice => 'Stop copying to this device';
  @override
  String syncRemoveTitle(String name) => 'Stop copying to $name?';
  @override
  String get syncRemoveText =>
      'Files already saved there stay in place. Other devices keep receiving.';
  @override
  String get syncRemoveAction => 'Stop copying';
  @override
  String get syncStopTitle => 'Stop auto-sync?';
  @override
  String get syncStopHead => 'New files will stay here';
  @override
  String get syncStopText =>
      'Pending copies will be canceled. Files already saved on your devices will stay there.';
  @override
  String get syncStopAction => 'Stop sync';
  @override
  String get syncLostTitle => 'Set your folders up again';
  @override
  String get syncLostText =>
      'File Syncer could not read its list of auto-sync folders. Nothing is copied until you set them up again.';
  @override
  String get syncGotIt => 'OK';
  @override
  String get syncSuspendedTitle => 'Auto-sync is on hold';
  @override
  String get syncSuspendedText =>
      'File Syncer could not save its progress, so nothing is copied for now.';
  @override
  String get syncIncomingTitle => 'Incoming folders';
  @override
  String get syncIncomingHint => 'Choose what happens after files arrive.';
  @override
  String get syncHeading => 'Auto-sync';
  @override
  String syncRequestsWaiting(int count) =>
      count == 1 ? '1 request waiting' : '$count requests waiting';
  @override
  String get syncRequests => 'Requests';
  @override
  String get syncReviewRequest => 'Review';
  @override
  String get syncIncomingEmpty =>
      'No device has asked to auto-sync a folder to this one yet.';
  @override
  String get syncIncomingEmptyText =>
      'Set it up on the device that has the folder: Settings, Devices, Auto-sync folders.';
  @override
  String get syncAllowTitle => 'Allow auto-sync?';
  @override
  String syncAllowLead(String name) =>
      '$name wants to copy files to this device automatically.';
  @override
  String syncFolderOn(String folder, String name) => '$folder on $name';
  @override
  String syncAllowMetaAll(int count, int bytes) =>
      '${files(count)} · ${size(bytes)} plus new files · Includes subfolders';
  @override
  String get syncAllowMetaNew => 'New files only · Includes subfolders';
  @override
  String get syncSavedIn => 'Saved in';
  @override
  String get syncSaveTo => 'Save to';
  @override
  String get syncAfterArrive => 'After files arrive';
  @override
  String get syncNotifyMe => 'Notify me';
  @override
  String get syncOpenFolder => 'Open folder';
  @override
  String get syncSaveQuietly => 'Save quietly';
  @override
  String get syncShowInApp => 'Show in app';
  @override
  String get syncNotifyHint => 'Show one notification for each batch of files.';
  @override
  String get syncOpenHint =>
      'Open the containing folder once after each batch.';
  @override
  String get syncQuietHint =>
      'Save without a notification or a window. The count stays here.';
  @override
  String get syncInAppHint => 'Show a message in File Syncer after each batch.';
  @override
  String get syncNoticesOffHint =>
      'Notifications are off for File Syncer in the system settings. Messages will appear in File Syncer instead.';
  @override
  String get syncAllowNote =>
      'Allow future files without asking each time. Stop receiving whenever you like. Saved copies stay here.';
  @override
  String get syncAllow => 'Allow';
  @override
  String get syncEarlierTitle => 'Include earlier files?';
  @override
  String syncEarlierLead(String name) =>
      '$name wants to copy earlier files once.';
  @override
  String syncEarlierMeta(int count, int bytes) =>
      '${files(count)} · ${size(bytes)} · Once · Includes subfolders';
  @override
  String get syncNewKeep => 'New files keep syncing';
  @override
  String get syncNewKeepText =>
      'Declining this request only skips the earlier files.';
  @override
  String get syncAllowOnce => 'Allow once';
  @override
  String get syncOverlap =>
      'This device auto-syncs from that folder. Choose another folder.';
  @override
  String get syncShowFiles => 'Show files';
  @override
  String get syncOnlyThisFolder => 'Only for this folder';
  @override
  String get syncStopReceivingHead => 'Stop future copies from this folder';
  @override
  String syncStopReceivingText(String device) =>
      'Files already saved on $device stay in place. To start again, approve a new request.';
  @override
  String get syncRequestDeclined => 'Request declined';
  @override
  String get syncRequestDeclinedText =>
      'No files from this folder will be copied.';
  @override
  String get syncReceivingStopped => 'Receiving stopped';
  @override
  String get syncReceivingStoppedText =>
      'Files already saved stay in place. To start again, approve a new request.';
  @override
  String syncEndedBy(String name) => '$name stopped this auto-sync';
  @override
  String get syncEndedText => 'Files already saved stay in place.';
  @override
  String get syncRemoveFromList => 'Remove from list';
  @override
  String get syncCannotSave => 'Files could not be saved here';
  @override
  String get syncCannotSaveText => 'Free up space, or choose another folder.';
  @override
  String syncReceivingNow(int done, int count) => 'Receiving $done of $count…';
  @override
  String get syncNoFilesYet => 'No files saved yet';
  @override
  String syncSavedTitle(int count) => syncFilesSaved(count);
  @override
  String syncSavedFrom(String from, String folder) =>
      '${fromDevice(from)} · $folder';
  @override
  String get syncShow => 'Show';
  @override
  String syncCopyingTo(String folder, String name) =>
      'Copying $folder to $name';
  @override
  String syncReceivingFolder(String folder, String name) =>
      'Receiving $folder from $name';
  @override
  String syncFilesOf(int done, int count) => '$done of ${files(count)}';
  @override
  String get syncThisFolder => 'Auto-sync this folder';
  @override
  String get syncThisFolderHint => 'Choose what to copy automatically.';

  // Activity: the history of what was sent and received.
  @override
  String get activity => 'Activity';
  @override
  String get backToSend => 'Back to home';
  @override
  String get activityBackWord => 'Home';
  @override
  String get activitySearchHint => 'File, folder or device';
  @override
  String get activitySearchLabel => 'Find a file, folder or device';
  @override
  String get clearSearch => 'Clear search';
  @override
  String get activityAll => 'All';
  @override
  String get activitySent => 'Sent';
  @override
  String get activityReceived => 'Received';
  @override
  String get activityDirection => 'Direction';
  @override
  String get filterActivity => 'Filter activity';
  @override
  String get filterDevice => 'Device';
  @override
  String get filterShow => 'Show';
  @override
  String get allDevices => 'All devices';
  @override
  String activityCategory(ActivityCategory category) => switch (category) {
    ActivityCategory.all => 'All items',
    ActivityCategory.media => 'Photos & videos',
    ActivityCategory.documents => 'Documents',
    ActivityCategory.text => 'Text',
    ActivityCategory.folders => 'Folders',
    ActivityCategory.autoSync => 'Auto-sync',
    ActivityCategory.attention => 'Needs attention',
  };
  @override
  String get filterNote =>
      'Filters apply to sent and received transfers on this device.';
  @override
  String get filterReset => 'Reset';
  @override
  String get showActivity => 'Show activity';
  @override
  String get filterClear => 'Clear';
  @override
  String get clearFilters => 'Clear filters';
  @override
  String get activityToday => 'Today';
  @override
  String get activityYesterday => 'Yesterday';
  @override
  String activityDate(DateTime day, {required bool year}) =>
      '${day.day} ${const ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][day.month - 1]}${year ? ' ${day.year}' : ''}';
  @override
  String transfers(int count) => count == 1 ? '1 transfer' : '$count transfers';
  @override
  String get expandAll => 'Expand all';
  @override
  String get collapseAll => 'Collapse all';
  @override
  String get showFiles => 'Show files';
  @override
  String get hideFiles => 'Hide files';
  @override
  String showFilesOf(String transfer) => 'Show files: $transfer';
  @override
  String hideFilesOf(String transfer) => 'Hide files: $transfer';
  @override
  String toWho(String who) => 'to $who';

  @override
  String get activityByLink => 'by link';
  @override
  String fromWho(String who) => 'from $who';
  @override
  String toWhoHead(String who) => 'To $who';
  @override
  String fromWhoHead(String who) => 'From $who';
  @override
  String activityDevices(int count) =>
      count == 1 ? '1 device' : '$count devices';
  @override
  String devicesOf(int done, int all) => '$done of $all devices';
  @override
  String activityCount(ActivityOutcome outcome, int count) => switch (outcome) {
    ActivityOutcome.notSent => '$count failed',
    ActivityOutcome.stopped => '$count stopped',
    ActivityOutcome.declined => 'Declined',
    ActivityOutcome.notSaved => '$count not saved',
    ActivityOutcome.alreadyThere => '$count already there',
    ActivityOutcome.delivered => '$count delivered',
    ActivityOutcome.received => '$count received',
  };
  @override
  String activityOutcome(ActivityOutcome outcome) => switch (outcome) {
    ActivityOutcome.delivered => 'Delivered',
    ActivityOutcome.alreadyThere => 'Already there',
    ActivityOutcome.received => 'Received',
    ActivityOutcome.notSent => 'Not sent',
    ActivityOutcome.declined => 'Declined',
    ActivityOutcome.stopped => 'Stopped',
    ActivityOutcome.notSaved => 'Not saved',
  };
  @override
  String activityWhy(ActivityWhy why) => switch (why) {
    ActivityWhy.notFound => 'The device wasn’t found on the network.',
    ActivityWhy.connectionLost => 'The connection was lost on the way.',
    ActivityWhy.noAnswer => 'The receiving device didn’t respond.',
    ActivityWhy.cantSave => 'The receiving device couldn’t save the file.',
    ActivityWhy.busy => 'The receiving device was busy with another transfer.',
    ActivityWhy.outdated =>
      'File Syncer on the receiving device needs an update.',
    ActivityWhy.stale => 'The files changed after they were reviewed.',
    ActivityWhy.stoppedThere =>
      'The transfer was stopped on the receiving device.',
    ActivityWhy.keyChanged => 'Stopped: the device has a new key.',
    ActivityWhy.unreadable => 'The file couldn’t be read on this device.',
    ActivityWhy.cutOff => 'Receiving ended before everything was saved.',
  };
  @override
  String matchOf(int matched, int total) => '$matched of ${files(total)}';
  @override
  String get activityTextMessage => 'Text message';
  @override
  String get activityAutoSync => 'Auto-sync';
  @override
  String get noActivityTitle => 'No activity yet';
  @override
  String get noActivityText =>
      'Files and text you send or receive on this device will appear here.';
  @override
  String get noMatchTitle => 'No matching transfers';
  @override
  String get noMatchText => 'Try another name, device or direction.';
  @override
  String get activityUnreadTitle => 'Activity can’t be shown';
  @override
  String get activityUnreadText =>
      'The history on this device couldn’t be read. Your files and transfers are not affected.';
  @override
  String get activityTryAgain => 'Try again';
  @override
  String get receivedFile => 'Received file';
  @override
  String get sentFile => 'Sent file';
  @override
  String get fileDetails => 'File details';
  @override
  String get textDetails => 'Text details';
  @override
  String get transferDetails => 'Transfer details';
  @override
  String get activitySavedIn => 'Saved in';
  @override
  String get originalIn => 'Original in';
  @override
  String get lastLocation => 'Last location';
  @override
  String get activityStatus => 'Status';
  @override
  String get originalName => 'Original name';
  @override
  String get activityFolder => 'Folder';
  @override
  String get contentsNotStored => 'Contents not stored';
  @override
  String get copyKept =>
      'A file with that name was already here. Both copies were kept.';
  @override
  String alreadyThereNote(String name) =>
      'An identical file was already on $name. Nothing was sent again.';
  @override
  String savedThereAs(String name) => 'Saved there as $name';
  @override
  String get sentAsCopy => 'Sent as a copy';
  @override
  String get textNote =>
      'Only the time, direction and device are kept. Message contents aren’t saved in Activity.';
  @override
  String get fileGoneTitle => 'File no longer here';
  @override
  String get fileGoneText =>
      'It was moved or deleted after it was saved. The record of receiving it stays.';
  @override
  String get originalGoneTitle => 'Original unavailable';
  @override
  String get originalGoneText =>
      'The original is no longer accessible on this device.';
  @override
  String get declinedHere => 'You declined this transfer. No files were saved.';
  @override
  String get notSavedHere =>
      'The file wasn’t saved on this device. Ask the sender to send it again.';
  @override
  String get stoppedHere =>
      'Receiving stopped before the file was saved. Ask the sender to send it again.';
  @override
  String get stoppedSending => 'Sending stopped before delivery.';
  @override
  String get viewFile => 'View file';
  @override
  String get viewOriginal => 'View original';
  @override
  String get showInFolder => 'Show in folder';
  @override
  String viewAllFiles(int count) => 'View all ${files(count)}';
  @override
  String get filesInTransfer => 'Files in this transfer';
  @override
  String retryForOnly(String device) => 'Retry for $device only';
  @override
  String retryForDevices(int count) => 'Retry for $count devices only';
  @override
  String get sendAgain => 'Send again';
  @override
  String retryUnfinished(int count) =>
      count == 1 ? 'Retry 1 unfinished file' : 'Retry $count unfinished files';
  @override
  String get chooseOriginalAgain => 'Choose original again';
  @override
  String get chooseAgainHint => 'Choose it again to send a new copy.';
  @override
  String onlyNeedsAttempt(List<String> have, List<String> miss) =>
      '${names(have)} received the file. Only ${names(miss)} '
      '${miss.length == 1 ? 'needs' : 'need'} another attempt.';
  @override
  String offlineToRetry(List<String> devices) => devices.length == 1
      ? '${devices.single} is offline. Reconnect it to retry.'
      : '${names(devices)} are offline. Reconnect them to retry.';
  @override
  String offlineNoSend(List<String> devices) => devices.length == 1
      ? '${devices.single} is offline. You can send when it is back.'
      : '${names(devices)} are offline. You can send when they are back.';
  @override
  String onlyWillReceive(List<String> to, List<String> have, int count) =>
      'Only ${names(to)} will receive ${count == 1 ? 'the file' : 'the files'}. '
      '${names(have)} already ${have.length == 1 ? 'has' : 'have'} '
      '${count == 1 ? 'it' : 'them'}.';
  @override
  String notYourDevice(List<String> devices) => devices.length == 1
      ? '${devices.single} is no longer one of your devices. Nothing can be sent to it again from here.'
      : '${names(devices)} are no longer your devices. Nothing can be sent to them again from here.';
  @override
  String originalsLeftOut(int count) => count == 1
      ? '1 original is no longer accessible here. Open the file to choose it again.'
      : '$count originals are no longer accessible here. Open a file to choose it again.';
  @override
  String get stoppedCanRetry =>
      'Sending stopped before delivery. You can start a new transfer.';
  @override
  String declinedThere(String device) =>
      '$device declined this transfer. Nothing was saved there.';
  @override
  String get cantOpenFile =>
      'The file couldn’t be opened from here. It is still at the location shown above.';
  @override
  String get cantShowFolder => 'This phone has no app that opens folders.';
  @override
  String get getRest => 'Get the rest';
  @override
  String restComing(String name) => '$name is sending the rest.';
  @override
  String restBusy(String name) =>
      '$name is still busy with this transfer. Try again in a moment.';
  @override
  String restGone(String name) =>
      '$name can’t send the rest any more. Send the files again from there.';
  @override
  String restNoAnswer(String name) =>
      '$name doesn’t answer. Open File Syncer there, then try again.';
  @override
  String get keepRunningTitle => 'Keep File Syncer running';
  @override
  String get keepRunningMeta => 'HONOR phones stop apps in the background.';
  @override
  String get keepRunningHow => 'Show how';
  @override
  String get keepRunningText =>
      'This phone stops apps that are not on the screen. File Syncer then receives nothing, and auto-sync waits. One switch in the phone’s settings changes that.';
  @override
  String get keepRunningNames => 'The names may differ a little on your phone.';
  @override
  String get selectFileHint => 'Select a file to see it here.';
  @override
  String get viewActivity => 'View activity';
  @override
  String get helpActivityText =>
      'Tap the clock on Send to see transfers grouped by day. Tap a transfer to see its files, or use Expand all for that day. You can search by file, folder or device.';
  @override
  String get helpActivityPrivate =>
      'Open a file to preview it or see where it was saved. Text messages show the time and device. Their contents stay private.';
  @override
  String get privacy => 'Privacy';
  @override
  String get activityHistory => 'Activity history';
  @override
  String get activityHistoryOpen => 'Open';
  @override
  String get activityHistoryNote =>
      'Manage previews or clear the history on this device.';
  @override
  String get logs => 'Logs';
  @override
  String get logsNote =>
      'Copy what the app wrote down, to send to whoever helps you with a problem.';
  @override
  String get troubleTitle => 'If something goes wrong';
  @override
  String get logsText =>
      'The log holds what the app did in the last week: searches, devices found and lost, sends and arrivals. It names your devices and their addresses on your network. It holds no texts, keys or codes.';
  @override
  String get copyLastHour => 'Copy the last hour';
  @override
  String get copyLastDay => 'Copy the last 24 hours';
  @override
  String get copyLastWeek => 'Copy the last week';
  @override
  String logsCopied(int lines) =>
      'Copied: $lines lines. Paste them into a message.';
  @override
  String get logsEmpty => 'Nothing was written down in that time.';
  @override
  String get showThumbnails => 'Show photo thumbnails';
  @override
  String get thumbnailsNote =>
      'Thumbnails come from files still on this device. Open a file to see its preview.';
  @override
  String get activityKeeps =>
      'Activity keeps filenames, dates, devices and results here. It doesn’t keep a second copy of your files or the contents of texts.';
  @override
  String get clearHistory => 'Clear history';
  @override
  String get clearHistoryTitle => 'Clear this device’s history?';
  @override
  String get clearHistoryText =>
      'Only the activity records on this device will be removed. Saved files, ongoing transfers, your devices and their order, and auto-sync folders stay unchanged.';
  @override
  String get clearHistoryFailed =>
      'The history couldn’t be cleared. The records are still there.';

  @override
  String get recentTitle => 'Recent files';
  @override
  String get recentShort => 'Recent';
  @override
  String get recentPick => 'Tick the files you want';
  @override
  String recentShare(int count) => 'Share ${files(count)}';
  @override
  String get recentNone => 'No recent files';
  @override
  String get recentNoneText =>
      'Photos, documents and other files appear here when they come to this device or change.';
  @override
  String get recentFailed => 'The files can’t be shown right now.';
  @override
  String recentClosed(List<String> folders) => windows
      ? 'File Syncer can’t look into ${folders.join(', ')}.'
      : 'File Syncer can’t look into ${folders.join(', ')}. Allow it in System Settings › Privacy & Security › Files and Folders.';

  @override
  String get recentAsSquares => 'Show as squares';
  @override
  String get recentAsList => 'Show as a list';

  @override
  String viewFull(String name) => 'Show $name in full size';
  @override
  String get viewOpening => 'Opening…';
  @override
  String get viewSelect => 'Select';
  @override
  String get viewBefore => 'Previous file';
  @override
  String get viewNext => 'Next file';
  @override
  String get viewElsewhere => 'Open in another app';
  @override
  String get viewCant => 'No app on this device opens this file.';

  @override
  String get linkTitle => 'Share by link';
  @override
  String get linkButton => 'By link';
  @override
  String get linkLead =>
      'For somebody without File Syncer. They open the link in a browser on the same Wi-Fi, type the code and download the files.';
  @override
  String get linkFor => 'For somebody without File Syncer';
  @override
  String get linkOpening => 'Making the link…';
  @override
  String get linkHandOver =>
      'Send the link and the code to the other person. They need only a browser on the same Wi\u2011Fi.';
  @override
  String get linkCode => 'Code';
  @override
  String linkUntil(DateTime until) => 'Works until ${timeOfDay(until)}';
  @override
  String get linkSend => 'Send link and code';
  @override
  String get linkCopyBoth => 'Copy link and code';
  @override
  String get linkCopyLink => 'Copy the link alone';
  @override
  String get linkCopied => 'Copied. Paste it into a message.';
  @override
  String linkMessage(String address, String code, DateTime until) =>
      'Open this link on the same Wi-Fi before ${timeOfDay(until)}:\n$address\nCode: $code';
  @override
  String get linkNobody => 'Nobody has opened it yet';
  @override
  String get linkOpened => 'Opened, nothing downloaded yet';
  @override
  String linkGoing(String percent) => 'Downloading · $percent';
  @override
  String linkGivenCount(int given, int total) =>
      given == total ? 'Downloaded' : '$given of $total downloaded';
  @override
  String linkTriesLeft(int tries) => tries == 1
      ? 'A wrong code was typed. 1 try left.'
      : 'A wrong code was typed. $tries tries left.';
  @override
  String get linkFileGoing => 'Downloading';
  @override
  String get linkFileGiven => 'Downloaded';
  @override
  String get linkFileBroken => 'Broke off, can be downloaded again';
  @override
  String get linkFileGone => 'Changed or deleted, not shared any more';
  @override
  String get linkSameWifi =>
      'If it doesn’t open: a guest Wi-Fi often keeps devices apart.';
  @override
  String get linkKeepOpen =>
      'Keep File Syncer on the screen: the link works only while it is there.';
  @override
  String get linkMoved =>
      'This device has a new address, and the link changed with it. Send the new one.';
  @override
  String get linkOffline =>
      'This device has no Wi-Fi or cable now. The link does not open until it is back.';
  @override
  String get linkStop => 'Stop sharing';
  @override
  String get linkClosed => 'The link is closed';
  @override
  String get linkHourOver => 'The hour is over. Nobody can open it any more.';
  @override
  String get linkHourOverGoing =>
      'The hour is over. What is being downloaded now can still finish.';
  @override
  String get linkTooMany =>
      'A wrong code was typed five times. It may have been somebody else on this Wi-Fi. Make a new link and send it again.';
  @override
  String get linkNew => 'New link';
  @override
  String get linkFailed => 'The link couldn’t be made';
  @override
  String get linkNoNetwork =>
      'Connect this device to Wi-Fi or a cable first. The other person has to be on the same network.';
  @override
  String get linkNothingLeft => 'These files are not there any more.';
  @override
  String get linkReplaceTitle => 'Close the open link?';
  @override
  String get linkReplaceText =>
      'One link works at a time. Its files can’t be downloaded any more, and a new link is made for these.';
  @override
  String get linkReplace => 'Make a new link';
  @override
  String get linkNotice => 'Files are shared by link';

  @override
  String get linkHowTitle => 'How sharing by link works';
  @override
  List<String> get linkHow => [
    'Choose files, then send the link and the code to the other person. They open the link in a browser, type the code and download the files.',
    'File Syncer normally sends to your own devices. A link is for anybody else: they need no app, and you don’t add their device.',
    'Both of you have to be on the same Wi-Fi. The link doesn’t work over the internet, and often not on a guest Wi-Fi.',
    apple != null
        ? 'The files come straight from this device: keep File Syncer on the screen until they are downloaded.'
        : 'The files come straight from this device: it has to stay on, and on this Wi-Fi, until they are downloaded.',
    'The link works for one hour. It closes earlier after five wrong codes, or with “$linkStop”. One link works at a time.',
  ];

  @override
  Map<String, String> get linkPage => const {
    'title': 'Someone shares a file with you',
    'hint': 'Enter the code that came with the link.',
    'code': 'Code',
    'open': 'Open',
    'wrong': 'Wrong code. Tries left: {n}.',
    'inside': 'This page is open inside another app. If the file does not get saved, open the link in Chrome or Safari.',
    'from': 'From {name}',
    'download': 'Download',
    'ready': 'Almost done. Press Save.',
    'save': 'Save',
    'saveAgain': 'Save again',
    'progress': '{sent} of {all}',
    'done': 'Downloaded. Look in the Downloads folder.',
    'waiting': 'Waiting for the others to finish…',
    'retrying': 'The connection broke. Trying again…',
    'broke': 'The connection broke. You can continue from the same place.',
    'goOn': 'Continue',
    'gone': 'This file was changed or deleted on the other device. Ask for a new link.',
    'tooBig': 'This file is too big for this browser.',
    'keep': 'The browser may ask whether to keep the file, because this page comes from your Wi-Fi and not from the internet. Choose Keep.',
    'hold': 'To add the picture to Photos, touch and hold it.',
    'until': 'The link works until {time}.',
    'locked': 'The file travels encrypted. Only this link opens it.',
    'cutTitle': 'This link is not complete',
    'cutText': 'Copy the whole link from the message and open it again.',
    'closedTitle': 'This link is closed',
    'closedText': 'Ask for a new one.',
    'triesText': 'A wrong code was given five times. Ask for a new link.',
    'awayTitle': 'The other device does not answer',
    'awayText': 'Check that you are on the same Wi-Fi. A link works for one hour at most.',
    'tryAgain': 'Try again',
    'noscript': 'This page needs JavaScript.',
    'unitB': 'B',
    'unitKB': 'KB',
    'unitMB': 'MB',
    'unitGB': 'GB',
  };
}

class _Ru extends Strings {
  const _Ru({super.windows, super.apple});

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
  String inFolder(String folder) => 'в папке $folder';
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
      'сети Wi-Fi. Откройте File Syncer на $target.';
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
      'Не удалось отправить текст. Откройте «Текст», чтобы повторить '
      'попытку.';
  @override
  String sent(int count, String target) => 'Отправлено на $target: $count.';

  @override
  String staleThere(String target) =>
      'Папка для приёма на $target изменилась. Проверьте файлы ещё раз.';

  @override
  String get briefStale => 'Папка изменилась';

  @override
  String sentSkipped(int sent, int skipped, String target) =>
      'Отправлено на $target: $sent. Уже там: $skipped.';

  @override
  String alreadyThere(int count, String target) => count == 1
      ? 'Файл уже есть на $target.'
      : 'Все файлы ($count) уже есть на $target.';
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
  String get stopSending => 'Остановить';
  @override
  String get stopReceiving => 'Остановить';
  @override
  String get filesSaved => 'Файлы сохранены';
  @override
  String get receivingStopped => 'Получение остановлено';
  @override
  String get receivingInterrupted => 'Получение прервано';
  @override
  String get fromHeading => 'Отправитель';
  @override
  String get receivedKept => 'Полученные файлы остаются в папке сохранения.';
  @override
  String get receivedAgain =>
      'Чтобы получить остальное, отправьте ещё раз с другого устройства.';
  @override
  String savedCount(int saved, int count) => 'Сохранено $saved из $count';
  @override
  String get stopAllWaiting => 'Отменить все ожидающие отправки';
  @override
  String sendsWaiting(int count) => 'Отправок в ожидании: $count';
  @override
  String get showDetails => 'Показать подробности';
  @override
  String leaveOut(String name) => 'Не отправлять $name';
  @override
  String get fileSent => 'Отправлен';
  @override
  String get fileSaved => 'Сохранён';
  @override
  String get fileNotSent => 'Не отправлен';
  @override
  String get afterTransfer => 'Начнётся, когда закончится текущая передача.';

  @override
  String get reviewBefore => 'Проверьте перед отправкой';
  @override
  String toDevices(int count) => 'На ${deviceCount(count)}';
  @override
  String get editFiles => 'Изменить файлы';
  @override
  String newFiles(int count) =>
      '$count ${_slavic(count, 'новый файл', 'новых файла', 'новых файлов')}';
  @override
  String readyToSend(int count) =>
      count == 1 ? 'Готов к отправке' : 'Готовы к отправке';
  @override
  String alreadyOn(int count, String name, {bool all = false}) {
    final lead = !all || count == 1
        ? files(count)
        : count == 2
        ? 'Оба файла'
        : 'Все ${files(count)}';
    return '$lead уже есть на $name';
  }

  @override
  String get contentsMatch => 'Содержимое полностью совпадает.';
  @override
  String willSkip(int count) =>
      count == 1 ? 'Мы его пропустим.' : 'Мы их пропустим.';
  @override
  String get nothingNeedsSending => 'Отправлять ничего не нужно.';
  @override
  String originalsStay(int count) => count == 1
      ? 'Оригинал останется без изменений.'
      : 'Оригиналы останутся без изменений.';
  @override
  String copiesAnyway(int count) => switch (count) {
    1 => 'Всё равно сохранить копию',
    2 => 'Всё равно сохранить оба как копии',
    _ => 'Всё равно сохранить все $count как копии',
  };
  @override
  String copiesAnywayOn(int count, String name) =>
      '${copiesAnyway(count)} на $name';
  @override
  String toSend(String size) => '$size отправим';
  @override
  String toSkip(String size) => '$size пропустим';
  @override
  String asCopies(int count) => 'из них копий: $count';
  @override
  String get nothingSentYet => 'Пока ничего не отправлено';
  @override
  String sendNew(int count) => 'Отправить ${newFiles(count)}';
  String _copiesToSend(int count) =>
      '$count ${_slavic(count, 'копию', 'копии', 'копий')}';
  @override
  String sendFilesAndCopies(int files, int copies) =>
      'Отправить ${this.files(files)} + ${_copiesToSend(copies)}';
  @override
  String sendCopies(int count) => 'Отправить ${_copiesToSend(count)}';
  @override
  String sendToNamed(String name) => 'Отправить на $name';
  @override
  String get checkRequired => 'Нужна проверка';
  @override
  String get checkingNow => 'Проверяем…';
  @override
  String planSend(int count) => 'Отправим $count';
  @override
  String planSkip(int count) => 'Пропустим $count';
  @override
  String copiesCount(int count) =>
      '$count ${_slavic(count, 'копия', 'копии', 'копий')}';
  @override
  String get hasEverything => 'Всё уже есть';
  @override
  String checkingFile(String name, int done, int total) =>
      'Проверяем $name · $done из $total';
  @override
  String checkingOn(String name) => 'Проверяем файлы на $name…';
  @override
  String get checkingHint =>
      'Сравниваем сведения о файлах и их содержимое. Ничего не отправлено.';
  @override
  String couldntCheck(String name) => 'Не удалось проверить $name';
  @override
  String couldntCheckCount(int count) => 'Не удалось проверить ${files(count)}';
  @override
  String couldntCheckHelp(int count) =>
      'Попробуйте ещё раз или уберите ${count == 1 ? 'его' : 'их'} из '
      'выбранных. Ничего не отправлено.';
  @override
  String differentNote(int count, int total, String name, String example) =>
      '${total == 1 ? 'Имя такое же, как у файла на $name' : 'У $count из них имя такое же, как на $name'}, '
      'а содержимое другое. Сохраним с номером, например $example.';
  @override
  String offlineAtReview(String name) =>
      'Устройство $name не в сети. Проверим, когда оно подключится, и '
      'пропустим файлы, которые на нём уже есть.';
  @override
  String cannotCheck(String name, {bool folders = false}) =>
      '$name пока не умеет проверять дубликаты'
      '${folders ? ' и может сохранить файлы без папок' : ''}. '
      'Обновите там File Syncer. Файлы, которые там уже есть, сохранятся '
      'как копии с номером.';
  @override
  String get fileChanged =>
      'Файл изменился. Мы проверили ещё раз — посмотрите и отправьте.';
  @override
  String get newFilesTitle => 'Новые файлы';
  @override
  String alreadyOnTitle(String names) => 'Уже есть на $names';
  @override
  String sentBefore(int count) =>
      'Возможно, вы уже отправляли ${count == 1 ? 'этот файл' : 'эти файлы'}. '
      'Содержимое полностью совпадает.';
  @override
  String copyAs(String name) => 'Копия: $name';
  @override
  String get backToReview => 'Назад к проверке';
  @override
  String get editSelection => 'Изменить выбор';
  @override
  String pickedCount(int count, String size) => 'Выбрано: $count · $size';
  @override
  String get clearSelection => 'Снять выбор';
  @override
  String willCheckOn(List<String> names) {
    final where = switch (names.length) {
      1 => names.single,
      2 => 'обоих устройствах',
      final n => 'всех $n устройствах',
    };
    return 'Перед отправкой File Syncer проверит выбранные файлы на $where.';
  }

  @override
  String reviewCount(int count) => 'Проверить ${files(count)}';
  @override
  String includeFile(String name) => 'Отправлять $name';

  @override
  String skippedGroup(int count, String name) =>
      'Пропущено · $count — уже есть на $name';
  @override
  String get fileSkipped => 'Пропущен';
  @override
  String get copyMark => 'Копия';
  @override
  String get briefNothingToSend => 'Нечего отправлять';
  @override
  String sentCount(int count) => 'Отправлено: $count';
  @override
  String skippedCount(int count) => 'Пропущено: $count';
  @override
  String copiesSaved(int count) =>
      '$count ${_slavic(count, 'копия сохранена', 'копии сохранены', 'копий сохранено')}';
  @override
  String get checkingDuplicates => 'Проверяем дубликаты…';
  @override
  String get transferDeclined => 'Передача отклонена';
  @override
  String get nothingSentOrCopied => 'Ничего не отправлено и не скопировано.';
  @override
  String saveChecked(int fresh, int copies) => fresh > 0 && copies > 0
      ? 'Сохранить ${newFiles(fresh)} и ${_copiesToSend(copies)}?'
      : copies > 0
      ? 'Сохранить ${_copiesToSend(copies)}?'
      : 'Сохранить ${newFiles(fresh)}?';
  @override
  String get numberedCopies => 'Копии с номером';
  @override
  String alreadyHereSkipped(int count) => 'Уже здесь · пропущено $count';
  @override
  String get originalsUnchanged =>
      'Ваши исходные файлы останутся без изменений.';
  @override
  String get accept => 'Принять';
  @override
  String savedOnly(int count) => 'Сохранено: $count';
  @override
  String skippedHere(int count) => 'Уже здесь: $count — пропущено';

  @override
  String get reviewFiles => 'Проверьте файлы';
  @override
  String get perDevice => 'на устройство';
  @override
  String moreFiles(int count) => 'и ещё $count';
  @override
  String get nothingSelected => 'Ничего не выбрано';
  @override
  String get chooseMoreFiles => 'Выбрать другие файлы';
  @override
  String get folderAndFiles => 'Папка и отдельные файлы';
  @override
  String get folderKind => 'Папка';
  @override
  String foldersCount(int count) =>
      '$count ${_slavic(count, 'папка', 'папки', 'папок')}';
  @override
  String get includesSubfolders => 'Вместе с вложенными папками';
  @override
  String get foldersAndFiles => 'Папки и отдельные файлы';
  @override
  String day(DateTime at) => _day(at, year: true);
  @override
  String get sortBy => 'Сортировка';
  @override
  String sortChoice(ReviewSort by) => switch (by) {
    ReviewSort.original => 'Исходный',
    ReviewSort.size => 'Размер',
    ReviewSort.date => 'Дата',
  };
  @override
  String sortedAs(ReviewOrder order) => switch ((order.by, order.reversed)) {
    (ReviewSort.original, _) => 'Исходный порядок',
    (ReviewSort.size, false) => 'Сначала большие',
    (ReviewSort.size, true) => 'Сначала маленькие',
    (ReviewSort.date, false) => 'Сначала новые',
    (ReviewSort.date, true) => 'Сначала старые',
  };
  @override
  String sendToCount(int devices) => devices <= 1
      ? 'Отправить'
      : 'Отправить на $devices '
            '${_slavic(devices, 'устройство', 'устройства', 'устройств')}';
  @override
  String get paste => 'Вставить';
  @override
  String get nothingToPaste => 'Нечего вставить.';
  @override
  String get clipboardRefused => 'Не удалось прочитать буфер обмена.';
  @override
  String characters(int count) =>
      '$count ${_slavic(count, 'символ', 'символа', 'символов')}';
  @override
  String get textTooLongHere =>
      'Текст слишком длинный. Сократите его, чтобы отправить.';
  @override
  String saveToFolder(String folder) => 'Сохранить в $folder';
  @override
  String get copiedText => 'Скопировано';
  @override
  String savedAs(String name) => 'Сохранено как $name';
  @override
  String get cantCopy => 'Не удалось скопировать. Попробуйте ещё раз.';
  @override
  String get composeTo => 'Кому';
  @override
  String get message => 'Сообщение';
  @override
  String get preparingTitle => 'Подготовка файлов';
  @override
  String get textTooLong =>
      'Текст слишком длинный. Откройте «Текст», сократите его и '
      'попробуйте ещё раз.';
  @override
  String get wentWrong => 'Что-то пошло не так. Попробуйте ещё раз.';
  @override
  String get chooseDeviceFirst => 'Выберите получателя для отправки.';

  @override
  String get sendTo => 'Куда отправить';
  @override
  String get noDevices => 'Рядом нет устройств';
  @override
  String get cancel => 'Отмена';
  @override
  String get sendFiles => 'Файлы';
  @override
  String get sendFolder => 'Папки';
  @override
  String get sendMedia => 'Медиа';
  @override
  String get sendTextButton => 'Текст';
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
  String get appearance => 'Оформление';
  @override
  String get appearanceSystem => 'Авто';
  @override
  String get appearanceLight => 'Светлое';
  @override
  String get appearanceDark => 'Тёмное';
  @override
  String get appearanceSystemNote =>
      'Как в системе этого устройства: светлое или тёмное.';
  @override
  String get appearanceLightNote =>
      'На этом устройстве всегда светлое оформление.';
  @override
  String get appearanceDarkNote =>
      'На этом устройстве всегда тёмное оформление.';
  @override
  String get switchToDark => 'Включить тёмное оформление';
  @override
  String get switchToLight => 'Включить светлое оформление';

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
  String get showInFinder =>
      windows ? 'Показать в Проводнике' : 'Показать в Finder';
  @override
  String get afterSaved => 'После сохранения';
  @override
  String get justNotify => 'Только уведомлять';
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
  String get menuSettings => 'Настройки…';
  @override
  Map<String, String> get macMenu => const {
    'orderFrontStandardAboutPanel:': 'О программе File Syncer',
    'menu:Services': 'Службы',
    'hide:': 'Скрыть File Syncer',
    'hideOtherApplications:': 'Скрыть остальные',
    'unhideAllApplications:': 'Показать все',
    'terminate:': 'Завершить File Syncer',
    'menu:Edit': 'Правка',
    'undo:': 'Отменить',
    'redo:': 'Повторить',
    'cut:': 'Вырезать',
    'copy:': 'Скопировать',
    'paste:': 'Вставить',
    'delete:': 'Удалить',
    'selectAll:': 'Выбрать все',
    'menu:View': 'Вид',
    'menu:Window': 'Окно',
    'performMiniaturize:': 'Убрать в Dock',
    'performZoom:': 'Изменить масштаб',
    'performClose:': 'Закрыть окно',
    'arrangeInFront:': 'Все окна — на передний план',
    'menu:Help': 'Справка',
    'openHelp:': 'Справка File Syncer',
  };
  @override
  String get menuQuit => 'Завершить';
  @override
  String get quitNote =>
      'После закрытия окна File Syncer работает дальше: его значок '
      'остаётся рядом с часами. Чтобы прекратить приём, выйдите из '
      'приложения.';
  @override
  String get quitApp => 'Выйти из File Syncer';
  @override
  String get chooseFolderPrompt => 'Выбрать';
  @override
  String get chooseFolderMessage => 'Выберите, куда сохранять полученные файлы';
  @override
  String get chooseFilesPrompt => 'Отправить';
  @override
  String get chooseFilesMessage => 'Выберите файлы или папки для отправки';
  @override
  String get dropToSend => 'Отпустите файлы здесь, чтобы отправить';
  @override
  String get dropInvite => 'Или перетащите файлы и папки в это окно';
  @override
  String get sendFolderMessage => 'Выберите папку для отправки';
  @override
  String get folderNothing => 'В этой папке не нашлось файлов для отправки.';
  @override
  String get nothingCopied =>
      'Вставлять нечего. Сначала скопируйте файлы, затем вставьте их здесь.';

  @override
  String get settings => 'Настройки';
  @override
  String get backToHome => 'На главный экран';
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
  String get folderNotSavableText =>
      'Android разрешает File Syncer сохранять только в папки Download '
      'и Documents. Выберите папку внутри одной из них.';
  @override
  String get allowAccess => 'Разрешить доступ к файлам';
  @override
  String get phoneNote =>
      '${apple ?? 'Телефон'} принимает файлы, только пока File Syncer '
      'открыт на экране.';
  @override
  String get preparingFiles => 'Готовим выбранные файлы…';
  @override
  String get filesFolder => 'Приложение «Файлы» › File Syncer';
  @override
  String sharedReady(int count) =>
      '${files(count)} ${_slavic(count, 'готов', 'готовы', 'готовы')} '
      'к отправке';
  @override
  String get sharedOneReady => 'Готов к отправке';
  @override
  String get sharedTextReady => 'Текст готов к отправке';
  @override
  String get cardsChoose => 'Сначала выберите устройство.';
  @override
  String get cardsBusy => 'Отправить ещё можно после этой отправки.';
  @override
  String get sharedChoose => 'Выберите устройства и нажмите «Проверить».';
  @override
  String get sharedChooseDesk => 'Выберите устройства и нажмите «Проверить».';
  @override
  String get sharedBusy =>
      'Идёт другая отправка. Проверить можно, когда она закончится.';
  @override
  String get sharedReview => 'Проверить';
  @override
  String get changeDevices => 'Изменить устройства';
  @override
  String get sharedNotReadText =>
      'Приложение, которое ими поделилось, не дало File Syncer их '
      'прочитать. Поделитесь ими ещё раз или выберите их через «Файлы».';
  @override
  String notRead(int count) => 'Не удалось прочитать: ${files(count)}';
  @override
  String get notReadText =>
      'Возможно, они хранятся в iCloud, а не на устройстве. Подключитесь '
      'к интернету, откройте их в «Фото» и отправьте снова.';
  @override
  String get folderNotRead => 'Не удалось прочитать папку';
  @override
  String get folderNotReadText =>
      'Возможно, часть файлов хранится в iCloud, а не на устройстве, или '
      'не хватает свободного места. Откройте папку в «Файлах», дождитесь '
      'загрузки и отправьте её снова.';
  @override
  String get phoneNoteBackground =>
      'Пока File Syncer может принимать файлы, Android показывает '
      'уведомление.';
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
  String get firstDevice => 'Настроить первое устройство';
  @override
  String get firstDeviceHint =>
      'Выберите это только на одном устройстве: на первом.';
  @override
  String get joinMineHint =>
      'File Syncer уже есть на другом устройстве? Введите его код здесь.';
  @override
  String get circleSetupText =>
      'Установите File Syncer на каждое своё устройство и подключите их '
      'к одной сети Wi\u2011Fi. Соединить их нужно один раз, шестью цифрами.';
  @override
  String get addDevice => 'Добавить ещё устройство';
  @override
  String get addingText =>
      'На новом устройстве выберите «Присоединиться к моим '
      'устройствам». Введите там этот код.';
  @override
  String addingOpenFor(Duration left) => 'Действует ещё ${clock(left)}';
  @override
  String get addingWaiting => 'Ждём новое устройство…';
  @override
  String get addingKeepOpen =>
      'Не закрывайте этот экран. Оба устройства должны быть в одной '
      'сети Wi-Fi.';
  @override
  String get connectedTitle => 'Подключено';
  @override
  String get connectedText =>
      'Теперь между этими устройствами можно отправлять файлы и '
      'текст.';
  @override
  String get expiredTitle => 'Код истёк';
  @override
  String get showNewCode => 'Показать новый код';
  @override
  String get tooManyTitle => 'Слишком много попыток';
  @override
  String addedName(String name) => 'Добавлено: $name';
  @override
  String get addingTooMany =>
      'После трёх неверных попыток код закрыт. Покажите новый код и '
      'попробуйте ещё раз.';
  @override
  String get addingExpired =>
      'Пять минут истекли. Начните заново с новым кодом.';
  @override
  String get addingStrangers =>
      'Неверные попытки могут быть и от кого-то другого в этой сети Wi-Fi.';
  @override
  String get joinText =>
      'На устройстве, которым вы уже пользуетесь, откройте '
      '«Настройки» → «Устройства» → «Добавить ещё устройство». Там '
      'появятся шесть цифр.';
  @override
  String get joinLooking => 'Ищем ваше другое устройство…';
  @override
  String get joinIncomplete => 'Введите все шесть цифр.';
  @override
  String get joinLeaves =>
      'После присоединения это устройство отключится от ваших '
      'нынешних устройств.';
  @override
  String get codeHere => 'Здесь';
  @override
  String get codeOther => 'Другое';
  @override
  String get addDeviceHint =>
      'Покажите код здесь. Введите его на новом устройстве.';
  @override
  String get joinMineCard =>
      'Получите код на другом устройстве. Введите его здесь.';
  @override
  String get missingDevice => 'Не видно устройства?';
  @override
  String get missingDeviceText =>
      'Проверьте оба устройства в одной сети Wi-Fi.';
  @override
  String get recoveryTitle => 'Шифрование и восстановление';
  @override
  String get recoveryText =>
      'Ключ, который защищает ваши файлы и текст, есть только у ваших '
      'устройств. Любое настроенное устройство может добавить ещё '
      'одно.';
  @override
  String get lostDevice => 'Потеряли устройство?';
  @override
  String get lostDeviceText =>
      'Создайте новый ключ и добавьте только те устройства, которые у '
      'вас остались.';
  @override
  String get resetEncryption => 'Сбросить шифрование';
  @override
  String get resetTitle => 'Сбросить шифрование?';
  @override
  String get resetWarning =>
      'Это устройство получит новый ключ. Текущие отправки '
      'остановятся. Каждое из остальных устройств придётся добавить '
      'заново.';
  @override
  String get newKeyTitle => 'Новый ключ создан';
  @override
  String get newKeyText => 'Добавьте остальные устройства заново, по одному.';
  @override
  String get rename => 'Переименовать';
  @override
  String get renameTitle => 'Переименовать устройство';
  @override
  String get nameBlank => 'Сначала введите имя.';
  @override
  String get tabSetup => 'Устройства';
  @override
  String get tabReceiving => 'Приём';
  @override
  String get tabApp => 'Приложение';
  @override
  String get settingsSections => 'Разделы настроек';
  @override
  String get changeFolder => 'Изменить папку';
  @override
  String get backgroundGroup => 'В фоне';
  @override
  String get openInFiles => 'Открыть в «Файлах»';
  @override
  String get startAtLoginFailed =>
      'Не удалось включить запуск при входе. Проверьте, что система '
      'это разрешает, и попробуйте ещё раз.';
  @override
  String get privacyPolicy => 'Политика конфиденциальности';
  @override
  String get privacyPolicyOpens =>
      'Политика конфиденциальности, откроется в браузере';
  @override
  String get privacyPolicyFailed =>
      'Не удалось открыть браузер. Политика находится по этому адресу:';
  @override
  String get joinNoMatch => 'Код не подошёл. Сверьте его с другим экраном.';
  @override
  String get joinNobody =>
      'Сейчас ни одно устройство не показывает код. Откройте '
      '«Добавить ещё устройство» на одном из ваших устройств.';
  @override
  String get joinFailed =>
      'Не удалось добавить это устройство. Попробуйте ещё раз.';
  @override
  String get joinNewDigits =>
      'Этот код пробовали слишком много раз. Покажите новый код на '
      'другом устройстве и попробуйте ещё раз.';

  @override
  String get joinMine => 'Присоединиться к моим устройствам';
  @override
  String get joinButton => 'Присоединиться';
  @override
  String get outdatedHint => 'обновите там File Syncer';
  @override
  String stoppedNewKey(int sent, int total) => sent == 0
      ? 'Остановлено: у этого устройства новый ключ.'
      : 'Остановлено: у этого устройства новый ключ. Отправлено $sent из '
            '$total.';

  @override
  String get noDevicesHelp => 'Откройте File Syncer в той же сети Wi-Fi.';
  @override
  String get noDevicesYet => 'Пока нет устройств';
  @override
  String get noDevicesYetHelp =>
      'Добавьте здесь своё второе устройство. Шесть цифр вводятся один раз.';
  @override
  String get alreadyAddedHelp =>
      'Уже добавили? Откройте на нём File Syncer в той же сети Wi\u2011Fi.';
  @override
  String get searchAgain => 'Искать снова';
  @override
  String selectedCount(int count) => 'Выбрано: $count';
  @override
  String get waitsForSelected => 'Устройства не в сети ждём до 10 минут.';
  @override
  String sameNameId(String tail) => 'ID оканчивается на $tail';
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
  String get waitingForApproval => 'Ожидание разрешения';
  @override
  String get sendingStopped => 'Отправка остановлена';
  @override
  String get waitingForDevice => 'Ожидание устройства';
  @override
  String get waitingForBusy => 'Устройство занято';
  @override
  String get waitingTurn => 'Ожидает очереди';
  @override
  String get sendingNow => 'Отправка';
  @override
  String get fileQueued => 'В очереди';
  @override
  String get textKind => 'Текст';
  @override
  String get hide => 'Свернуть';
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
      'Проверьте, что все устройства в одной сети Wi-Fi. Откройте на них '
      'File Syncer.';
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
  String get thisPhone => 'Этот ${apple ?? 'телефон'}';
  @override
  String get thisComputer => windows ? 'Этот компьютер' : 'Этот Mac';
  @override
  String get nameHint => 'Это имя видят ваши другие устройства.';
  @override
  String get sixDigitCode => 'Введите этот код здесь';
  @override
  String get accessTitle => 'Сохранение полученных файлов';
  @override
  String get codeSetupTitle => 'Соедините устройства';
  @override
  String get done => 'Готово';
  @override
  String version(String number) => 'Версия $number';
  @override
  String get updateToLatest => 'Проверить обновления';
  @override
  String get preferences => 'Параметры';
  @override
  String get checkingForUpdate => 'Проверка…';
  @override
  String get upToDate => 'У вас последняя версия';
  @override
  String get cantCheckUpdate => 'Сейчас проверить не удаётся';
  @override
  String get autoUpdate => 'Проверять автоматически';
  @override
  String get updatingTitle => 'Обновление File Syncer';
  @override
  String get notUpdatedTitle => 'File Syncer не обновлён';
  @override
  String get updateOpensPage =>
      'Страница загрузки откроется в браузере. Замените приложение в папке '
      '«Программы» и снова откройте File Syncer.';
  @override
  String get updateNow => 'Обновить сейчас';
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
  @override
  String get watchTutorial => 'Посмотреть, как это работает';

  @override
  String get checkConnection => 'Проверить связь';
  @override
  String get checkAgain => 'Проверить снова';
  @override
  String get checkReady => 'Это устройство готово';
  @override
  String get checkNotReady => 'Это устройство требует внимания';
  @override
  String get checkLooking => 'Проверяю…';
  @override
  String get checkVpnOn =>
      'Включён VPN. Выключите VPN на этом устройстве и проверьте снова.';
  @override
  String get checkVpnSeemsOn =>
      'Похоже, включён VPN. Выключите VPN на этом устройстве и проверьте снова.';
  @override
  String get checkVpnContinue => 'VPN выключен: продолжить';
  @override
  String get checkVpnOff => 'VPN не включён';
  @override
  String get checkHasAddress => 'Подключено к Wi-Fi или кабелю';
  @override
  String get checkNoAddress => 'Нет подключения к Wi-Fi или кабелю';
  @override
  String get checkNoAddressHelp =>
      'Подключите это устройство к тому же Wi-Fi, что и другое. Одного мобильного интернета мало.';
  @override
  String get checkSetUp => 'Настроено и готово принимать';
  @override
  String get checkNotSetUp => 'Ещё не настроено';
  @override
  String get checkNotSetUpHelp =>
      'Сначала настройте File Syncer на этом устройстве. До этого другие устройства не могут ему отправлять.';
  @override
  String get checkNotListening => 'Сейчас не может принимать';
  @override
  String get checkNotListeningHelp =>
      'Закройте File Syncer и откройте снова. Если не помогло, перезагрузите это устройство.';
  @override
  String get checkHears => 'Слышит другие устройства с File Syncer';
  @override
  String get checkHearsNone => 'Не слышит других устройств с File Syncer';
  @override
  String get checkHearsNoneHelp =>
      'Откройте File Syncer на другом устройстве и держите его на экране, в той же сети Wi-Fi.';
  @override
  String get checkHearsNoneApple =>
      'Проверьте также, что File Syncer может искать устройства в локальной сети: Настройки, Конфиденциальность и безопасность, Локальная сеть.';
  @override
  String get checkHearsNoneWindows =>
      'Проверьте также брандмауэр Windows: File Syncer должен быть разрешён в частных сетях.';
  @override
  String get checkStillListening => 'Ещё слушаю…';
  @override
  String get checkPictures => 'Картинки совпадают?';
  @override
  String get checkPicturesHelp =>
      'Откройте «Проверить связь» на другом устройстве. Сравните все '
      'три картинки по порядку.';
  @override
  String get checkMatch => 'Совпадают';
  @override
  String get checkDiffer => 'Отличаются';
  @override
  String get checkMatched => 'Эти устройства в одной сети и слышат друг друга.';
  @override
  String get checkMatchedMore =>
      'Если какого-то всё ещё нет в приложении, список ниже говорит почему.';
  @override
  String get checkDiffered =>
      'Эти устройства не слышат друг друга. Возможные причины, от самой вероятной:';
  @override
  String get checkCauseNetworks =>
      'Они в разных сетях Wi-Fi. Гостевая сеть тоже другая, а два роутера могут выдавать одинаковые адреса.';
  @override
  String get checkCauseIsolation =>
      'Роутер разделяет устройства. В его настройках это называется «изоляция клиентов» или «AP isolation».';
  @override
  String get checkCauseFirewall =>
      'Брандмауэр на компьютере блокирует File Syncer.';
  @override
  String get checkCauseAsleep =>
      'File Syncer закрыт или спит на другом устройстве.';
  @override
  String get checkOnNetwork => 'В этой сети';
  @override
  String get checkNobody => 'Других устройств с File Syncer не слышно.';
  @override
  String get checkYours => 'Ваше';
  @override
  String get checkNotAdded => 'Не добавлено';
  @override
  String get checkNotAddedHelp =>
      'Не добавлено: File Syncer на этом устройстве есть, но оно не '
      'соединено с вашими. Если оно ваше, добавьте его здесь.';
  @override
  String get checkKindNotSetUp => 'Не настроено';
  @override
  String get checkVersion1 => 'Версия 1: обновите там File Syncer';
  @override
  String get copyReport => 'Скопировать отчёт';
  @override
  String get reportTitle => 'Скопировать отчёт о связи?';
  @override
  String get reportNote =>
      'В отчёте есть названия устройств, локальные адреса и недавние '
      'события связи. В нём нет кодов, ключей, названий файлов и '
      'отправленного текста.';
  @override
  String get reportCopied => 'Отчёт скопирован';
  @override
  String get fruitApple => 'яблоко';
  @override
  String get fruitBanana => 'банан';
  @override
  String get fruitGrapes => 'виноград';
  @override
  String get fruitOrange => 'апельсин';
  @override
  String get fruitLemon => 'лимон';
  @override
  String get fruitWatermelon => 'арбуз';
  @override
  String get fruitStrawberry => 'клубника';
  @override
  String get fruitCherries => 'вишня';
  @override
  String get fruitPineapple => 'ананас';
  @override
  String get fruitKiwi => 'киви';
  @override
  String get fruitPear => 'груша';
  @override
  String get fruitPeach => 'персик';
  @override
  String get tutorialTitle => 'Как пользоваться File Syncer';
  @override
  String get tutorialSteps => 'Шаги';
  @override
  String get tutorialSoundOn => 'Включить звук';
  @override
  String get tutorialSoundOff => 'Выключить звук';
  @override
  String get tutorialCaptionsOn => 'Показать субтитры';
  @override
  String get tutorialCaptionsOff => 'Скрыть субтитры';
  @override
  String get tutorialPosition => 'Место в видео';
  @override
  String get play => 'Воспроизвести';
  @override
  String get pause => 'Пауза';
  @override
  String get tutorialFailed =>
      'Это видео не воспроизводится на этом устройстве.';

  @override
  String get nextSend => 'Следующая отправка';
  @override
  String get clearAll => 'Снять все';
  @override
  String get online => 'В сети';
  @override
  String get offline => 'Не в сети';
  @override
  String lastSeen(String ago) => 'Было в сети $ago';

  static const _months = [
    'янв.', 'февр.', 'марта', 'апр.', 'мая', 'июня', //
    'июля', 'авг.', 'сент.', 'окт.', 'нояб.', 'дек.',
  ];

  String _day(DateTime at, {required bool year}) =>
      '${at.day} ${_months[at.month - 1]}${year ? ' ${at.year} г.' : ''}';

  @override
  String seenShort(SeenAgo ago, {required DateTime now}) => switch (ago.unit) {
    SeenUnit.justNow => 'только что',
    SeenUnit.minutes => '${ago.count} мин назад',
    SeenUnit.hours => '${ago.count} ч назад',
    SeenUnit.days => '${ago.count} дн. назад',
    SeenUnit.date => _day(
      ago.date!.toLocal(),
      year: ago.date!.toLocal().year != now.toLocal().year,
    ),
  };
  @override
  String seenLong(SeenAgo ago, {required DateTime now}) {
    final n = ago.count;
    return switch (ago.unit) {
      SeenUnit.minutes => '$n ${_slavic(n, 'минуту', 'минуты', 'минут')} назад',
      SeenUnit.hours => '$n ${_slavic(n, 'час', 'часа', 'часов')} назад',
      SeenUnit.days => '$n ${_slavic(n, 'день', 'дня', 'дней')} назад',
      _ => seenShort(ago, now: now),
    };
  }

  @override
  String seenExact(DateTime at) =>
      '${_day(at, year: true)}, ${_two(at.hour)}:${_two(at.minute)}';
  @override
  String get tapToSelect => 'Выберите устройства';
  @override
  String devicesCount(int online, int offline) =>
      '$online в сети${offline > 0 ? ' · $offline не в сети' : ''}';
  @override
  String onlineCount(int count) => '$count в сети';
  @override
  String offlineCount(int count) => '$count не в сети';
  @override
  String seenTile(SeenAgo ago, {required DateTime now}) => switch (ago.unit) {
    SeenUnit.hours || SeenUnit.days => seenLong(ago, now: now),
    _ => seenShort(ago, now: now),
  };
  @override
  String get deviceType => 'Тип устройства';
  @override
  String get typePhone => 'Телефон';
  @override
  String get typeTablet => 'Планшет';
  @override
  String get typePc => 'Компьютер';
  @override
  String get typeUnknown => 'Устройство';
  @override
  String deviceTypeText(String name) =>
      'Выберите, как $name выглядит на других ваших устройствах в сети '
      'Wi-Fi.';
  @override
  String get onOtherDevices => 'На других ваших устройствах';
  @override
  String rangeOf(int from, int to, int total) => '$from–$to из $total';
  @override
  String get showMoreDevices => 'Показать другие устройства';
  @override
  String get searchingShort => 'Поиск';
  @override
  String get whatToSend => 'Что отправить';
  @override
  String sendingTo(String name) => 'Отправка на $name';
  @override
  String sendingTextTo(String name) => 'Отправка текста на $name';
  @override
  String receivingFrom(String name) => 'Получение от $name';
  @override
  String bytesLeft(int bytes) => 'осталось ${size(bytes)}';
  @override
  String etaShort(Duration left) => switch (_eta(left)) {
    (0, 0, final s) => '~$s с',
    (0, final m, _) => '~$m мин',
    (final h, 0, _) => '~$h ч',
    (final h, final m, _) => '~$h ч $m мин',
  };
  @override
  String moreDevices(int count) =>
      'ещё $count ${_slavic(count, 'устройство', 'устройства', 'устройств')}';
  @override
  String get textMessage => 'Текстовое сообщение';
  @override
  String needsToAccept(String name) => 'Подтвердите на $name';
  @override
  String waitingFor(String names) => 'Ожидание: $names';
  @override
  String leftToReconnect(String clock) => 'Ждём ещё $clock';
  @override
  String busyLeft(String clock) => 'Занято · ждём ещё $clock';
  @override
  String get deliveryIncomplete => 'Доставлено не всё';
  @override
  String unsentReview(int count) => 'Не отправлено: $count · Проверить';
  @override
  String get textUnsentReview => 'Текст не отправлен · Проверить';
  @override
  String viewAllTransfers(int count) => 'Все передачи: $count';
  @override
  String get stopWaitingTitle => 'Больше не ждать?';
  @override
  String stopWaitingText(String names) =>
      'То, что ждёт устройства ($names), не будет отправлено.';
  @override
  String get sendingTitle => 'Отправка';
  @override
  String get receivingTitle => 'Получение';
  @override
  String get timedOut => 'Время вышло';
  @override
  String deviceCount(int count) =>
      '$count ${_slavic(count, 'устройство', 'устройства', 'устройств')}';
  @override
  String sendingPercent(String percent) => 'Отправка · $percent';
  @override
  String get needsApproval => 'Ждёт подтверждения';
  @override
  String notSentCount(int count) => 'Не отправлено: $count';
  @override
  String toDevice(String name) => 'На $name';
  @override
  String deliveredTo(String name) => 'Доставлено на $name';
  @override
  String openAppOn(String name) => 'Откройте File Syncer на $name.';
  @override
  String busyNow(String name) => '$name: идёт другая передача.';
  @override
  String get sameWifiVpn =>
      'Подключите оба устройства к одной сети Wi-Fi. VPN может скрывать '
      'это устройство.';
  @override
  String needsToAcceptFiles(String name) => 'На $name нужно принять файлы.';
  @override
  String get startsAfterCurrent => 'Начнётся после текущего устройства.';
  @override
  String get didNotReturn => 'Устройство не появилось вовремя.';
  @override
  String get followCurrent => 'К текущей передаче';
  @override
  String timeLeftLine(Duration left) => _sentence(timeLeft(left));
  @override
  String get textKept =>
      'Текст сохранён. Откройте «$sendTextButton», чтобы отправить его '
      'снова.';
  @override
  String sendingNowCount(int count) => 'Отправляется · $count';
  @override
  String receivingNowCount(int count) => 'Принимается · $count';
  @override
  String upNextCount(int count) => 'Далее · $count';
  @override
  String sentGroup(int count) => 'Отправлено · $count';
  @override
  String notSentGroup(int count) => 'Не отправлено · $count';
  @override
  String savedGroup(int count) => 'Сохранено · $count';
  @override
  String notReceivedGroup(int count) => 'Не получено · $count';
  @override
  String goTo(String group) => 'Перейти: $group';
  @override
  String get largeAlone => 'Большие файлы передаются по одному.';
  @override
  String get fileNotSaved => 'Не сохранён';
  @override
  String get stopSendingTitle => 'Остановить отправку?';
  @override
  String get stopSendingText =>
      'Отправка остановится для всех оставшихся устройств. Уже '
      'доставленные файлы останутся на устройствах. Неполные файлы будут '
      'удалены.';
  @override
  String get stopSendingTextOfText =>
      'Отправка остановится для всех оставшихся устройств. Уже '
      'доставленное останется на устройствах.';
  @override
  String get keepSending => 'Продолжить отправку';
  @override
  String get stopReceivingTitle => 'Остановить получение?';
  @override
  String stopReceivingText(String name) =>
      'Оставшиеся файлы с $name не будут получены. Уже сохранённые файлы '
      'останутся здесь. Неполные файлы будут удалены.';
  @override
  String get keepReceiving => 'Продолжить получение';
  @override
  String savedIn(String folder) => 'Сохранено в $folder';
  @override
  String notSentNamed(String name) => 'Не отправлен: $name';
  @override
  String notSavedNamed(String name) => 'Не сохранён: $name';
  @override
  String get transfersTabs => 'Передачи';

  @override
  String get resend => 'Отправить снова';

  @override
  String get resendAllUnsent => 'Отправить всё неотправленное';

  @override
  String get resendOneTitle => 'Отправить этот файл снова?';

  @override
  String get resendAllTitle => 'Отправить снова все неотправленные файлы?';

  @override
  String get resendText =>
      'Будут отправлены только эти файлы. Доставленные копии останутся как есть.';

  @override
  String resendFileTo(String file, String device) =>
      'Отправить снова: $file на $device';

  @override
  String get resendingTitle => 'Повторная отправка';

  @override
  String resendingPercent(String percent) => 'Повтор · $percent';

  @override
  String resendingTo(String name) => 'Повторная отправка на $name';

  @override
  String get needsAttention => 'Нужно внимание';

  @override
  String resendLost(String names) =>
      'Больше не читается на этом устройстве: $names. Выберите заново, чтобы отправить.';

  @override
  String resendLostCopy(String names) =>
      'Копии, сделанной для отправки, больше нет на этом устройстве: $names. Выберите заново, чтобы отправить.';

  @override
  String mayLoseFolders(String names) =>
      '$names: файлы могут сохраниться без папок. Обновите там File Syncer, чтобы папки сохранились.';

  @override
  String get updateAvailable => 'Доступно обновление';

  @override
  String updateFromTo(String current, String next) =>
      'File Syncer $current → $next';

  @override
  String whatsNewIn(String number) => 'Что нового в $number';

  @override
  String alsoIncludedIn(String number) => 'Также войдёт из $number';

  @override
  String get openDownloadPage => 'Открыть страницу загрузки';

  @override
  String get later => 'Позже';

  @override
  String get dismissUpdate => 'Скрыть обновление';

  @override
  String get readyToInstall => 'Готово к установке';

  @override
  String get upToDateTitle => 'Приложение обновлено';

  @override
  String versionInstalled(String number) => 'Установлен File Syncer $number.';

  @override
  String get help => 'Справка';

  @override
  String get helpConnectTitle => 'Соедините устройства';

  @override
  String get helpConnectText =>
      'Подключите оба устройства к одной сети Wi-Fi. На первом откройте «$settings» → «$tabSetup» → «$addDevice». На новом выберите «$joinMine» на первом экране.';

  @override
  String get helpChooseTitle => 'Выберите, кому отправить';

  @override
  String get helpChooseText =>
      'В разделе «$sendTo» отметьте одно или несколько устройств. Зелёная точка означает, что устройство в сети, красное кольцо, что его нет.';

  @override
  String get helpPickTitle => 'Выберите, что отправить';

  @override
  String helpPickText(
    String cards, {
    required bool media,
    required bool recent,
  }) => [
    'Выберите: $cards.',
    if (recent) 'В «Недавних файлах» — самые новые файлы любого вида.',
    if (media) '«$sendMedia» открывает фото и видео.',
  ].join(' ');

  @override
  String get helpReviewTitle => 'Проверьте и отправьте';

  @override
  String helpReviewText({required bool desktop}) =>
      'Проверьте названия и нажмите «${sendToCount(1)}». Нажмите «$hide», чтобы продолжить работу. Чтобы вернуться, нажмите на полосу передачи на главном экране.';

  @override
  String reorderHint({required bool touch}) => touch
      ? 'Удерживайте и перетащите, чтобы поменять устройства местами'
      : 'Перетащите, чтобы поменять устройства местами';

  @override
  String get reorderDevices => 'Изменить порядок устройств';

  @override
  String get dropOnAnother => 'Перетащите на другое устройство';

  @override
  String swapWith(String name) => 'Поменять местами с $name';

  @override
  String get chooseToMove => 'Выберите устройство для перемещения.';

  @override
  String swapWhich(String name) =>
      'С каким устройством поменять $name местами?';

  @override
  String orderSaved(String name) => 'Порядок сохранён на устройстве $name.';

  @override
  String get undo => 'Отменить';

  @override
  String get orderNotSaved => 'Не удалось сохранить порядок.';

  @override
  String get retry => 'Повторить';

  @override
  String get dismiss => 'Закрыть';

  @override
  String positionOf(int place, int count) => '$place из $count';

  @override
  String swappedPlaces(String a, int placeA, String b, int placeB, int count) =>
      '$a и $b поменялись местами. $a теперь $placeA из $count, $b — $placeB из $count.';

  @override
  String get moveCancelled => 'Перемещение отменено.';

  @override
  String get moveEarlier => 'Поменять местами с предыдущим устройством';

  @override
  String get moveLater => 'Поменять местами со следующим устройством';

  @override
  String get helpArrangeTitle => 'Расположите устройства';

  @override
  String helpArrangeText({required bool touch}) => touch
      ? 'Удерживайте устройство, пока оно не приподнимется, и перетащите его на другое: они поменяются местами. Порядок хранится на этом устройстве.'
      : 'Перетащите устройство на другое: они поменяются местами. Порядок хранится на этом устройстве.';

  @override
  String helpArrangeTap({required bool touch}) =>
      'Удобнее нажимать? Выберите «$reorderDevices» и нажмите на два устройства. Отмеченные получатели остаются отмеченными.';

  // Auto-sync folders.

  @override
  String get syncHowTitle => 'Как работает автокопирование';
  @override
  List<String> get syncHowSending => [
    'Вы выбираете папку на этом устройстве и устройства, которые получают её копию. Папок может быть несколько.',
    'Каждое устройство спрашивают один раз: «$syncAllowTitle» После согласия новые файлы идут туда сами.',
    'Настройка остаётся, пока вы её не остановите, в том числе после перезапуска приложения или устройства.',
    'Оно работает, пока File Syncer запущен на обоих устройствах в одной сети Wi-Fi. Устройство, которого не было, получит всё, когда вернётся.',
    '«$syncNewOnly» пропускает то, что уже лежит в папке. «$syncExistingAndNew» один раз копирует и это.',
    'Копирование идёт в одну сторону. Если удалить или изменить файл здесь, на другом устройстве ничего не меняется. Там ничего не заменяется, а файл, который там уже есть, пропускается.',
    'Здесь его можно в любое время поставить на паузу или остановить. Скопированные файлы остаются.',
  ];
  @override
  List<String> syncHowReceiving({required bool phone}) {
    final message = windows || apple != null
        ? 'сообщение в File Syncer'
        : 'уведомление';
    return [
      'Другое ваше устройство один раз спрашивает, можно ли копировать сюда папку. После разрешения его новые файлы сохраняются без вопросов.',
      apple != null
          ? 'Они сохраняются в отдельной папке, в папке File Syncer приложения «Файлы».'
          : 'Они сохраняются в отдельной папке внутри папки для файлов. Можно выбрать другое место.',
      'Разрешение действует только для этой папки с этого устройства. Для файлов, отправленных вручную, по-прежнему действует «$askMeFirst».',
      phone
          ? '«$syncAfterArrive» определяет, придёт ли $message или всё пройдёт тихо.'
          : '«$syncAfterArrive» определяет, придёт ли $message, откроется ли папка или всё пройдёт тихо.',
      '${apple != null ? 'Оно работает, пока File Syncer открыт здесь.' : 'Оно работает, пока File Syncer запущен здесь.'} Здесь ничего не заменяется и не удаляется, даже когда файлы удаляют на другом устройстве.',
      'Получение можно остановить в любое время. Сохранённые файлы остаются.',
    ];
  }

  @override
  String get syncTitle => 'Автокопирование папок';
  @override
  String get syncNewTitle => 'Новая папка автокопирования';
  @override
  String get syncRowHint => 'Новые файлы сами копируются на ваши устройства.';
  @override
  List<(String, String)> get syncSteps => const [
    ('Выберите папку', 'Например, снимки экрана или камеру.'),
    ('Выберите устройства', 'Каждое спросят один раз.'),
    (
      'Новые файлы копируются сами',
      'Когда оба устройства в одной сети Wi\u2011Fi.',
    ),
  ];
  @override
  List<(String, String)> get keepRunningSteps => const [
    (
      'Откройте «Запуск приложений»',
      'В настройках телефона: Приложения → Запуск приложений.',
    ),
    ('Найдите File Syncer', 'Выключите автоматическое управление.'),
    (
      'Оставьте включёнными все три переключателя',
      'Автозапуск, косвенный запуск и работа в фоне. Затем нажмите OK.',
    ),
  ];
  @override
  String get syncHomeSetUp => 'Настроить автокопирование';
  @override
  String syncHomeLine(String standing) => 'Автокопирование: $standing';
  @override
  String get syncReceiveOnly =>
      '${apple ?? 'Это устройство'} может получать папки автокопирования, но не может быть их источником.';
  @override
  String syncFolders(int count) =>
      '$count ${_slavic(count, 'папка', 'папки', 'папок')}';
  @override
  String get syncActive => 'Работает';
  @override
  String get syncPaused => 'Пауза';
  @override
  String get syncPending => 'Ожидание';
  @override
  String get syncNeedsAttention => 'Нужно внимание';
  @override
  String get syncUpToDate => 'Всё скопировано';
  @override
  String get syncSyncing => 'Копируется';
  @override
  String get syncStorageFull => 'Нет места';
  @override
  String get syncDeclinedPill => 'Отклонено';
  @override
  String get syncStoppedPill => 'Остановлено';
  @override
  String get syncWaitingPill => 'Ждёт';
  @override
  String get syncCheckingPill => 'Проверка';
  @override
  String get syncNeedsUpdate => 'Нужно обновление';
  @override
  String get syncFolderHeading => 'Папка';
  @override
  String get syncChooseFolder => 'Выбрать папку';
  @override
  String get syncChooseFolderHint => 'Выберите папку, из которой копировать.';
  @override
  String get syncNeedsFolder => 'Чтобы продолжить, выберите папку.';
  @override
  String get syncNeedsDevice =>
      'Чтобы продолжить, выберите хотя бы одно устройство.';
  @override
  String get syncFolderMessage => 'Выберите папку для автокопирования';
  @override
  String get syncChange => 'Изменить';
  @override
  String get syncWhatToCopy => 'Что копировать';
  @override
  String get syncNewOnly => 'Только новые файлы';
  @override
  String syncNewOnlyHint(int count) => count == 0
      ? 'Сейчас папка пуста.'
      : 'Не трогать ${files(count)}, ${_slavic(count, 'который уже лежит', 'которые уже лежат', 'которые уже лежат')} здесь.';
  @override
  String get syncExistingAndNew => 'Существующие и новые файлы';
  @override
  String syncExistingHint(int count, int bytes) => count == 0
      ? 'Сейчас копировать нечего. Новые файлы копируются по мере появления.'
      : 'Скопировать ${files(count)} (${size(bytes)}) сейчас, а новые файлы по мере появления.';
  @override
  String get syncCounting => 'Подсчёт файлов…';
  @override
  String get syncScanIncomplete =>
      'Часть папки не удалось прочитать. Файлов может быть больше, чем посчитано.';
  @override
  String get syncFolderUnreadable =>
      'Эту папку не удаётся прочитать. Выберите другую.';
  @override
  String get syncIssueReceiving =>
      'В эту папку File Syncer сохраняет полученные файлы. Выберите другую.';
  @override
  String get syncIssueIncoming =>
      'Сюда сохраняется входящая папка. Выберите другую.';
  @override
  String get syncIssueRule =>
      'Эта папка лежит внутри папки, которая уже копируется, или содержит такую.';
  @override
  String get syncIssueUnavailable => 'Автокопирование сейчас недоступно.';
  @override
  String syncIssueAnother(String name) =>
      'Это другая папка. Выберите снова папку «$name».';
  @override
  String get syncCopyTo => 'Куда копировать';
  @override
  String get syncChooseDevices => 'Выбрать устройства';
  @override
  String get syncChooseDevicesHint => 'Одно или несколько устройств';
  @override
  String get syncChangeDevices => 'Изменить устройства';
  @override
  String get syncEditorNote =>
      'Копии идут в одну сторону, вместе с вложенными папками. Каждое устройство разрешает один раз.';
  @override
  String get syncReview => 'Проверить автокопирование';
  @override
  String syncDone(int count) =>
      count == 0 ? 'Готово' : 'Готово · выбрано: $count';
  @override
  String get syncDevicesNote =>
      'Каждое устройство разрешает один раз. Те, что не в сети, смогут разрешить, когда вернутся.';
  @override
  String get syncNoDevices =>
      'Устройств пока нет. Сначала добавьте другое устройство.';
  @override
  String syncUpdateOn(String name) => 'Обновите File Syncer на $name';
  @override
  String get syncUpdateText => 'Автокопирование начнётся там после обновления.';
  @override
  String get syncWhenOnline => 'Когда в сети';
  @override
  String get syncNewOnlyReview =>
      'Файлы, которые были здесь до настройки, останутся на этом устройстве.';
  @override
  String syncExistingReview(int count, int bytes) => count == 0
      ? 'Сначала копировать нечего. Новые файлы копируются по мере появления.'
      : 'Сначала ${files(count)} (${size(bytes)}), затем новые файлы.';
  @override
  String get syncReviewNote =>
      'После разрешения новые файлы копируются сами в той же сети Wi-Fi. Одинаковые файлы пропускаются. Удаление файла здесь не удаляет сохранённую копию.';
  @override
  String get syncStart => 'Начать автокопирование';
  @override
  String get syncAddFolder => 'Добавить папку';
  @override
  String get syncSetUpFolder => 'Настроить папку';
  @override
  String syncLastChecked(String ago) => 'Проверено $ago';
  @override
  String get syncNotChecked => 'Ещё не проверялось';
  @override
  String get syncCheckNow => 'Проверить сейчас';
  @override
  String get syncNewOnlyDetail =>
      'С того дня, когда вы начали автокопирование.';
  @override
  String get syncExistingDetail =>
      'Прежние файлы копируются один раз, затем новые.';
  @override
  String get syncIncludeExisting => 'Добавить существующие файлы';
  @override
  String syncIncludeMeta(int count, int bytes) =>
      '${files(count)} · ${size(bytes)} · Один раз';
  @override
  String get syncIncludeTitle => 'Добавить существующие файлы?';
  @override
  String syncExistingCount(int count, int bytes) =>
      '$count ${_slavic(count, 'существующий файл', 'существующих файла', 'существующих файлов')} · ${size(bytes)}';
  @override
  String get syncIncludeText =>
      'Скопировать эти прежние файлы один раз. Одинаковые пропустить.';
  @override
  String get syncIncludeNote =>
      'Каждое устройство разрешает это разовое копирование отдельно. Новые файлы копируются как прежде.';
  @override
  String syncIncludeAction(int count) => 'Добавить ${files(count)}';
  @override
  String get syncNothingToInclude =>
      'Прежних файлов для добавления не осталось.';
  @override
  String syncFilesSaved(int count) =>
      '${_slavic(count, 'Сохранён', 'Сохранено', 'Сохранено')} ${files(count)}';
  @override
  String syncAlreadyThere(int count) => 'уже там: $count';
  @override
  String syncFilesWaiting(int count) =>
      '${files(count)} ${_slavic(count, 'ждёт', 'ждут', 'ждут')}';
  @override
  String syncCopyingFiles(int count) => 'Копируется ${files(count)}…';
  @override
  String get syncApproveWhenOnline => 'Разрешит, когда будет в сети';
  @override
  String get syncChecksStopped => 'Проверки остановлены';
  @override
  String get syncDeclinedLine => 'Там отклонено';
  @override
  String get syncStoppedLine => 'Там остановили получение';
  @override
  String get syncEarlierAsked => 'Прежние файлы ждут разрешения';
  @override
  String get syncEarlierDeclined => 'Прежние файлы отклонены';
  @override
  String get syncNothingYet => 'Пока ничего не скопировано';
  @override
  String syncUnreadable(int count) => 'Не удалось скопировать ${files(count)}';
  @override
  String get syncLookingIn => 'Папка просматривается…';
  @override
  String get syncAllUpToDate => 'На всех подключённых устройствах всё есть';
  @override
  String get syncAllUpToDateText => 'Новые файлы скопируются сами.';
  @override
  String syncApproveOn(String name) => 'Разрешите на $name';
  @override
  String get syncApproveText =>
      'Откройте там File Syncer и один раз разрешите эту папку.';
  @override
  String get syncCopyingTitle => 'Файлы копируются';
  @override
  String get syncCopyingText =>
      'Этот экран можно закрыть, копирование продолжится.';
  @override
  String get syncPausedTitle => 'Автокопирование на паузе';
  @override
  String syncPausedText(String folder) =>
      'Возобновите, чтобы скопировать файлы, которые ещё лежат в папке «$folder».';
  @override
  String get syncAccessLost => 'Нет доступа к папке';
  @override
  String get syncFolderGone => 'Папка не найдена';
  @override
  String get syncAccessText =>
      'Выберите ту же папку, чтобы продолжить. Сохранённые файлы в порядке.';
  @override
  String syncFreeUp(String name) => 'Освободите место на $name';
  @override
  String get syncFreeUpText =>
      'Остальные устройства продолжают получать файлы.';
  @override
  String get syncCatchUp => 'Откройте File Syncer, чтобы докопировать';
  @override
  String get syncCatchUpText =>
      'Автокопирование работает, пока File Syncer запущен. После перерыва откройте его, и новые файлы скопируются.';
  @override
  String get syncStoppedTitle => 'Автокопирование остановлено';
  @override
  String get syncStoppedText =>
      'Файлы, уже сохранённые на ваших устройствах, остаются на месте.';
  @override
  String syncDeclinedOn(String name) => 'На $name эту папку отклонили';
  @override
  String syncStoppedOn(String name) =>
      'На $name остановили получение этой папки';
  @override
  String get syncAskAgainText =>
      'Туда ничего не копируется. Можно спросить ещё раз.';
  @override
  String get syncPause => 'Пауза';
  @override
  String get syncResume => 'Возобновить';
  @override
  String get syncTryAgain => 'Повторить';
  @override
  String get syncChooseAgain => 'Выбрать папку заново';
  @override
  String get syncFolderEmpty => 'В этой папке не видно файлов';
  @override
  String get syncFolderEmptyText =>
      'Раньше здесь были файлы. Если они на месте, перезагрузите телефон и нажмите «Проверить сейчас».';
  @override
  String get syncFolderIsEmpty => 'Папка пуста';
  @override
  String get syncAskAgain => 'Спросить ещё раз';
  @override
  String get syncAddDevice => 'Добавить устройство';
  @override
  String get syncRemoveDevice => 'Больше не копировать на это устройство';
  @override
  String syncRemoveTitle(String name) => 'Больше не копировать на $name?';
  @override
  String get syncRemoveText =>
      'Файлы, уже сохранённые там, остаются на месте. Остальные устройства продолжают получать.';
  @override
  String get syncRemoveAction => 'Не копировать';
  @override
  String get syncStopTitle => 'Остановить автокопирование?';
  @override
  String get syncStopHead => 'Новые файлы останутся здесь';
  @override
  String get syncStopText =>
      'Ожидающие копии будут отменены. Файлы, уже сохранённые на ваших устройствах, останутся там.';
  @override
  String get syncStopAction => 'Остановить';
  @override
  String get syncLostTitle => 'Настройте папки заново';
  @override
  String get syncLostText =>
      'File Syncer не смог прочитать список папок автокопирования. Ничего не копируется, пока вы не настроите их заново.';
  @override
  String get syncGotIt => 'Понятно';
  @override
  String get syncSuspendedTitle => 'Автокопирование приостановлено';
  @override
  String get syncSuspendedText =>
      'File Syncer не смог записать, что уже скопировано, поэтому пока ничего не копируется.';
  @override
  String get syncIncomingTitle => 'Входящие папки';
  @override
  String get syncIncomingHint => 'Что делать, когда файлы пришли.';
  @override
  String get syncHeading => 'Автокопирование';
  @override
  String syncRequestsWaiting(int count) =>
      '$count ${_slavic(count, 'запрос ждёт', 'запроса ждут', 'запросов ждут')} ответа';
  @override
  String get syncRequests => 'Запросы';
  @override
  String get syncReviewRequest => 'Посмотреть';
  @override
  String get syncIncomingEmpty =>
      'Ни одно устройство пока не просило копировать сюда папку.';
  @override
  String get syncIncomingEmptyText =>
      'Настройте это на устройстве, где лежит папка: Настройки, Устройства, Автокопирование папок.';
  @override
  String get syncAllowTitle => 'Разрешить автокопирование?';
  @override
  String syncAllowLead(String name) =>
      '$name хочет сам копировать файлы на это устройство.';
  @override
  String syncFolderOn(String folder, String name) => '$folder на $name';
  @override
  String syncAllowMetaAll(int count, int bytes) =>
      '${files(count)} · ${size(bytes)} и новые файлы · Вместе с вложенными папками';
  @override
  String get syncAllowMetaNew =>
      'Только новые файлы · Вместе с вложенными папками';
  @override
  String get syncSavedIn => 'Сохраняется в';
  @override
  String get syncSaveTo => 'Сохранять в';
  @override
  String get syncAfterArrive => 'Когда файлы пришли';
  @override
  String get syncNotifyMe => 'Уведомить';
  @override
  String get syncOpenFolder => 'Открыть папку';
  @override
  String get syncSaveQuietly => 'Сохранять тихо';
  @override
  String get syncShowInApp => 'Показать в приложении';
  @override
  String get syncNotifyHint => 'Одно уведомление на каждую группу файлов.';
  @override
  String get syncOpenHint =>
      'Один раз открыть папку после каждой группы файлов.';
  @override
  String get syncQuietHint =>
      'Сохранять без уведомления и без окна. Счёт остаётся здесь.';
  @override
  String get syncInAppHint =>
      'Сообщение в File Syncer после каждой группы файлов.';
  @override
  String get syncNoticesOffHint =>
      'Уведомления для File Syncer выключены в настройках системы. Сообщения будут появляться в самом File Syncer.';
  @override
  String get syncAllowNote =>
      'Будущие файлы будут приходить без вопроса каждый раз. Получение можно остановить когда угодно. Сохранённые копии остаются здесь.';
  @override
  String get syncAllow => 'Разрешить';
  @override
  String get syncEarlierTitle => 'Добавить прежние файлы?';
  @override
  String syncEarlierLead(String name) =>
      '$name хочет один раз скопировать прежние файлы.';
  @override
  String syncEarlierMeta(int count, int bytes) =>
      '${files(count)} · ${size(bytes)} · Один раз · Вместе с вложенными папками';
  @override
  String get syncNewKeep => 'Новые файлы копируются как прежде';
  @override
  String get syncNewKeepText => 'Отказ касается только прежних файлов.';
  @override
  String get syncAllowOnce => 'Разрешить один раз';
  @override
  String get syncOverlap =>
      'Из этой папки устройство само копирует файлы. Выберите другую.';
  @override
  String get syncShowFiles => 'Показать файлы';
  @override
  String get syncOnlyThisFolder => 'Только для этой папки';
  @override
  String get syncStopReceivingHead => 'Больше не получать копии из этой папки';
  @override
  String syncStopReceivingText(String device) =>
      'Файлы, уже сохранённые на $device, остаются на месте. Чтобы начать снова, разрешите новый запрос.';
  @override
  String get syncRequestDeclined => 'Запрос отклонён';
  @override
  String get syncRequestDeclinedText =>
      'Файлы из этой папки копироваться не будут.';
  @override
  String get syncReceivingStopped => 'Получение остановлено';
  @override
  String get syncReceivingStoppedText =>
      'Уже сохранённые файлы остаются на месте. Чтобы начать снова, разрешите новый запрос.';
  @override
  String syncEndedBy(String name) => 'На $name это автокопирование остановили';
  @override
  String get syncEndedText => 'Уже сохранённые файлы остаются на месте.';
  @override
  String get syncRemoveFromList => 'Убрать из списка';
  @override
  String get syncCannotSave => 'Не удалось сохранить файлы сюда';
  @override
  String get syncCannotSaveText =>
      'Освободите место или выберите другую папку.';
  @override
  String syncReceivingNow(int done, int count) => 'Получено $done из $count…';
  @override
  String get syncNoFilesYet => 'Файлов пока нет';
  @override
  String syncSavedTitle(int count) => syncFilesSaved(count);
  @override
  String syncSavedFrom(String from, String folder) =>
      '${fromDevice(from)} · $folder';
  @override
  String get syncShow => 'Показать';
  @override
  String syncCopyingTo(String folder, String name) =>
      '$folder копируется на $name';
  @override
  String syncReceivingFolder(String folder, String name) =>
      '$folder приходит с $name';
  @override
  String syncFilesOf(int done, int count) => '$done из ${files(count)}';
  @override
  String get syncThisFolder => 'Копировать эту папку автоматически';
  @override
  String get syncThisFolderHint => 'Выберите, что копировать само.';

  // Activity: the history of what was sent and received.
  @override
  String get activity => 'История передач';
  @override
  String get backToSend => 'На главный экран';
  @override
  String get activityBackWord => 'Главная';
  @override
  String get activitySearchHint => 'Файл, папка или устройство';
  @override
  String get activitySearchLabel => 'Найти файл, папку или устройство';
  @override
  String get clearSearch => 'Очистить поиск';
  @override
  String get activityAll => 'Все';
  @override
  String get activitySent => 'Отправлено';
  @override
  String get activityReceived => 'Получено';
  @override
  String get activityDirection => 'Направление';
  @override
  String get filterActivity => 'Фильтр истории';
  @override
  String get filterDevice => 'Устройство';
  @override
  String get filterShow => 'Показывать';
  @override
  String get allDevices => 'Все устройства';
  @override
  String activityCategory(ActivityCategory category) => switch (category) {
    ActivityCategory.all => 'Все записи',
    ActivityCategory.media => 'Фото и видео',
    ActivityCategory.documents => 'Документы',
    ActivityCategory.text => 'Текст',
    ActivityCategory.folders => 'Папки',
    ActivityCategory.autoSync => 'Автокопирование',
    ActivityCategory.attention => 'Требует внимания',
  };
  @override
  String get filterNote =>
      'Фильтры действуют на всё отправленное и полученное на этом устройстве.';
  @override
  String get filterReset => 'Сбросить';
  @override
  String get showActivity => 'Показать историю';
  @override
  String get filterClear => 'Сбросить';
  @override
  String get clearFilters => 'Сбросить фильтры';
  @override
  String get activityToday => 'Сегодня';
  @override
  String get activityYesterday => 'Вчера';
  @override
  String activityDate(DateTime day, {required bool year}) =>
      '${day.day} ${const ['января', 'февраля', 'марта', 'апреля', 'мая', 'июня', 'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря'][day.month - 1]}${year ? ' ${day.year} г.' : ''}';
  @override
  String transfers(int count) =>
      '$count ${_slavic(count, 'передача', 'передачи', 'передач')}';
  @override
  String get expandAll => 'Развернуть всё';
  @override
  String get collapseAll => 'Свернуть всё';
  @override
  String get showFiles => 'Показать файлы';
  @override
  String get hideFiles => 'Скрыть файлы';
  @override
  String showFilesOf(String transfer) => 'Показать файлы: $transfer';
  @override
  String hideFilesOf(String transfer) => 'Скрыть файлы: $transfer';
  @override
  String toWho(String who) => 'на $who';

  @override
  String get activityByLink => 'по ссылке';
  @override
  String fromWho(String who) => 'от $who';
  @override
  String toWhoHead(String who) => 'На $who';
  @override
  String fromWhoHead(String who) => 'От $who';
  @override
  String activityDevices(int count) =>
      '$count ${_slavic(count, 'устройство', 'устройства', 'устройств')}';
  @override
  String devicesOf(int done, int all) => '$done из $all устройств';
  @override
  String activityCount(ActivityOutcome outcome, int count) => switch (outcome) {
    ActivityOutcome.notSent => 'не отправлено: $count',
    ActivityOutcome.stopped => 'остановлено: $count',
    ActivityOutcome.declined => 'Отклонено',
    ActivityOutcome.notSaved => 'не сохранено: $count',
    ActivityOutcome.alreadyThere => 'уже есть: $count',
    ActivityOutcome.delivered => 'доставлено: $count',
    ActivityOutcome.received => 'получено: $count',
  };
  @override
  String activityOutcome(ActivityOutcome outcome) => switch (outcome) {
    ActivityOutcome.delivered => 'Доставлено',
    ActivityOutcome.alreadyThere => 'Уже есть на устройстве',
    ActivityOutcome.received => 'Получено',
    ActivityOutcome.notSent => 'Не отправлено',
    ActivityOutcome.declined => 'Отклонено',
    ActivityOutcome.stopped => 'Остановлено',
    ActivityOutcome.notSaved => 'Не сохранено',
  };
  @override
  String activityWhy(ActivityWhy why) => switch (why) {
    ActivityWhy.notFound => 'Устройство не найдено в сети.',
    ActivityWhy.connectionLost => 'Соединение прервалось по пути.',
    ActivityWhy.noAnswer => 'Принимающее устройство не ответило.',
    ActivityWhy.cantSave => 'Принимающее устройство не смогло сохранить файл.',
    ActivityWhy.busy => 'Принимающее устройство было занято другой передачей.',
    ActivityWhy.outdated =>
      'File Syncer на принимающем устройстве нужно обновить.',
    ActivityWhy.stale => 'Файлы изменились после проверки.',
    ActivityWhy.stoppedThere =>
      'Передачу остановили на принимающем устройстве.',
    ActivityWhy.keyChanged => 'Остановлено: у устройства новый ключ.',
    ActivityWhy.unreadable => 'Файл не удалось прочитать на этом устройстве.',
    ActivityWhy.cutOff => 'Приём закончился раньше, чем всё было сохранено.',
  };
  @override
  String matchOf(int matched, int total) =>
      '$matched из $total ${_slavic(total, 'файла', 'файлов', 'файлов')}';
  @override
  String get activityTextMessage => 'Текстовое сообщение';
  @override
  String get activityAutoSync => 'Автокопирование';
  @override
  String get noActivityTitle => 'Истории пока нет';
  @override
  String get noActivityText =>
      'Здесь появятся файлы и тексты, которые вы отправите или получите на этом устройстве.';
  @override
  String get noMatchTitle => 'Ничего не найдено';
  @override
  String get noMatchText =>
      'Попробуйте другое имя, устройство или направление.';
  @override
  String get activityUnreadTitle => 'Историю не удалось показать';
  @override
  String get activityUnreadText =>
      'Историю на этом устройстве не удалось прочитать. Ваши файлы и передачи не затронуты.';
  @override
  String get activityTryAgain => 'Попробовать снова';
  @override
  String get receivedFile => 'Полученный файл';
  @override
  String get sentFile => 'Отправленный файл';
  @override
  String get fileDetails => 'Сведения о файле';
  @override
  String get textDetails => 'Сведения о тексте';
  @override
  String get transferDetails => 'Сведения о передаче';
  @override
  String get activitySavedIn => 'Сохранено в';
  @override
  String get originalIn => 'Оригинал в';
  @override
  String get lastLocation => 'Последнее место';
  @override
  String get activityStatus => 'Состояние';
  @override
  String get originalName => 'Исходное имя';
  @override
  String get activityFolder => 'Папка';
  @override
  String get contentsNotStored => 'Содержимое не хранится';
  @override
  String get copyKept =>
      'Файл с таким именем здесь уже был. Сохранены обе копии.';
  @override
  String alreadyThereNote(String name) =>
      'Такой же файл уже был на $name. Повторно ничего не отправлялось.';
  @override
  String savedThereAs(String name) => 'Сохранено там как $name';
  @override
  String get sentAsCopy => 'Отправлено как копия';
  @override
  String get textNote =>
      'Хранятся только время, направление и устройство. Содержимое сообщений в истории не сохраняется.';
  @override
  String get fileGoneTitle => 'Файла здесь больше нет';
  @override
  String get fileGoneText =>
      'Его переместили или удалили после сохранения. Запись о получении остаётся.';
  @override
  String get originalGoneTitle => 'Оригинал недоступен';
  @override
  String get originalGoneText =>
      'Оригинал больше недоступен на этом устройстве.';
  @override
  String get declinedHere => 'Вы отклонили эту передачу. Файлы не сохранялись.';
  @override
  String get notSavedHere =>
      'Файл не был сохранён на этом устройстве. Попросите отправить его ещё раз.';
  @override
  String get stoppedHere =>
      'Приём остановлен до сохранения файла. Попросите отправить его ещё раз.';
  @override
  String get stoppedSending => 'Отправка остановлена до доставки.';
  @override
  String get viewFile => 'Открыть файл';
  @override
  String get viewOriginal => 'Открыть оригинал';
  @override
  String get showInFolder => 'Показать в папке';
  @override
  String viewAllFiles(int count) => 'Все файлы передачи: $count';
  @override
  String get filesInTransfer => 'Файлы этой передачи';
  @override
  String retryForOnly(String device) => 'Повторить только для $device';
  @override
  String retryForDevices(int count) =>
      'Повторить только для $count ${_slavic(count, 'устройства', 'устройств', 'устройств')}';
  @override
  String get sendAgain => 'Отправить снова';
  @override
  String retryUnfinished(int count) =>
      'Повторить незавершённое: ${files(count)}';
  @override
  String get chooseOriginalAgain => 'Выбрать оригинал снова';
  @override
  String get chooseAgainHint =>
      'Выберите его снова, чтобы отправить новую копию.';
  @override
  String onlyNeedsAttempt(List<String> have, List<String> miss) =>
      'Файл получен: ${names(have)}. Повторить нужно только для: ${names(miss)}.';
  @override
  String offlineToRetry(List<String> devices) =>
      'Не в сети: ${names(devices)}. Подключите, чтобы повторить.';
  @override
  String offlineNoSend(List<String> devices) =>
      'Не в сети: ${names(devices)}. Отправить можно будет, когда ${devices.length == 1 ? 'устройство вернётся' : 'устройства вернутся'}.';
  @override
  String onlyWillReceive(List<String> to, List<String> have, int count) =>
      '${count == 1 ? 'Файл получит' : 'Файлы получит'} только: ${names(to)}. '
      'Уже ${count == 1 ? 'есть' : 'есть'} на: ${names(have)}.';
  @override
  String notYourDevice(List<String> devices) =>
      'Больше не среди ваших устройств: ${names(devices)}. Отправить туда снова отсюда нельзя.';
  @override
  String originalsLeftOut(int count) =>
      'Оригиналов больше недоступно здесь: $count. Откройте файл, чтобы выбрать его снова.';
  @override
  String get stoppedCanRetry =>
      'Отправка остановлена до доставки. Можно начать новую передачу.';
  @override
  String declinedThere(String device) =>
      'На устройстве $device передачу отклонили. Там ничего не сохранено.';
  @override
  String get cantOpenFile =>
      'Файл не удалось открыть отсюда. Он по-прежнему там, где указано выше.';
  @override
  String get cantShowFolder =>
      'На этом телефоне нет приложения, которое открывает папки.';
  @override
  String get getRest => 'Получить остальное';
  @override
  String restComing(String name) => 'Остальное уже отправляется: $name.';
  @override
  String restBusy(String name) =>
      'Устройство ещё занято этой передачей: $name. Попробуйте чуть позже.';
  @override
  String restGone(String name) =>
      'Устройство больше не может отправить остальное: $name. Отправьте файлы оттуда ещё раз.';
  @override
  String restNoAnswer(String name) =>
      'Устройство не отвечает: $name. Откройте там File Syncer и попробуйте ещё раз.';
  @override
  String get keepRunningTitle => 'Чтобы File Syncer не закрывался';
  @override
  String get keepRunningMeta =>
      'Телефоны HONOR останавливают приложения в фоне.';
  @override
  String get keepRunningHow => 'Показать, как';
  @override
  String get keepRunningText =>
      'Этот телефон останавливает приложения, которых нет на экране. Тогда File Syncer ничего не принимает, а автокопирование ждёт. Это меняет один переключатель в настройках телефона.';
  @override
  String get keepRunningNames =>
      'На вашем телефоне названия могут немного отличаться.';
  @override
  String get selectFileHint => 'Выберите файл, чтобы увидеть его здесь.';
  @override
  String get viewActivity => 'Открыть историю';
  @override
  String get helpActivityText =>
      'Нажмите на часы на экране отправки, чтобы увидеть передачи по дням. Нажмите на передачу, чтобы увидеть её файлы, или «Развернуть всё» для этого дня. Искать можно по файлу, папке или устройству.';
  @override
  String get helpActivityPrivate =>
      'Откройте файл, чтобы посмотреть его или узнать, где он сохранён. Для текстов видны время и устройство. Их содержимое остаётся закрытым.';
  @override
  String get privacy => 'Конфиденциальность';
  @override
  String get activityHistory => 'История передач';
  @override
  String get activityHistoryOpen => 'Открыть';
  @override
  String get activityHistoryNote =>
      'Миниатюры и очистка истории на этом устройстве.';
  @override
  String get logs => 'Журнал';
  @override
  String get logsNote =>
      'Скопируйте записи приложения, чтобы отправить их тому, кто помогает с проблемой.';
  @override
  String get troubleTitle => 'Если что-то не работает';
  @override
  String get logsText =>
      'В журнале записано, что приложение делало за последнюю неделю: поиск, найденные и пропавшие устройства, отправка и приём. В нём есть названия ваших устройств и их адреса в вашей сети. В нём нет текстов, ключей и кодов.';
  @override
  String get copyLastHour => 'Скопировать за последний час';
  @override
  String get copyLastDay => 'Скопировать за 24 часа';
  @override
  String get copyLastWeek => 'Скопировать за неделю';
  @override
  String logsCopied(int lines) =>
      'Скопировано строк: $lines. Вставьте их в сообщение.';
  @override
  String get logsEmpty => 'За это время ничего не записано.';
  @override
  String get showThumbnails => 'Показывать миниатюры фото';
  @override
  String get thumbnailsNote =>
      'Миниатюры создаются из файлов, которые ещё есть на этом устройстве. Откройте файл, чтобы увидеть его.';
  @override
  String get activityKeeps =>
      'В истории хранятся имена файлов, даты, устройства и результаты. Вторая копия файлов и содержимое текстов не хранятся.';
  @override
  String get clearHistory => 'Очистить историю';
  @override
  String get clearHistoryTitle => 'Очистить историю на этом устройстве?';
  @override
  String get clearHistoryText =>
      'Будут удалены только записи истории на этом устройстве. Сохранённые файлы, идущие передачи, ваши устройства и их порядок, а также автокопирование папок не изменятся.';
  @override
  String get clearHistoryFailed =>
      'Историю не удалось очистить. Записи остались на месте.';

  @override
  String get recentTitle => 'Недавние файлы';
  @override
  String get recentShort => 'Недавние';
  @override
  String get recentPick => 'Отметьте нужные файлы';
  @override
  String recentShare(int count) => 'Поделиться: ${files(count)}';
  @override
  String get recentNone => 'Недавних файлов нет';
  @override
  String get recentNoneText =>
      'Фото, документы и другие файлы появляются здесь, когда попадают на это устройство или меняются.';
  @override
  String get recentFailed => 'Сейчас не получается показать файлы.';
  @override
  String recentClosed(List<String> folders) => windows
      ? 'У File Syncer нет доступа к папкам: ${folders.join(', ')}.'
      : 'У File Syncer нет доступа к папкам: ${folders.join(', ')}. Разрешите его: Системные настройки › Конфиденциальность и безопасность › Файлы и папки.';

  @override
  String get recentAsSquares => 'Показать плиткой';
  @override
  String get recentAsList => 'Показать списком';

  @override
  String viewFull(String name) => 'Показать $name целиком';
  @override
  String get viewOpening => 'Открываю…';
  @override
  String get viewSelect => 'Выбрать';
  @override
  String get viewBefore => 'Предыдущий файл';
  @override
  String get viewNext => 'Следующий файл';
  @override
  String get viewElsewhere => 'Открыть в другом приложении';
  @override
  String get viewCant => 'На этом устройстве такой файл открыть нечем.';

  @override
  String get linkTitle => 'Поделиться по ссылке';
  @override
  String get linkButton => 'По ссылке';
  @override
  String get linkLead =>
      'Для тех, у кого нет File Syncer. Человек открывает ссылку в браузере в той же сети Wi-Fi, вводит код и скачивает файлы.';
  @override
  String get linkFor => 'Для тех, у кого нет File Syncer';
  @override
  String get linkOpening => 'Создаём ссылку…';
  @override
  String get linkHandOver =>
      'Отправьте человеку ссылку и код. Ему нужен только браузер в той же сети Wi\u2011Fi.';
  @override
  String get linkCode => 'Код';
  @override
  String linkUntil(DateTime until) => 'Работает до ${timeOfDay(until)}';
  @override
  String get linkSend => 'Отправить ссылку и код';
  @override
  String get linkCopyBoth => 'Копировать ссылку и код';
  @override
  String get linkCopyLink => 'Копировать только ссылку';
  @override
  String get linkCopied => 'Скопировано. Вставьте в сообщение.';
  @override
  String linkMessage(String address, String code, DateTime until) =>
      'Откройте эту ссылку в той же сети Wi-Fi до ${timeOfDay(until)}:\n$address\nКод: $code';
  @override
  String get linkNobody => 'Её ещё никто не открыл';
  @override
  String get linkOpened => 'Открыта, но ничего не скачано';
  @override
  String linkGoing(String percent) => 'Скачивается · $percent';
  @override
  String linkGivenCount(int given, int total) =>
      given == total ? 'Скачано' : 'Скачано $given из $total';
  @override
  String linkTriesLeft(int tries) =>
      'Введён неверный код. Осталось попыток: $tries.';
  @override
  String get linkFileGoing => 'Скачивается';
  @override
  String get linkFileGiven => 'Скачан';
  @override
  String get linkFileBroken => 'Прервалось, можно скачать ещё раз';
  @override
  String get linkFileGone => 'Изменён или удалён, больше не раздаётся';
  @override
  String get linkSameWifi =>
      'Если не открывается: гостевая сеть Wi-Fi часто не пускает устройства друг к другу.';
  @override
  String get linkKeepOpen =>
      'Не закрывайте File Syncer: ссылка работает, только пока приложение на экране.';
  @override
  String get linkMoved =>
      'У этого устройства новый адрес, и ссылка изменилась. Отправьте новую.';
  @override
  String get linkOffline =>
      'Это устройство сейчас без Wi-Fi и кабеля. Ссылка не откроется, пока сеть не вернётся.';
  @override
  String get linkStop => 'Закрыть ссылку';
  @override
  String get linkClosed => 'Ссылка закрыта';
  @override
  String get linkHourOver => 'Час прошёл. Открыть её больше нельзя.';
  @override
  String get linkHourOverGoing =>
      'Час прошёл. То, что скачивается сейчас, ещё может дойти до конца.';
  @override
  String get linkTooMany =>
      'Пять раз введён неверный код. Возможно, это кто-то другой в этой сети. Создайте новую ссылку и отправьте её ещё раз.';
  @override
  String get linkNew => 'Новая ссылка';
  @override
  String get linkFailed => 'Не удалось создать ссылку';
  @override
  String get linkNoNetwork =>
      'Сначала подключите это устройство к Wi-Fi или кабелю. Другой человек должен быть в той же сети.';
  @override
  String get linkNothingLeft => 'Этих файлов уже нет.';
  @override
  String get linkReplaceTitle => 'Закрыть открытую ссылку?';
  @override
  String get linkReplaceText =>
      'Одновременно работает одна ссылка. Её файлы больше нельзя будет скачать, а для этих появится новая.';
  @override
  String get linkReplace => 'Создать новую';
  @override
  String get linkNotice => 'Файлы открыты по ссылке';

  @override
  String get linkHowTitle => 'Как работает ссылка';
  @override
  List<String> get linkHow => [
    'Выберите файлы и отправьте другому человеку ссылку и код. Он открывает ссылку в браузере, вводит код и скачивает файлы.',
    'Обычно File Syncer отправляет на ваши устройства. Ссылка — для всех остальных: им не нужно приложение, а вам не нужно добавлять их устройство.',
    'Вы оба должны быть в одной сети Wi-Fi. Через интернет ссылка не работает, а в гостевой сети Wi-Fi часто тоже.',
    apple != null
        ? 'Файлы скачиваются прямо с этого устройства: пока их не скачали, держите File Syncer на экране.'
        : 'Файлы скачиваются прямо с этого устройства: пока их не скачали, оно должно быть включено и оставаться в этой сети.',
    'Ссылка работает один час. Раньше она закрывается после пяти неверных кодов или кнопкой «$linkStop». Одновременно работает одна ссылка.',
  ];

  @override
  Map<String, String> get linkPage => const {
    'title': 'С вами делятся файлом',
    'hint': 'Введите код, который пришёл вместе со ссылкой.',
    'code': 'Код',
    'open': 'Открыть',
    'wrong': 'Неверный код. Осталось попыток: {n}.',
    'inside': 'Страница открыта внутри другого приложения. Если файл не сохранится, откройте ссылку в Chrome или Safari.',
    'from': 'С устройства {name}',
    'download': 'Скачать',
    'ready': 'Почти готово. Нажмите «Сохранить».',
    'save': 'Сохранить',
    'saveAgain': 'Сохранить ещё раз',
    'progress': '{sent} из {all}',
    'done': 'Скачано. Файл лежит в папке «Загрузки».',
    'waiting': 'Ждёт, пока скачаются другие…',
    'retrying': 'Связь прервалась. Пробуем ещё раз…',
    'broke': 'Связь прервалась. Можно продолжить с того же места.',
    'goOn': 'Продолжить',
    'gone': 'Этот файл изменили или удалили на другом устройстве. Попросите новую ссылку.',
    'tooBig': 'Файл слишком большой для этого браузера.',
    'keep': 'Браузер может спросить, сохранить ли файл: страница открыта из вашей сети Wi-Fi, а не из интернета. Выберите «Сохранить».',
    'hold': 'Чтобы добавить снимок в «Фото», нажмите на него и удерживайте.',
    'until': 'Ссылка работает до {time}.',
    'locked': 'Файл передаётся зашифрованным. Открыть его можно только по этой ссылке.',
    'cutTitle': 'Ссылка неполная',
    'cutText': 'Скопируйте из сообщения всю ссылку и откройте её снова.',
    'closedTitle': 'Ссылка закрыта',
    'closedText': 'Попросите новую.',
    'triesText': 'Пять раз введён неверный код. Попросите новую ссылку.',
    'awayTitle': 'Другое устройство не отвечает',
    'awayText':
        'Проверьте, что вы в одной сети Wi-Fi. Ссылка работает не дольше часа.',
    'tryAgain': 'Повторить',
    'noscript': 'Этой странице нужен JavaScript.',
    'unitB': 'Б',
    'unitKB': 'КБ',
    'unitMB': 'МБ',
    'unitGB': 'ГБ',
  };
}

class _Sr extends Strings {
  const _Sr({super.windows, super.apple});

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
  String inFolder(String folder) => 'u fascikli $folder';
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
      'istu Wi-Fi mrežu. Otvorite File Syncer na uređaju $target.';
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
      'Tekst nije poslat. Otvorite „Tekst“ da pokušate ponovo.';
  @override
  String sent(int count, String target) => 'Poslato na $target: $count.';

  @override
  String staleThere(String target) =>
      'Folder za prijem na $target je promenjen. Proverite fajlove ponovo.';

  @override
  String get briefStale => 'Folder promenjen';

  @override
  String sentSkipped(int sent, int skipped, String target) =>
      'Poslato na $target: $sent. Već tamo: $skipped.';

  @override
  String alreadyThere(int count, String target) => count == 1
      ? 'Fajl je već na $target.'
      : 'Svi fajlovi ($count) su već na $target.';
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
  String get stopSending => 'Zaustavi slanje';
  @override
  String get stopReceiving => 'Zaustavi prijem';
  @override
  String get filesSaved => 'Fajlovi su sačuvani';
  @override
  String get receivingStopped => 'Prijem je zaustavljen';
  @override
  String get receivingInterrupted => 'Prijem je prekinut';
  @override
  String get fromHeading => 'Šalje';
  @override
  String get receivedKept => 'Završeni fajlovi ostaju u prijemnoj fascikli.';
  @override
  String get receivedAgain =>
      'Da dobijete ostalo, pošaljite ponovo sa drugog uređaja.';
  @override
  String savedCount(int saved, int count) => 'Sačuvano $saved od $count';
  @override
  String get stopAllWaiting => 'Zaustavi sva slanja na čekanju';
  @override
  String sendsWaiting(int count) => 'Slanja na čekanju: $count';
  @override
  String get showDetails => 'Prikaži detalje';
  @override
  String leaveOut(String name) => 'Ne šalji $name';
  @override
  String get fileSent => 'Poslat';
  @override
  String get fileSaved => 'Sačuvan';
  @override
  String get fileNotSent => 'Nije poslat';
  @override
  String get afterTransfer => 'Počinje kad se završi prenos koji je u toku.';

  @override
  String get reviewBefore => 'Pregled pre slanja';
  @override
  String toDevices(int count) => 'Na ${deviceCount(count)}';
  @override
  String get editFiles => 'Izmeni fajlove';
  @override
  String newFiles(int count) =>
      '$count ${_slavic(count, 'novi fajl', 'nova fajla', 'novih fajlova')}';
  @override
  String readyToSend(int count) => 'Spremno za slanje';
  @override
  String alreadyOn(int count, String name, {bool all = false}) {
    final verb = _slavic(count, 'je', 'su', 'je');
    final lead = !all || count == 1
        ? files(count)
        : count == 2
        ? 'Oba fajla'
        : '${_slavic(count, 'Sav', 'Sva', 'Svih')} ${files(count)}';
    return '$lead $verb već na $name';
  }

  @override
  String get contentsMatch => 'Sadržaj se potpuno poklapa.';
  @override
  String willSkip(int count) =>
      count == 1 ? 'Preskočićemo ga.' : 'Preskočićemo ih.';
  @override
  String get nothingNeedsSending => 'Ništa ne treba slati.';
  @override
  String originalsStay(int count) => count == 1
      ? 'Original će ostati nepromenjen.'
      : 'Originali će ostati nepromenjeni.';
  @override
  String copiesAnyway(int count) => switch (count) {
    1 => 'Ipak sačuvaj kopiju',
    2 => 'Ipak sačuvaj oba kao kopije',
    _ =>
      'Ipak sačuvaj ${_slavic(count, 'svih', 'sva', 'svih')} $count kao '
          'kopije',
  };
  @override
  String copiesAnywayOn(int count, String name) =>
      '${copiesAnyway(count)} na $name';
  @override
  String toSend(String size) => '$size šaljemo';
  @override
  String toSkip(String size) => '$size preskačemo';
  @override
  String asCopies(int count) => 'od toga kopija: $count';
  @override
  String get nothingSentYet => 'Još ništa nije poslato';
  @override
  String sendNew(int count) => 'Pošalji ${newFiles(count)}';
  String _copiesToSend(int count) =>
      '$count ${_slavic(count, 'kopiju', 'kopije', 'kopija')}';
  @override
  String sendFilesAndCopies(int files, int copies) =>
      'Pošalji ${this.files(files)} + ${_copiesToSend(copies)}';
  @override
  String sendCopies(int count) => 'Pošalji ${_copiesToSend(count)}';
  @override
  String sendToNamed(String name) => 'Pošalji na $name';
  @override
  String get checkRequired => 'Potrebna je provera';
  @override
  String get checkingNow => 'Proveravamo…';
  @override
  String planSend(int count) => 'Šaljemo $count';
  @override
  String planSkip(int count) => 'Preskačemo $count';
  @override
  String copiesCount(int count) =>
      '$count ${_slavic(count, 'kopija', 'kopije', 'kopija')}';
  @override
  String get hasEverything => 'Sve je već tamo';
  @override
  String checkingFile(String name, int done, int total) =>
      'Proveravamo $name · $done od $total';
  @override
  String checkingOn(String name) => 'Proveravamo fajlove na $name…';
  @override
  String get checkingHint =>
      'Poredimo podatke o fajlovima i njihov sadržaj. Ništa nije poslato.';
  @override
  String couldntCheck(String name) => 'Nismo uspeli da proverimo $name';
  @override
  String couldntCheckCount(int count) =>
      'Nismo uspeli da proverimo ${files(count)}';
  @override
  String couldntCheckHelp(int count) =>
      'Pokušajte ponovo ili ${count == 1 ? 'ga' : 'ih'} uklonite iz izbora. '
      'Ništa nije poslato.';
  @override
  String differentNote(int count, int total, String name, String example) =>
      '${total == 1 ? 'Ime je isto kao kod fajla na $name' : 'Kod $count od njih ime je isto kao na $name'}, '
      'a sadržaj drugačiji. '
      '${count == 1 ? 'Čuva se' : 'Čuvaju se'} s brojem, na primer $example.';
  @override
  String offlineAtReview(String name) =>
      '$name nije na mreži. Proverićemo kad se poveže i preskočiti fajlove '
      'koje već ima.';
  @override
  String cannotCheck(String name, {bool folders = false}) =>
      '$name još ne može da proveri duplikate'
      '${folders ? ' i možda će sačuvati fajlove bez fascikli' : ''}. '
      'Ažurirajte File Syncer tamo. Fajlovi koje već ima biće sačuvani kao '
      'kopije s brojem.';
  @override
  String get fileChanged =>
      'Fajl se promenio. Proverili smo ponovo — pregledajte i pošaljite.';
  @override
  String get newFilesTitle => 'Novi fajlovi';
  @override
  String alreadyOnTitle(String names) => 'Već na $names';
  @override
  String sentBefore(int count) =>
      'Možda ste ${count == 1 ? 'ovaj fajl' : 'ove fajlove'} već slali. '
      'Sadržaj se potpuno poklapa.';
  @override
  String copyAs(String name) => 'Kopija: $name';
  @override
  String get backToReview => 'Nazad na pregled';
  @override
  String get editSelection => 'Izmeni izbor';
  @override
  String pickedCount(int count, String size) => 'Izabrano: $count · $size';
  @override
  String get clearSelection => 'Poništi izbor';
  @override
  String willCheckOn(List<String> names) {
    final where = switch (names.length) {
      1 => names.single,
      2 => 'oba uređaja',
      final n => '${_slavic(n, 'svih', 'sva', 'svih')} $n uređaja',
    };
    return 'File Syncer će pre slanja proveriti izabrane fajlove na $where.';
  }

  @override
  String reviewCount(int count) => 'Pregledaj ${files(count)}';
  @override
  String includeFile(String name) => 'Uključi $name';

  @override
  String skippedGroup(int count, String name) =>
      'Preskočeno · $count — već na $name';
  @override
  String get fileSkipped => 'Preskočen';
  @override
  String get copyMark => 'Kopija';
  @override
  String get briefNothingToSend => 'Nema šta da se šalje';
  @override
  String sentCount(int count) => 'Poslato: $count';
  @override
  String skippedCount(int count) => 'Preskočeno: $count';
  @override
  String copiesSaved(int count) =>
      '$count ${_slavic(count, 'kopija sačuvana', 'kopije sačuvane', 'kopija sačuvano')}';
  @override
  String get checkingDuplicates => 'Proveravamo duplikate…';
  @override
  String get transferDeclined => 'Prenos odbijen';
  @override
  String get nothingSentOrCopied => 'Ništa nije poslato ni kopirano.';
  @override
  String saveChecked(int fresh, int copies) => fresh > 0 && copies > 0
      ? 'Sačuvati ${newFiles(fresh)} i ${_copiesToSend(copies)}?'
      : copies > 0
      ? 'Sačuvati ${_copiesToSend(copies)}?'
      : 'Sačuvati ${newFiles(fresh)}?';
  @override
  String get numberedCopies => 'Kopije s brojem';
  @override
  String alreadyHereSkipped(int count) => 'Već ovde · preskočeno $count';
  @override
  String get originalsUnchanged =>
      'Vaši originalni fajlovi ostaće nepromenjeni.';
  @override
  String get accept => 'Prihvati';
  @override
  String savedOnly(int count) => 'Sačuvano: $count';
  @override
  String skippedHere(int count) => 'Već ovde: $count — preskočeno';

  @override
  String get reviewFiles => 'Pregled fajlova';
  @override
  String get perDevice => 'po uređaju';
  @override
  String moreFiles(int count) => 'i još $count';
  @override
  String get nothingSelected => 'Ništa nije izabrano';
  @override
  String get chooseMoreFiles => 'Izaberi druge fajlove';
  @override
  String get folderAndFiles => 'Fascikla i zasebni fajlovi';
  @override
  String get folderKind => 'Fascikla';
  @override
  String foldersCount(int count) =>
      '$count ${_slavic(count, 'fascikla', 'fascikle', 'fascikli')}';
  @override
  String get includesSubfolders => 'Sa potfasciklama';
  @override
  String get foldersAndFiles => 'Fascikle i zasebni fajlovi';
  @override
  String day(DateTime at) => _day(at, year: true);
  @override
  String get sortBy => 'Redosled';
  @override
  String sortChoice(ReviewSort by) => switch (by) {
    ReviewSort.original => 'Izvorni',
    ReviewSort.size => 'Veličina',
    ReviewSort.date => 'Datum',
  };
  @override
  String sortedAs(ReviewOrder order) => switch ((order.by, order.reversed)) {
    (ReviewSort.original, _) => 'Izvorni redosled',
    (ReviewSort.size, false) => 'Prvo najveći',
    (ReviewSort.size, true) => 'Prvo najmanji',
    (ReviewSort.date, false) => 'Prvo najnoviji',
    (ReviewSort.date, true) => 'Prvo najstariji',
  };
  @override
  String sendToCount(int devices) => devices <= 1
      ? 'Pošalji'
      : 'Pošalji na $devices '
            '${_slavic(devices, 'uređaj', 'uređaja', 'uređaja')}';
  @override
  String get paste => 'Nalepi';
  @override
  String get nothingToPaste => 'Nema šta da se nalepi.';
  @override
  String get clipboardRefused => 'Nije moguće pročitati klipbord.';
  @override
  String characters(int count) =>
      '$count ${_slavic(count, 'znak', 'znaka', 'znakova')}';
  @override
  String get textTooLongHere =>
      'Tekst je predugačak. Skratite ga da biste ga poslali.';
  @override
  String saveToFolder(String folder) => 'Sačuvaj u $folder';
  @override
  String get copiedText => 'Kopirano';
  @override
  String savedAs(String name) => 'Sačuvano kao $name';
  @override
  String get cantCopy => 'Kopiranje nije uspelo. Pokušajte ponovo.';
  @override
  String get composeTo => 'Za';
  @override
  String get message => 'Poruka';
  @override
  String get preparingTitle => 'Priprema fajlova';
  @override
  String get textTooLong =>
      'Tekst je predugačak. Otvorite „Tekst“, skratite ga i pokušajte '
      'ponovo.';
  @override
  String get wentWrong => 'Nešto nije u redu. Pokušajte ponovo.';
  @override
  String get chooseDeviceFirst => 'Izaberite primaoca da počnete slanje.';

  @override
  String get sendTo => 'Pošalji na';
  @override
  String get noDevices => 'Nema uređaja u blizini';
  @override
  String get cancel => 'Otkaži';
  @override
  String get sendFiles => 'Fajlovi';
  @override
  String get sendFolder => 'Fascikle';
  @override
  String get sendMedia => 'Mediji';
  @override
  String get sendTextButton => 'Tekst';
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
  String get appearance => 'Izgled';
  @override
  String get appearanceSystem => 'Sistem';
  @override
  String get appearanceLight => 'Svetlo';
  @override
  String get appearanceDark => 'Tamno';
  @override
  String get appearanceSystemNote =>
      'Prati svetli ili tamni režim ovog uređaja.';
  @override
  String get appearanceLightNote => 'Na ovom uređaju uvek svetli režim.';
  @override
  String get appearanceDarkNote => 'Na ovom uređaju uvek tamni režim.';
  @override
  String get switchToDark => 'Uključi tamni režim';
  @override
  String get switchToLight => 'Uključi svetli režim';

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
  String get showInFinder =>
      windows ? 'Prikaži u Exploreru' : 'Prikaži u Finderu';
  @override
  String get afterSaved => 'Nakon čuvanja';
  @override
  String get justNotify => 'Samo me obavesti';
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
  String get menuSettings => 'Podešavanja…';
  @override
  Map<String, String> get macMenu => const {
    'orderFrontStandardAboutPanel:': 'O aplikaciji File Syncer',
    'menu:Services': 'Usluge',
    'hide:': 'Sakrij File Syncer',
    'hideOtherApplications:': 'Sakrij ostale',
    'unhideAllApplications:': 'Prikaži sve',
    'terminate:': 'Izađi iz aplikacije File Syncer',
    'menu:Edit': 'Uređivanje',
    'undo:': 'Opozovi',
    'redo:': 'Ponovi',
    'cut:': 'Iseci',
    'copy:': 'Kopiraj',
    'paste:': 'Nalepi',
    'delete:': 'Obriši',
    'selectAll:': 'Izaberi sve',
    'menu:View': 'Prikaz',
    'menu:Window': 'Prozor',
    'performMiniaturize:': 'Umanji',
    'performZoom:': 'Zumiraj',
    'performClose:': 'Zatvori prozor',
    'arrangeInFront:': 'Sve u prvi plan',
    'menu:Help': 'Pomoć',
    'openHelp:': 'Pomoć za File Syncer',
  };
  @override
  String get menuQuit => 'Izađi';
  @override
  String get quitNote =>
      'Kada zatvorite prozor, File Syncer radi dalje: njegova ikonica '
      'ostaje pored sata. Izađite iz aplikacije da zaustavite prijem.';
  @override
  String get quitApp => 'Izađi iz aplikacije File Syncer';
  @override
  String get chooseFolderPrompt => 'Izaberi';
  @override
  String get chooseFolderMessage => 'Izaberite gde se čuvaju primljeni fajlovi';
  @override
  String get chooseFilesPrompt => 'Pošalji';
  @override
  String get chooseFilesMessage => 'Izaberite fajlove ili fascikle za slanje';
  @override
  String get dropToSend => 'Pustite fajlove ovde da ih pošaljete';
  @override
  String get dropInvite => 'Ili prevucite fajlove i fascikle u ovaj prozor';
  @override
  String get sendFolderMessage => 'Izaberite fasciklu za slanje';
  @override
  String get folderNothing => 'U toj fascikli nema fajlova za slanje.';
  @override
  String get nothingCopied =>
      'Nema šta da se nalepi. Prvo kopirajte fajlove, pa ih nalepite ovde.';

  @override
  String get settings => 'Podešavanja';
  @override
  String get backToHome => 'Na početni ekran';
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
  String get folderNotSavableText =>
      'Android dozvoljava da File Syncer čuva samo u fasciklama Download '
      'i Documents. Izaberite fasciklu unutar jedne od njih.';
  @override
  String get allowAccess => 'Dozvoli pristup fajlovima';
  @override
  String get phoneNote =>
      '${apple ?? 'Telefon'} prima fajlove samo dok je File Syncer otvoren '
      'na ekranu.';
  @override
  String get preparingFiles => 'Pripremamo izabrane fajlove…';
  @override
  String get filesFolder => 'Aplikacija Files › File Syncer';
  @override
  String sharedReady(int count) =>
      '${files(count)} '
      '${_slavic(count, 'spreman', 'spremna', 'spremno')} za slanje';
  @override
  String get sharedOneReady => 'Spreman za slanje';
  @override
  String get sharedTextReady => 'Tekst je spreman za slanje';
  @override
  String get cardsChoose => 'Prvo izaberite uređaj.';
  @override
  String get cardsBusy => 'Još možete poslati posle ovog slanja.';
  @override
  String get sharedChoose => 'Izaberite uređaje, pa dodirnite Pregledaj.';
  @override
  String get sharedChooseDesk => 'Izaberite uređaje, pa kliknite na Pregledaj.';
  @override
  String get sharedBusy =>
      'Drugo slanje je u toku. Pregled je moguć kada se završi.';
  @override
  String get sharedReview => 'Pregledaj';
  @override
  String get changeDevices => 'Promeni uređaje';
  @override
  String get sharedNotReadText =>
      'Aplikacija koja ih je podelila nije dozvolila da ih File Syncer '
      'pročita. Podelite ih ponovo ili ih izaberite preko „Fajlovi“.';
  @override
  String notRead(int count) => 'Nije pročitano: ${files(count)}';
  @override
  String get notReadText =>
      'Možda su u iCloud-u, a ne na uređaju. Povežite se na internet, '
      'otvorite ih u aplikaciji Photos, pa ih pošaljite ponovo.';
  @override
  String get folderNotRead => 'Folder nije pročitan';
  @override
  String get folderNotReadText =>
      'Možda je deo fajlova u iCloud-u, a ne na uređaju, ili nema dovoljno '
      'slobodnog prostora. Otvorite folder u aplikaciji Files, sačekajte '
      'da se preuzme, pa ga pošaljite ponovo.';
  @override
  String get phoneNoteBackground =>
      'Dok File Syncer može da prima fajlove, Android prikazuje '
      'obaveštenje.';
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
  String get firstDevice => 'Podesi moj prvi uređaj';
  @override
  String get firstDeviceHint =>
      'Izaberite ovo samo na jednom uređaju: na prvom.';
  @override
  String get joinMineHint =>
      'File Syncer je već na drugom uređaju? Unesite njegov kod ovde.';
  @override
  String get circleSetupText =>
      'Instalirajte File Syncer na svaki svoj uređaj i koristite isti '
      'Wi\u2011Fi. Povezujete ih jednom, pomoću šest cifara.';
  @override
  String get addDevice => 'Dodaj još jedan uređaj';
  @override
  String get addingText =>
      'Na novom uređaju izaberite „Pridruži se mojim uređajima“. Tamo '
      'unesite ovaj kod.';
  @override
  String addingOpenFor(Duration left) => 'Važi još ${clock(left)}';
  @override
  String get addingWaiting => 'Čeka se novi uređaj…';
  @override
  String get addingKeepOpen =>
      'Ostavite ovaj ekran otvoren i koristite istu Wi-Fi mrežu na '
      'oba uređaja.';
  @override
  String get connectedTitle => 'Povezano';
  @override
  String get connectedText =>
      'Sada možete slati fajlove i tekst između ovih uređaja.';
  @override
  String get expiredTitle => 'Kod je istekao';
  @override
  String get showNewCode => 'Prikaži novi kod';
  @override
  String get tooManyTitle => 'Previše pokušaja';
  @override
  String addedName(String name) => 'Dodato: $name';
  @override
  String get addingTooMany =>
      'Posle tri pogrešna pokušaja kod je zatvoren. Prikažite novi '
      'kod, pa pokušajte ponovo.';
  @override
  String get addingExpired =>
      'Pet minuta je isteklo. Počnite ponovo sa novim kodom.';
  @override
  String get addingStrangers =>
      'Pogrešni pokušaji mogu doći i od nekog drugog na ovoj Wi-Fi mreži.';
  @override
  String get joinText =>
      'Na uređaju koji već koristite otvorite Podešavanja → Uređaji → '
      'Dodaj još jedan uređaj. Prikazaće se šest cifara.';
  @override
  String get joinLooking => 'Traži se vaš drugi uređaj…';
  @override
  String get joinIncomplete => 'Unesite svih šest cifara.';
  @override
  String get joinLeaves =>
      'Pridruživanjem se ovaj uređaj odvaja od vaših sadašnjih '
      'uređaja.';
  @override
  String get codeHere => 'Ovde';
  @override
  String get codeOther => 'Drugi';
  @override
  String get addDeviceHint =>
      'Prikažite kod ovde. Unesite ga na novom uređaju.';
  @override
  String get joinMineCard => 'Uzmite kod sa drugog uređaja. Unesite ga ovde.';
  @override
  String get missingDevice => 'Nedostaje uređaj?';
  @override
  String get missingDeviceText => 'Proverite oba uređaja na istoj Wi-Fi mreži.';
  @override
  String get recoveryTitle => 'Šifrovanje i oporavak';
  @override
  String get recoveryText =>
      'Ključ koji štiti vaše fajlove i tekst dele samo vaši uređaji. '
      'Svaki podešen uređaj može da doda još jedan.';
  @override
  String get lostDevice => 'Izgubili ste uređaj?';
  @override
  String get lostDeviceText =>
      'Napravite novi ključ i dodajte samo uređaje koje još imate.';
  @override
  String get resetEncryption => 'Resetuj šifrovanje';
  @override
  String get resetTitle => 'Resetovati šifrovanje?';
  @override
  String get resetWarning =>
      'Ovaj uređaj će dobiti novi ključ. Slanja u toku će se '
      'zaustaviti. Svaki od ostalih uređaja moraćete ponovo da '
      'dodate.';
  @override
  String get newKeyTitle => 'Novi ključ je napravljen';
  @override
  String get newKeyText => 'Ponovo dodajte ostale uređaje, jedan po jedan.';
  @override
  String get rename => 'Preimenuj';
  @override
  String get renameTitle => 'Preimenuj ovaj uređaj';
  @override
  String get nameBlank => 'Prvo unesite ime.';
  @override
  String get tabSetup => 'Uređaji';
  @override
  String get tabReceiving => 'Prijem';
  @override
  String get tabApp => 'Aplikacija';
  @override
  String get settingsSections => 'Odeljci podešavanja';
  @override
  String get changeFolder => 'Promeni fasciklu';
  @override
  String get backgroundGroup => 'U pozadini';
  @override
  String get openInFiles => 'Otvori u aplikaciji Files';
  @override
  String get startAtLoginFailed =>
      'Pokretanje pri prijavi nije uključeno. Proverite da li sistem '
      'to dozvoljava, pa pokušajte ponovo.';
  @override
  String get privacyPolicy => 'Politika privatnosti';
  @override
  String get privacyPolicyOpens =>
      'Politika privatnosti, otvara se u pregledaču';
  @override
  String get privacyPolicyFailed =>
      'Pregledač nije otvoren. Politika je na ovoj adresi:';
  @override
  String get joinNoMatch => 'Kod se ne poklapa. Proverite drugi ekran.';
  @override
  String get joinNobody =>
      'Nijedan uređaj trenutno ne prikazuje kod. Otvorite „Dodaj još '
      'jedan uređaj“ na jednom od vaših uređaja.';
  @override
  String get joinFailed =>
      'Dodavanje ovog uređaja nije uspelo. Pokušajte ponovo.';
  @override
  String get joinNewDigits =>
      'Ovaj kod je isproban previše puta. Prikažite novi kod na '
      'drugom uređaju, pa pokušajte ponovo.';

  @override
  String get joinMine => 'Pridruži se mojim uređajima';
  @override
  String get joinButton => 'Pridruži se';
  @override
  String get outdatedHint => 'ažurirajte tamo File Syncer';
  @override
  String stoppedNewKey(int sent, int total) => sent == 0
      ? 'Zaustavljeno: ovaj uređaj ima novi ključ.'
      : 'Zaustavljeno: ovaj uređaj ima novi ključ. Poslato $sent od $total.';

  @override
  String get noDevicesHelp => 'Otvorite File Syncer na istoj Wi-Fi mreži.';
  @override
  String get noDevicesYet => 'Još nema uređaja';
  @override
  String get noDevicesYetHelp =>
      'Dodajte ovde svoj drugi uređaj. Šest cifara se unosi jednom.';
  @override
  String get alreadyAddedHelp =>
      'Već ste ga dodali? Otvorite File Syncer na njemu, na istoj Wi\u2011Fi '
      'mreži.';
  @override
  String get searchAgain => 'Pretraži ponovo';
  @override
  String selectedCount(int count) => 'Izabrano: $count';
  @override
  String get waitsForSelected => 'Uređaje van mreže čekamo do 10 minuta.';
  @override
  String sameNameId(String tail) => 'ID se završava na $tail';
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
  String get waitingForApproval => 'Čeka se odobrenje';
  @override
  String get sendingStopped => 'Slanje je zaustavljeno';
  @override
  String get waitingForDevice => 'Čekanje uređaja';
  @override
  String get waitingForBusy => 'Uređaj je zauzet';
  @override
  String get waitingTurn => 'Čeka svoj red';
  @override
  String get sendingNow => 'Slanje';
  @override
  String get fileQueued => 'Na čekanju';
  @override
  String get textKind => 'Tekst';
  @override
  String get hide => 'Skloni';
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
      'Proverite da svi uređaji koriste istu Wi-Fi mrežu. Otvorite File '
      'Syncer na njima.';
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
  String get thisPhone => 'Ovaj ${apple ?? 'telefon'}';
  @override
  String get thisComputer => windows ? 'Ovaj računar' : 'Ovaj Mac';
  @override
  String get nameHint => 'Ovo ime vide vaši drugi uređaji.';
  @override
  String get sixDigitCode => 'Unesite taj kod ovde';
  @override
  String get accessTitle => 'Čuvanje primljenih fajlova';
  @override
  String get codeSetupTitle => 'Povežite svoje uređaje';
  @override
  String get done => 'Gotovo';
  @override
  String version(String number) => 'Verzija $number';
  @override
  String get updateToLatest => 'Proveri ažuriranja';
  @override
  String get preferences => 'Opcije';
  @override
  String get checkingForUpdate => 'Provera…';
  @override
  String get upToDate => 'Imate najnoviju verziju';
  @override
  String get cantCheckUpdate => 'Provera trenutno nije moguća';
  @override
  String get autoUpdate => 'Proveravaj automatski';
  @override
  String get updatingTitle => 'Ažuriranje aplikacije File Syncer';
  @override
  String get notUpdatedTitle => 'File Syncer nije ažuriran';
  @override
  String get updateOpensPage =>
      'Stranica za preuzimanje otvoriće se u pregledaču. Zamenite '
      'aplikaciju u fascikli Aplikacije, pa ponovo otvorite File Syncer.';
  @override
  String get updateNow => 'Ažuriraj sada';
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
  @override
  String get watchTutorial => 'Pogledaj kako radi';

  @override
  String get checkConnection => 'Proveri vezu';
  @override
  String get checkAgain => 'Proveri ponovo';
  @override
  String get checkReady => 'Ovaj uređaj je spreman';
  @override
  String get checkNotReady => 'Ovaj uređaj traži pažnju';
  @override
  String get checkLooking => 'Proveravam…';
  @override
  String get checkVpnOn =>
      'VPN je uključen. Isključite VPN na ovom uređaju, pa proverite ponovo.';
  @override
  String get checkVpnSeemsOn =>
      'Izgleda da je VPN uključen. Isključite VPN na ovom uređaju, pa proverite ponovo.';
  @override
  String get checkVpnContinue => 'VPN je isključen: nastavi';
  @override
  String get checkVpnOff => 'VPN nije uključen';
  @override
  String get checkHasAddress => 'Povezan na Wi-Fi ili kabl';
  @override
  String get checkNoAddress => 'Nije povezan na Wi-Fi ili kabl';
  @override
  String get checkNoAddressHelp =>
      'Povežite ovaj uređaj na isti Wi-Fi kao i drugi. Samo mobilni internet nije dovoljan.';
  @override
  String get checkSetUp => 'Podešen i spreman za prijem';
  @override
  String get checkNotSetUp => 'Još nije podešen';
  @override
  String get checkNotSetUpHelp =>
      'Prvo podesite File Syncer na ovom uređaju. Do tada mu drugi uređaji ne mogu slati.';
  @override
  String get checkNotListening => 'Trenutno ne može da prima';
  @override
  String get checkNotListeningHelp =>
      'Zatvorite File Syncer i otvorite ga ponovo. Ako ne pomogne, ponovo pokrenite ovaj uređaj.';
  @override
  String get checkHears => 'Čuje druge uređaje sa File Syncer-om';
  @override
  String get checkHearsNone => 'Ne čuje druge uređaje sa File Syncer-om';
  @override
  String get checkHearsNoneHelp =>
      'Otvorite File Syncer na drugom uređaju i držite ga na ekranu, na istom Wi-Fi-ju.';
  @override
  String get checkHearsNoneApple =>
      'Proverite i da File Syncer sme da traži uređaje u lokalnoj mreži: Podešavanja, Privatnost i bezbednost, Lokalna mreža.';
  @override
  String get checkHearsNoneWindows =>
      'Proverite i Windows zaštitni zid: File Syncer mora biti dozvoljen na privatnim mrežama.';
  @override
  String get checkStillListening => 'Još slušam…';
  @override
  String get checkPictures => 'Da li se slike poklapaju?';
  @override
  String get checkPicturesHelp =>
      'Otvorite „Proveri vezu“ na drugom uređaju. Uporedite sve tri '
      'slike redom.';
  @override
  String get checkMatch => 'Iste su';
  @override
  String get checkDiffer => 'Razlikuju se';
  @override
  String get checkMatched =>
      'Ovi uređaji su na istoj mreži i čuju jedan drugog.';
  @override
  String get checkMatchedMore =>
      'Ako nekog i dalje nema u aplikaciji, spisak ispod kaže zašto.';
  @override
  String get checkDiffered =>
      'Ovi uređaji se ne čuju. Mogući uzroci, od najverovatnijeg:';
  @override
  String get checkCauseNetworks =>
      'Na različitim su Wi-Fi mrežama. I mreža za goste je druga mreža, a dva rutera mogu da dele iste adrese.';
  @override
  String get checkCauseIsolation =>
      'Ruter razdvaja uređaje. U njegovim podešavanjima to se zove „izolacija klijenata“ ili „AP isolation“.';
  @override
  String get checkCauseFirewall =>
      'Zaštitni zid na računaru blokira File Syncer.';
  @override
  String get checkCauseAsleep =>
      'File Syncer je zatvoren ili spava na drugom uređaju.';
  @override
  String get checkOnNetwork => 'Na ovoj mreži';
  @override
  String get checkNobody =>
      'Ne čuje se nijedan drugi uređaj sa File Syncer-om.';
  @override
  String get checkYours => 'Vaš';
  @override
  String get checkNotAdded => 'Nije dodat';
  @override
  String get checkNotAddedHelp =>
      'Nije dodat: File Syncer je na tom uređaju, ali on nije povezan sa '
      'vašima. Ako je vaš, dodajte ga ovde.';
  @override
  String get checkKindNotSetUp => 'Nije podešen';
  @override
  String get checkVersion1 => 'Verzija 1: ažurirajte tamo File Syncer';
  @override
  String get copyReport => 'Kopiraj izveštaj';
  @override
  String get reportTitle => 'Kopirati izveštaj o vezi?';
  @override
  String get reportNote =>
      'Izveštaj sadrži nazive uređaja, lokalne adrese i nedavne '
      'događaje veze. Ne sadrži kodove, ključeve, nazive fajlova ni '
      'poslati tekst.';
  @override
  String get reportCopied => 'Izveštaj je kopiran';
  @override
  String get fruitApple => 'jabuka';
  @override
  String get fruitBanana => 'banana';
  @override
  String get fruitGrapes => 'grožđe';
  @override
  String get fruitOrange => 'pomorandža';
  @override
  String get fruitLemon => 'limun';
  @override
  String get fruitWatermelon => 'lubenica';
  @override
  String get fruitStrawberry => 'jagoda';
  @override
  String get fruitCherries => 'trešnje';
  @override
  String get fruitPineapple => 'ananas';
  @override
  String get fruitKiwi => 'kivi';
  @override
  String get fruitPear => 'kruška';
  @override
  String get fruitPeach => 'breskva';
  @override
  String get tutorialTitle => 'Kako se koristi File Syncer';
  @override
  String get tutorialSteps => 'Koraci';
  @override
  String get tutorialSoundOn => 'Uključi zvuk';
  @override
  String get tutorialSoundOff => 'Isključi zvuk';
  @override
  String get tutorialCaptionsOn => 'Prikaži titlove';
  @override
  String get tutorialCaptionsOff => 'Sakrij titlove';
  @override
  String get tutorialPosition => 'Mesto u videu';
  @override
  String get play => 'Pusti';
  @override
  String get pause => 'Pauziraj';
  @override
  String get tutorialFailed =>
      'Ovaj video ne može da se pusti na ovom uređaju.';

  @override
  String get nextSend => 'Sledeće slanje';
  @override
  String get clearAll => 'Poništi sve';
  @override
  String get online => 'Na mreži';
  @override
  String get offline => 'Van mreže';
  @override
  String lastSeen(String ago) => 'Viđen $ago';

  static const _months = [
    'jan', 'feb', 'mar', 'apr', 'maj', 'jun', //
    'jul', 'avg', 'sep', 'okt', 'nov', 'dec',
  ];

  String _day(DateTime at, {required bool year}) =>
      '${at.day}. ${_months[at.month - 1]}${year ? ' ${at.year}.' : ''}';

  @override
  String seenShort(SeenAgo ago, {required DateTime now}) => switch (ago.unit) {
    SeenUnit.justNow => 'upravo',
    SeenUnit.minutes => 'pre ${ago.count} min',
    SeenUnit.hours => 'pre ${ago.count} h',
    SeenUnit.days => 'pre ${ago.count} d',
    SeenUnit.date => _day(
      ago.date!.toLocal(),
      year: ago.date!.toLocal().year != now.toLocal().year,
    ),
  };
  @override
  String seenLong(SeenAgo ago, {required DateTime now}) {
    final n = ago.count;
    return switch (ago.unit) {
      SeenUnit.minutes => 'pre $n ${_slavic(n, 'minut', 'minuta', 'minuta')}',
      SeenUnit.hours => 'pre $n ${_slavic(n, 'sat', 'sata', 'sati')}',
      SeenUnit.days => 'pre $n ${_slavic(n, 'dan', 'dana', 'dana')}',
      _ => seenShort(ago, now: now),
    };
  }

  @override
  String seenExact(DateTime at) =>
      '${_day(at, year: true)} ${_two(at.hour)}:${_two(at.minute)}';
  @override
  String get tapToSelect => 'Izaberite uređaje';
  @override
  String devicesCount(int online, int offline) =>
      '$online na mreži${offline > 0 ? ' · $offline van mreže' : ''}';
  @override
  String onlineCount(int count) => '$count na mreži';
  @override
  String offlineCount(int count) => '$count van mreže';
  @override
  String seenTile(SeenAgo ago, {required DateTime now}) => switch (ago.unit) {
    SeenUnit.hours || SeenUnit.days => seenLong(ago, now: now),
    _ => seenShort(ago, now: now),
  };
  @override
  String get deviceType => 'Vrsta uređaja';
  @override
  String get typePhone => 'Telefon';
  @override
  String get typeTablet => 'Tablet';
  @override
  String get typePc => 'Računar';
  @override
  String get typeUnknown => 'Uređaj';
  @override
  String deviceTypeText(String name) =>
      'Izaberite kako se $name prikazuje na vašim drugim uređajima preko '
      'Wi-Fi mreže.';
  @override
  String get onOtherDevices => 'Na vašim drugim uređajima';
  @override
  String rangeOf(int from, int to, int total) => '$from–$to od $total';
  @override
  String get showMoreDevices => 'Prikaži još uređaja';
  @override
  String get searchingShort => 'Pretraga';
  @override
  String get whatToSend => 'Šta poslati';
  @override
  String sendingTo(String name) => 'Slanje na $name';
  @override
  String sendingTextTo(String name) => 'Slanje teksta na $name';
  @override
  String receivingFrom(String name) => 'Prijem od $name';
  @override
  String bytesLeft(int bytes) => 'još ${size(bytes)}';
  @override
  String etaShort(Duration left) => switch (_eta(left)) {
    (0, 0, final s) => '~$s s',
    (0, final m, _) => '~$m min',
    (final h, 0, _) => '~$h h',
    (final h, final m, _) => '~$h h $m min',
  };
  @override
  String moreDevices(int count) =>
      'još $count ${_slavic(count, 'uređaj', 'uređaja', 'uređaja')}';
  @override
  String get textMessage => 'Tekstualna poruka';
  @override
  String needsToAccept(String name) => 'Potvrdite na uređaju $name';
  @override
  String waitingFor(String names) => 'Čeka se: $names';
  @override
  String leftToReconnect(String clock) => 'Čekamo još $clock';
  @override
  String busyLeft(String clock) => 'Zauzet · čekamo još $clock';
  @override
  String get deliveryIncomplete => 'Nije sve isporučeno';
  @override
  String unsentReview(int count) => 'Neposlato: $count · Pregledaj';
  @override
  String get textUnsentReview => 'Tekst nije poslat · Pregledaj';
  @override
  String viewAllTransfers(int count) => 'Svi prenosi: $count';
  @override
  String get stopWaitingTitle => 'Prestati sa čekanjem?';
  @override
  String stopWaitingText(String names) =>
      'Ono što čeka uređaje ($names) neće biti poslato.';
  @override
  String get sendingTitle => 'Slanje';
  @override
  String get receivingTitle => 'Prijem';
  @override
  String get timedOut => 'Vreme je isteklo';
  @override
  String deviceCount(int count) =>
      '$count ${_slavic(count, 'uređaj', 'uređaja', 'uređaja')}';
  @override
  String sendingPercent(String percent) => 'Slanje · $percent';
  @override
  String get needsApproval => 'Čeka odobrenje';
  @override
  String notSentCount(int count) => 'Neposlato: $count';
  @override
  String toDevice(String name) => 'Na $name';
  @override
  String deliveredTo(String name) => 'Isporučeno na $name';
  @override
  String openAppOn(String name) => 'Otvorite File Syncer na uređaju $name.';
  @override
  String busyNow(String name) => '$name: u toku je drugi prenos.';
  @override
  String get sameWifiVpn =>
      'Povežite oba uređaja na isti Wi-Fi. VPN može da sakrije ovaj uređaj.';
  @override
  String needsToAcceptFiles(String name) =>
      'Na uređaju $name treba prihvatiti fajlove.';
  @override
  String get startsAfterCurrent => 'Počinje posle trenutnog uređaja.';
  @override
  String get didNotReturn => 'Uređaj se nije vratio na vreme.';
  @override
  String get followCurrent => 'Prati trenutni prenos';
  @override
  String timeLeftLine(Duration left) => _sentence(timeLeft(left));
  @override
  String get textKept =>
      'Tekst je sačuvan. Otvorite „$sendTextButton“ da ga pošaljete ponovo.';
  @override
  String sendingNowCount(int count) => 'Šalje se · $count';
  @override
  String receivingNowCount(int count) => 'Prima se · $count';
  @override
  String upNextCount(int count) => 'Sledeće · $count';
  @override
  String sentGroup(int count) => 'Poslato · $count';
  @override
  String notSentGroup(int count) => 'Neposlato · $count';
  @override
  String savedGroup(int count) => 'Sačuvano · $count';
  @override
  String notReceivedGroup(int count) => 'Nije primljeno · $count';
  @override
  String goTo(String group) => 'Idi na: $group';
  @override
  String get largeAlone => 'Veliki fajlovi se prenose jedan po jedan.';
  @override
  String get fileNotSaved => 'Nije sačuvan';
  @override
  String get stopSendingTitle => 'Zaustaviti slanje?';
  @override
  String get stopSendingText =>
      'Slanje se zaustavlja za sve preostale uređaje. Već isporučeni '
      'fajlovi ostaju na tim uređajima. Nepotpuni fajlovi se odbacuju.';
  @override
  String get stopSendingTextOfText =>
      'Slanje se zaustavlja za sve preostale uređaje. Ono što je već '
      'isporučeno ostaje tamo.';
  @override
  String get keepSending => 'Nastavi slanje';
  @override
  String get stopReceivingTitle => 'Zaustaviti prijem?';
  @override
  String stopReceivingText(String name) =>
      'Preostali fajlovi sa uređaja $name neće biti primljeni. Već sačuvani '
      'fajlovi ostaju ovde. Nepotpuni fajlovi se odbacuju.';
  @override
  String get keepReceiving => 'Nastavi prijem';
  @override
  String savedIn(String folder) => 'Sačuvano u $folder';
  @override
  String notSentNamed(String name) => 'Nije poslato: $name';
  @override
  String notSavedNamed(String name) => 'Nije sačuvano: $name';
  @override
  String get transfersTabs => 'Prenosi';

  @override
  String get resend => 'Pošalji ponovo';

  @override
  String get resendAllUnsent => 'Pošalji sve neposlato';

  @override
  String get resendOneTitle => 'Poslati ovaj fajl ponovo?';

  @override
  String get resendAllTitle => 'Poslati ponovo sve neposlate fajlove?';

  @override
  String get resendText =>
      'Biće poslati samo ovi fajlovi. Isporučene kopije ostaju kakve jesu.';

  @override
  String resendFileTo(String file, String device) =>
      'Pošalji ponovo: $file na $device';

  @override
  String get resendingTitle => 'Ponovno slanje';

  @override
  String resendingPercent(String percent) => 'Ponovo · $percent';

  @override
  String resendingTo(String name) => 'Ponovno slanje na $name';

  @override
  String get needsAttention => 'Traži pažnju';

  @override
  String resendLost(String names) =>
      'Više ne može da se pročita na ovom uređaju: $names. Izaberite ponovo da biste poslali.';

  @override
  String resendLostCopy(String names) =>
      'Kopija napravljena za slanje više nije na ovom uređaju: $names. Izaberite ponovo da biste poslali.';

  @override
  String mayLoseFolders(String names) =>
      '$names: fajlovi će možda biti sačuvani bez fascikli. Ažurirajte File Syncer tamo da bi fascikle ostale.';

  @override
  String get updateAvailable => 'Dostupno ažuriranje';

  @override
  String updateFromTo(String current, String next) =>
      'File Syncer $current → $next';

  @override
  String whatsNewIn(String number) => 'Šta je novo u $number';

  @override
  String alsoIncludedIn(String number) => 'Uključeno i iz $number';

  @override
  String get openDownloadPage => 'Otvori stranicu za preuzimanje';

  @override
  String get later => 'Kasnije';

  @override
  String get dismissUpdate => 'Zatvori ažuriranje';

  @override
  String get readyToInstall => 'Spremno za instalaciju';

  @override
  String get upToDateTitle => 'Aplikacija je ažurirana';

  @override
  String versionInstalled(String number) =>
      'File Syncer $number je instaliran.';

  @override
  String get help => 'Pomoć';

  @override
  String get helpConnectTitle => 'Povežite svoje uređaje';

  @override
  String get helpConnectText =>
      'Povežite oba uređaja na isti Wi-Fi. Na prvom otvorite $settings → $tabSetup → $addDevice. Na novom izaberite „$joinMine“ na prvom ekranu.';

  @override
  String get helpChooseTitle => 'Izaberite ko dobija kopiju';

  @override
  String get helpChooseText =>
      'U delu „$sendTo“ izaberite jedan ili više uređaja. Zelena tačka znači da je uređaj na mreži, a crveni prsten da nije.';

  @override
  String get helpPickTitle => 'Izaberite šta šaljete';

  @override
  String helpPickText(
    String cards, {
    required bool media,
    required bool recent,
  }) => [
    'Izaberite: $cards.',
    if (recent) '„$recentTitle“ prikazuju najnovije fajlove svih vrsta.',
    if (media) '„$sendMedia“ otvara fotografije i video-snimke.',
  ].join(' ');

  @override
  String get helpReviewTitle => 'Pregledajte i pošaljite';

  @override
  String helpReviewText({required bool desktop}) =>
      'Proverite nazive, pa pritisnite „${sendToCount(1)}“. Pritisnite „$hide“ da nastavite rad. Za povratak pritisnite traku prenosa na početnom ekranu.';

  @override
  String reorderHint({required bool touch}) => touch
      ? 'Zadržite pa prevucite da zamenite mesta uređajima'
      : 'Prevucite da zamenite mesta uređajima';

  @override
  String get reorderDevices => 'Promeni redosled uređaja';

  @override
  String get dropOnAnother => 'Prevucite na drugi uređaj';

  @override
  String swapWith(String name) => 'Zameni mesto sa uređajem $name';

  @override
  String get chooseToMove => 'Izaberite uređaj koji želite da premestite.';

  @override
  String swapWhich(String name) =>
      'Sa kojim uređajem želite da zamenite mesto uređaju $name?';

  @override
  String orderSaved(String name) => 'Redosled je sačuvan na uređaju $name.';

  @override
  String get undo => 'Opozovi';

  @override
  String get orderNotSaved => 'Redosled nije sačuvan.';

  @override
  String get retry => 'Pokušaj ponovo';

  @override
  String get dismiss => 'Zatvori';

  @override
  String positionOf(int place, int count) => '$place od $count';

  @override
  String swappedPlaces(String a, int placeA, String b, int placeB, int count) =>
      '$a i $b su zamenili mesta. $a je sada $placeA od $count, $b je $placeB od $count.';

  @override
  String get moveCancelled => 'Premeštanje je otkazano.';

  @override
  String get moveEarlier => 'Zameni mesto sa prethodnim uređajem';

  @override
  String get moveLater => 'Zameni mesto sa sledećim uređajem';

  @override
  String get helpArrangeTitle => 'Rasporedite uređaje';

  @override
  String helpArrangeText({required bool touch}) => touch
      ? 'Zadržite uređaj dok se ne podigne, pa ga prevucite na drugi: zameniće mesta. Redosled ostaje na ovom uređaju.'
      : 'Prevucite uređaj na drugi: zameniće mesta. Redosled ostaje na ovom uređaju.';

  @override
  String helpArrangeTap({required bool touch}) =>
      'Lakše vam je da pritiskate? Izaberite „$reorderDevices“, pa pritisnite dva uređaja. Izabrani primaoci ostaju izabrani.';

  // Auto-sync folders.

  @override
  String get syncHowTitle => 'Kako radi automatsko kopiranje';
  @override
  List<String> get syncHowSending => [
    'Birate fasciklu na ovom uređaju i uređaje koji dobijaju njenu kopiju. Možete podesiti više fascikli.',
    'Svaki uređaj se pita jednom: „$syncAllowTitle“ Posle potvrde novi fajlovi sami idu tamo.',
    'Ostaje podešeno dok ga ne zaustavite, i posle ponovnog pokretanja aplikacije ili uređaja.',
    'Radi dok je File Syncer pokrenut na oba uređaja, na istoj Wi-Fi mreži. Uređaj koji nije bio tu dobija sve kad se vrati.',
    '„$syncNewOnly“ preskače ono što je već u fascikli. „$syncExistingAndNew“ jednom kopira i to.',
    'Kopira se u jednom smeru. Ako ovde obrišete ili izmenite fajl, na drugom uređaju se ništa ne menja. Tamo se ništa ne zamenjuje, a fajl koji je već tamo se preskače.',
    'Ovde ga u svakom trenutku možete pauzirati ili zaustaviti. Kopirani fajlovi ostaju.',
  ];
  @override
  List<String> syncHowReceiving({required bool phone}) {
    final message = windows || apple != null
        ? 'poruku u aplikaciji File Syncer'
        : 'obaveštenje';
    return [
      'Drugi vaš uređaj jednom pita da li sme da kopira fasciklu ovde. Kad dozvolite, njegovi novi fajlovi se čuvaju bez novog pitanja.',
      apple != null
          ? 'Čuvaju se u posebnoj fascikli, u fascikli File Syncer u aplikaciji Files.'
          : 'Čuvaju se u posebnoj fascikli unutar fascikle za fajlove. Možete izabrati drugo mesto.',
      'Dozvola važi samo za tu fasciklu sa tog uređaja. Za fajlove poslate ručno i dalje važi „$askMeFirst“.',
      phone
          ? '„$syncAfterArrive“ određuje da li dobijate $message ili sve prolazi tiho.'
          : '„$syncAfterArrive“ određuje da li dobijate $message, da li se otvara fascikla ili sve prolazi tiho.',
      '${apple != null ? 'Radi dok je File Syncer otvoren ovde.' : 'Radi dok je File Syncer pokrenut ovde.'} Ovde se ništa ne zamenjuje i ne briše, ni kad se fajlovi obrišu na drugom uređaju.',
      'Prijem možete zaustaviti u svakom trenutku. Sačuvani fajlovi ostaju.',
    ];
  }

  @override
  String get syncTitle => 'Automatsko kopiranje fascikli';
  @override
  String get syncNewTitle => 'Nova fascikla za kopiranje';
  @override
  String get syncRowHint => 'Novi fajlovi se sami kopiraju na vaše uređaje.';
  @override
  List<(String, String)> get syncSteps => const [
    ('Izaberite fasciklu', 'Na primer, snimke ekrana ili kameru.'),
    ('Izaberite uređaje', 'Svaki se pita jednom.'),
    (
      'Novi fajlovi se sami kopiraju',
      'Kad su oba uređaja na istoj Wi\u2011Fi mreži.',
    ),
  ];
  @override
  List<(String, String)> get keepRunningSteps => const [
    (
      'Otvorite „Pokretanje aplikacija“',
      'U podešavanjima telefona: Aplikacije → Pokretanje aplikacija.',
    ),
    ('Pronađite File Syncer', 'Isključite automatsko upravljanje.'),
    (
      'Ostavite uključena sva tri prekidača',
      'Automatsko pokretanje, sekundarno pokretanje i rad u pozadini. Zatim dodirnite OK.',
    ),
  ];
  @override
  String get syncHomeSetUp => 'Podesite automatsko kopiranje';
  @override
  String syncHomeLine(String standing) => 'Automatsko kopiranje: $standing';
  @override
  String get syncReceiveOnly =>
      '${apple ?? 'Ovaj uređaj'} može da prima fascikle za automatsko kopiranje, ali ne može da bude izvor.';
  @override
  String syncFolders(int count) =>
      '$count ${_slavic(count, 'fascikla', 'fascikle', 'fascikli')}';
  @override
  String get syncActive => 'Aktivno';
  @override
  String get syncPaused => 'Pauzirano';
  @override
  String get syncPending => 'Na čekanju';
  @override
  String get syncNeedsAttention => 'Traži pažnju';
  @override
  String get syncUpToDate => 'Ažurno';
  @override
  String get syncSyncing => 'Kopira se';
  @override
  String get syncStorageFull => 'Nema mesta';
  @override
  String get syncDeclinedPill => 'Odbijeno';
  @override
  String get syncStoppedPill => 'Zaustavljeno';
  @override
  String get syncWaitingPill => 'Čeka';
  @override
  String get syncCheckingPill => 'Provera';
  @override
  String get syncNeedsUpdate => 'Treba ažuriranje';
  @override
  String get syncFolderHeading => 'Fascikla';
  @override
  String get syncChooseFolder => 'Izaberi fasciklu';
  @override
  String get syncChooseFolderHint => 'Izaberite fasciklu iz koje se kopira.';
  @override
  String get syncNeedsFolder => 'Izaberite fasciklu da nastavite.';
  @override
  String get syncNeedsDevice => 'Izaberite bar jedan uređaj da nastavite.';
  @override
  String get syncFolderMessage => 'Izaberite fasciklu za automatsko kopiranje';
  @override
  String get syncChange => 'Promeni';
  @override
  String get syncWhatToCopy => 'Šta se kopira';
  @override
  String get syncNewOnly => 'Samo novi fajlovi';
  @override
  String syncNewOnlyHint(int count) => count == 0
      ? 'Fascikla je sada prazna.'
      : 'Preskoči ${files(count)} koji ${_slavic(count, 'je', 'su', 'su')} već ovde.';
  @override
  String get syncExistingAndNew => 'Postojeći i novi fajlovi';
  @override
  String syncExistingHint(int count, int bytes) => count == 0
      ? 'Sada nema šta da se kopira. Novi fajlovi se kopiraju kad se pojave.'
      : 'Kopiraj ${files(count)} (${size(bytes)}) sada, a nove fajlove kad se pojave.';
  @override
  String get syncCounting => 'Brojanje fajlova…';
  @override
  String get syncScanIncomplete =>
      'Deo fascikle nije mogao da se pročita. Fajlova može biti više nego što je izbrojano.';
  @override
  String get syncFolderUnreadable =>
      'Ova fascikla ne može da se pročita. Izaberite drugu.';
  @override
  String get syncIssueReceiving =>
      'U ovu fasciklu File Syncer čuva primljene fajlove. Izaberite drugu.';
  @override
  String get syncIssueIncoming =>
      'Ovde se čuva dolazna fascikla. Izaberite drugu.';
  @override
  String get syncIssueRule =>
      'Ova fascikla je unutar fascikle koja se već kopira, ili je sadrži.';
  @override
  String get syncIssueUnavailable =>
      'Automatsko kopiranje trenutno nije dostupno.';
  @override
  String syncIssueAnother(String name) =>
      'To je druga fascikla. Izaberite ponovo fasciklu „$name“.';
  @override
  String get syncCopyTo => 'Kopiraj na';
  @override
  String get syncChooseDevices => 'Izaberi uređaje';
  @override
  String get syncChooseDevicesHint => 'Jedan ili više uređaja';
  @override
  String get syncChangeDevices => 'Promeni uređaje';
  @override
  String get syncEditorNote =>
      'Kopije idu u jednom smeru, zajedno sa podfasciklama. Svaki uređaj odobrava jednom.';
  @override
  String get syncReview => 'Pregledaj automatsko kopiranje';
  @override
  String syncDone(int count) =>
      count == 0 ? 'Gotovo' : 'Gotovo · izabrano: $count';
  @override
  String get syncDevicesNote =>
      'Svaki uređaj odobrava jednom. Oni van mreže mogu da odobre kad se ponovo povežu.';
  @override
  String get syncNoDevices => 'Još nema uređaja. Prvo dodajte drugi uređaj.';
  @override
  String syncUpdateOn(String name) =>
      'Ažurirajte File Syncer na uređaju „$name“';
  @override
  String get syncUpdateText =>
      'Automatsko kopiranje tamo počinje posle ažuriranja.';
  @override
  String get syncWhenOnline => 'Kad bude na mreži';
  @override
  String get syncNewOnlyReview =>
      'Fajlovi koji su ovde bili pre podešavanja ostaju na ovom uređaju.';
  @override
  String syncExistingReview(int count, int bytes) => count == 0
      ? 'Prvo nema šta da se kopira. Novi fajlovi se kopiraju kad se pojave.'
      : 'Prvo ${files(count)} (${size(bytes)}), zatim novi fajlovi.';
  @override
  String get syncReviewNote =>
      'Posle odobrenja novi fajlovi se sami kopiraju na istoj Wi-Fi mreži. Isti fajlovi se preskaču. Brisanje fajla ovde nikad ne uklanja sačuvanu kopiju.';
  @override
  String get syncStart => 'Pokreni automatsko kopiranje';
  @override
  String get syncAddFolder => 'Dodaj fasciklu';
  @override
  String get syncSetUpFolder => 'Podesi fasciklu';
  @override
  String syncLastChecked(String ago) => 'Provereno $ago';
  @override
  String get syncNotChecked => 'Još nije provereno';
  @override
  String get syncCheckNow => 'Proveri sada';
  @override
  String get syncNewOnlyDetail =>
      'Od dana kada ste pokrenuli automatsko kopiranje.';
  @override
  String get syncExistingDetail =>
      'Raniji fajlovi se kopiraju jednom, zatim novi.';
  @override
  String get syncIncludeExisting => 'Uključi postojeće fajlove';
  @override
  String syncIncludeMeta(int count, int bytes) =>
      '${files(count)} · ${size(bytes)} · Jednom';
  @override
  String get syncIncludeTitle => 'Uključiti postojeće fajlove?';
  @override
  String syncExistingCount(int count, int bytes) =>
      '$count ${_slavic(count, 'postojeći fajl', 'postojeća fajla', 'postojećih fajlova')} · ${size(bytes)}';
  @override
  String get syncIncludeText =>
      'Kopiraj ove ranije fajlove jednom. Preskoči iste.';
  @override
  String get syncIncludeNote =>
      'Svaki uređaj posebno odobrava ovo jednokratno kopiranje. Novi fajlovi se i dalje kopiraju.';
  @override
  String syncIncludeAction(int count) => 'Uključi ${files(count)}';
  @override
  String get syncNothingToInclude =>
      'Nema više ranijih fajlova za uključivanje.';
  @override
  String syncFilesSaved(int count) =>
      '${_slavic(count, 'Sačuvan', 'Sačuvana', 'Sačuvano')} ${files(count)}';
  @override
  String syncAlreadyThere(int count) => 'već tamo: $count';
  @override
  String syncFilesWaiting(int count) =>
      '${files(count)} ${_slavic(count, 'čeka', 'čekaju', 'čeka')}';
  @override
  String syncCopyingFiles(int count) => 'Kopira se ${files(count)}…';
  @override
  String get syncApproveWhenOnline => 'Odobriće kad bude na mreži';
  @override
  String get syncChecksStopped => 'Provere su zaustavljene';
  @override
  String get syncDeclinedLine => 'Tamo odbijeno';
  @override
  String get syncStoppedLine => 'Tamo je prijem zaustavljen';
  @override
  String get syncEarlierAsked => 'Raniji fajlovi čekaju odobrenje';
  @override
  String get syncEarlierDeclined => 'Raniji fajlovi odbijeni';
  @override
  String get syncNothingYet => 'Još ništa nije kopirano';
  @override
  String syncUnreadable(int count) => 'Nije uspelo kopiranje: ${files(count)}';
  @override
  String get syncLookingIn => 'Fascikla se pregleda…';
  @override
  String get syncAllUpToDate => 'Svi povezani uređaji su ažurni';
  @override
  String get syncAllUpToDateText => 'Novi fajlovi će se sami kopirati.';
  @override
  String syncApproveOn(String name) => 'Odobrite na uređaju „$name“';
  @override
  String get syncApproveText =>
      'Otvorite tamo File Syncer i jednom dozvolite ovu fasciklu.';
  @override
  String get syncCopyingTitle => 'Fajlovi se kopiraju';
  @override
  String get syncCopyingText => 'Možete napustiti ovaj ekran dok se kopiraju.';
  @override
  String get syncPausedTitle => 'Automatsko kopiranje je pauzirano';
  @override
  String syncPausedText(String folder) =>
      'Nastavite da bi se kopirali fajlovi koji su još u fascikli „$folder“.';
  @override
  String get syncAccessLost => 'Pristup fascikli je izgubljen';
  @override
  String get syncFolderGone => 'Fascikla nije pronađena';
  @override
  String get syncAccessText =>
      'Izaberite istu fasciklu da biste nastavili. Sačuvani fajlovi su bezbedni.';
  @override
  String syncFreeUp(String name) => 'Oslobodite prostor na uređaju „$name“';
  @override
  String get syncFreeUpText => 'Ostali uređaji i dalje primaju fajlove.';
  @override
  String get syncCatchUp => 'Otvorite File Syncer da sustigne';
  @override
  String get syncCatchUpText =>
      'Automatsko kopiranje radi dok je File Syncer pokrenut. Posle pauze otvorite ga i novi fajlovi će se kopirati.';
  @override
  String get syncStoppedTitle => 'Automatsko kopiranje je zaustavljeno';
  @override
  String get syncStoppedText =>
      'Fajlovi već sačuvani na vašim uređajima ostaju na mestu.';
  @override
  String syncDeclinedOn(String name) => 'Uređaj „$name“ je odbio ovu fasciklu';
  @override
  String syncStoppedOn(String name) =>
      'Uređaj „$name“ je zaustavio prijem ove fascikle';
  @override
  String get syncAskAgainText =>
      'Na njega se ništa ne kopira. Možete pitati ponovo.';
  @override
  String get syncPause => 'Pauziraj';
  @override
  String get syncResume => 'Nastavi';
  @override
  String get syncTryAgain => 'Pokušaj ponovo';
  @override
  String get syncChooseAgain => 'Izaberi fasciklu ponovo';
  @override
  String get syncFolderEmpty => 'U ovoj fascikli se ne vide fajlovi';
  @override
  String get syncFolderEmptyText =>
      'Ranije je ovde bilo fajlova. Ako su i dalje tu, ponovo pokrenite telefon, pa dodirnite „Proveri sada“.';
  @override
  String get syncFolderIsEmpty => 'Fascikla je prazna';
  @override
  String get syncAskAgain => 'Pitaj ponovo';
  @override
  String get syncAddDevice => 'Dodaj uređaj';
  @override
  String get syncRemoveDevice => 'Ne kopiraj više na ovaj uređaj';
  @override
  String syncRemoveTitle(String name) => 'Ne kopirati više na uređaj „$name“?';
  @override
  String get syncRemoveText =>
      'Fajlovi već sačuvani tamo ostaju na mestu. Ostali uređaji i dalje primaju.';
  @override
  String get syncRemoveAction => 'Ne kopiraj';
  @override
  String get syncStopTitle => 'Zaustaviti automatsko kopiranje?';
  @override
  String get syncStopHead => 'Novi fajlovi ostaju ovde';
  @override
  String get syncStopText =>
      'Kopije na čekanju biće otkazane. Fajlovi već sačuvani na vašim uređajima ostaju tamo.';
  @override
  String get syncStopAction => 'Zaustavi';
  @override
  String get syncLostTitle => 'Podesite fascikle ponovo';
  @override
  String get syncLostText =>
      'File Syncer nije mogao da pročita spisak fascikli za automatsko kopiranje. Ništa se ne kopira dok ih ponovo ne podesite.';
  @override
  String get syncGotIt => 'U redu';
  @override
  String get syncSuspendedTitle => 'Automatsko kopiranje je na čekanju';
  @override
  String get syncSuspendedText =>
      'File Syncer nije mogao da zapiše dokle je stigao, pa se za sada ništa ne kopira.';
  @override
  String get syncIncomingTitle => 'Dolazne fascikle';
  @override
  String get syncIncomingHint => 'Šta se dešava kad fajlovi stignu.';
  @override
  String get syncHeading => 'Automatsko kopiranje';
  @override
  String syncRequestsWaiting(int count) =>
      '$count ${_slavic(count, 'zahtev čeka', 'zahteva čekaju', 'zahteva čeka')}';
  @override
  String get syncRequests => 'Zahtevi';
  @override
  String get syncReviewRequest => 'Pregledaj';
  @override
  String get syncIncomingEmpty =>
      'Nijedan uređaj još nije tražio da ovde kopira fasciklu.';
  @override
  String get syncIncomingEmptyText =>
      'Podesite to na uređaju na kom je fascikla: Podešavanja, Uređaji, Automatsko kopiranje fascikli.';
  @override
  String get syncAllowTitle => 'Dozvoliti automatsko kopiranje?';
  @override
  String syncAllowLead(String name) =>
      'Uređaj „$name“ želi da sam kopira fajlove na ovaj uređaj.';
  @override
  String syncFolderOn(String folder, String name) =>
      '$folder na uređaju „$name“';
  @override
  String syncAllowMetaAll(int count, int bytes) =>
      '${files(count)} · ${size(bytes)} i novi fajlovi · Sa podfasciklama';
  @override
  String get syncAllowMetaNew => 'Samo novi fajlovi · Sa podfasciklama';
  @override
  String get syncSavedIn => 'Čuva se u';
  @override
  String get syncSaveTo => 'Sačuvaj u';
  @override
  String get syncAfterArrive => 'Kad fajlovi stignu';
  @override
  String get syncNotifyMe => 'Obavesti me';
  @override
  String get syncOpenFolder => 'Otvori fasciklu';
  @override
  String get syncSaveQuietly => 'Sačuvaj tiho';
  @override
  String get syncShowInApp => 'Prikaži u aplikaciji';
  @override
  String get syncNotifyHint => 'Jedno obaveštenje za svaku grupu fajlova.';
  @override
  String get syncOpenHint =>
      'Otvori fasciklu jednom posle svake grupe fajlova.';
  @override
  String get syncQuietHint =>
      'Sačuvaj bez obaveštenja i bez prozora. Broj ostaje ovde.';
  @override
  String get syncInAppHint =>
      'Poruka u aplikaciji File Syncer posle svake grupe fajlova.';
  @override
  String get syncNoticesOffHint =>
      'Obaveštenja za File Syncer su isključena u podešavanjima sistema. Poruke će se pojavljivati u samom File Synceru.';
  @override
  String get syncAllowNote =>
      'Budući fajlovi stižu bez pitanja svaki put. Prijem možete zaustaviti kad god želite. Sačuvane kopije ostaju ovde.';
  @override
  String get syncAllow => 'Dozvoli';
  @override
  String get syncEarlierTitle => 'Uključiti ranije fajlove?';
  @override
  String syncEarlierLead(String name) =>
      'Uređaj „$name“ želi da jednom kopira ranije fajlove.';
  @override
  String syncEarlierMeta(int count, int bytes) =>
      '${files(count)} · ${size(bytes)} · Jednom · Sa podfasciklama';
  @override
  String get syncNewKeep => 'Novi fajlovi se i dalje kopiraju';
  @override
  String get syncNewKeepText =>
      'Odbijanje ovog zahteva preskače samo ranije fajlove.';
  @override
  String get syncAllowOnce => 'Dozvoli jednom';
  @override
  String get syncOverlap =>
      'Iz te fascikle ovaj uređaj sam kopira fajlove. Izaberite drugu.';
  @override
  String get syncShowFiles => 'Prikaži fajlove';
  @override
  String get syncOnlyThisFolder => 'Samo za ovu fasciklu';
  @override
  String get syncStopReceivingHead => 'Zaustavi buduće kopije iz ove fascikle';
  @override
  String syncStopReceivingText(String device) =>
      'Fajlovi već sačuvani na uređaju „$device“ ostaju na mestu. Da počnete ponovo, odobrite novi zahtev.';
  @override
  String get syncRequestDeclined => 'Zahtev je odbijen';
  @override
  String get syncRequestDeclinedText =>
      'Fajlovi iz ove fascikle neće se kopirati.';
  @override
  String get syncReceivingStopped => 'Prijem je zaustavljen';
  @override
  String get syncReceivingStoppedText =>
      'Već sačuvani fajlovi ostaju na mestu. Da počnete ponovo, odobrite novi zahtev.';
  @override
  String syncEndedBy(String name) =>
      'Uređaj „$name“ je zaustavio ovo kopiranje';
  @override
  String get syncEndedText => 'Već sačuvani fajlovi ostaju na mestu.';
  @override
  String get syncRemoveFromList => 'Ukloni sa spiska';
  @override
  String get syncCannotSave => 'Fajlovi nisu mogli da se sačuvaju ovde';
  @override
  String get syncCannotSaveText =>
      'Oslobodite prostor ili izaberite drugu fasciklu.';
  @override
  String syncReceivingNow(int done, int count) => 'Primljeno $done od $count…';
  @override
  String get syncNoFilesYet => 'Još nema sačuvanih fajlova';
  @override
  String syncSavedTitle(int count) => syncFilesSaved(count);
  @override
  String syncSavedFrom(String from, String folder) =>
      '${fromDevice(from)} · $folder';
  @override
  String get syncShow => 'Prikaži';
  @override
  String syncCopyingTo(String folder, String name) =>
      '$folder se kopira na uređaj „$name“';
  @override
  String syncReceivingFolder(String folder, String name) =>
      '$folder stiže sa uređaja „$name“';
  @override
  String syncFilesOf(int done, int count) => '$done od ${files(count)}';
  @override
  String get syncThisFolder => 'Automatski kopiraj ovu fasciklu';
  @override
  String get syncThisFolderHint => 'Izaberite šta se samo kopira.';

  // Activity: the history of what was sent and received.
  @override
  String get activity => 'Istorija prenosa';
  @override
  String get backToSend => 'Na početni ekran';
  @override
  String get activityBackWord => 'Početna';
  @override
  String get activitySearchHint => 'Fajl, fascikla ili uređaj';
  @override
  String get activitySearchLabel => 'Pronađite fajl, fasciklu ili uređaj';
  @override
  String get clearSearch => 'Obriši pretragu';
  @override
  String get activityAll => 'Sve';
  @override
  String get activitySent => 'Poslato';
  @override
  String get activityReceived => 'Primljeno';
  @override
  String get activityDirection => 'Smer';
  @override
  String get filterActivity => 'Filter istorije';
  @override
  String get filterDevice => 'Uređaj';
  @override
  String get filterShow => 'Prikaži';
  @override
  String get allDevices => 'Svi uređaji';
  @override
  String activityCategory(ActivityCategory category) => switch (category) {
    ActivityCategory.all => 'Sve stavke',
    ActivityCategory.media => 'Fotografije i video',
    ActivityCategory.documents => 'Dokumenti',
    ActivityCategory.text => 'Tekst',
    ActivityCategory.folders => 'Fascikle',
    ActivityCategory.autoSync => 'Automatsko kopiranje',
    ActivityCategory.attention => 'Zahteva pažnju',
  };
  @override
  String get filterNote =>
      'Filteri važe za poslate i primljene prenose na ovom uređaju.';
  @override
  String get filterReset => 'Poništi';
  @override
  String get showActivity => 'Prikaži istoriju';
  @override
  String get filterClear => 'Obriši';
  @override
  String get clearFilters => 'Obriši filtere';
  @override
  String get activityToday => 'Danas';
  @override
  String get activityYesterday => 'Juče';
  @override
  String activityDate(DateTime day, {required bool year}) =>
      '${day.day}. ${const ['januar', 'februar', 'mart', 'april', 'maj', 'jun', 'jul', 'avgust', 'septembar', 'oktobar', 'novembar', 'decembar'][day.month - 1]}${year ? ' ${day.year}.' : ''}';
  @override
  String transfers(int count) =>
      '$count ${_slavic(count, 'prenos', 'prenosa', 'prenosa')}';
  @override
  String get expandAll => 'Proširi sve';
  @override
  String get collapseAll => 'Skupi sve';
  @override
  String get showFiles => 'Prikaži fajlove';
  @override
  String get hideFiles => 'Sakrij fajlove';
  @override
  String showFilesOf(String transfer) => 'Prikaži fajlove: $transfer';
  @override
  String hideFilesOf(String transfer) => 'Sakrij fajlove: $transfer';
  @override
  String toWho(String who) => 'na $who';

  @override
  String get activityByLink => 'linkom';
  @override
  String fromWho(String who) => 'od $who';
  @override
  String toWhoHead(String who) => 'Na $who';
  @override
  String fromWhoHead(String who) => 'Od $who';
  @override
  String activityDevices(int count) =>
      '$count ${_slavic(count, 'uređaj', 'uređaja', 'uređaja')}';
  @override
  String devicesOf(int done, int all) => '$done od $all uređaja';
  @override
  String activityCount(ActivityOutcome outcome, int count) => switch (outcome) {
    ActivityOutcome.notSent => 'nije poslato: $count',
    ActivityOutcome.stopped => 'zaustavljeno: $count',
    ActivityOutcome.declined => 'Odbijeno',
    ActivityOutcome.notSaved => 'nije sačuvano: $count',
    ActivityOutcome.alreadyThere => 'već postoji: $count',
    ActivityOutcome.delivered => 'isporučeno: $count',
    ActivityOutcome.received => 'primljeno: $count',
  };
  @override
  String activityOutcome(ActivityOutcome outcome) => switch (outcome) {
    ActivityOutcome.delivered => 'Isporučeno',
    ActivityOutcome.alreadyThere => 'Već postoji na uređaju',
    ActivityOutcome.received => 'Primljeno',
    ActivityOutcome.notSent => 'Nije poslato',
    ActivityOutcome.declined => 'Odbijeno',
    ActivityOutcome.stopped => 'Zaustavljeno',
    ActivityOutcome.notSaved => 'Nije sačuvano',
  };
  @override
  String activityWhy(ActivityWhy why) => switch (why) {
    ActivityWhy.notFound => 'Uređaj nije pronađen na mreži.',
    ActivityWhy.connectionLost => 'Veza je prekinuta usput.',
    ActivityWhy.noAnswer => 'Prijemni uređaj nije odgovorio.',
    ActivityWhy.cantSave => 'Prijemni uređaj nije mogao da sačuva fajl.',
    ActivityWhy.busy => 'Prijemni uređaj je bio zauzet drugim prenosom.',
    ActivityWhy.outdated => 'File Syncer na prijemnom uređaju treba ažurirati.',
    ActivityWhy.stale => 'Fajlovi su se promenili posle pregleda.',
    ActivityWhy.stoppedThere => 'Prenos je zaustavljen na prijemnom uređaju.',
    ActivityWhy.keyChanged => 'Zaustavljeno: uređaj ima novi ključ.',
    ActivityWhy.unreadable => 'Fajl nije mogao da se pročita na ovom uređaju.',
    ActivityWhy.cutOff => 'Prijem se završio pre nego što je sve sačuvano.',
  };
  @override
  String matchOf(int matched, int total) =>
      '$matched od $total ${_slavic(total, 'fajla', 'fajla', 'fajlova')}';
  @override
  String get activityTextMessage => 'Tekstualna poruka';
  @override
  String get activityAutoSync => 'Automatsko kopiranje';
  @override
  String get noActivityTitle => 'Još nema istorije';
  @override
  String get noActivityText =>
      'Ovde će se pojaviti fajlovi i tekstovi koje pošaljete ili primite na ovom uređaju.';
  @override
  String get noMatchTitle => 'Nema odgovarajućih prenosa';
  @override
  String get noMatchText => 'Probajte drugo ime, uređaj ili smer.';
  @override
  String get activityUnreadTitle => 'Istorija ne može da se prikaže';
  @override
  String get activityUnreadText =>
      'Istorija na ovom uređaju nije mogla da se pročita. Vaši fajlovi i prenosi nisu pogođeni.';
  @override
  String get activityTryAgain => 'Pokušaj ponovo';
  @override
  String get receivedFile => 'Primljeni fajl';
  @override
  String get sentFile => 'Poslati fajl';
  @override
  String get fileDetails => 'Detalji fajla';
  @override
  String get textDetails => 'Detalji teksta';
  @override
  String get transferDetails => 'Detalji prenosa';
  @override
  String get activitySavedIn => 'Sačuvano u';
  @override
  String get originalIn => 'Original u';
  @override
  String get lastLocation => 'Poslednja lokacija';
  @override
  String get activityStatus => 'Status';
  @override
  String get originalName => 'Originalno ime';
  @override
  String get activityFolder => 'Fascikla';
  @override
  String get contentsNotStored => 'Sadržaj se ne čuva';
  @override
  String get copyKept =>
      'Fajl sa tim imenom je već bio ovde. Sačuvane su obe kopije.';
  @override
  String alreadyThereNote(String name) =>
      'Isti fajl je već bio na uređaju $name. Ništa nije slato ponovo.';
  @override
  String savedThereAs(String name) => 'Tamo sačuvano kao $name';
  @override
  String get sentAsCopy => 'Poslato kao kopija';
  @override
  String get textNote =>
      'Čuvaju se samo vreme, smer i uređaj. Sadržaj poruka se ne čuva u istoriji.';
  @override
  String get fileGoneTitle => 'Fajl više nije ovde';
  @override
  String get fileGoneText =>
      'Premešten je ili obrisan posle čuvanja. Zapis o prijemu ostaje.';
  @override
  String get originalGoneTitle => 'Original nije dostupan';
  @override
  String get originalGoneText => 'Original više nije dostupan na ovom uređaju.';
  @override
  String get declinedHere =>
      'Odbili ste ovaj prenos. Nijedan fajl nije sačuvan.';
  @override
  String get notSavedHere =>
      'Fajl nije sačuvan na ovom uređaju. Zamolite pošiljaoca da ga pošalje ponovo.';
  @override
  String get stoppedHere =>
      'Prijem je zaustavljen pre čuvanja fajla. Zamolite pošiljaoca da ga pošalje ponovo.';
  @override
  String get stoppedSending => 'Slanje je zaustavljeno pre isporuke.';
  @override
  String get viewFile => 'Otvori fajl';
  @override
  String get viewOriginal => 'Otvori original';
  @override
  String get showInFolder => 'Prikaži u fascikli';
  @override
  String viewAllFiles(int count) => 'Svi fajlovi prenosa: $count';
  @override
  String get filesInTransfer => 'Fajlovi u ovom prenosu';
  @override
  String retryForOnly(String device) => 'Ponovi samo za $device';
  @override
  String retryForDevices(int count) =>
      'Ponovi samo za $count ${_slavic(count, 'uređaj', 'uređaja', 'uređaja')}';
  @override
  String get sendAgain => 'Pošalji ponovo';
  @override
  String retryUnfinished(int count) => 'Ponovi nezavršeno: ${files(count)}';
  @override
  String get chooseOriginalAgain => 'Izaberi original ponovo';
  @override
  String get chooseAgainHint => 'Izaberite ga ponovo da pošaljete novu kopiju.';
  @override
  String onlyNeedsAttempt(List<String> have, List<String> miss) =>
      'Fajl je primljen: ${names(have)}. Ponoviti treba samo za: ${names(miss)}.';
  @override
  String offlineToRetry(List<String> devices) =>
      'Van mreže: ${names(devices)}. Povežite da biste ponovili.';
  @override
  String offlineNoSend(List<String> devices) =>
      'Van mreže: ${names(devices)}. Slanje će biti moguće kada se ${devices.length == 1 ? 'uređaj vrati' : 'uređaji vrate'}.';
  @override
  String onlyWillReceive(List<String> to, List<String> have, int count) =>
      '${count == 1 ? 'Fajl će primiti' : 'Fajlove će primiti'} samo: ${names(to)}. '
      'Već ${count == 1 ? 'postoji' : 'postoje'} na: ${names(have)}.';
  @override
  String notYourDevice(List<String> devices) =>
      'Više nije među vašim uređajima: ${names(devices)}. Odavde se tamo ne može ponovo poslati.';
  @override
  String originalsLeftOut(int count) =>
      'Originala koji ovde više nisu dostupni: $count. Otvorite fajl da ga ponovo izaberete.';
  @override
  String get stoppedCanRetry =>
      'Slanje je zaustavljeno pre isporuke. Možete započeti novi prenos.';
  @override
  String declinedThere(String device) =>
      'Na uređaju $device prenos je odbijen. Tamo ništa nije sačuvano.';
  @override
  String get cantOpenFile =>
      'Fajl nije mogao da se otvori odavde. I dalje je na lokaciji prikazanoj iznad.';
  @override
  String get cantShowFolder =>
      'Na ovom telefonu nema aplikacije koja otvara fascikle.';
  @override
  String get getRest => 'Preuzmi ostatak';
  @override
  String restComing(String name) => '$name šalje ostatak.';
  @override
  String restBusy(String name) =>
      '$name je još zauzet ovim prenosom. Pokušajte ponovo za trenutak.';
  @override
  String restGone(String name) =>
      '$name više ne može da pošalje ostatak. Pošaljite fajlove ponovo odande.';
  @override
  String restNoAnswer(String name) =>
      '$name ne odgovara. Otvorite File Syncer tamo, pa pokušajte ponovo.';
  @override
  String get keepRunningTitle => 'Da se File Syncer ne gasi';
  @override
  String get keepRunningMeta =>
      'HONOR telefoni zaustavljaju aplikacije u pozadini.';
  @override
  String get keepRunningHow => 'Prikaži kako';
  @override
  String get keepRunningText =>
      'Ovaj telefon zaustavlja aplikacije koje nisu na ekranu. File Syncer tada ništa ne prima, a automatsko kopiranje čeka. To menja jedan prekidač u podešavanjima telefona.';
  @override
  String get keepRunningNames =>
      'Nazivi na vašem telefonu mogu malo da se razlikuju.';
  @override
  String get selectFileHint => 'Izaberite fajl da ga vidite ovde.';
  @override
  String get viewActivity => 'Prikaži istoriju';
  @override
  String get helpActivityText =>
      'Dodirnite sat na ekranu za slanje da vidite prenose po danima. Dodirnite prenos da vidite njegove fajlove ili „Proširi sve“ za taj dan. Možete tražiti po fajlu, fascikli ili uređaju.';
  @override
  String get helpActivityPrivate =>
      'Otvorite fajl da ga pogledate ili vidite gde je sačuvan. Za tekstove se vide vreme i uređaj. Njihov sadržaj ostaje privatan.';
  @override
  String get privacy => 'Privatnost';
  @override
  String get activityHistory => 'Istorija prenosa';
  @override
  String get activityHistoryOpen => 'Otvori';
  @override
  String get activityHistoryNote =>
      'Sličice i brisanje istorije na ovom uređaju.';
  @override
  String get logs => 'Dnevnik';
  @override
  String get logsNote =>
      'Kopirajte zapise aplikacije da ih pošaljete onome ko vam pomaže oko problema.';
  @override
  String get troubleTitle => 'Ako nešto ne radi';
  @override
  String get logsText =>
      'Dnevnik sadrži šta je aplikacija radila tokom poslednje nedelje: pretrage, pronađene i izgubljene uređaje, slanja i prijeme. U njemu su nazivi vaših uređaja i njihove adrese u vašoj mreži. Nema tekstova, ključeva ni kodova.';
  @override
  String get copyLastHour => 'Kopiraj poslednji sat';
  @override
  String get copyLastDay => 'Kopiraj poslednja 24 sata';
  @override
  String get copyLastWeek => 'Kopiraj poslednju nedelju';
  @override
  String logsCopied(int lines) =>
      'Kopirano redova: $lines. Nalepite ih u poruku.';
  @override
  String get logsEmpty => 'U tom periodu ništa nije zapisano.';
  @override
  String get showThumbnails => 'Prikaži sličice fotografija';
  @override
  String get thumbnailsNote =>
      'Sličice se prave od fajlova koji su još na ovom uređaju. Otvorite fajl da ga vidite.';
  @override
  String get activityKeeps =>
      'Istorija ovde čuva imena fajlova, datume, uređaje i rezultate. Ne čuva drugu kopiju fajlova ni sadržaj tekstova.';
  @override
  String get clearHistory => 'Obriši istoriju';
  @override
  String get clearHistoryTitle => 'Obrisati istoriju na ovom uređaju?';
  @override
  String get clearHistoryText =>
      'Biće uklonjeni samo zapisi istorije na ovom uređaju. Sačuvani fajlovi, prenosi u toku, vaši uređaji i njihov redosled, kao i automatsko kopiranje fascikli ostaju nepromenjeni.';
  @override
  String get clearHistoryFailed =>
      'Istorija nije mogla da se obriše. Zapisi su i dalje tu.';

  @override
  String get recentTitle => 'Nedavni fajlovi';
  @override
  String get recentShort => 'Nedavni';
  @override
  String get recentPick => 'Označite fajlove koje želite';
  @override
  String recentShare(int count) => 'Podeli ${files(count)}';
  @override
  String get recentNone => 'Nema nedavnih fajlova';
  @override
  String get recentNoneText =>
      'Fotografije, dokumenti i drugi fajlovi pojavljuju se ovde kada stignu na ovaj uređaj ili se promene.';
  @override
  String get recentFailed => 'Fajlovi trenutno ne mogu da se prikažu.';
  @override
  String recentClosed(List<String> folders) => windows
      ? 'File Syncer nema pristup fasciklama: ${folders.join(', ')}.'
      : 'File Syncer nema pristup fasciklama: ${folders.join(', ')}. Dozvolite ga: Sistemska podešavanja › Privatnost i bezbednost › Fajlovi i fascikle.';

  @override
  String get recentAsSquares => 'Prikaži kao kvadrate';
  @override
  String get recentAsList => 'Prikaži kao listu';

  @override
  String viewFull(String name) => 'Prikaži $name u punoj veličini';
  @override
  String get viewOpening => 'Otvaram…';
  @override
  String get viewSelect => 'Izaberi';
  @override
  String get viewBefore => 'Prethodni fajl';
  @override
  String get viewNext => 'Sledeći fajl';
  @override
  String get viewElsewhere => 'Otvori u drugoj aplikaciji';
  @override
  String get viewCant =>
      'Nijedna aplikacija na ovom uređaju ne otvara ovaj fajl.';

  @override
  String get linkTitle => 'Podeli linkom';
  @override
  String get linkButton => 'Linkom';
  @override
  String get linkLead =>
      'Za nekoga ko nema File Syncer. Ta osoba otvara link u pregledaču na istoj Wi-Fi mreži, unosi kod i preuzima fajlove.';
  @override
  String get linkFor => 'Za nekoga ko nema File Syncer';
  @override
  String get linkOpening => 'Pravi se link…';
  @override
  String get linkHandOver =>
      'Pošaljite drugoj osobi link i kod. Potreban joj je samo pregledač na istoj Wi\u2011Fi mreži.';
  @override
  String get linkCode => 'Kod';
  @override
  String linkUntil(DateTime until) => 'Radi do ${timeOfDay(until)}';
  @override
  String get linkSend => 'Pošalji link i kod';
  @override
  String get linkCopyBoth => 'Kopiraj link i kod';
  @override
  String get linkCopyLink => 'Kopiraj samo link';
  @override
  String get linkCopied => 'Kopirano. Nalepite u poruku.';
  @override
  String linkMessage(String address, String code, DateTime until) =>
      'Otvorite ovaj link na istoj Wi-Fi mreži do ${timeOfDay(until)}:\n$address\nKod: $code';
  @override
  String get linkNobody => 'Još ga niko nije otvorio';
  @override
  String get linkOpened => 'Otvoren, još ništa nije preuzeto';
  @override
  String linkGoing(String percent) => 'Preuzima se · $percent';
  @override
  String linkGivenCount(int given, int total) =>
      given == total ? 'Preuzeto' : 'Preuzeto $given od $total';
  @override
  String linkTriesLeft(int tries) =>
      'Unet je pogrešan kod. Preostalo pokušaja: $tries.';
  @override
  String get linkFileGoing => 'Preuzima se';
  @override
  String get linkFileGiven => 'Preuzet';
  @override
  String get linkFileBroken => 'Prekinuto, može ponovo da se preuzme';
  @override
  String get linkFileGone => 'Izmenjen ili obrisan, više se ne deli';
  @override
  String get linkSameWifi =>
      'Ako se ne otvara: Wi-Fi mreža za goste često razdvaja uređaje.';
  @override
  String get linkKeepOpen =>
      'Ostavite File Syncer na ekranu: link radi samo dok je aplikacija otvorena.';
  @override
  String get linkMoved =>
      'Ovaj uređaj ima novu adresu, pa se i link promenio. Pošaljite novi.';
  @override
  String get linkOffline =>
      'Ovaj uređaj sada nema Wi-Fi ni kabl. Link se ne otvara dok se mreža ne vrati.';
  @override
  String get linkStop => 'Zatvori link';
  @override
  String get linkClosed => 'Link je zatvoren';
  @override
  String get linkHourOver => 'Sat je istekao. Niko više ne može da ga otvori.';
  @override
  String get linkHourOverGoing =>
      'Sat je istekao. Ono što se sada preuzima još može da se završi.';
  @override
  String get linkTooMany =>
      'Pogrešan kod je unet pet puta. Možda je to bio neko drugi na ovoj mreži. Napravite novi link i pošaljite ga ponovo.';
  @override
  String get linkNew => 'Novi link';
  @override
  String get linkFailed => 'Link nije mogao da se napravi';
  @override
  String get linkNoNetwork =>
      'Prvo povežite ovaj uređaj na Wi-Fi ili kabl. Druga osoba mora da bude na istoj mreži.';
  @override
  String get linkNothingLeft => 'Ovih fajlova više nema.';
  @override
  String get linkReplaceTitle => 'Zatvoriti otvoreni link?';
  @override
  String get linkReplaceText =>
      'Istovremeno radi jedan link. Njegovi fajlovi više neće moći da se preuzmu, a za ove se pravi novi.';
  @override
  String get linkReplace => 'Napravi novi link';
  @override
  String get linkNotice => 'Fajlovi se dele linkom';

  @override
  String get linkHowTitle => 'Kako radi deljenje linkom';
  @override
  List<String> get linkHow => [
    'Izaberite fajlove i pošaljite drugoj osobi link i kod. Ona otvara link u pregledaču, unosi kod i preuzima fajlove.',
    'File Syncer obično šalje na vaše uređaje. Link je za sve ostale: njima ne treba aplikacija, a vi ne dodajete njihov uređaj.',
    'Oboje morate biti na istoj Wi-Fi mreži. Link ne radi preko interneta, a često ni na Wi-Fi mreži za goste.',
    apple != null
        ? 'Fajlovi se preuzimaju pravo sa ovog uređaja: dok se ne preuzmu, držite File Syncer na ekranu.'
        : 'Fajlovi se preuzimaju pravo sa ovog uređaja: dok se ne preuzmu, mora da bude uključen i na ovoj mreži.',
    'Link radi jedan sat. Ranije se zatvara posle pet pogrešnih kodova ili dugmetom „$linkStop“. Istovremeno radi jedan link.',
  ];

  @override
  Map<String, String> get linkPage => const {
    'title': 'Neko deli fajl sa vama',
    'hint': 'Unesite kod koji je stigao uz link.',
    'code': 'Kod',
    'open': 'Otvori',
    'wrong': 'Pogrešan kod. Preostalo pokušaja: {n}.',
    'inside': 'Stranica je otvorena unutar druge aplikacije. Ako se fajl ne sačuva, otvorite link u pregledaču Chrome ili Safari.',
    'from': 'Sa uređaja {name}',
    'download': 'Preuzmi',
    'ready': 'Skoro gotovo. Pritisnite „Sačuvaj“.',
    'save': 'Sačuvaj',
    'saveAgain': 'Sačuvaj ponovo',
    'progress': '{sent} od {all}',
    'done': 'Preuzeto. Fajl je u fascikli za preuzimanja.',
    'waiting': 'Čeka da se preuzmu ostali…',
    'retrying': 'Veza je prekinuta. Pokušavamo ponovo…',
    'broke': 'Veza je prekinuta. Možete da nastavite sa istog mesta.',
    'goOn': 'Nastavi',
    'gone': 'Ovaj fajl je izmenjen ili obrisan na drugom uređaju. Zatražite novi link.',
    'tooBig': 'Fajl je prevelik za ovaj pregledač.',
    'keep': 'Pregledač može da pita da li da zadrži fajl, jer stranica dolazi sa vaše Wi-Fi mreže, a ne sa interneta. Izaberite „Zadrži“.',
    'hold': 'Da dodate sliku u Photos, dodirnite je i zadržite.',
    'until': 'Link radi do {time}.',
    'locked': 'Fajl putuje šifrovan. Otvara ga samo ovaj link.',
    'cutTitle': 'Link nije potpun',
    'cutText': 'Kopirajte ceo link iz poruke i otvorite ga ponovo.',
    'closedTitle': 'Link je zatvoren',
    'closedText': 'Zatražite novi.',
    'triesText': 'Pogrešan kod je unet pet puta. Zatražite novi link.',
    'awayTitle': 'Drugi uređaj ne odgovara',
    'awayText': 'Proverite da li ste na istoj Wi-Fi mreži. Link radi najviše jedan sat.',
    'tryAgain': 'Pokušaj ponovo',
    'noscript': 'Ovoj stranici je potreban JavaScript.',
    'unitB': 'B',
    'unitKB': 'KB',
    'unitMB': 'MB',
    'unitGB': 'GB',
  };
}

/// [text] with its first letter capital, to stand at the start of a
/// sentence.
String _sentence(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
