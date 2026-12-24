{
  config,
  pkgs,
  lib,
  ...
}:
let
  # Keep plugin downloads and parser builds behind the project's toolchain.
  tools = with pkgs; [
    tree-sitter
    gcc

    bash
    coreutils
    git
    gnugrep
    gnused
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
    programs.language-tools.enable = lib.mkDefault true;
    packages = [
      neovim
    ];
    dotfiles.neovim = lib.mkDefault ./dotfiles;
    backups.neovim.paths = [
      ".local/state/nvim/undo"
      ".local/state/nvim/shada"
    ];
    healthchecks.neovim.script = ''
      nvim --headless -i NONE '+if !empty(v:errmsg) | cquit 1 | endif' +qa
    '';

    hooks.neovim = {
      script = ./lifecycle.sh;
      runtimeInputs = [ neovim ];
    };
  };
}
