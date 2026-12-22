# Sourced by the other scripts. From SDK 27 on, SwiftUI's @State is a macro whose
# plugin ships only with Xcode, so the Command Line Tools need an SDK 26.
if [ -z "${SDKROOT:-}" ] && [[ "$(xcode-select -p)" == *CommandLineTools* ]]; then
    SDKROOT=$(ls -d /Library/Developer/CommandLineTools/SDKs/MacOSX26*.sdk 2>/dev/null | sort -V | tail -1 || true)
    [ -n "$SDKROOT" ] || { echo "No macOS 26 SDK found; install Xcode instead." >&2; exit 1; }
fi
export SDKROOT="${SDKROOT:-$(xcrun --show-sdk-path)}"
