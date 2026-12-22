{
  config,
  lib,
  pkgs,
  ...
}:
let
  link = "/run/opengl-driver";
  file = "tmpfiles.d/workbench-graphics.conf";
in
{
  # Nix programs cannot load Ubuntu's graphics drivers. They look for drivers at a fixed path
  # that only NixOS provides. Mesa covers Intel and AMD, but not the proprietary NVIDIA driver.
  config = lib.mkIf config.programs.graphics.enable {
    preflight = ''
      [[ -e /etc/${file} || ! -L ${link} && ! -e ${link} ]] \
          || fail 'Remove the tool that manages ${link} or disable programs.graphics.'
    '';

    # /run is empty after a reboot, so systemd recreates the link at boot.
    systemFiles.${file} = {
      source = pkgs.writeText "workbench-graphics.conf" ''
        L+ ${link} - - - - ${pkgs.mesa}
      '';
      onRemove = ''
        sudo rm --force -- ${link}
      '';
    };
  };
}
