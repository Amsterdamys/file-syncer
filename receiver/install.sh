#!/bin/bash
# Builds the receiver and (re)installs it as a launchd daemon that runs as you.
# Re-run it to update. Asks for your Mac password once, for sudo.
set -euo pipefail

if [ "$(id -u)" -eq 0 ]; then
  echo "Run this as yourself, not with sudo; it asks for the password itself." >&2
  exit 1
fi

cd "$(dirname "$0")"
label=dev.screensync.receiver
bin="$HOME/.local/bin/screensync-receiver"
dest="$HOME/Pictures/Phone Screenshots"
logfile="$HOME/Library/Logs/screensync.log"
plist="/Library/LaunchDaemons/$label.plist"

../tool/make_token.sh
dart pub get
mkdir -p "$(dirname "$bin")" "$(dirname "$logfile")"
touch "$logfile"
# Compile next to the old binary and swap, so a running copy is never
# overwritten in place.
dart compile exe bin/receiver.dart -o "$bin.new"
mv -f "$bin.new" "$bin"

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
cat > "$tmp" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key>
  <array>
    <string>$bin</string>
    <string>$dest</string>
  </array>
  <key>UserName</key><string>$(id -un)</string>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>StandardOutPath</key><string>$logfile</string>
  <key>StandardErrorPath</key><string>$logfile</string>
</dict>
</plist>
PLIST
plutil -lint "$tmp"

sudo install -m 644 -o root -g wheel "$tmp" "$plist"
sudo launchctl bootout "system/$label" 2>/dev/null || true
sleep 1
sudo launchctl bootstrap system "$plist"
echo "Installed. Screenshots go to: $dest"
echo "Log: $logfile"
