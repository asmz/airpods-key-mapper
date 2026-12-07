#!/bin/bash
# Tags the latest main with the version in Resources/Info.plist (vX.Y.Z) and pushes the tag,
# which starts the release workflow (.github/workflows/release.yml).
#
#   scripts/release-tag.sh
#
# Bump the version first (mise run release:branch patch|minor|major), and merge that pull request into main.
set -euo pipefail

cd "$(dirname "$0")/.."

fail() {
  echo "error: $*" >&2
  exit 1
}

VERSION="$(scripts/version.sh)"
TAG="v${VERSION}"

[ "$(git branch --show-current)" = "main" ] || fail "switch to main first (git switch main)"
[ -z "$(git status --porcelain)" ] || fail "the working tree has uncommitted changes"

git fetch --quiet --tags origin main
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || fail "main is not the same as origin/main (run git pull, or push your commits through a pull request)"

if git rev-parse --quiet --verify "refs/tags/${TAG}" >/dev/null; then
  fail "${TAG} already exists. Bump the version first (mise run release:branch patch|minor|major), and merge it into main"
fi

echo "Tagging $(git log -1 --format='%h %s') as ${TAG}"
git tag -a "$TAG" -m "$TAG"
git push origin "$TAG"
echo "Pushed ${TAG}. The release workflow is running: https://github.com/asmz/airpods-key-mapper/actions"
