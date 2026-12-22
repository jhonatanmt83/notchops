#!/bin/bash
# Build NotchOps.app with the Command Line Tools only (no Xcode).
# Usage: scripts/build-app.sh   ->  build/NotchOps.app
set -euo pipefail
cd "$(dirname "$0")/.."

source scripts/sdk.sh
swift build -c release --sdk "$SDKROOT"

APP=build/NotchOps.app
VERSION=$(sed -n 's/.*MARKETING_VERSION = \(.*\);/\1/p' ClaudeIsland.xcodeproj/project.pbxproj | head -1)
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --sdk "$SDKROOT" --show-bin-path)/NotchOps" "$APP/Contents/MacOS/NotchOps"
cp ClaudeIsland/Resources/notchops-state.py "$APP/Contents/Resources/"
cp LICENSE.md NOTICE "$APP/Contents/Resources/"

PLIST="$APP/Contents/Info.plist"
sed -e 's/$(PRODUCT_BUNDLE_IDENTIFIER)/com.jhonatanmt83.NotchOps/' \
    -e "s/\$(MARKETING_VERSION)/$VERSION/" \
    -e "s/\$(CURRENT_PROJECT_VERSION)/$(git rev-list --count HEAD)/" ClaudeIsland/Info.plist > "$PLIST"
plutil -insert CFBundleExecutable -string NotchOps "$PLIST"
plutil -insert CFBundlePackageType -string APPL "$PLIST"
plutil -insert LSMinimumSystemVersion -string 15.6 "$PLIST"

# Ad-hoc signature: enough for a build that runs on this Mac.
codesign --force --sign - --entitlements ClaudeIsland/Resources/ClaudeIsland.entitlements "$APP"
codesign --verify --strict "$APP"
echo "Built $APP ($VERSION)"
