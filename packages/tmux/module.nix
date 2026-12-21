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

  # The first client starts the server through systemd, so the server gets the session
  # environment instead of the environment of whichever program connected first.
  socket = pkgs.writeTextDir "lib/systemd/user/tmux.socket" ''
    [Unit]
    Description=tmux server socket

    [Socket]
    # The default socket path while TMUX_TMPDIR is unset.
    ListenStream=/tmp/tmux-%U/default
    # tmux rejects a socket directory that other users can access.
    DirectoryMode=0700
    SocketMode=0600

    [Install]
    WantedBy=sockets.target
  '';

  service = pkgs.writeTextDir "lib/systemd/user/tmux.service" ''
    [Unit]
    Description=tmux server

    [Service]
    # -D keeps the server in the foreground and running without sessions.
    ExecStart=${tmux}/bin/tmux -D
  '';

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

    systemd.user = {
      packages = [
        socket
        service
      ];
      units = {
        "tmux.socket" = "sockets.target";
        "tmux.service" = null;
      };
    };

    # systemd takes over the socket path and would hide the sessions of a running server.
    preflight = ''
      tmux_socket=/tmp/tmux-$(id --user)/default
      if ! systemctl --user is-active --quiet tmux.socket \
          && ${lib.getExe' pkgs.netcat-openbsd "nc"} -zU "$tmux_socket" 2>/dev/null; then
          fail 'A tmux server runs outside systemd. Outside tmux, stop services that start' \
              'tmux, such as recall-daemon, then run tmux kill-server and retry.'
      fi
    '';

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
