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
    in
    {
      packages = forEachSystem (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          archive = archives.${system};
        in
        {
          leech = pkgs.stdenvNoCC.mkDerivation {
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
              license = nixpkgs.lib.licenses.mit;
              sourceProvenance = [ nixpkgs.lib.sourceTypes.binaryNativeCode ];
              platforms = [ system ];
              mainProgram = "leech";
            };
          };
          default = self.packages.${system}.leech;
        }
      );
    };
}
