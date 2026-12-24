{
  lib,
  config,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.programs.utilities.enable {
    # Only Ubuntu's ping has the capability to open raw sockets without sudo.
    ubuntu.apt.packages = [ "iputils-ping" ];

    packages = with pkgs; [
      bat
      dust
      eza
      fd
      tealdeer
      tree
      yq-go

      iproute2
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
