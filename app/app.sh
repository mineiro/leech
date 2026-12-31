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
res="$app/Contents/Resources"
xcrun actool assets/icons/Leech.icon --compile "$res" --app-icon Leech --platform macosx \
    --minimum-deployment-target 15.0 --output-partial-info-plist build/icons.plist
test -s "$res/Assets.car"
# The full Retina fallback includes the adjusted small sizes for macOS 15.
cp assets/icons/leech-mascot.icns "$res/Leech.icns"
cp -R assets/icons/dock assets/icons/portraits "$res/"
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
    <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>NSHumanReadableCopyright</key><string>© 2026 José Tiburcio Ribeiro Netto. MIT License.</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
/usr/libexec/PlistBuddy -c "Merge build/icons.plist" "$app/Contents/Info.plist"
for key in CFBundleIconName CFBundleIconFile; do
    test "$(plutil -extract "$key" raw "$app/Contents/Info.plist")" = Leech
done
codesign --force --sign - "$app"
echo "built $app"
