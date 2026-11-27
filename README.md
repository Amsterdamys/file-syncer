# Screenshot Sync

Tap **Sync** in the phone app and every screenshot the phone hasn't sent yet
lands in `~/Pictures/Phone Screenshots` on the Mac, over home Wi-Fi.

## Mac

- **Install or update:** `receiver/install.sh` (asks for your Mac password once).
  It builds the receiver and runs it as a background service that starts with
  the Mac.
- **Where files land:** `~/Pictures/Phone Screenshots`
- **Log:** `~/Library/Logs/screensync.log`
- **Uninstall:**
  ```sh
  sudo launchctl bootout system/dev.screensync.receiver
  sudo rm /Library/LaunchDaemons/dev.screensync.receiver.plist
  rm ~/.local/bin/screensync-receiver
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

## Token

The phone app and the receiver are built with the same secret token. It lives
in `protocol/lib/token.dart`, which is not in git. `receiver/install.sh`
creates it on its first run, so install the Mac side before building the app.
To change the token, delete that file, then rebuild and reinstall both sides.
