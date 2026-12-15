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
      commands = import ./lifecycle { inherit pkgs; };
    in
    {
      packages.${system}.default = import ./packages pkgs;
      apps.${system} = builtins.mapAttrs (action: program: {
        type = "app";
        meta.description = "Workbench " + action;
        program = pkgs.lib.getExe program;
      }) commands;
      checks.${system} = commands // import ./tests pkgs;
      devShells.${system}.default = pkgs.mkShellNoCC {
        packages = with pkgs; [
          nixd
          nixfmt
          deadnix
          shellcheck
          shfmt
          bash-language-server
          lua-language-server
          stylua
          pre-commit
          zsh
          stow
        ];
      };
    };
}
