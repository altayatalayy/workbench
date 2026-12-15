{ pkgs }:
let
  provision = [
    ../packages/tmux/plugins.sh
    ../packages/neovim/plugins.sh
    ./install.sh
  ];
  commands = {
    install = provision;
    update = provision;
    uninstall = [ ./uninstall.sh ];
  };
in
builtins.mapAttrs (
  action: files:
  pkgs.writeShellApplication {
    name = "workbench-${action}";
    # Each step checks its own exit status, including expected failures.
    bashOptions = [ ];
    runtimeInputs = with pkgs; [
      stow
      coreutils
      findutils
      git
      util-linux
    ];
    text = ''
      action=${action}
      ${builtins.readFile ./common.sh}
      # shellcheck disable=SC1091
      source ${../platforms}/host.sh || fail 'Cannot load the platform checks.'
      ${builtins.readFile ./checkout.sh}
      ${builtins.readFile ./dotfiles.sh}
      ${builtins.readFile ../packages/ai.sh}
      ${pkgs.lib.concatMapStringsSep "\n" builtins.readFile files}
    '';
  }
) commands
