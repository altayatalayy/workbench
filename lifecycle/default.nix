{ pkgs }:
let
  command =
    action: script:
    pkgs.writeShellApplication {
      name = "workbench-${action}";
      bashOptions = [ ];

      runtimeInputs = with pkgs; [
        coreutils
        diffutils
        findutils
        git
        gnugrep
        stow
        util-linux
      ];

      text = ''
        action=${action}
        ${builtins.readFile ./common.sh}
        ${builtins.readFile ./workbench.sh}
        ${builtins.readFile ./dotfiles.sh}
        ${builtins.readFile ./hooks.sh}

        check_checkout
        ${script}
      '';
    };

  activate = builtins.readFile ./activate.sh;
in
{
  install =
    let
      dockerKey = pkgs.fetchurl {
        url = "https://download.docker.com/linux/ubuntu/gpg";
        sha256 = "1500c1f56fa9e26b9b8f42452a553675796ade0807cdce11975eb98170b3a570";
      };
    in
    command "install" ''
      export docker_key=${dockerKey}
      # shellcheck disable=SC1091
      source ${../platforms}/host.sh || fail 'Cannot load the platform checks.'
      ${activate}
    '';
  update = command "update" activate;
  uninstall = command "uninstall" (builtins.readFile ./deactivate.sh);
}
