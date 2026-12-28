#!/bin/bash
# Builds the Android app as Google Play takes it: dist/FileSyncer-play.aab.
#
# It is the same app as dist/FileSyncer-android.apk, signed with the same
# key, with one difference: it does not update itself (FS_STORE=true),
# because the store does that and forbids an app to do it. The two
# permissions of the app's own updating are not in its manifest; this
# script refuses a bundle that still names them. docs/stores.md says what
# else Google Play wants.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
"$root/tool/release_key_check.sh"

# Google Play takes the bundle only when it is signed with the key it
# knows as the upload key, and that is the key of the published app.
if [ ! -f "$root/app/android/key.properties" ]; then
  echo "app/android/key.properties is missing: it says where the key is" >&2
  echo "that signs the published app (docs/releasing.md)." >&2
  exit 1
fi

cd "$root/app"
flutter build appbundle --release --dart-define=FS_STORE=true
bundle=build/app/outputs/bundle/release/app-release.aab

# The manifest inside a bundle is not text, but the names in it are.
for name in REQUEST_INSTALL_PACKAGES UPDATE_PACKAGES_WITHOUT_USER_ACTION UpdateReceiver; do
  if unzip -p "$bundle" base/manifest/AndroidManifest.xml | grep -a -q "$name"; then
    echo "The bundle's manifest still names $name: Google Play refuses an" >&2
    echo "app that can install a newer version of itself." >&2
    exit 1
  fi
done

mkdir -p "$root/dist"
cp "$bundle" "$root/dist/FileSyncer-play.aab"
echo
echo "Made: dist/FileSyncer-play.aab"
