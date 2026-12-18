{
  fragments,
  config,
  pkgs,
  lib,
  ...
}:
let
  # XDG_DATA_HOME is only known at runtime, so the shell expands it.
  pluginDir = "workbench/tmux-plugins";
  pluginPath = "\${XDG_DATA_HOME:-$HOME/.local/share}/${pluginDir}";

  # TPM and the plugins run as shell scripts inside the tmux server.
  tools = with pkgs; [
    bash
    coreutils
    gawk
    git
    gnugrep
    gnused
    wl-clipboard
    xclip
  ];

  tmux = pkgs.symlinkJoin {
    name = "workbench-tmux";
    paths = [ pkgs.tmux ];
    nativeBuildInputs = [ pkgs.makeWrapper ];

    postBuild = ''
      wrapProgram "$out/bin/tmux" \
        --suffix PATH : ${pkgs.lib.makeBinPath tools} \
        --run 'export TMUX_PLUGIN_MANAGER_PATH="${pluginPath}"'
    '';
  };

  tpm = pkgs.tmuxPlugins.mkTmuxPlugin rec {
    pluginName = "tpm";
    rtpFilePath = "tpm";
    version = "3.1.0";
    src = pkgs.fetchFromGitHub {
      owner = "tmux-plugins";
      repo = "tpm";
      tag = "v${version}";
      hash = "sha256-CeI9Wq6tHqV68woE11lIY4cLoNY8XWyXyMHTDmFKJKI=";
    };
  };

  dotfiles = fragments.compose {
    name = "tmux";
    settings = config.programs.tmux;
    entry = "tmux.conf";
    defaults = [
      ./dotfiles/.config/tmux/general.conf
      ./dotfiles/.config/tmux/bindings.conf
      ./dotfiles/.config/tmux/appearance.conf
      ./dotfiles/.config/tmux/plugins.conf
    ];
    render =
      files:
      pkgs.writeText "tmux.conf" (
        lib.concatMapStrings (file: ''
          source-file "~/.config/tmux/${file}"
        '') files
        + ''
          run-shell "$WORKBENCH/share/tmux-plugins/tpm/tpm"
        ''
      );
  };
in
{
  options.programs.tmux = dotfiles.options;

  config = lib.mkIf config.programs.tmux.enable {
    programs.zsh.enable = true;

    packages = [
      tmux
      tpm
    ];
    dotfiles.tmux = dotfiles.package;

    hooks.tmux = lib.mkIf (config.dotfiles.tmux != null) {
      script = ./lifecycle.sh;
      runtimeInputs = [ tmux ] ++ tools;
      profiles.default.environment = {
        PLUGIN_DIR = pluginDir;
        TPM = "${tpm}/share/tmux-plugins/tpm";
      };
    };
  };
}
