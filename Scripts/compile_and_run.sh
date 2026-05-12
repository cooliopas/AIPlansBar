#!/usr/bin/env bash
# Dev loop: kill running AIPlansBar, build release, package, relaunch.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
APP="$ROOT/AIPlansBar.app"

echo "==> Killing existing AIPlansBar instances"
pkill -x AIPlansBar 2>/dev/null || true
pkill -f "AIPlansBar.app/Contents/MacOS/AIPlansBar" 2>/dev/null || true
sleep 0.3

echo "==> Packaging release"
"$ROOT/Scripts/package_app.sh" release

echo "==> Launching"
open -n "$APP"

for _ in {1..10}; do
  if pgrep -x AIPlansBar >/dev/null 2>&1; then
    echo "OK: AIPlansBar is running."
    exit 0
  fi
  sleep 0.4
done
echo "ERROR: App exited immediately. Check Console.app for crash logs." >&2
exit 1
