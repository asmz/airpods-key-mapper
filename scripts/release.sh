#!/bin/bash
# Builds a Developer ID signed, notarized and stapled app and packages it for distribution.
#
#   SIGN_IDENTITY="Developer ID Application: Name (TEAMID)" NOTARY_PROFILE=airpods-notary scripts/release.sh
#
# SIGN_IDENTITY     the signing certificate, as listed by `security find-identity -v -p codesigning`
# Notary credentials, either:
#   NOTARY_PROFILE  a keychain profile saved with `xcrun notarytool store-credentials`
# or an App Store Connect API key:
#   NOTARY_KEY_PATH (path to the .p8 file), NOTARY_KEY_ID, NOTARY_ISSUER
#
# Output: build/AirPodsKeyMapper-<version>.zip and its SHA-256.
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME="AirPodsKeyMapper"
APP_DIR="build/${APP_NAME}.app"

fail() {
  echo "error: $*" >&2
  exit 1
}

if [ -z "${SIGN_IDENTITY:-}" ] || [ "$SIGN_IDENTITY" = "-" ]; then
  fail "set SIGN_IDENTITY to a Developer ID Application certificate"
fi
if [ -n "${NOTARY_PROFILE:-}" ]; then
  NOTARY_AUTH=(--keychain-profile "$NOTARY_PROFILE")
elif [ -n "${NOTARY_KEY_PATH:-}" ] && [ -n "${NOTARY_KEY_ID:-}" ] && [ -n "${NOTARY_ISSUER:-}" ]; then
  NOTARY_AUTH=(--key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER")
else
  fail "set NOTARY_PROFILE, or NOTARY_KEY_PATH, NOTARY_KEY_ID and NOTARY_ISSUER"
fi

VERSION="$(scripts/version.sh)"
ZIP="build/${APP_NAME}-${VERSION}.zip"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

echo "==> Building ${APP_NAME} ${VERSION}"
CONFIG=release SIGN_IDENTITY="$SIGN_IDENTITY" scripts/build-app.sh
# Capture the output first: piping into `grep -q` can end codesign with SIGPIPE, which pipefail reports as a failure.
SIGNATURE_INFO="$(codesign -dv "$APP_DIR" 2>&1)"
[[ "$SIGNATURE_INFO" == *"flags="*"runtime"* ]] || fail "the app is not signed with the hardened runtime"
ARCHS="$(lipo -archs "$APP_DIR/Contents/MacOS/$APP_NAME")"
[[ " $ARCHS " == *" arm64 "* && " $ARCHS " == *" x86_64 "* ]] || fail "the app is not universal (architectures: ${ARCHS})"

echo "==> Submitting for notarization (this usually takes a few minutes)"
ditto -c -k --keepParent "$APP_DIR" "$WORK_DIR/notarize.zip"
xcrun notarytool submit "$WORK_DIR/notarize.zip" "${NOTARY_AUTH[@]}" --wait --output-format plist > "$WORK_DIR/result.plist"
STATUS="$(/usr/libexec/PlistBuddy -c "Print :status" "$WORK_DIR/result.plist")"
SUBMISSION_ID="$(/usr/libexec/PlistBuddy -c "Print :id" "$WORK_DIR/result.plist")"
if [ "$STATUS" != "Accepted" ]; then
  xcrun notarytool log "$SUBMISSION_ID" "${NOTARY_AUTH[@]}" >&2 || true
  fail "notarization finished with status '${STATUS}' (submission ${SUBMISSION_ID})"
fi

echo "==> Stapling the notarization ticket"
xcrun stapler staple "$APP_DIR"
spctl --assess --type execute --verbose=2 "$APP_DIR"

# Package after stapling, so that the app passes Gatekeeper even when offline.
rm -f "$ZIP"
ditto -c -k --keepParent "$APP_DIR" "$ZIP"
SHA256="$(shasum -a 256 "$ZIP" | awk '{print $1}')"

if [ -n "${GITHUB_OUTPUT:-}" ]; then
  {
    echo "version=${VERSION}"
    echo "zip=${ZIP}"
    echo "sha256=${SHA256}"
  } >> "$GITHUB_OUTPUT"
fi

echo "Released ${ZIP}"
echo "SHA-256: ${SHA256}"
