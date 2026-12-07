#!/bin/bash
# Shows or changes the app version in Resources/Info.plist.
#
#   scripts/version.sh                      # print the current version
#   scripts/version.sh set 1.2.3            # set an explicit version (a leading "v" is allowed, e.g. a git tag)
#
# To release a new version, use scripts/release-branch.sh (mise run release:branch).
#
# CFBundleShortVersionString and CFBundleVersion are kept identical, so a single version
# (and the matching vX.Y.Z tag) identifies a release without a separate build number.
set -euo pipefail

cd "$(dirname "$0")/.."
PLIST=Resources/Info.plist

current() {
  /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$PLIST"
}

write() {
  local version="${1#v}"
  if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "error: version must be MAJOR.MINOR.PATCH (got '$1')" >&2
    exit 1
  fi
  plutil -replace CFBundleShortVersionString -string "$version" "$PLIST"
  plutil -replace CFBundleVersion -string "$version" "$PLIST"
  echo "$version"
}

case "${1:-}" in
  "")
    current
    ;;
  set)
    write "${2:?usage: scripts/version.sh set MAJOR.MINOR.PATCH}"
    ;;
  *)
    echo "usage: scripts/version.sh [set VERSION]" >&2
    exit 1
    ;;
esac
