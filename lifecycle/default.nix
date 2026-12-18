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
        ${builtins.readFile ./directories.sh}
        ${builtins.readFile ./dotfiles.sh}
        ${builtins.readFile ./conflicts.sh}
        ${builtins.readFile ./hooks.sh}

        check_checkout
        ${script}
      '';
    };

  activate = builtins.readFile ./activate.sh;
in
{
  install = command "install" activate;
  update = command "update" activate;
  uninstall = command "uninstall" (builtins.readFile ./deactivate.sh);
}
