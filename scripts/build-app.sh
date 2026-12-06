#!/bin/bash
# Builds with SwiftPM and assembles build/AirPodsKeyMapper.app.
#
#   scripts/build-app.sh               # release build, universal (Apple silicon and Intel)
#   CONFIG=debug scripts/build-app.sh  # debug build, for this Mac's architecture only
#   SIGN_IDENTITY="Developer ID Application: Name (TEAMID)" scripts/build-app.sh
#
# Without SIGN_IDENTITY, the app is ad-hoc signed (no certificate or Apple account needed).
# The ad-hoc signature changes on every build, so Accessibility and Microphone
# access must be granted again after rebuilding.
# With SIGN_IDENTITY, the app is signed with the hardened runtime and a secure timestamp,
# as notarization requires (see scripts/release.sh).
set -euo pipefail

cd "$(dirname "$0")/.."
CONFIG="${CONFIG:-release}"
APP_NAME="AirPodsKeyMapper"
APP_DIR="build/${APP_NAME}.app"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
ENTITLEMENTS=Resources/AirPodsKeyMapper.entitlements

if [ "$CONFIG" = "release" ]; then
  ARCH_FLAGS=(--arch arm64 --arch x86_64)
else
  ARCH_FLAGS=()
fi
swift build -c "$CONFIG" --product "$APP_NAME" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"})"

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

if [ "$SIGN_IDENTITY" = "-" ]; then
  codesign --force --sign - --entitlements "$ENTITLEMENTS" "$APP_DIR"
  SIGNED_WITH="ad-hoc signed"
else
  codesign --force --sign "$SIGN_IDENTITY" --options runtime --timestamp --entitlements "$ENTITLEMENTS" "$APP_DIR"
  SIGNED_WITH="signed with ${SIGN_IDENTITY}"
fi
codesign --verify --strict "$APP_DIR"
echo "Built ${APP_DIR} (${SIGNED_WITH})"
