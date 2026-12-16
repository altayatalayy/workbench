{
  description = "Personal Ubuntu workstation";
  inputs.nixpkgs.url = "https://channels.nixos.org/nixos-26.11/nixexprs.tar.xz";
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

      commands = import ./lifecycle { inherit pkgs; };
    in
    {
      packages.${system}.default = import ./packages { inherit pkgs inputs; };

      apps.${system} = builtins.mapAttrs (action: program: {
        type = "app";
        meta.description = "Workbench " + action;
        program = pkgs.lib.getExe program;
      }) commands;

      checks.${system} = commands // import ./tests { inherit pkgs styleTools; };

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
