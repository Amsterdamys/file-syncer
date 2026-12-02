# Open items

What is not built, not verified, or known to be imperfect, as of
2026-12-01. Remove an entry when it is done or checked; add one when you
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

## Next: the Windows app

The design from 2026-11-29 prepared for it: one Flutter project, with only
the system-specific parts to add. Nothing of it is built.

**Where it stands (2026-12-01).** The owner chose a first version that is
"window only": no tray icon, no Windows notifications, everything inside
the window. The design for it is written:
`docs/superpowers/specs/2026-12-01-windows-app-design.md`. The owner has
not read it yet. An independent read of it left five open questions,
written at its end (the first: how the user quits an app whose close
button only minimises). The owner put the work off on 2026-12-01 and came
back to it the next day. To pick it up: answer those questions with the
owner, have the owner approve the design, write the plan, and before
anything else do the design's first check on the laptop (does the Mac see
the laptop's announcement, and the laptop the Mac).

What it needs:

- **A Windows computer with Flutter and Visual Studio's C++ tools.** A
  Windows app cannot be built on a Mac. The owner has one, reached from the
  Mac over SSH (see `docs/lessons.md`, "A Windows build computer"). Checked
  on 2026-12-01: Windows 10, Flutter 3.50.1, Visual Studio Build Tools
  2022, Developer Mode on, `flutter doctor` without issues. The repository
  is cloned there and the token was copied to it. Its Flutter is newer
  than the Mac's (3.47.6).
- **What a first build there showed (2026-12-01, `main` before the
  redesign).** After `flutter create --platforms=windows .` a Windows
  release build compiles. Nobody has started it. Found on the way:
  - `lib/main.dart` starts the desktop app only on macOS; Windows needs a
    branch of its own.
  - `login_item_test.dart` is about the Mac's LaunchAgent and the
    `pickedPath` tests about Android paths: both need to be kept off a
    Windows test run or made to pass there.
  - Flutter 3.50.1 marks `package:flutter/material.dart` as deprecated in
    favour of a package `material_ui`: 13 analyzer notes there, none on
    the Mac's 3.47.6.
  - `flutter create` adds a `test/widget_test.dart` that does not fit this
    app and breaks the analyzer; delete it.
  - A file's name was cut at `/` only, which loses the name of a file
    picked from `C:\…`. Fixed on 2026-12-01 (`fileName`).
  - The clone on that computer is on the branch `redesign` since
    2026-12-01, copied there as a git bundle over SSH (the branch is not
    on GitHub). It still holds what the experiment generated and is not in
    git: `app/windows/`, `app/test/widget_test.dart`, and changes to
    `app/analysis_options.yaml` and `app/pubspec.lock`; the first changes
    are in a stash named "windows experiment on main".
  - **The redesign compiles for Windows too** (`screensync.exe`,
    2026-12-01), but the binary is not an app yet: it would start the
    phone's screens in a window, with nothing behind the file chooser and
    an Android folder to save into. It was not installed.
- **The token, copied by hand.** `protocol/lib/token.dart` is not in git.
  A Windows build with a token of its own will not find the existing
  devices. Copy the file from the Mac over a private way.
- **The window** is the Mac's (`window.dart`) and should work as it is.
- **A native part** for what `Shell.swift` does on the Mac: file and folder
  choosers, the "ask" panel, the received-text panel, notifications, the
  tray icon, "show in Explorer", start at login.
- **Announcing.** The Mac announces through the `dns-sd` command, which
  Windows does not have. Whether the `bonsoir` package can announce on
  Windows as it does on Android has not been checked; check it first, as a
  small experiment, before planning the rest.
- **Paths.** `desktop_main.dart` builds the Mac's paths
  (`~/Library/…`, `~/Documents/phone-screenshots`); Windows needs its own.
- **The firewall** will ask about port 8765 at first start.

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

## No independent review yet

Two features were built after the last whole-branch review and were checked
only by their author: **receiving in the background** and **the six-digit
code**. A fresh review of both is worth doing before they are relied on.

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

### The Mac app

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
