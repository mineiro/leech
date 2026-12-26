#!/usr/bin/env bash
# Checks everything here first, then pushes the tag that makes GitHub build the release.
# The version comes from package.blood.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "$1" >&2; exit 1; }

version=$(sed -n 's/^ *version: "\(.*\)"$/\1/p' package.blood)
tag="v$version"
[ -z "$(git status --porcelain)" ] || fail "commit or stash your changes first."
[ "$(git branch --show-current)" = main ] || fail "releases are made from main."
git fetch --quiet --tags origin main
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || fail "main and origin/main differ. push or pull first."
! git rev-parse --quiet --verify "refs/tags/$tag" >/dev/null || fail "$tag exists. raise the version in package.blood and main.blood."

scripts/check.sh
scripts/audit.sh
scripts/package.sh macos-arm64
scripts/package.sh macos-x86_64

git tag -a "$tag" -m "$tag"
# The checks just ran on this commit.
git push --no-verify origin "$tag"
echo "pushed $tag. follow it with: gh run watch"
