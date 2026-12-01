# Open items

What is not built, not verified, or known to be imperfect, as of
2026-11-30. Remove an entry when it is done or checked; add one when you
leave something behind.

## Interface redesign preview

The [Android and Mac design handoff](../designs/redesign/GUIDE.md) is an
editable browser prototype. A future native implementation still needs
checks on an Android emulator and an isolated Mac app copy, including
keyboard insets, large system text, assistive technology, floating-panel
focus and background notifications.

## Next: the Windows app

The design from 2026-11-29 prepared for it: one Flutter project, with only
the system-specific parts to add. Nothing of it is built. What it needs:

- **A Windows computer with Flutter and Visual Studio's C++ tools.** A
  Windows app cannot be built on a Mac. The owner has one, reached from the
  Mac over SSH (see `docs/lessons.md`, "A Windows build computer"). Checked
  on 2026-12-01: Windows 10, Flutter 3.50.1, Visual Studio Build Tools
  2022, Developer Mode on, `flutter doctor` without issues. The repository
  is cloned there, `main` at the same commit as on GitHub. Not done yet:
  the token is not on it, and nothing was built or tested there. Its
  Flutter is newer than the Mac's (3.47.6).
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

### The code

- After "Create a new code" the code is shown in ordinary text size; it
  deserves to be large.
- "Change code…" → "New code" → Save gives no warning that the other
  devices stop seeing this one.
- The status "X not found…" does not mention that X may have another code.
  The empty device list and the README do.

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
