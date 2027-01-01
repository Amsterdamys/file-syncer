# Open items

What is not built, not verified, or known to be imperfect, as of
2026-12-28. Remove an entry when it is done or checked; add one when you
leave something behind.

## Iris tutorial · local build 2.10.0+25 at 6cdf3611

The [refreshed film](../designs/video/README.md) shows the Devices tab,
one recipient row, outline icons and pale transfer panels. Android 13
and newer can ask for notifications on first launch. The old request
for all files is gone from the film. The five steps, cue boundaries,
chapter times and AAC audio match the preceding playback copies.

The release APK contained all ten [tutorial assets](../app/assets/tutorial/manifest.json).
The 42 tutorial and player tests passed. The review player ran offline
in Chrome on macOS. On the Android 15 emulator, a clean guest showed
the notification prompt, both setup options and the tutorial. The
updated APK opened the English, Russian and Serbian Latin posters,
chapters and video. English captions were visible during photo selection
and transfer. No personal pairing, live transfer or release was needed.

The Xiaomi was unavailable over USB and wireless debugging. Check the
updated build there and verify playback on iOS, macOS and Windows.
Native sound, interruptions and caption clearance on smaller screens
still need checking. The Windows view is an illustration based on the
shared desktop controls.

## The stores: prepared in the code, nothing uploaded (2026-12-28)

`docs/stores.md` (the whole road), `docs/decisions.md`, "The stores:
what the app carries for them". On `main` since 2026-12-28 (the owner: "yes"), **in no release**: the
published 2.10.0 has none of it, and the next release is the first
with the Privacy policy line.

**Seen:**

- **The Google Play file** (`tool/package_play.sh`) builds. An APK built
  the same way has neither update permission and no `UpdateReceiver`,
  and the published key's certificate; a normal build still has all
  three. On the Xiaomi (a real phone), installed over 2.10.0, the
  store's build found four devices online and showed "Version 2.10.0"
  alone in Settings → App; the published 2.10.0 went back over it.
- **Privacy policy** in Settings → App: on the Xiaomi it opened Chrome,
  in the simulator (an iPhone 18 Pro) Safari, both at the policy's
  address.
- **The iPhone and iPad app** builds for a device in release form,
  unsigned, with `PrivacyInfo.xcprivacy` inside it.
- **The published APK** is aligned for 16 KB pages.

**Not seen:**

- **Privacy policy on a Mac and on Windows**: only the tests, which
  hold the command each runs. `open` with an address is what the
  updater's page already uses on a Mac; `rundll32
  url.dll,FileProtocolHandler` was never run on the laptop.
- **The policy's final address on an Android phone.** On the Xiaomi
  the line was seen to open Chrome while the address was still the
  repository's page. With the final address
  (`https://aicodestudio.dev/filesyncer/privacy/`, live since the
  afternoon of 2026-12-28) it was seen in the simulator only: Safari
  opened and showed the policy. The Xiaomi had gone from the cable by
  then.
- **Anything in a console.** No upload, no declaration, no answer of a
  reviewer. Whether Google takes a foreground service that waits all
  the time, and a page of the repository as the policy's address, is
  not known.
- **Google Play and the Releases page updating each other's app**, with
  the same key in both.
- **The app on a network with IPv6 only**, which Apple's rule 2.5.5
  asks for.
- **The iPad's window at every size**: since the iOS 27 SDK no app can
  refuse to be resized. The tests hold the phone's and four window
  sizes; nobody dragged the iPad's window.
- **A signed build for the App Store** (`flutter build ipa`): needs the
  paid account.

**Waiting for the owner:**

- Reading `PRIVACY.md` (it names AI Code Studio, as the owner said).
- **Taking France out of the countries** in App Store Connect:
  `Info.plist` says the app needs no encryption papers, which is true
  only without France.
- The coffee button: the accountant's word, a GitHub Sponsors page,
  and then whether to build the line (`docs/stores.md`, "A coffee
  button").
- **Do not build for the iPad with the free Apple ID again** if the
  bundle id is to be free for the paid account on 2027-01-03.

**Not made:** the 1024 × 500 banner for Google Play, the App Store's
pictures (an iPhone's and a 13-inch iPad's sizes, with no Android
phone in them), the film for Google's question about the service and
the film for Apple's reviewers.

**Known to be imperfect:** the Kotlin of the updater is still inside
the store's app (unreachable, and without its permission). Two tests
failed once in a full run while the Mac was busy with a simulator
(`duplicate_check_test`, "1200 files are asked about in three
requests", and one of the receiver's, not caught by name); both suites
passed when run again.

## Iris, the violet colours (2026-12-27): published in 2.10.0 (build 25)

`docs/decisions.md`, "Iris in place of Cobalt". Test version 2.9.9
(build 24).

**The published files of 2.10.0** (2026-12-27): the three links give
the files of `SHA256SUMS.txt`, `update.json` and its signature are the
ones that were made, and the app's own update code takes all three
files. The Android file has the certificate of the kept signing key
and went over the test version on the Xiaomi; the Windows installer
went over the test version on the laptop (Home opens, the devices are
listed); a text went from the one to the other with both on 2.10.0.
The Mac file only by its seal, its version, both kinds of Mac and the
extension inside. **Not seen:** an installed app that updates itself to
it. The HONOR and the Mac were left on 2.9.9 (build 24) for that, and
the iPad stays on it (its app is not published).

The Xiaomi, the HONOR, the Mac, the
Windows laptop and the iPad all have 2.9.9 since that morning.

**Seen on the Xiaomi** (a real phone, driven over adb): Home, Send
text, Review, Sending at about 60 %, Delivered, Activity, Settings
(Devices and Receiving), and Home, Activity and Settings in the dark
look, each photographed in blue (the published 2.9.0) and in Iris for
the owner's side-by-side page; then Home once more in 2.9.9.
**Seen on the laptop** (pictures of its window): Home with the list of
devices, Review for four devices, Delivered, Files saved.
**Seen on the Mac:** one page, a received text, in a picture of the
window.

**Sent between the devices in 2.9.9, every copy compared by its
checksum:**

- A 30 MB file from the Xiaomi to the laptop, the Mac and the HONOR at
  once: three identical copies.
- A 10 MB file from the laptop to the HONOR, the Mac, the Xiaomi and the
  iPad at once: four identical copies (the iPad's was copied back over
  the cable to compare).
- A text from the Xiaomi to the laptop, the Mac, the HONOR and the iPad:
  "Delivered" for all four; seen arriving on the Mac.
- A picture (0.7 MB) from the Xiaomi to the same four: the laptop had it
  already ("Nothing to send"), the other three got identical copies.

**Not seen by anyone but the owner:** the HONOR's screen (locked; it
only received) and the iPad's screen. **Not tried:** sending from the
HONOR, the Mac or the iPad; the dark look on a computer; the page of a
shared link in a browser in its new colours (only its own check ran,
which looks at no colour); the new app icon on any system's home
screen, dock or taskbar (the files were looked at, and macOS keeps an
old icon in notifications for a while: `docs/lessons.md`).

**At release** the tutorial still showed the old device tiles. The local
Iris revision above updates the film for the next build.

**One scene of the painter of the pictures fails** ("the order of the
devices, phone" in `app/test_pictures/home_test.dart`: it taps a key
`order-undo` that Home no longer has). Its pictures are not among the
38 that are kept; whether it failed before 2026-12-27 was not looked at.

## Share, Send to, paste and the double-click (2026-12-26): published in 2.9.0 (build 23)

`docs/decisions.md`, "Files from the right-click menu and the clipboard".
Test version 2.8.9 (build 22).

**Seen on a real Windows laptop:** **Send to** with files and a folder,
with the app running and not running; Ctrl+V with copied files and with
none; the keys after Settings was closed. **Send to** was started through
its shortcut with the files, not by a hand in Explorer's menu.
**Seen on a Mac in a copy with another id:** the share list offers it for
files and folders, the files arrive, the review opens or they wait on
Home; ⌘V and Edit → Paste; the double-click on both bars, there and back.
Clicks and keys came from a script inside the copy.

**By the owner on their Mac** with the test version: "It works great".

**Not seen:** the words of the README
about switching it on, step by step; Share from other apps (Photos hands
over no file and will not work); a downloaded app (quarantined, then
allowed) whose extension macOS has to accept; macOS 12 to 26; a very long
list of files over **Send to** (Windows limits a command to about 32,000
characters).

**The published files of 2.9.0:** the three links and their sums, and the
app's own update code takes all three. The Windows installer over the test
version on a real laptop (the app starts, Home looks right); the Android
file over 2.7.0 in the emulator (Home opens); the Mac file only by its
seal, its version and the extension inside. **Not seen:** an installed app
that updates itself to it, and sending with this very build.

**A test that fails on a busy Mac:** "asking, then accepted: waits, then
sends" (`send_runner_test.dart`) allows 60 ms of real time for three
checks. It failed once in the full run before the release (load over 35)
and passed five times out of five alone.

## 2.8.0 (build 21), published on 2026-12-26: what was checked and what was not

**Between a real Android phone and a real Windows laptop,** with the
published code: text, files and a folder with a subfolder both ways (every
file compared), a file from **Recent files**, files that are there already
are skipped, stopping on the side that sends and on the side that
receives, both ways, **Resend**, **Get the rest** both ways, **Show in
folder**. In the emulator: the update over the published 2.7.0 (devices,
the tick and the auto-sync folder stay), and **Get the rest** after the
connection was cut in the middle of 400 MB.

**The published files:** the three links, their sums, and the app's own
update code takes all three.

**Not seen:** an installed app that offers this version and installs it by
itself (done for the versions before; the code is unchanged); the Mac
file, beyond its seal and version; sharing by link and auto-sync with this
very build; Android 10 and older.

## The pass over the whole app of 2026-12-25, and the four things the owner said yes to: on four devices, hardly tried

`docs/decisions.md`, "A pass over the whole app" and "Four answers after
the pass". Merged into `tutorial`. All of it is on the Xiaomi, the HONOR, the Mac and
the laptop since that evening (test version 2.7.9, build 20); the iPad
has an older one. Seen there: Home and the review on the Xiaomi. The other
three were only seen to start and listen.
**Not seen on any device:** the motion on Home and on the empty pages,
the wider tap areas under a real finger, the text without added spacing
on a real Mac, Windows, iPhone or iPad, and a tablet.

**Of the four, not seen on a device:**

- **"No files found in this folder"** on a phone whose folder service
  lists nothing. It cannot be brought about at will.
- **The hint for HONOR phones**: the maker's name comes from Android
  (`Build.MANUFACTURER`); the HONOR has the build, and nobody has looked
  whether the hint is there.
- **Show in folder** with the file managers of other phones: on the Xiaomi
  it opened the right folder on 2026-12-26.

**A question that outlives its transfer.** "Stop sending?" stays open when
the transfer ends behind it (seen on the Xiaomi on 2026-12-26). Pressing
Stop then does no harm: the page says "Delivered".

**Get the rest goes with the result it stands on.** Closing a computer's
window, or leaving the phone's app, puts away what is over
(`putAwayResults`), and the button is nowhere else: who comes back later
finds only the record in Activity, without it. Seen by the owner on the
Mac on 2026-12-26. Offered: the button on the record too; the owner:
"probably no need".

**Get the rest does not work** once File Syncer was closed on the sending
device, or after five later sends there that also ended with something
missing: it says so. Where **Ask me first** is on, the files that come
are asked about once more.

**Found and left, small:** Cancel has three looks; "update File Syncer
there" begins with a small letter in the row of a device (the same words
also stand after a name); folders are written both "Download / File
Syncer" and "Download/File Syncer"; half of a computer's empty Activity
is blank; the small signs do not grow with the system's text; the
system's "increase contrast" changes nothing.

Two tests of the small pictures (`system_pictures_test.dart`) wait for a
real picture to be decoded, and can fail when many suites run at once;
alone they pass. Seen once, on a very busy Mac: "both sides restart in
the middle of a first import of 42 files" (`sync_manager_test.dart`) had
all 42 files in place and 41 of them told to the app. It did not come
back in eight runs, nor in eight of the code from before that day. If it
is real, a notification counts one file too few after a restart in the
middle of a batch; no file is lost.

## Cobalt, line icons and the list of devices: built, on the Xiaomi, the HONOR, the Mac and the laptop; Home seen on the Xiaomi and by the owner on the Mac, the rest only in tests and painted pictures (2026-12-25)

`docs/decisions.md`, "Cobalt, line icons and a list of devices".

**Drawn on the page the owner chose from and not built:**

- A computer's row of auto-sync was drawn at the foot of the devices'
  side, with **Add another device** over it. The row stands under the
  devices and there is no such link; the devices' side has only its
  ground.
- The headings were drawn a little smaller. They keep their sizes.
- Only Home, the page of a transfer and Auto-sync folders were drawn.
  The other pages have the new colours and drawings from the palette
  and were looked at only as painted pictures.

That build kept the earlier film and poster. The current renderer reads
the Iris SVG instead of the old `app-icon-1024.png`.

**Seen on the Xiaomi** (test version 2.7.9, installed over the app):
Home in blue with the list (six devices: three rows show under the
note about devices that are waited for, the scroll mark beside them,
"1–3 of 6"), a swipe inside the list moving it by whole rows, the dark
look, the row **Set up auto-sync** at the foot opening its page, and
Home lying on its side with the cards beside the list, and, with the
second build of the day, the thin-line drawings and Home without the
"i" beside **By link**. Nothing was sent or received with this build.
The owner on the thin lines, from a picture: "The version after looks
better".

