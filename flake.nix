{
  description = "Checks for straps-management";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/3ec636362e1816bc2f0888fa0fa2c69f1bc9e504";
  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin" ];
      each = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in {
      checks = each (pkgs: {
        tests = pkgs.runCommand "straps-management-tests" { nativeBuildInputs = [ pkgs.neovim ]; } ''
          export HOME="$TMPDIR/home"
          mkdir -p "$HOME"
          nvim --headless -u NONE -l ${self}/tests/run.lua
          touch "$out"
        '';
      });
    };
}
