#!/bin/zsh
# Build TossOver.app into ~/Applications and (re)start it.
# Bundle id: app.tossover.TossOver (was local.casey.textgrab until 2026-12-07; permissions are tied to it).
set -e
cd "$(dirname "$0")"
APP="$HOME/Applications/TossOver.app"
mkdir -p "$APP/Contents/MacOS"
swiftc -O main.swift format.swift source.swift tray.swift traywindow.swift card.swift -o "$APP/Contents/MacOS/TossOver"
cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>app.tossover.TossOver</string>
  <key>CFBundleName</key><string>TossOver</string>
  <key>CFBundleDisplayName</key><string>TossOver</string>
  <key>CFBundleExecutable</key><string>TossOver</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.3</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>TossOver reads the URL of the current browser tab to record where a capture came from. 读取浏览器当前标签页的网址，记录截取的来源。</string>
</dict></plist>
EOF
# The MCP server for agents lives next to the app binary (see README, "MCP").
swiftc -O mcp/main.swift tray.swift -o "$APP/Contents/MacOS/tossover-mcp"
# Sign with a stable certificate when there is one, so macOS keeps the granted permissions
# across rebuilds: TOSSOVER_SIGN_IDENTITY, or a keychain certificate named "TextGrab Local Signing".
# Without one the app is signed ad hoc ("-"): it runs, but macOS asks for Screen Recording again after each rebuild.
IDENTITY="${TOSSOVER_SIGN_IDENTITY:-TextGrab Local Signing}"
if ! security find-identity -p codesigning 2>/dev/null | grep -q "\"$IDENTITY\""; then
  echo "No signing certificate named \"$IDENTITY\": signing ad hoc."
  IDENTITY="-"
fi
codesign --force --sign "$IDENTITY" "$APP/Contents/MacOS/tossover-mcp"
codesign --force --sign "$IDENTITY" "$APP"
pkill -x TextGrab 2>/dev/null || true
pkill -x Chachong 2>/dev/null || true
pkill -x TossOver 2>/dev/null || true
rm -rf "$HOME/Applications/茶虫.app"   # old name
rm -rf "$HOME/Applications/TextGrab.app"   # old name
open "$APP"
echo "TossOver running: $APP"
