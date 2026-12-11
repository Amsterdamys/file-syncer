#!/bin/sh
# Draws every icon file of the app from the approved drawings, so that
# they can be made again and checked:
#   designs/redesign/assets/app-icon.svg        the app icon
#   designs/redesign/assets/app-icon-ios.svg    the iPhone and iPad icon
#   designs/redesign/assets/status-symbol.svg   the Mac's menu bar symbol
# These three are the masters. designs/mobile/assets/app-icon.svg is a copy
# of the first and must stay identical to it (the script stops if not).
# It writes the Mac icon set, the Mac menu bar symbol, the Android launcher
# pictures (Android 7 and older) and the Windows icon file, then runs
# tool/make_ios_icon.sh for the iPhone and iPad. Run it from anywhere; it
# needs rsvg-convert, ImageMagick and python3 (brew install librsvg
# imagemagick). The pictures it writes are in git.
#
# Not written here: Android 8 and later draw the launcher icon and the
# notification symbol from the vector drawables under
# app/android/app/src/main/res/drawable/; compare their paths with the
# drawings by eye when a drawing changes.
set -eu
cd "$(dirname "$0")/.."
icon=designs/redesign/assets/app-icon.svg
symbol=designs/redesign/assets/status-symbol.svg
if ! cmp -s "$icon" designs/mobile/assets/app-icon.svg; then
  echo "designs/mobile/assets/app-icon.svg differs from $icon" >&2
  exit 1
fi
work=$(mktemp -d)
# The folder goes also when the script is stopped (dash does not run the
# EXIT trap for a signal).
trap 'rm -rf "$work"' EXIT
trap 'exit 1' HUP INT TERM

# The icon at $1 pixels square, drawn at $2 pixels and centred on a
# transparent canvas, into $3.
framed() {
  rsvg-convert -w "$2" -h "$2" "$icon" -o "$work/inner.png"
  magick -size "$1x$1" xc:none "$work/inner.png" -gravity center \
    -composite -strip "PNG32:$3"
}

# The drawing has a clear margin of its own (its tile is 928 of 1024). The
# Mac shows the tile at about 826 of 1024 and leaves the rest clear: the
# drawing goes in at 910/1024 of the size.
mac=app/macos/Runner/Assets.xcassets
for n in 16 32 64 128 256 512 1024; do
  inner=$(awk "BEGIN { printf \"%d\", $n * 910 / 1024 + 0.5 }")
  # An even margin on both sides keeps the drawing on a whole pixel.
  if [ $(( (n - inner) % 2 )) -ne 0 ]; then inner=$((inner - 1)); fi
  framed "$n" "$inner" "$mac/AppIcon.appiconset/app_icon_$n.png"
done

# The menu bar symbol is a template: black on clear, the system colours it.
sed 's/currentColor/#000000/g' "$symbol" > "$work/symbol.svg"
rsvg-convert -w 18 -h 18 "$work/symbol.svg" -o "$mac/MenuBarIcon.imageset/menubar@1x.png"
rsvg-convert -w 36 -h 36 "$work/symbol.svg" -o "$mac/MenuBarIcon.imageset/menubar@2x.png"

# Android 7 and older: the drawing as it is; its own margin is the frame.
res=app/android/app/src/main/res
for entry in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  rsvg-convert -w "${entry#*:}" -h "${entry#*:}" "$icon" \
    -o "$work/launcher.png"
  magick "$work/launcher.png" -strip "PNG32:$res/mipmap-${entry%%:*}/ic_launcher.png"
done

# Windows: the sizes it asks for, in one file.
pairs=
for n in 16 20 24 32 40 48 64 256; do
  rsvg-convert -w "$n" -h "$n" "$icon" -o "$work/win_$n.png"
  pairs="$pairs $n:$work/win_$n.png"
done
# shellcheck disable=SC2086
python3 tool/make_ico.py app/windows/runner/resources/app_icon.ico $pairs

tool/make_ios_icon.sh
echo "wrote the icons"
