{
  lib,
  config,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.programs.utilities.enable {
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
  };
}
