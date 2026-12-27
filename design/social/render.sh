#!/bin/sh
# Renders preview.html to preview.png with headless Chrome, for GitHub's social preview
# (Settings > General > Social preview).
set -eu
cd "$(dirname "$0")"
profile=$(mktemp -d)
trap 'rm -rf "$profile"' EXIT
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --disable-gpu \
    --user-data-dir="$profile" --no-first-run --hide-scrollbars --force-device-scale-factor=1 \
    --allow-file-access-from-files --window-size=1280,640 \
    --screenshot="$PWD/preview.png" "file://$PWD/preview.html" 2>/dev/null
echo "rendered $PWD/preview.png"
