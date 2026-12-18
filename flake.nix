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
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      styleTools = with pkgs; [
        deadnix
        markdownlint-cli2
        nixfmt
        pre-commit
        shellcheck
        shfmt
        stylua
        taplo
        yamllint
        zsh
      ];

      framework = import ./lib { inherit inputs; };
      workstation = framework.lib.mkWorkbench {
        modules = builtins.attrValues framework.profiles;
      };
    in
    workstation
    // {
      inherit (framework) lib modules profiles;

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

      checks.${system} =
        workstation.checks.${system}
        // import ./tests {
          inherit pkgs styleTools framework;
        };

      devShells.${system}.default = pkgs.mkShellNoCC {
        packages =
          with pkgs;
          styleTools
          ++ [
            bash-language-server
            lua-language-server
            nixd
            stow
            yaml-language-server
          ];
      };
    };
}
