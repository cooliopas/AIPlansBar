#!/usr/bin/env bash
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

CONF=${1:-debug}
swift build -c "$CONF"

ARCH=$(uname -m)
BIN_DIR="$ROOT/.build/$ARCH-apple-macosx/$CONF"
EXE="$BIN_DIR/AIPlansBar"
if [[ ! -x "$EXE" ]]; then
  echo "ERROR: Could not find built binary at $EXE" >&2
  exit 1
fi

APP="$ROOT/AIPlansBar.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp "$EXE" "$APP/Contents/MacOS/AIPlansBar"

# Copy SwiftPM-generated resource bundle (icons + xib + strings)
BUNDLE_PATH="$BIN_DIR/AIPlansBar_AIPlansBar.bundle"
if [[ -d "$BUNDLE_PATH" ]]; then
  cp -R "$BUNDLE_PATH" "$APP/Contents/Resources/"
fi

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDisplayName</key><string>AIPlansBar</string>
    <key>CFBundleName</key><string>AIPlansBar</string>
    <key>CFBundleExecutable</key><string>AIPlansBar</string>
    <key>CFBundleIdentifier</key><string>local.aiplansbar.dev</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSAppleEventsUsageDescription</key><string>AIPlansBar opens Terminal when you click Open Terminal &amp; login.</string>
    <key>NSHumanReadableCopyright</key><string>Dev build</string>
</dict>
</plist>
PLIST

pkill -x AIPlansBar 2>/dev/null || true
sleep 0.3
open "$APP"
echo "Launched $APP"
