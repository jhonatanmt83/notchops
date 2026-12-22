#!/bin/bash
# Run the hook and app tests.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/sdk.sh
python3 -m unittest discover -s Tests/hook
swift test --sdk "$SDKROOT"
