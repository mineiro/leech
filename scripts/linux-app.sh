#!/usr/bin/env bash
# Builds the Linux app's archive, build/leech-app-linux-ARCH.tar.gz, for any CPU of its kind,
# with wgpu-native from scripts/install-wgpu.sh in WGPU linked in, and checks that it runs
# and needs no wgpu-native on the system. Needs Clang 19 and the window's -dev packages, and
# wgpu-native's headers among the system's (/usr/local/include): Blood refuses headers from
# outside a package anywhere else.
set -euo pipefail
wgpu=${1:?usage: linux-app.sh WGPU_DIR}
cd "$(dirname "$0")/.."
wgpu=$(cd "$wgpu" && pwd)

if [ ! -f /usr/local/include/webgpu/wgpu.h ] && [ ! -f /usr/include/webgpu/wgpu.h ]; then
    echo "copy $wgpu/include/webgpu into /usr/local/include first" >&2
    exit 1
fi

# Clang, pointed at wgpu-native's static library.
cc=$(mktemp)
trap 'rm -f "$cc"' EXIT
clang=$(command -v clang-19 || command -v clang)
printf '#!/bin/sh\nexec %s -DUI_LINUX_HAS_WGPU=1 -L%s/lib "$@"\n' "$clang" "$wgpu" > "$cc"
chmod +x "$cc"

blood pkg fetch
BLOOD_CC=$cc BLOOD_CPU=generic app/linux.sh

arch=$(uname -m | sed s/aarch64/arm64/)
app=build/leech-app-linux-$arch/bin/leech-app
said=$("$app" --version)
want=$(sed -n 's/^    version: "\(.*\)"$/\1/p' app/package.blood)
[ "$said" = "$want" ] || { echo "it says it is $said, not $want" >&2; exit 1; }
if grep -q wgpu <<< "$(ldd "$app")"; then echo "wgpu-native wasn't linked in" >&2; exit 1; fi
echo "leech-app $said for $arch"
