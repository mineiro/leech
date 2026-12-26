#!/usr/bin/env bash
# Installs the Blood version pinned in package.blood into DIR, for GitHub's runners.
# The download must match a hash below, so a replaced release is refused.
# To change version, update the pin, these hashes from Blood's release page, and the
# notices in licenses/blood.
set -euo pipefail
dir=${1:?usage: install-blood.sh DIR}

version=$(sed -n 's/^ *toolchain: "\(.*\)"$/\1/p' "$(dirname "$0")/../package.blood")
case "$version $(uname -sm)" in
    "0.0.23 Darwin arm64")
        host=macos-arm64
        hash=f211878a859e2c230a952092a10b07979783afc18d68ab321f4ea927c3e34355 ;;
    "0.0.23 Linux x86_64")
        host=linux-x86_64
        hash=22bc7b4896607dfc0d69dab91db54416b94367b81646e77d12054f682866ec9a ;;
    *)
        echo "no hash for Blood '$version' on $(uname -sm)" >&2
        exit 1 ;;
esac

mkdir -p "$dir"
archive=$(mktemp)
trap 'rm -f "$archive"' EXIT
curl --proto '=https' --tlsv1.2 -fsSL --retry 3 -o "$archive" \
    "https://github.com/anomalyco/blood/releases/download/v$version/blood-$version-$host.tar.gz"
echo "$hash  $archive" | shasum -a 256 -c - >/dev/null
tar -xzf "$archive" -C "$dir"
"$dir/blood" --version
