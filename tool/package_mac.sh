#!/bin/bash
# Builds the Mac app as it is published: dist/FileSyncer-macos.dmg, a disk
# image with the app and a shortcut to the Applications folder beside it.
# docs/releasing.md says what must be in place first.
#
# The app is not signed with an Apple developer certificate, so macOS asks
# the person who downloaded it to allow it once; the README says how.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
"$root/tool/release_key_check.sh"

cd "$root/app"
app="File Syncer"
built="build/macos/Build/Products/Release/$app.app"
stage="build/dmg"
image="$root/dist/FileSyncer-macos.dmg"

# Built over an earlier one, the app gets new parts under its old seal,
# which is then broken: so it begins with none, and the seal is looked at.
rm -rf "$built"
flutter build macos --release
codesign --verify --deep --strict "$built"

rm -rf "$stage"
mkdir -p "$stage" "$root/dist"
ditto "$built" "$stage/$app.app"
ln -s /Applications "$stage/Applications"
rm -f "$image"
hdiutil create -quiet -volname "$app" -srcfolder "$stage" -fs HFS+ \
  -format UDZO "$image"
# Leave no second copy of the app on this Mac: Spotlight would list it.
rm -rf "$stage" "$built"
echo
echo "Made: dist/FileSyncer-macos.dmg"
