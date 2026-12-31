#!/usr/bin/env bash
# Builds build/leech-TARGET.tar.gz and its checksum, and tries the program out. Each
# target is built on its own kind of machine, except macos-x86_64, which an Apple
# silicon Mac cross-builds.
set -euo pipefail
cd "$(dirname "$0")/.."

target=${1:?usage: package.sh macos-arm64|macos-x86_64|linux-arm64|linux-x86_64}
run=()
cpu=native
case "$target $(uname -sm)" in
    "macos-arm64 Darwin arm64") build=() ;;
    "macos-x86_64 Darwin arm64")
        build=(--target x86_64-apple-darwin)
        run=(arch -x86_64) ;;
    # Static and for any CPU of its kind, so it runs on every distribution.
    "linux-x86_64 Linux x86_64")
        build=(--target x86_64-unknown-linux-musl)
        cpu=generic ;;
    "linux-arm64 Linux aarch64")
        build=(--target aarch64-unknown-linux-musl)
        cpu=generic ;;
    *)
        echo "can't build $target on $(uname -sm)" >&2
        exit 1 ;;
esac
name=leech-$target
dir=build/$target
version=$(sed -n 's/^ *version: "\(.*\)"$/\1/p' package.blood)

rm -rf "$dir" "build/$name.tar.gz" "build/$name.tar.gz.sha256"
mkdir -p "$dir/pond/app/target"
if [ "$cpu" = generic ]; then export BLOOD_CPU=generic; fi
blood build ${build[@]+"${build[@]}"} -o "$dir/leech"

if [ ${#run[@]} -gt 0 ] && ! ${run[@]+"${run[@]}"} /usr/bin/true 2>/dev/null; then
    echo "note: can't run $target here, so it is not tried out" >&2
else
    said=$(${run[@]+"${run[@]}"} "$dir/leech" --version)
    if [ "$said" != "$version" ]; then
        echo "main.blood says $said, but package.blood says $version" >&2
        exit 1
    fi
    touch "$dir/pond/app/Cargo.toml" "$dir/pond/app/target/f"
    report=$(${run[@]+"${run[@]}"} "$dir/leech" "$PWD/$dir/pond")
    case "$report" in
        */app/target*) ;;
        *) echo "leech missed a target folder: $report" >&2; exit 1 ;;
    esac
    python3 -B scripts/tty_test.py "$dir/leech"
fi

if [ "$(uname -s)" = Darwin ]; then
    owner=(--uid 0 --gid 0)
else
    owner=(--owner 0 --group 0 --numeric-owner)
fi
COPYFILE_DISABLE=1 tar "${owner[@]}" -czf "build/$name.tar.gz" \
    LICENSE licenses/blood -C "$dir" leech
(cd build && shasum -a 256 "$name.tar.gz" > "$name.tar.gz.sha256")
echo "ok: build/$name.tar.gz"
