#!/bin/sh
# Builds build/leech-app-linux-ARCH.tar.gz on Linux: bin/leech-app with its pictures in
# share/leech, a desktop entry and icons, laid out to unpack into /usr/local or ~/.local.
set -eu
cd "$(dirname "$0")/.."
[ "$(uname -s)" = Linux ] || { echo "build it on Linux" >&2; exit 1; }
arch=$(uname -m | sed s/aarch64/arm64/)
dir=build/leech-app-linux-$arch
rm -rf "$dir" "$dir.tar.gz"
mkdir -p "$dir/bin" "$dir/share/leech" "$dir/share/applications" "$dir/share/licenses/leech"
(cd app && blood build --release -o "../$dir/bin/leech-app")
cp -R app/assets/jar app/assets/jar-light "$dir/share/leech/"
cp assets/icons/linux/leech-mascot-256.png "$dir/share/leech/mascot.png"
mkdir -p "$dir/share/icons/hicolor/512x512/apps"
for name in stopper bulb gauge classic; do
    cp "assets/icons/linux/leech-$name-512.png" "$dir/share/icons/hicolor/512x512/apps/io.github.mineiro.leech-$name.png"
done
for n in 16 32 48 64 128 256 512; do
    icon=assets/icons/linux/leech-mascot-$n.png
    [ -f "$icon" ] || continue
    mkdir -p "$dir/share/icons/hicolor/${n}x$n/apps"
    cp "$icon" "$dir/share/icons/hicolor/${n}x$n/apps/io.github.mineiro.leech.png"
done
cat > "$dir/share/applications/io.github.mineiro.leech.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Leech
GenericName=Build Folder Cleaner
Comment=Finds build outputs and dependency folders you can rebuild, and frees their space
Exec=leech-app %f
Icon=io.github.mineiro.leech
Categories=Development;Utility;
Terminal=false
StartupWMClass=leech
DESKTOP
cp LICENSE "$dir/share/licenses/leech/LICENSE"
cat licenses/blood/* > "$dir/share/licenses/leech/Blood.txt"
# Linked in, so its licence comes along.
cat licenses/wgpu-native/LICENSE.MIT licenses/wgpu-native/LICENSE.APACHE > "$dir/share/licenses/leech/wgpu-native.txt"
tar --owner 0 --group 0 --numeric-owner -czf "$dir.tar.gz" -C "$dir" .
echo "built $dir.tar.gz"
