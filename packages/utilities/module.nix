{
  lib,
  config,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.programs.utilities.enable {
    packages = with pkgs; [
      bat
      dust
      eza
      fd
      tealdeer
      tree
      yq-go

      iproute2
      iputils
      dnsutils
      tcpdump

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
