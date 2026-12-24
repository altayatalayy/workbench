{
  lib,
  config,
  pkgs,
  platform,
  platforms,
  inputs,
  ...
}:
let
  recall = inputs.recall.packages.${pkgs.stdenv.hostPlatform.system}.default;
  # GNOME Shell loads extensions as ES modules since version 45.
  legacy = lib.versionOlder platform.version "24.04";
  share = "${recall}/share" + lib.optionalString legacy "/recall/legacy";
  hotkey = pkgs.writeShellScriptBin "recall-hotkey" ''
    exec "''${XDG_STATE_HOME:-$HOME/.local/state}/workbench/records/recall/recall-hotkey" "$@"
  '';
in
{
  config = lib.mkIf config.programs.recall.enable {
    supportedPlatforms.recall = platforms.ubuntu;
    supportedSystems.recall = builtins.attrNames inputs.recall.packages;
    programs.tmux.enable = true;
    systemPackages = [ "gjs" ];

    preflight = ''
      [[ ! -L $XDG_STATE_HOME/recall/profile ]] \
          || fail 'Uninstall standalone Recall or disable Workbench Recall before continuing.'
      [[ $XDG_DATA_HOME == "$HOME/.local/share" ]] \
          || fail 'Recall requires the default XDG_DATA_HOME for its GNOME extension.'
    '';

    backups.recall = {
      save = ./save.sh;
      restore = ./restore.sh;
      runtimeInputs = [ pkgs.sqlite ];
    };

    packages = [
      (pkgs.linkFarm "workbench-recall" {
        "bin/recall" = "${recall}/bin/recall";
        "bin/recall-daemon" = "${recall}/bin/recall-daemon";
      })
      hotkey
    ];

    dotfiles.recall = pkgs.runCommand "recall-dotfiles" { } ''
      mkdir --parents "$out/.local/share"
      cp --recursive ${share}/gnome-shell "$out/.local/share/"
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
        RECALL_SETTINGS = "${inputs.recall}/gnome-extension/settings.js";
      };
    };
  };
}
