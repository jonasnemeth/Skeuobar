#!/bin/bash
# Builds the app and publishes it as a GitHub release. It never pushes: raise VERSION in build.sh,
# commit and push first.
set -euo pipefail
cd "$(dirname "$0")"

VERSION="$(sed -n 's/^VERSION="\(.*\)"$/\1/p' build.sh)"
TAG="v$VERSION"

if [ -n "$(git status --porcelain)" ]; then
  echo "There are uncommitted changes. Commit them first."
  exit 1
fi
git fetch --quiet
if [ "$(git rev-parse HEAD)" != "$(git rev-parse '@{upstream}')" ]; then
  echo "This version is not on GitHub yet. Run git push first."
  exit 1
fi
if gh release view "$TAG" >/dev/null 2>&1; then
  echo "$TAG already exists. Raise VERSION in build.sh."
  exit 1
fi

bash build.sh
ZIP="$(mktemp -d)/Skeuobar.zip"
ditto -c -k --keepParent Skeuobar.app "$ZIP"

read -r -p "Publish $TAG on GitHub? [y/N] " answer
[ "$answer" = "y" ] || exit 0
gh release create "$TAG" "$ZIP" --target "$(git rev-parse HEAD)" --title "Skeuobar $VERSION" --generate-notes
