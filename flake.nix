{
  description = "Personal Ubuntu workstation";
  inputs.nixpkgs.url = "https://channels.nixos.org/nixos-26.11/nixexprs.tar.xz";

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfreePredicate = pkg: nixpkgs.lib.getName pkg == "bws";
      };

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
      packages.${system}.default = import ./packages pkgs;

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
