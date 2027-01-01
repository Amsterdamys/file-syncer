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

# How many files in the app carry the mark. The whole list is counted on
# purpose: a search that stops at the first find ("grep -q") closes the
# pipe while xattr still writes, xattr then ends with an error, and with
# "pipefail" that read as "no mark" on every app with more than a few
# files (seen on 2.10.0, 2027-01-01).
marked() {
  { xattr -r "$app" 2>/dev/null || true; } | grep -c com.apple.quarantine || true
}

if [ "$(marked)" -eq 0 ]; then
  echo "Nothing to do: $app is not held back."
  exit 0
fi

xattr -dr com.apple.quarantine "$app" || true
left="$(marked)"
if [ "$left" -ne 0 ]; then
  echo "Could not allow $app: $left of its files still carry the mark." >&2
  echo "Try again with: sudo $0 \"$app\"" >&2
  exit 1
fi
echo "Allowed: $app"
