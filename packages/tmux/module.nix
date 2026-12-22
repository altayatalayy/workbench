{
  fragments,
  config,
  pkgs,
  lib,
  ...
}:
let
  inherit (config.programs.tmux) plugins;

  # Plugins run as shell scripts inside the tmux server.
  tools = with pkgs; [
    bash
    coreutils
    gawk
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
      wrapProgram "$out/bin/tmux" --suffix PATH : ${pkgs.lib.makeBinPath tools}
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

  # The profile path keeps key bindings of a running server valid after an upgrade.
  loadPlugin = plugin: ''
    run-shell "$WORKBENCH${lib.removePrefix "${plugin}" plugin.rtp}"
  '';

  dotfiles = fragments.compose {
    name = "tmux";
    settings = config.programs.tmux;
    entry = "tmux.conf";
    defaults = [
      ./dotfiles/.config/tmux/general.conf
      ./dotfiles/.config/tmux/bindings.conf
      ./dotfiles/.config/tmux/appearance.conf
    ];
    render =
      files:
      pkgs.writeText "tmux.conf" (
        lib.concatMapStrings (file: ''
          source-file "~/.config/tmux/${file}"
        '') files
        # Plugins read the options that the files above set.
        + lib.concatMapStrings loadPlugin plugins
      );
  };
in
{
  options.programs.tmux = dotfiles.options // {
    plugins = lib.mkOption {
      type = lib.types.listOf (lib.types.addCheck lib.types.package (plugin: plugin ? rtp));
      default = with pkgs.tmuxPlugins; [
        sensible
        yank
        prefix-highlight
        rose-pine
      ];
      description = "Packages from pkgs.tmuxPlugins, loaded in order.";
    };
  };

  config = lib.mkIf config.programs.tmux.enable {
    programs.zsh.enable = true;

    packages = [ tmux ] ++ plugins;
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
  };
}
