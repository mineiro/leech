#!/usr/bin/env bash
# Builds build/leech-macos-arm64.tar.gz and its checksum, and tries the program out.
set -euo pipefail
cd "$(dirname "$0")/.."

name=leech-macos-arm64
if [ "$(uname -sm)" != "Darwin arm64" ]; then
    echo "releases are built on an Apple silicon Mac" >&2
    exit 1
fi
version=$(sed -n 's/^ *version: "\(.*\)"$/\1/p' package.blood)

rm -rf build
mkdir -p build/pond/app/target
blood build -o build/leech

if [ "$(build/leech --version)" != "$version" ]; then
    echo "main.blood says $(build/leech --version), but package.blood says $version" >&2
    exit 1
fi
touch build/pond/app/Cargo.toml build/pond/app/target/f
report=$(build/leech "$PWD/build/pond")
case "$report" in
    */app/target*) ;;
    *) echo "leech missed a target folder: $report" >&2; exit 1 ;;
esac

COPYFILE_DISABLE=1 tar --uid 0 --gid 0 -czf "build/$name.tar.gz" \
    LICENSE licenses -C build leech
(cd build && shasum -a 256 "$name.tar.gz" > "$name.tar.gz.sha256")
echo "ok: build/$name.tar.gz"
