#!/bin/sh
# Builds Leech.app in build/, with all it needs inside. With --universal, it also runs on
# Intel Macs. Signs it ad hoc, for this Mac; scripts/sign.sh signs a release with a Developer ID.
set -eu
cd "$(dirname "$0")/.."
targets=$(uname -m | sed s/arm64/aarch64/)
[ "${1:-}" = --universal ] && targets="aarch64 x86_64"

rm -rf build/leech-app-*
mkdir -p build
for t in $targets; do
    (cd app && blood build --release --target "$t-apple-darwin" -o "../build/leech-app-$t")
done

app=build/Leech.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Licenses"
lipo -create build/leech-app-* -output "$app/Contents/MacOS/Leech"
if otool -L "$app/Contents/MacOS/Leech" | grep -E "^[[:space:]]" | grep -vE "^[[:space:]]+(/usr/lib|/System)/"; then
    echo "the app still needs these from this Mac" >&2
    exit 1
fi
cp -R app/assets/jar app/assets/jar-light "$app/Contents/Resources/"
cp assets/icons/leech-mascot.icns "$app/Contents/Resources/Leech.icns"
cp assets/icons/linux/leech-mascot-256.png "$app/Contents/Resources/mascot.png"
# What the About panel says under the copyright.
cat > "$app/Contents/Resources/Credits.html" <<'HTML'
<div style="font: 11px -apple-system; text-align: center">
Finds the build folders you can rebuild, and gives you the space back.<br><br>
<a href="https://github.com/mineiro/leech">github.com/mineiro/leech</a><br><br>
Written in <a href="https://github.com/anomalyco/blood">Blood</a>. Licences are in the app's Resources.
</div>
HTML
cp LICENSE "$app/Contents/Resources/Licenses/Leech.txt"
cat licenses/blood/* > "$app/Contents/Resources/Licenses/Blood.txt"
version=$(sed -n 's/^ *version: "\(.*\)"$/\1/p' app/package.blood)
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Leech</string>
    <key>CFBundleDisplayName</key><string>Leech</string>
    <key>CFBundleIdentifier</key><string>io.github.mineiro.leech</string>
    <key>CFBundleExecutable</key><string>Leech</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>$version</string>
    <key>CFBundleIconFile</key><string>Leech</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>NSHumanReadableCopyright</key><string>© 2026 José Tiburcio Ribeiro Netto. MIT License.</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"
echo "built $app"
