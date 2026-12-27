#!/bin/sh
set -eu

ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if ! command -v xcrun >/dev/null 2>&1; then
    echo "xcrun not found. Compile AppIcon.xcassets on macOS with Xcode installed." >&2
    exit 1
fi

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

xcrun actool AppIcon.xcassets \
    --compile Resources \
    --platform iphoneos \
    --minimum-deployment-target 15.0 \
    --target-device iphone \
    --target-device ipad \
    --app-icon AppIcon \
    --include-all-app-icons \
    --compress-pngs \
    --output-partial-info-plist "$TMP_DIR/assetcatalog_generated_info.plist" \
    --output-format human-readable-text \
    --warnings --errors --notices

test -f Resources/Assets.car
echo "Generated Resources/Assets.car"
