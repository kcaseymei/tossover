#!/bin/zsh
# ./build.sh            build TossOver.app into ~/Applications and (re)start it
# ./build.sh --package  build dist/TossOver.app and dist/TossOver.zip for sharing (ad hoc signed, not installed)
#
# The app runs on macOS 13 and later, on Apple silicon and Intel Macs (universal binary).
# Bundle id: app.tossover.TossOver (was local.casey.textgrab until 2026-12-07; permissions are tied to it).
set -e
cd "$(dirname "$0")"
VERSION="0.6.1"
MIN_OS="13.0"
SOURCES=(main.swift chatcopy.swift chatpaste.swift format.swift source.swift permissions.swift menus.swift tray.swift traywindow.swift card.swift hotkeys.swift connect.swift connectwindow.swift dot.swift cleanup.swift settingswindow.swift pdfpage.swift pdfopen.swift)
# Phone capture (relay) is in Casey's own build only, for now (Casey, 2026-12-14: not in the public 0.7.0).
# PHONE=1 adds it; the default is on for the local install and off for --package (the public build).
if [[ "$1" == "--package" ]]; then PHONE="${PHONE:-0}"; else PHONE="${PHONE:-1}"; fi
FLAGS=()
if [[ "$PHONE" == "1" ]]; then
  SOURCES+=(phone.swift phonewindow.swift)
  FLAGS=(-D PHONE)
fi

if [[ "$1" == "--package" ]]; then
  APP="dist/TossOver.app"
  rm -rf dist
else
  APP="$HOME/Applications/TossOver.app"
fi
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"   # made by tools/makeicon.swift from assets/icon.svg
TMP="$(mktemp -d)"

# One binary per processor type, then joined.
for ARCH in arm64 x86_64; do
  swiftc -O -target "$ARCH-apple-macos$MIN_OS" "${FLAGS[@]}" "${SOURCES[@]}" -o "$TMP/TossOver-$ARCH"
  # The MCP server for agents lives next to the app binary (see README, "MCP").
  swiftc -O -target "$ARCH-apple-macos$MIN_OS" mcp/main.swift tray.swift -o "$TMP/tossover-mcp-$ARCH"
done
lipo -create "$TMP/TossOver-arm64" "$TMP/TossOver-x86_64" -output "$APP/Contents/MacOS/TossOver"
lipo -create "$TMP/tossover-mcp-arm64" "$TMP/tossover-mcp-x86_64" -output "$APP/Contents/MacOS/tossover-mcp"
# A build without phone capture must not even contain the relay's address or the phone menu text.
if [[ "$PHONE" != "1" ]] && grep -a -q -e "workers.dev" -e "tossover-relay" -e "连接手机" -e "Connect phone" "$APP/Contents/MacOS/TossOver" "$APP/Contents/MacOS/tossover-mcp"; then
  echo "error: the build without phone capture contains the relay address or the phone menu item"; exit 1
fi
echo "Phone capture: $([[ "$PHONE" == "1" ]] && echo on || echo off)"
rm -rf "$TMP"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>app.tossover.TossOver</string>
  <key>CFBundleName</key><string>TossOver</string>
  <key>CFBundleDisplayName</key><string>TossOver</string>
  <key>CFBundleExecutable</key><string>TossOver</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>$MIN_OS</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
  <key>NSAppleEventsUsageDescription</key><string>TossOver reads the URL of the current browser tab to record where a capture came from. 读取浏览器当前标签页的网址，记录截取的来源。</string>
</dict></plist>
PLIST

# Sign with a stable certificate when there is one, so macOS keeps the granted permissions
# across rebuilds: TOSSOVER_SIGN_IDENTITY, or a keychain certificate named "TextGrab Local Signing".
# Without one (and always for --package) the app is signed ad hoc ("-"): it runs, but macOS asks
# for Screen Recording again after each rebuild.
IDENTITY="${TOSSOVER_SIGN_IDENTITY:-TextGrab Local Signing}"
if [[ "$1" == "--package" ]]; then
  IDENTITY="-"
elif ! security find-identity -p codesigning 2>/dev/null | grep -q "\"$IDENTITY\""; then
  echo "No signing certificate named \"$IDENTITY\": signing ad hoc."
  IDENTITY="-"
fi
codesign --force --sign "$IDENTITY" "$APP/Contents/MacOS/tossover-mcp"
codesign --force --sign "$IDENTITY" "$APP"

if [[ "$1" == "--package" ]]; then
  ditto -c -k --keepParent "$APP" "dist/TossOver-$VERSION.zip"
  echo "Package: dist/TossOver-$VERSION.zip"
  exit 0
fi

pkill -x TextGrab 2>/dev/null || true
pkill -x Chachong 2>/dev/null || true
pkill -x TossOver 2>/dev/null || true
rm -rf "$HOME/Applications/茶虫.app"   # old name
rm -rf "$HOME/Applications/TextGrab.app"   # old name
open "$APP"
echo "TossOver running: $APP"
