#!/bin/bash
# Builds the Android app as it is published: dist/FileSyncer-android.apk.
# docs/releasing.md says what must be in place first.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
"$root/tool/release_key_check.sh"

# Android updates an installed app only with a file signed by the same
# key. Without key.properties the build would sign with whatever debug key
# this computer has, and nobody could update to the result.
if [ ! -f "$root/app/android/key.properties" ]; then
  echo "app/android/key.properties is missing: it says where the key is" >&2
  echo "that signs the published app (docs/releasing.md)." >&2
  exit 1
fi

cd "$root/app"
flutter build apk --release
mkdir -p "$root/dist"
cp build/app/outputs/flutter-apk/app-release.apk "$root/dist/FileSyncer-android.apk"
echo
echo "Made: dist/FileSyncer-android.apk"
