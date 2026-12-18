#!/bin/bash
# Lets macOS open a File Syncer that was downloaded: takes away the mark
# ("quarantine") that macOS puts on everything a browser saved, which is
# what makes it say that it cannot check the app. Does the same as
# System Settings → Privacy & Security → Open Anyway.
#
#   tool/allow_mac.sh                      # /Applications/File Syncer.app
#   tool/allow_mac.sh "/path/to/File Syncer.app"
#
# It changes nothing else: the app is not signed anew and not started.
set -euo pipefail

app="${1:-/Applications/File Syncer.app}"

if [ "$(uname)" != "Darwin" ]; then
  echo "This is for a Mac." >&2
  exit 1
fi
if [ ! -d "$app" ]; then
  echo "Not found: $app" >&2
  echo "Move File Syncer into Applications first, or give its path." >&2
  exit 1
fi
if [ ! -f "$app/Contents/Info.plist" ]; then
  echo "Not an app: $app" >&2
  exit 1
fi

if xattr -r "$app" 2>/dev/null | grep -q com.apple.quarantine; then
  xattr -dr com.apple.quarantine "$app"
  echo "Allowed: $app"
else
  echo "Nothing to do: $app is not held back."
fi
