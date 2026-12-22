#!/bin/bash
# Build NotchOps, copy it to /Applications, open it and start it at login.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build-app.sh
TARGET=/Applications/NotchOps.app

# Copy first, so a failed copy leaves the installed version in place
rm -rf "$TARGET.new"
ditto build/NotchOps.app "$TARGET.new"
codesign --verify --strict "$TARGET.new"

pkill -x NotchOps || true
for _ in $(seq 20); do pgrep -x NotchOps >/dev/null || break; sleep 0.25; done
rm -rf "$TARGET"
mv "$TARGET.new" "$TARGET"
open "$TARGET" --args --launch-at-login
echo "Installed $TARGET"
