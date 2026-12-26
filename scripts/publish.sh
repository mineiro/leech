#!/usr/bin/env bash
# Points the Nix flake and the Homebrew formula at the release of the version in
# package.blood. Run it once GitHub has published the release that scripts/release.sh
# started. The archives must match their checksums and attestations first.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "$1" >&2; exit 1; }

repo=mineiro/leech
tap=mineiro/homebrew-tap
version=$(sed -n 's/^ *version: "\(.*\)"$/\1/p' package.blood)
tag="v$version"
[ -z "$(git status --porcelain)" ] || fail "commit or stash your changes first."
[ "$(git branch --show-current)" = main ] || fail "publish from main."
git fetch --quiet origin main
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || fail "main and origin/main differ. push or pull first."

dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
gh release download "$tag" -R "$repo" -D "$dir" -p 'leech-*.tar.gz' -p 'leech-*.tar.gz.sha256' ||
    fail "$tag isn't published yet. follow it with: gh run watch"

hash_of() {
    local archive="leech-$1.tar.gz"
    (cd "$dir" && shasum -a 256 -c "$archive.sha256" >/dev/null) || fail "$archive doesn't match its checksum."
    gh attestation verify "$dir/$archive" -R "$repo" >/dev/null || fail "$archive has no valid attestation."
    cut -d ' ' -f 1 "$dir/$archive.sha256"
}
macos_arm64=$(hash_of macos-arm64)
macos_x86_64=$(hash_of macos-x86_64)
linux_x86_64=$(hash_of linux-x86_64)
linux_arm64=$(hash_of linux-arm64)

mkdir -p nix
cat > nix/release.json <<EOF
{
  "version": "$version",
  "sha256": {
    "macos-arm64": "$macos_arm64",
    "macos-x86_64": "$macos_x86_64",
    "linux-x86_64": "$linux_x86_64",
    "linux-arm64": "$linux_arm64"
  }
}
EOF
if [ -n "$(git status --porcelain nix/release.json)" ]; then
    # Nix only sees files git knows about.
    git add nix/release.json
    if command -v nix >/dev/null; then
        nix build --no-link --print-out-paths .#leech
    fi
    git commit -q -m "Publish $version to Nix" nix/release.json
    git push origin main
fi

url="https://github.com/$repo/releases/download/$tag"
cat > "$dir/leech.rb" <<EOF
class Leech < Formula
  desc "Find rebuildable build folders and print the commands to delete them"
  homepage "https://github.com/$repo"
  license "MIT"

  depends_on macos: :sequoia

  on_macos do
    on_arm do
      url "$url/leech-macos-arm64.tar.gz"
      sha256 "$macos_arm64"
    end
    on_intel do
      url "$url/leech-macos-x86_64.tar.gz"
      sha256 "$macos_x86_64"
    end
  end

  on_linux do
    on_arm do
      url "$url/leech-linux-arm64.tar.gz"
      sha256 "$linux_arm64"
    end
    on_intel do
      url "$url/leech-linux-x86_64.tar.gz"
      sha256 "$linux_x86_64"
    end
  end

  def install
    bin.install "leech"
    prefix.install "licenses"
  end

  test do
    assert_equal version.to_s, shell_output("#{bin}/leech --version").strip
    (testpath/"app/target").mkpath
    touch testpath/"app/Cargo.toml"
    (testpath/"app/target/main").write "built"
    assert_match "#{testpath}/app/target", shell_output("#{bin}/leech #{testpath}")
  end
end
EOF
# The tap only takes signed commits, so this signs them as this repo does.
signing=(-c commit.gpgSign=true)
for key in gpg.format user.signingkey gpg.ssh.allowedSignersFile; do
    value=$(git config --get "$key" || true)
    if [ -n "$value" ]; then signing+=(-c "$key=$value"); fi
done
git clone -q "https://github.com/$tap.git" "$dir/tap"
mkdir -p "$dir/tap/Formula"
cp "$dir/leech.rb" "$dir/tap/Formula/leech.rb"
if [ -z "$(git -C "$dir/tap" status --porcelain)" ]; then
    echo "the formula is already at $version."
else
    git -C "$dir/tap" add Formula/leech.rb
    git -C "$dir/tap" "${signing[@]}" commit -q -m "leech $version"
    git -C "$dir/tap" push -q origin HEAD
fi
echo "published $version to Nix and Homebrew."
