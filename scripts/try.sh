#!/usr/bin/env bash
# Tries a release of the app as someone new to it would, on a Mac with none of our tools:
# try.sh DIR VERSION, with the disk image and the zip in DIR.
set -euo pipefail
dir=$(cd "${1:?usage: try.sh DIR VERSION}" && pwd)
version=${2:?usage: try.sh DIR VERSION}
cd "$dir"
for f in "Leech-$version.dmg" "Leech-$version.zip"; do shasum -a 256 -c "$f.sha256"; done

work=$(mktemp -d)
trap 'hdiutil detach -quiet "$work/disk" || true; rm -rf "$work"' EXIT
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$work/disk" "Leech-$version.dmg"
[ "$(readlink "$work/disk/Applications")" = /Applications ]
ditto -x -k "Leech-$version.zip" "$work/zip"

for app in "$work/disk/Leech.app" "$work/zip/Leech.app"; do
    codesign --verify --deep --strict "$app"
    # As if a browser had just downloaded it.
    spctl --assess --type execute --verbose "$app"
    xcrun stapler validate -q "$app"
    said=$("$app/Contents/MacOS/Leech" --version)
    [ "$said" = "$version" ] || { echo "it says it is $said" >&2; exit 1; }
    [[ "$(plutil -extract CFBundleIconName raw "$app/Contents/Info.plist")" == Leech ]]
    for picture in Leech.icns Assets.car portraits/latch-light-awake.png dock/bulb-rose-resting.png dock/16/gauge-blood-awake.png; do
        [ -f "$app/Contents/Resources/$picture" ] || { echo "missing $picture" >&2; exit 1; }
    done
done
echo "ok: Leech $version runs on macOS $(sw_vers -productVersion), $(uname -m)"
