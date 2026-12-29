#!/bin/bash
# Builds Skeuobar.app in this folder and opens it.
set -euo pipefail
cd "$(dirname "$0")"

VERSION="1.0.1"
APP="Skeuobar.app"
EXE="$APP/Contents/MacOS/Skeuobar"
RES="$APP/Contents/Resources"

if ! xcrun --find swift >/dev/null 2>&1; then
  echo "Swift is missing. Install it with: xcode-select --install"
  exit 1
fi

xcrun swift build -c release
BIN="$(xcrun swift build -c release --show-bin-path)/Skeuobar"

pkill -x Skeuobar || true
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$RES"
cp "$BIN" "$EXE"
cp -R Localization/*.lproj "$RES/"
cp LICENSE "$RES/"

# Optional app icon: a square PNG, 1024 x 1024.
if [ -f AppIcon.png ]; then
  SET="$(mktemp -d)/AppIcon.iconset"
  mkdir "$SET"
  for size in 16 32 128 256 512; do
    sips -z $size $size AppIcon.png --out "$SET/icon_${size}x${size}.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) AppIcon.png --out "$SET/icon_${size}x${size}@2x.png" >/dev/null
  done
  iconutil -c icns "$SET" -o "$RES/AppIcon.icns"
else
  echo "No AppIcon.png found, building without an icon."
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Skeuobar</string>
  <key>CFBundleIdentifier</key><string>com.jonasnemeth.skeuobar</string>
  <key>CFBundleExecutable</key><string>Skeuobar</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>© 2026 Jonas Nemeth. Licensed under GPL-3.0.</string>
</dict>
</plist>
PLIST

# "swift build" records the deployment target as the SDK version. macOS then treats the app as
# an old one and draws its windows in the previous design, so put the real SDK version back in.
SDK="$(xcrun --sdk macosx --show-sdk-version)"
xcrun vtool -set-build-version macos 14.0 "$SDK" -replace -output "$EXE.tmp" "$EXE"
mv -f "$EXE.tmp" "$EXE"
chmod +x "$EXE"
if [ "${SDK%%.*}" -lt 26 ]; then
  echo "Built with SDK $SDK. Liquid Glass needs SDK 26 or later."
fi

codesign --force --sign - "$APP"
echo "Built $PWD/$APP ($VERSION, SDK $SDK)"
open "$APP"
