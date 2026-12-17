{ pkgs, ... }:
{
  packages = with pkgs; [
    wget
    unzip

    wl-clipboard
    xclip

    htop
    btop
    iftop
    nethogs
  ];
}
