{ pkgs }:
let
  command =
    action: script:
    pkgs.writeShellApplication {
      name = "workbench-${action}";
      bashOptions = [ ];

      runtimeInputs =
        with pkgs;
        [
          coreutils
          stow
          util-linux
        ]
        ++ lib.optionals (action != "uninstall") [
          findutils
          git
        ];

      text = ''
        action=${action}
        ${builtins.readFile ./common.sh}
        ${builtins.readFile ./workbench.sh}
        ${builtins.readFile ./dotfiles.sh}

        check_checkout
        ${script}
      '';
    };

  activate = ''
    # shellcheck disable=SC1091
    source ${../platforms}/host.sh || fail 'Cannot load the platform checks.'
    ${builtins.readFile ../packages/tmux/plugins.sh}
    ${builtins.readFile ../packages/neovim/plugins.sh}
    ${builtins.readFile ../packages/ai.sh}
    ${builtins.readFile ./activate.sh}
  '';
in
{
  install = command "install" activate;
  update = command "update" activate;
  uninstall = command "uninstall" (builtins.readFile ./deactivate.sh);
}