**The pull that searches** (`docs/decisions.md`, "A pull down searches
only from an empty place"): seen on the Xiaomi with the third build of
the day, lying on its side: a swipe down on a device did nothing, one
from the empty room beside the heading brought the page down with the
turning sign. Not seen: the phone held upright, and a list that was
scrolled down and swiped back to its top (tests only). The HONOR has
this build too; the Mac has the second build, which differs only in
this, and a computer has no pull.

**The fourth build of the day** (commit 0c0f85f: offline devices after
the online ones in the user's own order too, `docs/decisions.md`) is on
all four: the Xiaomi, the HONOR, the Mac and the Windows laptop, each
installed over the app while it was idle and started. The Mac found
five devices after its start. Nobody has looked at the list's order
with it yet, on any of them; the owner saw the Mac's Home with the
build before.

**Not seen by anybody yet:** all of a computer's Home (the four cards
in a row, the devices' side with its ground), dragging a row of the
list to reorder with a finger and with a mouse, the quiet panels while
something really runs, the rows at the system's largest text, the blue
icon on a launcher, in the Dock and in the taskbar, and all of it on
an iPhone and an iPad, and the Windows window (built and started
there over SSH, never looked at).

## Auto-sync on the HONOR copied nothing: Android listed every folder as empty there; a restart of the phone ended it (2026-12-24)

The owner took three screenshots on the HONOR (test version 2.7.9) at
07:54; none reached the Mac, also not after the app was opened.

**Seen on the HONOR** (MagicOS 11, Android 17, up for 15 days):

- The app ran for ten hours, was not frozen, answered the Mac, showed
  the Mac as Online, and held its leave for both folders. The rule
  said **Active · Up to date · Last checked just now**, with the three
  files in the folder.
- A small picture put into the folder over `adb` did not go either: it
  is not about who made the files.
- **Android's own folder chooser shows the whole storage as empty**:
  "No items" and "Can't use this folder" for the top of the phone, for
  `Pictures` and for `Pictures/Screenshots`. The app asks the same
  service (`com.android.externalstorage`) for a rule's folder, gets an
  empty list without an error, and so finds nothing new.
- The phone ended that service for memory at 23:11 and 23:13 the
  evening before (`iAwareR[LowMem]`); the last file of the rule went at
  22:27. Ending it once more (`am kill`) did not help: the new one
  lists nothing as well.
- Nothing was saved twice or lost: the files stay on the phone.

**A restart of the phone ended it.** The HONOR was restarted that
morning; read on 2026-12-25, all nine screenshots it took on the 24th
are on the Mac, the three of 07:54 among them, and the app's Home says
"Auto-sync: 2 folders · Active".

**Not known:** why the service saw nothing, and whether it comes again
when the phone has been up for long.

**Since 2026-12-25** the app no longer takes such an empty list for the
truth (`docs/decisions.md`, "Four answers after the pass"). Before 2.7.9 the app read the folder
by its path and did not depend on this service: this is a cost of
giving up the access to all files, and it weighs on the decision for
Google Play.

## No access to all files on Android, no Recent files there: built, a test version on four devices, not published (2026-12-22)

`docs/decisions.md`, "No access to all files on Android, and no Recent
files there"; `docs/how-it-works.md`, "An Android phone's files". No
release has it. Test version 2.7.9 (build 20) is on the Xiaomi, the
HONOR, the Mac and the laptop since 22:38 that day, for the owner to
try; the iPad has not got it. Built again under the same number with
what the critique and the audit of 2026-12-24 changed: on the Xiaomi
since that evening, on the HONOR and the Mac since 2026-12-25; the
laptop still has the build of the 22nd. The next release must be build 21 or
higher.

**Seen on the emulator** (Android 15, debug builds, the other device
played on the Mac), with no storage permission:

- Receiving into `Download/File Syncer`, byte for byte: single files, a
  folder with folders inside, a second file of a name (`Old (2).png`), a
  name that a file of another app has (`Foreign (2).txt`, the other
  app's file untouched); no half file left; a received PDF opened in
  Android's viewer.
- Sending what was picked with **Files**, **Media** and **Folders**,
  byte for byte, with nothing copied first: the review with sizes,
  days, small pictures and folders inside folders, and the check for
  duplicates ("1 file is already on MacBook Pro").
- The app swiped out of the recent apps (`am stack remove`) six seconds
  into a send of 40 MB: the send went on and the film arrived whole.
  The leave was the app's own (`global=0x1`), and gone after **Done**.
- Auto-sync: a rule from before said **Folder access lost**; after
  **Choose folder again** it copied what waited; after the app was
  stopped and started the leave was still kept, and a new photo was
  copied by itself within a minute.
- A shared link from the phone, three picked files (17 MB), fetched
  with `tool/check_link_page.mjs` through a forwarded port: all three
  byte for byte, and **Stop sharing** closed the port.
- Another folder for received files: one in `DCIM` refused with its
  sheet, one in `Documents` taken and files saved there. With the
  settings naming a folder in `DCIM`, Home said "Can't save to this
  folder. Choose another one." at once.
- Activity: a photo of another app that auto-sync copied has its small
  picture in the list and its large one on its record, and **View
  original** opened it in the phone's gallery.

**Seen on the Xiaomi** (MIUI, the release build 2.7.9, a device played
on the Mac as "Test stand"): the app came up on Home with no page that
asks for access, no Recent files and no warning, and Android lists no
all-files access for it. Three files and a second one of a name were
received byte for byte. Two files of another app picked in Android's
file chooser and a photo from the photo picker were sent byte for byte
(30 MB in about 4 seconds).

**Seen on the Xiaomi with the last build** (the same evening, over the
real Wi-Fi, the "Test stand" played on the Mac):

- A folder with a folder and an empty file inside, picked with
  **Folders**: sent byte for byte.
- A file of 300 MB, the app's card swiped out of the recent apps
  (`input swipe`) about four seconds into the send: it went on and arrived whole
  (35 seconds in all). The leave was gone after **Done**.
- A shared link for that folder, the app in the background: all four
  files byte for byte in Chrome on the Mac, and **Stop sharing** closed
  the port.
- Auto-sync: two files that were there, then the same file installed over
  the app (`adb install -r`), and a new photo copied within seconds of
  the app being opened again. Its small picture is in Activity.
- The sheet **This folder can't be used** for `DCIM` as the folder for
  received files; the folder in force stayed.

**Seen on the other three:** the app starts as 2.7.9 and answers on its
port (the HONOR only with its screen on, as before). Nothing was sent to
or from them with this version. After the install neither phone started
the app by itself: it was opened over `adb`.

**Not seen:**

- **Android 10 and older.** The app asks for the old storage permission
  there (the entry "Android 7 to 10" below). Neither a phone nor an
  emulator with such an Android was tried.
- **The HONOR beyond its start, and any real phone with auto-sync rules
  from before.** The Xiaomi had none: "Folder access lost" for an old
  rule was seen only on the emulator.
- **A memory card** on a real phone.
- **A picked document that changes while it is sent or shared.** What
  the phone said of it when it was picked (size, time) is what the app
  goes by.
- **A send that failed for a file picked with Files or Folders, sent
  again from Activity.** The record keeps no path, so it should offer
  **Choose original again** (read in the code).
- **A phone that restarts while a picked file waits for its device.**
  The leave ends with the restart. (What waits is not kept when the app
  is quit anyway.)
- **Russian and Serbian** for the one new text (the sheet for a folder
  that takes nothing): on no screen.

**Known to be imperfect:**

- **A file picked with Files or Folders has no small picture and no
  View file in Activity** afterwards, as on an iPhone: no path of it is
  kept.
- **The app's own update from GitHub and the missing privacy policy**
  still stand between the app and Google Play (the owner: "Hold on
  yet").

## 2.7.0 published (2026-12-22)

At the owner's word "release it as a latest version", with the lines of
what is new shown and answered "Publish as written". Build 20, tag
`v2.7.0`, the four parts below. Checked before publishing: the three
suites and analyzers; the Android file signed with the same certificate
as 2.6.0 (both SHA-256 digests in full) and `versionCode` 20; the Mac
image valid, 2.7.0 (20), both kinds of Mac, its seal; the Windows
installer run on the laptop over 2.6.0 (19): 2.7.0 (20) installed,
started, listening (its window not looked at). After publishing: the
three files of `releases/latest/download/` equal `SHA256SUMS.txt`, and
`update.json` there is the new one. **Check for updates** on the Xiaomi
(2.6.0, build 19) found 2.7.0, downloaded it and handed it to Android,
whose installer asked; the owner answered it on the phone while the app
was being restarted from the Mac, and the phone stayed on 2.6.0. **Not
seen yet:** a phone or the Mac that has updated itself to 2.7.0.

## Nothing searches in the background: published in 2.7.0 (2026-12-22)

`docs/decisions.md`, "Nothing searches in the background". Seen on the
Xiaomi: no multicast lock held; dozing, it was announced, found and took
a text. Installed the same day on the HONOR, the Mac and the laptop: the
HONOR holds no File Syncer lock and is announced with its screen off
(but takes no connection then, as before); each computer searched once
when it started and not in the next minutes. **Not seen:** whether HONOR's System Manager stops calling the
app power-intensive (it decides by its own measure, over hours); a
week of receiving without the lock on the HONOR; the computers' window
without the minute search on a real Mac or Windows (only in tests).

## Two devices to a row and the ticked first: published in 2.7.0 (2026-12-22)

`docs/decisions.md`, "Two devices to a row, and the ticked ones first".
Seen on the Xiaomi: two to a row with the long name in the circle, the
ticked device first. **Not seen:** the HONOR, the Mac and Windows with
it, a long name drawn on two lines on a real screen (Flutter's tests
break lines only at spaces), and the order after a page over Home closes.

**On both phones one row of devices shows** ("1–2 of 6") with an empty
band under it. A grid that filled the band with a cut row was tried and
taken back at the owner's word (`docs/decisions.md`): one row, scrolling,
is what the owner wants.

## The newest text on top, old ones go: published in 2.7.0 (2026-12-21)

`docs/decisions.md`, "The newest text is on top, and old ones go".

**Seen on a real phone** (Redmi Note 11 Pro+, a release build that still
says 2.6.0, build 19), with texts from a played sender: a second text over
the first at once, Close shows the first; a copied one gone when the next
came; off the screen a notification for each, in the place of the one
before; **Copy** there, then the older text announced again and open in
the app.

**Seen on a Mac**, in a throwaway debug copy with the app's own shell and
controller but not its home: with Finder in front, a second text brought
the window forward and was on top; with the clock 13 hours on, both texts
went by themselves.

**Installed on 2026-12-21** on the HONOR, the owner's Mac and the laptop
as well, for the owner to try. All four still say 2.6.0 (build 19), the
number of the published version: the release must be higher. There it was
only seen that the app started and listens. The iPad was not reachable.

**Not seen by anybody:** a text on the installed Mac app, on Windows, the
iPhone and the iPad; twelve real hours, or a computer that slept through them; the
moment for which **Close** waits, with a hand (only in tests).

## Scroll bars beside the lists: published in 2.7.0 (2026-12-22)

`docs/decisions.md`, "A scroll bar stands beside what it scrolls". Seen on
a Mac in a throwaway window with made-up devices: Home at its usual size.
The other places were only measured in tests with the Mac's settings.
**Installed on 2026-12-22**, together with the newest text on top, on the
Xiaomi, the HONOR, the owner's Mac and the laptop for the owner to try;
still numbered 2.6.0 (build 19). There it was only seen that each app
started and listens; the Mac's Home had too few devices to scroll.
**Not seen by anybody:** Windows, the narrow window, and the bar dragged
with a mouse.

## Sharing by link and Recent files: published in 2.6.0 (2026-12-19)

`docs/decisions.md`, "Sharing by link" and "Recent files". *(Since
2026-12-22 an Android phone has no Recent files: what this entry says
of them on a phone is about 2.6.0 and 2.7.0.)*

**Published as 2.6.0 (build 19) on 2026-12-19**, after the owner had the
test version (2.5.9) on the HONOR, the Mac and the laptop and said to
publish it as written. Checked of the published files: the six downloads
of `releases/latest` are the built ones; the APK's version, and its
certificate against the published 2.5.0; in the emulator the APK received
two files, listed them on top of Recent files and shared one by link; the
Mac image (verifies, both kinds of Mac, seal); the installer over the test
version on the laptop (2.6.0+19, listening, three devices online). And for
the first time since 1.5.0 somebody watched an installed app do it: the
published 2.5.0 in the emulator found 2.6.0 with **Check for updates**,
fetched it, asked for **Allow from this source** and installed it at the
second press. The same evening the published APK on the Redmi: two files
received, both on top of Recent files, ticked, seen as squares and in full
size with the ticks kept, shared by link and fetched by Chrome on a Mac
(25 MB in 1.4 seconds, byte for byte); after **Stop sharing** nothing
answered. Not watched: an installed Windows app that updates itself to
2.6.0.

**Fixed with it:** every published version from 2.0 to 2.5.0 can go deaf.
A connection that breaks off right after its handshake keeps one of the 64
places for good; after about a hundred of them the device is "not found"
for all others until its app is started again (`docs/decisions.md`, "a
connection that breaks off right after its handshake gives its place
back"). Shown by experiment on a Mac, not seen to happen in daily use.

**Seen of both on a real phone** (Redmi Note 11 Pro+, Android 13, MIUI,
2026-12-19): the list with its 300 files within a second and a half,
nothing in it that nobody sends; a new file on top after a look at another
app, with the ticks kept; the review; a link for four files (40 MB), opened
in Chrome on a Mac over the home Wi-Fi: 2 seconds, every file byte for
byte. The same with the phone's screen off for a minute, and while another
app was in front. Left alone, the link ended by itself when its hour was
over: refused from then on, its wake lock let go, the notification "Ready
to receive" again. And with the app swiped away from the recent apps (there
and on a HONOR, MagicOS on Android 17): the link went on, with its service
and its wake lock, a film of 40 MB arrived byte for byte, and the app
opened again on the link's page with **Downloaded**; **Stop sharing** ended
it.

**Seen of sharing by link:** on an Android emulator (API 35, release
build), a copy of the Mac app, and the iPhone simulator; the page in
Chrome, and in the simulator's Safari. After the review of 2026-12-19
(half a key in the link) the page alone, with the app's own server
started from a terminal: in Chrome, in Firefox 162 and in WebKit 27.2,
which is Safari's engine, also in an iPhone's size (a wrong code, the
downloads byte for byte, a connection that breaks and one that falls
silent, a picture, the three languages, the dark). And in Chrome 124 on the
Android emulator with real taps: a wrong code, eight files pressed at
once, and the browser left in the middle of a download and opened again
(it went on, all of it whole).

**Seen of Recent files:** the same emulator (the list, with what had just
arrived on top, an old photo among it; the ticks kept over a look at
another app; the review, also for a link; two files sent on from it) and
a copy of the Mac app with a home folder of its own (the list and the
review). In the iPhone simulator Home has no such card, as meant.

**Seen of full size, squares, the "i" and the small pictures**
(2026-12-19, later that day), always with sample files:

- On the Android emulator (API 35, release build): both views with ticks;
  a photo, a HEIC, a GIF, a screenshot and a picture of 108 megapixels in
  full size, brought near with two fingers and with two taps; films lying
  and upright, played and moved along, one of them with Cyrillic letters, a
  space, "#" and brackets in its name; a broken picture and a broken film
  with their sign; the films' own pictures within half a second.
- In a copy of the Mac app with a home folder of its own: both views, the
  "i", a film (H.264 and an iPhone's HEVC), the first page of a PDF and of
  a Word file. Its window was hidden, so the time of the film was seen to
  run and not its picture.
- On the build laptop (Windows 10), in a test program with the app's own
  pages: both views, every sample in full size, films to their end and from
  the start again. An iPhone's film and a broken one have their sign there.
- On the Redmi (Android 13): the "i", both views, a picture, films lying
  and upright, an iPhone's film among them, with their own small pictures
  and played; a swipe from one to the next; **Open in another app** (the
  phone asked which, and Back led to the same place).

**Seen by nobody yet:**

- Either of them in the real app on a Mac or a Windows computer, used by a
  person.
- The sound of a film in full size. **Open in another app** on a computer
  (in the two copies the right file was handed over, and nothing opened).
  The new pages in Russian and Serbian outside the tests.
- The page of a link on a real iPhone or iPad, in Safari itself on a
  Mac, in the messengers' own small browsers, and in other browsers of
  Android phones (Samsung's, Xiaomi's, Firefox); a file of several GB in
  a phone's browser. (**Sent by link** in Activity was seen on the Android
  emulator.)
- What a Mac asks before the app may look into Desktop, Documents and
  Downloads, and what the page says after a "Don't Allow" (by the tests it
  names the folder under the list). A copy with another home folder is
  not asked.

**Seen once and not explained** (Redmi, 2026-12-19, steps played by a
script over adb): a press on **Share 1 file** in Recent files did nothing,
and the tick that had been there a second before was gone. The next try
went through, and so did every other one (HONOR once, emulator twelve
times, half of them in an app just started). No link was begun, and the
app was neither left nor opened again meanwhile. The code has no path
that gives this but a second touch on the file's row. Reading the screen
with `uiautomator dump` does not do it: twelve times on that phone, and
the tick stayed (the same evening).

**Also in it: a device that is there and slow is no longer shown offline**
(`docs/decisions.md`, 2026-12-19). Seen on the Android emulator: ten
starts, ten times found, where 2.5.0 missed it in most; and on the Redmi:
the three devices that were there were green seven seconds after the
start.

**Not built, on purpose or for later:**

- A Windows computer is not kept awake while a link is open (a Mac and an
  Android phone are).
- An iPhone or iPad shares by link only while the app is on the screen,
  and has no list of recent files: iOS allows neither.
- The page of a link has one **Download** for each file, and none for all
  of them.
- The link opens in a browser only, also where File Syncer is installed.
- Texts cannot be shared by link.
- Recent files has no search, no kinds to choose from, and no folders.
- On a computer Recent files also lists files that lie only in iCloud or
  OneDrive (macOS: `SF_DATALESS`, Windows: "recall on data access"). A
  photo among them is fetched as soon as it comes into view, because the
  app reads it to draw it. Read in the code, not tried.
- Windows 10 has no decoder for the films and pictures of most iPhones
  (HEVC, HEIC) until its owner installs one: they have the sign of their
  kind and **Open in another app**. Android shows no first page of a
  document, Windows only where a program there makes one, and an iPhone or
  iPad (the review, Activity) no picture of a film.

## Android 7 to 10: the old storage permission is asked for; seen on no such Android (noticed 2026-12-19, changed 2026-12-22)

The README says "Android 7 or newer". Up to 2.7.0 the first page asked
for Android's permission for all files, which exists since Android 11:
on older ones the part that asks (`permission_handler`) answers
"restricted", and Home never came (read in the code, not seen). Since
2026-12-22 the app asks there for the older permission
(`WRITE_EXTERNAL_STORAGE` up to API 29, with
`requestLegacyExternalStorage`), and for none on Android 11 and newer.
**Not seen:** the oldest phone the app was tried on has Android 13. Try
it on an emulator with Android 10, and on one with Android 7 or 8,
before saying so to anybody: the first page, receiving, a picked file,
a picked folder, auto-sync. If it does not hold, say Android 11 in the
README.

## The Windows freeze and results that go: seen only in tests (2026-12-18)

**Published as 2.4.1 (build 17) on 2026-12-19**, after the owner had
tried the test version (2.4.1, build 16) and said the freeze scenario
works. Checked of the published files: the APK's version and number,
the Mac image (verifies, both kinds of Mac, signature), the Windows
installer installed over the test version on the build laptop
(2.4.1+17, listening), and that the six downloads of
`releases/latest` are the built files. Not done: the send and receive
of the published APK in the emulator (the same code ran on two real
phones as the test version), and nobody watched an installed app find
and install this release.

`docs/decisions.md`, "After 2.4.0: a Windows computer only asks".

- **The freeze was not reproduced and its cause was not caught.** The
  change removes the code that is suspected (the plugin's listener), by
  reading alone. Seen: the tests of `Search.onSystem`; and on
  2026-12-18 the test version 2.4.1 (build 16) on the build laptop
  (Windows 10), the HONOR and the Mac: on the laptop the app builds,
  starts, writes its log, and its first search found three devices in
  half a second by asking alone ("0 announced, 3 answered directly").
  The freeze was reported from another laptop (Windows 11, the
  published 2.4.0), which has not had this version. **Not seen:** that
  the freeze is gone (send to a phone whose app is closed, then open the
  app on the phone, several times); that the list on Windows still
  fills as fast without announcements; adding a Windows computer with
  the six digits (it now finds the open **Add another device** by
  asking alone). If it freezes again, look at the processor in Task
  Manager first (`docs/lessons.md`, "Windows: the announcement
  listener"), and save the report of **Check connection** afterwards.
- **Still on the plugin on Windows:** announcing (started once, again
  when the name, the type or **Add another device** changes) and the
  listening of **Check connection**. Either could stand still the same
  way; neither runs every few seconds.
- **Results that go when the phone's app is left:** seen in the tests
  of the two controllers only. The two lines in `phone_main.dart` that
  call them on "paused" have no test. Not seen on any phone: that
  Android says "paused" when Home is pressed and when the app is
  swiped away, and what the system's pickers and **Show files** do to
  a result that is open (by the code it is put away, which is meant).
  A question box that is open over a page that is put away stays over
  Home.
- **Pictures on the page of a send and in Activity's list**
  (`docs/decisions.md`). Seen on a real Android phone (Redmi Note 11
  Pro+, 2026-12-18, test version 2.4.1): the page of an arrival and the
  page of a send draw the real pictures; a tap on a received picture
  brings the system's "Open with"; a closed transfer in Activity shows
  its files small. Not seen: how a long list of transfers scrolls with
  five small pictures each (each is decoded small, when its card comes
  into view); a wide window; a computer. A picture sent from the
  phone's media picker cannot be opened from the page of its send (it
  is a copy in the app's own folder): opening the original would need
  the picker's address to be kept.
- **Published as 2.5.0 (build 18) on 2026-12-19**: dragging files onto
  a computer's window, **Change devices** on the review, a sent picture
  as itself. The owner tried the test version (2.4.2) and said "All
  works". Checked of the published files as for 2.4.1; again nobody
  watched an installed app find and install the release, and the
  published APK was not tried in the emulator.
- **Change devices on the review** (`docs/decisions.md`, 2026-12-19):
  seen on a real Android phone (Redmi Note 11 Pro+, played taps): the
  list of devices, **Done** off with none ticked, the review for two
  other devices afterwards. To look at on a phone:
  share a photo into the app, press **Change devices**, tick another
  device, **Done**, and see that the review is for it and the check
  runs again; the same after **Files** in the app.
- **Files dragged onto a computer's window** (`docs/decisions.md`,
  2026-12-19): the Dart part is seen in tests (the hint, the list, who
  takes drops when). The Swift and the C++ were compiled; a real drag
  was seen by nobody yet when this was written. To look at: a drag
  from Finder and from Explorer onto Home (the hint, then the review);
  onto Settings and onto an open page (the pointer says no); a folder;
  a drag that leaves the window again (the hint goes); a click into a
  window that is not in front (still as before).
- **Activity's arrow and tap** (`docs/decisions.md`, 2026-12-18): seen
  on a real Android phone (Redmi Note 11 Pro+, played taps): the arrow
  lists and puts away the files of a transfer of one file and of
  several, a tap on the transfer opens its record or **Transfer
  details**. Not seen: whether a finger hits the
  44-wide arrow easily, the wide window (a tap on a transfer of several
  files shows **Transfer details** in the pane), a keyboard (Tab now
  stops on the transfer and on its arrow). The Activity handoff's
  pictures and guide still describe the old tap.
- **Results that go when a computer's window is closed**
  (`docs/decisions.md`): seen in one widget test, which says "hidden"
  itself. Not seen: that macOS and Windows say "hidden" for a window
  that is closed to the menu bar or the tray, and not for one that is
  only behind another program (the same doubt as for the search every
  60 seconds). The log now has "Left the screen" and "On the screen
  again" for a window too: a copy of it after closing and opening the
  window answers this.
- **A received file that shows itself and opens, and the search after
  ticking** (`docs/decisions.md`, "A received file shows itself and
  opens; ticking looks again"): seen in tests only. Not seen on any
  device: a real photo drawn small on the page of its arrival (the
  tests look only at what the page is given, not at the picture); a
  HEIC photo; what Android, the Mac and Windows open a file with from
  there; that the rows stay still while devices are ticked; that a
  phone with its Wi-Fi off turns offline on the laptop two seconds
  after it is ticked.
- **The logs (Settings → App → Logs):** seen in tests, and on the
  owner's Mac on 2026-12-18 (test version 2.4.1, build 16) only that
  the day's file is written from the start, with the search's lines;
  the same on the build laptop. There a line of `log` holds the path
  of the receiving folder, with the account's name in it: the gap the
  decision names, seen.
  In tests: the three periods, the page in three languages at three
  sizes. Not
  seen on any device: that the folder beside the settings can be
  written on Android, iOS and Windows; that a week of real use stays
  under what a phone's clipboard takes (the copy is cut to 200 000
  characters, by reasoning); pasting it into a messenger; how often
  "The app stood still" is written on a phone that only slept. The
  lines of `main` that start it have no test. Auto-sync, the updater
  and the listening of the announcements (Mac, phones) write no lines
  of their own.
- **The second check when a device wakes up** (`docs/decisions.md`, "A
  device that wakes up between the check and the request"): seen in
  tests only. The tests of "a device that was not there at the review"
  failed in three full runs in a row before it and in none of two
  after; on real devices nobody has seen the copies, or their absence.

## Activity: built with its retries; seen on the emulator and on Mac copies, on no real device (2026-12-15)

Built on 2026-12-15 (`docs/decisions.md`, "Activity";
`docs/superpowers/specs/2026-12-15-activity-design.md`) while the owner
was away: **the decisions there wait for their check.** Nothing that
travels between devices was changed. Kotlin was added (`Files.kt`); no
Swift, no C++.

**What exists:** the three tables in `local.db` (schema 6), the
recording of every send, arrival, declined request, text and auto-sync
batch; the clock on Send, the list with its days and groups, search and
filters, the records of a file, a text and a transfer, the two panes of
a wide window, **View file** and the reveal on a Mac, on Windows and on
Android, thumbnails, Settings → App → Privacy → Activity history, Help
in Settings, and sending again from a record.

**Seen on 2026-12-15**, with sample files, between the Android
emulator (`fs_redesign`, API 35) and two second copies of the Mac app
with temporary homes (a throwaway start that presses and draws its own
window, which is 810 wide: the two panes):

- several files in one send, two sends in a row (two cards), a send to
  two devices, a text, a folder, a file that was there already
  ("Already there"), a changed file saved as `name (2)`, a request
  declined on the other device, a transfer stopped after its first
  file, a send whose device stayed away for the ten minutes, auto-sync
  batches on the sending and both receiving sides;
- the retries: **Retry 5 unfinished files** (Cancel came back to the
  record; confirmed, five files went, none twice), **Retry for iPad
  only** with the device away (Send off, the reason shown), the device
  coming back (the review turned ready by itself and sent nothing),
  the confirmed retry as a new card with the old one unchanged,
  **Choose original again** on the emulator (the chooser closed: no
  change; a file chosen: the review under its own name);
- on the emulator **View file** (a photo in Photos, a PDF in the PDF
  viewer) and **Show in folder** (Files at `Download/File Syncer`);
  on a Mac copy `open` (Preview) and the reveal (Finder);
- search, the filter page (documents, Needs attention), thumbnails off,
  **Clear history** on a sender and on a receiver (the files stayed;
  the next auto-sync batch copied only the new file), the history after
  a restart of each app, light and dark, the phone in Russian.

**Not built:**

- **View file on an iPhone or iPad** (the folder opens in Files).
- The enlarged preview of the design (a picture opens in the system's
  viewer instead, where there is one), and the drawn preview of a
  document.
- A picture for a HEIC photo or a video.
- Pause and Resume, "Waiting for Wi-Fi", going on from the middle of a
  file: decided against, the engine cannot do them.
- **Exact file and device pairs in one retry** when devices miss
  different files (`docs/decisions.md`, "Sending again"): the review
  lists every unfinished file for each of them and the check for
  duplicates leaves out what is there. Not run: no such transfer was
  made.

**Not verified:**

- **Anything on a real phone, a real Mac window, Windows, an iPhone or
  iPad.** On Android above all: **View file** and **Show in folder**
  on a phone whose file manager is not Android's own (the reveal then
  answers that it could not, and the record says so: only the code says
  that), a file on a memory card, a file the media store does not
  list, a file sent as a copy (no path: no button).
- Explorer on a real Windows computer with a recorded file; `open`
  with a file on another disk or one the app lost access to.
- **Serbian**, on any screen; Russian on the Mac; the retry's texts in
  Russian other than the record of a declined file.
- A retry to a device that was **forgotten**, a retry with some
  originals gone ("N originals are no longer accessible"), a retry of a
  file that was a copy made for sending, a retry while another send
  runs: Dart tests only.
- A thumbnail of a real photo: how long a list of large photos takes to
  draw, on a phone above all.
- The pages with a screen reader, with the keyboard alone, at a large
  size of letters on a device; a narrow computer window (the copies ran
  at 810 only).
- The list after midnight (a timer asks the days again; it reads the
  system's clock itself, so no test moves it) and after the app comes
  back.

**Known to be imperfect:**

- **The tutorial film still shows Help on Home.** Its frames and steps
  were made before the move; the film is not changed here
  (`designs/video/`).
- **The pictures in `designs/screenshots/` and in `README.md` show
  Home with the question mark**, and none shows Activity.
- **A record that is written while the list is scrolled down shows
  only when the list is back at its top**, by decision; nothing says
  meanwhile that there is something new.
- **Making a wide window narrow closes nothing and opens nothing**: the
  record that was read beside the list is not opened as a page, and
  shows again when the window is wide (tested; the search and the open
  groups stay). A page opened in a narrow window stays a page when the
  window is made wide.
- **The old record of something that was sent again still offers its
  retry**, by decision; nothing on it says that a later send went well.
- **A document in the list has the sign of a text** (a small speech
  bubble), not the design's "PDF" / "DOC" tile.
- **The record of one file of a larger transfer is headed by the whole
  transfer's trouble** ("To iPad · 5 stopped" over a single file).
- **While a retry waits for its device the app searches every five
  seconds**; nothing was measured of what that costs a phone's battery
  with the review left open.
- **The filter's list of devices is read when the filter opens**; the
  summary keeps the name the device had then.
- **Sizes under 0.1 MB read "0.0 MB" or "0.1 MB"**, as everywhere in
  the app.

**Not recorded, because nothing tells this device** (each would need a
change to what travels, rule 5):

- The name the other device saved a file under when its answer was lost
  (the record then says "not sent", though the file may be there; the
  check for duplicates finds it on a retry).
- Why a file that was arriving was not saved here: the receiver tells
  the app that it was dropped, not whether the sender stopped, the
  connection broke or the disk was full. The record says "not saved"
  with no reason.
- Which of the sender's files a name belongs to when a device from
  before lists no files: only the name it has here is kept.
- The original name of a file of an auto-sync batch on the receiving
  device (only the name it was saved under is told).

**Known to be imperfect, of the records:**

- **Needs attention does not find a record whose only trouble is that
  its file is gone.** That is looked at when a page shows the file
  (`Activity.fileState`), and it says "gone" also when only the access
  was lost.
- **A send that still waits for its device when the app is closed
  leaves no record**: it never reached an end.
- **Auto-sync batches that did not get through are not in the
  history**, by decision: only what a device confirmed.
- **A retry from the history sends every file of its list to every
  device it is for.** When two devices miss different files it relies
  on the check for duplicates ("Not built", above).
- **A very large send is written in one go** when it ends (a row for
  each file and device, on the app's one thread). Not measured; a
  folder of some thousand files should take well under a second.
- **A database that was moved aside as damaged takes the history with
  it**, as it takes the known devices: nothing is copied over.
- **Older database backups** (`local.db.damaged-…`) keep what they
  held, also after **Clear history**: the design asks for a decision on
  cleaning them up, and none was taken.

## Auto-sync folders: run on Mac copies and the emulator, not on real devices (2026-12-15)

Built on 2026-12-15 (`docs/decisions.md`, "Auto-sync folders") while
the owner was away: **the decisions there wait for their check.** No
Swift, Kotlin or C++ was changed.

**Seen running on 2026-12-15**, with debug builds: three copies of the
Mac app, each with a temporary home and a port of its own, made one
circle with **Set up my first device** and **Join my devices**, pressed
and drawn from inside (`docs/lessons.md`, "Run two or three Mac copies
against each other"); and the phone app in the Android emulator (API
35), joined to them the same way. No real phone, tablet, laptop or
installed app took part.

- **Mac copy to Mac copy:** the editor with its counts for a folder of
  four files; **New files only**; the question opening by itself on
  the other copy; a new file there after 3 to 6 seconds, once, in its
  subfolder, and none of the earlier files; a file added while the
  receiver was closed arriving once after it started again (3 seconds
  after its start once the sender had seen it leave; 33 seconds in a
  run where the sender had not yet noticed); **Include existing
  files** with the second question, three saved and one "already
  there" for a file laid there by hand; **Pause** (nothing for 40
  seconds), **Resume**, **Check now**; **Stop receiving** and the
  sender's "stopped receiving this folder", **Ask again**; **Decline**
  on a new rule with no second question in 70 seconds nor after both
  were started again; **Stop sync** and "Stopped" on the receiver;
  both copies quit and started with a file added meanwhile: rules and
  permissions were there, that one file came, nothing twice; a rule to
  two copies with one allowed and one waiting; **Auto-sync this
  folder** from a review sent nothing, and Back led to the draft.
- **After files arrive, on a Mac copy:** one call for a batch of two
  files ("2 files saved · From MacBook Pro · …"); **Open folder** asked
  Finder once for a batch, with the file and the subfolder, and the
  real call returned without an error; **Save quietly** did nothing;
  a notification the system refuses put the line into the window. The
  copies' shell recorded these calls: **no banner of macOS was looked
  at**, and no click on one.
- **Emulator to Mac copy:** Android's folder chooser gave a path the
  app reads (`Pictures/…`), the count was right, files pushed into the
  folder arrived on the Mac copy after 5 seconds, also with Home
  pressed and with the screen off (no Doze, no battery saver).
- **Mac copy to emulator** (the emulator made findable by a played
  announcement and a relay): the question opened on the phone, the
  files were saved under `Download/File Syncer/<folder>` with their
  subfolder, the green line stood on Home while the app was in front,
  and with the app in the background Android posted one notification
  for a batch of two; its tap opened the app, and the line opened the
  folder's page.
- **The look:** every new page on the Mac copy in light and dark and
  in Russian, and the phone's pages in dark and Russian: nothing cut
  off or overlapping, and no layout error in a debug build's log.

Found by running it, and solved the same day: a device whose row was
made anew after it spoke from another address was offered as "Needs
update" where devices are chosen; the two red buttons that stop for
good could not be read on a dark screen.

Found and left:

- **A device that only ever spoke to this one and does not answer
  "who is there?"** reads "Needs update" in the list of devices to
  copy to, though nothing is known of it. Seen only with the emulator,
  which a Mac cannot reach; on a network where both reach each other
  the answer says what it can do.
- **A request for the earlier files that waits** leaves the sender's
  page saying "Up to date" and "All connected devices are up to date"
  above the device's own "Earlier files wait for approval".
- **The sender takes about half a minute to see that a receiver quit;**
  a file added in that time and a receiver back within it wait for
  the next look (33 seconds once).
- **The title in the bar** of the pages reached from the editor reads
  "File Syncer" on some and "Settings" on others.
- **A size under 0.1 MB reads "0.1 MB"** (a 9 KB file), as elsewhere
  in the app.

Nobody has seen yet:

- **Any of it between two real devices**, on a real Wi-Fi, with the
  published way of starting the app.
- **Android in the background for long**: Doze, a battery saver, a
  phone maker's own rules (`docs/lessons.md`, HONOR and Xiaomi), and
  what it costs the battery. Nothing keeps the phone awake while a
  batch arrives.
- **The Mac's banner** after a batch, and that its click shows the
  folder; what happens with notifications switched off in the
  system's settings (the app's own line is meant to stand in: seen
  only with a refusal that the test copy made up).
- **Show files** on a Mac, on Windows, and in Files on an iPhone or
  iPad; **Open folder** on Windows.
- **Folder access after a Mac update**: macOS asks again about the
  Documents, Desktop and Downloads folders for a new build. A source
  there should show "Folder access lost" until it is answered, and
  go on afterwards. The app is not sandboxed, so nothing else (no
  bookmark, no entitlement) should be needed: not tried.
- **The Mac's own folder chooser** for a source (the test copies were
  handed a path), and **Android's chooser for a folder on an SD
  card**.
- **A Mac that quits** (`AppLifecycleListener.onExitRequested` in
  `DesktopApp`): that macOS asks Flutter at all for this app, which
  lives in the menu bar, and that the two seconds are enough.
  **The window coming to the front** as the sign to look again.
- **Windows, an iPhone and an iPad**: none of it.
- **A large folder**: a count that follows it, a batch of 50 files.
- **The look beside the design's pictures**, Serbian, and
  **VoiceOver, TalkBack and Narrator**.
- **The app's roots** (`DesktopApp`, `PhoneApp`) have no test of
  their own; the Mac copies were started by a throwaway `main` that
  wires the parts as `desktop_main.dart` does, not by it.

Not built:

- **Any way to work while the app does not run.** By decision.
- **A Mac's wake is not signalled**: the look every 30 seconds picks
  up after it.
- **The question does not bring a computer's window forward and
  posts no notification.** A device nobody looks at shows the
  request only on Home and in Incoming folders.
- **"Found N files on reopening"** (the guide's line after a phone
  caught up): the engine does not say how many it found on a return.
- **"Confirm before including a file that may predate the rule"**:
  the baseline alone decides what is new.
- **A way to the system's settings** where notifications are off: the
  hint only says where the messages appear.
- **Android, Save quietly**: such files are not handed to the
  phone's index of media, so a gallery may show them late.
- **Windows has no system notification** (so: Show in app).
- **The book of a rule that ended is not pruned**; it grows by one
  row for each delivered file.
- **The tutorial film** does not show auto-sync.
- **The "i" that says how auto-sync works** (on the two rows of the
  settings and in the bar of each page of auto-sync, added
  2026-12-15) and what it opens were seen only in the widget tests:
  on no device, emulator or simulator, and its Russian and Serbian
  were read by nobody who speaks them.
- **Setup's new order** (Connect your devices first, 2026-12-15) was
  seen only in the widget tests, and the pictures in
  `designs/screenshots/` and the designs still show this device's
  name on top.

Known risks:

- **Each uploaded file is read twice** (the digest, then the upload):
  nothing for screenshots, slow for a very large archive.
- **A send by hand that waits for a device that is away also holds
  auto-sync to that device** until it is sent or given up.
- **Loop safety after a new key**: the paths auto-sync saved are
  dropped with the circle's rows, so a folder that received files
  under the old key could be made a source under the new one and
  send them on. The overlap rule still refuses the folders that are
  destinations now.
- **Any device of the circle can name another's id** (no keys for
  each device), and can open up to 10 questions on another.
- **A sender that skips the check** would save a second copy; the
  receiver does not compare contents on upload.
- **Fail first was not watched** for two small pieces: the chooser
  of a source folder (`chooseFolderToSync`) and the two rows of the
  settings. Their tests were written before the code but first run
  after it.

## The order of the devices: run on Mac copies and the emulator, not on real devices (2026-12-15)

Built on 2026-12-15 (`docs/decisions.md`, "The order of the devices on
Home") while the owner was away: **the decisions there wait for their
check.**

**Seen running on 2026-12-15** in the same run as auto-sync (above):

- **Mac copy, pressed from inside with a played mouse:** no hint with
  one device, **Drag to swap devices** with two; a drag lifted the
  tile, named its partner ("Swap with …") and swapped the two on
  release, with "Order saved on MacBook Pro." and **Undo**; the tick
  stayed with its device; a click still ticked and unticked; the hint
  was gone after the first move; **Help → Reorder devices** and a tap
  on the hint both led to "Choose a device to move." and "Swap … with
  which device?", and two taps swapped; **Undo** put them back; the
  order was there after the copy was started again.
- **Emulator, with a played finger** (`adb shell input motionevent`):
  holding a tile for a second lifted it, moving named the partner,
  letting go swapped and said "Order saved on Pixel 8."; a short tap
  still ticked; the order and the tick were there after the app was
  stopped and started.

Nobody has seen yet:

- **A real finger on a real Android phone and a real iPhone or iPad**:
  that 650 ms feels right, that a swipe on a tile still scrolls the
  grid and still pulls the page down to search, that the lifted tile
  stands clear of the finger (in the emulator it lay over its
  partner, whose rim could not be seen), that holding it at the edge
  of a grid with more than two rows scrolls at a pleasant speed, and
  that Android's own gestures at the screen's edges do not take the
  finger away.
- **The swap shown before the tile is let go of** (added 2026-12-15
  after the owner's try): the other tile travelling to the free
  place and home again, the dashed rim under the lifted tile, the
  lifted tile coming down where it was let go, and whether "the
  middle of the lifted tile" feels right under a real finger and a
  real mouse. Seen only in the widget tests, with gestures made by
  the test; on no device, emulator or simulator.
- **A real mouse or trackpad on the Mac**; Windows; a pen; a touch
  screen on a Windows laptop (the finger's way is built for it, never
  tried).
- **More than three devices**: a grid that scrolls, and a drag at its
  edge.
- **The short buzz when a tile lifts** (`HapticFeedback.lightImpact`):
  a test cannot feel it.
- **Alt (Option) with the arrows on a real keyboard**: on a Mac Option
  with an arrow may type or move something of the system's first.
- **VoiceOver, TalkBack and Narrator**: that the three actions are
  offered and named, that the place ("2 of 6") is read as the tile's
  value, and that a move is said once. The tests see only what Flutter
  hands to the system.
- **The look**: the rim, the paler place, the lifted tile's shadow and
  tilt, the dashed rim, and the line under the devices, light and
  dark, beside the design's pictures. Tests paint shadows without
  blur.
- **Low screens**: with the hint or the line there, the grid can show
  one row where it showed two (an iPhone SE, a split screen, a
  computer's small window under panels). It was measured in tests, not
  looked at.
- **Russian and Serbian** were checked for width (text ×2, a 320 wide
  phone, a small window), not read by a speaker.
- **The migration of a real `local.db`** from schema 3: tested on files
  made by the tests, not on the owner's.
- **Help on a computer**: that **Reorder devices** there goes back to
  the window's Home is one line in `window.dart` with no test of its
  own; the page itself is tested.

Known and left:

- The film in the app and `designs/screenshots/` do not show any of
  this.
- Text that runs right to left would have the arrows of Alt the wrong
  way round; no such language is offered.

## The pictures of 2026-12-24: one of each page, all painted

`designs/screenshots/` holds 19 pictures of the phone and 19 of the Mac
since 2026-12-24, of the branch `tutorial` (test version 2.7.9); its
page says what each shows. Left behind:

- **Every picture is painted,** none is a capture: a painted picture
  shows how a page looks in a state, not that the app gets there. The
  phone's status bar is drawn by the test, the Mac has no title bar.
- **One state of each page, light, English.** The dark look, Russian,
  Serbian, errors, questions and empty lists are not pictured, nor
  Windows, the iPhone and the iPad.
- **The tutorial film still shows the old app** (the entries below say
  where).

**Seen while every state was painted that day (972 pictures, not kept);
nothing of it was changed:**

- The Mac's guide says "Tap" in its part about Activity, "click"
  everywhere else.
- On the Mac at 810 wide: the sum at the foot of a review with two
  devices and copies breaks between a number and its unit ("1.2" /
  "GB to skip"); "Wi-Fi" breaks at its hyphen in the advice of Check
  connection; in Russian the control **All / Sent / Received** of
  Activity stands as three rows.
- In the small Mac window the dashed frame "Or drag files and folders
  into this window" is about 15 points wider than the tiles above it.
- A file with a **Resend** button shows the drawn sign in place of its
  own small picture (`_withAction` in `transfer_detail.dart` gives
  `FileThumb` no source).
- "update File Syncer there" begins in lower case where it stands alone
  on a tile.
- The editor of an auto-sync folder shows a laptop sign beside every
  device under **Copy to**, also beside a phone.
- Settings' row **Auto-sync folders** names the first folder that is
  not well, not the worst one; a rule whose device is away with files
  waiting still says "All connected devices are up to date".
- In Activity the line of one file repeats the whole transfer's count
  ("2 failed"), and with the small pictures turned off a film gets the
  photo's sign.

Two of that list were put right with the critique of the same day
(the next entry): the **Logs** card has its own heading, and Russian's
**Stop sending** is one line.

## What the critique of 2026-12-24 changed: seen only in tests and pictures

The eighteen findings of the critique were built that day
(`docs/decisions.md`, "The critique before the stores, and what it
changed"). Every change has tests, and the changed pages were painted
again for `designs/screenshots/`. Not seen, or left:

- **The larger tap areas were never under a finger.** That a bar's
  button answers on 48 by 48 and a link of Home 4 over and under what
  is drawn is shown by tests that tap at a point. Whether a thumb now
  hits them more easily, and whether a tap meant for the tile above
  **Search again** or for the line over a link ever lands on the link,
  is to be tried on a phone.
- **Home's new line and its height.** The devices keep the room they
  had (tested at four heights of a phone 411 wide, and painted for a
  phone as large as a Pixel 8 with six devices, also while a tile is
  moved); Home pays with air above and under. On a phone under 640
  high the cards are lower with the line (as under two panels). Under
  a panel of what runs the line is not shown on a phone; a computer
  shows it there too. With larger text nobody has looked at how many
  rows show.
- **The pages of auto-sync say "Settings" in their bar** also when they
  were opened from Home's line (and from the review's link, as
  before): the arrow leads back to Home.
- **The red ring** was seen only painted, light and dark. Whether it
  reads as "offline" at the size of a tile on a real screen, nobody has
  said.
- **Two buttons keep two lines in Russian,** on purpose: "Отправить 3
  новых файла" on the review and "Закрыть ссылку" beside "Отправить
  ссылку и код" on a link's page.
- **Home with no device says "No devices yet"** also on a device whose
  devices were all removed or that reset its encryption. That is true
  there too, but "your other device" may then be several.
- **The tutorial film and its step titles** still say what the app
  said before: the first screen's old texts, "Setup" as the settings'
  first section, a dot for offline.
- **The iPhone and the iPad** have none of this installed, and no
  picture; the line of auto-sync is not there by design.
- **Nothing in Windows was run.** The changes are Dart only and the
  Mac's tests cover the computer's pages.

## A device that cannot be reached is offline at once: seen on no device (2026-12-14)

Built on 2026-12-14 (`docs/decisions.md`, "A device that cannot be
reached is shown offline at once"). Everything below was seen only in
tests with fakes; nothing was run on a phone, a Mac, a laptop, an
emulator or a simulator.

- **The owner's sequence was not repeated**: close a laptop's lid, send
  it a text from the phone, see the tile turn offline as "Waiting for
  …" begins; cancel, see it stay offline; open the lid, see it online
  again after the next search (within a minute, or at once with
  **Search again**).
- **Whether two seconds are enough for a device that is there**
  (`Search.isThere`): a phone in power saving, or a computer that is
  just waking, may take longer to accept a connection. It would then be
  shown offline until the search that follows finds it (since
  2026-12-19 that search gives an announced device two seconds as well,
  and any address that takes the connection the rest of them), while a
  send to it still goes through, since it tries for longer. Not measured
  on a real phone at rest.
- **How long a send takes to find out** that a sleeping device is not
  there was not measured either: the look for its announcement (up to
  5 s) and then the connection to its last address (3 s) come first, so
  "at once" is some seconds after **Send**. The question at the press
  of a card is what makes the tile turn before that.
- **A sleeping Mac or PC may still answer for a while** (wake on
  network, Power Nap): what the tile does then is not known.
- **Known limit:** a device that answers a request to send with an
  HTTP error counts as "not found" and is offline for the about three
  seconds of the search that follows. The same device, when its check
  for duplicates fails while it does answer "who is there?", is shown
  as offline in the review (checked when its send starts) while its
  tile stays online.
- **The search that follows runs beside a send that waits**, once each
  time a device falls silent. A search every minute is still not
  started while something is sent or waits.

## The numbers of a transfer's panel stand still: seen only in tests (2026-12-14)

Built for 2.2.1 (`docs/decisions.md`, "The numbers of a transfer's
panel stand still"). Seen only in tests (`hero_steady_test.dart`), in
the test's font: on no phone, in no window, with no real transfer.

- In the tests, at the usual text size: one line in the small window
  (420 wide) and the wide one (1190), also side by side there; two
  lines (amount, speed) on a phone (396 and 320 wide) and in the
  standard window (810), alone and side by side. With text twice as
  large: three lines on a phone and in the standard window alone (the
  amount is cut after "of"), two elsewhere. A real device's font is
  another, so where one line fits may differ there; that it does not
  change while a transfer runs does not depend on the font.
- **Before the first bytes of an arrival are measured** its panel has
  no numbers, no percentage and no bar yet; when they come, the panel
  grows once. Not changed.
- A number larger than the widest that was measured (more than
  999.9 GB, or a count of files with more digits than the total) is
  drawn on its line all the same and may be cut at the panel's edge.

## A device that talks to us is online: seen on no device; the Windows delay is not explained (2026-12-14)

Built for 2.2.1 (`docs/decisions.md`, "A device that talks to us is
online"). Seen only in tests, with made-up devices and, for the
receiver, connections from the same computer.

- **Nobody has seen** a tile turn green on a real device when something
  arrives from a device the search had not found, nor the address of a
  real connection on Android, Windows, iPhone or iPad. On a listener for
  both kinds of addresses an IPv4 device may be handed over as
  `::ffff:a.b.c.d`; that is turned into the IPv4 address
  (`plainAddress`), tested with a made-up address and with a loopback
  connection on the Mac only.
- **A device that speaks from an IPv6 link-local address** is listed
  where it was last found, or not at all when it was never found: such
  an address cannot be asked back without the network card's name.
- **Not explained:** why the Windows laptop's own search did not find
  the Android phone for about half a minute, with **Search again**
  pressed, while the phone was reaching the laptop. The search asks
  every address of the home network directly as well as listening to
  announcements, so the phone should have answered. Not looked into: it
  needs those two devices, or a log of **Check connection** from the
  laptop at that moment. What was built hides the effect, not the cause:
  a device that only waits to receive and never speaks is still found
  late there.
- "Who is there?" and the check for duplicates do not say who asks, so
  they do not count as contact. Making them count changes what travels.

## Sharing into File Syncer on Android: seen on the emulator, on no real phone (2026-12-14)

`docs/decisions.md`, "Sharing into File Syncer on Android".

- **Seen on the emulator** (Android 15, a debug build, sample pictures
  and texts, shares played with `adb shell am start` and, once, the real
  share sheet of the emulator's Files app with three pictures chosen):
  File Syncer is offered for `SEND` and `SEND_MULTIPLE` of pictures,
  video, a zip, plain text and `*/*`, with its name and icon; a share
  with the app closed starts it (before the setup: the first-start page,
  and the panel on Home once the device is set up; after it: Home with
  the panel, or the review when a device is ticked); a share with the
  app open or in the background comes to the same process and the same
  task, with the review that was open still open and the new share held
  behind it; one picture, three pictures ("3 files ready to send, 4.2
  MB"), a zip, a text and a link (in **Send text**, the subject left
  out); a contact's card, which has no path, was copied to
  `cache/picked/<number>/Sample Contact.vcf` and the copy was gone after
  **Cancel** on the panel, after **Cancel** of the review, and after a
  second share took its place (the empty folder stays until the next
  start); a picture without leave to read gave "Couldn't read 1 file",
  the same picture with leave was listed; the panel sideways and in the
  dark look; Back from Home went to the app that was in front before
  (Settings, the Files app); the recent apps had the app once; with the
  screen swiped away and the app still receiving, a share opened the
  screen on the same process.
- **The ticked device of those runs was made up** for looking, in a
  build that was not kept: a "MacBook Pro" that was never there. **No
  shared file was sent to any device.** **Send** of a review that came
  from a share is the same code as after **Files**, but nobody pressed
  it.
- **Change devices, and shared files that keep (2026-12-16).** Seen on
  the emulator (`fs_redesign`, API 35, debug build) with two played
  devices, "MacBook Pro" and "Windows PC": two pictures shared from
  Android's Files with the app closed and "MacBook Pro" ticked opened
  the review with **Change devices**; it led to Home with "2 files
  ready to send"; the other device was ticked and **Review** listed
  them for it; the system's Back kept them, and so, by the pictures
  taken after them, did the arrow and the review's **Cancel**; **Send**
  delivered both to "Windows PC" and nothing to "MacBook Pro"; the
  cards were back after **Done**; shared once more with the app
  running, **Change devices** and then **Cancel** on Home let go of
  them. Not seen: a real phone; files that are copied for sending
  (these two were read where they lay, so that the copies stay through
  the way back and go with **Cancel** is in the tests only); Russian
  and Serbian on a device (the widths are tested); the button on a
  computer, where nothing shares into the app.
- **A shared text is still lost when its box is closed** without
  sending, and the devices cannot be changed from the box either: the
  same wish as for files, not built. Files chosen inside the app are
  also given up with their review; **Change devices** could be offered
  there the same way.
- **The clock and the Settings button of the computer's window** take
  the focus back only when they were reached with the keyboard (mended
  2026-12-16). Seen in tests only: no Mac copy was clicked.
- **Not seen at all:** a real phone; the apps people share from (the
  gallery apps of Xiaomi, HONOR and Samsung, Google Photos, messengers,
  browsers, a cloud's app whose files are not on the phone), each of
  which may name its files in its own way, send a text beside a picture
  or give no leave to read; "Preparing files" and its **Cancel** on a
  phone (only in tests: no big stream without a path was at hand); a
  share of a hundred photos; a share while the phone is locked or the
  app frozen by the phone's power saving; Android older than 15; a
  screen reader on the panel.
- **The panel is not designed.** It is made of the app's parts
  (`shared_panel.dart`); its words are the builder's. A designer is to
  draw it, and the handoff in `designs/latest/` does not have it.
- **A held share is gone when Android ends the app's process**, and so
  is a list under review: nothing is written down.
- **Ideas, not built:** Direct Share (each device of the user as a
  target of its own in the share sheet, sending without Home); adding a
  second share to what is held instead of replacing it; a word on the
  setup pages that a share is waiting.
- **Not built on the other systems:** sharing into the app on iPhone
  and iPad (a share extension), on the Mac (a share menu entry, a drop
  on the Dock icon) and on Windows ("Send to", "Share"). Their shells
  answer nothing (`Shell.takeShared`).
- **The tutorial film** does not show sharing from another app.

## The check for duplicates: built with its pages, seen only in tests (2026-12-14)

What travels, the receiving side, the sending model and the pages
(`docs/decisions.md`, "Checking for duplicates before sending").

- **Nothing was run on any device, emulator or simulator.** Everything
  was seen in the three test suites on the Mac only, with temporary
  folders: the receiver's rules against real files, the app's client
  against the real receiver in one process, the controller against a
  made-up device, and the pages as widgets with made-up lists (phone
  396 x 840 and 320 x 640, windows 420 x 540, 810 x 620 and 1190 x 735,
  three languages, text at twice its size). Nobody has seen "Review
  before sending", Edit selection, the question or the results on a
  screen; the colours of both themes were looked at in pictures drawn
  by the tests only.
- **Not seen at all:** Android's shared storage (whether a file another
  app wrote there can be read for its digest, and what the disk says
  about capitals), iOS, Windows (the names Windows changes, links), a
  folder on an external or network disk, a file of several gigabytes
  on a phone, a screen reader, the keyboard alone.
- **How fast a phone reads a film for its digest is not measured.** The
  reading runs in pieces on the app's own thread (Dart's SHA-256, not
  the system's). If it is too slow, or the screen stutters, it belongs
  in an isolate or in native code. The two sides also read one after
  the other, not at the same time.
- **A device that is still waited for is checked without saying so.**
  One that came back before Send says "Checking for duplicates…"; one
  that the send waits for keeps its waiting words until the check is
  over, and how far that check is, is not shown.
- **The tutorial film shows the old review.** Its step "review and
  Send" (around 1:01.5) shows "Review files" with rows and a cross; the
  app now shows "Review before sending" with cards. The film and its
  captions are unchanged.
- **The hint of the tutorial's step** still says "Check the names, then
  tap Send": the button now reads "Send 3 new files" or the like.
- **Left out of the design:**
  - "Edit selection" on the sender's page after a decline;
  - offering again a file that was taken out in Edit selection (the
    design's list keeps every file that was picked);
  - keeping the findings of unchanged files when the list is edited
    (a fresh check instead);
  - telling "the file changed" from "the destination changed" in the
    review: both lead to a fresh check, a changed destination only when
    the device answers `stale` at **Send**;
  - a lost acknowledgment still leads to a second, numbered file after
    a resend, as before the check;
  - a file that could not be verified when a device that was away is
    checked at the start of its send is sent, not asked about;
  - why a file could not be checked (`FileFinding.why`) is not said on
    the page: only which file;
  - the system's notification of an incoming request still says "… wants
    to send 8 files", without new files and copies apart.
- **Known to be imperfect:** the token of the receiving folder is new
  after the receiving app starts again, so a list confirmed across such
  a restart ends with "the receiving folder changed" though it did not.
  A link inside the receiving folder that leads to another place inside
  it is refused like one that leads outside. In the smallest window
  with text at twice its size a row of Edit selection can be higher
  than the part of the list in sight; it still takes the tap.
- **No longer used:** the words "Don’t send NAME" (`leaveOut` in
  `l10n.dart`) and `FileRow`'s round cross have no page any more;
  `SendController.leaveOut` and `sendPrepared` are called by tests only.

## Resend said "can't be read" for a film that was still on the phone: not explained (2026-12-14)

What the owner did on an Android phone with the test build: one large
film (.mkv, picked with **Files**) to a computer; the computer's app
quit in the middle; "Delivery incomplete · Connection lost" left open;
the computer's app started again; **Resend** → "Can't be read on this
device any more: …".

- **What the Dart code does was followed and is right for this
  sequence.** A test does exactly it (one file, the connection gone
  after the three automatic restarts, the result left open, a search
  that finds the computer again, then `resendPlan` and `resend`), for a
  copy made for sending and for a file sent from its own path: both go
  again. Nothing in the app deletes a copy while its result is on the
  screen or on Home's panel; the app has one engine on Android, so the
  clearing at start-up (`phone_main.dart`) cannot run beside a result.
  So at that moment the phone refused `open` on the file the send had
  read a minute before.
- **Not known: which of two it was.** (1) The film had no path the app
  could read when it was picked (no all-files access, or a provider
  without a path), so `MainActivity.copyToCache` made a copy of the
  whole film in the app's cache (`cacheDir/picked/…`), and Android took
  it away: the system may clear an app's cache at any time when it
  wants room, and a copy of some gigabytes is far over the cache's
  share. (2) It was sent from its own path and the system refused to
  open it again, for a reason nobody has seen.
- **What was done so that the next time tells:** the log of **Check
  connection** gets one line for each file that cannot be opened for a
  resend: whether it was the copy made for sending or the file's own
  path, whether it is still there, and the system's error number
  ("Resend: a file cannot be read (the copy made for sending, not
  there, error 2)"). Never its name or path. And the question no longer
  says of a lost copy that the file cannot be read: it says "The copy
  made for sending is no longer on this device: … Choose again to
  send."
- **To do, on the phone:** do it again with a large film, and read the
  line in Settings → Check connection within the hour. If it says "the
  copy made for sending, not there": keep the copies out of the cache
  (the app's files folder, cleared at start-up as now), or better send
  such a file without a copy (keep the document's address and the
  permission to read it, and read it through the system). If it says
  "its own path": the error number says what to look for.
- Seen only in tests; nothing of this was run on a phone.

## A chosen device's tile stands out more; three tests fail on a busy Mac (2026-12-14)

- The owner found a chosen tile too hard to tell from the others, and
  its name moved to a second line when ticked. Now the name always
  leaves the tick's room, the tick is larger (21), the rim is 3 wide
  and the fill is stronger in both looks (as strong as the words on it
  stay readable: 4.5 to 1). This is stronger than the V03 drawing; the
  designer has not redrawn it. Seen only in tests.
- **Before 2.2.1 was published (2026-12-14)** the whole app suite was
  run four times: each time one or more of the tests below failed, a
  different one each time, and `send_check_test.dart` alone passed
  eight times out of eight. In "that has everything gets nothing" the
  device got an offer without a plan: with the test's limits of a few
  milliseconds the check at the start of the send ran out of time, and
  the app took its safe road (send unchecked, skip nothing). The app's
  own limits are seconds.
- **Tests that depend on the clock fail when the Mac is very busy**
  (load over 20): "the screen is not told more than five times a
  second" in `send_controller_test.dart` and two of "a device that was
  not there at the review" in `send_check_test.dart`. Alone, and in a
  whole run on a quiet Mac, they pass. To do: give them a clock of
  their own.

## The test build with all of Tide and V03 is on four devices (2026-12-14)

Test version 2.2.0 (inner build 11) on the Windows laptop, the Mac and
two Android phones.

- **Seen on the laptop (Windows 10):** the app builds with everything in
  it, starts, shows the violet Home with the gradient, the moon button,
  the four cards (three since Media was taken off computers, not yet
  seen there) and the tiles of two devices found.
- **A running app did not notice that another device now says its
  type**: the laptop's app was started while the other devices still ran
  the build before; after they were updated and announced `type`, its
  tiles kept the neutral picture until its app was started again.
  **The cause:** nothing had searched. The list shows what the last
  search found, and a search ran only at the start, when the window came
  to the front and on **Search again**; each search does read the type,
  the name and the folders flag anew (tests had that already). **Fixed
  in Dart:** while the app is on the screen it searches again every 60
  seconds, without a word (`docs/decisions.md`, "A running app looks
  for the devices again by itself"). **Seen only in tests.** Not seen on
  any device: that the tiles change within a minute; that Windows calls
  a window behind another program's "inactive" and a window closed to
  the tray "hidden", as the app takes it (if it says "hidden" for a
  window that is only behind another, nothing looks until it is clicked;
  if it never says "hidden", the app in the tray goes on searching every
  minute); whether **Search again** alone would have done it on the
  laptop (by the code it does); and whether Windows hands a new search
  an old announcement of a device it knew (then the type comes from the
  device's own answer to `GET /who`, which wins over the announcement
  when it arrives; a device that is announced but does not answer that
  question would keep the old type until it does).
- Everything else of stages 2 and 3 and of V03 is unseen on real
  devices until the owner tries it.

## V03 Soft Colors, the last step: sorting and dates in the review, lists that scroll alone, the files that move kept in sight: built, seen only in tests (2026-12-14)

`docs/decisions.md`, "V03: sorting the review, and lists that scroll
alone".

- **Nothing of it was seen on a device, an emulator or a simulator.**
  Everything is from the tests: the orders, the rows, what stays and
  what scrolls, the list of a transfer holding its place. The three
  builds compile (`flutter build apk --debug`, `flutter build macos
  --debug`, `flutter build ios --simulator --debug`); none was run.
- **The Android part that says a document's date** (`changedAt` in
  `MainActivity.kt`) was compiled and never run: not seen which of
  `last_modified`, `datetaken` and `date_modified` the photo picker and
  the providers of real phones give, nor whether a date in seconds and
  one in milliseconds are told apart rightly by every provider (the app
  trusts the column's name). A wrong date would be shown and sorted by;
  nothing else depends on it.
- **No date on iPhone and iPad**: every pick there is a copy, and the
  original's date is not asked for. **Date** is not offered there. To
  have it: the photo's creation date needs the picker opened on the
  photo library and the library's permission (`PHAsset`), a file's date
  needs the picker to open the file in place and not hand over a copy.
- **A date that the file system reports wrongly** (a card or a network
  disk that sets every date to the copying, a file whose date lies in
  the future) is shown as it is.
- **A picked picture's small picture** was never seen: the test sees
  that it is asked for no wider than its place and from the right file,
  not that it appears. Not tried: a HEIC photo on Windows or an older
  Android (it keeps the drawn picture where it cannot be decoded), a
  hundred large photos scrolled fast, how long the first ones take. A
  film has the drawn picture; a small picture of a film is not built.
- **The review's rows are not grouped by folder** in any order: each
  row names its folder, as before. The design does not group them
  either.
- **The scroll bar inside the cards** is Flutter's own thin one, shown
  whenever the list is longer than its card; its look on each system
  was not seen.
- **Short pages.** Where the fixed parts leave the rows too little, the
  page scrolls as a whole and the list keeps its small height inside
  it: a list inside a page that scrolls. A row that is higher than that
  small list (a very long name at twice the text size on a narrow
  phone) can only be read by scrolling the list too. Not seen on a
  device; the tests see that nothing overflows and every button can be
  reached.
- **A computer's small window (420 x 540)** shows one file that moves
  and "and 2 more", where the design draws three in lower rows; with
  both directions under two tabs at that size the page scrolls as a
  whole. The design's lower panel and hidden heading for that size are
  not built.
- **Holding the row that is read** uses the height of that row for the
  rows that moved past it and sets the list right after one frame where
  they were of another height (a file with **Resend**, a name on two
  lines): for that one frame the list may stand a few points off. Seen
  only in tests, where the rows are alike.
- **No row moves with an animation** between the groups of a transfer;
  the design's prototype does not animate that either.
- **The design's own media gallery is deliberately not built** (the
  grid of recent photos with All, Photos and Videos, the selection kept
  between filters): the app opens each system's own picker, which needs
  no access to the whole library. The design's "add more folders" to a
  list that is reviewed is not built either.
- **The film** shows the review without sorting and the pages of a
  transfer with "Show all". Its step "review and Send" (1:01.5) shows
  the old review.
- **Words cut in two**: the new rows hold in the three languages at
  text x2 at every tested size, in both looks.

## V03 Soft Colors, the second step: device pictures, the device type, the grid, Media on computers, Folders on iPhone: built; one thing seen in the simulator (2026-12-14)

`docs/decisions.md`, "V03: device pictures and the device type", "No
Media card on computers", "Folders on iPhone and iPad".

- **Seen in the iOS simulator** (an iPhone 17, with `tool/ios_drive`,
  sample data): Home with the four cards; **Folders** opens the Files
  picker; a folder with a file, a folder inside it with a file, an empty
  folder and a hidden file was opened, and Review listed the two files
  with the folders they lie in; **Cancel** in Review removed the copies;
  the picker closed with its cross led back to Home, and opened again
  afterwards.
- **Not seen there:** a large folder (the "Preparing files" page and its
  **Cancel** while a folder is copied are in the tests only), a folder
  from iCloud Drive or another app's storage (what the security-scoped
  access is for), a file that is only in iCloud ("Couldn't read the
  folder"), an iPad, a real device, and a send of the folder to the end
  (the simulated app had nobody to send to).
- **Everything else was seen only in tests**, and in pictures painted by
  them: the tiles and their grid, the cards at the foot, the Device type
  page, the type travelling and being remembered.
- **Media on computers was taken out again** the same day
  (`docs/decisions.md`, "No Media card on computers"). A computer's Home with
  three cards was seen only in tests: one row of three at 420 × 540,
  810 × 620 and 1190 × 735, the words whole in the three languages at
  text ×2 in both looks. The Mac app compiles without the Swift for it
  (`flutter build macos --debug`); it was not run, and nothing was
  built on Windows.
- **No two real devices have exchanged a type.** The owner's devices
  run a test build from before; updated one by one, the not yet updated
  ones show the neutral picture for a while, and nothing else changes.
- **An iPad starts as "Phone"** until its owner chooses Tablet: the
  design says to assign the type by the kind of app, not by the model.
- **The Android build** compiles (`flutter build apk --debug`); nothing
  was run on the emulator or a phone.
- **The design's "add more folders" and its media gallery** are not
  built; sorting in the review came with the last step, above.
- **The film** shows Home before the tiles.
- **Words cut in two on the computer**: the list in `window_test.dart`
  (`knownCuts`) is as it was; the new row and page of the device type
  hold in the three languages at text ×2 at every tested size.
- The iOS build leaves `xcshareddata/swiftpm/` folders under
  `app/ios/` that git does not know; they were left where they are and
  not committed.

## V03 Soft Colors, the first step: colours, the theme choice and the four cards: built, seen only in tests (2026-12-14)

`docs/decisions.md`, "V03 Soft Colors: colours, themes and the four
cards".

- **Nothing was seen on any device, emulator or simulator.** The
  builder looked at pictures painted by the tests (Home, Settings, a
  transfer and the first start, in both looks, in Roboto) beside the
  design's pictures; nobody has seen the app itself in these colours.
- **The Mac's title bar and menus following the chosen look**
  (`setAppearance` in `Shell.swift`) were compiled
  (`flutter build macos --debug`) and never run. Not seen: that the
  title bar turns with Light and Dark, that System follows macOS again
  at once, that the menu bar's menu and the folder chooser look right,
  and how the plain title bar sits over the top of Home's wash.
- **On Windows the title bar stays the system's**: a dark app under a
  light title bar when Dark is chosen on a light system, and the other
  way round. Not built.
- **Android's and iOS's bars**: the tests see the style Flutter is
  given (light signs over a dark page for a chosen Dark on a light
  system); nobody saw the bars.
- **The first frame at the start** has the system's look until the
  settings are read; with Light chosen on a dark system that may be a
  dark blink. Not seen, not measured.
- **Left out of the design**: the media gallery (deliberately: see
  the last step, above), the top bar with Help on the page of a
  transfer (the design draws the three buttons there too; the app's
  transfer page has its own bar). The device pictures, the grid and the
  device type came with the second step, above.
- **A switch between the looks runs Flutter's short fade** of the theme
  (about a fifth of a second). The design says "in place"; whether the
  fade is wanted was not asked.
- **Home's panel of a send that went well** (green) is not in the
  design's dark set; it keeps the builder's dark words on the pale green.
- **The film and its poster** still show the earlier colours and the
  earlier Home (`CHANGES.md` says to refresh them after the build).

## Tide, the last step: built, seen only in tests (2026-12-14)

Resend (`docs/decisions.md`, "Manual resend"), the folders in the
question and in the review ("The offer carries folders; a device says
it keeps folders"), the page of an update and the short guide ("Tide:
the update offer and help").

- **Nothing of it was seen on a device, an emulator or a simulator.**
  Only unit and widget tests, at 396x840, 420x540, 810x620 and
  1190x735, in three languages, with the text twice as large.
- **Resend, not seen:** a real file sent again to a real device; a
  device that had the file after all (it should keep both, the second
  as `name (2).ext`); a resend that waits for a device that sleeps; an
  iPhone's photo copies and an Android document's copy kept until
  **Done** and gone after it (look in the app's cache); a source on a
  disk that was taken out.
- **Resend, not built:** across a restart of the app (what each device
  has is kept in memory only; after a quit, send the files afresh);
  from a result that was closed with **Done**; asking the other device
  whether it has a file whose connection broke (it counts as missing).
  A file found unreadable keeps "Needs attention" until the result is
  closed, even when the file comes back.
- **Folders, not seen:** the tree in the question on a real device,
  from a real folder; a 2.1.2 or 2.1.1 device receiving a request with
  folders in its list, and announcing beside a device that says
  `folders` (both hold in tests against today's code, and the published
  code was read, not run); the note on the review.
- **Folders, imperfect:** which devices keep folders is remembered
  only while the app runs, so a device that is off since the app
  started gets the note "may save these files without their folders"
  although it may be up to date; so does every 2.1.2 device, which
  keeps folders and cannot say so. The question shows the folder's name
  as it was sent, not the "Trip (2)" it may become. A folder with no
  file left under the cap shows no row. The notification about the
  question still says only how many files.
- **The update page, not seen:** on any device; a real update from a
  version with this page (the first one that can show "You're up to
  date" is the version after the next: the version that begins the
  update must already write the number down); a Mac whose app was
  replaced by hand; Windows, where the app restarts by itself, showing
  the page in a window that was closed to the tray (it is not brought
  forward for it, by intent).
- **The update page, left out:** it is a page of its own, not a part of
  Settings › App as the design draws it. **Check for updates** in the
  settings still starts an update at once when there is one, without
  the offer first. The stage the design calls "Get the Mac update" is
  not a page: on a Mac the sentence stands under the news, and **Open
  download page** opens the browser at once.
- **The guide, not seen** on any device. Its second step says "a green
  dot means a device is online", the design's words: check them against
  Home on a real device. The film it leads to still shows 2.1.0.
- **Copies after a crash.** Copies made for sending are deleted when
  their result goes or the app closes in order. If the app is killed
  while it holds some, they stay in the system's cache folder
  (Android: `cache/picked/`; as before for a kill in the middle of a
  send). Nothing clears them at the next start; the system does when
  it needs room.

## Tide: following a transfer: built, seen only in tests (2026-12-14)

The page of a send and of an arrival, their waiting states and their
ends are rebuilt (`docs/decisions.md`, "Tide: following a transfer").

- **Nothing of it was seen on a device, an emulator or a simulator.**
  Only widget tests, and pictures rendered from them, at 396x840,
  420x540, 810x620 and 1190x735, in three languages, with the text
  twice as large. Not seen: a real transfer moving the bars and the
  three files at once; the clock of a waiting device counting down;
  the two tabs and the two columns with real transfers in both
  directions; resizing a real window; **Show in Finder**, **Show in
  Explorer** and **Open in Files** after a real arrival, and the folder
  line for a folder that was renamed ("Trip (2)"); VoiceOver and
  TalkBack reading the changes; the keyboard in a real window; the
  dark look.
- **Not built:** the reasons "no space" and "folder not reachable" on
  the receiving page; Help and Settings buttons in this page's bar.
- **Small:** the widgets of `transfer_detail.dart` have no test file of
  their own; they are tested through the three pages' tests.

## Tide: first start, pairing and settings: built, seen only in tests (2026-12-14)

The first screen, **Add another device**, **Join my devices**, the
settings with their three sections, **Encryption & recovery** and Check
connection have the design's look and the new names
(`docs/decisions.md`, "Tide: first start, pairing and settings").

- **Nothing was seen on any device, emulator or simulator, and no app
  was built.** Only Dart changed; the widget tests ran on the build Mac.
  Nobody has looked at one of these screens with their eyes: spacing,
  the drawn pictures of the two devices with the arrow (`CodePath`), the
  colours in the dark, the real fonts.
- **Fit was tested, not seen:** phone 396 × 840, a computer's window at
  420 × 540, 810 × 620 and 1190 × 735, in three languages at twice the
  text size, in Roboto. Segoe UI and San Francisco are other widths.
- **The Russian and Serbian words are the implementer's** and were not
  read by the owner: the three sections above all («Устройства», «Приём»,
  «Приложение»; „Uređaji", „Prijem", „Aplikacija").
- **Start at login that the system refuses** was tried only with a fake
  `reg` and a folder that cannot be written. On a Mac a refusal is a
  file that cannot be written; whether macOS can refuse in another way
  that the app does not notice was not looked for.
- **The keyboard in the settings on a computer:** Escape and ⌘, were
  tested; the order of Tab through the three sections and the cards was
  not walked through, nor a screen reader on any system.
- **The tutorial film shows
  the old names and the old screens** ("This is my first device", "Join
  other devices", "Add a device", the old settings). `README.md` is
  updated; `tool/whats_new.json` keeps the words of the versions it
  describes.
- **Left out:** the design keeps the three sections visible over a page
  opened from them; here such a page covers them. The join page does
  not say how many devices are left. "Set up later" and the design's
  page of digits after **Set up my first device** were not built, by
  decision.
- **Comments in `protocol/` and `receiver/` were renamed with the
  buttons**; a few of those lines are now longer than 80 letters.
- Older entries below still say "Start over", "General" and "the name
  box" where they describe what was seen then.

## The local database and the known devices: built, seen only in tests (2026-12-14)

The app has a SQLite database beside its settings file, and remembers in
it each device of the circle it has reached and when
(`docs/decisions.md`, "The local database" and "Known devices and last
seen"; `docs/how-it-works.md`, "The database and the known devices").
Home lists those devices also when they are not around, and no device is
ticked by itself any more.

- **Nothing was seen on any device, emulator or simulator.** The
  database was opened only by the tests, on the build Mac, with the
  Mac's own SQLite library. Nobody has seen the file `local.db` made by
  an installed app, on any system.
- **The Mac app and the Android app were built with the new library
  (release builds, 2026-12-14) and not installed or started.** The APK
  holds `libsqlite3.so` for its three kinds of processor and is about
  5 MB bigger (79.1 MB, from 74.1 MB for a build made earlier the same
  day). Whether the library loads on a phone or a Mac was not seen.
- **The Windows and the iPhone and iPad builds were not tried** with
  `sqlite3` and `sqlite3_flutter_libs`. If the library does not load on
  a system, the app is meant to start without a database and say so in
  one line of its log; that path was tested only by closing a database
  under the app in a test.
- **`sqlite3_flutter_libs` has reached its end** (the newest one on
  pub.dev is marked `eol`): the `sqlite3` package from 3.0 on brings
  the library by itself with a newer build mechanism. The app uses
  `sqlite3` 2.9 with `sqlite3_flutter_libs` 0.5, the last pair of the
  old way. Moving on is a task of its own and needs every system built.
- **There is no way to forget one known device.** A device that was
  given away, or an app that was installed again while its device was
  not ticked (it then has a new id), stays in the list as offline
  until this device changes its circle (**Join my devices** or
  **Reset encryption**). Only a ticked device that comes back
  under a new id, with the same name, has its old row replaced.
- **Home still shows an offline device with "Not found in last
  search"** and nothing of when it was seen. The time is in the model
  (`DeviceChoice.lastSeen`, `seenAgo`); the words and the tiles are the
  next step.
- **A user who updates has nothing ticked by a search any more.** Their
  ticks from before stay. But a new user, with one other device, now
  has to tick it before **Send file** works; the old screens say only
  that the buttons are off until a device is ticked. The next step's
  Home is designed for this; until then it is a step back in ease.
- **The first search after the update fills the known devices**: until
  a device is found once (or sends something), it is not known, and it
  is listed only while it is found or ticked, as before.
- **A file moved aside as damaged stays for ever** (`local.db.damaged-…`
  in the app's data folder). Nothing cleans these up or tells the user.
- **An older app installed over a newer one** would move the newer
  database aside and start empty. Not tried.
- **The rows now move**: a device that goes offline drops below the ones
  that are online at the end of a search. Whether that is pleasant in
  the old list was not seen.

## Tide: review, text, question, received text: built, seen only in tests (2026-12-14)

The review of the files, the writing of a text, the question about
incoming files and a received text are rebuilt to the design "Tide"
(`docs/decisions.md`, "Tide: review, text, question, received text").

- **Nothing was seen on any device, emulator or simulator.** Not the
  phone, not the iPad, not the Mac, not Windows. Only the widget tests
  ran: a phone at 396 × 840 and 320 × 568, a computer's window at
  420 × 540, 810 × 620 and 1190 × 735, in three languages, at text ×1
  and ×2. No picture of these pages was compared with the design's.
- **The Mac's new path was never run.** The question and a received
  text inside the Mac's window, and the window coming forward for them
  (`showWindow` in `Shell.swift`), were compiled (`flutter build macos
  --debug`) and nothing more. To see on a Mac: a question while the
  window is closed, while the app was started hidden at login, and
  while another app is in front; that Space or Return typed at that
  moment does not answer it; a received text the same way; that the
  window's own notification of saved files still comes. The Swift of
  the two old panels was deleted, about a thousand lines.
- **Paste was not tried on a real system.** Android shows its own
  "pasted from your clipboard" notice; an iPhone asks "Allow paste?"
  the first time, and what the page says when that is refused was seen
  only with a played refusal. The caret and the selection after a paste
  with the on-screen keyboard open were not seen.
- **The on-screen keyboard was played with a number** (the test's bottom
  inset). That the foot's buttons really stand over a real keyboard on a
  small phone, and how little of the field is then left, was not seen.
- **Selecting inside a received text** (handles on a phone, ⌘C / Ctrl+C
  on a computer) inside the card that scrolls was not tried.
- **Left out, on purpose**: the note about older receivers losing
  folders and the folder tree in the question (both need a protocol
  addition); the notice about waiting for offline devices; the
  progress and result views, which keep the earlier look and its
  buttons until their step. The review turns into that older-looking
  page at Send.
- **Small differences from the drawing**: the folder's picture in the
  review's head is the plain folder symbol, not the design's
  illustration; the size reads "18.0 MB" where the design writes
  "18 MB"; Cancel and Send stack on a phone when a word would be cut,
  which the test font makes more often than a real font will.
- **The dark theme of these pages was not looked at**; the PDF picture
  keeps its light pink in the dark.

## Tide: Home is built, seen only in tests (2026-12-14)

Home on a phone and on a computer is rebuilt to the design "Tide"
(`docs/decisions.md`, "Tide: Home"): device tiles with their presence,
the cards **Files**, **Folder**, **Media** and **Text**, panels above the devices in
place of Activity.

- **Nothing was seen on any device, emulator or simulator.** Not the
  phone, not the iPad, not the Mac, not Windows. The builder looked at
  pictures that the tests painted (a phone and a computer's window, in
  English and in Russian at text ×2, light and dark), which have no
  system fonts, no shadows of the system and no real pointer. Everything
  else was judged by the tests.
- **The Media card on Android was never run.** `MainActivity.pickMedia`
  (Kotlin) was only compiled (`flutter build apk --debug`): not which
  picker opens on which Android, not picking several, not what a picked
  photo or video is sent as (from its own path, or as a copy in the
  cache when the picker gives no path), not the fallback to the chooser
  of documents. To try on the emulator and on a real phone.
- **The four cards have no design yet.** The owner will send one; the
  layout, the colours of Folder and Media and the picture of Media are
  the builder's (`docs/decisions.md`).
- **An iPhone's Files and Media cards open their pickers with no
  question before.** The Swift was not changed (the same `pickFiles`
  with `files` or `photos`); seen only in tests with a fake channel,
  not in the simulator.
- **A Mac's Folder card**: the Swift of the folder chooser was changed
  by three lines (no starting folder when none is given) and compiled
  (`flutter build macos --debug`); the chooser was not seen. It still
  offers "New Folder", as for the receiving folder.
- **Windows was not compiled.** Its Dart changed (no question before
  the file dialog; the folder dialog straight from the Folder card).
- **A tablet and a phone held sideways have no design.** An iPad shows
  the phone's column 720 wide; a phone sideways puts the cards beside
  the devices. Both are the builder's guess and only tested for
  overflow and reach.
- **The dark theme of home was not reviewed** by the owner.
- **"Online" in green on a ticked tile has a contrast of 4.0** on a
  phone (`#008060` on `#DAEAFF`, the design's own pair), under the 4.5
  that small text wants. Kept as drawn; the owner has not been asked.
- **The panel of sends that wait counts down by the second** with a
  timer of home's own, from the time the controller gave it last. Not
  watched against a real wait.
- **Reduced motion** stops the dots of "Searching" in the tests; not
  tried with the system's switch on a device.
- **A screen reader was not tried.** The tests check that a tile is one
  checkbox with its name, presence, exact last-seen time and tick, and a
  panel one button; nobody listened to TalkBack, VoiceOver or Narrator.
- **Keyboard on a computer**: Tab reaches each tile and Space or Enter
  ticks it in the tests, with a ring; not tried by hand.
- **Left out**: the grid does not snap to whole rows while it is
  dragged; no Stop on home (it is on the page a panel opens); the VPN
  note, "Delivered — X", the last send's files on a wide window and the
  line about a received text are no longer on home. `AppController`
  still keeps `textReceipt`, which nothing shows: to remove, or to show
  again, when the owner has seen home.
- **More than three things at once**: home draws two panels and **View
  all N transfers** opens the third; a fourth is reached only when one
  of the first ends.
- **The tutorial film and the pictures in
  `README.md` show the old home** (Send file, Send text, Activity).
- **Sentences elsewhere that named the old buttons** were changed in
  `README.md` and `docs/how-it-works.md`; older sections of this file
  and of `docs/decisions.md` still say "Send file", "Send text" and
  "Activity" for what they describe as it was then.

## Tide, the first step: the look is built, seen only in tests (2026-12-14)

The colours, shapes, buttons, top bars, symbols and pictures of the
approved design "Tide" are in the shared parts (`docs/decisions.md`,
"Tide: the look"). Home has its new structure since the next step
(above); the other screens still have their old one.

- **Nothing was seen on any device, emulator or simulator, and no
  picture of a screen was taken.** Everything was judged by the tests:
  colours and contrast, sizes, that nothing overflows at text ×2 in the
  three languages. How it looks was not seen by anybody.
- **The dark theme was not reviewed.** The design has none; the builder
  derived `Palette.dark`. The owner has not seen it, in the app or as a
  picture.
- **The app's icon in the top bars is painted in code** and was compared
  with the drawing only by a test of three points (violet at the top,
  pink at the bottom, the white phone). The faint lines of the drawing's
  background are left out.
- **The pictures of the action cards in the dark theme** mix their fills
  with the dark colour of a card (`surface`). That is the builder's guess as well.
- **A Windows window now has the icon and the name in its bar on home**,
  under its own title that says the name too. Not seen on Windows. On
  the first start and in Settings a Windows window still has no bar.
- **The old screens with the new parts are a state in between.** A
  computer's bar is the design's 53 high, but its buttons are still 32
  high in 12.5 (the design: 42 in 15) and its action cards lower than
  the design's squares: with all the design's sizes at once the old
  layouts failed the tests of text ×2 in a 420 × 540 window, and the
  design's button size was not tried again alone
  (`docs/decisions.md`). A phone's action cards have
  the old heights too. The steps that rebuild each screen settle this.
- **The Mac's two native panels are gone** (2026-12-14): the question
  and a received text are pages inside the window now ("Tide: review,
  text, question, received text" above).
- **Palette slots the design has and this step left out**: the dots of
  "Online" and "Offline" (`#14B889`, `#A8AFBD`, `#DE8123`), the border of
  an empty tick (`#AEB5C6`), the fill of a main button that is off
  (`#E9EDF5`), the brown of a held transfer's panel (`#875012`).
- **The design's own green on a chosen device's tile** (`#008060` on
  `#DAEAFF`) has a contrast of 4.0. Nothing draws that pair yet; the
  step that builds the tiles must decide.

## Updates to the newest version with every skipped version's lines: not tried

Built on 2026-12-14 (`docs/decisions.md`), not published. Seen only in
tests: no real app has asked again at **Update**, and no real update
file with `earlier` was read by an app. Apps up to 2.1.2 show the lines
of the newest version only; the lines of skipped versions are shown
from the version after 2.1.2 on. With many skipped versions the box of
a computer scrolls its lines; how that looks was not seen on a screen.

## 2.1.2: folders: not tried; the Windows parts seen on one laptop

Built on 2026-12-13 (`docs/decisions.md`) and published as 2.1.2
(build 11) on 2026-12-14, when the owner asked for it; a test build
(build 10) was on their Mac, two phones and laptop for a short while
before, and what they tried on it was not reported. Seen on the laptop (Windows
10) on 2026-12-14 with the build run from its build folder, not
installed: closing the window hides it and its taskbar button, the icon
stays next to the clock, a click on it (sent as a message, not with the
mouse) opens the window, the menu shows **Open File Syncer** and
**Quit**, **Quit** ends the app, and a start with `--minimized` shows no
window. The installer, as a copy with another AppId that was ended
before installing: English, Srpski and Russian in the list, the folder
page and the ticked desktop-icon box in Serbian. Not seen there: the
installer run to its end (the desktop icon appearing, an install into
another folder), an update by the app itself adding no icon, the icon
after Explorer starts again, Windows 11 (where a new icon can start
among the hidden ones). What nobody has seen:

- **Sending a folder** from a real Mac, Windows PC or Android phone: the
  Mac's chooser taking a folder (one line of Swift), Android's folder
  chooser giving a path that can be read, the question "What do you want
  to send?". Tests send a folder from a temporary folder to a real
  receiver.
- **A folder with very many files** is listed before the popup shows,
  with nothing on the screen meanwhile; each file is one row.
- **Folders from an iPhone or iPad** cannot be chosen.
- **What an earlier run left half-written inside a received folder** is
  looked for in every folder under the receiving folder at the start.
- **Showing a received folder** in Finder or Explorer (the folder is
  named, not its files): not tried.

## A big send ended with "Connection lost": cause not found

Seen by the owner on 2026-12-13 with 2.1.x: eight videos, 12.2 GB, from
an Android phone to somebody else's Windows laptop, three at once, all
at about 16 % four minutes before it ended; nothing was saved. No log
could be read. What the code says: one file whose connection takes or
gives nothing for ten seconds (`stallTimeout` in `peer_client.dart`,
`idleTimeout` in the receiver) ends the whole send, nothing is tried
again, and what arrived of a file is deleted. Since then big files go
one by one, and a file that broke off is sent again while the request
stands (`docs/decisions.md`); not built: going on where it stopped.
Seen only in tests: no big file was sent, and no network was cut, by
the builder.

## One name for joining: published in 2.1.1 on 2026-12-13

Published as 2.1.1 (build 10). Before that it was on the owner's Mac,
two phones and laptop as a test build named 2.1.1 with build 9:
**Join my devices** on the first start too, the new lines of
**Add another device**. The owner asked for the release after it; what they
looked at was not reported. Seen only in tests by the builder.

- The tutorial film shows the old name **Add to my devices**.
- The message "No device is adding right now" does not say that the
  network can be the cause, and **Check connection** cannot be opened
  from that page.

## Check connection: published in 2.1.0 on 2026-12-13

It went to the owner's Mac, Xiaomi, HONOR and laptop as the test
version 2.0.9 (build 8) on 2026-12-13. The owner tried that version
and said "Everything works nice"; which parts of the page they went
through was not reported. The builder saw the page only in tests, and
on the laptop that a device which is not set up listens and announces
itself.

Not seen, and the first things to try on the real devices:

- **The VPN reading on each system.** It is read from the network
  interfaces in Dart, with no native code. Never tried: whether an
  iPhone, an iPad or a Mac shows a `utun` interface *with an IPv4
  address* when no VPN is on (iCloud Private Relay, a hotspot, a work
  profile): that would be a false "seems on", which the user can pass.
  Whether every Android VPN shows as `tun`/`ppp`/`wg`/`ipsec`/`tap`
  (the page gives no way round there). Whether Windows VPNs are caught
  by their adapter's name.
- **A device without a key now listens on 8765 and announces itself**
  from its first start. So the iPhone's, iPad's and Mac's question
  about the local network and the Windows firewall's question may now
  come on the first screens, before the device is set up. Not seen.
- **The fruit emoji** on Android 7 to 9 and on Windows 10: chosen from
  the old sets, not looked at.
- **The kind of network of an address** (wifi, cable, mobile) is read
  from the interface's name. A Mac's `en0` is said as "wifi or cable";
  a Windows adapter with a name in another language than English or
  Russian too.
- **The real hearing**: the sweep asks every address of the home
  network (as the search does) with a client that takes any
  certificate. Its speed on a /16 network was not measured.

Left out of what was asked:

- **The count of other addresses that answer** ("and 4 other devices
  without File Syncer"): not cheap (a second sweep of another kind),
  left out as the design allows.
- **In the report**: the prefix length of an address (Dart does not
  give it), the app's version of a heard device (a device announces
  only the protocol's version; the report says "protocol 2"), and the
  system's version in a tidy form (it is what Dart's
  `Platform.operatingSystemVersion` says).
- **The local network permission on iPhone and Mac** cannot be read by
  the app; the page says where to look when nothing is heard.
- A device of version 1 is heard only by its announcement, so on a
  network that drops announcements two devices of 2.x with a version 1
  device near them could, in theory, draw different pictures.

## The tutorial inside the app, and four small changes: published in 2.1.0 on 2026-12-13

Published in 2.1.0: the 75-second tutorial
plays inside the app (first start, the "?" button of the main screen,
the settings), a result of receiving that went well leaves the main
screen after 3 seconds, the phone searches again on a pull down, and
**Search again** is always under the phone's devices. The films are
11.7 MB together (exported at CRF 28, music at 96 kbit/s); the Android
file grew from 58 MB to 74 MB.

Seen in the Android emulator (API 35): the button on the first start,
the screen turning to landscape and back upright on closing, the film
playing with the sound off, the steps list and a jump to step 3, the
"?" button, the pull down starting a search. Android shows its own
"Viewing full screen" hint over the film once.

After that the pull down was rebuilt (the whole page moves down, stays
down with its sign while the search runs, then goes up), and a search
now starts by itself when **Add another device** is closed: both seen only
in tests by the builder.

Installed as the test version 2.0.9 (build 8) on the owner's Mac,
Xiaomi, HONOR and laptop on 2026-12-13; the builder saw the version on
each, and on the laptop the film opening from the first start's card
and playing with captions. The owner used it and said "Everything
works nice".

Not seen by anyone yet:

- Captions on any device; the sound button's effect (the emulator has
  no sound).
- The film on an iPhone or iPad (rotation, the bars coming back); on
  the Mac the builder did not look.
- A result leaving after 3 seconds on a real device. The 3 seconds run
  also while the app is not on screen: a result that came in the
  background is gone before anybody looks, and the notification is then
  the only trace.
- A playback error after the film opened is not shown; only a film that
  cannot be opened gives the line.
- The computer has no second **Search again**: its always-visible
  refresh button beside "Send to" does this.
- `VideoFilmPlayer` (the plugin's wrapper) has no test.
- The film illustrates 2.0.0: check its steps when a shown screen
  changes (`designs/video/README.md`).

## 2.0.0: published 2026-12-13 after the owner's test of 1.9.9

The test version 1.9.9 (build 7, the code of 2.0.0) was put on the
owner's Mac, HONOR and laptop on 2026-12-12 and 2026-12-13: the phone
with `adb install -r`, the Mac by copying the app, the laptop with its
test installer. The builder saw each say 1.9.9 and the laptop show the
first start's card. The owner then set them up and used them, and said
on 2026-12-13: "Everything works as expected." Which steps they went
through (a wrong try, Start over, a large file both ways) was not
reported, and the builder watched none of them.

Not seen before publishing 2.0.0 (build 8):

- The published APK was not installed in the emulator, and the
  published Windows installer was not run before the release: both are
  the same code and scripts as the 1.9.9 files that were installed. The
  certificate of the APK is the one of 1.5.0's, its number is 8.
- The Xiaomi had no test version (not reachable over adb that day), and
  the iPad none either.
- A device of 1.5.0 taking the update to 2.0.0 by itself, with the line
  that says every device must be updated and added again.
- What `docs/open-items.md` lists below as unseen on Windows (the closes,
  the settings save under Defender, the fit at 150 %).

## 2.0 on the emulator and the simulator: the native passes of 2026-12-12

Version 2.0 is three things released together: sending to several
devices, the approved design, and encryption between the devices. There
is no 1.6.0. Before them, the test version 1.5.9 (sending to several
devices, the old look) worked for the owner on the HONOR and the Mac
(2026-12-11, the owner's word).

The combined build (commit 1ba3e42) was tried on 2026-12-12 in three
parts, with played devices (small Dart programs that announce, answer
and send as a device would) and never with the owner's devices:

- **Part A, the Android emulator** (Android 15, a debug build):
  seen 60, not seen 14, wrong 4. Seen: the first
  start both ways; joining with played hosts (the digit keyboard, Join at
  the sixth digit, no device adding, these digits tried too often, the
  warning with its count, two hosts adding at once); **Add another device**
  (the digits, the countdown, "Added", three wrong tries with the line
  about strangers, closing after five minutes, **Done**, **Cancel**);
  the screen and the processor and Wi-Fi locks held while it is open
  and let go after, a guest joining while the screen was dark; **Start
  over** and the other devices no longer finding this one; the update
  from 1.5.9 with `adb install -r` (the name kept, the first start
  shown, a version 1 device listed as one to update); the settings' three
  new rows; and most of the transfer design (home with ticks, review,
  the sending page, Activity, the question page, the arrival page, light,
  dark, Russian, landscape).
- **Part B, the iOS simulator and a hidden copy of the Mac app** (iPhone
  17 and iPad Air simulators, the Mac copy on other ports with a home of
  its own): seen 37, not seen 16, wrong 1. Seen: the first start, **Add
  a device** on the Mac (digits 29 pt high), joining from the iPhone with
  its warning, three wrong tries, the Mac's Settings rows, sending both
  ways over TLS, the Mac's window size, title bar and menu, the Mac's
  panels in light, dark and Russian, the iPad's two panes, the iPhone's
  "Choose files" and preparing sheet.
- **Part C, the Windows laptop:** nothing ran. The laptop was off; it
  was not found on the Wi-Fi in six scans over seven minutes. Nothing of
  2.0 has been compiled or seen on Windows.

**Wrong, and fixed the same day** (seen since only in the tests on the
Mac: "Fixes after the pass…" below): a device of another circle that
announced this circle's tag was listed (now an announced device must
prove the key first); right after the update a version 1 device showed
"Not found in last search" until the next search (a new key now makes
the list look again at once); Russian at text ×2 broke words inside on
the phone; Android read the Activity card's second line first; the
phone said "Ready to send and receive." under the note that it cannot
receive. Also changed after the pass: "Choose a recipient to start
sending.", "Getting your selection ready…", **Start over**'s line "New
key made. Add your other devices again.", no home between the question
page and "Receiving files", the app following a change of the system's
language, and a version 1 device never sent to nor waited for.

**Not seen, and why:**

- Nothing on a real device, and nothing between two real devices over
  Wi-Fi: the passes used the emulator, the simulators and played
  devices, by the rule that the owner's devices are not touched.
- Windows: the laptop was off (part C).
- On Android: TalkBack's voice (only its tree was read), the Updates
  rows and the update page (a debug build of a throwaway copy is not
  the published app), "could not add" (no way to make it with a played
  host), the minute after which joining gives up, the square and themed
  icons, every page in dark, the pixel look against the design.
- On the iPhone, iPad and Mac: "no device is adding", "could not add"
  and the minute (not tried there), the end after five minutes (not
  waited for), the screen kept on while Add another device is open, two
  devices adding at once, switching light and dark while the app runs,
  ⌘, as a real keystroke, two displays, six files in the Mac's panel,
  hover and focus looks.

**Observations of the passes, for the owner's eye** (none fixed):

- A3: after a force-stop the ticked devices come first in the list.
- A4: at text ×2 the card at the foot of the phone's home is cut at the
  screen's edge; it scrolls inside its box, but nothing shows that it
  does.
- A8: a played receiver logged a `500` through its last-resort handler
  when the emulator's **Stop sending** cut a file midway; nothing wrong
  for the user, but the receiver could take a closed connection as an
  ordinary end.
- A9: the question's notification on Android has no title line.
- A11: a phone in landscape leaves the sending page's two panes about
  105 of 411 high: one row and one file show, both scroll.
- B2: the Mac's traffic lights stand in a title-bar row of their own,
  32 high, above the app's bar; the design puts them in the bar's row.
  A known difference; the owner was told (`docs/decisions.md`).

## The transfer design: built, seen in part on the emulator and the simulator

*Since 2026-12-12 much of what this section lists was seen on the
Android emulator and the iOS simulator: "2.0 on the emulator and the
simulator" above says what. What is below is the list as it was before
those passes; nothing in it has been seen on a real device.*

Built on 2026-12-11 and 2026-12-12 on the branch `transfer-design` (not
pushed), from the approved [design handoff](../designs/README.md), and
taken into the branch `encryption` on 2026-12-12.
What was built and the builder's calls: `docs/decisions.md`, "Approved
transfer design, as built". It goes out with sending to several devices
and encryption as **2.0**, one release, so one pass on the combined build
(after the encryption screens) is to look at all of it: the Android
emulator `fs_redesign`, the iOS simulator, a throwaway copy of the Mac app
(the owner asked first: a copy silences the installed app) and the Windows
laptop (with the owner's go). Until then everything below was seen only in
widget tests. The pictures of that day (2026-12-13, most of them
painted and not captured) are in the history; those of 2026-12-14 are in
[`designs/screenshots/README.md`](../designs/screenshots/README.md).
The tests on that branch were 22, 129 and 1752
(2026-12-12).

**Not seen, on the Android emulator or any phone**
- Home with ticks: tick persistence across a force-stop, "Not found in last
  search", light, dark, Russian; the list at 320 x 568 in Russian at text
  x1.3 (the card is squeezed to about one row: the page fits, the card
  scrolls).
- Review, the composer, the send (three files to two played receivers, a
  slow wire), Hide then reopen from Activity, stopping one device midway,
  landscape and the two panes from 600.
- Activity: the waiting card after Hide, reopening, "Files sent"; what
  TalkBack and VoiceOver say on the card and the spoken change of state.
  Android read the line under the heading first (the native pass of
  2026-12-12, in the accessibility tree). Since then the heading is the
  card's button and its one live part, and the line is a node of its own
  after it, under no node that takes a tap or the focus: seen only in the
  widget tests' semantics tree, nobody has heard it.
- The question page ("Ask me first", three files), Save to the arrival
  page, Hide, reopen, **Stop receiving**, "Receiving stopped"; a played
  text, **Copy** ("Text copied"), **Save as file** ("Text saved to ...");
  the notification answering once with the app in the background.
- Settings: light and dark, renaming with the real keyboard, Russian on the
  language page and back to English, **Receive when closed** off and on,
  the Updates rows in a published build, the update page against a real
  offer; picture comparison with the design's settings, name, language and
  update screens. The weight 690 is built as 700.
- The launcher icon (adaptive, round and square masks, themed icon) and
  the notification's small icon in the shade, light and dark.
- Dark theme of every page; fonts and the focus ring on a keyboard.
- The pixel look of every new page against the design's screens
  (home, review, sending, arrival, question, text, Settings), on every
  device; for the received-text page,
  `designs/mobile/screens/android-received-text.png`.
- On a phone page 600 or more wide with a text: the lone devices column of
  the sending page is full width where the design's grid gives it 47.5 %
  (`transfers.js:380`). Nobody has seen it; texts had no page when it was
  built.
- The look of the not-found advice under the devices card of the sending
  page: the design has no such note, so its 13 muted text is the
  builder's choice. Compare it with the owner's eye.
- The names on the new pages in the longest words: Russian and Serbian at
  text x2 on a real screen.

**Not seen, in the iOS simulator or on the iPad**
- The question page (Ask me first), and the pixel look of every new page
  against the design's iPhone and iPad screens.
- The iPhone's file sources and preparing page; the composer; Settings; the
  wide transfer page on an iPad (`ipad-transfer-wide`).
- The home screen icon of the iPhone and iPad app: no transparency,
  corners, 60 and 76 pt.
- Sending from the simulator (port 8765 belongs to the owner's Mac app).

**Not seen, on a Mac (a throwaway copy, with the owner's go)**
- The window's bounds: 810 wide and 620 plus the title bar (about 28)
  high; shrunk by a script to 300 x 300 it stops at 420 x (540 + the title
  bar). If macOS asks for permission for the script, it is not granted.
- Pictures of the window, light and dark: no title text; the title bar in
  the bar's colour (FFFFFF / 252630) with no line under it; the traffic
  lights readable; on the transfer pages, which have no Flutter bar, how
  the title bar stands over the page's paper (F7F7F5 / 191A21); switching
  light and dark while the app runs; the title bar under macOS 26's look.
- ⌘, and the app menu's **Settings...**: enabled, opens Settings, words in
  the app's language without a restart; ⌘, with a text field focused (the
  composer); with the composer open and text typed, both do nothing and the
  text keeps the keyboard, once closed both open Settings; the same with
  the send page in front.
- The question panel: offered Itinerary.pdf, Coast.jpg and Harbour walk.mp4,
  pictured light and dark and compared with the design (the real panel is
  taller: it shows the folder); six files show four rows and "and 2 more";
  the app's own icon in the bar; the front app is unchanged before and
  after (`lsappinfo`), and typing in another app is not disturbed.
- The text panel, light and dark.
- Clicks no script may make: **Save** and **Decline** reach the controller;
  **Copy**, **Save as file** and **Close** (the first two set the receipt,
  Close clears it).
- Hover and press looks, the Close link's underline, dragging the panel by
  its bar, selecting part of a text and ⌘C after a click, scrolling a tall
  question with the trackpad (overlay scroller; with "Show scroll bars:
  Always"; maybe `sheet.autoresizingMask = [.width]`), VoiceOver's order,
  changing Appearance with a panel open.
- Two displays: one screen must decide the question panel's size and
  place (`NSScreen.main` against the centring and clamping in Swift);
  fix there with one screen's `visibleFrame`, centring explicitly.
- Long Russian and Serbian words and a 30-character name in the real
  panel, seen only in an off-screen render; Serbian pictured from the real
  Dart strings.
- Home, Settings (three sections), the name box, the update offer, a
  received text on a real Mac with the real font; hover and focus on the
  new select box; Dock icon and menu bar symbol (never pictured).
- The computer's **Send file** and **Send text** at 420 x 540 in Russian.
- Every computer page (home, the compact home, review, sending, arrival,
  question, received text, Settings, name, update), compared with
  `designs/desktop/screens/mac-home.png`, `mac-compact.png` and
  `mac-settings.png`.
- The 150 ms fade between pages; the focus ring on `TxButton`, which only
  the keyboard shows; how a screen reader reads the minus on a file row.
- Escape on a real window, on the review page and on the sending page; a
  screen reader reading the meter's label and value.
- `Panel` keeps its buttons outside the scroll view, which changes the
  name, update, joining and Add another device boxes too. `Panel` is also used
  by the phone's pages (`phone_shell.dart`, `ios_shell.dart`,
  `in_app.dart`), the iPad included: nobody has seen this on a real
  computer, phone or iPad.

**Not seen, on the Windows laptop (with the owner's go)**
- The C++ of `app/windows/runner/main.cpp` has **not been compiled**: no
  Windows build exists on the build Mac. Compile and fix there.
- It opens at 810 x 620 of content at 100 % and 150 % scaling. **Known
  fault:** at 150 % on a 1920 x 1080 screen the window ends about 11 to
  19 px under the taskbar. It should fit the work area (`GetMonitorInfo`,
  `rcWork`); fix it where C++ compiles.
- The content cannot shrink below 420 x 540 (drag a corner, also at 150 %);
  maximize centres home at most 1300 wide; the Flutter bar stands under the
  native title; **Ctrl+,** opens Settings, also with the Russian keyboard
  layout; Close still minimizes; a second start brings the window forward;
  **Quit File Syncer** ends the app.
- Escape on Settings, and focus returning to the **Settings** button.
- The same checks as on the Mac for the computer's pages: the 150 ms
  fade, the `TxButton` focus ring, the minus on a file row and the
  meter read by a screen reader, Escape on the review and sending pages,
  and the name, update, joining and Add another device boxes with `Panel`'s
  buttons outside the scroll view.
- The pixel look of every computer page (home, the compact home, review,
  sending, arrival, question, received text, Settings, name, update)
  against `designs/desktop/screens/windows-home.png` and the other Windows
  screens.
- The **Quit** card in General on real Windows; real fonts, hover and
  focus; the question as a page and a received text as a box in the
  window (the window coming forward); the taskbar and Explorer icons at 16
  to 48.

**Known, to fix**
- **Words cut in two on the computer** with the system's text large in a
  narrow window. The phone no longer cuts a word (`docs/decisions.md`,
  "a word is never cut in two"); the check that found these,
  `fit.wordsWhole` in the tests, knows them (`knownCuts` in
  `app/test/window_test.dart`), and each goes from there when it is
  fixed:
  - Settings rows at 436 to 470 wide in Russian at ×2, where the rows put
    their control beside their name (from 436): "После сохранения",
    "Сохранять автоматически", and the buttons "Добавить устройство" and
    "Присоединиться".

  The tests allow exactly these: `knownCuts` holds the Russian texts
  above, in the Mac's words and in Windows'. (Copy in the box of a
  received text was on this list until that box became a page; the two
  send cards and the count under the
  devices were on this list until home was rebuilt for "Tide".) A cut of
  any other text, or of these in another language, fails.
- **Not built:** the Android notification's **Open** button (the design
  draws it; it repeats the tap, builder's call 14) and a countdown on an
  approval wait (builder's call 9).
- **Icons:** running `tool/make_icons.sh` again rewrites the committed icon
  files with small resampling differences (same drawing, crisper small
  sizes). The committed icons stay until the owner has seen both side by
  side.
- **Minor, from reviews:** the words "Update File Syncer?" still end in
  a question mark (the design has none); `Shell.swift` is about 1,150 lines in
  one file (a split needs project file edits); a computer window under
  490 high scrolls the whole page; at text x2 the compact home scrolls
  and the Activity heading falls below the fold; the first-start page
  took the new home heading's style, unchecked.
- **The computer's device rows take at most 320, or what the first two
  need when that is more** (2026-12-12), so that two whole rows stand in
  the smallest window at text x2, and the room the page keeps for the
  list and the send cards is what they are drawn at. Seen only in the
  widget tests, whose font is wider than the Mac's and Windows' own.

## The screens of 2.0: the first start, Add another device, joining, Start over: seen on the emulator and the simulator, not on a real device

*Most of what this section lists was seen on 2026-12-12 on the
Android emulator and the iOS simulator ("2.0 on the emulator and the
simulator" above). Still not seen anywhere: "could not add", the minute
after which joining gives up, and anything on a real device or on
Windows.*

Built on 2026-12-12 on the branch `encryption`, in the look of the
approved designs (`docs/decisions.md`, "Adding a device, joining,
starting over"). Seen only in the Flutter tests on the Mac, at 320 × 568
and 320 × 640 on a phone, at 420 × 540 and 810 × 620 on a computer, in
the three languages, with the system's text as it is and twice as large.
The Android app, the iPhone and iPad app for the simulator and the Mac
app were built after it, and none of them was started. Not seen by
anybody, on any device, emulator or simulator:

- **The first start:** both ways; on Android after file access, in that
  page's new look; on a Mac and on Windows filling the window, Windows
  with its own title bar.
- **Joining:** the keyboard of digits on a phone (on a 320 × 568 iPhone
  at large text, whether **Join** is reached by scrolling with the number
  pad open, which has no Done key; the tests have no keyboard); **Join**
  coming on at the sixth digit; "Looking for your other device…"; each
  answer (the digits did not match, no device is adding, could not add,
  new digits needed); Cancel and the back arrow while it looks; the
  minute after which it gives up; the warning before it, with its number
  of devices.
- **Add another device:** the digits in their new look, in each system's own
  font (whether Windows draws its figures of one width is not seen);
  "Open for 4:52" counting down each second; "Added: …", three wrong
  tries with the line about strangers, and the end after five minutes;
  Done and Cancel.
- **The screen kept on** while Add another device is open, on an Android phone,
  an iPhone and an iPad, and let go after it. Off the screen, an Android
  phone that receives in the background keeps its locks on the
  processor and the Wi-Fi, and a new device joins it with its screen
  dark; with background receiving off, and on an iPhone or iPad, they
  are let go, and taken again when the app is back while Add another device
  is still open.
- **Reset encryption:** its question, and the other devices no
  longer finding this one afterwards.
- **Settings:** the three new rows on a phone and an iPad, and the three
  rows with buttons on a Mac and on Windows, with the note under them.
- **TalkBack and VoiceOver:** the digits read as one ("418 205"), the
  computer's buttons read with their row ("Add another device · Your
  devices").
- **A real joining between two devices,** on any pair: the key handed
  over, the new device in the list at once, two devices adding at once,
  and a device of version 1 shown as one to update.

## Fixes after the pass on the emulator and the simulator: built 2026-12-12, seen only in tests

What the native pass of the combined 2.0 build found was fixed on
2026-12-12 on the branch `encryption`. Each fix was seen only in the
Flutter tests on the Mac; nobody has seen it on a device, an emulator or
a simulator:

- **No "Ready to send and receive." under a problem** on the phone's
  home (the port taken, the folder, not findable).
- **The Activity card read heading first** (the line in "The transfer
  design" above).
- **A new key looks again at once:** after the first start of a device
  updated from version 1, after joining and after Start over, the list
  without old found states and the search starting by itself; a device
  of version 1 that was ticked saying "update File Syncer there" once
  that search finds it.
- **A device of version 1 is never sent to:** Send off with only such a
  device ticked, and in a send to several its row and the Activity card
  saying "update File Syncer there" at once, for files and for a text.
- **Save leads straight to "Receiving files"**, with nothing between the
  question and that page, on Android, an iPhone or iPad and Windows (the
  question in the app), and the page opening at Save on a Mac (the
  question in a panel of its own).
- **Start over says what it did** ("New key made. Add your other devices
  again."): the line under the computer's card and the words in the
  phone's row, and whether TalkBack and VoiceOver say them when they
  appear.
- **A change of the system's language while the app runs** reaches home,
  the menu and the permanent notification at once, with "System"
  chosen. On Android it happens with the app open (the emulator showed
  home in the old language until a restart). An iPhone or iPad restarts
  apps when its language changes. Whether a Mac or Windows tells an app
  that runs is not known: not tried.
- **No word cut in two at large text sizes:** the new layouts (buttons
  one under the other, a state under its name, a switch or sign under
  its words, a problem's sign above its words, the phone's Send file and
  Send text one under the other, the computer's settings sections one
  under the other) were measured in the tests in Roboto, the font of
  Android, as Flutter ships it, not in the fonts of iOS, macOS or
  Windows, which are near it. Where a word fits by a few points, as
  "Отправить" on a 320 wide phone at text ×1.3, a real device may
  decide the other way. The problem note on a 320 wide iPhone (the
  first SE, or a larger one with Display Zoom) at text ×2 in Russian
  keeps "Конфиденциальность" whole by narrowing its sides from 10 to 8
  in Roboto; in San Francisco the word may be wider, and the sides
  narrow further, to nothing at the least. The send page, the arrival
  page, the pages of a send and the phone's settings rows at text ×2
  are checked in Roboto too, where a device sets things side by side.
- **From fix round 1 of the review:** Start over pressed just as the
  list fills, followed by a search with the new key; a new key that
  could not be saved, with no device shown as not found; Stop receiving
  on home's Activity card from Save, with Ask me first, and an automatic
  update that waits from Save; the Start over row of the phone's
  settings announced only once its line appears.

## Sending to several devices: on the owner's two phones, Mac and laptop as a test version, not published

Built on 2026-12-10 on the branch `send-to-several` (not pushed, not
merged), which also holds the two changes that wait for the same
version: the link "Update to the latest" (below, "Known imperfections")
and the made-up sample name in the tests. Meant to go out as 1.6.0; the owner decided on 2026-12-11 that it goes out as 2.0, with the transfer design and encryption. The
version in `app/pubspec.yaml` is still 1.5.0+6, and `tool/whats_new.json`
has no lines for 1.6.0 yet: the owner sees those before they are
published. What it is: `docs/decisions.md`, "Sending and receiving"
(the owner's rules of 2026-12-10); how it works: `docs/how-it-works.md`,
"A send to several devices".

**Installed as a test version on 2026-12-10,** at the owner's word
("Install it on Honor phone and on the MacBook"): version 1.5.9, build
6, built from the branch with the build flags of `docs/releasing.md`
("A test version on the owner's devices"), signed with the published
key. **The HONOR** (over wireless debugging, `adb install -r` over
what it had): it says 1.5.9 (build 6), the file on the phone is the
one that was built, and the app ran again by itself. It had the
published 1.5.0 by then, not the test version 1.4.9 it got that
morning: it had taken the release (below, "What is new, in the update
question"). **The Mac:** the running copy (1.4.9, build 5) quit, the
new one replaced it in `/Applications` as `tool/install_mac.sh` does,
says 1.5.9 (build 6), runs, listens on its port, and its log has no
error. **The laptop** (asked for the same evening: "And also install it
on Windows"): the branch went over as a git bundle, the test version
was built there with `fs-tools\test-build.ps1 -Name 1.5.9 -Number 6`
and its installer run without windows in the owner's session over the
running app (`fs-tools\upd-install.ps1` through `insession.ps1`). It
had the published 1.5.0+6 (the owner had taken that update); now the
program says 1.5.9+6, runs and listens on its port. Windows' own list
of apps says 1.5.0: the installer takes that label from
`app/pubspec.yaml`, which is still 1.5.0. The test installer is kept
there in `fs-tools\keep\`, beside the one of 1.4.9, for putting it
back after the release check. The clone there is on the branch
`send-to-several` now. **The Xiaomi** (the same evening; the Mac had
never been allowed on it, so it was paired once with `adb pair` and the
code from its screen, after the owner had switched its wireless
debugging on): installed over the test version 1.3.9 (build 4) that it
still had (it had taken neither 1.4.0 nor 1.5.0), with
`adb install -r`. It says 1.5.9 (build 6), and the file on the phone is
the one that was built. Unlike the HONOR the app did not start again by
itself (Xiaomi's rules for apps in the background): it runs once the
owner opens it. **Not done:** the iPad (not asked). All four had
settings written by a version before this one, with one device chosen:
what their **Send to** card shows after the update is the owner's to
say. Nothing was sent with the test version on a real device yet:
what the two showed is the owner's to say. The built file for the
phones lies outside the repository; if it is gone, build it again the
same way. The release must then be 1.6.0 with a build number above 6.

**A second test build on 2026-12-11,** at the owner's word ("yes,
install it on both phones and the Mac"), with the fix for a device
listed twice and the six fixes of the review (below), still numbered
1.5.9 (build 6). **The HONOR:** `adb install -r` over the first test
build; the file on the phone is the new one (its SHA-256 compared with
the built file), and the app ran again by itself. **The Mac:** the
running app quit, the new one replaced it in `/Applications`, runs and
listens on its port, its log without an error. Whether macOS asked again
about the Documents folder is the owner's to say. **The Xiaomi** was not
reachable over wireless debugging; it gets the same file when the owner
switches that on. **The laptop** was off; its build waits. Nothing was
sent with this build on a real device yet.

**Seen in the Android emulator** (Android 15; a release build of the
branch numbered 1.5.9, installed new, with the sample code; the other
devices were two copies of the `receiver` package on the Mac, announced
as "MacBook Pro" and "Windows laptop": `docs/lessons.md`, "Try the phone
app without the real phone"):

- **The list.** Both devices unticked at first (two were found, so
  none was chosen by itself); **Select all** ticked both; **Done** put
  "MacBook Pro, Windows laptop" on the card. With one of the two
  stopped, the list showed it ticked with "not found".
- **A text, one device started late.** The box said "To MacBook Pro
  and Windows laptop". The first device had the text at once; the
  status went "Looking for Windows laptop… Device 2 of 2." and then
  "Sent to MacBook Pro. Waiting for Windows laptop. Open File Syncer
  there." with "about 10 min left" and **Cancel**. The second device
  was started, had the text within about 18 seconds, and the status
  said "Text sent to MacBook Pro and Windows laptop."
- **A file of 300 MB, one device started late.** The list said "To
  MacBook Pro and Windows laptop". The popup showed "To 2 devices", the
  row of the first device with "Now", the bar and the line of the
  transfer, the second with "Waits its turn", and "Going to MacBook Pro
  now" above the file. **Close** put it away; when the second device
  was started the popup came back by itself and the file went there.
  The file that arrived was compared with the one sent: the same.
- **One device failing leaves the other alone.** In that run the
  connection to the first device broke at about 15% (the emulator's
  network sign had changed to mobile data a moment before, and the
  transfer ran at about 3 MB a second until then): its row said "The
  connection was lost" in red, the second device was waited for and
  then got the file, and the end was "Sent 1 to Windows laptop. MacBook
  Pro: Sent 0 of 1. The connection was lost.", in red, with only
  **Close**.
- **Both there.** The same file again with both devices running: one
  after the other, "Sent 1 to MacBook Pro and Windows laptop.", a tick
  beside the file, and the popup closed by itself. Both files were
  compared with the one sent; the second device kept its first copy
  and saved this one as `name (2)`.

**Seen again in the emulator on 2026-12-11,** while taking the pictures
in `designs/screenshots/` then (now in the history; the same test version, installed new; three
played devices, one made slow and one that answers only after 30
seconds, as if asked first): in one send to all three, the first had the
files, the second's row showed the bar, and the third "Waits its turn".
When the second was stopped in the middle, its row said "2 of 3 sent.
The connection was lost.", the third's row said "Waiting for an
answer…", and the end was "Sent 3 to iPad and Windows laptop. MacBook
Pro: Sent 2 of 3. The connection was lost." A device that was off was
waited for ("Waiting · about 10 min left"; on the main screen "Sent to
iPad and MacBook Pro. Waiting for Windows laptop. Open File Syncer
there." with **Cancel**) and got the file when it was started. A text
to the three: "Text sent to iPad, MacBook Pro and Windows laptop."

**Seen in the Mac window on 2026-12-11,** while taking the pictures in
`designs/screenshots/desktop/` then (now in the history; a throwaway copy of the same test
version, pressed from inside it by a script, not by a real click; the
Mac's own file chooser was replaced by three sample files; the same
three played devices): the list while searching, with nothing found,
with the three found and ticked one by one or with **Select all**, and
with a chosen device that is off as "not found"; the files before they
go; a send to one device and to three, with the same states as on the
phone (a bar, "Waits its turn", a connection lost in the middle,
"Waiting for an answer…", the end with a device that missed some, a
device that was off waited for and given the files when it came back,
and then the box opening again with all three "Sent"); the status at the
window's foot for each; **Send text** to three, before sending; the
same send in Russian, where the longer lines wrap and nothing is cut;
the list in dark; and the update question, 1.5.0 offered by GitHub to
a copy built to believe it was 1.4.0.

**Seen as painted pictures** (`docs/lessons.md`, "Look at a screen
without a device"), in English, Russian and Serbian, for a phone and
for a computer's window: the card with three names and with six (it
ends in "+ 1"), the list, the popup before sending, while it sends,
while a device is waited for, and over with a device that missed it.

**Seen on the owner's devices** (2026-12-10, the test version 1.5.9):

- The owner: "Yes, it works", and "Other than that, everything works."
  Which sends they made, from which device to which, they did not say.
- A screenshot of the Xiaomi's list from the owner: four devices, all
  ticked, and the dark card with the one device the Xiaomi had chosen
  under 1.3.9. So a settings file from before was read as a choice of
  one on a real device.
- **One of the phones was listed twice there,** once found and once
  "not found". Its app had been installed afresh on 2026-12-04 (the
  phone's own record of its first install), which gives a device a new
  id, and the Xiaomi still had the old one chosen. Before this version
  the list showed only what is found, so the old one was out of sight
  there. Fixed on the branch the same day (`docs/decisions.md`, "a
  device that comes back under a new id"); the fix is on no device yet.

**Not seen by anyone:**

- **The Mac and Windows windows and the iPhone and iPad app** with
  several devices: what the owner saw of the windows they did not say
  (the Mac window's card, list and popups were seen in a copy of the
  test version on 2026-12-11, pressed by a script from inside it; no
  real click, no Mac file chooser); the iPhone and iPad app not at all
  (it shares the phone's screens).
- **More than two devices in one real send,** a device that declines
  or is busy in a real send, **Stop sending** and **Cancel** in a real
  send to several (all of these only in tests).
- **A real device that sleeps and wakes** as the one that is waited
  for. The late device here was a program started late.
- **An older version put back over this one.** The file keeps `target`
  for it; nobody tried.

**Read by two independent reviewers** (2026-12-10), each without my
conclusions. The first ran thirteen cases against the queue as
throwaway tests (Stop and Cancel at every stage, two sends sharing a
device, closing the app in the middle, the copies made for sending, a
text that reached some): all ended as they should; it was cut short by
a usage limit before it wrote anything else. The second read the
whole change and found six things, all fixed the same day, test first:

- With several devices "not found" did not say what to check (the
  owner's rule); now it does.
- "Device 2 of 3" counted only the devices that were over, so the
  device after one that was waited for was "device 1 of 3" too.
- A device ticked in the list a moment before the search ended without
  it vanished with its tick.
- The waiting line could say that a device has it and is waited for,
  when two sends waited.
- The row of the device in front said "Now" while it was still looked
  for or asked about there; the design has a word for each.
- With text twice as large a device's state was cut short with "…",
  which could hide why it missed files.

It also named tests that promised more than they checked, and behaviour
without a test (the Send text box with several devices, Select all
before a device shows up, leaving the list without Done, the card's
arrow with names cut short, the file a text travels as while a device
is waited for): each has a test now.

**Known and left so:**

- **On a phone, Select all is a button under Done,** not a link beside
  the heading as in the mockup the owner saw (the real sheet has its
  cross there). The owner has not seen this placement.
- **Changing from one device to another is three taps** (untick, tick,
  **Done**) where it was one.
- **Of a single device, nothing is said on the status line before the
  whole send is over.** A device that declined while another is waited
  for shows in the popup's rows; a text has no popup, so there it is
  heard only at the end, up to ten minutes later.
- **The line at the end can be long** with several devices that each
  ended their own way, and with devices that were not found it also
  says what to check (the owner's rule); it wraps. In Russian the part about those that
  have it reads "Отправлено на Pixel 8: 3." before the other
  sentences, which is the wording a send to one device has.
- **The waiting line joins several devices with commas** ("Waiting for
  iPad, PC."), as before; the new lines say "iPad and PC".
- **Of two devices with the same name, one of them off, the tick moves
  to the one that is on** at the next search (the rule of a device that
  comes back under a new id). Different names avoid it.
- **A send that already waits for a device's old id stays with it,** and
  ends "not found" after its ten minutes. Only a send made before the
  first search that saw the new id can do this.
- **When nothing is found, the list spoke of two devices and their
  codes** (seen 2026-12-11 in 1.5.9). Since 2.0 it says "Open File
  Syncer on your devices, on the same Wi-Fi. Add new ones in Settings ›
  Add another device. A VPN can hide devices."

## The list before sending and the two popups: published in 1.1.0, on the owner's devices no send seen yet

Built on 2026-12-03 on the branch `send-popup`. On `main` and published
as version 1.1.0 since 2026-12-04 ("The downloads" below).
**Installed on the owner's HONOR phone on 2026-12-04** (`adb install -r`
over Wi-Fi, the build of that day's last commit on the branch; the
installed file was compared with the built one). The app started there
without a crash line in the log; its screen was off, so nobody has seen
it run, and nothing was sent or received with it. **Installed on the
owner's Mac the same day** (`tool/install_mac.sh`): the app started,
listens and announces itself, its log has no error; nobody looked at
its window, and macOS had not yet asked its question about the
Documents folder again. **Installed on the owner's Windows laptop the
same day,** from the Mac over SSH (`docs/lessons.md`, "A Windows build
computer": the branch carried over as a file, built there with the
laptop's newer Flutter without a change): the running copy quit when
asked, the new one runs in the owner's session, listens, is announced
and answers the Mac on its port, the firewall's Allow rules still
stand. That evening the installer of 1.1.0 was run over it and the list
was seen in its window (below). **Installed on the owner's iPad on
2026-12-05,** over the cable and over the app that was there
(`docs/lessons.md`, "Put the app on a real iPhone or iPad"; the build
of `main`, which calls itself 1.1.0, build 2): the iPad's list of apps
names the new version, the app was started again from the Mac, the iPad
is announced on the home Wi-Fi and the Mac can open its port. Its screen
was not seen from the Mac, and nothing was sent or received with it.
What it is: `docs/decisions.md`, "Sending and receiving" (the owner's
rule of 2026-12-03); how it works: `docs/how-it-works.md`, "A send, on
the wire" and "The popups".

**Seen in the iPhone simulator** (iOS 27.2; the other device was played
on the Mac behind a slow wire of 250 to 300 kB a second for each
connection, so that files took seconds: `docs/lessons.md`, "Make a
transfer slow enough to look at"):

- **Send file › Photos and videos**, three photos and a video: "Send 4
  files?", "79.6 MB total", each file with its size and a cross.
  Nothing had arrived at the played device.
- **Send:** "Sending 1 of 4…", three bars at once and the fourth file
  waiting with its size; later three checks and the video's bar. The
  played device counted three files arriving at once.
- **Close** during the transfer; the status line said "Sending 2 of 2…"
  with its bar; a tap on it brought the popup back, further on. **Stop
  sending:** "Cancelled. Sent 1 of 2.", the video "Not sent", the popup
  stayed until **Close**; the played device had the photo only.
- With the played device off: "Looking for MacBook Pro…", then "Waiting
  for MacBook Pro. Open File Syncer there." and "about 10 min left" in
  the popup. **Close.** The played device switched on: the popup opened
  by itself with "Sending 1 of 1…", closed by itself, and the line said
  "Sent 1 to MacBook Pro."
- A send whose connection broke: "Sent 3 of 4. The connection was
  lost." in the popup, which stayed.
- Receiving three files from a played sender (the app's own sending
  code): the popup opened by itself, "3 files · 14.5 MB", "Receiving
  file 2 of 3…", one check and two bars with the time left. **Close**,
  a tap on the status line, the popup again. At the end it closed by
  itself; the three files were in the folder with their sizes.
- **Stop** in the receiving popup: "Saved 1 of 3." in red, two files
  "Not received", until **Close**. The sender said "Stopped on iPhone.
  Sent 1 of 3."; only the first file was in the folder.
- **Ask me first:** the question named both files with their sizes;
  **Save**, then the popup with the bars, which closed by itself.
  **Decline:** "Declined on iPhone.", nothing saved, no popup.

Everything above was seen before the fixes that followed the
independent review. **Seen again after them, with a new build, in the
simulator only:**

- **Send** on a list of two photos: a moment later the same popup said
  "Looking for MacBook Pro…" with **Close** and **Stop sending**, then
  showed both bars, and closed by itself.
- Two sends made one after the other to the played device while it was
  off, each popup closed while it said "Waiting for MacBook Pro…": when
  the device came back the popup of the first opened by itself, then
  the popup of the second ("Sent 1 to MacBook Pro."), then it closed.
  Both photos arrived, in the order they were sent.

The rest of the fixes (buttons that wait 0.6 seconds, an arrival cut
off by leaving the app, the tap on the status line under a problem,
large text, the two names that differ in capitals) were seen in tests
only; a driver that taps cannot tap twice within half a second.

**The percentage in each file's line** ("55% · 2.1 MB of 3.8 MB · …")
was added after the owner had looked at the screens above, which show
the line without it. It was seen in tests, as painted pictures (a
phone in English; Russian on a 320-wide phone, where the line takes two
rows), and in the Android emulator (next).

**Seen in the Android emulator** on 2026-12-04 (Android 15, the
published file of 1.1.0, the sample code; the other device played on
the Mac):

- **Send file**, Android's own chooser, four files from Downloads:
  "Send 4 files?", "6.3 MB total", each file with its size and its
  cross. Nothing had arrived at the played device.
- **Send:** "Sending 1 of 4…", three bars with their percentages ("98% ·
  1.5 MB of 1.5 MB") and the fourth file waiting with its size; then
  "Sent" beside each file that was through. The popup closed by itself
  and the line said "Sent 4 to MacBook Pro." The played device counted
  three files arriving at once, and all four arrived whole (checksums
  compared).
- Receiving three files from a played sender: the popup "From MacBook
  Pro", "3 files · 6.5 MB", "Saved 3 of 3." with "Saved" beside each
  file; it closed by itself, and the line said "Last received: 3 files
  from MacBook Pro". The files were in `Download/File Syncer` with their
  sizes. The bars of the arrival were not caught: the picture was taken
  as the last file finished.

**Seen in the real Windows app** on the owner's laptop that day
(installed by the 1.1.0 installer, driven from the Mac: `docs/lessons.md`,
"Look at the Windows app from the Mac"): **Send file**, the Windows file
dialog, one test file; the list over the window, "Send 1 file?", the
name of the device it goes to, the file with its size and its cross,
**Cancel** and **Send**. **Cancel** took the list away and the line
said "Ready to send and receive." Nothing was sent.

**Seen in a real Mac window** (a second copy of the app with a
temporary home, the sample name and the sample code; it only received):
the popup of the arrival with its bars, **Stop** and **Close**, over the
window; gone by itself once the three files were saved; with a sender
that was ended half way, "Saved 1 of 2." in red and "Not received",
staying.

**Seen as pictures only** ("Look at a screen without a device"): the
list, a send under way, a waiting one and one that did not go, on a
phone and in the Mac's window, in English; a send of twelve files in
Russian on a 320-wide phone in the dark appearance; the question with
its list on both, and with fourteen files in Serbian on a 320-wide
phone.

**Tried with code, not with an installed app:** the new sender against
the receiver code of the tag `v1.0.0` (a short list, a list over 4096
bytes, a text).

**Not seen by anyone:**

- A send or an arrival with it on a real device or over real Wi-Fi: the
  owner's phone, iPad, Windows laptop and Mac (the laptop showed the
  list, which was cancelled). Whether three files at once are faster
  or slower than one after the other on a real network was not
  measured.
- On Android, what the emulator was not asked: the back button on the
  popups, **Stop**, a send that waits, the question with its list
  (tests only).
- A send from a computer's window carried through. Windows: the file
  chooser and the list were seen, then cancelled. The Mac copy only
  received.
- "Ask me first" on a Mac: its own question window, then the popup in
  the main window.
- A popup with hundreds of files, and Russian or Serbian, in a running
  app.
- An installed 1.0.0 app on either side. A 1.0.0 sender against the new
  receiver is covered by tests of a request without a list only.
- Files arriving while the app is off the screen, and what is on the
  screen when it is opened again.

**Known imperfect:**

- **The Mac's own question window does not name the files** (it is
  Swift and was not changed); the in-app question of a phone, an
  iPhone, an iPad and Windows does.
- **The sender's bar of a file is ahead of the receiver's** by what the
  network has taken and not delivered yet. With small files on a slow
  link a bar is at its end seconds before the check appears.
- **A file cannot be taken out of a send that is under way,** only out
  of the list before **Send**. **Stop sending** ends all of it.
- **While the list is open nothing else can be done in the app:** it
  must be sent or cancelled first.
- **The receiving popup is seen only with the app on the screen.** The
  notification is what it was.
- **A new arrival takes the place of the popup of one that stayed;**
  what that one said ("Saved 1 of 3.") is then gone from the screen.
- **From a sender of version 1.0.0 the receiving popup learns of each
  file only when it starts,** so the list grows; the headline's count is
  the request's.
- **A list too long for a 1.0.0 receiver is asked twice at every try**
  of a send that waits for a busy device of that version.
- **A text has no list and no popup:** its box with **Send** is the
  confirmation.
- **A file whose last bytes land in the moment its request ends** is
  in the folder, while the popup says "Not received" and "Last
  received" does not count it. The receiver has always kept such a
  file without a word; the popup now shows the gap.
- **A tap on a button of a popup in its first 0.6 seconds does
  nothing,** without a sign that it was not taken.
- **No test drives the popups on the screen with the real controllers
  together:** the controllers are tested for what they show, the
  popups for showing what a stand-in says.

## A send that waits for its device: published in 1.1.0, on the owner's devices not yet tried

Built on 2026-12-03, merged into `main` and pushed that day; in the
downloads since version 1.1.0 of 2026-12-04. On the
owner's HONOR phone, Mac and Windows laptop since 2026-12-04, as part of
the build with the popups (the section above), on the iPad since
2026-12-05; not tried on any of the four. What it is:
`docs/decisions.md`, "Sending and receiving"; how it works:
`docs/how-it-works.md`, "A send that waits for its device".

**Seen in the iPhone simulator** (iPhone 17, iOS 27.2; the other device
was played on the Mac: the `receiver` package on its own port, announced
with `dns-sd -R` under the sample code, and switched off and on by
stopping and starting it):

- With the played device off, **Send text**: "Looking for MacBook Pro…",
  then "Waiting for MacBook Pro. Open File Syncer there." with "about 10
  min left" and **Cancel**. A second text meanwhile (the box opened
  empty): "2 sends · about 10 min left".
- The played device switched on: both texts arrived about a second
  later, in the order they were sent, and the line said "Text sent to
  MacBook Pro."
- **Cancel** beside the waiting line: "Text wasn’t sent. Open Send text
  to try your draft again."; nothing arrived in the fifteen seconds after
  the played device came back; the text was in the **Send text** box
  again.
- Two photos picked from the library waited (their copies were in
  `Caches/picked` meanwhile), arrived when the played device came back
  ("Sent 2 to MacBook Pro."), and the copies were gone afterwards.

**Seen as pictures only** ("Look at a screen without a device"): the
waiting line on a phone and in the Mac's window in the three languages,
with one send, with two, with two devices and a VPN, and on a 320-wide
phone in Russian in the dark appearance; the red line under it in
English on both, and at its longest in Russian on a 320-wide phone. The
sentence for a busy device was reworded after the pictures were made and
was not painted again.

**The owner's first try, 2026-12-06** (their word; nobody else saw it):
a send to their phone waited for a minute and did not go; it went after
the phone was chosen again in the **Send to** box. The owner's reading:
the phone was saved with an old address. That fits the code as it was
(the saved address followed only a send that reached the device and the
search of the box), and from the Mac the phone was announced and
answered on its port a few minutes later. Not known: whether the phone's
screen was off and whether File Syncer was open on it while the send
waited. If the phone had frozen its app (a HONOR phone does: "The phone
in the background" below), no address would have reached it.

**Built after it, the same day, in tests only:** the app searches when
it starts and each time it comes to the front, and the chosen device
takes the address it is found at; a send that waits uses that address
at its next try (`docs/decisions.md`, the owner's rule of 2026-12-06).
Not on any device yet. Not seen: that a Mac and a Windows PC really say
"resumed" when the window is clicked or shown again, which is what
starts the search there; that the search of a start in the background
(the phone after a restart) does no harm.

**Not seen by anyone:**

- Any of it on a real device: a Mac that waits for a real phone or iPad
  that sleeps and is then woken, which is what the owner asked for. How
  long a real phone takes to answer after its app is opened is not
  known; the simulator and the played device share one computer.
- **A device that got a new address while it sleeps, and does not answer
  a search.** The saved address is then old until the device is awake at
  a moment this app searches (a start, coming to the front, a try of a
  waiting send, the **Send to** box). Two ways to close it, not built:
  take the address from what that device sends to this one, and search
  now and then while the app runs.
- The ten minutes running out in a running app ("X wasn’t found…"
  afterwards). Tests move a clock; nobody waited.
- "Busy", a VPN, two devices waited for at once, a send to another
  device while one waits, and the red line under the waiting, outside
  tests. (The simulator run was made before the review's fixes; the
  fixes were seen in tests and pictures only.)
- A wait on Android, on Windows and in the Mac's window. They run the
  same Dart code as the simulator did.
- What a phone that waits does to its battery, and whether Android lets
  an app in the background go on trying for ten minutes.
- Tries every three seconds for ten minutes on a real network: each is a
  search and one request to the device's last address. Nothing was
  measured.

**Known imperfect:**

- **The queue is in memory.** Quitting the app, or iOS ending it, drops
  what waits without a word. On an iPhone or iPad the tries stop while
  the app is off the screen and go on when it is back; sends whose time
  ran out meanwhile get one more try, and end if it fails.
- **A phone or tablet that waits keeps its screen on** for up to ten
  minutes if the app stays on it, as during a transfer. The Mac is kept
  from sleeping for as long.
- **A transfer that breaks in the middle is not tried again.** Only "not
  found" and "busy" wait.
- **A device that answers and asks its user ("Ask me first") is not
  waited for beyond the minute it has always had;** "No answer from X."
  ends the send.
- **After the device is back, the sends for it lock the three controls**
  one after the other until all have gone, as any send in front does.
- **There is one Cancel for everything that waits,** and no list of what
  waits. With sends waiting for two devices, the time shown is that of
  the device that runs out first.
- **A new send to a device moves the end of the wait for everything
  that waits for it.** Someone who sends to a sleeping device every few
  minutes keeps all of it waiting, and the sending device awake, for as
  long as they go on.
- **A file that arrives while sends wait is said while it arrives;**
  afterwards the waiting line is back and "Last received: …" is not
  shown until nothing waits. The notification still names it. The same
  for a send to another device that went well: "Sent 1 to X." is not
  shown while something else still waits; only what failed is.
- **On a small phone the status can be taller than the room left for
  it** (two devices, a VPN and a long red line, in Russian on 320 × 640):
  the page scrolls, as it always could, and the last lines are below the
  edge until it is scrolled.
- **The device list and a silent try can search at the same time** now
  that **Send to** is free while sends wait. On the iPhone simulator a
  search ran every few seconds during the checks; two at once were not
  tried, and nothing is known about Android's resolver in that case. A
  try that finds nothing by searching still asks the device's last
  address.
- **While a problem is shown** (port taken, folder not writable), the
  waiting line and its Cancel are not, as with a transfer.
- **A file is read when its turn comes,** up to ten minutes after it was
  picked. One that was deleted meanwhile counts as "could not be sent";
  one that changed is sent as it is then.
- **A waiting send keeps the name its device had when it was made.** A
  device renamed meanwhile is waited for under the old name.
- **Of several texts that did not arrive, only the one typed last is in
  the Send text box;** the others are gone.

## The downloads: published; the owner has installed from them, the builder has not seen it

Version 1.0.0 was published on 2026-12-02 (`docs/releasing.md`,
`docs/decisions.md` "Public downloads"); the branch `redesign` became
`main` that day. Version 1.1.0 followed on 2026-12-04, with the send
that waits for its device and the list with the two popups; the branch
`send-popup` became `main` with it. Version 1.2.0 followed on
2026-12-07, with the search by asking ("A device on a cable" below) and
the search at every opening of the app. Version 1.3.0 followed the same
day, with the updates from inside the app; what was checked of its
files is under "Updates from inside the app" below. Version 1.4.0
followed on 2026-12-09, with **Copy** on a text's notification; what
was checked of its files is under "Copy on a text's notification"
below. Version 1.5.0 followed on 2026-12-10, with the list of what is
new in the update question and the looking every two hours; the branch
`whats-new` became `main` with it, and what was checked of its files is
under "What is new, in the update question" below.

Told by the owner, of 1.3.0, not seen by the builder:

- **On their Mac** (2026-12-08) they installed the downloaded app
  themselves and asked for it to be "excluded from the quarantine". It
  was the published 1.3.0 in Applications, marked by macOS as downloaded
  with a browser; the mark was taken off at their word
  (`docs/lessons.md`, macOS). What macOS had said to them before, they
  did not say.
- **On a Samsung phone with One UI 8.5** (2026-12-07) the file first
  gave Android's "App not installed", with nothing more. The file on
  the phone had the size of the published one, and the published file
  was checked again that day (version, signature, alignment): nothing
  wrong with it. The builder's guess was Samsung's Auto Blocker, which
  stops apps that come from no store, and the owner was told where to
  switch it off. On 2026-12-08 they said that it "installed properly"
  after downloading again; whether the blocker was switched off in
  between, they did not say. **So the cause is not known.** The README
  names both ways out.

Seen by the builder, of 1.2.0, each as for 1.1.0 below:

- **The Windows installer,** over the 1.1.0 installed on the owner's
  laptop: the running app went, Windows' list of apps says 1.2.0, the
  Start menu entry and "Start at login" are still there, the app
  started again with its code, and its window said "Ready to send and
  receive." with the Mac still chosen.
- **The Mac disk image:** verifies, the app inside says 1.2.0 (build 3),
  both kinds of Mac, the signature holds.
- **The Android file:** the same key as 1.1.0, version 1.2.0 with build
  number 3. In the emulator it was installed, given the sample code,
  found and chose a device that announces nothing, sent it a text that
  arrived, and saved a file sent to it.
- The three download links give the new files, with the checksums of
  `SHA256SUMS.txt`.

Seen by the builder, of 1.1.0:

- **The Windows installer,** run without its windows on the owner's
  laptop over the copy installed there: the running app was asked to quit
  and went, the files were replaced, the three runtime files lie beside
  the program, Windows' list of apps has "File Syncer 1.1.0", the Start
  menu entry and "Start at login" are still there, and the app started
  again with its code and settings. Its window then showed the list of
  a send ("The list before sending", above).
- **The Mac disk image:** it verifies, holds the app and the shortcut to
  Applications, the app inside says 1.1.0, runs on both kinds of Mac and
  its ad hoc signature holds.
- **The Android file:** signed with the same key as the file of 1.0.0,
  version 1.1.0 with build number 2 (1.0.0 has 1), for Android 7 and
  up. Installed in the emulator, it sent and received ("The list before
  sending", above).
- The three download links of the README give the new files, with the
  checksums of `SHA256SUMS.txt`.

Not seen by anyone:

- **Installing from a download, on any system, by the builder** (the
  owner did it on a Mac and on a Samsung phone: above). What macOS says to an
  app from the internet that Apple has not checked, and whether "Open
  Anyway" is where the README says on every macOS version; Windows'
  SmartScreen and the pages of the installer; Android's questions and
  Play Protect. The README's steps are written from how these systems
  are known to behave.
- **The installer on a PC that never had Visual Studio.** The three
  runtime files were added for it; no such PC was at hand.
- **The uninstaller,** and installing in Russian.
- **A download of 1.1.0 installed over a download of 1.0.0** on Android
  or a Mac. On Android the key is the same and the build number is
  higher, which is what Android checks. On Windows the copy that the
  1.1.0 installer went over had first come from the 1.0.0 installer and
  then from `tool\install_windows.ps1`.
- **Which files the owner's devices run, since 2026-12-07** (the
  owner: "install on all the phones, macbook, windows and iPad"): all
  of them the code of 1.2.0. The Windows laptop got the published
  installer. The two phones (a Xiaomi with Android 13 and the HONOR
  with Android 17) got the published Android file with `adb install
  -r`, over builds that called themselves 1.0.0; each was started
  again from the Mac. The Mac got `tool/install_mac.sh` at the commit
  of the release, not the disk image. The iPad got a build of that
  commit, over the app. It was locked then, so the app could not be
  started; once the owner had unlocked it the same day, the app was
  started from the Mac and runs.
- **Since the afternoon of 2026-12-07 the Mac and the two phones run a
  test version that calls itself 1.2.9** ("Updates from inside the
  app", below): the code of 1.3.0 under a lower number, so that they
  find the published 1.3.0 and update themselves; whether they have
  done so by now is the owner's to say. **The laptop has the published
  1.3.0,** which it fetched and installed itself. The iPad still has
  1.2.0.
- **Since 2026-12-09** the laptop has the published 1.4.0, the two
  phones a test version that calls itself 1.3.9 (the code of 1.4.0),
  the Mac the published 1.3.0 from a download: "Copy on a text's
  notification" below.
- **Since 2026-12-10** the laptop, the Mac and the HONOR have a test
  version that calls itself 1.4.9 (the code of 1.5.0) and will offer
  the published 1.5.0 themselves; the Xiaomi has what it had (the test
  version 1.3.9 or the published 1.4.0): "What is new, in the update
  question" below.

Left for the owner:

- **Keep a copy of two files somewhere safe:** `protocol/lib/token.dart`
  and `~/.config/file-syncer/android-signing.keystore` on the build Mac.
  `docs/releasing.md` says what is lost with each.
- **Up to 1.5, anyone on the same Wi-Fi who has the app can find a
  six-digit code and send to that device.** The owner chose this
  knowingly then; 2.0 replaces the code with a key per person's devices
  and encryption, and does not talk to the older versions.
- Signing with paid certificates (Apple Developer ID, a Windows code
  signing certificate) would remove the warnings.
- Automatic builds on GitHub for every version.

## The redesign: installed, hardly tried on the real devices

The [approved design](../designs/redesign/GUIDE.md) was built into both
apps on 2026-12-01, on the branch `redesign`. The same evening it was
installed on the owner's Mac (`tool/install_mac.sh`) and on the HONOR
phone (`adb install -r`, over wireless debugging).

Seen on the real devices:

- The phone kept its name, code and chosen device through the update and
  shows the new main screen; the page's colour runs under the three
  navigation buttons.
- The Mac app started, listens and announces. Both devices announce the
  same code tag, and the phone accepts a status request made with the
  Mac's code.
- The owner looked at it and said "looks good", without saying what was
  tried.

Not seen on the real devices: **a file or a text travelling between them
in the new build**, the Mac's window and pop-ups by anyone but the owner,
and everything in the lists below.

- **The owner's Xiaomi phone was not updated.** If it still has the old
  app, its Sync is refused by the Mac now (it will say "not found").
  Sending files and texts from it should still work: that part of the
  wire did not change. Update it with `adb install -r` when it is at
  hand.
- **The app did not start by itself on the HONOR phone after the
  update;** it was opened by hand. Until then nothing was listening.
- The Mac was built two commits before the phone; those commits change
  only the phone: Android's navigation bar, and the folder chooser.

Seen on an Android emulator (Android 15, 1080 × 2400, the release build):

- The first screen; typing the code over the real keyboard; the main
  screen with no device chosen; the settings; the language sheet; the
  empty list of devices. In light and dark, in English and Russian, with
  the system's text at twice its size. The clock and the system's icons
  stay readable over both backgrounds.
- Receiving over the real wire, from a script that plays the sender with
  the app's own client (`docs/lessons.md`, "Play the sender from the
  terminal"): a text (the sheet, then Copy); three files with "Ask me
  first" (the question, Save, the files in `Download/File Syncer`, the
  status "Last received: 3 files from …"); the same with the app away (a
  notification with Decline and Save; Save there stored the second set as
  `name (2).txt`).
- The new icons in the launcher and in the notification bar.
- An update with `adb install -r` kept the code and the language.

Seen only in tests and in pictures painted by Flutter on the build Mac
(`docs/lessons.md`, "Look at a screen without a device"):

- **Everything that needs a second device with the same code:** the list
  with devices in it, a chosen device, Send file, Send text with the real
  keyboard, the statuses of a send.
- **The whole Mac window** and its pop-ups: three languages, light and
  dark, the smallest window with the longest name, path, status and
  warning, the pointer over a select, the keyboard's mark moving with Tab.
- The Mac's two native panels, in a small harness that compiles the real
  `Shell.swift`: three languages, light and dark, a long name, a long
  text, clicks, and that Return and Space do nothing.

Not checked by the builder:

- **The Mac app's window.** It runs on the owner's Mac, but nobody
  compared it with the design there: the system's own font (the pictures
  use the test font, and the code's "Menlo" was painted as blocks), real
  shadows, the scroll bar, resizing the window, the native title bar above
  the content, the new Dock and menu bar icons.
- The Mac panels called by the running app, over a full-screen app, on
  another desktop, dragged, clicked while another app is in front, and ⌘C
  on selected text in the text panel.
- TalkBack and VoiceOver, the notch, the phone held sideways on a device.

Known and left:

- **Installed devices must all be updated in one sitting.** Sync was
  removed, which changes what travels between devices.
- **Every device is drawn with the same mark.** A device does not announce
  whether it is a phone or a computer (`docs/decisions.md`, "The look").
  Announcing the kind is a small addition for the day the wire changes
  anyway, such as with the Windows app.
- **The README's two pictures are the design's,** not captures of the
  built apps; they differ in the small sign before "Send to". Pictures of
  the built apps are in `designs/screenshots/` (`mobile/` and `desktop/`;
  since 2026-12-14 those of what was built after 2.1.2).
- **The card names the chosen devices in the list's order at the last
  Done,** and the list puts a device that is not found last. Ticked
  while one was off, the card goes on saying "iPad, Windows laptop,
  Pixel 8" after that device is back (seen 2026-12-11 in the Mac
  pictures), until the list is confirmed again.
- On a computer the code is set in the font "Menlo". Windows has none of
  that name and will fall back to its own fixed-width font.
- A long device name in the Mac's name field is cut at the field's edge
  until it is clicked, as in any text field; the design shows only short
  names there.
- Each group of the Mac's settings is 1 pt taller per dividing line than
  in the design, and its heading 1 pt taller.

## Progress and Cancel: installed, one transfer seen by the owner

**Seen by the owner on 2026-12-02,** on their Mac: a file of 8.6 GB on
its way to the phone, with the bar, "27% · 2.3 GB of 8.6 GB · 42.2 MB/s ·
about 3 min left" and **Cancel**. Whether it arrived whole, and anything
on the phone's side, was not said. The rest of this section is what the
builder saw.

Built on 2026-12-02 on the branch `redesign`: a bar, megabytes of the
total, speed and time left on both devices; Cancel on both devices; the
Mac kept awake during a transfer.

**Installed the same day on the owner's Mac (`tool/install_mac.sh`) and
HONOR phone (`adb install -r`, over wireless debugging).** Seen there:
both started (the phone's app was opened from the Mac with `adb`), both
listen and announce the same code tag, each answers a status request made
with the Mac's code and refuses one made with a wrong code, and the
phone's log shows no crash. **No file has travelled between them in this
build yet,** so nothing of the bar, the numbers, Cancel or the Mac staying
awake has been seen on them. The Xiaomi phone still has the build of
before 2026-12-01.

With the phone's screen off for a few minutes the app's process and
service were alive and it did not answer a request at all; with the
screen woken it answered at once. That is the HONOR freeze under "The
phone in the background", unchanged.

Seen on the Android emulator (Android 15, release build, the sample
code), with the app's own sending code run from the Mac's terminal as
the other device:

- A 3 GB file arrived whole. While it came in, the phone's screen showed
  "Receiving file 2 of 2…", the bar, "71% · 2.1 GB of 3.0 GB ·
  245.8 MB/s · less than a minute left" and Cancel.
- **Cancel tapped on the phone** in the middle of a 4 GB file: the
  1.5 GB half file that was in the folder was gone, the small file sent
  before it stayed, the phone said "Last received: 1 file from MacBook
  Pro…", and the sending side said "Stopped on Pixel 8. Sent 1 of 2."
  within a second. The phone's log says "stopped here".
- **Cancel on the sending side** at 40 % of a 4 GB file: "Cancelled.
  Sent 1 of 2.", and no half file on the phone.

Seen in tests on the Mac that builds: the same three things between the
real sending code and the real receiving code, Cancel while the other
side is asking, the pictures of both screens in three languages, light
and dark and 320 wide, and `caffeinate` starting and ending.

What nobody has seen:

- **The phone app as the sending side**: its bar and its Cancel while a
  file goes out. The emulator cannot find a computer to send to.
- **The Mac app with any of this.** It is installed and running; nobody
  has watched a transfer in its window.
- Any of it on a real phone. Over real Wi-Fi it was seen between the
  Mac's terminal and the Windows laptop: about 53 MB a second each way
  and a believable time left (see "The Windows app"). The 245 MB/s above
  is one computer talking to itself.
- A file of 10 to 20 GB.
- The Mac staying awake through a long transfer (`pmset -g assertions`
  should name `caffeinate` while one runs).
- A new build talking to an old one. By the code it works, with less:
  an old receiver cannot cancel; an old sender whose transfer is
  cancelled on the receiver says "The connection was lost".
- A screen reader on the status: the line is read out when it changes,
  the numbers only when one goes to them, Cancel is a button.

The editable design (`designs/redesign/`) and its exported screens do
not show the bar, the numbers or Cancel: see `designs/README.md`.

## The phone's folder for received files

Built on 2026-12-01 and tried on the emulator: the row in the settings,
Android's chooser, "Documents" picked, files saved there, the question
naming it.

- **Installed on the owner's HONOR phone the same evening**
  (`adb install -r`); the app starts. Nobody has opened the chooser
  there yet.
- Seen only in tests: a folder in a cloud being refused with its sheet, a
  memory card (`/storage/XXXX-XXXX/…`), a long path in the row, Russian
  and Serbian.
- Not tried at all: an Android older than 11, where the chooser offers
  other folders; a chosen folder that disappears later (a card taken
  out). The status then says that the phone can't save, as on the Mac.
- A new phone is not asked for a folder at first launch (see
  `docs/decisions.md`); the owner said "on the first time or in the
  settings".
- Since 2026-12-22 (no access to all files) only a folder the app can
  save into is taken, which is one inside `Download` or `Documents`:
  the entry at the top of this page says what was seen of it.
- The design's pictures of the phone's settings do not show the row.

## The Windows app: installed on one laptop, used once by the owner

**Where it stands (2026-12-02).** The owner chose a first version that is
"window only" (no tray icon, no Windows notifications, everything inside
the window), with a Quit button and no second copy. Design:
`docs/superpowers/specs/2026-12-01-windows-app-design.md`. Task list:
`docs/superpowers/plans/2026-12-02-windows-app.md`.

It was written on the Mac with the laptop switched off. On 2026-12-02 it
was built, installed and tried on the owner's Windows 10 laptop, from the
Mac over SSH. **The C++ compiled at the first try and the install script
ran through; no line of code had to be changed.**

**The owner's first use, the same day.** The owner typed their own code
on the laptop and sent it a text and a photo from another device. The
laptop's log has them saved; the owner saw no sign of it ("no messages,
no nothing") and sent the photo three times. The app was at "After
saving: Do nothing", and one line at the bottom of the window was all
that said so. Since then a new PC shows what arrives in Explorer
(`docs/decisions.md`, "Windows"), and that build is installed on the
laptop. The laptop's own setting was already at "Show in Explorer": the
owner had switched it by hand.

Seen on the laptop, with the sample code, the app's own sending code run
on the Mac as the other device, and clicks and keys sent to the window by
a script (`docs/lessons.md`, "Look at the Windows app from the Mac"):

- **The window:** title, icon, 460 x 760, no smaller than 460 x 720 (a
  smaller size asked from outside is refused), Segoe UI for words and a
  fixed-width font for the code, English and Russian.
- **Setting up:** "I have a code", six digits typed on the keyboard, Save.
- **Found and finding:** the Mac sees the laptop's announcement. The
  laptop lists a device announced from the Mac with the same code, within
  ten seconds (not yet after three), and chooses it as the only one.
- **Receiving:** files saved; `a:b?.txt` as `a_b_.txt`, `notes.` as
  `notes`, `NUL.txt` as `_NUL.txt`, a second one as `... (2)`; a text
  shown in its box and saved with "Save as file"; the question with Save
  and Decline ("Declined on ..." at the sender); a folder chosen in
  Windows' own dialog, outside the user's folder, shown whole and used.
- **Sending:** a text with `%`, `(`, `+` and a link in it; a file picked
  in Windows' own dialog, with spaces and a comma in its name; a 3 GB
  file, whole.
- **Progress and Cancel over real Wi-Fi,** both ways between the Mac and
  the laptop: the bar, and "3% · 263.5 MB of 8.0 GB · 53.4 MB/s · about
  3 min left". Cancel on the receiving laptop in the middle of 8 GB: the
  half file gone, the file before it kept, "Stopped on ..." at the
  sender. (A reviewer had suspected that Windows would keep the
  `.screensync.part`; it does not.) Cancel on the sending laptop:
  "Cancelled. Nothing was sent.", and no half file on the Mac.
- **The window's life:** the close button minimises and the app goes on
  receiving; a text or a question that arrives then brings the window
  back; a second start brings it back and stays one copy; `--quit` ends
  the running copy; started with `--minimized` it starts minimised and
  draws properly when a request restores it; **Quit** ends it. After
  `--quit` and after Quit the announcement is gone from the network.
- **Start at login:** on from the first start; the registry value is
  `"<path>\screensync.exe" --minimized`, with its quotes.
- **Show in Explorer** opens Explorer on the folder.
- **Arrived files shown in Explorer,** with the owner's code on the laptop
  and small test files sent from the Mac by the app's own sending code
  (removed again afterwards), watched by a script on the laptop:
  - No window of the folder open: one opens on top, the files selected.
  - A window of the folder open, whoever opened it: no second one; the
    new files are selected in it (one, two, three at once) and it comes
    on top. Minimised, it is brought back.
  - Two windows of the folder open: the files are selected in one of
    them and that one comes on top.
  - While a script typed letters into a Notepad in front: the window came
    on top with the files selected, and every letter stayed in the
    Notepad. With nobody typing, or File Syncer in front, Explorer also
    got the keyboard.
  - Names with a comma, spaces, brackets and Russian letters: selected.
  - Before the fix was written: started as a program
    (`explorer.exe /select,`), Explorer opened one more window for every
    file.
- **The install script,** run over SSH: build, copy, Start menu entry.

Met on the way:

- **Windows blocked the app at its first start.** The laptop's home Wi-Fi
  is "Public" to Windows. The firewall's question stood on the screen
  with nobody there, and until it is answered Windows keeps two Block
  rules for the program. The Mac still listed the laptop (Windows itself
  does the announcing) and could not reach it. The builder turned those
  two rules to Allow from SSH, which is what "Allow access" does, and
  closed the question. The install script's advice now names this.
  **Still so:** a user who closes the question without Allow has a PC
  that is listed and cannot be sent to, and the app says nothing about
  it.

Not seen by anyone:

- **The owner has not yet seen a file arrive with the new build:** the
  folder opening by itself was seen by a script only. Nor has anybody seen
  the laptop send to the owner's phone or Mac, or the three devices
  listing each other.
- **Explorer on Windows 11,** where one window holds several folders in
  tabs. The code skips a folder that is in a tab not showing and asks
  Windows for a window instead; whether that then opens a second window,
  or which tab comes forward, nobody has seen. The laptop has Windows 10.
- Showing files of a folder on a network drive or of a path longer than
  about a thousand letters; a folder that is gone.
- A film being watched full screen when a file arrives: the Explorer
  window is expected to come over it.
- A real start at login, after signing in.
- Whether the window comes **in front** of other programs when a question
  or a text arrives, or only flashes in the taskbar: the script that
  looked takes the front itself.
- **Copy** on a received text (it would have replaced what the owner had
  copied), Alt+F4 and the taskbar's "Close window", the dark title bar,
  Serbian.
- The device list with more than one device; the name field; Change code.
- Whether an announcement stays behind when the program is ended by
  force.
- The install script run at the computer itself: asking a running copy
  to quit, and starting the app.
- A Windows whose own language is Russian or Serbian.
- The laptop's Flutter (3.50.1) is newer than the Mac's (3.47.6): it
  changes `app/pubspec.lock` there (left uncommitted on the laptop) and
  marks `package:flutter/material.dart` as deprecated in favour of a
  package `material_ui` (13 analyzer notes there, none on the Mac).

Left on the laptop by the builder: helper scripts in a folder beside the
project (not in git), the first experiment's `app/windows` moved aside
beside the project, and two stashes in the clone. The window's last line
names "Test sender", the name the test files were sent under, until the
next file arrives.

Not in this version, by the owner's choice: a tray icon, running with no
window, Windows notifications. Also not: an installer file, the VPN
notice, keeping the PC awake during a transfer.

## The iPhone and iPad app: on the owner's iPad, seen mostly in the simulator

Built on 2026-12-02 (`docs/superpowers/specs/2026-12-02-ios-app-design.md`)
and installed that evening on the owner's iPad (7th generation,
iPadOS 18) with the owner's free Apple ID.

**The app stops opening on 2026-12-09, about 22:23.** A free Apple ID
gives seven days, counted from the day Apple gave the permission to
sign, not from each install: the installs of 2026-12-05 (the build with
the popups) and of 2026-12-07 (version 1.2.0) were signed with the
permission of 2026-12-02 and did not move the day. After that moment it has to be installed again from this
Mac, over the app, never after an uninstall (`docs/lessons.md`, "Put the
app on a real iPhone or iPad"); whether Xcode then gets a new seven days
by itself was not seen yet. The owner was told on the day and before,
and said on 2026-12-09: "iPad just ignored for now". So it was not
installed again, and the app there no longer opened.

**Installed again on 2026-12-13, at the owner's word: 2.1.0, over the
app.** The device says 2.1.0. The permission it was signed with was
given on 2026-12-10 and ended on 2026-12-17, about 10:08 UTC. Starting
it from the Mac was refused ("RequestDenied"); the builder did not see
it run, and the iPad was not added to the owner's devices then.

**Installed again on 2026-12-27, at the owner's word, and since that
day one of the owner's devices.** First the published 2.9.0 (build 23),
then the test version 2.9.9 (build 24, the Iris colours), both over the
app: the photo received on 2026-12-02 was still in its folder
afterwards. Xcode got a new permission by itself, ten days after the
old one had ended: given on 2026-12-27, it ends on **2027-01-03, about
08:21 UTC**, and the app stops opening then. iPadOS refused to start
the app ("its profile has not been explicitly trusted by the user")
until the owner had trusted their Apple ID again in **Settings ›
General › VPN & Device Management**; the trust of 2026-12-02 was gone
with the old permission. After that `devicectl device process launch`
started it. The owner chose **Join my devices** there and typed the six
digits another device showed.

**Seen with the real iPad on 2026-12-27,** from the other devices; its
screen nobody but the owner saw:

- The laptop and the Xiaomi list it as "iPad", online.
- It answered the laptop's question of what it already has, and
  received a 10 MB file from the laptop, a text and a picture of 0.7 MB
  from the Xiaomi. The two files were copied back over the cable
  (`devicectl device copy from --domain-type appDataContainer
  --domain-identifier dev.screensync.ios --source Documents/<name>`)
  and are the same bytes.
- **Not tried:** sending from it, a large file, many files, a video
  from the library, and what it does off the screen.

**Seen with the real iPad on 2026-12-02,** from the Mac; nobody but the
owner saw its screen:

- Signing with the free Apple ID, building and installing over the cable.
- iPadOS refused to open the app until the owner had trusted their Apple
  ID on the iPad; after that the app ran.
- After the owner's first start the iPad was announced on the home Wi-Fi
  with the same code as the Mac, and the Mac could open a connection to
  its port. So the local-network question was asked and allowed, and
  finding works over real Wi-Fi.
- **The owner's word, the same evening: "It went good, it worked."** They
  had been asked to send a photo from the iPad to the Mac and a file
  back. Which files they sent, and how the screens looked, is not known.

**Seen on 2026-12-02** in the simulated iPad Air 11-inch and iPhone 17
(iOS 27.2) on the Mac, with the sample code, against a played device:

- The first screen, the code typed in, the home page, the settings; in
  English and Russian; light and dark; upright and sideways; the iPad's
  middle column.
- It found the played device and sent it: a text; two photos (a HEIC
  byte for byte, a JPEG as the library had it); a 74 MB video, byte for
  byte; from the Files app a small file with Russian text and 300 MB of
  random bytes, both byte for byte. The copies made for sending were gone
  afterwards.
- It received (iPad only): two small files; a text, and **Copy** put it on
  the clipboard; with **Ask me first** the question, **Save** and
  **Decline**; a 300 MB file. Sent to the home screen it gave up the port;
  brought back it listened and received again.
- **Save files to** opened the Files app at "On My iPad", with the File
  Syncer folder in it.
- The app also compiles for a real device (unsigned, 17.7 MB).

**Not seen by anyone:**

- **How the screens look on the real iPad,** and any transfer there
  besides the owner's own first try: a large file, many files, a video
  from the library.
- **Whether another person can build it as the README says.** An
  identifier (`dev.screensync.ios`) belongs to the first Apple account
  that used it, which is now the owner's; the README tells others to
  change it when Xcode refuses. Nobody else has tried.
- **What the app says after a "no" to the local-network question** of the
  first start (the owner allowed it). The status should then show "Other devices can't
  find this iPad… Settings › Privacy & Security › Local Network", but
  that depends on the announcing plugin reporting the refusal, which the
  simulator cannot show. If it does not, the app would say "Ready" and
  find nothing.
- **A real iPhone.** Only the simulated one was tried.
- **Leaving the app during a transfer.** The app asks iOS for its short
  extra time; how long that is and what the status says afterwards is
  unknown. A long transfer is expected to fail when the app is left.
- **A long video from the photo library.** iOS has to get it out of the
  library first, which takes time on a device; the sheet "Getting the
  files ready…", its **Cancel** and the device staying awake meanwhile
  exist for that and were only ever exercised in tests: in the simulator
  the copying took no time.
- **A photo or file that is only in iCloud.** The sheet "Couldn't read 2
  files" is shown in tests; that iOS really reports such an item as
  failed, and how long it tries first, was not seen.
- **A system picker that covers the whole screen** (an iPhone held
  sideways may show it so). Flutter then tells the app it left the
  screen, and the app would stop receiving until the picker closes. Read
  from Flutter's code by the reviewer, not seen. To check: open a picker
  sideways while a file is arriving.
- **Receiving on a simulated iPhone**, the Serbian screens on iOS, an
  iPad's Split View and Slide Over, a keyboard and a pointer on an iPad,
  the system's larger text sizes on a device.
- **The screen staying on** during a transfer, and a transfer of many
  gigabytes.

**Known imperfect:**

- **The VPN notice** knows the tunnel names Android uses. On iOS some
  VPNs use another name (`utun…`), which every iPhone also has without a
  VPN; such a VPN is not noticed.
- **A received photo stays in the Files app.** Putting it into the Photos
  library, and "Share → File Syncer" from other apps, are not built.
- **A picked file is copied before it is sent.** On the device's own
  storage that costs nothing; a file on a memory stick or in iCloud is
  copied in full first and needs that much free room.
- **Nothing is published** and nothing can be without a paid Apple
  developer account (`docs/releasing.md`). A plugin that asks for
  permissions on Android is compiled into the iOS app unused; Apple's
  review may ask about it.
- **With "Ask me first", a question that arrives while a system picker
  is open lies under the picker.** The sender waits until the picker is
  closed; there is no notification to carry the question, as on Android.
- **The folder's row opens the Files app one level above the folder,**
  and not at all usefully while the folder is still empty (the Files app
  hides an empty app folder).

## A device on a cable: the search by asking is built, not seen on a cable

**A user of the published app reported it, through the owner, on
2026-12-07:** a Windows PC on the network by cable and phones on Wi-Fi do
not find each other. Nothing is listed, not the PC on the phones and not
the phones on the PC. The addresses reach each other.

- **It was not meant to be so, and nobody had tried a cable.** Nothing in
  the code asks for Wi-Fi; every device of the owner's is on Wi-Fi.
- **The likely cause, not confirmed:** the user's router does not carry
  multicast, and so no Bonjour announcement, between its cable side and
  its Wi-Fi side. It fits "nothing listed in either direction". Nobody
  has looked at that network.
- **Built on 2026-12-07, the owner's word "implement the fix now":** the
  search by asking (`docs/how-it-works.md`, "Finding each other";
  `docs/decisions.md`, "Sending and receiving"). **Published the same
  day as version 1.2.0 and installed on the owner's devices** ("The
  downloads" above).
- **Seen with the real apps, all on Wi-Fi (2026-12-07):**
  - The Android app of 1.2.0 in the emulator found, by asking only, a
    device that announced nothing: the new receiver, played on the Mac
    at port 8765 with the sample code and no announcement (the Mac app
    was stopped for it). The app chose it as the only device, and a
    send went in each direction.
  - The installed apps answer the question: the Windows laptop, the Mac,
    and both phones over their `wlan0`, the Xiaomi with its screen off.
    The Mac's old build, asked before it was replaced, said `404`, as
    an older version should.
  - Asked from the Mac with the Mac app's own code (read inside a
    throwaway script), the real network gave two of the owner's devices
    in 2.1 seconds: the laptop and the Xiaomi phone, whose screen was
    off. The HONOR phone did not answer: its app was off the screen
    and frozen ("The phone in the background" below).
  - Later that day, with the iPad unlocked and its app started: asked
    the same way, four devices answered in 2.1 seconds, one of them
    the iPad, and the Mac's chosen device among them.
- **Seen, on the owner's Mac and its real Wi-Fi, with a throwaway test
  (2026-12-07):** the Mac names one home address and 253 to ask. Asking
  all of them on port 8765, 64 at a time, took 2.0 seconds. With only
  256 open files allowed, as an app started by macOS has, no connection
  failed for want of one. A receiver built from the new code, listening
  on the Mac at another port, was found through the real search at the
  Mac's own Wi-Fi address. No other device answered on port 8765 at
  that moment, so no real second device has been asked yet.
- **Not seen by anyone:**
  - A device on a cable, of any kind, and the reporting user's network.
    Whether the fix helps them is known only when they have 1.2.0 on
    the PC and on a phone.
  - **A real app doing the asking, on a real device.** What was seen is
    the real apps answering, the emulator's app asking, and a script on
    the Mac asking. Nobody has looked at the **Send to** list of a real
    phone, the iPad, the Windows PC or the installed Mac app since the
    update. Open with it: what Windows calls its networks on a real PC
    with virtual machines, and the Mac app's real limit of open files.
  - Two real devices, one found by its announcement and the other by
    asking, in one list.
- **The words:** the README says "network" since 2026-12-07 (the
  owner: "yes, change the wording in the README") and has a part "A
  computer on a cable". **The app's own texts still say "Wi-Fi"**
  ("Searching your Wi-Fi…", "Check that Wi-Fi is on", "the same Wi-Fi
  and code"), in all three languages; the README quotes them as they
  are. Asked of the owner whether they should change too.
- **Two other causes the fix does not or only partly cover:**
  - Windows makes the firewall rules for the kind of network the PC was
    on when it asked (`docs/lessons.md`, "Windows asks its firewall
    question…"). A cable is another network to Windows, and a new one is
    "Public". Then the PC is listed, but nothing reaches its port; only
    the user can allow it (`README.md` says how).
  - A PC announced with an address nobody reaches (virtual adapters).
    The address that answers when asked now wins; a send that finds the
    announced address first still tries that one first.
- **Known limits of the asking:** a home network bigger than 256
  addresses is asked only in the device's own block; on Windows a VPN
  whose adapter has an ordinary name and a home-range address gets its
  block asked too; at most four blocks.

## Updates from inside the app: published in 1.3.0, real updates seen on Windows and in the Android emulator

Built on 2026-12-07 (`docs/how-it-works.md`, "Updates";
`docs/decisions.md` for what was decided) and **published the same day
as version 1.3.0**, after the owner had tried a test version on their
devices and said "Everything went well … you can publish it". The apps
people have (1.2.0 and older) do not look for updates: they are
installed over by hand once.

**The first real update** (2026-12-07, minutes after publishing): the
test version 1.2.9 on the owner's laptop, started minimised as at
login, found 1.3.0 on GitHub, brought its window up with "Version 1.3.0
is available. You have 1.2.9."; after **Update** it showed the bar
("29% · 3.3 MB of 11.3 MB"), ended, and ran again as the published
1.3.0 (Windows' list of apps says 1.3.0, the port answers, the
settings were kept).

**The second, on Android** (2026-12-09, minutes after 1.4.0 was
published): the published 1.3.0 in the emulator (Android 15), with the
sample code. It had looked once that day, before the release, so
nothing came by itself. **Update to the latest** in its settings
started at once: "Version 1.4.0 / Updating File Syncer", the bar ("25%
· 13.5 MB of 53.7 MB"), then Android's box that the phone isn't allowed
to install unknown apps from this source. **Settings** there, the
switch **Allow from this source** on, and back: the app's settings
again, with no question from Android (Back was pressed twice; the
second press may have closed Android's question, which was not seen).
**Update to the latest** once more: Android installed without asking
anything and closed the app. Afterwards the app was 1.4.0 (build 5),
ran again without being opened, and its settings showed "Version
1.4.0" and the code.

**The third, on Android again** (2026-12-10, minutes after 1.5.0 was
published): the published 1.4.0 in the emulator took 1.5.0 the same
way, from the first release whose `update.json` has lines of what is
new: "The release of 1.5.0" below.

**Not seen yet from the real GitHub:** a real Android phone, and the
Mac's **Download**. The owner's two phones have the test version 1.3.9
and the Mac the published 1.3.0, so all three will offer 1.4.0; what
they showed is the owner's to say. Since 2026-12-10 the laptop, the Mac
and the HONOR have the test version 1.4.9 and will offer 1.5.0.

Seen of the files of 1.3.0 before they were published:

- **Android:** version 1.3.0, build 4, signed with the same key as
  1.2.0 and as the test version on the phones; in the emulator it
  started, took the sample code, and received and saved a file sent
  from the terminal. Sending from it was not tried again (the owner had
  sent and received with the same code under the number 1.2.9).
- **Mac disk image:** verifies, the app inside says 1.3.0 (build 4),
  both kinds of Mac, `codesign --verify --deep --strict` passes.
- **Windows installer:** run without its windows in the owner's
  session over the test version: the app went, the program and Windows'
  list of apps say 1.3.0, the app started and its window said "Version
  1.3.0". (The test version was put back afterwards, for the real
  update above.)
- **`update.json`:** names version 1.3.0, build 4 and the three files
  with the sizes and sums of `SHA256SUMS.txt`; the tool writes it only
  when the signature fits the key built into the apps.

And after: the six files came down through the README's `latest` links
with the right sums; and a throwaway script with the app's own code
(`UpdateSource`) got the signed answer "1.3.0, build 4" from GitHub and
took each of the three files, which it does only with the signed size
and sum.

**The owner tests it first** (2026-12-07: "I would test them on the
devices and then, if everything works okay, you would publish it").
The Mac, the laptop and the two phones got a test version that day:
the committed code with the real keys and GitHub's real address, built
with `--build-name=1.2.9 --build-number=3 --dart-define=FS_VERSION=1.2.9`
(`docs/releasing.md`, "A test version on the owner's devices"). Seen
after installing: each says 1.2.9 and answers on its port; the laptop's
window shows "Version 1.2.9 / Update to the latest" and no pop-up; asked
with the app's own code, GitHub before the release gave nothing to
take, after 0.6 seconds, without an error. The update itself could not
be tested that way, with nothing newer published; it was seen when
1.3.0 came out (above). **Still to hear from the owner:** what the
Xiaomi and the HONOR show around Android's question, and what the Mac's
**Download** does.

What was seen before that, with a pretend version 1.3.0 served from the
Mac and signed with a try-out key (`docs/lessons.md`, "Try the updater
without publishing"):

- **Android, in the emulator (Android 15):** with no server nothing is
  shown, and the settings' button says "Can't check right now". With the
  server the pop-up comes when the app is opened; **Not now** closes it
  and it is not asked again that day; with the emulator's clock set 21
  hours ahead it came back. **Update** downloaded the file with its bar,
  and Android asked: first that the app may not install apps, then,
  after the switch was turned on, "Do you want to update this app?". A
  no to either closed the app's pop-up. After a yes the app was 1.3.0,
  its code and settings were kept, and receiving ran again without the
  app being opened. **With the switch already on, Android installed the
  next try without any question** and just closed the app.
- **Mac, a copy with a temporary home:** at its start the pop-up
  **Update File Syncer?** with "The download page opens in your
  browser", **Not now** and **Download**; in the settings the row
  "Version 1.2.0 / Update to the latest" and the switch.
- **Windows 10, the owner's laptop** (two try-out installers made there
  with `tool\package_windows.ps1 -TryArgs`, the "old" one installed over
  the owner's app, the Mac's pretend server reached through an SSH
  tunnel): the pop-up at the app's start; **Not now** closes it;
  **Update to the latest** in the settings, and **Update** in the
  pop-up, each downloaded the installer, showed "Installing… File
  Syncer will restart by itself", and within five to ten seconds the
  app had ended, was replaced and ran again as 1.3.0 with its window
  open, the port answering, the settings as before and the download
  folder gone. Windows asked nothing and warned of nothing. Started
  with `--minimized`, as at login, the window came up with the pop-up
  (after a fix, below); the updated app started the same way, with
  nothing newer to find, stayed minimised. The installer run by hand
  without `/RELAUNCH=1` did not start the app. The script's key check
  accepted the laptop's key and, tried with made-up keys in a folder of
  its own, refused another key, an empty one, a file without one and no
  file. Afterwards the published 1.2.0 was installed again and the
  settings file put back, byte for byte.

A fault this found, fixed the same day: started minimised, the app
asked for its window before Windows had shown it for the first time,
and that first showing minimised it again with the pop-up inside
(`docs/lessons.md`, "A Windows build computer"). It showed only when
the server answered at once.

What nobody has seen:

- **On Windows:** the progress bar (eleven megabytes from the same
  network are there before a picture can be taken); an update that
  waits for a transfer; a download that fails or is cancelled; the
  hourly look of an app that runs for days; Windows 11; an antivirus
  other than this laptop's. And whether the window gets the keyboard
  when it comes up while the user types elsewhere: by the earlier
  findings it does not, and its taskbar button flashes.
- **The Mac's Download button pressed.** The pop-up was seen, not what
  the button does: the copy's window could not be pressed without
  taking the owner's pointer (`docs/lessons.md`, "macOS"). Tests hold
  that the button calls `/usr/bin/open` with the releases page; the app
  is not sandboxed and starts other programs the same way.
- **Not now, the settings' button and "the next day" on a Mac:** in
  tests and on Android only.

- **A real update:** an installed published version finding the next
  published one on GitHub. It can only be seen when the version after
  the first one with the updater comes out.
- **A real phone.** Xiaomi's and HONOR's systems put their own screens
  around installing apps; what they show is not known.
- **Android older than 15.** Before Android 12 there is always Android's
  question; whether older versions show the same two questions was not
  looked at.
- **The texts in Russian and Serbian on a device:** laid out in tests
  only.

Imperfect, and left so:

- **On Windows the last row of the window, "Closing the window keeps
  the app running" with Quit, is half under the status line** at the
  window's first size, since **General** has two rows more. The page
  scrolls, so Quit is one turn of the wheel away. A taller window does
  not fit a 1080p laptop screen at 125%. Not shown to the owner as a
  question yet.

- **After an update Android leaves the app closed.** The screen is
  opened by the user. The first time they are left on Android's
  "Install unknown apps" page. Receiving started again by itself in the
  emulator and on the HONOR (after `adb install -r`, which is the same
  event for the app); **on the Xiaomi it did not:** no process until the
  app was started. Why was not found (its log said nothing of it; the
  Xiaomi's own Autostart switch is the first suspect). The README tells
  people to open the app once.
- **A new phone with an old download** sees the pop-up over the very
  first screen, before it has a code.

## What is new, in the update question, and the looking every two hours: published in 1.5.0, no list seen on a real device yet

Built on 2026-12-09 at the owner's wish (`docs/decisions.md`, "Owner's
rule (2026-12-09): the update question says what is new"), on the
branch `whats-new`. **Published on 2026-12-10 as version 1.5.0**
(build 6), at the owner's word ("its on, publish it"), together with
the looking every two hours; the branch became `main` with it. What was
checked of the files is under "The release of 1.5.0" below. The lines
of 1.5.0 in `tool/whats_new.json` (those of 1.4.0 beside them were
never shown by any app: no published app that was offered 1.4.0 knew
of lines), as shown to the owner before, in the three languages (the
first on 2026-12-09, the second on 2026-12-10; they did not object and
said to publish):

- "The question about a new version now lists what is new in it" /
  "Вопрос о новой версии теперь показывает, что в ней нового" /
  "Pitanje o novoj verziji sada pokazuje šta je u njoj novo"
- "The app looks for a new version every two hours, not once a day" /
  "Приложение ищет новую версию каждые два часа, а не раз в день" /
  "Aplikacija traži novu verziju na svaka dva sata, a ne jednom dnevno"

**A test version (1.4.9, build 5) is on the owner's laptop and Mac
since 2026-12-09,** at their word ("Do it"), so that these devices show
the question with the list when 1.5.0 is published: with the apps they
had (the old pop-up) they would have been offered 1.5.0 without one.
Seen after installing: the laptop's program says 1.4.9+5, runs and
answers on its port with its code still chosen; the Mac's app says
1.4.9 (build 5), runs and answers on its port (it replaced the
published 1.3.0 from a download, as `tool/install_mac.sh` replaces an
app). **The HONOR got it on 2026-12-10,** over Android's wireless
debugging, which the owner had switched on: installed over the test
version 1.3.9 with `adb install -r`; it says 1.4.9 (build 5), ran again
by itself, and its receiving service is up. **The Xiaomi is not done:**
it was on Wi-Fi, but the Mac reached it neither by a cable nor by
wireless debugging, and the owner was told. It has the test version
1.3.9 or, if it took the update, the published 1.4.0: either way the
old pop-up, so it will offer 1.5.0 without a list. The file for it is
built (signed like the published one, version 1.4.9, build 5) and lies
outside the repository; if it is gone, build it again
(`docs/releasing.md`, "A test version on the owner's devices").

**On 2026-12-10 the test version was built again,** under the same
number, with the looking every two hours in it, and put on the Mac and
on the HONOR (both say 1.4.9, build 5, run and receive). The laptop
was switched off then. It got the rebuilt test version an hour later,
when the owner had switched it on for the release: first the release's
own installer was run over the app as the check, then the test version
was put back, so that the laptop finds the release by itself
(`docs/lessons.md`, "The laptop's test version and the release check
get in each other's way"). Its program says 1.4.9+5, runs and listens,
and its Dart code is that day's build.

**The looking every two hours** (the owner's rule of 2026-12-10,
`docs/decisions.md`) was built the next day on the same branch and
went out with it. **Seen, in the emulator (Android 15),** with a
try-out build, a pretend server and the emulator's clock set ahead by
hand; the server's log says when the app looked:

- First opening: one look, the question about a pretend 1.5.0 with its
  two lines. **Not now.**
- Opened again at once: no look, no question.
- Three hours on: a look, no question.
- A pretend 1.6.0 published; opened at once: no look (two hours were
  not over). Two hours and ten minutes on: a look, and the question
  about 1.6.0 with its line, five hours after the "Not now" to 1.5.0.
  **Not now.**
- Three hours on: a look, no question. Eighteen hours on (the next
  day): a look, and the question about 1.6.0 again.

**Not seen of it:** a computer's half-hourly timer on a real computer
(tests only), **Update to the latest** counting as asked (tests only),
and any of it on a real device.

**What nobody could see before the release:** the list on a real
device from the real GitHub. An app shows the lines of the version it
is *offered*, so people see their first list when an app with 1.5.0 is
offered the version after it. The owner could not try it on their
devices the usual way either (a test version finds nothing newer to
offer): they were shown pictures instead.

**The owner's laptop, Mac and HONOR are the first real devices to show
a list,** now that 1.5.0 is out: their test version has the code of
1.5.0 and is offered 1.5.0 with its two lines. Each had looked shortly
before the release (when it was installed and started), so each asks
at its first look two hours after that: a phone when the app is opened,
a computer when its window comes to the front or by its half-hourly
timer. The owner was told when to expect it. **What the three showed
is the owner's to say;** nobody has seen it yet. The Xiaomi has the old
pop-up and is offered 1.5.0 without a list.

**The HONOR took the release.** In the evening of 2026-12-10 it said
1.5.0 (build 6) where the test version 1.4.9 had been installed that
morning: so it was offered 1.5.0 and installed it, through the
question or by hand. Whether the question showed the list, and how it
looked, the owner has not said yet. The Mac still said 1.4.9 that
evening (its question only opens the download page). Both then got
the test version of the next version (above, "Sending to several
devices").

### The release of 1.5.0

**Seen of the files before they were published** (2026-12-10):

- **Android:** version 1.5.0, build 6 (1.4.0 has 5), signed with the
  same certificate as the file of 1.4.0, and the 16 KB alignment
  passes. In the emulator (Android 15) it was installed over the
  published 1.4.0 with the sample code and ran again by itself. A text
  sent to it while another app was in front came as a notification
  with **Copy**; the tap took the notification away and left the other
  app in front. A file sent to it was saved in `Download/File Syncer`.
- **Mac:** the image verifies; the app inside says 1.5.0, build 6, is
  for both kinds of Mac, and its signature holds.
- **Windows:** the installer was run without its windows in the
  signed-in session, over the installed test version: the running copy
  went, Windows' list of apps says 1.5.0, the three runtime files are
  beside the program, and the app started again by itself, listening,
  with its code. Its window says "Version 1.5.0" and "Ready to send and
  receive".
- **`update.json`:** the version, the two lines in each language and
  the three sums agree with the files and with `SHA256SUMS.txt`. The
  code of the published 1.4.0 (as under "Seen, with the code of the
  published 1.4.0" below) reads the signed file as version 1.5.0,
  build 6, with its three files, and the signature fits.

**Seen after publishing:**

- The six files behind the README's links are, byte for byte, the ones
  that were built, and the three sums fit.
- The app's own code (`UpdateSource`, in a throwaway script) was still
  told "1.4.0, build 5" for about three minutes after the release was
  made, then "1.5.0, build 6", and took the three files with the signed
  sizes and sums (`docs/lessons.md`, "Right after publishing, "latest"
  can still be the version before").
- **A published 1.4.0 took the real release,** whose file has lines,
  in the emulator (Android 15): **Update to the latest** in its
  settings started at once ("Version 1.5.0 / Updating File Syncer",
  the bar at "13% · 7.3 MB of 53.7 MB"), then Android's box about
  unknown apps, **Settings**, **Allow from this source**, and back by
  that page's own arrow: the app's settings again, with no question
  from Android. **Update to the latest** once more: about half a minute
  later Android had installed without asking and closed the app.
  Afterwards the app was 1.5.0 (build 6), ran again without being
  opened, its receiving service was up, and its settings showed
  "Version 1.5.0". As a 1.4.0 it showed no list: it does not know of
  lines.

**Seen, in the emulator (Android 15),** with a try-out build of this
code (1.4.0, a try-out key, a pretend server on the Mac:
`docs/lessons.md`, "Try the updater without publishing") and a pretend
version 1.5.0 signed by the tool with `--news=<a list>`:

- At the first opening the question came with "What is new" and three
  lines under "Version 1.5.0 is available. You have 1.4.0.", the third
  of them running over three lines; **Update** and **Not now** under
  it. The same in Russian ("Что нового") and in Serbian ("Šta je
  novo"), each with its own lines (the app's language was set with
  `cmd locale set-app-locales`).
- Five lines of 120 signs each, in Russian: all on the screen at once,
  with both buttons, nothing cut.
- The same version signed with `--news=none`: the question as it was
  before, with no heading.

**Seen, painted on the Mac** (`docs/lessons.md`, "Look at a screen
without a device"): the question of a computer in the three languages,
as Windows shows it and as a Mac does (**Download**, with the line
about the download page after the list).

**Seen, with the code of the published 1.4.0** (`update_info.dart` as
the tag has it, in a throwaway script; 1.3.0 has the same file): it
reads a signed file with the lines as version 1.5.0 with its three
files, and the signature fits. So the apps people have go on updating.

**Not seen by anybody:**

- A real phone, a real Windows window and a real Mac window with the
  list (the computers only painted, in Flutter's own font).
- The update itself going through after a question with a list, on a
  device: a test does it against a server of its own, with a real
  signature.
- A real Mac taking a release: **Download** on the question only opens
  the download page; nobody has reported it.
- A language the app gets later: such an app shows the English lines of
  a version that has none in its language. Tests only.

**Known to be imperfect:**

- **Update to the latest** in the settings takes a newer version at
  once, without the question, so the list is not shown on that way.
- A long line is cut by whole signs, not by what a reader takes for one
  letter: an emoji made of several signs can be cut in two. The tool
  refuses such a line long before (120 signs), so this needs a file
  that the tool did not write.

## Copy on a text's notification: published in 1.4.0, tried by the owner

Built on 2026-12-07 at the owner's wish (`docs/decisions.md`, "Owner's
rule (2026-12-07): a text can be copied from its notification"). A test
version (1.3.9, build 4: below the next release, with the real keys)
was put on the owner's two phones that day, installed over the app at
their word; both ran it (the Xiaomi again only after the app was
started, the HONOR by itself). On 2026-12-09 the owner said: "Yes, I
tried it. It works. You can publish." On which of the two phones, and
whether also with the phone locked, they did not say.

**Published the same day as version 1.4.0** (build 5). Nothing else is
new in it; on Windows and on a Mac only the number changed.

**Seen of the 1.4.0 Android file before it was published, in the
emulator (Android 15):**

- Its certificate is that of the 1.3.0 file, its build number is 5.
- Installed with `adb install -r` over the published 1.3.0, into which
  the sample code had been typed: the code was still there, and the app
  ran again by itself.
- A text sent from the terminal with Android's Settings in front: the
  notification with the beginning of the text and **Copy**. After
  **Copy** it was gone, Settings was still in front, and Android's own
  note of the clipboard showed the text.
- A file sent the same way: its notification, and the file in
  `Download/File Syncer`.
- Not repeated for this version: a send from the emulator's app (that
  needs the owner's Mac app stopped; nothing in sending changed).

**Seen of the 1.4.0 Mac file:** the image verifies; the app inside says
1.4.0, build 5, is for both kinds of Mac, and its signature holds.
Nobody has started it.

**Seen of the 1.4.0 Windows installer:** run without its windows in
the owner's session on the laptop, over the published 1.3.0: the app
went, Windows' list of apps says 1.4.0, the three runtime files, the
Start menu entry and "Start at login" are there, the app started again
with its code, and its window says "Version 1.4.0" and "Ready to send
and receive."

**After publishing:** the six files came down through the README's
`latest` links, each the same as the one built; the app's own code
(`UpdateSource`, in a throwaway script) got "1.4.0, build 5" from
GitHub and took each of the three files. And an app with 1.3.0 in the
emulator updated itself from GitHub ("Updates from inside the app",
above).

**Where the owner's devices stand since then:** the laptop has the
published 1.4.0 (from the check above). The two phones have the test
version 1.3.9 and will offer 1.4.0 themselves; nobody has seen that
yet. The Mac has the published 1.3.0, which the owner put there from a
download on 2026-12-08, and will show its pop-up with **Download**.
The iPad still has 1.2.0.

**Seen while it was built, in the emulator (Android 15), with the test
version and texts sent from the terminal under the sample code:**

- Android's Settings in front, File Syncer behind: the banner says
  "Text from MacBook Pro", the beginning of the text, and **Copy**.
  After **Copy** the notification was gone, Settings was still the app
  in front, and a paste into its search field gave the text.
- A text of 2,009 characters on 32 lines: the opened notification
  showed its first lines and "…"; the paste gave all of it, to the last
  word.
- File Syncer swiped out of the recent apps (no screen, its process
  alive): the same, and the paste gave the text.
- A tap on the notification itself opened File Syncer at the box with
  the text; **Copy** in the box copied it (now by Android's own
  clipboard). After **Copy** on a notification, the app opened later
  had no box left and its status line named the text.
- Locked, with a PIN: the lock screen said "Text from MacBook Pro · Tap
  to open", also when opened, with **Copy**. **Copy** there took the
  notification away and showed nothing of the text; after unlocking,
  the paste gave it. Unlocked without copying: the notification now had
  the words. Locked again: "Tap to open" again.
- A file sent the same way still made its own notification.

**Not seen by anybody, or only by the owner's word:**

- **A real phone, by the builder.** The owner tried the button on
  their phones (a Xiaomi with Android 13 and a HONOR) and says it
  works; the builder has seen none of it. Not known from that: whether
  their lock screens show the notification as Android's does, and
  whether the unlocking is heard there. A HONOR
  freezes the app off screen (below): a text then does not arrive until
  the app is opened, and this button changes nothing about that.
- Android older than 15. On 12 and older Android shows no note of its
  own that something was copied: the notification going away is the
  only sign.
- The banner's own **Copy** tapped within its few seconds: the tap was
  always made in the opened shade or on the lock screen.
- Russian and Serbian on the notification (the words are the existing
  "Копировать" / "Kopiraj"; the layout is Android's).
- A text that arrives while a question ("Ask me first") is open, on a
  device: tests only.

**Known to be imperfect:**

- If Android kills the app's process while the notification is up, the
  notification stays as it was: **Copy** then only takes it away (the
  text is gone with the process, as its box is), and a notification
  that showed the words keeps them on a phone that is locked later.
- The picture `designs/redesign/screens/phone-10-notifications.png`
  shows the notification from before. The editable preview
  (`designs/redesign/phone.js`) is changed; exporting pictures needs
  `playwright`, which this Mac does not have.

## Asked of the owner, not answered yet

- **Whether the app's own texts should say "network" where they say
  "Wi-Fi"** now that a computer may be on a cable (asked 2026-12-07; the
  README was changed that day).

## Asked but not answered by the owner

- **Sending to another person's device.** Codes separate people strictly.
  A second list, "other people nearby", was offered. Not asked for so far.
- **Sending past a VPN.** The app could bind its connections to the Wi-Fi
  on Android so that a VPN does not hide the other devices. It needs native
  code and works only if the VPN allows it. Offered, not asked for.

## Never seen working by anyone

Each is covered by a unit test or was tried on the emulator in a similar
form, but nobody watched it on the real devices.

- A real file send between the real phone and the Mac **since codes were
  added** (only status requests were exchanged).
- **The apps without Sync** (removed on 2026-12-01). Only the test suites
  ran. Not seen on the emulator, a real phone or a real Mac: the phone's
  main screen without the Sync part, and an updated device refusing the
  Sync of a phone that was not updated. By the code that phone then says
  "X not found…", which is the wrong reason.
- The real phone **after a restart**: whether Xiaomi lets the app start by
  itself, or Autostart must be turned on.
- The real phone **left unplugged with the screen off for a long time**.
  The check was 45 seconds, on USB power.
- **Two real people with different codes** on one Wi-Fi.
- **Background receiving on the real phone** through the notifications:
  a question answered from the notification, a text opened from it.
- **A phone's hotspot** as the shared network. The README does not claim
  it works.
- On the Mac: a click on the notification, the menu bar items and Quit,
  the "ask" panel closing by itself when the sender gives up, a real start
  at login.
- On the real phone: **Decline**, and the VPN message.
- File names that are legal on a Mac but may not be on Android storage
  (`?`, `:`, `"`).
- A very large file (around 1 GB). The owner said the nine-item check
  "works good" without saying which items were tried.
- **A second real phone** (HONOR, Android 17) got the app on 2026-12-01,
  as a first install over wireless debugging. Seen: it installs, starts
  without a crash and shows its Settings screen. Not seen on it: finding
  the Mac, a send in either direction, receiving in the background,
  and whether the maker's battery rules stop the app. The app targets
  Android 16 (SDK 36); this phone runs SDK 37.

## Independent review

**The list and the popups (2026-12-03).** A reviewer who had not built
them read the branch `send-popup` and proved twelve points with tests of
their own. Fixed, each with a failing test first:

- *Could lose data:* two files of one send whose names differ only in
  capital letters, arriving at once, shared one half file; one arrived
  with the other's content and was reported as sent.
- A second tap on **Send** landed on **Stop sending**, which stood in
  the same place, and ended the send; an arrival's popup opening by
  itself put **Stop** under a tap meant for **Send**.
- **Send** took the popup away and slid a new one in.
- Of two sends that waited for one device only the first got its popup
  back; a send that wanted the popup could be forgotten behind another.
- Leaving the app on a phone that does not receive in the background
  dropped the popup of an arrival, also one that said files were lost.
- A file still on its way when its request ended kept a bar in a popup
  that was over.
- The tap on the status line opened nothing while a problem line stood
  there, and only the send's popup while a send was in front.
- With the system's text twice as large a row of a popup ran over.
- An upload that named its place twice left its request stuck until its
  sender ended it; a sender that lists its files without naming places
  got rows after the list.
- Two tests that proved less than their names said were made to prove
  it.

Not changed: when both popups are open the one that opened last lies on
top (the design had the arrival's always on top). Found sound by the
reviewer: stopping on either side with three files going, the counts
and sentences, no file twice, one file at a time toward an older
receiver, the list's copies being deleted, the arrival's timers, and
that every new text is in the three languages. The fixes were read by
nobody but their author; the reviewer did not see them.

**The waiting queue (2026-12-03).** A reviewer who had not built it read
the branch `waiting-queue` and proved three defects with tests of their
own; all three are fixed, each with a failing test first: a send that
failed while others waited ended without its line ever being on the
screen (now said in red under the waiting line; and the time to wait
became the device's, so that two sends to one device cannot end at
different moments); **Cancel** pressed in the last instant of "Looking
for X…" was ignored and the send went on to wait; a text that had waited
and failed was lost when another text had been in the **Send text** box
and was sent meanwhile. The reviewer found the order of sends, "no file
twice", the keep-awake, the futures and the timers sound under every
interleaving they tried. Left as it is from their list: "2 sends" as a
counted noun (the owner saw it in the sketch), and Serbian mixing
"uređaj „X“" with the bare name across older lines.

**Progress and Cancel were read by a fresh reviewer on 2026-12-02,** who
ran the real sending and receiving code against each other on the Mac.
Six defects were found and are fixed, each with a test: a film pushed for
nothing after Cancel on the receiver between two files; the status stuck
on "Receiving file…" when Cancel landed just as a file was through;
Cancel taking five seconds and ending as "wasn't found" while the device
had not answered yet; a speed near zero and hundreds of hours left after
a pause; a network connection left open; a bar that could not reach its
end after a failed file. The one suspicion left, about Windows, was
cleared on the laptop (see "The Windows app"). Found clean: half files, memory when the disk is slower
than the network, errors nobody catches, old builds on the other side.

**The iPhone and iPad work was read by a fresh reviewer on 2026-12-02,**
from the code, Apple's headers and Flutter's engine source; nothing was
run. No crash, no call left unanswered and no way to lose a user's file
was found. Four weaknesses of the photo path were found and are fixed:
picked items iOS could not hand over were left out in silence (now a
sheet says so); "Getting the files ready…" had no way out and did not
keep the device awake (now it has Cancel and does); the half-second wait
after a picker was pulled down could answer the next pick (now each pick
is counted); a document that is really a folder could be picked (now only
files can). Two things it pointed out are not changed and are listed
under "The iPhone and iPad app": the question under a picker, and a
picker that covers the whole screen.

**No independent review yet** for two features built after the last
whole-branch review and checked only by their author: **receiving in the
background** and **the six-digit code** (the code is gone in 2.0). Nor for the Windows work. A
fresh review is worth doing before they are relied on.

## Known imperfections

Small things found and left, newest first.

### The link "Update to the latest" in a computer's window: fixed in the code, not published

In the published versions 1.3.0 to 1.5.0 the link begins in the middle
of its row and leaves room at its right, on a Mac and on Windows; the
owner saw it on 2026-12-10 (`docs/lessons.md`, "The wide test font also
hides a control that stops short of its row's edge"). **Fixed that day
on the branch `update-link-right`,** not merged, not published and on
no device. **Seen:** the window painted on the Mac with a real font
(`docs/lessons.md`, "Look at a screen without a device"): in English
and in Russian the link ends at the row's edge, on one line, also with
"Can't check right now" under the version; for Serbian only the
numbers were read (the same edge, one line). **Not seen:** a real Mac
window and a real Windows window with the fix.

### The phone in the background

- **A HONOR phone does not receive while the app is off screen.** The
  system freezes the app within seconds (see `docs/lessons.md`), while the
  permanent notification still says that the phone is ready. Not confirmed:
  that the phone's "App launch" switch cures it, and what happens when the
  app is swiped out of the recent apps. The app neither notices the freeze
  nor tells the user which switch to turn. Seen again on 2026-12-07,
  with 1.2.0: screen on, File Syncer not in front, its process alive;
  the phone took a connection within a tenth of a second and then gave
  no answer for six seconds. Neither way of finding reaches such a
  phone, and a send to it waits until the app is opened there.
  Measured the same day at the owner's word ("try honor now"): opened
  from the Mac, the app answered; sent to the background with Home, it
  still answered after 4 seconds and was frozen after 8, and stayed so
  for the 90 seconds watched. Whether the owner had turned the phone's
  "App launch" switch by then is not known; asked.
  Seen again on 2026-12-22 (MagicOS, Android 17, build of that day): the
  service in the foreground, the port open, Android's own network policy
  not blocking the app (`effective=NONE`), the phone answering ping, and
  yet no connection to the app at all while the screen was off; woken to
  the lock screen, it answered at once. The same with and without the
  multicast lock (wireless debugging held one of its own).
  Reported by the owner on 2026-12-23 (test version 2.7.9): the Mac
  does not see the HONOR, and screenshots of an auto-sync folder do not
  come by themselves. Seen that evening: the phone had ended the app at
  08:30 (`iAwareR[LowMem](fg-service)`, as on 2026-12-21 and
  2026-12-22) and nothing started it again for fourteen hours; three
  screenshots taken at 22:16 to 22:17 went only when the owner opened
  the app at 22:18; with Settings in front a minute later the app was
  frozen again (`cgroup.freeze` 1, thirteen connections waiting at the
  open port, none answered, from the Mac or through `adb forward`). The
  Mac's own part held: the batch was saved, written into Activity, and
  Finder showed the folder in the same second (the system's log). So
  both reports are this entry. **The phone's switch cures the freeze**
  (measured the same evening, after the owner set Settings → Apps → App
  launch → File Syncer to manage manually, all three switches on): with
  the screen off and locked the app was not frozen (`cgroup.freeze` 0),
  answered over the Wi-Fi four times in half a minute, and the phone's
  power manager no longer lists it (`dumpsys pgservice`,
  `ProxyJobList`). **Not seen yet:** a night without the phone ending
  the app for memory, the app starting by itself after a restart of the
  phone, and a screenshot that comes to the Mac with the phone locked.
  The app and the README still do not tell a HONOR's owner of the
  switch.
- **The owner's Xiaomi phone is not found while its screen is locked**
  (owner's report, 2026-12-01). Not measured. Either Xiaomi stops the app
  like HONOR does, or it is the missing multicast lock below. The receiver
  check in `docs/lessons.md` tells the two apart: `404` with the screen
  locked means that only the search fails. **Measured on 2026-12-07,
  with 1.2.0:** with its screen off the phone answered within 14 ms and
  was found by asking. So Xiaomi does not stop the app, and what failed
  was the announcement. Whether the owner now sees the phone in a list
  while it is locked was not looked at.
- A question's notification shows one line until it is expanded; a long
  device name cuts the sentence.
- A question that is already on screen when the user leaves the app gets
  no notification. Only questions that arrive while away do.
- No multicast lock: a sleeping phone may not answer a search (see
  `docs/decisions.md`, "battery first").

### Sending and receiving

- **The phone's old Sync lists are left on the phone.** A phone that used
  Sync keeps its `sent-<device id>.txt` files (from the first versions
  possibly `sent.txt`) in the app's private storage. Nothing reads them and
  nothing deletes them; they go when the app is uninstalled.
- The sentence "Nothing to send" cannot be reached from the screens any
  more: picking no file sends nothing and says nothing. The string and the
  branch in `send_runner.dart` are still there.
- "Send to" can be changed while a send runs; the files keep going to the
  earlier device while the button shows the new one.
- A file's free name is chosen when its upload starts. A file appearing
  under that name during a long upload would be replaced.
- `settings.json` was written in place up to 1.5; since 2.0 it is written
  whole to a temporary file and renamed over the old one, one save at a
  time. On Windows see "Windows and 2.0" below.
- The device id travels only as the announcement's instance name. If the
  network renames it on a conflict ("<id> (2)"), the device is ignored.
  Hardening: put the id into a TXT attribute too.
- A picked file is dropped if Android ends the app while the picker is
  open. Copies of picked documents and their empty folders stay until the
  next start.
- A document provider's reported file path is trusted. Hardening: accept it
  only from the system's own media and downloads providers.
- Back on the phone closes a received-text window like "Close".
- With nothing chosen, the search for a lone device runs at app start only,
  not when the Mac window is opened again.
- `SendController` swallows unexpected errors without logging them.
- On the phone, a request that arrives before file access was allowed
  leaves "Can't save to this folder" until the next request.
- The phone may not retry announcing after "Check that Wi-Fi is on" until
  the app is left and reopened. Unconfirmed.
- The `POST /offer` body is read whole before its size is checked. Only a
  device with the circle's bearer can use that.
- "Saved" is answered without forcing the file to disk first. A crash of
  the whole computer right after a transfer could lose files the sender
  was told are saved.
- Nothing ties sending to the home network. On another network the last
  address is tried; a stranger there cannot pass TLS without the key, so
  nothing is sent, but the attempt is made.
- No log rotation on the Mac.
- A file name longer than about 230 bytes cannot be saved, because the
  temporary name adds a suffix.

### Connections over TLS (2.0, not published)

- **The TLS sockets are this project's own** (`protocol/lib/tls_socket.dart`,
  adapted from Dart's, 2026-12-11). Seen only on the Mac: the three test
  suites, and 512 MB each way over loopback at the speed of Dart's own.
  Not seen on Android, an iPhone or iPad, Windows, or between two real
  devices over Wi-Fi.
- **A stranger on the same network can fill a device's 64 connections**
  by connecting again and again; while it does, the user's own devices
  are turned away too, and say "not found". The log then shows a line
  "turned away: N at the cap, …" a minute later. Each stage of a
  connection has its time: at most 10 s before TLS is up; after it, 10 s
  for an answer the stranger does not read and 5 s more before the
  socket is closed, or 20 to 40 s for a connection that asks nothing.
  These times do not bound how long a stranger keeps a place: one that
  sends a request within every 20 s, or reads its answers slowly, keeps
  it for good, and 64 such connections keep the user's own devices out
  for as long as they run. What is bounded is how many places, and so
  how many sockets, a receiver holds: on the Mac, five waves
  of 64 strangers who asked "who is there?" and never read left a
  receiver at 75 descriptors at most (11 of its own), where the first
  build of the cap reached 331. A later hardening, not built (ruled on
  2026-12-11): a cap per address (it stops only a script from one
  address, and IPv6 gives a stranger addresses at will), and closing the
  oldest connection that has made no request with the bearer when the
  places are full (it would raise the rate an attacker needs about
  two-hundred-fold, but needs each request tied to its socket on every
  request's way).
- **A connection ended on a stranger who keeps it open is reset since
  2026-12-11, seen on the Mac only.** Until then the closed socket of a
  connection ended at the end of its 5 s kept its unsent answers in the
  kernel for as long as the stranger held its end without reading: it
  waits in FIN_WAIT_1, and this Mac sets such a wait no limit. The cap
  did not bound that, as was first thought: it counts the receiver's
  open sockets, and these were closed. Measured on the Mac, with the
  answers given 1 s and the linger 1 s, against a stranger who opened 8
  waves of 64 connections, never read and kept every end: 512 closed
  sockets in FIN_WAIT_1 holding 75.2 MB, 147 KB each, while the receiver
  itself was back at 0 connections after each wave; at the shipped times
  that is about 0.6 MB a second, for as long as the stranger likes. Now
  the end of the 5 s resets the connection (`SO_LINGER` on, 0 s, just
  before the close), and the kernel throws away what it could not send:
  the same waves left 0 sockets in FIN_WAIT_1, at every second of the
  run. A connection that ends by itself, a 408 that the other device
  reads included, still closes gracefully. Not seen on Android, an
  iPhone or iPad, or Windows, whose values of the option are the least
  sure (`docs/lessons.md`; Task 11 of the plan).
- **A handshake given up is reset as well since 2026-12-11; a handshake
  that fails is not. Seen on the Mac only.** The receiver gives a
  handshake up at its deadline (10 s) and when it closes; the app gives
  one up at its 3 s to connect. What such a socket has sent is at most
  the receiver's answer to a client hello, 576 bytes. On this Mac no
  ordinary stranger can keep even that unsent: one whose receive buffer
  was set to 256 bytes before it connected still took all 576, and the
  closed sockets waited in FIN_WAIT_2, with nothing unsent, until the
  system dropped them about 60 s later; only a stranger with a network
  stack of its own, which keeps its window shut, could make FIN_WAIT_1 of
  it (not tried). Now 50 such handshakes, given up at a deadline of 1 s,
  leave no socket at all. A handshake that fails at once (a stranger who
  follows its client hello with a broken record) is closed by Dart's TLS
  itself, plainly, before this code hears of it: its socket still waits
  in FIN_WAIT_2, up to the same 60 s. Not seen on Android, an iPhone or
  iPad, or Windows.
- **An announced device is listed only once it has answered over TLS**
  (2026-12-12). Its check has two seconds in all. (Up to 2.5.0 it had
  half a second to connect and finish TLS, which a device that had just
  started the app often missed: seen on the Android emulator on
  2026-12-19, and gone with the two seconds.) Whether a phone that
  sleeps, or a Wi-Fi in power saving, answers within that is not seen
  on a real device; one that does not is missing from that search's
  list, and is asked again by the next one. At most 16 checks are under
  way at a
  time, in all searches together; the direct search asks besides, 64
  addresses at a time on Apple's systems, 128 on Android and 256 on
  Windows. A stranger who announces hundreds of devices with this
  circle's tag, at addresses that keep TLS waiting, still slows the
  list: a stranger cannot pass TLS, so its check holds its place for
  two seconds at most, and 200 such strangers hold the places for about
  25 s (200 / 16 × 2 s); the asking of every address does not wait for
  those places.
  The devices the user has
  chosen, and the device a send looks for, go first and wait for one
  place at most; a device not chosen yet may appear only that much
  later. The name in the list is the one the device gives in its answer;
  a device announced under another name than the one it gave, as after
  a rename, is asked again, and keeps its name and its proof while it
  does not answer; a name that the announcement had to cut counts as its
  own. A proof is dropped when a send cannot reach the device at that
  address, and when someone else answers there. All of this is seen only in the tests on the Mac.
- **A Stop on the receiving device between two writes of the sender
  shows as stopped there since 2026-12-12, seen only in the tests on the
  Mac.** Dart's TLS socket, written to after the other side reset the
  connection, threw a `StateError`, which the sender took for an error
  of its own: "Something went wrong" in about one run in thirteen of the
  end-to-end test "Cancel on the receiving device in the middle…" (5 of
  64). The project's TLS socket now passes it on as the
  `SocketException` Dart meant (`docs/lessons.md`), and 60 runs after the
  fix showed the stop every time. Not seen between two real devices,
  where the reset comes over Wi-Fi.
- **A Stop while a connection is still being made waits for it.** A
  send stopped while its device has taken the connection but not
  finished the TLS handshake ends at the connect limit (3 s), with
  nothing sent and nothing left open: the client is shared by every send,
  and closing it would stop the others too. A new key does close it at
  once (2026-12-11).
- **The linger of a closed connection (5 s) is seen only on the Mac,**
  over loopback, in the tests and the measured waves. How Android, iOS
  and Windows (whose sockets run over IOCP) close the plain socket under
  a TLS one that is still handing over its last bytes is not seen.
- **What a connection closed on a stranger who stops reading kept is
  freed since 2026-12-11, seen on the Mac only.** Until then Dart never
  ended the TLS socket of such a connection, and kept its TLS state for
  good (`docs/lessons.md`). Measured on the Mac, with the receiver's
  answers given 1 s and its linger 1 s, over 3,840 such closes in 60
  waves of 64: its physical footprint went from 103 MB to 489 MB, and to
  515 MB in a second run, and stayed there; 301 MB of it was native
  memory, in 119,133 allocations. Now, through the same waves, it rises
  briefly and returns, with no growth over thousands of closes: its
  peaks, each for a moment, were 144 to 151 MB in the builder's four
  runs (the last with the reset above) and about 212 to 220 MB in the
  second reader's. In those four runs it ended 10 to 36 MB above its
  start, where strangers who read every answer leave 9 MB. The native
  memory left is the same as theirs (29 MB); the rest is Dart's own
  heap, which Dart keeps. Not seen on Android, an iPhone or iPad, or
  Windows (Task 11 of the plan).

- **Which certificate the TLS callback gets on Android, Windows and
  iOS is not seen.** On the Mac `onBadCertificate` gets the leaf. The
  client checks the leaf once more after the handshake
  (`SecureSocket.peerCertificate`, before any byte of the request), so
  either way only the circle's certificate is taken; Task 11 of the plan
  looks on the devices.
- **The handshake's limit, as built:** a receiver gives a TLS handshake
  10 s and then closes it; the app gives a connection 3 s (a send) or
  half a second (the direct search and the check of an announced device:
  TCP, TLS and the certificate's check together). Whether a phone in
  power saving answers within half a second is not measured (Task 11);
  one that does not is missing from that search and asked again by the
  next.
- **A graceful close is not bounded by the 64 places.** dart:io hands
  everything left to send to the system, closes plainly and lets the
  linger go; a stranger who never reads keeps those bytes in a closed
  socket (FIN_WAIT_1) for as long as it holds its end. Measured on the
  Mac: 20 pipelined connections left 1.78 MB held, about 1.7 MB a
  second, until the stranger lets go. Every version so far has it (plain
  HTTP had it too); it is not a step back of 2.0. The possible fix,
  recorded for later: keep the plain socket and its place until the
  other side ends its half or the linger runs out, then reset.
- **No cap per address and no eviction** of the oldest connection
  without a bearer: later hardening (above, ruled on 2026-12-11).

### Adding a device (2.0, not published)

- **Typed digits that have expired are forgotten at the next typing,
  not at their expiry.** A new device that is never typed into again
  keeps the digits typed in the five minutes before its last typing,
  and how often each was tried, for as long as the app runs: in memory
  only, never on disk. Forgetting them exactly when they expire would
  need a timer.
- **Cancel while the new device's proof is on its way:** the adding
  device may hand its key over and say "Added: …", although the new
  device did not keep the key and stays as it was.
- **Cancel after a handshake started but before the proof went out**
  costs one of the three tries on the adding device: its handshake runs
  out after 20 s and counts as wrong.
- **A second joining while one runs** says "Couldn't add this device.
  Try again.", which is true but not the reason. The screens do not let
  it happen: one page or box at a time, and its button is off while it
  looks.
- **A key that cannot be saved** (seen only in the tests, with a folder
  that cannot be written to): the new device goes back to the key in
  its file, as after a restart, and says "Couldn't add this device. Try
  again."; a new try saves the key again. The adding device has handed
  its key over by then and says "Added: …", and its digits no longer
  work: Add another device has to be opened there again. **This is my first
  device** and **Start over** say nothing when saving fails, as the
  other settings do not.
- **The words "not found" no longer name a code** (since 2026-12-12):
  "Check that both devices use the same Wi-Fi, and open File Syncer
  on …"; the help under an empty search says where a device is added.
  The README speaks of the key since 2026-12-12.
- **The joining candidates are not de-duplicated on id plus
  certificate.** A host with two addresses is two candidates, so wrong
  digits count twice there and **Add another device** closes after two wrong
  typings (`docs/decisions.md`). A later fix: take one address per id
  once it has shown the circle's certificate.
- **SPAKE2 is not constant-time** (pointycastle and `BigInt`, against
  RFC 9382 §7). Kept on purpose (`docs/decisions.md`); the leak is
  negligible.
- **The five minutes use the wall clock.** A clock set back while **Add
  a device** is open keeps its digits working longer; one set forward
  closes it early.
- **Android:** a receiver in the background that has nothing to do
  holds no lock, so a dark phone may sleep. Whether a dark phone with
  **Add another device** open answers a join's first request at once was seen
  once on the emulator (a guest joined with the screen dark), not on a
  real phone.
- **The phone's card for an empty search does not scroll.** A first
  wording of that help, two lines longer in Russian, ran 14 pixels over
  at 390 × 844 while a transfer card stood under it (a test caught it);
  the help was cut back to the length of the old one. Longer words there
  need the card to scroll, as the computer's does.

### Windows and 2.0 (not compiled on Windows yet)

All of these are read from the code, to be seen on the laptop in Task 11:

- **A save while Defender or the indexer holds `settings.json`** fails
  with a sharing violation and is not tried again; the temporary file,
  with the key in it, stays until the next save.
- **A temporary file waiting to be deleted** blocks the next one's
  `create(exclusive: true)`.
- **"Port 8765 is in use" after Start over:** the receiver binds the
  port again within one run, and with `SO_EXCLUSIVEADDRUSE` and a
  connection in `TIME_WAIT` Windows may refuse it for a moment; the
  retry every 5 s recovers.
- **The TLS sockets' forced close has no effect on Windows** (seen on
  2026-12-19 on the build laptop, Windows 10, by `tls_socket_test.dart`):
  the other side sees a plain end, where a Mac resets the connection. So
  what Windows could not send to somebody who does not read stays with the
  system for as long as it likes. Nothing else depends on it: in the same
  tests the places and the limit for endless headers are right there, and
  300 visitors that reset their connection right after the handshake cost
  no place. (Those tests that count files in `/dev/fd`, or make a reset
  themselves, fail there: they are judged on the Mac.)

### Large files

Progress, Cancel and keeping the Mac awake were built on 2026-12-02 (see
"Progress and Cancel" and "The Windows app" above for what was seen).
What is still so, read from the code:

- A broken or cancelled transfer leaves no half file (it arrives as
  `name.screensync.part` and is deleted), keeps the files already
  complete, and **cannot be resumed**: the file starts from zero.
  Resuming would change what travels between devices.
- **The receiver does not check free space first;** a full disk shows as
  a failed file, after everything before it was written.
- A phone file with no path of its own (a cloud document) is copied whole
  before it is sent. During that copy nothing is shown and nothing can be
  cancelled: the send has not started yet.
- **Cancel asks nothing.** A slip of the finger near the end of a film
  costs the whole film.
- **What is sent is not compared at both ends.** The receiver counts
  the bytes and keeps nothing that came short; it does not check that the
  content is the same. On 2026-12-02 the owner's film would not open on
  the phone and they asked how to be sure of a transfer. That film was
  broken on the Mac before it was sent (`docs/lessons.md`, "The file
  arrived but will not open"), so a check of the transfer would not have
  caught it. Offered to the owner and not built: a fingerprint of each
  file worked out on both devices and compared, with "verified" in the
  status. It can be added so that old and new versions still work
  together (the receiver would name its fingerprint in its answer, which
  an old sender does not read). Not seen: the phone's copy of that film
  compared with the Mac's; the phone's wireless debugging was off.
- **The app does not notice a file that is not finished** on the sending
  device (a download still running). It sends what is there.
- **Speed is the Wi-Fi's.** The owner sent 8.6 GB from the Mac to a phone
  at 42 MB/s and asked why so slow. The app's own sending and receiving
  code moves about 800 MB/s on the Mac with no Wi-Fi in between
  (2026-12-02, 3 GB, twice). The Mac's link was 720 Mbit/s, and a file
  between two Wi-Fi devices crosses the air twice (`docs/lessons.md`,
  "Speed"). Nothing in the app was changed. Not tried: several
  connections at once, or a direct Wi-Fi link between two devices.
- **While a problem is shown in the status** (port taken, folder not
  writable, device not findable), a transfer that runs shows neither its
  bar nor Cancel.
- When the sending device cancels, the receiving device says nothing
  about it: it shows what arrived whole, or nothing.
- **While a transfer stands still the numbers stand still too:** the
  last speed and time left stay on the screen until bytes move again or
  the 10-second limit ends the transfer. Nothing redraws them.
- On the receiving device the total still includes a file that failed,
  so its bar can end short of full. (The sending device's does not.)
- An upload refused for another reason than "no request" (a name that
  starts with a dot, a file that grew after it was picked) is still read
  to its end before the sender hears "no".
- On the phone the numbers are only in the app. The notification of
  background receiving does not show them.
- **A Windows PC is not kept awake** during a transfer; the Mac and the
  phone are. It needs a few lines in the runner (C++).
- The Mac is kept from sleeping, but macOS may still slow an app whose
  window is closed ("App Nap"). Whether that slows a long transfer was
  never measured.
- The speed over Wi-Fi was measured once: about 53 MB a second each way
  between the Mac and the Windows laptop (2026-12-02; 3 GB took about a
  minute). Not measured with a phone. The app's own code moves about
  230 MB a second between its two halves on one Mac, so the Wi-Fi and
  the slower disk set the speed (version 1, plain HTTP). No compression
  is added. Since 2.0 everything goes over TLS: measured on the HONOR on
  2026-12-11 at about the Wi-Fi's speed (`docs/decisions.md`,
  "Security"); not measured with 2.0 itself between two devices.

### The Mac app

- **The start-up code was reorganised on 2026-12-02** for Windows
  (`desktop_main.dart`: a Mac part, a Windows part, a shared tail). The
  Mac part does what it did, line for line, and the tests pass, but no Mac
  build made after it has been started. The installed Mac app is older.
  Look at it at the next `tool/install_mac.sh`.

Recorded on 2026-11-29 and not looked at again since; some may be gone.

- Opening the app by clicking an old notification while it is not running
  also shows the window.
- A Dock icon may flash at a login start.
- The log grows while announcing is denied: a retry is logged every 5 s.
- `tool/install_mac.sh` goes on to replace the app even if the old copy
  has not ended after 5 seconds.
- "Last received" is not kept across restarts. Two folder choosers can be
  open at once.
- If the receiver vanishes while the sender waits for an answer, the
  sender waits the full 60 seconds. A Save clicked in the last second of
  the wait is lost.

### Tests

- Timing margins of 3 to 5 times in `receiver_timeouts_test.dart` and the
  send tests may fail on a very busy computer. Seen once on 2026-12-03:
  "a text can be stopped too…" in `send_controller_test.dart` failed in
  one full run while another program was hammering the receiver, and
  passed alone and in every run since.
  Seen again on 2026-12-07 with two other tests of that file, "a text
  has no popup" and "a second send while one runs goes after it" (both
  look at the send after one turn of the event queue): each failed in
  one full run, the second while a search of the whole network was
  running on the Mac, and passed alone and in every full run after
  (seven in all that day).
  Seen on 2026-12-12 in `receiver_connections_test.dart`: "one that its
  stranger resets before the receiver takes it…" failed once in a full
  run of the receiver's tests (what it waits for did not happen within
  2 s), and passed five times alone and in the full runs after.
  Seen again on 2026-12-12: "a text has no popup" (the send not yet
  running after one turn of the event queue) failed in one full run of
  the app's tests while the protocol's and the receiver's tests ran
  beside it, and passed alone and in the full run after.
  Also on 2026-12-12, with the Mac heavily loaded (a load average of
  about 19 over 15 minutes): the receiver's tests failed in two full
  runs in a row. In the second it was "one that its stranger resets
  before the receiver takes it…" again (`condition not met within
  0:00:02`, `receiver_connections_test.dart:243`); which test failed in
  the first is not known, as only its last line was kept, and it was
  likely the same one. That file alone, and the next full run, passed.
  These tests fail more often on a loaded computer: rerun the file
  alone before looking for a cause. The receiver's tests count this
  process's open files, as the protocol's did when another test file
  beside them made one fail in every full run (`docs/lessons.md`, "A
  test that counts the process's open files…"). Since 2026-12-12 the
  receiver's tests also run one file at a time
  (`receiver/dart_test.yaml`): in 20 full runs each way, taken in turns
  on the Mac while other test runs came and went beside them, "one that
  its stranger resets…" failed in 6 of 20 with the files side by side
  (27 to 29 s each) and in none of 20 one at a time (39 to 41 s); no
  other test failed in either. It is gone as far as 20 runs show, not
  proven gone.
- Seen on 2026-12-12 in the native fixes: the controller's test "the
  menu's Show folder reaches the controller" failed once under parallel
  load (`showFolder` awaits a real `Directory.create`, and the test
  waits only one turn of the event queue); it passed alone and after.
- Swift and Kotlin have no automated tests.

## Leftovers on the owner's Mac

From an early experiment, to delete by hand: the app "SS Spike" in
Applications, and its test file and log. The owner was told which.

## Backups and the key

Android `allowBackup="false"` with data-extraction rules, and the iOS
exclusion of the Application Support folder from backup, were built and (iOS)
looked at in the simulator, but not seen on a real device: no backup or
restore was tried.

## What the audit of 2026-12-24 changed: seen only in tests and pictures

The nine findings of the audit were built that day (`docs/decisions.md`,
"The audit before the stores, and what it changed"). Every change in
Dart has tests. Seen on the Xiaomi that evening, with the build
installed over the app: on a dark screen a switch that is off and one
that is on; a tap just above a tab of the settings; and Android's Back
on the review (from **Edit files** back to the review, from the review
back to Home). Not seen, or left:

- **No swipe was made.** That Review, the transfers' page, Share by
  link, a received text and the page of an update can be swiped back
  from on an iPhone or iPad is shown by tests that ask the route
  (`popGestureEnabled`) and send the system's Back. Nobody dragged a
  page from the edge of a screen, and nobody held Android's Back
  gesture to see the page behind.
- **The page that is held while it goes** (`Leaving`, Flutter's
  `SnapshotWidget`) was not looked at on a screen: whether the page
  slides out with what it showed, on Android and on iOS, and what a
  page with a film in it does (it is drawn as it is then, by design).
- **Android's Back on the question about incoming files, and on
  "Preparing files".** Tests only. Whether declining by Back feels
  right, or is pressed by accident, the owner has not said.
- **The Mac's menus were read, not used.** On the owner's Mac
  (2026-12-25, in English) the running app's menu bar has what was
  meant: **Close Window** in Window, **File Syncer Help** alone in
  Help, no dead items in Edit (macOS adds its own Writing Tools,
  AutoFill, Dictation and Emoji there). ⌘W and ⌘? were never pressed,
  the Russian and Serbian words were never seen in the menu bar, and
  nobody checked that Undo, Redo and Delete of the Edit menu do
  something in a text field. **Enter Full Screen** stays in macOS's
  own language.
- **The switch on a dark screen** was not seen on a computer or an
  iPhone, only painted.
- **A computer's fields** for the six digits and the name keep the
  thin line of the design (1.25 : 1 against the field): both have the
  keyboard, and the accent's rim, whenever their page is open.
- **The larger tap areas** (the filter's choices, the tabs Sending and
  Receiving, the sign that opens a file, the buttons that sort) were
  never under a finger; the settings' tabs took one tap from a script.
- **Tab to a saved file's row and to a record's picture** in a real
  window, and what VoiceOver, Narrator and TalkBack say there.
- **Nothing in Windows or on an iPhone or iPad was run.**
