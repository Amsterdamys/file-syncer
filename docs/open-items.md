# Open items

What is not built, not verified, or known to be imperfect, as of
2026-12-02. Remove an entry when it is done or checked; add one when you
leave something behind.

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
  built apps; they differ in the small sign before "Send to".
  `designs/screenshots/` still shows the interface before the redesign.
- On a computer the code is set in the font "Menlo". Windows has none of
  that name and will fall back to its own fixed-width font.
- A long device name in the Mac's name field is cut at the field's edge
  until it is clicked, as in any text field; the design shows only short
  names there.
- Each group of the Mac's settings is 1 pt taller per dividing line than
  in the design, and its heading 1 pt taller.

## Progress and Cancel: installed, no transfer seen on the real devices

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
- Any of it on a real phone, and over real Wi-Fi: whether the speed and
  the time left are believable there. (The 245 MB/s above is one
  computer talking to itself.)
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
- The design's pictures of the phone's settings do not show the row.

## The Windows app: written, never compiled, never run

**Where it stands (2026-12-02).** The owner chose a first version that is
"window only" (no tray icon, no Windows notifications, everything inside
the window), with a Quit button and no second copy. Design:
`docs/superpowers/specs/2026-12-01-windows-app-design.md`. Task list:
`docs/superpowers/plans/2026-12-02-windows-app.md`.

Everything was written on the Mac while the Windows laptop was switched
off:

- **The Dart side is done and tested on the Mac** (tasks 1 to 6 of the
  plan): the words, the places on disk, the shell, the boxes inside the
  window, start at login, names Windows can store, the Quit row.
- **The C++ in `app/windows/runner/` and `tool/install_windows.ps1` have
  never been compiled or run** (tasks 7 and 8). Expect compile errors.
- **Nothing has run on Windows** (task 9). Not one screen of it has been
  seen there; the pictures looked at were drawn by a test on the Mac.

