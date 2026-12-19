#!/bin/bash
# Builds File Syncer for Mac and puts it into /Applications. Re-run it to
# update. The first run also removes the old background service, which asks
# for your Mac password once.
set -euo pipefail

if [ "$(id -u)" -eq 0 ]; then
  echo "Run this as yourself, not with sudo; it asks for the password itself." >&2
  exit 1
fi

cd "$(dirname "$0")/../app"
app="File Syncer"
built="build/macos/Build/Products/Release/$app.app"
dest="/Applications/$app.app"
old_label=dev.screensync.receiver
old_plist="/Library/LaunchDaemons/$old_label.plist"

../tool/make_token.sh
# Built over an earlier one, the app gets new parts under its old seal,
# which is then broken: so it begins with none, and the seal is looked at.
rm -rf "$built"
flutter build macos --release
codesign --verify --deep --strict "$built"

if [ -f "$old_plist" ]; then
  echo "Removing the old background service (asks for your Mac password)..."
  sudo launchctl bootout "system/$old_label" 2>/dev/null || true
  sudo rm -f "$old_plist"
  rm -f "$HOME/.local/bin/screensync-receiver"
fi

# The app was called "Screenshot Sync" before: stop and remove that copy too.
pkill -x "Screenshot Sync" 2>/dev/null || true
rm -rf "/Applications/Screenshot Sync.app"

# Stop a running copy and wait until it is gone.
pkill -x "$app" 2>/dev/null || true
for _ in 1 2 3 4 5 6 7 8 9 10; do
  pgrep -xq "$app" || break
  sleep 0.5
done

rm -rf "$dest"
ditto "$built" "$dest"
# Leave one copy on the Mac: Spotlight would list the build folder's too.
rm -rf "$built"
open "$dest"

echo
echo "Installed: $dest"
echo "First run: macOS shows a banner at the top right asking about"
echo "notifications. Choose Options, then Allow. It may also ask about"
echo "devices on the local network: allow that too, or the other devices"
echo "can't find this Mac."
echo "Received files go to the folder shown in the app"
echo "(at first: $HOME/Documents/phone-screenshots)."
echo "Log: $HOME/Library/Logs/screensync.log"
