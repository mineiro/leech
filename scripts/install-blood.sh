#!/usr/bin/env bash
# Installs the Blood version pinned in workspace.blood into DIR, for GitHub's runners.
# The download must match a hash below, so a replaced release is refused.
# To change version, update the pin, these hashes from Blood's release page, and the
# notices in licenses/blood.
set -euo pipefail
dir=${1:?usage: install-blood.sh DIR}

version=$(sed -n 's/^ *toolchain: "\(.*\)"$/\1/p' "$(dirname "$0")/../workspace.blood")
case "$version $(uname -sm)" in
    "0.0.24 Darwin arm64")
        host=macos-arm64
        hash=092cfc0b1a1b47b59e237d0ccf419a0c39ccc57e2f88b348fea947490574fac7 ;;
    "0.0.24 Linux x86_64")
        host=linux-x86_64
        hash=e17a873659d8efbc8b772a50fdfda5d4caa34918f03d69b7bbc519028aceda94 ;;
    "0.0.24 Linux aarch64")
        host=linux-arm64
        hash=668b100fa33ad18a6ecd06977bf758c0c24eccdcdf2ea8f813d37d83c7f483d9 ;;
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
