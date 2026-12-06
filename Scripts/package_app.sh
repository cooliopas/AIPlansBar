#!/usr/bin/env bash
# Build AIPlansBar.app: swift build → bundle structure → codesign.
# Usage:
#   ./Scripts/package_app.sh [debug|release]
# Env:
#   ARCHES="arm64 x86_64"            Build for these archs (default: host arch).
#   AIPLANSBAR_SIGNING=identity      Sign with APP_IDENTITY (default: adhoc).
#   APP_IDENTITY="Developer ID..."   Codesigning identity when SIGNING=identity.

set -euo pipefail

CONF=${1:-release}
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

# Build for host architecture by default; allow overriding via ARCHES.
ARCH_LIST=( ${ARCHES:-} )
if [[ ${#ARCH_LIST[@]} -eq 0 ]]; then
  ARCH_LIST=("$(uname -m)")
fi

SIGNING_MODE="${AIPLANSBAR_SIGNING:-adhoc}"
if [[ "$SIGNING_MODE" == "identity" && -z "${APP_IDENTITY:-}" ]]; then
  echo "ERROR: AIPLANSBAR_SIGNING=identity requires APP_IDENTITY to be set." >&2
  exit 1
fi

LOWER_CONF=$(printf "%s" "$CONF" | tr '[:upper:]' '[:lower:]')

echo "==> Building $CONF for: ${ARCH_LIST[*]}"
for ARCH in "${ARCH_LIST[@]}"; do
  swift build -c "$CONF" --arch "$ARCH"
done

resolve_binary_path() {
  local name="$1"; local arch="$2"
  local path="$ROOT/.build/${arch}-apple-macosx/${LOWER_CONF}/${name}"
  if [[ -x "$path" ]]; then echo "$path"; fi
}

install_binary() {
  local name="$1"; local dest="$2"
  if [[ ${#ARCH_LIST[@]} -gt 1 ]]; then
    local -a inputs=()
    for arch in "${ARCH_LIST[@]}"; do
      local p; p=$(resolve_binary_path "$name" "$arch")
      [[ -n "$p" ]] || { echo "ERROR: Missing $name for arch $arch" >&2; exit 1; }
      inputs+=("$p")
    done
    lipo -create -output "$dest" "${inputs[@]}"
  else
    local p; p=$(resolve_binary_path "$name" "${ARCH_LIST[0]}")
    [[ -n "$p" ]] || { echo "ERROR: Missing $name" >&2; exit 1; }
    cp "$p" "$dest"
  fi
  chmod 755 "$dest"
}

APP="$ROOT/AIPlansBar.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Helpers"

# Convert .icon bundle to .icns if present.
if [[ -f "$ROOT/Icon.icon" ]]; then
  iconutil --convert icns --output "$ROOT/Icon.icns" "$ROOT/Icon.icon" 2>/dev/null || true
fi
if [[ -f "$ROOT/Icon.icns" ]]; then
  cp "$ROOT/Icon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

BUNDLE_ID="app.aiplansbar"
VERSION="0.1.0"
BUILD_NUMBER="1"
if [[ -f "$ROOT/version.env" ]]; then
  # shellcheck source=/dev/null
  source "$ROOT/version.env" || true
  VERSION="${MARKETING_VERSION:-$VERSION}"
  BUILD_NUMBER="${BUILD_NUMBER:-$BUILD_NUMBER}"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDisplayName</key><string>AIPlansBar</string>
    <key>CFBundleName</key><string>AIPlansBar</string>
    <key>CFBundleExecutable</key><string>AIPlansBar</string>
    <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSAppleEventsUsageDescription</key><string>AIPlansBar opens Terminal when you click Open Terminal &amp; login.</string>
    <key>NSHumanReadableCopyright</key><string>AIPlansBar</string>
</dict>
</plist>
PLIST

printf 'APPL????' > "$APP/Contents/PkgInfo"

install_binary "AIPlansBar" "$APP/Contents/MacOS/AIPlansBar"
if [[ -n "$(resolve_binary_path "AIPlansBarClaudeWatchdog" "${ARCH_LIST[0]}")" ]]; then
  install_binary "AIPlansBarClaudeWatchdog" "$APP/Contents/Helpers/AIPlansBarClaudeWatchdog"
fi

# Copy SwiftPM-generated resource bundle (Localizable.strings + icons).
RESOURCE_BUNDLE="$ROOT/.build/${ARCH_LIST[0]}-apple-macosx/${LOWER_CONF}/AIPlansBar_AIPlansBar.bundle"
if [[ -d "$RESOURCE_BUNDLE" ]]; then
  cp -R "$RESOURCE_BUNDLE" "$APP/Contents/Resources/"
fi

# Codesign.
if [[ "$SIGNING_MODE" == "identity" ]]; then
  echo "==> Codesigning with identity: $APP_IDENTITY"
  CODESIGN_ARGS=(--force --options runtime --timestamp --sign "$APP_IDENTITY")
else
  echo "==> Codesigning ad-hoc"
  CODESIGN_ARGS=(--force --sign -)
fi

if [[ -f "$APP/Contents/Helpers/AIPlansBarClaudeWatchdog" ]]; then
  codesign "${CODESIGN_ARGS[@]}" "$APP/Contents/Helpers/AIPlansBarClaudeWatchdog"
fi
codesign "${CODESIGN_ARGS[@]}" "$APP"

echo "==> Built $APP"
