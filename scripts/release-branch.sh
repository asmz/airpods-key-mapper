#!/bin/bash
# Creates a release/X.Y.Z branch from the latest main and commits the new version in Resources/Info.plist.
#
#   scripts/release-branch.sh patch|minor|major   # increment the version on main
#   scripts/release-branch.sh 1.2.3                # set an explicit version (a leading "v" is allowed)
#
# Pushing the branch and opening the pull request are left to you. After the pull request is
# merged, `mise run release:tag` tags main and starts the release workflow.
set -euo pipefail

cd "$(dirname "$0")/.."

fail() {
  echo "error: $*" >&2
  exit 1
}

TARGET="${1:?usage: scripts/release-branch.sh patch|minor|major|X.Y.Z}"

[ -z "$(git status --porcelain)" ] || fail "the working tree has uncommitted changes"

git fetch --quiet --tags origin main
CURRENT="$(git show origin/main:Resources/Info.plist | plutil -extract CFBundleShortVersionString raw -)"

IFS=. read -r major minor patch <<< "$CURRENT"
case "$TARGET" in
  major) VERSION="$((major + 1)).0.0" ;;
  minor) VERSION="$major.$((minor + 1)).0" ;;
  patch) VERSION="$major.$minor.$((patch + 1))" ;;
  *) VERSION="${TARGET#v}" ;;
esac

[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "version must be MAJOR.MINOR.PATCH, patch, minor or major (got '$TARGET')"
[ "$VERSION" != "$CURRENT" ] || fail "main is already at ${CURRENT}"
[ "$(printf '%s\n%s\n' "$CURRENT" "$VERSION" | sort -V | tail -1)" = "$VERSION" ] \
  || fail "${VERSION} is lower than the version on main (${CURRENT})"

BRANCH="release/${VERSION}"
if git rev-parse --quiet --verify "refs/tags/v${VERSION}" >/dev/null; then
  fail "v${VERSION} has already been released"
fi
if git rev-parse --quiet --verify "refs/heads/${BRANCH}" >/dev/null \
  || git ls-remote --exit-code --heads origin "$BRANCH" >/dev/null; then
  fail "${BRANCH} already exists"
fi

git switch --quiet --no-track -c "$BRANCH" origin/main
scripts/version.sh set "$VERSION" >/dev/null
git add Resources/Info.plist
git commit --quiet -m "chore: Bump to ${VERSION}"

echo "Created ${BRANCH} with the version changed from ${CURRENT} to ${VERSION}:"
git log -1 --format='  %h %s'
echo
echo "Next:"
echo "  git push -u origin ${BRANCH}"
echo "  Open a pull request into main and merge it, then run: mise run release:tag"
