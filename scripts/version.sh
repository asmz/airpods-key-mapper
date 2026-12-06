#!/bin/bash
# Shows or changes the app version in Resources/Info.plist.
#
#   scripts/version.sh                      # print the current version
#   scripts/version.sh set 1.2.3            # set an explicit version (a leading "v" is allowed, e.g. a git tag)
#   scripts/version.sh bump patch|minor|major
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
  bump)
    IFS=. read -r major minor patch <<< "$(current)"
    case "${2:-}" in
      major) write "$((major + 1)).0.0" ;;
      minor) write "$major.$((minor + 1)).0" ;;
      patch) write "$major.$minor.$((patch + 1))" ;;
      *) echo "usage: scripts/version.sh bump patch|minor|major" >&2; exit 1 ;;
    esac
    ;;
  *)
    echo "usage: scripts/version.sh [set VERSION | bump patch|minor|major]" >&2
    exit 1
    ;;
esac
