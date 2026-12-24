{
  description = "Composable Ubuntu development environments";
  inputs.nixpkgs.url = "https://channels.nixos.org/nixos-26.11/nixexprs.tar.xz";
  inputs.engineering-standards = {
    url = "github:altayatalayy/engineering-standards";
    flake = false;
  };
  inputs.recall = {
    url = "git+https://github.com/altayatalayy/recall.git";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    { nixpkgs, ... }@inputs:
    let
      framework = import ./lib { inherit inputs; };
      forPkgs = f: framework.eachSystem (system: f nixpkgs.legacyPackages.${system});
      style = pkgs: (pkgs.treefmt.evalConfig ./treefmt.nix).config;
      workstation = framework.lib.mkWorkbench {
        modules = builtins.attrValues framework.profiles;
      };
    in
    workstation
    // {
      inherit (framework) lib modules profiles;

      apps = forPkgs (
        pkgs:
        let
          runner = pkgs.writeShellApplication {
            name = "workbench-tests";
            runtimeInputs = import ./vm/tools.nix pkgs;
            text = ''exec bash tests/vm.sh "$@"'';
          };
        in
        workstation.apps.${pkgs.stdenv.hostPlatform.system}
        // {
          test = {
            type = "app";
            program = pkgs.lib.getExe runner;
            meta.description = "Run Workbench lifecycle tests in disposable Ubuntu VMs";
          };
        }
      );

      # Checks skip these outputs, so only the VM tests download the images.
      legacyPackages = forPkgs (pkgs: {
        vmImages = import ./vm/images.nix {
          inherit pkgs;
          inherit (framework) platforms;
        };
      });

      templates = {
        desktop = {
          path = ./templates/desktop;
          description = "Development workstation with Alacritty, fonts, Recall and Chromium";
        };
        developer = {
          path = ./templates/developer;
          description = "Development tools with Neovim, tmux and Docker";
        };
        full = {
          path = ./templates/full;
          description = "Desktop setup with credentials and GitHub access";
        };
      };

      packages = forPkgs (
        pkgs:
        workstation.packages.${pkgs.stdenv.hostPlatform.system}
        // {
          language-tools = import ./packages/language-tools/package.nix { inherit pkgs; };
        }
      );

      checks = forPkgs (
        pkgs:
        workstation.checks.${pkgs.stdenv.hostPlatform.system}
        // import ./tests { inherit pkgs inputs; }
        // {
          style = (style pkgs).result.check ./.;
        }
      );

      formatter = forPkgs (pkgs: (style pkgs).result);

      devShells = forPkgs (pkgs: {
        default = pkgs.mkShellNoCC {
          packages =
            with pkgs;
            (style pkgs).runtimeInputs
            ++ import ./vm/tools.nix pkgs
            ++ [
              bash-language-server
              lua-language-server
              nixd
              pre-commit
              stow
              yaml-language-server
            ];
        };
      });
    };
}
