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
