{
  config,
  lib,
  pkgs,
  ...
}:
let
  link = "/run/opengl-driver";
in
{
  # Nix programs cannot load Ubuntu's graphics drivers. They look for drivers at a fixed path
  # that only NixOS provides. Mesa covers Intel and AMD, but not the proprietary NVIDIA driver.
  config = lib.mkIf config.programs.graphics.enable {
    # /run is empty after a reboot, so systemd recreates the link at boot.
    systemFiles."tmpfiles.d/workbench-graphics.conf" = {
      source = pkgs.writeText "workbench-graphics.conf" ''
        L+ ${link} - - - - ${pkgs.mesa}
      '';
      creates = [ link ];
    };

    healthchecks.graphics.script = ''
      [[ -d ${link}/lib/dri ]] || fail 'Cannot find the Mesa drivers in ${link}.'
    '';
  };
}
