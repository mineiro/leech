#!/bin/sh
# Renders the README's pictures of the app, docs/app-dark.png and docs/app-light.png, from a
# made-up ~/Code (demo.py), so no real projects show. Needs build/Leech.app (app/app.sh).
set -eu
cd "$(dirname "$0")/../.."
home=$(mktemp -d)
shot=$(mktemp -d)
trap 'rm -rf "$home" "$shot"' EXIT
python3 -I design/readme/demo.py "$home"
for look in dark light; do
    env -i PATH=/usr/bin:/bin HOME="$home" TMPDIR="$shot" build/Leech.app/Contents/MacOS/Leech "--$look" --latched 4 --shot "$shot/$look.png" --after 6 "$home/Code"
    sips -Z 1600 "$shot/$look.png" --out "docs/app-$look.png" >/dev/null
done
echo "rendered docs/app-dark.png and docs/app-light.png"
