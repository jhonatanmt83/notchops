#!/bin/bash
# Build NotchOps, copy it to /Applications, open it and, the first time, start it at login.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build-app.sh
TARGET=/Applications/NotchOps.app

# Copy first, so a failed copy leaves the installed version in place
rm -rf "$TARGET.new"
ditto build/NotchOps.app "$TARGET.new"
codesign --verify --strict "$TARGET.new"

pkill -x NotchOps || true
for _ in $(seq 40); do pgrep -x NotchOps >/dev/null || break; sleep 0.25; done
if pgrep -x NotchOps >/dev/null; then
    echo "NotchOps did not quit; nothing was replaced. Quit it and run this again." >&2
    exit 1
fi

if [ -e "$TARGET" ]; then
    # Updates keep the user's Launch at Login choice, and a failed swap is undone
    rm -rf "$TARGET.old"
    mv "$TARGET" "$TARGET.old"
    if ! mv "$TARGET.new" "$TARGET"; then
        mv "$TARGET.old" "$TARGET"
        open "$TARGET"
        exit 1
    fi
    rm -rf "$TARGET.old"
    open "$TARGET"
else
    mv "$TARGET.new" "$TARGET"
    open "$TARGET" --args --launch-at-login
fi
echo "Installed $TARGET"
