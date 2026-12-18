{
  lib,
  config,
  pkgs,
  platforms,
  inputs,
  ...
}:
let
  recall = inputs.recall.packages.${pkgs.stdenv.hostPlatform.system}.default;
  # Recall looks here even when systemd starts it with a minimal PATH.
  tmux = pkgs.writeShellScript "recall-tmux" (
    if config.programs.tmux.enable then
      ''
        exec "''${XDG_STATE_HOME:-$HOME/.local/state}/workbench/profile/bin/tmux" "$@"
      ''
    else
      ''
        exec ${lib.getExe pkgs.tmux} "$@"
      ''
  );

  hotkey = pkgs.writeShellScriptBin "recall-hotkey" ''
    exec "''${XDG_STATE_HOME:-$HOME/.local/state}/workbench/records/recall/recall-hotkey" "$@"
  '';
in
{
  config = lib.mkIf config.programs.recall.enable {
    supportedPlatforms.recall = platforms.ubuntu;
    supportedSystems.recall = builtins.attrNames inputs.recall.packages;
    systemPackages = [ "gjs" ];

    preflight = ''
      [[ ! -L $XDG_STATE_HOME/recall/profile ]] \
          || fail 'Uninstall standalone Recall or disable Workbench Recall before continuing.'
      [[ $XDG_DATA_HOME == "$HOME/.local/share" ]] \
          || fail 'Recall requires the default XDG_DATA_HOME for its GNOME extension.'
    '';

    packages = [
      (pkgs.linkFarm "workbench-recall" {
        "bin/recall" = "${recall}/bin/recall";
        "bin/recall-daemon" = "${recall}/bin/recall-daemon";
      })
      hotkey
    ];

    dotfiles.recall = pkgs.runCommand "recall-dotfiles" { } ''
      install -D --mode=0755 ${tmux} "$out/.local/lib/recall/tmux"
      mkdir --parents "$out/.local/share"
      cp --recursive ${recall}/share/gnome-shell "$out/.local/share/"
    '';

    systemd.user = {
      packages = [ recall ];
      units = {
        "recall-daemon.service" = "default.target";
        "recall-tickets.timer" = "timers.target";
        "recall-tickets.service" = null;
      };
    };

    hooks.recall = {
      script = ./lifecycle.sh;
      runtimeInputs = [
        pkgs.diffutils
        pkgs.libcap
      ];
      profiles.default.environment = {
        RECALL_HOTKEY = "${recall}/bin/recall-hotkey";
        RECALL_SETTINGS = "${./extension.js}";
      };
    };
  };
}
