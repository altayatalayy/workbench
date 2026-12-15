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
  install =
    let
      dockerKey = pkgs.fetchurl {
        url = "https://download.docker.com/linux/ubuntu/gpg";
        sha256 = "1500c1f56fa9e26b9b8f42452a553675796ade0807cdce11975eb98170b3a570";
      };
    in
    command "install" ''
      export docker_key=${dockerKey}
      ${activate}
    '';
  update = command "update" activate;
  uninstall = command "uninstall" (builtins.readFile ./deactivate.sh);
}
