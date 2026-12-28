#!/bin/bash
# Builds the app, replaces the copy in /Applications and opens it.
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build.sh
TARGET="/Applications/Plop.app"

# The app saves the note on screen before it stops.
pkill -x Plop || true
for _ in $(seq 20); do
  if ! pgrep -x Plop >/dev/null; then
    break
  fi
  sleep 0.1
done

rm -rf "$TARGET"
ditto build/Plop.app "$TARGET"
open "$TARGET"
echo "Installed $TARGET"
