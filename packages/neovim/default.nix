{
  config,
  pkgs,
  lib,
  ...
}:
let
  # Keep parser builds and Mason runtimes behind the project's toolchain.
  tools = with pkgs; [
    tree-sitter
    gcc

    nodejs_24
    python3
    python3Packages.pip

    bash
    coreutils
    getconf
    git
    gnugrep
    gnused
    unzip
    curl
    gnutar
    gzip

    wl-clipboard
    xclip
  ];

  neovim = pkgs.symlinkJoin {
    name = "workbench-neovim";
    paths = [ pkgs.neovim ];
    nativeBuildInputs = [ pkgs.makeWrapper ];

    postBuild = ''
      wrapProgram "$out/bin/nvim" --suffix PATH : ${pkgs.lib.makeBinPath tools}
    '';
  };
in
{
  config = lib.mkIf config.programs.neovim.enable {
    packages = [
      neovim
    ];
    dotfiles.neovim = lib.mkDefault ./dotfiles;

    hooks.neovim = {
      script = ./lifecycle.sh;
      runtimeInputs = [
        neovim
        pkgs.findutils
      ];
    };
  };
}
