#!/bin/bash
# Builds DisplayAligner.app from DisplayAligner.swift in this folder, then opens it.
#   bash build.sh
set -e
cd "$(dirname "$0")"

if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Apple's developer tools aren't installed. Click Install in the pop-up, then run this again."
  xcode-select --install
  exit 1
fi

APP="DisplayAligner.app"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cp DisplayAligner.swift "$TMP/main.swift"

echo "Compiling ..."
xcrun swiftc -O "$TMP/main.swift" -o "$TMP/DisplayAligner" -framework AppKit

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$TMP/DisplayAligner" "$APP/Contents/MacOS/DisplayAligner"
[ -f AppIcon.icns ] && cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>DisplayAligner</string>
  <key>CFBundleDisplayName</key><string>Display Aligner</string>
  <key>CFBundleIdentifier</key><string>io.github.displayaligner</string>
  <key>CFBundleExecutable</key><string>DisplayAligner</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>2</string>
  <key>CFBundleShortVersionString</key><string>1.1</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP" >/dev/null 2>&1 || true
touch "$APP"

echo "Built $APP. Opening it now."
open "$APP"