To pick it up, with the laptop on (how to reach it: `docs/lessons.md`, "A
Windows build computer"):

1. Carry the branch over. It is not on GitHub: a git bundle over SSH, as
   on 2026-12-01. The clone there holds leftovers of the first experiment
   that now collide with what is in git: untracked `app/windows/` and
   `app/test/widget_test.dart`, and changed `app/analysis_options.yaml`
   and `app/pubspec.lock`. Move `app/windows` aside, delete
   `widget_test.dart`, and put the two changed files back before checking
   out.
2. `flutter build windows --release`, and correct the C++ until it builds.
3. **First, before anything else is judged: finding.** Does the Mac see
   the laptop's announcement (`dns-sd -B _screensync._tcp`), and does the
   laptop list the Mac? Announcing and browsing go through the `bonsoir`
   package's Windows side, which nobody here has seen work. If it does
   not, stop and tell the owner what the alternatives cost.
4. Then, with the owner at the laptop, in one sitting: the firewall
   question at the first start, the code, the file and folder dialogs, a
   send each way, a question, a received text, close and Quit, a second
   start, start at login.

A program started over SSH has no screen, so the app cannot simply be
started from the Mac; a scheduled task in the signed-in session is the
likely way, and it needs the owner signed in. Start only the installed
copy, so that Windows asks its firewall question about one program path.

Not seen by anyone, to look at on the laptop:

- The window: its title, size, smallest size, icon, the dark title bar.
- Close, Alt+F4 and the taskbar's "Close window" minimising; **Quit**;
  a second start raising the first window; `--quit`; `--minimized`,
  and whether an app that starts minimised draws its first picture.
- A question or a text arriving while the window is minimised or behind
  another program: restored, raised, or the taskbar button flashing.
- Announcing and browsing; whether an announcement stays behind when the
  program is ended by force; whether a network Windows calls "Public"
  hides the laptop.
- The file and folder dialogs; Explorer opening with a file selected, also
  with spaces or a comma in its name.
- The value `reg` writes for start at login, with its quotes.
- The type: Segoe UI for words, Consolas for the code.
- The install script, from the build to the Start menu entry.
- **A transfer cancelled or broken in the middle on Windows: is the
  `name.screensync.part` gone?** The half file is deleted while its
  closing may still be under way, and Windows refuses to delete an open
  file (a reviewer's suspicion from the code, 2026-12-02). If it stays:
  delete again after a moment. It would be removed at the next start
  anyway.
- The laptop's Flutter (3.50.1) is newer than the Mac's (3.47.6): it
  changes `app/pubspec.lock` there and marks
  `package:flutter/material.dart` as deprecated in favour of a package
  `material_ui` (13 analyzer notes there, none on the Mac).

Not in this version, by the owner's choice: a tray icon, running with no
window, Windows notifications. Also not: an installer file, the VPN
notice, selecting every received file in Explorer.

`README.md` says nothing about Windows yet, on purpose: it is written for
people who use the app, and nobody can use this until it has run.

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

**Progress and Cancel were read by a fresh reviewer on 2026-12-02,** who
ran the real sending and receiving code against each other on the Mac.
Six defects were found and are fixed, each with a test: a film pushed for
nothing after Cancel on the receiver between two files; the status stuck
on "Receiving file…" when Cancel landed just as a file was through;
Cancel taking five seconds and ending as "wasn't found" while the device
had not answered yet; a speed near zero and hundreds of hours left after
a pause; a network connection left open; a bar that could not reach its
end after a failed file. One suspicion is left, for Windows (see "The
Windows app"). Found clean: half files, memory when the disk is slower
than the network, errors nobody catches, old builds on the other side.

**No independent review yet** for two features built after the last
whole-branch review and checked only by their author: **receiving in the
background** and **the six-digit code**. Nor for the Windows work. A
fresh review is worth doing before they are relied on.

## Known imperfections

Small things found and left, newest first.

### The phone in the background

- **A HONOR phone does not receive while the app is off screen.** The
  system freezes the app within seconds (see `docs/lessons.md`), while the
  permanent notification still says that the phone is ready. Not confirmed:
  that the phone's "App launch" switch cures it, and what happens when the
  app is swiped out of the recent apps. The app neither notices the freeze
  nor tells the user which switch to turn.
- **The owner's Xiaomi phone is not found while its screen is locked**
  (owner's report, 2026-12-01). Not measured. Either Xiaomi stops the app
  like HONOR does, or it is the missing multicast lock below. The receiver
  check in `docs/lessons.md` tells the two apart: `404` with the screen
  locked means that only the search fails.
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
- The pictures in the README and in `designs/screenshots/` still show the
  phone's Sync button.
- The sentence "Nothing to send" cannot be reached from the screens any
  more: picking no file sends nothing and says nothing. The string and the
  branch in `send_runner.dart` are still there.
- "Send to" can be changed while a send runs; the files keep going to the
  earlier device while the button shows the new one.
- A file's free name is chosen when its upload starts. A file appearing
  under that name during a long upload would be replaced.
- `settings.json` is written in place. A torn write would give the device
  a new id.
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
  device with the right token and code can use that.
- "Saved" is answered without forcing the file to disk first. A crash of
  the whole computer right after a transfer could lose files the sender
  was told are saved.
- Nothing ties sending to the home network. On another network the last
  address is tried; a stranger there cannot answer correctly without the
  token and code, so nothing is sent, but the attempt is made.
- No log rotation on the Mac.
- A file name longer than about 230 bytes cannot be saved, because the
  temporary name adds a suffix.

### Large files

Progress, Cancel and keeping the Mac awake were built on 2026-12-02 (see
"Progress and Cancel: built, seen only in tests" above). What is still
so, read from the code; none of it has been tried with a large file on
real devices:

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
- The speed over Wi-Fi was never measured. The app's own code moves
  about 230 MB a second between its two halves on one Mac (2 GB,
  2026-12-02), so the Wi-Fi and the slower disk set the speed. No
  encryption or compression is added.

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
  send tests may fail on a very busy computer.
- Swift and Kotlin have no automated tests.

## Leftovers on the owner's Mac

From an early experiment, to delete by hand: the app "SS Spike" in
Applications, and its test file and log. The owner was told which.
