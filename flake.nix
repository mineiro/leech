{
  description = "Finds rebuildable build folders and prints the commands to delete them";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      # The latest release, written by scripts/publish.sh.
      release = builtins.fromJSON (builtins.readFile ./nix/release.json);
      archives = {
        aarch64-darwin = "macos-arm64";
        x86_64-darwin = "macos-x86_64";
        x86_64-linux = "linux-x86_64";
        aarch64-linux = "linux-arm64";
      };
      forEachSystem = nixpkgs.lib.genAttrs (builtins.attrNames archives);
      # The app: on a Mac as Apple signed it (building it here instead would lose the
      # signature, and need Xcode), on Linux as the release built it. Only once a release
      # carries it.
      hasApp =
        system:
        if nixpkgs.lib.hasSuffix "darwin" system then
          release ? app
        else
          release ? app-linux && release.app-linux ? ${archives.${system}};
      leechAppFor =
        pkgs: if pkgs.stdenv.hostPlatform.isDarwin then leechMacAppFor pkgs else leechLinuxAppFor pkgs;
      leechMacAppFor =
        pkgs:
        pkgs.stdenvNoCC.mkDerivation {
          pname = "leech-app";
          inherit (release) version;
          src = pkgs.fetchurl {
            url = "https://github.com/mineiro/leech/releases/download/v${release.version}/Leech-${release.version}.zip";
            sha256 = release.app;
          };
          nativeBuildInputs = [ pkgs.unzip ];
          sourceRoot = ".";
          dontConfigure = true;
          dontBuild = true;
          # Any change would break the signature.
          dontFixup = true;
          installPhase = ''
            runHook preInstall
            mkdir -p $out/Applications
            cp -R Leech.app $out/Applications/
            runHook postInstall
          '';
          meta = {
            description = "Finds rebuildable build folders and frees their space";
            homepage = "https://github.com/mineiro/leech";
            license = pkgs.lib.licenses.mit;
            sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
            platforms = [
              "aarch64-darwin"
              "x86_64-darwin"
            ];
          };
        };
      # Built on Ubuntu with wgpu-native linked in. Its libraries are pointed at Nix's, and the
      # Vulkan loader, which wgpu-native opens as it starts, is put on its search path.
      leechLinuxAppFor =
        pkgs:
        let
          archive = archives.${pkgs.stdenv.hostPlatform.system};
        in
        pkgs.stdenv.mkDerivation {
          pname = "leech-app";
          inherit (release) version;
          src = pkgs.fetchurl {
            url = "https://github.com/mineiro/leech/releases/download/v${release.version}/leech-app-${archive}.tar.gz";
            sha256 = release.app-linux.${archive};
          };
          sourceRoot = ".";
          dontConfigure = true;
          dontBuild = true;
          nativeBuildInputs = [ pkgs.autoPatchelfHook ];
          buildInputs = with pkgs; [
            fontconfig
            freetype
            harfbuzz
            libxcb
            libxkbcommon
            stdenv.cc.cc.lib
            wayland
          ];
          runtimeDependencies = [ pkgs.vulkan-loader ];
          installPhase = ''
            runHook preInstall
            mkdir -p $out
            cp -R bin share $out/
            runHook postInstall
          '';
          meta = {
            description = "Finds rebuildable build folders and frees their space";
            homepage = "https://github.com/mineiro/leech";
            license = pkgs.lib.licenses.mit;
            sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
            platforms = [
              "x86_64-linux"
              "aarch64-linux"
            ];
            mainProgram = "leech-app";
          };
        };
      leechFor =
        pkgs:
        let
          system = pkgs.stdenv.hostPlatform.system;
          archive = archives.${system};
        in
        pkgs.stdenvNoCC.mkDerivation {
          pname = "leech";
          inherit (release) version;
          src = pkgs.fetchurl {
            url = "https://github.com/mineiro/leech/releases/download/v${release.version}/leech-${archive}.tar.gz";
            sha256 = release.sha256.${archive};
          };
          sourceRoot = ".";
          dontConfigure = true;
          dontBuild = true;
          installPhase = ''
            runHook preInstall
            install -Dm755 leech $out/bin/leech
            mkdir -p $out/share/doc/leech
            cp -r LICENSE licenses $out/share/doc/leech/
            runHook postInstall
          '';
          meta = {
            description = "Finds rebuildable build folders and prints the commands to delete them";
            homepage = "https://github.com/mineiro/leech";
            license = pkgs.lib.licenses.mit;
            sourceProvenance = [ pkgs.lib.sourceTypes.binaryNativeCode ];
            platforms = builtins.attrNames archives;
            mainProgram = "leech";
          };
        };
    in
    {
      packages = forEachSystem (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        rec {
          leech = leechFor pkgs;
          default = leech;
        }
        // nixpkgs.lib.optionalAttrs (hasApp system) { leech-app = leechAppFor pkgs; }
      );

      overlays.default =
        final: prev:
        { leech = leechFor final; }
        // nixpkgs.lib.optionalAttrs (hasApp prev.stdenv.hostPlatform.system) {
          leech-app = leechAppFor final;
        };
    };
}
