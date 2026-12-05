#!/bin/bash
# Builds with SwiftPM and assembles build/AirPodsKeyMapper.app.
#
#   scripts/build-app.sh               # release build
#   CONFIG=debug scripts/build-app.sh
#
# The app is ad-hoc signed (no certificate or Apple account needed).
# The ad-hoc signature changes on every build, so Accessibility and Microphone
# access must be granted again after rebuilding.
set -euo pipefail

cd "$(dirname "$0")/.."
CONFIG="${CONFIG:-release}"
APP_NAME="AirPodsKeyMapper"
APP_DIR="build/${APP_NAME}.app"

swift build -c "$CONFIG" --product "$APP_NAME"
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BIN_DIR/$APP_NAME" "$APP_DIR/Contents/MacOS/$APP_NAME"
cp Resources/Info.plist "$APP_DIR/Contents/Info.plist"
cp -R Resources/*.lproj "$APP_DIR/Contents/Resources/"
# Compile the Icon Composer icon into Assets.car (macOS 26 and later) and AppIcon.icns (earlier versions).
# actool needs absolute paths and exits with 0 even on failure, so check its output.
ICON_TMP="$(mktemp -d)"
xcrun actool "$PWD/Resources/AppIcon.icon" --compile "$PWD/$APP_DIR/Contents/Resources" \
  --platform macosx --minimum-deployment-target 14.2 --app-icon AppIcon \
  --output-partial-info-plist "$ICON_TMP/partial.plist" --errors --warnings >/dev/null
rm -rf "$ICON_TMP"
if [ ! -f "$APP_DIR/Contents/Resources/Assets.car" ]; then
  echo "error: failed to compile Resources/AppIcon.icon (run actool manually to see the message)" >&2
  exit 1
fi

codesign --force --sign - --entitlements Resources/AirPodsKeyMapper.entitlements "$APP_DIR"
codesign --verify --strict "$APP_DIR"
echo "Built ${APP_DIR} (ad-hoc signed)"
