#!/bin/sh
# Draws the iPhone and iPad icon in every size iOS asks for, from
# designs/redesign/assets/app-icon-ios.svg. Needs rsvg-convert and
# ImageMagick (brew install librsvg imagemagick). Run it after the drawing
# changed; the pictures it writes are in git.
set -eu
cd "$(dirname "$0")/.."
svg=designs/redesign/assets/app-icon-ios.svg
set_dir=app/ios/Runner/Assets.xcassets/AppIcon.appiconset
for entry in 20x20@1x 20x20@2x 20x20@3x 29x29@1x 29x29@2x 29x29@3x \
  40x40@1x 40x40@2x 40x40@3x 60x60@2x 60x60@3x 76x76@1x 76x76@2x \
  83.5x83.5@2x 1024x1024@1x; do
  points=${entry%%x*}
  scale=${entry##*@}
  scale=${scale%x}
  pixels=$(awk "BEGIN { printf \"%d\", $points * $scale }")
  out="$set_dir/Icon-App-${entry}.png"
  rsvg-convert -w "$pixels" -h "$pixels" "$svg" -o "$out.tmp.png"
  # iOS refuses an icon with transparency, also one that is fully opaque
  # but says it has some.
  magick "$out.tmp.png" -background '#332c97' -alpha remove -alpha off \
    -strip "PNG24:$out"
  rm "$out.tmp.png"
done
echo "wrote the icons into $set_dir"
