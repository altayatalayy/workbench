{ pkgs, lib, ... }:
{
  packages = with pkgs; [
    curl
    xz
    openssh
    gnupg
    (lib.lowPrio ncurses)

    ripgrep
    jq
  ];
  dotfiles.shell = lib.mkDefault "packages/shell/dotfiles";
}
