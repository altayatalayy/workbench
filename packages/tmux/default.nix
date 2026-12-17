{ pkgs, lib, ... }:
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
in
{
  programs.zsh = lib.mkDefault true;

  packages = [
    tmux
    tpm
  ];
  dotfiles.tmux = lib.mkDefault "packages/tmux/dotfiles";

  hooks.tmux = {
    script = ./lifecycle.sh;
    runtimeInputs = [ tmux ] ++ tools;
    runtimeEnv = {
      PLUGIN_DIR = pluginDir;
      TPM = "${tpm}/share/tmux-plugins/tpm";
    };
  };
}
