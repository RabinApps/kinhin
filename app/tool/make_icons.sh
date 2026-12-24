#!/bin/bash
# Makes the app's icons from assets/brand/, which the SwiftUI app uses too. Needs ImageMagick. Run it after a change there.
#
#   app/tool/make_icons.sh
set -euo pipefail

cd "$(dirname "$0")/.."
brand=../assets/brand/AppIcon.iconset
largest="$brand/icon_512x512@2x.png"
magick=$(command -v magick || command -v convert)

mac=macos/Runner/Assets.xcassets/AppIcon.appiconset
cp "$brand/icon_16x16.png" "$mac/app_icon_16.png"
cp "$brand/icon_32x32.png" "$mac/app_icon_32.png"
cp "$brand/icon_32x32@2x.png" "$mac/app_icon_64.png"
cp "$brand/icon_128x128.png" "$mac/app_icon_128.png"
cp "$brand/icon_256x256.png" "$mac/app_icon_256.png"
cp "$brand/icon_512x512.png" "$mac/app_icon_512.png"
cp "$largest" "$mac/app_icon_1024.png"

# Windows and Linux do not expect the margin that macOS has around an icon.
"$magick" "$largest" -crop 824x824+100+100 +repage -define icon:auto-resize=256,64,48,32,24,16 windows/runner/resources/app_icon.ico
"$magick" "$largest" -crop 824x824+100+100 +repage -resize 256x256 -strip assets/icons/app.png
# For the menus of a Linux desktop, which the packages install.
mkdir -p linux/icons
for size in 32 48 64 128 256 512; do
    "$magick" "$largest" -crop 824x824+100+100 +repage -resize "${size}x$size" -strip "linux/icons/$size.png"
done

# The ring alone, for the menu bar or tray. macOS colors its own; the blue shows on light and dark taskbars.
ring() { "$magick" -size 288x288 xc:none -fill none -stroke "$1" -strokewidth 26 -draw 'circle 144,144 144,38' -resize 36x36 -strip "$2"; }
ring black assets/icons/tray-template.png
ring '#3b6cf6' assets/icons/tray.png
