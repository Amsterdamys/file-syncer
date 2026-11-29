# File Syncer

Tap **Sync** in the phone app and every screenshot the phone hasn't sent yet
lands in a folder on the Mac, over home Wi-Fi. The folder is chosen in the Mac
app; at first it is `~/Documents/phone-screenshots`.

The apps were called "Screenshot Sync" at first; file and package names inside the
project still say `screensync`.

## Mac

- **Install or update:** `mac/install.sh`. It builds the app, puts it into
  `/Applications` and opens it. The first run also removes the old background
  service, which asks for your Mac password once.
- **First run:** macOS asks to allow notifications in a banner at the top
  right; choose **Options → Allow**. If the banner goes away unanswered,
  macOS counts that as "no": turn notifications on under System Settings →
  Notifications → File Syncer. macOS may also ask about devices on the
  local network (that is how the phone finds the Mac) and about the Documents
  folder; allow both.
- **The window:** choose the folder, and choose between **Save automatically**
  and **Ask me first**. With "Ask me first" a pop-up asks before anything is
  saved; if you decline, the phone keeps those screenshots as not sent and
  asks again on the next Sync.
- **After screenshots are saved:** choose between **Just notify me** and
  **Show them in Finder**, which opens the folder with the new files selected
  after every Sync.
- **In the background:** closing the window keeps the app running behind its
  menu bar icon. Open it again from the menu bar icon, Spotlight or
  `/Applications`. **Start at login** is a checkbox in the window.
- **After each Sync** a notification appears; clicking it selects the new
  files in Finder.
- **Log:** `~/Library/Logs/screensync.log`
- **Uninstall:** quit the app from its menu bar icon, then
  ```sh
  rm -rf "/Applications/File Syncer.app"
  rm -f ~/Library/LaunchAgents/dev.screensync.mac.plist
  rm -rf ~/Library/Application\ Support/dev.screensync.mac
  ```

## Phone

- **Build and install** (phone plugged in over USB, with USB debugging and
  "Install via USB" turned on; `adb` is in the Android SDK's `platform-tools`):
  ```sh
  cd app
  flutter build apk --release
  adb install -r build/app/outputs/flutter-apk/app-release.apk
  ```
- **Never use `flutter install`.** It uninstalls the app first, and that wipes
  the list of what was already sent.
- **First launch:** tap **Allow file access** and turn the access on.
- **Uninstalling the app forgets what was sent.** After a reinstall the next
  Sync sends every screenshot again, and the Mac overwrites files with the
  same names.
- **What the status line means:**
  - `Mac not found. Make sure the phone and the Mac are on the same Wi-Fi…`:
    the Mac app isn't running, or the two aren't on the same Wi-Fi.
  - `Mac not found. A VPN is on and may be hiding the Mac…`: a VPN on the
    phone is sending home-network traffic into its tunnel. Turn the VPN off,
    or exclude File Syncer (or the home network) in the VPN's split
    tunnelling settings.
  - `Waiting for an answer on the Mac…`: the Mac is set to "Ask me first" and
    is showing its pop-up.
  - `The Mac can't save files`: the folder chosen in the Mac app can't be
    written to; open the app on the Mac to see why.

## Token

The phone app and the Mac app are built with the same secret token. It lives
in `protocol/lib/token.dart`, which is not in git. `mac/install.sh` creates it
on its first run, so install the Mac side before building the phone app. To
change the token, delete that file, then rebuild and reinstall both sides.

## Code

- `protocol/`: what both sides agree on.
- `receiver/`: the Mac's receiving code, a plain Dart library.
- `mac/`: the Mac app (Flutter, plus a little Swift for the menu bar, the
  pop-up and notifications).
- `app/`: the phone app (Flutter, Android).
